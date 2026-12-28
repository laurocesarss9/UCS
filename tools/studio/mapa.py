"""O mapa montado, para a Unreal, a Unity e as ferramentas de mapa: relevo, células, lugar de cada peça e camadas de desenho.

A base sai do jogo (tools/export/export_map.gd): uma grade de alturas de metro em metro, o que cobre o chão e onde a altura
não pode mudar. Daqui saem o Landscape da Unreal, os Terrain da Unity, a imagem que QGIS, Gaea, Houdini e Blender abrem, e a
volta de um relevo refeito num deles, sempre costurado com o chão que a cidade usa.
"""

import json
import math
import struct
import sys
import zlib
from array import array
from pathlib import Path

import base
import esteira
import godot
import pacote
import recursos

MAPA = recursos.MAPA
IMAGENS = (".png", ".tif", ".tiff")
CRUS = (".raw", ".r16")
CAMADAS = ("areia", "mata", "comunidade", "rocha")      # os canais da cobertura; o que falta para 255 é chão de cidade
QUADS, SECOES = 63, 2                                    # Landscape da Unreal: seção de 63 quads, 2 × 2 por componente
FOLGA = 0.05                                             # diferença que quem anda não sente (m)
DESENCAIXE = 0.5                                         # diferença, no chão da cidade, que conta como fora do lugar (m)
FORA_DO_LUGAR = 0.10                                     # editar um morro ou erodir tudo dá até 5% disso; espelhar dá mais de 25%
RAIO_DA_TERRA = 6378137.0


# --- A grade ---
def _arquivo(nome):
    return recursos.pasta("base", MAPA) / nome


def dados():
    return json.loads(_arquivo("relevo.json").read_text(encoding="utf-8"))


def alturas():
    """Metros, do norte para o sul e do oeste para o leste."""
    a = array("f")
    a.frombytes(_arquivo("alturas.f32").read_bytes())
    if sys.byteorder == "big":
        a.byteswap()
    return a


def faixa():
    r = recursos.perfis()["relevo"]
    return r["minimo"], r["maximo"]


def em_inteiros(metros):
    """Alturas em 16 bits, na faixa fixa de perfis.json: a escala não muda quando o mapa cresce."""
    menor, maior = faixa()
    if min(metros) < menor or max(metros) > maior:
        raise base.Aviso(f"o relevo vai de {min(metros):.1f} a {max(metros):.1f} m e não cabe na faixa de {menor:.0f} a {maior:.0f} m ({recursos.PERFIS}, `relevo`)")
    k = 65535.0 / (maior - menor)
    return array("H", [round((h - menor) * k) for h in metros])


def _bytes(inteiros, ordem):
    """Os números de 16 bits na ordem pedida: `big` no PNG, `little` no RAW."""
    if sys.byteorder == ordem:
        return inteiros.tobytes()
    copia = array("H", inteiros)
    copia.byteswap()
    return copia.tobytes()


def gravar_png(arquivo, largura, linhas, canais=1, bits=8):
    """PNG sem biblioteca nenhuma: `linhas` já em bytes, da de cima para a de baixo."""
    def parte(nome, corpo):
        return struct.pack(">I", len(corpo)) + nome + corpo + struct.pack(">I", zlib.crc32(nome + corpo))
    cabeca = struct.pack(">IIBBBBB", largura, len(linhas), bits, {1: 0, 3: 2, 4: 6}[canais], 0, 0, 0)
    arquivo.parent.mkdir(parents=True, exist_ok=True)
    arquivo.write_bytes(b"\x89PNG\r\n\x1a\n" + parte(b"IHDR", cabeca) + parte(b"IDAT", zlib.compress(b"".join(b"\0" + l for l in linhas), 6)) + parte(b"IEND", b""))


