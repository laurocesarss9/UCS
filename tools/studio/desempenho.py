"""Teste de desempenho: fazer a volta numa classe de aparelho (`ucs avaliar`) e entender o relatório (`ucs desempenho`).

O relatório é o que o jogo grava (src/gameplay/benchmark.gd). As versões Unreal e Unity fazem a mesma volta, com as cenas de
data/performance/cenas.json, e gravam os mesmos campos: esta conferência serve às três.
"""

import json
import os
import re
import sys
from collections import namedtuple
from pathlib import Path

import base
import godot

CLASSES = "data/performance/aparelhos.json"
CENAS = "data/performance/cenas.json"
FORMATO = 1                # o FORMAT do Benchmark
PERTO = 0.97               # da meta já basta: tela travada em 60 mostra 59,9
PIORES = 0.6               # da meta, para o 1% de quadros mais lentos: abaixo disso, sente-se o engasgo
LENTOS = 0.01              # dos quadros podem passar de 50 ms (o Google reprova o jogo com um quarto)
RENDERIZADOR = {"android": "mobile"}      # o que o celular usa; o PC fica no do projeto

ONDE_MEXER = {
    "placa": "escala de renderização, sombras, reflexos e oclusão; depois, transparência e luzes por perto",
    "jogo": "gente e carros por perfil; depois, `ucs medir crowd`, `traffic` e `police` dizem qual sistema",
    "desenho": "objetos soltos que podiam estar juntos na célula; distância de detalhe",
    "contagem": "distância de cada nível de detalhe e quanta gente aparece inteira",
    "engasgo": "células do mapa e modelos montados na hora: veja `montar_ms` e a cena da travessia",
    "memoria": "texturas e malhas que ficam na memória do processador; células carregadas de uma vez",
    "video": "tamanho e compressão das texturas, mapas de sombra",
    "abrir": "o que se monta antes do menu",
}


def classes():
    return {c["id"]: c for c in base.ler_json(CLASSES)["classes"]}


def classe(ident):
    if ident not in classes():
        raise base.Aviso(f"não há classe de aparelho `{ident}`. Existem: " + ", ".join(classes()))
    return classes()[ident]


def linhas_das_classes():
    """Para o trecho gerado `aparelhos` dos documentos."""
    return [(f"{c['nome']} (`{c['id']}`)", c["referencia"], c["perfil"], f"{c['tela'][0]} × {c['tela'][1]}", c["quadros"],
             f"{_br(c['memoria_mb'])} MB", f"{_br(c['video_mb'])} MB", _br(c["desenhos"]) if "desenhos" in c else "—",
             _br(c["triangulos"]) if "triangulos" in c else "—", f"{c['abrir_s']} s") for c in classes().values()]


def classe_do(relatorio):
    """A do mesmo sistema com o mesmo perfil ou, sem ela, a mais modesta (como o conselho que o jogo mostra)."""
    sistema = "android" if relatorio["aparelho"]["plataforma"] == "Android" else "pc"
    minhas = [c for c in classes().values() if c["sistema"] == sistema]
    return next((c for c in minhas if c["perfil"] == relatorio["ajuste"]["perfil"]), minhas[0])


# --- Fazer a volta ---
def avaliar(aparelho, cenas=(), segundos=0.0, jogo="", limite=1200):
    """Abre o jogo como naquele aparelho (perfil, tela e renderizador) e devolve (resultado, caminho do relatório).

    Sem monitor, quem desenha é o processador: a volta anda em tempo simulado, com poucos quadros por lugar, e só as
    contagens valem."""
    c = classe(aparelho)
    existem = [s["id"] for s in base.ler_json(CENAS)["cenas"]]
    estranhas = [s for s in cenas if s not in existem]
    if estranhas:
        raise base.Aviso(f"não há cena `{estranhas[0]}`. Existem: " + ", ".join(existem))
    pasta = base.saida("desempenho", aparelho)
    antes = set(pasta.glob("*.json"))
    largura, altura = c["tela"]
    sem_monitor = sys.platform.startswith("linux") and not (os.environ.get("DISPLAY") or os.environ.get("WAYLAND_DISPLAY"))
    opcoes = ["--windowed", "--resolution", f"{largura}x{altura}"]
    if c["sistema"] in RENDERIZADOR:
        opcoes += ["--rendering-method", RENDERIZADOR[c["sistema"]]]
    if sem_monitor:
        opcoes += ["--fixed-fps", "60"]
        segundos = segundos or 0.05
    pedido = [f"--avaliar={pasta}", f"--qualidade={c['perfil']}"]
    if cenas:
        pedido.append("--cenas=" + ",".join(cenas))
    if segundos:
        pedido.append(f"--segundos={segundos}")
    comando = godot._jogo(*opcoes, *([] if jogo else ["--path", "."]), "--", *pedido, desenho=True, tela=f"{largura}x{altura}x24")
    if jogo:
        if not Path(jogo).is_file():
            raise base.Aviso(f"não achei o jogo exportado em {jogo}")
        comando[comando.index(godot.executavel())] = str(Path(jogo).resolve())
    # para medir tempo, a máquina tem de ser só do jogo; para contar, tanto faz
    r = godot.rodar(comando, f"avaliar_{aparelho}", limite, vagas=1 if sem_monitor else godot.VAGAS)
    novos = sorted(set(pasta.glob("*.json")) - antes)
    if r.certo and not novos:
        r.motivo = "o jogo fechou sem gravar o relatório"
    return r, novos[-1] if novos else None


