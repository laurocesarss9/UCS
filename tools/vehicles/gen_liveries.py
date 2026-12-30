#!/usr/bin/env python3
"""Artes dos veículos de UCS: Rio Underworld — faixas, letreiros, brasão e placas (todos fictícios).

Cada arte é um atlas quadrado, lido por shaders/vehicle.gdshaderinc:
  - em cima, a lateral direita (frente do carro à direita da imagem);
  - no meio, a lateral esquerda (frente à esquerda);
  - embaixo à esquerda, capô e teto vistos de cima; embaixo à direita, a traseira;
  - nos ônibus ("front" em modelos.json), o teto fica mais curto e, entre ele e a traseira, vai a frente.
O que não tem tinta fica transparente: ali aparece a cor do carro.

Os letreiros dos ônibus (letreiros.png) têm uma fileira por linha de data/world/onibus.json (até 8) e, embaixo,
32 números de ordem.

As placas (placas.png) usam um formato que não existe no Brasil (duas letras, dois números, duas letras, um número); o
que está escrito em cada uma vai para data/vehicles/placas.json, para o rádio e a interface dizerem o mesmo.

Uso:  python3 tools/vehicles/gen_liveries.py            (gera tudo em assets/vehicles/)
      python3 tools/vehicles/gen_liveries.py viatura    (gera só as indicadas)
"""
import json
import os
import random
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
OUT = os.path.join(ROOT, "assets", "vehicles")
FONTS = os.path.join(ROOT, "assets", "fonts")
MODELS = json.load(open(os.path.join(ROOT, "data", "vehicles", "modelos.json"), encoding="utf-8"))
LINES = os.path.join(ROOT, "data", "world", "onibus.json")
PLATES = os.path.join(ROOT, "data", "vehicles", "placas.json")
SIZE = 2048
SS = 2                      # desenha no dobro e reduz: borda lisa
SIDE = 0.34                 # fração da altura do atlas de cada lateral
TOP = 0.68                  # fração da largura para o capô e o teto
SPLIT = 0.36                # e onde o teto acaba quando a frente também tem arte

NAVY = (16, 42, 104)
ORANGE = (240, 138, 16)
WHITE = (246, 246, 244)
RED = (206, 38, 30)
GREEN = (22, 122, 92)


def font(size, name="BarlowCondensed-Bold.woff2"):
    return ImageFont.truetype(os.path.join(FONTS, name), size)


class Region:
    """Pedaço do atlas medido em metros: (u, v) = distância a partir do canto de cima, à esquerda."""

    def __init__(self, img, box, width_m, height_m, y_top):
        self.img = img
        self.x0, self.y0, self.x1, self.y1 = box
        self.sx = (self.x1 - self.x0) / width_m
        self.sy = (self.y1 - self.y0) / height_m
        self.w = width_m
        self.y_top = y_top              # altura (m) do topo da região
        self.mirror = False

    def px(self, u, y):
        if self.mirror:
            u = self.w - u
        return (self.x0 + u * self.sx, self.y0 + (self.y_top - y) * self.sy)

    def poly(self, pts, col):
        ImageDraw.Draw(self.img).polygon([self.px(*p) for p in pts], fill=col + (255,))

    def line(self, pts, col, width):
        d = ImageDraw.Draw(self.img)
        p = [self.px(*q) for q in pts]
        w = int(width * self.sy)
        d.line(p, fill=col + (255,), width=w, joint="curve")
        for q in (p[0], p[-1]):
            d.ellipse([q[0] - w / 2, q[1] - w / 2, q[0] + w / 2, q[1] + w / 2], fill=col + (255,))

    def disc(self, u, y, r, col):
        x, z = self.px(u, y)
        ImageDraw.Draw(self.img).ellipse([x - r * self.sx, z - r * self.sy, x + r * self.sx, z + r * self.sy], fill=col + (255,))

    def text(self, s, u, y, h, col, width=None, turn=0, flip=False, slant=0.0, track=0.0):
        """Texto centrado em (u, y), com letras de altura `h` metros. `width` força a largura."""
        t = word(s, col, slant, track)
        tw = t.width / t.height * h if width is None else width
        w_px, h_px = tw * self.sx, h * self.sy
        if turn in (90, 270):
            w_px, h_px = tw * self.sy, h * self.sx
        t = t.resize((max(int(w_px), 1), max(int(h_px), 1)), Image.LANCZOS)
        if flip:
            t = t.transpose(Image.FLIP_LEFT_RIGHT)
        if turn:
            t = t.rotate(-turn, expand=True)
        x, z = self.px(u, y)
        self.img.alpha_composite(t, (int(x - t.width / 2), int(z - t.height / 2)))
        return tw