# --- Para quem desenha ---
def _para_desenhar(inteiros, cobertura):
    """A grade em imagem, com o norte em cima e a posição ao lado: abre no lugar certo e em metros no QGIS."""
    d, n = dados(), dados()["lado"]
    menor, maior = faixa()
    cru = _bytes(inteiros, "big")
    gravar_png(_arquivo("relevo.png"), n, [cru[j * n * 2:(j + 1) * n * 2] for j in range(n)], bits=16)
    gravar_png(_arquivo("cobertura.png"), n, [cobertura[j * n * 4:(j + 1) * n * 4] for j in range(n)], canais=4)
    fixo = _arquivo("fixo.u8").read_bytes()
    gravar_png(_arquivo("fixo.png"), n, [fixo[j * n:(j + 1) * n] for j in range(n)])
    x0, z0 = d["origem"]
    for nome in ("relevo", "cobertura", "fixo"):
        _arquivo(f"{nome}.pgw").write_text(f"{d['passo']}\n0\n0\n{-d['passo']}\n{x0}\n{-z0}\n", encoding="ascii")
        medida = f"<PAMRasterBand band=\"1\"><Offset>{menor}</Offset><Scale>{(maior - menor) / 65535.0!r}</Scale><UnitType>m</UnitType></PAMRasterBand>"
        _arquivo(f"{nome}.png.aux.xml").write_text(f"<PAMDataset><SRS>EPSG:3857</SRS>{medida if nome == 'relevo' else ''}</PAMDataset>\n", encoding="ascii")


def _cores():
    """A cor média de cada camada do chão, na ordem dos canais, para a engine ter um material de partida."""
    cores = recursos.perfis()["relevo"]["cores"]
    return [(nome, cores[nome]) for nome in (*CAMADAS, "cidade")]


def _bocas(engine):
    """Os quadrados do relevo que ficam abertos para o túnel passar, nos dois eixos do chão da engine: [de, até]."""
    chao = {"unreal": (0, 1), "unity": (0, 2)}[engine]
    fora = []
    for b in dados()["bocas"]:
        cantos = [recursos.na_engine(engine, (x, 0.0, z)) for x, z in (b["min"], b["max"])]
        fora.append([[round(f(c[k] for c in cantos), 3) + 0.0 for k in chao] for f in (min, max)])
    return fora


# --- Unreal ---
def _para_unreal(inteiros, cobertura, pasta):
    """Uma imagem de lado que o Landscape aceita, virada para os eixos da Unreal: coluna = X (norte), linha = Y (leste)."""
    d, n, lado = dados(), dados()["lado"], recursos.perfis()["relevo"]["unreal"]["lado"]
    sobra, passo = (n - lado) // 2, d["passo"]
    menor, maior = faixa()

    def virar(grade):
        return [grade[sobra * n + sobra + y:(sobra + lado) * n:n][:lado][::-1] for y in range(lado)]
    gravar_png(pasta / "relevo.png", lado, [_bytes(l, "big") for l in virar(inteiros)], bits=16)
    canais = {nome: cobertura[c::4] for c, nome in enumerate(CAMADAS)}
    canais["cidade"] = bytes(255 - min(255, sum(v)) for v in zip(*canais.values()))
    for nome, canal in canais.items():
        gravar_png(pasta / f"camada_{nome}.png", lado, [bytes(l) for l in virar(canal)])
    x0, z0 = (o + sobra * passo for o in d["origem"])
    canto = recursos.na_engine("unreal", (x0, 0.0, z0 + (lado - 1) * passo))
    alcance = maior - menor
    return {"arquivo": f"{MAPA}/relevo.png", "lado": lado, "quads_por_secao": QUADS, "secoes_por_componente": SECOES,
            "componentes": (lado - 1) // (QUADS * SECOES), "escala": [100.0 * passo, 100.0 * passo, round(alcance * 100.0 * 128.0 / 65535.0, 6)],
            "local": [canto[0], canto[1], round((menor + 32768.0 / 65535.0 * alcance) * 100.0, 3)],
            "camadas": [{"nome": nome, "arquivo": f"{MAPA}/camada_{nome}.png", "cor": cor} for nome, cor in _cores()], "bocas": _bocas("unreal")}


