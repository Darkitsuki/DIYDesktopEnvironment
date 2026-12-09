pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower
import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts
import ".."

RowLayout {
    id: root

    required property var parentWindow
    required property var popoutHost

    readonly property bool gdriveVisible: root.gdriveText.length > 0 && root.gdriveClass !== "disabled"
    readonly property bool driveOpen: root.popoutHost !== null
        && root.popoutHost.isOpen
        && root.popoutHost.activeKind === "drive"

    Binding {
        target: root.popoutHost
        property: "gdriveText"
        value: root.gdriveText
        when: root.popoutHost !== null
    }
    Binding {
        target: root.popoutHost
        property: "gdriveTooltip"
        value: root.gdriveTooltip
        when: root.popoutHost !== null
    }
    Binding {
        target: root.popoutHost
        property: "gdriveClass"
        value: root.gdriveClass
        when: root.popoutHost !== null
    }

    spacing: Theme.spaceSm

    // -------------------------------------------------------------------------
    // PipeWire Audio State
    // -------------------------------------------------------------------------
    PwObjectTracker {
        objects: Pipewire.defaultAudioSink ? [Pipewire.defaultAudioSink] : []
    }

    readonly property var audioSink: Pipewire.defaultAudioSink
    readonly property bool audioMuted: audioSink && audioSink.audio ? audioSink.audio.muted : false
    readonly property int audioVolumePct: {
        if (!audioSink || !audioSink.audio || isNaN(audioSink.audio.volume))
            return 0;
        return Math.round(audioSink.audio.volume * 100);
    }
    readonly property string audioIcon: {
        if (audioMuted)
            return "";
        if (audioVolumePct >= 66)
            return "";
        if (audioVolumePct >= 33)
            return "";
        return "";
    }

    // -------------------------------------------------------------------------
    // fcitx5 Input Method State (event-driven on tray change + click)
    // -------------------------------------------------------------------------
    property string fcitxImName: ""
    readonly property bool isVietnamese: fcitxImName.indexOf("unikey") !== -1
        || fcitxImName.indexOf("bamboo") !== -1
        || fcitxImName.indexOf("viet") !== -1

    Process {
        id: fcitxProc
        command: ["fcitx5-remote", "-n"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.fcitxImName = text.trim().toLowerCase();
            }
        }
    }

    function refreshFcitx() {
        if (!fcitxProc.running)
            fcitxProc.running = true;
    }

    Timer {
        id: fcitxRefreshDelay
        interval: 80
        repeat: false
        onTriggered: root.refreshFcitx()
    }

    Component.onCompleted: root.refreshFcitx()

    // -------------------------------------------------------------------------
    // Network State (nmcli 5s poll + sysfs 2s speed poll)
    // -------------------------------------------------------------------------
    property string netType: "none"
    property string netConnection: ""
    property string netDevice: ""
    property int netSignal: 0
    property bool hotspotActive: false
    property string hotspotSsid: ""
    property real netRxBps: 0
    property real netTxBps: 0
    property double prevRxBytes: -1
    property double prevTxBytes: -1
    property string prevNetDevice: ""
    property double prevSampleMs: 0

    function formatNetSpeed(bps) {
        if (bps < 1024)
            return "0K";
        const kbps = bps / 1024;
        if (kbps < 1024)
            return Math.round(kbps) + "K";
        const mbps = kbps / 1024;
        if (mbps < 10)
            return mbps.toFixed(1) + "M";
        if (mbps < 1024)
            return Math.round(mbps) + "M";
        const gbps = mbps / 1024;
        return gbps.toFixed(1) + "G";
    }

    Process {
        id: nmcliProcess
        command: [
            "sh", "-c",
            "nmcli -t -f DEVICE,TYPE,STATE,CONNECTION device; echo '---DIY-HOTSPOT---'; sudo -n /usr/local/bin/diy-hotspot status 2>/dev/null || true; echo '---MODE---'; nmcli -t -f TYPE,UUID connection show --active | while IFS=: read -r t u; do if [ \"$t\" = \"802-11-wireless\" ]; then m=$(nmcli -g 802-11-wireless.mode connection show uuid \"$u\" 2>/dev/null || true); if [ \"$m\" = \"ap\" ]; then s=$(nmcli -g 802-11-wireless.ssid connection show uuid \"$u\" 2>/dev/null || true); printf 'ap:%s\\n' \"$s\"; break; fi; fi; done; echo '---SIG---'; nmcli -t -f ACTIVE,SIGNAL dev wifi | grep '^yes:' | head -n 1"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const diySplit = text.split("---DIY-HOTSPOT---");
                const modeSplit = (diySplit[1] || "").split("---MODE---");
                const sigSplit = (modeSplit[1] || "").split("---SIG---");
                const lines = (diySplit[0] || "").trim().split("\n");

                let hsActive = false;
                let hsSsid = "";
                let hsIface = "ap0";
                const diyRaw = (modeSplit[0] || "").trim();
                if (diyRaw.indexOf("{") === 0) {
                    try {
                        const parsed = JSON.parse(diyRaw);
                        hsActive = Boolean(parsed.active);
                        hsSsid = (parsed.ssid || "").trim();
                        if (parsed.iface)
                            hsIface = parsed.iface.trim();
                    } catch (e) {}
                } else {
                    const modeLine = (sigSplit[0] || "").trim();
                    if (modeLine.indexOf("ap:") === 0) {
                        hsActive = true;
                        hsSsid = modeLine.slice(3).trim();
                    }
                }

                let detectedType = "none";
                let detectedConn = "";
                let detectedDev = "";
                for (let i = 0; i < lines.length; i++) {
                    const parts = lines[i].split(":");
                    if (parts.length < 4)
                        continue;
                    const devName = parts[0];
                    const devType = parts[1];
                    const devState = parts[2];
                    const connName = parts.slice(3).join(":");
                    if (devState === "connected") {
                        if (devType === "wifi" && devName !== "ap0" && devName !== hsIface) {
                            detectedType = "wifi";
                            detectedConn = connName;
                            detectedDev = devName;
                            break;
                        } else if (devType === "ethernet" && detectedType === "none") {
                            detectedType = "ethernet";
                            detectedConn = connName;
                            detectedDev = devName;
                        }
                    }
                }

                if (detectedType === "none" && hsActive) {
                    detectedType = "hotspot";
                    detectedConn = hsSsid.length > 0 ? hsSsid : "Hotspot";
                    detectedDev = hsIface;
                }

                let detectedSig = 0;
                const sigLine = (sigSplit[1] || "").trim();
                if (sigLine.indexOf("yes:") === 0) {
                    const parsed = parseInt(sigLine.slice(4), 10);
                    if (!isNaN(parsed))
                        detectedSig = Math.max(0, Math.min(100, parsed));
                }

                root.hotspotActive = hsActive;
                root.hotspotSsid = hsActive ? (hsSsid.length > 0 ? hsSsid : "Hotspot") : "";
                root.netType = detectedType;
                root.netConnection = detectedConn;
                root.netDevice = detectedDev;
                root.netSignal = (detectedType === "wifi") ? detectedSig : 0;

                if (detectedType === "none" || detectedDev.length === 0) {
                    root.netRxBps = 0;
                    root.netTxBps = 0;
                    root.prevRxBytes = -1;
                    root.prevTxBytes = -1;
                    root.prevNetDevice = "";
                }
            }
        }
    }

    Timer {
        interval: 5000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (!nmcliProcess.running)
                nmcliProcess.running = true;
        }
    }

    Process {
        id: netSpeedProc
        command: [
            "sh", "-c",
            "cat /sys/class/net/\"$1\"/statistics/rx_bytes /sys/class/net/\"$1\"/statistics/tx_bytes 2>/dev/null",
            "sh", root.netDevice
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                if (lines.length < 2) {
                    root.netRxBps = 0;
                    root.netTxBps = 0;
                    return;
                }
                const rx = parseFloat(lines[0]);
                const tx = parseFloat(lines[1]);
                const now = Date.now();
                if (isNaN(rx) || isNaN(tx))
                    return;

                if (root.prevNetDevice === root.netDevice && root.prevRxBytes >= 0 && root.prevSampleMs > 0) {
                    const dt = (now - root.prevSampleMs) / 1000.0;
                    if (dt > 0.2) {
                        const dRx = rx - root.prevRxBytes;
                        const dTx = tx - root.prevTxBytes;
                        root.netRxBps = dRx >= 0 ? (dRx / dt) : 0;
                        root.netTxBps = dTx >= 0 ? (dTx / dt) : 0;
                    }
                } else {
                    root.netRxBps = 0;
                    root.netTxBps = 0;
                }

                root.prevNetDevice = root.netDevice;
                root.prevRxBytes = rx;
                root.prevTxBytes = tx;
                root.prevSampleMs = now;
            }
        }
    }

    Timer {
        interval: 2000
        running: root.netType !== "none" && root.netDevice.length > 0
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (!netSpeedProc.running)
                netSpeedProc.running = true;
        }
    }

    // -------------------------------------------------------------------------
    // Google Drive Sync State (waybar-gdrive-sync 4s poll)
    // -------------------------------------------------------------------------
    property string gdriveText: ""
    property string gdriveTooltip: ""
    property string gdriveClass: "disabled"

    Process {
        id: gdriveProcess
        command: ["/home/HoaHung/.local/bin/waybar-gdrive-sync"]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = text.trim();
                if (!raw) {
                    root.gdriveText = "";
                    root.gdriveClass = "disabled";
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    root.gdriveText = parsed.text || "";
                    root.gdriveTooltip = parsed.tooltip || "";
                    root.gdriveClass = parsed.class || "idle";
                } catch (e) {
                    root.gdriveText = "";
                    root.gdriveClass = "disabled";
                }
            }
        }
    }

    Timer {
        interval: 4000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (!gdriveProcess.running)
                gdriveProcess.running = true;
        }
    }

    // -------------------------------------------------------------------------
    // UPower Battery State
    // -------------------------------------------------------------------------
    readonly property var battery: UPower.displayDevice
    readonly property bool hasBattery: battery !== null && battery.isPresent && battery.type === UPowerDeviceType.Battery
    readonly property int batteryPct: hasBattery ? Math.round(battery.percentage * 100) : 0
    readonly property bool batteryCharging: hasBattery && (
        battery.state === UPowerDeviceState.Charging ||
        battery.state === UPowerDeviceState.FullyCharged ||
        battery.state === UPowerDeviceState.PendingCharge
    )
    readonly property string batteryIcon: {
        if (batteryCharging)
            return "󰃨";
        if (batteryPct >= 85)
            return "";
        if (batteryPct >= 60)
            return "";
        if (batteryPct >= 35)
            return "";
        if (batteryPct >= 15)
            return "";
        return "";
    }
    readonly property color batteryColor: {
        if (batteryCharging)
            return Theme.green;
        if (batteryPct <= 15)
            return Theme.red;
        if (batteryPct <= 30)
            return Theme.yellow;
        return Theme.text;
    }

    readonly property string batteryTooltipText: {
        if (!hasBattery)
            return "";
        if (battery.state === UPowerDeviceState.FullyCharged)
            return "Fully Charged · " + batteryPct + "%";
        if (batteryCharging)
            return "Charging · " + batteryPct + "%";
        return "Discharging · " + batteryPct + "%";
    }

    // -------------------------------------------------------------------------
    // 1. Horizontal System Tray + Google Drive Icon Pill
    // -------------------------------------------------------------------------
    TrayMenuPopup {
        id: trayMenuPopup
        hostWindow: root.parentWindow
    }

    Rectangle {
        id: trayAndDrivePill
        visible: trayRepeater.count > 0 || root.gdriveVisible
        implicitHeight: Theme.pillHeight
        implicitWidth: visible ? (trayRow.implicitWidth + Theme.spaceSm * 2) : 0
        radius: Theme.radiusLg
        color: Theme.surfaceTranslucent
        border.width: Theme.borderWidth
        border.color: root.driveOpen ? Theme.accent : Theme.glassBorder

        Behavior on implicitWidth {
            Anim { kind: "spatial" }
        }
        Behavior on border.color {
            CAnim { kind: "effects" }
        }

        RowLayout {
            id: trayRow
            anchors.centerIn: parent
            spacing: Theme.spaceXs

            Repeater {
                id: trayRepeater
                model: SystemTray.items

                delegate: Rectangle {
                    id: trayItem
                    required property SystemTrayItem modelData

                    readonly property bool iconMissing: !trayItem.modelData.icon
                        || trayIcon.source.toString().length === 0
                        || trayIcon.status === Image.Error
                        || (trayIcon.status === Image.Ready && trayIcon.backer.implicitWidth <= 0)
                    readonly property string trayMeta: (
                        (trayItem.modelData.id || "") + " " +
                        (trayItem.modelData.title || "") + " " +
                        (trayItem.modelData.tooltipTitle || "") + " " +
                        (trayItem.modelData.icon || "")
                    ).toLowerCase()
                    readonly property bool isFcitx: trayMeta.indexOf("fcitx") !== -1 || trayMeta.indexOf("keyboard") !== -1
                    readonly property bool isVietnamese: root.isVietnamese
                        || (isFcitx && (trayMeta.indexOf("unikey") !== -1 || trayMeta.indexOf("bamboo") !== -1 || trayMeta.indexOf("viet") !== -1))
                    readonly property string fallbackGlyph: isFcitx ? "" : "󰀻"

                    onTrayMetaChanged: {
                        if (isFcitx)
                            root.refreshFcitx();
                    }

                    width: isFcitx ? Math.max(28, imBadgeText.implicitWidth + 8) : 22
                    height: 22
                    implicitWidth: width
                    implicitHeight: height
                    radius: isFcitx ? Theme.radiusSm : Theme.radiusPill
                    color: trayMouse.containsMouse ? Theme.surfaceHover : "transparent"
                    scale: trayMouse.pressed ? Theme.pressScale : 1.0

                    Behavior on color {
                        CAnim { kind: "effectsFast" }
                    }
                    Behavior on scale {
                        Anim { kind: "spatialFast" }
                    }

                    function openMenu() {
                        if (!trayItem.modelData.hasMenu || !root.parentWindow)
                            return;
                        trayMenuPopup.openFor(trayItem, trayItem.modelData);
                    }

                    IconImage {
                        id: trayIcon
                        anchors.centerIn: parent
                        source: trayItem.modelData.icon
                        implicitSize: Theme.iconSizeMd
                        visible: !trayItem.isFcitx && !trayItem.iconMissing
                    }

                    Text {
                        id: trayFallback
                        anchors.centerIn: parent
                        visible: !trayItem.isFcitx && trayItem.iconMissing
                        text: trayItem.fallbackGlyph
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeMd
                        color: Theme.text
                    }

                    Text {
                        id: imBadgeText
                        anchors.centerIn: parent
                        visible: trayItem.isFcitx
                        text: trayItem.isVietnamese ? "VIE" : "ENG"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSm
                        font.weight: Font.DemiBold
                        color: trayItem.isVietnamese ? Theme.accent : Theme.text

                        Behavior on color {
                            CAnim { kind: "effectsFast" }
                        }
                    }

                    MouseArea {
                        id: trayMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

                        onClicked: function(mouse) {
                            if (mouse.button === Qt.LeftButton) {
                                if ((trayItem.modelData.onlyMenu
                                        || typeof trayItem.modelData.activate !== "function")
                                    && trayItem.modelData.hasMenu) {
                                    trayItem.openMenu();
                                } else {
                                    trayItem.modelData.activate();
                                    if (trayItem.isFcitx)
                                        fcitxRefreshDelay.restart();
                                }
                            } else if (mouse.button === Qt.MiddleButton) {
                                trayItem.modelData.secondaryActivate();
                                if (trayItem.isFcitx)
                                    fcitxRefreshDelay.restart();
                            } else if (mouse.button === Qt.RightButton) {
                                if (trayItem.modelData.hasMenu)
                                    trayItem.openMenu();
                                else
                                    trayItem.modelData.activate();
                            }
                        }
                    }
                }
            }

            Rectangle {
                visible: trayRepeater.count > 0 && root.gdriveVisible
                implicitWidth: 1
                implicitHeight: 14
                color: Theme.surface1
            }

            Rectangle {
                id: driveBtn
                visible: root.gdriveVisible
                implicitWidth: 24
                implicitHeight: 22
                radius: Theme.radiusPill
                scale: driveMouse.pressed ? Theme.pressScale : 1.0
                color: (driveMouse.containsMouse || root.driveOpen) ? Theme.surfaceHover : "transparent"

                Behavior on scale {
                    Anim { kind: "spatialFast" }
                }
                Behavior on color {
                    CAnim { kind: "effectsFast" }
                }

                Text {
                    anchors.centerIn: parent
                    text: "󰊶"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeMd
                    color: {
                        if (root.gdriveClass === "syncing")
                            return Theme.accent;
                        if (root.gdriveClass === "error")
                            return Theme.red;
                        if (root.gdriveClass === "synced")
                            return Theme.green;
                        return Theme.text;
                    }

                    Behavior on color {
                        CAnim { kind: "effects" }
                    }
                }

                MouseArea {
                    id: driveMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.RightButton

                    onClicked: function(mouse) {
                        if (mouse.button === Qt.LeftButton) {
                            if (root.popoutHost)
                                root.popoutHost.toggle("drive", driveBtn);
                        } else if (mouse.button === Qt.RightButton) {
                            Quickshell.execDetached(["nautilus", "/run/media/HoaHung/08444857444849A0/Google Drive"]);
                        }
                    }

                    onContainsMouseChanged: {
                        if (containsMouse && root.popoutHost)
                            root.popoutHost.switchIfOpen("drive", driveBtn);
                    }
                }
            }
        }
    }

    // -------------------------------------------------------------------------
    // 2. Unified Quick Settings Cluster (Wi-Fi + Audio + Battery)
    // -------------------------------------------------------------------------
    Rectangle {
        id: quickSettingsCluster

        readonly property bool isLowBattery: root.hasBattery && !root.batteryCharging && root.batteryPct <= 15
        readonly property string netTooltipText: {
            const speedSuffix = " · ↓" + root.formatNetSpeed(root.netRxBps) + "/s ↑" + root.formatNetSpeed(root.netTxBps) + "/s";
            const hotspotSuffix = (root.hotspotActive && root.netType !== "hotspot")
                ? " · Hotspot: " + (root.hotspotSsid.length > 0 ? root.hotspotSsid : "Active")
                : "";
            if (root.netType === "hotspot") {
                const name = root.netConnection.length > 0 ? root.netConnection : "Hotspot";
                return "Hotspot: " + name + speedSuffix;
            }
            if (root.netType === "wifi") {
                const name = root.netConnection.length > 0 ? root.netConnection : "Wi-Fi";
                return name + " (" + root.netSignal + "%)" + hotspotSuffix + speedSuffix;
            }
            if (root.netType === "ethernet")
                return (root.netConnection.length > 0 ? root.netConnection : "Ethernet") + hotspotSuffix + speedSuffix;
            return "Disconnected";
        }

        implicitHeight: Theme.pillHeight
        implicitWidth: qsClusterRow.implicitWidth + Theme.spaceMd * 2
        radius: Theme.radiusLg
        scale: (clusterMouse.pressed || audioMouse.pressed) ? Theme.pressScale : 1.0
        color: clusterHover.hovered ? Theme.surfaceHover : Theme.surfaceTranslucent
        border.width: Theme.borderWidth
        border.color: isLowBattery ? Theme.red : (clusterHover.hovered ? Theme.accent : Theme.glassBorder)

        Behavior on implicitWidth {
            Anim { kind: "spatial" }
        }
        Behavior on scale {
            Anim { kind: "spatialFast" }
        }
        Behavior on color {
            CAnim { kind: "effects" }
        }
        Behavior on border.color {
            CAnim { kind: "effects" }
        }

        HoverHandler {
            id: clusterHover
        }

        MouseArea {
            id: clusterMouse
            anchors.fill: parent
            z: 0
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton

            onClicked: function(mouse) {
                if (mouse.button === Qt.LeftButton) {
                    Quickshell.execDetached(["ags", "toggle", "quick-settings"]);
                } else if (mouse.button === Qt.RightButton) {
                    Quickshell.execDetached(["ags", "toggle", "power-menu"]);
                }
            }
        }

        RowLayout {
            id: qsClusterRow
            z: 1
            anchors.centerIn: parent
            spacing: Theme.spaceSm

            // Wi-Fi / Network Icon + Live Speed
            Item {
                id: netSegment
                implicitWidth: netRow.implicitWidth
                implicitHeight: Theme.pillHeight

                HoverHandler {
                    id: netHover
                }

                RowLayout {
                    id: netRow
                    anchors.centerIn: parent
                    spacing: 5

                    WifiSignalIcon {
                        Layout.alignment: Qt.AlignVCenter
                        netType: root.netType
                        signal: root.netSignal
                        hotspotActive: root.hotspotActive
                    }

                    Text {
                        id: netSpeedLabel
                        visible: root.netType !== "none"
                        Layout.alignment: Qt.AlignVCenter
                        text: root.formatNetSpeed(Math.max(root.netRxBps, root.netTxBps)) + "/s"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeMd
                        font.weight: Font.Normal
                        color: Theme.text
                    }
                }

                PopupWindow {
                    visible: netHover.hovered || netTipLoader.active
                    color: "transparent"
                    implicitWidth: (netTipLoader.active ? netTipLoader.implicitWidth : 80) + 8
                    implicitHeight: (netTipLoader.active ? netTipLoader.implicitHeight : 24) + 12

                    anchor.item: netSegment
                    anchor.edges: Edges.Bottom
                    anchor.gravity: Edges.Bottom
                    anchor.margins.top: 0

                    LazyTransitionLoader {
                        id: netTipLoader
                        shouldBeActive: netHover.hovered

                        sourceComponent: Component {
                            Rectangle {
                                x: 4
                                y: 8
                                implicitWidth: netTipLabel.implicitWidth + Theme.spaceMd * 2
                                implicitHeight: netTipLabel.implicitHeight + Theme.spaceXs * 2
                                radius: Theme.radiusMd
                                color: Theme.surfaceElevated
                                border.width: Theme.borderWidth
                                border.color: Theme.borderColor
                                scale: netHover.hovered ? 1.0 : 0.96
                                transformOrigin: Item.Top

                                Behavior on scale {
                                    Anim { kind: "spatialFast" }
                                }

                                Text {
                                    id: netTipLabel
                                    anchors.centerIn: parent
                                    text: quickSettingsCluster.netTooltipText
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeSm
                                    color: Theme.text
                                }
                            }
                        }
                    }
                }
            }

            // Audio Icon + %
            Item {
                id: audioSegment
                implicitWidth: audioLabel.implicitWidth
                implicitHeight: Theme.pillHeight

                Text {
                    id: audioLabel
                    anchors.centerIn: parent
                    text: root.audioIcon + " " + root.audioVolumePct + "%"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeMd
                    color: root.audioMuted ? Theme.subtext0 : Theme.text

                    Behavior on color {
                        CAnim { kind: "effects" }
                    }
                }

                MouseArea {
                    id: audioMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

                    onClicked: function(mouse) {
                        if (mouse.button === Qt.LeftButton) {
                            Quickshell.execDetached(["ags", "toggle", "quick-settings"]);
                        } else if (mouse.button === Qt.RightButton) {
                            Quickshell.execDetached(["ags", "toggle", "audio-menu"]);
                        } else if (mouse.button === Qt.MiddleButton && root.audioSink && root.audioSink.audio) {
                            root.audioSink.audio.muted = !root.audioSink.audio.muted;
                        }
                    }

                    property var audioWheelState: ({ accum: 0 })

                    onWheel: function(wheel) {
                        if (!root.audioSink || !root.audioSink.audio)
                            return;
                        const step = Theme.consumeWheelStep(audioMouse.audioWheelState, wheel);
                        if (step !== 0) {
                            const nextVol = Math.max(0.0, Math.min(1.0, root.audioSink.audio.volume + step * 0.05));
                            root.audioSink.audio.volume = nextVol;
                        }
                    }
                }
            }

            // Battery Icon + %
            Item {
                id: batterySegment
                visible: root.hasBattery
                implicitWidth: visible ? batteryLabel.implicitWidth : 0
                implicitHeight: Theme.pillHeight

                HoverHandler {
                    id: batteryHover
                }

                Text {
                    id: batteryLabel
                    anchors.centerIn: parent
                    text: root.batteryIcon + " " + root.batteryPct + "%"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeMd
                    color: root.batteryColor

                    Behavior on color {
                        CAnim { kind: "effects" }
                    }
                }

                PopupWindow {
                    visible: (batteryHover.hovered && root.batteryTooltipText.length > 0) || batteryTipLoader.active
                    color: "transparent"
                    implicitWidth: (batteryTipLoader.active ? batteryTipLoader.implicitWidth : 80) + 8
                    implicitHeight: (batteryTipLoader.active ? batteryTipLoader.implicitHeight : 24) + 12

                    anchor.item: batterySegment
                    anchor.edges: Edges.Bottom
                    anchor.gravity: Edges.Bottom
                    anchor.margins.top: 0

                    LazyTransitionLoader {
                        id: batteryTipLoader
                        shouldBeActive: batteryHover.hovered && root.batteryTooltipText.length > 0

                        sourceComponent: Component {
                            Rectangle {
                                x: 4
                                y: 8
                                implicitWidth: batteryTipLabel.implicitWidth + Theme.spaceMd * 2
                                implicitHeight: batteryTipLabel.implicitHeight + Theme.spaceXs * 2
                                radius: Theme.radiusMd
                                color: Theme.surfaceElevated
                                border.width: Theme.borderWidth
                                border.color: Theme.borderColor
                                scale: batteryHover.hovered ? 1.0 : 0.96
                                transformOrigin: Item.Top

                                Behavior on scale {
                                    Anim { kind: "spatialFast" }
                                }

                                Text {
                                    id: batteryTipLabel
                                    anchors.centerIn: parent
                                    text: root.batteryTooltipText
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeSm
                                    color: Theme.text
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
