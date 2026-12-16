"""Gera assets/animations/editai_fabiano_ia.json (mascote do Editaí: rapaz de óculos e barba editando uma foto).

Uso: python3 tool/lottie/gerar_mascote.py assets/animations/editai_fabiano_ia.json
"""
import json, math, sys

W, H, FR, OP = 480, 420, 30, 120

def hexc(h, a=1.0):
    h = h.lstrip('#')
    return [int(h[i:i+2], 16) / 255 for i in (0, 2, 4)] + [a]

def st(v):
    return {"a": 0, "k": v}

def kf(frames, spatial=False):
    """frames: [(t, value)], value escalar ou lista. Ease in/out."""
    out = []
    for idx, (t, v) in enumerate(frames):
        vv = v if isinstance(v, list) else [v]
        k = {"t": t, "s": vv}
        if idx < len(frames) - 1:
            n = len(vv)
            if spatial:
                k["i"] = {"x": 0.58, "y": 1}
                k["o"] = {"x": 0.42, "y": 0}
            else:
                k["i"] = {"x": [0.58] * n, "y": [1] * n}
                k["o"] = {"x": [0.42] * n, "y": [0] * n}
        out.append(k)
    return {"a": 1, "k": out}

def tr(p=(0, 0), a=(0, 0), s=(100, 100), r=0, o=100):
    return {"ty": "tr", "p": st(list(p)), "a": st(list(a)), "s": st(list(s)),
            "r": st(r), "o": st(o), "sk": st(0), "sa": st(0)}

def fill(c, o=100):
    return {"ty": "fl", "c": st(hexc(c)), "o": st(o), "r": 1}

def stroke(c, w, o=100):
    return {"ty": "st", "c": st(hexc(c)), "o": st(o), "w": st(w), "lc": 2, "lj": 2}

def lgrad(c1, c2, s, e, op=None):
    a, b = hexc(c1), hexc(c2)
    return {"ty": "gf", "o": st(100), "r": 1, "t": 1, "s": st(list(s)), "e": st(list(e)),
            "g": {"p": 2, "k": st([0, a[0], a[1], a[2], 1, b[0], b[1], b[2]])}}

def rgrad(c, center, radius, a0=0.55):
    x = hexc(c)
    return {"ty": "gf", "o": st(100), "r": 1, "t": 2, "s": st(list(center)),
            "e": st([center[0] + radius, center[1]]), "h": st(0), "a": st(0),
            "g": {"p": 2, "k": st([0, x[0], x[1], x[2], 1, x[0], x[1], x[2], 0, a0, 1, 0])}}

def ell(c, s):
    return {"ty": "el", "p": st(list(c)), "s": st(list(s)), "d": 1}

def rect(c, s, r):
    return {"ty": "rc", "p": st(list(c)), "s": st(list(s)), "r": st(r), "d": 1}

def path_raw(v, i=None, o=None, closed=True):
    n = len(v)
    return {"i": i or [[0, 0]] * n, "o": o or [[0, 0]] * n, "v": [list(p) for p in v], "c": closed}

def smooth(points, k=1.0, closed=True):
    n = len(points)
    ins, outs = [], []
    for j in range(n):
        if closed:
            p0, p2 = points[(j - 1) % n], points[(j + 1) % n]
        else:
            p0 = points[max(j - 1, 0)]
            p2 = points[min(j + 1, n - 1)]
        tx, ty = (p2[0] - p0[0]) / 6 * k, (p2[1] - p0[1]) / 6 * k
        outs.append([tx, ty]); ins.append([-tx, -ty])
    if not closed:
        ins[0] = [0, 0]; outs[-1] = [0, 0]
    return path_raw(points, ins, outs, closed)

def sh(pathdict):
    return {"ty": "sh", "ks": st(pathdict)}

def grp(name, items, t=None):
    return {"ty": "gr", "nm": name, "it": items + [t or tr()]}

def star_path(cx, cy, s, inner=0.26):
    v = []
    for j in range(8):
        ang = -math.pi / 2 + j * math.pi / 4
        rr = s if j % 2 == 0 else s * inner
        v.append([cx + rr * math.cos(ang), cy + rr * math.sin(ang)])
    return path_raw(v)

