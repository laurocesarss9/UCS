"""Abrir o Godot do jeito certo: importar, compilar, testar, fotografar e medir, sem travar a máquina.

- No máximo três jogos abertos ao mesmo tempo (variável UCS_VAGAS): quem chega depois espera a vez, mesmo de outro agente.
- Um script que não compila deixa a cena parada para sempre: aqui o registro é lido enquanto o jogo roda, e ele é
  encerrado no primeiro erro de script.
- Um teste só passou se o jogo saiu com 0 e disse quantas verificações fez (nome de caso errado daria zero e "passaria").
"""

import hashlib
import os
import platform
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import urllib.request
import zipfile
from pathlib import Path

import base
import codigo
import conteudo
import registro

VERSAO = "4.8"
VAGAS = max(1, int(os.environ.get("UCS_VAGAS", "3")))
ERRO_DE_SCRIPT = re.compile(r"Parse Error|SHADER ERROR|SCRIPT ERROR|Failed to load script")
RUIDO = re.compile(r"^\s*$|ALSA|audio_driver|resources still in use|ObjectDB instances|Dangling function|at: (clear|cleanup)\b|"
                   r"status < 0|set_use_vsync|viewport_set_screen_space_aa|Lavapipe|Vulkan \d|OpenGL API|Godot Engine v|"
                   r"^\[(CityLayout|World|nomes)\]|^\[ *(\d+%|DONE) *\]")
COR = re.compile(r"\x1b\[[0-9;]*m")
FIM_DE_TESTE = re.compile(r"^\[[^\]\n]+\] [^\n]*?(\d+) verificações", re.M)
IMPORTADOS = (".ogg", ".wav", ".png", ".svg", ".woff2", ".glb", ".gltf")

BAIXAR = "https://github.com/godotengine/godot/releases/download/4.8-stable/"
OFICIAIS = {      # SHA-512 do SHA512-SUMS.txt oficial da 4.8-stable
    "x86_64": ("Godot_v4.8-stable_linux.x86_64.zip", "3b56f9fe8f0ea24c9af9ed820d6f7897664aef4aa0fba5fa8cfc2ed6022782bb"
               "a1a7a1ca69b940e680b0e942b3e154c651db1609c9eb9c96f31f2fad8352193b"),
    "aarch64": ("Godot_v4.8-stable_linux.arm64.zip", "c137be7214ece88592209cb92d9b6e23c841941a2ddd919469232cff6acd284d"
                "9122cdec958bc791277da62b0520d828c370894601cbffc087054bcfa90a289c"),
}


def executavel():
    achado = os.environ.get("GODOT") or shutil.which("godot") or shutil.which("godot4")
    if not achado:
        raise base.Aviso("não achei o Godot. No Linux: `python3 tools/studio/ucs.py instalar-godot`. No Windows e no macOS, baixe a "
                         f"{VERSAO} em godotengine.org e aponte a variável GODOT para ele.")
    return achado


# --- A vez de cada um ---
EMPRESTADA = "UCS_VAGA_EMPRESTADA"      # a bateria já segura as vagas: a etapa que abre jogo por aqui usa só a que é dela


class Vagas:
    """Segura `quantas` das vagas de jogo desta máquina. Quem está esperando segura a fila, para dois não se travarem.

    Dentro da bateria, a etapa que abre jogos por aqui já está na vaga dela: abre um de cada vez, sem entrar na fila de fora."""

    def __init__(self, quantas=1):
        self.dona = os.environ.get(EMPRESTADA, "")
        self.total = 1 if self.dona else VAGAS
        self.quantas = min(quantas, self.total)
        self.presas = []

    def __enter__(self):
        pasta = Path(tempfile.gettempdir()) / ("ucs-vagas" + (f"-{self.dona}" if self.dona else ""))
        pasta.mkdir(exist_ok=True)
        fila = self._trancar(pasta / "fila", esperar=True)
        avisou, desde = False, time.monotonic()
        while len(self.presas) < self.quantas:
            for i in range(self.total):
                vaga = self._trancar(pasta / f"vaga{i}", esperar=False)
                if vaga:
                    self.presas.append(vaga)
                    break
            else:
                if not avisou and not self.dona and time.monotonic() - desde > 2:
                    print(f"(esperando a vez: já há {VAGAS} jogos abertos nesta máquina)", flush=True)
                    avisou = True
                time.sleep(0.3)
        fila.close()
        return self

    def __exit__(self, *_):
        for vaga in self.presas:
            vaga.close()
        self.presas = []

    @staticmethod
    def _trancar(caminho, esperar):
        aberto = open(caminho, "a+")      # noqa: SIM115 (fica aberto enquanto a vaga é nossa)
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


