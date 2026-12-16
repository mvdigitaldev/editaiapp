// Frase que segura a cor, que a FLUX.2 [pro] desbota sem ninguém pedir.
//
// Cor: medindo as 14 últimas edições, as partes da foto que não deviam mudar
// saíam 10–25% menos saturadas (foto mais "lavada"), mesmo com a entrada em
// sRGB normal. É a FLUX desbotando; o prompt pedindo as mesmas cores segura.
// Óculos: a FLUX reage à palavra, não à negação. "no glasses ... that are not in
// the photo" tirava óculos de quem usava; "quem usa óculos mantém os óculos"
// colocou óculos em quem não usava (teste real, dez/2026). Por isso nenhum
// prompt fala em óculos, a não ser o atalho Óculos e quando a pessoa pede.

/** Atalhos que mudam as cores da foto de propósito (estilo, filtro, luz). */
const COLOR_RESTYLE_SLUGS = new Set([
  "animacao-3d",
  "anime",
  "anos-2000",
  "anos-80",
  "aquarela",
  "boneco-caixa",
  "bonequinho",
  "caricatura",
  "chibi",
  "colorir-foto",
  "desenho-colorir",
  "desenho-lapis",
  "desenho-para-foto",
  "figurinha",
  "massinha",
  "melhorar-cores",
  "neon",
  "noite",
  "pintura-oleo",
  "pixel-art",
  "planta-tecnica",
  "polaroid",
  "pop-art",
  "por-do-sol",
  "preto-e-branco",
  "quadrinhos",
  "raio-x",
  "restaurar",
  "vista-explodida",
]);

export const KEEP_COLORS_PHRASE =
  "The parts of the photo that this edit does not change keep exactly the same colors as image 1: same saturation, contrast, brightness and white balance, never faded, washed out or desaturated.";

const COLOR_WORDS_RE =
  /\b(colou?rs?|saturat\w*|vibran\w*|vivid|black and white|b&w|grayscale|greyscale|sepia|vintage|filter|tone|tones|tint\w*|warm(er)?|cool(er)?|cores?|cor|satura\w*|preto e branco|filtro)\b/i;

/** Frases para os atalhos: entram logo depois da 1ª frase (a FLUX pesa mais o começo). */
export function atalhoFidelityPhrases(slug: string | undefined, userNotes: string): string {
  const parts: string[] = [];
  if (!slug || !COLOR_RESTYLE_SLUGS.has(slug)) {
    if (!COLOR_WORDS_RE.test(userNotes)) parts.push(KEEP_COLORS_PHRASE);
  }
  return parts.join(" ");
}

/** Para o pedido livre (editar-imagem-flux): só quando a pessoa não pediu mudança de cor. */
export function manualFidelityPhrases(
  userRequestEnglish: string,
  intent: string | undefined,
): string {
  const parts: string[] = [];
  const colorIntent = (intent ?? "").trim().toLowerCase() === "color_grading";
  if (!colorIntent && !COLOR_WORDS_RE.test(userRequestEnglish)) {
    parts.push(KEEP_COLORS_PHRASE);
  }
  return parts.join(" ");
}

/** Insere [extra] depois da primeira frase de [prompt]. */
export function insertAfterFirstSentence(prompt: string, extra: string): string {
  if (!extra) return prompt;
  const m = prompt.match(/^.*?[.!?](\s|$)/s);
  if (!m) return `${prompt} ${extra}`;
  const head = m[0].trimEnd();
  const tail = prompt.slice(m[0].length).trimStart();
  return tail ? `${head} ${extra} ${tail}` : `${head} ${extra}`;
}
