pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import ".."

Item {
    id: root

    property string netType: "wifi"
    property int signal: 0
    property color activeColor: Theme.text
    property color inactiveColor: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.24)

    implicitWidth: 16
    implicitHeight: 14

    // -------------------------------------------------------------------------
    // Wi-Fi 2 Concentric Arcs + Bottom Dot (3 Signal Tiers)
    // -------------------------------------------------------------------------
    Shape {
        anchors.fill: parent
        visible: root.netType === "wifi"
        preferredRendererType: Shape.CurveRenderer

        // Outer arc (signal >= 70)
        ShapePath {
            fillColor: "transparent"
            strokeWidth: 1.85
            capStyle: ShapePath.RoundCap
            strokeColor: root.signal >= 70 ? root.activeColor : root.inactiveColor

            Behavior on strokeColor {
                CAnim { kind: "effectsFast" }
            }

            PathAngleArc {
                centerX: 8.0
                centerY: 11.5
                radiusX: 7.8
                radiusY: 7.8
                startAngle: -135
                sweepAngle: 90
            }
        }

        // Inner arc (signal >= 35)
        ShapePath {
            fillColor: "transparent"
            strokeWidth: 1.85
            capStyle: ShapePath.RoundCap
            strokeColor: root.signal >= 35 ? root.activeColor : root.inactiveColor

            Behavior on strokeColor {
                CAnim { kind: "effectsFast" }
            }

            PathAngleArc {
                centerX: 8.0
                centerY: 11.5
                radiusX: 4.5
                radiusY: 4.5
                startAngle: -135
                sweepAngle: 90
            }
        }
    }

    Rectangle {
        visible: root.netType === "wifi"
        x: 8.0 - 1.3
        y: 11.5 - 1.3
        width: 2.6
        height: 2.6
        radius: 1.3
        color: root.signal > 0 ? root.activeColor : root.inactiveColor

        Behavior on color {
            CAnim { kind: "effectsFast" }
        }
    }

    // -------------------------------------------------------------------------
    // Ethernet / Disconnected Fallbacks
    // -------------------------------------------------------------------------
    Text {
        anchors.centerIn: parent
        visible: root.netType === "ethernet"
        text: "󰈀"
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeMd
        color: root.activeColor
    }

    Text {
        anchors.centerIn: parent
        visible: root.netType !== "wifi" && root.netType !== "ethernet"
        text: "󰤮"
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeMd
        color: Theme.yellow
    }
}
