pragma ComponentBehavior: Bound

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

    // Unified flat preference card
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: rowsCol.implicitHeight
        radius: 12
        color: Theme.surfaceTranslucent
        border.width: Theme.borderWidth
        border.color: Theme.glassBorder
        clip: true

        ColumnLayout {
            id: rowsCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: 0
        }
    }
}
