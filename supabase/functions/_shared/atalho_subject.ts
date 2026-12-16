// Confere se a foto tem o que a edição pronta precisa (pessoa, pet, objeto,
// cômodo ou desenho) antes de cobrar. Sem isso, a FLUX inventa o que falta: um
// atalho de Natal numa foto da TV criava uma pessoa que não existia.

export type RequiredSubject = "person" | "pet" | "person_or_pet" | "object" | "room" | "drawing";

export interface SubjectScan {
  people: number;
  animals: number;
  /** person | animal | object | food | room | outdoor | drawing | other */
  main: string;
}

const OPENAI_URL = "https://api.openai.com/v1/chat/completions";

function toBase64(bytes: Uint8Array): string {
  let bin = "";
  const chunk = 0x8000;
  for (let i = 0; i < bytes.length; i += chunk) {
    bin += String.fromCharCode(...bytes.subarray(i, i + chunk));
  }
  return btoa(bin);
}

/** Olha a foto com gpt-4o-mini (detalhe baixo). Devolve null se não conseguir: aí não bloqueia. */
export async function scanSubject(image: Blob, apiKey: string | undefined): Promise<SubjectScan | null> {
  if (!apiKey) return null;
  try {
    const b64 = toBase64(new Uint8Array(await image.arrayBuffer()));
    const res = await fetch(OPENAI_URL, {
      method: "POST",
      headers: { "Authorization": `Bearer ${apiKey}`, "Content-Type": "application/json" },
      body: JSON.stringify({
        model: "gpt-4o-mini",
        temperature: 0,
        max_tokens: 60,
        response_format: { type: "json_object" },
        messages: [
          {
            role: "system",
            content:
              'Look at the photo and answer only JSON: {"people": <number of real human people visible, including partly visible ones, not people on a TV/screen, poster or photo>, "animals": <number of real animals visible>, "main": <the main subject, one of "person", "animal", "object", "food", "room", "outdoor", "drawing", "other">}. Use "room" for an indoor space where no single object dominates, "drawing" for a drawing, sketch or illustration on paper or screen.',
          },
          {
            role: "user",
            content: [{ type: "image_url", image_url: { url: `data:image/jpeg;base64,${b64}`, detail: "low" } }],
          },
        ],
      }),
    });
    if (!res.ok) return null;
    const data = await res.json();
    const parsed = JSON.parse(String(data.choices?.[0]?.message?.content ?? "{}"));
    return {
      people: Math.max(0, Number(parsed.people) || 0),
      animals: Math.max(0, Number(parsed.animals) || 0),
      main: String(parsed.main ?? "other"),
    };
  } catch {
    return null;
  }
}

/** Mensagem para o usuário quando a foto não serve; null quando serve (ou não deu para olhar). */
export function subjectProblem(
  required: string | null | undefined,
  scans: (SubjectScan | null)[],
): string | null {
  if (!required) return null;
  const many = scans.length > 1;
  for (const s of scans) {
    if (!s) continue;
    switch (required as RequiredSubject) {
      case "person":
        if (s.people < 1) {
          return many
            ? "Cada foto precisa mostrar uma pessoa, com o rosto visível."
            : "Esta edição precisa de uma foto com pelo menos uma pessoa. Escolha outra foto.";
        }
        break;
      case "pet":
        if (s.animals < 1) return "Esta edição precisa de uma foto do seu pet. Escolha outra foto.";
        break;
      case "person_or_pet":
        if (s.people < 1 && s.animals < 1) {
          return "Esta edição precisa de uma foto com uma pessoa ou um pet. Escolha outra foto.";
        }
        break;
      case "object":
        if (!["object", "food"].includes(s.main)) {
          return "Esta edição funciona com foto de um objeto ou produto (sem pessoa como foco). Escolha outra foto.";
        }
        break;
      case "room":
        if (s.main !== "room") return "Esta edição precisa de uma foto de um cômodo por dentro. Escolha outra foto.";
        break;
      case "drawing":
        if (s.main !== "drawing") return "Esta edição precisa de uma foto de um desenho. Escolha outra foto.";
        break;
    }
  }
  return null;
}
