pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import ".."

PanelWindow {
    id: root

    required property var modelData

    screen: modelData
    implicitHeight: Theme.barHeight
    color: "transparent"

    WlrLayershell.namespace: "quickshell-bar"

    anchors {
        top: true
        left: true
        right: true
    }

    margins {
        top: 0
        left: 0
        right: 0
    }

    Rectangle {
        id: barPill
        anchors.fill: parent
        color: Theme.taskbarBg
        border.width: 0
        border.color: "transparent"
        radius: 0

        Rectangle {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: 1
            color: Theme.glassBorder
            z: 2
        }

        RowLayout {
            anchors.fill: parent
            anchors.topMargin: 0
            anchors.bottomMargin: 0
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            spacing: Theme.spaceSm

            RowLayout {
                id: leftZone
                Layout.alignment: Qt.AlignVCenter | Qt.AlignLeft
                spacing: Theme.spaceXs

                Rectangle {
                    id: startButton
                    implicitWidth: 34
                    implicitHeight: Theme.pillHeight
                    radius: Theme.radiusSm
                    scale: startMouse.pressed ? Theme.pressScale : 1.0
                    color: startMouse.containsMouse ? Theme.surfaceHover : "transparent"

                    Behavior on scale {
                        Anim { kind: "spatialFast" }
                    }
                    Behavior on color {
                        CAnim { kind: "effectsFast" }
                    }

                    Text {
                        anchors.centerIn: parent
                        text: "󰣇"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeLg
                        color: Theme.accent
                    }

                    MouseArea {
                        id: startMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: function(mouse) {
                            if (mouse.button === Qt.LeftButton)
                                Quickshell.execDetached(["quickshell", "ipc", "call", "launcher", "openApps"]);
                            else if (mouse.button === Qt.RightButton)
                                Quickshell.execDetached(["quickshell", "ipc", "call", "launcher", "openClipboard"]);
                        }
                    }
                }

                WorkspacesWidget {
                    screenName: root.modelData ? root.modelData.name : ""
                }
            }

            Item {
                Layout.fillWidth: true
            }

            RowLayout {
                id: centerZone
                Layout.alignment: Qt.AlignVCenter | Qt.AlignHCenter
                spacing: Theme.spaceSm

                MprisWidget {}
            }

            Item {
                Layout.fillWidth: true
            }

            RowLayout {
                id: rightZone
                Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                spacing: Theme.spaceXs

                StatusCluster {
                    parentWindow: root
                }

                ClockWidget {}
            }
        }
    }
}
