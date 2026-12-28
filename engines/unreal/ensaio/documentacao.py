#!/usr/bin/env python3
"""Pergunta à documentação oficial da Epic se tudo que o projeto usa da Unreal existe numa versão da engine:

    python3 engines/unreal/ensaio/documentacao.py 5.9

O editor de mentira (unreal.py) só deixa os scripts usarem o que está escrito nele. Aqui se confere o que está escrito nele:
classe, propriedade, função, parâmetro, valor e o que a Epic já aposentou. Também os plugins do .uproject e as variáveis do
DefaultEngine.ini. Rode antes de trocar a versão da engine: nome que mudou é a causa mais comum de script que para.

Precisa de internet. As páginas lidas ficam em build/documentacao/unreal/<versão>; apague a pasta para ler de novo.
Sai com 0 se tudo bate, 1 se há o que mudar e 2 se não deu para ler. Não vê se a função ainda faz a mesma coisa: isso é do editor.
"""

import html
import inspect
import json
import re
import sys
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

sys.dont_write_bytecode = True
AQUI = Path(__file__).resolve().parent
PROJETO, RAIZ = AQUI.parent, AQUI.parents[2]
SITIO = "https://dev.epicgames.com/documentation/en-us/unreal-engine/"
AO_MESMO_TEMPO, ESPERA = 3, 60          # páginas e segundos: é o site dos outros
PROPRIAS = {"EnumBase", "StructBase"}   # a base do editor de mentira, que não imita uma classe
DE_TODOS = "_ObjectBase"                # onde a documentação guarda get_name e outras que todo objeto tem
SEM_PAGINA = {"object", "Any", "EnumBase", "StructBase", "_WrapperBase", "_WrapperMeta"}


class NaoLeu(Exception):
    """A página não veio, ou veio num formato que não se entende. Nunca vira "está certo"."""


class _SemDesvio(urllib.request.HTTPRedirectHandler):
    """O site manda para uma página de erro quando o nome não existe. Sem seguir o desvio, dá para saber."""

    def redirect_request(self, *_):
        return None


def baixar(endereco):
    """O texto da página, ou None se ela não existe naquela versão."""
    pedido = urllib.request.Request(endereco, headers={"User-Agent": "Mozilla/5.0 (compatible; leitor de documentacao)"})
    try:
        with urllib.request.build_opener(_SemDesvio).open(pedido, timeout=ESPERA) as r:
            return r.read().decode("utf-8", "replace")
    except urllib.error.HTTPError as erro:
        if erro.code in (301, 302, 303, 307, 308, 404):
            return None
        raise NaoLeu(f"{endereco}: o site respondeu {erro.code}") from erro
    except OSError as erro:
        raise NaoLeu(f"{endereco}: {erro}") from erro


def linhas(pagina):
    """O texto da página, uma linha por parágrafo ou item, na ordem em que se lê."""
    t = re.sub(r"<(script|style)\b.*?</\1>", "", pagina, flags=re.S)
    t = re.sub(r"</?(?:p|div|li|dt|dd|dl|ul|h\d|tr|td|section|br)\b[^>]*>", "\n", t)
    t = html.unescape(re.sub(r"<[^>]+>", "", t))
    return [re.sub(r"\s+", " ", l).strip() for l in t.split("\n") if l.strip()]


def parametros(texto):
    """`a: Array[X, Y] = 1, b` → ["a", "b"], e quantos deles são obrigatórios."""
    partes, nivel, atual = [], 0, ""
    for c in texto:
        nivel += (c in "([{") - (c in ")]}")
        if c == "," and nivel == 0:
            partes.append(atual)
            atual = ""
        else:
            atual += c
    partes = [p.strip() for p in [*partes, atual] if p.strip() not in ("", "*", "/", "self")]
    return [re.split(r"[:=]", p)[0].strip() for p in partes], sum("=" not in p for p in partes)


