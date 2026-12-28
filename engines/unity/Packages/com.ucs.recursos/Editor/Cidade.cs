using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using TMPro;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.EventSystems;
using UnityEngine.InputSystem.UI;
using UnityEngine.Rendering;
using UnityEngine.SceneManagement;

namespace UCS.Ferramentas
{
    /// <summary>
    /// Monta a cidade do pacote: `Cidade.unity`, com o que fica sempre na memória, e uma cena por quadrado de detalhe, que o jogo
    /// carrega em volta de quem anda. Em cada cena, tudo o que nasce daqui fica embaixo de `Gerado`, e montar de novo só refaz
    /// esse objeto: o que você puser fora dele fica como está.
    /// </summary>
    public sealed class Cidade
    {
        public const string Principal = Pacote.Raiz + "/Cenas/Cidade.unity", Celulas = CellSources.FOLDER, Gerado = "Gerado";
        const string TERRENO = Pacote.Raiz + "/mapa/terreno", PINTURA = "veiculo_pintura";
        const string VERSAO_DO_RELEVO = "1";

        readonly Pacote livro;
        readonly Dictionary<string, GameObject> modelos = new Dictionary<string, GameObject>();
        readonly Dictionary<(string, string), Material> pinturas = new Dictionary<(string, string), Material>();
        bool comLetra;
        public readonly Relatorio fora;
        public int celulas, pecas, nomes, letreiros;

        public Cidade(Pacote livro, Relatorio relatorio = null)
        {
            this.livro = livro;
            fora = relatorio ?? new Relatorio();
        }

        Mapa Mapa => livro.Mapa;

        /// <summary>A cidade inteira ou, com um ponto (em metros da Unity), os quadrados que o círculo toca.</summary>
        public Relatorio Montar((float x, float z)? centro = null, float raio = 0f)
        {
            if (!Application.isBatchMode && !EditorSceneManager.SaveCurrentModifiedScenesIfUserWantsTo())
                throw new Erro("montagem cancelada: havia cena aberta sem gravar");
            var fundo = livro.Fundo(centro, raio);
            var pedacos = livro.Pedacos(centro, raio);
            Exigir(pedacos.Append(fundo));
            comLetra = Resources.Load<UnityEngine.Object>("TMP Settings") != null;
            if (!comLetra)
                fora.Aviso("letreiros", "faltam os recursos do TextMeshPro: UCS > 1. Preparar o projeto, e monte de novo");
            try
            {
                Passo("relevo", 0f);
                var cidade = Abrir(Principal, NewSceneSetup.DefaultGameObjects, NewSceneMode.Single, out bool nova);
                var raiz = Refazer(cidade);
                Relevo(Pasta(raiz, "Relevo"));
                Agua(raiz);
                Encher(Pasta(raiz, "Fundo"), fundo);
                Comeco(cidade, raiz, pedacos, nova);
                if (comLetra)
                    Tela(cidade, raiz);
                Gravar(cidade, Principal);
                for (int i = 0; i < pedacos.Count; i++)
                {
                    Passo(pedacos[i].nome, (i + 1f) / (pedacos.Count + 1));
                    string onde = $"{Celulas}/{pedacos[i].nome}.unity";
                    var cena = Abrir(onde, NewSceneSetup.EmptyScene, NewSceneMode.Additive, out _);
                    Encher(Refazer(cena), pedacos[i]);
                    Gravar(cena, onde);
                    EditorSceneManager.CloseScene(cena, true);
                }
            }
            finally
            {
                EditorUtility.ClearProgressBar();
            }
            AssetDatabase.SaveAssets();                             // gravar a cena não grava os materiais e o relevo que ela usa
            NaVersaoFinal(pedacos);
            foreach (string id in livro.Escondidos())
                fora.Aviso("mapa", $"`{id}` fica fora: é carro da história, e quem o põe na rua é a missão");
            fora.certos += celulas + pecas + letreiros;
            return fora;
        }

        static void Passo(string nome, float quanto) => EditorUtility.DisplayProgressBar("Cidade do UCS", nome, quanto);

