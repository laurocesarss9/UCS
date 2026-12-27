"""Laboratório dos plugins da Godot: cada um num projeto só dele, com um teste de uso, sem tocar no jogo.

engines/godot/plugins.json diz o que baixar e como conferir; engines/godot/<id>/teste.gd é o teste. O projeto nasce em
build/laboratorio/<id>, fora do Git, e pode ser aberto no editor: o que você criar nele fica, só o plugin, o teste e o
project.godot são refeitos quando mudam aqui.
"""

import hashlib
import os
import re
import shutil
import tempfile
import urllib.error
import urllib.request
import zipfile
from functools import lru_cache
from pathlib import Path, PurePosixPath

import base
import codigo
import ferramentas
import godot
import recursos

ORIGEM = "engines/godot"
ARQUIVO = f"{ORIGEM}/plugins.json"
PASTA = "build/laboratorio"
MAIOR = 1 << 30                                 # bytes: um zip que abre mais que isto não é o que se avaliou
FOTOS = "fotos"
FORA_DA_COPIA = ("Documentation/", "docs/", "library/", "engines/", ".claude/")
NO_JOGO = {"compila": "o jogo compila com ele na pasta", "quebra": "com ele na pasta, o jogo não compila"}


@lru_cache(maxsize=None)
def plugins():
    return base.ler_json(ARQUIVO)["plugins"]


def plugin(ident):
    if ident not in plugins():
        raise base.Aviso(f"o laboratório não tem `{ident}`. Tem: " + ", ".join(plugins()))
    return plugins()[ident]


def pasta(*partes):
    raiz = base.RAIZ / PASTA
    raiz.mkdir(parents=True, exist_ok=True)
    (raiz / ".gdignore").touch()
    return raiz.joinpath(*partes)


# --- Baixar e conferir ---
def resumo(conteudo):
    """SHA-256 dos nomes e dos bytes: não muda se o site comprimir o zip de outro jeito."""
    linhas = (f"{nome}\0{hashlib.sha256(corpo).hexdigest()}\n" for nome, corpo in sorted(conteudo.items()))
    return hashlib.sha256("".join(linhas).encode()).hexdigest()


def _baixar(parte):
    """O zip, uma vez só; fica guardado para refazer o projeto sem internet."""
    destino = pasta("baixados", parte["resumo"][:12] + ".zip")
    if not destino.is_file():
        print(f"baixando {parte['mb']} MB de {parte['url']}", flush=True)
        destino.parent.mkdir(exist_ok=True)
        with tempfile.TemporaryDirectory(dir=destino.parent) as provisoria:
            meio = Path(provisoria) / "parte.zip"
            try:
                with urllib.request.urlopen(parte["url"], timeout=300) as origem, open(meio, "wb") as saida:
                    shutil.copyfileobj(origem, saida)
            except urllib.error.URLError as erro:
                raise base.Aviso(f"não consegui baixar {parte['url']}: {erro.reason if hasattr(erro, 'reason') else erro}") from erro
            os.replace(meio, destino)
    return destino


def tirar(arquivo, parte):
    """{caminho no projeto: bytes} do que se usa do zip, conferido antes de gravar qualquer coisa."""
    with zipfile.ZipFile(arquivo) as z:
        entradas = [i for i in z.infolist() if not i.is_dir() and i.filename.startswith(parte["de"])]
        if sum(i.file_size for i in entradas) > MAIOR:
            raise base.Aviso(f"{parte['url']}: grande demais para ser o plugin avaliado")
        dentro = {i.filename[len(parte["de"]):]: z.read(i) for i in entradas}
    if any(".." in PurePosixPath(n).parts or PurePosixPath(n).is_absolute() for n in dentro):
        raise base.Aviso(f"{parte['url']}: há caminho para fora da pasta; nada foi gravado")
    if resumo(dentro) != parte["resumo"]:
        raise base.Aviso(f"{parte['url']}: não é o mesmo código que foi avaliado; nada foi gravado. Se for uma versão nova, avalie-a e "
                         f"troque `versao` e `resumo` em {ARQUIVO} (achado agora: {resumo(dentro)})")
    return {parte["para"] + nome: corpo for nome, corpo in dentro.items()}


