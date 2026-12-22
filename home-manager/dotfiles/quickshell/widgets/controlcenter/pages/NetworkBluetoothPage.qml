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

    property string pendingPasswordSsid: ""
    property bool showAllWifi: false
    readonly property int collapsedWifiLimit: 5

    // Collapsible drawer states (collapsed by default for uncluttered initial view)
    property bool showActiveWifiDetails: false
    property bool showHiddenWifi: false
    property bool showSavedWifi: false
    property bool showHotspotDetails: false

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
            pageRoot.showActiveWifiDetails = false;
            NetworkService.forgetWifiConnection(conName);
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

            // Left Column: Wi-Fi
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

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
                    readonly property bool showDetailsDrawer: wifiItem.modelData.inUse && pageRoot.showActiveWifiDetails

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
                            text: pageRoot.showActiveWifiDetails ? "Details ▴" : "Details ▾"
                            highlighted: pageRoot.showActiveWifiDetails
                            onClicked: {
                                pageRoot.showActiveWifiDetails = !pageRoot.showActiveWifiDetails;
                                if (pageRoot.showActiveWifiDetails)
                                    NetworkService.refreshActiveWifiDetails();
                            }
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
                                        pageRoot.showActiveWifiDetails = false;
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

                    // Active Wi-Fi collapsible details drawer
                    Rectangle {
                        visible: wifiItem.showDetailsDrawer
                        Layout.fillWidth: true
                        implicitHeight: wifiItem.showDetailsDrawer ? (detailsCol.implicitHeight + 24) : 0
                        color: Qt.rgba(Theme.mantle.r, Theme.mantle.g, Theme.mantle.b, 0.55)

                        Rectangle {
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 1
                            color: Theme.glassBorder
                        }

                        ColumnLayout {
                            id: detailsCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            anchors.topMargin: 12
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Theme.spaceSm

                                Text {
                                    text: "IPv4 Address"
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeSm
                                    color: Theme.subtext0
                                }

                                Item { Layout.fillWidth: true }

                                Text {
                                    text: NetworkService.wifiDetailsLoading
                                        ? "Loading..."
                                        : (NetworkService.wifiActiveDetails.ip4.length > 0 ? NetworkService.wifiActiveDetails.ip4 : "—")
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSm
                                    color: Theme.text
                                }

                                CompactPillBtn {
                                    visible: pageRoot.hasWlCopy && NetworkService.wifiActiveDetails.ip4Clean.length > 0
                                    text: pageRoot.ipCopied ? "󰄬 Copied" : "Copy IP"
                                    highlighted: pageRoot.ipCopied
                                    onClicked: pageRoot.copyIpAddress(NetworkService.wifiActiveDetails.ip4Clean)
                                }
                            }

                            DetailKvRow {
                                label: "Gateway"
                                value: NetworkService.wifiActiveDetails.gateway
                            }

                            DetailKvRow {
                                label: "DNS"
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

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 1
                                color: Theme.glassBorder
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Theme.spaceSm

                                Text {
                                    Layout.fillWidth: true
                                    text: "Auto-Connect"
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: 12
                                    color: Theme.text
                                }

                                PrefSwitch {
                                    checked: NetworkService.wifiActiveDetails.autoconnect
                                    busy: NetworkService.wifiBusy
                                    onToggled: NetworkService.setWifiAutoconnect(
                                        NetworkService.netConnection,
                                        !NetworkService.wifiActiveDetails.autoconnect
                                    )
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Theme.spaceSm

                                Text {
                                    Layout.fillWidth: true
                                    text: "Metered Connection"
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: 12
                                    color: Theme.text
                                }

                                PrefSwitch {
                                    checked: NetworkService.wifiActiveDetails.metered
                                    busy: NetworkService.wifiBusy
                                    onToggled: NetworkService.setWifiMetered(
                                        NetworkService.netConnection,
                                        !NetworkService.wifiActiveDetails.metered
                                    )
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Theme.spaceSm

                                Text {
                                    Layout.fillWidth: true
                                    text: pageRoot.armedForgetWifi === NetworkService.netConnection
                                        ? "Click Confirm within 4s to forget profile"
                                        : "Remove saved credentials for this network"
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeSm
                                    color: pageRoot.armedForgetWifi === NetworkService.netConnection ? Theme.red : Theme.subtext0
                                }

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

            // Collapsible Join Hidden Network row
            PrefRow {
                visible: NetworkService.wifiEnabled
                showDivider: true
                clickable: true
                showChevron: false
                icon: "󰤩"
                iconColor: pageRoot.showHiddenWifi ? Theme.accent : Theme.subtext1
                title: "Join Hidden Network"
                subtitle: "Connect to a wireless network that does not broadcast its SSID"
                onClicked: pageRoot.showHiddenWifi = !pageRoot.showHiddenWifi

                Text {
                    text: pageRoot.showHiddenWifi ? "▴" : "▾"
                    font.family: Theme.fontFamilySans
                    font.pixelSize: 14
                    color: Theme.subtext0
                }
            }

            Rectangle {
                visible: NetworkService.wifiEnabled && pageRoot.showHiddenWifi
                Layout.fillWidth: true
                implicitHeight: (NetworkService.wifiEnabled && pageRoot.showHiddenWifi) ? (hiddenCol.implicitHeight + 20) : 0
                color: Qt.rgba(Theme.mantle.r, Theme.mantle.g, Theme.mantle.b, 0.55)

                ColumnLayout {
                    id: hiddenCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    anchors.topMargin: 10
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Theme.spaceSm

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 32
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
                            implicitHeight: 32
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
                                    pageRoot.showHiddenWifi = false;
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

                        Rectangle {
                            implicitWidth: hiddenConnectLbl.implicitWidth + 20
                            implicitHeight: 32
                            radius: 8
                            opacity: (hiddenSsidInput.text.trim().length > 0 && !NetworkService.wifiBusy) ? 1.0 : 0.45
                            color: hiddenConnectMouse.containsMouse ? Theme.accentActive : Theme.accent

                            Text {
                                id: hiddenConnectLbl
                                anchors.centerIn: parent
                                text: "Connect"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                color: Theme.accentForeground
                            }

                            MouseArea {
                                id: hiddenConnectMouse
                                anchors.fill: parent
                                enabled: hiddenSsidInput.text.trim().length > 0 && !NetworkService.wifiBusy
                                hoverEnabled: true
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: {
                                    const s = hiddenSsidInput.text.trim();
                                    const p = hiddenPassInput.text;
                                    hiddenSsidInput.text = "";
                                    hiddenPassInput.text = "";
                                    pageRoot.showHiddenWifi = false;
                                    NetworkService.connectHiddenWifi(s, p);
                                }
                            }
                        }
                    }
                }
            }

            // Collapsible Saved Wi-Fi Networks row
            PrefRow {
                showDivider: true
                clickable: true
                showChevron: false
                icon: "󰆓"
                iconColor: pageRoot.showSavedWifi ? Theme.accent : Theme.subtext1
                title: "Saved Wi-Fi Networks (" + NetworkService.savedWifiConnections.length + ")"
                subtitle: "Manage auto-connect preferences and forget stored profiles"
                onClicked: {
                    pageRoot.showSavedWifi = !pageRoot.showSavedWifi;
                    if (pageRoot.showSavedWifi)
                        NetworkService.refreshSavedWifi();
                }

                Text {
                    text: pageRoot.showSavedWifi ? "▴" : "▾"
                    font.family: Theme.fontFamilySans
                    font.pixelSize: 14
                    color: Theme.subtext0
                }
            }

            PrefRow {
                visible: pageRoot.showSavedWifi && NetworkService.savedWifiConnections.length === 0
                showDivider: true
                title: NetworkService.savedWifiLoading ? "Loading saved profiles..." : "No saved Wi-Fi profiles"
                titleColor: Theme.subtext0
            }

            Repeater {
                model: pageRoot.showSavedWifi ? NetworkService.savedWifiConnections : []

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
            } // end Left Column

            // Right Column: Wi-Fi Hotspot + Bluetooth
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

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

            // Collapsible Read-Only Hotspot Configuration & Telemetry Drawer (passphrase never exposed)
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

                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        text: "Hotspot credentials are protected in root-owned system config and hidden here."
                        font.family: Theme.fontFamilySans
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.overlay1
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

        // ---------------------------------------------------------------------
        // 3. Bluetooth Group (Hidden if unavailable)
        // ---------------------------------------------------------------------
        PrefGroup {
            visible: NetworkService.btAvailable
            title: "Bluetooth"
            description: "Manage adapter visibility, pairing, trust, and nearby wireless peripherals."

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

            // Adapter Controls when Powered On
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
                    readonly property bool isRemoveArmed: pageRoot.armedRemoveBt === btRow.modelData.mac

                    showDivider: true
                    highlighted: btRow.modelData.connected
                    stackOnCompact: true
                    icon: btRow.modelData.connected ? "󰂱" : "󰂯"
                    title: btRow.modelData.name
                    subtitle: btRow.isRemoveArmed
                        ? "Click Confirm within 4s to remove this device"
                        : ((btRow.modelData.connected ? "Connected" : (btRow.modelData.paired ? "Paired" : "Discovered")) +
                            (btRow.modelData.trusted ? " · Trusted" : "") +
                            " · " + btRow.modelData.mac)

                    // Optional Battery % badge
                    Rectangle {
                        visible: btRow.modelData.battery >= 0
                        implicitWidth: btBatLbl.implicitWidth + 12
                        implicitHeight: 22
                        radius: Theme.radiusPill
                        color: btRow.modelData.battery <= 20
                            ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.16)
                            : Qt.rgba(Theme.green.r, Theme.green.g, Theme.green.b, 0.14)
                        border.width: Theme.borderWidth
                        border.color: btRow.modelData.battery <= 20
                            ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.5)
                            : Qt.rgba(Theme.green.r, Theme.green.g, Theme.green.b, 0.45)

                        Text {
                            id: btBatLbl
                            anchors.centerIn: parent
                            text: "󰥉 " + btRow.modelData.battery + "%"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: Font.DemiBold
                            color: btRow.modelData.battery <= 20 ? Theme.red : Theme.green
                        }
                    }

                    // Trust / Untrust toggle pill
                    CompactPillBtn {
                        visible: btRow.modelData.paired
                        text: btRow.modelData.trusted ? "Trusted" : "Trust"
                        highlighted: btRow.modelData.trusted
                        activeEnabled: !NetworkService.btBusy
                        onClicked: NetworkService.toggleBtTrust(btRow.modelData.mac, btRow.modelData.trusted)
                    }

                    // Connect / Disconnect / Pair primary button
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

                    // 2-step 4s Forget / Remove button for paired devices
                    CompactPillBtn {
                        visible: btRow.modelData.paired
                        text: btRow.isRemoveArmed ? "Confirm?" : "Forget"
                        danger: true
                        armed: btRow.isRemoveArmed
                        activeEnabled: !NetworkService.btBusy
                        onClicked: pageRoot.armOrRemoveBt(btRow.modelData.mac)
                    }
                }
            }
        }
            } // end Right Column
        } // end Adaptive GridLayout
    }
}
