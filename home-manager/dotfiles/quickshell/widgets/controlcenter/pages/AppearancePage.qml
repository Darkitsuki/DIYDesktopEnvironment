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

    readonly property var barModules: [
        { key: "showWorkspaces", label: "Workspaces", desc: "Hyprland workspace pills", icon: "󰖯" },
        { key: "showClock", label: "Clock & Calendar", desc: "Date/time pill and calendar popout", icon: "󰥔" },
        { key: "showMpris", label: "Media Island", desc: "Dynamic MPRIS playback island", icon: "󰎈" },
        { key: "showAudio", label: "Audio", desc: "Volume indicator inside Quick Settings pill", icon: "󰕾" },
        { key: "showNetwork", label: "Network & Speed", desc: "Wi-Fi signal and live RX/TX throughput", icon: "󰤨" },
        { key: "showGdrive", label: "Google Drive", desc: "Cloud sync status icon", icon: "󰊶" },
        { key: "showBattery", label: "Battery", desc: "Battery percentage indicator", icon: "󰁹" },
        { key: "showTray", label: "System Tray", desc: "Background app icons and input method", icon: "󰀻" },
        { key: "showQuickSettings", label: "Quick Settings Pill", desc: "Unified right-side status pill", icon: "󰒓" }
    ]

    function getModuleEnabled(key) {
        if (key === "showWorkspaces") return ShellConfig.showWorkspaces;
        if (key === "showClock") return ShellConfig.showClock;
        if (key === "showMpris") return ShellConfig.showMpris;
        if (key === "showAudio") return ShellConfig.showAudio;
        if (key === "showNetwork") return ShellConfig.showNetwork;
        if (key === "showGdrive") return ShellConfig.showGdrive;
        if (key === "showBattery") return ShellConfig.showBattery;
        if (key === "showTray") return ShellConfig.showTray;
        if (key === "showQuickSettings") return ShellConfig.showQuickSettings;
        return true;
    }

    function toggleModule(key) {
        if (key === "showWorkspaces") ShellConfig.showWorkspaces = !ShellConfig.showWorkspaces;
        else if (key === "showClock") ShellConfig.showClock = !ShellConfig.showClock;
        else if (key === "showMpris") ShellConfig.showMpris = !ShellConfig.showMpris;
        else if (key === "showAudio") ShellConfig.showAudio = !ShellConfig.showAudio;
        else if (key === "showNetwork") ShellConfig.showNetwork = !ShellConfig.showNetwork;
        else if (key === "showGdrive") ShellConfig.showGdrive = !ShellConfig.showGdrive;
        else if (key === "showBattery") ShellConfig.showBattery = !ShellConfig.showBattery;
        else if (key === "showTray") ShellConfig.showTray = !ShellConfig.showTray;
        else if (key === "showQuickSettings") ShellConfig.showQuickSettings = !ShellConfig.showQuickSettings;
        ShellConfig.writeAdapter();
    }

    ColumnLayout {
        id: contentCol
        width: Math.min(pageRoot.width - pageRoot.sidePad * 2, pageRoot.width >= 940 ? 860 : 720)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: pageRoot.sidePad
        spacing: 24

        // ---------------------------------------------------------------------
        // 1. Theme Group
        // ---------------------------------------------------------------------
        PrefGroup {
            title: "Theme"
            inlineDescription: true
            description: "Active palette: " + Theme.name

            PrefRow {
                icon: "󰏘"
                iconColor: Theme.accent
                title: "Color Mode"
                subtitle: "Switch between static Mocha and wallpaper-derived Matugen"

                RowLayout {
                    spacing: 6

                    Repeater {
                        model: [
                            { id: "static", label: "Static Catppuccin" },
                            { id: "dynamic", label: "Dynamic Matugen" }
                        ]

                        delegate: Rectangle {
                            id: modeBtn
                            required property var modelData
                            readonly property bool active: ThemeHyprService.themeMode === modeBtn.modelData.id

                            implicitWidth: modeLbl.implicitWidth + 20
                            implicitHeight: 30
                            radius: 8
                            scale: modeMouse.pressed ? Theme.pressScale : 1.0
                            color: modeBtn.active
                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20)
                                : (modeMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated)
                            border.width: 0
                            border.color: modeBtn.active ? Theme.accent : Theme.glassBorder

                            Behavior on scale { Anim { kind: "spatialFast" } }
                            Behavior on color { CAnim { kind: "effectsFast" } }

                            Text {
                                id: modeLbl
                                anchors.centerIn: parent
                                text: modeBtn.modelData.label
                                font.family: Theme.fontFamilySans
                                font.pixelSize: 12
                                font.weight: modeBtn.active ? Font.DemiBold : Font.Normal
                                color: modeBtn.active ? Theme.accent : Theme.text
                            }

                            MouseArea {
                                id: modeMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: ThemeHyprService.setThemeMode(modeBtn.modelData.id)
                            }
                        }
                    }
                }
            }

            PrefRow {
                showDivider: true
                icon: "󰸉"
                iconColor: Theme.accent
                title: "Wallpaper Picker"
                subtitle: "Browse wallpapers, Matugen schemes, and rotation interval"
                clickable: true
                onClicked: {
                    pageRoot.closeWindow();
                    ThemeHyprService.openWallpaperPicker();
                }
            }
        }

        // ---------------------------------------------------------------------
        // 2. Bar Modules Group
        // ---------------------------------------------------------------------
        PrefGroup {
            title: "Bar Modules"
            description: "Changes hot-reload immediately and persist to XDG state."

            Repeater {
                model: pageRoot.barModules

                delegate: PrefRow {
                    id: modRow
                    required property var modelData
                    required property int index
                    readonly property bool enabledVal: pageRoot.getModuleEnabled(modRow.modelData.key)

                    showDivider: modRow.index > 0
                    icon: modRow.modelData.icon
                    iconColor: modRow.enabledVal ? Theme.accent : Theme.overlay1
                    title: modRow.modelData.label
                    subtitle: modRow.modelData.desc

                    PrefSwitch {
                        checked: modRow.enabledVal
                        onToggled: pageRoot.toggleModule(modRow.modelData.key)
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // 3. Window Surface Group
        // ---------------------------------------------------------------------
        PrefGroup {
            title: "Window Surface"
            description: "Translucent glass backdrop opacity for Control Center and popups."

            PrefRow {
                icon: "󰖲"
                iconColor: Theme.accent
                title: "Surface Opacity"
                subtitle: "Adjustable from 70% to 100%"

                PrefStepper {
                    value: Math.round(ShellConfig.surfaceOpacity * 100)
                    from: 70
                    to: 100
                    step: 2
                    suffix: "%"
                    onValueModified: function(newVal) {
                        ShellConfig.surfaceOpacity = Math.round(newVal) / 100.0;
                        ShellConfig.writeAdapter();
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // 4. Dark Theme Sync Group (Read-Only)
        // ---------------------------------------------------------------------
        PrefGroup {
            title: "Dark Theme Sync"
            description: "Managed declaratively via Home Manager and Matugen; GTK CSS is never modified here."

            PrefRow {
                icon: "󰌁"
                iconColor: Theme.green
                title: "GTK3 / GTK4 & Qt Palette"
                subtitle: "Adwaita (prefer-dark) · Colloid-Catppuccin-Dark · QT_QPA_PLATFORMTHEME=gtk3"

                Rectangle {
                    implicitWidth: roLabel.implicitWidth + 14
                    implicitHeight: 22
                    radius: Theme.radiusPill
                    color: Qt.rgba(Theme.green.r, Theme.green.g, Theme.green.b, 0.16)
                    border.width: 1
                    border.color: Qt.rgba(Theme.green.r, Theme.green.g, Theme.green.b, 0.4)

                    Text {
                        id: roLabel
                        anchors.centerIn: parent
                        text: "Read-only"
                        font.family: Theme.fontFamilySans
                        font.pixelSize: 11
                        color: Theme.green
                    }
                }
            }
        }
    }
}
