pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../.."
import "../../.."

Rectangle {
    id: root

    property string title: ""
    property string subtitle: ""
    property string icon: ""
    property color iconColor: Theme.subtext1
    property color titleColor: Theme.text
    property bool showDivider: false
    property bool clickable: false
    property bool showChevron: true
    property bool highlighted: false
    property bool stackOnCompact: false
    default property alias control: controlSlot.data

    readonly property bool isStacked: root.stackOnCompact && root.width > 0 && root.width < 460

    signal clicked()

    Layout.fillWidth: true
    implicitHeight: Math.max(54, rowInner.implicitHeight + 20)
    color: root.highlighted
        ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.12)
        : ((root.clickable && rowMouse.containsMouse) ? Theme.surfaceHover : "transparent")

    Behavior on color { CAnim { kind: "effectsFast" } }

    // 1px hairline top divider inside PrefGroup
    Rectangle {
        visible: root.showDivider
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 1
        color: Theme.glassBorder
    }

    MouseArea {
        id: rowMouse
        anchors.fill: parent
        enabled: root.clickable
        hoverEnabled: root.clickable
        cursorShape: root.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.clicked()
    }

    RowLayout {
        id: rowInner
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        spacing: Theme.spaceMd

        Text {
            visible: root.icon.length > 0
            Layout.alignment: Qt.AlignVCenter
            text: root.icon
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeLg
            color: root.highlighted ? Theme.accent : root.iconColor
        }

        GridLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            columns: root.isStacked ? 1 : 2
            columnSpacing: Theme.spaceMd
            rowSpacing: 8

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.alignment: Qt.AlignVCenter
                spacing: 2

                Text {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    visible: root.title.length > 0
                    elide: Text.ElideRight
                    text: root.title
                    font.family: Theme.fontFamilySans
                    font.pixelSize: 13
                    font.weight: root.highlighted ? Font.DemiBold : Font.Medium
                    color: root.highlighted ? Theme.accent : root.titleColor
                }

                Text {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    visible: root.subtitle.length > 0
                    wrapMode: Text.WordWrap
                    text: root.subtitle
                    font.family: Theme.fontFamilySans
                    font.pixelSize: 12
                    color: Theme.subtext0
                }
            }

            RowLayout {
                id: controlSlot
                Layout.alignment: root.isStacked ? Qt.AlignLeft : (Qt.AlignRight | Qt.AlignVCenter)
                spacing: Theme.spaceSm
            }
        }

        Text {
            visible: root.clickable && root.showChevron
            Layout.alignment: Qt.AlignVCenter
            text: "›"
            font.family: Theme.fontFamilySans
            font.pixelSize: 18
            color: Theme.subtext0
        }
    }
}
