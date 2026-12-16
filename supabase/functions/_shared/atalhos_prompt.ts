// Montagem do prompt e do tamanho de saída dos atalhos de IA (FLUX.2 [pro]).
import { atalhoFidelityPhrases, insertAfterFirstSentence } from "./fidelity_prompt.ts";

const MAX_OUTPUT_MP = 4;

export interface AtalhoPromptParts {
  slug?: string;
  prompt: string;
  guard_prompt: string | null;
  default_request: string | null;
}

function floor16(value: number): number {
  return Math.max(64, Math.floor(value) & ~15);
}

/** Tamanho de saída: fixo do preset, ou o da foto (opcionalmente escalado para output_mp). */
export function resolveOutputSize(
  params: Record<string, unknown>,
  clientWidth: number | undefined,
  clientHeight: number | undefined,
): { width: number; height: number } {
  const fixedW = Number(params.width);
  const fixedH = Number(params.height);
  if (Number.isFinite(fixedW) && Number.isFinite(fixedH) && fixedW >= 64 && fixedH >= 64) {
    return { width: floor16(fixedW), height: floor16(fixedH) };
  }

  let w = typeof clientWidth === "number" && clientWidth >= 64 ? clientWidth : 1024;
  let h = typeof clientHeight === "number" && clientHeight >= 64 ? clientHeight : 1024;

  const targetMp = Number(params.output_mp);
  const currentMp = (w * h) / 1_000_000;
  const wantedMp = Number.isFinite(targetMp) && targetMp > 0
    ? Math.min(targetMp, MAX_OUTPUT_MP)
    : Math.min(currentMp, MAX_OUTPUT_MP);
  if (Math.abs(wantedMp - currentMp) > 0.01) {
    const scale = Math.sqrt(wantedMp / currentMp);
    w *= scale;
    h *= scale;
  }
  return { width: floor16(w), height: floor16(h) };
}

/** "image 1 and image 2", "image 1, image 2 and image 3"... (como a FLUX.2 numera as referências). */
export function imagesPhrase(count: number): string {
  const names = Array.from({ length: count }, (_, i) => `image ${i + 1}`);
  if (names.length <= 1) return names[0] ?? "image 1";
  return `${names.slice(0, -1).join(", ")} and ${names[names.length - 1]}`;
}

export function buildAtalhoPrompt(
  atalho: AtalhoPromptParts,
  imageCount: number,
  notesEnglish: string,
  faceRefCount = 0,
): string {
  const hasRequestSlot = atalho.prompt.includes("{{pedido}}");
  const fill = notesEnglish || (atalho.default_request ?? "").trim();
  let prompt = atalho.prompt
    .replaceAll("{{pedido}}", fill)
    .replaceAll("{{imagens}}", imagesPhrase(imageCount))
    .trim();
  // Cores e óculos iguais aos da foto (ver fidelity_prompt.ts).
  prompt = insertAfterFirstSentence(prompt, atalhoFidelityPhrases(atalho.slug, notesEnglish));

  if (!hasRequestSlot && notesEnglish) {
    prompt +=
      ` Additional detail requested by the user: ${notesEnglish}. Everything not mentioned in this request stays exactly as described above, especially the faces.`;
  }
  if (faceRefCount > 0) prompt += ` ${faceRefPhrase(imageCount, faceRefCount)}`;
  const guard = (atalho.guard_prompt ?? "").trim();
  if (guard) prompt += ` ${guard}`;
  return prompt.replace(/\s+/g, " ").trim();
}

/**
 * Explica as imagens extras com o rosto em close (recortadas no app). Nos testes,
 * essa referência foi o que mais segurou a identidade na FLUX.2 [pro]: formato do
 * rosto, nariz, tom de pele e sardas iguais aos da foto.
 */
export function faceRefPhrase(imageCount: number, faceRefCount: number): string {
  const first = imageCount + 1;
  if (faceRefCount === 1) {
    return `Image ${first} is a close-up of the face of the person in image 1: in the result, that face must match image ${first} exactly, feature by feature, with the same skin tone. Image ${first} is only a reference and does not appear in the result.`;
  }
  const last = imageCount + faceRefCount;
  return `Images ${first} to ${last} are close-ups of the faces of the people in image 1: in the result, each person's face must match their close-up exactly, feature by feature, with the same skin tone. These close-ups are only references and do not appear in the result.`;
}
