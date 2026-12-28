using UnityEngine;
using UnityEngine.InputSystem;

namespace UCS
{
    /// <summary>
    /// Câmera solta para andar pela cidade enquanto não há jogador: WASD, Q e E, Shift e o botão direito do mouse; os dois
    /// direcionais e os gatilhos do controle; ou a tela de toque.
    /// </summary>
    public sealed class FlyCamera : MonoBehaviour
    {
        public float speed = 8f, sprint = 5f, turn = 130f, mouse = 0.12f;

        float yaw, pitch;

        void OnEnable()
        {
            var angles = transform.eulerAngles;
            yaw = angles.y;
            pitch = angles.x > 180f ? angles.x - 360f : angles.x;
        }

        void Update()
        {
            Vector3 move = Vector3.zero;
            Vector2 look = Vector2.zero;
            bool fast = false;
            var keys = Keyboard.current;
            if (keys != null)
            {
                move += new Vector3(keys.dKey.ReadValue() - keys.aKey.ReadValue(), keys.eKey.ReadValue() - keys.qKey.ReadValue(),
                    keys.wKey.ReadValue() - keys.sKey.ReadValue());
                fast = keys.leftShiftKey.isPressed;
            }
            var hand = Mouse.current;
            if (hand != null && hand.rightButton.isPressed)
                look += hand.delta.ReadValue() * mouse;
            var pad = Gamepad.current;
            if (pad != null)
            {
                Vector2 left = pad.leftStick.ReadValue(), right = pad.rightStick.ReadValue();
                move += new Vector3(left.x, pad.rightTrigger.ReadValue() - pad.leftTrigger.ReadValue(), left.y);
                look += right * (turn * Time.unscaledDeltaTime);
                fast |= pad.leftStickButton.isPressed;
            }
            var touch = TouchControls.Current;
            if (touch != null)
            {
                move += new Vector3(touch.Move.x, 0f, touch.Move.y);
                look += touch.TakeLook() * mouse;
            }
            yaw += look.x;
            pitch = Mathf.Clamp(pitch - look.y, -89f, 89f);
            transform.rotation = Quaternion.Euler(pitch, yaw, 0f);
            transform.position += transform.rotation * Vector3.ClampMagnitude(move, 1f) * (speed * (fast ? sprint : 1f) * Time.unscaledDeltaTime);
        }
    }
}
