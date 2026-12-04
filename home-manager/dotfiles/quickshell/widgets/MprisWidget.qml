pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts
import ".."

Rectangle {
    id: root

    property string preferredDbusName: ""
    property bool hasCava: false
    property bool popupOpen: false
    property var spectrumLevels: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    property real fallbackPhase: 0

    readonly property var availablePlayers: {
        const list = Mpris.players.values;
        const result = [];
        for (let i = 0; i < list.length; i++) {
            const p = list[i];
            if (!p)
                continue;
            if (p.playbackState === MprisPlaybackState.Playing || p.playbackState === MprisPlaybackState.Paused)
                result.push(p);
        }
        return result;
    }

    readonly property var activePlayer: {
        const list = root.availablePlayers;
        if (root.preferredDbusName.length > 0) {
            for (let i = 0; i < list.length; i++) {
                if (list[i].dbusName === root.preferredDbusName)
                    return list[i];
            }
        }
        let pausedCandidate = null;
        for (let i = 0; i < list.length; i++) {
            const p = list[i];
            if (p.playbackState === MprisPlaybackState.Playing)
                return p;
            if (!pausedCandidate && p.playbackState === MprisPlaybackState.Paused)
                pausedCandidate = p;
        }
        return pausedCandidate;
    }

    readonly property bool hasActiveMedia: activePlayer !== null
    readonly property bool isPlaying: activePlayer !== null && activePlayer.playbackState === MprisPlaybackState.Playing

    function cyclePlayer() {
        const list = root.availablePlayers;
        if (list.length <= 1)
            return;
        let idx = -1;
        for (let i = 0; i < list.length; i++) {
            if (list[i] === root.activePlayer) {
                idx = i;
                break;
            }
        }
        const nextIdx = (idx + 1) % list.length;
        root.preferredDbusName = list[nextIdx].dbusName;
    }

    function formatTime(sec) {
        if (isNaN(sec) || sec < 0)
            return "0:00";
        const total = Math.floor(sec);
        const h = Math.floor(total / 3600);
        const m = Math.floor((total % 3600) / 60);
        const s = total % 60;
        const sStr = s < 10 ? ("0" + s) : ("" + s);
        if (h > 0) {
            const mStr = m < 10 ? ("0" + m) : ("" + m);
            return h + ":" + mStr + ":" + sStr;
        }
        return m + ":" + sStr;
    }

    function syncHover() {
        if (!root.hasActiveMedia) {
            openTimer.stop();
            closeTimer.stop();
            root.popupOpen = false;
            return;
        }
        if (mediaMouse.containsMouse || popupHover.hovered) {
            closeTimer.stop();
            if (!root.popupOpen && mediaMouse.containsMouse && !openTimer.running)
                openTimer.start();
        } else {
            openTimer.stop();
            if (root.popupOpen && !closeTimer.running)
                closeTimer.start();
        }
    }

    onHasActiveMediaChanged: {
        if (!hasActiveMedia) {
            openTimer.stop();
            closeTimer.stop();
            root.popupOpen = false;
        }
    }

    onIsPlayingChanged: {
        if (!isPlaying)
            root.spectrumLevels = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
    }

    // -------------------------------------------------------------------------
    // Cava Availability & Live Spectrum Process (active only when playing)
    // -------------------------------------------------------------------------
    Process {
        id: cavaCheckProc
        command: ["sh", "-c", "command -v cava"]
        running: true
        onExited: function(exitCode) {
            root.hasCava = (exitCode === 0);
        }
    }

    Process {
        id: cavaProc
        running: root.isPlaying && root.hasCava
        command: [
            "sh", "-c",
            "printf '[general]\\nbars = 12\\nframerate = 30\\n[output]\\nmethod = raw\\nraw_target = /dev/stdout\\ndata_format = ascii\\nascii_max_range = 100\\n' | exec cava -p /dev/stdin"
        ]
        stdout: SplitParser {
            onRead: function(line) {
                const raw = line.trim();
                if (!raw)
                    return;
                const parts = raw.split(";");
                const next = [];
                for (let i = 0; i < 12; i++) {
                    const val = i < parts.length ? parseInt(parts[i], 10) : 0;
                    next.push(isNaN(val) ? 0 : Math.max(0, Math.min(1, val / 100)));
                }
                root.spectrumLevels = next;
            }
        }
    }

    // Pure-QML harmonic fallback when cava is not installed
    Timer {
        interval: 80
        running: root.isPlaying && !root.hasCava
        repeat: true
        onTriggered: {
            root.fallbackPhase += 0.35;
            const next = [];
            for (let i = 0; i < 12; i++) {
                const centerWeight = 1.0 - Math.abs(i - 5.5) / 8.0;
                const wave = 0.5 + 0.5 * Math.sin(root.fallbackPhase + i * 0.65);
                next.push(Math.max(0.12, Math.min(1.0, wave * centerWeight)));
            }
            root.spectrumLevels = next;
        }
    }

    // Poll position once per second only while popup is open and playing
    Timer {
        interval: 1000
        running: root.popupOpen && root.isPlaying && root.activePlayer !== null
        repeat: true
        onTriggered: {
            if (root.activePlayer)
                root.activePlayer.positionChanged();
        }
    }

    Timer {
        id: openTimer
        interval: 120
        repeat: false
        onTriggered: {
            if (root.hasActiveMedia && mediaMouse.containsMouse)
                root.popupOpen = true;
        }
    }

    Timer {
        id: closeTimer
        interval: 280
        repeat: false
        onTriggered: {
            if (!mediaMouse.containsMouse && !popupHover.hovered)
                root.popupOpen = false;
        }
    }

    // -------------------------------------------------------------------------
    // Bar Sound Visualizer Pill
    // -------------------------------------------------------------------------
    visible: hasActiveMedia || opacity > 0.01
    opacity: hasActiveMedia ? 1.0 : 0.0
    scale: mediaMouse.pressed ? Theme.pressScale : (hasActiveMedia ? 1.0 : 0.94)
    clip: true
    implicitHeight: Theme.pillHeight
    implicitWidth: hasActiveMedia ? 96 : 0
    radius: Theme.radiusLg
    color: (mediaMouse.containsMouse || root.popupOpen) ? Theme.surfaceHover : Theme.surfaceTranslucent
    border.width: Theme.borderWidth
    border.color: (mediaMouse.containsMouse || root.popupOpen || isPlaying) ? Theme.accent : Theme.glassBorder

    Behavior on opacity {
        Anim { kind: "effects" }
    }

    Behavior on scale {
        Anim { kind: mediaMouse.pressed ? "spatialFast" : "spatial" }
    }

    Behavior on implicitWidth {
        Anim { kind: "spatial" }
    }

    Behavior on color {
        CAnim { kind: "effects" }
    }

    Behavior on border.color {
        CAnim { kind: "effects" }
    }

    Row {
        id: vizRow
        anchors.centerIn: parent
        spacing: 3
        height: 16

        Repeater {
            model: 12

            delegate: Rectangle {
                id: vizBar
                required property int index

                readonly property real level: root.spectrumLevels[index] || 0
                readonly property bool isCenterBand: index >= 4 && index <= 7

                width: 3
                radius: 1.5
                anchors.verticalCenter: parent.verticalCenter
                height: root.isPlaying ? Math.max(3, Math.round(3 + level * 13)) : 3
                color: {
                    if (!root.isPlaying)
                        return Theme.overlay1;
                    if (isCenterBand)
                        return level > 0.55 ? Theme.accentActive : Theme.sapphire;
                    return Theme.accent;
                }

                Behavior on height {
                    NumberAnimation {
                        duration: 70
                        easing.type: Easing.OutQuad
                    }
                }

                Behavior on color {
                    CAnim { kind: "effectsFast" }
                }
            }
        }
    }

    MouseArea {
        id: mediaMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton

        onContainsMouseChanged: root.syncHover()

        onClicked: function(mouse) {
            if (!root.activePlayer)
                return;
            if (mouse.button === Qt.LeftButton) {
                if (root.activePlayer.canTogglePlaying)
                    root.activePlayer.togglePlaying();
                else if (root.isPlaying)
                    root.activePlayer.pause();
                else
                    root.activePlayer.play();
            } else if (mouse.button === Qt.RightButton) {
                if (root.activePlayer.canGoNext)
                    root.activePlayer.next();
            }
        }

        onWheel: function(wheel) {
            if (!root.activePlayer)
                return;
            if (wheel.angleDelta.y > 0 && root.activePlayer.canGoNext)
                root.activePlayer.next();
            else if (wheel.angleDelta.y < 0 && root.activePlayer.canGoPrevious)
                root.activePlayer.previous();
        }
    }

    // -------------------------------------------------------------------------
    // Hover Media Player Popup
    // -------------------------------------------------------------------------
    PopupWindow {
        id: mediaPopup

        visible: root.popupOpen || mediaPopupLoader.active
        color: "transparent"
        implicitWidth: 398
        implicitHeight: (mediaPopupLoader.active ? mediaPopupLoader.implicitHeight : 148) + 12

        anchor.item: root
        anchor.edges: Edges.Bottom
        anchor.gravity: Edges.Bottom
        anchor.margins.top: 6

        HoverHandler {
            id: popupHover
            onHoveredChanged: root.syncHover()
        }

        LazyTransitionLoader {
            id: mediaPopupLoader
            shouldBeActive: root.popupOpen && root.hasActiveMedia

            sourceComponent: Component {
                Rectangle {
                    id: mediaCard

                    readonly property var player: root.activePlayer
                    readonly property string titleText: (player && player.trackTitle && player.trackTitle.trim().length > 0)
                        ? player.trackTitle.trim()
                        : ((player && player.identity) ? player.identity : "Unknown Track")
                    readonly property string artistText: (player && player.trackArtist && player.trackArtist.trim().length > 0)
                        ? player.trackArtist.trim()
                        : ((player && player.identity) ? player.identity : "Unknown Artist")
                    readonly property string albumText: (player && player.trackAlbum) ? player.trackAlbum.trim() : ""
                    readonly property double trackLen: (player && player.length > 0) ? player.length : 0
                    readonly property double trackPos: (player && player.position >= 0) ? player.position : 0
                    readonly property real progressRatio: trackLen > 0 ? Math.max(0, Math.min(1, trackPos / trackLen)) : 0

                    x: 4
                    y: 2
                    width: 390
                    implicitWidth: 390
                    implicitHeight: cardRow.implicitHeight + 28
                    radius: Theme.radiusLg
                    color: Theme.surfaceElevated
                    border.width: Theme.borderWidth
                    border.color: Theme.borderColor

                    scale: root.popupOpen ? 1.0 : 0.96
                    transformOrigin: Item.Top

                    Behavior on scale {
                        Anim { kind: "spatialFast" }
                    }

                    transform: Translate {
                        y: root.popupOpen ? 0 : -8

                        Behavior on y {
                            Anim { kind: "spatialFast" }
                        }
                    }

                    RowLayout {
                        id: cardRow
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 14

                        // Left: 108x108 Album Art
                        ClippingRectangle {
                            id: artFrame
                            Layout.preferredWidth: 108
                            Layout.preferredHeight: 108
                            Layout.alignment: Qt.AlignVCenter
                            radius: Theme.radiusMd
                            color: Theme.surface0
                            border.width: root.isPlaying ? 1.5 : 1
                            border.color: root.isPlaying ? Theme.accent : Theme.glassBorder

                            Behavior on border.color {
                                CAnim { kind: "effects" }
                            }

                            Image {
                                id: artImage
                                anchors.fill: parent
                                source: (mediaCard.player && mediaCard.player.trackArtUrl) ? mediaCard.player.trackArtUrl : ""
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                            }

                            Text {
                                anchors.centerIn: parent
                                visible: artImage.status !== Image.Ready
                                text: "󰎈"
                                font.family: Theme.fontFamily
                                font.pixelSize: 32
                                color: Theme.overlay1
                            }
                        }

                        // Right: Metadata, Seek Bar, Controls, Player Chip
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 6

                            Text {
                                Layout.fillWidth: true
                                text: mediaCard.titleText
                                elide: Text.ElideRight
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeLg
                                font.weight: Font.Bold
                                color: Theme.text
                            }

                            Text {
                                Layout.fillWidth: true
                                text: mediaCard.artistText
                                elide: Text.ElideRight
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeSm
                                color: Theme.subtext1
                            }

                            Text {
                                visible: mediaCard.albumText.length > 0
                                Layout.fillWidth: true
                                text: mediaCard.albumText
                                elide: Text.ElideRight
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.overlay1
                            }

                            // Progress / Seek Row
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.topMargin: 2
                                spacing: 8

                                Text {
                                    text: root.formatTime(mediaCard.trackPos)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.subtext0
                                }

                                Item {
                                    id: seekBar
                                    Layout.fillWidth: true
                                    implicitHeight: 16

                                    readonly property bool seekable: mediaCard.player !== null
                                        && mediaCard.player.canSeek
                                        && mediaCard.trackLen > 0

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        height: 5
                                        radius: 2.5
                                        color: Theme.surface1

                                        Rectangle {
                                            width: parent.width * mediaCard.progressRatio
                                            height: parent.height
                                            radius: parent.radius
                                            color: Theme.accent
                                        }
                                    }

                                    Rectangle {
                                        visible: seekBar.seekable
                                        width: 4
                                        height: 12
                                        radius: 2
                                        anchors.verticalCenter: parent.verticalCenter
                                        x: Math.max(0, Math.min(parent.width - width, parent.width * mediaCard.progressRatio - width / 2))
                                        color: Theme.text
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        enabled: seekBar.seekable
                                        cursorShape: seekBar.seekable ? Qt.PointingHandCursor : Qt.ArrowCursor

                                        function seekAt(mouseX) {
                                            if (!seekBar.seekable || !mediaCard.player)
                                                return;
                                            const ratio = Math.max(0, Math.min(1, mouseX / seekBar.width));
                                            mediaCard.player.position = ratio * mediaCard.trackLen;
                                        }

                                        onPressed: function(mouse) { seekAt(mouse.x); }
                                        onPositionChanged: function(mouse) {
                                            if (pressed)
                                                seekAt(mouse.x);
                                        }
                                    }
                                }

                                Text {
                                    text: root.formatTime(mediaCard.trackLen)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.subtext0
                                }
                            }

                            // Controls Row
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.topMargin: 2
                                spacing: 6

                                // Shuffle
                                Rectangle {
                                    readonly property bool supported: mediaCard.player !== null && mediaCard.player.shuffleSupported
                                    readonly property bool active: supported && mediaCard.player.shuffle

                                    implicitWidth: 28
                                    implicitHeight: 28
                                    radius: Theme.radiusSm
                                    opacity: supported ? 1.0 : 0.35
                                    scale: shuffleMouse.pressed && supported ? Theme.pressScale : 1.0
                                    color: shuffleMouse.containsMouse && supported ? Theme.surfaceHover : "transparent"

                                    Behavior on scale { Anim { kind: "spatialFast" } }
                                    Behavior on color { CAnim { kind: "effectsFast" } }

                                    Text {
                                        anchors.centerIn: parent
                                        text: ""
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSm
                                        color: parent.active ? Theme.accent : Theme.subtext1
                                    }

                                    MouseArea {
                                        id: shuffleMouse
                                        anchors.fill: parent
                                        enabled: parent.supported
                                        hoverEnabled: true
                                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: {
                                            if (mediaCard.player && mediaCard.player.shuffleSupported)
                                                mediaCard.player.shuffle = !mediaCard.player.shuffle;
                                        }
                                    }
                                }

                                Item { Layout.fillWidth: true }

                                // Previous
                                Rectangle {
                                    readonly property bool enabledBtn: mediaCard.player !== null && mediaCard.player.canGoPrevious

                                    implicitWidth: 34
                                    implicitHeight: 34
                                    radius: Theme.radiusMd
                                    opacity: enabledBtn ? 1.0 : 0.4
                                    scale: prevMouse.pressed && enabledBtn ? Theme.pressScale : 1.0
                                    color: prevMouse.containsMouse && enabledBtn ? Theme.surfaceHover : Theme.surface0

                                    Behavior on scale { Anim { kind: "spatialFast" } }
                                    Behavior on color { CAnim { kind: "effectsFast" } }

                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰒮"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeLg
                                        color: Theme.text
                                    }

                                    MouseArea {
                                        id: prevMouse
                                        anchors.fill: parent
                                        enabled: parent.enabledBtn
                                        hoverEnabled: true
                                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: {
                                            if (mediaCard.player && mediaCard.player.canGoPrevious)
                                                mediaCard.player.previous();
                                        }
                                    }
                                }

                                // Prominent Play/Pause Pill
                                Rectangle {
                                    implicitWidth: 56
                                    implicitHeight: 34
                                    radius: Theme.radiusMd
                                    scale: playMouse.pressed ? Theme.pressScale : 1.0
                                    color: playMouse.containsMouse ? Theme.accent : Theme.accentActive

                                    Behavior on scale { Anim { kind: "spatialFast" } }
                                    Behavior on color { CAnim { kind: "effectsFast" } }

                                    Text {
                                        anchors.centerIn: parent
                                        text: root.isPlaying ? "" : ""
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeMd
                                        color: Theme.crust
                                    }

                                    MouseArea {
                                        id: playMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (!mediaCard.player)
                                                return;
                                            if (mediaCard.player.canTogglePlaying)
                                                mediaCard.player.togglePlaying();
                                            else if (root.isPlaying)
                                                mediaCard.player.pause();
                                            else
                                                mediaCard.player.play();
                                        }
                                    }
                                }

                                // Next
                                Rectangle {
                                    readonly property bool enabledBtn: mediaCard.player !== null && mediaCard.player.canGoNext

                                    implicitWidth: 34
                                    implicitHeight: 34
                                    radius: Theme.radiusMd
                                    opacity: enabledBtn ? 1.0 : 0.4
                                    scale: nextMouse.pressed && enabledBtn ? Theme.pressScale : 1.0
                                    color: nextMouse.containsMouse && enabledBtn ? Theme.surfaceHover : Theme.surface0

                                    Behavior on scale { Anim { kind: "spatialFast" } }
                                    Behavior on color { CAnim { kind: "effectsFast" } }

                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰒭"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeLg
                                        color: Theme.text
                                    }

                                    MouseArea {
                                        id: nextMouse
                                        anchors.fill: parent
                                        enabled: parent.enabledBtn
                                        hoverEnabled: true
                                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: {
                                            if (mediaCard.player && mediaCard.player.canGoNext)
                                                mediaCard.player.next();
                                        }
                                    }
                                }

                                Item { Layout.fillWidth: true }

                                // Loop
                                Rectangle {
                                    readonly property bool supported: mediaCard.player !== null && mediaCard.player.loopSupported
                                    readonly property int loopVal: supported ? mediaCard.player.loopState : MprisLoopState.None

                                    implicitWidth: 28
                                    implicitHeight: 28
                                    radius: Theme.radiusSm
                                    opacity: supported ? 1.0 : 0.35
                                    scale: loopMouse.pressed && supported ? Theme.pressScale : 1.0
                                    color: loopMouse.containsMouse && supported ? Theme.surfaceHover : "transparent"

                                    Behavior on scale { Anim { kind: "spatialFast" } }
                                    Behavior on color { CAnim { kind: "effectsFast" } }

                                    Text {
                                        anchors.centerIn: parent
                                        text: parent.loopVal === MprisLoopState.Track ? "󰑘" : "󰑖"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeMd
                                        color: parent.loopVal !== MprisLoopState.None ? Theme.accent : Theme.subtext1
                                    }

                                    MouseArea {
                                        id: loopMouse
                                        anchors.fill: parent
                                        enabled: parent.supported
                                        hoverEnabled: true
                                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: {
                                            if (!mediaCard.player || !mediaCard.player.loopSupported)
                                                return;
                                            if (mediaCard.player.loopState === MprisLoopState.None)
                                                mediaCard.player.loopState = MprisLoopState.Playlist;
                                            else if (mediaCard.player.loopState === MprisLoopState.Playlist)
                                                mediaCard.player.loopState = MprisLoopState.Track;
                                            else
                                                mediaCard.player.loopState = MprisLoopState.None;
                                        }
                                    }
                                }
                            }

                            // Player Identity Chip
                            Rectangle {
                                visible: mediaCard.player !== null && mediaCard.player.identity.length > 0
                                Layout.alignment: Qt.AlignRight
                                implicitWidth: playerChipText.implicitWidth + 14
                                implicitHeight: 20
                                radius: Theme.radiusPill
                                scale: chipMouse.pressed && root.availablePlayers.length > 1 ? Theme.pressScale : 1.0
                                color: chipMouse.containsMouse && root.availablePlayers.length > 1 ? Theme.surfaceHover : Theme.surface0
                                border.width: Theme.borderWidth
                                border.color: Theme.glassBorder

                                Behavior on scale { Anim { kind: "spatialFast" } }
                                Behavior on color { CAnim { kind: "effectsFast" } }

                                Text {
                                    id: playerChipText
                                    anchors.centerIn: parent
                                    text: (mediaCard.player && mediaCard.player.identity) ? mediaCard.player.identity : ""
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeXs
                                    font.weight: Font.Medium
                                    color: Theme.subtext1
                                }

                                MouseArea {
                                    id: chipMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: root.availablePlayers.length > 1 ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: root.cyclePlayer()
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
