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
FALTA_PROGRAMA = 3              # saída do ensaio da Unity numa máquina sem o .NET, que compila o C#
PODE_HAVER = {".git", ".gitignore", ".gitattributes", "README.md", "LICENSE"}      # repositório recém-criado ainda é pasta vazia
ENGINES = {
    "unreal": {"marca": "*.uproject", "daqui": "Content/Python/ucs_*.py", "abrir": "o arquivo .uproject"},
    "unity": {"marca": "ProjectSettings/ProjectVersion.txt", "daqui": "Packages/com.ucs.recursos/**", "abrir": "a pasta inteira, pelo Unity Hub"},
}
MANIFESTO = f"{MODELOS}/unity/Packages/manifest.json"
PACOTES_DA_UNITY = {            # ferramenta do registro → pacote do manifesto: as versões mudam juntas
    "urp": "com.unity.render-pipelines.universal", "input_system": "com.unity.inputsystem", "cinemachine": "com.unity.cinemachine",
    "ai_navigation": "com.unity.ai.navigation", "addressables": "com.unity.addressables",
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
        ("criados", criados), ("refeitos", refeitos), ("diferentes do modelo, mantidos como estão", mantidos),
        ("ATENÇÃO, de uma versão antiga do modelo (apague, se não forem seus)", _sobras(e["daqui"], alvo, modelo(nome)))) if lista]
    return linhas + _levar_pacote(nome, pacote, alvo / PACOTE)


def _sobras(daqui, alvo, arquivos):
    """Script nosso que o modelo não tem mais: na Unity, uma classe repetida impede o projeto inteiro de compilar."""
    raiz = alvo / daqui.partition("*")[0].rpartition("/")[0]      # só a nossa pasta: o projeto inteiro tem centenas de milhares de arquivos
    conhecidos = set(arquivos) | {p.as_posix() for a in arquivos for p in Path(a).parents}      # a Unity cria um .meta por arquivo e por pasta
    la = (p.relative_to(alvo).as_posix() for p in raiz.rglob("*") if p.is_file())
    return sorted(a for a in la if base.casa(daqui, a) and a.removesuffix(".meta") not in conhecidos)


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
    """Roda os scripts do modelo com o pacote de verdade. Devolve o código de saída: 0, passou; FALTA_PROGRAMA, não deu para rodar."""
    engine(nome)
    pacote = base.RAIZ / recursos.SAIDA / nome
    if not (pacote / "mapa.json").is_file():
        raise base.Aviso(f"falta o pacote inteiro: rode `ucs recursos-exportar --engines {nome}` e `ucs recursos-mapa --engines {nome}`")
    return subprocess.run([sys.executable, str(base.RAIZ / MODELOS / nome / ENSAIO / "ensaiar.py"), str(pacote)], cwd=base.RAIZ).returncode


def documentacao(nome, versao):
    """Pergunta à referência oficial se o que o modelo usa existe nesta versão: 0, tudo; 1, algo mudou; 2, não deu para ler."""
    engine(nome)
    conferidor = base.RAIZ / MODELOS / nome / ENSAIO / "documentacao.py"
    if not conferidor.is_file():
        raise base.Aviso(f"a {ferramentas.ENGINES[nome]} não precisa desta conferência: o nome que mudou aparece quando o editor compila os scripts")
    return subprocess.run([sys.executable, str(conferidor), versao], cwd=base.RAIZ).returncode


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
        if dita not in re.findall(r"[\d.]+", esperada):
            fora.append(("erro", f"{MODELOS}/{nome}", f"o modelo pede a versão {dita or '?'} e o registro diz {esperada}"))
        if "README.md" not in arquivos:
            fora.append(("erro", f"{MODELOS}/{nome}", "falta o README.md: é o guia de quem abre o projeto"))
    return fora + _pacotes_da_unity()


def _pacotes_da_unity():
    """Atualizou uma ferramenta no registro? O manifesto muda junto, e o contrário."""
    try:
        pedidos = json.loads(base.ler(MANIFESTO))["dependencies"]
    except (json.JSONDecodeError, KeyError):
        return []                                   # o arquivo quebrado já foi apontado
    fora = []
    for ident, pacote in PACOTES_DA_UNITY.items():
        esperada = ferramentas.ferramenta(ident)["versao"].split()[0]
        if not (pedidos.get(pacote, "") + ".").startswith(esperada + "."):
            fora.append(("erro", MANIFESTO, f"`{pacote}` está em {pedidos.get(pacote, 'nenhuma versão')} e o registro diz {esperada}"))
    return fora


def _versao(nome, arquivos):
    """A versão da engine que o modelo pede, com dois números, como a pessoa a vê no instalador."""
    marca = next((a for a in arquivos if base.casa(engine(nome)["marca"], a)), None)
    achada = re.search(r'(?:"EngineAssociation": "|m_EditorVersion: )(\d+\.\d+)', base.ler(f"{MODELOS}/{nome}/{marca}")) if marca else None
    return achada[1] if achada else None