class Classe:
    """Uma página da referência do Python: o que a classe tem, e o que já foi aposentado."""

    def __init__(self, nome, pagina):
        self.nomes = set(re.findall(rf'id="unreal\.{nome}\.(\w+)"', pagina))
        self.bases, self.editor, self.ponto, self.funcoes, self.construtor, self.aposentados = [], {}, {}, {}, [], {}
        dono = ""
        for l in linhas(pagina):
            propriedade = re.match(r"(\w+) \(.+?\): \[(Read-Write|Read-Only|Write-Only)\]", l)
            assinatura = re.match(r"(?:(?:static|classmethod|property|class) )*([\w.]+)(?:\((.*)\))?(?:\s*(?::|→|=).*)?¶$", l)
            if l.startswith("Bases:") and not self.bases:
                self.bases = [b.strip() for b in l[6:].split(",")]
            elif propriedade:
                dono = propriedade[1]
                self.editor[dono] = propriedade[2]
            elif assinatura:
                dono = assinatura[1].rpartition(".")[2]
                if dono == nome and assinatura[2] is not None:
                    self.construtor = parametros(assinatura[2])[0]
                elif l.startswith("property "):
                    self.ponto[dono] = ""
                elif assinatura[2] is not None:
                    self.funcoes.setdefault(dono, parametros(assinatura[2]))
            modo = re.search(r"\[(Read-Write|Read-Only)\]", l)
            if modo and self.ponto.get(dono) == "":
                self.ponto[dono] = modo[1]
            velho = re.search(r"\bdeprecated: ?(.*)", l)
            if velho and dono:
                self.aposentados.setdefault(dono, velho[1])


class Referencia:
    """As páginas de uma versão da engine, guardadas em disco depois da primeira leitura."""

    def __init__(self, versao, pasta=None, baixar=baixar):
        self.versao, self.baixar, self.classes = versao, baixar, {}
        self.pasta = Path(pasta or RAIZ / "build/documentacao/unreal" / versao)

    def pagina(self, endereco):
        guardada = self.pasta / (re.sub(r"\W+", "_", endereco) + ".html")
        if guardada.is_file():
            return guardada.read_text(encoding="utf-8") or None
        texto = self.baixar(f"{SITIO}{endereco}?application_version={self.versao}")
        if texto is not None and self.versao not in "".join(linhas(texto)[:1]):
            raise NaoLeu(f"{endereco}: a página não diz que é da {self.versao}. O site mudou?")
        self.pasta.mkdir(parents=True, exist_ok=True)
        guardada.write_text(texto or "", encoding="utf-8")
        return texto

    def _classe(self, nome):
        pagina = self.pagina(f"python-api/class/{nome}")
        if pagina is not None and f'id="unreal.{nome}"' not in pagina:
            raise NaoLeu(f"{nome}: a página veio sem a classe. O site mudou?")
        return Classe(nome, pagina) if pagina is not None else None

    def ler(self, nomes):
        """Estas classes e todas de que elas herdam."""
        falta = set(nomes)
        while falta:
            with ThreadPoolExecutor(AO_MESMO_TEMPO) as fila:
                self.classes.update(zip(sorted(falta), fila.map(self._classe, sorted(falta))))
            falta = {b for c in self.classes.values() if c for b in c.bases} - set(self.classes) - SEM_PAGINA

    def familia(self, nome):
        """A classe, as mães dela e a de todos, da mais próxima para a mais distante."""
        fila, vistas = [nome], []
        while fila:
            n = fila.pop(0)
            if self.classes.get(n) and n not in vistas:
                vistas.append(n)
                fila += self.classes[n].bases
        return [self.classes[n] for n in vistas] + [self.classes[DE_TODOS]]


# --- O que o projeto usa ---
def usadas(modulo):
    """As classes que o editor de mentira imita, pelo nome que os scripts escrevem."""
    return {n: c for n, c in vars(modulo).items() if inspect.isclass(c) and not n.startswith("_") and n not in PROPRIAS
            and (c.__module__ == modulo.__name__ or issubclass(c, modulo.EnumBase))}


def _funcoes(classe):
    for nome, valor in vars(classe).items():
        alvo = valor.__func__ if isinstance(valor, (staticmethod, classmethod)) else valor
        if inspect.isfunction(alvo) and (not nome.startswith("_") or nome == "__init__"):
            yield nome, [p for p in inspect.signature(alvo).parameters if p not in ("self", "cls")]


