pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../.."
import "../../.."
import "../../../services"

Flickable {
    id: pageRoot

    required property var closeWindow

    contentWidth: width
    contentHeight: contentCol.implicitHeight + Theme.spaceMd * 2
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
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Theme.spaceMd
        spacing: Theme.spaceMd

        // ---------------------------------------------------------------------
        // 1. Output Card (Master Volume + Output Devices)
        // ---------------------------------------------------------------------
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: outputCardCol.implicitHeight + Theme.spaceMd * 2
            radius: Theme.radiusMd
            color: Theme.surfaceTranslucent
            border.width: Theme.borderWidth
            border.color: Theme.glassBorder

            ColumnLayout {
                id: outputCardCol
                anchors.fill: parent
                anchors.margins: Theme.spaceMd
                spacing: Theme.spaceSm

                RowLayout {
                    Layout.fillWidth: true

                    Text {
                        Layout.fillWidth: true
                        text: "Output"
                        font.family: Theme.fontFamilySans
                        font.pixelSize: Theme.fontSizeLg
                        font.weight: Font.DemiBold
                        color: Theme.text
                    }

                    Rectangle {
                        implicitWidth: refreshLbl.implicitWidth + Theme.spaceMd * 2
                        implicitHeight: 28
                        radius: Theme.radiusMd
                        scale: refreshMouse.pressed ? Theme.pressScale : 1.0
                        color: refreshMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated
                        border.width: Theme.borderWidth
                        border.color: refreshMouse.containsMouse ? Theme.accent : Theme.glassBorder

                        Behavior on scale { Anim { kind: "spatialFast" } }

                        Text {
                            id: refreshLbl
                            anchors.centerIn: parent
                            text: "󰑐 Refresh"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSm
                            color: Theme.subtext1
                        }

                        MouseArea {
                            id: refreshMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: AudioService.refreshAll()
                        }
                    }
                }

                // Master Volume Row
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.spaceSm

                    Rectangle {
                        implicitWidth: 32
                        implicitHeight: 32
                        radius: Theme.radiusMd
                        scale: sinkMuteMouse.pressed ? Theme.pressScale : 1.0
                        color: AudioService.sinkMuted
                            ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.18)
                            : (sinkMuteMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated)
                        border.width: Theme.borderWidth
                        border.color: AudioService.sinkMuted ? Theme.red : Theme.glassBorder

                        Behavior on scale { Anim { kind: "spatialFast" } }

                        Text {
                            anchors.centerIn: parent
                            text: AudioService.sinkMuted ? "" : (AudioService.sinkVolumePct >= 66 ? "" : (AudioService.sinkVolumePct >= 33 ? "" : ""))
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeMd
                            color: AudioService.sinkMuted ? Theme.red : Theme.accent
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
                        Layout.fillWidth: true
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
                            radius: Theme.radiusPill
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

                    Text {
                        Layout.preferredWidth: 40
                        horizontalAlignment: Text.AlignRight
                        text: AudioService.sinkVolumePct + "%"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSm
                        color: AudioService.sinkMuted ? Theme.subtext0 : Theme.accent
                    }
                }

                // Output Devices List
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: AudioService.sinks

                        delegate: Rectangle {
                            id: sinkRow
                            required property var modelData

                            Layout.fillWidth: true
                            implicitHeight: 38
                            radius: Theme.radiusMd
                            scale: sinkRowMouse.pressed ? Theme.pressScale : 1.0
                            color: sinkRow.modelData.isDefault
                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)
                                : (sinkRowMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated)
                            border.width: Theme.borderWidth
                            border.color: sinkRow.modelData.isDefault ? Theme.accent : Theme.glassBorder

                            Behavior on scale { Anim { kind: "spatialFast" } }
                            Behavior on color { CAnim { kind: "effectsFast" } }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: Theme.spaceSm + 2
                                anchors.rightMargin: Theme.spaceSm + 2
                                spacing: Theme.spaceSm

                                Text {
                                    text: sinkRow.modelData.icon
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeMd
                                    color: sinkRow.modelData.isDefault ? Theme.accent : Theme.subtext1
                                }

                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: sinkRow.modelData.label
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeSm
                                    font.weight: sinkRow.modelData.isDefault ? Font.DemiBold : Font.Normal
                                    color: sinkRow.modelData.isDefault ? Theme.text : Theme.subtext1
                                }

                                Text {
                                    visible: sinkRow.modelData.isDefault
                                    text: "Active"
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.accent
                                }
                            }

                            MouseArea {
                                id: sinkRowMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: AudioService.setDefaultSink(sinkRow.modelData.name)
                            }
                        }
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // 2. Input Card (Microphone Volume + Input Sources)
        // ---------------------------------------------------------------------
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: inputCardCol.implicitHeight + Theme.spaceMd * 2
            radius: Theme.radiusMd
            color: Theme.surfaceTranslucent
            border.width: Theme.borderWidth
            border.color: Theme.glassBorder

            ColumnLayout {
                id: inputCardCol
                anchors.fill: parent
                anchors.margins: Theme.spaceMd
                spacing: Theme.spaceSm

                Text {
                    text: "Input"
                    font.family: Theme.fontFamilySans
                    font.pixelSize: Theme.fontSizeLg
                    font.weight: Font.DemiBold
                    color: Theme.text
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.spaceSm

                    Rectangle {
                        implicitWidth: 32
                        implicitHeight: 32
                        radius: Theme.radiusMd
                        scale: srcMuteMouse.pressed ? Theme.pressScale : 1.0
                        color: AudioService.sourceMuted
                            ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.18)
                            : (srcMuteMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated)
                        border.width: Theme.borderWidth
                        border.color: AudioService.sourceMuted ? Theme.red : Theme.glassBorder

                        Behavior on scale { Anim { kind: "spatialFast" } }

                        Text {
                            anchors.centerIn: parent
                            text: AudioService.sourceMuted ? "󰍭" : "󰍬"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeMd
                            color: AudioService.sourceMuted ? Theme.red : Theme.accent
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
                        Layout.fillWidth: true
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
                            radius: Theme.radiusPill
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

                    Text {
                        Layout.preferredWidth: 40
                        horizontalAlignment: Text.AlignRight
                        text: AudioService.sourceVolumePct + "%"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSm
                        color: AudioService.sourceMuted ? Theme.subtext0 : Theme.accent
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: AudioService.sources

                        delegate: Rectangle {
                            id: srcRow
                            required property var modelData

                            Layout.fillWidth: true
                            implicitHeight: 38
                            radius: Theme.radiusMd
                            scale: srcRowMouse.pressed ? Theme.pressScale : 1.0
                            color: srcRow.modelData.isDefault
                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)
                                : (srcRowMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated)
                            border.width: Theme.borderWidth
                            border.color: srcRow.modelData.isDefault ? Theme.accent : Theme.glassBorder

                            Behavior on scale { Anim { kind: "spatialFast" } }
                            Behavior on color { CAnim { kind: "effectsFast" } }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: Theme.spaceSm + 2
                                anchors.rightMargin: Theme.spaceSm + 2
                                spacing: Theme.spaceSm

                                Text {
                                    text: srcRow.modelData.icon
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeMd
                                    color: srcRow.modelData.isDefault ? Theme.accent : Theme.subtext1
                                }

                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: srcRow.modelData.label
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeSm
                                    font.weight: srcRow.modelData.isDefault ? Font.DemiBold : Font.Normal
                                    color: srcRow.modelData.isDefault ? Theme.text : Theme.subtext1
                                }

                                Text {
                                    visible: srcRow.modelData.isDefault
                                    text: "Active"
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.accent
                                }
                            }

                            MouseArea {
                                id: srcRowMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: AudioService.setDefaultSource(srcRow.modelData.name)
                            }
                        }
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // 3. Application Mixer Card (sink-inputs)
        // ---------------------------------------------------------------------
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: mixerCardCol.implicitHeight + Theme.spaceMd * 2
            radius: Theme.radiusMd
            color: Theme.surfaceTranslucent
            border.width: Theme.borderWidth
            border.color: Theme.glassBorder

            ColumnLayout {
                id: mixerCardCol
                anchors.fill: parent
                anchors.margins: Theme.spaceMd
                spacing: Theme.spaceSm

                Text {
                    text: "Application Mixer"
                    font.family: Theme.fontFamilySans
                    font.pixelSize: Theme.fontSizeLg
                    font.weight: Font.DemiBold
                    color: Theme.text
                }

                Text {
                    visible: AudioService.sinkInputs.length === 0
                    text: "No active audio playback streams."
                    font.family: Theme.fontFamilySans
                    font.pixelSize: Theme.fontSizeSm
                    color: Theme.subtext0
                }

                Repeater {
                    model: AudioService.sinkInputs

                    delegate: Rectangle {
                        id: streamRow
                        required property var modelData

                        Layout.fillWidth: true
                        implicitHeight: streamCol.implicitHeight + Theme.spaceSm * 2
                        radius: Theme.radiusMd
                        color: Theme.surfaceElevated
                        border.width: Theme.borderWidth
                        border.color: Theme.glassBorder

                        ColumnLayout {
                            id: streamCol
                            anchors.fill: parent
                            anchors.margins: Theme.spaceSm
                            spacing: 4

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Theme.spaceXs

                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: streamRow.modelData.mediaName.length > 0
                                        ? (streamRow.modelData.appName + " — " + streamRow.modelData.mediaName)
                                        : streamRow.modelData.appName
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeSm
                                    font.weight: Font.Medium
                                    color: Theme.text
                                }

                                Text {
                                    text: streamRow.modelData.volume + "%"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeXs
                                    color: streamRow.modelData.mute ? Theme.subtext0 : Theme.accent
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Theme.spaceSm

                                Rectangle {
                                    implicitWidth: 26
                                    implicitHeight: 26
                                    radius: Theme.radiusSm
                                    color: streamRow.modelData.mute
                                        ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.18)
                                        : Theme.surfaceTranslucent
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
                                    Layout.fillWidth: true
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
                                        radius: Theme.radiusPill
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
                }
            }
        }

        // ---------------------------------------------------------------------
        // 4. Footer: Open Pavucontrol Fallback
        // ---------------------------------------------------------------------
        RowLayout {
            Layout.fillWidth: true

            Item { Layout.fillWidth: true }

            Rectangle {
                implicitWidth: pavuLbl.implicitWidth + Theme.spaceLg * 2
                implicitHeight: 32
                radius: Theme.radiusMd
                scale: pavuMouse.pressed ? Theme.pressScale : 1.0
                color: pavuMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceTranslucent
                border.width: Theme.borderWidth
                border.color: pavuMouse.containsMouse ? Theme.accent : Theme.glassBorder

                Behavior on scale { Anim { kind: "spatialFast" } }
                Behavior on color { CAnim { kind: "effectsFast" } }

                Text {
                    id: pavuLbl
                    anchors.centerIn: parent
                    text: "󰕾 Open Pavucontrol"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSm
                    color: Theme.text
                }

                MouseArea {
                    id: pavuMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        AudioService.openPavucontrol();
                        pageRoot.closeWindow();
                    }
                }
            }
        }
    }
}
