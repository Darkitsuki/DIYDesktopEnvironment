pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import QtQuick
import QtQuick.Layouts
import ".."

RowLayout {
    id: root

    required property var parentWindow
    required property var popoutHost

    readonly property bool overflowOpen: root.popoutHost !== null
        && root.popoutHost.isOpen
        && root.popoutHost.activeKind === "overflow"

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
    // Network State (nmcli 5s poll)
    // -------------------------------------------------------------------------
    property string netType: "none"
    property string netConnection: ""

    Process {
        id: nmcliProcess
        command: ["nmcli", "-t", "-f", "TYPE,STATE,CONNECTION", "device"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                let detectedType = "none";
                let detectedConn = "";
                for (let i = 0; i < lines.length; i++) {
                    const parts = lines[i].split(":");
                    if (parts.length < 3)
                        continue;
                    const devType = parts[0];
                    const devState = parts[1];
                    const connName = parts.slice(2).join(":");
                    if (devState === "connected") {
                        if (devType === "wifi") {
                            detectedType = "wifi";
                            detectedConn = connName;
                            break;
                        } else if (devType === "ethernet" && detectedType === "none") {
                            detectedType = "ethernet";
                            detectedConn = connName;
                        }
                    }
                }
                root.netType = detectedType;
                root.netConnection = detectedConn;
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
    // 1. Tray & Google Drive Overflow Button (⌄)
    // -------------------------------------------------------------------------
    Rectangle {
        id: overflowBtn
        implicitWidth: 32
        implicitHeight: Theme.pillHeight
        radius: Theme.radiusLg
        scale: overflowMouse.pressed ? Theme.pressScale : 1.0
        color: (overflowMouse.containsMouse || root.overflowOpen) ? Theme.surfaceHover : Theme.surfaceTranslucent
        border.width: Theme.borderWidth
        border.color: (overflowMouse.containsMouse || root.overflowOpen) ? Theme.accent : Theme.glassBorder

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
            anchors.verticalCenterOffset: root.overflowOpen ? 1 : -2
            text: "⌄"
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeLg
            color: (overflowMouse.containsMouse || root.overflowOpen) ? Theme.accent : Theme.subtext1
            rotation: root.overflowOpen ? 180 : 0

            Behavior on rotation {
                Anim { kind: "spatialFast" }
            }
            Behavior on color {
                CAnim { kind: "effectsFast" }
            }
        }

        Rectangle {
            id: gdriveStatusDot
            visible: root.gdriveClass === "syncing" || root.gdriveClass === "error"
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: 5
            anchors.rightMargin: 5
            width: 5
            height: 5
            radius: 2.5
            color: root.gdriveClass === "error" ? Theme.red : Theme.accent
        }

        MouseArea {
            id: overflowMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (root.popoutHost)
                    root.popoutHost.toggle("overflow", overflowBtn);
            }
            onContainsMouseChanged: {
                if (containsMouse && root.popoutHost)
                    root.popoutHost.switchIfOpen("overflow", overflowBtn);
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
            if (root.netType === "wifi")
                return root.netConnection.length > 0 ? root.netConnection : "Wi-Fi Connected";
            if (root.netType === "ethernet")
                return "Ethernet";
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

            // Wi-Fi / Network Icon
            Item {
                id: netSegment
                implicitWidth: netIcon.implicitWidth
                implicitHeight: Theme.pillHeight

                HoverHandler {
                    id: netHover
                }

                Text {
                    id: netIcon
                    anchors.centerIn: parent
                    text: {
                        if (root.netType === "wifi")
                            return "";
                        if (root.netType === "ethernet")
                            return "󰈀";
                        return "⚠";
                    }
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeMd
                    color: root.netType === "none" ? Theme.yellow : Theme.text

                    Behavior on color {
                        CAnim { kind: "effects" }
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

                    onWheel: function(wheel) {
                        if (!root.audioSink || !root.audioSink.audio)
                            return;
                        const step = wheel.angleDelta.y > 0 ? 0.05 : (wheel.angleDelta.y < 0 ? -0.05 : 0);
                        if (step !== 0) {
                            const nextVol = Math.max(0.0, Math.min(1.0, root.audioSink.audio.volume + step));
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