layers = []

def layer(name, shapes, pivot=(0, 0), parent=None, p=None, r=None, s=None, o=None, masks=None, ty=4):
    L = {"ddd": 0, "ind": len(layers) + 1, "ty": ty, "nm": name, "sr": 1,
         "ks": {"o": o or st(100), "r": r or st(0),
                "p": p or st([pivot[0], pivot[1], 0]),
                "a": st([pivot[0], pivot[1], 0]),
                "s": s or st([100, 100, 100])},
         "ao": 0, "ip": 0, "op": OP, "st": 0, "bm": 0}
    if ty == 4:
        L["shapes"] = shapes
    if parent:
        L["parent"] = parent
    if masks:
        L["hasMask"] = True
        L["masksProperties"] = masks
    layers.append(L)
    return L["ind"]

# ---------------------------------------------------------------- cores
NAVY = "#0B1F3F"
BLUE = "#168BFF"
SKIN, SKIN_D = "#F4C7A4", "#E2A783"
HAIR, BEARD, BEARD_D = "#3A2A22", "#4B3429", "#3A2820"
FRAME = "#13233F"

# ------------------------------------------------- mascote (null que balança)
# Inserido primeiro como índice, mas a ordem de desenho é a da lista: montamos
# a lista de trás para a frente no fim.
draw = []  # (nome, func) em ordem de cima para baixo

# Os layers precisam de índices conhecidos para parenting: criamos o null antes.
BOB = layer("Mascote", [], ty=3,
            p=kf([(0, [0, 0, 0]), (30, [0, -7, 0]), (60, [0, 0, 0]), (90, [0, -7, 0]), (120, [0, 0, 0])]))
layers[-1]["ks"]["a"] = st([0, 0, 0])

HEAD_PIVOT = (200, 222)
HEAD = layer("Cabeça base", [], pivot=HEAD_PIVOT, parent=BOB,
             r=kf([(0, -2.5), (60, 3), (120, -2.5)]))