def _instalar(ident, raiz):
    for parte in plugin(ident)["baixar"]:
        for nome, corpo in tirar(_baixar(parte), parte).items():
            (raiz / nome).parent.mkdir(parents=True, exist_ok=True)
            (raiz / nome).write_bytes(corpo)


# --- O projeto de cada um ---
def projeto(ident):
    """O texto do project.godot. Plugin não registra autoload pela linha de comando: vai escrito aqui."""
    p, nome = plugin(ident), ferramentas.ferramenta(ident)["nome"]
    secoes = {"application": {"config/name": f'"UCS, laboratório: {nome}"', "run/main_scene": '"res://teste.tscn"',
                              "config/features": f'PackedStringArray("{godot.VERSAO}", "Forward Plus")'},
              "autoload": {n: f'"*{c}"' for n, c in p.get("autoload", {}).items()},
              "editor_plugins": {"enabled": "PackedStringArray(" + ", ".join(f'"res://addons/{e}/plugin.cfg"' for e in p["editor"]) + ")"} if "editor" in p else {},
              **p.get("ajustes", {})}
    return "config_version=5\n" + "".join(f"\n[{s}]\n\n" + "".join(f"{k}={v}\n" for k, v in d.items()) for s, d in secoes.items() if d)


CENA = """[gd_scene load_steps=2 format=3]

[ext_resource type="Script" path="res://teste.gd" id="1"]

[node name="Teste" type="Node3D"]
script = ExtResource("1")
"""


def montar(ident):
    """Deixa o projeto pronto para abrir no editor ou testar. Devolve a pasta."""
    p, raiz = plugin(ident), pasta(ident)
    marca, certa = raiz / "montado.txt", "\n".join([*(b["resumo"] for b in p["baixar"]), projeto(ident)])
    if not marca.is_file() or marca.read_text(encoding="utf-8") != certa:
        for velha in (".godot", *(b["para"] for b in p["baixar"])):      # só o que veio do plugin: o resto pode ser de alguém
            shutil.rmtree(raiz / velha, ignore_errors=True)
        _instalar(ident, raiz)
        (raiz / "project.godot").write_text(projeto(ident), encoding="utf-8", newline="\n")
        (raiz / FOTOS).mkdir(exist_ok=True)
        (raiz / FOTOS / ".gdignore").touch()
        marca.write_text(certa, encoding="utf-8")
    for nome, texto in (("teste.tscn", CENA), ("lab.gd", base.ler(f"{ORIGEM}/lab.gd")), ("teste.gd", base.ler(f"{ORIGEM}/{ident}/teste.gd"))):
        (raiz / nome).write_text(texto, encoding="utf-8", newline="\n")
    for nome in p.get("dados", ()):
        do_jogo = recursos.pasta("base", recursos.MAPA) / nome
        if not do_jogo.is_file():
            import mapa
            print("tirando o relevo do jogo", flush=True)
            mapa._do_jogo(recursos.pasta("base"), ["relevo"])
        (raiz / "dados").mkdir(exist_ok=True)
        shutil.copyfile(do_jogo, raiz / "dados" / nome)
    return raiz


def _importar(raiz, nome):
    """Duas vezes, se preciso: com alguns plugins nativos a primeira importação termina o serviço e cai ao fechar."""
    for _ in range(2):
        r = godot.rodar(godot._jogo("--path", str(raiz), "--import"), f"{nome}_importar", 300, vigiar=False)
        if r.certo:
            break
    return r


def testar(ident, desenho=False):
    """Monta, importa e roda o teste de uso. Devolve (Resultado, nomes em conflito com o jogo)."""
    p, raiz = plugin(ident), montar(ident)
    r = _importar(raiz, f"laboratorio_{ident}")
    if not r.certo:
        r.motivo = r.motivo or "o Godot não importou o projeto do plugin"
        return r, []
    opcoes = ["--rendering-method", p["desenho"]] if desenho and "desenho" in p else []
    r = godot._julgar(godot.rodar(godot._jogo("--path", str(raiz), *opcoes, "res://teste.tscn", desenho=desenho), f"laboratorio_{ident}", 240))
    achado = re.search(r"^\[nomes\] (.*)$", r.texto(), re.M)
    iguais = conflitos(ident, achado.group(1).split() if achado else [])
    if r.certo and iguais != p.get("conflitos", []):
        r.motivo = f"os nomes em conflito com o jogo mudaram: {', '.join(iguais) or 'nenhum'}; corrija `conflitos` em {ARQUIVO}"
    return r, iguais