def word(s, col, slant=0.0, track=0.0):
    """Palavra recortada rente às letras, em alta resolução."""
    f = font(420)
    gap = int(420 * track)
    width = sum(f.getlength(c) for c in s) + gap * (len(s) - 1)
    img = Image.new("RGBA", (int(width) + 200, 700), col + (0,))
    d = ImageDraw.Draw(img)
    x = 100
    for c in s:
        d.text((x, 80), c, font=f, fill=col + (255,))
        x += f.getlength(c) + gap
    if slant:
        img = img.transform(img.size, Image.AFFINE, (1, slant, -slant * 350, 0, 1, 0), Image.BICUBIC)
    # a altura é medida pelas maiúsculas sem acento: o acento passa por cima
    box = img.getbbox()
    return img.crop(box)


def crest(size=900):
    """Brasão do Grupamento Carcará: escudo com a cabeça da ave de rapina (desenho próprio)."""
    img = Image.new("RGBA", (size, size), (255, 255, 255, 0))
    d = ImageDraw.Draw(img)
    k = size / 100.0

    def p(pts):
        return [(x * k, y * k) for x, y in pts]
    shield = [(50, 2), (90, 12), (90, 52), (82, 72), (50, 98), (18, 72), (10, 52), (10, 12)]
    inner = [(50, 8), (85, 16.5), (85, 51), (78, 69), (50, 91.5), (22, 69), (15, 51), (15, 16.5)]
    d.polygon(p(shield), fill=ORANGE + (255,))
    d.polygon(p(inner), fill=NAVY + (255,))
    # cabeça: penacho escuro, face clara e bico em gancho
    d.polygon(p([(24, 34), (38, 23), (58, 24), (66, 33), (60, 42), (46, 47), (40, 62), (30, 58), (24, 47)]), fill=WHITE + (255,))
    d.polygon(p([(20, 33), (35, 19), (60, 20), (68, 31), (52, 30), (36, 32), (25, 40)]), fill=(10, 18, 36, 255))
    d.polygon(p([(57, 32), (69, 31), (79, 37), (80, 49), (75, 53), (73, 45), (61, 43)]), fill=ORANGE + (255,))
    d.polygon(p([(72, 38), (79, 38.5), (80, 49), (75, 53), (74, 45)]), fill=(120, 60, 10, 255))
    d.ellipse([50 * k, 32.5 * k, 55 * k, 37.5 * k], fill=(12, 12, 14, 255))
    # asas em três faixas
    for i, y in enumerate((60, 68, 76)):
        w = 27 - i * 7
        d.polygon(p([(50 - w, y - 3), (50, y + 4), (50 + w, y - 3), (50 + w - 3, y + 2), (50, y + 9), (50 - w + 3, y + 2)]),
                  fill=(ORANGE if i == 1 else WHITE) + (255,))
    return img