        /// <summary>Melhor parar antes de abrir a primeira cena que deixar a cidade pela metade.</summary>
        void Exigir(IEnumerable<Pedaco> pedacos)
        {
            var usados = pedacos.SelectMany(p => p.malhas.Select(m => m.id).Concat(p.pecas.Select(q => q.recurso.id))).Distinct().ToArray();
            var faltam = usados.Where(id => Modelo(id) == null).OrderBy(id => id, StringComparer.Ordinal).ToArray();
            if (faltam.Length > 0)
                throw new Erro($"{faltam.Length} de {usados.Length} modelos do mapa ainda não entraram ({string.Join(", ", faltam.Take(6))}…): UCS > 3. Importar tudo");
        }

        GameObject Modelo(string id)
        {
            if (!modelos.TryGetValue(id, out var m))
                modelos[id] = m = livro.recursos.TryGetValue(id, out var r) ? AssetDatabase.LoadAssetAtPath<GameObject>(livro.Destino(r)) : null;
            return m;
        }

        // --- cenas ---

        static Scene Abrir(string onde, NewSceneSetup comeco, NewSceneMode modo, out bool nova)
        {
            nova = !File.Exists(onde);
            if (!nova)
                return EditorSceneManager.OpenScene(onde, modo == NewSceneMode.Single ? OpenSceneMode.Single : OpenSceneMode.Additive);
            Directory.CreateDirectory(Path.GetDirectoryName(onde));
            var cena = EditorSceneManager.NewScene(comeco, modo);
            Gravar(cena, onde);                                 // a Unity não abre a segunda cena enquanto a primeira não tem arquivo
            return cena;
        }

        static void Gravar(Scene cena, string onde)
        {
            if (!EditorSceneManager.SaveScene(cena, onde))
                throw new Erro($"não deu para gravar {onde}");
        }

        static Transform Refazer(Scene cena)
        {
            foreach (var velho in cena.GetRootGameObjects().Where(o => o.name == Gerado))
                UnityEngine.Object.DestroyImmediate(velho);
            var novo = new GameObject(Gerado);
            SceneManager.MoveGameObjectToScene(novo, cena);
            return novo.transform;
        }

        static Transform Pasta(Transform pai, string nome)
        {
            var p = new GameObject(nome).transform;
            p.SetParent(pai, false);
            return p;
        }

        /// <summary>A lista de cenas do jogo final: a cidade primeiro, as suas no meio e as células no fim.</summary>
        static void NaVersaoFinal(List<Pedaco> pedacos)
        {
#if UCS_ADDRESSABLES
            pedacos = new List<Pedaco>();                                       // vão num grupo do Addressables: na lista também, iriam em dobro
#endif
            var suas = EditorBuildSettings.scenes.Where(c => c.path != Principal && !c.path.StartsWith(Celulas + "/") && File.Exists(c.path));
            EditorBuildSettings.scenes = suas.Prepend(new EditorBuildSettingsScene(Principal, true))
                .Concat(pedacos.Select(p => new EditorBuildSettingsScene($"{Celulas}/{p.nome}.unity", true))).ToArray();
        }

        // --- o que se vê ---

        void Encher(Transform pai, Pedaco pedaco)
        {
            foreach (var c in pedaco.malhas)
            {
                var celula = Por(pai, livro.recursos[c.id], c.pos, 0f, 1f);
                Parado(celula);
                Letreiros(celula, livro.recursos[c.id], new Colocacao());
                celulas++;
            }
            foreach (var (recurso, lugar) in pedaco.pecas)
            {
                var peca = Por(pai, recurso, lugar.pos, lugar.giro, lugar.escala);
                if (recurso.tipo != "veiculo")
                    Parado(peca);
                if (lugar.cor != "")
                    Pintar(peca, recurso, lugar.cor);
                if (lugar.id != "")
                {
                    peca.name = lugar.id;
                    peca.AddComponent<MapPlace>().id = lugar.id;
                    nomes++;
                }
                Letreiros(peca, recurso, lugar);
                pecas++;
            }
        }

        GameObject Por(Transform pai, Recurso recurso, float[] pos, float giro, float escala)
        {
            var modelo = Modelo(recurso.id);
            var o = (GameObject)PrefabUtility.InstantiatePrefab(modelo, pai);
            o.transform.SetLocalPositionAndRotation(V(pos), Quaternion.Euler(0f, giro, 0f) * modelo.transform.localRotation);
            o.transform.localScale = modelo.transform.localScale * escala;
            return o;
        }

        static Vector3 V(float[] p) => new Vector3(p[0], p[1], p[2]);

