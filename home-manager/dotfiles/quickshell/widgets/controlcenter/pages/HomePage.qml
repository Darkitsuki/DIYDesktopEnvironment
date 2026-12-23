pragma ComponentBehavior: Bound

import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import "../.."
import "../../.."
import "../../../services"
import "../components"

Flickable {
    id: pageRoot

    required property var closeWindow

    // Dynamic, D3cold-safe system telemetry (single on-open read; zero polling)
    property string osName: "Linux"
    property string osId: ""
    property string hostname: ""
    property string kernelRelease: ""
    property string uptimeText: ""
    property bool hyprReloaded: false

    readonly property string osEmblem: {
        const id = pageRoot.osId.toLowerCase();
        if (id === "arch" || id === "cachyos" || id === "endeavouros")
            return "󰣇";
        if (id === "nixos")
            return "";
        if (id === "fedora")
            return "";
        if (id === "ubuntu")
            return "";
        if (id === "debian")
            return "";
        if (id.indexOf("opensuse") === 0 || id === "suse")
            return "";
        if (id === "gentoo")
            return "";
        return "";
    }

    readonly property bool isTwoCol: pageRoot.width >= 940
    readonly property int sidePad: pageRoot.width < 680 ? 16 : (pageRoot.width >= 1060 ? 32 : 24)

    contentWidth: width
    contentHeight: contentCol.implicitHeight + pageRoot.sidePad * 2
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Component.onCompleted: {
        DisplayService.retain();
        PowerThermalService.retain();
        NetworkService.refresh();
        NetworkService.refreshWifi(false);
        NetworkService.refreshBluetooth();
        if (EnvConfig.hasHotspot)
            NetworkService.refreshHotspotDetails();
        pageRoot.refreshSystemInfo();
    }

    Component.onDestruction: {
        DisplayService.release();
        PowerThermalService.release();
    }

    function refreshSystemInfo(): void {
        if (!sysInfoProc.running)
            sysInfoProc.running = true;
    }

    function stripQuotes(val): string {
        const s = (val || "").trim();
        if (s.length >= 2 && ((s[0] === "\"" && s[s.length - 1] === "\"") || (s[0] === "'" && s[s.length - 1] === "'")))
            return s.slice(1, -1);
        return s;
    }

    function parseSystemInfo(rawText): void {
        const chunks = (rawText || "").split("---SEP---");

        // 1. /etc/os-release
        const osLines = (chunks[0] || "").split("\n");
        let pretty = "";
        let id = "";
        for (let i = 0; i < osLines.length; i++) {
            const line = osLines[i].trim();
            if (line.indexOf("PRETTY_NAME=") === 0)
                pretty = pageRoot.stripQuotes(line.slice(12));
            else if (line.indexOf("ID=") === 0)
                id = pageRoot.stripQuotes(line.slice(3));
        }
        if (pretty.length > 0)
            pageRoot.osName = pretty;
        pageRoot.osId = id;

        // 2. Hostname
        pageRoot.hostname = (chunks[1] || "").trim();

        // 3. Kernel release
        pageRoot.kernelRelease = (chunks[2] || "").trim();

        // 4. Uptime (/proc/uptime)
        const first = (chunks[3] || "").trim().split(/\s+/)[0];
        const totalSec = Math.floor(Number(first));
        if (isNaN(totalSec) || totalSec < 0) {
            pageRoot.uptimeText = "Unknown";
        } else {
            const days = Math.floor(totalSec / 86400);
            const hours = Math.floor((totalSec % 86400) / 3600);
            const mins = Math.floor((totalSec % 3600) / 60);
            const parts = [];
            if (days > 0)
                parts.push(days + "d");
            if (hours > 0 || days > 0)
                parts.push(hours + "h");
            parts.push(mins + "m");
            pageRoot.uptimeText = parts.join(" ");
        }
    }

    function profileLabel(prof): string {
        if (prof === "power-saver")
            return "Power Saver";
        if (prof === "performance")
            return "Performance";
        return "Balanced";
    }

    function profileIcon(prof): string {
        if (prof === "power-saver")
            return "󰌪";
        if (prof === "performance")
            return "󰓅";
        return "󰗑";
    }

    function reloadHyprland(): void {
        StateOverrides.reloadAndReapply();
        pageRoot.hyprReloaded = true;
        reloadFeedbackTimer.restart();
    }

    Timer {
        id: reloadFeedbackTimer
        interval: 1800
        repeat: false
        onTriggered: pageRoot.hyprReloaded = false
    }

    Process {
        id: sysInfoProc
        command: [
            "sh",
            "-c",
            "cat /etc/os-release 2>/dev/null || true; " +
            "echo '---SEP---'; " +
            "uname -n 2>/dev/null || true; " +
            "echo '---SEP---'; " +
            "uname -r 2>/dev/null || true; " +
            "echo '---SEP---'; " +
            "cat /proc/uptime 2>/dev/null || true"
        ]
        stdout: StdioCollector {
            id: sysInfoOut
            onStreamFinished: pageRoot.parseSystemInfo(sysInfoOut.text)
        }
    }

    ColumnLayout {
        id: contentCol
        width: Math.min(pageRoot.width - pageRoot.sidePad * 2, pageRoot.isTwoCol ? 1160 : 720)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: pageRoot.sidePad
        spacing: 20

        GridLayout {
            Layout.fillWidth: true
            columns: pageRoot.isTwoCol ? 2 : 1
            columnSpacing: 24
            rowSpacing: 20

            // =================================================================
            // Card 1: System Overview
            // =================================================================
            PrefGroup {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                title: "System Overview"
                description: "Operating system, kernel uptime, and saved override state."

                PrefRow {
                    icon: pageRoot.osEmblem
                    iconColor: Theme.accent
                    title: pageRoot.osName
                    subtitle: pageRoot.hostname.length > 0 ? ("Host · " + pageRoot.hostname) : "Linux workstation"
                }

                PrefRow {
                    showDivider: true
                    icon: "󰌽"
                    iconColor: Theme.subtext1
                    title: pageRoot.kernelRelease.length > 0 ? ("Kernel " + pageRoot.kernelRelease) : "Kernel"
                    subtitle: pageRoot.uptimeText.length > 0 ? ("Uptime " + pageRoot.uptimeText) : "Reading uptime..."
                }

                PrefRow {
                    showDivider: true
                    icon: "󰒓"
                    iconColor: StateOverrides.hasOverrides ? Theme.accent : Theme.subtext1
                    title: "Configuration State"
                    subtitle: StateOverrides.hasOverrides
                        ? (StateOverrides.overrideCount + (StateOverrides.overrideCount === 1 ? " saved override" : " saved overrides"))
                        : "Default config"

                    Rectangle {
                        id: ovPill
                        readonly property color pillColor: StateOverrides.hasOverrides ? Theme.accent : Theme.green
                        implicitWidth: ovPillLbl.implicitWidth + 14
                        implicitHeight: 22
                        radius: Theme.radiusPill
                        color: Qt.rgba(ovPill.pillColor.r, ovPill.pillColor.g, ovPill.pillColor.b, 0.14)
                        border.width: 0
                        border.color: Qt.rgba(ovPill.pillColor.r, ovPill.pillColor.g, ovPill.pillColor.b, 0.45)

                        Text {
                            id: ovPillLbl
                            anchors.centerIn: parent
                            text: StateOverrides.hasOverrides ? String(StateOverrides.overrideCount) : "Default"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: Font.DemiBold
                            color: ovPill.pillColor
                        }
                    }
                }
            }

            // =================================================================
            // Card 2: Connectivity
            // =================================================================
            PrefGroup {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                title: "Connectivity"
                description: "Direct wireless, hotspot, and Bluetooth controls."

                PrefRow {
                    icon: NetworkService.wifiEnabled ? "󰤨" : "󰤭"
                    iconColor: NetworkService.wifiEnabled ? Theme.accent : Theme.subtext0
                    title: "Wi-Fi"
                    subtitle: {
                        if (!NetworkService.wifiEnabled)
                            return "Disabled";
                        if (NetworkService.netType === "wifi" && NetworkService.netConnection.length > 0) {
                            return NetworkService.netConnection
                                + (NetworkService.netSignal > 0 ? (" · " + NetworkService.netSignal + "%") : "");
                        }
                        return "Disconnected";
                    }

                    PrefSwitch {
                        checked: NetworkService.wifiEnabled
                        busy: NetworkService.wifiBusy
                        onToggled: NetworkService.toggleWifi()
                    }
                }

                PrefRow {
                    visible: EnvConfig.hasHotspot
                    showDivider: true
                    icon: "󱜠"
                    iconColor: NetworkService.hotspotActive ? Theme.accent : Theme.subtext1
                    title: "Wi-Fi Hotspot"
                    subtitle: NetworkService.hotspotActive
                        ? (NetworkService.hotspotSsid.length > 0 ? ("Active · " + NetworkService.hotspotSsid) : "Active")
                        : "Off"

                    PrefSwitch {
                        checked: NetworkService.hotspotActive
                        busy: NetworkService.hotspotBusy
                        onToggled: NetworkService.toggleHotspot()
                    }
                }

                PrefRow {
                    visible: NetworkService.btAvailable
                    showDivider: true
                    icon: NetworkService.btPowered ? "󰂯" : "󰂲"
                    iconColor: NetworkService.btPowered ? Theme.accent : Theme.subtext0
                    title: "Bluetooth"
                    subtitle: NetworkService.btPowered ? "Powered on" : "Off"

                    PrefSwitch {
                        checked: NetworkService.btPowered
                        busy: NetworkService.btBusy
                        onToggled: NetworkService.toggleBluetooth()
                    }
                }
            }

            // =================================================================
            // Card 3: Power & Performance
            // =================================================================
            PrefGroup {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                title: "Power & Performance"
                description: "Live battery status, platform power profile, and fan boost."

                PrefRow {
                    visible: PowerThermalService.batteryPresent
                    icon: PowerThermalService.batteryStatus === "Charging" ? "󰂄" : "󰁹"
                    iconColor: PowerThermalService.batteryPercent <= 15
                        ? Theme.red
                        : (PowerThermalService.batteryStatus === "Charging" || PowerThermalService.batteryStatus === "Full"
                            ? Theme.green
                            : Theme.accent)
                    title: "Battery · " + PowerThermalService.batteryPercent + "%"
                    subtitle: PowerThermalService.batteryPowerText
                        + (PowerThermalService.batteryHealthPercent >= 0
                            ? (" · Health " + PowerThermalService.batteryHealthPercent + "%")
                            : "")

                    Rectangle {
                        id: homeHealthPill
                        visible: PowerThermalService.batteryHealthPercent >= 0
                        readonly property color healthColor: PowerThermalService.batteryHealthPercent >= 80
                            ? Theme.green
                            : (PowerThermalService.batteryHealthPercent >= 60 ? Theme.yellow : Theme.red)

                        implicitWidth: homeHealthLbl.implicitWidth + 12
                        implicitHeight: 22
                        radius: Theme.radiusPill
                        color: Qt.rgba(homeHealthPill.healthColor.r, homeHealthPill.healthColor.g, homeHealthPill.healthColor.b, 0.14)
                        border.width: 0
                        border.color: Qt.rgba(homeHealthPill.healthColor.r, homeHealthPill.healthColor.g, homeHealthPill.healthColor.b, 0.45)

                        Text {
                            id: homeHealthLbl
                            anchors.centerIn: parent
                            text: PowerThermalService.batteryHealthPercent + "%"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: Font.DemiBold
                            color: homeHealthPill.healthColor
                        }
                    }
                }

                PrefRow {
                    visible: PowerThermalService.powerProfilesAvailable && PowerThermalService.availableProfiles.length > 0
                    showDivider: PowerThermalService.batteryPresent
                    stackOnCompact: true
                    title: "Power Profile"
                    subtitle: pageRoot.profileLabel(PowerThermalService.activeProfile)

                    SegmentedTrack {
                        Repeater {
                            model: PowerThermalService.availableProfiles

                            delegate: Rectangle {
                                id: profBtn
                                required property var modelData
                                readonly property bool selected: PowerThermalService.activeProfile === profBtn.modelData

                                implicitWidth: profRowInner.implicitWidth + 14
                                implicitHeight: 26
                                radius: 7
                                border.width: 0
                                opacity: PowerThermalService.profileBusy ? 0.6 : 1.0
                                scale: profMouse.pressed ? Theme.pressScale : 1.0
                                color: profBtn.selected
                                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20)
                                    : (profMouse.containsMouse
                                        ? Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.50)
                                        : "transparent")

                                Behavior on scale { Anim { kind: "spatialFast" } }
                                Behavior on color { CAnim { kind: "effectsFast" } }

                                RowLayout {
                                    id: profRowInner
                                    anchors.centerIn: parent
                                    spacing: 4

                                    Text {
                                        text: pageRoot.profileIcon(profBtn.modelData)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeXs
                                        color: profBtn.selected ? Theme.accent : Theme.subtext1
                                    }

                                    Text {
                                        text: pageRoot.profileLabel(profBtn.modelData)
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: Theme.fontSizeSm
                                        font.weight: profBtn.selected ? Font.DemiBold : Font.Medium
                                        color: profBtn.selected ? Theme.accent : (profMouse.containsMouse ? Theme.text : Theme.subtext1)
                                    }
                                }

                                MouseArea {
                                    id: profMouse
                                    anchors.fill: parent
                                    enabled: !PowerThermalService.profileBusy
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: PowerThermalService.setPowerProfile(profBtn.modelData)
                                }
                            }
                        }
                    }
                }

                PrefRow {
                    visible: EnvConfig.hasFanBoost
                    showDivider: PowerThermalService.batteryPresent
                        || (PowerThermalService.powerProfilesAvailable && PowerThermalService.availableProfiles.length > 0)
                    icon: "󰈐"
                    iconColor: PowerThermalService.fanBoostEnabled ? Theme.accent : Theme.subtext1
                    title: "Max Fan Boost"
                    subtitle: {
                        if (!PowerThermalService.fanBoostAvailable)
                            return "Hardware fan control unavailable";
                        const mode = PowerThermalService.fanBoostEnabled ? "Full-speed active" : "BIOS Auto curve";
                        return PowerThermalService.fanRpmText.length > 0
                            ? (mode + " · " + PowerThermalService.fanRpmText)
                            : mode;
                    }

                    PrefSwitch {
                        checked: PowerThermalService.fanBoostEnabled
                        enabled: PowerThermalService.fanBoostAvailable
                        busy: PowerThermalService.fanBoostBusy
                        onToggled: PowerThermalService.toggleFanBoost()
                    }
                }
            }

            // =================================================================
            // Card 4: Display & Quick Actions
            // =================================================================
            PrefGroup {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                title: "Display & Quick Actions"
                description: "Built-in brightness, Night Light, and instant session actions."

                PrefRow {
                    visible: DisplayService.backlightAvailable
                    stackOnCompact: true
                    icon: "󰃠"
                    iconColor: Theme.accent
                    title: "Brightness"
                    subtitle: DisplayService.brightnessPercent + "%"

                    Item {
                        id: homeBacklightSlider
                        implicitWidth: 160
                        implicitHeight: 24
                        readonly property real norm: Math.max(0, Math.min(1, DisplayService.brightnessPercent / 100.0))

                        function applyX(px): void {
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
                                width: Math.max(6, parent.width * homeBacklightSlider.norm)
                                radius: Theme.radiusPill
                                color: Theme.accent
                            }
                        }

                        Rectangle {
                            width: 16
                            height: 16
                            radius: 8
                            anchors.verticalCenter: parent.verticalCenter
                            x: Math.max(0, Math.min(parent.width - width, homeBacklightSlider.norm * (parent.width - width)))
                            color: Theme.text
                            border.width: 2
                            border.color: Theme.accent
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onPressed: function(mouse) { homeBacklightSlider.applyX(mouse.x); }
                            onPositionChanged: function(mouse) {
                                if (pressed)
                                    homeBacklightSlider.applyX(mouse.x);
                            }
                        }
                    }
                }

                PrefRow {
                    visible: DisplayService.nightLightAvailable
                    showDivider: DisplayService.backlightAvailable
                    icon: "󰖔"
                    iconColor: DisplayService.nightLightEnabled ? Theme.peach : Theme.subtext1
                    title: "Night Light"
                    subtitle: DisplayService.nightLightEnabled
                        ? ("Active · " + DisplayService.nightLightTemp + " K")
                        : "Off"

                    PrefSwitch {
                        checked: DisplayService.nightLightEnabled
                        busy: DisplayService.nightLightBusy
                        onToggled: DisplayService.setNightLightEnabled(!DisplayService.nightLightEnabled)
                    }
                }

                PrefRow {
                    showDivider: DisplayService.backlightAvailable || DisplayService.nightLightAvailable
                    stackOnCompact: true
                    icon: "󰌾"
                    iconColor: Theme.subtext1
                    title: "Quick Actions"
                    helperText: "Lock session or reload compositor"

                    Row {
                        spacing: 8

                        Rectangle {
                            implicitWidth: lockBtnLbl.implicitWidth + 18
                            implicitHeight: 28
                            radius: 7
                            scale: lockBtnMouse.pressed ? Theme.pressScale : 1.0
                            color: lockBtnMouse.containsMouse
                                ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.72)
                                : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.50)
                            border.width: 0
                            border.color: lockBtnMouse.containsMouse ? Theme.accent : Theme.glassBorder

                            Behavior on scale { Anim { kind: "spatialFast" } }
                            Behavior on color { CAnim { kind: "effectsFast" } }
                            Behavior on border.color { CAnim { kind: "effectsFast" } }

                            Text {
                                id: lockBtnLbl
                                anchors.centerIn: parent
                                text: "󰌾 Lock Screen"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.text
                            }

                            MouseArea {
                                id: lockBtnMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    pageRoot.closeWindow();
                                    PowerThermalService.lock();
                                }
                            }
                        }

                        Rectangle {
                            implicitWidth: reloadBtnLbl.implicitWidth + 18
                            implicitHeight: 28
                            radius: 7
                            scale: reloadBtnMouse.pressed ? Theme.pressScale : 1.0
                            color: pageRoot.hyprReloaded
                                ? Qt.rgba(Theme.green.r, Theme.green.g, Theme.green.b, 0.18)
                                : (reloadBtnMouse.containsMouse
                                    ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.72)
                                    : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.50))
                            border.width: 0
                            border.color: pageRoot.hyprReloaded
                                ? Theme.green
                                : (reloadBtnMouse.containsMouse ? Theme.accent : Theme.glassBorder)

                            Behavior on scale { Anim { kind: "spatialFast" } }
                            Behavior on color { CAnim { kind: "effectsFast" } }
                            Behavior on border.color { CAnim { kind: "effectsFast" } }

                            Text {
                                id: reloadBtnLbl
                                anchors.centerIn: parent
                                text: pageRoot.hyprReloaded ? "󰄬 Reloaded" : "󰑐 Reload Hyprland"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeXs
                                color: pageRoot.hyprReloaded ? Theme.green : Theme.text
                            }

                            MouseArea {
                                id: reloadBtnMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: pageRoot.reloadHyprland()
                            }
                        }
                    }
                }
            }
        }
    }
}
