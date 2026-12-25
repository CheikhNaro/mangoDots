// Pendant l'enregistrement d'une région : assombrit tout ce qui l'entoure.
// Lit $REC_REGION ("LxH+X+Y") et $REC_ACCENT. Les clics passent au travers.
import QtQuick
import Quickshell
import Quickshell.Wayland

ShellRoot {
    id: root

    // [texte, largeur, hauteur, x, y]
    property var r: (Quickshell.env("REC_REGION") || "").match(/^(\d+)x(\d+)\+(\d+)\+(\d+)$/)
    property color accent: Quickshell.env("REC_ACCENT") || "#ffb3b3"
    property color dim: Qt.rgba(0, 0, 0, 0.45)

    Variants {
        model: root.r ? Quickshell.screens : []

        PanelWindow {
            id: win
            required property var modelData

            screen: modelData
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            WlrLayershell.namespace: "record-overlay"
            anchors { left: true; right: true; top: true; bottom: true }
            mask: Region {} // zone cliquable vide

            // région en coordonnées locales à cet écran
            readonly property real rw: Number(root.r[1])
            readonly property real rh: Number(root.r[2])
            readonly property real rx: Number(root.r[3]) - modelData.x
            readonly property real ry: Number(root.r[4]) - modelData.y
            // bande de l'écran occupée par la région
            readonly property real top: Math.max(0, Math.min(height, ry))
            readonly property real bottom: Math.max(0, Math.min(height, ry + rh))

            Rectangle { color: root.dim; width: win.width; height: win.top }
            Rectangle { color: root.dim; y: win.bottom; width: win.width; height: win.height - win.bottom }
            Rectangle { color: root.dim; y: win.top; width: Math.max(0, Math.min(win.width, win.rx)); height: win.bottom - win.top }
            Rectangle {
                color: root.dim
                x: Math.max(0, Math.min(win.width, win.rx + win.rw)); y: win.top
                width: win.width - x; height: win.bottom - win.top
            }

            // bordure juste à l'extérieur, pour ne pas apparaître dans la vidéo
            Rectangle {
                x: win.rx - 3; y: win.ry - 3; width: win.rw + 6; height: win.rh + 6
                color: "transparent"
                border.color: root.accent
                border.width: 2
            }
        }
    }
}
