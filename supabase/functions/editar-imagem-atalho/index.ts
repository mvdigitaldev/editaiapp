// Atalhos de IA ("edições prontas"): roda um preset da tabela atalhos_ia na foto
// do usuário com FLUX.2 [pro]. Diferente de editar-imagem-flux, NÃO reescreve o
// prompt com GPT: o texto do preset já foi escrito e testado para a FLUX.2 e vai
// como está (disable_pup=true), para o resultado não fugir do que o card mostra.
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";
import {
  enforceBflUserJobLimit,
  enqueueBflInitJob,
  sanitizeBflExtraParams,
} from "../_shared/bfl_queue.ts";
import {
  createEditAndReserveCredits,
  releaseReservedCreditsForEdit,
} from "../_shared/credits.ts";
import { triggerBflInitWorker } from "../_shared/bfl_init_invoke.ts";
import {
  getPhotoStorageStatus,
  storageLimitPayload,
} from "../_shared/plan_limits.ts";
import { buildAtalhoPrompt, resolveOutputSize } from "../_shared/atalhos_prompt.ts";
import { scanSubject, subjectProblem } from "../_shared/atalho_subject.ts";

const OPENAI_API_URL = "https://api.openai.com/v1";
const EDIT_INPUTS_BUCKET = "edit-inputs";
const FLUX_IMAGENS_BUCKET = "flux-imagens";
const MAX_IMAGE_BYTES = 2 * 1024 * 1024;
const MAX_NOTES_CHARS = 300;
const MAX_FACE_REFS = 3;
const MAX_FACE_REF_BYTES = 600 * 1024;
const EXTRA_IMAGE_CREDITS = 3;

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type, Authorization",
};

interface RequestBody {
  client_request_id: string;
  slug: string;
  storage_paths?: string[];
  storage_path?: string;
  width?: number;
  height?: number;
  user_notes?: string;
  /** Recortes do rosto (feitos no app) para a FLUX manter a identidade. */
  face_ref_paths?: string[];
}

export interface AtalhoRow {
  id: string;
  slug: string;
  title: string;
  prompt: string;
  guard_prompt: string | null;
  default_request: string | null;
  model_params: Record<string, unknown> | null;
  min_images: number;
  max_images: number;
  credits: number;
  requires_subject: string | null;
}

function jsonResponse(data: object, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { "Content-Type": "application/json", ...CORS_HEADERS },
  });
}

