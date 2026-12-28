using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using UnityEditor;
using UnityEngine;

namespace UCS.Ferramentas
{
    /// <summary>O que entrou, o que já estava em dia e o que não bateu, com o ID de cada um. Nada é escondido.</summary>
    public sealed class Relatorio
    {
        public int certos, iguais;
        public readonly List<string> avisos = new List<string>(), erros = new List<string>();

        public void Aviso(string quem, string texto)
        {
            avisos.Add($"{quem}: {texto}");
            Debug.LogWarning($"[ucs] {quem}: {texto}");
        }

        public void Erro(string quem, string texto)
        {
            erros.Add($"{quem}: {texto}");
            Debug.LogError($"[ucs] {quem}: {texto}");
        }

        public string Resumo => $"{certos} prontos e conferidos, {iguais} já estavam em dia, {avisos.Count} aviso(s), {erros.Count} erro(s)";

        public string Gravar(string nome)
        {
            string arquivo = $"Logs/UCS/{nome}";
            Directory.CreateDirectory("Logs/UCS");
            File.WriteAllLines(arquivo, new[] { Resumo }.Concat(erros.Select(e => "ERRO   " + e)).Concat(avisos.Select(a => "AVISO  " + a)));
            Debug.Log($"[ucs] {Resumo}. Relatório: {arquivo}");
            return arquivo;
        }
    }

    /// <summary>
    /// Traz o pacote para Assets/UCS e confere cada recurso contra as medidas da base: tamanho, níveis, triângulos, colisão,
    /// materiais, esqueleto e duração. Rodar de novo só refaz o que mudou no pacote: a marca de cada arquivo fica nele mesmo.
    /// </summary>
    public sealed class Importador
    {
        const string VERSAO = "1";                        // muda quando o que se faz com o arquivo muda: tudo é importado de novo
        const float FOLGA = 0.02f;                        // m de diferença na medida
        const string MANEQUIM = "manequim";
        const string POR_CONFERIR = "Library/UCS/por_conferir.txt";      // se a Unity cair no meio, o que está aqui entra de novo

        readonly Pacote livro;
        public readonly Relatorio fora;
        Dictionary<string, Material> prontos;

        public Importador(Pacote livro, Relatorio relatorio = null)
        {
            this.livro = livro;
            fora = relatorio ?? new Relatorio();
        }

        /// <summary>`materiais` e `audio` também são pedidos; sem pedido, vem tudo.</summary>
        public Relatorio Importar(params string[] pedidos)
        {
            var ids = pedidos.Where(p => p != "materiais" && p != "audio").ToArray();
            var recursos = ids.Length > 0 || pedidos.Length == 0 ? livro.Escolher(ids) : new List<Recurso>();
            var materiais = pedidos.Contains("materiais") ? livro.materiais.Keys.ToList() : livro.MateriaisDe(recursos);
            try
            {
                Passo("texturas", 0.05f);
                Texturas(livro.TexturasDe(materiais));
                Passo("materiais", 0.2f);
                Materiais(materiais);
                var movimentos = recursos.Where(r => r.tipo == "movimento").ToList();
                Passo("modelos", 0.3f);
                Modelos(recursos.Where(r => r.tipo != "movimento"));
                Passo("movimentos", 0.8f);
                Movimentos(movimentos);
                if (pedidos.Length == 0 || pedidos.Contains("audio"))
                {
                    Passo("sons", 0.9f);
                    Sons(livro.audio);
                }
            }
            finally
            {
                EditorUtility.ClearProgressBar();
                AssetDatabase.SaveAssets();
            }
            return fora;
        }

        static void Passo(string nome, float quanto) => EditorUtility.DisplayProgressBar("Pacote do UCS", nome, quanto);

        // --- trazer os arquivos ---

        sealed class Entrada<T> { public T dado; public string destino, marca; }

