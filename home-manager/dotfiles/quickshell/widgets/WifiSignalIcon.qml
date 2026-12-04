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

    implicitWidth: 24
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
            strokeWidth: 1.55
            capStyle: ShapePath.RoundCap
            strokeColor: root.signal >= 75 ? root.activeColor : root.inactiveColor

            Behavior on strokeColor {
                CAnim { kind: "effectsFast" }
            }

            PathAngleArc {
                centerX: 8.0
                centerY: 12.2
                radiusX: 9.0
                radiusY: 9.0
                startAngle: -135
                sweepAngle: 90
            }
        }

        // Middle arc (signal >= 50)
        ShapePath {
            fillColor: "transparent"
            strokeWidth: 1.55
            capStyle: ShapePath.RoundCap
            strokeColor: root.signal >= 50 ? root.activeColor : root.inactiveColor

            Behavior on strokeColor {
                CAnim { kind: "effectsFast" }
            }

            PathAngleArc {
                centerX: 8.0
                centerY: 12.2
                radiusX: 6.2
                radiusY: 6.2
                startAngle: -135
                sweepAngle: 90
            }
        }

        // Inner arc (signal >= 25)
        ShapePath {
            fillColor: "transparent"
            strokeWidth: 1.55
            capStyle: ShapePath.RoundCap
            strokeColor: root.signal >= 25 ? root.activeColor : root.inactiveColor

            Behavior on strokeColor {
                CAnim { kind: "effectsFast" }
            }

            PathAngleArc {
                centerX: 8.0
                centerY: 12.2
                radiusX: 3.5
                radiusY: 3.5
                startAngle: -135
                sweepAngle: 90
            }
        }
    }

    Rectangle {
        visible: root.netType === "wifi"
        x: 8.0 - 1.2
        y: 12.2 - 1.2
        width: 2.4
        height: 2.4
        radius: 1.2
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
            strokeWidth: 1.25
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            strokeColor: root.rxActive ? Theme.accent : root.activeColor

            Behavior on strokeColor {
                CAnim { kind: "effectsFast" }
            }

            PathMove { x: 17.0; y: 7.5 }
            PathLine { x: 17.0; y: 14.0 }
            PathMove { x: 15.2; y: 12.1 }
            PathLine { x: 17.0; y: 14.0 }
            PathLine { x: 18.8; y: 12.1 }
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
            strokeWidth: 1.25
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            strokeColor: root.txActive ? Theme.green : root.activeColor

            Behavior on strokeColor {
                CAnim { kind: "effectsFast" }
            }

            PathMove { x: 21.2; y: 14.0 }
            PathLine { x: 21.2; y: 7.5 }
            PathMove { x: 19.4; y: 9.4 }
            PathLine { x: 21.2; y: 7.5 }
            PathLine { x: 23.0; y: 9.4 }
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
