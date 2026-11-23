import QtQuick
import Quickshell
import Quickshell.Wayland

// Flying pigs: every summon spawns a winged pig at the given global
// (logical) cursor position, which flaps up and away and then vanishes.
//
//   omarchy-shell shell summon critters.flying-pigs '{"x":800,"y":500}'
//
// The overlay is visual-only (empty input mask), so clicks always reach the
// app underneath. Hyprland's non-consuming mouse:272 bind in
// ~/.config/hypr/bindings.lua does the summoning while pig mode is on.
Item {
  id: root

  // Hard cap so frantic clicking can't pile up surfaces; the oldest pig makes
  // way for the newest.
  readonly property int maxPigs: 8
  readonly property int flightMs: 2000
  readonly property bool opened: pigs.count > 0
  property int nextUid: 0

  ListModel { id: pigs }

  function open(payloadJson) {
    var p
    try { p = JSON.parse(payloadJson || "{}") } catch (e) { return "bad payload" }
    var x = Number(p.x), y = Number(p.y)
    if (!isFinite(x) || !isFinite(y)) return "bad payload"

    while (pigs.count >= root.maxPigs) pigs.remove(0)
    pigs.append({
      uid: root.nextUid++,
      gx: x,
      gy: y,
      dir: Math.random() < 0.5 ? -1 : 1,
      drift: 140 + Math.random() * 180,
      rise: 280 + Math.random() * 220,
      size: 46 + Math.random() * 14,
      wobble: 8 + Math.random() * 10
    })
    return "ok"
  }

  function close() { pigs.clear() }

  function retire(uid) {
    for (var i = 0; i < pigs.count; i++) {
      if (pigs.get(i).uid === uid) { pigs.remove(i); return }
    }
  }

  Variants {
    model: Quickshell.screens

    PanelWindow {
      id: win
      required property var modelData

      screen: modelData
      visible: root.opened
      anchors { top: true; bottom: true; left: true; right: true }
      color: "transparent"
      exclusionMode: ExclusionMode.Ignore
      WlrLayershell.namespace: "flying-pigs"
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
      // Never take input: the click that spawned the pig belongs to the app.
      mask: Region {}

      Repeater {
        model: pigs

        delegate: Item {
          id: pig
          required property int uid
          required property real gx
          required property real gy
          required property int dir
          required property real drift
          required property real rise
          required property real size
          required property real wobble

          // Flight progress, 0 → 1.
          property real t: 0
          property real pop: 0.3

          width: pig.size * 1.6
          height: pig.size * 1.4
          // Lift off gently, then speed away up and to the side.
          x: pig.gx - win.modelData.x - width / 2 + pig.dir * pig.drift * pig.t * pig.t
          y: pig.gy - win.modelData.y - height / 2 - pig.rise * pig.t + Math.sin(pig.t * Math.PI * 5) * pig.wobble * (1 - pig.t)
          rotation: pig.dir * 14 * pig.t
          scale: pig.pop
          opacity: pig.t < 0.65 ? 1 : Math.max(0, 1 - (pig.t - 0.65) / 0.35)

          NumberAnimation on pop { from: 0.3; to: 1; duration: 220; easing.type: Easing.OutBack }
          NumberAnimation on t {
            from: 0; to: 1
            duration: root.flightMs
            easing.type: Easing.InOutSine
            onFinished: root.retire(pig.uid)
          }

          // Noto's pig faces left; mirror the whole sprite when flying right.
          Item {
            id: sprite
            anchors.fill: parent
            transform: Scale {
              origin.x: sprite.width / 2
              xScale: pig.dir > 0 ? -1 : 1
            }

            // Far wing, peeking out behind the body.
            Text {
              id: farWing
              text: "🪽"
              font.family: "Noto Color Emoji"
              font.pixelSize: pig.size * 0.62
              x: sprite.width * 0.50
              y: sprite.height * 0.02
              opacity: 0.75
              transform: Rotation {
                origin.x: 0; origin.y: farWing.height
                angle: flap.angle * 0.8
              }
            }

            Text {
              text: "🐖"
              font.family: "Noto Color Emoji"
              font.pixelSize: pig.size
              anchors.centerIn: parent
            }

            // Near wing, on the pig's back.
            Text {
              id: nearWing
              text: "🪽"
              font.family: "Noto Color Emoji"
              font.pixelSize: pig.size * 0.7
              x: sprite.width * 0.40
              y: sprite.height * 0.06
              transform: Rotation {
                origin.x: 0; origin.y: nearWing.height
                angle: flap.angle
              }
            }
          }

          QtObject {
            id: flap
            property real angle: 0
            SequentialAnimation on angle {
              loops: Animation.Infinite
              NumberAnimation { to: -38; duration: 85; easing.type: Easing.OutQuad }
              NumberAnimation { to: 6; duration: 95; easing.type: Easing.InQuad }
            }
          }
        }
      }
    }
  }
}