        /// <summary>
        /// Copia o que mudou, ajusta o importador de cada um e importa tudo de uma vez. Devolve os que entraram agora, para conferir.
        /// A marca entra junto com os ajustes: posta depois, a Unity veria o .meta mudar e importaria tudo outra vez.
        /// </summary>
        List<Entrada<T>> Trazer<T>(IEnumerable<T> lista, Func<T, string> origem, Func<T, string> receita, Action<T, AssetImporter> ajustar)
        {
            var novos = new List<Entrada<T>>();
            var porConferir = PorConferir();
            foreach (var dado in lista)
            {
                string de = origem(dado), destino = $"{Pacote.Raiz}/{de}", marca = livro.Assinatura(de, VERSAO + receita(dado));
                var antes = AssetImporter.GetAtPath(destino);
                if (antes != null && antes.userData == marca && !porConferir.Contains(destino))
                {
                    fora.iguais++;
                    continue;
                }
                Directory.CreateDirectory(Path.GetDirectoryName(destino));
                File.Copy(Path.Combine(livro.pasta, de), destino, true);
                novos.Add(new Entrada<T> { dado = dado, destino = destino, marca = marca });
            }
            if (novos.Count == 0)
                return novos;
            porConferir.UnionWith(novos.Select(n => n.destino));
            Anotar(porConferir);
            AssetDatabase.Refresh(ImportAssetOptions.ForceSynchronousImport);
            AssetDatabase.StartAssetEditing();
            try
            {
                foreach (var n in novos)
                {
                    var importador = AssetImporter.GetAtPath(n.destino);
                    if (importador == null)
                        continue;
                    ajustar(n.dado, importador);
                    importador.userData = n.marca;
                    importador.SaveAndReimport();
                }
            }
            finally
            {
                AssetDatabase.StopAssetEditing();
            }
            return novos;
        }

        /// <summary>Confere o que entrou. O que deu errado perde a marca, e é tentado de novo na próxima vez.</summary>
        void Conferir<T>(List<Entrada<T>> novos, Func<T, string> nome, Action<T, string> olhar)
        {
            foreach (var n in novos)
            {
                try
                {
                    if (AssetImporter.GetAtPath(n.destino) == null)
                        throw new Erro("a Unity não reconheceu o arquivo; veja o Console");
                    olhar(n.dado, n.destino);
                    fora.certos++;
                }
                catch (Erro erro)
                {
                    fora.Erro(nome(n.dado), $"{n.destino}: {erro.Message}");
                    Marcar(n.destino, "");
                }
            }
            var porConferir = PorConferir();
            porConferir.ExceptWith(novos.Select(n => n.destino));
            Anotar(porConferir);
        }

        /// <summary>Grava a marca no .meta sem importar de novo.</summary>
        public static void Marcar(string destino, string marca)
        {
            var importador = AssetImporter.GetAtPath(destino);
            if (importador == null)
                return;
            importador.userData = marca;
            EditorUtility.SetDirty(importador);
            AssetDatabase.WriteImportSettingsIfDirty(destino);
        }

        static HashSet<string> PorConferir() => new HashSet<string>(File.Exists(POR_CONFERIR) ? File.ReadAllLines(POR_CONFERIR) : Array.Empty<string>());

        static void Anotar(HashSet<string> destinos)
        {
            Directory.CreateDirectory(Path.GetDirectoryName(POR_CONFERIR));
            if (destinos.Count > 0)
                File.WriteAllLines(POR_CONFERIR, destinos);
            else
                File.Delete(POR_CONFERIR);
        }

        // --- texturas ---

        void Texturas(List<Textura> lista)
        {
            var paletas = livro.Paletas();
            var novas = Trazer(lista, t => t.arquivo, t => $"{t.tipo}{t.srgb}{t.repete}{paletas.Contains(t.nome)}",
                (t, i) => Ajustar((TextureImporter)i, t, paletas.Contains(t.nome)));
            Conferir(novas, t => t.nome, (t, onde) =>
            {
                if (AssetDatabase.LoadAssetAtPath<Texture2D>(onde) == null)
                    throw new Erro("não virou textura");
            });
        }

