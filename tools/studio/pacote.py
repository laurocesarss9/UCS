"""O que vai junto das malhas: textura e som no formato de cada engine, e o pacote.json.

O pacote.json é o que o importador de engines/<engine> lê para montar materiais, colisão, níveis de detalhe, movimentos e
sons sem ninguém abrir janela. Tudo nele vem da base e das fichas: número de engine nenhuma é escrito à mão aqui.
"""

import csv
import json
import math
import re
import shutil
import struct
import subprocess
import wave
from functools import lru_cache
from pathlib import Path

import base
import esteira
import recursos

TIPOS_DE_MAPA = ("cor", "acabamento", "mascara", "luz", "normal")
COM_CURVA = ("cor", "luz")      # guardadas em sRGB; as outras são números, e a engine não pode mexer neles
METRO = {"unreal": 100.0}       # unidades da engine em um metro. Caixa e letreiro já vão nelas; número solto vai em metros


@lru_cache(maxsize=None)
def _ffmpeg():
    programa = shutil.which("ffmpeg")
    if not programa:
        raise base.Aviso("falta o FFmpeg (ffmpeg.org): é ele que converte textura e som")
    return programa


def _rodar(*argumentos, entrada=None):
    r = subprocess.run([_ffmpeg(), "-hide_banner", "-nostats", "-y", *map(str, argumentos)], input=entrada, capture_output=True, timeout=300)
    if r.returncode:
        raise base.Aviso("ffmpeg: " + r.stderr.decode("utf-8", "replace").strip()[-400:])
    return r


def _em_dia(saida, *fontes):
    """Já foi feito, depois da última mudança na fonte e nas regras?"""
    regras = [base.RAIZ / recursos.PERFIS, Path(__file__)]
    return saida.is_file() and saida.stat().st_mtime >= max(Path(f).stat().st_mtime for f in [*fontes, *regras])


# --- Texturas ---
def tipo_do_mapa(nome):
    fim = nome.rsplit("_", 1)[-1]
    return fim if fim in TIPOS_DE_MAPA else "cor"


def lado(png):
    """(largura, altura) de um PNG, sem abrir a imagem."""
    with open(png, "rb") as f:
        cabeca = f.read(24)
    if cabeca[:8] != b"\x89PNG\r\n\x1a\n":
        raise base.Aviso(f"{png} não é um PNG")
    return struct.unpack(">II", cabeca[16:24])


def imagem(arquivo):
    """(largura, altura, formato dos pontos) de qualquer imagem, pelo ffprobe."""
    r = subprocess.run([shutil.which("ffprobe") or "ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries", "stream=width,height,pix_fmt",
                        "-of", "json", str(arquivo)], capture_output=True, text=True, timeout=60)
    s = (json.loads(r.stdout or "{}").get("streams") or [{}])[0]
    if "width" not in s:
        raise base.Aviso(f"{arquivo} não é uma imagem que o FFmpeg entenda")
    return s["width"], s["height"], s["pix_fmt"]


def nome_na_engine(nome, regra):
    """`tijolo_acabamento` → `T_tijolo_acabamento` na Unreal e `tijolo_metal_liso` na Unity, que quer outra ordem de canais."""
    if tipo_do_mapa(nome) == "acabamento" and regra["acabamento"] == "metal_e_liso":
        nome = nome[: -len("acabamento")] + "metal_liso"
    return regra["prefixo"] + nome


def filtros(tipo, largura, altura, regra):
    """O que fazer com a imagem para esta engine; vazio quando ela serve como está."""
    fora = []
    if max(largura, altura) > regra["maximo"]:
        k = regra["maximo"] / max(largura, altura)
        fora.append(f"scale={round(largura * k)}:{round(altura * k)}:flags=lanczos")
    if tipo == "acabamento" and regra["acabamento"] == "metal_e_liso":
        # sai: vermelho metal, verde oclusão, alfa liso (o contrário de áspero). É o que a URP e a HDRP leem.
        fora.append("format=rgba,colorchannelmixer=rr=0:rb=1:gr=1:gg=0:bb=0:ag=-1:aa=1")
    if tipo == "normal" and regra["normal"] == "verde_para_baixo":
        fora.append("format=rgb24,lutrgb=g=negval")
    return fora


