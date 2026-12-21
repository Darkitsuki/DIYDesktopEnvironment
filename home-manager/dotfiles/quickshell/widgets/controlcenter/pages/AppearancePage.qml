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

    readonly property var barModules: [
        { key: "showWorkspaces", label: "Workspaces", icon: "󰖯" },
        { key: "showClock", label: "Clock & Calendar", icon: "󰥔" },
        { key: "showMpris", label: "Media Island", icon: "󰎈" },
        { key: "showAudio", label: "Audio", icon: "󰕾" },
        { key: "showNetwork", label: "Network & Speed", icon: "󰤨" },
        { key: "showGdrive", label: "Google Drive", icon: "󰊶" },
        { key: "showBattery", label: "Battery", icon: "󰁹" },
        { key: "showTray", label: "System Tray", icon: "󰀻" },
        { key: "showQuickSettings", label: "Quick Settings Pill", icon: "󰒓" }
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
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Theme.spaceMd
        spacing: Theme.spaceMd

        // ---------------------------------------------------------------------
        // 1. Theme Mode & Wallpaper
        // ---------------------------------------------------------------------
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: themeCardCol.implicitHeight + Theme.spaceMd * 2
            radius: Theme.radiusMd
            color: Theme.surfaceTranslucent
            border.width: Theme.borderWidth
            border.color: Theme.glassBorder

            ColumnLayout {
                id: themeCardCol
                anchors.fill: parent
                anchors.margins: Theme.spaceMd
                spacing: Theme.spaceSm

                RowLayout {
                    Layout.fillWidth: true

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            text: "Theme Mode"
                            font.family: Theme.fontFamilySans
                            font.pixelSize: Theme.fontSizeLg
                            font.weight: Font.DemiBold
                            color: Theme.text
                        }

                        Text {
                            text: "Active palette: " + Theme.name
                            font.family: Theme.fontFamilySans
                            font.pixelSize: Theme.fontSizeSm
                            color: Theme.subtext0
                        }
                    }

                    Rectangle {
                        id: wpBtn
                        implicitWidth: wpBtnRow.implicitWidth + Theme.spaceMd * 2
                        implicitHeight: 32
                        radius: Theme.radiusMd
                        scale: wpMouse.pressed ? Theme.pressScale : 1.0
                        color: wpMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated
                        border.width: Theme.borderWidth
                        border.color: wpMouse.containsMouse ? Theme.accent : Theme.glassBorder

                        Behavior on scale { Anim { kind: "spatialFast" } }
                        Behavior on color { CAnim { kind: "effectsFast" } }
                        Behavior on border.color { CAnim { kind: "effectsFast" } }

                        RowLayout {
                            id: wpBtnRow
                            anchors.centerIn: parent
                            spacing: 6

                            Text {
                                text: "󰸉"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeMd
                                color: Theme.accent
                            }
                            Text {
                                text: "Wallpaper Picker"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeSm
                                font.weight: Font.Medium
                                color: Theme.text
                            }
                        }

                        MouseArea {
                            id: wpMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                pageRoot.closeWindow();
                                ThemeHyprService.openWallpaperPicker();
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.spaceSm

                    Repeater {
                        model: [
                            { id: "static", title: "Static Catppuccin", desc: "Mocha + Electric Blue" },
                            { id: "dynamic", title: "Dynamic Matugen", desc: "Wallpaper-derived palette" }
                        ]

                        delegate: Rectangle {
                            id: modeBtn
                            required property var modelData
                            readonly property bool active: ThemeHyprService.themeMode === modeBtn.modelData.id

                            Layout.fillWidth: true
                            implicitHeight: 52
                            radius: Theme.radiusMd
                            scale: modeMouse.pressed ? Theme.pressScale : 1.0
                            color: modeBtn.active
                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20)
                                : (modeMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated)
                            border.width: Theme.borderWidth
                            border.color: modeBtn.active ? Theme.accent : Theme.glassBorder

                            Behavior on scale { Anim { kind: "spatialFast" } }
                            Behavior on color { CAnim { kind: "effectsFast" } }
                            Behavior on border.color { CAnim { kind: "effectsFast" } }

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: Theme.spaceSm
                                spacing: 2

                                Text {
                                    text: modeBtn.modelData.title
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeMd
                                    font.weight: Font.DemiBold
                                    color: modeBtn.active ? Theme.accent : Theme.text
                                }

                                Text {
                                    text: modeBtn.modelData.desc
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.subtext0
                                }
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
        }

        // ---------------------------------------------------------------------
        // 2. Bar Modules & Surface Opacity
        // ---------------------------------------------------------------------
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: barCardCol.implicitHeight + Theme.spaceMd * 2
            radius: Theme.radiusMd
            color: Theme.surfaceTranslucent
            border.width: Theme.borderWidth
            border.color: Theme.glassBorder

            ColumnLayout {
                id: barCardCol
                anchors.fill: parent
                anchors.margins: Theme.spaceMd
                spacing: Theme.spaceSm

                Text {
                    text: "Bar Modules"
                    font.family: Theme.fontFamilySans
                    font.pixelSize: Theme.fontSizeLg
                    font.weight: Font.DemiBold
                    color: Theme.text
                }

                Text {
                    text: "Changes hot-reload immediately and persist to XDG state."
                    font.family: Theme.fontFamilySans
                    font.pixelSize: Theme.fontSizeSm
                    color: Theme.subtext0
                }

                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    columnSpacing: Theme.spaceSm
                    rowSpacing: Theme.spaceSm

                    Repeater {
                        model: pageRoot.barModules

                        delegate: Rectangle {
                            id: modRow
                            required property var modelData
                            readonly property bool enabledVal: pageRoot.getModuleEnabled(modRow.modelData.key)

                            Layout.fillWidth: true
                            implicitHeight: 38
                            radius: Theme.radiusMd
                            scale: modMouse.pressed ? Theme.pressScale : 1.0
                            color: modMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated
                            border.width: Theme.borderWidth
                            border.color: modRow.enabledVal
                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.32)
                                : Theme.glassBorder

                            Behavior on scale { Anim { kind: "spatialFast" } }
                            Behavior on color { CAnim { kind: "effectsFast" } }
                            Behavior on border.color { CAnim { kind: "effectsFast" } }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: Theme.spaceSm + 2
                                anchors.rightMargin: Theme.spaceSm + 2
                                spacing: Theme.spaceSm

                                Text {
                                    text: modRow.modelData.icon
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeMd
                                    color: modRow.enabledVal ? Theme.accent : Theme.overlay1
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: modRow.modelData.label
                                    elide: Text.ElideRight
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeSm
                                    color: modRow.enabledVal ? Theme.text : Theme.subtext0
                                }

                                // Compact pill toggle
                                Rectangle {
                                    implicitWidth: 34
                                    implicitHeight: 18
                                    radius: Theme.radiusPill
                                    color: modRow.enabledVal ? Theme.accent : Theme.surface1

                                    Behavior on color { CAnim { kind: "effectsFast" } }

                                    Rectangle {
                                        width: 14
                                        height: 14
                                        radius: Theme.radiusPill
                                        y: 2
                                        x: modRow.enabledVal ? 18 : 2
                                        color: modRow.enabledVal ? Theme.accentForeground : Theme.subtext1

                                        Behavior on x { Anim { kind: "spatialFast" } }
                                    }
                                }
                            }

                            MouseArea {
                                id: modMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: pageRoot.toggleModule(modRow.modelData.key)
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.topMargin: Theme.spaceXs
                    implicitHeight: 1
                    color: Theme.glassBorder
                }

                // Surface Opacity Slider (0.70 - 1.00)
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true

                        Text {
                            Layout.fillWidth: true
                            text: "Control Center Surface Opacity"
                            font.family: Theme.fontFamilySans
                            font.pixelSize: Theme.fontSizeMd
                            font.weight: Font.Medium
                            color: Theme.text
                        }

                        Text {
                            text: Math.round(ShellConfig.surfaceOpacity * 100) + "%"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSm
                            color: Theme.accent
                        }
                    }

                    Item {
                        id: opacitySlider
                        Layout.fillWidth: true
                        implicitHeight: 24

                        readonly property real minVal: 0.70
                        readonly property real maxVal: 1.00
                        readonly property real norm: Math.max(0, Math.min(1, (ShellConfig.surfaceOpacity - minVal) / (maxVal - minVal)))

                        function applyX(px) {
                            const ratio = Math.max(0, Math.min(1, px / Math.max(1, width)));
                            const nextVal = Math.round((minVal + ratio * (maxVal - minVal)) * 100) / 100;
                            ShellConfig.surfaceOpacity = nextVal;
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
                                width: Math.max(6, parent.width * opacitySlider.norm)
                                radius: Theme.radiusPill
                                color: Theme.accent
                            }
                        }

                        Rectangle {
                            width: 16
                            height: 16
                            radius: Theme.radiusPill
                            anchors.verticalCenter: parent.verticalCenter
                            x: Math.max(0, Math.min(parent.width - width, opacitySlider.norm * (parent.width - width)))
                            color: Theme.text
                            border.width: 2
                            border.color: Theme.accent
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onPressed: function(mouse) { opacitySlider.applyX(mouse.x); }
                            onPositionChanged: function(mouse) {
                                if (pressed)
                                    opacitySlider.applyX(mouse.x);
                            }
                            onReleased: ShellConfig.writeAdapter()
                        }
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // 3. Dark Theme Sync (Read-Only Status)
        // ---------------------------------------------------------------------
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: syncCardCol.implicitHeight + Theme.spaceMd * 2
            radius: Theme.radiusMd
            color: Theme.surfaceTranslucent
            border.width: Theme.borderWidth
            border.color: Theme.glassBorder

            ColumnLayout {
                id: syncCardCol
                anchors.fill: parent
                anchors.margins: Theme.spaceMd
                spacing: 4

                RowLayout {
                    Layout.fillWidth: true

                    Text {
                        Layout.fillWidth: true
                        text: "Dark Theme Sync"
                        font.family: Theme.fontFamilySans
                        font.pixelSize: Theme.fontSizeLg
                        font.weight: Font.DemiBold
                        color: Theme.text
                    }

                    Rectangle {
                        implicitWidth: roLabel.implicitWidth + 12
                        implicitHeight: 20
                        radius: Theme.radiusPill
                        color: Qt.rgba(Theme.green.r, Theme.green.g, Theme.green.b, 0.16)
                        border.width: 1
                        border.color: Qt.rgba(Theme.green.r, Theme.green.g, Theme.green.b, 0.4)

                        Text {
                            id: roLabel
                            anchors.centerIn: parent
                            text: "Read-only"
                            font.family: Theme.fontFamilySans
                            font.pixelSize: Theme.fontSizeXs
                            color: Theme.green
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: "GTK3/GTK4: Adwaita (prefer-dark) · Icons: Colloid-Catppuccin-Dark · Qt: QT_QPA_PLATFORMTHEME=gtk3"
                    font.family: Theme.fontFamilySans
                    font.pixelSize: Theme.fontSizeSm
                    color: Theme.subtext1
                }

                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: "Managed declaratively via Home Manager and Matugen; GTK CSS files are never modified from this panel."
                    font.family: Theme.fontFamilySans
                    font.pixelSize: Theme.fontSizeXs
                    color: Theme.subtext0
                }
            }
        }
    }
}
