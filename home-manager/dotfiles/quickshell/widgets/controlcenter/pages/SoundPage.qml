pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../.."
import "../../../services"
import "../components"

Flickable {
    id: pageRoot

    required property var closeWindow

    readonly property int sidePad: pageRoot.width < 680 ? 16 : (pageRoot.width >= 1060 ? 32 : 24)

    contentWidth: width
    contentHeight: contentCol.implicitHeight + pageRoot.sidePad * 2
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Component.onCompleted: AudioService.refreshAll()

    Timer {
        interval: 3000
        running: pageRoot.visible
        repeat: true
        onTriggered: AudioService.refreshAll()
    }

    ColumnLayout {
        id: contentCol
        width: Math.min(pageRoot.width - pageRoot.sidePad * 2, pageRoot.width >= 940 ? 860 : 720)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: pageRoot.sidePad
        spacing: 24

        // ---------------------------------------------------------------------
        // 1. Output Group
        // ---------------------------------------------------------------------
        PrefGroup {
            title: "Output"
            description: "Master playback volume and active output device."

            headerAction: [
                Rectangle {
                    implicitWidth: refLbl.implicitWidth + 18
                    implicitHeight: 26
                    radius: 8
                    color: refMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated
                    border.width: Theme.borderWidth
                    border.color: Theme.glassBorder

                    Text {
                        id: refLbl
                        anchors.centerIn: parent
                        text: "󰑐 Refresh"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.subtext1
                    }

                    MouseArea {
                        id: refMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: AudioService.refreshAll()
                    }
                }
            ]

            // Output Volume Slider Row
            PrefRow {
                icon: AudioService.sinkMuted ? "" : (AudioService.sinkVolumePct >= 66 ? "" : (AudioService.sinkVolumePct >= 33 ? "" : ""))
                iconColor: AudioService.sinkMuted ? Theme.red : Theme.accent
                title: "Master Volume"
                subtitle: AudioService.sinkMuted ? "Muted" : (AudioService.sinkVolumePct + "%")

                Rectangle {
                    implicitWidth: 30
                    implicitHeight: 30
                    radius: 8
                    color: AudioService.sinkMuted
                        ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.18)
                        : (sinkMuteMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated)
                    border.width: Theme.borderWidth
                    border.color: AudioService.sinkMuted ? Theme.red : Theme.glassBorder

                    Text {
                        anchors.centerIn: parent
                        text: AudioService.sinkMuted ? "" : ""
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSm
                        color: AudioService.sinkMuted ? Theme.red : Theme.text
                    }

                    MouseArea {
                        id: sinkMuteMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: AudioService.toggleSinkMute()
                    }
                }

                Item {
                    id: sinkSlider
                    implicitWidth: 180
                    implicitHeight: 24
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
                            width: Math.max(6, parent.width * sinkSlider.norm)
                            radius: Theme.radiusPill
                            color: AudioService.sinkMuted ? Theme.overlay1 : Theme.accent
                        }
                    }

                    Rectangle {
                        width: 16
                        height: 16
                        radius: 8
                        anchors.verticalCenter: parent.verticalCenter
                        x: Math.max(0, Math.min(parent.width - width, sinkSlider.norm * (parent.width - width)))
                        color: Theme.text
                        border.width: 2
                        border.color: AudioService.sinkMuted ? Theme.overlay1 : Theme.accent
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onPressed: function(mouse) { sinkSlider.applyX(mouse.x); }
                        onPositionChanged: function(mouse) {
                            if (pressed)
                                sinkSlider.applyX(mouse.x);
                        }
                    }
                }
            }

            Repeater {
                model: AudioService.sinks

                delegate: PrefRow {
                    id: sinkRow
                    required property var modelData
                    showDivider: true
                    clickable: true
                    showChevron: false
                    highlighted: sinkRow.modelData.isDefault
                    icon: sinkRow.modelData.icon
                    title: sinkRow.modelData.label
                    onClicked: AudioService.setDefaultSink(sinkRow.modelData.name)

                    Text {
                        visible: sinkRow.modelData.isDefault
                        text: "󰄬 Active"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        color: Theme.accent
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // 2. Input Group
        // ---------------------------------------------------------------------
        PrefGroup {
            title: "Input"
            description: "Microphone gain and active capture device."

            PrefRow {
                icon: AudioService.sourceMuted ? "󰍭" : "󰍬"
                iconColor: AudioService.sourceMuted ? Theme.red : Theme.accent
                title: "Microphone Volume"
                subtitle: AudioService.sourceMuted ? "Muted" : (AudioService.sourceVolumePct + "%")

                Rectangle {
                    implicitWidth: 30
                    implicitHeight: 30
                    radius: 8
                    color: AudioService.sourceMuted
                        ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.18)
                        : (srcMuteMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated)
                    border.width: Theme.borderWidth
                    border.color: AudioService.sourceMuted ? Theme.red : Theme.glassBorder

                    Text {
                        anchors.centerIn: parent
                        text: AudioService.sourceMuted ? "󰍭" : "󰍬"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSm
                        color: AudioService.sourceMuted ? Theme.red : Theme.text
                    }

                    MouseArea {
                        id: srcMuteMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: AudioService.toggleSourceMute()
                    }
                }

                Item {
                    id: srcSlider
                    implicitWidth: 180
                    implicitHeight: 24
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
                            width: Math.max(6, parent.width * srcSlider.norm)
                            radius: Theme.radiusPill
                            color: AudioService.sourceMuted ? Theme.overlay1 : Theme.accent
                        }
                    }

                    Rectangle {
                        width: 16
                        height: 16
                        radius: 8
                        anchors.verticalCenter: parent.verticalCenter
                        x: Math.max(0, Math.min(parent.width - width, srcSlider.norm * (parent.width - width)))
                        color: Theme.text
                        border.width: 2
                        border.color: AudioService.sourceMuted ? Theme.overlay1 : Theme.accent
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onPressed: function(mouse) { srcSlider.applyX(mouse.x); }
                        onPositionChanged: function(mouse) {
                            if (pressed)
                                srcSlider.applyX(mouse.x);
                        }
                    }
                }
            }

            Repeater {
                model: AudioService.sources

                delegate: PrefRow {
                    id: srcRow
                    required property var modelData
                    showDivider: true
                    clickable: true
                    showChevron: false
                    highlighted: srcRow.modelData.isDefault
                    icon: srcRow.modelData.icon
                    title: srcRow.modelData.label
                    onClicked: AudioService.setDefaultSource(srcRow.modelData.name)

                    Text {
                        visible: srcRow.modelData.isDefault
                        text: "󰄬 Active"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        color: Theme.accent
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // 3. Application Mixer Group
        // ---------------------------------------------------------------------
        PrefGroup {
            title: "Application Mixer"
            description: "Per-application playback volume and mute state."

            PrefRow {
                visible: AudioService.sinkInputs.length === 0
                title: "No active audio playback streams"
                titleColor: Theme.subtext0
            }

            Repeater {
                model: AudioService.sinkInputs

                delegate: PrefRow {
                    id: streamRow
                    required property var modelData
                    required property int index
                    showDivider: streamRow.index > 0
                    title: streamRow.modelData.appName
                    subtitle: streamRow.modelData.mediaName.length > 0
                        ? streamRow.modelData.mediaName
                        : (streamRow.modelData.mute ? "Muted" : (streamRow.modelData.volume + "%"))

                    Rectangle {
                        implicitWidth: 28
                        implicitHeight: 28
                        radius: 8
                        color: streamRow.modelData.mute
                            ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.18)
                            : Theme.surfaceElevated
                        border.width: Theme.borderWidth
                        border.color: streamRow.modelData.mute ? Theme.red : Theme.glassBorder

                        Text {
                            anchors.centerIn: parent
                            text: streamRow.modelData.mute ? "" : ""
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSm
                            color: streamRow.modelData.mute ? Theme.red : Theme.text
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: AudioService.toggleStreamMute(streamRow.modelData.index)
                        }
                    }

                    Item {
                        id: streamSlider
                        implicitWidth: 140
                        implicitHeight: 22
                        readonly property real norm: Math.max(0, Math.min(1, streamRow.modelData.volume / 100.0))

                        function applyX(px) {
                            const ratio = Math.max(0, Math.min(1, px / Math.max(1, width)));
                            AudioService.setStreamVolume(streamRow.modelData.index, Math.round(ratio * 100));
                        }

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 5
                            radius: Theme.radiusPill
                            color: Theme.surface1

                            Rectangle {
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                width: Math.max(5, parent.width * streamSlider.norm)
                                radius: Theme.radiusPill
                                color: streamRow.modelData.mute ? Theme.overlay1 : Theme.accent
                            }
                        }

                        Rectangle {
                            width: 14
                            height: 14
                            radius: 7
                            anchors.verticalCenter: parent.verticalCenter
                            x: Math.max(0, Math.min(parent.width - width, streamSlider.norm * (parent.width - width)))
                            color: Theme.text
                            border.width: 2
                            border.color: streamRow.modelData.mute ? Theme.overlay1 : Theme.accent
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onPressed: function(mouse) { streamSlider.applyX(mouse.x); }
                            onPositionChanged: function(mouse) {
                                if (pressed)
                                    streamSlider.applyX(mouse.x);
                            }
                        }
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // 4. Advanced Audio Tool
        // ---------------------------------------------------------------------
        PrefGroup {
            PrefRow {
                icon: "󰕾"
                iconColor: Theme.accent
                title: "Open Pavucontrol"
                subtitle: "Full PulseAudio / PipeWire volume mixer and port routing"
                clickable: true
                onClicked: {
                    AudioService.openPavucontrol();
                    pageRoot.closeWindow();
                }
            }
        }
    }
}
