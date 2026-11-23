import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland

// Goose: walks along the focused window while you type (runs when you type
// fast, e.g. dictation), gets impatient when you stop (fidgeting idle loop, a flapping
// HONK now and then), and eventually dozes off.
//
// Typing arrives as a Hyprland custom event ("custom>>goose-step") sent by the
// goose block in ~/.config/hypr/bindings.lua. It only says "a key went down",
// never which key. The goose lives in a small click-through layer window that
// follows it around, so idle animations never redraw the whole screen.
//
// Art comes from sprite.json next to this file:
//   image          default sheet, relative to this folder ("" = emoji goose)
//   frameWidth     frame size in the sheet, in art pixels
//   frameHeight
//   contentWidth   size of the bird inside a frame
//   contentHeight
//   anchorX        point between the feet, in frame pixels
//   anchorY
//   pixelScale     physical screen pixels per art pixel (keeps pixel art crisp)
//   facesRight     true if the art faces right
//   animations     { walk, run, idle, impatient, honk, sleep }: each
//                  { image?, row?, frames, fps?, firstFrame? }; missing ones
//                  fall back to idle, then walk
//
// Modes (state file ~/.local/state/goose/mode, set by goose-mode):
//   walk    a step per key press, running when typing fast
//   follow  walks to the text cursor's x, from the hypr-caret Hyprland
//           plugin's "caret>>x,y,w,h" events; walk behaviour where no caret
//
// IPC:  omarchy-shell goose status | honk | setMode <walk|follow>
Item {
  id: root

  // ---------- Tuning ----------
  // "top": stands on the focused window's top border.
  // "bottom": walks on the floor of the focused window.
  readonly property string edge: "top"
  readonly property real walkStepPx: 7
  readonly property real runStepPx: 10
  readonly property int runKeysPerSecond: 8
  readonly property int impatientAfterMs: 2500
  readonly property int honkEveryMs: 25000
  readonly property int sleepAfterMs: 120000

  // ---------- Sprite sheet ----------
  property var sprite: null
  readonly property bool useSprite: !!(sprite && sprite.image)
  // Hyprland's fractional monitor scale (ShellScreen rounds it up).
  readonly property real dpr: Hyprland.focusedMonitor && Hyprland.focusedMonitor.scale > 0 ? Hyprland.focusedMonitor.scale : 1
  readonly property real spriteScale: useSprite ? (sprite.pixelScale || 2) / dpr : 1
  readonly property real gooseHeight: useSprite ? (sprite.contentHeight || sprite.frameHeight) * spriteScale : 40
  readonly property real gooseWidth: useSprite ? (sprite.contentWidth || sprite.frameWidth) * spriteScale : 40

  function animFor(name) {
    var a = (sprite && sprite.animations) || {}
    return a[name] || a.idle || a.walk || { frames: 1 }
  }
  function snap(v) { return Math.round(v * dpr) / dpr }

  FileView {
    path: Qt.resolvedUrl("sprite.json").toString().replace(/^file:\/\//, "")
    watchChanges: true
    onFileChanged: reload()
    onLoaded: {
      try { root.sprite = JSON.parse(text()) } catch (e) { root.sprite = null }
    }
    onLoadFailed: root.sprite = null
  }

  // ---------- Where the focused window is ----------
  readonly property var ipc: Hyprland.activeToplevel ? Hyprland.activeToplevel.lastIpcObject : null
  readonly property bool hasWin: {
    if (!ipc || !ipc.at || !ipc.size) return false
    if (Number(ipc.fullscreen || 0) >= 2) return false
    if (ipc.size[0] < gooseWidth * 3 || ipc.size[1] < gooseHeight * 2) return false
    var ws = ipc.workspace ? ipc.workspace.id : 0
    var focused = Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : ws
    return ws < 0 || ws === focused
  }

  // Last usable window. Kept while the goose is hidden (screensaver, empty
  // workspace, fullscreen) so it reappears where it was instead of gliding in
  // from a corner.
  property real winX: 0
  property real winY: 0
  property real winW: 0
  property real winH: 0
  property string winAddress: ""
  property bool placed: false
  function syncWin() {
    // Check ipc itself: this can run before the hasWin binding catches up.
    if (!hasWin || !ipc || !ipc.at || !ipc.size) return
    if (!placed) { glideMs = 0; glideReset.restart() }
    winX = ipc.at[0]; winY = ipc.at[1]; winW = ipc.size[0]; winH = ipc.size[1]
    winAddress = ipc.address ? String(ipc.address) : ""
    placed = true
  }
  onIpcChanged: syncWin()
  onHasWinChanged: syncWin()

  readonly property real minX: winX + gooseWidth / 2 + 10
  readonly property real maxX: winX + winW - gooseWidth / 2 - 10

  // ---------- Mode ----------
  // "walk": a step per key press. "follow": walk to the text cursor's x,
  // reported by the hypr-caret Hyprland plugin as "caret>>x,y,w,h".
  readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/goose"
  property string mode: "walk"
  FileView {
    path: root.stateDir + "/mode"
    watchChanges: true
    onFileChanged: reload()
    onLoaded: root.mode = text().trim() === "follow" ? "follow" : "walk"
    onLoadFailed: root.mode = "walk"
  }

  // hypr-caret only posts changes; ask it for the current caret when we start
  // listening or focus moves.
  function refreshCaret() {
    if (mode === "follow")
      Quickshell.execDetached(["hyprctl", "eval", "if hl.plugin.caret then hl.plugin.caret.refresh() end"])
  }
  onModeChanged: refreshCaret()
  Timer { id: caretRefreshSoon; interval: 120; onTriggered: root.refreshCaret() }

  property bool caretOk: false
  property real caretX: 0         // caret centre, window-local
  readonly property bool following: mode === "follow" && caretOk && hasWin
  readonly property real followTarget: Math.max(minX, Math.min(maxX, winX + caretX))
  property real followX: 0        // feet x while following, global

  // Hand over between the two kinds of movement without a jump.
  onFollowingChanged: {
    if (!following) {
      var span = Math.max(1, maxX - minX)
      along = Math.max(0, Math.min(1, (followX - minX) / span))
    }
  }

  // Feet position, global logical coordinates.
  property int glideMs: 90
  property real gx: following ? followX : minX + along * Math.max(0, maxX - minX)
  onGxChanged: if (!following) followX = gx
  // Window borders sit 2px outside the content box.
  property real ground: edge === "top" ? winY - 2 : winY + winH - 3
  Behavior on gx {
    enabled: !root.following
    NumberAnimation { duration: root.glideMs; easing.type: Easing.OutCubic }
  }

  // Follow mode: walk to the caret, or run when it's far (e.g. after Enter).
  property int chaseTicks: 0
  Timer {
    interval: 33
    repeat: true
    running: root.following && Math.abs(root.followTarget - root.followX) > 1
    onTriggered: {
      var d = root.followTarget - root.followX
      var far = Math.abs(d) > 160 || (root.mood === "run" && Math.abs(d) > 40)
      var move = Math.min(Math.abs(d), (far ? 480 : 140) * interval / 1000)
      if (root.mood === "sleep") root.say("!", 700)
      root.followX += d > 0 ? move : -move
      root.dir = d > 0 ? 1 : -1
      root.mood = far ? "run" : "walk"
      root.idleMs = 0
      root.chaseTicks++
      if (root.chaseTicks % (far ? 2 : 3) === 0) root.steps++
    }
  }
  Behavior on ground { NumberAnimation { duration: root.glideMs; easing.type: Easing.OutCubic } }

  // Hop over smoothly when focus moves to another window.
  onWinAddressChanged: {
    if (root.placed) { root.glideMs = 420; glideReset.restart() }
    caretRefreshSoon.restart()
  }
  Timer { id: glideReset; interval: 480; onTriggered: root.glideMs = 90 }

  // ---------- Mood ----------
  property string mood: "idle"   // walk | run | idle | impatient | sleep
  property real along: 0.08      // 0..1 along the window edge
  property int dir: 1            // 1 = facing/walking right
  property int steps: 0
  property int animTick: 0
  property real idleMs: 0
  property string bubble: ""
  property real lastRefresh: 0
  property var recentSteps: []

  function say(text, ms) {
    root.bubble = text
    bubbleTimer.interval = ms
    bubbleTimer.restart()
  }

  function step() {
    if (root.mood === "sleep") root.say("!", 700)
    else if (root.bubble === "HONK!") root.bubble = ""

    var now = Date.now()
    // Follow mode moves with the caret instead; a key press just means
    // "still here", so calm down. Same before the window is known.
    if (root.following || !root.placed) {
      root.idleMs = 0
      if (root.mood === "impatient" || root.mood === "sleep") root.mood = "idle"
      return
    }

    var recent = root.recentSteps.filter(function(t) { return now - t < 1000 })
    recent.push(now)
    root.recentSteps = recent
    var running = recent.length >= root.runKeysPerSecond

    root.mood = running ? "run" : "walk"
    root.idleMs = 0
    root.steps++
    var span = Math.max(1, root.maxX - root.minX)
    var next = root.along + root.dir * (running ? root.runStepPx : root.walkStepPx) / span
    if (next >= 1) { next = 1; root.dir = -1 }
    else if (next <= 0) { next = 0; root.dir = 1 }
    root.along = next

    // Windows can be resized without any event; catch up while typing.
    if (now - root.lastRefresh > 700) { root.lastRefresh = now; Hyprland.refreshToplevels() }
  }

  IpcHandler {
    target: "goose"
    function honk(): string { root.say("HONK!", 1400); return "honk" }
    function setMode(mode: string): string { root.mode = mode === "follow" ? "follow" : "walk"; return root.mode }
    function status(): string {
      return JSON.stringify({ mode: root.mode, following: root.following, caret: root.caretOk ? root.caretX : null,
        mood: root.mood, dir: root.dir, along: root.along, steps: root.steps,
        idleMs: root.idleMs, hasWin: root.hasWin, win: [root.winX, root.winY, root.winW, root.winH],
        feet: [Math.round(root.gx), Math.round(root.ground)], sprite: root.useSprite,
        size: [root.gooseWidth, root.gooseHeight] })
    }
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = String(event.name)
      if (name === "custom") {
        if (String(event.data) === "goose-step") root.step()
        return
      }
      if (name === "caret") {
        var p = String(event.data).split(",").map(Number)
        // Ignore carets outside the focused window (another surface has focus).
        root.caretOk = p.length === 4 && p.every(isFinite) && p[0] >= 0 && p[0] <= root.winW
        if (root.caretOk) root.caretX = p[0] + p[2] / 2
        return
      }
      switch (name) {
      case "activewindowv2": case "movewindowv2": case "openwindow": case "closewindow":
      case "workspacev2": case "fullscreen": case "changefloatingmode": case "focusedmonv2":
      case "activespecialv2":
        refreshSoon.restart()
      }
    }
  }
  Timer { id: refreshSoon; interval: 60; onTriggered: { root.lastRefresh = Date.now(); Hyprland.refreshToplevels() } }
  Component.onCompleted: { Hyprland.refreshToplevels(); caretRefreshSoon.restart() }

  // Idle clock: walk/run → idle → impatient (+ honks) → asleep.
  Timer {
    interval: 250
    repeat: true
    running: root.hasWin && root.mood !== "sleep"
    onTriggered: {
      root.idleMs += interval
      if ((root.mood === "walk" || root.mood === "run") && root.idleMs >= 350) {
        root.mood = "idle"
        // Following: once there, turn back to face the way the text grows.
        if (root.following) root.dir = 1
      }
      if (root.mood === "idle" && root.idleMs >= root.impatientAfterMs) root.mood = "impatient"
      if (root.mood === "impatient") {
        if (root.idleMs >= root.sleepAfterMs) { root.mood = "sleep"; root.bubble = "" }
        else if (root.idleMs >= root.honkEveryMs && root.idleMs % root.honkEveryMs < interval) root.say("HONK!", 1400)
      }
    }
  }

  // Which animation is showing. Walk and run advance one frame per keystroke;
  // the rest loop on their own clock.
  readonly property bool moving: mood === "walk" || mood === "run"
  readonly property string animName: moving ? mood : (bubble === "HONK!" ? "honk" : mood)
  readonly property var anim: animFor(animName)
  Timer {
    interval: Math.round(1000 / (root.anim.fps || 6))
    repeat: true
    running: root.hasWin && root.useSprite && !root.moving
    onTriggered: root.animTick++
  }

  Timer { id: bubbleTimer; onTriggered: root.bubble = "" }

  // ---------- The goose window ----------
  Variants {
    model: Quickshell.screens

    PanelWindow {
      id: win
      required property var modelData

      // Room beside the goose for the speech bubble and the z's.
      readonly property real boxW: root.gooseWidth + 160
      readonly property real boxH: root.gooseHeight + 12
      readonly property bool here: root.hasWin
        && root.gx >= modelData.x && root.gx < modelData.x + modelData.width
        && root.ground >= modelData.y && root.ground <= modelData.y + modelData.height
      readonly property real ml: Math.max(0, Math.min(modelData.width - boxW, Math.round(root.gx - modelData.x - boxW / 2)))
      readonly property real mt: Math.max(0, Math.min(modelData.height - boxH, Math.round(root.ground - modelData.y - boxH)))

      screen: modelData
      visible: here
      anchors { top: true; left: true }
      margins { left: win.ml; top: win.mt }
      implicitWidth: boxW
      implicitHeight: boxH
      color: "transparent"
      exclusionMode: ExclusionMode.Ignore
      WlrLayershell.namespace: "goose"
      WlrLayershell.layer: WlrLayer.Top
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
      mask: Region {}

      Item {
        id: goose
        width: root.gooseWidth
        height: root.gooseHeight
        x: root.snap(root.gx - win.modelData.x - win.ml - width / 2)
        y: root.snap(root.ground - win.modelData.y - win.mt - height)

        // Sprite sheet art.
        Image {
          id: sheetFrame
          visible: root.useSprite
          readonly property int frames: Math.max(1, root.anim.frames || 1)
          readonly property int frame: (root.anim.firstFrame || 0)
            + ((root.moving ? root.steps : root.animTick) % sheetFrame.frames)
          readonly property real fw: root.useSprite ? root.sprite.frameWidth : 1
          readonly property real fh: root.useSprite ? root.sprite.frameHeight : 1
          source: root.useSprite ? Qt.resolvedUrl(root.anim.image || root.sprite.image) : ""
          sourceClipRect: Qt.rect(sheetFrame.frame * fw, (root.anim.row || 0) * fh, fw, fh)
          width: fw * root.spriteScale
          height: fh * root.spriteScale
          x: goose.width / 2 - (root.useSprite ? (root.sprite.anchorX || fw / 2) : 0) * root.spriteScale
          y: goose.height - (root.useSprite ? (root.sprite.anchorY || fh) : 0) * root.spriteScale
          smooth: false
          mirror: (root.dir > 0) !== (root.useSprite && root.sprite.facesRight !== false)
          // Dozing: lean back a little.
          transformOrigin: Item.Bottom
          rotation: root.mood === "sleep" ? (root.dir > 0 ? -6 : 6) : 0
        }

        // Emoji stand-in (no sprite): Noto's goose faces left, so mirror it.
        Item {
          visible: !root.useSprite
          anchors.fill: parent
          transform: Scale { origin.x: goose.width / 2; xScale: root.dir > 0 ? -1 : 1 }
          Text {
            readonly property bool stride: root.steps % 2 === 1
            text: "🪿"
            font.family: "Noto Color Emoji"
            font.pixelSize: root.gooseHeight
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: -root.gooseHeight * 0.12
            transformOrigin: Item.Bottom
            rotation: root.mood === "sleep" ? 9 : (root.moving ? (stride ? -5 : 3) : 0)
          }
        }

        // Zzz, beside the head.
        Text {
          visible: root.mood === "sleep"
          text: "z Z"
          color: "#d8dee9"
          style: Text.Outline
          styleColor: "#2e3440"
          font.bold: true
          font.pixelSize: 12
          x: root.dir > 0 ? goose.width + 2 : -width - 2
          y: 0
          SequentialAnimation on opacity {
            running: root.mood === "sleep"
            loops: Animation.Infinite
            NumberAnimation { from: 0.25; to: 1; duration: 1300; easing.type: Easing.InOutSine }
            NumberAnimation { from: 1; to: 0.25; duration: 1300; easing.type: Easing.InOutSine }
          }
        }

        // Speech bubble, in front of the beak.
        Rectangle {
          visible: root.bubble !== ""
          radius: 7
          color: "#fdfdf8"
          border.color: "#2e3440"
          border.width: 1.5
          width: bubbleText.implicitWidth + 12
          height: bubbleText.implicitHeight + 6
          x: root.dir > 0 ? goose.width + 4 : -width - 4
          y: 0
          rotation: root.dir > 0 ? -5 : 5
          Text {
            id: bubbleText
            anchors.centerIn: parent
            text: root.bubble
            color: "#2e3440"
            font.bold: true
            font.pixelSize: 12
          }
        }
      }
    }
  }
}