def _textura(entrada, saida, regra):
    if _em_dia(saida, entrada):
        return
    saida.parent.mkdir(parents=True, exist_ok=True)
    fazer = filtros(tipo_do_mapa(entrada.stem), *lado(entrada), regra)
    if fazer:
        _rodar("-i", entrada, "-vf", ",".join(fazer), "-frames:v", "1", "-update", "1", saida)
    else:
        shutil.copyfile(entrada, saida)


def _fontes_de_textura():
    """{nome: (arquivo da base, dados da superfície)} de tudo que alguma malha usa, mais as superfícies de chão e parede."""
    raiz, fora = recursos.pasta("base"), {}
    for ident, s in recursos.manifesto("texturas").items():
        for mapa in s["mapas"]:
            fora[f"{ident}_{mapa}"] = (raiz / "texturas" / f"{ident}_{mapa}.png", s)
    for categoria in recursos.NA_BASE:
        for png in sorted((raiz / categoria / "texturas").glob("*.png")):
            fora[png.stem] = (png, None)
    return fora


def texturas(engine):
    """Converte o que mudou e devolve {nome da base: descrição}."""
    regra = recursos.perfis()["engines"][engine]["texturas"]
    fontes, destino = _fontes_de_textura(), recursos.pasta(engine, "texturas")
    esteira._em_paralelo([lambda n=n, f=f: _textura(f, destino / f"{nome_na_engine(n, regra)}.png", regra) for n, (f, _) in fontes.items()])
    fora = {}
    for nome, (_, superficie) in fontes.items():
        tipo = tipo_do_mapa(nome)
        d = {"nome": nome_na_engine(nome, regra), "arquivo": f"texturas/{nome_na_engine(nome, regra)}.png", "tipo": tipo, "srgb": tipo in COM_CURVA,
             "repete": superficie is not None}
        if superficie:
            d["metros"] = [superficie["largura"], superficie["altura"]]
        fora[nome] = d
    return fora


# --- Materiais ---
def materiais(mapas):
    """({instância: descrição}, {(categoria, recurso, nome na malha): instância}).

    O mesmo nome na malha pode ser outro material: a paleta muda de categoria para categoria, e o adesivo, de carro para
    carro. Cada diferente ganha uma instância; os iguais dividem a mesma.
    """
    todos, quem = {}, {}
    for categoria in recursos.NA_BASE:
        arquivo = recursos.pasta("base") / categoria / "materiais.json"
        for m in json.loads(arquivo.read_text(encoding="utf-8"))["materiais"] if arquivo.is_file() else ():
            d = {k: v for k, v in m.items() if k not in ("recurso", "texturas")}
            usa = {t: Path(p).stem for t, p in m.get("texturas", {}).items()}
            superficie = usa.get("cor", "").removesuffix("_cor")
            if superficie in recursos.manifesto("texturas"):
                usa.update({mapa: f"{superficie}_{mapa}" for mapa in ("mascara", "luz") if f"{superficie}_{mapa}" in mapas})
            d["texturas"] = {t: mapas[n]["nome"] for t, n in usa.items()}
            nome = m["nome"]
            if m.get("recurso"):
                nome += "_" + m["recurso"]
            elif usa.get("cor") == f"{categoria}_cor":
                nome += "_" + categoria
            if todos.setdefault(nome, d) != d:
                raise base.Aviso(f"dois materiais diferentes se chamam `{nome}`: veja {arquivo}")
            quem[(categoria, m.get("recurso", ""), m["nome"])] = nome
    return todos, quem


# --- Sons ---
def _segundos_e_canais(arquivo):
    r = subprocess.run([_ffmpeg(), "-hide_banner", "-i", str(arquivo)], capture_output=True, text=True, timeout=60)
    achado = re.search(r"Audio: .*?(\d+) Hz, (mono|stereo)", r.stderr)
    if not achado:
        raise base.Aviso(f"{arquivo}: não é um som que o FFmpeg leia")
    return int(achado.group(1)), 1 if achado.group(2) == "mono" else 2


