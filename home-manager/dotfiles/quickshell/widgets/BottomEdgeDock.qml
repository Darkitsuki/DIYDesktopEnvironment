pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import ".."

PanelWindow {
    id: root

    required property var modelData

    property bool isOpen: false

    readonly property string screenName: (modelData && modelData.name) ? modelData.name : ""
    readonly property string homeDir: Quickshell.env("HOME") || ""

    readonly property var targetMonitor: {
        const mons = Hyprland.monitors.values;
        for (let i = 0; i < mons.length; i++) {
            if (mons[i] && mons[i].name === root.screenName)
                return mons[i];
        }
        return null;
    }

    readonly property bool hasFullscreen: {
        if (targetMonitor && targetMonitor.activeWorkspace)
            return !!targetMonitor.activeWorkspace.hasFullscreen;
        if (Hyprland.focusedWorkspace)
            return !!Hyprland.focusedWorkspace.hasFullscreen;
        return false;
    }

    readonly property var dockActions: [
        {
            id: "apps",
            icon: "󰀻",
            label: "Apps",
            cmd: ["quickshell", "ipc", "call", "launcher", "openApps"]
        },
        {
            id: "clipboard",
            icon: "󰅌",
            label: "Clip",
            cmd: ["quickshell", "ipc", "call", "launcher", "openClipboard"]
        },
        {
            id: "snipping",
            icon: "󰆞",
            label: "Snip",
            cmd: ["quickshell", "ipc", "call", "snipping", "toggle"]
        },
        {
            id: "picker",
            icon: "",
            label: "Pick",
            cmd: ["sh", "-c", "hyprpicker -a"]
        },
        {
            id: "wallpaper",
            icon: "󰸉",
            label: "Wall",
            cmd: ["quickshell", "ipc", "call", "wallpaper", "toggle"]
        },
        {
            id: "gamemode",
            icon: "󰊗",
            label: "Game",
            cmd: ["sh", "-c", "[ -x \"$1/.local/bin/hypr-gamemode\" ] && exec \"$1/.local/bin/hypr-gamemode\"", "--", root.homeDir]
        },
        {
            id: "hdr",
            icon: "󰃠",
            label: "HDR",
            cmd: ["sh", "-c", "[ -x \"$1/.local/bin/hypr-hdr-toggle\" ] && exec \"$1/.local/bin/hypr-hdr-toggle\"", "--", root.homeDir]
        }
    ]

    onHasFullscreenChanged: {
        if (hasFullscreen) {
            openTimer.stop();
            closeTimer.stop();
            isOpen = false;
        }
    }

    function openNow() {
        if (root.hasFullscreen)
            return;
        closeTimer.stop();
        openTimer.stop();
        root.isOpen = true;
    }

    function closeNow() {
        openTimer.stop();
        closeTimer.stop();
        root.isOpen = false;
    }

    function toggle() {
        if (root.isOpen)
            closeNow();
        else
            openNow();
    }

    screen: modelData
    implicitWidth: (isOpen || dockLoader.active) ? 400 : 260
    implicitHeight: (isOpen || dockLoader.active) ? 64 : 4
    color: "transparent"

    WlrLayershell.namespace: "quickshell-edge-bottom"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors {
        bottom: true
    }

    Timer {
        id: openTimer
        interval: 140
        repeat: false
        onTriggered: {
            if (edgeHover.hovered && !root.hasFullscreen)
                root.isOpen = true;
        }
    }

    Timer {
        id: closeTimer
        interval: 260
        repeat: false
        onTriggered: {
            if (!edgeHover.hovered)
                root.isOpen = false;
        }
    }

    Item {
        anchors.fill: parent

        HoverHandler {
            id: edgeHover
            onHoveredChanged: {
                if (hovered) {
                    closeTimer.stop();
                    if (!root.hasFullscreen && !root.isOpen)
                        openTimer.restart();
                } else {
                    openTimer.stop();
                    if (root.isOpen)
                        closeTimer.restart();
                }
            }
        }

        LazyTransitionLoader {
            id: dockLoader
            anchors.fill: parent
            shouldBeActive: root.isOpen

            sourceComponent: Component {
                Item {
                    anchors.fill: parent

                    Rectangle {
                        id: dockCard
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 10
                        anchors.horizontalCenter: parent.horizontalCenter
                        implicitWidth: dockRow.implicitWidth + Theme.spaceMd * 2
                        implicitHeight: 46
                        radius: Theme.radiusLg
                        color: Theme.surfaceElevated
                        border.width: Theme.borderWidth
                        border.color: Theme.glassBorder

                        transform: Translate {
                            y: root.isOpen ? 0 : 40

                            Behavior on y {
                                Anim { kind: "spatial" }
                            }
                        }

                        RowLayout {
                            id: dockRow
                            anchors.centerIn: parent
                            spacing: Theme.spaceXs

                            Repeater {
                                model: root.dockActions

                                delegate: Rectangle {
                                    id: actionBtn
                                    required property var modelData

                                    readonly property bool hovered: actionMouse.containsMouse

                                    implicitWidth: 46
                                    implicitHeight: 36
                                    radius: Theme.radiusMd
                                    scale: actionMouse.pressed ? Theme.pressScale : 1.0
                                    color: hovered ? Theme.surfaceHover : "transparent"
                                    border.width: Theme.borderWidth
                                    border.color: hovered ? Theme.accent : "transparent"

                                    Behavior on scale {
                                        Anim { kind: "spatialFast" }
                                    }
                                    Behavior on color {
                                        CAnim { kind: "effectsFast" }
                                    }
                                    Behavior on border.color {
                                        CAnim { kind: "effectsFast" }
                                    }

                                    Column {
                                        anchors.centerIn: parent
                                        spacing: 1

                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: actionBtn.modelData.icon
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fontSizeMd
                                            color: actionBtn.hovered ? Theme.accent : Theme.text

                                            Behavior on color {
                                                CAnim { kind: "effectsFast" }
                                            }
                                        }

                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: actionBtn.modelData.label
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: 9
                                            font.weight: actionBtn.hovered ? Font.DemiBold : Font.Normal
                                            color: actionBtn.hovered ? Theme.accent : Theme.subtext0

                                            Behavior on color {
                                                CAnim { kind: "effectsFast" }
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: actionMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            Quickshell.execDetached(actionBtn.modelData.cmd);
                                            root.closeNow();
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
