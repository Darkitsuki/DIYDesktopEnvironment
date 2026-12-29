pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower
import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts
import ".."
import "../services"

RowLayout {
    id: root

    required property var parentWindow
    required property var popoutHost

    readonly property bool trayVisible: ShellConfig.showTray && trayRepeater.count > 0
    readonly property bool gdriveVisible: ShellConfig.showGdrive && TrayStatusService.gdriveText.length > 0 && TrayStatusService.gdriveClass !== "disabled"
    readonly property bool driveOpen: root.popoutHost !== null
        && root.popoutHost.isOpen
        && root.popoutHost.activeKind === "drive"

    Binding {
        target: root.popoutHost
        property: "gdriveText"
        value: TrayStatusService.gdriveText
        when: root.popoutHost !== null
    }
    Binding {
        target: root.popoutHost
        property: "gdriveTooltip"
        value: TrayStatusService.gdriveTooltip
        when: root.popoutHost !== null
    }
    Binding {
        target: root.popoutHost
        property: "gdriveClass"
        value: TrayStatusService.gdriveClass
        when: root.popoutHost !== null
    }

    spacing: Theme.spaceSm

    // -------------------------------------------------------------------------
    // PipeWire Audio State (shared AudioService singleton)
    // -------------------------------------------------------------------------
    readonly property string audioIcon: {
        if (AudioService.sinkMuted)
            return "";
        if (AudioService.sinkVolumePct >= 66)
            return "";
        if (AudioService.sinkVolumePct >= 33)
            return "";
        return "";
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
        visible: root.trayVisible || root.gdriveVisible
        implicitHeight: Theme.pillHeight
        implicitWidth: visible ? (trayRow.implicitWidth + Theme.spaceSm * 2) : 0
        radius: Theme.radiusLg
        color: Theme.surfaceTranslucent
        border.width: 0

        Behavior on implicitWidth {
            Anim { kind: "spatial" }
        }

        RowLayout {
            id: trayRow
            anchors.centerIn: parent
            spacing: Theme.spaceXs

            RowLayout {
                id: trayItemsRow
                visible: ShellConfig.showTray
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
                    readonly property bool isVietnamese: TrayStatusService.isVietnamese
                        || (isFcitx && (trayMeta.indexOf("unikey") !== -1 || trayMeta.indexOf("bamboo") !== -1 || trayMeta.indexOf("viet") !== -1))
                    readonly property string fallbackGlyph: isFcitx ? "" : "󰀻"

                    onTrayMetaChanged: {
                        if (isFcitx)
                            TrayStatusService.refreshFcitx();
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
                                        TrayStatusService.scheduleFcitxRefresh();
                                }
                            } else if (mouse.button === Qt.MiddleButton) {
                                trayItem.modelData.secondaryActivate();
                                if (trayItem.isFcitx)
                                    TrayStatusService.scheduleFcitxRefresh();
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
            }

            Rectangle {
                visible: root.trayVisible && root.gdriveVisible
                implicitWidth: 1
                implicitHeight: 12
                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.14)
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
                        if (TrayStatusService.gdriveClass === "syncing")
                            return Theme.accent;
                        if (TrayStatusService.gdriveClass === "error")
                            return Theme.red;
                        if (TrayStatusService.gdriveClass === "synced")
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
                            const gdriveDir = EnvConfig.sdCardMount.length > 0
                                ? (EnvConfig.sdCardMount + "/Google Drive")
                                : EnvConfig.homeDir;
                            if (gdriveDir.length > 0)
                                Quickshell.execDetached(["nautilus", gdriveDir]);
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
        readonly property bool showNet: ShellConfig.showNetwork
        readonly property bool showAudio: ShellConfig.showAudio
        readonly property bool showBattery: ShellConfig.showBattery && root.hasBattery
        visible: ShellConfig.showQuickSettings && (showNet || showAudio || showBattery)

        readonly property bool isLowBattery: root.hasBattery && !root.batteryCharging && root.batteryPct <= 15
        readonly property string netTooltipText: {
            const speedSuffix = " · ↓" + NetworkService.formatNetSpeed(NetworkService.netRxBps) + "/s ↑" + NetworkService.formatNetSpeed(NetworkService.netTxBps) + "/s";
            const hotspotSuffix = (NetworkService.hotspotActive && NetworkService.netType !== "hotspot")
                ? " · Hotspot: " + (NetworkService.hotspotSsid.length > 0 ? NetworkService.hotspotSsid : "Active")
                : "";
            if (NetworkService.netType === "hotspot") {
                const name = NetworkService.netConnection.length > 0 ? NetworkService.netConnection : "Hotspot";
                return "Hotspot: " + name + speedSuffix;
            }
            if (NetworkService.netType === "wifi") {
                const name = NetworkService.netConnection.length > 0 ? NetworkService.netConnection : "Wi-Fi";
                return name + " (" + NetworkService.netSignal + "%)" + hotspotSuffix + speedSuffix;
            }
            if (NetworkService.netType === "ethernet")
                return (NetworkService.netConnection.length > 0 ? NetworkService.netConnection : "Ethernet") + hotspotSuffix + speedSuffix;
            return "Disconnected";
        }

        implicitHeight: Theme.pillHeight
        implicitWidth: qsClusterRow.implicitWidth + Theme.spaceMd * 2
        radius: Theme.radiusLg
        scale: (clusterMouse.pressed || audioMouse.pressed) ? Theme.pressScale : 1.0
        color: clusterHover.hovered ? Theme.surfaceHover : Theme.surfaceTranslucent
        border.width: isLowBattery ? Theme.borderWidth : 0
        border.color: isLowBattery ? Theme.red : "transparent"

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
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

            onClicked: function(mouse) {
                if (mouse.button === Qt.LeftButton) {
                    Quickshell.execDetached(["quickshell", "ipc", "call", "popups", "toggleQuickSettings"]);
                } else if (mouse.button === Qt.RightButton) {
                    Quickshell.execDetached(["quickshell", "ipc", "call", "popups", "togglePowerMenu"]);
                } else if (mouse.button === Qt.MiddleButton) {
                    Quickshell.execDetached(["quickshell", "ipc", "call", "settings", "toggle"]);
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
                visible: quickSettingsCluster.showNet
                implicitWidth: visible ? netRow.implicitWidth : 0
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
                        netType: NetworkService.netType
                        signal: NetworkService.netSignal
                        hotspotActive: NetworkService.hotspotActive
                    }

                    Text {
                        id: netSpeedLabel
                        visible: NetworkService.netType !== "none"
                        Layout.alignment: Qt.AlignVCenter
                        Layout.minimumWidth: 48
                        horizontalAlignment: Text.AlignRight
                        text: NetworkService.formatNetSpeed(Math.max(NetworkService.netRxBps, NetworkService.netTxBps)) + "/s"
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
                                border.width: 0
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

            Rectangle {
                visible: quickSettingsCluster.showNet && (quickSettingsCluster.showAudio || quickSettingsCluster.showBattery)
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: 1
                implicitHeight: 10
                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.14)
            }

            // Audio Icon + %
            Item {
                id: audioSegment
                visible: quickSettingsCluster.showAudio
                implicitWidth: visible ? (audioLabel.implicitWidth + 12) : 0
                implicitHeight: Theme.pillHeight

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 20
                    radius: Theme.radiusMd
                    color: audioMouse.containsMouse
                        ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.42)
                        : "transparent"

                    Behavior on color {
                        CAnim { kind: "effectsFast" }
                    }
                }

                Text {
                    id: audioLabel
                    anchors.centerIn: parent
                    text: root.audioIcon + " " + AudioService.sinkVolumePct + "%"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeMd
                    color: AudioService.sinkMuted ? Theme.subtext0 : Theme.text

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
                            Quickshell.execDetached(["quickshell", "ipc", "call", "popups", "toggleQuickSettings"]);
                        } else if (mouse.button === Qt.RightButton) {
                            Quickshell.execDetached(["quickshell", "ipc", "call", "popups", "toggleAudioMenu"]);
                        } else if (mouse.button === Qt.MiddleButton) {
                            AudioService.toggleSinkMute();
                        }
                    }

                    property var audioWheelState: ({ accum: 0 })

                    onWheel: function(wheel) {
                        if (!AudioService.defaultSinkNode || !AudioService.defaultSinkNode.audio)
                            return;
                        const step = Theme.consumeWheelStep(audioMouse.audioWheelState, wheel);
                        if (step !== 0) {
                            AudioService.setSinkVolume(AudioService.sinkVolumePct + step * 5);
                        }
                    }
                }
            }

            Rectangle {
                visible: quickSettingsCluster.showAudio && quickSettingsCluster.showBattery
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: 1
                implicitHeight: 10
                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.14)
            }

            // Battery Icon + %
            Item {
                id: batterySegment
                visible: quickSettingsCluster.showBattery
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
                                border.width: 0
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
