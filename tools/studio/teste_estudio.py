#!/usr/bin/env python3
"""Testes das próprias ferramentas do estúdio, sem Godot: python3 tools/studio/teste_estudio.py"""

import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import areas  # noqa: E402
import base  # noqa: E402
import codigo  # noqa: E402
import conferencia  # noqa: E402
import conteudo  # noqa: E402
import ferramentas  # noqa: E402
import godot  # noqa: E402
import guarda  # noqa: E402
import pacote  # noqa: E402
import portao  # noqa: E402
import recursos  # noqa: E402
import registro  # noqa: E402

RAIZ = str(base.RAIZ)


def pedido(agente, ferramenta="Edit", pasta=RAIZ, **dados):
    return guarda.decidir({"agent_type": agente, "tool_name": ferramenta, "tool_input": dados, "cwd": pasta})


class Caminhos(unittest.TestCase):
    def test_curingas(self):
        self.assertTrue(base.casa("src/*.gd", "src/main.gd"))
        self.assertFalse(base.casa("src/*.gd", "src/core/util.gd"))
        self.assertTrue(base.casa("src/**", "src/core/util.gd"))
        self.assertTrue(base.casa("data/police/{fugas,vigias}.json", "data/police/vigias.json"))

    def test_relativo(self):
        self.assertEqual(base.relativo("res://src/main.gd"), "src/main.gd")
        self.assertEqual(base.relativo(RAIZ + "/src/../data/items.json"), "data/items.json")
        self.assertIsNone(base.relativo("/etc/hosts"))

    def test_ramo_desconhecido(self):
        with self.assertRaises(base.Aviso) as erro:
            base.alterados("ramo_que_nao_existe")
        self.assertIn("ramo_que_nao_existe", str(erro.exception))


class Cadeado(unittest.TestCase):
    def test_sem_trava(self):
        for agente in (None, "", "Explore", "general-purpose"):
            self.assertIsNone(pedido(agente, file_path=f"{RAIZ}/src/core/event_bus.gd"))
            self.assertIsNone(pedido(agente, "Bash", command="git push origin fase-4"))

    def test_arquivos(self):
        self.assertIsNone(pedido("ucs-gameplay", file_path=f"{RAIZ}/src/vehicles/driving.gd"))
        self.assertIn("ucs-architect", pedido("ucs-gameplay", file_path=f"{RAIZ}/src/core/event_bus.gd"))
        self.assertIn("ucs-level", pedido("ucs-gameplay", file_path=f"{RAIZ}/.claude/worktrees/x/src/world/world.gd"))
        self.assertIsNone(pedido("ucs-gameplay", file_path="/tmp/rascunho.txt"))
        self.assertIsNotNone(pedido("ucs-npc", "NotebookEdit", notebook_path=f"{RAIZ}/src/world/world.gd"))

    def test_terminal(self):
        livres = ("cat src/ui/hud.gd", "grep -rn sinal src | head", "python3 tools/studio/ucs.py conferir", "git status --short",
                  "echo oi > /tmp/x", "cat a | tee /tmp/b", "git log --oneline 2>/dev/null", "godot --headless --path . 2>&1 | tail -3")
        for c in livres:
            self.assertIsNone(pedido("ucs-level", "Bash", command=c), c)
        presos = ("sed -i 's/a/b/' src/ui/hud.gd", "cd src/ui && sed -i 's/a/b/' hud.gd", "cat > src/ui/hud.gd <<'F'\nx\nF",
                  "cp /tmp/x src/ui/hud.gd", "rm src/ui/hud.gd", "timeout 5 tee src/ui/hud.gd < /tmp/x", "git push", "git -C . push",
                  "git checkout -- src/ui/hud.gd", "python3 tools/studio/ucs.py autorizar ucs-level src/ui/hud.gd --motivo x")
        for c in presos:
            self.assertIsNotNone(pedido("ucs-level", "Bash", command=c), c)

    def test_diretor(self):
        self.assertIsNone(pedido("ucs-director", file_path=f"{RAIZ}/{base.ROADMAP}"))
        self.assertIsNone(pedido("ucs-director", "Bash", command="git push -u origin fase-4"))
        self.assertIn("autorizar", pedido("ucs-director", file_path=f"{RAIZ}/src/ui/hud.gd"))

    def test_autorizacao(self):
        with tempfile.TemporaryDirectory() as pasta:
            areas.autorizar("ucs-npc", "src/world/world.gd", "teste", 1, raiz=pasta)
            self.assertTrue(areas.autorizado("ucs-npc", "src/world/world.gd", pasta))
            self.assertFalse(areas.autorizado("ucs-level", "src/world/world.gd", pasta))
            areas.autorizar("ucs-npc", "src/ui/hud.gd", "vencida", -1, raiz=pasta)
            self.assertFalse(areas.autorizado("ucs-npc", "src/ui/hud.gd", pasta))
            self.assertEqual(areas.revogar("ucs-npc", raiz=pasta), 1)

    def test_como_o_claude_chama(self):
        def chamar(texto):
            return subprocess.run([sys.executable, str(Path(__file__).with_name("guarda.py"))], input=texto, capture_output=True,
                                  text=True, timeout=30)
        r = chamar(json.dumps({"agent_type": "ucs-npc", "tool_name": "Write", "cwd": RAIZ, "tool_input": {"file_path": f"{RAIZ}/src/ui/hud.gd"}}))
        self.assertEqual(json.loads(r.stdout)["hookSpecificOutput"]["permissionDecision"], "deny")
        r = chamar("isto não é JSON")
        self.assertEqual((r.returncode, r.stdout), (0, ""))      # defeito do cadeado não para o trabalho


