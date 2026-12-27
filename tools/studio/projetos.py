"""Os projetos da Unreal e da Unity: nascem do modelo de engines/<engine>/ e recebem o pacote de recursos.

O projeto de verdade mora fora desta pasta, no computador de quem tem o editor, com o Git dele. Levar de novo refaz só o
que é daqui, os scripts e o pacote: configuração, mapas e materiais são de quem trabalha lá. Nada é apagado.
"""

import json
import re
import shutil
import subprocess
import sys
from pathlib import Path

import base
import ferramentas
import recursos

MODELOS = "engines"
PACOTE = "Recursos"             # a pasta do pacote dentro do projeto
ENSAIO = "ensaio/"              # prova o modelo sem o editor: fica aqui
PODE_HAVER = {".git", ".gitignore", ".gitattributes", "README.md", "LICENSE"}      # repositório recém-criado ainda é pasta vazia
ENGINES = {
    "unreal": {"marca": "*.uproject", "daqui": "Content/Python/ucs_*.py", "abrir": "o arquivo .uproject"},
}


def engine(nome):
    if nome not in ENGINES:
        raise base.Aviso(f"`{nome}` não tem projeto-modelo. Tem: " + ", ".join(ENGINES))
    return ENGINES[nome]


def modelo(nome):
    """Os arquivos do modelo que vão para o projeto, contados a partir da pasta dele."""
    pasta = f"{MODELOS}/{nome}/"
    return [a[len(pasta):] for a in base.arquivos() if a.startswith(pasta) and not a.startswith(pasta + ENSAIO)]


# --- Levar para o projeto ---
def levar(nome, destino, pacote=None):
    """Cria o projeto ou atualiza o que é daqui. Devolve as linhas do que aconteceu."""
    e, alvo = engine(nome), Path(destino).expanduser().resolve()
    pacote = Path(pacote or base.RAIZ / recursos.SAIDA / nome)
    if not (pacote / "pacote.json").is_file():
        raise base.Aviso(f"falta o pacote da {ferramentas.ENGINES[nome]}: rode `ucs recursos-exportar --engines {nome}` e `ucs recursos-mapa --engines {nome}`")
    existe = _conferir_destino(nome, alvo)
    alvo.mkdir(parents=True, exist_ok=True)
    if base.RAIZ in alvo.parents:      # dentro de build/: sem isto, a Godot importaria o pacote para dentro do jogo
        (alvo / ".gdignore").touch()
    criados, refeitos, mantidos = [], [], []
    for arquivo in modelo(nome):
        origem, la = base.RAIZ / MODELOS / nome / arquivo, alvo / arquivo
        if la.is_file() and la.read_bytes() == origem.read_bytes():
            continue
        if base.casa(e["daqui"], arquivo):
            (refeitos if la.is_file() else criados).append(arquivo)
        elif la.is_file() or existe and base.casa(e["marca"], arquivo):      # o projeto pode ter outro nome: não nasce um segundo
            mantidos.append(arquivo)
            continue
        else:
            criados.append(arquivo)
        la.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(origem, la)
    linhas = [("atualizado: " if existe else "projeto novo: ") + str(alvo)]
    linhas += [f"{rotulo}: {', '.join(lista)}" for rotulo, lista in (
        ("criados", criados), ("refeitos", refeitos), ("diferentes do modelo, mantidos como estão", mantidos)) if lista]
    return linhas + _levar_pacote(nome, pacote, alvo / PACOTE)


def _conferir_destino(nome, alvo):
    """Há um projeto desta engine ali? Pasta com outra coisa dentro é recusada antes de escrever qualquer arquivo."""
    if (alvo == base.RAIZ or base.RAIZ in alvo.parents) and base.RAIZ / "build" not in alvo.parents:
        raise base.Aviso("o projeto mora fora da pasta do jogo, com o Git dele; para só experimentar, use uma pasta dentro de build/")
    if alvo.exists() and not alvo.is_dir():
        raise base.Aviso(f"{alvo} é um arquivo")
    if alvo.is_dir() and any(alvo.glob(engine(nome)["marca"])):
        return True
    outros = sorted(p.name for p in alvo.iterdir() if p.name not in PODE_HAVER) if alvo.is_dir() else []
    if outros:
        raise base.Aviso(f"{alvo} tem outras coisas ({', '.join(outros[:4])}) e não é um projeto da {ferramentas.ENGINES[nome]}: use uma pasta vazia")
    return False


