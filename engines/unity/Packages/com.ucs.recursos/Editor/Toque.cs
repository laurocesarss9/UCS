using System;
using System.IO;
using System.Linq;
using TMPro;
using UnityEditor;
using UnityEngine;
using UnityEngine.UI;

namespace UCS.Ferramentas
{
    /// <summary>
    /// A tela de toque da base como prefab: os mesmos botões, no mesmo lugar, do mesmo tamanho e com o mesmo nome. Nasce uma vez e é
    /// seu: troque o desenho, a letra e o lugar à vontade, que montar a cidade de novo não desfaz.
    /// </summary>
    public static class Toque
    {
        public const string Pasta = Pacote.Raiz + "/Toque", Arquivo = Pasta + "/Toque.prefab";
        const string BOTAO = Pasta + "/botao.png", APERTADO = Pasta + "/botao_apertado.png", DISCO = Pasta + "/direcional.png", MANETE = Pasta + "/manete.png";
        const float ALCANCE = 1.15f;                            // o dedo acerta um pouco fora do desenho: a imagem tem essa folga em volta
        const int LADO = 256;                                   // pontos de cada imagem

        public static GameObject Prefab(Pacote livro, Relatorio fora)
        {
            var tela = livro.Controles.toque;
            var seu = AssetDatabase.LoadAssetAtPath<GameObject>(Arquivo);
            if (seu != null)
            {
                var tem = seu.GetComponentsInChildren<TouchButton>(true).Select(b => b.action).ToArray();
                foreach (var b in tela.botoes.Where(b => !tem.Contains(b.acao)))
                    fora.Aviso("toque", $"a base tem o botão `{b.acao}`, e o seu {Arquivo} não: copie um dos que estão lá, ou apague o prefab para ele nascer de novo");
                fora.iguais++;
                return seu;
            }
            Directory.CreateDirectory(Pasta);
            var raiz = new GameObject("Toque");
            try
            {
                Montar(raiz, tela, Imagem(BOTAO, 0.42f, 0.85f), Imagem(APERTADO, 0.65f, 0.85f), Imagem(DISCO, 0.35f, 0.4f), Imagem(MANETE, 1f, 1f, 1f));
                var pronto = PrefabUtility.SaveAsPrefabAsset(raiz, Arquivo, out bool gravou);
                if (!gravou)
                    throw new Erro($"não deu para gravar {Arquivo}");
                fora.certos++;
                return pronto;
            }
            finally
            {
                UnityEngine.Object.DestroyImmediate(raiz);
            }
        }

        static void Montar(GameObject raiz, TelaDeToque tela, Sprite solto, Sprite apertado, Sprite fundo, Sprite manete)
        {
            var folha = raiz.AddComponent<Canvas>();
            folha.renderMode = RenderMode.ScreenSpaceOverlay;
            var medida = raiz.AddComponent<CanvasScaler>();
            medida.uiScaleMode = CanvasScaler.ScaleMode.ScaleWithScreenSize;
            medida.referenceResolution = new Vector2(tela.tela[0], tela.tela[1]);
            medida.screenMatchMode = CanvasScaler.ScreenMatchMode.Expand;       // tela mais larga ganha espaço, e não botão maior
            raiz.AddComponent<GraphicRaycaster>();

            // a parte sem furo de câmera nem canto redondo, com a mesma margem dos dois lados: virar o aparelho não muda nada de lugar
            var area = Caixa(raiz.transform, "Area", Vector2.zero, Vector2.one);
            var segura = area.gameObject.AddComponent<SafeArea>();
            segura.ReferenceOrientation = ScreenOrientation.LandscapeLeft;
            segura.Edges = SafeArea.SafeAreaMode.Left | SafeArea.SafeAreaMode.Right | SafeArea.SafeAreaMode.Top | SafeArea.SafeAreaMode.Bottom;
            segura.Alignment = SafeArea.AlignmentMode.CenterHorizontally | SafeArea.AlignmentMode.CenterVertically;

            // quem vem depois fica por cima: câmera, direcional e, sobre os dois, os botões
            var camera = Caixa(area, "Camera", Vector2.zero, Vector2.one);
            camera.gameObject.AddComponent<RaycastReceiver>();
            var esquerda = Caixa(area, "Direcional", Vector2.zero, new Vector2(tela.direcional.lado, 1f));
            var pega = esquerda.gameObject.AddComponent<RaycastReceiver>();
            var disco = Redondo(area, "Disco", fundo, Vector2.zero, tela.direcional.centro, tela.direcional.raio, Color.white);
            var bola = Redondo(disco.transform, "Manete", manete, new Vector2(0.5f, 0.5f), new[] { 0f, 0f }, tela.direcional.manete, Importador.Cor("F5B70AD9"));
            disco.raycastTarget = bola.raycastTarget = false;

            var direcional = esquerda.gameObject.AddComponent<TouchStick>();
            direcional.radius = tela.direcional.raio;
            (direcional.disc, direcional.knob, direcional.zone) = (disco, bola, pega);

            var toque = raiz.AddComponent<TouchControls>();
            toque.area = area.gameObject;
            toque.group = area.gameObject.AddComponent<CanvasGroup>();
            toque.stick = direcional;
            toque.look = camera.gameObject.AddComponent<TouchLook>();
            // do último para o primeiro: onde dois quase se tocam, vale o que a base cria antes, e aqui vale o que está por cima
            toque.buttons = tela.botoes.Reverse().Select(b => Botao(area, b, tela.ligam.Contains(b.acao), solto, apertado)).ToArray();
        }

