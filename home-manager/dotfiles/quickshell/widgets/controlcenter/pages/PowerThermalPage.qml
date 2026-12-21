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

    property string armedAction: ""

    contentWidth: width
    contentHeight: contentCol.implicitHeight + 48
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
        width: Math.min(parent.width - 48, 680)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 24
        spacing: 24

        // ---------------------------------------------------------------------
        // 1. Battery & Thermal Group
        // ---------------------------------------------------------------------
        PrefGroup {
            title: "Battery & Thermal"
            description: "Live power supply and CPU package temperature telemetry."

            PrefRow {
                visible: PowerThermalService.batteryPresent
                icon: "󰁹"
                iconColor: PowerThermalService.batteryPercent <= 15 ? Theme.red : Theme.accent
                title: "Battery"
                subtitle: PowerThermalService.batteryStatus +
                    (PowerThermalService.batteryWatts >= 0 ? (" · " + PowerThermalService.batteryWatts.toFixed(1) + " W") : "")

                Text {
                    text: PowerThermalService.batteryPercent + "%"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeMd
                    font.weight: Font.DemiBold
                    color: PowerThermalService.batteryPercent <= 15 ? Theme.red : Theme.text
                }
            }

            PrefRow {
                showDivider: PowerThermalService.batteryPresent
                icon: "󰔏"
                iconColor: PowerThermalService.cpuTempC >= 85
                    ? Theme.red
                    : (PowerThermalService.cpuTempC >= 70 ? Theme.yellow : Theme.accent)
                title: "CPU Package Temperature"
                subtitle: "Dynamic hwmon / thermal_zone sensor"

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

        // ---------------------------------------------------------------------
        // 2. Power Profile Group
        // ---------------------------------------------------------------------
        PrefGroup {
            visible: PowerThermalService.powerProfilesAvailable && PowerThermalService.availableProfiles.length > 0
            title: "Power Profile"
            description: "Platform performance and efficiency mode via powerprofilesctl."

            PrefRow {
                title: "Active Profile"
                subtitle: pageRoot.profileLabel(PowerThermalService.activeProfile)

                RowLayout {
                    spacing: 6

                    Repeater {
                        model: PowerThermalService.availableProfiles

                        delegate: Rectangle {
                            id: profBtn
                            required property var modelData
                            readonly property bool selected: PowerThermalService.activeProfile === profBtn.modelData

                            implicitWidth: profRowInner.implicitWidth + 20
                            implicitHeight: 32
                            radius: 8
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
                                id: profRowInner
                                anchors.centerIn: parent
                                spacing: 5

                                Text {
                                    text: pageRoot.profileIcon(profBtn.modelData)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSm
                                    color: profBtn.selected ? Theme.accent : Theme.subtext1
                                }

                                Text {
                                    text: pageRoot.profileLabel(profBtn.modelData)
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: 12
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
        // 3. Cooling & Fan Group (Optional diy-fan-boost)
        // ---------------------------------------------------------------------
        PrefGroup {
            visible: EnvConfig.hasFanBoost
            title: "Cooling & Fan"
            description: "Override BIOS fan curve for maximum cooling airflow."

            PrefRow {
                icon: "󰈐"
                iconColor: PowerThermalService.fanBoostEnabled ? Theme.accent : Theme.subtext1
                title: "Max Fan Boost"
                subtitle: {
                    if (!PowerThermalService.fanBoostAvailable)
                        return "Hardware fan control unavailable";
                    const mode = PowerThermalService.fanBoostEnabled ? "Full-speed boost active" : "BIOS Auto fan curve";
                    return PowerThermalService.fanRpmText.length > 0
                        ? (mode + " · " + PowerThermalService.fanRpmText)
                        : mode;
                }

                PrefSwitch {
                    checked: PowerThermalService.fanBoostEnabled
                    enabled: PowerThermalService.fanBoostAvailable
                    busy: PowerThermalService.fanBoostBusy
                    onToggled: PowerThermalService.toggleFanBoost()
                }
            }
        }

        // ---------------------------------------------------------------------
        // 4. Session Actions Group (Inline 2-Step Confirmation)
        // ---------------------------------------------------------------------
        PrefGroup {
            title: "Session Actions"
            description: "Logout, Reboot, and Shutdown require a second click within 4 seconds to confirm."

            Repeater {
                model: [
                    { id: "lock", label: "Lock Screen", desc: "Lock the current Wayland session", icon: "󰌾", confirm: false, danger: false },
                    { id: "suspend", label: "Suspend", desc: "Put the machine into low-power sleep", icon: "󰒲", confirm: false, danger: false },
                    { id: "logout", label: "Logout", desc: "End the active Hyprland / UWSM session", icon: "󰍃", confirm: true, danger: false },
                    { id: "reboot", label: "Reboot", desc: "Restart the computer", icon: "󰜉", confirm: true, danger: true },
                    { id: "shutdown", label: "Shutdown", desc: "Power off the computer", icon: "󰐥", confirm: true, danger: true }
                ]

                delegate: PrefRow {
                    id: actRow
                    required property var modelData
                    required property int index
                    readonly property bool isArmed: pageRoot.armedAction === actRow.modelData.id

                    showDivider: actRow.index > 0
                    icon: actRow.modelData.icon
                    iconColor: actRow.isArmed ? Theme.red : (actRow.modelData.danger ? Theme.red : Theme.accent)
                    title: actRow.modelData.label
                    subtitle: actRow.isArmed ? "Click Confirm within 4 seconds to proceed" : actRow.modelData.desc

                    Rectangle {
                        implicitWidth: actBtnText.implicitWidth + 24
                        implicitHeight: 30
                        radius: 8
                        scale: actMouse.pressed ? Theme.pressScale : 1.0
                        color: actRow.isArmed
                            ? Theme.red
                            : (actMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated)
                        border.width: Theme.borderWidth
                        border.color: actRow.isArmed
                            ? Theme.red
                            : (actRow.modelData.danger ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.4) : Theme.glassBorder)

                        Behavior on scale { Anim { kind: "spatialFast" } }
                        Behavior on color { CAnim { kind: "effectsFast" } }

                        Text {
                            id: actBtnText
                            anchors.centerIn: parent
                            text: actRow.isArmed ? "Confirm?" : actRow.modelData.label
                            font.family: Theme.fontFamilySans
                            font.pixelSize: 12
                            font.weight: actRow.isArmed ? Font.DemiBold : Font.Medium
                            color: actRow.isArmed
                                ? Theme.accentForeground
                                : (actRow.modelData.danger ? Theme.red : Theme.text)
                        }

                        MouseArea {
                            id: actMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!actRow.modelData.confirm || actRow.isArmed) {
                                    pageRoot.executeSessionAction(actRow.modelData.id);
                                } else {
                                    pageRoot.armedAction = actRow.modelData.id;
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