def conferir_classe(nome, classe, familia, modulo):
    """As linhas do que não bate. `familia` são as páginas da classe e das mães dela."""
    fora = []

    def achar(tabela, chave):
        return next((getattr(c, tabela)[chave] for c in familia if chave in getattr(c, tabela)), None)

    def velho(chave):
        motivo = achar("aposentados", chave)
        if motivo is not None:
            fora.append(f"{nome}.{chave}: aposentado. {motivo}".strip())

    nomes = set().union(*(c.nomes for c in familia))
    if issubclass(classe, modulo.EnumBase):
        valores = [v for v, x in vars(classe).items() if isinstance(x, modulo.EnumBase)]
        for v in valores:
            if v not in nomes:
                fora.append(f"{nome}.{v}: não existe. Há: {', '.join(sorted(familia[0].nomes))}")
            velho(v)
        return fora, len(valores)
    livres, do_editor = vars(classe).get("LIVRES", {}), vars(classe).get("EDITOR", {})
    for p in livres:
        if p not in nomes:
            fora.append(f"{nome}.{p}: não se alcança com ponto" + (", só com get/set_editor_property" if achar("editor", p) else ": não existe"))
        elif achar("ponto", p) == "Read-Only" and p not in vars(classe).get("SO_LEITURA", ()):
            fora.append(f"{nome}.{p}: só se lê")
        velho(p)
    for p in do_editor:
        if achar("editor", p) != "Read-Write":
            fora.append(f"{nome}.{p}: " + ("só se lê, no editor" if achar("editor", p) else "não existe entre as propriedades do editor"))
        velho(p)
    funcoes = dict(_funcoes(classe))
    construtor = [p for p in funcoes.pop("__init__", ()) if not p.startswith("_")] or list(vars(classe).get("CAMPOS", ()))      # com `_`, só do ensaio
    if construtor and familia[0].construtor[:len(construtor)] != construtor:
        fora.append(f"{nome}(): usa ({', '.join(construtor)}), e a referência diz ({', '.join(familia[0].construtor)})")
    for f, usa in funcoes.items():
        referencia = achar("funcoes", f)
        if referencia is None:
            fora.append(f"{nome}.{f}(): não existe")
            continue
        tem, obrigatorios = referencia
        if usa != tem[:len(usa)] or obrigatorios > len(usa):
            fora.append(f"{nome}.{f}(): usa ({', '.join(usa)}), e a referência diz ({', '.join(tem)})")
        velho(f)
    return fora, len(livres) + len(do_editor) + len(funcoes) + bool(construtor)


def conferir_modulo(modulo, referencia):
    """As funções soltas do módulo: `log`, `get_editor_subsystem`."""
    texto = "\n".join(linhas(referencia.pagina("python-api/module/unreal") or ""))
    soltas = [n for n, f in vars(modulo).items() if inspect.isfunction(f) and f.__module__ == modulo.__name__ and not n.startswith("_") and n != "zerar"]
    return [f"{n}(): não existe no módulo" for n in soltas if f"\nunreal.{n}(" not in texto], len(soltas)


def conferir_projeto(referencia, projeto):
    """Os plugins do .uproject e as variáveis de console do DefaultEngine.ini."""
    fora = []
    plugins = [p["Name"] for p in json.loads(next(projeto.glob("*.uproject")).read_text(encoding="utf-8"))["Plugins"]]
    for p in plugins:           # plugin que não existe também tem página, só que vazia
        if f"{p}.uplugin" not in (referencia.pagina(f"API/PluginIndex/{p}") or ""):
            fora.append(f"plugin {p}: não está no índice de plugins")
    ajustes = (projeto / "Config/DefaultEngine.ini").read_text(encoding="utf-8")
    variaveis = re.findall(r"^((?:r|Interchange)\.[\w.]+)=", ajustes, flags=re.M)
    pagina = "\n".join(linhas(referencia.pagina("unreal-engine-console-variables-reference") or ""))
    fora += [f"{v}: não está na lista de variáveis de console" for v in variaveis if not re.search(rf"^(?:\| ?)?{re.escape(v)}$", pagina, flags=re.M)]
    return fora, len(plugins) + len(variaveis)


def conferir(modulo, referencia, projeto=PROJETO):
    classes = usadas(modulo)
    referencia.ler([*classes, DE_TODOS])
    fora, total = [], 0
    for nome, classe in sorted(classes.items()):
        total += 1
        if referencia.classes[nome] is None:
            fora.append(f"{nome}: a classe não existe")
            continue
        achado, n = conferir_classe(nome, classe, referencia.familia(nome), modulo)
        fora, total = fora + achado, total + n
    for achado, n in (conferir_modulo(modulo, referencia), conferir_projeto(referencia, projeto)):
        fora, total = fora + achado, total + n
    return fora, total


def main(argumentos):
    if len(argumentos) != 1 or not re.fullmatch(r"\d+\.\d+", argumentos[0]):
        print("uso: documentacao.py <versão da Unreal, como 5.8>", file=sys.stderr)
        return 2
    sys.path[:0] = [str(AQUI), str(AQUI.parents[1])]
    import unreal
    try:
        fora, total = conferir(unreal, Referencia(argumentos[0]))
    except NaoLeu as erro:
        print(f"não deu para conferir: {erro}", file=sys.stderr)
        return 2
    for l in fora:
        print("  MUDOU  " + l)
    print(f"Unreal {argumentos[0]}: {total} nomes conferidos na referência oficial, " + (f"{len(fora)} a mudar" if fora else "todos certos"))
    return 1 if fora else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