# --- Unity ---
def _para_unity(inteiros, cobertura, pasta):
    """Ladrilhos quadrados, para carregar só os de perto: linha 0 ao sul (z menor da Unity), coluna 0 a oeste, 16 bits."""
    d, n, regra = dados(), dados()["lado"], recursos.perfis()["relevo"]["unity"]
    lado, por_lado, passo = regra["lado"], regra["por_lado"], d["passo"]
    menor, maior = faixa()
    if (lado - 1) * por_lado != n - 1:
        raise base.Aviso(f"{por_lado} ladrilhos de {lado} não cobrem a grade de {n}")
    ladrilhos = []
    pasta.mkdir(parents=True, exist_ok=True)
    for j in range(por_lado):
        for i in range(por_lado):
            oeste, sul = i * (lado - 1), n - 1 - j * (lado - 1)
            linhas = [inteiros[(sul - r) * n + oeste:(sul - r) * n + oeste + lado] for r in range(lado)]
            (pasta / f"relevo_{i}_{j}.raw").write_bytes(b"".join(_bytes(l, "little") for l in linhas))
            de_cima = [((sul - r) * n + oeste) * 4 for r in reversed(range(lado - 1))]
            gravar_png(pasta / f"cobertura_{i}_{j}.png", lado - 1, [cobertura[a:a + (lado - 1) * 4] for a in de_cima], canais=4)
            canto = recursos.na_engine("unity", (d["origem"][0] + oeste * passo, menor, d["origem"][1] + sul * passo))
            ladrilhos.append({"coluna": i, "linha": j, "arquivo": f"{MAPA}/relevo_{i}_{j}.raw", "cobertura": f"{MAPA}/cobertura_{i}_{j}.png", "local": canto})
    return {"lado": lado, "tamanho": [(lado - 1) * passo, maior - menor, (lado - 1) * passo],
            "camadas": [{"nome": nome, "cor": cor} for nome, cor in _cores()], "ladrilhos": ladrilhos, "bocas": _bocas("unity")}


