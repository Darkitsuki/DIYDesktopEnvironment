pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../.."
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

    Component.onCompleted: {
        ThemeHyprService.refreshHyprOptions();
        if (EnvConfig.hasRcloneSync)
            ThemeHyprService.refreshRcloneStatus();
    }

    Connections {
        target: StateOverrides
        function onOverridesReset() {
            ThemeHyprService.refreshHyprOptions();
        }
    }

    ColumnLayout {
        id: contentCol
        width: Math.min(pageRoot.width - pageRoot.sidePad * 2, pageRoot.width >= 940 ? 860 : 720)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: pageRoot.sidePad
        spacing: 24

        // ---------------------------------------------------------------------
        // 1. Gaps & Borders (HyprMod General Style Steppers)
        // ---------------------------------------------------------------------
        PrefGroup {
            title: "Gaps & Borders"
            description: "Changes apply live to the current Hyprland session."

            headerAction: [
                Rectangle {
                    implicitWidth: refLbl.implicitWidth + 18
                    implicitHeight: 26
                    radius: 8
                    color: refMouse.containsMouse
                        ? Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.72)
                        : Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.48)
                    border.width: 0
                    border.color: Theme.glassBorder

                    Behavior on color { CAnim { kind: "effectsFast" } }

                    Text {
                        id: refLbl
                        anchors.centerIn: parent
                        text: "󰑐 Refresh"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeXs
                        color: refMouse.containsMouse ? Theme.text : Theme.subtext1
                    }

                    MouseArea {
                        id: refMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ThemeHyprService.refreshHyprOptions()
                    }
                }
            ]

            PrefRow {
                title: "Inner Gaps"
                helperText: "Gaps between tiled windows (general:gaps_in)"

                PrefStepper {
                    value: ThemeHyprService.gapsIn
                    from: 0
                    to: 24
                    step: 1
                    suffix: " px"
                    onValueModified: function(newVal) { ThemeHyprService.setGapsIn(newVal); }
                }
            }

            PrefRow {
                showDivider: true
                title: "Corner Rounding"
                helperText: "Window corner radius (decoration:rounding)"

                PrefStepper {
                    value: ThemeHyprService.rounding
                    from: 0
                    to: 28
                    step: 1
                    suffix: " px"
                    onValueModified: function(newVal) { ThemeHyprService.setRounding(newVal); }
                }
            }
        }

        // ---------------------------------------------------------------------
        // 2. Window Effects
        // ---------------------------------------------------------------------
        PrefGroup {
            title: "Window Effects"
            description: "Compositor translucency and background blur."

            PrefRow {
                title: "Inactive Window Opacity"
                helperText: "Opacity of unfocused windows (decoration:inactive_opacity)"

                PrefStepper {
                    value: ThemeHyprService.inactiveOpacity
                    from: 0.50
                    to: 1.00
                    step: 0.05
                    decimals: 2
                    onValueModified: function(newVal) { ThemeHyprService.setInactiveOpacity(newVal); }
                }
            }

            PrefRow {
                showDivider: true
                title: "Compositor Blur"
                helperText: "Enable Kawase blur behind transparent surfaces (decoration:blur:enabled)"

                PrefSwitch {
                    checked: ThemeHyprService.blurEnabled
                    onToggled: ThemeHyprService.setBlurEnabled(!ThemeHyprService.blurEnabled)
                }
            }
        }

        // ---------------------------------------------------------------------
        // 3. Control Center Overrides (Reset to Defaults)
        // ---------------------------------------------------------------------
        PrefGroup {
            title: "Control Center Overrides"
            description: "Saved live adjustments persist across reboots in XDG state without modifying tracked dotfiles."

            PrefRow {
                icon: "󰁯"
                iconColor: StateOverrides.hasOverrides ? Theme.accent : Theme.subtext0
                title: "Reset Control Center Overrides"
                subtitle: StateOverrides.hasOverrides
                    ? (StateOverrides.overrideCount + (StateOverrides.overrideCount === 1 ? " active override" : " active overrides") + " · Clears saved state and reloads hyprland.lua defaults")
                    : "No saved overrides · Currently using hyprland.lua defaults"

                Rectangle {
                    implicitWidth: resetBtnText.implicitWidth + 24
                    implicitHeight: 30
                    radius: 8
                    opacity: StateOverrides.hasOverrides ? 1.0 : 0.45
                    scale: (StateOverrides.hasOverrides && resetMouse.pressed) ? Theme.pressScale : 1.0
                    color: (StateOverrides.hasOverrides && resetMouse.containsMouse)
                        ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.24)
                        : Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.48)
                    border.width: 0
                    border.color: (StateOverrides.hasOverrides && resetMouse.containsMouse)
                        ? Theme.red
                        : Theme.glassBorder

                    Behavior on scale { Anim { kind: "spatialFast" } }
                    Behavior on color { CAnim { kind: "effectsFast" } }
                    Behavior on border.color { CAnim { kind: "effectsFast" } }

                    Text {
                        id: resetBtnText
                        anchors.centerIn: parent
                        text: "Reset to Defaults"
                        font.family: Theme.fontFamilySans
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: (StateOverrides.hasOverrides && resetMouse.containsMouse) ? Theme.red : Theme.text
                    }

                    MouseArea {
                        id: resetMouse
                        anchors.fill: parent
                        enabled: StateOverrides.hasOverrides
                        hoverEnabled: true
                        cursorShape: StateOverrides.hasOverrides ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: StateOverrides.clearAll()
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // 4. HyprMod & Cloud Sync (Optional)
        // ---------------------------------------------------------------------
        PrefGroup {
            visible: EnvConfig.hasHyprmod || EnvConfig.hasRcloneSync
            title: "HyprMod & Cloud Sync"
            description: "Persistent Hyprland GUI editor and Google Drive configuration backup."

            PrefRow {
                visible: EnvConfig.hasHyprmod
                icon: "󰒓"
                iconColor: Theme.accent
                title: "Advanced Hyprland Settings (HyprMod)"
                helperText: "Launch HyprMod to edit persistent hyprland-gui.lua overrides"
                clickable: true
                onClicked: {
                    ThemeHyprService.launchHyprmod();
                    pageRoot.closeWindow();
                }
            }

            PrefRow {
                visible: EnvConfig.hasRcloneSync
                showDivider: EnvConfig.hasHyprmod
                icon: "󰊶"
                iconColor: Theme.accent
                title: "Cloud Config Sync"
                subtitle: ThemeHyprService.rcloneLastRun.length > 0
                    ? (ThemeHyprService.rcloneStatus + " · Last run: " + ThemeHyprService.rcloneLastRun)
                    : ThemeHyprService.rcloneStatus

                Rectangle {
                    implicitWidth: syncBtnText.implicitWidth + 24
                    implicitHeight: 30
                    radius: 8
                    opacity: ThemeHyprService.rcloneSyncing ? 0.6 : 1.0
                    scale: syncMouse.pressed ? Theme.pressScale : 1.0
                    color: syncMouse.containsMouse
                        ? Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.72)
                        : Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.48)
                    border.width: 0
                    border.color: syncMouse.containsMouse ? Theme.accent : Theme.glassBorder

                    Behavior on scale { Anim { kind: "spatialFast" } }
                    Behavior on color { CAnim { kind: "effectsFast" } }

                    Text {
                        id: syncBtnText
                        anchors.centerIn: parent
                        text: ThemeHyprService.rcloneSyncing ? "Syncing..." : "Sync Now"
                        font.family: Theme.fontFamilySans
                        font.pixelSize: 12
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
