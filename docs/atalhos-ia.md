# Edições prontas de IA ("Quero esse" e comandos /natal)

Ideia do Fabiano: o aluno não sabe escrever pedido, então escolhe um exemplo e o app faz.

## Como funciona

- Tabela `atalhos_ia` (migração `20261214120000_atalhos_ia.sql`): slug/comando, apelidos, título,
  categoria, emoji, `prompt`, `guard_prompt`, `default_request`, `model_params`, fotos mín./máx.,
  créditos, URLs de exemplo, ordem, destaque e ativo.
- O app só lê as colunas de exibição (grant por coluna). O prompt fica no servidor.
- Tela "Editar com IA" (`EditImagePage`): embaixo do pedido por texto/voz aparece a galeria
  "Ou escolha uma edição pronta", com abas Destaques / Essenciais / Natal / Retratos / Estilos /
  Personagens / Todos. "Quero esse" abre um painel com o exemplo, a foto (ou fotos, na montagem),
  um detalhe opcional e o botão Gerar.
- Comando no pedido: digitar `/` mostra sugestões numa linha acima do campo (embaixo o teclado
  cobria); `/papainoel` + Gerar roda o atalho direto na foto escolhida. Texto depois do comando vira detalhe: `/trocarcenario na neve`.
  Pedido sem `/` continua indo para `editar-imagem-flux`, como antes.
- Edge function `editar-imagem-atalho`: confere o atalho, as fotos e os créditos, monta o prompt
  (sem reescrever com GPT) e coloca na fila `bfl-init-worker` com `operation_type = edit_model`.
  Custa 7 créditos, mais 3 por foto extra.

## Lista de atalhos (97)

Levantamento feito em dez/2026 a partir do que mais se faz no ChatGPT, no Gemini e em apps de
edição (tendências de bonequinho colecionável, chibi, cartaz de filme, foto anos 2000, pet humano,
foto de produto, provador virtual, mudar ângulo, vista explodida). Migrações `20261214120000`
(26 primeiros) e `20261215120000_atalhos_ia_mais.sql` (71 novos).

| Categoria | Comandos |
|---|---|
| Essenciais | restaurar, remover, trocarcenario, melhorarcores, montagem, realcarbeleza, nitidez, colorirfoto, removerfundo, trocarcor |
| Natal e Réveillon | papainoel, roupanoel, natal, gorronatal, petnatal, neve, cartaonatal, reveillon |
| Retratos | fotoprofissional, fundoestudio, desfocarfundo, pretoebranco, trocarroupa, provador (2 fotos), corcabelo, cortecabelo, maquiagem, barba, oculos, tatuagem, envelhecer, rejuvenescer, foto3x4 |
| Ângulo e câmera | mudarangulo, vistadecima, vistadebaixo, close, afastar, variosangulos, vistaexplodida, raiox, plantatecnica |
| Produtos e anúncios | fotoproduto, produtocena, anuncio, comida, mockupcamiseta, mockupcaneca, embalagem |
| Criativos | bonequinho, bonecocaixa, chibi, figurinha, caricatura, desenhocolorir, miniatura, posterfilme, caparevista, polaroid, anos2000, desenhoparafoto |
| Estilos | animacao3d, anime, aquarela, pinturaoleo, desenholapis, quadrinhos, popart, pixelart, massinha, neon |
| Personagens | superheroi, astronauta, realeza, anos80 |
| Pets | pethumano, petrealeza, petfantasia |
| Casa e lugares | decorar, mobiliar, pintarparede, fotoimovel, jardim, noite, pordosol, trocarceu, estacao |
| Datas especiais | carnaval, pascoa, diadasmaes, diadospais, namorados, festajunina, aniversario, torcida, formatura, halloween |

Cada um tem apelidos (`/copa`, `/sticker`, `/desmontar`, `/3x4`…). Categoria nova criada só na
tabela já aparece no app como aba.

Texto escrito na imagem (anúncio, cartaz, capa, embalagem): `model_params.notes_as_text = true`
faz o servidor mandar o que a pessoa digitou entre aspas, sem traduzir.

Fora de propósito: tirar marca d'água (direito autoral), imitar marca, personagem ou estúdio
famoso (só "estilo de animação 3D", sem nome), e foto de documento oficial (o 3x4 é só "estilo").

## Modelo e parâmetros