        /// <summary>Paleta é um quadradinho por cor: sem filtro, sem compressão e sem redução, ou a cor vaza para a peça ao lado.</summary>
        static void Ajustar(TextureImporter i, Textura t, bool paleta)
        {
            i.textureType = t.tipo == "normal" ? TextureImporterType.NormalMap : TextureImporterType.Default;
            i.sRGBTexture = t.srgb;
            i.alphaSource = TextureImporterAlphaSource.FromInput;      // no acabamento, o alfa é o quanto a peça brilha
            i.alphaIsTransparency = false;
            i.wrapMode = t.repete ? TextureWrapMode.Repeat : TextureWrapMode.Clamp;
            i.filterMode = paleta ? FilterMode.Point : FilterMode.Bilinear;
            i.anisoLevel = t.repete ? 4 : 1;                           // chão e parede são vistos de lado
            i.mipmapEnabled = !paleta;
            i.streamingMipmaps = !paleta;
            i.isReadable = false;
            i.textureCompression = paleta ? TextureImporterCompression.Uncompressed : TextureImporterCompression.Compressed;
            var celular = i.GetPlatformTextureSettings("Android");
            celular.overridden = true;
            celular.maxTextureSize = 1024;
            celular.format = paleta ? TextureImporterFormat.RGBA32 : t.tipo == "cor" ? TextureImporterFormat.ASTC_6x6 : TextureImporterFormat.ASTC_5x5;
            i.SetPlatformTextureSettings(celular);
        }

        // --- materiais ---

        /// <summary>Um material por material do pacote, todos com o mesmo sombreador. São refeitos a cada importação: mude o pacote
        /// ou o sombreador, ou troque o material no modelo por um seu.</summary>
        void Materiais(List<string> ids)
        {
            prontos = new Dictionary<string, Material>();
            if (ids.Count == 0)
                return;
            var sombreador = Shader.Find(Superficie.Sombreador);
            if (sombreador == null)
                throw new Erro($"não achei o sombreador {Superficie.Sombreador}: o pacote com.ucs.recursos está em Packages/?");
            Directory.CreateDirectory(Path.GetDirectoryName(Pacote.DestinoDoMaterial("x")));
            foreach (string id in ids)
            {
                string onde = Pacote.DestinoDoMaterial(id);
                var m = AssetDatabase.LoadAssetAtPath<Material>(onde);
                bool novo = m == null;
                if (novo)
                    m = new Material(sombreador) { name = id };
                m.shader = sombreador;
                Pintar(m, id, livro.materiais[id]);
                if (novo)
                    AssetDatabase.CreateAsset(m, onde);
                else
                    EditorUtility.SetDirty(m);
                prontos[id] = m;
            }
            AssetDatabase.SaveAssets();
        }

        void Pintar(Material m, string id, Acabamento s)
        {
            m.SetColor("_BaseColor", Cor(s.cor));
            m.SetFloat("_Smoothness", s.texturas.ContainsKey("acabamento") ? 1f : 1f - s.aspereza);
            m.SetFloat("_Metallic", s.metal);
            m.SetFloat("_VertexColor", s.cor_do_vertice ? 1f : 0f);
            m.SetFloat("_Surface", s.transparente ? 1f : 0f);
            m.SetFloat("_Cull", (float)(s.dois_lados ? UnityEngine.Rendering.CullMode.Off : UnityEngine.Rendering.CullMode.Back));
            foreach (var (tipo, campo, _) in Superficie.Texturas)
            {
                Texture2D textura = null;
                if (s.texturas.TryGetValue(tipo, out string nome))
                {
                    textura = AssetDatabase.LoadAssetAtPath<Texture2D>($"{Pacote.Raiz}/{livro.texturas[nome].arquivo}");
                    if (textura == null)
                        fora.Erro(id, $"a textura {nome} não entrou");
                }
                m.SetTexture(campo, textura);
            }
            m.enableInstancing = true;
            Superficie.Ajustar(m);
        }

