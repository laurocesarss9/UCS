using TMPro;
using UnityEngine;
using UnityEngine.EventSystems;
using UnityEngine.InputSystem.OnScreen;
using UnityEngine.UI;

namespace UCS
{
    /// <summary>Um botão redondo da tela de toque. Os de `toggle` (correr, mirar) ligam num toque e desligam no outro.</summary>
    [RequireComponent(typeof(Image))]
    public sealed class TouchButton : OnScreenControl, IPointerDownHandler, IPointerUpHandler, ICanvasRaycastFilter
    {
        public string action = "", mode = "";
        public bool toggle, shown = true;
        public Sprite idle, pressed;
        public Image face;
        public TextMeshProUGUI label;

        bool down, on;
        int finger;                                             // o último que o apertou: só ele solta

        protected override string controlPathInternal { get => $"<{TouchControls.DEVICE}>/{action}"; set { } }

        /// <summary>O dedo acerta o círculo, e não o quadrado em volta: nos cantos, vale o que estiver embaixo.</summary>
        public bool IsRaycastLocationValid(Vector2 point, Camera camera)
        {
            var box = (RectTransform)transform;
            return RectTransformUtility.ScreenPointToLocalPointInRectangle(box, point, camera, out var at) && at.magnitude <= box.rect.width * 0.5f;
        }

        public void OnPointerDown(PointerEventData touch)
        {
            finger = touch.pointerId;
            if (toggle)
                on = !on;
            else
                down = true;
            Send();
        }

        public void OnPointerUp(PointerEventData touch)
        {
            if (touch.pointerId != finger)
                return;
            down = false;
            Send();
        }

        public void Release()
        {
            down = on = false;
            Send();
        }

        void Send()
        {
            SendValueToControl(down || on ? 1f : 0f);
            face.sprite = down || on ? pressed : idle;
        }

        protected override void OnDisable()
        {
            base.OnDisable();                                   // já solta o controle, se estava apertado
            down = on = false;
            face.sprite = idle;
        }
    }
}
