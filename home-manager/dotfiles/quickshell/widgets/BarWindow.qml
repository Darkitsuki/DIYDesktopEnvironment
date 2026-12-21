pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import ".."
import "../services"

PanelWindow {
    id: root

    required property var modelData

    screen: modelData
    implicitHeight: Theme.barHeight
    color: "transparent"

    WlrLayershell.namespace: "quickshell-bar"

    BarPopoutHost {
        id: barPopout
        modelData: root.modelData
        barWindow: root
    }

    WorkspacePopout {
        id: workspacePopout
        modelData: root.modelData
        barWindow: root
    }

    anchors {
        top: true
        left: true
        right: true
    }

    margins {
        top: Theme.barMargin
        left: 10
        right: 10
    }

    Rectangle {
        id: barPill
        anchors.fill: parent
        color: "transparent"
        border.width: 0
        border.color: "transparent"
        radius: Theme.radiusLg

        RowLayout {
            anchors.fill: parent
            anchors.topMargin: 0
            anchors.bottomMargin: 0
            anchors.leftMargin: 0
            anchors.rightMargin: 0
            spacing: Theme.spaceSm

            RowLayout {
                id: leftZone
                Layout.alignment: Qt.AlignVCenter | Qt.AlignLeft
                spacing: Theme.spaceSm

                Rectangle {
                    id: startButton
                    implicitWidth: 36
                    implicitHeight: Theme.pillHeight
                    radius: Theme.radiusLg
                    scale: startMouse.pressed ? Theme.pressScale : 1.0
                    color: startMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceTranslucent
                    border.width: Theme.borderWidth
                    border.color: startMouse.containsMouse ? Theme.accent : Theme.glassBorder

                    Behavior on scale {
                        Anim { kind: "spatialFast" }
                    }
                    Behavior on color {
                        CAnim { kind: "effects" }
                    }
                    Behavior on border.color {
                        CAnim { kind: "effects" }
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
                    visible: ShellConfig.showWorkspaces
                    screenName: root.modelData ? root.modelData.name : ""
                    wsPopout: workspacePopout
                }
            }

            Item {
                Layout.fillWidth: true
            }

            RowLayout {
                id: rightZone
                Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                spacing: Theme.spaceSm

                StatusCluster {
                    parentWindow: root
                    popoutHost: barPopout
                }

                ClockWidget {
                    visible: ShellConfig.showClock
                    popoutHost: barPopout
                }
            }
        }

        LazyLoader {
            id: mediaIslandLoader
            active: ShellConfig.showMpris

            MprisWidget {
                modelData: root.modelData
            }
        }
    }
}
