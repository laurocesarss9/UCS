"""Base das ferramentas do estúdio: onde ficam as coisas, como ler e como comparar caminhos.

Só biblioteca padrão do Python (3.9 ou mais novo): nada para instalar, em qualquer sistema.
"""

import json
import os
import re
import shutil
import subprocess
import sys
import time
import unicodedata
from functools import lru_cache
from pathlib import Path

RAIZ = Path(__file__).resolve().parents[2]
DOCS = RAIZ / "Documentation"
REGISTRO = DOCS / "registry"

AREAS = "Documentation/registry/areas.json"
SISTEMAS = "Documentation/registry/systems.json"
IDS = "Documentation/registry/ids.csv"
VALORES = "Documentation/registry/gameplay_values.csv"
RECURSOS = "Documentation/registry/assets.csv"
CONTEUDO = "Documentation/registry/content_files.csv"
PLANILHA = "Documentation/registry/library.csv"
GDD = "Documentation/GDD.md"
ROADMAP = "Documentation/DEVELOPMENT_ROADMAP.md"
BATERIA = "tests/run_all.sh"
SAIDA = "build/estudio"      # registros, fotos e relatórios: fora do git, do pacote e da importação do Godot

# Pastas que não são do projeto, mesmo quando estão dentro dele.
IGNORADAS = {".git", ".godot", "build", "screenshots", "__pycache__", "worktrees"}


class Aviso(Exception):
    """Erro que se explica em uma linha, para quem está usando a ferramenta."""


def principal(raiz=RAIZ):
    """A cópia principal do repositório, mesmo quando esta é uma worktree (é lá que ficam as autorizações)."""
    marca = Path(raiz) / ".git"
    if marca.is_file():
        texto = marca.read_text(encoding="utf-8").strip()
        if texto.startswith("gitdir:"):
            alvo = Path(texto[7:].strip())
            if not alvo.is_absolute():
                alvo = (Path(raiz) / alvo).resolve()
            if alvo.parent.name == "worktrees":      # <principal>/.git/worktrees/<nome>
                return alvo.parents[2]
    return Path(raiz)


def ler(caminho):
    return (RAIZ / caminho).read_text(encoding="utf-8")


def ler_json(caminho):
    try:
        return json.loads(ler(caminho))
    except json.JSONDecodeError as erro:
        raise Aviso(f"{caminho}: JSON inválido na linha {erro.lineno}, coluna {erro.colno}: {erro.msg}") from erro


def gravar(caminho, texto):
    """Grava só quando muda; devolve True se mudou."""
    alvo = RAIZ / caminho
    if alvo.exists() and alvo.read_text(encoding="utf-8") == texto:
        return False
    alvo.parent.mkdir(parents=True, exist_ok=True)
    with open(alvo, "w", encoding="utf-8", newline="\n") as saida:
        saida.write(texto)
    return True


def trancar(caminho, esperar=True):
    """Tranca um arquivo só para este processo e o devolve aberto (fechar solta); None se está ocupado e não é para esperar."""
    aberto = open(caminho, "a+")      # noqa: SIM115 (fica aberto enquanto a tranca é nossa)
    try:
        if os.name == "nt":
            import msvcrt
            aberto.seek(0)
            msvcrt.locking(aberto.fileno(), msvcrt.LK_LOCK if esperar else msvcrt.LK_NBLCK, 1)
        else:
            import fcntl
            fcntl.flock(aberto, fcntl.LOCK_EX | (0 if esperar else fcntl.LOCK_NB))
        return aberto
    except OSError:
        aberto.close()
        return None


def trocar(caminho, texto):
    """Troca o conteúdo de um arquivo com volta: guarda antes uma cópia em build/estudio/copias e nunca deixa o arquivo pela metade.

    Devolve o caminho da cópia, ou "" se o arquivo ainda não existia."""
    alvo, copia = RAIZ / caminho, ""
    alvo.parent.mkdir(parents=True, exist_ok=True)
    if alvo.exists():
        guardada = saida("copias") / f"{time.strftime('%Y%m%d-%H%M%S')}-{time.time_ns() // 1000000 % 1000:03d}_{alvo.name}"
        shutil.copy2(alvo, guardada)
        copia = relativo(guardada)
    provisorio = alvo.with_name(f".{alvo.name}.{os.getpid()}")      # na mesma pasta: a troca é de uma vez só
    try:
        with open(provisorio, "w", encoding="utf-8", newline="\n") as saida_:
            saida_.write(texto)
        if alvo.exists():
            shutil.copymode(alvo, provisorio)
        os.replace(provisorio, alvo)
    finally:
        provisorio.unlink(missing_ok=True)
    return copia


def simples(texto):
    """Minúsculas e sem acento, para comparar o que alguém escreveu com o que está no projeto."""
    return "".join(c for c in unicodedata.normalize("NFD", texto.lower()) if unicodedata.category(c) != "Mn")


