pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import ".."
import "../.."
import "../../services"

Item {
    id: root

    property bool active: false

    signal backRequested()
    signal openNetworkSettingsRequested()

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

    implicitHeight: btLayerCol.implicitHeight
    visible: root.active || opacity > 0.01
    enabled: root.active
    opacity: root.active ? 1.0 : 0.0

    Behavior on opacity { Anim { kind: "effectsFast" } }

    transform: Translate {
        x: root.active ? 0 : 18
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
                    onClicked: root.openNetworkSettingsRequested()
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
            visible: NetworkService.btPowered && root.filteredBtDevices.length === 0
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
            visible: NetworkService.btPowered && root.filteredBtDevices.length > 0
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
                    model: root.filteredBtDevices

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
