#!/usr/bin/env python3
"""Prova a esteira de recursos de ponta a ponta: python3 tools/pipeline/teste_esteira.py (ou `ucs recursos-testar`).

Com arquivos feitos na hora (exemplos.py): o que serve chega certo na medida, no nome e no lado da face; o que não serve é
recusado dizendo por quê; o movimento de outro esqueleto gira o que tinha de girar. Com o que é do jogo: uma peça de cada tipo
sai para as três engines e volta com as medidas que a biblioteca guarda. Textura e som: conta canal por canal e emenda. No
fim, os scripts que o projeto da outra engine recebe leem o pacote que saiu, num editor de mentira.

Precisa do ambiente da esteira (`ucs instalar-pipeline`). Sem ele não prova nada, e diz.
"""

import array
import json
import math
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import unittest
import wave
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "studio"))

import base  # noqa: E402
import esteira  # noqa: E402
import mapa  # noqa: E402
import pacote  # noqa: E402
import projetos  # noqa: E402
import recursos  # noqa: E402

AMOSTRA = ["calibracao", "viatura", "moto", "ventura", "manequim", "andar", "sobrado", "banca_jornal", "coqueiro", "padaria"]
FORMATOS = {5120: "b", 5121: "B", 5122: "h", 5123: "H", 5125: "I", 5126: "f"}
CASAS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


class Glb:
    """O bastante de um .glb para refazer a conta sem confiar em quem gravou."""

    def __init__(self, arquivo):
        dados = Path(arquivo).read_bytes()
        n = struct.unpack("<I", dados[12:16])[0]
        self.j, self.bin = json.loads(dados[20:20 + n]), dados[20 + n + 8:]

    def valores(self, i):
        a = self.j["accessors"][i]
        v = self.j["bufferViews"][a["bufferView"]]
        k, letra = CASAS[a["type"]], FORMATOS[a["componentType"]]
        lido = struct.unpack_from(f"<{a['count'] * k}{letra}", self.bin, v.get("byteOffset", 0) + a.get("byteOffset", 0))
        return [lido[x * k:x * k + k] for x in range(a["count"])]

    def volume(self, nome):
        """Volume com sinal da malha: positivo quando as faces olham para fora."""
        malha = next(m for m in self.j["meshes"] if m["name"] == nome)
        total = 0.0
        for p in malha["primitives"]:
            pontos, indices = self.valores(p["attributes"]["POSITION"]), [i[0] for i in self.valores(p["indices"])]
            for t in range(0, len(indices), 3):
                a, b, c = (pontos[i] for i in indices[t:t + 3])
                total += (a[0] * (b[1] * c[2] - b[2] * c[1]) - a[1] * (b[0] * c[2] - b[2] * c[0]) + a[2] * (b[0] * c[1] - b[1] * c[0])) / 6.0
        return total

    def raio(self, de, para, colisao):
        """[(distância, bateu de frente)] de cada triângulo que a reta fura, só nas malhas de colisão ou só nas que se veem."""
        fora = []
        for malha in self.j["meshes"]:
            if ("_col_" in malha["name"]) != colisao:
                continue
            for p in malha["primitives"]:
                pontos, indices = self.valores(p["attributes"]["POSITION"]), [i[0] for i in self.valores(p["indices"])]
                for t in range(0, len(indices), 3):
                    a, b, c = (pontos[i] for i in indices[t:t + 3])
                    e1, e2, s = _menos(b, a), _menos(c, a), _menos(de, a)
                    h = _cruz(para, e2)
                    det = _ponto(e1, h)
                    if abs(det) < 1e-9:
                        continue
                    q = _cruz(s, e1)
                    u, v, d = _ponto(s, h) / det, _ponto(para, q) / det, _ponto(e2, q) / det
                    if u >= 0.0 and v >= 0.0 and u + v <= 1.0 and d > 0.0:
                        fora.append((d, det > 0.0))
        return sorted(fora)

    def coordenadas(self, material):
        """As coordenadas de textura, sem repetição, de tudo o que usa um material."""
        achadas = set()
        for p in (p for m in self.j["meshes"] for p in m["primitives"]):
            if self.j["materials"][p["material"]]["name"] == material:
                achadas |= set(self.valores(p["attributes"]["TEXCOORD_0"]))
        return achadas

    def trilha(self, osso, qual):
        """(primeiro, último) valor da trilha de um osso no primeiro movimento."""
        a = self.j["animations"][0]
        for c in a["channels"]:
            if self.j["nodes"][c["target"]["node"]]["name"] == osso and c["target"]["path"] == qual:
                v = self.valores(a["samplers"][c["sampler"]]["output"])
                return v[0], v[-1]
        return None