# --- Rodar com vigia ---
class Resultado:
    def __init__(self, codigo_de_saida, motivo, registro_, segundos):
        self.codigo, self.motivo, self.registro, self.segundos = codigo_de_saida, motivo, registro_, segundos

    @property
    def certo(self):
        return self.codigo == 0 and not self.motivo

    def texto(self):
        return COR.sub("", self.registro.read_text(encoding="utf-8", errors="replace"))

    def linhas(self, quantas=40):
        """O que interessa do registro: sem o ruído conhecido, com os erros sempre à vista."""
        uteis = [l for l in self.texto().split("\n") if not RUIDO.search(l)]
        if len(uteis) <= quantas:
            return uteis
        graves = [l for l in uteis[:-quantas] if ERRO_DE_SCRIPT.search(l) or "FALHA" in l]
        return graves[:12] + ["[...]"] + uteis[-quantas:]


def rodar(comando, nome, limite=600, vigiar=True, ambiente=None, vagas=1):
    """Roda um comando com registro em build/estudio/registros, limite de tempo e fim no primeiro erro de script."""
    alvo = base.saida("registros") / f"{nome}.log"
    motivo = ""
    with Vagas(vagas), open(alvo, "wb") as saida:
        inicio = time.monotonic()
        extra = {} if os.name == "nt" else {"start_new_session": True}
        processo = subprocess.Popen(comando, cwd=base.RAIZ, stdout=saida, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL,
                                    env={**os.environ, **(ambiente or {})}, **extra)
        lido = 0
        try:
            while processo.poll() is None:
                time.sleep(0.2)
                if time.monotonic() - inicio > limite:
                    motivo = f"passou de {limite} s"
                elif vigiar:
                    with open(alvo, "rb") as leitura:
                        leitura.seek(max(0, lido - 80))
                        novo = leitura.read()
                        lido = leitura.tell()
                    if ERRO_DE_SCRIPT.search(novo.decode("utf-8", "replace")):
                        motivo = "erro de script"
                        time.sleep(0.4)      # o resto da mensagem
                if motivo:
                    _encerrar(processo)
        except KeyboardInterrupt:
            _encerrar(processo)
            raise
    return Resultado(processo.returncode, motivo, alvo, time.monotonic() - inicio)


def _encerrar(processo):
    """Encerra o jogo e o que ele abriu (a tela virtual, por exemplo): só este processo, nunca os dos outros."""
    try:
        if os.name == "nt":
            processo.kill()
        else:
            os.killpg(processo.pid, signal.SIGTERM)
        processo.wait(5)
    except (OSError, subprocess.TimeoutExpired):
        processo.kill()
        processo.wait()


def _jogo(*argumentos, desenho=False, tela="1280x720x24"):
    """O comando do Godot; com desenho e sem monitor (servidor), numa tela virtual."""
    comando = [executavel(), *([] if desenho else ["--headless"]), *argumentos]
    if desenho and sys.platform.startswith("linux") and not (os.environ.get("DISPLAY") or os.environ.get("WAYLAND_DISPLAY")):
        if not shutil.which("xvfb-run"):
            raise base.Aviso("sem monitor e sem `xvfb-run`: instale xvfb e mesa-vulkan-drivers (veja TESTING_GUIDE.md)")
        comando = ["xvfb-run", "-a", "-s", f"-screen 0 {tela}", *comando]
    return comando


