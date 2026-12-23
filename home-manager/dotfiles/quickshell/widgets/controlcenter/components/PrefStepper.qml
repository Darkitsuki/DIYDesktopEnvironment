pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../.."
import "../../.."

Rectangle {
    id: root

    property real value: 0
    property real from: 0
    property real to: 100
    property real step: 1
    property string suffix: ""
    property int decimals: 0

    signal valueModified(real newValue)

    readonly property bool canDec: root.value > root.from + 0.0001
    readonly property bool canInc: root.value < root.to - 0.0001

    function applyDelta(delta: real): void {
        const raw = root.value + delta;
        const clamped = Math.max(root.from, Math.min(root.to, raw));
        const factor = Math.pow(10, root.decimals);
        const rounded = Math.round(clamped * factor) / factor;
        root.valueModified(rounded);
    }

    implicitWidth: stepperRow.implicitWidth + 6
    implicitHeight: 32
    radius: 10
    border.width: 0
    color: Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.42)

    RowLayout {
        id: stepperRow
        anchors.fill: parent
        anchors.margins: 3
        spacing: 2

        // Minus button (transparent at rest, soft tonal highlight on hover)
        Rectangle {
            implicitWidth: 26
            Layout.fillHeight: true
            radius: 7
            border.width: 0
            color: (root.enabled && root.canDec && decMouse.containsMouse)
                ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.62)
                : "transparent"

            Behavior on color { CAnim { kind: "effectsFast" } }

            Text {
                anchors.centerIn: parent
                text: "−"
                font.family: Theme.fontFamilySans
                font.pixelSize: 15
                font.weight: Font.Medium
                color: root.canDec
                    ? (decMouse.containsMouse ? Theme.text : Theme.subtext1)
                    : Theme.overlay0
            }

            MouseArea {
                id: decMouse
                anchors.fill: parent
                enabled: root.enabled && root.canDec
                hoverEnabled: true
                cursorShape: root.canDec ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: root.applyDelta(-root.step)
            }
        }

        // Centered monospace value readout
        Item {
            implicitWidth: Math.max(44, valText.implicitWidth + 14)
            Layout.fillHeight: true

            Text {
                id: valText
                anchors.centerIn: parent
                text: (root.decimals > 0 ? root.value.toFixed(root.decimals) : String(Math.round(root.value))) + root.suffix
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSm
                font.weight: Font.Medium
                color: Theme.text
            }
        }

        // Plus button (transparent at rest, soft tonal highlight on hover)
        Rectangle {
            implicitWidth: 26
            Layout.fillHeight: true
            radius: 7
            border.width: 0
            color: (root.enabled && root.canInc && incMouse.containsMouse)
                ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.62)
                : "transparent"

            Behavior on color { CAnim { kind: "effectsFast" } }

            Text {
                anchors.centerIn: parent
                text: "+"
                font.family: Theme.fontFamilySans
                font.pixelSize: 15
                font.weight: Font.Medium
                color: root.canInc
                    ? (incMouse.containsMouse ? Theme.text : Theme.subtext1)
                    : Theme.overlay0
            }

            MouseArea {
                id: incMouse
                anchors.fill: parent
                enabled: root.enabled && root.canInc
                hoverEnabled: true
                cursorShape: root.canInc ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: root.applyDelta(root.step)
            }
        }
    }
}
