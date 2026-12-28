using UnityEditor;
using UnityEngine;
using UnityEngine.Rendering;

namespace UCS.Ferramentas
{
    /// <summary>
    /// Liga as chaves do sombreador UCS/Surface conforme o que o material tem. O importador chama isto, e o Inspector também: pôr
    /// ou tirar uma textura à mão funciona na hora, e o material só paga pelo que usa.
    /// </summary>
    public sealed class Superficie : ShaderGUI
    {
        public const string Sombreador = "UCS/Surface";

        /// <summary>Tipo de textura no pacote, propriedade do sombreador e a chave que ela liga.</summary>
        public static readonly (string tipo, string campo, string chave)[] Texturas =
        {
            ("cor", "_BaseMap", "_BASEMAP"), ("acabamento", "_MetallicGlossMap", "_METALLICSPECGLOSSMAP"), ("mascara", "_TintMask", "_TINT_MASK"),
            ("luz", "_NightMap", "_NIGHT_MAP"), ("normal", "_BumpMap", "_NORMALMAP"),
        };

        public override void ValidateMaterial(Material material) => Ajustar(material);

        public static void Ajustar(Material m)
        {
            foreach (var (_, campo, chave) in Texturas)
                Chave(m, chave, m.GetTexture(campo) != null);
            Chave(m, "_VERTEX_COLOR", m.GetFloat("_VertexColor") > 0.5f);
            bool vidro = m.GetFloat("_Surface") > 0.5f;
            Chave(m, "_SURFACE_TYPE_TRANSPARENT", vidro);
            Chave(m, "_ALPHAPREMULTIPLY_ON", vidro);              // o reflexo continua forte no vidro quase invisível
            m.SetFloat("_SrcBlend", (float)BlendMode.One);
            m.SetFloat("_DstBlend", (float)(vidro ? BlendMode.OneMinusSrcAlpha : BlendMode.Zero));
            m.SetFloat("_ZWrite", vidro ? 0f : 1f);
            m.renderQueue = (int)(vidro ? RenderQueue.Transparent : RenderQueue.Geometry);
            m.SetOverrideTag("RenderType", vidro ? "Transparent" : "Opaque");
            foreach (string passe in new[] { "ShadowCaster", "DepthOnly", "DepthNormals" })
                m.SetShaderPassEnabled(passe, !vidro);
        }

        static void Chave(Material m, string nome, bool ligada)
        {
            if (ligada)
                m.EnableKeyword(nome);
            else
                m.DisableKeyword(nome);
        }
    }
}
