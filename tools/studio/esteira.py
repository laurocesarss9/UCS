"""O caminho de um recurso até as três engines: exportar do Godot, converter no Blender, conferir com outro leitor.

O que cada engine quer de cada tipo está em tools/pipeline/perfis.json. As fichas são de recursos.py; aqui ficam os
programas de fora: Godot, Blender (instalado ou como módulo do Python), Node com o validador da Khronos, e FFmpeg.
"""

import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import base
import ferramentas
import godot

CONVERSOR = "tools/pipeline/converter.py"
PEDIDO = "pedido.json"
PROCESSOS = 1 if os.environ.get(godot.EMPRESTADA) else 3      # dentro da bateria, uma etapa ocupa o lugar de um jogo só
CENARIO = ("objetos_urbanos", "vegetacao", "construcoes", "interiores")
VERSAO_DO_PYTHON = (3, 13)      # o módulo bpy só existe para uma versão do Python de cada vez


# --- O ambiente ---
def _python_do_ambiente():
    venv = ferramentas.ambiente() / "venv"
    return next((p for p in (venv / "bin" / "python", venv / "Scripts" / "python.exe") if p.is_file()), None)


def blender():
    """O comando que roda um script no Blender: o módulo do ambiente ou o programa instalado."""
    python = _python_do_ambiente()
    if python and ferramentas._no_ambiente("bpy"):
        return [str(python)]
    achado = ferramentas.achar(ferramentas.ferramenta("blender"))
    programa = os.environ.get("BLENDER") or (achado.onde if achado.estado == "sim" else "")
    if programa and Path(programa).is_file():
        return [programa, "-b", "--factory-startup", "--python-exit-code", "1", "-P"]
    raise base.Aviso("falta o Blender: rode `ucs instalar-pipeline`, ou instale o programa (blender.org) e aponte a variável BLENDER para ele")


def instalar():
    """Prepara build/pipeline: o Blender como módulo (cerca de 1 GB) e o validador de glTF. Devolve linhas do que fez."""
    pasta = ferramentas.ambiente()
    pasta.mkdir(parents=True, exist_ok=True)
    (pasta / ".gdignore").touch()
    feito = []
    if not ferramentas._no_ambiente("bpy"):
        feito.append(_instalar_blender(pasta))
    npm = shutil.which("npm")
    if not npm:
        feito.append("sem o Node.js (nodejs.org): a conferência do validador da Khronos fica de fora")
    elif not ferramentas._no_ambiente("node_modules/gltf-validator"):
        shutil.copy(base.RAIZ / "tools/pipeline/package.json", pasta / "package.json")
        _chamar([npm, "install", "--no-audit", "--no-fund", "--ignore-scripts", "--loglevel=error"], cwd=pasta)
        feito.append("validador de glTF instalado")
    if not shutil.which("ffmpeg"):
        feito.append("sem o FFmpeg (ffmpeg.org): textura e som não são convertidos")
    return feito or ["já estava tudo aqui"]


def _instalar_blender(pasta):
    if sys.version_info[:2] != VERSAO_DO_PYTHON:
        programa = ferramentas.achar(ferramentas.ferramenta("blender"))
        if programa.estado == "sim":
            return f"uso o Blender instalado ({programa.onde})"
        return (f"o módulo do Blender pede o Python {'.'.join(map(str, VERSAO_DO_PYTHON))} e este é o {sys.version.split()[0]}: "
                "instale o Blender (blender.org), que serve do mesmo jeito")
    print("baixando o Blender como módulo do Python (cerca de 1 GB instalado)", flush=True)
    _chamar([sys.executable, "-m", "venv", str(pasta / "venv")])
    _chamar([str(_python_do_ambiente()), "-m", "pip", "install", "--quiet", "--disable-pip-version-check", "-r",
             str(base.RAIZ / "tools/pipeline/requisitos.txt")])
    return f"Blender {ferramentas._no_ambiente('bpy')} instalado como módulo"


def _chamar(comando, cwd=None, limite=1800):
    r = subprocess.run(comando, cwd=cwd, capture_output=True, text=True, timeout=limite, stdin=subprocess.DEVNULL)
    if r.returncode:
        raise base.Aviso(f"{Path(comando[0]).name} saiu com {r.returncode}: " + (r.stderr or r.stdout).strip()[-600:])
    return r.stdout


# --- Dividir o trabalho ---
def _em_paralelo(tarefas):
    """Roda até PROCESSOS ao mesmo tempo. Cada tarefa abre um programa: as linhas do Python só esperam."""
    with ThreadPoolExecutor(PROCESSOS) as grupo:
        return list(grupo.map(lambda t: t(), tarefas))


