#!/usr/bin/env python3
"""Ensaia o projeto da Unity sem a Unity:

    python3 engines/unity/ensaio/ensaiar.py <pasta do pacote>

Compila os scripts com o C# que a Unity 6.7 usa, contra a engine de mentira de motor/, e roda com o pacote de verdade o que se
faz no editor: preparar o projeto, importar tudo, importar de novo, montar a cidade, montar de novo; e no jogo: carregar e
soltar os quadrados em volta de quem anda e medir o desempenho. No fim, estraga uma coisa por vez, para saber se os scripts
percebem.

O comportamento da Unity é imitado: aprovado aqui quer dizer "pronto para tentar no editor", não "funciona na Unity".
Precisa do SDK do .NET 8 (no Ubuntu, `apt install dotnet-sdk-8.0`), e só na primeira vez baixa o Json.NET.
"""

import json
import os
import re
import shutil
import subprocess
import sys
from concurrent.futures import ProcessPoolExecutor, ThreadPoolExecutor
from pathlib import Path

sys.dont_write_bytecode = True
AQUI = Path(__file__).resolve().parent
RAIZ = AQUI.parents[2]
SAIDA = RAIZ / "build/ensaio-unity"
RECURSOS = AQUI.parent / "Packages/com.ucs.recursos"
sys.path[:0] = [str(AQUI.parents[1]), str(RAIZ / "tools/studio")]

import leitores  # noqa: E402

ADDRESSABLES = "UCS_ADDRESSABLES"
SEM_COMPILADOR = 3          # código de saída: quem chama sabe que não foi defeito
ONDE_MORA = {               # espaço de nomes → o que o .asmdef tem de citar para o código enxergar
    "TMPro": "Unity.TextMeshPro", "UnityEngine.UI": "UnityEngine.UI", "UnityEngine.EventSystems": "UnityEngine.UI",
    "UnityEngine.InputSystem": "Unity.InputSystem", "UnityEngine.Rendering.Universal": "Unity.RenderPipelines.Universal.Runtime",
    "UnityEngine.AddressableAssets": "Unity.Addressables", "UnityEngine.ResourceManagement": "Unity.ResourceManager",
    "UnityEditor.AddressableAssets": "Unity.Addressables.Editor", "Newtonsoft.Json": "Newtonsoft.Json.dll", "UCS": "UCS.Recursos",
}


def ler(arquivo):
    """O que a Unity acharia no FBX, nas unidades e nos eixos dele."""
    f = leitores.fbx(arquivo)
    nomes = list(f["lugares"])
    tipos = dict(f["nos"])
    nos = [{"nome": n, "tipo": tipos[n], "pai": nomes.index(pai) if pai else -1, "pos": pos, "giro": giro, "escala": escala}
           for n, (pai, pos, giro, escala) in f["lugares"].items()]
    malhas = []
    for nome, m in f["malhas"].items():
        metro = [e * f["unidade"] for e in f["lugares"][nome][3]]
        menor, maior = ([v / k for v, k in zip(canto, metro)] for canto in m.caixa)
        malhas.append({"no": nomes.index(nome), "min": menor, "max": maior, "triangulos": m.por_material, "pele": bool(f["ossos"])})
    return {"unidade": f["unidade"], "segundos": f["segundos"], "nos": nos, "malhas": malhas}


def modelos(pacote):
    """Lê os FBX do pacote, menos os que já leu. Devolve o arquivo com todos."""
    onde = SAIDA / "modelos.json"
    antes = json.loads(onde.read_text(encoding="utf-8")) if onde.is_file() else {}
    fora, novos = {}, {}
    for arquivo in sorted(pacote.rglob("*.fbx")):
        nome, marca = arquivo.relative_to(pacote).as_posix(), [arquivo.stat().st_size, arquivo.stat().st_mtime]
        if antes.get(nome, {}).get("marca") == marca:
            fora[nome] = antes[nome]
        else:
            novos[nome] = marca
    if novos:
        with ProcessPoolExecutor(max_workers=min(3, os.cpu_count() or 1)) as gente:
            for nome, lido in zip(novos, gente.map(ler, [pacote / n for n in novos], chunksize=4)):
                fora[nome] = {**lido, "marca": novos[nome]}
        onde.parent.mkdir(parents=True, exist_ok=True)
        onde.write_text(json.dumps(fora), encoding="utf-8")
    return onde


def referencias():
    """O .asmdef cita tudo o que o código usa? Sem isso a Unity não compila, e o erro dela não diz o que falta."""
    faltam = []
    for asmdef in sorted(RECURSOS.glob("*/*.asmdef")):
        d = json.loads(asmdef.read_text(encoding="utf-8"))
        tem = set(d["references"]) | set(d["precompiledReferences"]) | {d["name"]}
        for cs in sorted(asmdef.parent.rglob("*.cs")):
            codigo = cs.read_text(encoding="utf-8")
            for usa in re.findall(r"^using (?:static )?([\w.]+);", codigo, re.M) + (["UCS"] if asmdef.parent.name == "Editor" else []):
                devia = next((ONDE_MORA[n] for n in sorted(ONDE_MORA, key=len, reverse=True) if usa == n or usa.startswith(n + ".")), None)
                if devia and devia not in tem and usa != d["rootNamespace"]:
                    faltam.append(f"{asmdef.name} não cita {devia}, que {cs.name} usa")
    return faltam


