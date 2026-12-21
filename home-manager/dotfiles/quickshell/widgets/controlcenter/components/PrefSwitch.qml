pragma ComponentBehavior: Bound

import QtQuick
import "../.."
import "../../.."

Rectangle {
    id: root

    property bool checked: false
    property bool busy: false

    signal toggled()

    implicitWidth: 44
    implicitHeight: 24
    radius: 12
    opacity: (!root.enabled || root.busy) ? 0.55 : 1.0
    color: root.checked ? Theme.accent : Theme.surface1
    border.width: Theme.borderWidth
    border.color: root.checked
        ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.7)
        : Theme.glassBorder

    Behavior on color { CAnim { kind: "effectsFast" } }
    Behavior on border.color { CAnim { kind: "effectsFast" } }

    Rectangle {
        width: 18
        height: 18
        radius: 9
        y: 3
        x: root.checked ? 23 : 3
        color: root.checked ? Theme.accentForeground : Theme.text

        Behavior on x { Anim { kind: "spatialFast" } }
        Behavior on color { CAnim { kind: "effectsFast" } }
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.enabled && !root.busy
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggled()
    }
}
