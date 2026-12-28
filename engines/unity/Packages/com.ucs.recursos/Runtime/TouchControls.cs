using System.Linq;
using UnityEngine;
using UnityEngine.InputSystem;

namespace UCS
{
    /// <summary>
    /// A tela de toque da base: direcional do lado esquerdo, câmera no resto e os botões de cada modo. Para o Input System ela é
    /// um aparelho como os outros, o `UcsTouch`, com um controle por ação: cada botão manda a própria ação, e o jogo só lê
    /// UCS.inputactions, sem saber se veio de tecla, de controle ou de dedo.
    /// </summary>
    [DefaultExecutionOrder(-1000)]                              // o aparelho tem de existir antes de os botões se ligarem a ele
    public sealed class TouchControls : MonoBehaviour
    {
        public const string DEVICE = "UcsTouch", STICK = "move";

        /// <summary>A que está na cena, mesmo quando não aparece.</summary>
        public static TouchControls Current { get; private set; }

        [Tooltip("Mostra também no computador, para experimentar com o mouse. Desligado, só aparece em tela de toque.")]
        public bool always;
        public GameObject area;
        public CanvasGroup group;
        public TouchStick stick;
        public TouchLook look;
        public TouchButton[] buttons;

        static string registered;
        string mode = "a_pe";

        /// <summary>O direcional: x para a direita, y para a frente, de 0 a 1.</summary>
        public Vector2 Move => stick.Value;

        /// <summary>Quanto o dedo da câmera andou desde a última leitura, em pontos de uma tela de 1920 por 1080.</summary>
        public Vector2 TakeLook() => look.Take();

        void OnEnable()
        {
            Current = this;
            string layout = Layout();
            if (layout != registered || InputSystem.LoadLayout(DEVICE) == null)      // registrar de novo troca o aparelho em uso
                InputSystem.RegisterLayout(registered = layout);
            Refresh();
            Update();
        }

        void OnDisable()
        {
            if (Current == this)
                Current = null;
        }

        void Update()
        {
            bool on = always || Application.isMobilePlatform || Touchscreen.current != null;
            if (area.activeSelf != on)
                area.SetActive(on);
        }

        /// <summary>"a_pe" ou "volante": qual conjunto de botões está na tela.</summary>
        public void SetMode(string to)
        {
            mode = to;
            Refresh();
        }

        /// <summary>Mostra ou esconde um botão: os da arma só servem com ela na mão.</summary>
        public void SetShown(string action, bool on)
        {
            Find(action).shown = on;
            Refresh();
        }

        /// <summary>Troca o que está escrito num botão: munição, ordem do momento.</summary>
        public void SetLabel(string action, string text) => Find(action).label.text = text;

        /// <summary>Em conversa e cinemática os botões somem e soltam o que seguravam; o aparelho continua ligado.</summary>
        public void SetHidden(bool on)
        {
            group.alpha = on ? 0f : 1f;
            group.blocksRaycasts = !on;
            if (!on)
                return;
            stick.Release();
            foreach (var b in buttons)
                b.Release();
        }

        TouchButton Find(string action) => buttons.First(b => b.action == action);

        void Refresh()
        {
            foreach (var b in buttons)
                b.gameObject.SetActive(b.shown && (b.mode == "" || b.mode == mode));
        }

        string Layout() =>
            $"{{\"name\":\"{DEVICE}\",\"displayName\":\"Toque\",\"controls\":[{{\"name\":\"{STICK}\",\"layout\":\"Stick\"}}"
            + string.Concat(buttons.Select(b => $",{{\"name\":\"{b.action}\",\"layout\":\"Button\"}}")) + "]}";
    }
}
