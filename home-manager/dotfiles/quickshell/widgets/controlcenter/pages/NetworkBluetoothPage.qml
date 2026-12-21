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
    contentHeight: contentCol.implicitHeight + 48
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
        width: Math.min(parent.width - 48, 680)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 24
        spacing: 24

        // ---------------------------------------------------------------------
        // 1. Wi-Fi Group
        // ---------------------------------------------------------------------
        PrefGroup {
            title: "Wi-Fi"
            description: {
                if (!NetworkService.wifiEnabled)
                    return "Wireless radio is turned off.";
                if (NetworkService.netType === "wifi" && NetworkService.netConnection.length > 0) {
                    return "Connected to " + NetworkService.netConnection + " · ↓" +
                        NetworkService.formatNetSpeed(NetworkService.netRxBps) + "/s ↑" +
                        NetworkService.formatNetSpeed(NetworkService.netTxBps) + "/s";
                }
                if (NetworkService.netType === "ethernet")
                    return "Ethernet connected · " + NetworkService.netConnection;
                return "Select a wireless network to connect.";
            }

            headerAction: [
                Rectangle {
                    visible: NetworkService.wifiEnabled
                    implicitWidth: scanLbl.implicitWidth + 18
                    implicitHeight: 26
                    radius: 8
                    opacity: NetworkService.wifiScanning ? 0.6 : 1.0
                    color: scanMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated
                    border.width: Theme.borderWidth
                    border.color: Theme.glassBorder

                    Text {
                        id: scanLbl
                        anchors.centerIn: parent
                        text: NetworkService.wifiScanning ? "Scanning..." : "󰑐 Scan"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeXs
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
                },
                Rectangle {
                    implicitWidth: nmtuiLbl.implicitWidth + 18
                    implicitHeight: 26
                    radius: 8
                    color: nmtuiMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated
                    border.width: Theme.borderWidth
                    border.color: Theme.glassBorder

                    Text {
                        id: nmtuiLbl
                        anchors.centerIn: parent
                        text: "nmtui"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeXs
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
            ]

            // Wi-Fi Radio Switch Row
            PrefRow {
                icon: NetworkService.wifiEnabled ? "󰤨" : "󰤭"
                iconColor: NetworkService.wifiEnabled ? Theme.accent : Theme.subtext0
                title: "Wi-Fi Radio"
                subtitle: NetworkService.wifiError.length > 0
                    ? NetworkService.wifiError
                    : (NetworkService.wifiEnabled ? "Enabled" : "Disabled")

                PrefSwitch {
                    checked: NetworkService.wifiEnabled
                    busy: NetworkService.wifiBusy
                    onToggled: NetworkService.toggleWifi()
                }
            }

            // Empty state when enabled with no networks
            PrefRow {
                visible: NetworkService.wifiEnabled && NetworkService.wifiNetworks.length === 0
                showDivider: true
                title: NetworkService.wifiScanning ? "Scanning for networks..." : "No Wi-Fi networks found"
                titleColor: Theme.subtext0
            }

            // Visible Wi-Fi network rows
            Repeater {
                model: NetworkService.wifiEnabled ? pageRoot.visibleWifiNetworks : []

                delegate: ColumnLayout {
                    id: wifiItem
                    required property var modelData
                    readonly property bool isSecured: wifiItem.modelData.security.length > 0 && wifiItem.modelData.security !== "--"
                    readonly property bool showPasswordRow: pageRoot.pendingPasswordSsid === wifiItem.modelData.ssid && !wifiItem.modelData.inUse

                    Layout.fillWidth: true
                    spacing: 0

                    PrefRow {
                        showDivider: true
                        highlighted: wifiItem.modelData.inUse
                        title: wifiItem.modelData.ssid
                        subtitle: (wifiItem.modelData.inUse ? "Connected · " : "") +
                            wifiItem.modelData.signal + "%" +
                            (wifiItem.isSecured ? (" · 󰌾 " + wifiItem.modelData.security) : " · Open")

                        WifiSignalIcon {
                            netType: "wifi"
                            signal: wifiItem.modelData.signal
                            hotspotActive: false
                            activeColor: wifiItem.modelData.inUse ? Theme.accent : Theme.subtext1
                        }

                        Rectangle {
                            implicitWidth: wifiActLbl.implicitWidth + 20
                            implicitHeight: 28
                            radius: 8
                            opacity: NetworkService.wifiBusy ? 0.6 : 1.0
                            scale: wifiActMouse.pressed ? Theme.pressScale : 1.0
                            color: wifiItem.modelData.inUse
                                ? Theme.surfaceElevated
                                : (wifiActMouse.containsMouse ? Theme.accentActive : Theme.accent)
                            border.width: wifiItem.modelData.inUse ? Theme.borderWidth : 0
                            border.color: Theme.glassBorder

                            Behavior on scale { Anim { kind: "spatialFast" } }
                            Behavior on color { CAnim { kind: "effectsFast" } }

                            Text {
                                id: wifiActLbl
                                anchors.centerIn: parent
                                text: wifiItem.modelData.inUse ? "Disconnect" : (wifiItem.showPasswordRow ? "Cancel" : "Connect")
                                font.family: Theme.fontFamilySans
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                color: wifiItem.modelData.inUse ? Theme.text : Theme.accentForeground
                            }

                            MouseArea {
                                id: wifiActMouse
                                anchors.fill: parent
                                enabled: !NetworkService.wifiBusy
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (wifiItem.modelData.inUse) {
                                        pageRoot.pendingPasswordSsid = "";
                                        NetworkService.disconnectWifi();
                                    } else if (!wifiItem.isSecured) {
                                        pageRoot.pendingPasswordSsid = "";
                                        NetworkService.connectWifi(wifiItem.modelData.ssid, "");
                                    } else if (wifiItem.showPasswordRow) {
                                        pageRoot.pendingPasswordSsid = "";
                                    } else {
                                        pageRoot.pendingPasswordSsid = wifiItem.modelData.ssid;
                                    }
                                }
                            }
                        }
                    }

                    // Inline masked password entry
                    Rectangle {
                        visible: wifiItem.showPasswordRow
                        Layout.fillWidth: true
                        implicitHeight: 46
                        color: Qt.rgba(Theme.mantle.r, Theme.mantle.g, Theme.mantle.b, 0.55)

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            spacing: Theme.spaceSm

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 30
                                radius: 8
                                color: Theme.surfaceElevated
                                border.width: Theme.borderWidth
                                border.color: passInput.activeFocus ? Theme.accent : Theme.glassBorder

                                TextInput {
                                    id: passInput
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    verticalAlignment: Text.AlignVCenter
                                    echoMode: TextInput.Password
                                    color: Theme.text
                                    selectionColor: Theme.accent
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: 12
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
                                        NetworkService.connectWifi(wifiItem.modelData.ssid, pw);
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
                                        font.pixelSize: 12
                                        color: Theme.overlay1
                                    }
                                }
                            }

                            Rectangle {
                                implicitWidth: joinLbl.implicitWidth + 20
                                implicitHeight: 30
                                radius: 8
                                color: joinMouse.containsMouse ? Theme.accentActive : Theme.accent

                                Text {
                                    id: joinLbl
                                    anchors.centerIn: parent
                                    text: "Join"
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: 12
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
                                        NetworkService.connectWifi(wifiItem.modelData.ssid, pw);
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Show all / Show less row
            PrefRow {
                visible: NetworkService.wifiEnabled && NetworkService.wifiNetworks.length > pageRoot.collapsedWifiLimit
                showDivider: true
                clickable: true
                showChevron: false
                title: pageRoot.showAllWifi
                    ? "Show fewer networks"
                    : ("Show all (" + NetworkService.wifiNetworks.length + ")")
                titleColor: Theme.accent
                onClicked: pageRoot.showAllWifi = !pageRoot.showAllWifi
            }
        }

        // ---------------------------------------------------------------------
        // 2. Wi-Fi Hotspot Group (Optional)
        // ---------------------------------------------------------------------
        PrefGroup {
            visible: EnvConfig.hasHotspot
            title: "Wi-Fi Hotspot"
            description: "Share your connection over a local wireless access point."

            headerAction: [
                Rectangle {
                    implicitWidth: hsRefLbl.implicitWidth + 18
                    implicitHeight: 26
                    radius: 8
                    color: hsRefMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated
                    border.width: Theme.borderWidth
                    border.color: Theme.glassBorder

                    Text {
                        id: hsRefLbl
                        anchors.centerIn: parent
                        text: "󰑐 Refresh"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.subtext1
                    }

                    MouseArea {
                        id: hsRefMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: NetworkService.refreshHotspotDetails()
                    }
                }
            ]

            PrefRow {
                icon: "󰀃"
                iconColor: NetworkService.hotspotActive ? Theme.accent : Theme.subtext0
                title: "Access Point"
                subtitle: {
                    const d = NetworkService.hotspotDetails;
                    if (!NetworkService.hotspotActive)
                        return "Inactive";
                    const ssid = (d && d.ssid) ? d.ssid : NetworkService.hotspotSsid;
                    const band = (d && d.band) ? (d.band + " GHz") : "";
                    const ch = (d && d.channel > 0) ? ("Ch " + d.channel) : "";
                    const iface = (d && d.iface) ? d.iface : "";
                    return [ssid, band, ch, iface].filter(function(x) { return x && x.length > 0; }).join(" · ");
                }

                PrefSwitch {
                    checked: NetworkService.hotspotActive
                    busy: NetworkService.hotspotBusy
                    onToggled: NetworkService.toggleHotspot()
                }
            }

            PrefRow {
                visible: NetworkService.hotspotActive && (!NetworkService.hotspotDetails || !NetworkService.hotspotDetails.clients || NetworkService.hotspotDetails.clients.length === 0)
                showDivider: true
                title: "No connected clients"
                titleColor: Theme.subtext0
            }

            Repeater {
                model: (NetworkService.hotspotActive && NetworkService.hotspotDetails && NetworkService.hotspotDetails.clients)
                    ? NetworkService.hotspotDetails.clients : []

                delegate: PrefRow {
                    id: clientRow
                    required property var modelData
                    showDivider: true
                    icon: "󰌘"
                    title: clientRow.modelData.hostname
                    subtitle: clientRow.modelData.ip + " · " + clientRow.modelData.mac
                }
            }
        }

        // ---------------------------------------------------------------------
        // 3. Bluetooth Group (Hidden if unavailable)
        // ---------------------------------------------------------------------
        PrefGroup {
            visible: NetworkService.btAvailable
            title: "Bluetooth"
            description: "Manage paired and nearby wireless peripherals."

            headerAction: [
                Rectangle {
                    visible: NetworkService.btPowered
                    implicitWidth: btScanLbl.implicitWidth + 18
                    implicitHeight: 26
                    radius: 8
                    opacity: NetworkService.btScanning ? 0.6 : 1.0
                    color: btScanMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated
                    border.width: Theme.borderWidth
                    border.color: Theme.glassBorder

                    Text {
                        id: btScanLbl
                        anchors.centerIn: parent
                        text: NetworkService.btScanning ? "Scanning..." : "󰂰 Scan"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeXs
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
            ]

            PrefRow {
                icon: NetworkService.btPowered ? "󰂯" : "󰂲"
                iconColor: NetworkService.btPowered ? Theme.accent : Theme.subtext0
                title: "Bluetooth Power"
                subtitle: NetworkService.btPowered
                    ? (NetworkService.btScanning ? "Scanning for nearby devices..." : "Powered on")
                    : "Powered off"

                PrefSwitch {
                    checked: NetworkService.btPowered
                    busy: NetworkService.btBusy
                    onToggled: NetworkService.toggleBluetooth()
                }
            }

            PrefRow {
                visible: NetworkService.btPowered && NetworkService.btDevices.length === 0
                showDivider: true
                title: "No paired or discovered devices"
                titleColor: Theme.subtext0
            }

            Repeater {
                model: NetworkService.btPowered ? NetworkService.btDevices : []

                delegate: PrefRow {
                    id: btRow
                    required property var modelData
                    showDivider: true
                    highlighted: btRow.modelData.connected
                    icon: btRow.modelData.connected ? "󰂱" : "󰂯"
                    title: btRow.modelData.name
                    subtitle: (btRow.modelData.connected ? "Connected" : (btRow.modelData.paired ? "Paired" : "Discovered")) +
                        " · " + btRow.modelData.mac

                    Rectangle {
                        implicitWidth: btActLbl.implicitWidth + 20
                        implicitHeight: 28
                        radius: 8
                        opacity: NetworkService.btBusy ? 0.6 : 1.0
                        scale: btActMouse.pressed ? Theme.pressScale : 1.0
                        color: btRow.modelData.connected
                            ? Theme.surfaceElevated
                            : (btActMouse.containsMouse ? Theme.accentActive : Theme.accent)
                        border.width: btRow.modelData.connected ? Theme.borderWidth : 0
                        border.color: Theme.glassBorder

                        Behavior on scale { Anim { kind: "spatialFast" } }

                        Text {
                            id: btActLbl
                            anchors.centerIn: parent
                            text: btRow.modelData.connected ? "Disconnect" : (btRow.modelData.paired ? "Connect" : "Pair")
                            font.family: Theme.fontFamilySans
                            font.pixelSize: 12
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