def _menos(a, b):
    return [p - q for p, q in zip(a, b)]


def _cruz(a, b):
    return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]


def _ponto(a, b):
    return sum(p * q for p, q in zip(a, b))


def _pontos(arquivo):
    return subprocess.run([pacote._ffmpeg(), "-v", "error", "-i", str(arquivo), "-f", "rawvideo", "-pix_fmt", "rgba", "-"], capture_output=True, check=True).stdout


def pixel(arquivo):
    """Os canais (r, g, b, a) do primeiro ponto de uma imagem."""
    return tuple(_pontos(arquivo)[:4])


def cores(imagem, coordenadas):
    """A cor de uma imagem quadrada em cada coordenada de textura."""
    pontos = _pontos(imagem)
    lado = math.isqrt(len(pontos) // 4)
    return {(u, v): tuple(pontos[(int(v * lado) * lado + int(u * lado)) * 4:][:3]) for u, v in coordenadas}


class DeFora(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.pasta = Path(tempfile.mkdtemp(prefix="ucs-exemplos-"))
        esteira.exportar_base(recursos.pasta("base"), ["personagens", "objetos_urbanos"], ["manequim", "banca_jornal"])
        esteira._chamar([*esteira.blender(), str(base.RAIZ / "tools/pipeline/exemplos.py"), str(cls.pasta)])
        pedidos = {}
        for nome, categoria, ident in (("placa_teste.blend", "objetos_urbanos", "placa_teste"), ("placa_teste.fbx", "objetos_urbanos", "placa_teste"),
                                       ("nome_errado.blend", "objetos_urbanos", "nome_errado"), ("sem_uv.blend", "objetos_urbanos", "sem_uv"),
                                       ("material_solto.blend", "objetos_urbanos", "material_solto"), ("aceno.fbx", "animacoes", "aceno"),
                                       ("sem_corpo.fbx", "animacoes", "sem_corpo")):
            ficha = {"id": ident, "categoria": categoria, "receita": {"de": "arquivo", "esqueleto": "mixamo", "no_lugar": False}}
            pedidos[nome] = recursos.trabalho_de_fora(ficha, cls.pasta / nome, recursos.pasta("base"))
            pedidos[nome]["saida"] = str(cls.pasta / "saida" / (nome + ".glb"))
        # ida e volta: o que a esteira entrega para editar tem de poder voltar igual
        for ident, categoria in (("banca_jornal", "objetos_urbanos"), ("manequim", "personagens")):
            base_ = recursos.pasta("base") / categoria / f"{ident}.glb"
            pedidos[ident + ".blend"] = {"id": ident, "entrada": str(base_), "saida": str(cls.pasta / f"{ident}.blend"), "preparo": "para_editar"}
        cls.feitos = dict(zip(pedidos, esteira.converter(list(pedidos.values()))))
        volta = {}
        for ident, categoria in (("banca_jornal", "objetos_urbanos"), ("manequim", "personagens")):
            volta[ident] = recursos.trabalho_de_fora({"id": ident, "categoria": categoria, "receita": {}}, cls.pasta / f"{ident}.blend", recursos.pasta("base"))
            volta[ident]["saida"] = str(cls.pasta / "volta" / f"{ident}.glb")
        cls.volta = dict(zip(volta, esteira.converter(list(volta.values()))))

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.pasta, ignore_errors=True)

    def test_peca_de_artista(self):
        for nome in ("placa_teste.blend", "placa_teste.fbx"):
            with self.subTest(nome):
                f = self.feitos[nome]
                self.assertNotIn("erro", f)
                self.assertEqual(f["malhas"], ["placa_teste_chapa_LOD0", "placa_teste_col_0", "placa_teste_poste_LOD0"])
                self.assertEqual((f["descricao"]["min"], f["descricao"]["max"]), ([-0.4, 0.0, -0.03], [0.4, 2.3, 0.07]))
                g = Glb(f["saida"])
                self.assertGreater(g.volume("placa_teste_chapa_LOD0"), 0.0, "as faces olham para dentro")
                self.assertEqual(len(g.j.get("images", [])), 3)
                self.assertEqual([m["name"] for m in g.j["materials"]], ["placa_teste_chapa"])

    def test_recusa_dizendo_o_que_falta(self):
        for nome, trecho in (("nome_errado.blend", "nomes fora do padrão: Cube.001"), ("sem_uv.blend", "UV"), ("material_solto.blend", "Material.002"),
                             ("sem_corpo.fbx", "With Skin")):
            with self.subTest(nome):
                self.assertIn(trecho, self.feitos[nome].get("erro", "passou"))

    def test_movimento_de_outro_esqueleto(self):
        f = self.feitos["aceno.fbx"]
        self.assertNotIn("erro", f)
        self.assertEqual(f["quadros"], 30)
        g = Glb(f["saida"])
        altura = g.trilha("Hips", "translation")[0][1]
        proporcao = altura / 1.08                                # o quadril do exemplo está a 1,08 m
        meio = math.sin(math.radians(22.5)), math.cos(math.radians(22.5))
        for osso, qual, certo in (("Hips", "translation", (0.0, altura + 0.10 * proporcao, 1.0 * proporcao)),
                                  ("UpperArm_L", "rotation", (0.0, 0.0, -meio[0], meio[1])), ("LowerArm_R", "rotation", (0.0, math.sqrt(0.5), 0.0, math.sqrt(0.5))),
                                  ("LowerArm_L", "rotation", (0.0, 0.0, 0.0, 1.0)), ("UpperLeg_L", "rotation", (0.0, 0.0, 0.0, 1.0))):
            with self.subTest(osso):
                for veio, devia in zip(g.trilha(osso, qual)[1], certo):
                    self.assertAlmostEqual(veio, devia, places=2)

    def test_ida_e_volta_pelo_blender(self):
        for ident, categoria in (("banca_jornal", "objetos_urbanos"), ("manequim", "personagens")):
            with self.subTest(ident):
                self.assertNotIn("erro", self.volta[ident])
                antes, depois = recursos.manifesto(categoria)[ident], self.volta[ident]["descricao"]
                visiveis = [p for p in depois["pecas"] if p["materiais"] != ["colisao"]]
                for lado in ("min", "max"):
                    for a, b in zip(antes[lado], depois[lado]):
                        self.assertAlmostEqual(a, b, places=2)
                self.assertEqual({p["nome"]: p["triangulos"] for p in antes["pecas"]}, {p["nome"]: p["triangulos"] for p in visiveis})
                self.assertEqual({m for p in antes["pecas"] for m in p["materiais"]}, {m for p in visiveis for m in p["materiais"]})
                self.assertEqual(antes["colisao"], len(depois["pecas"]) - len(visiveis))


    def test_da_ficha_ao_pacote(self):
        """O caminho inteiro de um arquivo de fora, com a saída e as medidas numa pasta à parte: a biblioteca não muda."""
        antes, sons = (recursos.SAIDA, recursos.MEDIDAS), pacote.sons
        ficha = {"id": "placa_teste", "categoria": "objetos_urbanos", "nome": "Placa de teste", "descricao": "Só existe neste teste.", "origem": "externo",
                 "fonte": "https://exemplo.invalid/placa", "licenca": "cc0", "formato": "blend", "depende": [], "engines": ["godot", "unreal", "unity"],
                 "estado": "provisorio", "receita": {"de": "arquivo", "arquivo": str(self.pasta / "placa_teste.blend")}}
        try:
            recursos.SAIDA, recursos.MEDIDAS = str(self.pasta / "recursos"), str(self.pasta / "medidas.json")
            recursos.medidas.cache_clear()
            recursos.fichas()["objetos_urbanos/placa_teste"] = ficha
            pacote.sons = lambda engine: []                          # os 76 sons do jogo não têm nada com esta conta
            self.assertEqual(recursos.exportar(ids=["placa_teste"], engines=["unreal", "unity"]), 0)
            self.assertEqual(recursos.medidas()["objetos_urbanos/placa_teste"]["tamanho"], [0.8, 2.3, 0.1])
            for engine, malha, acabamento in (("unreal", "objetos_urbanos/SM_placa_teste.glb", "T_placa_teste_chapa_acabamento"),
                                              ("unity", "objetos_urbanos/placa_teste.fbx", "placa_teste_chapa_metal_liso")):
                with self.subTest(engine):
                    p = json.loads((recursos.pasta(engine) / "pacote.json").read_text(encoding="utf-8"))
                    self.assertEqual([a["arquivo"] for a in p["recursos"][0]["arquivos"]], [malha])
                    self.assertEqual(p["materiais"]["placa_teste_chapa"]["texturas"]["acabamento"], acabamento)
                    self.assertIn(acabamento, [t["nome"] for t in p["texturas"]])
        finally:
            (recursos.SAIDA, recursos.MEDIDAS), pacote.sons = antes, sons
            del recursos.fichas()["objetos_urbanos/placa_teste"]
            recursos.medidas.cache_clear()


class DoJogo(unittest.TestCase):
    def test_uma_peca_de_cada_tipo_nas_tres_engines(self):
        guardadas = dict(recursos.medidas())
        self.assertEqual(recursos.exportar(ids=AMOSTRA), 0)
        mudou = [k for k in guardadas if k.split("/")[1] in AMOSTRA and recursos.medidas()[k] != guardadas[k]]
        self.assertEqual(mudou, [], "o modelo mudou e a biblioteca guardava outra medida (já foi atualizada: confira e grave)")
        for engine in ("godot", "unreal", "unity"):
            with self.subTest(engine):
                pacote_ = json.loads((recursos.pasta(engine) / "pacote.json").read_text(encoding="utf-8"))
                for r in pacote_["recursos"]:
                    for m in r["materiais"].values():
                        self.assertIn(m, pacote_["materiais"], f"{r['id']}: material sem descrição")
                    for a in r["arquivos"]:
                        self.assertTrue((recursos.pasta(engine) / a["arquivo"]).is_file(), a["arquivo"])
                nomes = {t["nome"] for t in pacote_["texturas"]}
                usadas = {t for m in pacote_["materiais"].values() for t in m["texturas"].values()}
                self.assertEqual(usadas - nomes, set())


class Mapa(unittest.TestCase):
    """A cidade montada. A célula do morro tem o mirante, onde um poste já saiu com posição inválida; as duas de detalhe, malhas
    de vários materiais do jogo no mesmo material de fora, que já saíram com os vértices trocados; a quarta, uma boca do túnel; e
    a última, o armazém que é peça repetida e já saiu também na malha."""
    TUNEL = "base_3_m2"
    ARMAZEM = "base_7_m4"
    CELULAS = ["base_1_m2", "detalhe_2_m1", "detalhe_m3_m3", TUNEL, ARMAZEM]

    @classmethod
    def setUpClass(cls):
        cls.falhas = mapa.exportar(ids=cls.CELULAS)
        cls.pasta = Path(tempfile.mkdtemp(prefix="ucs-relevo-"))
        cls.arquivo = staticmethod(mapa._arquivo)

    def setUp(self):
        for nome in ("alturas.f32", "fixo.u8", "relevo.json"):
            shutil.copy(self.arquivo(nome), self.pasta / nome)
        mapa._arquivo = lambda nome: self.pasta / nome

    def tearDown(self):
        mapa._arquivo = self.arquivo

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.pasta, ignore_errors=True)

    def test_sai_igual_ao_jogo(self):
        """Relevo, malhas e colisão, lidos de volta com a conta de cada engine."""
        self.assertEqual(self.falhas, 0)
        for engine, celula in (("unreal", "mapa/SM_{}.glb"), ("unity", "mapa/{}.fbx")):
            with self.subTest(engine):
                m = json.loads((recursos.pasta(engine) / "mapa.json").read_text(encoding="utf-8"))
                lugares = {c["id"]: c["pos"] for c in m["celulas"]}
                for ident in self.CELULAS:
                    self.assertTrue((recursos.pasta(engine) / celula.format(ident)).is_file(), ident)
                    self.assertIn(ident, lugares)
                conhecidos = {f["id"] for f in recursos.fichas().values()}
                self.assertEqual(set(m["colocacoes"]) - conhecidos, set())

    def test_a_boca_do_tunel_abre(self):
        """O relevo sobe da pista ao alto do morro num passo só: é esse que cada engine deixa aberto, e nada mais."""
        bocas = self._do_jogo()["bocas"]
        self.assertEqual(len(bocas), 2)
        for engine, canto, passo in (("unreal", lambda r: r["local"][:2], 100.0), ("unity", lambda r: r["ladrilhos"][0]["local"][::2], 1.0)):
            relevo = json.loads((recursos.pasta(engine) / "mapa.json").read_text(encoding="utf-8"))["relevo"]
            for boca, aberta in zip(bocas, relevo["bocas"]):
                with self.subTest(engine, boca=boca):
                    x, z0, z1 = (boca["min"][0] + boca["max"][0]) / 2, boca["min"][1], boca["max"][1]
                    antes, a, b, depois = mapa.alturas_na_engine(engine, relevo, [(x, z) for z in (z0 - 1.0, z0, z1, z1 + 1.0)])
                    self.assertGreater(abs(b - a), 5.0)
                    self.assertLess(max(abs(a - antes), abs(depois - b)), 2.0)
                    meio = recursos.na_engine(engine, (x, 0.0, (z0 + z1) / 2))
                    meio = meio[:2] if engine == "unreal" else meio[::2]
                    for k in (0, 1):
                        self.assertAlmostEqual((aberta[0][k] + aberta[1][k]) / 2, meio[k], places=2)
                        for ponta in aberta:           # um quadrado inteiro da grade, ou a engine abriria o vizinho
                            self.assertAlmostEqual((ponta[k] - canto(relevo)[k]) / passo % 1.0, 0.0, places=4)

    def test_por_cima_da_boca_ha_morro(self):
        """O que o relevo deixa aberto se fecha com a malha da célula, para os olhos e para os pés; e a parede do túnel segura dos
        dois lados: na física da Unity, triângulo visto por trás não existe."""
        raiz, centro = recursos.pasta("base"), recursos.manifesto("mapa")[self.TUNEL]["centro"]
        celula = Glb(raiz / f"mapa/{self.TUNEL}.glb")

        def no_arquivo(x, y, z):               # a frente do glTF é +z, a do jogo é −z
            return [centro[0] - x, y - centro[1], centro[2] - z]
        boca = next(b for b in self._do_jogo()["bocas"] if abs(b["max"][1] - centro[2]) < 64.0)
        for x in (boca["min"][0] + 0.5, (boca["min"][0] + boca["max"][0]) / 2 + 0.3, boca["max"][0] - 0.5):
            for colisao in (False, True):
                alto = celula.raio(no_arquivo(x, 200.0, (boca["min"][1] + boca["max"][1]) / 2), [0.0, -1.0, 0.0], colisao)
                self.assertTrue(any(de_frente for d, de_frente in alto if d < alto[0][0] + 0.01), f"boca aberta por cima em x = {x} ({colisao=})")
                self.assertGreater(200.0 - alto[0][0], 7.0)
        x, z = (boca["min"][0] + boca["max"][0]) / 2, boca["min"][1] - 30.0
        for lado in (1.0, -1.0):
            achados = celula.raio(no_arquivo(x, 2.5, z), [lado, 0.0, 0.0], True)
            self.assertTrue(any(de_frente for d, de_frente in achados if d < 9.0), f"parede do túnel aberta para {lado:+.0f}")

    def test_peca_repetida_nao_esta_na_malha_da_celula(self):
        """O que virou posição sai uma vez só: na malha também, seria desenhado em dobro."""
        raiz, centro = recursos.pasta("base"), recursos.manifesto("mapa")[self.ARMAZEM]["centro"]
        (lugar,) = json.loads(self.arquivo("colocacoes.json").read_text(encoding="utf-8"))["recursos"]["armazem"]
        x, y, z = lugar["pos"]
        celula = Glb(raiz / f"mapa/{self.ARMAZEM}.glb").raio([centro[0] - x + 0.3, y + 50.0, centro[2] - z + 0.3], [0.0, -1.0, 0.0], False)
        self.assertTrue(celula and celula[0][0] > 49.0, "o armazém também está na malha da célula")

    def _do_jogo(self):
        return json.loads(self.arquivo("relevo.json").read_text(encoding="utf-8"))

    def test_os_comandos_saem_inteiros(self):
        """Toda ação com as teclas dela, e a mesma tecla em duas ações só quando elas não valem juntas; o desenho do toque fala de
        ações que existem e cabe na tela."""
        dividem = {"a_pe": {("interact", "reload")},             # no controle, recarregar só vale sem ninguém por perto
                   "volante": {("drive_accel", "move_forward"), ("drive_brake", "move_back")}}      # quem dirige não anda
        for engine in mapa.DAS_ENGINES:
            c = json.loads((recursos.pasta(engine) / "mapa.json").read_text(encoding="utf-8"))["controles"]
            modos = {a["id"]: a["modo"] for a in c["acoes"]}
            with self.subTest(engine):
                self.assertTrue({"move_forward", "interact", "fire", "drive_accel", "skip", "tab_next"} <= set(modos))
                self.assertEqual([a["id"] for a in c["acoes"] if not a["entradas"] or any("?" in e or e.endswith(":") for e in a["entradas"])], [])
                for modo, certos in dividem.items():
                    donos = {}
                    for a in c["acoes"]:
                        for e in a["entradas"] if a["modo"] in ("", modo) else ():
                            donos.setdefault(e, []).append(a["id"])
                    self.assertEqual({tuple(sorted(d)) for d in donos.values() if len(d) > 1}, certos, modo)
                toque, (largura, altura) = c["toque"], c["toque"]["tela"]
                self.assertTrue(set(toque["ligam"]) <= {b["acao"] for b in toque["botoes"]} <= set(modos))
                self.assertEqual({modos[a] for a in toque["qualquer_lugar"]}, {"conversa"})
                for b in toque["botoes"]:
                    self.assertIn(b["modo"], ("", modos[b["acao"]]), b["acao"])
                    x, y = -b["pos"][0], abs(b["pos"][1])
                    self.assertTrue(b["raio"] <= x <= largura / 2 and b["raio"] <= y <= altura / 2, b["acao"])

    def test_refazer_uma_celula_guarda_a_cor_das_outras(self):
        """Cada célula aponta para quadradinhos da paleta do mapa inteiro, que é uma imagem só."""
        pasta = recursos.pasta("base")
        paleta, lugares = pasta / "mapa/texturas/mapa_cor.png", Glb(pasta / "mapa/base_1_m2.glb").coordenadas("cenario_opaco")
        antes = cores(paleta, lugares)
        self.assertGreater(len(set(antes.values())), 5)
        esteira._exportar(pasta, ["mapa"], ["detalhe_m3_m3"])
        self.assertEqual(cores(paleta, lugares), antes)

    def _imagem(self, metros, faixa=None, bits=16):
        lado = math.isqrt(len(metros))
        menor, maior = faixa or mapa.faixa()
        teto = (1 << bits) - 1
        n = array.array("H" if bits == 16 else "B", [max(0, min(teto, round((h - menor) / (maior - menor) * teto))) for h in metros])
        saida = self.pasta / "de_fora.png"
        mapa.gravar_png(saida, lado, [mapa._bytes(n[j * lado:(j + 1) * lado], "big") if bits == 16 else n[j * lado:(j + 1) * lado].tobytes() for j in range(lado)], bits=bits)
        return saida

    def test_relevo_de_artista(self):
        """Morro mais alto fora da cidade: entra lá, e o chão que a cidade usa não se mexe."""
        antes, fixo = mapa.alturas(), self.arquivo("fixo.u8").read_bytes()
        mapa.costurar(self._imagem([h if f else h + 5.0 for h, f in zip(antes, fixo)]))
        depois = mapa.alturas()
        self.assertEqual(max(abs(a - b) for a, b, f in zip(antes, depois, fixo) if f), 0.0)
        self.assertAlmostEqual(max(b - a for a, b in zip(antes, depois)), 5.0, places=2)

    def test_relevo_que_nao_encaixa(self):
        antes, lado = mapa.alturas(), mapa.dados()["lado"]
        espelhado = array.array("f", b"".join(antes[j * lado:(j + 1) * lado].tobytes() for j in reversed(range(lado))))
        for imagem, motivo in (((espelhado,), "espelhado de norte a sul"), ((antes, (0.0, 200.0)), "a altura vai de"), ((antes, None, 8), "16 bits")):
            with self.subTest(motivo), self.assertRaisesRegex(base.Aviso, motivo):
                mapa.costurar(self._imagem(*imagem))


