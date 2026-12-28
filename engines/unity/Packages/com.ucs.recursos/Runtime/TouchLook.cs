using UnityEngine;
using UnityEngine.EventSystems;

namespace UCS
{
    /// <summary>
    /// A câmera pelo dedo, em tudo o que não é botão nem direcional. Vai por fora das ações porque é distância, como a do mouse,
    /// e não velocidade, como a do controle: quem gira a câmera soma as duas do jeito de cada uma.
    /// </summary>
    public sealed class TouchLook : MonoBehaviour, IPointerDownHandler, IPointerUpHandler, IInitializePotentialDragHandler, IDragHandler
    {
        Vector2 dragged;
        int? finger;                                            // um só: com dois, a câmera correria em dobro
        int read;                                               // o quadro da última leitura

        public void OnPointerDown(PointerEventData touch) => finger ??= touch.pointerId;

        public void OnPointerUp(PointerEventData touch)
        {
            if (touch.pointerId == finger)
                finger = null;
        }

        public void OnInitializePotentialDrag(PointerEventData touch) => touch.useDragThreshold = false;

        public void OnDrag(PointerEventData touch)
        {
            if (touch.pointerId != finger)
                return;
            if (read < Time.frameCount - 1)
                dragged = Vector2.zero;                         // ninguém estava lendo: não guarda um tranco para depois
            dragged += touch.delta / transform.lossyScale.x;
        }

        public Vector2 Take()
        {
            var took = dragged;
            dragged = Vector2.zero;
            read = Time.frameCount;
            return took;
        }

        void OnDisable() => (finger, dragged) = (null, Vector2.zero);
    }
}