        public static Color Cor(string texto)
        {
            if (!ColorUtility.TryParseHtmlString(texto.StartsWith("#") ? texto : "#" + texto, out var cor))
                throw new Erro($"não sei ler a cor {texto}");
            return cor;
        }

        Material MaterialDe(string id)
        {
            if (!prontos.TryGetValue(id, out var m))
                prontos[id] = m = AssetDatabase.LoadAssetAtPath<Material>(Pacote.DestinoDoMaterial(id));
            return m;
        }

        // --- modelos ---

        void Modelos(IEnumerable<Recurso> lista)
        {
            var novos = Trazer(lista, r => r.Fonte, r => string.Join("|", r.materiais.Select(m => m.Key + "=" + m.Value)) + r.tipo,
                (r, i) => Ajustar((ModelImporter)i, r, r.tipo == "pessoa" ? ModelImporterAnimationType.Human : ModelImporterAnimationType.None));
            Conferir(novos, r => r.id, (r, onde) =>
            {
                Conferencia.Modelo(r, AssetDatabase.LoadAssetAtPath<GameObject>(onde), id => MaterialDe(id), FOLGA);
                if (r.tipo == "pessoa")
                    Ossos(onde);
            });
        }

        /// <summary>As escolhas do importador, sempre as mesmas. O que se faz com os nomes da malha (níveis e colisão) está em
        /// Modelos.cs, e vale também para quem reimportar à mão.</summary>
        void Ajustar(ModelImporter i, Recurso r, ModelImporterAnimationType esqueleto)
        {
            bool movimento = r.tipo == "movimento";
            i.globalScale = 1f;
            i.useFileScale = true;                                     // o arquivo já vem em metros
            i.bakeAxisConversion = false;                              // e já virado para a frente da Unity
            i.importVisibility = i.importCameras = i.importLights = i.importBlendShapes = i.importConstraints = false;
            i.preserveHierarchy = false;
            i.addCollider = false;
            i.generateSecondaryUV = false;
            i.generateMeshLods = false;
            i.isReadable = false;                                      // legível, a malha ocuparia o dobro da memória
            i.weldVertices = true;
            i.indexFormat = ModelImporterIndexFormat.Auto;
            i.meshCompression = ModelImporterMeshCompression.Off;      // comprimida, a emenda entre células abre
            i.importNormals = ModelImporterNormals.Import;
            i.importTangents = r.materiais.Values.Any(m => livro.materiais.TryGetValue(m, out var s) && s.texturas.ContainsKey("normal"))
                ? ModelImporterTangents.CalculateMikk : ModelImporterTangents.None;
            i.animationType = esqueleto;
            i.importAnimation = movimento;
            i.materialImportMode = movimento ? ModelImporterMaterialImportMode.None : ModelImporterMaterialImportMode.ImportViaMaterialDescription;
            if (esqueleto == ModelImporterAnimationType.Human)
                i.avatarSetup = movimento ? ModelImporterAvatarSetup.CopyFromOther : ModelImporterAvatarSetup.CreateFromThisModel;
            if (!movimento)
                foreach (var par in r.materiais)
                    if (MaterialDe(par.Value) != null)
                        i.AddRemap(new AssetImporter.SourceAssetIdentifier(typeof(Material), par.Key), MaterialDe(par.Value));
        }

        /// <summary>
        /// A Unity descobre sozinha qual osso é qual. O pacote também sabe: se ela errou um, vale o do pacote, na pose que ela
        /// mesma mediu.
        /// </summary>
        void Ossos(string onde)
        {
            var errados = Trocados(Avatar(onde));
            if (errados.Count > 0)
            {
                var importador = (ModelImporter)AssetImporter.GetAtPath(onde);
                var d = importador.humanDescription;
                d.human = livro.ossos.Select(o => new HumanBone { boneName = o.osso, humanName = o.unity, limit = new HumanLimit { useDefaultValues = true } }).ToArray();
                importador.humanDescription = d;
                importador.SaveAndReimport();
                errados = Trocados(Avatar(onde));
            }
            if (errados.Count > 0)
                throw new Erro("ossos trocados no esqueleto: " + string.Join(", ", errados));
        }