# ------------------------------------------------------------- brilhos
def sparkle_layer(name, cx, cy, size, t0, dur=26, color="#FFFFFF", loop2=False):
    times = [t0, t0 + dur // 2, t0 + dur]
    def sc(t_list):
        fr = []
        for (a, b, c) in t_list:
            fr += [(a, [0, 0, 100]), (b, [100, 100, 100]), (c, [0, 0, 100])]
        return fr
    tl = [tuple(times)]
    if loop2:
        tl.append(tuple(t + 60 for t in times))
    frames = sc(tl)
    if frames[0][0] > 0:
        frames = [(0, [0, 0, 100])] + frames
    if frames[-1][0] < OP:
        frames.append((OP, [0, 0, 100]))
    shapes = [grp("estrela", [sh(star_path(cx, cy, size)), fill(color)]),
              grp("brilho", [ell((cx, cy), (size * 1.3, size * 1.3)), fill(color, 25)])]
    return layer(name, shapes, pivot=(cx, cy), s=kf(frames),
                 r=kf([(0, 0), (OP, 90)]))

# ---------------------------------------------------- foto sendo editada
CARD_C = (368, 196)
CARD = layer("Cartão foto (null)", [], ty=3,
             p=kf([(0, [0, 0, 0]), (60, [0, -8, 0]), (120, [0, 0, 0])]))
layers[-1]["ks"]["a"] = st([0, 0, 0])

px, py, pw, ph = CARD_C[0], CARD_C[1] - 10, 124, 80
left, right_, top, bottom = px - pw / 2, px + pw / 2, py - ph / 2, py + ph / 2

def photo_shapes(pal):
    sky = rect((px, py), (pw, ph), 9)
    return [
        grp("chão", [rect((px, bottom - 7), (pw, 14), 7), fill(pal["ground"])]),
        grp("monte frente", [sh(smooth([(left + 30, bottom), (left + 72, top + 18), (left + 86, top + 14), (right_, bottom - 6), (right_, bottom)], 0.3)), fill(pal["m2"])]),
        grp("neve", [sh(path_raw([(left + 72, top + 18), (left + 86, top + 14), (left + 98, top + 26), (left + 86, top + 24), (left + 78, top + 30)])), fill(pal["snow"])]),
        grp("monte trás", [sh(smooth([(left, bottom), (left, bottom - 10), (left + 36, top + 30), (left + 48, top + 28), (left + 84, bottom)], 0.3)), fill(pal["m1"])]),
        grp("sol", [ell((right_ - 26, top + 20), (20, 20)), fill(pal["sun"])]),
        grp("sol brilho", [ell((right_ - 26, top + 20), (34, 34)), fill(pal["sun"], 30)]),
        grp("céu", [sky, lgrad(pal["sky1"], pal["sky2"], (px, top), (px, bottom))]),
    ]

GRAY = dict(ground="#AEB5BF", m1="#8C95A1", m2="#737D8A", snow="#D9DDE2", sun="#E6E8EB", sky1="#C3C9D2", sky2="#DCE0E6")
COLOR = dict(ground="#6CCB6A", m1="#3FA97C", m2="#258A63", snow="#FFFFFF", sun="#FFD54A", sky1="#4FB3FF", sky2="#BDE7FF")

# máscara que revela a versão colorida da esquerda para a direita
def mask_rect(x_right):
    return path_raw([(left - 2, top - 2), (x_right, top - 2), (x_right, bottom + 2), (left - 2, bottom + 2)])

def mask_kf():
    seq = [(0, left - 2), (18, left - 2), (68, right_ + 2), (OP, right_ + 2)]
    out = []
    for idx, (t, x) in enumerate(seq):
        k = {"t": t, "s": [mask_rect(x)]}
        if idx < len(seq) - 1:
            k["i"] = {"x": 0.55, "y": 1}; k["o"] = {"x": 0.45, "y": 0}
        out.append(k)
    return {"a": 1, "k": out}

SCAN_X = kf([(0, [left, py, 0]), (18, [left, py, 0]), (68, [right_, py, 0]), (OP, [right_, py, 0])], spatial=True)

# ----------------------------------------------------- ordem de desenho
# (os layers criados acima já ocupam índices; agora criamos os visíveis)

# brilhos (em cima de tudo)
sparkle_layer("Brilho 1", 300, 128, 11, 70, color="#FFFFFF")
sparkle_layer("Brilho 2", 444, 132, 14, 78, color="#BFE3FF")
sparkle_layer("Brilho 3", 452, 262, 9, 88, color="#FFFFFF")
sparkle_layer("Brilho 4", 112, 96, 10, 8, color="#BFE3FF", loop2=True)
sparkle_layer("Brilho 5", 92, 250, 7, 36, color="#FFFFFF", loop2=True)

# partículas subindo
for j, (x, t0, sz) in enumerate([(130, 0, 6), (280, 30, 5), (420, 60, 6), (70, 90, 4), (330, 15, 4)]):
    y0, y1 = 360, 230
    def pos_frames(t0=t0, x=x):
        a = t0 % OP
        fr = []
        # sobe durante 60 frames a partir de t0 (com volta)
        pts = [(a, y0), (a + 60, y1)]
        out = []
        for (t, y) in pts:
            out.append((t % OP if t != OP else OP, y))
        return out
    a = t0 % OP
    if a + 60 <= OP:
        pf = [(0, [x, y0, 0]), (a, [x, y0, 0]), (a + 60, [x, y1, 0]), (OP, [x, y1, 0])] if a > 0 else [(0, [x, y0, 0]), (60, [x, y1, 0]), (OP, [x, y1, 0])]
        of = [(0, 0), (a, 0), (a + 10, 70), (a + 50, 70), (a + 60, 0), (OP, 0)] if a > 0 else [(0, 0), (10, 70), (50, 70), (60, 0), (OP, 0)]
    else:
        b = a + 60 - OP
        mid = y0 + (y1 - y0) * (OP - a) / 60
        pf = [(0, [x, mid, 0]), (b, [x, y1, 0]), (a, [x, y0, 0]), (OP, [x, mid, 0])]
        of = [(0, 70), (max(b - 10, 1), 70), (b, 0), (a, 0), (min(a + 10, OP - 1), 70), (OP, 70)]
    layer(f"Partícula {j}", [grp("p", [ell((0, 0), (sz, sz)), fill("#8FD0FF")])],
          p=kf(pf, spatial=True), o=kf(of))
    layers[-1]["ks"]["a"] = st([0, 0, 0])

# braço direito com a varinha (na frente do cartão)
SH_R = (252, 252)
wand_tip = (360, 230)
arm_r = [
    grp("ponta brilho", [ell(wand_tip, (26, 26)), fill("#FFE27A", 35)]),
    grp("ponta estrela", [sh(star_path(wand_tip[0], wand_tip[1], 12, 0.32)), fill("#FFD54A")]),
    grp("varinha", [sh(path_raw([(318, 250), wand_tip], closed=False)), stroke("#FFFFFF", 6)]),
    grp("mão", [ell((316, 252), (30, 30)), fill(SKIN)]),
    grp("punho", [rect((296, 252), (14, 28), 6), fill("#E9F4FF")]),
    grp("braço", [rect((272, 252), (52, 28), 14), lgrad("#2E9BFF", "#1273E6", (272, 238), (272, 266))]),
]
layer("Braço direito", arm_r, pivot=SH_R, parent=BOB,
      r=kf([(0, -16), (12, -30), (24, -8), (36, -28), (48, -6), (60, -26), (76, -14), (96, -22), (120, -16)]))

# cartão da foto
SCAN = layer("Linha de leitura", [
    grp("linha", [rect((0, 0), (5, ph), 2.5), fill("#FFFFFF", 95)]),
    grp("brilho", [rect((0, 0), (22, ph), 11), fill("#BFE3FF", 35)]),
], parent=CARD, p=SCAN_X,
    o=kf([(0, 0), (16, 0), (20, 100), (64, 100), (70, 0), (OP, 0)]))
layers[-1]["ks"]["a"] = st([0, 0, 0])

layer("Foto colorida", photo_shapes(COLOR), parent=CARD,
      masks=[{"inv": False, "mode": "a", "pt": mask_kf(), "o": st(100), "x": st(0), "nm": "Revelar"}],
      o=kf([(0, 100), (104, 100), (118, 0), (OP, 0)]))
layer("Foto cinza", photo_shapes(GRAY), parent=CARD)
cx, cy = CARD_C
layer("Cartão", [
    grp("selo IA", [rect((right_ - 16, cy + 42), (30, 12), 6), fill(BLUE)]),
    grp("legenda 2", [rect((left + 26, cy + 49), (52, 6), 3), fill("#D4DCE8")]),
    grp("legenda 1", [rect((left + 36, cy + 39), (72, 7), 3.5), fill("#C2CCDA")]),
    grp("cartão", [rect((cx, cy), (140, 124), 16), fill("#FFFFFF")]),
    grp("sombra", [rect((cx + 6, cy + 10), (140, 124), 16), fill("#020B1C", 35)]),
], parent=CARD)

# --------------------------------------------------------------- cabeça
HC = (200, 150)
# óculos e sobrancelhas (na frente dos olhos)
layer("Óculos", [
    grp("sobrancelha d", [sh(smooth([(210, 117), (226, 111), (242, 119), (241, 124), (226, 117), (211, 122)], 0.6)), fill(HAIR)]),
    grp("sobrancelha e", [sh(smooth([(190, 117), (174, 111), (158, 119), (159, 124), (174, 117), (189, 122)], 0.6)), fill(HAIR)]),
    grp("reflexo d", [sh(path_raw([(214, 140), (220, 134)], closed=False)), stroke("#FFFFFF", 3, 80)]),
    grp("reflexo e", [sh(path_raw([(166, 140), (172, 134)], closed=False)), stroke("#FFFFFF", 3, 80)]),
    grp("ponte", [sh(smooth([(197, 148), (200, 144), (203, 148)], 1, closed=False)), stroke(FRAME, 4.5)]),
    grp("haste d", [sh(path_raw([(247, 146), (266, 142)], closed=False)), stroke(FRAME, 4.5)]),
    grp("haste e", [sh(path_raw([(153, 146), (134, 142)], closed=False)), stroke(FRAME, 4.5)]),
    grp("aro d", [ell((224, 150), (46, 42)), stroke(FRAME, 5), fill("#BFE3FF", 22)]),
    grp("aro e", [ell((176, 150), (46, 42)), stroke(FRAME, 5), fill("#BFE3FF", 22)]),
], pivot=HEAD_PIVOT, parent=HEAD)

blink = [(0, [100, 100, 100]), (44, [100, 100, 100]), (47, [100, 8, 100]), (50, [100, 100, 100]),
         (96, [100, 100, 100]), (99, [100, 8, 100]), (102, [100, 100, 100]), (OP, [100, 100, 100])]
layer("Olhos", [
    grp("luz d", [ell((227, 147), (4, 4)), fill("#FFFFFF")]),
    grp("luz e", [ell((179, 147), (4, 4)), fill("#FFFFFF")]),
    grp("olho d", [ell((224, 151), (11, 13)), fill("#22170F")]),
    grp("olho e", [ell((176, 151), (11, 13)), fill("#22170F")]),
], pivot=(200, 151), parent=HEAD, s=kf(blink),
    p=st([200, 151, 0]))
# o pivô dos olhos é relativo ao layer pai (cabeça), que usa coords da composição
layers[-1]["ks"]["p"] = st([200, 151, 0])

layer("Rosto", [
    grp("língua", [ell((200, 202), (12, 5)), fill("#E07B7B")]),
    grp("boca", [sh(smooth([(184, 190), (200, 192), (216, 190), (210, 202), (200, 206), (190, 202)], 0.7)), fill("#5E2323")]),
    grp("dentes", [rect((200, 192.5), (22, 4), 2), fill("#FFFFFF")]),
    grp("bigode", [sh(smooth([(174, 186), (186, 177), (200, 181), (214, 177), (226, 186), (213, 186), (200, 184), (187, 186)], 0.7)), fill(BEARD_D)]),
    grp("nariz", [ell((200, 168), (18, 14)), fill(SKIN_D)]),
    grp("barba", [sh(smooth([(133, 146), (137, 182), (152, 210), (175, 228), (200, 234), (225, 228), (248, 210), (263, 182), (267, 146),
                              (259, 160), (248, 180), (228, 184), (200, 180), (172, 184), (152, 180), (141, 160)], 0.9)), fill(BEARD)]),
    grp("bochecha d", [ell((242, 170), (22, 12)), fill("#FF8C8C", 30)]),
    grp("bochecha e", [ell((158, 170), (22, 12)), fill("#FF8C8C", 30)]),
    grp("cabelo", [sh(smooth([(131, 148), (130, 116), (146, 90), (172, 75), (200, 71), (230, 74), (256, 88), (271, 114), (269, 148),
                               (262, 128), (248, 114), (226, 114), (206, 104), (186, 112), (162, 112), (146, 122), (138, 134)], 1.0)), fill(HAIR)]),
    grp("rosto", [ell(HC, (140, 144)), fill(SKIN)]),
    grp("orelha d", [ell((268, 158), (16, 20)), fill(SKIN_D)]),
    grp("orelha d2", [ell((270, 158), (26, 32)), fill(SKIN)]),
    grp("orelha e", [ell((132, 158), (16, 20)), fill(SKIN_D)]),
    grp("orelha e2", [ell((130, 158), (26, 32)), fill(SKIN)]),
], pivot=HEAD_PIVOT, parent=HEAD)

# ---------------------------------------------------------------- corpo
layer("Corpo", [
    grp("estrela peito", [sh(star_path(200, 292, 13, 0.3)), fill("#FFFFFF")]),
    grp("cordão d", [sh(path_raw([(212, 246), (214, 270)], closed=False)), stroke("#FFFFFF", 4)]),
    grp("cordão e", [sh(path_raw([(188, 246), (186, 270)], closed=False)), stroke("#FFFFFF", 4)]),
    grp("pescoço", [rect((200, 228), (36, 26), 10), fill(SKIN_D)]),
    grp("capuz", [ell((200, 240), (104, 34)), fill("#0F5FD0")]),
    grp("bolso", [rect((200, 318), (70, 22), 10), fill("#0F66DC", 70)]),
    grp("moletom", [rect((200, 292), (132, 112), 46), lgrad("#36A3FF", "#0D5BD3", (200, 236), (200, 348))]),
    grp("tênis d", [ell((222, 366), (36, 16)), fill("#F4F8FF")]),
    grp("tênis e", [ell((178, 366), (36, 16)), fill("#F4F8FF")]),
    grp("perna d", [rect((218, 350), (24, 26), 8), fill("#1C3A6B")]),
    grp("perna e", [rect((182, 350), (24, 26), 8), fill("#1C3A6B")]),
], parent=BOB)

# braço esquerdo (atrás do corpo, acenando de leve)
SH_L = (150, 254)
layer("Braço esquerdo", [
    grp("mão", [ell((128, 314), (28, 28)), fill(SKIN)]),
    grp("braço", [sh(smooth([(144, 246), (156, 260), (140, 304), (124, 304), (130, 262)], 0.8)), lgrad("#2E9BFF", "#1273E6", (140, 246), (140, 304))]),
], pivot=SH_L, parent=BOB, r=kf([(0, 4), (60, -6), (120, 4)]))
# o braço esquerdo precisa ficar ATRÁS do corpo: movido na ordem abaixo.

# sombra no chão e halo
layer("Sombra", [grp("sombra", [ell((200, 378), (130, 16)), fill("#000814", 45)])],
      pivot=(200, 378), s=kf([(0, [100, 100, 100]), (30, [88, 88, 100]), (60, [100, 100, 100]), (90, [88, 88, 100]), (120, [100, 100, 100])]))
layer("Halo", [
    grp("anel", [ell((200, 214), (300, 300)), stroke("#4FB3FF", 2, 25)]),
    grp("halo", [ell((200, 214), (360, 360)), rgrad("#2F8CFF", (200, 214), 180, 0.55)]),
], pivot=(200, 214), s=kf([(0, [96, 96, 100]), (60, [104, 104, 100]), (120, [96, 96, 100])]))

ROOT = layer("Cena", [], ty=3)
layers[-1]["ks"]["a"] = st([240, 210, 0])
layers[-1]["ks"]["p"] = st([212, 214, 0])
layers[-1]["ks"]["s"] = st([108, 108, 100])
for L in layers:
    if L["nm"] != "Cena" and "parent" not in L:
        L["parent"] = ROOT

# --------------------------------------------- ordem final de desenho
# Lottie desenha o 1º layer da lista por cima. Nulls não aparecem.
by_name = {L["nm"]: L for L in layers}
order = ["Cena", "Mascote", "Cartão foto (null)", "Cabeça base",
         "Brilho 1", "Brilho 2", "Brilho 3", "Brilho 4", "Brilho 5",
         "Partícula 0", "Partícula 1", "Partícula 2", "Partícula 3", "Partícula 4",
         "Braço direito",
         "Óculos", "Olhos", "Rosto",
         "Corpo", "Braço esquerdo",
         "Linha de leitura", "Foto colorida", "Foto cinza", "Cartão",
         "Sombra", "Halo"]
assert set(order) == set(by_name), set(by_name) ^ set(order)
final = [by_name[n] for n in order]
# Cabeça base é um layer vazio só para girar: vira null.
by_name["Cabeça base"]["ty"] = 3
by_name["Cabeça base"].pop("shapes", None)

doc = {"v": "5.9.0", "fr": FR, "ip": 0, "op": OP, "w": W, "h": H, "nm": "Editaí — mascote editando",
       "ddd": 0, "assets": [], "layers": final}
json.dump(doc, open(sys.argv[1], "w"), separators=(",", ":"))
print("ok", len(final), "layers")
