pragma ComponentBehavior: Bound

import Quickshell
import QtQuick
import QtQuick.Layouts
import ".."

Rectangle {
    id: root

    required property var popoutHost

    readonly property bool calendarOpen: root.popoutHost !== null
        && root.popoutHost.isOpen
        && root.popoutHost.activeKind === "calendar"

    SystemClock {
        id: clock
        precision: SystemClock.Seconds
    }

    implicitHeight: Theme.pillHeight
    implicitWidth: clockRow.implicitWidth + Theme.spaceMd * 2
    radius: Theme.radiusLg
    scale: clockMouse.pressed ? Theme.pressScale : 1.0
    color: (clockMouse.containsMouse || root.calendarOpen) ? Theme.surfaceHover : Theme.surfaceTranslucent
    border.width: Theme.borderWidth
    border.color: (clockMouse.containsMouse || root.calendarOpen) ? Theme.accent : Theme.glassBorder

    Behavior on implicitWidth {
        Anim { kind: "spatial" }
    }

    Behavior on scale {
        Anim { kind: "spatialFast" }
    }

    Behavior on color {
        CAnim { kind: "effects" }
    }

    Behavior on border.color {
        CAnim { kind: "effects" }
    }

    RowLayout {
        id: clockRow
        anchors.centerIn: parent
        spacing: 6

        Text {
            text: Qt.formatDateTime(clock.date, "HH:mm")
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeMd
            font.weight: Font.DemiBold
            color: Theme.text
        }

        Text {
            text: "·"
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSm
            color: Theme.overlay1
        }

        Text {
            text: Qt.formatDateTime(clock.date, "dd/MM")
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSm
            font.weight: Font.Medium
            color: Theme.subtext1
        }
    }

    MouseArea {
        id: clockMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (root.popoutHost)
                root.popoutHost.toggle("calendar", root);
        }
        onContainsMouseChanged: {
            if (containsMouse && root.popoutHost)
                root.popoutHost.switchIfOpen("calendar", root);
        }
    }
}