# --- Importar e compilar ---
def falta_importar():
    """Por que o projeto precisa ser importado agora; vazio se não precisa."""
    cache = base.RAIZ / ".godot" / "global_script_class_cache.cfg"
    if not cache.is_file():
        return "ainda não foi importado aqui"
    conhecidas = cache.read_text(encoding="utf-8")
    fechadas = tuple(c[:-len(".gdignore")] for c in base.arquivos() if c.endswith("/.gdignore"))      # o Godot não entra nelas
    for c in base.arquivos():
        if c.startswith(fechadas):
            continue
        if c.endswith((".gd", ".gdshader")):
            if not (base.RAIZ / (c + ".uid")).is_file():
                return f"{c} é novo"
            if c.endswith(".gd"):
                achado = re.search(r"^class_name (\w+)", base.ler(c), re.M)
                if achado and f'"path": "res://{c}"' not in conhecidas:
                    return f"a classe {achado.group(1)} é nova ou mudou de lugar"
        elif c.endswith(IMPORTADOS) and not c.startswith("tools/"):
            importado = base.RAIZ / (c + ".import")
            if not importado.is_file() or (base.RAIZ / c).stat().st_mtime > cache.stat().st_mtime:
                return f"{c} é novo ou mudou"
    return ""


def importar():
    r = rodar([*_jogo("--path", ".", "--import")], "importar", 300, vigiar=False)
    cache = base.RAIZ / ".godot" / "global_script_class_cache.cfg"
    if cache.is_file():
        os.utime(cache)
    base.arquivos.cache_clear()
    return r


def compilar():
    """Importa se for preciso e compila todos os scripts. Devolve (certo, linhas)."""
    motivo = falta_importar()
    if motivo:
        print(f"importando ({motivo})...", flush=True)
        importar()
    r = rodar(_jogo("--path", ".", "res://tools/check_scripts.tscn"), "compilar", 180, vigiar=False)
    linhas = [l.strip() for l in r.texto().split("\n") if re.search(r"Parse Error|SCRIPT ERROR|at: GDScript|ERRO|verificados", l)]
    linhas = list(dict.fromkeys(linhas))
    return any(" 0 com erro" in l for l in linhas), linhas


# --- Testes ---
def casos(nome):
    """Os casos de um teste (`const CASES`), ou [] se ele não se divide."""
    achado = re.search(r"^const CASES := \[(.*?)\]", base.ler(f"tests/{nome}_test.gd"), re.M | re.S)
    return re.findall(r'"(_\w+)"', achado.group(1)) if achado else []


def teste(nome, argumentos, limite=600):
    nome = re.sub(r"_test$", "", nome)
    if nome == "dados":
        r = rodar(_jogo("--path", ".", "res://tests/validate_data.tscn"), "dados", limite)
        return _julgar(r)
    if not (base.RAIZ / f"tests/{nome}_test.tscn").is_file():
        nomes = sorted(c[6:-10] for c in base.arquivos() if re.fullmatch(r"tests/\w+_test\.tscn", c))
        raise base.Aviso(f"não há teste `{nome}`. Existem: dados, " + ", ".join(nomes))
    conhecidos = casos(nome)
    for a in argumentos:
        if a.startswith("_") and a not in conhecidos:
            raise base.Aviso(f"`{a}` não é um caso de {nome}. Casos: " + (" ".join(conhecidos) or "este teste não se divide"))
    r = rodar(_jogo("--fixed-fps", "60", "--path", ".", f"res://tests/{nome}_test.tscn", "--", *argumentos), f"teste_{nome}", limite)
    return _julgar(r)


def _julgar(r):
    achado = None
    for achado in FIM_DE_TESTE.finditer(r.texto()):
        pass
    if not r.motivo:
        if achado is None:
            r.motivo = "não chegou ao fim (sem a linha com o total de verificações)"
        elif achado.group(1) == "0":
            r.motivo = "não verificou nada"
    return r


