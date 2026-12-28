using System;
using UnityEngine;

namespace UCS
{
    /// <summary>
    /// O que cada nível de qualidade pede e a Unity não guarda junto dele: o limite de quadros, sem o qual o celular esquenta e
    /// perde velocidade em poucos minutos, e a luz simples no aparelho fraco.
    /// </summary>
    public sealed class QualityExtras : MonoBehaviour
    {
        [Serializable]
        public struct Level
        {
            [Tooltip("Quadros por segundo; 0 é sem limite.")] public int frames;
            [Tooltip("Sem reflexo nem brilho: a metade barata do sombreador.")] public bool simple;
        }

        const int Phone = 60, Simple = 200, Full = 600;     // os limites de LOD ficam entre os SubShaders de Surface.shader (150 e 300)

        public Shader surface;
        public Level[] levels = Array.Empty<Level>();

        void OnEnable()
        {
            QualitySettings.activeQualityLevelChanged += Apply;
            Apply(0, QualitySettings.GetQualityLevel());
        }

        void OnDisable() => QualitySettings.activeQualityLevelChanged -= Apply;

        void Apply(int before, int now)
        {
            var level = now >= 0 && now < levels.Length ? levels[now] : default;
            Application.targetFrameRate = Limit(level.frames, Application.isMobilePlatform);
            if (surface != null)
                surface.maximumLOD = level.simple ? Simple : Full;
        }

        /// <summary>No PC, sem limite quem manda é o monitor (−1); no celular, a bateria.</summary>
        public static int Limit(int frames, bool phone) => frames > 0 ? frames : phone ? Phone : -1;
    }
}