        static void Parado(GameObject o)
        {
            foreach (var t in o.GetComponentsInChildren<Transform>(true))
                GameObjectUtility.SetStaticEditorFlags(t.gameObject, StaticEditorFlags.BatchingStatic);
        }

        /// <summary>Carro de cor própria: um material por cor, e não por carro, para a engine desenhar os iguais juntos.</summary>
        void Pintar(GameObject carro, Recurso recurso, string cor)
        {
            if (!recurso.materiais.TryGetValue(PINTURA, out string id))
                return;                                             // táxi, viatura: a cor já vem no adesivo
            var pintado = Pintura(id, cor.TrimStart('#').ToUpperInvariant());
            foreach (var r in carro.GetComponentsInChildren<Renderer>(true))
            {
                var usados = r.sharedMaterials;
                bool mudou = false;
                for (int i = 0; i < usados.Length; i++)
                    if (usados[i] != null && usados[i].name == id)
                    {
                        usados[i] = pintado;
                        mudou = true;
                    }
                if (mudou)
                    r.sharedMaterials = usados;
            }
        }

        Material Pintura(string id, string cor)
        {
            if (pinturas.TryGetValue((id, cor), out var pronta))
                return pronta;
            string pasta = $"{Pacote.Raiz}/materiais/pinturas", onde = $"{pasta}/{id}_{cor}.mat";
            var fabrica = AssetDatabase.LoadAssetAtPath<Material>(Pacote.DestinoDoMaterial(id));
            var m = AssetDatabase.LoadAssetAtPath<Material>(onde);
            if (m == null)
            {
                Directory.CreateDirectory(pasta);
                m = new Material(fabrica) { name = $"{id}_{cor}" };
                AssetDatabase.CreateAsset(m, onde);
            }
            m.CopyPropertiesFromMaterial(fabrica);
            m.SetColor("_BaseColor", Importador.Cor(cor));
            EditorUtility.SetDirty(m);
            return pinturas[(id, cor)] = m;
        }

        /// <summary>O texto do jogo é escrito pela engine: assim muda de língua sem mexer em textura.</summary>
        void Letreiros(GameObject dono, Recurso recurso, Colocacao lugar)
        {
            foreach (var l in comLetra ? recurso.letreiros : Array.Empty<Letreiro>())
            {
                string texto = Pacote.TextoDe(l, lugar);
                if (texto == "")
                    continue;
                var placa = new GameObject("letreiro " + texto);
                placa.transform.SetParent(dono.transform, false);
                var t = placa.AddComponent<TextMeshPro>();
                t.rectTransform.localPosition = V(l.pos);
                t.rectTransform.localRotation = Quaternion.LookRotation(-V(l.olha));      // a letra olha para trás do próprio eixo
                t.rectTransform.sizeDelta = new Vector2(l.largura, l.altura);
                t.text = texto;
                t.color = Importador.Cor(l.cor);
                t.alignment = TextAlignmentOptions.Center;
                t.textWrappingMode = TextWrappingModes.NoWrap;
                t.fontSizeMin = 0.1f;
                t.fontSizeMax = 72f;
                t.enableAutoSizing = true;
                t.ForceMeshUpdate();
                float tamanho = t.fontSize;                     // achado agora: no jogo, ninguém procura de novo
                t.enableAutoSizing = false;
                t.fontSize = tamanho;
                letreiros++;
            }
        }

        // --- relevo e mar ---

        void Relevo(Transform pai)
        {
            var relevo = Mapa.relevo;
            Directory.CreateDirectory(TERRENO);
            var camadas = relevo.camadas.Select(Camada).ToArray();
            var chao = GraphicsSettings.defaultRenderPipeline == null ? null : GraphicsSettings.defaultRenderPipeline.defaultTerrainMaterial;
            if (chao == null)
                fora.Aviso("relevo", "o projeto está sem a URP, e o chão vai aparecer cor-de-rosa: UCS > 1. Preparar o projeto");
            foreach (var l in relevo.ladrilhos)
            {
                var o = Terrain.CreateTerrainGameObject(Ladrilho(relevo, l, camadas));
                o.name = $"relevo_{l.coluna}_{l.linha}";
                o.transform.SetParent(pai, false);
                o.transform.localPosition = V(l.local);
                var t = o.GetComponent<Terrain>();
                t.materialTemplate = chao;
                t.drawInstanced = true;
                t.drawTreesAndFoliage = false;
                t.heightmapPixelError = 8f;
                t.basemapDistance = 250f;
                t.shadowCastingMode = ShadowCastingMode.On;
                t.allowAutoConnect = true;
            }
            Terrain.SetConnectivityDirty();
        }

