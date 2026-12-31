pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import ".."
import "../.."
import "../../services"

PanelWindow {
    id: root

    property bool isOpen: false
    property bool passwordInputActive: false
    signal openControlCenterRequested(string tab)
    signal openPowerMenuRequested()

    readonly property var focusedScreen: {
        const screens = Quickshell.screens;
        if (!screens || screens.length === 0)
            return null;
        const mon = Hyprland.focusedMonitor;
        if (mon) {
            for (let i = 0; i < screens.length; i++) {
                if (screens[i] && screens[i].name === mon.name)
                    return screens[i];
            }
        }
        return screens[0];
    }

    readonly property bool focusedHasFullscreen: {
        const mon = Hyprland.focusedMonitor;
        if (mon && mon.activeWorkspace)
            return !!mon.activeWorkspace.hasFullscreen;
        if (Hyprland.focusedWorkspace)
            return !!Hyprland.focusedWorkspace.hasFullscreen;
        return false;
    }

    onFocusedHasFullscreenChanged: {
        if (root.focusedHasFullscreen && root.isOpen)
            root.close();
    }

    function open(): void {
        root.isOpen = true;
    }

    function close(): void {
        root.passwordInputActive = false;
        root.isOpen = false;
    }

    function toggle(): void {
        if (root.isOpen)
            root.close();
        else
            root.open();
    }

    function cyclePowerProfile(): void {
        const profs = PowerThermalService.availableProfiles || [];
        if (profs.length === 0)
            return;
        const idx = profs.indexOf(PowerThermalService.activeProfile);
        const next = profs[(idx + 1) % profs.length];
        PowerThermalService.setPowerProfile(next);
    }

    function profileLabel(prof) {
        if (prof === "power-saver") return "Power Saver";
        if (prof === "performance") return "Performance";
        return "Balanced";
    }

    function profileIcon(prof) {
        if (prof === "power-saver") return "󰌪";
        if (prof === "performance") return "󰓅";
        return "󰗑";
    }

    screen: focusedScreen
    visible: root.isOpen || popupLoader.active
    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    WlrLayershell.namespace: "quickshell-quick-settings"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: !root.isOpen
        ? WlrKeyboardFocus.None
        : (root.passwordInputActive ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand)

    LazyTransitionLoader {
        id: popupLoader
        anchors.fill: parent
        shouldBeActive: root.isOpen

        sourceComponent: Component {
            Item {
                id: overlayRoot
                anchors.fill: parent
                focus: true

                property string activeLayer: "main"
                property string passwordTargetSsid: ""

                onPasswordTargetSsidChanged: {
                    root.passwordInputActive = (overlayRoot.passwordTargetSsid.length > 0);
                }

                function clearPasswordPrompt(): void {
                    overlayRoot.passwordTargetSsid = "";
                    overlayRoot.forceActiveFocus();
                }

                function returnToMain(): void {
                    overlayRoot.passwordTargetSsid = "";
                    overlayRoot.activeLayer = "main";
                    overlayRoot.forceActiveFocus();
                }

                function isSavedWifi(ssid): bool {
                    const list = NetworkService.savedWifiConnections;
                    if (!ssid || !list || typeof list.length !== "number")
                        return false;
                    for (let i = 0; i < list.length; i++) {
                        if (list[i] && list[i].name === ssid)
                            return true;
                    }
                    return false;
                }

                function isSecuredWifi(sec): bool {
                    const s = (sec || "").trim();
                    return s.length > 0 && s !== "--";
                }

                function wifiSignalIcon(sig): string {
                    if (sig >= 75) return "󰤨";
                    if (sig >= 50) return "󰤥";
                    if (sig >= 25) return "󰤢";
                    return "󰤟";
                }

                readonly property string btSubtitle: {
                    if (!NetworkService.btPowered)
                        return "Off";
                    const devs = NetworkService.btDevices;
                    if (!devs || typeof devs.length !== "number")
                        return "On";
                    let connectedCount = 0;
                    let firstConnectedName = "";
                    for (let i = 0; i < devs.length; i++) {
                        const d = devs[i];
                        if (d && d.connected) {
                            connectedCount += 1;
                            if (firstConnectedName.length === 0 && d.name)
                                firstConnectedName = String(d.name);
                        }
                    }
                    if (connectedCount === 1)
                        return firstConnectedName.length > 0 ? firstConnectedName : "Connected";
                    if (connectedCount > 1)
                        return connectedCount + " devices";
                    return "On";
                }

                readonly property int wifiNetworksCount: {
                    const list = NetworkService.wifiNetworks;
                    return (list && typeof list.length === "number") ? list.length : 0;
                }

                readonly property var filteredBtDevices: {
                    const list = NetworkService.btDevices;
                    const out = [];
                    if (!list || typeof list.length !== "number")
                        return out;
                    for (let i = 0; i < list.length; i++) {
                        const dev = list[i];
                        if (!dev)
                            continue;
                        if (NetworkService.hideUnnamedBle && NetworkService.isUnnamedBleDevice(dev))
                            continue;
                        out.push(dev);
                    }
                    return out;
                }

                Connections {
                    target: root
                    function onIsOpenChanged() {
                        if (!root.isOpen) {
                            overlayRoot.passwordTargetSsid = "";
                            overlayRoot.activeLayer = "main";
                        }
                    }
                }

                Connections {
                    target: NetworkService
                    function onWifiEnabledChanged() {
                        if (!NetworkService.wifiEnabled && overlayRoot.passwordTargetSsid.length > 0)
                            overlayRoot.clearPasswordPrompt();
                    }
                }

                Component.onCompleted: {
                    forceActiveFocus();
                    DisplayService.retain();
                    PowerThermalService.retain();
                    NetworkService.refreshWifi(false);
                    NetworkService.refreshBluetooth();
                    if (EnvConfig.hasHotspot)
                        NetworkService.refreshHotspotDetails();
                    AudioService.refreshAll();
                }

                Component.onDestruction: {
                    overlayRoot.passwordTargetSsid = "";
                    overlayRoot.activeLayer = "main";
                    root.passwordInputActive = false;
                    DisplayService.release();
                    PowerThermalService.release();
                }

                Keys.onEscapePressed: function(event) {
                    event.accepted = true;
                    if (overlayRoot.activeLayer === "wifi" && overlayRoot.passwordTargetSsid.length > 0) {
                        overlayRoot.clearPasswordPrompt();
                    } else if (overlayRoot.activeLayer !== "main") {
                        overlayRoot.returnToMain();
                    } else {
                        root.close();
                    }
                }

                // Click-outside dismissal
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.close()
                }

                // Compact top-right frosted-glass panel
                Rectangle {
                    id: panelCard
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.topMargin: Theme.barMargin + Theme.barHeight + 8
                    anchors.rightMargin: 12
                    width: 356
                    readonly property real activeContentHeight: {
                        if (overlayRoot.activeLayer === "wifi")
                            return wifiLayerCol.implicitHeight;
                        if (overlayRoot.activeLayer === "bt")
                            return btLayerCol.implicitHeight;
                        return mainLayerCol.implicitHeight;
                    }
                    implicitHeight: activeContentHeight + Theme.spaceMd * 2
                    radius: Theme.radiusLg
                    color: Theme.baseTranslucent
                    border.width: 0
                    clip: true
                    scale: root.isOpen ? 1.0 : 0.97
                    transformOrigin: Item.TopRight

                    Behavior on implicitHeight { Anim { kind: "spatialFast" } }
                    Behavior on scale { Anim { kind: "spatialFast" } }

                    // Absorb clicks inside panel
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.AllButtons
                    }

                    Item {
                        id: layerHost
                        anchors.fill: parent
                        anchors.margins: Theme.spaceMd

                        Item {
                            id: mainLayerWrap
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            implicitHeight: mainLayerCol.implicitHeight
                            visible: overlayRoot.activeLayer === "main" || opacity > 0.01
                            enabled: overlayRoot.activeLayer === "main"
                            opacity: overlayRoot.activeLayer === "main" ? 1.0 : 0.0

                            Behavior on opacity { Anim { kind: "effectsFast" } }

                            transform: Translate {
                                x: overlayRoot.activeLayer === "main" ? 0 : -18
                                Behavior on x { Anim { kind: "spatialFast" } }
                            }

                            ColumnLayout {
                                id: mainLayerCol
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.right: parent.right
                                spacing: Theme.spaceSm

                        // Utility Header
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Theme.spaceXs

                            // Battery Pill
                            Rectangle {
                                visible: PowerThermalService.batteryPresent
                                implicitWidth: batPillLabel.implicitWidth + Theme.spaceMd * 2
                                implicitHeight: 30
                                radius: Theme.radiusPill
                                border.width: 0
                                scale: batPillMouse.pressed ? Theme.pressScale : 1.0
                                color: batPillMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated

                                Behavior on scale { Anim { kind: "spatialFast" } }
                                Behavior on color { CAnim { kind: "effectsFast" } }

                                Text {
                                    id: batPillLabel
                                    anchors.centerIn: parent
                                    readonly property bool isChargingOrFull: {
                                        const st = (PowerThermalService.batteryStatus || "").toLowerCase();
                                        return st === "charging" || st === "full";
                                    }
                                    text: (isChargingOrFull ? "󰃨 " : "󰁹 ") + PowerThermalService.batteryPercent + "%"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSm
                                    color: isChargingOrFull
                                        ? Theme.green
                                        : (PowerThermalService.batteryPercent <= 15 ? Theme.red : Theme.subtext1)
                                }

                                MouseArea {
                                    id: batPillMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.close();
                                        root.openControlCenterRequested("power");
                                    }
                                }
                            }

                            Item { Layout.fillWidth: true }

                            // Settings Button
                            Rectangle {
                                implicitWidth: 30
                                implicitHeight: 30
                                radius: Theme.radiusPill
                                border.width: 0
                                scale: hdrSettingsMouse.pressed ? Theme.pressScale : 1.0
                                color: hdrSettingsMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated

                                Behavior on scale { Anim { kind: "spatialFast" } }
                                Behavior on color { CAnim { kind: "effectsFast" } }

                                Text {
                                    anchors.centerIn: parent
                                    text: "󰒓"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeMd
                                    color: Theme.subtext1
                                }

                                MouseArea {
                                    id: hdrSettingsMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.close();
                                        root.openControlCenterRequested("home");
                                    }
                                }
                            }

                            // Lock Button
                            Rectangle {
                                implicitWidth: 30
                                implicitHeight: 30
                                radius: Theme.radiusPill
                                border.width: 0
                                scale: hdrLockMouse.pressed ? Theme.pressScale : 1.0
                                color: hdrLockMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated

                                Behavior on scale { Anim { kind: "spatialFast" } }
                                Behavior on color { CAnim { kind: "effectsFast" } }

                                Text {
                                    anchors.centerIn: parent
                                    text: "󰌾"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeMd
                                    color: Theme.subtext1
                                }

                                MouseArea {
                                    id: hdrLockMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.close();
                                        PowerThermalService.lock();
                                    }
                                }
                            }

                            // Power Button
                            Rectangle {
                                implicitWidth: 30
                                implicitHeight: 30
                                radius: Theme.radiusPill
                                border.width: 0
                                scale: hdrPowerMouse.pressed ? Theme.pressScale : 1.0
                                color: hdrPowerMouse.containsMouse
                                    ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.20)
                                    : Theme.surfaceElevated

                                Behavior on scale { Anim { kind: "spatialFast" } }
                                Behavior on color { CAnim { kind: "effectsFast" } }

                                Text {
                                    anchors.centerIn: parent
                                    text: "󰐥"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeMd
                                    color: Theme.red
                                }

                                MouseArea {
                                    id: hdrPowerMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.close();
                                        root.openPowerMenuRequested();
                                    }
                                }
                            }
                        }

                        // 2-Column Quick Toggle Grid
                        GridLayout {
                            Layout.fillWidth: true
                            columns: 2
                            columnSpacing: Theme.spaceSm
                            rowSpacing: Theme.spaceSm

                            // 1. Wi-Fi Split Tile
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                implicitHeight: 52
                                radius: Theme.radiusMd
                                border.width: 0
                                clip: true
                                scale: (wifiTileMouse.pressed || wifiChevMouse.pressed) ? Theme.pressScale : 1.0
                                color: NetworkService.wifiEnabled
                                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, wifiTileMouse.containsMouse ? 0.28 : 0.22)
                                    : (wifiTileMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated)

                                Behavior on scale { Anim { kind: "spatialFast" } }
                                Behavior on color { CAnim { kind: "effectsFast" } }

                                RowLayout {
                                    anchors.fill: parent
                                    spacing: 0

                                    Item {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: Theme.spaceSm
                                            anchors.rightMargin: Theme.spaceXs
                                            anchors.topMargin: Theme.spaceSm
                                            anchors.bottomMargin: Theme.spaceSm
                                            spacing: Theme.spaceSm

                                            Text {
                                                Layout.preferredWidth: 22
                                                horizontalAlignment: Text.AlignHCenter
                                                text: NetworkService.wifiEnabled ? "󰤨" : "󰤭"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fontSizeLg
                                                color: NetworkService.wifiEnabled ? Theme.accent : Theme.subtext0
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 1
                                                Text {
                                                    Layout.fillWidth: true
                                                    elide: Text.ElideRight
                                                    text: "Wi-Fi"
                                                    font.family: Theme.fontFamilySans
                                                    font.pixelSize: Theme.fontSizeSm
                                                    font.weight: Font.DemiBold
                                                    color: Theme.text
                                                }
                                                Text {
                                                    Layout.fillWidth: true
                                                    elide: Text.ElideRight
                                                    text: !NetworkService.wifiEnabled
                                                        ? "Off"
                                                        : (NetworkService.netType === "wifi" && NetworkService.netConnection.length > 0
                                                            ? NetworkService.netConnection : "On")
                                                    font.family: Theme.fontFamilySans
                                                    font.pixelSize: Theme.fontSizeXs
                                                    color: Theme.subtext0
                                                }
                                            }
                                        }

                                        MouseArea {
                                            id: wifiTileMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                                            onClicked: function(mouse) {
                                                if (mouse.button === Qt.RightButton) {
                                                    root.close();
                                                    root.openControlCenterRequested("network");
                                                } else {
                                                    NetworkService.toggleWifi();
                                                }
                                            }
                                        }
                                    }

                                    Rectangle {
                                        Layout.alignment: Qt.AlignVCenter
                                        implicitWidth: 1
                                        implicitHeight: 22
                                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.14)
                                    }

                                    Rectangle {
                                        implicitWidth: 26
                                        Layout.fillHeight: true
                                        color: wifiChevMouse.containsMouse
                                            ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
                                            : "transparent"

                                        Behavior on color { CAnim { kind: "effectsFast" } }

                                        Text {
                                            anchors.centerIn: parent
                                            text: "›"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fontSizeMd
                                            color: Theme.subtext1
                                        }

                                        MouseArea {
                                            id: wifiChevMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                                            onClicked: function(mouse) {
                                                if (mouse.button === Qt.RightButton) {
                                                    root.close();
                                                    root.openControlCenterRequested("network");
                                                } else {
                                                    overlayRoot.passwordTargetSsid = "";
                                                    overlayRoot.activeLayer = "wifi";
                                                    NetworkService.refreshWifi(false);
                                                    NetworkService.refreshSavedWifi();
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // 2. Bluetooth Split Tile
                            Rectangle {
                                visible: NetworkService.btAvailable
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                implicitHeight: 52
                                radius: Theme.radiusMd
                                border.width: 0
                                clip: true
                                scale: (btTileMouse.pressed || btChevMouse.pressed) ? Theme.pressScale : 1.0
                                color: NetworkService.btPowered
                                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, btTileMouse.containsMouse ? 0.28 : 0.22)
                                    : (btTileMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated)

                                Behavior on scale { Anim { kind: "spatialFast" } }
                                Behavior on color { CAnim { kind: "effectsFast" } }

                                RowLayout {
                                    anchors.fill: parent
                                    spacing: 0

                                    Item {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: Theme.spaceSm
                                            anchors.rightMargin: Theme.spaceXs
                                            anchors.topMargin: Theme.spaceSm
                                            anchors.bottomMargin: Theme.spaceSm
                                            spacing: Theme.spaceSm

                                            Text {
                                                Layout.preferredWidth: 22
                                                horizontalAlignment: Text.AlignHCenter
                                                text: NetworkService.btPowered ? "󰂯" : "󰂲"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fontSizeLg
                                                color: NetworkService.btPowered ? Theme.accent : Theme.subtext0
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 1
                                                Text {
                                                    Layout.fillWidth: true
                                                    elide: Text.ElideRight
                                                    text: "Bluetooth"
                                                    font.family: Theme.fontFamilySans
                                                    font.pixelSize: Theme.fontSizeSm
                                                    font.weight: Font.DemiBold
                                                    color: Theme.text
                                                }
                                                Text {
                                                    Layout.fillWidth: true
                                                    elide: Text.ElideRight
                                                    text: overlayRoot.btSubtitle
                                                    font.family: Theme.fontFamilySans
                                                    font.pixelSize: Theme.fontSizeXs
                                                    color: Theme.subtext0
                                                }
                                            }
                                        }

                                        MouseArea {
                                            id: btTileMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                                            onClicked: function(mouse) {
                                                if (mouse.button === Qt.RightButton) {
                                                    root.close();
                                                    root.openControlCenterRequested("network");
                                                } else {
                                                    NetworkService.toggleBluetooth();
                                                }
                                            }
                                        }
                                    }

                                    Rectangle {
                                        Layout.alignment: Qt.AlignVCenter
                                        implicitWidth: 1
                                        implicitHeight: 22
                                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.14)
                                    }

                                    Rectangle {
                                        implicitWidth: 26
                                        Layout.fillHeight: true
                                        color: btChevMouse.containsMouse
                                            ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
                                            : "transparent"

                                        Behavior on color { CAnim { kind: "effectsFast" } }

                                        Text {
                                            anchors.centerIn: parent
                                            text: "›"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fontSizeMd
                                            color: Theme.subtext1
                                        }

                                        MouseArea {
                                            id: btChevMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                                            onClicked: function(mouse) {
                                                if (mouse.button === Qt.RightButton) {
                                                    root.close();
                                                    root.openControlCenterRequested("network");
                                                } else {
                                                    overlayRoot.passwordTargetSsid = "";
                                                    overlayRoot.activeLayer = "bt";
                                                    NetworkService.refreshBluetooth();
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // 3. Hotspot Tile (Optional)
                            Rectangle {
                                visible: EnvConfig.hasHotspot
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                implicitHeight: 52
                                radius: Theme.radiusMd
                                opacity: NetworkService.hotspotBusy ? 0.6 : 1.0
                                scale: hsTileMouse.pressed ? Theme.pressScale : 1.0
                                color: NetworkService.hotspotActive
                                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, hsTileMouse.containsMouse ? 0.28 : 0.22)
                                    : (hsTileMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated)
                                border.width: 0

                                Behavior on scale { Anim { kind: "spatialFast" } }
                                Behavior on color { CAnim { kind: "effectsFast" } }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: Theme.spaceSm
                                    spacing: Theme.spaceSm

                                    Text {
                                        Layout.preferredWidth: 22
                                        horizontalAlignment: Text.AlignHCenter
                                        text: "󰀃"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeLg
                                        color: NetworkService.hotspotActive ? Theme.accent : Theme.subtext0
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1
                                        Text {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            text: "Hotspot"
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: Theme.fontSizeSm
                                            font.weight: Font.DemiBold
                                            color: Theme.text
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            text: NetworkService.hotspotActive
                                                ? (NetworkService.hotspotSsid.length > 0 ? NetworkService.hotspotSsid : "Active")
                                                : "Off"
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: Theme.fontSizeXs
                                            color: Theme.subtext0
                                        }
                                    }
                                }

                                MouseArea {
                                    id: hsTileMouse
                                    anchors.fill: parent
                                    enabled: !NetworkService.hotspotBusy
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    onClicked: function(mouse) {
                                        if (mouse.button === Qt.RightButton) {
                                            root.close();
                                            root.openControlCenterRequested("network");
                                        } else {
                                            NetworkService.toggleHotspot();
                                        }
                                    }
                                }
                            }

                            // 4. Max Fan Boost Tile (Optional)
                            Rectangle {
                                visible: EnvConfig.hasFanBoost && PowerThermalService.fanBoostAvailable
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                implicitHeight: 52
                                radius: Theme.radiusMd
                                opacity: PowerThermalService.fanBoostBusy ? 0.6 : 1.0
                                scale: fanTileMouse.pressed ? Theme.pressScale : 1.0
                                color: PowerThermalService.fanBoostEnabled
                                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, fanTileMouse.containsMouse ? 0.28 : 0.22)
                                    : (fanTileMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated)
                                border.width: 0

                                Behavior on scale { Anim { kind: "spatialFast" } }
                                Behavior on color { CAnim { kind: "effectsFast" } }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: Theme.spaceSm
                                    spacing: Theme.spaceSm

                                    Text {
                                        Layout.preferredWidth: 22
                                        horizontalAlignment: Text.AlignHCenter
                                        text: "󰈐"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeLg
                                        color: PowerThermalService.fanBoostEnabled ? Theme.accent : Theme.subtext0
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1
                                        Text {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            text: "Max Fan"
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: Theme.fontSizeSm
                                            font.weight: Font.DemiBold
                                            color: Theme.text
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            text: PowerThermalService.fanRpmText.length > 0
                                                ? PowerThermalService.fanRpmText
                                                : (PowerThermalService.fanBoostEnabled ? "Boost" : "Auto")
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: Theme.fontSizeXs
                                            color: Theme.subtext0
                                        }
                                    }
                                }

                                MouseArea {
                                    id: fanTileMouse
                                    anchors.fill: parent
                                    enabled: !PowerThermalService.fanBoostBusy
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    onClicked: function(mouse) {
                                        if (mouse.button === Qt.RightButton) {
                                            root.close();
                                            root.openControlCenterRequested("power");
                                        } else {
                                            PowerThermalService.toggleFanBoost();
                                        }
                                    }
                                }
                            }

                            // 5. Theme Mode Tile
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                implicitHeight: 52
                                radius: Theme.radiusMd
                                scale: themeTileMouse.pressed ? Theme.pressScale : 1.0
                                color: ThemeHyprService.themeMode === "dynamic"
                                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, themeTileMouse.containsMouse ? 0.28 : 0.22)
                                    : (themeTileMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated)
                                border.width: 0

                                Behavior on scale { Anim { kind: "spatialFast" } }
                                Behavior on color { CAnim { kind: "effectsFast" } }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: Theme.spaceSm
                                    spacing: Theme.spaceSm

                                    Text {
                                        Layout.preferredWidth: 22
                                        horizontalAlignment: Text.AlignHCenter
                                        text: "󰏘"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeLg
                                        color: ThemeHyprService.themeMode === "dynamic" ? Theme.accent : Theme.subtext1
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1
                                        Text {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            text: "Theme"
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: Theme.fontSizeSm
                                            font.weight: Font.DemiBold
                                            color: Theme.text
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            text: ThemeHyprService.themeMode === "dynamic" ? "Dynamic" : "Static"
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: Theme.fontSizeXs
                                            color: Theme.subtext0
                                        }
                                    }
                                }

                                MouseArea {
                                    id: themeTileMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    onClicked: function(mouse) {
                                        if (mouse.button === Qt.RightButton) {
                                            root.close();
                                            root.openControlCenterRequested("appearance");
                                        } else {
                                            ThemeHyprService.setThemeMode(
                                                ThemeHyprService.themeMode === "dynamic" ? "static" : "dynamic"
                                            );
                                        }
                                    }
                                }
                            }

                            // 6. Power Profile Cycle Tile
                            Rectangle {
                                visible: PowerThermalService.powerProfilesAvailable && PowerThermalService.availableProfiles.length > 0
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                implicitHeight: 52
                                radius: Theme.radiusMd
                                opacity: PowerThermalService.profileBusy ? 0.6 : 1.0
                                scale: profTileMouse.pressed ? Theme.pressScale : 1.0
                                color: PowerThermalService.activeProfile === "performance"
                                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, profTileMouse.containsMouse ? 0.28 : 0.22)
                                    : (profTileMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated)
                                border.width: 0

                                Behavior on scale { Anim { kind: "spatialFast" } }
                                Behavior on color { CAnim { kind: "effectsFast" } }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: Theme.spaceSm
                                    spacing: Theme.spaceSm

                                    Text {
                                        Layout.preferredWidth: 22
                                        horizontalAlignment: Text.AlignHCenter
                                        text: root.profileIcon(PowerThermalService.activeProfile)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeLg
                                        color: Theme.accent
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1
                                        Text {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            text: "Profile"
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: Theme.fontSizeSm
                                            font.weight: Font.DemiBold
                                            color: Theme.text
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            text: root.profileLabel(PowerThermalService.activeProfile)
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: Theme.fontSizeXs
                                            color: Theme.subtext0
                                        }
                                    }
                                }

                                MouseArea {
                                    id: profTileMouse
                                    anchors.fill: parent
                                    enabled: !PowerThermalService.profileBusy
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    onClicked: function(mouse) {
                                        if (mouse.button === Qt.RightButton) {
                                            root.close();
                                            root.openControlCenterRequested("power");
                                        } else {
                                            root.cyclePowerProfile();
                                        }
                                    }
                                }
                            }
                        }

                        // Direct Borderless Sliders
                        ColumnLayout {
                            id: slidersCol
                            Layout.fillWidth: true
                            Layout.topMargin: 2
                            spacing: Theme.spaceSm

                            // Volume Slider Row
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Theme.spaceSm

                                Rectangle {
                                    implicitWidth: 28
                                    implicitHeight: 28
                                    radius: Theme.radiusSm
                                    color: AudioService.sinkMuted
                                        ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.18)
                                        : (qsVolMuteMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated)
                                    border.width: 0

                                    Behavior on color { CAnim { kind: "effectsFast" } }

                                    Text {
                                        anchors.centerIn: parent
                                        text: AudioService.sinkMuted ? "" : (AudioService.sinkVolumePct >= 66 ? "" : (AudioService.sinkVolumePct >= 33 ? "" : ""))
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSm
                                        color: AudioService.sinkMuted ? Theme.red : Theme.accent
                                    }

                                    MouseArea {
                                        id: qsVolMuteMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                                        onClicked: function(mouse) {
                                            if (mouse.button === Qt.RightButton) {
                                                root.close();
                                                root.openControlCenterRequested("sound");
                                            } else {
                                                AudioService.toggleSinkMute();
                                            }
                                        }
                                    }
                                }

                                Item {
                                    id: qsVolSlider
                                    Layout.fillWidth: true
                                    implicitHeight: 22
                                    readonly property real norm: Math.max(0, Math.min(1, AudioService.sinkVolumePct / 100.0))

                                    function applyX(px) {
                                        const ratio = Math.max(0, Math.min(1, px / Math.max(1, width)));
                                        AudioService.setSinkVolume(Math.round(ratio * 100));
                                    }

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        height: 8
                                        radius: Theme.radiusPill
                                        color: Theme.surface1

                                        Rectangle {
                                            anchors.left: parent.left
                                            anchors.top: parent.top
                                            anchors.bottom: parent.bottom
                                            width: Math.max(8, parent.width * qsVolSlider.norm)
                                            radius: Theme.radiusPill
                                            color: AudioService.sinkMuted ? Theme.overlay1 : Theme.accent
                                        }
                                    }

                                    Rectangle {
                                        width: 15
                                        height: 15
                                        radius: Theme.radiusPill
                                        anchors.verticalCenter: parent.verticalCenter
                                        x: Math.max(0, Math.min(parent.width - width, qsVolSlider.norm * (parent.width - width)))
                                        color: Theme.text
                                        border.width: 2
                                        border.color: AudioService.sinkMuted ? Theme.overlay1 : Theme.accent
                                    }

                                    MouseArea {
                                        id: qsVolSliderMouse
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        property var wheelState: ({ accum: 0 })
                                        onPressed: function(mouse) { qsVolSlider.applyX(mouse.x); }
                                        onPositionChanged: function(mouse) {
                                            if (pressed)
                                                qsVolSlider.applyX(mouse.x);
                                        }
                                        onWheel: function(wheel) {
                                            wheel.accepted = true;
                                            const steps = Theme.consumeWheelStep(qsVolSliderMouse.wheelState, wheel);
                                            if (steps !== 0)
                                                AudioService.setSinkVolume(Math.max(0, Math.min(100, AudioService.sinkVolumePct + steps * 5)));
                                        }
                                    }
                                }

                                Text {
                                    Layout.preferredWidth: 36
                                    horizontalAlignment: Text.AlignRight
                                    text: AudioService.sinkVolumePct + "%"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.subtext1
                                }
                            }

                            // Brightness Slider Row
                            RowLayout {
                                visible: DisplayService.backlightAvailable
                                Layout.fillWidth: true
                                spacing: Theme.spaceSm

                                Rectangle {
                                    implicitWidth: 28
                                    implicitHeight: 28
                                    radius: Theme.radiusSm
                                    color: qsBrightBtnMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated
                                    border.width: 0

                                    Behavior on color { CAnim { kind: "effectsFast" } }

                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰃠"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSm
                                        color: Theme.accent
                                    }

                                    MouseArea {
                                        id: qsBrightBtnMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                                        onClicked: {
                                            root.close();
                                            root.openControlCenterRequested("display");
                                        }
                                    }
                                }

                                Item {
                                    id: qsBrightSlider
                                    Layout.fillWidth: true
                                    implicitHeight: 22
                                    readonly property real norm: Math.max(0, Math.min(1, DisplayService.brightnessPercent / 100.0))

                                    function applyX(px) {
                                        const ratio = Math.max(0, Math.min(1, px / Math.max(1, width)));
                                        DisplayService.setBacklight(Math.max(1, Math.round(ratio * 100)));
                                    }

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        height: 8
                                        radius: Theme.radiusPill
                                        color: Theme.surface1

                                        Rectangle {
                                            anchors.left: parent.left
                                            anchors.top: parent.top
                                            anchors.bottom: parent.bottom
                                            width: Math.max(8, parent.width * qsBrightSlider.norm)
                                            radius: Theme.radiusPill
                                            color: Theme.accent
                                        }
                                    }

                                    Rectangle {
                                        width: 15
                                        height: 15
                                        radius: Theme.radiusPill
                                        anchors.verticalCenter: parent.verticalCenter
                                        x: Math.max(0, Math.min(parent.width - width, qsBrightSlider.norm * (parent.width - width)))
                                        color: Theme.text
                                        border.width: 2
                                        border.color: Theme.accent
                                    }

                                    MouseArea {
                                        id: qsBrightSliderMouse
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        property var wheelState: ({ accum: 0 })
                                        onPressed: function(mouse) { qsBrightSlider.applyX(mouse.x); }
                                        onPositionChanged: function(mouse) {
                                            if (pressed)
                                                qsBrightSlider.applyX(mouse.x);
                                        }
                                        onWheel: function(wheel) {
                                            wheel.accepted = true;
                                            const steps = Theme.consumeWheelStep(qsBrightSliderMouse.wheelState, wheel);
                                            if (steps !== 0)
                                                DisplayService.setBacklight(Math.max(1, Math.min(100, DisplayService.brightnessPercent + steps * 5)));
                                        }
                                    }
                                }

                                Text {
                                    Layout.preferredWidth: 36
                                    horizontalAlignment: Text.AlignRight
                                    text: DisplayService.brightnessPercent + "%"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.subtext1
                                }
                            }
                        }
                        }
                        }

                        // =====================================================
                        // Wi-Fi Sub-Layer
                        // =====================================================
                        Item {
                            id: wifiLayerWrap
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            implicitHeight: wifiLayerCol.implicitHeight
                            visible: overlayRoot.activeLayer === "wifi" || opacity > 0.01
                            enabled: overlayRoot.activeLayer === "wifi"
                            opacity: overlayRoot.activeLayer === "wifi" ? 1.0 : 0.0

                            Behavior on opacity { Anim { kind: "effectsFast" } }

                            transform: Translate {
                                x: overlayRoot.activeLayer === "wifi" ? 0 : 18
                                Behavior on x { Anim { kind: "spatialFast" } }
                            }

                            ColumnLayout {
                                id: wifiLayerCol
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.right: parent.right
                                spacing: Theme.spaceSm

                            // Header
                            RowLayout {
                                Layout.fillWidth: true
                                implicitHeight: 30
                                spacing: 6

                                Rectangle {
                                    implicitWidth: wifiBackRow.implicitWidth + 16
                                    implicitHeight: 30
                                    radius: Theme.radiusPill
                                    border.width: 0
                                    scale: wifiBackMouse.pressed ? Theme.pressScale : 1.0
                                    color: wifiBackMouse.containsMouse ? Theme.surfaceHover : "transparent"

                                    Behavior on scale { Anim { kind: "spatialFast" } }
                                    Behavior on color { CAnim { kind: "effectsFast" } }

                                    RowLayout {
                                        id: wifiBackRow
                                        anchors.centerIn: parent
                                        spacing: 6

                                        Text {
                                            text: "←"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fontSizeMd
                                            color: Theme.subtext1
                                        }

                                        Text {
                                            text: "Wi-Fi"
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: Theme.fontSizeLg
                                            font.weight: Font.DemiBold
                                            color: Theme.text
                                        }
                                    }

                                    MouseArea {
                                        id: wifiBackMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: overlayRoot.returnToMain()
                                    }
                                }

                                Item { Layout.fillWidth: true }

                                // Compact Tonal Switch
                                Rectangle {
                                    implicitWidth: 34
                                    implicitHeight: 20
                                    radius: Theme.radiusPill
                                    border.width: 0
                                    opacity: NetworkService.wifiBusy ? 0.55 : 1.0
                                    color: NetworkService.wifiEnabled ? Theme.accent : Theme.surface1

                                    Behavior on color { CAnim { kind: "effectsFast" } }

                                    Rectangle {
                                        width: 14
                                        height: 14
                                        radius: Theme.radiusPill
                                        y: 3
                                        x: NetworkService.wifiEnabled ? 17 : 3
                                        color: NetworkService.wifiEnabled ? Theme.accentForeground : Theme.text

                                        Behavior on x { Anim { kind: "effectsFast" } }
                                        Behavior on color { CAnim { kind: "effectsFast" } }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        enabled: !NetworkService.wifiBusy
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: NetworkService.toggleWifi()
                                    }
                                }

                                // Rescan Button
                                Rectangle {
                                    implicitWidth: 30
                                    implicitHeight: 30
                                    radius: Theme.radiusPill
                                    border.width: 0
                                    opacity: NetworkService.wifiEnabled ? 1.0 : 0.45
                                    scale: wifiRescanMouse.pressed ? Theme.pressScale : 1.0
                                    color: wifiRescanMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated

                                    Behavior on scale { Anim { kind: "spatialFast" } }
                                    Behavior on color { CAnim { kind: "effectsFast" } }

                                    Text {
                                        id: wifiRescanIcon
                                        anchors.centerIn: parent
                                        text: "󰑓"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeMd
                                        color: Theme.subtext1

                                        RotationAnimation on rotation {
                                            from: 0
                                            to: 360
                                            duration: 900
                                            loops: Animation.Infinite
                                            running: NetworkService.wifiScanning
                                            onStopped: wifiRescanIcon.rotation = 0
                                        }
                                    }

                                    MouseArea {
                                        id: wifiRescanMouse
                                        anchors.fill: parent
                                        enabled: NetworkService.wifiEnabled && !NetworkService.wifiScanning
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: NetworkService.refreshWifi(true)
                                    }
                                }

                                // Network Settings Button
                                Rectangle {
                                    implicitWidth: 30
                                    implicitHeight: 30
                                    radius: Theme.radiusPill
                                    border.width: 0
                                    scale: wifiSettingsMouse.pressed ? Theme.pressScale : 1.0
                                    color: wifiSettingsMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated

                                    Behavior on scale { Anim { kind: "spatialFast" } }
                                    Behavior on color { CAnim { kind: "effectsFast" } }

                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰒓"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeMd
                                        color: Theme.subtext1
                                    }

                                    MouseArea {
                                        id: wifiSettingsMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            root.close();
                                            root.openControlCenterRequested("network");
                                        }
                                    }
                                }
                            }

                            // Error Banner
                            Rectangle {
                                visible: NetworkService.wifiError.length > 0
                                Layout.fillWidth: true
                                implicitHeight: wifiErrText.implicitHeight + 12
                                radius: Theme.radiusSm
                                border.width: 0
                                color: Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.16)

                                Text {
                                    id: wifiErrText
                                    anchors.fill: parent
                                    anchors.margins: 6
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                    text: NetworkService.wifiError
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.red
                                }
                            }

                            // Wi-Fi Off Empty State
                            Rectangle {
                                visible: !NetworkService.wifiEnabled
                                Layout.fillWidth: true
                                implicitHeight: wifiOffCol.implicitHeight + 44
                                radius: Theme.radiusMd
                                border.width: 0
                                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.04)

                                ColumnLayout {
                                    id: wifiOffCol
                                    anchors.centerIn: parent
                                    spacing: Theme.spaceSm

                                    Text {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: "󰤭"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 24
                                        color: Theme.overlay1
                                    }

                                    Text {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: "Wi-Fi is off"
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: Theme.fontSizeSm
                                        color: Theme.subtext0
                                    }

                                    Rectangle {
                                        Layout.alignment: Qt.AlignHCenter
                                        implicitWidth: wifiTurnOnLabel.implicitWidth + 24
                                        implicitHeight: 30
                                        radius: Theme.radiusPill
                                        border.width: 0
                                        scale: wifiTurnOnMouse.pressed ? Theme.pressScale : 1.0
                                        color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, wifiTurnOnMouse.containsMouse ? 0.28 : 0.20)

                                        Behavior on scale { Anim { kind: "spatialFast" } }
                                        Behavior on color { CAnim { kind: "effectsFast" } }

                                        Text {
                                            id: wifiTurnOnLabel
                                            anchors.centerIn: parent
                                            text: "Turn On Wi-Fi"
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: Theme.fontSizeSm
                                            font.weight: Font.DemiBold
                                            color: Theme.accent
                                        }

                                        MouseArea {
                                            id: wifiTurnOnMouse
                                            anchors.fill: parent
                                            enabled: !NetworkService.wifiBusy
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: NetworkService.toggleWifi()
                                        }
                                    }
                                }
                            }

                            // Empty List Hint
                            Rectangle {
                                visible: NetworkService.wifiEnabled && overlayRoot.wifiNetworksCount === 0
                                Layout.fillWidth: true
                                implicitHeight: 68
                                radius: Theme.radiusMd
                                border.width: 0
                                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.04)

                                Text {
                                    anchors.centerIn: parent
                                    text: NetworkService.wifiScanning ? "Scanning for networks..." : "No networks found"
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeSm
                                    color: Theme.subtext0
                                }
                            }

                            // Scrollable Network List
                            Flickable {
                                visible: NetworkService.wifiEnabled && overlayRoot.wifiNetworksCount > 0
                                Layout.fillWidth: true
                                Layout.preferredHeight: Math.min(224, wifiListCol.implicitHeight)
                                contentWidth: width
                                contentHeight: wifiListCol.implicitHeight
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds

                                ColumnLayout {
                                    id: wifiListCol
                                    width: parent.width
                                    spacing: 4

                                    Repeater {
                                        model: NetworkService.wifiNetworks

                                        delegate: ColumnLayout {
                                            id: wifiRowWrap
                                            required property var modelData
                                            Layout.fillWidth: true
                                            spacing: 4

                                            readonly property string ssid: wifiRowWrap.modelData && wifiRowWrap.modelData.ssid ? String(wifiRowWrap.modelData.ssid) : ""
                                            readonly property int signal: wifiRowWrap.modelData && typeof wifiRowWrap.modelData.signal === "number" ? wifiRowWrap.modelData.signal : 0
                                            readonly property string security: wifiRowWrap.modelData && wifiRowWrap.modelData.security ? String(wifiRowWrap.modelData.security) : ""
                                            readonly property bool inUse: Boolean(wifiRowWrap.modelData && wifiRowWrap.modelData.inUse)
                                            readonly property bool secured: overlayRoot.isSecuredWifi(security)
                                            readonly property bool saved: overlayRoot.isSavedWifi(ssid)
                                            readonly property bool needsPasswordPrompt: overlayRoot.passwordTargetSsid === ssid && ssid.length > 0

                                            Rectangle {
                                                Layout.fillWidth: true
                                                implicitHeight: 44
                                                radius: Theme.radiusMd
                                                border.width: 0
                                                opacity: NetworkService.wifiBusy ? 0.65 : 1.0
                                                scale: wifiRowMouse.pressed ? Theme.pressScale : 1.0
                                                color: wifiRowWrap.inUse
                                                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, wifiRowMouse.containsMouse ? 0.28 : 0.22)
                                                    : (wifiRowMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated)

                                                Behavior on scale { Anim { kind: "spatialFast" } }
                                                Behavior on color { CAnim { kind: "effectsFast" } }

                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.leftMargin: Theme.spaceSm
                                                    anchors.rightMargin: Theme.spaceSm
                                                    spacing: Theme.spaceSm

                                                    Text {
                                                        Layout.preferredWidth: 22
                                                        horizontalAlignment: Text.AlignHCenter
                                                        text: overlayRoot.wifiSignalIcon(wifiRowWrap.signal)
                                                        font.family: Theme.fontFamily
                                                        font.pixelSize: Theme.fontSizeMd
                                                        color: wifiRowWrap.inUse ? Theme.accent : Theme.subtext0
                                                    }

                                                    ColumnLayout {
                                                        Layout.fillWidth: true
                                                        spacing: 1

                                                        Text {
                                                            Layout.fillWidth: true
                                                            elide: Text.ElideRight
                                                            text: wifiRowWrap.ssid
                                                            font.family: Theme.fontFamilySans
                                                            font.pixelSize: Theme.fontSizeSm
                                                            font.weight: Font.DemiBold
                                                            color: Theme.text
                                                        }

                                                        Text {
                                                            Layout.fillWidth: true
                                                            elide: Text.ElideRight
                                                            text: wifiRowWrap.inUse
                                                                ? ("Connected · " + wifiRowWrap.signal + "%")
                                                                : ((wifiRowWrap.saved ? "Saved" : (wifiRowWrap.secured ? wifiRowWrap.security : "Open")) + " · " + wifiRowWrap.signal + "%")
                                                            font.family: Theme.fontFamilySans
                                                            font.pixelSize: Theme.fontSizeXs
                                                            color: wifiRowWrap.inUse ? Theme.green : Theme.subtext0
                                                        }
                                                    }

                                                    Rectangle {
                                                        visible: wifiRowWrap.inUse
                                                        implicitWidth: wifiDiscLabel.implicitWidth + 14
                                                        implicitHeight: 22
                                                        radius: Theme.radiusPill
                                                        border.width: 0
                                                        color: Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.16)

                                                        Text {
                                                            id: wifiDiscLabel
                                                            anchors.centerIn: parent
                                                            text: "Disconnect"
                                                            font.family: Theme.fontFamilySans
                                                            font.pixelSize: Theme.fontSizeXs
                                                            font.weight: Font.DemiBold
                                                            color: Theme.red
                                                        }
                                                    }

                                                    Text {
                                                        visible: !wifiRowWrap.inUse && wifiRowWrap.secured
                                                        text: "󰌾"
                                                        font.family: Theme.fontFamily
                                                        font.pixelSize: Theme.fontSizeSm
                                                        color: Theme.subtext0
                                                    }

                                                    Text {
                                                        visible: !wifiRowWrap.inUse && !wifiRowWrap.secured
                                                        text: "Open"
                                                        font.family: Theme.fontFamilySans
                                                        font.pixelSize: Theme.fontSizeXs
                                                        color: Theme.subtext0
                                                    }
                                                }

                                                MouseArea {
                                                    id: wifiRowMouse
                                                    anchors.fill: parent
                                                    enabled: !NetworkService.wifiBusy
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        if (wifiRowWrap.inUse) {
                                                            NetworkService.disconnectWifi();
                                                        } else if (!wifiRowWrap.secured || wifiRowWrap.saved) {
                                                            overlayRoot.clearPasswordPrompt();
                                                            NetworkService.connectWifi(wifiRowWrap.ssid, "");
                                                        } else if (overlayRoot.passwordTargetSsid === wifiRowWrap.ssid) {
                                                            overlayRoot.clearPasswordPrompt();
                                                        } else {
                                                            overlayRoot.passwordTargetSsid = wifiRowWrap.ssid;
                                                        }
                                                    }
                                                }
                                            }

                                            // Inline Password Prompt (instantiated only for targeted SSID)
                                            Loader {
                                                active: wifiRowWrap.needsPasswordPrompt
                                                visible: active
                                                Layout.fillWidth: true

                                                sourceComponent: Component {
                                                    Rectangle {
                                                        id: pwCard
                                                        implicitHeight: 38
                                                        radius: Theme.radiusMd
                                                        border.width: 0
                                                        color: Theme.surfaceElevated

                                                        function submitPassword(): void {
                                                            const pw = pwInput.text;
                                                            if (pw.length === 0 || NetworkService.wifiBusy)
                                                                return;
                                                            pwInput.text = "";
                                                            overlayRoot.clearPasswordPrompt();
                                                            NetworkService.connectWifi(wifiRowWrap.ssid, pw);
                                                        }

                                                        RowLayout {
                                                            anchors.fill: parent
                                                            anchors.leftMargin: Theme.spaceSm
                                                            anchors.rightMargin: 6
                                                            spacing: 6

                                                            Item {
                                                                Layout.fillWidth: true
                                                                Layout.fillHeight: true

                                                                Text {
                                                                    anchors.verticalCenter: parent.verticalCenter
                                                                    anchors.left: parent.left
                                                                    anchors.right: parent.right
                                                                    visible: pwInput.text.length === 0
                                                                    text: "Password"
                                                                    font.family: Theme.fontFamilySans
                                                                    font.pixelSize: Theme.fontSizeSm
                                                                    color: Theme.overlay1
                                                                }

                                                                TextInput {
                                                                    id: pwInput
                                                                    anchors.verticalCenter: parent.verticalCenter
                                                                    anchors.left: parent.left
                                                                    anchors.right: parent.right
                                                                    echoMode: TextInput.Password
                                                                    clip: true
                                                                    color: Theme.text
                                                                    selectionColor: Theme.accent
                                                                    selectedTextColor: Theme.accentForeground
                                                                    font.family: Theme.fontFamilySans
                                                                    font.pixelSize: Theme.fontSizeSm
                                                                    Component.onCompleted: pwInput.forceActiveFocus()
                                                                    Component.onDestruction: pwInput.text = ""
                                                                    Keys.onReturnPressed: function(ev) {
                                                                        ev.accepted = true;
                                                                        pwCard.submitPassword();
                                                                    }
                                                                    Keys.onEnterPressed: function(ev) {
                                                                        ev.accepted = true;
                                                                        pwCard.submitPassword();
                                                                    }
                                                                    Keys.onEscapePressed: function(ev) {
                                                                        ev.accepted = true;
                                                                        pwInput.text = "";
                                                                        overlayRoot.clearPasswordPrompt();
                                                                    }
                                                                }
                                                            }

                                                            Rectangle {
                                                                id: pwConnectBtn
                                                                implicitWidth: pwConnectLabel.implicitWidth + 16
                                                                implicitHeight: 26
                                                                radius: Theme.radiusPill
                                                                border.width: 0
                                                                opacity: (pwInput.text.length > 0 && !NetworkService.wifiBusy) ? 1.0 : 0.45
                                                                scale: pwConnectMouse.pressed ? Theme.pressScale : 1.0
                                                                color: pwConnectMouse.containsMouse ? Theme.accentActive : Theme.accent

                                                                Behavior on scale { Anim { kind: "spatialFast" } }
                                                                Behavior on color { CAnim { kind: "effectsFast" } }

                                                                Text {
                                                                    id: pwConnectLabel
                                                                    anchors.centerIn: parent
                                                                    text: "Connect"
                                                                    font.family: Theme.fontFamilySans
                                                                    font.pixelSize: Theme.fontSizeXs
                                                                    font.weight: Font.DemiBold
                                                                    color: Theme.accentForeground
                                                                }

                                                                MouseArea {
                                                                    id: pwConnectMouse
                                                                    anchors.fill: parent
                                                                    enabled: pwInput.text.length > 0 && !NetworkService.wifiBusy
                                                                    hoverEnabled: true
                                                                    cursorShape: Qt.PointingHandCursor
                                                                    onClicked: pwCard.submitPassword()
                                                                }
                                                            }

                                                            Rectangle {
                                                                implicitWidth: 26
                                                                implicitHeight: 26
                                                                radius: Theme.radiusPill
                                                                border.width: 0
                                                                scale: pwCancelMouse.pressed ? Theme.pressScale : 1.0
                                                                color: pwCancelMouse.containsMouse ? Theme.surfaceHover : "transparent"

                                                                Behavior on scale { Anim { kind: "spatialFast" } }
                                                                Behavior on color { CAnim { kind: "effectsFast" } }

                                                                Text {
                                                                    anchors.centerIn: parent
                                                                    text: "✕"
                                                                    font.family: Theme.fontFamily
                                                                    font.pixelSize: Theme.fontSizeSm
                                                                    color: Theme.subtext0
                                                                }

                                                                MouseArea {
                                                                    id: pwCancelMouse
                                                                    anchors.fill: parent
                                                                    hoverEnabled: true
                                                                    cursorShape: Qt.PointingHandCursor
                                                                    onClicked: {
                                                                        pwInput.text = "";
                                                                        overlayRoot.clearPasswordPrompt();
                                                                    }
                                                                }
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        }

                        // =====================================================
                        // Bluetooth Sub-Layer
                        // =====================================================
                        Item {
                            id: btLayerWrap
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            implicitHeight: btLayerCol.implicitHeight
                            visible: overlayRoot.activeLayer === "bt" || opacity > 0.01
                            enabled: overlayRoot.activeLayer === "bt"
                            opacity: overlayRoot.activeLayer === "bt" ? 1.0 : 0.0

                            Behavior on opacity { Anim { kind: "effectsFast" } }

                            transform: Translate {
                                x: overlayRoot.activeLayer === "bt" ? 0 : 18
                                Behavior on x { Anim { kind: "spatialFast" } }
                            }

                            ColumnLayout {
                                id: btLayerCol
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.right: parent.right
                                spacing: Theme.spaceSm

                            // Header
                            RowLayout {
                                Layout.fillWidth: true
                                implicitHeight: 30
                                spacing: 6

                                Rectangle {
                                    implicitWidth: btBackRow.implicitWidth + 16
                                    implicitHeight: 30
                                    radius: Theme.radiusPill
                                    border.width: 0
                                    scale: btBackMouse.pressed ? Theme.pressScale : 1.0
                                    color: btBackMouse.containsMouse ? Theme.surfaceHover : "transparent"

                                    Behavior on scale { Anim { kind: "spatialFast" } }
                                    Behavior on color { CAnim { kind: "effectsFast" } }

                                    RowLayout {
                                        id: btBackRow
                                        anchors.centerIn: parent
                                        spacing: 6

                                        Text {
                                            text: "←"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fontSizeMd
                                            color: Theme.subtext1
                                        }

                                        Text {
                                            text: "Bluetooth"
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: Theme.fontSizeLg
                                            font.weight: Font.DemiBold
                                            color: Theme.text
                                        }
                                    }

                                    MouseArea {
                                        id: btBackMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: overlayRoot.returnToMain()
                                    }
                                }

                                Item { Layout.fillWidth: true }

                                // Compact Tonal Switch
                                Rectangle {
                                    implicitWidth: 34
                                    implicitHeight: 20
                                    radius: Theme.radiusPill
                                    border.width: 0
                                    opacity: NetworkService.btBusy ? 0.55 : 1.0
                                    color: NetworkService.btPowered ? Theme.accent : Theme.surface1

                                    Behavior on color { CAnim { kind: "effectsFast" } }

                                    Rectangle {
                                        width: 14
                                        height: 14
                                        radius: Theme.radiusPill
                                        y: 3
                                        x: NetworkService.btPowered ? 17 : 3
                                        color: NetworkService.btPowered ? Theme.accentForeground : Theme.text

                                        Behavior on x { Anim { kind: "effectsFast" } }
                                        Behavior on color { CAnim { kind: "effectsFast" } }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        enabled: !NetworkService.btBusy
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: NetworkService.toggleBluetooth()
                                    }
                                }

                                // Scan Button
                                Rectangle {
                                    implicitWidth: 30
                                    implicitHeight: 30
                                    radius: Theme.radiusPill
                                    border.width: 0
                                    opacity: NetworkService.btPowered ? 1.0 : 0.45
                                    scale: btScanMouse.pressed ? Theme.pressScale : 1.0
                                    color: btScanMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated

                                    Behavior on scale { Anim { kind: "spatialFast" } }
                                    Behavior on color { CAnim { kind: "effectsFast" } }

                                    Text {
                                        id: btScanIcon
                                        anchors.centerIn: parent
                                        text: "󰑓"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeMd
                                        color: Theme.subtext1

                                        RotationAnimation on rotation {
                                            from: 0
                                            to: 360
                                            duration: 900
                                            loops: Animation.Infinite
                                            running: NetworkService.btScanning
                                            onStopped: btScanIcon.rotation = 0
                                        }
                                    }

                                    MouseArea {
                                        id: btScanMouse
                                        anchors.fill: parent
                                        enabled: NetworkService.btPowered && !NetworkService.btScanning
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: NetworkService.scanBluetooth()
                                    }
                                }

                                // Network Settings Button
                                Rectangle {
                                    implicitWidth: 30
                                    implicitHeight: 30
                                    radius: Theme.radiusPill
                                    border.width: 0
                                    scale: btSettingsMouse.pressed ? Theme.pressScale : 1.0
                                    color: btSettingsMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated

                                    Behavior on scale { Anim { kind: "spatialFast" } }
                                    Behavior on color { CAnim { kind: "effectsFast" } }

                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰒓"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeMd
                                        color: Theme.subtext1
                                    }

                                    MouseArea {
                                        id: btSettingsMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            root.close();
                                            root.openControlCenterRequested("network");
                                        }
                                    }
                                }
                            }

                            // Error Banner
                            Rectangle {
                                visible: NetworkService.btError.length > 0
                                Layout.fillWidth: true
                                implicitHeight: btErrText.implicitHeight + 12
                                radius: Theme.radiusSm
                                border.width: 0
                                color: Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.16)

                                Text {
                                    id: btErrText
                                    anchors.fill: parent
                                    anchors.margins: 6
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                    text: NetworkService.btError
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.red
                                }
                            }

                            // Bluetooth Off Empty State
                            Rectangle {
                                visible: !NetworkService.btPowered
                                Layout.fillWidth: true
                                implicitHeight: btOffCol.implicitHeight + 44
                                radius: Theme.radiusMd
                                border.width: 0
                                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.04)

                                ColumnLayout {
                                    id: btOffCol
                                    anchors.centerIn: parent
                                    spacing: Theme.spaceSm

                                    Text {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: "󰂲"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 24
                                        color: Theme.overlay1
                                    }

                                    Text {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: "Bluetooth is off"
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: Theme.fontSizeSm
                                        color: Theme.subtext0
                                    }

                                    Rectangle {
                                        Layout.alignment: Qt.AlignHCenter
                                        implicitWidth: btTurnOnLabel.implicitWidth + 24
                                        implicitHeight: 30
                                        radius: Theme.radiusPill
                                        border.width: 0
                                        scale: btTurnOnMouse.pressed ? Theme.pressScale : 1.0
                                        color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, btTurnOnMouse.containsMouse ? 0.28 : 0.20)

                                        Behavior on scale { Anim { kind: "spatialFast" } }
                                        Behavior on color { CAnim { kind: "effectsFast" } }

                                        Text {
                                            id: btTurnOnLabel
                                            anchors.centerIn: parent
                                            text: "Turn On Bluetooth"
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: Theme.fontSizeSm
                                            font.weight: Font.DemiBold
                                            color: Theme.accent
                                        }

                                        MouseArea {
                                            id: btTurnOnMouse
                                            anchors.fill: parent
                                            enabled: !NetworkService.btBusy
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: NetworkService.toggleBluetooth()
                                        }
                                    }
                                }
                            }

                            // Empty List Hint
                            Rectangle {
                                visible: NetworkService.btPowered && overlayRoot.filteredBtDevices.length === 0
                                Layout.fillWidth: true
                                implicitHeight: 68
                                radius: Theme.radiusMd
                                border.width: 0
                                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.04)

                                Text {
                                    anchors.centerIn: parent
                                    text: NetworkService.btScanning ? "Scanning for devices..." : "No devices found — tap Scan"
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeSm
                                    color: Theme.subtext0
                                }
                            }

                            // Scrollable Device List
                            Flickable {
                                visible: NetworkService.btPowered && overlayRoot.filteredBtDevices.length > 0
                                Layout.fillWidth: true
                                Layout.preferredHeight: Math.min(224, btListCol.implicitHeight)
                                contentWidth: width
                                contentHeight: btListCol.implicitHeight
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds

                                ColumnLayout {
                                    id: btListCol
                                    width: parent.width
                                    spacing: 4

                                    Repeater {
                                        model: overlayRoot.filteredBtDevices

                                        delegate: Rectangle {
                                            id: btRow
                                            required property var modelData

                                            readonly property string mac: btRow.modelData && btRow.modelData.mac ? String(btRow.modelData.mac) : ""
                                            readonly property string devName: btRow.modelData && btRow.modelData.name ? String(btRow.modelData.name) : mac
                                            readonly property bool paired: Boolean(btRow.modelData && btRow.modelData.paired)
                                            readonly property bool connected: Boolean(btRow.modelData && btRow.modelData.connected)
                                            readonly property int battery: btRow.modelData && typeof btRow.modelData.battery === "number" ? btRow.modelData.battery : -1

                                            Layout.fillWidth: true
                                            implicitHeight: 44
                                            radius: Theme.radiusMd
                                            border.width: 0
                                            opacity: NetworkService.btBusy ? 0.65 : 1.0
                                            scale: btRowMouse.pressed ? Theme.pressScale : 1.0
                                            color: btRow.connected
                                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, btRowMouse.containsMouse ? 0.28 : 0.22)
                                                : (btRowMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated)

                                            Behavior on scale { Anim { kind: "spatialFast" } }
                                            Behavior on color { CAnim { kind: "effectsFast" } }

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: Theme.spaceSm
                                                anchors.rightMargin: Theme.spaceSm
                                                spacing: Theme.spaceSm

                                                Text {
                                                    Layout.preferredWidth: 22
                                                    horizontalAlignment: Text.AlignHCenter
                                                    text: btRow.connected ? "󰂱" : (btRow.paired ? "󰂯" : "󰂰")
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fontSizeMd
                                                    color: btRow.connected ? Theme.accent : Theme.subtext0
                                                }

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 1

                                                    Text {
                                                        Layout.fillWidth: true
                                                        elide: Text.ElideRight
                                                        text: btRow.devName
                                                        font.family: Theme.fontFamilySans
                                                        font.pixelSize: Theme.fontSizeSm
                                                        font.weight: Font.DemiBold
                                                        color: Theme.text
                                                    }

                                                    Text {
                                                        Layout.fillWidth: true
                                                        elide: Text.ElideRight
                                                        text: btRow.connected
                                                            ? ("Connected" + (btRow.battery >= 0 ? (" · " + btRow.battery + "%") : ""))
                                                            : (btRow.paired ? "Paired" : "Available")
                                                        font.family: Theme.fontFamilySans
                                                        font.pixelSize: Theme.fontSizeXs
                                                        color: btRow.connected ? Theme.green : Theme.subtext0
                                                    }
                                                }

                                                Rectangle {
                                                    implicitWidth: btActionLabel.implicitWidth + 14
                                                    implicitHeight: 22
                                                    radius: Theme.radiusPill
                                                    border.width: 0
                                                    color: btRow.connected
                                                        ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.16)
                                                        : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)

                                                    Text {
                                                        id: btActionLabel
                                                        anchors.centerIn: parent
                                                        text: btRow.connected ? "Disconnect" : (btRow.paired ? "Connect" : "Pair")
                                                        font.family: Theme.fontFamilySans
                                                        font.pixelSize: Theme.fontSizeXs
                                                        font.weight: Font.DemiBold
                                                        color: btRow.connected ? Theme.red : Theme.subtext1
                                                    }
                                                }
                                            }

                                            MouseArea {
                                                id: btRowMouse
                                                anchors.fill: parent
                                                enabled: !NetworkService.btBusy
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    if (btRow.connected)
                                                        NetworkService.disconnectBtDevice(btRow.mac);
                                                    else if (btRow.paired)
                                                        NetworkService.connectBtDevice(btRow.mac);
                                                    else
                                                        NetworkService.pairBtDevice(btRow.mac);
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        }
                    }
                }
            }
        }
    }
}
