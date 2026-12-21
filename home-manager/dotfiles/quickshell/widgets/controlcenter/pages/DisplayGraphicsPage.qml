pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../.."
import "../../.."
import "../../../services"

Flickable {
    id: pageRoot

    required property var closeWindow

    contentWidth: width
    contentHeight: contentCol.implicitHeight + Theme.spaceMd * 2
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Component.onCompleted: DisplayService.active = true
    Component.onDestruction: DisplayService.active = false

    ColumnLayout {
        id: contentCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Theme.spaceMd
        spacing: Theme.spaceMd

        // ---------------------------------------------------------------------
        // 1. Connected Displays & HDR
        // ---------------------------------------------------------------------
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: monitorsCardCol.implicitHeight + Theme.spaceMd * 2
            radius: Theme.radiusMd
            color: Theme.surfaceTranslucent
            border.width: Theme.borderWidth
            border.color: Theme.glassBorder

            ColumnLayout {
                id: monitorsCardCol
                anchors.fill: parent
                anchors.margins: Theme.spaceMd
                spacing: Theme.spaceSm

                RowLayout {
                    Layout.fillWidth: true

                    Text {
                        Layout.fillWidth: true
                        text: "Connected Displays"
                        font.family: Theme.fontFamilySans
                        font.pixelSize: Theme.fontSizeLg
                        font.weight: Font.DemiBold
                        color: Theme.text
                    }

                    Rectangle {
                        implicitWidth: monRefreshLbl.implicitWidth + Theme.spaceMd * 2
                        implicitHeight: 28
                        radius: Theme.radiusMd
                        scale: monRefreshMouse.pressed ? Theme.pressScale : 1.0
                        color: monRefreshMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated
                        border.width: Theme.borderWidth
                        border.color: monRefreshMouse.containsMouse ? Theme.accent : Theme.glassBorder

                        Behavior on scale { Anim { kind: "spatialFast" } }

                        Text {
                            id: monRefreshLbl
                            anchors.centerIn: parent
                            text: "󰑐 Refresh"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSm
                            color: Theme.subtext1
                        }

                        MouseArea {
                            id: monRefreshMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: DisplayService.refresh()
                        }
                    }
                }

                Text {
                    visible: DisplayService.monitors.length === 0
                    text: "Detecting connected displays..."
                    font.family: Theme.fontFamilySans
                    font.pixelSize: Theme.fontSizeSm
                    color: Theme.subtext0
                }

                Repeater {
                    model: DisplayService.monitors

                    delegate: Rectangle {
                        id: monRow
                        required property var modelData
                        readonly property bool showHdrButton: DisplayService.hdrSupported
                            && monRow.modelData.isExternal
                            && !DisplayService.hdrDisconnected

                        Layout.fillWidth: true
                        implicitHeight: monRowInner.implicitHeight + Theme.spaceSm * 2
                        radius: Theme.radiusMd
                        color: monRow.modelData.focused
                            ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)
                            : Theme.surfaceElevated
                        border.width: Theme.borderWidth
                        border.color: monRow.modelData.focused
                            ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45)
                            : Theme.glassBorder

                        RowLayout {
                            id: monRowInner
                            anchors.fill: parent
                            anchors.margins: Theme.spaceSm
                            spacing: Theme.spaceSm

                            Text {
                                text: monRow.modelData.isExternal ? "󰍹" : "󰌢"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeLg
                                color: monRow.modelData.focused ? Theme.accent : Theme.subtext1
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2

                                RowLayout {
                                    spacing: Theme.spaceXs

                                    Text {
                                        text: monRow.modelData.name
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: Theme.fontSizeMd
                                        font.weight: Font.DemiBold
                                        color: Theme.text
                                    }

                                    Text {
                                        visible: monRow.modelData.focused
                                        text: "Focused"
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: Theme.fontSizeXs
                                        color: Theme.accent
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: monRow.modelData.width + "×" + monRow.modelData.height +
                                        " @ " + monRow.modelData.refreshRate + " Hz · Scale " +
                                        monRow.modelData.scale.toFixed(2)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.subtext0
                                }
                            }

                            Rectangle {
                                visible: monRow.showHdrButton
                                implicitWidth: hdrBtnLbl.implicitWidth + Theme.spaceMd * 2
                                implicitHeight: 28
                                radius: Theme.radiusMd
                                opacity: DisplayService.hdrBusy ? 0.6 : 1.0
                                scale: hdrBtnMouse.pressed ? Theme.pressScale : 1.0
                                color: DisplayService.hdrActive
                                    ? Theme.accent
                                    : (hdrBtnMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceTranslucent)
                                border.width: DisplayService.hdrActive ? 0 : Theme.borderWidth
                                border.color: Theme.glassBorder

                                Behavior on scale { Anim { kind: "spatialFast" } }
                                Behavior on color { CAnim { kind: "effectsFast" } }

                                Text {
                                    id: hdrBtnLbl
                                    anchors.centerIn: parent
                                    text: DisplayService.hdrActive ? "HDR: ON" : "HDR: OFF"
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeXs
                                    font.weight: Font.DemiBold
                                    color: DisplayService.hdrActive ? Theme.accentForeground : Theme.text
                                }

                                MouseArea {
                                    id: hdrBtnMouse
                                    anchors.fill: parent
                                    enabled: !DisplayService.hdrBusy
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: DisplayService.toggleHdr(monRow.modelData.name)
                                }
                            }
                        }
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // 2. Brightness (Built-in Backlight + Optional External DDC/CI)
        // ---------------------------------------------------------------------
        Rectangle {
            visible: DisplayService.backlightAvailable || DisplayService.ddcAvailable
            Layout.fillWidth: true
            implicitHeight: visible ? (brightCardCol.implicitHeight + Theme.spaceMd * 2) : 0
            radius: Theme.radiusMd
            color: Theme.surfaceTranslucent
            border.width: Theme.borderWidth
            border.color: Theme.glassBorder

            ColumnLayout {
                id: brightCardCol
                anchors.fill: parent
                anchors.margins: Theme.spaceMd
                spacing: Theme.spaceSm

                Text {
                    text: "Brightness"
                    font.family: Theme.fontFamilySans
                    font.pixelSize: Theme.fontSizeLg
                    font.weight: Font.DemiBold
                    color: Theme.text
                }

                // Built-in display backlight
                ColumnLayout {
                    visible: DisplayService.backlightAvailable
                    Layout.fillWidth: true
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            text: "󰃠 Built-in Display"
                            font.family: Theme.fontFamilySans
                            font.pixelSize: Theme.fontSizeMd
                            color: Theme.text
                        }
                        Text {
                            text: DisplayService.brightnessPercent + "%"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSm
                            color: Theme.accent
                        }
                    }

                    Item {
                        id: backlightSlider
                        Layout.fillWidth: true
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
                            radius: Theme.radiusPill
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

                // External DDC/CI brightness (only when ddcutil + external monitor present)
                ColumnLayout {
                    visible: DisplayService.ddcAvailable
                    Layout.fillWidth: true
                    spacing: 4

                    Rectangle {
                        visible: DisplayService.backlightAvailable
                        Layout.fillWidth: true
                        Layout.topMargin: Theme.spaceXs
                        Layout.bottomMargin: Theme.spaceXs
                        implicitHeight: 1
                        color: Theme.glassBorder
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Theme.spaceSm

                        Text {
                            Layout.fillWidth: true
                            text: "󰍹 External (" + (DisplayService.externalMonitorName.length > 0 ? DisplayService.externalMonitorName : "DDC/CI") + ")"
                            font.family: Theme.fontFamilySans
                            font.pixelSize: Theme.fontSizeMd
                            color: Theme.text
                        }

                        Text {
                            text: DisplayService.ddcBusy ? "Syncing..." : (DisplayService.externalBrightness + "%")
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSm
                            color: DisplayService.ddcBusy ? Theme.subtext0 : Theme.accent
                        }

                        Rectangle {
                            implicitWidth: ddcRefLbl.implicitWidth + Theme.spaceSm * 2
                            implicitHeight: 24
                            radius: Theme.radiusSm
                            opacity: DisplayService.ddcBusy ? 0.6 : 1.0
                            color: ddcRefMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated
                            border.width: Theme.borderWidth
                            border.color: Theme.glassBorder

                            Text {
                                id: ddcRefLbl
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
                    }

                    Item {
                        id: ddcSlider
                        Layout.fillWidth: true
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
                            radius: Theme.radiusPill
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
        }

        // ---------------------------------------------------------------------
        // 3. Hybrid Graphics Telemetry (Read-Only, D3cold-Safe Sysfs)
        // ---------------------------------------------------------------------
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: gpuCardCol.implicitHeight + Theme.spaceMd * 2
            radius: Theme.radiusMd
            color: Theme.surfaceTranslucent
            border.width: Theme.borderWidth
            border.color: Theme.glassBorder

            ColumnLayout {
                id: gpuCardCol
                anchors.fill: parent
                anchors.margins: Theme.spaceMd
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true

                    Text {
                        Layout.fillWidth: true
                        text: "Hybrid Graphics"
                        font.family: Theme.fontFamilySans
                        font.pixelSize: Theme.fontSizeLg
                        font.weight: Font.DemiBold
                        color: Theme.text
                    }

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
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: Font.DemiBold
                            color: parent.pillColor
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: "Read-only PCI sysfs runtime_status telemetry (zero dGPU wakeup; nvidia-smi is never invoked)."
                    font.family: Theme.fontFamilySans
                    font.pixelSize: Theme.fontSizeXs
                    color: Theme.subtext0
                }
            }
        }
    }
}
