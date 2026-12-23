pragma ComponentBehavior: Bound

import Quickshell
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

    // 2-level navigation properties (wired dynamically by ControlCenterWindow)
    property string activeSubPage: ""
    property var activeSubPageContext: ({})
    property var openSubPage: null
    property var closeSubPage: null

    property string pendingPasswordSsid: ""
    property bool showAllWifi: false
    readonly property int collapsedWifiLimit: 5
    property bool showHotspotDetails: false

    // Level-2 Saved Wi-Fi filter
    property string savedWifiFilter: ""

    // Level-2 Custom DNS state
    property string dnsMode: "auto"
    property string dnsDraft: ""
    property string dnsValidationError: ""
    readonly property var dnsPresets: [
        { id: "auto", label: "Auto (DHCP)", servers: "", ignoreAuto: false },
        { id: "cloudflare", label: "Cloudflare 1.1.1.1", servers: "1.1.1.1, 1.0.0.1", ignoreAuto: true },
        { id: "google", label: "Google 8.8.8.8", servers: "8.8.8.8, 8.8.4.4", ignoreAuto: true },
        { id: "quad9", label: "Quad9 9.9.9.9", servers: "9.9.9.9, 149.112.112.112", ignoreAuto: true },
        { id: "custom", label: "Custom", servers: "", ignoreAuto: true }
    ]

    // 2-step 4s destructive confirmation states
    property string armedForgetWifi: ""
    property string armedRemoveBt: ""

    // Copy IP capability & feedback
    property bool hasWlCopy: false
    property bool ipCopied: false

    readonly property var visibleWifiNetworks: {
        const list = NetworkService.wifiNetworks || [];
        if (pageRoot.showAllWifi || list.length <= pageRoot.collapsedWifiLimit)
            return list;
        return list.slice(0, pageRoot.collapsedWifiLimit);
    }

    readonly property var filteredSavedWifi: {
        const list = NetworkService.savedWifiConnections || [];
        const q = pageRoot.savedWifiFilter.trim().toLowerCase();
        if (q.length === 0)
            return list;
        const out = [];
        for (let i = 0; i < list.length; i++) {
            if (String(list[i].name || "").toLowerCase().indexOf(q) !== -1)
                out.push(list[i]);
        }
        return out;
    }

    readonly property var visibleBtDevices: {
        const list = NetworkService.btDevices || [];
        if (!NetworkService.hideUnnamedBle)
            return list;
        const out = [];
        for (let i = 0; i < list.length; i++) {
            if (!NetworkService.isUnnamedBleDevice(list[i]))
                out.push(list[i]);
        }
        return out;
    }

    readonly property int hiddenUnnamedBleCount: {
        const list = NetworkService.btDevices || [];
        let hidden = 0;
        for (let i = 0; i < list.length; i++) {
            if (NetworkService.isUnnamedBleDevice(list[i]))
                hidden++;
        }
        return hidden;
    }

    readonly property bool isTwoCol: pageRoot.width >= 940
    readonly property int sidePad: pageRoot.width < 680 ? 16 : (pageRoot.width >= 1060 ? 32 : 24)

    contentWidth: width
    contentHeight: contentCol.implicitHeight + pageRoot.sidePad * 2
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Component.onCompleted: {
        wlCopyProbe.running = true;
        NetworkService.refreshWifi(false);
        NetworkService.refreshSavedWifi();
        if (EnvConfig.hasHotspot)
            NetworkService.refreshHotspotDetails();
        NetworkService.refreshBluetooth();
        if (pageRoot.activeSubPage === "wifi-details")
            NetworkService.refreshActiveWifiDetails();
    }

    onActiveSubPageChanged: {
        pageRoot.dnsValidationError = "";
        if (pageRoot.activeSubPage === "wifi-details") {
            NetworkService.refreshActiveWifiDetails();
            pageRoot.syncDnsFromDetails();
        } else if (pageRoot.activeSubPage === "saved-wifi") {
            NetworkService.refreshSavedWifi();
        } else if (pageRoot.activeSubPage === "bluetooth-advanced") {
            NetworkService.refreshBluetooth();
        }
    }

    Connections {
        target: NetworkService
        function onWifiActiveDetailsChanged() {
            pageRoot.syncDnsFromDetails();
        }
    }

    function openSub(subId, subTitle, ctx): void {
        if (typeof pageRoot.openSubPage === "function")
            pageRoot.openSubPage(subId, subTitle, ctx || {});
    }

    function syncDnsFromDetails(): void {
        const d = NetworkService.wifiActiveDetails;
        if (!d)
            return;
        const raw = String(d.dnsServers || "").trim();
        const ignoreAuto = Boolean(d.ignoreAutoDns);
        if (!ignoreAuto && raw.length === 0) {
            pageRoot.dnsMode = "auto";
            pageRoot.dnsDraft = "";
            return;
        }
        const norm = raw.replace(/\s+/g, "").replace(/,+/g, ",");
        pageRoot.dnsDraft = raw;
        if (norm === "1.1.1.1,1.0.0.1" || norm === "1.1.1.1")
            pageRoot.dnsMode = "cloudflare";
        else if (norm === "8.8.8.8,8.8.4.4" || norm === "8.8.8.8")
            pageRoot.dnsMode = "google";
        else if (norm === "9.9.9.9,149.112.112.112" || norm === "9.9.9.9")
            pageRoot.dnsMode = "quad9";
        else
            pageRoot.dnsMode = "custom";
    }

    function isValidIpv4(ip): bool {
        const m = String(ip || "").trim().match(/^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$/);
        if (!m)
            return false;
        for (let i = 1; i <= 4; i++) {
            const oct = parseInt(m[i], 10);
            if (isNaN(oct) || oct < 0 || oct > 255)
                return false;
        }
        return true;
    }

    function applyDnsPreset(preset): void {
        if (!preset || NetworkService.netType !== "wifi" || NetworkService.netConnection.length === 0)
            return;
        pageRoot.dnsValidationError = "";
        pageRoot.dnsMode = preset.id;
        if (preset.id === "custom") {
            if (pageRoot.dnsDraft.trim().length === 0 && NetworkService.wifiActiveDetails.dns.length > 0)
                pageRoot.dnsDraft = NetworkService.wifiActiveDetails.dns;
            return;
        }
        pageRoot.dnsDraft = preset.servers;
        NetworkService.setWifiDns(
            NetworkService.netConnection,
            NetworkService.netDevice,
            preset.servers,
            preset.ignoreAuto
        );
    }

    function applyCustomDns(): void {
        if (NetworkService.netType !== "wifi" || NetworkService.netConnection.length === 0)
            return;
        const tokens = pageRoot.dnsDraft.trim().split(/[,\s]+/).filter(function(t) { return t.length > 0; });
        if (tokens.length === 0) {
            pageRoot.dnsValidationError = "";
            pageRoot.dnsMode = "auto";
            NetworkService.setWifiDns(NetworkService.netConnection, NetworkService.netDevice, "", false);
            return;
        }
        for (let i = 0; i < tokens.length; i++) {
            if (!pageRoot.isValidIpv4(tokens[i])) {
                pageRoot.dnsValidationError = "Invalid IPv4 address: " + tokens[i];
                return;
            }
        }
        pageRoot.dnsValidationError = "";
        pageRoot.dnsMode = "custom";
        NetworkService.setWifiDns(
            NetworkService.netConnection,
            NetworkService.netDevice,
            tokens.join(", "),
            true
        );
    }

    function copyIpAddress(ip): void {
        const clean = (ip || "").trim();
        if (!pageRoot.hasWlCopy || clean.length === 0)
            return;
        Quickshell.execDetached(["wl-copy", "--", clean]);
        pageRoot.ipCopied = true;
        ipCopiedTimer.restart();
    }

    function armOrForgetWifi(conName): void {
        if (pageRoot.armedForgetWifi === conName) {
            pageRoot.armedForgetWifi = "";
            confirmResetTimer.stop();
            NetworkService.forgetWifiConnection(conName);
            if (pageRoot.activeSubPage === "wifi-details" && conName === NetworkService.netConnection && typeof pageRoot.closeSubPage === "function")
                pageRoot.closeSubPage();
        } else {
            pageRoot.armedForgetWifi = conName;
            pageRoot.armedRemoveBt = "";
            confirmResetTimer.restart();
        }
    }

    function armOrRemoveBt(mac): void {
        if (pageRoot.armedRemoveBt === mac) {
            pageRoot.armedRemoveBt = "";
            confirmResetTimer.stop();
            NetworkService.removeBtDevice(mac);
        } else {
            pageRoot.armedRemoveBt = mac;
            pageRoot.armedForgetWifi = "";
            confirmResetTimer.restart();
        }
    }

    Timer {
        id: confirmResetTimer
        interval: 4000
        repeat: false
        onTriggered: {
            pageRoot.armedForgetWifi = "";
            pageRoot.armedRemoveBt = "";
        }
    }

    Timer {
        id: ipCopiedTimer
        interval: 2000
        repeat: false
        onTriggered: pageRoot.ipCopied = false
    }

    Process {
        id: wlCopyProbe
        command: ["wl-copy", "--version"]
        onExited: function(exitCode) {
            pageRoot.hasWlCopy = (exitCode === 0);
        }
    }

    component CompactPillBtn: Rectangle {
        id: pillBtn

        property string text: ""
        property bool highlighted: false
        property bool danger: false
        property bool armed: false
        property bool activeEnabled: true

        signal clicked()

        implicitWidth: pillBtnLbl.implicitWidth + 16
        implicitHeight: 26
        radius: 8
        opacity: pillBtn.activeEnabled ? 1.0 : 0.45
        scale: (pillBtn.activeEnabled && pillBtnMouse.pressed) ? Theme.pressScale : 1.0
        color: {
            if (pillBtn.armed)
                return Theme.red;
            if (pillBtn.highlighted)
                return Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.18);
            if (pillBtn.activeEnabled && pillBtnMouse.containsMouse) {
                return pillBtn.danger
                    ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.18)
                    : Theme.surfaceHover;
            }
            return Theme.surfaceElevated;
        }
        border.width: Theme.borderWidth
        border.color: {
            if (pillBtn.armed)
                return Theme.red;
            if (pillBtn.highlighted)
                return Theme.accent;
            if (pillBtn.danger)
                return Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.45);
            if (pillBtn.activeEnabled && pillBtnMouse.containsMouse)
                return Theme.accent;
            return Theme.glassBorder;
        }

        Behavior on scale { Anim { kind: "spatialFast" } }
        Behavior on color { CAnim { kind: "effectsFast" } }
        Behavior on border.color { CAnim { kind: "effectsFast" } }

        Text {
            id: pillBtnLbl
            anchors.centerIn: parent
            text: pillBtn.text
            font.family: Theme.fontFamilySans
            font.pixelSize: Theme.fontSizeXs
            font.weight: (pillBtn.highlighted || pillBtn.armed) ? Font.DemiBold : Font.Medium
            color: {
                if (pillBtn.armed)
                    return Theme.accentForeground;
                if (pillBtn.highlighted)
                    return Theme.accent;
                if (pillBtn.danger)
                    return Theme.red;
                return Theme.subtext1;
            }
        }

        MouseArea {
            id: pillBtnMouse
            anchors.fill: parent
            enabled: pillBtn.activeEnabled
            hoverEnabled: true
            cursorShape: pillBtn.activeEnabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: pillBtn.clicked()
        }
    }

    component DetailKvRow: RowLayout {
        id: kvRoot

        property string label: ""
        property string value: ""

        Layout.fillWidth: true
        spacing: Theme.spaceSm

        Text {
            text: kvRoot.label
            font.family: Theme.fontFamilySans
            font.pixelSize: Theme.fontSizeSm
            color: Theme.subtext0
        }

        Item { Layout.fillWidth: true }

        Text {
            elide: Text.ElideRight
            text: kvRoot.value.length > 0 ? kvRoot.value : "—"
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSm
            color: Theme.text
        }
    }

    component BtDeviceRow: PrefRow {
        id: btRow
        required property var devData
        readonly property bool isRemoveArmed: pageRoot.armedRemoveBt === btRow.devData.mac

        showDivider: true
        highlighted: btRow.devData.connected
        stackOnCompact: true
        icon: btRow.devData.connected ? "󰂱" : "󰂯"
        title: btRow.devData.name
        subtitle: btRow.isRemoveArmed
            ? "Click Confirm within 4s to remove this device"
            : ((btRow.devData.connected ? "Connected" : (btRow.devData.paired ? "Paired" : "Discovered")) +
                (btRow.devData.trusted ? " · Trusted" : "") +
                " · " + btRow.devData.mac)

        Rectangle {
            visible: btRow.devData.battery >= 0
            implicitWidth: btBatLbl.implicitWidth + 12
            implicitHeight: 22
            radius: Theme.radiusPill
            color: btRow.devData.battery <= 20
                ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.16)
                : Qt.rgba(Theme.green.r, Theme.green.g, Theme.green.b, 0.14)
            border.width: Theme.borderWidth
            border.color: btRow.devData.battery <= 20
                ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.5)
                : Qt.rgba(Theme.green.r, Theme.green.g, Theme.green.b, 0.45)

            Text {
                id: btBatLbl
                anchors.centerIn: parent
                text: "󰥉 " + btRow.devData.battery + "%"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeXs
                font.weight: Font.DemiBold
                color: btRow.devData.battery <= 20 ? Theme.red : Theme.green
            }
        }

        CompactPillBtn {
            visible: btRow.devData.paired
            text: btRow.devData.trusted ? "Trusted" : "Trust"
            highlighted: btRow.devData.trusted
            activeEnabled: !NetworkService.btBusy
            onClicked: NetworkService.toggleBtTrust(btRow.devData.mac, btRow.devData.trusted)
        }

        Rectangle {
            implicitWidth: btActLbl.implicitWidth + 20
            implicitHeight: 28
            radius: 8
            opacity: NetworkService.btBusy ? 0.6 : 1.0
            scale: btActMouse.pressed ? Theme.pressScale : 1.0
            color: btRow.devData.connected
                ? Theme.surfaceElevated
                : (btActMouse.containsMouse ? Theme.accentActive : Theme.accent)
            border.width: btRow.devData.connected ? Theme.borderWidth : 0
            border.color: Theme.glassBorder

            Behavior on scale { Anim { kind: "spatialFast" } }

            Text {
                id: btActLbl
                anchors.centerIn: parent
                text: btRow.devData.connected ? "Disconnect" : (btRow.devData.paired ? "Connect" : "Pair")
                font.family: Theme.fontFamilySans
                font.pixelSize: 12
                font.weight: Font.Medium
                color: btRow.devData.connected ? Theme.text : Theme.accentForeground
            }

            MouseArea {
                id: btActMouse
                anchors.fill: parent
                enabled: !NetworkService.btBusy
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (btRow.devData.connected)
                        NetworkService.disconnectBtDevice(btRow.devData.mac);
                    else if (btRow.devData.paired)
                        NetworkService.connectBtDevice(btRow.devData.mac);
                    else
                        NetworkService.pairBtDevice(btRow.devData.mac);
                }
            }
        }

        CompactPillBtn {
            visible: btRow.devData.paired
            text: btRow.isRemoveArmed ? "Confirm?" : "Forget"
            danger: true
            armed: btRow.isRemoveArmed
            activeEnabled: !NetworkService.btBusy
            onClicked: pageRoot.armOrRemoveBt(btRow.devData.mac)
        }
    }

    ColumnLayout {
        id: contentCol
        width: Math.min(pageRoot.width - pageRoot.sidePad * 2, pageRoot.isTwoCol ? 1160 : 720)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: pageRoot.sidePad
        spacing: 20

        // =====================================================================
        // LEVEL 1: Network & Bluetooth Overview
        // =====================================================================
        GridLayout {
            visible: pageRoot.activeSubPage === ""
            Layout.fillWidth: true
            columns: pageRoot.isTwoCol ? 2 : 1
            columnSpacing: 24
            rowSpacing: 20

            // Left Column: Wi-Fi
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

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

                    PrefRow {
                        visible: NetworkService.wifiEnabled && NetworkService.wifiNetworks.length === 0
                        showDivider: true
                        title: NetworkService.wifiScanning ? "Scanning for networks..." : "No Wi-Fi networks found"
                        titleColor: Theme.subtext0
                    }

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
                                stackOnCompact: wifiItem.modelData.inUse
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

                                CompactPillBtn {
                                    visible: wifiItem.modelData.inUse
                                    text: "Details & DNS ›"
                                    highlighted: true
                                    onClicked: pageRoot.openSub("wifi-details", "Wi-Fi Details & DNS", {})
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

                    // Level-2 navigation row: Saved Wi-Fi Networks & Hidden SSID
                    PrefRow {
                        showDivider: true
                        clickable: true
                        showChevron: true
                        icon: "󰆓"
                        iconColor: Theme.accent
                        title: "Saved Wi-Fi Networks (" + NetworkService.savedWifiConnections.length + ")"
                        subtitle: "Manage stored profiles, auto-connect, and join hidden networks"
                        onClicked: pageRoot.openSub("saved-wifi", "Saved Wi-Fi Networks", {})
                    }
                }
            } // end Left Column

            // Right Column: Wi-Fi Hotspot + Bluetooth
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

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
                            const ssid = (d && d.ssid) ? d.ssid : NetworkService.hotspotSsid;
                            const band = (d && d.band) ? (d.band + " GHz") : "";
                            if (!NetworkService.hotspotActive) {
                                const cfg = [ssid, band].filter(function(x) { return x && x.length > 0; }).join(" · ");
                                return cfg.length > 0 ? ("Inactive · Configured: " + cfg) : "Inactive";
                            }
                            const ch = (d && d.channel > 0) ? ("Ch " + d.channel) : "";
                            const iface = (d && d.iface) ? d.iface : "";
                            const clients = (d && Array.isArray(d.clients)) ? d.clients.length : 0;
                            const clientStr = clients + (clients === 1 ? " client" : " clients");
                            return [ssid, band, ch, iface, clientStr].filter(function(x) { return x && x.length > 0; }).join(" · ");
                        }

                        CompactPillBtn {
                            text: pageRoot.showHotspotDetails ? "Details ▴" : "Details ▾"
                            highlighted: pageRoot.showHotspotDetails
                            onClicked: {
                                pageRoot.showHotspotDetails = !pageRoot.showHotspotDetails;
                                if (pageRoot.showHotspotDetails)
                                    NetworkService.refreshHotspotDetails();
                            }
                        }

                        PrefSwitch {
                            checked: NetworkService.hotspotActive
                            busy: NetworkService.hotspotBusy
                            onToggled: NetworkService.toggleHotspot()
                        }
                    }

                    Rectangle {
                        visible: pageRoot.showHotspotDetails
                        Layout.fillWidth: true
                        implicitHeight: pageRoot.showHotspotDetails ? (hsDetailCol.implicitHeight + 24) : 0
                        color: Qt.rgba(Theme.mantle.r, Theme.mantle.g, Theme.mantle.b, 0.55)

                        Rectangle {
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 1
                            color: Theme.glassBorder
                        }

                        ColumnLayout {
                            id: hsDetailCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            anchors.topMargin: 12
                            spacing: 8

                            DetailKvRow {
                                label: "Configured SSID"
                                value: (NetworkService.hotspotDetails && NetworkService.hotspotDetails.ssid)
                                    ? NetworkService.hotspotDetails.ssid
                                    : NetworkService.hotspotSsid
                            }

                            DetailKvRow {
                                label: "Band & Channel"
                                value: {
                                    const d = NetworkService.hotspotDetails;
                                    if (!d)
                                        return "—";
                                    const b = d.band ? (d.band + " GHz") : "";
                                    const c = d.channel > 0 ? ("Channel " + d.channel) : "Auto";
                                    return b.length > 0 ? (b + " · " + c) : c;
                                }
                            }

                            DetailKvRow {
                                label: "Interface"
                                value: (NetworkService.hotspotDetails && NetworkService.hotspotDetails.iface)
                                    ? NetworkService.hotspotDetails.iface
                                    : "—"
                            }

                            DetailKvRow {
                                visible: NetworkService.hotspotDetails && NetworkService.hotspotDetails.ip && NetworkService.hotspotDetails.ip.length > 0
                                label: "AP Gateway IP"
                                value: (NetworkService.hotspotDetails && NetworkService.hotspotDetails.ip) ? NetworkService.hotspotDetails.ip : ""
                            }

                            DetailKvRow {
                                label: "Connected Clients"
                                value: String((NetworkService.hotspotDetails && Array.isArray(NetworkService.hotspotDetails.clients))
                                    ? NetworkService.hotspotDetails.clients.length : 0)
                            }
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

                // Bluetooth Group (Level 1)
                PrefGroup {
                    visible: NetworkService.btAvailable
                    title: "Bluetooth"
                    description: "Paired peripherals and named nearby Bluetooth devices."

                    headerAction: [
                        Rectangle {
                            visible: NetworkService.btPowered
                            implicitWidth: btScanLbl.implicitWidth + 18
                            implicitHeight: 26
                            radius: 8
                            opacity: NetworkService.btScanning ? 0.6 : 1.0
                            color: btScanMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated
                            border.width: Theme.borderWidth
                            border.color: NetworkService.btScanning ? Theme.accent : Theme.glassBorder

                            Text {
                                id: btScanLbl
                                anchors.centerIn: parent
                                text: NetworkService.btScanning ? "Scanning (10s)..." : "󰂰 Scan"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeXs
                                color: NetworkService.btScanning ? Theme.accent : Theme.subtext1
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
                        subtitle: NetworkService.btError.length > 0
                            ? NetworkService.btError
                            : (NetworkService.btPowered
                                ? (NetworkService.btScanning ? "Scanning for nearby devices..." : "Powered on")
                                : "Powered off")

                        PrefSwitch {
                            checked: NetworkService.btPowered
                            busy: NetworkService.btBusy
                            onToggled: NetworkService.toggleBluetooth()
                        }
                    }

                    PrefRow {
                        visible: NetworkService.btPowered && pageRoot.visibleBtDevices.length === 0
                        showDivider: true
                        title: "No paired or named devices"
                        subtitle: pageRoot.hiddenUnnamedBleCount > 0
                            ? (pageRoot.hiddenUnnamedBleCount + (pageRoot.hiddenUnnamedBleCount === 1 ? " unnamed BLE device hidden" : " unnamed BLE devices hidden"))
                            : ""
                        titleColor: Theme.subtext0
                    }

                    Repeater {
                        model: NetworkService.btPowered ? pageRoot.visibleBtDevices : []

                        delegate: BtDeviceRow {
                            required property var modelData
                            devData: modelData
                        }
                    }

                    // Level-2 navigation row: Bluetooth Adapter & Devices
                    PrefRow {
                        showDivider: true
                        clickable: true
                        showChevron: true
                        icon: "󰂰"
                        iconColor: Theme.accent
                        title: "Adapter & Scan Settings"
                        subtitle: {
                            const parts = [];
                            if (NetworkService.btPowered) {
                                parts.push(NetworkService.btDiscoverable ? "Discoverable" : "Hidden");
                                parts.push(NetworkService.btPairable ? "Pairable" : "Not pairable");
                            } else {
                                parts.push("Adapter controls & BLE filtering");
                            }
                            if (NetworkService.hideUnnamedBle && pageRoot.hiddenUnnamedBleCount > 0)
                                parts.push(pageRoot.hiddenUnnamedBleCount + " unnamed BLE hidden");
                            return parts.join(" · ");
                        }
                        onClicked: pageRoot.openSub("bluetooth-advanced", "Bluetooth Adapter & Devices", {})
                    }
                }
            } // end Right Column
        }

        // =====================================================================
        // LEVEL 2A: Wi-Fi Details & DNS ("wifi-details")
        // =====================================================================
        GridLayout {
            visible: pageRoot.activeSubPage === "wifi-details"
            Layout.fillWidth: true
            columns: pageRoot.isTwoCol ? 2 : 1
            columnSpacing: 24
            rowSpacing: 20

            // Left Column: Connection Details & Profile Controls
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

                PrefGroup {
                    title: "Connection Details"
                    description: NetworkService.netType === "wifi" && NetworkService.netConnection.length > 0
                        ? ("Active Wi-Fi profile: " + NetworkService.netConnection)
                        : "Connect to a Wi-Fi network to view details and configure DNS."

                    headerAction: [
                        Rectangle {
                            visible: NetworkService.netType === "wifi"
                            implicitWidth: detRefLbl.implicitWidth + 18
                            implicitHeight: 26
                            radius: 8
                            color: detRefMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated
                            border.width: Theme.borderWidth
                            border.color: Theme.glassBorder

                            Text {
                                id: detRefLbl
                                anchors.centerIn: parent
                                text: "󰑐 Refresh"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.subtext1
                            }

                            MouseArea {
                                id: detRefMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: NetworkService.refreshActiveWifiDetails()
                            }
                        }
                    ]

                    PrefRow {
                        visible: NetworkService.netType !== "wifi" || NetworkService.netConnection.length === 0
                        icon: "󰤭"
                        iconColor: Theme.subtext0
                        title: "No active Wi-Fi connection"
                        subtitle: "Return to Network & Bluetooth to connect to a wireless network."
                        titleColor: Theme.subtext0
                    }

                    PrefRow {
                        visible: NetworkService.netType === "wifi" && NetworkService.netConnection.length > 0
                        icon: "󰩟"
                        iconColor: Theme.accent
                        title: "IPv4 Address"
                        subtitle: NetworkService.wifiDetailsLoading
                            ? "Loading..."
                            : (NetworkService.wifiActiveDetails.ip4.length > 0 ? NetworkService.wifiActiveDetails.ip4 : "—")

                        CompactPillBtn {
                            visible: pageRoot.hasWlCopy && NetworkService.wifiActiveDetails.ip4Clean.length > 0
                            text: pageRoot.ipCopied ? "󰄬 Copied" : "Copy IP"
                            highlighted: pageRoot.ipCopied
                            onClicked: pageRoot.copyIpAddress(NetworkService.wifiActiveDetails.ip4Clean)
                        }
                    }

                    Rectangle {
                        visible: NetworkService.netType === "wifi" && NetworkService.netConnection.length > 0
                        Layout.fillWidth: true
                        implicitHeight: kvBlock.implicitHeight + 24
                        color: "transparent"

                        Rectangle {
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 1
                            color: Theme.glassBorder
                        }

                        ColumnLayout {
                            id: kvBlock
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            anchors.topMargin: 12
                            spacing: 8

                            DetailKvRow {
                                label: "Gateway"
                                value: NetworkService.wifiActiveDetails.gateway
                            }

                            DetailKvRow {
                                label: "Current DNS"
                                value: NetworkService.wifiActiveDetails.dns
                            }

                            DetailKvRow {
                                label: "Frequency / Link"
                                value: {
                                    const f = NetworkService.wifiActiveDetails.freq || "";
                                    const r = NetworkService.wifiActiveDetails.rate || "";
                                    if (f.length > 0 && r.length > 0)
                                        return f + " · " + r;
                                    return f.length > 0 ? f : r;
                                }
                            }

                            DetailKvRow {
                                label: "MAC / Interface"
                                value: {
                                    const m = NetworkService.wifiActiveDetails.mac || "";
                                    const dev = NetworkService.wifiActiveDetails.device || NetworkService.netDevice;
                                    if (m.length > 0 && dev.length > 0)
                                        return m + " (" + dev + ")";
                                    return m.length > 0 ? m : dev;
                                }
                            }
                        }
                    }

                    PrefRow {
                        visible: NetworkService.netType === "wifi" && NetworkService.netConnection.length > 0
                        showDivider: true
                        icon: "󰑓"
                        iconColor: Theme.subtext1
                        title: "Auto-Connect"
                        subtitle: "Automatically join this network when in range"

                        PrefSwitch {
                            checked: NetworkService.wifiActiveDetails.autoconnect
                            busy: NetworkService.wifiBusy
                            onToggled: NetworkService.setWifiAutoconnect(
                                NetworkService.netConnection,
                                !NetworkService.wifiActiveDetails.autoconnect
                            )
                        }
                    }

                    PrefRow {
                        visible: NetworkService.netType === "wifi" && NetworkService.netConnection.length > 0
                        showDivider: true
                        icon: "󰖩"
                        iconColor: Theme.subtext1
                        title: "Metered Connection"
                        subtitle: "Hint to applications to limit background data usage"

                        PrefSwitch {
                            checked: NetworkService.wifiActiveDetails.metered
                            busy: NetworkService.wifiBusy
                            onToggled: NetworkService.setWifiMetered(
                                NetworkService.netConnection,
                                !NetworkService.wifiActiveDetails.metered
                            )
                        }
                    }

                    PrefRow {
                        visible: NetworkService.netType === "wifi" && NetworkService.netConnection.length > 0
                        showDivider: true
                        icon: "󰩺"
                        iconColor: Theme.red
                        title: "Forget Network"
                        subtitle: pageRoot.armedForgetWifi === NetworkService.netConnection
                            ? "Click Confirm within 4s to remove this saved profile"
                            : "Remove saved credentials and disconnect"

                        CompactPillBtn {
                            text: pageRoot.armedForgetWifi === NetworkService.netConnection ? "Confirm?" : "Forget"
                            danger: true
                            armed: pageRoot.armedForgetWifi === NetworkService.netConnection
                            activeEnabled: !NetworkService.wifiBusy && NetworkService.netConnection.length > 0
                            onClicked: pageRoot.armOrForgetWifi(NetworkService.netConnection)
                        }
                    }
                }
            }

            // Right Column: DNS Configuration
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

                PrefGroup {
                    title: "DNS Configuration"
                    description: "Configure IPv4 DNS resolvers for the active Wi-Fi profile via NetworkManager."

                    PrefRow {
                        visible: NetworkService.netType !== "wifi" || NetworkService.netConnection.length === 0
                        icon: "󰇖"
                        iconColor: Theme.subtext0
                        title: "Connect to Wi-Fi to configure DNS"
                        titleColor: Theme.subtext0
                    }

                    PrefRow {
                        visible: NetworkService.netType === "wifi" && NetworkService.netConnection.length > 0
                        icon: "󰇖"
                        iconColor: Theme.accent
                        title: "Active DNS Mode"
                        subtitle: NetworkService.wifiActiveDetails.ignoreAutoDns && NetworkService.wifiActiveDetails.dnsServers.length > 0
                            ? ("Custom · " + NetworkService.wifiActiveDetails.dnsServers)
                            : ("Auto (DHCP)" + (NetworkService.wifiActiveDetails.dns.length > 0 ? (" · " + NetworkService.wifiActiveDetails.dns) : ""))
                    }

                    Rectangle {
                        visible: NetworkService.netType === "wifi" && NetworkService.netConnection.length > 0
                        Layout.fillWidth: true
                        implicitHeight: dnsInnerCol.implicitHeight + 24
                        color: "transparent"

                        Rectangle {
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 1
                            color: Theme.glassBorder
                        }

                        ColumnLayout {
                            id: dnsInnerCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            anchors.topMargin: 12
                            spacing: 12

                            Text {
                                text: "DNS Presets"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Font.DemiBold
                                color: Theme.subtext1
                            }

                            Flow {
                                Layout.fillWidth: true
                                spacing: 6

                                Repeater {
                                    model: pageRoot.dnsPresets

                                    delegate: CompactPillBtn {
                                        id: dnsPresetBtn
                                        required property var modelData
                                        text: dnsPresetBtn.modelData.label
                                        highlighted: pageRoot.dnsMode === dnsPresetBtn.modelData.id
                                        activeEnabled: !NetworkService.wifiBusy
                                        onClicked: pageRoot.applyDnsPreset(dnsPresetBtn.modelData)
                                    }
                                }
                            }

                            Text {
                                text: "Custom IPv4 DNS Servers (comma or space separated)"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Font.DemiBold
                                color: Theme.subtext1
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Theme.spaceSm

                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 34
                                    radius: 8
                                    color: Theme.surfaceElevated
                                    border.width: Theme.borderWidth
                                    border.color: dnsField.activeFocus ? Theme.accent : Theme.glassBorder

                                    TextInput {
                                        id: dnsField
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        verticalAlignment: Text.AlignVCenter
                                        color: Theme.text
                                        selectionColor: Theme.accent
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSm
                                        clip: true
                                        text: pageRoot.dnsDraft
                                        onTextEdited: {
                                            pageRoot.dnsDraft = dnsField.text;
                                            pageRoot.dnsMode = dnsField.text.trim().length > 0 ? "custom" : "auto";
                                            pageRoot.dnsValidationError = "";
                                        }
                                        Keys.onReturnPressed: pageRoot.applyCustomDns()

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            visible: dnsField.text.length === 0
                                            text: "e.g. 1.1.1.1, 1.0.0.1 (blank for DHCP)"
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: Theme.fontSizeSm
                                            color: Theme.overlay1
                                        }
                                    }
                                }

                                Rectangle {
                                    implicitWidth: applyDnsLbl.implicitWidth + 20
                                    implicitHeight: 34
                                    radius: 8
                                    opacity: NetworkService.wifiBusy ? 0.6 : 1.0
                                    scale: applyDnsMouse.pressed ? Theme.pressScale : 1.0
                                    color: applyDnsMouse.containsMouse ? Theme.accentActive : Theme.accent

                                    Behavior on scale { Anim { kind: "spatialFast" } }
                                    Behavior on color { CAnim { kind: "effectsFast" } }

                                    Text {
                                        id: applyDnsLbl
                                        anchors.centerIn: parent
                                        text: NetworkService.wifiBusy ? "Applying..." : "Apply DNS"
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: Theme.fontSizeSm
                                        font.weight: Font.DemiBold
                                        color: Theme.accentForeground
                                    }

                                    MouseArea {
                                        id: applyDnsMouse
                                        anchors.fill: parent
                                        enabled: !NetworkService.wifiBusy
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: pageRoot.applyCustomDns()
                                    }
                                }
                            }

                            Text {
                                visible: pageRoot.dnsValidationError.length > 0 || NetworkService.wifiError.length > 0
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                text: pageRoot.dnsValidationError.length > 0 ? pageRoot.dnsValidationError : NetworkService.wifiError
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.red
                            }
                        }
                    }
                }
            }
        }

        // =====================================================================
        // LEVEL 2B: Saved Wi-Fi Networks & Hidden SSID ("saved-wifi")
        // =====================================================================
        GridLayout {
            visible: pageRoot.activeSubPage === "saved-wifi"
            Layout.fillWidth: true
            columns: pageRoot.isTwoCol ? 2 : 1
            columnSpacing: 24
            rowSpacing: 20

            // Left Column: Saved Profiles with Search
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

                PrefGroup {
                    title: "Saved Wi-Fi Networks"
                    description: "Manage auto-connect preferences and forget stored NetworkManager profiles."

                    headerAction: [
                        Rectangle {
                            implicitWidth: svRefLbl.implicitWidth + 18
                            implicitHeight: 26
                            radius: 8
                            color: svRefMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated
                            border.width: Theme.borderWidth
                            border.color: Theme.glassBorder

                            Text {
                                id: svRefLbl
                                anchors.centerIn: parent
                                text: "󰑐 Refresh"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.subtext1
                            }

                            MouseArea {
                                id: svRefMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: NetworkService.refreshSavedWifi()
                            }
                        }
                    ]

                    // Filter Input Row
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 50
                        color: "transparent"

                        Rectangle {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            anchors.topMargin: 8
                            anchors.bottomMargin: 8
                            radius: 8
                            color: Theme.surfaceElevated
                            border.width: Theme.borderWidth
                            border.color: savedFilterInput.activeFocus ? Theme.accent : Theme.glassBorder

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 8
                                spacing: 6

                                Text {
                                    text: "󰍉"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSm
                                    color: Theme.subtext0
                                }

                                TextInput {
                                    id: savedFilterInput
                                    Layout.fillWidth: true
                                    color: Theme.text
                                    selectionColor: Theme.accent
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: 12
                                    clip: true
                                    text: pageRoot.savedWifiFilter
                                    onTextEdited: pageRoot.savedWifiFilter = savedFilterInput.text

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: savedFilterInput.text.length === 0
                                        text: "Filter saved networks..."
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: 12
                                        color: Theme.overlay1
                                    }
                                }

                                Text {
                                    visible: pageRoot.savedWifiFilter.length > 0
                                    text: "✕"
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: 11
                                    color: Theme.subtext0

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: pageRoot.savedWifiFilter = ""
                                    }
                                }
                            }
                        }
                    }

                    PrefRow {
                        visible: pageRoot.filteredSavedWifi.length === 0
                        showDivider: true
                        title: NetworkService.savedWifiLoading
                            ? "Loading saved profiles..."
                            : (pageRoot.savedWifiFilter.trim().length > 0 ? "No saved networks match filter" : "No saved Wi-Fi profiles")
                        titleColor: Theme.subtext0
                    }

                    Repeater {
                        model: pageRoot.filteredSavedWifi

                        delegate: PrefRow {
                            id: savedRow
                            required property var modelData
                            readonly property bool isArmed: pageRoot.armedForgetWifi === savedRow.modelData.name

                            showDivider: true
                            highlighted: savedRow.modelData.isActive
                            icon: savedRow.modelData.isActive ? "󰤨" : "󰤥"
                            title: savedRow.modelData.name
                            subtitle: savedRow.isArmed
                                ? "Click Confirm within 4s to forget this saved network"
                                : ((savedRow.modelData.isActive ? "Active · " : "") + (savedRow.modelData.autoconnect ? "Auto-connect on" : "Auto-connect off"))

                            PrefSwitch {
                                checked: savedRow.modelData.autoconnect
                                busy: NetworkService.wifiBusy
                                onToggled: NetworkService.setWifiAutoconnect(savedRow.modelData.name, !savedRow.modelData.autoconnect)
                            }

                            CompactPillBtn {
                                text: savedRow.isArmed ? "Confirm?" : "Forget"
                                danger: true
                                armed: savedRow.isArmed
                                activeEnabled: !NetworkService.wifiBusy
                                onClicked: pageRoot.armOrForgetWifi(savedRow.modelData.name)
                            }
                        }
                    }
                }
            }

            // Right Column: Join Hidden Network
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

                PrefGroup {
                    title: "Join Hidden Network"
                    description: "Connect to a wireless network that does not broadcast its SSID."

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: hiddenFormCol.implicitHeight + 24
                        color: "transparent"

                        ColumnLayout {
                            id: hiddenFormCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            anchors.topMargin: 12
                            spacing: 10

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 34
                                radius: 8
                                color: Theme.surfaceElevated
                                border.width: Theme.borderWidth
                                border.color: hiddenSsidInput.activeFocus ? Theme.accent : Theme.glassBorder

                                TextInput {
                                    id: hiddenSsidInput
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    verticalAlignment: Text.AlignVCenter
                                    color: Theme.text
                                    selectionColor: Theme.accent
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: 12
                                    clip: true

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: hiddenSsidInput.text.length === 0
                                        text: "Network SSID"
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: 12
                                        color: Theme.overlay1
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 34
                                radius: 8
                                color: Theme.surfaceElevated
                                border.width: Theme.borderWidth
                                border.color: hiddenPassInput.activeFocus ? Theme.accent : Theme.glassBorder

                                TextInput {
                                    id: hiddenPassInput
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

                                    Keys.onReturnPressed: {
                                        const s = hiddenSsidInput.text.trim();
                                        const p = hiddenPassInput.text;
                                        if (s.length === 0)
                                            return;
                                        hiddenSsidInput.text = "";
                                        hiddenPassInput.text = "";
                                        NetworkService.connectHiddenWifi(s, p);
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: hiddenPassInput.text.length === 0
                                        text: "Password (optional)"
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: 12
                                        color: Theme.overlay1
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true

                                Text {
                                    Layout.fillWidth: true
                                    wrapMode: Text.WordWrap
                                    text: NetworkService.wifiError
                                    visible: NetworkService.wifiError.length > 0
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.red
                                }

                                Item { Layout.fillWidth: true; visible: NetworkService.wifiError.length === 0 }

                                Rectangle {
                                    implicitWidth: hiddenConnectLbl.implicitWidth + 24
                                    implicitHeight: 32
                                    radius: 8
                                    opacity: (hiddenSsidInput.text.trim().length > 0 && !NetworkService.wifiBusy && NetworkService.wifiEnabled) ? 1.0 : 0.45
                                    color: hiddenConnectMouse.containsMouse ? Theme.accentActive : Theme.accent

                                    Text {
                                        id: hiddenConnectLbl
                                        anchors.centerIn: parent
                                        text: NetworkService.wifiBusy ? "Connecting..." : "Connect"
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                        color: Theme.accentForeground
                                    }

                                    MouseArea {
                                        id: hiddenConnectMouse
                                        anchors.fill: parent
                                        enabled: hiddenSsidInput.text.trim().length > 0 && !NetworkService.wifiBusy && NetworkService.wifiEnabled
                                        hoverEnabled: true
                                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: {
                                            const s = hiddenSsidInput.text.trim();
                                            const p = hiddenPassInput.text;
                                            hiddenSsidInput.text = "";
                                            hiddenPassInput.text = "";
                                            NetworkService.connectHiddenWifi(s, p);
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // =====================================================================
        // LEVEL 2C: Bluetooth Adapter & Devices ("bluetooth-advanced")
        // =====================================================================
        GridLayout {
            visible: pageRoot.activeSubPage === "bluetooth-advanced"
            Layout.fillWidth: true
            columns: pageRoot.isTwoCol ? 2 : 1
            columnSpacing: 24
            rowSpacing: 20

            // Left Column: Adapter Settings & BLE Filter
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

                PrefGroup {
                    title: "Adapter Settings"
                    description: "Bluetooth controller visibility, pairing permissions, and BLE noise filter."

                    headerAction: [
                        Rectangle {
                            visible: NetworkService.btPowered
                            implicitWidth: btAdvScanLbl.implicitWidth + 18
                            implicitHeight: 26
                            radius: 8
                            opacity: NetworkService.btScanning ? 0.6 : 1.0
                            color: btAdvScanMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated
                            border.width: Theme.borderWidth
                            border.color: NetworkService.btScanning ? Theme.accent : Theme.glassBorder

                            Text {
                                id: btAdvScanLbl
                                anchors.centerIn: parent
                                text: NetworkService.btScanning ? "Scanning (10s)..." : "󰂰 Scan"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeXs
                                color: NetworkService.btScanning ? Theme.accent : Theme.subtext1
                            }

                            MouseArea {
                                id: btAdvScanMouse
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
                        subtitle: NetworkService.btError.length > 0
                            ? NetworkService.btError
                            : (NetworkService.btPowered ? "Powered on" : "Powered off")

                        PrefSwitch {
                            checked: NetworkService.btPowered
                            busy: NetworkService.btBusy
                            onToggled: NetworkService.toggleBluetooth()
                        }
                    }

                    PrefRow {
                        visible: NetworkService.btPowered
                        showDivider: true
                        icon: "󰂰"
                        iconColor: NetworkService.btDiscoverable ? Theme.accent : Theme.subtext1
                        title: "Discoverable"
                        subtitle: NetworkService.btDiscoverable ? "Visible to nearby Bluetooth devices" : "Hidden from nearby scans"

                        PrefSwitch {
                            checked: NetworkService.btDiscoverable
                            busy: NetworkService.btBusy
                            onToggled: NetworkService.toggleBtDiscoverable()
                        }
                    }

                    PrefRow {
                        visible: NetworkService.btPowered
                        showDivider: true
                        icon: "󰂱"
                        iconColor: NetworkService.btPairable ? Theme.accent : Theme.subtext1
                        title: "Pairable"
                        subtitle: NetworkService.btPairable ? "Accepting new pairing requests" : "New pairing requests blocked"

                        PrefSwitch {
                            checked: NetworkService.btPairable
                            busy: NetworkService.btBusy
                            onToggled: NetworkService.toggleBtPairable()
                        }
                    }

                    PrefRow {
                        showDivider: true
                        icon: "󰈈"
                        iconColor: NetworkService.hideUnnamedBle ? Theme.accent : Theme.subtext1
                        title: "Hide unnamed BLE devices"
                        subtitle: pageRoot.hiddenUnnamedBleCount > 0
                            ? (pageRoot.hiddenUnnamedBleCount + (pageRoot.hiddenUnnamedBleCount === 1 ? " unnamed BLE device hidden" : " unnamed BLE devices hidden"))
                            : "Hides unpaired devices reporting only a raw MAC address"

                        PrefSwitch {
                            checked: NetworkService.hideUnnamedBle
                            onToggled: NetworkService.hideUnnamedBle = !NetworkService.hideUnnamedBle
                        }
                    }
                }
            }

            // Right Column: Full Paired & Discovered Devices
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

                PrefGroup {
                    title: "Paired & Discovered Devices"
                    description: NetworkService.btPowered
                        ? (pageRoot.visibleBtDevices.length + (pageRoot.visibleBtDevices.length === 1 ? " device shown" : " devices shown"))
                        : "Turn on Bluetooth to manage devices."

                    PrefRow {
                        visible: !NetworkService.btPowered || pageRoot.visibleBtDevices.length === 0
                        title: NetworkService.btPowered ? "No Bluetooth devices shown" : "Bluetooth is powered off"
                        subtitle: (NetworkService.btPowered && NetworkService.hideUnnamedBle && pageRoot.hiddenUnnamedBleCount > 0)
                            ? (pageRoot.hiddenUnnamedBleCount + (pageRoot.hiddenUnnamedBleCount === 1 ? " unnamed BLE device hidden" : " unnamed BLE devices hidden"))
                            : ""
                        titleColor: Theme.subtext0
                    }

                    Repeater {
                        model: NetworkService.btPowered ? pageRoot.visibleBtDevices : []

                        delegate: BtDeviceRow {
                            required property var modelData
                            devData: modelData
                        }
                    }
                }
            }
        }
    }
}