        /// <summary>Só é refeito quando o relevo do pacote muda: o que você esculpir por cima, na Unity, fica.</summary>
        TerrainData Ladrilho(Relevo relevo, Ladrilho l, TerrainLayer[] camadas)
        {
            string onde = $"{TERRENO}/relevo_{l.coluna}_{l.linha}.asset";
            var buracos = Buracos(relevo, l);
            string marca = livro.Assinatura(l.arquivo, VERSAO_DO_RELEVO + livro.Assinatura(l.cobertura, string.Join(";", buracos)));
            var dados = AssetDatabase.LoadAssetAtPath<TerrainData>(onde);
            if (dados != null && AssetImporter.GetAtPath(onde).userData == marca)
                return dados;
            bool novo = dados == null;
            if (novo)
            {
                dados = new TerrainData { name = Path.GetFileNameWithoutExtension(onde) };
                AssetDatabase.CreateAsset(dados, onde);          // antes de pintar: a pintura mora dentro deste arquivo
            }
            dados.heightmapResolution = relevo.lado;            // muda o tamanho, que por isso vem depois
            dados.size = V(relevo.tamanho);
            dados.SetHeights(0, 0, Alturas(relevo.lado, l.arquivo));
            dados.terrainLayers = camadas;
            Pintar(dados, l.cobertura, camadas.Length);
            var inteiro = new bool[dados.holesResolution, dados.holesResolution];
            for (int z = 0; z < dados.holesResolution; z++)
                for (int x = 0; x < dados.holesResolution; x++)
                    inteiro[z, x] = !buracos.Contains((x, z));
            dados.SetHoles(0, 0, inteiro);
            foreach (var pintura in dados.alphamapTextures.Where(p => !AssetDatabase.Contains(p)))
                AssetDatabase.AddObjectToAsset(pintura, dados);
            EditorUtility.SetDirty(dados);
            AssetDatabase.SaveAssetIfDirty(dados);
            Importador.Marcar(onde, marca);
            return dados;
        }

        float[,] Alturas(int lado, string arquivo)
        {
            byte[] cru = File.ReadAllBytes(Path.Combine(livro.pasta, arquivo));
            if (cru.Length != lado * lado * 2)
                throw new Erro($"{arquivo} tem {cru.Length} bytes, e devia ter {lado * lado * 2}");
            var fora = new float[lado, lado];
            for (int z = 0, i = 0; z < lado; z++)
                for (int x = 0; x < lado; x++, i += 2)
                    fora[z, x] = (cru[i] | cru[i + 1] << 8) / 65535f;
            return fora;
        }

        /// <summary>A imagem diz quanto há de areia, mata, comunidade e rocha; o que falta para completar é cidade.</summary>
        void Pintar(TerrainData dados, string arquivo, int camadas)
        {
            var imagem = new Texture2D(2, 2, TextureFormat.RGBA32, false);
            if (!imagem.LoadImage(File.ReadAllBytes(Path.Combine(livro.pasta, arquivo))))
                throw new Erro($"não consegui ler {arquivo}");
            int lado = imagem.width;
            var pontos = imagem.GetPixels32();                  // a primeira linha é a de baixo, o sul, como no terreno
            var quanto = new float[lado, lado, camadas];
            for (int z = 0; z < lado; z++)
                for (int x = 0; x < lado; x++)
                {
                    var p = pontos[z * lado + x];
                    float soma = Mathf.Max(255f, p.r + p.g + p.b + p.a);
                    quanto[z, x, 0] = p.r / soma;
                    quanto[z, x, 1] = p.g / soma;
                    quanto[z, x, 2] = p.b / soma;
                    quanto[z, x, 3] = p.a / soma;
                    quanto[z, x, 4] = Mathf.Max(0f, 255f - p.r - p.g - p.b - p.a) / soma;
                }
            UnityEngine.Object.DestroyImmediate(imagem);
            dados.alphamapResolution = lado;
            dados.baseMapResolution = lado;
            dados.SetAlphamaps(0, 0, quanto);
        }

