using UnityEngine;
using UnityEngine.EventSystems;
using UnityEngine.InputSystem.OnScreen;
using UnityEngine.UI;

namespace UCS
{
    /// <summary>O direcional: nasce embaixo do dedo, em qualquer ponto do lado esquerdo, e volta para o canto depois.</summary>
    public sealed class TouchStick : OnScreenControl, IPointerDownHandler, IPointerUpHandler, IInitializePotentialDragHandler, IDragHandler
    {
        const float DEAD = 0.05f;                               // tremor do dedo parado não faz ninguém andar
        static readonly Color RESTING = new Color(1f, 1f, 1f, 0.65f);

        [Tooltip("Quanto o dedo anda até o máximo, em pontos de uma tela de 1920 por 1080.")]
        public float radius = 110f;
        public Image disc, knob;
        [Tooltip("Onde ele nasce. Com um dedo nele, os outros dedos daqui passam para a câmera, que está embaixo.")]
        public Graphic zone;

        Vector2 home, origin;
        int? finger;

        public Vector2 Value { get; private set; }

        protected override string controlPathInternal { get => $"<{TouchControls.DEVICE}>/{TouchControls.STICK}"; set { } }

        protected override void OnEnable()
        {
            base.OnEnable();
            home = disc.rectTransform.anchoredPosition;
            Rest();
        }

        protected override void OnDisable()
        {
            base.OnDisable();
            Rest();
        }

        public void OnPointerDown(PointerEventData touch)
        {
            if (finger != null)
                return;
            finger = touch.pointerId;
            zone.raycastTarget = false;
            origin = Local(touch);
            disc.rectTransform.localPosition = origin;
            disc.color = Color.white;
            knob.enabled = true;
            Move(Vector2.zero);
        }

        public void OnInitializePotentialDrag(PointerEventData touch) => touch.useDragThreshold = false;

        public void OnDrag(PointerEventData touch)
        {
            if (touch.pointerId == finger)
                Move(Vector2.ClampMagnitude((Local(touch) - origin) / radius, 1f));
        }

        public void OnPointerUp(PointerEventData touch)
        {
            if (touch.pointerId == finger)
                Release();
        }

        public void Release()
        {
            if (finger == null)
                return;
            Move(Vector2.zero);
            Rest();
        }

        void Move(Vector2 to)
        {
            knob.rectTransform.anchoredPosition = to * radius;
            Value = to.magnitude < DEAD ? Vector2.zero : to;
            SendValueToControl(Value);
        }

        void Rest()
        {
            finger = null;
            zone.raycastTarget = true;
            Value = Vector2.zero;
            disc.rectTransform.anchoredPosition = home;
            disc.color = RESTING;
            knob.enabled = false;
        }

        Vector2 Local(PointerEventData touch)
        {
            var area = (RectTransform)disc.transform.parent;
            RectTransformUtility.ScreenPointToLocalPointInRectangle(area, touch.position, touch.pressEventCamera, out var at);
            return at;
        }
    }
}