def sheet(model, y0):
    """Atlas vazio e as quatro regiões, em metros."""
    form = MODELS[model]["form"]
    length, width = form["length"], form["width"]
    n = SIZE * SS
    base = Image.new("RGBA", (n, n), (255, 255, 255, 0))
    h = length * SIDE
    right = Region(base, (0, 0, n, n * SIDE), length, h, y0 + h)
    right.mirror = True
    left = Region(base, (0, n * SIDE, n, n * SIDE * 2), length, h, y0 + h)
    # capô e teto: u = distância da frente, y = distância do lado esquerdo do carro
    front = bool(MODELS[model]["livery"].get("front"))
    top = Region(base, (0, n * 0.68, n * (SPLIT if front else TOP), n), length, width, width)
    rear = Region(base, (n * TOP, n * 0.68, n, n), width, h, y0 + h)
    if front:
        return base, right, left, top, rear, Region(base, (n * SPLIT, n * 0.68, n * TOP, n), width, h, y0 + h)
    return base, right, left, top, rear


def curve(points, steps=60):
    """Curva suave que passa pelos pontos (Catmull-Rom)."""
    out = []
    pts = [points[0]] + list(points) + [points[-1]]
    for i in range(1, len(pts) - 2):
        p0, p1, p2, p3 = pts[i - 1], pts[i], pts[i + 1], pts[i + 2]
        for s in range(steps):
            t = s / steps
            out.append(tuple(0.5 * ((2 * b) + (-a + c) * t + (2 * a - 5 * b + 4 * c - e) * t * t + (-a + 3 * b - 3 * c + e) * t ** 3)
                             for a, b, c, e in zip(p0, p1, p2, p3)))
    out.append(points[-1])
    return out


def paste_crest(r, u, y, h):
    img = crest()
    img = img.resize((int(h * r.sx), int(h * r.sy)), Image.LANCZOS)
    x, z = r.px(u, y)
    r.img.alpha_composite(img, (int(x - img.width / 2), int(z - img.height / 2)))


def viatura():
    base, right, left, top, rear = sheet("viatura", 0.3)
    length, width = left.w, top.y_top
    upper = curve([(0.3, 0.845), (1.0, 0.9), (1.9, 0.955), (3.0, 0.995), (4.56, 1.015)])
    lower = curve([(0.3, 0.835), (1.0, 0.765), (1.7, 0.69), (2.6, 0.635), (3.5, 0.6), (4.56, 0.585)])
    for r in (right, left):
        r.poly(upper + lower[::-1], NAVY)
        stripe = [(u, y - 0.02) for u, y in lower]
        r.poly(stripe + [(u, y - 0.052 * min(1.0, u / 1.6)) for u, y in stripe][::-1], ORANGE)
        r.text("POLÍCIA", 2.72, 0.815, 0.2, WHITE, slant=0.12, track=0.02)
        r.text("C-07", 4.22, 0.7, 0.12, WHITE, track=0.02)
        paste_crest(r, 1.82, 0.83, 0.27)
    # capô: lido por quem está na frente; teto: número para quem vê de cima
    top.text("POLÍCIA", 0.86, width / 2, 0.21, NAVY, width=0.98, turn=90, track=0.02)
    top.text("C-07", 3.35, width / 2, 0.42, NAVY, width=0.95, turn=90)
    rear.poly([(0, 0.955), (width, 0.955), (width, 1.09), (0, 1.09)], NAVY)
    rear.poly([(0, 0.6), (width, 0.6), (width, 0.632), (0, 0.632)], ORANGE)
    rear.text("POLÍCIA", width / 2, 1.022, 0.1, WHITE, track=0.06)
    rear.text("GRUPAMENTO CARCARÁ", width / 2, 0.662, 0.05, NAVY, track=0.05)
    return base


