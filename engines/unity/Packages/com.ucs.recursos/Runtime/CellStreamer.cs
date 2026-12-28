using System;
using System.Collections.Generic;
using UnityEngine;

namespace UCS
{
    /// <summary>
    /// Carrega e solta as cenas de detalhe em volta de quem joga: o mesmo quadrado de 128 m e as mesmas distâncias da base
    /// (`src/world/streaming/cell_streamer.gd`), por nível de qualidade. A rua, o morro e os prédios ficam na cena principal.
    /// </summary>
    public sealed class CellStreamer : MonoBehaviour
    {
        [Serializable] public struct Cell { public string scene; public int x, z; }
        [Serializable] public struct Reach { public float load, unload; }

        enum State { Out, Loading, In, Leaving }

        const float Interval = 0.25f;                       // s entre uma conferida e outra: a pé, menos de 2 m
        const float Tightest = 0.5f;                        // aperto máximo quando o aparelho avisa que a memória acabou
        const float RetryAfter = 10f;                       // s até pedir de novo um quadrado que não veio: sem internet, por exemplo

        [Tooltip("Quem é seguido. Vazio: a câmera principal.")] public Transform target;
        public float cellSize = 128f;
        public Cell[] cells = Array.Empty<Cell>();
        [Tooltip("Um por nível de qualidade, na ordem de Project Settings > Quality.")] public Reach[] reaches = Array.Empty<Reach>();
        [Tooltip("Cenas carregando ao mesmo tempo. Mais que isso trava o celular.")] public int atOnce = 2;

        /// <summary>De onde vêm as cenas (ver CellSources.cs).</summary>
        public ICellSource source;

        State[] states = Array.Empty<State>();
        float[] again = Array.Empty<float>();               // a partir de quando cada quadrado pode ser pedido
        readonly List<int> waiting = new List<int>();
        float next, squeeze = 1f;
        int busy;

        public int LoadedCount { get; private set; }
        /// <summary>Quantos quadrados que deviam estar aqui ainda não chegaram. Zero: pode tirar a tela de carregamento.</summary>
        public int PendingCount { get; private set; } = 1;

        /// <summary>Quantos metros faltam até a beira do quadrado; zero, dentro dele. O `z` das células cresce para o sul.</summary>
        public static float Distance(int cellX, int cellZ, float size, float x, float z)
        {
            float dx = Mathf.Max(0f, Mathf.Max(cellX * size - x, x - (cellX + 1) * size)), dz = Mathf.Max(0f, Mathf.Max(cellZ * size + z, -z - (cellZ + 1) * size));
            return Mathf.Sqrt(dx * dx + dz * dz);
        }

        void OnEnable()
        {
            source ??= CellSources.Standard();
            if (states.Length != cells.Length)
                (states, again) = (new State[cells.Length], new float[cells.Length]);
            Application.lowMemory += Tighten;
        }

        void OnDisable() => Application.lowMemory -= Tighten;

        void Update()
        {
            if (Time.unscaledTime < next)
                return;
            next = Time.unscaledTime + Interval;
            Refresh();
        }

        /// <summary>Confere agora o que entra e o que sai.</summary>
        public void Refresh()
        {
            var eye = target != null ? target : Camera.main != null ? Camera.main.transform : null;
            if (eye == null || reaches.Length == 0)
                return;
            var reach = reaches[Mathf.Clamp(QualitySettings.GetQualityLevel(), 0, reaches.Length - 1)];
            Vector3 at = eye.position;
            waiting.Clear();
            for (int i = 0; i < cells.Length; i++)
            {
                float away = Distance(cells[i].x, cells[i].z, cellSize, at.x, at.z);
                if (states[i] == State.Out && away <= reach.load * squeeze && Time.unscaledTime >= again[i])
                    waiting.Add(i);
                else if (states[i] == State.In && away > reach.unload * squeeze)
                    Leave(i);
            }
            PendingCount = waiting.Count + busy;
            while (busy < atOnce && waiting.Count > 0)
                Enter(TakeNearest(at));
        }

        int TakeNearest(Vector3 at)
        {
            int best = 0;
            float least = float.MaxValue;
            for (int i = 0; i < waiting.Count; i++)
            {
                var cell = cells[waiting[i]];
                float away = Distance(cell.x, cell.z, cellSize, at.x, at.z);
                if (away < least)
                    (least, best) = (away, i);
            }
            int found = waiting[best];
            waiting.RemoveAt(best);
            return found;
        }

        void Enter(int i)
        {
            states[i] = State.Loading;
            busy++;
            source.Load(cells[i].scene, ok =>
            {
                busy--;
                (states[i], again[i]) = ok ? (State.In, 0f) : (State.Out, Time.unscaledTime + RetryAfter);
                LoadedCount += ok ? 1 : 0;
                next = 0f;
            });
        }

        void Leave(int i)
        {
            states[i] = State.Leaving;
            LoadedCount--;
            source.Unload(cells[i].scene, () => states[i] = State.Out);
        }

        /// <summary>
        /// O Android avisou que a memória acabou: encolhe o alcance e devolve o que não está em uso, antes que ele feche o jogo.
        /// </summary>
        void Tighten()
        {
            squeeze = Mathf.Max(Tightest, squeeze * 0.8f);
            Debug.LogWarning($"[ucs] pouca memória: o detalhe agora carrega a {squeeze:P0} do alcance");
            Refresh();
            Resources.UnloadUnusedAssets();
        }
    }
}
