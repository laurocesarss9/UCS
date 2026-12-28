using UnityEngine;

namespace UCS
{
    /// <summary>
    /// Acende as janelas da cidade quando o sol baixa. Vale também no editor: gire o sol e veja. O ciclo do dia do jogo só
    /// precisa girar a mesma luz.
    /// </summary>
    [ExecuteAlways]
    [RequireComponent(typeof(Light))]
    public sealed class NightWindows : MonoBehaviour
    {
        const float Dusk = 0.12f, Dark = -0.04f;            // altura do sol (seno do ângulo) em que a primeira acende, e a última

        static readonly int Night = Shader.PropertyToID("_UcsNight");

        [Range(0f, 4f)] public float strength = 1.5f;

        void Update() => Shader.SetGlobalFloat(Night, strength * Amount(-transform.forward.y));

        void OnDisable() => Shader.SetGlobalFloat(Night, 0f);

        public static float Amount(float height) => Mathf.InverseLerp(Dusk, Dark, height);
    }
}