def componentes():
    """Cada componente mora sozinho, num arquivo com o nome dele? Fora disso o editor funciona, e o jogo montado fecha ao abrir."""
    pais = {"MonoBehaviour", "ScriptableObject", "StateMachineBehaviour", "UIBehaviour", "OnScreenControl"}
    faltam = []
    for cs in sorted((RECURSOS / "Runtime").rglob("*.cs")):
        achados = [nome for nome, pai in re.findall(r"\bclass (\w+)\s*:\s*([\w.]+)", cs.read_text(encoding="utf-8")) if pai.split(".")[-1] in pais]
        faltam += [f"{cs.name}: {nome} precisa de um arquivo só dele, {nome}.cs" for nome in achados if len(achados) > 1 or nome != cs.stem]
    return faltam


def dotnet(*pedido, calado=True):
    ambiente = {**os.environ, "DOTNET_CLI_TELEMETRY_OPTOUT": "1", "DOTNET_NOLOGO": "1", "DOTNET_SKIP_FIRST_TIME_EXPERIENCE": "1", "DOTNET_ROLL_FORWARD": "Major"}
    return subprocess.run(["dotnet", *map(str, pedido)], cwd=AQUI / "projetos", env=ambiente, capture_output=calado, text=True)


def compilar(chaves=""):
    """Compila o ensaio, com ou sem definições do Player. Devolve o que o compilador reclamou."""
    r = dotnet("build", "Ensaio.csproj", "-v", "q", "-nologo", f"-p:Chaves={chaves}", f"-p:Saida={SAIDA / chaves}/")
    queixas = {re.sub(r" \[[^\]]*\]$", "", l.strip()) for l in (r.stdout + r.stderr).splitlines() if re.search(r": (error|warning) ", l)}
    return sorted(queixas) or (["o ensaio não compilou"] if r.returncode else [])


def rodar(pacote, lidos, chaves=""):
    return dotnet(SAIDA / chaves / "bin/Ensaio/Debug/net8.0/Ensaio.dll", pacote, lidos, SAIDA / chaves / "projeto", AQUI.parent, calado=bool(chaves))


def main(pasta):
    pacote = Path(pasta).resolve()
    if not (pacote / "mapa.json").is_file():
        print(f"{pacote} não tem o pacote com a cidade: ucs recursos-exportar --engines unity e ucs recursos-mapa --engines unity")
        return 1
    if not shutil.which("dotnet"):
        print("falta o SDK do .NET 8, que compila o C#. No Ubuntu: apt install dotnet-sdk-8.0. Nos outros: https://dotnet.microsoft.com/download")
        return SEM_COMPILADOR
    SAIDA.mkdir(parents=True, exist_ok=True)
    (SAIDA / ".gdignore").touch()                   # o projeto do ensaio tem centenas de modelos, que o Godot importaria
    # O carregamento pelo Addressables é opcional, e por isso tem um ensaio só dele, ao lado do outro: ninguém o veria quebrar.
    with ThreadPoolExecutor() as lado:
        faltam = referencias() + componentes() + [q for queixas in lado.map(compilar, ("", ADDRESSABLES)) for q in queixas]
        for f in dict.fromkeys(faltam):
            print("  FALHOU  " + f)
        if faltam:
            return 1
        lidos = modelos(pacote)
        outro = lado.submit(rodar, pacote, lidos, ADDRESSABLES)
        codigos = [rodar(pacote, lidos).returncode, outro.result().returncode]
    print(outro.result().stdout, end="")
    return max(codigos) or relatorio(SAIDA / "projeto")


def relatorio(projeto):
    """O relatório de desempenho que o jogo gravou abre na mesma ferramenta que lê o da base?"""
    import base
    import desempenho
    arquivo = max((projeto / "dados_do_jogo/desempenho").glob("*.json"), key=lambda a: a.name)
    try:
        lido = desempenho.ler(arquivo)
        desempenho.conferir(lido, desempenho.classe_do(lido))
    except (base.Aviso, KeyError, TypeError) as erro:
        print(f"  FALHOU  `ucs desempenho` não abriu {arquivo.name}: {erro!r}")
        return 1
    print(f"o relatório de desempenho abre em `ucs desempenho`, com {len(lido['cenas'])} lugares")
    return 0


if __name__ == "__main__":
    if len(sys.argv) != 2:
        print(__doc__)
        sys.exit(2)
    sys.exit(main(sys.argv[1]))
