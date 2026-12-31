pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import ".."
import "../.."
import "../../services"

Item {
    id: root

    property bool active: false
    property string passwordTargetSsid: ""
    readonly property bool passwordPromptOpen: root.passwordTargetSsid.length > 0

    signal backRequested()
    signal openNetworkSettingsRequested()

    function clearPasswordPrompt(): void {
        root.passwordTargetSsid = "";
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

    readonly property int wifiNetworksCount: {
        const list = NetworkService.wifiNetworks;
        return (list && typeof list.length === "number") ? list.length : 0;
    }

    onActiveChanged: {
        if (!root.active)
            root.clearPasswordPrompt();
    }

    Connections {
        target: NetworkService
        function onWifiEnabledChanged() {
            if (!NetworkService.wifiEnabled && root.passwordPromptOpen)
                root.clearPasswordPrompt();
        }
    }

    Component.onDestruction: root.clearPasswordPrompt()

    implicitHeight: wifiLayerCol.implicitHeight
    visible: root.active || opacity > 0.01
    enabled: root.active
    opacity: root.active ? 1.0 : 0.0

    Behavior on opacity { Anim { kind: "effectsFast" } }

    transform: Translate {
        x: root.active ? 0 : 18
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
                    onClicked: root.backRequested()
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
                    onClicked: root.openNetworkSettingsRequested()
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
            visible: NetworkService.wifiEnabled && root.wifiNetworksCount === 0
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
            visible: NetworkService.wifiEnabled && root.wifiNetworksCount > 0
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
                        readonly property bool secured: root.isSecuredWifi(security)
                        readonly property bool saved: root.isSavedWifi(ssid)
                        readonly property bool needsPasswordPrompt: root.passwordTargetSsid === ssid && ssid.length > 0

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
                                    text: root.wifiSignalIcon(wifiRowWrap.signal)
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
                                        root.clearPasswordPrompt();
                                        NetworkService.connectWifi(wifiRowWrap.ssid, "");
                                    } else if (root.passwordTargetSsid === wifiRowWrap.ssid) {
                                        root.clearPasswordPrompt();
                                    } else {
                                        root.passwordTargetSsid = wifiRowWrap.ssid;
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
                                        root.clearPasswordPrompt();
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
                                                    root.clearPasswordPrompt();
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
                                                    root.clearPasswordPrompt();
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
