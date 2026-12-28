using System.Collections.Generic;
using System.IO;
using System.Linq;
using UnityEditor;
using UnityEditor.Build;
using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.Rendering.Universal;

namespace UCS.Ferramentas
{
    /// <summary>
    /// Os quatro níveis de qualidade da base, cada um com o seu ajuste da URP, e o que o Android pede. Cada ajuste nasce uma vez
    /// e passa a ser seu: rodar de novo só cria o que falta.
    /// </summary>
    public static class Projeto
    {
        public const string Qualidade = Pacote.Raiz + "/Qualidade";
        const string NO_CELULAR = "baixo", NO_PC = "alto";
        const string LETRAS = "Packages/com.unity.ugui/Package Resources/TMP Essential Resources.unitypackage";

        public static Relatorio Preparar(Pacote livro, Relatorio relatorio = null)
        {
            var fora = relatorio ?? new Relatorio();
            var perfis = livro.Mapa.perfis;
            Directory.CreateDirectory(Qualidade);
            AssetDatabase.Refresh();
            var ajustes = perfis.Select((p, i) => Ajuste(p, i, fora)).ToArray();
            Niveis(perfis, ajustes, fora);
            GraphicsSettings.defaultRenderPipeline = ajustes[System.Array.FindIndex(perfis, p => p.id == NO_PC)];
            Jogo();
            Celular();
            Entrada(fora);
            Comandos.Gravar(livro, fora);
            Letras(fora);
            AssetDatabase.SaveAssets();
            return fora;
        }

        // --- URP ---

        static UniversalRenderPipelineAsset Ajuste(Perfil p, int nivel, Relatorio fora)
        {
            string onde = $"{Qualidade}/URP_{p.id}.asset";
            var a = AssetDatabase.LoadAssetAtPath<UniversalRenderPipelineAsset>(onde);
            if (a != null)
            {
                fora.iguais++;
                return a;
            }
            var r = ScriptableObject.CreateInstance<UniversalRendererData>();
            r.name = "Desenho_" + p.id;
            r.postProcessData = AssetDatabase.LoadAssetAtPath<PostProcessData>(UniversalRenderPipelineAsset.packagePath + "/Runtime/Data/PostProcessData.asset");
            // Forward+ aguenta muitas luzes de poste sem limite por objeto; no aparelho fraco, preparar a lista custa mais que usá-la
            r.renderingMode = nivel == 0 ? RenderingMode.Forward : RenderingMode.ForwardPlus;
            AssetDatabase.CreateAsset(r, $"{Qualidade}/{r.name}.asset");
            ResourceReloader.ReloadAllNullIn(r, UniversalRenderPipelineAsset.packagePath);

            a = UniversalRenderPipelineAsset.Create(r);
            a.renderScale = p.escala;
            a.msaaSampleCount = 1 << p.msaa;
            a.shadowDistance = p.sombra_m;
            a.shadowCascadeCount = p.cascatas;
            a.mainLightShadowmapResolution = p.sombra_px;
            a.supportsHDR = nivel > 0;
            a.maxAdditionalLightsCount = nivel == 0 ? 2 : nivel == 1 ? 4 : 8;
            a.supportsCameraDepthTexture = false;                // cada uma copia a tela inteira: liga quem precisar
            a.supportsCameraOpaqueTexture = false;
            a.useSRPBatcher = true;
            AssetDatabase.CreateAsset(a, onde);
            var campos = new SerializedObject(a);                 // estes a URP só deixa mudar pelo Inspector
            Por(campos, "m_SoftShadowsSupported", nivel > 0);
            Por(campos, "m_AdditionalLightShadowsSupported", nivel > 1);
            campos.ApplyModifiedPropertiesWithoutUndo();
            EditorUtility.SetDirty(a);
            fora.certos++;
            return a;
        }

        static void Por(SerializedObject de, string nome, bool valor)
        {
            var p = de.FindProperty(nome);
            if (p != null)
                p.boolValue = valor;
        }

        // --- Project Settings > Quality ---

