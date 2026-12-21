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

    Component.onCompleted: {
        ThemeHyprService.refreshHyprOptions();
        if (EnvConfig.hasRcloneSync)
            ThemeHyprService.refreshRcloneStatus();
    }

    ColumnLayout {
        id: contentCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Theme.spaceMd
        spacing: Theme.spaceMd

        // ---------------------------------------------------------------------
        // 1. Live Compositor Controls
        // ---------------------------------------------------------------------
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: hyprCardCol.implicitHeight + Theme.spaceMd * 2
            radius: Theme.radiusMd
            color: Theme.surfaceTranslucent
            border.width: Theme.borderWidth
            border.color: Theme.glassBorder

            ColumnLayout {
                id: hyprCardCol
                anchors.fill: parent
                anchors.margins: Theme.spaceMd
                spacing: Theme.spaceSm

                RowLayout {
                    Layout.fillWidth: true

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            text: "Live Compositor Controls"
                            font.family: Theme.fontFamilySans
                            font.pixelSize: Theme.fontSizeLg
                            font.weight: Font.DemiBold
                            color: Theme.text
                        }

                        Text {
                            text: "Changes apply live to the current Hyprland session."
                            font.family: Theme.fontFamilySans
                            font.pixelSize: Theme.fontSizeSm
                            color: Theme.subtext0
                        }
                    }

                    Rectangle {
                        id: refreshBtn
                        implicitWidth: refreshLabel.implicitWidth + Theme.spaceMd * 2
                        implicitHeight: 28
                        radius: Theme.radiusMd
                        scale: refreshMouse.pressed ? Theme.pressScale : 1.0
                        color: refreshMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated
                        border.width: Theme.borderWidth
                        border.color: refreshMouse.containsMouse ? Theme.accent : Theme.glassBorder

                        Behavior on scale { Anim { kind: "spatialFast" } }
                        Behavior on color { CAnim { kind: "effectsFast" } }

                        Text {
                            id: refreshLabel
                            anchors.centerIn: parent
                            text: "󰑐 Refresh"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSm
                            color: Theme.subtext1
                        }

                        MouseArea {
                            id: refreshMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: ThemeHyprService.refreshHyprOptions()
                        }
                    }
                }

                // Inner Gaps (0 - 24)
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            text: "Inner Gaps (general:gaps_in)"
                            font.family: Theme.fontFamilySans
                            font.pixelSize: Theme.fontSizeMd
                            color: Theme.text
                        }
                        Text {
                            text: ThemeHyprService.gapsIn + " px"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSm
                            color: Theme.accent
                        }
                    }

                    Item {
                        id: gapsSlider
                        Layout.fillWidth: true
                        implicitHeight: 24
                        readonly property real norm: Math.max(0, Math.min(1, ThemeHyprService.gapsIn / 24.0))

                        function applyX(px) {
                            const ratio = Math.max(0, Math.min(1, px / Math.max(1, width)));
                            ThemeHyprService.setGapsIn(Math.round(ratio * 24));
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
                                width: Math.max(6, parent.width * gapsSlider.norm)
                                radius: Theme.radiusPill
                                color: Theme.accent
                            }
                        }

                        Rectangle {
                            width: 16
                            height: 16
                            radius: Theme.radiusPill
                            anchors.verticalCenter: parent.verticalCenter
                            x: Math.max(0, Math.min(parent.width - width, gapsSlider.norm * (parent.width - width)))
                            color: Theme.text
                            border.width: 2
                            border.color: Theme.accent
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onPressed: function(mouse) { gapsSlider.applyX(mouse.x); }
                            onPositionChanged: function(mouse) {
                                if (pressed)
                                    gapsSlider.applyX(mouse.x);
                            }
                        }
                    }
                }

                // Corner Rounding (0 - 28)
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            text: "Corner Rounding (decoration:rounding)"
                            font.family: Theme.fontFamilySans
                            font.pixelSize: Theme.fontSizeMd
                            color: Theme.text
                        }
                        Text {
                            text: ThemeHyprService.rounding + " px"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSm
                            color: Theme.accent
                        }
                    }

                    Item {
                        id: roundingSlider
                        Layout.fillWidth: true
                        implicitHeight: 24
                        readonly property real norm: Math.max(0, Math.min(1, ThemeHyprService.rounding / 28.0))

                        function applyX(px) {
                            const ratio = Math.max(0, Math.min(1, px / Math.max(1, width)));
                            ThemeHyprService.setRounding(Math.round(ratio * 28));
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
                                width: Math.max(6, parent.width * roundingSlider.norm)
                                radius: Theme.radiusPill
                                color: Theme.accent
                            }
                        }

                        Rectangle {
                            width: 16
                            height: 16
                            radius: Theme.radiusPill
                            anchors.verticalCenter: parent.verticalCenter
                            x: Math.max(0, Math.min(parent.width - width, roundingSlider.norm * (parent.width - width)))
                            color: Theme.text
                            border.width: 2
                            border.color: Theme.accent
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onPressed: function(mouse) { roundingSlider.applyX(mouse.x); }
                            onPositionChanged: function(mouse) {
                                if (pressed)
                                    roundingSlider.applyX(mouse.x);
                            }
                        }
                    }
                }

                // Inactive Opacity (0.50 - 1.00)
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            text: "Inactive Window Opacity"
                            font.family: Theme.fontFamilySans
                            font.pixelSize: Theme.fontSizeMd
                            color: Theme.text
                        }
                        Text {
                            text: Math.round(ThemeHyprService.inactiveOpacity * 100) + "%"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSm
                            color: Theme.accent
                        }
                    }

                    Item {
                        id: inactiveOpacitySlider
                        Layout.fillWidth: true
                        implicitHeight: 24
                        readonly property real minVal: 0.50
                        readonly property real maxVal: 1.00
                        readonly property real norm: Math.max(0, Math.min(1, (ThemeHyprService.inactiveOpacity - minVal) / (maxVal - minVal)))

                        function applyX(px) {
                            const ratio = Math.max(0, Math.min(1, px / Math.max(1, width)));
                            ThemeHyprService.setInactiveOpacity(minVal + ratio * (maxVal - minVal));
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
                                width: Math.max(6, parent.width * inactiveOpacitySlider.norm)
                                radius: Theme.radiusPill
                                color: Theme.accent
                            }
                        }

                        Rectangle {
                            width: 16
                            height: 16
                            radius: Theme.radiusPill
                            anchors.verticalCenter: parent.verticalCenter
                            x: Math.max(0, Math.min(parent.width - width, inactiveOpacitySlider.norm * (parent.width - width)))
                            color: Theme.text
                            border.width: 2
                            border.color: Theme.accent
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onPressed: function(mouse) { inactiveOpacitySlider.applyX(mouse.x); }
                            onPositionChanged: function(mouse) {
                                if (pressed)
                                    inactiveOpacitySlider.applyX(mouse.x);
                            }
                        }
                    }
                }

                // Blur Toggle
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 42
                    radius: Theme.radiusMd
                    scale: blurMouse.pressed ? Theme.pressScale : 1.0
                    color: blurMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated
                    border.width: Theme.borderWidth
                    border.color: ThemeHyprService.blurEnabled
                        ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35)
                        : Theme.glassBorder

                    Behavior on scale { Anim { kind: "spatialFast" } }
                    Behavior on color { CAnim { kind: "effectsFast" } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Theme.spaceMd
                        anchors.rightMargin: Theme.spaceMd

                        Text {
                            Layout.fillWidth: true
                            text: "Compositor Blur (decoration:blur:enabled)"
                            font.family: Theme.fontFamilySans
                            font.pixelSize: Theme.fontSizeMd
                            color: Theme.text
                        }

                        Rectangle {
                            implicitWidth: 38
                            implicitHeight: 20
                            radius: Theme.radiusPill
                            color: ThemeHyprService.blurEnabled ? Theme.accent : Theme.surface1

                            Behavior on color { CAnim { kind: "effectsFast" } }

                            Rectangle {
                                width: 16
                                height: 16
                                radius: Theme.radiusPill
                                y: 2
                                x: ThemeHyprService.blurEnabled ? 20 : 2
                                color: ThemeHyprService.blurEnabled ? Theme.accentForeground : Theme.subtext1

                                Behavior on x { Anim { kind: "spatialFast" } }
                            }
                        }
                    }

                    MouseArea {
                        id: blurMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ThemeHyprService.setBlurEnabled(!ThemeHyprService.blurEnabled)
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // 2. Optional Advanced Hyprland Settings (HyprMod)
        // ---------------------------------------------------------------------
        Rectangle {
            visible: EnvConfig.hasHyprmod
            Layout.fillWidth: true
            implicitHeight: visible ? (hyprmodCol.implicitHeight + Theme.spaceMd * 2) : 0
            radius: Theme.radiusMd
            color: Theme.surfaceTranslucent
            border.width: Theme.borderWidth
            border.color: Theme.glassBorder

            RowLayout {
                id: hyprmodCol
                anchors.fill: parent
                anchors.margins: Theme.spaceMd
                spacing: Theme.spaceMd

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: "Advanced Hyprland Settings (HyprMod)"
                        font.family: Theme.fontFamilySans
                        font.pixelSize: Theme.fontSizeLg
                        font.weight: Font.DemiBold
                        color: Theme.text
                    }

                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        text: "Launch HyprMod to edit persistent hyprland-gui.lua overrides."
                        font.family: Theme.fontFamilySans
                        font.pixelSize: Theme.fontSizeSm
                        color: Theme.subtext0
                    }
                }

                Rectangle {
                    id: hyprmodBtn
                    implicitWidth: hyprmodBtnText.implicitWidth + Theme.spaceLg * 2
                    implicitHeight: 34
                    radius: Theme.radiusMd
                    scale: hyprmodMouse.pressed ? Theme.pressScale : 1.0
                    color: hyprmodMouse.containsMouse ? Theme.accentActive : Theme.accent

                    Behavior on scale { Anim { kind: "spatialFast" } }
                    Behavior on color { CAnim { kind: "effectsFast" } }

                    Text {
                        id: hyprmodBtnText
                        anchors.centerIn: parent
                        text: "Launch HyprMod"
                        font.family: Theme.fontFamilySans
                        font.pixelSize: Theme.fontSizeSm
                        font.weight: Font.DemiBold
                        color: Theme.accentForeground
                    }

                    MouseArea {
                        id: hyprmodMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            ThemeHyprService.launchHyprmod();
                            pageRoot.closeWindow();
                        }
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // 3. Optional Cloud Config Sync (rclone-config-sync.service)
        // ---------------------------------------------------------------------
        Rectangle {
            visible: EnvConfig.hasRcloneSync
            Layout.fillWidth: true
            implicitHeight: visible ? (rcloneRow.implicitHeight + Theme.spaceMd * 2) : 0
            radius: Theme.radiusMd
            color: Theme.surfaceTranslucent
            border.width: Theme.borderWidth
            border.color: Theme.glassBorder

            RowLayout {
                id: rcloneRow
                anchors.fill: parent
                anchors.margins: Theme.spaceMd
                spacing: Theme.spaceMd

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: "Cloud Config Sync"
                        font.family: Theme.fontFamilySans
                        font.pixelSize: Theme.fontSizeLg
                        font.weight: Font.DemiBold
                        color: Theme.text
                    }

                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        text: ThemeHyprService.rcloneLastRun.length > 0
                            ? (ThemeHyprService.rcloneStatus + " · Last run: " + ThemeHyprService.rcloneLastRun)
                            : ThemeHyprService.rcloneStatus
                        font.family: Theme.fontFamilySans
                        font.pixelSize: Theme.fontSizeSm
                        color: Theme.subtext0
                    }
                }

                Rectangle {
                    id: syncBtn
                    implicitWidth: syncBtnText.implicitWidth + Theme.spaceLg * 2
                    implicitHeight: 34
                    radius: Theme.radiusMd
                    opacity: ThemeHyprService.rcloneSyncing ? 0.6 : 1.0
                    scale: syncMouse.pressed ? Theme.pressScale : 1.0
                    color: syncMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated
                    border.width: Theme.borderWidth
                    border.color: syncMouse.containsMouse ? Theme.accent : Theme.glassBorder

                    Behavior on scale { Anim { kind: "spatialFast" } }
                    Behavior on color { CAnim { kind: "effectsFast" } }

                    Text {
                        id: syncBtnText
                        anchors.centerIn: parent
                        text: ThemeHyprService.rcloneSyncing ? "Syncing..." : "Sync Now"
                        font.family: Theme.fontFamilySans
                        font.pixelSize: Theme.fontSizeSm
                        font.weight: Font.Medium
                        color: Theme.text
                    }

                    MouseArea {
                        id: syncMouse
                        anchors.fill: parent
                        enabled: !ThemeHyprService.rcloneSyncing
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ThemeHyprService.triggerRcloneSync()
                    }
                }
            }
        }
    }
}