# --- Conferir ---
def _ler_cinza(arquivo):
    """(lado, números de 16 bits) de uma imagem ou de um RAW, lida pelo FFmpeg, e não por quem a gravou."""
    ext = Path(arquivo).suffix.lower()
    if ext in CRUS:
        cru = Path(arquivo).read_bytes()
        lado = math.isqrt(len(cru) // 2)
        if lado * lado * 2 != len(cru):
            raise base.Aviso(f"{arquivo} não é um RAW quadrado de 16 bits")
    elif ext in IMAGENS:
        largura, altura, formato = pacote.imagem(arquivo)
        if largura != altura:
            raise base.Aviso(f"{arquivo} tem {largura} × {altura}: o relevo é quadrado")
        if not formato.startswith("gray16"):
            raise base.Aviso(f"{arquivo} é {formato}: exporte em tons de cinza de 16 bits (em 8, cada degrau teria um metro)")
        lado, cru = largura, pacote._rodar("-i", arquivo, "-f", "rawvideo", "-pix_fmt", "gray16le", "-").stdout
    else:
        raise base.Aviso(f"não sei ler relevo em {ext}: use " + ", ".join(IMAGENS + CRUS))
    a = array("H")
    a.frombytes(cru)
    if sys.byteorder == "big":
        a.byteswap()
    return lado, a


def _entre(grade, lado, coluna, linha):
    """O valor entre as quatro amostras em volta."""
    i, j = min(int(coluna), lado - 2), min(int(linha), lado - 2)
    u, v, a = coluna - i, linha - j, j * lado + i
    return (grade[a] * (1 - u) + grade[a + 1] * u) * (1 - v) + (grade[a + lado] * (1 - u) + grade[a + lado + 1] * u) * v


def alturas_na_engine(engine, terreno, pontos):
    """A altura que a engine vai ter em cada ponto do jogo, em metros, refazendo a conta dela com o arquivo gravado."""
    raiz, menor_maior = recursos.pasta(engine), faixa()
    if engine == "unreal":
        lado, g = _ler_cinza(raiz / terreno["arquivo"])
        for x, z in pontos:
            X, Y, _ = recursos.na_engine("unreal", (x, 0.0, z))
            v = _entre(g, lado, (X - terreno["local"][0]) / terreno["escala"][0], (Y - terreno["local"][1]) / terreno["escala"][1])
            yield (terreno["local"][2] + (v - 32768.0) / 128.0 * terreno["escala"][2]) / 100.0
        return
    lidos = {}
    for x, z in pontos:
        X, _, Z = recursos.na_engine("unity", (x, 0.0, z))
        l = next(l for l in terreno["ladrilhos"] if 0 <= X - l["local"][0] <= terreno["tamanho"][0] and 0 <= Z - l["local"][2] <= terreno["tamanho"][2])
        if l["arquivo"] not in lidos:
            lidos[l["arquivo"]] = _ler_cinza(raiz / l["arquivo"])
        lado, g = lidos[l["arquivo"]]
        passo = terreno["tamanho"][0] / (lado - 1)
        yield menor_maior[0] + _entre(g, lado, (X - l["local"][0]) / passo, (Z - l["local"][2]) / passo) / 65535.0 * terreno["tamanho"][1]


def conferir_relevo(engine, terreno):
    """Compara com a altura exata do jogo em pontos fora da grade. Devolve (resumo, erro ou vazio)."""
    pontos = dados()["pontos"]
    dif = sorted(abs(a - h) for a, (_, _, h) in zip(alturas_na_engine(engine, terreno, [(x, z) for x, z, _ in pontos]), pontos))
    quase_todos, pior = dif[int(len(dif) * 0.95)], dif[-1]
    resumo = f"{len(dif)} pontos: metade a menos de {dif[len(dif) // 2] * 100:.1f} cm, 95% a menos de {quase_todos * 100:.1f} cm, o pior a {pior * 100:.0f} cm"
    return resumo, "" if quase_todos <= FOLGA else f"relevo da {engine} longe do jogo ({resumo})"


# --- O relevo refeito por artista ---
def refeito():
    """O arquivo de artista, se a biblioteca tem a ficha de um. Sem ficha não há licença anotada, e ele não entra."""
    f = recursos.fichas().get(f"texturas/{recursos.RELEVO}")
    return recursos.arquivo_da_ficha(f) if f and f["estado"] != "planejado" else None


def costurar(arquivo):
    """Troca o relevo da base pelo do artista, menos no chão que a cidade usa: ali fica o do jogo, com 4 m de transição em
    volta. Recusa o que não encaixa. Devolve o que fez."""
    d, n = dados(), dados()["lado"]
    menor, maior = faixa()
    k = (maior - menor) / 65535.0
    lado, dele = _ler_cinza(arquivo)
    if lado < 1000:
        raise base.Aviso(f"{arquivo} tem {lado} amostras de lado: use {n}, uma por metro")
    antes, fixo, passo = alturas(), _arquivo("fixo.u8").read_bytes(), (lado - 1) / (n - 1)

    def em(coluna, linha):
        return menor + k * (dele[linha * n + coluna] if lado == n else _entre(dele, lado, coluna * passo, linha * passo))
    amostra = [a for a in range(0, n * n, 997) if fixo[a]]

    def desencaixa(virar):
        return sum(abs(em(*virar(a % n, a // n)) - antes[a]) > DESENCAIXE for a in amostra) / len(amostra)
    fora = desencaixa(lambda i, j: (i, j))
    if fora > FORA_DO_LUGAR:
        jeitos = {"parece espelhado de norte a sul": lambda i, j: (i, n - 1 - j), "parece espelhado de leste a oeste": lambda i, j: (n - 1 - i, j),
                  "parece ter linhas e colunas trocadas": lambda i, j: (j, i)}
        jeito = next((nome for nome, v in jeitos.items() if desencaixa(v) <= FORA_DO_LUGAR), f"confira se a altura vai de {menor:.0f} a {maior:.0f} m, e se o norte está em cima")
        raise base.Aviso(f"{Path(arquivo).name} não encaixa na cidade: {fora:.0%} do chão que ela usa está a mais de {DESENCAIXE} m do lugar ({jeito})")
    # alargada em 8 m e borrada em 4, a máscara continua inteira onde a cidade pisa e some aos poucos em volta
    macio = pacote._rodar("-f", "rawvideo", "-pix_fmt", "gray", "-s", f"{n}x{n}", "-i", "-", "-vf", ",".join(["dilation"] * 8 + ["boxblur=4:1"]),
                          "-f", "rawvideo", "-pix_fmt", "gray", "-", entrada=fixo).stdout
    novo = array("f", antes)
    for a, preso in enumerate(macio):
        if preso < 255:
            novo[a] += (em(a % n, a // n) - novo[a]) * (255 - preso) / 255.0
    if sys.byteorder == "big":
        novo.byteswap()
    _arquivo("alturas.f32").write_bytes(novo.tobytes())
    x0, z0 = d["origem"]
    d["pontos"] = [p for p in d["pontos"] if macio[round((p[1] - z0) / d["passo"]) * n + round((p[0] - x0) / d["passo"])] == 255]
    d["refeito"] = Path(arquivo).name
    _arquivo("relevo.json").write_text(json.dumps(d), encoding="utf-8")
    livres = sum(1 for p in macio if p == 0) / len(macio)
    aviso = f"; {fora:.1%} do chão da cidade veio diferente e foi descartado (se não era para mexer ali, confira o encaixe)" if fora > 0.001 else ""
    return f"relevo de {Path(arquivo).name} costurado: {livres:.0%} do mapa é dele, o resto é o chão que a cidade usa{aviso}"


# --- Lugar de cada peça ---
def no_lugar(engine, peca):
    """Uma peça nos eixos da engine. O giro muda de sinal: nas duas ele cresce para a direita, visto de cima."""
    return {**peca, "pos": [round(c, 3) for c in recursos.na_engine(engine, peca["pos"])], "giro": round(-peca["giro"], 2) + 0.0}


def nomes_repetidos(colocacoes):
    """Missão e investigação acham a peça pelo nome: duas iguais, e uma delas nunca é achada."""
    nomes = [p["id"] for lista in colocacoes.values() for p in lista if "id" in p]
    return sorted({n for n in nomes if nomes.count(n) > 1})


def _montar(engine, terreno, partes):
    """Escreve build/recursos/<engine>/mapa.json. O que não foi pedido desta vez continua como estava."""
    arquivo = recursos.pasta(engine) / "mapa.json"
    m = json.loads(arquivo.read_text(encoding="utf-8")) if arquivo.is_file() else {}
    m.update(sobre="Escrito por `ucs recursos-mapa`. Quem lê é o importador de engines/. Não edite: mude o mapa em data/world.", engine=engine,
             metro=pacote.METRO.get(engine, 1.0), celula=128.0 * pacote.METRO.get(engine, 1.0))
    if terreno:
        m["relevo"] = terreno
        m["agua"] = dados()["agua"] * pacote.METRO.get(engine, 1.0)
    if "colocacoes" in partes:
        d = json.loads(_arquivo("colocacoes.json").read_text(encoding="utf-8"))
        if nomes_repetidos(d["recursos"]):
            raise base.Aviso("duas peças do mapa com o mesmo nome: " + ", ".join(nomes_repetidos(d["recursos"])))
        m["colocacoes"] = {i: [no_lugar(engine, p) for p in d["recursos"][i]] for i in sorted(d["recursos"])}
        m["inicio"] = no_lugar(engine, d["inicio"])
        m["perfis"], m["controles"] = d["perfis"], d["controles"]
        m["cenas"] = {**d["cenas"], "lista": [{**c, **{k: [[round(v, 3) for v in recursos.na_engine(engine, p)] for p in c[k]] for k in ("camera", "olhar")}}
                                              for c in d["cenas"]["lista"]]}
    if "celulas" in partes:
        m["celulas"] = [{"id": i, "camada": i.split("_")[0], "longe": r["longe"], "pos": recursos.na_engine(engine, r["centro"])}
                        for i, r in recursos.manifesto(MAPA).items()]
    arquivo.write_text(json.dumps(m, ensure_ascii=False) + "\n", encoding="utf-8")
    return f"{len(m.get('celulas', ()))} malhas de célula e {sum(map(len, m.get('colocacoes', {}).values()))} peças no lugar em {recursos.SAIDA}/{engine}/mapa.json"


# --- Tudo junto ---
PARTES = ("relevo", "colocacoes", "camadas", "celulas")
DAS_ENGINES = ("unreal", "unity")       # o Godot monta a cidade sozinho


def exportar(engines=(), partes=(), ids=()):
    """O mapa do jogo para as duas engines e para as ferramentas de mapa. `ids` refaz só essas células. Devolve quantas falhas houve."""
    engines, partes = list(engines) or list(DAS_ENGINES), list(partes) or list(PARTES)
    for lista, certas, nome in ((engines, DAS_ENGINES, "engine"), (partes, PARTES, "parte")):
        for x in lista:
            if x not in certas:
                raise base.Aviso(f"não há {nome} `{x}` no mapa. Use " + ", ".join(certas))
    tempo, raiz, tarefas = esteira.cronometro(), recursos.pasta("base"), []
    if "celulas" in partes:
        if esteira._texturas_velhas(raiz):
            esteira._exportar(raiz, ["texturas"], (), desenho=True)
        tarefas.append(lambda: esteira._exportar(raiz, [MAPA], ids))
    leves = [p for p in partes if p != "celulas"]
    if leves:
        tarefas.append(lambda: _do_jogo(raiz, leves))
    esteira._em_paralelo(tarefas)
    print(f"base do mapa pronta: {', '.join(partes)} ({tempo()})", flush=True)
    falhas, terrenos = [], {}
    if "relevo" in partes:
        de_artista = refeito()
        if de_artista:
            print(f"{costurar(de_artista)} ({tempo()})", flush=True)
        inteiros, cobertura = em_inteiros(alturas()), _arquivo("cobertura.rgba").read_bytes()
        _para_desenhar(inteiros, cobertura)
        for engine, fazer in (("unreal", _para_unreal), ("unity", _para_unity)):
            if engine in engines:
                terrenos[engine] = fazer(inteiros, cobertura, recursos.pasta(engine, MAPA))
                resumo, erro = conferir_relevo(engine, terrenos[engine])
                falhas += [erro] if erro else []
                print(f"relevo da {engine}, lido de volta: {resumo} ({tempo()})", flush=True)
    if "celulas" in partes:
        falhas += recursos.versoes([MAPA], ids, engines, tempo)
        for engine in engines:
            pacote.montar(engine)
    for engine in engines:
        print(f"{engine}: {_montar(engine, terrenos.get(engine), partes)} ({tempo()})", flush=True)
    if "relevo" in partes or "camadas" in partes:
        print(f"para o QGIS, a Gaea, o Houdini e o Blender: {recursos.SAIDA}/base/{MAPA}/ (relevo.png e camadas/)")
    return recursos._mostrar_falhas(falhas)


def _do_jogo(raiz, partes):
    r = godot.rodar(godot._jogo("--path", ".", "res://tools/export/export_map.tscn", "--", str(raiz), *partes), "exportar_mapa", 600)
    if not r.certo or "[mapa] fim, 0 falha(s)" not in r.texto():
        raise base.Aviso(f"a exportação do mapa falhou ({r.motivo or r.codigo}):\n" + "\n".join(r.linhas(12)))


# --- Um pedaço montado no Blender ---
def montar_no_blender(x, z, raio=90.0, foto=None):
    """Um .blend com a cidade em volta do ponto (x, z do jogo): relevo, células e peças, tudo no lugar. Devolve o arquivo.

    `foto` = {"pos", "olhar", "abertura", "tamanho", "saida"}, em coordenadas do jogo: fotografa em vez de gravar o .blend."""
    raiz = recursos.pasta("base")
    if not _arquivo("manifesto.json").is_file() or not _arquivo("alturas.f32").is_file() or not _arquivo("colocacoes.json").is_file():
        raise base.Aviso("o mapa ainda não foi exportado nesta máquina: rode `ucs recursos-mapa`")

    def no_mapa(p):
        return [p[0], -p[2], p[1]]
    d = dados()
    x0, z0 = d["origem"]
    recorte = [max(0, min(d["lado"] - 1, round((v - o) / d["passo"]))) for v, o in ((x - raio, x0), (z - raio, z0), (x + raio, x0), (z + raio, z0))]
    celulas = [{"id": i, "arquivo": str(raiz / r["arquivo"]), "pos": no_mapa(r["centro"])} for i, r in recursos.manifesto(MAPA).items()
               if abs(r["centro"][0] - x) < raio + 64.0 and abs(r["centro"][2] - z) < raio + 64.0]
    pecas, faltam = {}, []
    for ident, lista in json.loads(_arquivo("colocacoes.json").read_text(encoding="utf-8"))["recursos"].items():
        perto = [{**p, "pos": no_mapa(p["pos"])} for p in lista
                 if abs(p["pos"][0] - x) < raio and abs(p["pos"][2] - z) < raio and not p.get("escondido")]
        if perto:
            arquivo = next((raiz / f["categoria"] / f"{ident}.glb" for f in recursos.achar(ident) if f["categoria"] in recursos.perfis()["tipos"]), None)
            if arquivo and arquivo.is_file():
                pecas[ident] = {"arquivo": str(arquivo), "lugares": perto}
            else:
                faltam.append(ident)
    if faltam:
        raise base.Aviso("faltam na base: " + ", ".join(faltam) + f". Rode `ucs recursos-exportar {' '.join(faltam)} --base`")
    destino = recursos.pasta("blend") / f"mapa_{round(x)}_{round(z)}.blend"
    pedido = {"relevo": {**{k: d[k] for k in ("lado", "passo", "origem", "agua", "bocas")}, "alturas": str(_arquivo("alturas.f32")),
                         "cobertura": str(_arquivo("cobertura.rgba")), "recorte": recorte},
              "mapa": str(recursos.pasta("base", MAPA)), "texturas": str(raiz / "texturas"), "celulas": celulas, "pecas": pecas}
    if foto:
        pedido["foto"] = {**foto, "pos": no_mapa(foto["pos"]), "olhar": no_mapa(foto["olhar"])}
    else:
        pedido["saida"] = str(destino)
    r = esteira.rodar_no_blender("tools/pipeline/montar.py", pedido)
    if r.returncode:
        raise base.Aviso(f"o Blender parou ({r.returncode}): " + (r.stderr or r.stdout).strip()[-600:])
    print(f"{len(celulas)} malhas de célula e {sum(len(p['lugares']) for p in pecas.values())} peças de {len(pecas)} recursos, em {raio:.0f} m para cada lado")
    return Path(foto["saida"]) if foto else destino


# --- Do desenho para o jogo ---
def ler_desenho(arquivo):
    """O que foi desenhado no QGIS, em coordenadas do jogo: ponto vira `pos`, linha vira `plan`, polígono vira `rect`."""
    try:
        doc = json.loads(Path(arquivo).read_text(encoding="utf-8"))
        desenhos = doc["features"]
    except (OSError, ValueError, KeyError, TypeError) as e:
        raise base.Aviso(f"{arquivo} não é um GeoJSON ({e})")
    em_graus = "3857" not in json.dumps(doc.get("crs", {}))      # sem anotação, o GeoJSON é em graus

    def ponto(c):
        x, y = c[0], c[1]
        if em_graus:
            x, y = math.radians(x) * RAIO_DA_TERRA, math.log(math.tan(math.pi / 4 + math.radians(y) / 2)) * RAIO_DA_TERRA
        if max(abs(x), abs(y)) > 20000:
            raise base.Aviso(f"{arquivo} está longe do mapa ({x:.0f}, {y:.0f} m): desenhe sobre as camadas de `ucs recursos-mapa`, em EPSG:3857")
        return [round(x, 2) + 0.0, round(-y, 2) + 0.0]
    fora = []
    for f in desenhos:
        g, dado = f.get("geometry") or {}, {k: v for k, v in (f.get("properties") or {}).items() if v not in (None, "")}
        partes = g.get("coordinates", [])
        if g.get("type") == "Point":
            fora.append({**dado, "pos": ponto(partes)})
        elif g.get("type") in ("LineString", "MultiLineString"):
            fora += [{**dado, "plan": [ponto(c) for c in linha]} for linha in (partes if g["type"].startswith("Multi") else [partes])]
        elif g.get("type") in ("Polygon", "MultiPolygon"):
            for anel in ([p[0] for p in partes] if g["type"].startswith("Multi") else [partes[0]]):
                cantos = [ponto(c) for c in anel]
                xs, zs = zip(*cantos)
                fora.append({**dado, "rect": [min(xs), min(zs), max(xs), max(zs)]})
    return fora