def _fatias(lista, minimo=6):
    """Até PROCESSOS pedaços parecidos, alternados (os pesados não caem todos no mesmo)."""
    quantas = max(1, min(PROCESSOS, len(lista) // minimo))
    return [lista[i::quantas] for i in range(quantas)]


# --- 1. Do Godot para a base ---
def exportar_base(pasta, categorias, ids=()):
    """Grava em `pasta`/<categoria> o que nasce do código. As texturas vão antes, porque as construções as usam."""
    precisa = any(c in CENARIO for c in categorias)
    if "texturas" in categorias or precisa and _texturas_velhas(pasta):
        _exportar(pasta, ["texturas"], ids if "texturas" in categorias else (), desenho=True)
    outras = [c for c in categorias if c != "texturas"]
    grupos = [[c for c in outras if c in g] for g in (CENARIO, ("personagens", "calibracao"), ("animacoes", "veiculos"))]
    _em_paralelo([lambda g=g: _exportar(pasta, g, ids) for g in grupos if g])


def _texturas_velhas(pasta):
    """As superfícies pintadas são mais antigas do que o código que as pinta?"""
    feito = pasta / "texturas" / "manifesto.json"
    fontes = [base.RAIZ / c for c in base.arquivos() if c.startswith(("shaders/", "tools/export/surface_"))]
    return not feito.is_file() or feito.stat().st_mtime < max(f.stat().st_mtime for f in fontes)


def _exportar(pasta, categorias, ids, desenho=False):
    comando = godot._jogo("--path", ".", "res://tools/export/export_resources.tscn", "--", str(pasta),
                          "--categorias=" + ",".join(categorias), *(["--ids=" + ",".join(ids)] if ids else []), desenho=desenho)
    r = godot.rodar(comando, "exportar_" + "_".join(categorias), 600)
    if not r.certo or "fim, 0 falha(s)" not in r.texto():
        raise base.Aviso(f"a exportação de {', '.join(categorias)} falhou ({r.motivo or r.codigo}):\n" + "\n".join(r.linhas(12)))


# --- 2. Da base para cada engine ---
def converter(trabalhos):
    """Passa os trabalhos pelo Blender, em até PROCESSOS de cada vez. Devolve um resultado por trabalho, na mesma ordem, com `erro` se
    falhou."""
    if not trabalhos:
        return []
    comando = blender()
    feitos = sum(_em_paralelo([lambda f=f: _converter(comando, f) for f in _fatias(trabalhos)]), [])
    por_saida = {d["saida"]: d for d in feitos}
    return [por_saida[t["saida"]] for t in trabalhos]


def rodar_no_blender(roteiro, pedido, comando=None):
    """Roda um roteiro de tools/pipeline com o pedido em JSON. Devolve o processo, já terminado."""
    comando = comando or blender()
    with tempfile.TemporaryDirectory(prefix="ucs-esteira-") as pasta:
        arquivo = Path(pasta) / PEDIDO
        arquivo.write_text(json.dumps(pedido, ensure_ascii=False), encoding="utf-8")
        separador = ["--"] if "-b" in comando else []
        return subprocess.run([*comando, str(base.RAIZ / roteiro), *separador, str(arquivo)], capture_output=True, text=True, cwd=pasta,
                              stdin=subprocess.DEVNULL, timeout=1800, env={**os.environ, "PYTHONDONTWRITEBYTECODE": "1"})


def _converter(comando, trabalhos):
    r = rodar_no_blender(CONVERSOR, {"trabalhos": trabalhos}, comando)
    feitos = {d["saida"]: d for d in (json.loads(l[1:]) for l in r.stdout.split("\n") if l.startswith("@{"))}
    calou = (r.stderr or r.stdout).strip()[-400:]
    return [feitos.get(t["saida"], {"id": t["id"], "saida": t["saida"], "erro": f"o Blender parou antes ({r.returncode}): {calou}"})
            for t in trabalhos]


# --- 3. Conferir com quem não gravou ---
def conferir_medidas(lista):
    """Abre cada arquivo no Godot e refaz a conta da engine: caixa, triângulos, peças, ossos e juntas. Devolve {arquivo: erro}."""
    def uma(n, fatia):
        arquivo = base.saida("esteira") / f"lista_{os.getpid()}_{n}.json"
        arquivo.write_text(json.dumps(fatia, ensure_ascii=False), encoding="utf-8")
        r = godot.rodar(godot._jogo("--path", ".", "res://tools/export/check_resources.tscn", "--", str(arquivo)), f"conferir_recursos_{n}", 600)
        arquivo.unlink()
        texto = r.texto()
        if r.motivo or f"[confere] {len(fatia)} arquivos" not in texto:
            raise base.Aviso(f"a conferência dos recursos parou ({r.motivo or r.codigo}):\n" + "\n".join(r.linhas(12)))
        return [l[len("[confere] ERRO "):].split(": ", 1) for l in texto.split("\n") if l.startswith("[confere] ERRO ")]
    if not lista:
        return {}
    return dict(sum(_em_paralelo([lambda n=n, f=f: uma(n, f) for n, f in enumerate(_fatias(lista, 20))]), []))


def validar_gltf(arquivos):
    """O validador da Khronos. Devolve [resultado por arquivo], ou None se ele não está instalado."""
    node = shutil.which("node")
    if not node or not ferramentas._no_ambiente("node_modules/gltf-validator"):
        return None

    def uma(fatia):
        r = subprocess.run([node, str(base.RAIZ / "tools/pipeline/validar_gltf.mjs"), str(ferramentas.ambiente()), *map(str, fatia)],
                           capture_output=True, text=True, stdin=subprocess.DEVNULL, timeout=900)
        return [json.loads(l) for l in r.stdout.split("\n") if l.startswith("{")]
    return sum(_em_paralelo([lambda f=f: uma(f) for f in _fatias(list(arquivos), 20)]), []) if arquivos else []


def cronometro():
    inicio = time.monotonic()
    return lambda: f"{time.monotonic() - inicio:.0f} s"
