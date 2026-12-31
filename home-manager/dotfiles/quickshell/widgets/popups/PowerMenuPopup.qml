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
    property string armedAction: ""

    readonly property var actions: [
        { id: "lock", label: "Lock", icon: "󰌾", confirm: false, danger: false },
        { id: "suspend", label: "Suspend", icon: "󰒲", confirm: false, danger: false },
        { id: "logout", label: "Logout", icon: "󰍃", confirm: true, danger: false },
        { id: "reboot", label: "Reboot", icon: "󰜉", confirm: true, danger: true },
        { id: "shutdown", label: "Shutdown", icon: "󰐥", confirm: true, danger: true }
    ]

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
        root.armedAction = "";
        confirmResetTimer.stop();
        root.isOpen = true;
    }

    function close(): void {
        root.armedAction = "";
        confirmResetTimer.stop();
        root.isOpen = false;
    }

    function toggle(): void {
        if (root.isOpen)
            root.close();
        else
            root.open();
    }

    function executeAction(actionId): void {
        root.close();
        if (actionId === "lock") PowerThermalService.lock();
        else if (actionId === "suspend") PowerThermalService.suspend();
        else if (actionId === "logout") PowerThermalService.logout();
        else if (actionId === "reboot") PowerThermalService.reboot();
        else if (actionId === "shutdown") PowerThermalService.shutdown();
    }

    Timer {
        id: confirmResetTimer
        interval: 4000
        repeat: false
        onTriggered: root.armedAction = ""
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

    WlrLayershell.namespace: "quickshell-power-menu"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: root.isOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    LazyTransitionLoader {
        id: popupLoader
        anchors.fill: parent
        shouldBeActive: root.isOpen

        sourceComponent: Component {
            Item {
                id: overlayRoot
                anchors.fill: parent
                focus: true

                Component.onCompleted: forceActiveFocus()

                Keys.onEscapePressed: root.close()

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.close()
                }

                Rectangle {
                    id: panelCard
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.topMargin: Theme.barMargin + Theme.barHeight + 8
                    anchors.rightMargin: 12
                    width: 210
                    implicitHeight: menuCol.implicitHeight + Theme.spaceSm * 2
                    radius: Theme.radiusLg
                    color: Theme.baseTranslucent
                    border.width: 0
                    scale: root.isOpen ? 1.0 : 0.96
                    transformOrigin: Item.TopRight

                    Behavior on scale { Anim { kind: "spatialFast" } }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.AllButtons
                    }

                    ColumnLayout {
                        id: menuCol
                        anchors.fill: parent
                        anchors.margins: Theme.spaceSm
                        spacing: 4

                        Repeater {
                            model: root.actions

                            delegate: Rectangle {
                                id: itemBtn
                                required property var modelData
                                readonly property bool isArmed: root.armedAction === itemBtn.modelData.id

                                Layout.fillWidth: true
                                implicitHeight: 36
                                radius: Theme.radiusMd
                                scale: itemMouse.pressed ? Theme.pressScale : 1.0
                                color: itemBtn.isArmed
                                    ? Theme.red
                                    : (itemMouse.containsMouse ? Theme.surfaceHover : "transparent")
                                border.width: 0

                                Behavior on scale { Anim { kind: "spatialFast" } }
                                Behavior on color { CAnim { kind: "effectsFast" } }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: Theme.spaceSm + 2
                                    anchors.rightMargin: Theme.spaceSm
                                    spacing: Theme.spaceSm

                                    Text {
                                        text: itemBtn.modelData.icon
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeMd
                                        color: itemBtn.isArmed
                                            ? Theme.accentForeground
                                            : (itemBtn.modelData.danger ? Theme.red : Theme.accent)
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: itemBtn.isArmed ? "Confirm " + itemBtn.modelData.label + "?" : itemBtn.modelData.label
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: Theme.fontSizeMd
                                        font.weight: itemBtn.isArmed ? Font.DemiBold : Font.Normal
                                        color: itemBtn.isArmed ? Theme.accentForeground : Theme.text
                                    }
                                }

                                MouseArea {
                                    id: itemMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (!itemBtn.modelData.confirm || itemBtn.isArmed) {
                                            root.executeAction(itemBtn.modelData.id);
                                        } else {
                                            root.armedAction = itemBtn.modelData.id;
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
}
