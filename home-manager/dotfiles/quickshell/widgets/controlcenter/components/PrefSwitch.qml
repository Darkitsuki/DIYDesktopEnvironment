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
    border.width: 0
    opacity: (!root.enabled || root.busy) ? 0.55 : 1.0
    color: {
        if (root.checked) {
            return switchMouse.containsMouse
                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.34)
                : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.24);
        }
        return switchMouse.containsMouse
            ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.65)
            : Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.52);
    }

    Behavior on color { CAnim { kind: "effectsFast" } }

    Rectangle {
        id: knob
        anchors.verticalCenter: parent.verticalCenter
        width: root.checked ? 16 : 13
        height: width
        radius: width / 2
        x: root.checked ? (root.width - width - 4) : 5
        color: root.checked ? Theme.accent : Theme.subtext0

        Behavior on x { Anim { kind: "spatialFast" } }
        Behavior on width { Anim { kind: "spatialFast" } }
        Behavior on color { CAnim { kind: "effectsFast" } }
    }

    MouseArea {
        id: switchMouse
        anchors.fill: parent
        enabled: root.enabled && !root.busy
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggled()
    }
}
