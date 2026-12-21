pragma ComponentBehavior: Bound

import Quickshell
import QtQuick
import QtQuick.Layouts
import ".."
import "../.."
import "../../services"
import "pages"

Scope {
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

    LazyLoader {
        id: windowLoader
        active: root.isOpen

        FloatingWindow {
            id: win

            title: "Control Center"
            implicitWidth: 920
            implicitHeight: 620
            minimumSize: Qt.size(680, 480)
            color: "transparent"
            visible: true

            onVisibleChanged: {
                if (!win.visible && root.isOpen)
                    root.isOpen = false;
            }

            Rectangle {
                id: windowRoot
                anchors.fill: parent
                color: Qt.rgba(Theme.base.r, Theme.base.g, Theme.base.b, Math.max(0.70, Math.min(1.0, ShellConfig.surfaceOpacity)))
                focus: true

                Component.onCompleted: forceActiveFocus()
                Keys.onEscapePressed: root.close()

                Behavior on color {
                    CAnim { kind: "effects" }
                }

                RowLayout {
                    anchors.fill: parent
                    spacing: 0

                    // Left Navigation Rail (scales cleanly down to 680x480)
                    Rectangle {
                        id: navRail
                        Layout.fillHeight: true
                        Layout.preferredWidth: win.width < 760 ? 186 : 220
                        color: Qt.rgba(Theme.mantle.r, Theme.mantle.g, Theme.mantle.b, 0.82)

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: Theme.spaceMd
                            spacing: Theme.spaceSm

                            // Header (draggable when manually floated with SUPER+V)
                            Item {
                                Layout.fillWidth: true
                                implicitHeight: 34

                                MouseArea {
                                    anchors.fill: parent
                                    onPressed: win.startSystemMove()
                                }

                                RowLayout {
                                    anchors.fill: parent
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
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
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
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.topMargin: Theme.spaceXs
                                Layout.bottomMargin: Theme.spaceXs
                                implicitHeight: 1
                                color: Theme.glassBorder
                            }

                            // Tab Buttons
                            Flickable {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                contentWidth: width
                                contentHeight: tabCol.implicitHeight
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds

                                ColumnLayout {
                                    id: tabCol
                                    width: parent.width
                                    spacing: Theme.spaceXs

                                    Repeater {
                                        model: root.tabs

                                        delegate: Rectangle {
                                            id: tabBtn
                                            required property var modelData
                                            readonly property bool selected: root.activeTab === tabBtn.modelData.id

                                            Layout.fillWidth: true
                                            implicitHeight: 44
                                            radius: Theme.radiusMd
                                            scale: tabMouse.pressed ? Theme.pressScale : 1.0
                                            color: tabBtn.selected
                                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.18)
                                                : (tabMouse.containsMouse ? Theme.surfaceHover : "transparent")
                                            border.width: Theme.borderWidth
                                            border.color: tabBtn.selected
                                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.48)
                                                : "transparent"

                                            Behavior on scale { Anim { kind: "spatialFast" } }
                                            Behavior on color { CAnim { kind: "effectsFast" } }
                                            Behavior on border.color { CAnim { kind: "effectsFast" } }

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
                                }
                            }

                            // Footer hint
                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: "SUPER+I · Esc to close"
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

                        // Top Header Bar (draggable when floating; X button stays clickable)
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 50

                            MouseArea {
                                anchors.fill: parent
                                z: 0
                                onPressed: win.startSystemMove()
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: Theme.spaceMd
                                anchors.rightMargin: Theme.spaceMd
                                spacing: Theme.spaceSm
                                z: 1

                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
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

                                    Behavior on scale { Anim { kind: "spatialFast" } }
                                    Behavior on color { CAnim { kind: "effectsFast" } }
                                    Behavior on border.color { CAnim { kind: "effectsFast" } }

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
