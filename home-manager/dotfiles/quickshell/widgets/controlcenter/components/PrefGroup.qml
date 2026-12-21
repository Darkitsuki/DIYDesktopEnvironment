pragma ComponentBehavior: Bound

import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts
import "../../.."

ColumnLayout {
    id: root

    property string title: ""
    property string description: ""
    property alias headerAction: headerActionSlot.data
    default property alias content: rowsCol.data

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

        // Crisp 1px hairline border drawn above clipped child rows
        Rectangle {
            anchors.fill: parent
            radius: card.radius
            color: "transparent"
            border.width: Theme.borderWidth
            border.color: Theme.glassBorder
            enabled: false
            z: 2
        }
    }
}