# --- Entender o relatório ---
Achado = namedtuple("Achado", "onde nome medido limite passou mexer excesso")


def ler(caminho):
    caminho = Path(caminho)
    try:
        dado = json.loads(_so_o_json(caminho.read_text(encoding="utf-8")))
    except OSError as erro:
        raise base.Aviso(f"não consegui ler {caminho}: {erro.strerror}") from erro
    except json.JSONDecodeError as erro:
        raise base.Aviso(f"{caminho}: não é um relatório de desempenho (linha {erro.lineno})") from erro
    if not isinstance(dado, dict) or dado.get("formato") != FORMATO or not dado.get("cenas"):
        raise base.Aviso(f"{caminho}: não é um relatório de desempenho no formato {FORMATO}")
    return dado


def _so_o_json(texto):
    """Um relatório copiado de uma conversa costuma vir com texto ou cerca de código em volta."""
    achado = re.search(r"\{.*\}", texto, re.S)
    return achado.group(0) if achado else texto


def ultimo():
    achados = sorted(base.saida("desempenho").glob("*/*.json"), key=lambda p: p.stat().st_mtime)
    if not achados:
        raise base.Aviso("ainda não há relatório aqui: rode `ucs avaliar`, ou diga o arquivo que o jogo gravou")
    return achados[-1]


def conferir(relatorio, alvo):
    """Cada medida contra a meta da classe, em Achado. Sem placa de vídeo só as contagens entram: quadros, memória e
    tempos daquela máquina não dizem nada do aparelho."""
    quadro = 1000.0 / alvo["quadros"]
    folga = quadro * alvo["folga"]
    achados = []

    def maximo(onde, nome, valor, limite, mexer, unidade=""):
        achados.append(Achado(onde, nome, f"{_br(valor)}{unidade}", f"até {_br(limite)}{unidade}", valor <= limite, mexer, valor / limite))

    def minimo(onde, nome, valor, limite, mexer):
        achados.append(Achado(onde, nome, _br(valor), f"pelo menos {_br(limite)}", valor >= limite, mexer, limite / max(valor, 0.01)))

    por_software = relatorio["aparelho"]["por_software"]
    for c in relatorio["cenas"]:
        if not por_software:
            minimo(c["id"], "quadros por segundo", c["fps"], alvo["quadros"] * PERTO, segurando(c))
            if achados[-1].passou:      # abaixo da meta o tempo todo, o engasgo é só mais do mesmo
                minimo(c["id"], "quadros por segundo nos 1% piores", c["fps_piores_1"], alvo["quadros"] * PIORES, "engasgo")
                maximo(c["id"], "quadros de mais de 50 ms", c["acima_de_50_ms"] * 100, LENTOS * 100, "engasgo", "%")
            maximo(c["id"], "jogo, em 95% dos quadros", c["jogo_ms"]["p95"] + c["desenho_ms"]["media"], folga, "jogo", " ms")
            if c["placa_ms"]["media"] > 0:
                maximo(c["id"], "placa, em 95% dos quadros", c["placa_ms"]["p95"], folga, "placa", " ms")
            if c["memoria_mb"] > 0:
                maximo(c["id"], "memória", c["memoria_mb"], alvo["memoria_mb"], "memoria", " MB")
        if c["video_mb"] > 0:
            maximo(c["id"], "memória de vídeo", c["video_mb"], alvo["video_mb"], "video", " MB")
        for nome, chave in (("desenhos por quadro", "desenhos"), ("triângulos por quadro", "triangulos")):
            if chave in alvo and c[chave]["maior"] > 0:
                maximo(c["id"], nome, c[chave]["maior"], alvo[chave], "contagem")
    if not por_software:
        maximo("jogo", "abrir até o menu", relatorio["abrir_s"], alvo["abrir_s"], "abrir", " s")
    return achados


def segurando(cena):
    """Quem limita os quadros desta cena: a placa ou, no processador, o jogo ou o preparo do desenho."""
    partes = {"placa": cena["placa_ms"]["media"], "jogo": cena["jogo_ms"]["media"], "desenho": cena["desenho_ms"]["media"]}
    return "placa" if partes["placa"] > partes["jogo"] + partes["desenho"] else max(("jogo", "desenho"), key=partes.get)


def _br(numero):
    """1234567.8 → 1.234.568; 12.34 → 12,3; 0.85 → 0,85."""
    inteiro = abs(numero) >= 1000 or float(numero).is_integer()
    texto = f"{numero:,.0f}" if inteiro else f"{numero:.1f}" if abs(numero) >= 1 else f"{numero:.2f}".rstrip("0")
    return texto.translate(str.maketrans(",.", ".,"))


