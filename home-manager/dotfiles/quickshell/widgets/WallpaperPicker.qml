pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import ".."

PanelWindow {
    id: root

    property bool isOpen: false
    property var wallpapers: []
    property string currentWallpaper: ""
    property string themeMode: "static"
    property string scheme: "scheme-tonal-spot"
    property string transitionOrigin: "cursor"
    property bool autoRotate: false
    property string interval: "30m"

    readonly property string homeDir: Quickshell.env("HOME") || ""
    readonly property string applyScript: homeDir !== "" ? (homeDir + "/.config/hypr/scripts/diy-theme-apply.sh") : ""
    readonly property string stateFilePath: homeDir !== "" ? (homeDir + "/.cache/diy-theme/state.json") : ""
    readonly property string wallpaperDir: homeDir !== "" ? (homeDir + "/Pictures/Wallpapers") : ""

    readonly property var schemeOptions: [
        { id: "scheme-tonal-spot", label: "Tonal" },
        { id: "scheme-fidelity",   label: "Fidelity" },
        { id: "scheme-vibrant",    label: "Vibrant" }
    ]

    readonly property var intervalOptions: [
        { id: "30s", label: "30s" },
        { id: "1m",  label: "1m" },
        { id: "15m", label: "15m" },
        { id: "30m", label: "30m" },
        { id: "1h",  label: "1h" },
        { id: "3h",  label: "3h" }
    ]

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
        refreshWallpapers();
        stateWatcher.reload();
        isOpen = true;
    }

    function close(): void {
        isOpen = false;
    }

    function toggle(): void {
        if (isOpen)
            close();
        else
            open();
    }

    function refreshWallpapers(): void {
        if (wallpaperDir === "" || listProc.running)
            return;
        listProc.running = true;
    }

    function runApply(args): void {
        if (applyScript === "")
            return;
        Quickshell.execDetached([applyScript].concat(args));
    }

    function applyStateText(raw): void {
        if (!raw || raw.trim() === "")
            return;
        try {
            const s = JSON.parse(raw);
            if (!s || typeof s !== "object")
                return;
            if (s.wallpaper !== undefined) currentWallpaper = String(s.wallpaper);
            if (s.mode !== undefined) themeMode = String(s.mode);
            if (s.scheme !== undefined) scheme = String(s.scheme);
            if (s.transitionOrigin !== undefined && String(s.transitionOrigin) !== "")
                transitionOrigin = String(s.transitionOrigin);
            if (s.autoRotate !== undefined) autoRotate = !!s.autoRotate;
            if (s.interval !== undefined && String(s.interval) !== "") {
                interval = String(s.interval);
            } else if (s.intervalMin !== undefined) {
                const m = Number(s.intervalMin);
                if (m === 0.5) interval = "30s";
                else if (m === 1) interval = "1m";
                else if (m === 15) interval = "15m";
                else if (m === 60) interval = "1h";
                else if (m === 180) interval = "3h";
                else interval = "30m";
            }
        } catch (e) {
            // Ignore partial writes
        }
    }

    screen: focusedScreen
    visible: isOpen || pickerLoader.active
    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    WlrLayershell.namespace: "quickshell-wallpaper"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: isOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    FileView {
        id: stateWatcher
        path: root.stateFilePath
        watchChanges: root.stateFilePath !== ""
        onFileChanged: reload()
        onLoaded: root.applyStateText(text())
    }

    Process {
        id: listProc
        command: [
            "sh",
            "-c",
            "dir=\"$1\"; [ -d \"$dir\" ] && find \"$dir\" -maxdepth 1 -type f \\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' -o -iname '*.gif' \\) | LC_ALL=C sort",
            "--",
            root.wallpaperDir
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n").map(l => l.trim()).filter(l => l.length > 0);
                root.wallpapers = lines;
            }
        }
    }

    LazyTransitionLoader {
        id: pickerLoader
        anchors.fill: parent
        shouldBeActive: root.isOpen

        sourceComponent: Component {
            Item {
                id: overlayRoot
                anchors.fill: parent
                focus: true

                Component.onCompleted: forceActiveFocus()

                Keys.onEscapePressed: root.close()

                Rectangle {
                    anchors.fill: parent
                    color: Qt.rgba(0, 0, 0, 0.42)

                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.close()
                    }
                }

                Rectangle {
                    id: card
                    anchors.centerIn: parent
                    width: Math.min(parent.width - 64, 920)
                    height: Math.min(parent.height - 96, 620)
                    radius: Theme.radiusLg
                    color: Theme.baseTranslucent
                    border.width: Theme.borderWidth
                    border.color: Theme.glassBorder
                    clip: true

                    scale: root.isOpen ? 1.0 : 0.94
                    Behavior on scale {
                        Anim { kind: "spatial" }
                    }

                    // Absorb clicks inside the card
                    MouseArea {
                        anchors.fill: parent
                        onClicked: {}
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: Theme.spaceLg
                        spacing: Theme.spaceMd

                        // Header bar
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Theme.spaceSm

                            Text {
                                text: "󰸉  Wallpaper & Theme"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeLg
                                font.weight: Font.DemiBold
                                color: Theme.text
                            }

                            Text {
                                text: "(" + root.wallpapers.length + ")"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSm
                                color: Theme.subtext0
                            }

                            Item { Layout.fillWidth: true }

                            // Origin: Cursor / Random toggle
                            Rectangle {
                                implicitWidth: origRow.implicitWidth + 14
                                implicitHeight: 30
                                radius: Theme.radiusMd
                                color: origMouse.containsMouse ? Theme.surfaceHover : Theme.surface0
                                border.width: Theme.borderWidth
                                border.color: origMouse.containsMouse ? Theme.accent : Theme.borderColor

                                Behavior on color { CAnim { kind: "effectsFast" } }

                                RowLayout {
                                    id: origRow
                                    anchors.centerIn: parent
                                    spacing: 4
                                    Text {
                                        text: root.transitionOrigin === "cursor" ? "󰇀" : ""
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSm
                                        color: Theme.accent
                                    }
                                    Text {
                                        text: root.transitionOrigin === "cursor" ? "Origin: Cursor" : "Origin: Random"
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: Theme.fontSizeSm
                                        color: Theme.text
                                    }
                                }

                                MouseArea {
                                    id: origMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.runApply(["--transition-origin", root.transitionOrigin === "cursor" ? "random" : "cursor"])
                                }
                            }

                            // Dynamic / Static toggle
                            Rectangle {
                                implicitWidth: modeRow.implicitWidth + 8
                                implicitHeight: 30
                                radius: Theme.radiusMd
                                color: Theme.surface0
                                border.width: Theme.borderWidth
                                border.color: Theme.borderColor

                                RowLayout {
                                    id: modeRow
                                    anchors.centerIn: parent
                                    spacing: 4

                                    Repeater {
                                        model: [
                                            { id: "dynamic", label: "Dynamic" },
                                            { id: "static",  label: "Static" }
                                        ]

                                        delegate: Rectangle {
                                            id: modeChip
                                            required property var modelData
                                            readonly property bool active: root.themeMode === modelData.id

                                            implicitWidth: modeLbl.implicitWidth + 16
                                            implicitHeight: 24
                                            radius: Theme.radiusSm
                                            color: active ? Theme.accentActive : "transparent"

                                            Behavior on color { CAnim { kind: "effectsFast" } }

                                            Text {
                                                id: modeLbl
                                                anchors.centerIn: parent
                                                text: modeChip.modelData.label
                                                font.family: Theme.fontFamilySans
                                                font.pixelSize: Theme.fontSizeSm
                                                font.weight: modeChip.active ? Font.DemiBold : Font.Normal
                                                color: modeChip.active ? Theme.accentForeground : Theme.subtext1
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: root.runApply(["--mode", modeChip.modelData.id])
                                            }
                                        }
                                    }
                                }
                            }

                            // Next random button
                            Rectangle {
                                implicitWidth: nextRow.implicitWidth + 16
                                implicitHeight: 30
                                radius: Theme.radiusMd
                                color: nextMouse.containsMouse ? Theme.surfaceHover : Theme.surface0
                                border.width: Theme.borderWidth
                                border.color: nextMouse.containsMouse ? Theme.accent : Theme.borderColor

                                Behavior on color { CAnim { kind: "effectsFast" } }

                                RowLayout {
                                    id: nextRow
                                    anchors.centerIn: parent
                                    spacing: 4
                                    Text {
                                        text: ""
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSm
                                        color: Theme.accent
                                    }
                                    Text {
                                        text: "Next"
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: Theme.fontSizeSm
                                        color: Theme.text
                                    }
                                }

                                MouseArea {
                                    id: nextMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.runApply(["--next"])
                                }
                            }

                            // Close button
                            Rectangle {
                                implicitWidth: 30
                                implicitHeight: 30
                                radius: Theme.radiusMd
                                color: closeMouse.containsMouse ? Theme.surfaceHover : Theme.surface0
                                border.width: Theme.borderWidth
                                border.color: Theme.borderColor

                                Text {
                                    anchors.centerIn: parent
                                    text: "✕"
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeSm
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

                        // Controls bar: Scheme + Auto-Rotate + Interval
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Theme.spaceMd

                            Text {
                                text: "Scheme:"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeSm
                                color: Theme.subtext0
                            }

                            RowLayout {
                                spacing: 4
                                Repeater {
                                    model: root.schemeOptions
                                    delegate: Rectangle {
                                        id: schemeBtn
                                        required property var modelData
                                        readonly property bool active: root.scheme === modelData.id

                                        implicitWidth: schemeLbl.implicitWidth + 14
                                        implicitHeight: 26
                                        radius: Theme.radiusSm
                                        color: active ? Theme.accent : (schemeMouse.containsMouse ? Theme.surfaceHover : Theme.surface0)
                                        border.width: Theme.borderWidth
                                        border.color: active ? Theme.accent : Theme.borderColor

                                        Behavior on color { CAnim { kind: "effectsFast" } }

                                        Text {
                                            id: schemeLbl
                                            anchors.centerIn: parent
                                            text: schemeBtn.modelData.label
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: Theme.fontSizeSm
                                            font.weight: schemeBtn.active ? Font.DemiBold : Font.Normal
                                            color: schemeBtn.active ? Theme.accentForeground : Theme.text
                                        }

                                        MouseArea {
                                            id: schemeMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.runApply(["--scheme", schemeBtn.modelData.id])
                                        }
                                    }
                                }
                            }

                            Item { Layout.fillWidth: true }

                            // Auto-rotate toggle
                            Rectangle {
                                implicitWidth: rotateRow.implicitWidth + 14
                                implicitHeight: 26
                                radius: Theme.radiusSm
                                color: root.autoRotate ? Theme.accentActive : (rotMouse.containsMouse ? Theme.surfaceHover : Theme.surface0)
                                border.width: Theme.borderWidth
                                border.color: root.autoRotate ? Theme.accent : Theme.borderColor

                                Behavior on color { CAnim { kind: "effectsFast" } }

                                RowLayout {
                                    id: rotateRow
                                    anchors.centerIn: parent
                                    spacing: 4
                                    Text {
                                        text: "󰑐"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSm
                                        color: root.autoRotate ? Theme.accentForeground : Theme.accent
                                    }
                                    Text {
                                        text: "Auto-Rotate"
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: Theme.fontSizeSm
                                        font.weight: root.autoRotate ? Font.DemiBold : Font.Normal
                                        color: root.autoRotate ? Theme.accentForeground : Theme.text
                                    }
                                }

                                MouseArea {
                                    id: rotMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.runApply(["--auto-rotate", root.autoRotate ? "off" : "on"])
                                }
                            }

                            // Interval chips
                            RowLayout {
                                spacing: 4
                                Repeater {
                                    model: root.intervalOptions
                                    delegate: Rectangle {
                                        id: ivBtn
                                        required property var modelData
                                        readonly property bool active: root.interval === modelData.id

                                        implicitWidth: ivLbl.implicitWidth + 12
                                        implicitHeight: 26
                                        radius: Theme.radiusSm
                                        color: active ? Theme.surface1 : "transparent"
                                        border.width: Theme.borderWidth
                                        border.color: active ? Theme.accent : Theme.borderColor

                                        Text {
                                            id: ivLbl
                                            anchors.centerIn: parent
                                            text: ivBtn.modelData.label
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fontSizeXs
                                            color: ivBtn.active ? Theme.accent : Theme.subtext0
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.runApply(["--interval", ivBtn.modelData.id])
                                        }
                                    }
                                }
                            }
                        }

                        // Wallpaper grid
                        GridView {
                            id: grid
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            cellWidth: Math.floor(width / 4)
                            cellHeight: 148
                            model: root.wallpapers

                            delegate: Item {
                                id: cell
                                required property string modelData
                                readonly property bool isSelected: root.currentWallpaper === modelData
                                readonly property bool hovered: tileMouse.containsMouse

                                width: grid.cellWidth
                                height: grid.cellHeight

                                Rectangle {
                                    anchors.fill: parent
                                    anchors.margins: 6
                                    radius: Theme.radiusMd
                                    color: Theme.mantle
                                    border.width: cell.isSelected ? 2 : Theme.borderWidth
                                    border.color: cell.isSelected ? Theme.accent : (cell.hovered ? Theme.accentActive : Theme.borderColor)
                                    clip: true

                                    scale: tileMouse.pressed ? Theme.pressScale : (cell.hovered ? 1.02 : 1.0)
                                    Behavior on scale { Anim { kind: "spatialFast" } }
                                    Behavior on border.color { CAnim { kind: "effectsFast" } }

                                    Image {
                                        anchors.fill: parent
                                        source: "file://" + cell.modelData
                                        asynchronous: true
                                        cache: true
                                        sourceSize: Qt.size(320, 180)
                                        fillMode: Image.PreserveAspectCrop
                                    }

                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.bottom: parent.bottom
                                        height: 26
                                        color: Qt.rgba(0, 0, 0, 0.58)

                                        Text {
                                            anchors.fill: parent
                                            anchors.leftMargin: 8
                                            anchors.rightMargin: 8
                                            verticalAlignment: Text.AlignVCenter
                                            elide: Text.ElideMiddle
                                            text: cell.modelData.split("/").pop()
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: Theme.fontSizeXs
                                            color: cell.isSelected ? Theme.accent : Theme.text
                                        }
                                    }

                                    MouseArea {
                                        id: tileMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.runApply(["--wallpaper", cell.modelData])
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