        List<string> Trocados(Avatar avatar)
        {
            if (avatar == null || !avatar.isValid || !avatar.isHuman)
                return new List<string> { "a Unity não montou o Humanoid" };
            var tem = avatar.humanDescription.human.ToDictionary(h => h.humanName, h => h.boneName);
            return livro.ossos.Where(o => !tem.TryGetValue(o.unity, out string osso) || osso != o.osso).Select(o => $"{o.unity} devia ser {o.osso}").ToList();
        }

        static Avatar Avatar(string onde) => AssetDatabase.LoadAllAssetsAtPath(onde).OfType<Avatar>().FirstOrDefault();

        // --- movimentos ---

        /// <summary>Todos usam o avatar do `manequim`: o que serve nele serve em qualquer pessoa, porque o Humanoid passa de um
        /// corpo para o outro. O passo fica no lugar; quem anda é quem controla o personagem, com a `velocidade` do pacote.</summary>
        void Movimentos(List<Recurso> lista)
        {
            if (lista.Count == 0)
                return;
            var avatar = Avatar(livro.Destino(livro.recursos[MANEQUIM]));
            if (avatar == null)
            {
                fora.Erro("animacoes", $"o `{MANEQUIM}` não entrou, e é dele que sai o esqueleto de todos os movimentos");
                return;
            }
            var novos = Trazer(lista, r => r.Fonte, r => $"{r.segundos}{r.ciclo}", (r, i) =>
            {
                var m = (ModelImporter)i;
                Ajustar(m, r, ModelImporterAnimationType.Human);
                m.sourceAvatar = avatar;
                m.animationCompression = ModelImporterAnimationCompression.Optimal;
                var trechos = m.defaultClipAnimations;
                foreach (var t in trechos)
                {
                    t.name = r.id;
                    t.loopTime = r.ciclo;
                    t.lockRootRotation = t.lockRootHeightY = t.lockRootPositionXZ = true;
                    t.keepOriginalOrientation = t.keepOriginalPositionY = t.keepOriginalPositionXZ = true;
                }
                m.clipAnimations = trechos;
            });
            Conferir(novos, r => r.id, (r, onde) => Conferencia.Movimento(r, AssetDatabase.LoadAllAssetsAtPath(onde).OfType<AnimationClip>()));
        }

        // --- sons ---

        /// <summary>Curto fica pronto na memória; ambiente e música tocam do disco, aos poucos. Os da interface em ADPCM, que toca na
        /// hora; o resto em Vorbis, com um canal só no que tem lugar no mundo.</summary>
        void Sons(IEnumerable<Som> lista)
        {
            var novos = Trazer(lista, s => s.arquivo, s => $"{s.uso}{s.ciclo}", (s, i) =>
            {
                var a = (AudioImporter)i;
                bool longo = s.uso == "musica" || s.uso == "ambiente";
                var ajuste = a.defaultSampleSettings;
                ajuste.loadType = longo ? AudioClipLoadType.Streaming : AudioClipLoadType.CompressedInMemory;
                ajuste.compressionFormat = longo || s.uso == "mundo" ? AudioCompressionFormat.Vorbis : AudioCompressionFormat.ADPCM;
                ajuste.quality = 0.6f;
                ajuste.preloadAudioData = !longo;
                a.defaultSampleSettings = ajuste;
                a.forceToMono = s.uso == "mundo";
                a.loadInBackground = longo;
            });
            Conferir(novos, s => s.id, (s, onde) =>
            {
                if (AssetDatabase.LoadAssetAtPath<AudioClip>(onde) == null)
                    throw new Erro("não virou som");
            });
        }
    }
}
