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
    property string osdKind: "volume"
    property int osdValue: 0
    property bool osdMuted: false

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

    readonly property string osdIcon: {
        if (root.osdKind === "brightness") {
            if (root.osdValue >= 70) return "󰃠";
            if (root.osdValue >= 35) return "󰃟";
            return "󰃞";
        }
        if (root.osdKind === "mic")
            return root.osdMuted ? "󰍭" : "󰍬";
        if (root.osdMuted)
            return "󰝟";
        if (root.osdValue > 60)
            return "󰕾";
        if (root.osdValue > 20)
            return "󰖀";
        return "󰕿";
    }

    readonly property string osdLabel: {
        if (root.osdKind === "brightness")
            return "Brightness";
        if (root.osdKind === "mic")
            return root.osdMuted ? "Mic Muted" : "Microphone";
        return root.osdMuted ? "Muted" : "Volume";
    }

    function show(kind, value, muted): void {
        const k = (kind || "volume").trim().toLowerCase();
        root.osdKind = (k === "brightness" || k === "mic") ? k : "volume";
        root.osdValue = Math.max(0, Math.min(100, Math.round(Number(value) || 0)));
        root.osdMuted = Boolean(muted);
        root.isOpen = true;
        hideTimer.restart();
    }

    function showVolume(): void {
        root.show("volume", AudioService.sinkVolumePct, AudioService.sinkMuted);
    }

    function showMic(): void {
        root.show("mic", AudioService.sourceVolumePct, AudioService.sourceMuted);
    }

    function showBrightness(): void {
        DisplayService.refresh();
        root.show("brightness", DisplayService.brightnessPercent, false);
        brightnessSyncTimer.restart();
    }

    Timer {
        id: hideTimer
        interval: 1800
        repeat: false
        onTriggered: root.isOpen = false
    }

    Timer {
        id: brightnessSyncTimer
        interval: 140
        repeat: false
        onTriggered: {
            if (root.isOpen && root.osdKind === "brightness")
                root.osdValue = DisplayService.brightnessPercent;
        }
    }

    screen: focusedScreen
    visible: root.isOpen || osdLoader.active
    implicitWidth: 268
    implicitHeight: 56
    color: "transparent"

    anchors {
        bottom: true
    }

    margins {
        bottom: 48
    }

    // Strictly click-through & non-focus-stealing for games/fullscreen windows
    mask: Region {}

    WlrLayershell.namespace: "quickshell-osd"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    LazyTransitionLoader {
        id: osdLoader
        anchors.fill: parent
        shouldBeActive: root.isOpen

        sourceComponent: Component {
            Rectangle {
                anchors.fill: parent
                radius: Theme.radiusLg
                color: Qt.rgba(Theme.base.r, Theme.base.g, Theme.base.b, Math.max(0.78, Math.min(1.0, ShellConfig.surfaceOpacity)))
                border.width: Theme.borderWidth
                border.color: root.osdMuted ? Theme.red : Theme.borderColor

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Theme.spaceMd
                    anchors.rightMargin: Theme.spaceMd
                    spacing: Theme.spaceSm

                    Text {
                        text: root.osdIcon
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeXl
                        color: root.osdMuted ? Theme.red : Theme.accent
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        RowLayout {
                            Layout.fillWidth: true

                            Text {
                                Layout.fillWidth: true
                                text: root.osdLabel
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeSm
                                font.weight: Font.Medium
                                color: Theme.text
                            }

                            Text {
                                text: root.osdMuted ? "OFF" : (root.osdValue + "%")
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeXs
                                color: root.osdMuted ? Theme.red : Theme.accent
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 6
                            radius: Theme.radiusPill
                            color: Theme.surface1

                            Rectangle {
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                width: root.osdMuted ? 0 : Math.max(0, parent.width * (root.osdValue / 100.0))
                                radius: Theme.radiusPill
                                color: root.osdMuted ? Theme.red : Theme.accent

                                Behavior on width { Anim { kind: "spatialFast" } }
                            }
                        }
                    }
                }
            }
        }
    }
}
