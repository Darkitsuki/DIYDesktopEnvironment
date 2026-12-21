pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import ".."
import "../.."
import "../../services"
import "pages"

PanelWindow {
    id: root

    property bool isOpen: false
    property string activeTab: "appearance"

    readonly property var tabs: [
        {
            id: "network",
            icon: "󰤨",
            label: "Network & Bluetooth",
            subtitle: "Wi-Fi, hotspot & devices"
        },
        {
            id: "sound",
            icon: "󰕾",
            label: "Sound",
            subtitle: "Output, input & app mixer"
        },
        {
            id: "display",
            icon: "󰍹",
            label: "Display & Graphics",
            subtitle: "Monitors, brightness & GPU"
        },
        {
            id: "power",
            icon: "󰁹",
            label: "Power & Thermal",
            subtitle: "Profiles, fan & session"
        },
        {
            id: "appearance",
            icon: "󰏘",
            label: "Appearance & Shell",
            subtitle: "Theme, bar modules & opacity"
        },
        {
            id: "hyprland",
            icon: "󰒓",
            label: "Hyprland & System",
            subtitle: "Compositor, HyprMod & sync"
        }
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

    function normalizeTab(tab) {
        const candidate = (tab || "").trim().toLowerCase();
        for (let i = 0; i < root.tabs.length; i++) {
            if (root.tabs[i].id === candidate)
                return candidate;
        }
        return "appearance";
    }

    function open(tab): void {
        root.activeTab = root.normalizeTab(tab);
        root.isOpen = true;
    }

    function close(): void {
        root.isOpen = false;
    }

    function toggle(): void {
        if (root.isOpen)
            root.close();
        else
            root.open(root.activeTab);
    }

    screen: focusedScreen
    visible: root.isOpen || panelLoader.active
    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    WlrLayershell.namespace: "quickshell-control-center"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: root.isOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    LazyTransitionLoader {
        id: panelLoader
        anchors.fill: parent
        shouldBeActive: root.isOpen

        sourceComponent: Component {
            Item {
                id: overlayRoot
                anchors.fill: parent
                focus: true

                Component.onCompleted: forceActiveFocus()

                Keys.onEscapePressed: root.close()

                // Click-outside scrim dismissal
                Rectangle {
                    anchors.fill: parent
                    color: Qt.rgba(0, 0, 0, 0.42)

                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.close()
                    }
                }

                // Frosted-glass Control Center window
                Rectangle {
                    id: windowCard
                    anchors.centerIn: parent
                    width: Math.min(parent.width - 64, 800)
                    height: Math.min(parent.height - 80, 560)
                    radius: Theme.radiusLg
                    color: Qt.rgba(Theme.base.r, Theme.base.g, Theme.base.b, Math.max(0.70, Math.min(1.0, ShellConfig.surfaceOpacity)))
                    border.width: Theme.borderWidth
                    border.color: Theme.borderColor
                    clip: true
                    scale: root.isOpen ? 1.0 : 0.96

                    Behavior on scale {
                        Anim { kind: "spatialFast" }
                    }
                    Behavior on color {
                        CAnim { kind: "effects" }
                    }

                    // Absorb clicks inside the card so backdrop does not dismiss
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.AllButtons
                    }

                    RowLayout {
                        anchors.fill: parent
                        spacing: 0

                        // Left Navigation Rail
                        Rectangle {
                            id: navRail
                            Layout.fillHeight: true
                            Layout.preferredWidth: 224
                            color: Qt.rgba(Theme.mantle.r, Theme.mantle.g, Theme.mantle.b, 0.78)

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: Theme.spaceMd
                                spacing: Theme.spaceSm

                                // Header
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: Theme.spaceSm

                                    Rectangle {
                                        implicitWidth: 30
                                        implicitHeight: 30
                                        radius: Theme.radiusMd
                                        color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)
                                        border.width: 1
                                        border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35)

                                        Text {
                                            anchors.centerIn: parent
                                            text: "󰒓"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fontSizeLg
                                            color: Theme.accent
                                        }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1

                                        Text {
                                            text: "Control Center"
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: Theme.fontSizeLg
                                            font.weight: Font.DemiBold
                                            color: Theme.text
                                        }

                                        Text {
                                            text: "DIYDesktop"
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: Theme.fontSizeXs
                                            color: Theme.subtext0
                                        }
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.topMargin: Theme.spaceXs
                                    Layout.bottomMargin: Theme.spaceXs
                                    implicitHeight: 1
                                    color: Theme.glassBorder
                                }

                                // Tab Buttons
                                Repeater {
                                    model: root.tabs

                                    delegate: Rectangle {
                                        id: tabBtn
                                        required property var modelData
                                        readonly property bool selected: root.activeTab === tabBtn.modelData.id

                                        Layout.fillWidth: true
                                        implicitHeight: 46
                                        radius: Theme.radiusMd
                                        scale: tabMouse.pressed ? Theme.pressScale : 1.0
                                        color: tabBtn.selected
                                            ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.18)
                                            : (tabMouse.containsMouse ? Theme.surfaceHover : "transparent")
                                        border.width: Theme.borderWidth
                                        border.color: tabBtn.selected
                                            ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.48)
                                            : "transparent"

                                        Behavior on scale {
                                            Anim { kind: "spatialFast" }
                                        }
                                        Behavior on color {
                                            CAnim { kind: "effectsFast" }
                                        }
                                        Behavior on border.color {
                                            CAnim { kind: "effectsFast" }
                                        }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: Theme.spaceSm + 2
                                            anchors.rightMargin: Theme.spaceSm
                                            spacing: Theme.spaceSm

                                            Text {
                                                text: tabBtn.modelData.icon
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fontSizeLg
                                                color: tabBtn.selected ? Theme.accent : Theme.subtext1
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 1

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: tabBtn.modelData.label
                                                    elide: Text.ElideRight
                                                    font.family: Theme.fontFamilySans
                                                    font.pixelSize: Theme.fontSizeMd
                                                    font.weight: tabBtn.selected ? Font.DemiBold : Font.Normal
                                                    color: tabBtn.selected ? Theme.text : Theme.subtext1
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: tabBtn.modelData.subtitle
                                                    elide: Text.ElideRight
                                                    font.family: Theme.fontFamilySans
                                                    font.pixelSize: Theme.fontSizeXs
                                                    color: Theme.subtext0
                                                }
                                            }
                                        }

                                        MouseArea {
                                            id: tabMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.activeTab = tabBtn.modelData.id
                                        }
                                    }
                                }

                                Item {
                                    Layout.fillHeight: true
                                }

                                // Footer hint
                                Text {
                                    Layout.fillWidth: true
                                    text: "SUPER + I · Esc to close"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.overlay1
                                    horizontalAlignment: Text.AlignHCenter
                                }
                            }
                        }

                        // Vertical divider
                        Rectangle {
                            Layout.fillHeight: true
                            implicitWidth: 1
                            color: Theme.glassBorder
                        }

                        // Right Content Area
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 0

                            // Top Bar with active tab title + close button
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.margins: Theme.spaceMd
                                Layout.bottomMargin: Theme.spaceSm
                                spacing: Theme.spaceSm

                                Text {
                                    Layout.fillWidth: true
                                    text: {
                                        for (let i = 0; i < root.tabs.length; i++) {
                                            if (root.tabs[i].id === root.activeTab)
                                                return root.tabs[i].label;
                                        }
                                        return "Appearance & Shell";
                                    }
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeXl
                                    font.weight: Font.DemiBold
                                    color: Theme.text
                                }

                                Rectangle {
                                    id: closeBtn
                                    implicitWidth: 28
                                    implicitHeight: 28
                                    radius: Theme.radiusPill
                                    scale: closeMouse.pressed ? Theme.pressScale : 1.0
                                    color: closeMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceTranslucent
                                    border.width: Theme.borderWidth
                                    border.color: closeMouse.containsMouse ? Theme.accent : Theme.glassBorder

                                    Behavior on scale {
                                        Anim { kind: "spatialFast" }
                                    }
                                    Behavior on color {
                                        CAnim { kind: "effectsFast" }
                                    }
                                    Behavior on border.color {
                                        CAnim { kind: "effectsFast" }
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        text: "✕"
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: Theme.fontSizeMd
                                        color: Theme.subtext1
                                    }

                                    MouseArea {
                                        id: closeMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.close()
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.leftMargin: Theme.spaceMd
                                Layout.rightMargin: Theme.spaceMd
                                implicitHeight: 1
                                color: Theme.glassBorder
                            }

                            // Lazy-loaded active page stack
                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                clip: true

                                LazyTransitionLoader {
                                    id: networkPageLoader
                                    anchors.fill: parent
                                    shouldBeActive: root.activeTab === "network"

                                    sourceComponent: Component {
                                        NetworkBluetoothPage {
                                            closeWindow: function() { root.close(); }
                                        }
                                    }
                                }

                                LazyTransitionLoader {
                                    id: soundPageLoader
                                    anchors.fill: parent
                                    shouldBeActive: root.activeTab === "sound"

                                    sourceComponent: Component {
                                        SoundPage {
                                            closeWindow: function() { root.close(); }
                                        }
                                    }
                                }

                                LazyTransitionLoader {
                                    id: displayPageLoader
                                    anchors.fill: parent
                                    shouldBeActive: root.activeTab === "display"

                                    sourceComponent: Component {
                                        DisplayGraphicsPage {
                                            closeWindow: function() { root.close(); }
                                        }
                                    }
                                }

                                LazyTransitionLoader {
                                    id: powerPageLoader
                                    anchors.fill: parent
                                    shouldBeActive: root.activeTab === "power"

                                    sourceComponent: Component {
                                        PowerThermalPage {
                                            closeWindow: function() { root.close(); }
                                        }
                                    }
                                }

                                LazyTransitionLoader {
                                    id: appearancePageLoader
                                    anchors.fill: parent
                                    shouldBeActive: root.activeTab === "appearance"

                                    sourceComponent: Component {
                                        AppearancePage {
                                            closeWindow: function() { root.close(); }
                                        }
                                    }
                                }

                                LazyTransitionLoader {
                                    id: hyprlandPageLoader
                                    anchors.fill: parent
                                    shouldBeActive: root.activeTab === "hyprland"

                                    sourceComponent: Component {
                                        HyprlandSystemPage {
                                            closeWindow: function() { root.close(); }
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