def picape_policia():
    """Picape do Grupamento Carcará: a mesma faixa da viatura, esticada pela caçamba."""
    base, right, left, top, rear = sheet("picape_policia", 0.36)
    length, width = left.w, top.y_top
    upper = curve([(0.3, 0.9), (1.0, 0.965), (2.0, 1.02), (3.3, 1.045), (length, 1.055)])
    lower = curve([(0.3, 0.888), (1.0, 0.835), (1.8, 0.765), (2.7, 0.7), (3.6, 0.66), (length, 0.635)])
    for r in (right, left):
        r.poly(upper + lower[::-1], NAVY)
        stripe = [(u, y - 0.02) for u, y in lower]
        r.poly(stripe + [(u, y - 0.055 * min(1.0, u / 1.6)) for u, y in stripe][::-1], ORANGE)
        r.text("POLÍCIA", 2.77, 0.875, 0.2, WHITE, slant=0.12, track=0.02)
        r.text("C-21", 4.7, 0.86, 0.13, WHITE, track=0.02)
        paste_crest(r, 1.86, 0.895, 0.27)
    # capô: lido por quem está na frente; teto: número para quem vê de cima
    top.text("POLÍCIA", 0.86, width / 2, 0.21, NAVY, width=1.0, turn=90, track=0.02)
    top.text("C-21", 2.98, width / 2, 0.4, NAVY, width=0.95, turn=90)
    rear.poly([(0, 0.93), (width, 0.93), (width, 1.09), (0, 1.09)], NAVY)
    rear.poly([(0, 0.9), (width, 0.9), (width, 0.917), (0, 0.917)], ORANGE)
    rear.text("POLÍCIA", width / 2, 1.0, 0.1, WHITE, track=0.06)
    rear.text("GRUPAMENTO CARCARÁ", width / 2, 0.79, 0.055, NAVY, track=0.05)
    return base


def taxi():
    base, right, left, top, rear = sheet("taxi", 0.2)
    blue = (24, 62, 150)
    width = top.y_top
    for r, code in ((right, "04126"), (left, "04126")):
        r.poly(curve([(0.35, 0.655), (1.4, 0.725), (3.0, 0.76), (4.4, 0.765)]) + curve([(0.35, 0.585), (1.4, 0.6), (3.0, 0.61), (4.4, 0.615)])[::-1], blue)
        r.text("TÁXI", 2.0, 0.665, 0.105, (247, 205, 60), track=0.06)
        r.text(code, 2.86, 0.683, 0.09, (247, 205, 60), track=0.04)
    top.text("TÁXI", 0.72, width / 2, 0.16, blue, width=0.4, turn=90)
    rear.text("04126", width / 2 + 0.46, 0.845, 0.06, blue, track=0.04)
    return base


def ambulancia():
    base, right, left, top, rear = sheet("ambulancia", 0.5)
    width = top.y_top
    for r in (right, left):
        r.poly([(0.45, 0.8), (1.2, 0.93), (5.5, 0.93), (5.5, 0.74), (1.2, 0.74), (0.45, 0.76)], RED)
        r.poly([(1.2, 0.7), (5.5, 0.7), (5.5, 0.67), (1.2, 0.67)], GREEN)
        r.text("RESGATE", 3.92, 1.62, 0.3, RED, slant=0.1, track=0.03)
        r.text("ATENDIMENTO DE URGÊNCIA", 3.92, 1.36, 0.085, GREEN, track=0.05)
        r.text("AMBULÂNCIA", 3.3, 0.835, 0.12, WHITE, track=0.06)
        r.text("R-12", 1.62, 0.835, 0.11, WHITE)
        pulse(r, 2.72, 1.55, 0.26)
    top.text("AMBULÂNCIA", 0.72, width / 2, 0.17, RED, width=1.05, turn=90, flip=True)
    top.text("R-12", 3.7, width / 2, 0.5, RED, width=1.1, turn=90)
    rear.poly([(0, 0.74), (width, 0.74), (width, 0.93), (0, 0.93)], RED)
    rear.text("RESGATE", width / 2, 2.17, 0.12, RED, track=0.05)
    return base


