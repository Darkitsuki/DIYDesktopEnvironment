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

    readonly property bool isWide: pageRoot.width >= 940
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
        width: Math.min(pageRoot.width - pageRoot.sidePad * 2, pageRoot.isWide ? 1160 : 720)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: pageRoot.sidePad
        spacing: 20

        GridLayout {
            Layout.fillWidth: true
            columns: pageRoot.isWide ? 2 : 1
            columnSpacing: 24
            rowSpacing: 20

            // Left Column: Output & Input Devices
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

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
                    color: refMouse.containsMouse
                        ? Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.72)
                        : Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.48)
                    border.width: 0
                    border.color: Theme.glassBorder

                    Behavior on color { CAnim { kind: "effectsFast" } }

                    Text {
                        id: refLbl
                        anchors.centerIn: parent
                        text: "󰑐 Refresh"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeXs
                        color: refMouse.containsMouse ? Theme.text : Theme.subtext1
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
                stackOnCompact: true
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
                        : (sinkMuteMouse.containsMouse
                            ? Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.72)
                            : Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.48))
                    border.width: 0
                    border.color: AudioService.sinkMuted ? Theme.red : Theme.glassBorder

                    Behavior on color { CAnim { kind: "effectsFast" } }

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
                stackOnCompact: true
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
                        : (srcMuteMouse.containsMouse
                            ? Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.72)
                            : Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.48))
                    border.width: 0
                    border.color: AudioService.sourceMuted ? Theme.red : Theme.glassBorder

                    Behavior on color { CAnim { kind: "effectsFast" } }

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

            } // end Left Column

            // Right Column: Volume Mixer & Advanced Audio Tool
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

        // ---------------------------------------------------------------------
        // 3. Volume Mixer Group
        // ---------------------------------------------------------------------
        PrefGroup {
            title: "Volume Mixer"
            description: "Per-application playback volume and mute state."

            PrefRow {
                visible: AudioService.sinkInputs.length === 0
                icon: "󰝛"
                iconColor: Theme.subtext0
                title: "No applications currently playing audio"
                titleColor: Theme.subtext0
            }

            Repeater {
                model: AudioService.sinkInputs

                delegate: PrefRow {
                    id: streamRow
                    required property var modelData
                    required property int index
                    readonly property bool isMuted: Boolean(streamRow.modelData.muted)

                    showDivider: streamRow.index > 0
                    stackOnCompact: true
                    icon: "󰓃"
                    iconColor: streamRow.isMuted ? Theme.overlay1 : Theme.accent
                    title: streamRow.modelData.name
                    subtitle: streamRow.modelData.mediaName

                    Rectangle {
                        implicitWidth: 28
                        implicitHeight: 28
                        radius: 8
                        color: streamRow.isMuted
                            ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.18)
                            : (streamMuteMouse.containsMouse
                                ? Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.72)
                                : Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.48))
                        border.width: 0
                        border.color: streamRow.isMuted ? Theme.red : Theme.glassBorder

                        Behavior on color { CAnim { kind: "effectsFast" } }

                        Text {
                            anchors.centerIn: parent
                            text: streamRow.isMuted ? "" : ""
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSm
                            color: streamRow.isMuted ? Theme.red : Theme.text
                        }

                        MouseArea {
                            id: streamMuteMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: AudioService.toggleStreamMute(streamRow.modelData.id)
                        }
                    }

                    Item {
                        id: streamSlider
                        implicitWidth: 120
                        implicitHeight: 22
                        readonly property real norm: Math.max(0, Math.min(1, streamRow.modelData.volume / 100.0))

                        function applyX(px): void {
                            const ratio = Math.max(0, Math.min(1, px / Math.max(1, width)));
                            AudioService.setStreamVolume(streamRow.modelData.id, Math.round(ratio * 100));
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
                                color: streamRow.isMuted ? Theme.overlay1 : Theme.accent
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
                            border.color: streamRow.isMuted ? Theme.overlay1 : Theme.accent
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

                    Text {
                        Layout.minimumWidth: 36
                        horizontalAlignment: Text.AlignRight
                        text: streamRow.modelData.volume + "%"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSm
                        font.weight: Font.Medium
                        color: streamRow.isMuted ? Theme.overlay1 : Theme.subtext1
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
                helperText: "Full PulseAudio / PipeWire volume mixer and port routing"
                clickable: true
                onClicked: {
                    AudioService.openPavucontrol();
                    pageRoot.closeWindow();
                }
            }
        }
            } // end Right Column
        } // end Adaptive GridLayout
    }
}
