pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import ".."

Item {
    id: root

    property string netType: "wifi"
    property int signal: 0
    property bool hotspotActive: false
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
                centerY: 9.8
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
                centerY: 9.8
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
        y: 9.8 - 1.3
        width: 2.6
        height: 2.6
        radius: 1.3
        color: root.signal > 0 ? root.activeColor : root.inactiveColor

        Behavior on color {
            CAnim { kind: "effectsFast" }
        }
    }

    // -------------------------------------------------------------------------
    // Hotspot / Ethernet / Disconnected Fallbacks
    // -------------------------------------------------------------------------
    Text {
        anchors.centerIn: parent
        visible: root.netType === "hotspot"
        text: "󰀃"
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeMd
        color: Theme.accent
    }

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
        visible: root.netType !== "wifi" && root.netType !== "ethernet" && root.netType !== "hotspot"
        text: "󰤮"
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeMd
        color: Theme.yellow
    }

    // Concurrent Hotspot Active Badge (when Wi-Fi or Ethernet is also active)
    Rectangle {
        visible: root.hotspotActive && root.netType !== "hotspot"
        width: 5
        height: 5
        radius: 2.5
        anchors.top: parent.top
        anchors.right: parent.right
        color: Theme.accent
    }
}