class Conteudo(unittest.TestCase):
    def test_constantes(self):
        texto = 'const A := 2.5   # nota\nconst B := Vector2(1.0, -3)\nconst C := {"x": [1, 2], "y": {"z": deg_to_rad(30.0)}}\n' \
                "const D := A * 2 + 1\nstatic var E := 0.5\nconst F: Array[float] = [\n\t1.0,  # um\n\t2.0,\n]\n"
        self.assertEqual([conteudo.constante(texto, n) for n in "ABDEF"], [2.5, [1.0, -3], 6.0, 0.5, [1.0, 2.0]])
        self.assertEqual(conteudo.constante(texto, "C")["y"]["z"], 30.0)
        with self.assertRaises(base.Aviso):
            conteudo.constante(texto, "NADA")

    def test_fontes(self):
        self.assertEqual(conteudo.valor_da_fonte("src/player/player.gd:WALK"), 1.9)
        with self.assertRaises(base.Aviso):
            conteudo.valor_da_fonte("data/items.json:items.nao_existe")

    def test_id_que_some_fica_aposentado(self):
        guardado = conteudo.ler_csv
        try:
            conteudo.ler_csv = lambda _: [{"tipo": "missao", "id": "m99_antiga", "nome": "Antiga", "arquivo": "x", "estado": "ativo"}]
            self.assertIn("missao,m99_antiga,Antiga,x,aposentado", conteudo.gerar_ids())
        finally:
            conteudo.ler_csv = guardado

    def test_trechos(self):
        texto = "a\n<!-- gerado: valores jogador.andar -->\nvelho\n<!-- fim -->\nb\n"
        novo = conteudo.com_trechos(texto)
        self.assertIn("1.9 m/s", novo)
        self.assertNotIn("velho", novo)
        self.assertEqual(conteudo.com_trechos(novo), novo)


