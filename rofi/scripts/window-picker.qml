// Window picker: frozen screen, dimmed, the hovered window is highlighted with
// the same spring animation as quickScreenShot (derived from its
// WindowSelector.qml, MIT, JamDon2 / Ronin-CK). Writes "x,y WxH" to $SHOT_RESULT.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

ShellRoot {
    id: root

    property var windows: JSON.parse(Quickshell.env("SHOT_WINDOWS") || "[]")
    property var cursor: JSON.parse(Quickshell.env("SHOT_CURSOR") || "null")
    property color accent: Quickshell.env("SHOT_ACCENT") || "#ffb3b3"
    property color dim: Qt.rgba(0, 0, 0, 0.6)
    property bool done: false

    function pick(geometry) {
        root.done = true;
        writer.command = ["sh", "-c", "printf '%s' \"$1\" > \"$2\"", "sh",
                          geometry, Quickshell.env("SHOT_RESULT")];
        writer.running = true;
    }

    Process {
        id: writer
        onExited: Qt.quit()
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win
            required property var modelData

            screen: modelData
            visible: !root.done
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            anchors { left: true; right: true; top: true; bottom: true }

            property real sx: 0
            property real sy: 0
            property real sw: 0
            property real sh: 0
            Behavior on sx { SpringAnimation { spring: 15; damping: 8.5; mass: 1.0; epsilon: 0.1 } }
            Behavior on sy { SpringAnimation { spring: 15; damping: 8.5; mass: 1.0; epsilon: 0.1 } }
            Behavior on sw { SpringAnimation { spring: 15; damping: 8.5; mass: 1.0; epsilon: 0.1 } }
            Behavior on sh { SpringAnimation { spring: 15; damping: 8.5; mass: 1.0; epsilon: 0.1 } }

            // topmost window under the point (local coordinates)
            function hit(mx, my) {
                const gx = mx + modelData.x, gy = my + modelData.y;
                for (let i = root.windows.length - 1; i >= 0; i--) {
                    const w = root.windows[i];
                    if (gx >= w.x && gx <= w.x + w.w && gy >= w.y && gy <= w.y + w.h)
                        return w;
                }
                return null;
            }

            function hover(mx, my) {
                const w = hit(mx, my);
                if (!w) return;
                sx = w.x - modelData.x;
                sy = w.y - modelData.y;
                sw = w.w;
                sh = w.h;
            }

            Component.onCompleted: {
                if (root.cursor)
                    hover(root.cursor.x - modelData.x, root.cursor.y - modelData.y);
            }

            ScreencopyView {
                anchors.fill: parent
                captureSource: win.modelData
            }

            // dim everything around the selection
            Rectangle { color: root.dim; x: 0; y: 0; width: parent.width; height: Math.max(0, win.sy) }
            Rectangle { color: root.dim; x: 0; y: win.sy + win.sh; width: parent.width; height: Math.max(0, parent.height - y) }
            Rectangle { color: root.dim; x: 0; y: win.sy; width: Math.max(0, win.sx); height: win.sh }
            Rectangle { color: root.dim; x: win.sx + win.sw; y: win.sy; width: Math.max(0, parent.width - x); height: win.sh }
            Rectangle {
                x: win.sx; y: win.sy; width: win.sw; height: win.sh
                visible: win.sw > 0
                color: "transparent"
                border.color: root.accent
                border.width: 2
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onPositionChanged: mouse => win.hover(mouse.x, mouse.y)
                onReleased: mouse => {
                    if (mouse.button === Qt.RightButton) { Qt.quit(); return; }
                    const w = win.hit(mouse.x, mouse.y);
                    if (w) root.pick(Math.round(w.x) + "," + Math.round(w.y) + " "
                                     + Math.round(w.w) + "x" + Math.round(w.h));
                }
            }

            Shortcut {
                sequence: "Escape"
                onActivated: Qt.quit()
            }
        }
    }
}