def conflitos(ident, nomes):
    """Nomes que o plugin traz e o jogo já usa: um só basta para os dois não caberem no mesmo projeto."""
    return sorted((set(nomes) | set(plugin(ident).get("autoload", {}))) & set(codigo.donos_de_classe()))


# --- Dentro de uma cópia do jogo ---
def no_jogo(ident):
    """Uma cópia do jogo com o plugin: os scripts ainda compilam? Devolve ("compila" ou "quebra", quantos com erro, erros)."""
    with tempfile.TemporaryDirectory(prefix="jogo_", dir=pasta()) as provisoria:
        raiz, nome = Path(provisoria), f"laboratorio_jogo_{ident}"
        for c in base.arquivos():
            if not c.startswith(FORA_DA_COPIA):
                (raiz / c).parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(base.RAIZ / c, raiz / c)
        prontos = base.RAIZ / ".godot" / "imported"
        if prontos.is_dir():      # as imagens e os sons já importados aqui não precisam ser de novo
            shutil.copytree(prontos, raiz / ".godot" / "imported")
        _instalar(ident, raiz)
        texto = (raiz / "project.godot").read_text(encoding="utf-8")
        linhas = "".join(f'{n}="*{c}"\n' for n, c in plugin(ident).get("autoload", {}).items() if n not in codigo.autoloads())
        texto = re.sub(r"(^\[autoload\]\n.*?)(?=^\[)", lambda m: m.group(1).rstrip("\n") + "\n" + linhas + "\n", texto, count=1, flags=re.M | re.S)
        (raiz / "project.godot").write_text(texto, encoding="utf-8", newline="\n")
        for _ in range(2):      # um nome repetido só troca de dono na segunda vez que o projeto abre
            _importar(raiz, nome)
        r = godot.rodar(godot._jogo("--path", str(raiz), "res://tools/check_scripts.tscn"), nome, 240, vigiar=False)
    texto = r.texto()
    achado = re.search(r"verificados, (\d+) com erro", texto)
    if not achado:
        raise base.Aviso(f"a cópia do jogo não chegou ao fim da conferência: veja {r.registro.relative_to(base.RAIZ)}")
    quantos = int(achado.group(1))
    erros = list(dict.fromkeys(l.strip() for l in texto.split("\n") if "Parse Error" in l or "SCRIPT ERROR" in l))
    return "quebra" if quantos else "compila", quantos, erros


# --- Conferência ---
def conferir():
    """Cada plugin do laboratório tem ferramenta no registro, com a mesma versão, e teste."""
    fora = []
    for ident, p in plugins().items():
        def falha(mensagem):
            fora.append(("erro", ARQUIVO, f"{ident}: {mensagem}"))      # noqa: B023
        f = ferramentas.todas().get(ident)
        if f is None or f["grupo"] != "godot":
            falha("não é uma ferramenta da Godot no registro")
        elif f["versao"] != p["versao"]:
            falha(f"versão {p['versao']}, mas o registro diz {f['versao']}")
        if not (base.RAIZ / ORIGEM / ident / "teste.gd").is_file():
            falha(f"falta {ORIGEM}/{ident}/teste.gd")
        if p.get("no_jogo") not in NO_JOGO:
            falha(f"no_jogo `{p.get('no_jogo')}` não existe (use {', '.join(NO_JOGO)})")
        for parte in p["baixar"]:
            if not parte["url"].startswith("https://") or not re.fullmatch(r"[0-9a-f]{64}", parte["resumo"]):
                falha("cada `baixar` precisa de um endereço https e do resumo do conteúdo")
    return fora