class Registro(unittest.TestCase):
    def test_etapas(self):
        etapas = registro.etapas()
        self.assertEqual(etapas["sair"], ("teste", "exit"))      # com LIMITE= na frente
        self.assertEqual(etapas["bot_plantao"][0], "robo")       # com dois espaços

    def test_dependencias(self):
        self.assertIn("jogo.direcao", registro.dependencias()["jogo.motos"])
        self.assertIn("ui.hud", registro.dependentes("jogo.motos"))

    def test_tabela(self):
        linhas = registro.linhas_de_tabela("| A | B |\n|---|---|\n| `x`, `y` | a \\| b |\n")
        self.assertEqual(linhas[2], (3, ["`x`, `y`", "a | b"]))
        self.assertEqual(registro.lista(linhas[2][1][0]), ["x", "y"])
        self.assertEqual(registro.lista("—"), [])

    def test_secao(self):
        self.assertEqual(registro.secao("## A\nx\n### B — t\ny\n#### c\nz\n### D\nw", "B "), "### B — t\ny\n#### c\nz")


class Conferencia(unittest.TestCase):
    def test_ancora(self):
        self.assertEqual(conferencia.ancora("4. Veículos: `motos` e *carros*"), "4-veículos-motos-e-carros")

    def test_cabecalho(self):
        dados = conferencia.frente('---\nname: x\ndescription: "um: dois"\nskills:\n  - a\n  - b\n---\ntexto')
        self.assertEqual(dados, {"name": "x", "description": "um: dois", "skills": ["a", "b"]})
        self.assertIsNone(conferencia.frente("name: x"))

    def test_portao_conhece_todas(self):
        self.assertEqual(set(portao.CRITERIO_DA_CONFERENCIA), set(conferencia.TODAS))

    def test_codigo(self):
        self.assertIn("src/vehicles/motorcycle.gd", codigo.indice())
        self.assertEqual(codigo.indice()["src/vehicles/motorcycle.gd"].classe, "Motorcycle")


class Ferramentas(unittest.TestCase):
    def test_recomenda_na_ordem(self):
        classes = [list(ferramentas.CLASSES).index(f["classe"]) for f in ferramentas.para("som")]
        self.assertEqual(classes, sorted(classes))
        self.assertEqual([f["id"] for f in ferramentas.para("som", "unity") if f["id"] == "fmod_unreal"], [])
        with self.assertRaises(base.Aviso):
            ferramentas.para("assunto_que_nao_existe")

    def test_procurar(self):
        python = {"nome": "Python", "detectar": {"comandos": [sys.executable], "versao": "--version"}}
        self.assertEqual(ferramentas.achar(python).estado, "sim")
        self.assertRegex(ferramentas.achar(python).versao, r"^3\.\d+")
        self.assertEqual(ferramentas.achar({"nome": "x", "detectar": {"comandos": ["programa-que-nao-existe"]}}).estado, "não")
        self.assertEqual(ferramentas.achar({"nome": "x"}).estado, "")      # serviço: não há o que procurar
        parte = ferramentas.achar(ferramentas.ferramenta("nanite"))
        self.assertEqual(parte.estado, ferramentas.achar(ferramentas.ferramenta("unreal")).estado)

    def test_nome_parecido(self):
        with self.assertRaises(base.Aviso) as erro:
            ferramentas.ferramenta("nanit")
        self.assertIn("nanite", str(erro.exception))