COLUNAS = [("cena", lambda c: c.get("id", "a volta toda")), ("quadros/s", lambda c: _br(c["fps"])), ("1% piores", lambda c: _br(c["fps_piores_1"])),
           ("jogo ms", lambda c: _br(c["jogo_ms"]["media"])), ("preparo ms", lambda c: _br(c["desenho_ms"]["media"])),
           ("placa ms", lambda c: _br(c["placa_ms"]["media"])), ("memória", lambda c: _br(c["memoria_mb"]) if "memoria_mb" in c else ""),
           ("vídeo", lambda c: _br(c["video_mb"]) if "video_mb" in c else ""), ("desenhos", lambda c: _br(c["desenhos"]["maior"])),
           ("triângulos", lambda c: _br(c["triangulos"]["maior"])), ("gente", lambda c: _br(c["gente"]["media"] + c["figurantes"]["media"])),
           ("carros", lambda c: _br(c["carros"]["media"])), ("células", lambda c: _br(c["celulas"]["media"]))]
SO_COM_PLACA = {"quadros/s", "1% piores", "jogo ms", "preparo ms", "placa ms", "memória"}


def mostrar(relatorio, alvo):
    """Imprime o relatório e a conferência; devolve quantas medidas ficaram fora da meta."""
    a, j = relatorio["aparelho"], relatorio["ajuste"]
    por_software = a["por_software"]
    base.titulo(f"{alvo['nome']}: {alvo['referencia']}")
    base.tabela([("Jogo", f"{relatorio['jogo']}, {relatorio['engine']}" + ("" if j["versao_exportada"] else ", no modo de desenvolvimento (mais lento)")),
                 ("Aparelho", ", ".join(str(x) for x in (a["modelo"], a["sistema"], a["processador"], a["placa"]) if x)),
                 ("Ajuste", f"perfil {j['perfil']}, {j['tela'][0]} × {j['tela'][1]}, escala {_br(j['escala'])}, {j['renderizador']}"),
                 ("Meta", f"{alvo['quadros']} quadros por segundo: {_br(1000 / alvo['quadros'] * alvo['folga'])} ms de processador e o mesmo de placa")])
    if por_software:
        print("  Sem placa de vídeo aqui: quadros, tempos e memória desta máquina não servem de medida. As contagens servem.")
    colunas = [c for c in COLUNAS if not (por_software and c[0] in SO_COM_PLACA)]
    base.titulo("Lugar por lugar")
    base.tabela([[c[0] for c in colunas]] + [[c[1](cena) for c in colunas] for cena in relatorio["cenas"] + [relatorio["total"]]])
    achados = conferir(relatorio, alvo)
    fora = [x for x in achados if not x.passou]
    base.titulo(f"Fora da meta: {len(fora)} de {len(achados)} medidas" if fora else f"Dentro da meta nas {len(achados)} medidas")
    grupos = {}
    for x in fora:
        grupos.setdefault((x.nome, x.mexer), []).append(x)
    linhas = []
    for (nome, mexer), dela in grupos.items():
        pior = max(dela, key=lambda x: x.excesso)
        linhas.append((nome, f"{pior.medido}, {pior.limite}", f"pior em {pior.onde}, de {len(dela)} lugares" if len(dela) > 1 else pior.onde,
                       "comece por " + ONDE_MEXER[mexer]))
    base.tabela(linhas)
    return len(fora)


def comparar(antes, depois):
    """O que mudou entre dois relatórios, cena a cena: o tamanho da mudança em cada medida que vale nos dois."""
    if antes["ajuste"]["perfil"] != depois["ajuste"]["perfil"] or antes["ajuste"]["tela"] != depois["ajuste"]["tela"]:
        print("  Atenção: perfil ou tela diferentes; a diferença não vem só do jogo.")
    medidas = [("desenhos", lambda c: c["desenhos"]["media"]), ("triângulos", lambda c: c["triangulos"]["media"]), ("vídeo", lambda c: c.get("video_mb", 0))]
    if not (antes["aparelho"]["por_software"] or depois["aparelho"]["por_software"]):
        medidas = [("quadros/s", lambda c: c["fps"]), ("jogo ms", lambda c: c["jogo_ms"]["media"]), ("placa ms", lambda c: c["placa_ms"]["media"]),
                   ("memória", lambda c: c.get("memoria_mb", 0))] + medidas
    velhas = {c["id"]: c for c in antes["cenas"]}
    linhas = [["cena"] + [m[0] for m in medidas]]
    for c in depois["cenas"]:
        if c["id"] in velhas:
            linhas.append([c["id"]] + [_mudanca(m[1](velhas[c["id"]]), m[1](c)) for m in medidas])
    base.titulo("O que mudou, do primeiro para o segundo")
    base.tabela(linhas)
    return linhas


def _mudanca(antes, depois):
    if not antes:
        return _br(depois)
    return f"{_br(antes)} → {_br(depois)} ({(depois / antes - 1) * 100:+.0f}%)"