def moto_policia():
    """Moto do Grupamento Carcará: faixa azul na carenagem e no bauleto, com o fio laranja por baixo."""
    base, right, left, top, rear = sheet("moto_policia", 0.56)
    width = top.y_top
    for r in (right, left):
        # carenagem do tanque: a faixa nasce em ponta, na frente, e segue pela rabeta
        r.poly(curve([(0.62, 0.86), (0.8, 0.905), (1.0, 0.925), (1.2, 0.93), (1.45, 0.905), (1.7, 0.888), (2.05, 0.9)])
               + curve([(0.62, 0.845), (0.8, 0.795), (1.0, 0.8), (1.2, 0.83), (1.45, 0.845), (1.7, 0.862), (2.05, 0.888)])[::-1], NAVY)
        r.poly(curve([(0.64, 0.832), (0.8, 0.781), (1.0, 0.784), (1.2, 0.814)]) + curve([(0.66, 0.822), (0.8, 0.764), (1.0, 0.768), (1.2, 0.804)])[::-1], ORANGE)
        r.text("POLÍCIA", 0.915, 0.862, 0.058, WHITE, slant=0.12, track=0.03)
        # bauleto
        r.poly([(1.66, 1.19), (2.1, 1.19), (2.1, 1.255), (1.66, 1.255)], NAVY)
        r.poly([(1.66, 1.03), (2.1, 1.03), (2.1, 1.043), (1.66, 1.043)], ORANGE)
        r.text("CARCARÁ", 1.88, 1.217, 0.04, WHITE, track=0.08)
        r.text("M-14", 1.805, 1.09, 0.052, NAVY, track=0.02)
        paste_crest(r, 1.985, 1.095, 0.085)
    top.text("M-14", 1.88, width / 2, 0.16, NAVY, width=0.33, turn=90)
    rear.poly([(0, 1.19), (width, 1.19), (width, 1.255), (0, 1.255)], NAVY)
    rear.text("POLÍCIA", width / 2, 1.217, 0.042, WHITE, track=0.1)
    rear.poly([(0, 1.03), (width, 1.03), (width, 1.043), (0, 1.043)], ORANGE)
    return base


def onibus():
    """Viação Três Morros (fictícia): três morros em curvas verdes e laranja, do meio para a traseira."""
    base, right, left, top, rear, front = sheet("onibus", 0.0)
    green, leaf, sun = (12, 92, 84), (38, 148, 118), (240, 140, 34)
    length, width = left.w, top.y_top

    def hills(shift, scale, y0, y1):
        """Perfil de três morros entre y0 (o vale) e y1 (o cume mais alto)."""
        pts = [(1.2, 0.0), (2.6, 0.16), (3.7, 0.62), (4.7, 0.3), (5.7, 0.36), (7.0, 1.0), (8.4, 0.44), (9.3, 0.5), (10.3, 0.82), (11.4, 0.62)]
        return curve([(u * scale + shift, y0 + (y1 - y0) * v) for u, v in pts])
    for r in (right, left):
        for col, line in ((sun, hills(-0.62, 1.05, 0.52, 1.72)), (leaf, hills(-0.25, 1.02, 0.4, 1.52)), (green, hills(0.1, 1.0, 0.3, 1.34))):
            line = [(min(max(u, 0.0), length), y) for u, y in line]
            r.poly(line + [(length, 0.0), (line[0][0], 0.0)], col)
        r.poly([(0.0, 0.3), (length, 0.3), (length, 0.0), (0.0, 0.0)], green)
        # faixa de cima, sobre as janelas
        r.poly([(4.2, 2.5), (length, 2.5), (length, 2.94), (4.36, 2.94)], green)
        r.poly([(4.08, 2.5), (4.2, 2.5), (4.36, 2.94), (4.24, 2.94)], sun)
        r.text("TRÊS MORROS", 7.9, 2.66, 0.2, WHITE, track=0.12)
        r.text("AR-CONDICIONADO", 3.46 if r.mirror else 2.6, 2.6, 0.075, leaf, track=0.06)
    top.poly([(0, 0), (length, 0), (length, width), (0, width)], WHITE)
    top.text("TRÊS MORROS", 8.3, width / 2, 0.5, green, width=3.4, turn=0, track=0.05)
    rear.poly([(0, 0.0), (width, 0.0), (width, 1.5), (0, 1.5)], green)
    line = curve([(0.0, 1.62), (0.5, 1.72), (1.0, 1.9), (1.5, 1.72), (2.0, 1.6), (2.5, 1.66)])
    for col, dy in ((sun, 0.09), (leaf, 0.045), (green, 0.0)):
        rear.poly([(u, y - 0.22 + dy) for u, y in line] + [(width, 1.2), (0, 1.2)], col)
    rear.poly([(0, 2.44), (width, 2.44), (width, 2.95), (0, 2.95)], green)
    rear.text("TRÊS MORROS", width / 2, 0.94, 0.12, WHITE, track=0.08)
    front.poly([(0, 0.0), (width, 0.0), (width, 0.62), (0, 0.62)], green)
    for col, y in ((sun, 0.665), (leaf, 0.642)):
        front.poly([(0, 0.6), (width, 0.6), (width, y), (0, y)], col)
    front.poly([(0, 0.0), (width, 0.0), (width, 0.62), (0, 0.62)], green)
    return base


