// Imitação da Unity para o ensaio (ver Matematica.cs): o que vem em pacotes, e não com o editor. URP, TextMeshPro, Input
// System e Addressables. A interface e a tela de toque estão em Interface.cs.
using System;
using System.Collections.Generic;
using System.Linq;

namespace UnityEngine.Rendering
{
    public enum CullMode { Off, Front, Back }
    public enum BlendMode { Zero, One, DstColor, SrcColor, OneMinusDstColor, SrcAlpha, OneMinusSrcColor, DstAlpha, OneMinusDstAlpha, SrcAlphaSaturate, OneMinusSrcAlpha }
    public enum RenderQueue { Background = 1000, Geometry = 2000, AlphaTest = 2450, GeometryLast = 2500, Transparent = 3000, Overlay = 4000 }
    public enum ShadowCastingMode { Off, On, TwoSided, ShadowsOnly }
    public enum GraphicsDeviceType { Direct3D11 = 2, Null = 4, OpenGLES3 = 11, Vulkan = 21, Direct3D12 = 18 }

    public abstract class RenderPipelineAsset : ScriptableObject { public virtual Material defaultTerrainMaterial => null; }

    public static class GraphicsSettings
    {
        public static RenderPipelineAsset defaultRenderPipeline { get; set; }
        public static RenderPipelineAsset currentRenderPipeline => defaultRenderPipeline;
    }

    public static class ResourceReloader
    {
        internal static int chamadas;
        public static bool ReloadAllNullIn(object onde, string pasta) { chamadas++; return true; }
    }
}

namespace UnityEngine.Rendering.Universal
{
    public enum RenderingMode { Forward = 0, Deferred = 1, ForwardPlus = 2, DeferredPlus = 3 }

    public class PostProcessData : ScriptableObject { }
    public abstract class ScriptableRendererData : ScriptableObject { }
    public class UniversalRendererData : ScriptableRendererData { public PostProcessData postProcessData; public RenderingMode renderingMode { get; set; } }

    public class UniversalRenderPipelineAsset : RenderPipelineAsset
    {
        static readonly Material chao = new Material(new Shader { name = "Universal Render Pipeline/Terrain/Lit" }) { name = "TerrainLit" };
        internal ScriptableRendererData desenho;
        internal bool m_SoftShadowsSupported, m_AdditionalLightShadowsSupported;
        int amostras = 1, sombra = 2048, cascatas = 1;

        public static string packagePath => "Packages/com.unity.render-pipelines.universal";

        public static UniversalRenderPipelineAsset Create(ScriptableRendererData desenho = null)
        {
            if (desenho == null || !desenho.arquivado)
                throw new UnityException("o Renderer tem de estar gravado antes de entrar no ajuste da URP");
            var a = CreateInstance<UniversalRenderPipelineAsset>();
            a.desenho = desenho;
            return a;
        }

        public override Material defaultTerrainMaterial => chao;
        public float renderScale { get; set; } = 1f;
        public int msaaSampleCount { get => amostras; set => amostras = Um("MSAA", value, 1, 2, 4, 8); }
        public int mainLightShadowmapResolution { get => sombra; set => sombra = Um("sombra", value, 256, 512, 1024, 2048, 4096, 8192); }
        public int shadowCascadeCount { get => cascatas; set => cascatas = Um("cascatas", value, 1, 2, 3, 4); }
        public float shadowDistance { get; set; } = 50f;
        public int maxAdditionalLightsCount { get; set; } = 4;
        public bool supportsHDR { get; set; } = true;
        public bool supportsCameraDepthTexture { get; set; }
        public bool supportsCameraOpaqueTexture { get; set; }
        public bool useSRPBatcher { get; set; } = true;

        static int Um(string oque, int valor, params int[] certos) => certos.Contains(valor) ? valor : throw new UnityException($"{oque} = {valor}: só vale {string.Join(", ", certos)}");
    }
}

namespace TMPro
{
    using UnityEngine;

    public enum TextAlignmentOptions { Center = 514 }
    public enum TextWrappingModes { NoWrap = 0, Normal = 1 }

    public abstract class TMP_Text : UnityEngine.UI.Graphic
    {
        public string text { get; set; } = "";
        public TextAlignmentOptions alignment { get; set; }
        public TextWrappingModes textWrappingMode { get; set; } = TextWrappingModes.Normal;
        public float fontSize { get; set; } = 36f;
        public float fontSizeMin { get; set; }
        public float fontSizeMax { get; set; }
        public bool enableAutoSizing { get; set; }
    }

    public sealed class TextMeshProUGUI : TMP_Text { }

