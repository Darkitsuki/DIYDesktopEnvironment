pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import ".."

PanelWindow {
    id: root

    property bool isOpen: false
    property bool forceHideNow: false
    property int selectedIndex: 0
    property int hoveredIndex: -1
    property string pendingMode: ""
    property bool userNavigated: false
    property string openIntent: ""
    property bool fullArmed: false

    readonly property string homeDir: Quickshell.env("HOME") || ""
    readonly property string stateFilePath: root.homeDir !== "" ? (root.homeDir + "/.local/state/quickshell-snipping-mode.txt") : ""

    readonly property var modes: [
        { id: "region", icon: "󰆞" },
        { id: "window", icon: "󰖯" },
        { id: "screen", icon: "󰍹" },
        { id: "full",   icon: "󰍺" }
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

    Component.onCompleted: loadLastMode()

    function indexForModeId(modeId) {
        for (let i = 0; i < root.modes.length; i++) {
            if (root.modes[i].id === modeId)
                return i;
        }
        return 0;
    }

    function loadLastMode() {
        if (!loadModeProc.running)
            loadModeProc.running = true;
    }

    function launchScreenshot(modeId) {
        if (!modeId)
            return;
        if (root.homeDir !== "") {
            Quickshell.execDetached([root.homeDir + "/.local/bin/hypr-screenshot", modeId]);
        } else {
            Quickshell.execDetached([
                "sh",
                "-c",
                "exec \"$HOME/.local/bin/hypr-screenshot\" \"$1\"",
                "--",
                modeId
            ]);
        }
    }

    function showSelector(fullClickCaptures) {
        root.fullArmed = fullClickCaptures;
        root.hoveredIndex = -1;
        root.pendingMode = "";
        root.forceHideNow = false;
        root.isOpen = true;
        keyScope.forceActiveFocus();
        focusTimer.restart();
    }

    function openOverlay() {
        captureTimer.stop();
        root.userNavigated = false;
        root.hoveredIndex = -1;
        root.pendingMode = "";
        root.fullArmed = false;
        root.forceHideNow = true;
        root.isOpen = false;
        root.openIntent = "auto";
        loadLastMode();
    }

    function openMenu() {
        captureTimer.stop();
        root.userNavigated = false;
        root.openIntent = "menu";
        showSelector(false);
        loadLastMode();
    }

    function closeOverlay() {
        captureTimer.stop();
        root.openIntent = "";
        root.fullArmed = false;
        root.pendingMode = "";
        root.isOpen = false;
        root.hoveredIndex = -1;
    }

    function toggleOverlay() {
        if (root.isOpen)
            closeOverlay();
        else
            openOverlay();
    }

    function triggerMode(index) {
        if (root.pendingMode !== "")
            return;
        if (index < 0 || index >= root.modes.length)
            return;
        const modeObj = root.modes[index];
        root.selectedIndex = index;
        root.hoveredIndex = -1;
        root.openIntent = "";
        root.fullArmed = false;
        root.pendingMode = modeObj.id;

        saveModeProc.command = [
            "sh",
            "-c",
            "state_file=\"${2:-$HOME/.local/state/quickshell-snipping-mode.txt}\"; mkdir -p \"$(dirname \"$state_file\")\" && printf '%s\\n' \"$1\" > \"$state_file\"",
            "--",
            modeObj.id,
            root.stateFilePath
        ];
        saveModeProc.running = true;

        // Unmap overlay immediately so it never appears in frozen frames or screenshots.
        root.forceHideNow = true;
        root.isOpen = false;
        captureTimer.restart();
    }

    onVisibleChanged: {
        if (visible && root.isOpen)
            focusTimer.restart();
    }

    Process {
        id: loadModeProc
        command: [
            "sh",
            "-c",
            "cat \"${1:-$HOME/.local/state/quickshell-snipping-mode.txt}\" 2>/dev/null || echo region",
            "--",
            root.stateFilePath
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = text.trim();
                const idx = root.indexForModeId(raw);
                const modeId = root.modes[idx].id;
                const intent = root.openIntent;
                root.openIntent = "";

                if (intent === "auto") {
                    root.selectedIndex = idx;
                    if (modeId === "region" || modeId === "window" || modeId === "screen") {
                        root.fullArmed = false;
                        root.forceHideNow = true;
                        root.isOpen = false;
                        root.launchScreenshot(modeId);
                    } else {
                        root.showSelector(true);
                    }
                    return;
                }

                if (!root.userNavigated && root.pendingMode === "")
                    root.selectedIndex = idx;
            }
        }
    }

    Process {
        id: saveModeProc
    }

    Timer {
        id: focusTimer
        interval: 16
        repeat: false
        onTriggered: {
            if (root.isOpen)
                keyScope.forceActiveFocus();
        }
    }

    Timer {
        id: captureTimer
        interval: 105
        repeat: false
        onTriggered: {
            if (!root.pendingMode)
                return;
            const modeToRun = root.pendingMode;
            root.pendingMode = "";
            root.launchScreenshot(modeToRun);
        }
    }

    visible: !root.forceHideNow && root.isOpen
    color: "transparent"
    screen: root.focusedScreen

    WlrLayershell.namespace: "quickshell-snipping"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.isOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    WlrLayershell.exclusionMode: ExclusionMode.Ignore

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: true

        Keys.onEscapePressed: function(event) {
            event.accepted = true;
            root.closeOverlay();
        }

        Keys.onLeftPressed: function(event) {
            event.accepted = true;
            root.userNavigated = true;
            root.selectedIndex = (root.selectedIndex + root.modes.length - 1) % root.modes.length;
        }

        Keys.onBacktabPressed: function(event) {
            event.accepted = true;
            root.userNavigated = true;
            root.selectedIndex = (root.selectedIndex + root.modes.length - 1) % root.modes.length;
        }

        Keys.onRightPressed: function(event) {
            event.accepted = true;
            root.userNavigated = true;
            root.selectedIndex = (root.selectedIndex + 1) % root.modes.length;
        }

        Keys.onTabPressed: function(event) {
            event.accepted = true;
            root.userNavigated = true;
            root.selectedIndex = (root.selectedIndex + 1) % root.modes.length;
        }

        Keys.onReturnPressed: function(event) {
            event.accepted = true;
            root.triggerMode(root.selectedIndex);
        }

        Keys.onEnterPressed: function(event) {
            event.accepted = true;
            root.triggerMode(root.selectedIndex);
        }

        Keys.onSpacePressed: function(event) {
            event.accepted = true;
            root.triggerMode(root.selectedIndex);
        }

        Keys.onPressed: function(event) {
            if (event.key === Qt.Key_H) {
                event.accepted = true;
                root.userNavigated = true;
                root.selectedIndex = (root.selectedIndex + root.modes.length - 1) % root.modes.length;
            } else if (event.key === Qt.Key_L) {
                event.accepted = true;
                root.userNavigated = true;
                root.selectedIndex = (root.selectedIndex + 1) % root.modes.length;
            } else if (event.key === Qt.Key_1) {
                event.accepted = true;
                root.triggerMode(0);
            } else if (event.key === Qt.Key_2) {
                event.accepted = true;
                root.triggerMode(1);
            } else if (event.key === Qt.Key_3) {
                event.accepted = true;
                root.triggerMode(2);
            } else if (event.key === Qt.Key_4) {
                event.accepted = true;
                root.triggerMode(3);
            }
        }

        // In full-screen capture mode, left-click anywhere outside the pill triggers full capture;
        // in menu mode (or right/middle click), clicking outside dismisses cleanly.
        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            cursorShape: root.fullArmed ? Qt.CrossCursor : Qt.ArrowCursor
            onClicked: function(mouse) {
                if (root.fullArmed && mouse.button === Qt.LeftButton)
                    root.triggerMode(root.indexForModeId("full"));
                else
                    root.closeOverlay();
            }
        }

        Rectangle {
            id: pillCard
            anchors.top: parent.top
            anchors.topMargin: 56
            anchors.horizontalCenter: parent.horizontalCenter
            implicitWidth: pillRow.implicitWidth + 12
            implicitHeight: pillRow.implicitHeight + 12
            radius: Theme.radiusLg
            color: Theme.baseTranslucent
            border.width: Theme.borderWidth
            border.color: Theme.surface1

            // Absorb clicks on inner padding so they do not hit the backdrop.
            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            }

            Row {
                id: pillRow
                anchors.centerIn: parent
                spacing: 6

                Repeater {
                    model: root.modes

                    delegate: Rectangle {
                        id: modeButton
                        required property var modelData
                        required property int index

                        readonly property bool isActive: index === root.selectedIndex
                        readonly property bool isHovered: modeMouse.containsMouse

                        width: 42
                        height: 42
                        radius: 11
                        color: isHovered ? Theme.surface0 : (isActive ? "#26288cff" : "transparent")
                        border.width: Theme.borderWidth
                        border.color: isActive ? Theme.accent : (isHovered ? Theme.surface2 : "transparent")

                        Behavior on color {
                            ColorAnimation { duration: 110 }
                        }

                        Behavior on border.color {
                            ColorAnimation { duration: 110 }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: modeButton.modelData.icon
                            font.family: Theme.fontFamily
                            font.pixelSize: 18
                            color: (modeButton.isHovered || modeButton.isActive) ? Theme.accent : Theme.text
                        }

                        MouseArea {
                            id: modeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton
                            cursorShape: Qt.PointingHandCursor

                            onEntered: root.hoveredIndex = modeButton.index
                            onExited: {
                                if (root.hoveredIndex === modeButton.index)
                                    root.hoveredIndex = -1;
                            }
                            onClicked: root.triggerMode(modeButton.index)
                        }
                    }
                }
            }
        }
    }
}