def letreiros():
    """Oito letreiros de lâmpadas (um por linha) e 32 números de ordem."""
    lines = json.load(open(LINES, encoding="utf-8"))["linhas"]
    w, h, dot = 1024, 1600, 5
    img = Image.new("RGB", (w, h), (0, 0, 0))
    d = ImageDraw.Draw(img)
    row = h // 10
    cols, rows = w // dot, row // dot
    for i in range(8):
        line = lines[i % len(lines)]
        small = Image.new("L", (cols * 4, rows * 4), 0)
        s = ImageDraw.Draw(small)
        s.text((3 * 4, rows * 2 + 2), line["id"], font=font(31 * 4), fill=255, anchor="lm")
        room = cols * 4 - 52 * 4
        size = 27 * 4
        while font(size).getlength(line["letreiro"]) > room:
            size -= 2
        s.text((50 * 4 + room / 2, rows * 2 + 2), line["letreiro"], font=font(size), fill=255, anchor="mm")
        small = small.resize((cols, rows), Image.BOX)
        for y in range(rows):
            for x in range(cols):
                v = small.getpixel((x, y))
                col = (255, 150, 26) if v > 110 else (20, 12, 3)
                x0, y0 = x * dot, i * row + y * dot + 1
                d.ellipse([x0, y0, x0 + dot - 1, y0 + dot - 1], fill=col)
    rng = random.Random(1722)
    cw, ch = w // 4, h // 40
    for i in range(32):
        x, y = (i % 4) * cw, row * 8 + (i // 4) * ch
        cell = Image.new("RGB", (cw * 4, ch * 4), (244, 244, 240))
        c = ImageDraw.Draw(cell)
        c.rectangle([0, 0, cw * 4, 10], fill=(12, 92, 84))
        c.rectangle([0, ch * 4 - 11, cw * 4, ch * 4], fill=(12, 92, 84))
        t = word("TM %d%04d" % (rng.randint(2, 7), rng.randint(100, 9899)), (16, 40, 38), track=0.06)
        k = ch * 4 * 0.62 / t.height
        t = t.resize((int(t.width * k), int(t.height * k)), Image.LANCZOS)
        cell.paste(t, ((cw * 4 - t.width) // 2, (ch * 4 - t.height) // 2), t)
        img.paste(cell.resize((cw, ch), Image.LANCZOS), (x, y))
    return img


def pulse(r, u, y, radius):
    """Símbolo do resgate: disco com a linha do batimento."""
    r.disc(u, y, radius, RED)
    r.disc(u, y, radius * 0.87, WHITE)
    r.disc(u, y, radius * 0.8, RED)
    k = radius * 0.72
    pts = [(-1, 0), (-0.45, 0), (-0.28, 0.25), (-0.1, -0.62), (0.12, 0.75), (0.32, -0.2), (0.45, 0), (1, 0)]
    r.line([(u + (-1 if r.mirror else 1) * x * k, y + z * k) for x, z in pts], WHITE, radius * 0.13)


PLATE_COLS, PLATE_ROWS = 8, 16
SKIP_PAIRS = {"SS", "KK", "CV", "TC", "AD", "PC", "PT", "PL"}      # siglas que ninguém quer ver numa placa


def plate_codes():
    rng = random.Random(26)
    letters = "ABCDEFGHJKLMNPRSTUVXZ"

    def pair():
        while True:
            p = rng.choice(letters) + rng.choice(letters)
            if p not in SKIP_PAIRS:
                return p

    codes = []
    while len(codes) < PLATE_COLS * PLATE_ROWS:
        c = "%s%d%d%s%d" % (pair(), rng.randint(0, 9), rng.randint(0, 9), pair(), rng.randint(0, 9))
        if c not in codes:
            codes.append(c)
    return codes


def placas(codes):
    """Atlas de placas (8 colunas × 16 linhas)."""
    n = 2048 * SS
    img = Image.new("RGB", (n, n), (236, 236, 232))
    d = ImageDraw.Draw(img)
    cw, ch = n // PLATE_COLS, n // PLATE_ROWS
    for i, code in enumerate(codes):
        x, y = (i % PLATE_COLS) * cw, (i // PLATE_COLS) * ch
        d.rectangle([x, y, x + cw, y + ch], fill=(24, 25, 27))
        d.rounded_rectangle([x + 5 * SS, y + 5 * SS, x + cw - 5 * SS, y + ch - 5 * SS], 10 * SS, fill=(240, 240, 236))
        d.rectangle([x + 5 * SS, y + 14 * SS, x + cw - 5 * SS, y + 32 * SS], fill=(22, 58, 142))
        d.rounded_rectangle([x + 5 * SS, y + 5 * SS, x + cw - 5 * SS, y + 32 * SS], 10 * SS, fill=(22, 58, 142))
        d.text((x + cw / 2, y + 19 * SS), "BRASIL", font=font(19 * SS), fill=(240, 240, 236), anchor="mm")
        t = word(code, (18, 18, 20), track=0.08).resize((int(cw * 0.86), int(ch * 0.55)), Image.LANCZOS)
        img.paste(t, (int(x + cw * 0.07), int(y + ch * 0.36)), t)
    return img


def main():
    os.makedirs(OUT, exist_ok=True)
    arts = {"viatura": viatura, "picape_policia": picape_policia, "taxi": taxi, "ambulancia": ambulancia, "onibus": onibus, "moto_policia": moto_policia}
    want = sys.argv[1:] or list(arts) + ["placas", "letreiros"]
    for name in want:
        if name == "placas":
            path = os.path.join(OUT, "placas.png")
            codes = plate_codes()
            placas(codes).resize((2048, 2048), Image.LANCZOS).save(path, optimize=True)
            with open(PLATES, "w", encoding="utf-8") as out:
                out.write(json.dumps(codes, indent="\t") + "\n")
        elif name == "letreiros":
            path = os.path.join(OUT, "letreiros.png")
            letreiros().save(path, optimize=True)
            # o que está desenhado, para o teste dos dados notar quando onibus.json mudar (tests/validate_data.gd)
            signs = ["%s %s" % (l["id"], l["letreiro"]) for l in json.load(open(LINES, encoding="utf-8"))["linhas"]]
            with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "letreiros.json"), "w", encoding="utf-8") as out:
                out.write(json.dumps(signs, ensure_ascii=False, indent="\t") + "\n")
        else:
            path = os.path.join(OUT, "adesivo_%s.png" % name)
            arts[name]().resize((SIZE, SIZE), Image.LANCZOS).save(path, optimize=True)
        print(os.path.relpath(path, ROOT), "%.0f KB" % (os.path.getsize(path) / 1024))


if __name__ == "__main__":
    main()
