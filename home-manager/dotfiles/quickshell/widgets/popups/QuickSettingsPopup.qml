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

                function returnToMain(): void {
                    wifiLayer.clearPasswordPrompt();
                    overlayRoot.activeLayer = "main";
                    overlayRoot.forceActiveFocus();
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

                Connections {
                    target: root
                    function onIsOpenChanged() {
                        if (!root.isOpen) {
                            wifiLayer.clearPasswordPrompt();
                            overlayRoot.activeLayer = "main";
                            root.passwordInputActive = false;
                        }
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
                    overlayRoot.activeLayer = "main";
                    root.passwordInputActive = false;
                    DisplayService.release();
                    PowerThermalService.release();
                }

                Keys.onEscapePressed: function(event) {
                    event.accepted = true;
                    if (overlayRoot.activeLayer === "wifi" && wifiLayer.passwordPromptOpen) {
                        wifiLayer.clearPasswordPrompt();
                        overlayRoot.forceActiveFocus();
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
                            return wifiLayer.implicitHeight;
                        if (overlayRoot.activeLayer === "bt")
                            return btLayer.implicitHeight;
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
                                                    wifiLayer.clearPasswordPrompt();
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
                                                    wifiLayer.clearPasswordPrompt();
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

                        QuickSettingsWifiLayer {
                            id: wifiLayer
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            active: overlayRoot.activeLayer === "wifi"
                            onPasswordPromptOpenChanged: {
                                root.passwordInputActive = wifiLayer.passwordPromptOpen;
                                if (!wifiLayer.passwordPromptOpen && root.isOpen)
                                    overlayRoot.forceActiveFocus();
                            }
                            onBackRequested: overlayRoot.returnToMain()
                            onOpenNetworkSettingsRequested: {
                                root.close();
                                root.openControlCenterRequested("network");
                            }
                        }

                        QuickSettingsBtLayer {
                            id: btLayer
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            active: overlayRoot.activeLayer === "bt"
                            onBackRequested: overlayRoot.returnToMain()
                            onOpenNetworkSettingsRequested: {
                                root.close();
                                root.openControlCenterRequested("network");
                            }
                        }
                    }
                }
            }
        }
    }
}