def converter_som(entrada, saida, taxa, ciclo):
    """WAV de 16 bits. Som em ciclo é convertido no meio de três voltas: a emenda continua sem estalo."""
    origem, canais = _segundos_e_canais(entrada)
    cru = _rodar("-i", entrada, "-f", "f32le", "-ac", canais, "-").stdout
    quadros = len(cru) // (4 * canais)
    fim = round(quadros * taxa / origem)
    feito = _rodar("-f", "f32le", "-ar", origem, "-ac", canais, "-i", "-", "-af", f"aresample={taxa}:filter_size=64", "-f", "s16le", "-",
                   entrada=cru * 3 if ciclo else cru).stdout
    passo = 2 * canais
    feito = feito[fim * passo: 2 * fim * passo] if ciclo else feito[: fim * passo]
    saida.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(saida), "wb") as w:
        w.setnchannels(canais)
        w.setsampwidth(2)
        w.setframerate(taxa)
        w.writeframes(feito)


def medir_som(arquivo):
    """Volume percebido (LUFS; None quando o som é curto demais para ter um) e pico (dB)."""
    texto = _rodar("-i", arquivo, "-af", "ebur128=peak=true", "-f", "null", "-").stderr.decode("utf-8", "replace").rsplit("Summary:", 1)[-1]
    volume = float(re.search(r"I:\s+(-?[\d.]+) LUFS", texto).group(1))
    pico = re.search(r"Peak:\s+(-?[\d.]+|-inf) dBFS", texto).group(1)
    return None if volume <= -70.0 else volume, float(pico)


def sons(engine):
    regra = recursos.perfis()["engines"][engine]["audio"]
    destino = recursos.pasta(engine, "audio")

    def um(f):
        entrada = base.RAIZ / f["receita"]["arquivo"]
        saida = destino / f"{f['id']}.{regra['formato']}"
        if not _em_dia(saida, entrada):
            if regra["formato"] == "wav":
                converter_som(entrada, saida, regra["taxa"], f["receita"].get("ciclo", False))
            else:
                shutil.copyfile(entrada, saida)
        volume, pico = medir_som(saida)
        r = f["receita"]
        return {"id": f["id"], "nome": f["nome"], "arquivo": f"audio/{saida.name}", "uso": r.get("uso", "mundo"), "ciclo": r.get("ciclo", False),
                "volume": volume, "pico": pico}
    fichas = [f for f in recursos.fichas().values() if f["categoria"] == "audio" and engine in f["engines"] and f["estado"] != "planejado"]
    return esteira._em_paralelo([lambda f=f: um(f) for f in fichas])


def para_fmod():
    """Os sons em WAV, por uso, e a tabela do que criar no FMOD Studio: um evento por som, com o ID do som no nome. É por ele
    que o jogo chama, em qualquer engine. Devolve a pasta."""
    destino, linhas = recursos.pasta("fmod"), []
    for s in sons("unity"):
        saida = destino / "audio" / s["uso"] / Path(s["arquivo"]).name
        entrada = recursos.pasta("unity") / s["arquivo"]
        if not _em_dia(saida, entrada):
            saida.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(entrada, saida)
        linhas.append([f"event:/{s['uso']}/{s['id']}", saida.relative_to(destino).as_posix(), s["uso"], "sim" if s["ciclo"] else "não",
                       "sim" if s["uso"] == "mundo" else "não", "" if s["volume"] is None else s["volume"], s["pico"], s["nome"]])
    with open(destino / "eventos.csv", "w", encoding="utf-8-sig", newline="") as f:      # a marca faz a planilha ler os acentos
        escreve = csv.writer(f, delimiter=";", lineterminator="\n")
        escreve.writerow(["evento", "arquivo", "barramento", "repete", "posicionado", "volume_lufs", "pico_db", "nome"])
        escreve.writerows(sorted(linhas))
    return destino


# --- O índice ---
def _caixa(engine, medidas, frente):
    """A caixa que o importador deve encontrar depois de abrir a peça, nos eixos e na unidade da engine."""
    d = recursos._no_jogo(medidas)
    cantos = [recursos.na_engine(engine, p, frente) for p in (d["min"], d["max"])]
    return {"min": [round(min(a, b), 3) for a, b in zip(*cantos)], "max": [round(max(a, b), 3) for a, b in zip(*cantos)]}


