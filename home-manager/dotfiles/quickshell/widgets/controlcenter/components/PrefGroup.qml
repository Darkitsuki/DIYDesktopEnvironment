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
    property bool inlineDescription: false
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

    // Outside section header (flat borderless soft tonal + floating hover tooltip for static descriptions)
    ColumnLayout {
        visible: root.title.length > 0 || (root.inlineDescription && root.description.length > 0)
        Layout.fillWidth: true
        Layout.leftMargin: 2
        Layout.rightMargin: 2
        spacing: 2

        RowLayout {
            id: headerRow
            Layout.fillWidth: true
            spacing: Theme.spaceSm

            Item {
                Layout.fillWidth: true
                implicitHeight: titleText.implicitHeight
                visible: root.title.length > 0

                HoverHandler {
                    id: headerHover
                }

                Text {
                    id: titleText
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    elide: Text.ElideRight
                    text: root.title
                    font.family: Theme.fontFamilySans
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    color: Theme.text
                }

                TonalToolTip {
                    visible: headerHover.hovered && !root.inlineDescription && root.description.length > 0
                    text: root.description
                }
            }

            RowLayout {
                id: headerActionSlot
                spacing: Theme.spaceXs
            }
        }

        Text {
            Layout.fillWidth: true
            visible: root.inlineDescription && root.description.length > 0
            wrapMode: Text.WordWrap
            text: root.description
            font.family: Theme.fontFamilySans
            font.pixelSize: 12
            color: Theme.subtext0
        }
    }

    // Unified flat borderless preference card (ClippingRectangle prevents square child-row corner bleed)
    ClippingRectangle {
        id: card
        Layout.fillWidth: true
        implicitHeight: rowsCol.implicitHeight
        radius: 12
        color: Qt.rgba(Theme.surface0.r, Theme.surface0.g, Theme.surface0.b, 0.78)
        antialiasing: true

        ColumnLayout {
            id: rowsCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: 0
        }

        // Subtle search-focus highlight wash (fades automatically after 1.4s; zero border)
        Rectangle {
            anchors.fill: parent
            radius: card.radius
            border.width: 0
            color: root.highlighted
                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)
                : "transparent"
            enabled: false
            z: 1

            Behavior on color { CAnim { kind: "effects" } }
        }
    }
}