        /// <summary>As bocas do túnel que caem neste ladrilho, em quadrados da grade.</summary>
        public static HashSet<(int x, int z)> Buracos(Relevo relevo, Ladrilho l)
        {
            var fora = new HashSet<(int, int)>();
            float passo = relevo.tamanho[0] / (relevo.lado - 1);
            foreach (var boca in relevo.bocas)
                for (float x = boca[0][0] + passo * 0.5f; x < boca[1][0]; x += passo)
                    for (float z = boca[0][1] + passo * 0.5f; z < boca[1][1]; z += passo)
                    {
                        int i = Mathf.FloorToInt((x - l.local[0]) / passo), j = Mathf.FloorToInt((z - l.local[2]) / passo);
                        if (i >= 0 && j >= 0 && i < relevo.lado - 1 && j < relevo.lado - 1)
                            fora.Add((i, j));
                    }
            return fora;
        }

        /// <summary>
        /// Nasce uma vez, com a cor da base e um grão desenhado aqui, e passa a ser sua: troque a textura, e o chão inteiro muda.
        /// </summary>
        static TerrainLayer Camada(Camada c)
        {
            string onde = $"{TERRENO}/{c.nome}.terrainlayer", imagem = $"{TERRENO}/chao_{c.nome}.png";
            var camada = AssetDatabase.LoadAssetAtPath<TerrainLayer>(onde);
            if (camada != null)
                return camada;
            if (!File.Exists(imagem))
            {
                File.WriteAllBytes(imagem, Grao(Importador.Cor(c.cor)));
                AssetDatabase.ImportAsset(imagem);
            }
            camada = new TerrainLayer
            {
                diffuseTexture = AssetDatabase.LoadAssetAtPath<Texture2D>(imagem), tileSize = new Vector2(8f, 8f), metallic = 0f, smoothness = 0.05f,
            };
            AssetDatabase.CreateAsset(camada, onde);
            return camada;
        }

        /// <summary>Manchas suaves que emendam de um lado ao outro, para o chão não ser uma cor chapada.</summary>
        static byte[] Grao(Color cor)
        {
            const int lado = 256;
            var pontos = new Color[lado * lado];
            for (int y = 0; y < lado; y++)
                for (int x = 0; x < lado; x++)
                {
                    float g = 0f, forca = 0.5f;
                    for (int malha = 8; malha <= 128; malha *= 2, forca *= 0.6f)
                        g += (Mancha(x * malha / (float)lado, y * malha / (float)lado, malha) - 0.5f) * forca;
                    pontos[y * lado + x] = new Color(cor.r * (1f + g * 0.35f), cor.g * (1f + g * 0.35f), cor.b * (1f + g * 0.35f), 1f);
                }
            var imagem = new Texture2D(lado, lado, TextureFormat.RGBA32, false);
            imagem.SetPixels(pontos);
            imagem.Apply();
            byte[] png = imagem.EncodeToPNG();
            UnityEngine.Object.DestroyImmediate(imagem);
            return png;
        }

        static float Mancha(float x, float y, int malha)
        {
            int i = Mathf.FloorToInt(x), j = Mathf.FloorToInt(y);
            float u = Mathf.SmoothStep(0f, 1f, x - i), v = Mathf.SmoothStep(0f, 1f, y - j);
            float Em(int a, int b)
            {
                uint n = (uint)(a % malha) * 374761393u + (uint)(b % malha) * 668265263u + (uint)malha * 2246822519u;
                n = (n ^ n >> 13) * 1274126177u;
                return (n >> 8 & 0xFFFF) / 65535f;
            }
            return Mathf.Lerp(Mathf.Lerp(Em(i, j), Em(i + 1, j), u), Mathf.Lerp(Em(i, j + 1), Em(i + 1, j + 1), u), v);
        }