async function translateNotes(notes: string): Promise<string> {
  const key = Deno.env.get("OPENAI_API_KEY");
  if (!key) return notes;
  try {
    const res = await fetch(`${OPENAI_API_URL}/chat/completions`, {
      method: "POST",
      headers: { "Authorization": `Bearer ${key}`, "Content-Type": "application/json" },
      body: JSON.stringify({
        model: "gpt-4o-mini",
        temperature: 0,
        max_tokens: 120,
        messages: [
          {
            role: "system",
            content:
              "Translate the user's short photo-editing detail from Portuguese to concise English. Output only the translation, as a short noun phrase or clause, without a final period. If the user wants words written in the image (a name, title, headline or message), keep those words exactly as written in Portuguese, inside double quotes.",
          },
          { role: "user", content: notes },
        ],
      }),
    });
    if (!res.ok) return notes;
    const data = await res.json();
    const out = String(data.choices?.[0]?.message?.content ?? "").trim().replace(/\.$/, "");
    return out || notes;
  } catch {
    return notes;
  }
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: CORS_HEADERS });
  }
  if (req.method !== "POST") {
    return jsonResponse({ success: false, error: "Metodo nao permitido" }, 405);
  }

  let editId: string | undefined;

  try {
    const body = (await req.json()) as Partial<RequestBody>;
    const clientRequestId = typeof body.client_request_id === "string" ? body.client_request_id.trim() : "";
    const slug = typeof body.slug === "string" ? body.slug.trim().toLowerCase() : "";
    const storagePaths = (Array.isArray(body.storage_paths) ? body.storage_paths : [body.storage_path])
      .filter((p): p is string => typeof p === "string" && p.trim().length > 0)
      .map((p) => p.trim());
    // Só vale com uma foto: com várias, não dá para dizer de qual é cada rosto.
    const faceRefPaths = storagePaths.length !== 1 || !Array.isArray(body.face_ref_paths)
      ? []
      : body.face_ref_paths
        .filter((p): p is string => typeof p === "string" && p.trim().length > 0)
        .map((p) => p.trim())
        .slice(0, MAX_FACE_REFS);
    const notesRaw = typeof body.user_notes === "string" ? body.user_notes.trim().slice(0, MAX_NOTES_CHARS) : "";

    if (!clientRequestId) {
      return jsonResponse({ success: false, error: "Campo 'client_request_id' e obrigatorio" }, 422);
    }
    if (!slug) {
      return jsonResponse({ success: false, error: "Campo 'slug' e obrigatorio" }, 422);
    }
    if (storagePaths.length === 0) {
      return jsonResponse({ success: false, error: "Envie ao menos uma foto" }, 422);
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const supabase = createClient(supabaseUrl, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);

    const authHeader = req.headers.get("Authorization");
    if (!authHeader?.startsWith("Bearer ")) {
      return jsonResponse({ success: false, error: "Autenticacao obrigatoria" }, 401);
    }
    const authClient = createClient(supabaseUrl, Deno.env.get("SUPABASE_ANON_KEY")!, {
      global: { headers: { Authorization: authHeader } },
    });
    const { data: { user } } = await authClient.auth.getUser();
    const userId = user?.id ?? null;
    if (!userId) {
      return jsonResponse({ success: false, error: "Autenticacao obrigatoria" }, 401);
    }
    if ([...storagePaths, ...faceRefPaths].some((p) => !p.startsWith(`${userId}/`))) {
      return jsonResponse({ success: false, error: "Path invalido: nao pertence ao usuario" }, 403);
    }

    const { data: atalho, error: atalhoErr } = await supabase
      .from("atalhos_ia")
      .select("id, slug, title, prompt, guard_prompt, default_request, model_params, min_images, max_images, credits, requires_subject")
      .eq("slug", slug)
      .eq("active", true)
      .maybeSingle<AtalhoRow>();
    if (atalhoErr || !atalho) {
      return jsonResponse({ success: false, error: "Edição pronta não encontrada" }, 404);
    }

    if (storagePaths.length < atalho.min_images || storagePaths.length > atalho.max_images) {
      const msg = atalho.min_images === atalho.max_images
        ? `Esta edição usa ${atalho.min_images} foto(s).`
        : `Esta edição usa de ${atalho.min_images} a ${atalho.max_images} fotos.`;
      return jsonResponse({ success: false, error: msg }, 422);
    }

    await enforceBflUserJobLimit(supabase, userId);

    const storage = await getPhotoStorageStatus(supabase, userId, { countPending: true });
    if (!storage.ok) {
      return jsonResponse(storageLimitPayload(storage), 403);
    }

    // Confere as fotos antes de reservar créditos (o worker baixa de novo para a BFL).
    let firstBytes: Blob | null = null;
    const allBytes: Blob[] = [];
    for (const path of storagePaths) {
      const { data: bytes, error } = await supabase.storage.from(EDIT_INPUTS_BUCKET).download(path);
      if (error || !bytes) {
        console.error("[editar-imagem-atalho] Erro ao baixar:", path, error);
        return jsonResponse({ success: false, error: "Imagem nao encontrada ou inacessivel" }, 422);
      }
      if (bytes.size > MAX_IMAGE_BYTES) {
        return jsonResponse({ success: false, error: "Imagem muito grande. Maximo: 2 MB." }, 422);
      }
      firstBytes ??= bytes;
      allBytes.push(bytes);
    }

    // Recortes de rosto inválidos não barram a edição: só não vão para a FLUX.
    // Só nos atalhos realistas marcados com model_params.face_refs (em estilos
    // como chibi ou envelhecer, "rosto idêntico" brigaria com o pedido).
    const usableFaceRefs: string[] = [];
    const faceRefsOn = (atalho.model_params as Record<string, unknown> | null)?.face_refs === true;
    for (const path of faceRefsOn ? faceRefPaths : []) {
      const { data: refBytes, error } = await supabase.storage.from(EDIT_INPUTS_BUCKET).download(path);
      if (!error && refBytes && refBytes.size <= MAX_FACE_REF_BYTES) usableFaceRefs.push(path);
    }

    // A foto tem o que o atalho precisa? (ex.: pessoa para "Foto com o Papai Noel").
    if (atalho.requires_subject) {
      const openaiKey = Deno.env.get("OPENAI_API_KEY");
      const scans = await Promise.all(allBytes.map((b) => scanSubject(b, openaiKey)));
      const problem = subjectProblem(atalho.requires_subject, scans);
      if (problem) {
        console.log("[editar-imagem-atalho] foto recusada", atalho.slug, JSON.stringify(scans));
        return jsonResponse({ success: false, error: problem }, 422);
      }
    }

    const params = atalho.model_params ?? {};
    const { width, height } = resolveOutputSize(params, body.width, body.height);
    // Atalhos de texto (anúncio, cartaz, embalagem): o que a pessoa escreveu vai
    // escrito na imagem, então não traduz; só põe entre aspas.
    const notesEnglish = !notesRaw
      ? ""
      : params.notes_as_text === true
      ? `"${notesRaw.replaceAll('"', "'")}"`
      : await translateNotes(notesRaw);
    const promptFinal = buildAtalhoPrompt(atalho, storagePaths.length, notesEnglish, usableFaceRefs.length);
    const bflParams = sanitizeBflExtraParams({ disable_pup: true, safety_tolerance: 2, ...params });
    const credits = atalho.credits + (storagePaths.length - 1) * EXTRA_IMAGE_CREDITS;
    const promptOriginal = notesRaw ? `/${atalho.slug} ${notesRaw}` : `/${atalho.slug}`;

    let reservationId = "";
    let acceptedAt = new Date().toISOString();
    try {
      const result = await createEditAndReserveCredits(
        supabase,
        userId,
        "edit_model",
        credits,
        promptFinal,
        null,
        {
          clientRequestId,
          imageMetadata: {
            file_size: firstBytes?.size,
            mime_type: "image/jpeg",
            width,
            height,
          },
          promptTextOriginal: promptOriginal,
        },
      );
      editId = result.editId;
      reservationId = result.reservationId;
      acceptedAt = result.acceptedAt;
      if (result.reused) {
        return jsonResponse({
          task_id: result.taskId,
          edit_id: result.editId,
          status: result.status,
          accepted_at: result.acceptedAt,
        });
      }
    } catch (creditErr) {
      const err = creditErr as Error & { status?: number };
      if (err.status === 402) {
        return jsonResponse({ success: false, error: "Creditos insuficientes" }, 402);
      }
      if (err.status === 429) {
        return jsonResponse({ success: false, error: err.message }, 429);
      }
      throw creditErr;
    }

    // "Antes" para o comparador da galeria (primeira foto).
    try {
      if (firstBytes) {
        const originalPath = `originals/${editId}.jpeg`;
        const { error: upErr } = await supabase.storage
          .from(FLUX_IMAGENS_BUCKET)
          .upload(originalPath, await firstBytes.arrayBuffer(), { contentType: "image/jpeg", upsert: true });
        if (!upErr) {
          const { data: urlData } = supabase.storage.from(FLUX_IMAGENS_BUCKET).getPublicUrl(originalPath);
          await supabase.from("edits").update({ original_image_url: urlData.publicUrl }).eq("id", editId);
        }
      }
    } catch (origErr) {
      console.warn("[editar-imagem-atalho] Erro ao persistir original:", origErr);
    }

    try {
      await enqueueBflInitJob(supabase, {
        edit_id: editId,
        user_id: userId,
        reservation_id: reservationId,
        operation_type: "edit_model",
        prompt_text: promptFinal,
        // Recortes do rosto entram depois das fotos (image 2, 3…), como o prompt diz.
        storage_paths: [...storagePaths, ...usableFaceRefs],
        width,
        height,
        enqueued_at: new Date().toISOString(),
        bfl_params: bflParams,
      });
    } catch (enqueueError) {
      console.error("[editar-imagem-atalho] Erro ao enfileirar:", enqueueError);
      await releaseReservedCreditsForEdit(supabase, editId, "enqueue_failed");
      await supabase.from("edits").update({ status: "failed" }).eq("id", editId);
      return jsonResponse({ success: false, error: "Falha ao enfileirar job", edit_id: editId }, 500);
    }

    await triggerBflInitWorker(supabaseUrl);

    return jsonResponse({ edit_id: editId, status: "queued", accepted_at: acceptedAt });
  } catch (error) {
    console.error("[editar-imagem-atalho] Erro:", error);
    const err = error as Error & { status?: number };
    if (editId) {
      try {
        const cleanup = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
        await releaseReservedCreditsForEdit(cleanup, editId, "edge_uncaught_error");
        await cleanup.from("edits").update({ status: "failed" }).eq("id", editId);
      } catch (cleanupErr) {
        console.error("[editar-imagem-atalho] Falha ao liberar reserva:", cleanupErr);
      }
    }
    return jsonResponse(
      { success: false, error: error instanceof Error ? error.message : "Erro interno" },
      err.status ?? 500,
    );
  }
});