def bateria(filtro=None, nome="bateria"):
    """A bateria inteira ou só as etapas que casam com `filtro`. Devolve (código, pasta dos registros)."""
    bash = shutil.which("bash")
    if not bash:
        raise base.Aviso("a bateria precisa do bash (no Windows, o do Git)")
    texto = base.ler(base.BATERIA)
    roteiro = base.RAIZ / base.BATERIA
    quantas = VAGAS
    if filtro is not None:
        escolhidas = [e for e in registro.etapas() if filtro(e)]
        if not escolhidas:
            raise base.Aviso("nenhuma etapa da bateria casa com isso (veja `ucs.py testes --todas`)")
        ficam = set(escolhidas) | {"importar", "compilar_scripts"}
        linhas = []
        for linha in texto.split("\n"):
            achado = registro.ETAPA.match(linha)
            if not achado or achado.group(2) in ficam:
                linhas.append(linha)
        roteiro = base.saida().parent / f"etapas_{os.getpid()}.sh"      # em build/, porque ela se localiza pela pasta de cima
        roteiro.write_text("\n".join(linhas), encoding="utf-8")
        quantas = min(VAGAS, max(1, len(escolhidas)))
    pasta = base.saida("registros", nome)
    ambiente = {**os.environ, "JOBS": str(quantas), "LOG_DIR": str(pasta), "GODOT": executavel(), EMPRESTADA: str(os.getpid())}
    try:
        with Vagas(quantas):
            return subprocess.run([bash, str(roteiro)], cwd=base.RAIZ, env=ambiente, stdin=subprocess.DEVNULL).returncode, pasta
    finally:
        if filtro is not None:
            roteiro.unlink(missing_ok=True)
        shutil.rmtree(Path(tempfile.gettempdir()) / f"ucs-vagas-{os.getpid()}", ignore_errors=True)


def robo(argumentos, limite=1200):
    """O robô joga. Com --capturas=<pasta> o jogo precisa desenhar: sem janela, ele não fotografa."""
    fotos = [i for i, a in enumerate(argumentos) if a.startswith("--capturas=")]
    for i in fotos:
        argumentos[i] = "--capturas=" + str(base.RAIZ / argumentos[i].split("=", 1)[1])
    return rodar(_jogo("--fixed-fps", "60", "--path", ".", "--", "--bot", *argumentos, desenho=bool(fotos)), "robo", limite)


# --- Fotos e medições ---
FOTOS = {"mundo": "screenshot", "mapa": "map_image"}


def cenas(fim):
    return sorted(c[6:-len(fim)] for c in base.arquivos() if re.fullmatch(rf"tools/\w+{fim}", c))


def foto(nome, argumentos, limite=600, pasta=None, renderizador=""):
    """Roda uma ferramenta de fotos; cada uma diz no próprio cabeçalho que argumentos aceita."""
    cena = FOTOS.get(nome, f"{nome}_shots")
    if not (base.RAIZ / f"tools/{cena}.tscn").is_file():
        raise base.Aviso(f"não há fotos de `{nome}`. Existem: " + ", ".join([*FOTOS, *cenas("_shots.tscn")]))
    usos = [l for l in base.ler(f"tools/{cena}.gd").split("\n") if l.startswith("##") and f"{cena}.tscn" in l]
    uso = next((l for l in usos if argumentos and argumentos[0] in l), usos[0] if usos else "")
    ritmo = re.search(r"--fixed-fps (\d+)", uso)
    tela = re.search(r"-screen 0 (\S+?)\"", uso)
    pasta = Path(pasta) if pasta else base.saida("fotos", nome)
    if not pasta.is_absolute():
        pasta = base.RAIZ / pasta
    pasta.mkdir(parents=True, exist_ok=True)
    if nome == "mapa":
        destino = str(pasta / f"mapa_{'_'.join(argumentos) or 'ruas'}.png")
    else:
        destino = str(pasta)
    opcoes = (["--rendering-method", renderizador] if renderizador else []) + (["--fixed-fps", ritmo.group(1)] if ritmo else [])
    comando = _jogo(*opcoes, "--path", ".", f"res://tools/{cena}.tscn", "--", destino, *argumentos,
                    desenho=nome != "mapa", tela=tela.group(1) if tela else "1280x720x24")
    return rodar(comando, f"foto_{nome}", limite), pasta