class Projetos(unittest.TestCase):
    def test_os_scripts_de_cada_engine_leem_o_pacote(self):
        for engine in projetos.ENGINES:
            with self.subTest(engine):
                tem = {r["id"] for r in json.loads((recursos.pasta(engine) / "pacote.json").read_text(encoding="utf-8"))["recursos"]}
                m = json.loads((recursos.pasta(engine) / "mapa.json").read_text(encoding="utf-8"))
                if not set(m["colocacoes"]) | {c["id"] for c in m["celulas"]} <= tem:
                    self.skipTest("o pacote daqui é só a amostra: rode ucs recursos-exportar e ucs recursos-mapa")
                saida = projetos.ensaiar(engine)
                if saida == projetos.FALTA_PROGRAMA:
                    self.skipTest("esta máquina não tem o SDK do .NET, que compila os scripts da Unity")
                self.assertEqual(saida, 0)


class TexturaESom(unittest.TestCase):
    def setUp(self):
        self.pasta = Path(tempfile.mkdtemp(prefix="ucs-mapas-"))

    def tearDown(self):
        shutil.rmtree(self.pasta, ignore_errors=True)

    def _cor(self, nome, r, g, b):
        saida = self.pasta / f"{nome}.png"
        pacote._rodar("-f", "lavfi", "-i", f"color=c=0x{r:02X}{g:02X}{b:02X}:s=16x16", "-frames:v", "1", "-pix_fmt", "rgb24", saida)
        return saida

    def _passar(self, entrada, engine):
        regra = recursos.perfis()["engines"][engine]["texturas"]
        saida = self.pasta / engine / f"{pacote.nome_na_engine(entrada.stem, regra)}.png"
        pacote._textura(entrada, saida, regra)
        return saida

    def _perto(self, veio, devia):
        for a, b in zip(veio, devia):
            self.assertLessEqual(abs(a - b), 2, f"{veio} em vez de {devia}")

    def test_canais_de_cada_engine(self):
        acabamento = self._cor("peca_acabamento", 200, 90, 40)      # oclusão 200, aspereza 90, metal 40
        origem = pixel(acabamento)[:3]
        self._perto(origem, (200, 90, 40))
        self._perto(pixel(self._passar(acabamento, "unreal")), (*origem, 255))
        self._perto(pixel(self._passar(acabamento, "unity")), (origem[2], origem[0], 0, 255 - origem[1]))
        self.assertEqual(self._passar(acabamento, "unity").name, "peca_metal_liso.png")
        normal = self._cor("peca_normal", 128, 200, 230)
        origem = pixel(normal)[:3]
        self._perto(pixel(self._passar(normal, "unity"))[:3], origem)
        self._perto(pixel(self._passar(normal, "unreal"))[:3], (origem[0], 255 - origem[1], origem[2]))

    def test_som_em_ciclo_emenda(self):
        ficha = next(f for f in recursos.fichas().values() if f["categoria"] == "audio" and f["receita"].get("ciclo"))
        entrada, saida = base.RAIZ / ficha["receita"]["arquivo"], self.pasta / "ciclo.wav"
        pacote.converter_som(entrada, saida, 48000, True)
        with wave.open(str(saida), "rb") as w:
            self.assertEqual((w.getsampwidth(), w.getframerate()), (2, 48000))
            canais, quadros = w.getnchannels(), w.getnframes()
            v = struct.unpack(f"<{quadros * canais}h", w.readframes(quadros))[::canais]
        r = subprocess.run([pacote._ffmpeg(), "-i", str(entrada)], capture_output=True, text=True)
        h, m, s = map(float, re.search(r"Duration: (\d+):(\d+):([\d.]+)", r.stderr).groups())
        self.assertAlmostEqual(quadros / 48000, 3600 * h + 60 * m + s, delta=0.02)
        passos = sorted(abs(b - a) for a, b in zip(v, v[1:]))
        self.assertLessEqual(abs(v[0] - v[-1]), max(passos[int(0.999 * len(passos))], 64), "estalo na emenda")


if __name__ == "__main__":
    if not esteira._python_do_ambiente() and not shutil.which("blender"):
        print("PULADO: a esteira não está instalada nesta máquina (python3 tools/studio/ucs.py instalar-pipeline)")
        sys.exit(0)
    unittest.main(verbosity=2)
