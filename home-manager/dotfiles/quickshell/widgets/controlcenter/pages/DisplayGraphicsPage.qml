pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../.."
import "../../../services"
import "../components"

Flickable {
    id: pageRoot

    required property var closeWindow

    readonly property int sidePad: pageRoot.width < 680 ? 16 : (pageRoot.width >= 1060 ? 32 : 24)

    contentWidth: width
    contentHeight: contentCol.implicitHeight + pageRoot.sidePad * 2
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Component.onCompleted: DisplayService.active = true
    Component.onDestruction: DisplayService.active = false

    ColumnLayout {
        id: contentCol
        width: Math.min(pageRoot.width - pageRoot.sidePad * 2, pageRoot.width >= 940 ? 860 : 720)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: pageRoot.sidePad
        spacing: 24

        // ---------------------------------------------------------------------
        // 1. Connected Displays & HDR
        // ---------------------------------------------------------------------
        PrefGroup {
            title: "Connected Displays"
            description: "Active Hyprland monitors and optional external HDR mode."

            headerAction: [
                Rectangle {
                    implicitWidth: monRefLbl.implicitWidth + 18
                    implicitHeight: 26
                    radius: 8
                    color: monRefMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated
                    border.width: Theme.borderWidth
                    border.color: Theme.glassBorder

                    Text {
                        id: monRefLbl
                        anchors.centerIn: parent
                        text: "󰑐 Refresh"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.subtext1
                    }

                    MouseArea {
                        id: monRefMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: DisplayService.refresh()
                    }
                }
            ]

            PrefRow {
                visible: DisplayService.monitors.length === 0
                title: "Detecting connected displays..."
                titleColor: Theme.subtext0
            }

            Repeater {
                model: DisplayService.monitors

                delegate: PrefRow {
                    id: monRow
                    required property var modelData
                    required property int index
                    readonly property bool showHdrSwitch: DisplayService.hdrSupported
                        && monRow.modelData.isExternal
                        && !DisplayService.hdrDisconnected

                    showDivider: monRow.index > 0
                    highlighted: monRow.modelData.focused
                    icon: monRow.modelData.isExternal ? "󰍹" : "󰌢"
                    title: monRow.modelData.name + (monRow.modelData.focused ? " · Focused" : "")
                    subtitle: monRow.modelData.width + "×" + monRow.modelData.height +
                        " @ " + monRow.modelData.refreshRate + " Hz · Scale " +
                        monRow.modelData.scale.toFixed(2)

                    Text {
                        visible: monRow.showHdrSwitch
                        text: DisplayService.hdrActive ? "HDR" : "SDR"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        color: DisplayService.hdrActive ? Theme.accent : Theme.subtext0
                    }

                    PrefSwitch {
                        visible: monRow.showHdrSwitch
                        checked: DisplayService.hdrActive
                        busy: DisplayService.hdrBusy
                        onToggled: DisplayService.toggleHdr(monRow.modelData.name)
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // 2. Brightness Group
        // ---------------------------------------------------------------------
        PrefGroup {
            visible: DisplayService.backlightAvailable || DisplayService.ddcAvailable
            title: "Brightness"
            description: "Built-in panel backlight and optional external DDC/CI monitor control."

            PrefRow {
                visible: DisplayService.backlightAvailable
                icon: "󰃠"
                iconColor: Theme.accent
                title: "Built-in Display"
                subtitle: DisplayService.brightnessPercent + "%"

                Item {
                    id: backlightSlider
                    implicitWidth: 200
                    implicitHeight: 24
                    readonly property real norm: Math.max(0, Math.min(1, DisplayService.brightnessPercent / 100.0))

                    function applyX(px) {
                        const ratio = Math.max(0, Math.min(1, px / Math.max(1, width)));
                        DisplayService.setBacklight(Math.max(1, Math.round(ratio * 100)));
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: 6
                        radius: Theme.radiusPill
                        color: Theme.surface1

                        Rectangle {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: Math.max(6, parent.width * backlightSlider.norm)
                            radius: Theme.radiusPill
                            color: Theme.accent
                        }
                    }

                    Rectangle {
                        width: 16
                        height: 16
                        radius: 8
                        anchors.verticalCenter: parent.verticalCenter
                        x: Math.max(0, Math.min(parent.width - width, backlightSlider.norm * (parent.width - width)))
                        color: Theme.text
                        border.width: 2
                        border.color: Theme.accent
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onPressed: function(mouse) { backlightSlider.applyX(mouse.x); }
                        onPositionChanged: function(mouse) {
                            if (pressed)
                                backlightSlider.applyX(mouse.x);
                        }
                    }
                }
            }

            PrefRow {
                visible: DisplayService.ddcAvailable
                showDivider: DisplayService.backlightAvailable
                icon: "󰍹"
                iconColor: Theme.accent
                title: "External (" + (DisplayService.externalMonitorName.length > 0 ? DisplayService.externalMonitorName : "DDC/CI") + ")"
                subtitle: DisplayService.ddcBusy ? "Syncing via DDC/CI..." : (DisplayService.externalBrightness + "%")

                Rectangle {
                    implicitWidth: 28
                    implicitHeight: 28
                    radius: 8
                    opacity: DisplayService.ddcBusy ? 0.6 : 1.0
                    color: ddcRefMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated
                    border.width: Theme.borderWidth
                    border.color: Theme.glassBorder

                    Text {
                        anchors.centerIn: parent
                        text: "󰑐"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSm
                        color: Theme.subtext1
                    }

                    MouseArea {
                        id: ddcRefMouse
                        anchors.fill: parent
                        enabled: !DisplayService.ddcBusy
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: DisplayService.refreshDdc()
                    }
                }

                Item {
                    id: ddcSlider
                    implicitWidth: 164
                    implicitHeight: 24
                    readonly property real norm: Math.max(0, Math.min(1, DisplayService.externalBrightness / 100.0))

                    function applyX(px) {
                        const ratio = Math.max(0, Math.min(1, px / Math.max(1, width)));
                        DisplayService.setExternalBrightness(Math.round(ratio * 100));
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: 6
                        radius: Theme.radiusPill
                        color: Theme.surface1

                        Rectangle {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: Math.max(6, parent.width * ddcSlider.norm)
                            radius: Theme.radiusPill
                            color: Theme.accent
                        }
                    }

                    Rectangle {
                        width: 16
                        height: 16
                        radius: 8
                        anchors.verticalCenter: parent.verticalCenter
                        x: Math.max(0, Math.min(parent.width - width, ddcSlider.norm * (parent.width - width)))
                        color: Theme.text
                        border.width: 2
                        border.color: Theme.accent
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onPressed: function(mouse) { ddcSlider.applyX(mouse.x); }
                        onPositionChanged: function(mouse) {
                            if (pressed)
                                ddcSlider.applyX(mouse.x);
                        }
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // 3. Hybrid Graphics Telemetry (Read-Only, D3cold-Safe Sysfs)
        // ---------------------------------------------------------------------
        PrefGroup {
            title: "Hybrid Graphics"
            description: "Read-only PCI sysfs runtime_status telemetry (zero dGPU wakeup; nvidia-smi is never invoked)."

            PrefRow {
                icon: "󰢮"
                iconColor: DisplayService.dgpuStatus === "suspended" ? Theme.green : Theme.yellow
                title: "Discrete GPU Power State"
                subtitle: "Dynamic PCI sysfs discovery"

                Rectangle {
                    readonly property bool isSuspended: DisplayService.dgpuStatus === "suspended"
                    readonly property bool isActive: DisplayService.dgpuStatus === "active"
                    readonly property color pillColor: isSuspended ? Theme.green : (isActive ? Theme.yellow : Theme.overlay1)

                    implicitWidth: gpuPillText.implicitWidth + 16
                    implicitHeight: 24
                    radius: Theme.radiusPill
                    color: Qt.rgba(pillColor.r, pillColor.g, pillColor.b, 0.16)
                    border.width: 1
                    border.color: Qt.rgba(pillColor.r, pillColor.g, pillColor.b, 0.45)

                    Text {
                        id: gpuPillText
                        anchors.centerIn: parent
                        text: {
                            if (!DisplayService.dgpuPresent)
                                return "No dGPU Detected";
                            if (DisplayService.dgpuStatus === "suspended")
                                return "Suspended (D3cold)";
                            if (DisplayService.dgpuStatus === "active")
                                return "Active";
                            return DisplayService.dgpuStatus;
                        }
                        font.family: Theme.fontFamilySans
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        color: parent.pillColor
                    }
                }
            }
        }
    }
}