def _le_perfil(nome):
    """A medição, ou a cena de que ela herda, lê a variável PERFIL?"""
    texto = base.ler(f"tools/{nome}_bench.gd")
    if "shot_stage.gd" in texto.split("\n")[0]:
        texto += base.ler("tools/shot_stage.gd")
    return '"PERFIL"' in texto


def medir(nome, argumentos, perfil="", limite=900):
    """Uma medição, com a máquina só para ela (outro jogo aberto muda o resultado)."""
    if not (base.RAIZ / f"tools/{nome}_bench.tscn").is_file():
        raise base.Aviso(f"não há medição `{nome}`. Existem: " + ", ".join(cenas("_bench.tscn")))
    if perfil:
        perfis = conteudo.valor_da_fonte("src/core/quality_profiles.gd:PROFILES")
        if perfil not in perfis:
            raise base.Aviso(f"não há perfil `{perfil}`. Existem: " + ", ".join(perfis))
        if nome == "crowd" and not argumentos:
            # Esta medição recebe a lotação na linha de comando, não pela variável PERFIL: ninguém, e a gente do perfil.
            argumentos = [f"0,{perfis[perfil]['npc_density']}", str(perfis[perfil]["npc_far"]), perfil]
        elif not _le_perfil(nome):
            raise base.Aviso(f"a medição `{nome}` não depende do perfil: rode sem --perfil")
    comando = _jogo("--fixed-fps", "60", "--path", ".", f"res://tools/{nome}_bench.tscn", "--", *argumentos)
    return rodar(comando, f"medir_{nome}{'_' + perfil if perfil else ''}", limite, ambiente={"PERFIL": perfil} if perfil else None,
                 vagas=VAGAS)


# --- Instalar (Linux) ---
def instalar(destino=None):
    """Baixa o Godot oficial, confere a soma e deixa o comando `godot` pronto."""
    atual = shutil.which("godot")
    if atual and not destino:
        versao = subprocess.run([atual, "--version"], capture_output=True, text=True, timeout=60).stdout.strip()
        if versao.startswith(VERSAO + "."):
            return atual, versao, False
    maquina = platform.machine().replace("arm64", "aarch64").replace("AMD64", "x86_64")
    if not sys.platform.startswith("linux") or maquina not in OFICIAIS:
        raise base.Aviso(f"instalação automática só no Linux. Baixe a {VERSAO} em godotengine.org e aponte a variável GODOT para ela.")
    if destino is None:
        geral = Path("/usr/local/bin")
        destino = geral if os.access(geral, os.W_OK) else Path.home() / ".local" / "bin"
    destino = Path(destino)
    destino.mkdir(parents=True, exist_ok=True)
    nome, soma = OFICIAIS[maquina]
    with tempfile.TemporaryDirectory() as pasta:
        pacote = Path(pasta) / nome
        print(f"baixando {BAIXAR}{nome}", flush=True)
        with urllib.request.urlopen(BAIXAR + nome, timeout=300) as origem, open(pacote, "wb") as saida:
            shutil.copyfileobj(origem, saida)
        if hashlib.sha512(pacote.read_bytes()).hexdigest() != soma:
            raise base.Aviso(f"{nome}: a soma SHA-512 não confere com a oficial; nada foi instalado")
        with zipfile.ZipFile(pacote) as zipado, open(destino / "godot.novo", "wb") as saida:
            shutil.copyfileobj(zipado.open(nome[:-4]), saida)
    (destino / "godot.novo").chmod(0o755)
    (destino / "godot.novo").replace(destino / "godot")
    versao = subprocess.run([str(destino / "godot"), "--version"], capture_output=True, text=True, timeout=60).stdout.strip()
    return str(destino / "godot"), versao, True