        static void Niveis(Perfil[] perfis, UniversalRenderPipelineAsset[] ajustes, Relatorio fora)
        {
            var nomes = perfis.Select(p => p.nome).ToArray();
            if (QualitySettings.names.SequenceEqual(nomes))
            {
                fora.iguais++;
                return;
            }
            var folha = new SerializedObject(AssetDatabase.LoadAllAssetsAtPath("ProjectSettings/QualitySettings.asset")[0]);
            var niveis = folha.FindProperty("m_QualitySettings");
            niveis.arraySize = perfis.Length;
            for (int i = 0; i < perfis.Length; i++)
            {
                var n = niveis.GetArrayElementAtIndex(i);
                n.FindPropertyRelative("name").stringValue = nomes[i];
                n.FindPropertyRelative("customRenderPipeline").objectReferenceValue = ajustes[i];
                n.FindPropertyRelative("lodBias").floatValue = perfis[i].detalhe;
                n.FindPropertyRelative("maximumLODLevel").intValue = 0;
                n.FindPropertyRelative("vSyncCount").intValue = i > 1 ? 1 : 0;
                n.FindPropertyRelative("anisotropicTextures").intValue = i == 0 ? 0 : 1;
                n.FindPropertyRelative("skinWeights").intValue = i == 0 ? 2 : 4;            // ossos por ponto do corpo
                n.FindPropertyRelative("globalTextureMipmapLimit").intValue = 0;
                n.FindPropertyRelative("streamingMipmapsActive").boolValue = true;
                n.FindPropertyRelative("streamingMipmapsMemoryBudget").floatValue = 192f * (1 << i);      // MB de textura na placa
                n.FindPropertyRelative("excludedTargetPlatforms").ClearArray();
            }
            var fabrica = folha.FindProperty("m_PerPlatformDefaultQuality");
            var pares = new Dictionary<string, string> { ["Android"] = NO_CELULAR, ["iPhone"] = NO_CELULAR, ["Standalone"] = NO_PC };
            fabrica.arraySize = pares.Count;
            int quantos = 0;
            foreach (var par in pares)
            {
                var linha = fabrica.GetArrayElementAtIndex(quantos++);
                linha.FindPropertyRelative("first").stringValue = par.Key;
                linha.FindPropertyRelative("second").intValue = System.Array.FindIndex(perfis, p => p.id == par.Value);
            }
            folha.FindProperty("m_CurrentQuality").intValue = System.Array.FindIndex(perfis, p => p.id == NO_PC);
            folha.ApplyModifiedPropertiesWithoutUndo();
            fora.certos++;
        }

        // --- Project Settings > Player ---

        static void Jogo()
        {
            PlayerSettings.productName = "UCS Rio Underworld";   // sem dois-pontos: no Windows, eles deixam o jogo sem pasta para gravar
            PlayerSettings.colorSpace = ColorSpace.Linear;
            PlayerSettings.enableFrameTimingStats = true;        // sem isto o teste não sabe o tempo da placa
            PlayerSettings.bakeCollisionMeshes = true;           // a colisão fica pronta na versão final, e a célula entra sem engasgo
            PlayerSettings.gcIncremental = true;
        }

        static void Celular()
        {
            var android = NamedBuildTarget.Android;
            PlayerSettings.SetScriptingBackend(android, ScriptingImplementation.IL2CPP);
            PlayerSettings.Android.targetArchitectures = AndroidArchitecture.ARM64;
            PlayerSettings.Android.minSdkVersion = AndroidSdkVersions.AndroidApiLevel26;
            PlayerSettings.Android.targetSdkVersion = AndroidSdkVersions.AndroidApiLevel36;      // o que a Google Play exige desde 31/08/2026
            PlayerSettings.SetUseDefaultGraphicsAPIs(BuildTarget.Android, false);
            PlayerSettings.SetGraphicsAPIs(BuildTarget.Android, new[] { GraphicsDeviceType.Vulkan, GraphicsDeviceType.OpenGLES3 });
            PlayerSettings.SetMobileMTRendering(android, true);
            PlayerSettings.Android.optimizedFramePacing = true;
            PlayerSettings.SetStaticBatchingForPlatform(BuildTarget.Android, false);             // junta as malhas repetidas: gasta memória
            PlayerSettings.defaultInterfaceOrientation = UIOrientation.AutoRotation;
            PlayerSettings.allowedAutorotateToLandscapeLeft = PlayerSettings.allowedAutorotateToLandscapeRight = true;
            PlayerSettings.allowedAutorotateToPortrait = PlayerSettings.allowedAutorotateToPortraitUpsideDown = false;
            EditorUserBuildSettings.androidBuildSubtarget = MobileTextureSubtarget.ASTC;
        }

        /// <summary>Teclado, controle e toque pelo Input System. A Unity só troca de sistema ao reabrir.</summary>
        static void Entrada(Relatorio fora)
        {
            var folha = new SerializedObject(AssetDatabase.LoadAllAssetsAtPath("ProjectSettings/ProjectSettings.asset")[0]);
            var modo = folha.FindProperty("activeInputHandler");
            if (modo == null || modo.intValue == 1)
                return;
            modo.intValue = 1;
            folha.ApplyModifiedPropertiesWithoutUndo();
            fora.Aviso("entrada", "Input System ligado: feche e abra a Unity para ele valer");
        }

        static void Letras(Relatorio fora)
        {
            if (Resources.Load<Object>("TMP Settings") != null)
                return;
            string pacote = Path.GetFullPath(LETRAS);
            if (File.Exists(pacote))
                UnityEditor.AssetPackage.Package.Import(pacote, false);
            else
                fora.Aviso("letreiros", "importe à mão os recursos do TextMeshPro: Window > TextMeshPro > Import TMP Essential Resources");
        }
    }
}