- O app usa **FLUX.2 [pro]** (`https://api.bfl.ai/v1/flux-2-pro`) em todas as edições. Não é
  FLUX 3. A BFL tem um "FLUX 3 Image" separado, que o app não usa.
- `disable_pup: true`: a BFL não reescreve o prompt (sem isso ela "melhora" o texto e o resultado
  pode fugir do card).
- `safety_tolerance: 2`, o padrão (vai de 0 a 5; 0 é o mais rígido).
- Sem seed fixo: com o mesmo seed, "tentar de novo" sempre daria a mesma imagem. Dá para pôr
  `seed` em `model_params` se algum atalho precisar repetir o resultado.
- `output_mp: 2.0` na restauração (a saída sai maior que a foto antiga). A montagem sai em
  1408×1056 fixo. Os outros saem do tamanho da foto, sem corte.
- A FLUX.2 não tem prompt negativo. As proteções ficam em `guard_prompt`, escritas como frases
  diretas ("Do not add any text…", "Keep the original framing…").

## Prompts v2 (dez/2026) e teste com a própria FLUX

A v1 supunha que havia pessoa na foto ("transform the setting around the person"). Numa foto
da sala sem ninguém, a FLUX inventou uma pessoa e trocou a sala. A v2
(`20261215140000_atalhos_ia_prompts_v2.sql`) segue o guia de edição da BFL: começa pelo que
muda, diz que é a única mudança e lista o que fica igual, sem citar pessoa nos atalhos que
servem para qualquer foto.

- `requires_subject` (person, pet, person_or_pet, object, room, drawing): antes de cobrar, o
  servidor olha a foto com gpt-4o-mini e recusa com mensagem clara se faltar o necessário
  (`_shared/atalho_subject.ts`). Se a checagem falhar, deixa passar.
- Não citar óculos, barba etc. na lista do que fica igual: a FLUX acrescentava óculos em quem
  não usa. Os atalhos de pessoa dizem "Add nothing to the face".
- Super-herói, astronauta e fantasias: pedir roupa sem emblema, bandeira ou logo (a FLUX punha
  o símbolo do Superman e a bandeira dos EUA).
- Os 97 atalhos foram rodados em 25 fotos de "antes" geradas pela FLUX e revisados um a um;
  os que falharam (Papai Noel vestindo os pais, remover sem remover, caricatura com gente a
  mais, desenho que não virava foto, raio-x com engrenagens) foram reescritos e testados de
  novo. Esses pares viraram os exemplos dos cards (`20261215150000_atalhos_ia_exemplos.sql`).

## Como os prompts foram escritos (docs.bfl.ai)

- Uma instrução direta do que muda, seguida de uma lista explícita do que fica igual: rosto,
  traços, tom de pele, idade, expressão, cabelo, roupa, pose, tamanho e posição.
- Luz e perspectiva do que é novo acompanham a foto original, para não parecer recorte colado.
- Várias fotos: as pessoas são citadas como "image 1, image 2…", e o prompt diz para não misturar
  rostos nem duplicar pessoas.
- Estilos (animação, anime) pedem para "não copiar personagem existente", e o super-herói não tem
  emblema, para não usar marca de terceiros.

## Riscos conhecidos

| Risco | O que foi feito / o que falta |
|---|---|
| Rosto muda (identidade) | Cada prompt lista o que fica igual; sem reescrita por GPT; `disable_pup`. Falta testar com fotos reais de alunos. |
| Texto, marca d'água ou moldura inventados | `guard_prompt` em todos. O cartão de Natal só pode ter "Feliz Natal". |
| Corte, zoom ou proporção diferente | A saída usa a proporção da foto; o prompt pede para manter o enquadramento. |
| Crianças | Os atalhos não pedem nada sensível. "Realçar beleza" é retoque leve e não muda o formato do rosto. A BFL pode moderar fotos com menores de forma imprevisível; nesse caso a edição falha e os créditos voltam. |
| Filtro de conteúdo (Request/Content Moderated) | O fluxo de falha que já existe devolve os créditos. A mensagem para o usuário é a de falha genérica. |
| Várias pessoas na foto | Os prompts dizem "the person (or people)" e "every person". Fotos em grupo grande podem perder detalhe nos rostos pequenos. |
| Foto antiga com pouca resolução | O app manda até 1,5 MP. A restauração pede 2 MP de saída, mas a FLUX.2 pode "inventar" detalhes de rosto quando a foto é muito pequena. |
| Montagem | Precisa de 2 a 4 fotos com rosto visível. Mais fotos deixam cada rosto com menos fidelidade e custam mais. |
| Detalhe livre ("na neve") | O texto é traduzido por gpt-4o-mini (se falhar, vai em português, que a FLUX.2 entende). Limite de 300 caracteres. O texto não sobrescreve as proteções de rosto. |
| Falha ou fila cheia | O mesmo fluxo de `editar-imagem-flux`: limite de 5 tarefas por hora, reserva de créditos devolvida em erro, `client_request_id` evita duplicar. |
| Exemplos | Os 6 cards do Fabiano usam recortes do mockup dele (baixa resolução). Os outros mostram emoji. Faltam as fotos originais. |
| Texto na imagem | A FLUX.2 escreve bem frases curtas; textos longos podem sair com erro de letra. A dica pede frase curta. |
| Mudar ângulo / vista explodida | O modelo inventa o que não aparecia na foto (o outro lado, as peças de dentro). É plausível, não é real. |
| Envelhecer / rejuvenescer | Mudam o rosto de propósito; podem perder semelhança. Rejuvenescer não vai abaixo de 18 anos. |