    [RequireComponent(typeof(RectTransform))]
    [RequireComponent(typeof(MeshRenderer))]
    public sealed class TextMeshPro : TMP_Text
    {
        /// <summary>A letra tem um décimo de metro por ponto, e uns seis décimos da altura de largura.</summary>
        public void ForceMeshUpdate(bool ignoreActiveState = false, bool forceTextReparsing = false)
        {
            if (enableAutoSizing)
                fontSize = Mathf.Clamp(Mathf.Min(rectTransform.sizeDelta.y * 8f, rectTransform.sizeDelta.x * 10f / (0.6f * Mathf.Max(1, text.Length))), fontSizeMin, fontSizeMax);
        }
    }
}

namespace UnityEngine.InputSystem
{
    using Controls;

    public abstract class InputDevice { }

    public sealed class Keyboard : InputDevice
    {
        public static Keyboard current { get; internal set; }
        public KeyControl wKey { get; } = new KeyControl();
        public KeyControl aKey { get; } = new KeyControl();
        public KeyControl sKey { get; } = new KeyControl();
        public KeyControl dKey { get; } = new KeyControl();
        public KeyControl qKey { get; } = new KeyControl();
        public KeyControl eKey { get; } = new KeyControl();
        public KeyControl leftShiftKey { get; } = new KeyControl();
    }

    public sealed class Mouse : InputDevice
    {
        public static Mouse current { get; internal set; }
        public ButtonControl rightButton { get; } = new ButtonControl();
        public DeltaControl delta { get; } = new DeltaControl();
    }

    public sealed class Gamepad : InputDevice
    {
        public static Gamepad current { get; internal set; }
        public StickControl leftStick { get; } = new StickControl();
        public StickControl rightStick { get; } = new StickControl();
        public ButtonControl leftTrigger { get; } = new ButtonControl();
        public ButtonControl rightTrigger { get; } = new ButtonControl();
        public ButtonControl leftStickButton { get; } = new ButtonControl();
    }
}

namespace UnityEngine.InputSystem.Controls
{
    public class ButtonControl { internal float valor; public float ReadValue() => valor; public bool isPressed => valor >= 0.5f; }
    public sealed class KeyControl : ButtonControl { }
    public class Vector2Control { internal Vector2 valor; public Vector2 ReadValue() => valor; }
    public sealed class DeltaControl : Vector2Control { }
    public sealed class StickControl : Vector2Control { }
}

namespace UnityEngine.ResourceManagement.AsyncOperations
{
    public enum AsyncOperationStatus { None, Succeeded, Failed }

    public struct AsyncOperationHandle<T>
    {
        internal Trabalho trabalho;
        internal sealed class Trabalho { public T Result; public AsyncOperationStatus Status; public Action<AsyncOperationHandle<T>> avisar; }
        public AsyncOperationStatus Status => trabalho.Status;
        public T Result => trabalho.Result;
        public event Action<AsyncOperationHandle<T>> Completed { add => trabalho.avisar += value; remove => trabalho.avisar -= value; }
        internal void Terminar(bool certo) { trabalho.Status = certo ? AsyncOperationStatus.Succeeded : AsyncOperationStatus.Failed; trabalho.avisar?.Invoke(this); }
    }
}

namespace UnityEngine.ResourceManagement.ResourceProviders
{
    public struct SceneInstance { public SceneManagement.Scene Scene { get; internal set; } }
}

namespace UnityEngine.AddressableAssets
{
    using ResourceManagement.AsyncOperations;
    using ResourceManagement.ResourceProviders;
    using SceneManagement;

    public static class Addressables
    {
        internal static readonly HashSet<string> enderecos = new HashSet<string>();            // o que está nos grupos
        internal static int abertos;                                                            // pedidos que ninguém devolveu
        static readonly Dictionary<object, string> endereco = new Dictionary<object, string>();

        public static AsyncOperationHandle<SceneInstance> LoadSceneAsync(object chave, LoadSceneMode modo = LoadSceneMode.Single)
        {
            var fora = new AsyncOperationHandle<SceneInstance> { trabalho = new AsyncOperationHandle<SceneInstance>.Trabalho() };
            if (enderecos.Contains((string)chave) && modo == LoadSceneMode.Additive)
                SceneManager.Trazer((string)chave).completed += _ => fora.Terminar(true);
            else
                Relogio.Depois(() => fora.Terminar(false));
            endereco[fora.trabalho] = System.IO.Path.GetFileNameWithoutExtension((string)chave);
            abertos++;
            return fora;
        }

        public static void Release(AsyncOperationHandle<SceneInstance> qual)
        {
            if (!endereco.Remove(qual.trabalho))
                throw new Exception("Attempting to use an invalid operation handle");
            abertos--;
        }

        public static AsyncOperationHandle<SceneInstance> UnloadSceneAsync(AsyncOperationHandle<SceneInstance> qual)
        {
            var fora = new AsyncOperationHandle<SceneInstance> { trabalho = new AsyncOperationHandle<SceneInstance>.Trabalho() };
            SceneManager.UnloadSceneAsync(endereco[qual.trabalho]).completed += _ => fora.Terminar(true);
            Release(qual);
            return fora;
        }
    }
}
