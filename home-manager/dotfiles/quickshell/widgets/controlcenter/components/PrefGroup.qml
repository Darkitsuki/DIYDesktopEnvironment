pragma ComponentBehavior: Bound

import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts
import "../.."
import "../../.."

ColumnLayout {
    id: root

    readonly property bool isPrefGroup: true

    property string title: ""
    property string description: ""
    property bool highlighted: false
    property alias headerAction: headerActionSlot.data
    default property alias content: rowsCol.data

    function pulseHighlight(): void {
        root.highlighted = true;
        highlightTimer.restart();
    }

    Timer {
        id: highlightTimer
        interval: 1400
        repeat: false
        onTriggered: root.highlighted = false
    }

    Layout.fillWidth: true
    spacing: 8

    // Outside section header (libadwaita / HyprMod PreferencesGroup style)
    ColumnLayout {
        visible: root.title.length > 0 || root.description.length > 0
        Layout.fillWidth: true
        Layout.leftMargin: 2
        Layout.rightMargin: 2
        spacing: 2

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.spaceSm

            Text {
                Layout.fillWidth: true
                visible: root.title.length > 0
                text: root.title
                font.family: Theme.fontFamilySans
                font.pixelSize: 13
                font.weight: Font.DemiBold
                color: Theme.text
            }

            RowLayout {
                id: headerActionSlot
                spacing: Theme.spaceXs
            }
        }

        Text {
            Layout.fillWidth: true
            visible: root.description.length > 0
            wrapMode: Text.WordWrap
            text: root.description
            font.family: Theme.fontFamilySans
            font.pixelSize: 12
            color: Theme.subtext0
        }
    }

    // Unified flat preference card (ClippingRectangle prevents square child-row corner bleed)
    ClippingRectangle {
        id: card
        Layout.fillWidth: true
        implicitHeight: rowsCol.implicitHeight
        radius: 12
        color: Theme.surfaceTranslucent
        antialiasing: true

        ColumnLayout {
            id: rowsCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: 0
        }

        // Subtle search-focus highlight wash (fades automatically after 1.4s)
        Rectangle {
            anchors.fill: parent
            radius: card.radius
            color: root.highlighted
                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)
                : "transparent"
            enabled: false
            z: 1

            Behavior on color { CAnim { kind: "effects" } }
        }

        // Crisp 1px hairline border drawn above clipped child rows
        Rectangle {
            anchors.fill: parent
            radius: card.radius
            color: "transparent"
            border.width: root.highlighted ? 2 : Theme.borderWidth
            border.color: root.highlighted ? Theme.accent : Theme.glassBorder
            enabled: false
            z: 2

            Behavior on border.color { CAnim { kind: "effects" } }
        }
    }
}