def esconder(pasta):
    """Cria uma pasta de resultados. Em `build/`, com `.gdignore`: sem ele, o Godot importa as imagens e as põe no pacote do jogo."""
    pasta.mkdir(parents=True, exist_ok=True)
    if pasta.is_relative_to(RAIZ / "build"):
        (pasta / ".gdignore").touch()
    return pasta


def saida(*partes):
    """Uma pasta de resultados em build/estudio, criada na hora."""
    alvo = esconder(RAIZ / SAIDA).joinpath(*partes)
    alvo.mkdir(parents=True, exist_ok=True)
    return alvo


@lru_cache(maxsize=None)
def arquivos():
    """Todos os arquivos do projeto (os do git mais os novos ainda não gravados), em ordem."""
    try:
        saida = subprocess.run(
            ["git", "-C", str(RAIZ), "ls-files", "-co", "--exclude-standard", "-z"],
            capture_output=True, check=True, timeout=30).stdout.decode("utf-8")
        lista = [a for a in saida.split("\0") if a and (RAIZ / a).is_file()]
        if lista:
            return tuple(sorted(set(lista)))
    except (OSError, subprocess.SubprocessError):
        pass
    lista = []
    for pasta, subpastas, nomes in os.walk(RAIZ):      # cópia sem git (um pacote, por exemplo)
        subpastas[:] = [s for s in subpastas if s not in IGNORADAS]
        base = Path(pasta).relative_to(RAIZ).as_posix()
        lista += [n if base == "." else f"{base}/{n}" for n in nomes]
    return tuple(sorted(lista))


@lru_cache(maxsize=None)
def _expressao(padrao):
    partes, i = [], 0
    while i < len(padrao):
        c = padrao[i]
        if padrao.startswith("**/", i):
            partes.append("(?:.*/)?")
            i += 3
            continue
        if padrao.startswith("**", i):
            partes.append(".*")
            i += 2
            continue
        if c == "*":
            partes.append("[^/]*")
        elif c == "?":
            partes.append("[^/]")
        elif c == "{":
            fim = padrao.index("}", i)
            partes.append("(?:" + "|".join(re.escape(p) for p in padrao[i + 1:fim].split(",")) + ")")
            i = fim
        else:
            partes.append(re.escape(c))
        i += 1
    return re.compile("".join(partes) + r"\Z")


def casa(padrao, caminho):
    """Como no .gitignore: `*` não atravessa pastas, `**` atravessa, `{a,b}` é um ou outro."""
    return _expressao(padrao).match(caminho) is not None


def tem_curinga(padrao):
    return any(c in padrao for c in "*?{")


def git(*argumentos):
    saida = subprocess.run(["git", "-C", str(RAIZ), *argumentos], capture_output=True, timeout=60)
    if saida.returncode:
        raise Aviso("git " + " ".join(argumentos) + ": " + saida.stderr.decode("utf-8", "replace").strip())
    return saida.stdout.decode("utf-8")


def alterados(base=None):
    """O que mudou desde `base` (um commit ou ramo) até agora, com o que ainda não foi gravado."""
    if base is None:
        base = "HEAD"
    elif subprocess.run(["git", "-C", str(RAIZ), "rev-parse", "-q", "--verify", base + "^{commit}"], capture_output=True).returncode:
        raise Aviso(f"não conheço o ramo ou commit `{base}` nesta cópia. Veja `git branch -a` e `git log --oneline`.")
    nomes = git("diff", "--name-only", "-z", base, "--").split("\0")
    nomes += git("ls-files", "-o", "--exclude-standard", "-z").split("\0")
    return sorted({n for n in nomes if n})


def relativo(caminho):
    """De qualquer jeito de escrever um caminho para o do projeto (`src/x.gd`); None se for de fora."""
    c = Path(str(caminho).replace("\\", "/").replace("res://", ""))
    if not c.is_absolute():
        c = RAIZ / c
    try:
        return Path(os.path.normpath(c)).relative_to(RAIZ).as_posix()
    except ValueError:
        return None


# --- Saída no terminal ---
_COR = sys.stdout.isatty() and not os.environ.get("NO_COLOR")


def cor(texto, codigo):
    return f"\033[{codigo}m{texto}\033[0m" if _COR else texto


def titulo(texto):
    print("\n" + cor(texto, "1"))


def tabela(linhas, recuo="  "):
    """Colunas alinhadas; a última corre solta."""
    if not linhas:
        return
    larguras = [max(len(str(l[i])) for l in linhas) for i in range(len(linhas[0]) - 1)]
    for l in linhas:
        print((recuo + "  ".join([str(c).ljust(w) for c, w in zip(l, larguras)] + [str(l[-1])])).rstrip())
