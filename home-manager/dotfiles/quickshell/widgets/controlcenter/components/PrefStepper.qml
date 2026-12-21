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

    function applyDelta(delta) {
        const raw = root.value + delta;
        const clamped = Math.max(root.from, Math.min(root.to, raw));
        const factor = Math.pow(10, root.decimals);
        const rounded = Math.round(clamped * factor) / factor;
        root.valueModified(rounded);
    }

    implicitWidth: stepperRow.implicitWidth
    implicitHeight: 32
    radius: 8
    color: Theme.surfaceElevated
    border.width: Theme.borderWidth
    border.color: Theme.glassBorder
    clip: true

    RowLayout {
        id: stepperRow
        anchors.fill: parent
        spacing: 0

        // Value readout
        Item {
            implicitWidth: Math.max(48, valText.implicitWidth + 20)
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

        Rectangle {
            Layout.fillHeight: true
            implicitWidth: 1
            color: Theme.glassBorder
        }

        // Minus button
        Rectangle {
            implicitWidth: 32
            Layout.fillHeight: true
            color: (root.canDec && decMouse.containsMouse) ? Theme.surfaceHover : "transparent"

            Behavior on color { CAnim { kind: "effectsFast" } }

            Text {
                anchors.centerIn: parent
                text: "−"
                font.family: Theme.fontFamilySans
                font.pixelSize: 15
                font.weight: Font.Medium
                color: root.canDec ? Theme.text : Theme.overlay0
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

        Rectangle {
            Layout.fillHeight: true
            implicitWidth: 1
            color: Theme.glassBorder
        }

        // Plus button
        Rectangle {
            implicitWidth: 32
            Layout.fillHeight: true
            color: (root.canInc && incMouse.containsMouse) ? Theme.surfaceHover : "transparent"

            Behavior on color { CAnim { kind: "effectsFast" } }

            Text {
                anchors.centerIn: parent
                text: "+"
                font.family: Theme.fontFamilySans
                font.pixelSize: 15
                font.weight: Font.Medium
                color: root.canInc ? Theme.text : Theme.overlay0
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