## Prompts v3: rosto igual ao da foto

Migração `20261216120000_atalhos_ia_rosto_v3.sql` (48 presets com gente). Nos exemplos
da v2, cabelo, maquiagem, super-herói e formatura saíam com um rosto "parecido".
Mudanças:

- O rosto vem **primeiro** no prompt e por partes (formato, olhos, nariz, lábios,
  sobrancelhas, pele, idade, expressão). A FLUX.2 dá mais peso ao começo do prompt.
- Enquadramento, distância da câmera e luz do rosto ficam travados: reenquadrar ou pedir
  "luz de estúdio/dramática" faz o modelo redesenhar o rosto.
- Chapéus e coroas ficam "acima da testa", sem cobrir olhos e sobrancelhas.
- Estilos (anime, chibi, massinha…) pedem a semelhança mais forte que o estilo permitir.
- O guard ganhou "Faces are not redrawn, slimmed, smoothed or beautified".

Próximo passo possível: mandar um recorte do rosto (MediaPipe, já no app) como imagem de
referência extra para a FLUX, para ela ver o rosto em alta resolução.

### Recorte do rosto como referência (implementado)

Teste com fotos de 1,5 MP, mesmo seed (`docs/testes-rosto/recorte-*.jpg`): FLUX.2 [pro],
[pro] com o rosto em close como segunda imagem e FLUX.2 [max]. O recorte manteve melhor
formato do rosto, nariz, tom de pele e sardas. A [max] não foi melhor e clareou a pele.

- App: `FaceRefCrops` (MediaPipe) recorta até 3 rostos da foto reduzida e sobe em
  `edit-inputs/<user>/inputs/*-rosto.jpg`. Só com uma foto; rosto pequeno fica de fora.
- Servidor (`editar-imagem-atalho`): `face_ref_paths` só é usado se o atalho tiver
  `model_params.face_refs = true` (migração `20261216130000`, 40 atalhos realistas).
  Os recortes entram como image 2, 3… e o prompt diz que são só referência
  (`faceRefPhrase`).
- Ficam sem recorte: estilos (anime, chibi…), envelhecer/rejuvenescer, preto e branco,
  restaurar, colorir e atalhos com várias fotos.

## Cor desbotada e óculos sumindo (dez/2026)

- **Saturação:** medindo as 14 últimas edições (só nas áreas que não deviam mudar), o resultado da FLUX.2 [pro] saía 10–25% menos saturado que a foto enviada. A foto enviada já é sRGB sem perfil de cor, então o problema não é conversão de cor no app: é a FLUX. Agora todo prompt (atalhos e pedido livre) pede as mesmas cores, saturação, contraste, brilho e balanço de branco nas partes que a edição não muda. Atalhos que mudam a cor de propósito (pop-art, noite, preto-e-branco…) ficam de fora — lista em `supabase/functions/_shared/fidelity_prompt.ts`.
- **Óculos:** a FLUX reage à palavra "glasses", não à negação. "no glasses ... that are not in the photo" (em 19 prompts) tirava óculos de quem usava; a frase "quem usa óculos mantém os mesmos óculos" colocou óculos num casal que não usava. Solução: nenhum prompt fala em óculos (só o atalho Óculos e quando a pessoa pede); a proteção virou "Add nothing to the face that is not already in the photo, and remove nothing from it." (migration 20261217120000).