def _levar_pacote(nome, pacote, alvo):
    """Só o que mudou. Os JSON vão por último: se a cópia parar no meio, o índice velho ainda combina com o que há lá."""
    daqui = sorted((p.relative_to(pacote) for p in pacote.rglob("*") if p.is_file()), key=lambda p: (p.suffix == ".json", p))
    novos = 0
    for c in daqui:
        origem, la = (pacote / c).stat(), alvo / c
        if la.is_file() and la.stat().st_size == origem.st_size and abs(la.stat().st_mtime - origem.st_mtime) < 2:      # o exFAT guarda de 2 em 2 s
            continue
        la.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(pacote / c, la)
        novos += 1
    linhas = [f"pacote: {novos} arquivo(s) levado(s), {len(daqui) - novos} já estava(m) em dia"]
    sobras = [p for p in alvo.rglob("*") if p.is_file() and p.relative_to(alvo) not in set(daqui)]
    if sobras:
        linhas.append(f"{len(sobras)} arquivo(s) em {PACOTE}/ não são mais do pacote (nada foi apagado): {sobras[0].relative_to(alvo).as_posix()}…")
    if not (pacote / "mapa.json").is_file():
        linhas.append(f"sem a cidade montada: rode `ucs recursos-mapa --engines {nome}` e leve de novo")
    return linhas


# --- Provar sem o editor ---
def ensaiar(nome):
    """Roda os scripts do modelo com o pacote de verdade. Devolve o código de saída."""
    engine(nome)
    pacote = base.RAIZ / recursos.SAIDA / nome
    if not (pacote / "mapa.json").is_file():
        raise base.Aviso(f"falta o pacote inteiro: rode `ucs recursos-exportar --engines {nome}` e `ucs recursos-mapa --engines {nome}`")
    return subprocess.run([sys.executable, str(base.RAIZ / MODELOS / nome / ENSAIO / "ensaiar.py"), str(pacote)], cwd=base.RAIZ).returncode


# --- Conferência ---
def _defeito(arquivo, texto):
    """O que impediria o arquivo de abrir, ou "". O .ini da Unreal aceita linha repetida e fica com a última, sem avisar."""
    try:
        if arquivo.endswith((".json", ".uproject", ".asmdef")):
            json.loads(texto)
        elif arquivo.endswith(".py"):
            compile(texto, arquivo, "exec")
    except (json.JSONDecodeError, SyntaxError) as erro:
        return f"linha {erro.lineno}: {erro.msg}"
    if arquivo.endswith(".ini"):
        secao, vistos = "", set()
        for l in texto.split("\n"):
            chave = (secao, l.partition("=")[0].strip())
            if l.startswith("["):
                secao = l.strip()
            elif re.match(r"[A-Za-z]", l):
                if chave in vistos:
                    return f"{secao} tem `{chave[1]}` duas vezes"
                vistos.add(chave)
    return ""


def conferir():
    """O modelo abre, e a versão da engine é a que o registro de ferramentas diz."""
    fora = []
    for nome in ENGINES:
        arquivos = modelo(nome)
        for a in arquivos:
            defeito = _defeito(a, base.ler(f"{MODELOS}/{nome}/{a}"))
            if defeito:
                fora.append(("erro", f"{MODELOS}/{nome}/{a}", defeito))
        esperada, dita = ferramentas.ferramenta(nome)["versao"], _versao(nome, arquivos)
        if dita != esperada:
            fora.append(("erro", f"{MODELOS}/{nome}", f"o modelo pede a versão {dita or '?'} e o registro diz {esperada}"))
        if "README.md" not in arquivos:
            fora.append(("erro", f"{MODELOS}/{nome}", "falta o README.md: é o guia de quem abre o projeto"))
    return fora


def _versao(nome, arquivos):
    marca = next((a for a in arquivos if base.casa(engine(nome)["marca"], a)), None)
    try:
        return json.loads(base.ler(f"{MODELOS}/{nome}/{marca}"))["EngineAssociation"] if marca else None
    except (json.JSONDecodeError, KeyError):
        return None
