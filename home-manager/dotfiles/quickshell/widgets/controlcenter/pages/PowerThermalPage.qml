pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../.."
import "../../.."
import "../../../services"

Flickable {
    id: pageRoot

    required property var closeWindow

    property string armedAction: ""

    contentWidth: width
    contentHeight: contentCol.implicitHeight + Theme.spaceMd * 2
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Component.onCompleted: PowerThermalService.active = true
    Component.onDestruction: PowerThermalService.active = false

    Timer {
        id: confirmResetTimer
        interval: 4000
        repeat: false
        onTriggered: pageRoot.armedAction = ""
    }

    function executeSessionAction(actionId) {
        pageRoot.armedAction = "";
        confirmResetTimer.stop();
        pageRoot.closeWindow();
        if (actionId === "lock") PowerThermalService.lock();
        else if (actionId === "suspend") PowerThermalService.suspend();
        else if (actionId === "logout") PowerThermalService.logout();
        else if (actionId === "reboot") PowerThermalService.reboot();
        else if (actionId === "shutdown") PowerThermalService.shutdown();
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

    ColumnLayout {
        id: contentCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Theme.spaceMd
        spacing: Theme.spaceMd

        // ---------------------------------------------------------------------
        // 1. Battery & Thermal Summary
        // ---------------------------------------------------------------------
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: summaryCardCol.implicitHeight + Theme.spaceMd * 2
            radius: Theme.radiusMd
            color: Theme.surfaceTranslucent
            border.width: Theme.borderWidth
            border.color: Theme.glassBorder

            ColumnLayout {
                id: summaryCardCol
                anchors.fill: parent
                anchors.margins: Theme.spaceMd
                spacing: Theme.spaceSm

                Text {
                    text: "Battery & Thermal Summary"
                    font.family: Theme.fontFamilySans
                    font.pixelSize: Theme.fontSizeLg
                    font.weight: Font.DemiBold
                    color: Theme.text
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.spaceSm

                    // Battery tile (hidden cleanly on desktops without a battery)
                    Rectangle {
                        visible: PowerThermalService.batteryPresent
                        Layout.fillWidth: true
                        implicitHeight: 62
                        radius: Theme.radiusMd
                        color: Theme.surfaceElevated
                        border.width: Theme.borderWidth
                        border.color: Theme.glassBorder

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: Theme.spaceSm
                            spacing: 2

                            Text {
                                text: "󰁹 Battery"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.subtext0
                            }

                            Text {
                                text: PowerThermalService.batteryPercent + "% · " + PowerThermalService.batteryStatus +
                                    (PowerThermalService.batteryWatts >= 0 ? (" · " + PowerThermalService.batteryWatts.toFixed(1) + " W") : "")
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeMd
                                font.weight: Font.DemiBold
                                color: PowerThermalService.batteryPercent <= 15 ? Theme.red : Theme.text
                            }
                        }
                    }

                    // CPU Temp tile
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 62
                        radius: Theme.radiusMd
                        color: Theme.surfaceElevated
                        border.width: Theme.borderWidth
                        border.color: Theme.glassBorder

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: Theme.spaceSm
                            spacing: 2

                            Text {
                                text: "󰔏 CPU Package"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.subtext0
                            }

                            Text {
                                text: PowerThermalService.cpuTempC >= 0 ? (PowerThermalService.cpuTempC + " °C") : "Unavailable"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeMd
                                font.weight: Font.DemiBold
                                color: PowerThermalService.cpuTempC >= 85
                                    ? Theme.red
                                    : (PowerThermalService.cpuTempC >= 70 ? Theme.yellow : Theme.accent)
                            }
                        }
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // 2. Power Profile Selector (powerprofilesctl)
        // ---------------------------------------------------------------------
        Rectangle {
            visible: PowerThermalService.powerProfilesAvailable && PowerThermalService.availableProfiles.length > 0
            Layout.fillWidth: true
            implicitHeight: visible ? (profCardCol.implicitHeight + Theme.spaceMd * 2) : 0
            radius: Theme.radiusMd
            color: Theme.surfaceTranslucent
            border.width: Theme.borderWidth
            border.color: Theme.glassBorder

            ColumnLayout {
                id: profCardCol
                anchors.fill: parent
                anchors.margins: Theme.spaceMd
                spacing: Theme.spaceSm

                Text {
                    text: "Power Profile"
                    font.family: Theme.fontFamilySans
                    font.pixelSize: Theme.fontSizeLg
                    font.weight: Font.DemiBold
                    color: Theme.text
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.spaceSm

                    Repeater {
                        model: PowerThermalService.availableProfiles

                        delegate: Rectangle {
                            id: profBtn
                            required property var modelData
                            readonly property bool selected: PowerThermalService.activeProfile === profBtn.modelData

                            Layout.fillWidth: true
                            implicitHeight: 40
                            radius: Theme.radiusMd
                            opacity: PowerThermalService.profileBusy ? 0.6 : 1.0
                            scale: profMouse.pressed ? Theme.pressScale : 1.0
                            color: profBtn.selected
                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20)
                                : (profMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated)
                            border.width: Theme.borderWidth
                            border.color: profBtn.selected ? Theme.accent : Theme.glassBorder

                            Behavior on scale { Anim { kind: "spatialFast" } }
                            Behavior on color { CAnim { kind: "effectsFast" } }

                            RowLayout {
                                anchors.centerIn: parent
                                spacing: 6

                                Text {
                                    text: pageRoot.profileIcon(profBtn.modelData)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeMd
                                    color: profBtn.selected ? Theme.accent : Theme.subtext1
                                }

                                Text {
                                    text: pageRoot.profileLabel(profBtn.modelData)
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeSm
                                    font.weight: profBtn.selected ? Font.DemiBold : Font.Normal
                                    color: profBtn.selected ? Theme.accent : Theme.text
                                }
                            }

                            MouseArea {
                                id: profMouse
                                anchors.fill: parent
                                enabled: !PowerThermalService.profileBusy
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: PowerThermalService.setPowerProfile(profBtn.modelData)
                            }
                        }
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // 3. Cooling & Fan Control (Optional diy-fan-boost)
        // ---------------------------------------------------------------------
        Rectangle {
            visible: EnvConfig.hasFanBoost
            Layout.fillWidth: true
            implicitHeight: visible ? (fanRow.implicitHeight + Theme.spaceMd * 2) : 0
            radius: Theme.radiusMd
            color: Theme.surfaceTranslucent
            border.width: Theme.borderWidth
            border.color: Theme.glassBorder

            RowLayout {
                id: fanRow
                anchors.fill: parent
                anchors.margins: Theme.spaceMd
                spacing: Theme.spaceMd

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: "Cooling & Max Fan Boost"
                        font.family: Theme.fontFamilySans
                        font.pixelSize: Theme.fontSizeLg
                        font.weight: Font.DemiBold
                        color: Theme.text
                    }

                    Text {
                        text: {
                            if (!PowerThermalService.fanBoostAvailable)
                                return "Hardware fan control unavailable";
                            const mode = PowerThermalService.fanBoostEnabled ? "Max Fan Boost active" : "BIOS Auto fan curve";
                            return PowerThermalService.fanRpmText.length > 0
                                ? (mode + " · " + PowerThermalService.fanRpmText)
                                : mode;
                        }
                        font.family: Theme.fontFamilySans
                        font.pixelSize: Theme.fontSizeSm
                        color: PowerThermalService.fanBoostEnabled ? Theme.accent : Theme.subtext0
                    }
                }

                Rectangle {
                    implicitWidth: 38
                    implicitHeight: 20
                    radius: Theme.radiusPill
                    opacity: (!PowerThermalService.fanBoostAvailable || PowerThermalService.fanBoostBusy) ? 0.5 : 1.0
                    color: PowerThermalService.fanBoostEnabled ? Theme.accent : Theme.surface1

                    Behavior on color { CAnim { kind: "effectsFast" } }

                    Rectangle {
                        width: 16
                        height: 16
                        radius: Theme.radiusPill
                        y: 2
                        x: PowerThermalService.fanBoostEnabled ? 20 : 2
                        color: PowerThermalService.fanBoostEnabled ? Theme.accentForeground : Theme.subtext1

                        Behavior on x { Anim { kind: "spatialFast" } }
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: PowerThermalService.fanBoostAvailable && !PowerThermalService.fanBoostBusy
                        cursorShape: Qt.PointingHandCursor
                        onClicked: PowerThermalService.toggleFanBoost()
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // 4. Session Actions (Two-Step Inline Confirmation for Destructive Ops)
        // ---------------------------------------------------------------------
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: sessionCardCol.implicitHeight + Theme.spaceMd * 2
            radius: Theme.radiusMd
            color: Theme.surfaceTranslucent
            border.width: Theme.borderWidth
            border.color: Theme.glassBorder

            ColumnLayout {
                id: sessionCardCol
                anchors.fill: parent
                anchors.margins: Theme.spaceMd
                spacing: Theme.spaceSm

                Text {
                    text: "Session Actions"
                    font.family: Theme.fontFamilySans
                    font.pixelSize: Theme.fontSizeLg
                    font.weight: Font.DemiBold
                    color: Theme.text
                }

                Text {
                    text: "Logout, Reboot, and Shutdown require a second click within 4 seconds to confirm."
                    font.family: Theme.fontFamilySans
                    font.pixelSize: Theme.fontSizeXs
                    color: Theme.subtext0
                }

                GridLayout {
                    Layout.fillWidth: true
                    columns: 3
                    columnSpacing: Theme.spaceSm
                    rowSpacing: Theme.spaceSm

                    Repeater {
                        model: [
                            { id: "lock", label: "Lock", icon: "󰌾", confirm: false, danger: false },
                            { id: "suspend", label: "Suspend", icon: "󰒲", confirm: false, danger: false },
                            { id: "logout", label: "Logout", icon: "󰍃", confirm: true, danger: false },
                            { id: "reboot", label: "Reboot", icon: "󰜉", confirm: true, danger: true },
                            { id: "shutdown", label: "Shutdown", icon: "󰐥", confirm: true, danger: true }
                        ]

                        delegate: Rectangle {
                            id: actBtn
                            required property var modelData
                            readonly property bool isArmed: pageRoot.armedAction === actBtn.modelData.id

                            Layout.fillWidth: true
                            implicitHeight: 40
                            radius: Theme.radiusMd
                            scale: actMouse.pressed ? Theme.pressScale : 1.0
                            color: actBtn.isArmed
                                ? Theme.red
                                : (actMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated)
                            border.width: Theme.borderWidth
                            border.color: actBtn.isArmed
                                ? Theme.red
                                : (actBtn.modelData.danger ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.35) : Theme.glassBorder)

                            Behavior on scale { Anim { kind: "spatialFast" } }
                            Behavior on color { CAnim { kind: "effectsFast" } }

                            RowLayout {
                                anchors.centerIn: parent
                                spacing: 6

                                Text {
                                    text: actBtn.modelData.icon
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeMd
                                    color: actBtn.isArmed
                                        ? Theme.accentForeground
                                        : (actBtn.modelData.danger ? Theme.red : Theme.accent)
                                }

                                Text {
                                    text: actBtn.isArmed ? "Confirm?" : actBtn.modelData.label
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeSm
                                    font.weight: actBtn.isArmed ? Font.DemiBold : Font.Medium
                                    color: actBtn.isArmed ? Theme.accentForeground : Theme.text
                                }
                            }

                            MouseArea {
                                id: actMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (!actBtn.modelData.confirm) {
                                        pageRoot.executeSessionAction(actBtn.modelData.id);
                                    } else if (actBtn.isArmed) {
                                        pageRoot.executeSessionAction(actBtn.modelData.id);
                                    } else {
                                        pageRoot.armedAction = actBtn.modelData.id;
                                        confirmResetTimer.restart();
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
