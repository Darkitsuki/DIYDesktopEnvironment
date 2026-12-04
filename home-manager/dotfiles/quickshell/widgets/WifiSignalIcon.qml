pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import ".."

Item {
    id: root

    property string netType: "wifi"
    property int signal: 0
    property bool rxActive: false
    property bool txActive: false
    property color activeColor: Theme.text
    property color inactiveColor: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.24)

    implicitWidth: 22
    implicitHeight: 16

    // -------------------------------------------------------------------------
    // Wi-Fi Concentric Arcs + Bottom Dot
    // -------------------------------------------------------------------------
    Shape {
        anchors.fill: parent
        visible: root.netType === "wifi"
        preferredRendererType: Shape.CurveRenderer

        // Outer arc (signal >= 75)
        ShapePath {
            fillColor: "transparent"
            strokeWidth: 1.7
            capStyle: ShapePath.RoundCap
            strokeColor: root.signal >= 75 ? root.activeColor : root.inactiveColor

            Behavior on strokeColor {
                CAnim { kind: "effectsFast" }
            }

            PathAngleArc {
                centerX: 8.5
                centerY: 13.5
                radiusX: 10.5
                radiusY: 10.5
                startAngle: -135
                sweepAngle: 90
            }
        }

        // Middle arc (signal >= 50)
        ShapePath {
            fillColor: "transparent"
            strokeWidth: 1.7
            capStyle: ShapePath.RoundCap
            strokeColor: root.signal >= 50 ? root.activeColor : root.inactiveColor

            Behavior on strokeColor {
                CAnim { kind: "effectsFast" }
            }

            PathAngleArc {
                centerX: 8.5
                centerY: 13.5
                radiusX: 7.2
                radiusY: 7.2
                startAngle: -135
                sweepAngle: 90
            }
        }

        // Inner arc (signal >= 25)
        ShapePath {
            fillColor: "transparent"
            strokeWidth: 1.7
            capStyle: ShapePath.RoundCap
            strokeColor: root.signal >= 25 ? root.activeColor : root.inactiveColor

            Behavior on strokeColor {
                CAnim { kind: "effectsFast" }
            }

            PathAngleArc {
                centerX: 8.5
                centerY: 13.5
                radiusX: 4.0
                radiusY: 4.0
                startAngle: -135
                sweepAngle: 90
            }
        }
    }

    Rectangle {
        visible: root.netType === "wifi"
        x: 8.5 - 1.3
        y: 13.5 - 1.3
        width: 2.6
        height: 2.6
        radius: 1.3
        color: root.signal > 0 ? root.activeColor : root.inactiveColor

        Behavior on color {
            CAnim { kind: "effectsFast" }
        }
    }

    // -------------------------------------------------------------------------
    // Rx (↓) Activity Arrow
    // -------------------------------------------------------------------------
    Shape {
        anchors.fill: parent
        visible: root.netType === "wifi"
        preferredRendererType: Shape.CurveRenderer
        opacity: root.rxActive ? 1.0 : 0.28

        Behavior on opacity {
            Anim { kind: "effectsFast" }
        }

        ShapePath {
            fillColor: "transparent"
            strokeWidth: 1.3
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            strokeColor: root.rxActive ? Theme.accent : root.activeColor

            Behavior on strokeColor {
                CAnim { kind: "effectsFast" }
            }

            PathMove { x: 15.0; y: 8.0 }
            PathLine { x: 15.0; y: 14.5 }
            PathMove { x: 13.2; y: 12.6 }
            PathLine { x: 15.0; y: 14.5 }
            PathLine { x: 16.8; y: 12.6 }
        }
    }

    // -------------------------------------------------------------------------
    // Tx (↑) Activity Arrow
    // -------------------------------------------------------------------------
    Shape {
        anchors.fill: parent
        visible: root.netType === "wifi"
        preferredRendererType: Shape.CurveRenderer
        opacity: root.txActive ? 1.0 : 0.28

        Behavior on opacity {
            Anim { kind: "effectsFast" }
        }

        ShapePath {
            fillColor: "transparent"
            strokeWidth: 1.3
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            strokeColor: root.txActive ? Theme.green : root.activeColor

            Behavior on strokeColor {
                CAnim { kind: "effectsFast" }
            }

            PathMove { x: 19.2; y: 14.5 }
            PathLine { x: 19.2; y: 8.0 }
            PathMove { x: 17.4; y: 9.9 }
            PathLine { x: 19.2; y: 8.0 }
            PathLine { x: 21.0; y: 9.9 }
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