        static TouchButton Botao(Transform area, Botao b, bool liga, Sprite solto, Sprite apertado)
        {
            var cor = Importador.Cor(b.cor);
            var face = Redondo(area, b.acao, solto, new Vector2(1f, b.canto == "cima" ? 1f : 0f), b.pos, b.raio, cor);
            var botao = face.gameObject.AddComponent<TouchButton>();
            (botao.action, botao.mode, botao.toggle, botao.shown) = (b.acao, b.modo, liga, !b.escondido);
            (botao.face, botao.idle, botao.pressed) = (face, solto, apertado);

            var nome = Caixa(face.transform, "Nome", new Vector2(0.5f, 0.5f), new Vector2(0.5f, 0.5f));
            nome.sizeDelta = new Vector2(1.7f, 1.2f) * b.raio;
            var letra = nome.gameObject.AddComponent<TextMeshProUGUI>();
            letra.text = b.texto;
            letra.color = cor;
            letra.alignment = TextAlignmentOptions.Center;
            letra.textWrappingMode = TextWrappingModes.NoWrap;
            letra.fontSizeMin = 8f;
            letra.fontSizeMax = b.raio * (b.texto.Contains('\n') ? 0.38f : 0.42f);
            letra.enableAutoSizing = true;                      // nome comprido encolhe, em vez de sair do círculo
            letra.raycastTarget = false;
            botao.label = letra;
            return botao;
        }

        /// <summary>`centro` é como na base: a distância do canto, com o y para baixo.</summary>
        static Image Redondo(Transform pai, string nome, Sprite desenho, Vector2 canto, float[] centro, float raio, Color cor)
        {
            var caixa = Caixa(pai, nome, canto, canto);
            caixa.anchoredPosition = new Vector2(centro[0], -centro[1]);
            caixa.sizeDelta = Vector2.one * (2f * raio * ALCANCE);
            var imagem = caixa.gameObject.AddComponent<Image>();
            imagem.sprite = desenho;
            imagem.color = cor;
            return imagem;
        }

        static RectTransform Caixa(Transform pai, string nome, Vector2 de, Vector2 ate)
        {
            var caixa = new GameObject(nome).AddComponent<RectTransform>();
            caixa.SetParent(pai, false);
            (caixa.anchorMin, caixa.anchorMax) = (de, ate);
            caixa.offsetMin = caixa.offsetMax = Vector2.zero;
            return caixa;
        }

        /// <summary>
        /// Um disco com um anel branco, que a cor do botão pinta. `miolo` e `anel` são o quanto cobrem; `tom`, do preto ao branco.
        /// </summary>
        static Sprite Imagem(string onde, float miolo, float anel, float tom = 0f)
        {
            if (!File.Exists(onde))
            {
                const float raio = LADO * 0.5f / ALCANCE, largura = raio * 0.06f;
                var pontos = new Color[LADO * LADO];
                for (int i = 0; i < pontos.Length; i++)
                {
                    float longe = new Vector2(i % LADO + 0.5f - LADO * 0.5f, i / LADO + 0.5f - LADO * 0.5f).magnitude;
                    float dentro = Mathf.Clamp01(raio - longe + 0.5f), borda = Mathf.Clamp01(longe - (raio - largura) + 0.5f);
                    float claro = Mathf.Lerp(tom, 1f, borda);
                    pontos[i] = new Color(claro, claro, claro, dentro * Mathf.Lerp(miolo, anel, borda));
                }
                var imagem = new Texture2D(LADO, LADO, TextureFormat.RGBA32, false);
                imagem.SetPixels(pontos);
                imagem.Apply();
                File.WriteAllBytes(onde, imagem.EncodeToPNG());
                UnityEngine.Object.DestroyImmediate(imagem);
            }
            AssetDatabase.ImportAsset(onde);
            var ajuste = (TextureImporter)AssetImporter.GetAtPath(onde);
            ajuste.textureType = TextureImporterType.Sprite;
            ajuste.spriteImportMode = SpriteImportMode.Single;
            ajuste.alphaIsTransparency = true;
            ajuste.mipmapEnabled = false;
            ajuste.wrapMode = TextureWrapMode.Clamp;
            ajuste.SaveAndReimport();
            return AssetDatabase.LoadAssetAtPath<Sprite>(onde) ?? throw new Erro($"{onde} não entrou como desenho de interface");
        }
    }
}
