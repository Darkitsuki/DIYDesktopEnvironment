pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import ".."

PanelWindow {
    id: root

    required property var modelData

    property bool isOpen: false

    readonly property string screenName: (modelData && modelData.name) ? modelData.name : ""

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

    // PipeWire Audio State
    PwObjectTracker {
        objects: Pipewire.defaultAudioSink ? [Pipewire.defaultAudioSink] : []
    }

    readonly property var audioSink: Pipewire.defaultAudioSink
    readonly property bool audioMuted: audioSink && audioSink.audio ? audioSink.audio.muted : false
    readonly property int audioVolumePct: {
        if (!audioSink || !audioSink.audio || isNaN(audioSink.audio.volume))
            return 0;
        return Math.round(audioSink.audio.volume * 100);
    }
    readonly property string audioIcon: {
        if (audioMuted)
            return "";
        if (audioVolumePct >= 66)
            return "";
        if (audioVolumePct >= 33)
            return "";
        return "";
    }

    screen: modelData
    implicitWidth: (isOpen || railLoader.active) ? 68 : 4
    implicitHeight: 240
    color: "transparent"

    WlrLayershell.namespace: "quickshell-edge-right"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors {
        right: true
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
            id: railLoader
            anchors.fill: parent
            shouldBeActive: root.isOpen

            sourceComponent: Component {
                Item {
                    anchors.fill: parent

                    Rectangle {
                        id: railCard
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        width: 52
                        implicitHeight: railCol.implicitHeight + Theme.spaceSm * 2
                        radius: Theme.radiusLg
                        color: Theme.surfaceElevated
                        border.width: Theme.borderWidth
                        border.color: Theme.glassBorder

                        transform: Translate {
                            x: root.isOpen ? 0 : 48

                            Behavior on x {
                                Anim { kind: "spatial" }
                            }
                        }

                        ColumnLayout {
                            id: railCol
                            anchors.centerIn: parent
                            spacing: Theme.spaceSm

                            // 1. Audio Volume / Mute
                            Rectangle {
                                id: volBtn
                                Layout.alignment: Qt.AlignHCenter
                                implicitWidth: 36
                                implicitHeight: 36
                                radius: Theme.radiusMd
                                scale: volMouse.pressed ? Theme.pressScale : 1.0
                                color: volMouse.containsMouse ? Theme.surfaceHover : "transparent"
                                border.width: Theme.borderWidth
                                border.color: volMouse.containsMouse ? Theme.accent : "transparent"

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
                                        text: root.audioIcon
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeMd
                                        color: root.audioMuted ? Theme.subtext0 : (volMouse.containsMouse ? Theme.accent : Theme.text)

                                        Behavior on color {
                                            CAnim { kind: "effectsFast" }
                                        }
                                    }

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: root.audioVolumePct + "%"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 9
                                        color: root.audioMuted ? Theme.overlay0 : Theme.subtext0
                                    }
                                }

                                MouseArea {
                                    id: volMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton

                                    onClicked: function(mouse) {
                                        if (mouse.button === Qt.LeftButton && root.audioSink && root.audioSink.audio) {
                                            root.audioSink.audio.muted = !root.audioSink.audio.muted;
                                        } else if (mouse.button === Qt.RightButton) {
                                            Quickshell.execDetached(["quickshell", "ipc", "call", "popups", "toggleAudioMenu"]);
                                            root.closeNow();
                                        }
                                    }

                                    property var audioWheelState: ({ accum: 0 })

                                    onWheel: function(wheel) {
                                        if (!root.audioSink || !root.audioSink.audio)
                                            return;
                                        const step = Theme.consumeWheelStep(volMouse.audioWheelState, wheel);
                                        if (step !== 0) {
                                            root.audioSink.audio.volume = Math.max(0.0, Math.min(1.0, root.audioSink.audio.volume + step * 0.05));
                                        }
                                    }
                                }
                            }

                            // 2. Quick Settings
                            Rectangle {
                                id: qsBtn
                                Layout.alignment: Qt.AlignHCenter
                                implicitWidth: 36
                                implicitHeight: 36
                                radius: Theme.radiusMd
                                scale: qsBtnMouse.pressed ? Theme.pressScale : 1.0
                                color: qsBtnMouse.containsMouse ? Theme.surfaceHover : "transparent"
                                border.width: Theme.borderWidth
                                border.color: qsBtnMouse.containsMouse ? Theme.accent : "transparent"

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
                                    text: ""
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeLg
                                    color: qsBtnMouse.containsMouse ? Theme.accent : Theme.text
                                    rotation: qsBtnMouse.containsMouse ? 45 : 0

                                    Behavior on color {
                                        CAnim { kind: "effectsFast" }
                                    }
                                    Behavior on rotation {
                                        Anim { kind: "spatial" }
                                    }
                                }

                                MouseArea {
                                    id: qsBtnMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        Quickshell.execDetached(["quickshell", "ipc", "call", "popups", "toggleQuickSettings"]);
                                        root.closeNow();
                                    }
                                }
                            }

                            // 3. Lock Screen
                            Rectangle {
                                id: lockBtn
                                Layout.alignment: Qt.AlignHCenter
                                implicitWidth: 36
                                implicitHeight: 36
                                radius: Theme.radiusMd
                                scale: lockMouse.pressed ? Theme.pressScale : 1.0
                                color: lockMouse.containsMouse ? Theme.surfaceHover : "transparent"
                                border.width: Theme.borderWidth
                                border.color: lockMouse.containsMouse ? Theme.accent : "transparent"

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
                                    text: ""
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeLg
                                    color: lockMouse.containsMouse ? Theme.accent : Theme.text

                                    Behavior on color {
                                        CAnim { kind: "effectsFast" }
                                    }
                                }

                                MouseArea {
                                    id: lockMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        Quickshell.execDetached(["sh", "-c", 'exec "$HOME/.config/hypr/scripts/hyprlock-smart.sh"']);
                                        root.closeNow();
                                    }
                                }
                            }

                            // 4. Power Menu
                            Rectangle {
                                id: powerBtn
                                Layout.alignment: Qt.AlignHCenter
                                implicitWidth: 36
                                implicitHeight: 36
                                radius: Theme.radiusMd
                                scale: powerMouse.pressed ? Theme.pressScale : 1.0
                                color: powerMouse.containsMouse ? Theme.surfaceHover : "transparent"
                                border.width: Theme.borderWidth
                                border.color: powerMouse.containsMouse ? Theme.red : "transparent"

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
                                    text: "⏻"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeLg
                                    color: powerMouse.containsMouse ? Theme.red : Theme.text

                                    Behavior on color {
                                        CAnim { kind: "effectsFast" }
                                    }
                                }

                                MouseArea {
                                    id: powerMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        Quickshell.execDetached(["quickshell", "ipc", "call", "popups", "togglePowerMenu"]);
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
