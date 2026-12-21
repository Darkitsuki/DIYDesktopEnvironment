pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../.."
import "../../.."
import "../../../services"

Flickable {
    id: pageRoot

    required property var closeWindow

    property string pendingPasswordSsid: ""
    property bool showAllWifi: false
    readonly property int collapsedWifiLimit: 5
    readonly property var visibleWifiNetworks: {
        const list = NetworkService.wifiNetworks || [];
        if (pageRoot.showAllWifi || list.length <= pageRoot.collapsedWifiLimit)
            return list;
        return list.slice(0, pageRoot.collapsedWifiLimit);
    }

    contentWidth: width
    contentHeight: contentCol.implicitHeight + Theme.spaceMd * 2
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Component.onCompleted: {
        NetworkService.refreshWifi(false);
        if (EnvConfig.hasHotspot)
            NetworkService.refreshHotspotDetails();
        NetworkService.refreshBluetooth();
    }

    ColumnLayout {
        id: contentCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Theme.spaceMd
        spacing: Theme.spaceMd

        // ---------------------------------------------------------------------
        // 1. Wi-Fi Card
        // ---------------------------------------------------------------------
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: wifiCardCol.implicitHeight + Theme.spaceMd * 2
            radius: Theme.radiusMd
            color: Theme.surfaceTranslucent
            border.width: Theme.borderWidth
            border.color: Theme.glassBorder

            ColumnLayout {
                id: wifiCardCol
                anchors.fill: parent
                anchors.margins: Theme.spaceMd
                spacing: Theme.spaceSm

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.spaceSm

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            text: "Wi-Fi"
                            font.family: Theme.fontFamilySans
                            font.pixelSize: Theme.fontSizeLg
                            font.weight: Font.DemiBold
                            color: Theme.text
                        }

                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: {
                                if (!NetworkService.wifiEnabled)
                                    return "Wi-Fi radio is off";
                                if (NetworkService.netType === "wifi" && NetworkService.netConnection.length > 0) {
                                    return NetworkService.netConnection + " · ↓" +
                                        NetworkService.formatNetSpeed(NetworkService.netRxBps) + "/s ↑" +
                                        NetworkService.formatNetSpeed(NetworkService.netTxBps) + "/s";
                                }
                                if (NetworkService.netType === "ethernet")
                                    return "Ethernet connected · " + NetworkService.netConnection;
                                return "Disconnected";
                            }
                            font.family: Theme.fontFamilySans
                            font.pixelSize: Theme.fontSizeSm
                            color: Theme.subtext0
                        }
                    }

                    // Scan button
                    Rectangle {
                        visible: NetworkService.wifiEnabled
                        implicitWidth: scanLabel.implicitWidth + Theme.spaceMd * 2
                        implicitHeight: 28
                        radius: Theme.radiusMd
                        opacity: NetworkService.wifiScanning ? 0.6 : 1.0
                        scale: scanMouse.pressed ? Theme.pressScale : 1.0
                        color: scanMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated
                        border.width: Theme.borderWidth
                        border.color: scanMouse.containsMouse ? Theme.accent : Theme.glassBorder

                        Behavior on scale { Anim { kind: "spatialFast" } }
                        Behavior on color { CAnim { kind: "effectsFast" } }

                        Text {
                            id: scanLabel
                            anchors.centerIn: parent
                            text: NetworkService.wifiScanning ? "Scanning..." : "󰑐 Scan"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSm
                            color: Theme.subtext1
                        }

                        MouseArea {
                            id: scanMouse
                            anchors.fill: parent
                            enabled: !NetworkService.wifiScanning
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: NetworkService.refreshWifi(true)
                        }
                    }

                    // Open nmtui button
                    Rectangle {
                        implicitWidth: nmtuiLabel.implicitWidth + Theme.spaceMd * 2
                        implicitHeight: 28
                        radius: Theme.radiusMd
                        scale: nmtuiMouse.pressed ? Theme.pressScale : 1.0
                        color: nmtuiMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated
                        border.width: Theme.borderWidth
                        border.color: nmtuiMouse.containsMouse ? Theme.accent : Theme.glassBorder

                        Behavior on scale { Anim { kind: "spatialFast" } }
                        Behavior on color { CAnim { kind: "effectsFast" } }

                        Text {
                            id: nmtuiLabel
                            anchors.centerIn: parent
                            text: "nmtui"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSm
                            color: Theme.subtext1
                        }

                        MouseArea {
                            id: nmtuiMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                NetworkService.openNmtui();
                                pageRoot.closeWindow();
                            }
                        }
                    }

                    // Wi-Fi Radio Toggle
                    Rectangle {
                        implicitWidth: 38
                        implicitHeight: 20
                        radius: Theme.radiusPill
                        opacity: NetworkService.wifiBusy ? 0.6 : 1.0
                        color: NetworkService.wifiEnabled ? Theme.accent : Theme.surface1

                        Behavior on color { CAnim { kind: "effectsFast" } }

                        Rectangle {
                            width: 16
                            height: 16
                            radius: Theme.radiusPill
                            y: 2
                            x: NetworkService.wifiEnabled ? 20 : 2
                            color: NetworkService.wifiEnabled ? Theme.accentForeground : Theme.subtext1

                            Behavior on x { Anim { kind: "spatialFast" } }
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: !NetworkService.wifiBusy
                            cursorShape: Qt.PointingHandCursor
                            onClicked: NetworkService.toggleWifi()
                        }
                    }
                }

                Text {
                    visible: NetworkService.wifiError.length > 0
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: NetworkService.wifiError
                    font.family: Theme.fontFamilySans
                    font.pixelSize: Theme.fontSizeXs
                    color: Theme.red
                }

                // Wi-Fi Networks List
                ColumnLayout {
                    visible: NetworkService.wifiEnabled
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        visible: NetworkService.wifiNetworks.length === 0
                        text: NetworkService.wifiScanning ? "Scanning for networks..." : "No Wi-Fi networks found."
                        font.family: Theme.fontFamilySans
                        font.pixelSize: Theme.fontSizeSm
                        color: Theme.subtext0
                    }

                    Repeater {
                        model: pageRoot.visibleWifiNetworks

                        delegate: Rectangle {
                            id: wifiRow
                            required property var modelData
                            readonly property bool isSecured: wifiRow.modelData.security.length > 0 && wifiRow.modelData.security !== "--"
                            readonly property bool showPasswordRow: pageRoot.pendingPasswordSsid === wifiRow.modelData.ssid && !wifiRow.modelData.inUse

                            Layout.fillWidth: true
                            implicitHeight: wifiRowCol.implicitHeight + Theme.spaceSm * 2
                            radius: Theme.radiusMd
                            color: wifiRow.modelData.inUse
                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)
                                : Theme.surfaceElevated
                            border.width: Theme.borderWidth
                            border.color: wifiRow.modelData.inUse
                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45)
                                : Theme.glassBorder

                            ColumnLayout {
                                id: wifiRowCol
                                anchors.fill: parent
                                anchors.margins: Theme.spaceSm
                                spacing: Theme.spaceXs

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: Theme.spaceSm

                                    WifiSignalIcon {
                                        netType: "wifi"
                                        signal: wifiRow.modelData.signal
                                        hotspotActive: false
                                        activeColor: wifiRow.modelData.inUse ? Theme.accent : Theme.text
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1

                                        Text {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            text: wifiRow.modelData.ssid
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: Theme.fontSizeMd
                                            font.weight: wifiRow.modelData.inUse ? Font.DemiBold : Font.Normal
                                            color: wifiRow.modelData.inUse ? Theme.accent : Theme.text
                                        }

                                        Text {
                                            text: (wifiRow.modelData.inUse ? "Connected · " : "") +
                                                wifiRow.modelData.signal + "%" +
                                                (wifiRow.isSecured ? (" · 󰌾 " + wifiRow.modelData.security) : " · Open")
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fontSizeXs
                                            color: Theme.subtext0
                                        }
                                    }

                                    Rectangle {
                                        implicitWidth: wifiActLabel.implicitWidth + Theme.spaceMd * 2
                                        implicitHeight: 28
                                        radius: Theme.radiusMd
                                        opacity: NetworkService.wifiBusy ? 0.6 : 1.0
                                        scale: wifiActMouse.pressed ? Theme.pressScale : 1.0
                                        color: wifiRow.modelData.inUse
                                            ? Theme.surfaceTranslucent
                                            : (wifiActMouse.containsMouse ? Theme.accentActive : Theme.accent)
                                        border.width: wifiRow.modelData.inUse ? Theme.borderWidth : 0
                                        border.color: Theme.glassBorder

                                        Behavior on scale { Anim { kind: "spatialFast" } }
                                        Behavior on color { CAnim { kind: "effectsFast" } }

                                        Text {
                                            id: wifiActLabel
                                            anchors.centerIn: parent
                                            text: wifiRow.modelData.inUse ? "Disconnect" : (wifiRow.showPasswordRow ? "Cancel" : "Connect")
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: Theme.fontSizeSm
                                            font.weight: Font.Medium
                                            color: wifiRow.modelData.inUse ? Theme.text : Theme.accentForeground
                                        }

                                        MouseArea {
                                            id: wifiActMouse
                                            anchors.fill: parent
                                            enabled: !NetworkService.wifiBusy
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (wifiRow.modelData.inUse) {
                                                    pageRoot.pendingPasswordSsid = "";
                                                    NetworkService.disconnectWifi();
                                                } else if (!wifiRow.isSecured) {
                                                    pageRoot.pendingPasswordSsid = "";
                                                    NetworkService.connectWifi(wifiRow.modelData.ssid, "");
                                                } else if (wifiRow.showPasswordRow) {
                                                    pageRoot.pendingPasswordSsid = "";
                                                } else {
                                                    pageRoot.pendingPasswordSsid = wifiRow.modelData.ssid;
                                                }
                                            }
                                        }
                                    }
                                }

                                // Inline masked password prompt for secured networks
                                RowLayout {
                                    visible: wifiRow.showPasswordRow
                                    Layout.fillWidth: true
                                    spacing: Theme.spaceXs

                                    Rectangle {
                                        Layout.fillWidth: true
                                        implicitHeight: 30
                                        radius: Theme.radiusSm
                                        color: Theme.mantle
                                        border.width: Theme.borderWidth
                                        border.color: passInput.activeFocus ? Theme.accent : Theme.surface1

                                        TextInput {
                                            id: passInput
                                            anchors.fill: parent
                                            anchors.leftMargin: Theme.spaceSm
                                            anchors.rightMargin: Theme.spaceSm
                                            verticalAlignment: Text.AlignVCenter
                                            echoMode: TextInput.Password
                                            color: Theme.text
                                            selectionColor: Theme.accent
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: Theme.fontSizeSm
                                            clip: true

                                            onVisibleChanged: {
                                                if (visible) {
                                                    text = "";
                                                    forceActiveFocus();
                                                }
                                            }

                                            Keys.onReturnPressed: {
                                                const pw = passInput.text;
                                                passInput.text = "";
                                                pageRoot.pendingPasswordSsid = "";
                                                NetworkService.connectWifi(wifiRow.modelData.ssid, pw);
                                            }
                                            Keys.onEscapePressed: {
                                                passInput.text = "";
                                                pageRoot.pendingPasswordSsid = "";
                                            }

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                visible: passInput.text.length === 0
                                                text: "Password (leave blank if saved)"
                                                font.family: Theme.fontFamilySans
                                                font.pixelSize: Theme.fontSizeXs
                                                color: Theme.overlay1
                                            }
                                        }
                                    }

                                    Rectangle {
                                        implicitWidth: joinText.implicitWidth + Theme.spaceMd * 2
                                        implicitHeight: 30
                                        radius: Theme.radiusSm
                                        scale: joinMouse.pressed ? Theme.pressScale : 1.0
                                        color: joinMouse.containsMouse ? Theme.accentActive : Theme.accent

                                        Behavior on scale { Anim { kind: "spatialFast" } }

                                        Text {
                                            id: joinText
                                            anchors.centerIn: parent
                                            text: "Join"
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: Theme.fontSizeSm
                                            font.weight: Font.DemiBold
                                            color: Theme.accentForeground
                                        }

                                        MouseArea {
                                            id: joinMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                const pw = passInput.text;
                                                passInput.text = "";
                                                pageRoot.pendingPasswordSsid = "";
                                                NetworkService.connectWifi(wifiRow.modelData.ssid, pw);
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Show all / Show less toggle so Hotspot & Bluetooth remain accessible
                    Rectangle {
                        visible: NetworkService.wifiNetworks.length > pageRoot.collapsedWifiLimit
                        Layout.fillWidth: true
                        implicitHeight: 30
                        radius: Theme.radiusMd
                        scale: expandWifiMouse.pressed ? Theme.pressScale : 1.0
                        color: expandWifiMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated
                        border.width: Theme.borderWidth
                        border.color: expandWifiMouse.containsMouse ? Theme.accent : Theme.glassBorder

                        Behavior on scale { Anim { kind: "spatialFast" } }
                        Behavior on color { CAnim { kind: "effectsFast" } }

                        Text {
                            anchors.centerIn: parent
                            text: pageRoot.showAllWifi
                                ? "Show less"
                                : ("Show all (" + NetworkService.wifiNetworks.length + ")")
                            font.family: Theme.fontFamilySans
                            font.pixelSize: Theme.fontSizeSm
                            font.weight: Font.Medium
                            color: Theme.accent
                        }

                        MouseArea {
                            id: expandWifiMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: pageRoot.showAllWifi = !pageRoot.showAllWifi
                        }
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // 2. Hotspot Card (Optional, guarded by EnvConfig.hasHotspot)
        // ---------------------------------------------------------------------
        Rectangle {
            visible: EnvConfig.hasHotspot
            Layout.fillWidth: true
            implicitHeight: visible ? (hsCardCol.implicitHeight + Theme.spaceMd * 2) : 0
            radius: Theme.radiusMd
            color: Theme.surfaceTranslucent
            border.width: Theme.borderWidth
            border.color: Theme.glassBorder

            ColumnLayout {
                id: hsCardCol
                anchors.fill: parent
                anchors.margins: Theme.spaceMd
                spacing: Theme.spaceSm

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.spaceSm

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            text: "Wi-Fi Hotspot"
                            font.family: Theme.fontFamilySans
                            font.pixelSize: Theme.fontSizeLg
                            font.weight: Font.DemiBold
                            color: Theme.text
                        }

                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: {
                                const d = NetworkService.hotspotDetails;
                                if (!NetworkService.hotspotActive)
                                    return "Inactive";
                                const ssid = (d && d.ssid) ? d.ssid : NetworkService.hotspotSsid;
                                const band = (d && d.band) ? (d.band + " GHz") : "";
                                const ch = (d && d.channel > 0) ? ("Ch " + d.channel) : "";
                                const iface = (d && d.iface) ? d.iface : "";
                                return [ssid, band, ch, iface].filter(function(x) { return x && x.length > 0; }).join(" · ");
                            }
                            font.family: Theme.fontFamilySans
                            font.pixelSize: Theme.fontSizeSm
                            color: NetworkService.hotspotActive ? Theme.accent : Theme.subtext0
                        }
                    }

                    Rectangle {
                        implicitWidth: hsRefreshLbl.implicitWidth + Theme.spaceMd * 2
                        implicitHeight: 28
                        radius: Theme.radiusMd
                        scale: hsRefreshMouse.pressed ? Theme.pressScale : 1.0
                        color: hsRefreshMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated
                        border.width: Theme.borderWidth
                        border.color: hsRefreshMouse.containsMouse ? Theme.accent : Theme.glassBorder

                        Behavior on scale { Anim { kind: "spatialFast" } }

                        Text {
                            id: hsRefreshLbl
                            anchors.centerIn: parent
                            text: "󰑐 Refresh"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSm
                            color: Theme.subtext1
                        }

                        MouseArea {
                            id: hsRefreshMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: NetworkService.refreshHotspotDetails()
                        }
                    }

                    Rectangle {
                        implicitWidth: 38
                        implicitHeight: 20
                        radius: Theme.radiusPill
                        opacity: NetworkService.hotspotBusy ? 0.6 : 1.0
                        color: NetworkService.hotspotActive ? Theme.accent : Theme.surface1

                        Behavior on color { CAnim { kind: "effectsFast" } }

                        Rectangle {
                            width: 16
                            height: 16
                            radius: Theme.radiusPill
                            y: 2
                            x: NetworkService.hotspotActive ? 20 : 2
                            color: NetworkService.hotspotActive ? Theme.accentForeground : Theme.subtext1

                            Behavior on x { Anim { kind: "spatialFast" } }
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: !NetworkService.hotspotBusy
                            cursorShape: Qt.PointingHandCursor
                            onClicked: NetworkService.toggleHotspot()
                        }
                    }
                }

                // Connected Hotspot Clients
                ColumnLayout {
                    visible: NetworkService.hotspotActive
                    Layout.fillWidth: true
                    spacing: 4

                    Text {
                        readonly property int clientCount: (NetworkService.hotspotDetails && NetworkService.hotspotDetails.clients)
                            ? NetworkService.hotspotDetails.clients.length : 0
                        text: clientCount === 0 ? "No connected clients" : ("Connected clients (" + clientCount + ")")
                        font.family: Theme.fontFamilySans
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.subtext0
                    }

                    Repeater {
                        model: (NetworkService.hotspotDetails && NetworkService.hotspotDetails.clients)
                            ? NetworkService.hotspotDetails.clients : []

                        delegate: Rectangle {
                            id: clientRow
                            required property var modelData
                            Layout.fillWidth: true
                            implicitHeight: 34
                            radius: Theme.radiusSm
                            color: Theme.surfaceElevated
                            border.width: Theme.borderWidth
                            border.color: Theme.glassBorder

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: Theme.spaceSm
                                anchors.rightMargin: Theme.spaceSm

                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: clientRow.modelData.hostname
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeSm
                                    color: Theme.text
                                }

                                Text {
                                    text: clientRow.modelData.ip + " · " + clientRow.modelData.mac
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.subtext0
                                }
                            }
                        }
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // 3. Bluetooth Card (Hidden cleanly if controller/bluetoothctl absent)
        // ---------------------------------------------------------------------
        Rectangle {
            visible: NetworkService.btAvailable
            Layout.fillWidth: true
            implicitHeight: visible ? (btCardCol.implicitHeight + Theme.spaceMd * 2) : 0
            radius: Theme.radiusMd
            color: Theme.surfaceTranslucent
            border.width: Theme.borderWidth
            border.color: Theme.glassBorder

            ColumnLayout {
                id: btCardCol
                anchors.fill: parent
                anchors.margins: Theme.spaceMd
                spacing: Theme.spaceSm

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.spaceSm

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            text: "Bluetooth"
                            font.family: Theme.fontFamilySans
                            font.pixelSize: Theme.fontSizeLg
                            font.weight: Font.DemiBold
                            color: Theme.text
                        }

                        Text {
                            text: NetworkService.btPowered
                                ? (NetworkService.btScanning ? "Scanning for nearby devices..." : "Powered on")
                                : "Powered off"
                            font.family: Theme.fontFamilySans
                            font.pixelSize: Theme.fontSizeSm
                            color: Theme.subtext0
                        }
                    }

                    Rectangle {
                        visible: NetworkService.btPowered
                        implicitWidth: btScanLbl.implicitWidth + Theme.spaceMd * 2
                        implicitHeight: 28
                        radius: Theme.radiusMd
                        opacity: NetworkService.btScanning ? 0.6 : 1.0
                        scale: btScanMouse.pressed ? Theme.pressScale : 1.0
                        color: btScanMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated
                        border.width: Theme.borderWidth
                        border.color: btScanMouse.containsMouse ? Theme.accent : Theme.glassBorder

                        Behavior on scale { Anim { kind: "spatialFast" } }

                        Text {
                            id: btScanLbl
                            anchors.centerIn: parent
                            text: NetworkService.btScanning ? "Scanning..." : "󰂰 Scan"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSm
                            color: Theme.subtext1
                        }

                        MouseArea {
                            id: btScanMouse
                            anchors.fill: parent
                            enabled: !NetworkService.btScanning
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: NetworkService.scanBluetooth()
                        }
                    }

                    Rectangle {
                        implicitWidth: 38
                        implicitHeight: 20
                        radius: Theme.radiusPill
                        opacity: NetworkService.btBusy ? 0.6 : 1.0
                        color: NetworkService.btPowered ? Theme.accent : Theme.surface1

                        Behavior on color { CAnim { kind: "effectsFast" } }

                        Rectangle {
                            width: 16
                            height: 16
                            radius: Theme.radiusPill
                            y: 2
                            x: NetworkService.btPowered ? 20 : 2
                            color: NetworkService.btPowered ? Theme.accentForeground : Theme.subtext1

                            Behavior on x { Anim { kind: "spatialFast" } }
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: !NetworkService.btBusy
                            cursorShape: Qt.PointingHandCursor
                            onClicked: NetworkService.toggleBluetooth()
                        }
                    }
                }

                ColumnLayout {
                    visible: NetworkService.btPowered
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        visible: NetworkService.btDevices.length === 0
                        text: "No paired or discovered devices."
                        font.family: Theme.fontFamilySans
                        font.pixelSize: Theme.fontSizeSm
                        color: Theme.subtext0
                    }

                    Repeater {
                        model: NetworkService.btDevices

                        delegate: Rectangle {
                            id: btRow
                            required property var modelData

                            Layout.fillWidth: true
                            implicitHeight: 44
                            radius: Theme.radiusMd
                            color: btRow.modelData.connected
                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)
                                : Theme.surfaceElevated
                            border.width: Theme.borderWidth
                            border.color: btRow.modelData.connected
                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45)
                                : Theme.glassBorder

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: Theme.spaceSm + 2
                                anchors.rightMargin: Theme.spaceSm
                                spacing: Theme.spaceSm

                                Text {
                                    text: btRow.modelData.connected ? "󰂱" : "󰂯"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeLg
                                    color: btRow.modelData.connected ? Theme.accent : Theme.subtext1
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1

                                    Text {
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        text: btRow.modelData.name
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: Theme.fontSizeMd
                                        font.weight: btRow.modelData.connected ? Font.DemiBold : Font.Normal
                                        color: btRow.modelData.connected ? Theme.accent : Theme.text
                                    }

                                    Text {
                                        text: (btRow.modelData.connected ? "Connected" : (btRow.modelData.paired ? "Paired" : "Discovered")) +
                                            " · " + btRow.modelData.mac
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeXs
                                        color: Theme.subtext0
                                    }
                                }

                                Rectangle {
                                    implicitWidth: btActLbl.implicitWidth + Theme.spaceMd * 2
                                    implicitHeight: 28
                                    radius: Theme.radiusMd
                                    opacity: NetworkService.btBusy ? 0.6 : 1.0
                                    scale: btActMouse.pressed ? Theme.pressScale : 1.0
                                    color: btRow.modelData.connected
                                        ? Theme.surfaceTranslucent
                                        : (btActMouse.containsMouse ? Theme.accentActive : Theme.accent)
                                    border.width: btRow.modelData.connected ? Theme.borderWidth : 0
                                    border.color: Theme.glassBorder

                                    Behavior on scale { Anim { kind: "spatialFast" } }

                                    Text {
                                        id: btActLbl
                                        anchors.centerIn: parent
                                        text: btRow.modelData.connected ? "Disconnect" : (btRow.modelData.paired ? "Connect" : "Pair")
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: Theme.fontSizeSm
                                        font.weight: Font.Medium
                                        color: btRow.modelData.connected ? Theme.text : Theme.accentForeground
                                    }

                                    MouseArea {
                                        id: btActMouse
                                        anchors.fill: parent
                                        enabled: !NetworkService.btBusy
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (btRow.modelData.connected)
                                                NetworkService.disconnectBtDevice(btRow.modelData.mac);
                                            else if (btRow.modelData.paired)
                                                NetworkService.connectBtDevice(btRow.modelData.mac);
                                            else
                                                NetworkService.pairBtDevice(btRow.modelData.mac);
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