def _letreiros(engine, lista, receita):
    """O texto não vai na malha: a engine escreve. Posição e direção para onde ele olha, nos eixos dela.

    `campo` diz qual texto do mapa entra ali: a placa de rua tem duas ruas, e cada colocação traz as suas. Sem ele, o texto
    é sempre o mesmo.
    """
    campos = {v.upper(): k for k, v in receita.items() if isinstance(v, str) and k not in ("de", "type")}
    fora = []
    for l in lista:
        x, y, z = l["pos"]
        giro = math.radians(l["giro"])
        olha = recursos.na_engine(engine, (-math.sin(giro), 0.0, -math.cos(giro)))
        campo = campos.get(l["texto"].upper())
        fora.append({**{k: v for k, v in l.items() if k not in ("pos", "giro")}, **({"campo": campo} if campo else {}),
                     "pos": [round(c, 3) for c in recursos.na_engine(engine, (-x, y, -z))],
                     "olha": [round(c / METRO.get(engine, 1.0), 4) + 0.0 for c in olha]})
    return fora


def montar(engine):
    """Escreve build/recursos/<engine>/pacote.json com tudo que já foi gravado para ela. Devolve um resumo em uma linha."""
    regras = recursos.perfis()
    mapas = texturas(engine)
    lista_materiais, quem = materiais(mapas)
    lista = []
    for engine_, medidas, t in recursos.trabalhos(regras["tipos"], (), [engine]):
        saida = Path(t["saida"])
        if not saida.is_file():
            continue
        categoria, ident = medidas["categoria"], medidas["id"]
        if not lista or (lista[-1]["categoria"], lista[-1]["id"]) != (categoria, ident):
            ficha = recursos.fichas().get(f"{categoria}/{ident}", {})
            nomes = sorted({m for p in medidas["pecas"] for m in p["materiais"] if m != "colisao"})
            lista.append({
                "id": ident, "nome": ficha.get("nome", ident), "categoria": categoria, "tipo": regras["tipos"][categoria], "arquivos": [],
                "materiais": {n: quem.get((categoria, ident, n), quem.get((categoria, "", n), n)) for n in nomes},
                "niveis": len(medidas["triangulos"]), "triangulos": list(medidas["triangulos"].values()), "colisao": medidas["colisao"],
                **{k: medidas[k] for k in ("cores", "raio_da_roda", "escala", "segundos", "quadros", "velocidade", "ciclo", "sempre_carregado") if k in medidas},
                **({"letreiros": _letreiros(engine, medidas["letreiros"], ficha.get("receita", {}))} if medidas.get("letreiros") else {})})
        medida = medidas["malha_de_colisao"] if t["preparo"] == "so_colisao" else medidas
        lista[-1]["arquivos"].append({"arquivo": saida.relative_to(recursos.pasta(engine)).as_posix(), "preparo": t["preparo"],
                                      **({} if t.get("animacoes") else {"caixa": _caixa(engine_, medida, t.get("frente", ""))})})
    audio = sons(engine)
    efeitos = [{"id": f["id"], "nome": f["nome"], "descricao": f["descricao"], **{k: v for k, v in f["receita"].items() if k != "de"}}
               for f in recursos.fichas().values() if f["categoria"] == "efeitos_visuais" and engine in f["engines"]]
    dados = {"sobre": "Escrito por `ucs recursos-exportar`. Quem lê é o importador de engines/. Não edite: mude a ficha, a receita ou o perfil.",
             "engine": engine, "metro": METRO.get(engine, 1.0), "recursos": lista, "materiais": lista_materiais, "texturas": sorted(mapas.values(), key=lambda m: m["nome"]),
             "audio": audio, "efeitos": efeitos}
    if any(r["tipo"] in ("pessoa", "movimento") for r in lista):
        dados["ossos"] = base.ler_json("tools/pipeline/ossos.json")["ossos"]
    (recursos.pasta(engine) / "pacote.json").write_text(json.dumps(dados, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    return (f"{len(lista)} recursos, {len(lista_materiais)} materiais, {len(mapas)} texturas, {len(audio)} sons e {len(efeitos)} efeitos em "
            f"{recursos.SAIDA}/{engine}/pacote.json")