class Biblioteca(unittest.TestCase):
    """As fichas, sem Blender nem Godot. A esteira inteira se prova em tools/pipeline/teste_esteira.py."""

    def reclama(self, categoria="objetos_urbanos", **campos):
        ficha = {"id": "peca", "categoria": categoria, "nome": "Peça", "descricao": "x", "origem": "externo", "fonte": "https://exemplo.invalid/peca",
                 "licenca": "cc0", "formato": "blend", "depende": [], "engines": ["unreal", "unity"], "estado": "provisorio", **campos}
        return " / ".join([*recursos._da_licenca(ficha, recursos.licencas()), *recursos._da_receita(ficha)])

    def test_licenca_manda(self):
        receita = {"de": "arquivo", "arquivo": "library/privado/peca.fbx"}
        self.assertEqual(self.reclama(receita=receita), "")
        self.assertIn("não permite unity", self.reclama(licenca="fab_ue_only", receita=receita))
        self.assertIn("não está em", self.reclama(licenca="qualquer", receita=receita))
        self.assertIn("pede crédito", self.reclama(licenca="cc_by", receita=receita))
        self.assertEqual(self.reclama(licenca="cc_by", credito="Autora, Peça", receita=receita), "")
        self.assertIn("endereço", self.reclama(fonte="uma loja", receita=receita))
        solto = {"de": "arquivo", "arquivo": "README.md"}      # qualquer arquivo que esteja no Git
        self.assertIn("não deixa o arquivo solto", self.reclama(licenca="mixamo", receita=solto))

    def test_receita(self):
        self.assertIn("falta a `receita`", self.reclama())
        self.assertIn("precisa de `type`", self.reclama(receita={"de": "objeto"}))
        self.assertIn("não existe", self.reclama(receita={"de": "sorte"}))

    def test_eixos_do_documento(self):
        """O exemplo de CROSS_PLATFORM.md, seção 5: o pátio da Base."""
        self.assertEqual(recursos.na_engine("unity", (-245.0, 0.0, -200.0)), [-245.0, 0.0, 200.0])
        self.assertEqual(recursos.na_engine("unreal", (-245.0, 0.0, -200.0)), [20000.0, -24500.0, 0.0])

    def test_catalogo_grava_igual(self):
        for categoria, livro in recursos.catalogos().items():
            with self.subTest(categoria):
                antes = base.ler(f"library/{categoria}/catalogo.json")
                recursos.gravar_catalogo(categoria, livro)
                self.assertEqual(base.ler(f"library/{categoria}/catalogo.json"), antes)

    def test_nome_da_textura(self):
        regras = {e: r["texturas"] for e, r in recursos.perfis()["engines"].items()}
        self.assertEqual(pacote.nome_na_engine("tijolo_acabamento", regras["unity"]), "tijolo_metal_liso")
        self.assertEqual(pacote.nome_na_engine("tijolo_acabamento", regras["unreal"]), "T_tijolo_acabamento")
        self.assertEqual(pacote.filtros("cor", 1024, 1024, regras["unity"]), [])
        self.assertIn("scale=1024:512", pacote.filtros("cor", 2048, 1024, regras["unity"])[0])


class Jogo(unittest.TestCase):
    """O comando que chegaria ao Godot, sem abrir o jogo."""

    def setUp(self):
        self.comando = []
        self.antes = godot.rodar, godot.executavel, os.environ.get("DISPLAY")
        godot.rodar = lambda comando, *_, **__: self.comando.append([str(c) for c in comando])
        godot.executavel = lambda: "godot"
        os.environ["DISPLAY"] = ":0"      # com monitor: sem ele, o comando passa pelo xvfb-run

    def tearDown(self):
        godot.rodar, godot.executavel, tela = self.antes
        if tela is None:
            os.environ.pop("DISPLAY", None)
        else:
            os.environ["DISPLAY"] = tela

    def test_robo_so_desenha_para_fotografar(self):
        godot.robo(["--missao=m01_boa_mare"])
        self.assertIn("--headless", self.comando[-1])
        godot.robo(["--planos=sim", "--capturas=build/planos"])
        self.assertNotIn("--headless", self.comando[-1])
        self.assertIn("--capturas=" + os.path.join(RAIZ, "build", "planos"), self.comando[-1])

    def test_medir_com_perfil(self):
        godot.medir("crowd", [], "baixo")
        self.assertEqual(self.comando[-1][-1], "baixo")
        for nome, perfil in (("crowd", "inexistente"), ("vehicle", "baixo"), ("inexistente", "")):
            with self.assertRaises(base.Aviso):
                godot.medir(nome, [], perfil)


if __name__ == "__main__":
    unittest.main()
