pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Widgets
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import ".."

PanelWindow {
    id: root

    required property var modelData

    readonly property int barCount: 48
    property string selectedPlayerIdentity: ""
    property bool hasCava: false
    property bool expanded: false
    property var spectrumLevels: emptySpectrum()
    property real fallbackPhase: 0
    property var trackHistory: []
    property bool copiedFeedback: false

    // PipeWire Audio State
    PwObjectTracker {
        objects: Pipewire.defaultAudioSink ? [Pipewire.defaultAudioSink] : []
    }

    readonly property var audioSink: Pipewire.defaultAudioSink
    readonly property bool audioMuted: audioSink && audioSink.audio ? audioSink.audio.muted : false
    readonly property real audioVolume: {
        if (!audioSink || !audioSink.audio || isNaN(audioSink.audio.volume))
            return 0;
        return Math.max(0, Math.min(1, audioSink.audio.volume));
    }
    readonly property int audioVolumePct: Math.round(audioVolume * 100)
    readonly property string audioIcon: {
        if (audioMuted || audioVolumePct === 0)
            return "";
        if (audioVolumePct >= 66)
            return "";
        if (audioVolumePct >= 33)
            return "";
        return "";
    }
    readonly property string audioSinkName: {
        if (!audioSink)
            return "Audio";
        if (audioSink.nickname && audioSink.nickname.trim().length > 0)
            return audioSink.nickname.trim();
        if (audioSink.description && audioSink.description.trim().length > 0)
            return audioSink.description.trim();
        if (audioSink.name && audioSink.name.trim().length > 0)
            return audioSink.name.trim();
        return "Audio";
    }

    readonly property bool anyHovered: vizHover.hovered || bridgeHover.hovered || cardHover.hovered

    function emptySpectrum() {
        const arr = [];
        for (let i = 0; i < barCount; i++)
            arr.push(0);
        return arr;
    }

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
        if (root.selectedPlayerIdentity.length > 0) {
            for (let i = 0; i < list.length; i++) {
                if (list[i].identity === root.selectedPlayerIdentity)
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
    readonly property string currentTrackTitle: (activePlayer && activePlayer.trackTitle) ? activePlayer.trackTitle.trim() : ""

    function recordTrack() {
        const title = root.currentTrackTitle;
        if (!title || !root.activePlayer)
            return;
        const artist = (root.activePlayer.trackArtist) ? root.activePlayer.trackArtist.trim() : "";
        const identity = (root.activePlayer.identity) ? root.activePlayer.identity : "Media";

        const next = [{
            title: title,
            artist: artist,
            playerIdentity: identity
        }];
        for (let i = 0; i < root.trackHistory.length && next.length < 12; i++) {
            const item = root.trackHistory[i];
            if (item.title === title && item.artist === artist && item.playerIdentity === identity)
                continue;
            next.push(item);
        }
        root.trackHistory = next;
    }

    onCurrentTrackTitleChanged: root.recordTrack()
    onActivePlayerChanged: root.recordTrack()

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

    function focusActivePlayer() {
        const p = root.activePlayer;
        if (!p)
            return;
        if (p.canRaise) {
            p.raise();
            return;
        }
        const hint = ((p.desktopEntry || "") + " " + (p.identity || "")).toLowerCase().trim();
        if (!hint)
            return;
        Quickshell.execDetached([
            "sh",
            "-c",
            "hint=\"$1\"; addr=$(hyprctl clients -j 2>/dev/null | jq -r --arg h \"$hint\" 'first(.[] | select(((.class // \"\") | ascii_downcase) as $c | ((.title // \"\") | ascii_downcase) as $t | ($h | split(\" \") | any(. != \"\" and (($c | contains(.)) or ($t | contains(.)))))) | .address) // empty'); [ -n \"$addr\" ] && hyprctl dispatch focuswindow \"address:$addr\"",
            "--",
            hint
        ]);
    }

    function copyCurrentTrack() {
        const p = root.activePlayer;
        if (!p)
            return;
        const title = (p.trackTitle && p.trackTitle.trim().length > 0)
            ? p.trackTitle.trim()
            : ((p.identity) ? p.identity : "");
        if (!title)
            return;
        const artist = (p.trackArtist && p.trackArtist.trim().length > 0) ? p.trackArtist.trim() : "";
        const text = (artist.length > 0 && artist !== title) ? (title + " - " + artist) : title;
        Quickshell.execDetached(["wl-copy", "--", text]);
        root.copiedFeedback = true;
        copiedResetTimer.restart();
    }

    function cycleAudioSink() {
        Quickshell.execDetached([
            "sh",
            "-c",
            "sinks=$(pactl list short sinks 2>/dev/null | awk '{print $2}'); cur=$(pactl get-default-sink 2>/dev/null); next=$(printf '%s\\n' \"$sinks\" | awk -v c=\"$cur\" 'NR==1{first=$0} found{print; exit} $0==c{found=1} END{if(!found || NR==1) print first}'); [ -n \"$next\" ] && [ \"$next\" != \"$cur\" ] && pactl set-default-sink \"$next\""
        ]);
    }

    function syncHover() {
        if (!root.hasActiveMedia || root.hasFullscreen) {
            openTimer.stop();
            closeTimer.stop();
            root.expanded = false;
            return;
        }
        if (root.anyHovered) {
            closeTimer.stop();
            if (!root.expanded && !openTimer.running)
                openTimer.start();
        } else {
            openTimer.stop();
            if (root.expanded && !closeTimer.running)
                closeTimer.start();
        }
    }

    onHasFullscreenChanged: {
        if (hasFullscreen) {
            openTimer.stop();
            closeTimer.stop();
            root.expanded = false;
        }
    }

    onHasActiveMediaChanged: {
        if (!hasActiveMedia) {
            openTimer.stop();
            closeTimer.stop();
            root.expanded = false;
        }
    }

    onIsPlayingChanged: {
        if (!isPlaying)
            root.spectrumLevels = root.emptySpectrum();
    }

    screen: modelData
    implicitWidth: 580
    implicitHeight: 332
    color: "transparent"

    WlrLayershell.namespace: "quickshell-media-island"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors {
        top: true
    }

    margins {
        top: 3
    }

    visible: !root.hasFullscreen && (root.hasActiveMedia || vizStrip.opacity > 0.01 || islandCard.opacity > 0.01)

    mask: Region {
        item: maskContainer
    }

    // -------------------------------------------------------------------------
    // Cava Availability & Live 48-Bar Spectrum Process (active only when playing)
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
            "printf '[general]\\nbars = 48\\nframerate = 60\\nlower_cutoff_freq = 20\\nhigher_cutoff_freq = 16500\\n[output]\\nmethod = raw\\nchannels = mono\\nraw_target = /dev/stdout\\ndata_format = ascii\\nascii_max_range = 100\\n[smoothing]\\nmonstercat = 1\\nnoise_reduction = 68\\n[eq]\\n1 = 0.78\\n2 = 0.95\\n3 = 1.08\\n4 = 1.12\\n5 = 1.05\\n6 = 0.78\\n' | exec cava -p /dev/stdin"
        ]
        stdout: SplitParser {
            onRead: function(line) {
                const raw = line.trim();
                if (!raw)
                    return;
                const parts = raw.split(";");
                const next = [];
                for (let i = 0; i < root.barCount; i++) {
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
            const denom = Math.max(1, root.barCount - 1);
            for (let i = 0; i < root.barCount; i++) {
                const bassToTreble = 1.0 - (i / denom) * 0.48;
                const waveA = 0.5 + 0.5 * Math.sin(root.fallbackPhase + i * 0.37);
                const waveB = 0.5 + 0.5 * Math.cos(root.fallbackPhase * 1.43 + i * 0.71);
                next.push(Math.max(0.10, Math.min(1.0, (waveA * 0.65 + waveB * 0.35) * bassToTreble)));
            }
            root.spectrumLevels = next;
        }
    }

    // Poll position once per second only while expanded and playing
    Timer {
        interval: 1000
        running: root.expanded && root.isPlaying && root.activePlayer !== null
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
            if (root.hasActiveMedia && !root.hasFullscreen && root.anyHovered)
                root.expanded = true;
        }
    }

    Timer {
        id: closeTimer
        interval: 280
        repeat: false
        onTriggered: {
            if (!root.anyHovered)
                root.expanded = false;
        }
    }

    Timer {
        id: copiedResetTimer
        interval: 1200
        repeat: false
        onTriggered: root.copiedFeedback = false
    }

    // Dynamic input mask bounds covering top visualizer strip + bridge + drop-down card
    Item {
        id: maskContainer
        anchors.horizontalCenter: parent.horizontalCenter
        y: 0
        width: (root.expanded || islandCard.opacity > 0.01) ? islandCard.width : vizStrip.width
        height: (root.expanded || islandCard.opacity > 0.01) ? (islandCard.y + islandCard.height) : vizStrip.height
    }

    // -------------------------------------------------------------------------
    // Top Zone: Always-Visible Borderless 48-Bar Live Sound Visualizer
    // -------------------------------------------------------------------------
    Item {
        id: vizStrip
        anchors.horizontalCenter: parent.horizontalCenter
        y: 0
        width: 356
        height: 34
        opacity: root.hasActiveMedia ? 1.0 : 0.0
        scale: root.hasActiveMedia
            ? (collapsedMouse.pressed ? Theme.pressScale : 1.0)
            : 0.92
        transformOrigin: Item.Top

        Behavior on opacity { Anim { kind: "effects" } }
        Behavior on scale { Anim { kind: "spatialFast" } }

        HoverHandler {
            id: vizHover
            onHoveredChanged: root.syncHover()
        }

        Row {
            id: vizRow
            anchors.horizontalCenter: parent.horizontalCenter
            y: 1
            spacing: 3
            height: 32

            Repeater {
                model: root.barCount

                delegate: Item {
                    id: vizSlot
                    required property int index

                    width: 4
                    height: vizRow.height

                    Rectangle {
                        id: vizBar

                        readonly property int edgeSpan: 6
                        readonly property real edgeDist: Math.min(vizSlot.index, root.barCount - 1 - vizSlot.index)
                        readonly property real edgeTaper: edgeDist < edgeSpan ? Math.sin(((edgeDist + 0.5) / edgeSpan) * (Math.PI / 2)) : 1.0
                        readonly property real level: (root.spectrumLevels[vizSlot.index] || 0) * edgeTaper
                        readonly property bool active: root.isPlaying && level > 0.05
                        property color topColor: {
                            if (!root.isPlaying)
                                return Theme.subtext1;
                            if (level > 0.65)
                                return Theme.text;
                            if (level > 0.35)
                                return Qt.lighter(Theme.accent, 1.22);
                            return Qt.lighter(Theme.accent, 1.15);
                        }
                        property color bottomColor: {
                            if (!root.isPlaying)
                                return Theme.subtext0;
                            if (level > 0.65)
                                return Theme.accentActive;
                            if (level > 0.35)
                                return Theme.sapphire;
                            return Theme.accent;
                        }

                        anchors.bottom: parent.bottom
                        width: parent.width
                        radius: 2
                        height: active ? Math.max(3, Math.round(level * vizSlot.height)) : 0
                        opacity: active ? 1.0 : 0.0

                        gradient: Gradient {
                            GradientStop { position: 0.0; color: vizBar.topColor }
                            GradientStop { position: 1.0; color: vizBar.bottomColor }
                        }

                        Rectangle {
                            z: -1
                            visible: parent.height > 0
                            anchors.centerIn: parent
                            width: parent.width + 2
                            height: parent.height + 2
                            radius: parent.radius + 1
                            color: Qt.rgba(Theme.crust.r, Theme.crust.g, Theme.crust.b, 0.55)
                        }

                        Behavior on height {
                            NumberAnimation {
                                duration: 45
                                easing.type: Easing.OutQuad
                            }
                        }

                        Behavior on opacity {
                            NumberAnimation {
                                duration: 70
                                easing.type: Easing.OutQuad
                            }
                        }

                        Behavior on topColor {
                            CAnim { kind: "effectsFast" }
                        }

                        Behavior on bottomColor {
                            CAnim { kind: "effectsFast" }
                        }
                    }
                }
            }
        }

        MouseArea {
            id: collapsedMouse
            anchors.fill: parent
            enabled: root.hasActiveMedia
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton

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
                    root.activePlayer.next();
                }
            }

            onWheel: function(wheel) {
                if (!root.activePlayer)
                    return;
                if (wheel.angleDelta.y > 0) {
                    root.activePlayer.next();
                } else if (wheel.angleDelta.y < 0) {
                    if (root.activePlayer.canGoPrevious) {
                        root.activePlayer.previous();
                    } else if (root.activePlayer.canSeek && root.activePlayer.position > 3) {
                        root.activePlayer.position = 0;
                        root.activePlayer.positionChanged();
                    } else {
                        root.activePlayer.previous();
                    }
                }
            }
        }
    }

    // Hover bridge between visualizer strip (y: 0..34) and drop-down card (y: 40)
    Item {
        id: hoverBridge
        anchors.horizontalCenter: parent.horizontalCenter
        y: 34
        width: 356
        height: 8
        visible: root.expanded || islandCard.opacity > 0.01

        HoverHandler {
            id: bridgeHover
            onHoveredChanged: root.syncHover()
        }
    }

    // -------------------------------------------------------------------------
    // Bottom Zone: Drop-Down Media Control Card
    // -------------------------------------------------------------------------
    Rectangle {
        id: islandCard

        anchors.horizontalCenter: parent.horizontalCenter
        y: root.expanded ? 40 : 28
        clip: true
        width: 564
        height: 276
        radius: Theme.radiusLg
        color: Theme.surfaceElevated
        border.width: Theme.borderWidth
        border.color: Theme.borderColor

        opacity: (root.expanded && root.hasActiveMedia) ? 1.0 : 0.0
        visible: opacity > 0.01
        scale: root.expanded ? 1.0 : 0.96
        transformOrigin: Item.Top

        Behavior on y { Anim { kind: "spatial" } }
        Behavior on scale { Anim { kind: "spatial" } }
        Behavior on opacity { Anim { kind: "effects" } }
        Behavior on color { CAnim { kind: "effects" } }
        Behavior on border.color { CAnim { kind: "effects" } }

        HoverHandler {
            id: cardHover
            onHoveredChanged: root.syncHover()
        }

        // ---------------------------------------------------------------------
        // Expanded Mode: Media Controls + Audio Strip + Players & Recent
        // ---------------------------------------------------------------------
        LazyTransitionLoader {
            id: mediaContentLoader
            anchors.fill: parent
            anchors.margins: 14
            shouldBeActive: root.expanded && root.hasActiveMedia

            sourceComponent: Component {
                RowLayout {
                    id: cardRow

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

                    spacing: 12

                    // ---------------------------------------------------------
                    // Left / Main Player Column (~330px)
                    // ---------------------------------------------------------
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 10

                        // Art + Metadata + Quick Utilities (Focus / Copy)
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 12

                            ClippingRectangle {
                                id: artFrame
                                Layout.preferredWidth: 100
                                Layout.preferredHeight: 100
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
                                    source: (cardRow.player && cardRow.player.trackArtUrl) ? cardRow.player.trackArtUrl : ""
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

                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                spacing: 3

                                Text {
                                    Layout.fillWidth: true
                                    text: cardRow.titleText
                                    wrapMode: Text.WordWrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeLg
                                    font.weight: Font.Bold
                                    color: Theme.text
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: cardRow.artistText
                                    elide: Text.ElideRight
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeSm
                                    color: Theme.subtext1
                                }

                                Text {
                                    visible: cardRow.albumText.length > 0
                                    Layout.fillWidth: true
                                    text: cardRow.albumText
                                    elide: Text.ElideRight
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.subtext0
                                }

                                // Utility strip: Focus Player + Copy Track
                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.topMargin: 4
                                    spacing: 6

                                    Rectangle {
                                        implicitWidth: focusRow.implicitWidth + 12
                                        implicitHeight: 22
                                        radius: Theme.radiusSm
                                        scale: focusMouse.pressed ? Theme.pressScale : 1.0
                                        color: focusMouse.containsMouse ? Theme.surfaceHover : Theme.surface0
                                        border.width: Theme.borderWidth
                                        border.color: focusMouse.containsMouse ? Theme.accent : Theme.glassBorder

                                        Behavior on scale { Anim { kind: "spatialFast" } }
                                        Behavior on color { CAnim { kind: "effectsFast" } }

                                        RowLayout {
                                            id: focusRow
                                            anchors.centerIn: parent
                                            spacing: 4
                                            Text {
                                                text: "󰏌"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fontSizeXs
                                                color: Theme.accent
                                            }
                                            Text {
                                                text: "Focus"
                                                font.family: Theme.fontFamilySans
                                                font.pixelSize: Theme.fontSizeXs
                                                color: Theme.subtext1
                                            }
                                        }

                                        MouseArea {
                                            id: focusMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.focusActivePlayer()
                                        }
                                    }

                                    Rectangle {
                                        implicitWidth: copyRow.implicitWidth + 12
                                        implicitHeight: 22
                                        radius: Theme.radiusSm
                                        scale: copyMouse.pressed ? Theme.pressScale : 1.0
                                        color: copyMouse.containsMouse ? Theme.surfaceHover : Theme.surface0
                                        border.width: Theme.borderWidth
                                        border.color: root.copiedFeedback
                                            ? Theme.green
                                            : (copyMouse.containsMouse ? Theme.accent : Theme.glassBorder)

                                        Behavior on scale { Anim { kind: "spatialFast" } }
                                        Behavior on color { CAnim { kind: "effectsFast" } }

                                        RowLayout {
                                            id: copyRow
                                            anchors.centerIn: parent
                                            spacing: 4
                                            Text {
                                                text: root.copiedFeedback ? "󰄬" : "󰆏"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fontSizeXs
                                                color: root.copiedFeedback ? Theme.green : Theme.accent
                                            }
                                            Text {
                                                text: root.copiedFeedback ? "Copied" : "Copy"
                                                font.family: Theme.fontFamilySans
                                                font.pixelSize: Theme.fontSizeXs
                                                color: root.copiedFeedback ? Theme.green : Theme.subtext1
                                            }
                                        }

                                        MouseArea {
                                            id: copyMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.copyCurrentTrack()
                                        }
                                    }

                                    Item { Layout.fillWidth: true }
                                }
                            }
                        }

                        // Interactive Progress / Seek Bar
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: root.formatTime(cardRow.trackPos)
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.subtext0
                            }

                            Item {
                                id: seekBar
                                Layout.fillWidth: true
                                implicitHeight: 18

                                readonly property bool seekable: cardRow.player !== null
                                    && cardRow.player.canSeek
                                    && cardRow.trackLen > 0

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    height: 6
                                    radius: 3
                                    color: Theme.surface1

                                    Rectangle {
                                        width: parent.width * cardRow.progressRatio
                                        height: parent.height
                                        radius: parent.radius
                                        color: Theme.accent
                                    }
                                }

                                Rectangle {
                                    visible: seekBar.seekable
                                    width: 4
                                    height: 13
                                    radius: 2
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: Math.max(0, Math.min(parent.width - width, parent.width * cardRow.progressRatio - width / 2))
                                    color: Theme.text
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    enabled: seekBar.seekable
                                    cursorShape: seekBar.seekable ? Qt.PointingHandCursor : Qt.ArrowCursor

                                    function seekAt(mouseX) {
                                        if (!seekBar.seekable || !cardRow.player)
                                            return;
                                        const ratio = Math.max(0, Math.min(1, mouseX / seekBar.width));
                                        cardRow.player.position = ratio * cardRow.trackLen;
                                        cardRow.player.positionChanged();
                                    }

                                    onPressed: function(mouse) { seekAt(mouse.x); }
                                    onPositionChanged: function(mouse) {
                                        if (pressed)
                                            seekAt(mouse.x);
                                    }
                                }
                            }

                            Text {
                                text: root.formatTime(cardRow.trackLen)
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.subtext0
                            }
                        }

                        // Smart Transport Controls Row (Zero Dead Buttons)
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            // Left Outer Slot: Shuffle OR -10s Seek
                            Rectangle {
                                readonly property bool useShuffle: cardRow.player !== null && cardRow.player.shuffleSupported
                                readonly property bool useSkipBack: !useShuffle && cardRow.player !== null && cardRow.player.canSeek && cardRow.trackLen > 0
                                readonly property bool enabledBtn: useShuffle || useSkipBack
                                readonly property bool activeShuffle: useShuffle && cardRow.player.shuffle

                                implicitWidth: useSkipBack ? 34 : 30
                                implicitHeight: 30
                                radius: Theme.radiusSm
                                opacity: enabledBtn ? 1.0 : 0.3
                                scale: leftSlotMouse.pressed && enabledBtn ? Theme.pressScale : 1.0
                                color: leftSlotMouse.containsMouse && enabledBtn ? Theme.surfaceHover : "transparent"

                                Behavior on scale { Anim { kind: "spatialFast" } }
                                Behavior on color { CAnim { kind: "effectsFast" } }

                                Text {
                                    anchors.centerIn: parent
                                    text: parent.useSkipBack ? "-10" : ""
                                    font.family: Theme.fontFamily
                                    font.pixelSize: parent.useSkipBack ? Theme.fontSizeXs : Theme.fontSizeSm
                                    font.weight: parent.useSkipBack ? Font.Bold : Font.Normal
                                    color: parent.activeShuffle ? Theme.accent : Theme.subtext1
                                }

                                MouseArea {
                                    id: leftSlotMouse
                                    anchors.fill: parent
                                    enabled: parent.enabledBtn
                                    hoverEnabled: true
                                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: {
                                        if (!cardRow.player)
                                            return;
                                        if (parent.useShuffle) {
                                            cardRow.player.shuffle = !cardRow.player.shuffle;
                                        } else if (parent.useSkipBack) {
                                            cardRow.player.position = Math.max(0, cardRow.player.position - 10);
                                            cardRow.player.positionChanged();
                                        }
                                    }
                                }
                            }

                            Item { Layout.fillWidth: true }

                            // Previous
                            Rectangle {
                                readonly property bool enabledBtn: cardRow.player !== null

                                implicitWidth: 36
                                implicitHeight: 36
                                radius: Theme.radiusMd
                                opacity: enabledBtn ? 1.0 : 0.35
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
                                        if (!cardRow.player)
                                            return;
                                        if (cardRow.player.canGoPrevious) {
                                            cardRow.player.previous();
                                        } else if (cardRow.player.canSeek && cardRow.player.position > 3) {
                                            cardRow.player.position = 0;
                                            cardRow.player.positionChanged();
                                        } else {
                                            cardRow.player.previous();
                                        }
                                    }
                                }
                            }

                            // Prominent Electric Blue Play/Pause Pill
                            Rectangle {
                                implicitWidth: 64
                                implicitHeight: 38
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
                                    color: Theme.accentForeground
                                }

                                MouseArea {
                                    id: playMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (!cardRow.player)
                                            return;
                                        if (cardRow.player.canTogglePlaying)
                                            cardRow.player.togglePlaying();
                                        else if (root.isPlaying)
                                            cardRow.player.pause();
                                        else
                                            cardRow.player.play();
                                    }
                                }
                            }

                            // Next
                            Rectangle {
                                readonly property bool enabledBtn: cardRow.player !== null

                                implicitWidth: 36
                                implicitHeight: 36
                                radius: Theme.radiusMd
                                opacity: enabledBtn ? 1.0 : 0.35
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
                                        if (cardRow.player)
                                            cardRow.player.next();
                                    }
                                }
                            }

                            Item { Layout.fillWidth: true }

                            // Right Outer Slot: Loop OR +10s Seek
                            Rectangle {
                                readonly property bool useLoop: cardRow.player !== null && cardRow.player.loopSupported
                                readonly property bool useSkipFwd: !useLoop && cardRow.player !== null && cardRow.player.canSeek && cardRow.trackLen > 0
                                readonly property bool enabledBtn: useLoop || useSkipFwd
                                readonly property int loopVal: useLoop ? cardRow.player.loopState : MprisLoopState.None

                                implicitWidth: useSkipFwd ? 34 : 30
                                implicitHeight: 30
                                radius: Theme.radiusSm
                                opacity: enabledBtn ? 1.0 : 0.3
                                scale: rightSlotMouse.pressed && enabledBtn ? Theme.pressScale : 1.0
                                color: rightSlotMouse.containsMouse && enabledBtn ? Theme.surfaceHover : "transparent"

                                Behavior on scale { Anim { kind: "spatialFast" } }
                                Behavior on color { CAnim { kind: "effectsFast" } }

                                Text {
                                    anchors.centerIn: parent
                                    text: parent.useSkipFwd
                                        ? "+10"
                                        : (parent.loopVal === MprisLoopState.Track ? "󰑘" : "󰑖")
                                    font.family: Theme.fontFamily
                                    font.pixelSize: parent.useSkipFwd ? Theme.fontSizeXs : Theme.fontSizeMd
                                    font.weight: parent.useSkipFwd ? Font.Bold : Font.Normal
                                    color: (parent.useLoop && parent.loopVal !== MprisLoopState.None)
                                        ? Theme.accent
                                        : Theme.subtext1
                                }

                                MouseArea {
                                    id: rightSlotMouse
                                    anchors.fill: parent
                                    enabled: parent.enabledBtn
                                    hoverEnabled: true
                                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: {
                                        if (!cardRow.player)
                                            return;
                                        if (parent.useLoop) {
                                            if (cardRow.player.loopState === MprisLoopState.None)
                                                cardRow.player.loopState = MprisLoopState.Playlist;
                                            else if (cardRow.player.loopState === MprisLoopState.Playlist)
                                                cardRow.player.loopState = MprisLoopState.Track;
                                            else
                                                cardRow.player.loopState = MprisLoopState.None;
                                        } else if (parent.useSkipFwd) {
                                            cardRow.player.position = Math.min(cardRow.trackLen, cardRow.player.position + 10);
                                            cardRow.player.positionChanged();
                                        }
                                    }
                                }
                            }
                        }
                        // Bottom Audio Strip: Mute + Volume Slider + Output Switcher
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 34
                            radius: Theme.radiusMd
                            color: Theme.surface0
                            border.width: Theme.borderWidth
                            border.color: Theme.glassBorder

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 8

                                // Mute toggle button
                                Rectangle {
                                    implicitWidth: 24
                                    implicitHeight: 24
                                    radius: Theme.radiusSm
                                    color: muteMouse.containsMouse ? Theme.surfaceHover : "transparent"

                                    Text {
                                        anchors.centerIn: parent
                                        text: root.audioIcon
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeMd
                                        color: root.audioMuted ? Theme.red : Theme.accent
                                    }

                                    MouseArea {
                                        id: muteMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (root.audioSink && root.audioSink.audio)
                                                root.audioSink.audio.muted = !root.audioSink.audio.muted;
                                        }
                                    }
                                }

                                // Interactive Volume Slider (drag + wheel)
                                Item {
                                    id: volSlider
                                    Layout.fillWidth: true
                                    implicitHeight: 20

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        height: 5
                                        radius: 2.5
                                        color: Theme.surface2

                                        Rectangle {
                                            width: parent.width * (root.audioMuted ? 0 : root.audioVolume)
                                            height: parent.height
                                            radius: parent.radius
                                            color: root.audioMuted ? Theme.overlay0 : Theme.accent
                                        }
                                    }

                                    Rectangle {
                                        width: 10
                                        height: 10
                                        radius: 5
                                        anchors.verticalCenter: parent.verticalCenter
                                        x: Math.max(0, Math.min(parent.width - width, parent.width * (root.audioMuted ? 0 : root.audioVolume) - width / 2))
                                        color: Theme.text
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor

                                        function setVolAt(mx) {
                                            if (!root.audioSink || !root.audioSink.audio)
                                                return;
                                            const ratio = Math.max(0, Math.min(1, mx / volSlider.width));
                                            root.audioSink.audio.volume = ratio;
                                            if (ratio > 0 && root.audioSink.audio.muted)
                                                root.audioSink.audio.muted = false;
                                        }

                                        onPressed: function(mouse) { setVolAt(mouse.x); }
                                        onPositionChanged: function(mouse) {
                                            if (pressed)
                                                setVolAt(mouse.x);
                                        }
                                        onWheel: function(wheel) {
                                            if (!root.audioSink || !root.audioSink.audio)
                                                return;
                                            const delta = wheel.angleDelta.y > 0 ? 0.05 : -0.05;
                                            const next = Math.max(0, Math.min(1, root.audioVolume + delta));
                                            root.audioSink.audio.volume = next;
                                            if (delta > 0 && root.audioSink.audio.muted)
                                                root.audioSink.audio.muted = false;
                                        }
                                    }
                                }

                                // Volume %
                                Text {
                                    Layout.preferredWidth: 32
                                    horizontalAlignment: Text.AlignRight
                                    text: root.audioMuted ? "Mute" : (root.audioVolumePct + "%")
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeXs
                                    color: root.audioMuted ? Theme.red : Theme.subtext1
                                }

                                // Output device switcher pill
                                Rectangle {
                                    Layout.maximumWidth: 126
                                    implicitWidth: Math.min(126, sinkRow.implicitWidth + 14)
                                    implicitHeight: 24
                                    radius: Theme.radiusSm
                                    scale: sinkMouse.pressed ? Theme.pressScale : 1.0
                                    color: sinkMouse.containsMouse ? Theme.surfaceHover : Theme.surface1
                                    border.width: Theme.borderWidth
                                    border.color: sinkMouse.containsMouse ? Theme.accent : Theme.glassBorder

                                    Behavior on scale { Anim { kind: "spatialFast" } }
                                    Behavior on color { CAnim { kind: "effectsFast" } }

                                    RowLayout {
                                        id: sinkRow
                                        anchors.fill: parent
                                        anchors.leftMargin: 6
                                        anchors.rightMargin: 6
                                        spacing: 4

                                        Text {
                                            text: "󰓃"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fontSizeXs
                                            color: Theme.accent
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: root.audioSinkName
                                            elide: Text.ElideRight
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: Theme.fontSizeXs
                                            color: Theme.text
                                        }
                                    }

                                    MouseArea {
                                        id: sinkMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                                        onClicked: function(mouse) {
                                            if (mouse.button === Qt.RightButton)
                                                root.cycleAudioSink();
                                            else
                                                Quickshell.execDetached(["ags", "toggle", "audio-menu"]);
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Vertical Divider
                    Rectangle {
                        Layout.fillHeight: true
                        implicitWidth: 1
                        color: Theme.glassBorder
                    }

                    // ---------------------------------------------------------
                    // Right Side Panel: Players & Recent Tracks (~168px)
                    // ---------------------------------------------------------
                    ColumnLayout {
                        Layout.preferredWidth: 168
                        Layout.fillHeight: true
                        spacing: 6

                        Text {
                            text: "Players"
                            font.family: Theme.fontFamilySans
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: Font.Bold
                            color: Theme.subtext0
                        }

                        Flow {
                            Layout.fillWidth: true
                            spacing: 4

                            Repeater {
                                model: root.availablePlayers

                                delegate: Rectangle {
                                    id: playerChip
                                    required property var modelData

                                    readonly property bool isCurrent: modelData === root.activePlayer

                                    implicitWidth: chipLabel.implicitWidth + 12
                                    implicitHeight: 20
                                    radius: Theme.radiusPill
                                    scale: playerChipMouse.pressed ? Theme.pressScale : 1.0
                                    color: isCurrent
                                        ? Theme.accentActive
                                        : (playerChipMouse.containsMouse ? Theme.surfaceHover : Theme.surface0)
                                    border.width: Theme.borderWidth
                                    border.color: isCurrent ? Theme.accent : Theme.glassBorder

                                    Behavior on scale { Anim { kind: "spatialFast" } }
                                    Behavior on color { CAnim { kind: "effectsFast" } }

                                    Text {
                                        id: chipLabel
                                        anchors.centerIn: parent
                                        text: (playerChip.modelData && playerChip.modelData.identity)
                                            ? playerChip.modelData.identity
                                            : "Player"
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: playerChip.isCurrent ? Font.DemiBold : Font.Normal
                                        color: playerChip.isCurrent ? Theme.accentForeground : Theme.subtext1
                                    }

                                    MouseArea {
                                        id: playerChipMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (playerChip.modelData && playerChip.modelData.identity)
                                                root.selectedPlayerIdentity = playerChip.modelData.identity;
                                        }
                                    }
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 1
                            color: Theme.surface1
                        }

                        Text {
                            text: "Recent"
                            font.family: Theme.fontFamilySans
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: Font.Bold
                            color: Theme.subtext0
                        }

                        ListView {
                            id: historyList
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            spacing: 4
                            model: root.trackHistory

                            delegate: RowLayout {
                                id: histRow
                                required property var modelData
                                required property int index

                                readonly property bool isCurrent: index === 0
                                    && modelData.title === root.currentTrackTitle

                                width: historyList.width
                                spacing: 6

                                Rectangle {
                                    implicitWidth: 5
                                    implicitHeight: 5
                                    radius: 2.5
                                    Layout.alignment: Qt.AlignVCenter
                                    color: histRow.isCurrent ? Theme.accent : Theme.surface2
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0

                                    Text {
                                        Layout.fillWidth: true
                                        text: histRow.modelData.title
                                        elide: Text.ElideRight
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: histRow.isCurrent ? Font.DemiBold : Font.Normal
                                        color: histRow.isCurrent ? Theme.text : Theme.subtext0
                                    }

                                    Text {
                                        visible: histRow.modelData.artist.length > 0
                                        Layout.fillWidth: true
                                        text: histRow.modelData.artist
                                        elide: Text.ElideRight
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: 9
                                        color: Theme.overlay1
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
