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
    signal openControlCenterRequested(string tab)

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

    function open(): void {
        root.isOpen = true;
    }

    function close(): void {
        root.isOpen = false;
    }

    function toggle(): void {
        if (root.isOpen)
            root.close();
        else
            root.open();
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

    WlrLayershell.namespace: "quickshell-audio-menu"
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

                Component.onCompleted: {
                    forceActiveFocus();
                    AudioService.refreshAll();
                }

                Timer {
                    interval: 3000
                    running: root.isOpen
                    repeat: true
                    onTriggered: AudioService.refreshAll()
                }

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
                    width: 356
                    implicitHeight: Math.min(parent.height - 96, panelCol.implicitHeight + Theme.spaceMd * 2)
                    radius: Theme.radiusLg
                    color: Qt.rgba(Theme.base.r, Theme.base.g, Theme.base.b, Math.max(0.75, Math.min(1.0, ShellConfig.surfaceOpacity)))
                    border.width: Theme.borderWidth
                    border.color: Theme.borderColor
                    clip: true
                    scale: root.isOpen ? 1.0 : 0.97
                    transformOrigin: Item.TopRight

                    Behavior on scale { Anim { kind: "spatialFast" } }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.AllButtons
                    }

                    Flickable {
                        anchors.fill: parent
                        anchors.margins: Theme.spaceMd
                        contentWidth: width
                        contentHeight: panelCol.implicitHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        ColumnLayout {
                            id: panelCol
                            width: parent.width
                            spacing: Theme.spaceSm

                            Text {
                                text: "Audio"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeLg
                                font.weight: Font.DemiBold
                                color: Theme.text
                            }

                            // Output Volume Slider
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Theme.spaceSm

                                Rectangle {
                                    implicitWidth: 28
                                    implicitHeight: 28
                                    radius: Theme.radiusSm
                                    color: AudioService.sinkMuted
                                        ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.18)
                                        : Theme.surfaceElevated
                                    border.width: Theme.borderWidth
                                    border.color: AudioService.sinkMuted ? Theme.red : Theme.glassBorder

                                    Text {
                                        anchors.centerIn: parent
                                        text: AudioService.sinkMuted ? "" : (AudioService.sinkVolumePct >= 66 ? "" : (AudioService.sinkVolumePct >= 33 ? "" : ""))
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSm
                                        color: AudioService.sinkMuted ? Theme.red : Theme.accent
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: AudioService.toggleSinkMute()
                                    }
                                }

                                Item {
                                    id: outSlider
                                    Layout.fillWidth: true
                                    implicitHeight: 22
                                    readonly property real norm: Math.max(0, Math.min(1, AudioService.sinkVolumePct / 100.0))

                                    function applyX(px) {
                                        const ratio = Math.max(0, Math.min(1, px / Math.max(1, width)));
                                        AudioService.setSinkVolume(Math.round(ratio * 100));
                                    }

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        height: 6
                                        radius: Theme.radiusPill
                                        color: Theme.surface1

                                        Rectangle {
                                            anchors.left: parent.left
                                            anchors.top: parent.top
                                            anchors.bottom: parent.bottom
                                            width: Math.max(6, parent.width * outSlider.norm)
                                            radius: Theme.radiusPill
                                            color: AudioService.sinkMuted ? Theme.overlay1 : Theme.accent
                                        }
                                    }

                                    Rectangle {
                                        width: 14
                                        height: 14
                                        radius: Theme.radiusPill
                                        anchors.verticalCenter: parent.verticalCenter
                                        x: Math.max(0, Math.min(parent.width - width, outSlider.norm * (parent.width - width)))
                                        color: Theme.text
                                        border.width: 2
                                        border.color: AudioService.sinkMuted ? Theme.overlay1 : Theme.accent
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onPressed: function(mouse) { outSlider.applyX(mouse.x); }
                                        onPositionChanged: function(mouse) {
                                            if (pressed)
                                                outSlider.applyX(mouse.x);
                                        }
                                    }
                                }

                                Text {
                                    Layout.preferredWidth: 36
                                    horizontalAlignment: Text.AlignRight
                                    text: AudioService.sinkVolumePct + "%"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.subtext1
                                }
                            }

                            // Quick Output Devices
                            ColumnLayout {
                                visible: AudioService.sinks.length > 0
                                Layout.fillWidth: true
                                spacing: 4

                                Repeater {
                                    model: AudioService.sinks

                                    delegate: Rectangle {
                                        id: sinkBtn
                                        required property var modelData
                                        Layout.fillWidth: true
                                        implicitHeight: 34
                                        radius: Theme.radiusMd
                                        scale: sinkBtnMouse.pressed ? Theme.pressScale : 1.0
                                        color: sinkBtn.modelData.isDefault
                                            ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)
                                            : (sinkBtnMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated)
                                        border.width: Theme.borderWidth
                                        border.color: sinkBtn.modelData.isDefault ? Theme.accent : Theme.glassBorder

                                        Behavior on scale { Anim { kind: "spatialFast" } }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: Theme.spaceSm
                                            anchors.rightMargin: Theme.spaceSm
                                            spacing: Theme.spaceSm

                                            Text {
                                                text: sinkBtn.modelData.icon
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fontSizeSm
                                                color: sinkBtn.modelData.isDefault ? Theme.accent : Theme.subtext1
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                elide: Text.ElideRight
                                                text: sinkBtn.modelData.label
                                                font.family: Theme.fontFamilySans
                                                font.pixelSize: Theme.fontSizeSm
                                                color: sinkBtn.modelData.isDefault ? Theme.text : Theme.subtext1
                                            }
                                        }

                                        MouseArea {
                                            id: sinkBtnMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: AudioService.setDefaultSink(sinkBtn.modelData.name)
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 1
                                color: Theme.glassBorder
                            }

                            // Input Volume Slider
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Theme.spaceSm

                                Rectangle {
                                    implicitWidth: 28
                                    implicitHeight: 28
                                    radius: Theme.radiusSm
                                    color: AudioService.sourceMuted
                                        ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.18)
                                        : Theme.surfaceElevated
                                    border.width: Theme.borderWidth
                                    border.color: AudioService.sourceMuted ? Theme.red : Theme.glassBorder

                                    Text {
                                        anchors.centerIn: parent
                                        text: AudioService.sourceMuted ? "󰍭" : "󰍬"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSm
                                        color: AudioService.sourceMuted ? Theme.red : Theme.accent
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: AudioService.toggleSourceMute()
                                    }
                                }

                                Item {
                                    id: inSlider
                                    Layout.fillWidth: true
                                    implicitHeight: 22
                                    readonly property real norm: Math.max(0, Math.min(1, AudioService.sourceVolumePct / 100.0))

                                    function applyX(px) {
                                        const ratio = Math.max(0, Math.min(1, px / Math.max(1, width)));
                                        AudioService.setSourceVolume(Math.round(ratio * 100));
                                    }

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        height: 6
                                        radius: Theme.radiusPill
                                        color: Theme.surface1

                                        Rectangle {
                                            anchors.left: parent.left
                                            anchors.top: parent.top
                                            anchors.bottom: parent.bottom
                                            width: Math.max(6, parent.width * inSlider.norm)
                                            radius: Theme.radiusPill
                                            color: AudioService.sourceMuted ? Theme.overlay1 : Theme.accent
                                        }
                                    }

                                    Rectangle {
                                        width: 14
                                        height: 14
                                        radius: Theme.radiusPill
                                        anchors.verticalCenter: parent.verticalCenter
                                        x: Math.max(0, Math.min(parent.width - width, inSlider.norm * (parent.width - width)))
                                        color: Theme.text
                                        border.width: 2
                                        border.color: AudioService.sourceMuted ? Theme.overlay1 : Theme.accent
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onPressed: function(mouse) { inSlider.applyX(mouse.x); }
                                        onPositionChanged: function(mouse) {
                                            if (pressed)
                                                inSlider.applyX(mouse.x);
                                        }
                                    }
                                }

                                Text {
                                    Layout.preferredWidth: 36
                                    horizontalAlignment: Text.AlignRight
                                    text: AudioService.sourceVolumePct + "%"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.subtext1
                                }
                            }

                            // Compact Active Streams (when present)
                            ColumnLayout {
                                visible: AudioService.sinkInputs.length > 0
                                Layout.fillWidth: true
                                spacing: 4

                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 1
                                    color: Theme.glassBorder
                                }

                                Text {
                                    text: "Active Streams"
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeXs
                                    font.weight: Font.DemiBold
                                    color: Theme.subtext0
                                }

                                Repeater {
                                    model: AudioService.sinkInputs

                                    delegate: Rectangle {
                                        id: appStream
                                        required property var modelData
                                        Layout.fillWidth: true
                                        implicitHeight: streamInner.implicitHeight + Theme.spaceXs * 2
                                        radius: Theme.radiusSm
                                        color: Theme.surfaceElevated
                                        border.width: Theme.borderWidth
                                        border.color: Theme.glassBorder

                                        ColumnLayout {
                                            id: streamInner
                                            anchors.fill: parent
                                            anchors.margins: Theme.spaceXs
                                            spacing: 2

                                            RowLayout {
                                                Layout.fillWidth: true
                                                Text {
                                                    Layout.fillWidth: true
                                                    elide: Text.ElideRight
                                                    text: appStream.modelData.appName
                                                    font.family: Theme.fontFamilySans
                                                    font.pixelSize: Theme.fontSizeXs
                                                    font.weight: Font.Medium
                                                    color: Theme.text
                                                }
                                                Text {
                                                    text: appStream.modelData.volume + "%"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fontSizeXs
                                                    color: Theme.subtext0
                                                }
                                            }

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: Theme.spaceXs

                                                Text {
                                                    text: appStream.modelData.mute ? "" : ""
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fontSizeSm
                                                    color: appStream.modelData.mute ? Theme.red : Theme.subtext1

                                                    MouseArea {
                                                        anchors.fill: parent
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: AudioService.toggleStreamMute(appStream.modelData.index)
                                                    }
                                                }

                                                Item {
                                                    id: appSlider
                                                    Layout.fillWidth: true
                                                    implicitHeight: 18
                                                    readonly property real norm: Math.max(0, Math.min(1, appStream.modelData.volume / 100.0))

                                                    function applyX(px) {
                                                        const ratio = Math.max(0, Math.min(1, px / Math.max(1, width)));
                                                        AudioService.setStreamVolume(appStream.modelData.index, Math.round(ratio * 100));
                                                    }

                                                    Rectangle {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        anchors.left: parent.left
                                                        anchors.right: parent.right
                                                        height: 4
                                                        radius: Theme.radiusPill
                                                        color: Theme.surface1

                                                        Rectangle {
                                                            anchors.left: parent.left
                                                            anchors.top: parent.top
                                                            anchors.bottom: parent.bottom
                                                            width: Math.max(4, parent.width * appSlider.norm)
                                                            radius: Theme.radiusPill
                                                            color: appStream.modelData.mute ? Theme.overlay1 : Theme.accent
                                                        }
                                                    }

                                                    MouseArea {
                                                        anchors.fill: parent
                                                        cursorShape: Qt.PointingHandCursor
                                                        onPressed: function(mouse) { appSlider.applyX(mouse.x); }
                                                        onPositionChanged: function(mouse) {
                                                            if (pressed)
                                                                appSlider.applyX(mouse.x);
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // Footer: Sound Settings
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 32
                                radius: Theme.radiusMd
                                scale: soundSettingsMouse.pressed ? Theme.pressScale : 1.0
                                color: soundSettingsMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated
                                border.width: Theme.borderWidth
                                border.color: soundSettingsMouse.containsMouse ? Theme.accent : Theme.glassBorder

                                Behavior on scale { Anim { kind: "spatialFast" } }

                                Text {
                                    anchors.centerIn: parent
                                    text: "󰕾 Sound Settings"
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeSm
                                    font.weight: Font.Medium
                                    color: Theme.text
                                }

                                MouseArea {
                                    id: soundSettingsMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.close();
                                        root.openControlCenterRequested("sound");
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