        /// <summary>Um plano na altura do mar. O material nasce uma vez e é seu: é nele que entra a água de verdade.</summary>
        void Agua(Transform raiz)
        {
            string onde = Pacote.DestinoDoMaterial("agua");
            var m = AssetDatabase.LoadAssetAtPath<Material>(onde);
            if (m == null)
            {
                m = new Material(Shader.Find(Superficie.Sombreador)) { name = "agua" };
                m.SetColor("_BaseColor", Importador.Cor("#1D4A55"));
                m.SetFloat("_Smoothness", 0.93f);
                Superficie.Ajustar(m);
                AssetDatabase.CreateAsset(m, onde);
            }
            var mar = GameObject.CreatePrimitive(PrimitiveType.Plane);
            mar.name = "Agua";
            UnityEngine.Object.DestroyImmediate(mar.GetComponent<Collider>());
            mar.transform.SetParent(raiz, false);
            mar.transform.localPosition = new Vector3(0f, Mapa.agua, 0f);
            mar.transform.localScale = new Vector3(1200f, 1f, 1200f);      // o plano da Unity tem 10 m: 12 km, até o horizonte
            var r = mar.GetComponent<MeshRenderer>();
            r.sharedMaterial = m;
            r.shadowCastingMode = ShadowCastingMode.Off;
        }

        // --- começo, câmera e medição ---

        void Comeco(Scene cidade, Transform raiz, List<Pedaco> pedacos, bool nova)
        {
            var inicio = Pasta(raiz, "Inicio");
            inicio.SetLocalPositionAndRotation(V(Mapa.inicio.pos), Quaternion.Euler(0f, Mapa.inicio.giro, 0f));
            inicio.gameObject.AddComponent<MapPlace>().id = "inicio";

            var carregador = Pasta(raiz, "Carregador").gameObject.AddComponent<CellStreamer>();
            carregador.cellSize = Mapa.celula;
            carregador.cells = pedacos.Select(p => new CellStreamer.Cell { scene = p.nome, x = p.x, z = p.z }).ToArray();
            carregador.reaches = Mapa.perfis.Select(p => new CellStreamer.Reach { load = p.carregar_m, unload = p.soltar_m }).ToArray();

            var ritmo = Pasta(raiz, "Ritmo").gameObject.AddComponent<QualityExtras>();
            ritmo.surface = Shader.Find(Superficie.Sombreador);
            ritmo.levels = Mapa.perfis.Select((p, i) => new QualityExtras.Level { frames = p.quadros, simple = i == 0 }).ToArray();

            var medicao = Pasta(raiz, "Medicao").gameObject.AddComponent<PerformanceTest>();
            medicao.warmUp = Mapa.cenas.aquecer_s;
            medicao.fieldOfView = Mapa.cenas.campo_de_visao;
            medicao.profiles = Mapa.perfis.Select(p => p.id).ToArray();
            medicao.streamer = carregador;
            medicao.takes = Mapa.cenas.lista.Select(c => new PerformanceTest.Take
            {
                id = c.id, title = c.nome, weather = c.clima, hour = c.hora, seconds = c.segundos,
                path = c.camera.Select(V).ToArray(), lookFrom = V(c.olhar[0]), lookTo = V(c.olhar[1]),
            }).ToArray();
            if (nova)
                Primeira(cidade, inicio);
        }

        /// <summary>A tela de toque e, se a cena ainda não tem, quem leva os toques até ela.</summary>
        void Tela(Scene cidade, Transform raiz)
        {
            PrefabUtility.InstantiatePrefab(Toque.Prefab(livro, fora), raiz);
            if (cidade.GetRootGameObjects().Any(o => o.GetComponentInChildren<EventSystem>(true) != null))
                return;
            var eventos = Pasta(raiz, "Eventos").gameObject;
            eventos.AddComponent<EventSystem>();
            eventos.AddComponent<InputSystemUIInputModule>();
        }

        /// <summary>Só na primeira montagem: a câmera e o sol são seus daí em diante.</summary>
        void Primeira(Scene cidade, Transform inicio)
        {
            foreach (var o in cidade.GetRootGameObjects())
            {
                if (o.TryGetComponent<Camera>(out var camera))
                {
                    camera.fieldOfView = Mapa.cenas.campo_de_visao;
                    camera.nearClipPlane = 0.08f;
                    camera.farClipPlane = 4000f;
                    o.transform.SetPositionAndRotation(inicio.position + Vector3.up * 1.7f, inicio.rotation);
                    o.AddComponent<FlyCamera>();
                }
                if (o.TryGetComponent<Light>(out var sol))
                {
                    o.name = "Sol";
                    o.transform.rotation = Quaternion.Euler(48f, -35f, 0f);
                    sol.color = new Color(1f, 0.957f, 0.878f);
                    sol.intensity = 1.6f;
                    sol.shadows = LightShadows.Soft;
                    o.AddComponent<NightWindows>();
                }
            }
        }
    }
}
