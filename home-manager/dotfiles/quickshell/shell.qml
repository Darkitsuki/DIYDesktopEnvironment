//@ pragma UseQApplication
//@ pragma DefaultEnv QSG_RENDER_LOOP=threaded
//@ pragma DefaultEnv QS_DROP_EXPENSIVE_FONTS=1
//@ pragma DefaultEnv QT_QUICK_FLICKABLE_WHEEL_DECELERATION=3500
pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import QtQuick
import "services"
import "widgets"
import "widgets/controlcenter"
import "widgets/popups"

ShellRoot {
    id: root

    Component.onCompleted: StateOverrides.applyAllOnStartup()

    Binding {
        target: Theme
        property: "surfaceOpacity"
        value: ShellConfig.surfaceOpacity
    }

    Variants {
        model: Quickshell.screens

        BarWindow {}
    }

    Variants {
        id: rightEdgeVariants
        model: Quickshell.screens

        RightEdgeRail {}
    }

    Variants {
        id: bottomEdgeVariants
        model: Quickshell.screens

        BottomEdgeDock {}
    }

    LauncherPopup {
        id: launcherPopup
        onIsOpenChanged: {
            if (isOpen && clipboardPopup.isOpen)
                clipboardPopup.close();
        }
        onOpenClipboardRequested: clipboardPopup.openTab("clipboard")
    }

    ClipboardPopup {
        id: clipboardPopup
        onIsOpenChanged: {
            if (isOpen && launcherPopup.isOpen)
                launcherPopup.close();
        }
    }

    function closeAllOverlays(exceptName): void {
        if (exceptName !== "quickSettings" && quickSettingsPopup.isOpen)
            quickSettingsPopup.close();
        if (exceptName !== "audioMenu" && audioMenuPopup.isOpen)
            audioMenuPopup.close();
        if (exceptName !== "powerMenu" && powerMenuPopup.isOpen)
            powerMenuPopup.close();
    }

    WallpaperPicker {
        id: wallpaperPicker
    }

    ControlCenterWindow {
        id: controlCenter
    }

    QuickSettingsPopup {
        id: quickSettingsPopup
        onIsOpenChanged: {
            if (isOpen)
                root.closeAllOverlays("quickSettings");
        }
        onOpenControlCenterRequested: function(tab) {
            controlCenter.open(tab);
        }
        onOpenPowerMenuRequested: powerMenuPopup.open()
    }

    AudioMenuPopup {
        id: audioMenuPopup
        onIsOpenChanged: {
            if (isOpen)
                root.closeAllOverlays("audioMenu");
        }
        onOpenControlCenterRequested: function(tab) {
            controlCenter.open(tab);
        }
    }

    PowerMenuPopup {
        id: powerMenuPopup
        onIsOpenChanged: {
            if (isOpen)
                root.closeAllOverlays("powerMenu");
        }
    }

    OsdOverlay {
        id: osdOverlay
    }

    PerfOverlay {
        id: perfOverlay
    }

    Item {
        id: snippingController

        property bool isOpen: false
        property bool isOpening: false
        property bool isPreCapturing: false
        property bool forceHideNow: true
        property bool freezeActive: false
        property string activeMode: "region"
        property string focusedMonitorName: ""
        property var monitorList: []
        property var windowList: []
        property string pendingSubcommand: ""
        property string pendingArg: ""
        property bool userSwitchedMode: false
        property real initialCursorX: -1
        property real initialCursorY: -1

        readonly property string homeDir: Quickshell.env("HOME") || ""
        readonly property string stateFilePath: homeDir !== "" ? (homeDir + "/.local/state/quickshell-snipping-mode.txt") : ""

        readonly property var modes: [
            { id: "region", icon: "󰆞" },
            { id: "window", icon: "󰖯" },
            { id: "screen", icon: "󰍹" },
            { id: "full",   icon: "󰍺" }
        ]

        Component.onCompleted: loadSavedMode()

        function normalizeModeId(modeId) {
            for (let i = 0; i < modes.length; i++) {
                if (modes[i].id === modeId)
                    return modeId;
            }
            return "region";
        }

        function indexForModeId(modeId) {
            for (let i = 0; i < modes.length; i++) {
                if (modes[i].id === modeId)
                    return i;
            }
            return 0;
        }

        function loadSavedMode() {
            if (!loadModeProc.running)
                loadModeProc.running = true;
        }

        function saveMode(modeId) {
            saveModeProc.command = [
                "sh",
                "-c",
                "state_file=\"${2:-$HOME/.local/state/quickshell-snipping-mode.txt}\"; mkdir -p \"$(dirname \"$state_file\")\" && printf '%s\\n' \"$1\" > \"$state_file\"",
                "--",
                modeId,
                stateFilePath
            ];
            saveModeProc.running = true;
        }

        function setMode(modeId) {
            const valid = normalizeModeId(modeId);
            userSwitchedMode = true;
            activeMode = valid;
            saveMode(valid);
        }

        function stepMode(delta) {
            const cur = indexForModeId(activeMode);
            const next = (cur + delta + modes.length) % modes.length;
            setMode(modes[next].id);
        }

        function setCursorCaptureSafe(hide) {
            Quickshell.execDetached([
                "hyprctl",
                "eval",
                hide
                    ? "hl.config({ cursor = { invisible = true, no_hardware_cursors = 0 } })"
                    : "hl.config({ cursor = { invisible = false, no_hardware_cursors = 2 } })"
            ]);
        }

        function startFreeze() {
            freezeActive = false;
            freezeSnapProc.running = true;
        }

        function stopFreeze() {
            Quickshell.execDetached([
                "sh",
                "-c",
                "pkill -x hyprpicker 2>/dev/null || true; rm -f \"${XDG_RUNTIME_DIR:-/tmp}/qs-snipping-freeze.ppm\"; hyprctl eval \"hl.config({ cursor = { invisible = false, no_hardware_cursors = 2 } })\" >/dev/null 2>&1 || true"
            ]);
            freezeActive = false;
        }

        function openOverlay() {
            if (isOpening || freezeSnapProc.running)
                return;
            captureTimer.stop();
            mapAfterFreezeTimer.stop();
            userSwitchedMode = false;
            pendingSubcommand = "";
            pendingArg = "";
            initialCursorX = -1;
            initialCursorY = -1;
            isOpen = false;
            isOpening = true;
            // Keep 100% transparent BlankCursor pass mapped throughout freezeSnapProc so focus never bounces before grim -t ppm.
            isPreCapturing = true;
            forceHideNow = false;

            const mon = Hyprland.focusedMonitor;
            focusedMonitorName = mon ? mon.name : "";

            loadSavedMode();
            if (!monitorsProc.running)
                monitorsProc.running = true;
            if (!clientsProc.running)
                clientsProc.running = true;
            if (!cursorPosProc.running)
                cursorPosProc.running = true;

            startFreeze();
        }

        function closeOverlay() {
            isOpening = false;
            isPreCapturing = false;
            mapAfterFreezeTimer.stop();
            captureTimer.stop();
            pendingSubcommand = "";
            pendingArg = "";
            isOpen = false;
            forceHideNow = true;
            stopFreeze();
        }

        function toggleOverlay() {
            if (isOpen || isOpening || isPreCapturing || freezeSnapProc.running || mapAfterFreezeTimer.running)
                closeOverlay();
            else
                openOverlay();
        }

        function triggerCapture(subcommand, arg) {
            if (pendingSubcommand !== "")
                return;
            isOpening = false;
            isPreCapturing = false;
            mapAfterFreezeTimer.stop();
            pendingSubcommand = subcommand;
            pendingArg = arg || "";
            // Hide overlay and cursor immediately before capture; hyprpicker stays alive until PNG is written.
            forceHideNow = true;
            isOpen = false;
            setCursorCaptureSafe(true);
            captureTimer.restart();
        }

        Process {
            id: loadModeProc
            command: [
                "sh",
                "-c",
                "cat \"${1:-$HOME/.local/state/quickshell-snipping-mode.txt}\" 2>/dev/null || echo region",
                "--",
                snippingController.stateFilePath
            ]
            stdout: StdioCollector {
                onStreamFinished: {
                    if (snippingController.userSwitchedMode || snippingController.pendingSubcommand !== "")
                        return;
                    snippingController.activeMode = snippingController.normalizeModeId(text.trim());
                }
            }
        }

        Process {
            id: saveModeProc
        }

        Process {
            id: monitorsProc
            command: ["hyprctl", "monitors", "-j"]
            stdout: StdioCollector {
                onStreamFinished: {
                    try {
                        const rawList = JSON.parse(text);
                        const parsed = [];
                        for (let i = 0; i < rawList.length; i++) {
                            const m = rawList[i];
                            const scale = (m.scale && m.scale > 0) ? m.scale : 1;
                            const tr = m.transform || 0;
                            const rotated = (tr === 1 || tr === 3 || tr === 5 || tr === 7);
                            const rawW = rotated ? (m.height || 0) : (m.width || 0);
                            const rawH = rotated ? (m.width || 0) : (m.height || 0);
                            parsed.push({
                                name: m.name || "",
                                x: m.x || 0,
                                y: m.y || 0,
                                logicalW: Math.round(rawW / scale),
                                logicalH: Math.round(rawH / scale),
                                activeWorkspaceId: m.activeWorkspace ? m.activeWorkspace.id : -1
                            });
                        }
                        snippingController.monitorList = parsed;
                    } catch (e) {
                        snippingController.monitorList = [];
                    }
                }
            }
        }

        Process {
            id: clientsProc
            command: ["hyprctl", "clients", "-j"]
            stdout: StdioCollector {
                onStreamFinished: {
                    try {
                        const rawList = JSON.parse(text);
                        const parsed = [];
                        for (let i = 0; i < rawList.length; i++) {
                            const c = rawList[i];
                            if (!c.mapped || c.hidden || !c.at || !c.size)
                                continue;
                            if (c.size[0] <= 0 || c.size[1] <= 0)
                                continue;
                            parsed.push({
                                x: c.at[0],
                                y: c.at[1],
                                w: c.size[0],
                                h: c.size[1],
                                workspaceId: c.workspace ? c.workspace.id : -1,
                                floating: !!c.floating,
                                focusHistoryID: (c.focusHistoryID !== undefined) ? c.focusHistoryID : 9999
                            });
                        }
                        parsed.sort(function(a, b) {
                            if (a.floating !== b.floating)
                                return a.floating ? -1 : 1;
                            return a.focusHistoryID - b.focusHistoryID;
                        });
                        snippingController.windowList = parsed;
                    } catch (e) {
                        snippingController.windowList = [];
                    }
                }
            }
        }

        Process {
            id: cursorPosProc
            command: ["hyprctl", "cursorpos", "-j"]
            stdout: StdioCollector {
                onStreamFinished: {
                    try {
                        const pos = JSON.parse(text);
                        if (pos && pos.x !== undefined && pos.y !== undefined) {
                            snippingController.initialCursorX = pos.x;
                            snippingController.initialCursorY = pos.y;
                        }
                    } catch (e) {
                        snippingController.initialCursorX = -1;
                        snippingController.initialCursorY = -1;
                    }
                }
            }
        }

        Process {
            id: captureProc
            stdout: StdioCollector {
                onStreamFinished: {
                    if (text.trim() !== "")
                        console.info("[snipping]", text.trim());
                }
            }
            stderr: StdioCollector {
                onStreamFinished: {
                    if (text.trim() !== "")
                        console.warn("[snipping]", text.trim());
                }
            }
            onExited: function(exitCode, exitStatus) {
                snippingController.stopFreeze();
                if (exitCode !== 0)
                    console.warn("[snipping] hypr-screenshot exited with code", exitCode);
            }
        }

        Process {
            id: freezeSnapProc
            command: [
                "sh",
                "-c",
                "hyprctl eval \"hl.config({ cursor = { invisible = true, no_hardware_cursors = 0 } })\" >/dev/null 2>&1 || true; pkill -x hyprpicker 2>/dev/null || true; sleep 0.08; ppm=\"${XDG_RUNTIME_DIR:-/tmp}/qs-snipping-freeze.ppm\"; rm -f \"$ppm\"; grim -t ppm \"$ppm\" >/dev/null 2>&1 || rm -f \"$ppm\""
            ]
            onExited: function(exitCode, exitStatus) {
                if (!snippingController.isOpening) {
                    snippingController.isPreCapturing = false;
                    snippingController.forceHideNow = true;
                    snippingController.stopFreeze();
                    return;
                }
                // Briefly unmap BlankCursor pre-capture surface so hyprpicker maps cleanly underneath SnippingOverlay.
                snippingController.isPreCapturing = false;
                snippingController.forceHideNow = true;
                Quickshell.execDetached(["hyprpicker", "-r", "-z"]);
                snippingController.freezeActive = true;
                mapAfterFreezeTimer.restart();
            }
        }

        Timer {
            id: mapAfterFreezeTimer
            interval: 45
            repeat: false
            onTriggered: {
                if (!snippingController.isOpening)
                    return;
                snippingController.isOpening = false;
                snippingController.isPreCapturing = false;
                snippingController.forceHideNow = false;
                snippingController.isOpen = true;
                snippingController.setCursorCaptureSafe(false);
            }
        }

        Timer {
            id: captureTimer
            interval: 35
            repeat: false
            onTriggered: {
                const sub = snippingController.pendingSubcommand;
                const arg = snippingController.pendingArg;
                snippingController.pendingSubcommand = "";
                snippingController.pendingArg = "";
                if (!sub)
                    return;

                if (snippingController.homeDir !== "") {
                    const cmd = [snippingController.homeDir + "/.local/bin/hypr-screenshot", sub];
                    if (arg !== "")
                        cmd.push(arg);
                    captureProc.command = cmd;
                } else if (arg !== "") {
                    captureProc.command = [
                        "sh",
                        "-c",
                        "exec \"$HOME/.local/bin/hypr-screenshot\" \"$1\" \"$2\"",
                        "--",
                        sub,
                        arg
                    ];
                } else {
                    captureProc.command = [
                        "sh",
                        "-c",
                        "exec \"$HOME/.local/bin/hypr-screenshot\" \"$1\"",
                        "--",
                        sub
                    ];
                }
                captureProc.running = true;
            }
        }
    }

    Variants {
        model: Quickshell.screens

        SnippingOverlay {
            controller: snippingController
        }
    }

    IpcHandler {
        target: "launcher"

        function openApps(): void {
            launcherPopup.openMode("apps");
        }

        function openClipboard(): void {
            clipboardPopup.openTab("clipboard");
        }

        function toggle(): void {
            launcherPopup.toggleCurrent();
        }
    }

    IpcHandler {
        target: "clipboard"

        function open(): void {
            clipboardPopup.openTab("clipboard");
        }

        function openEmoji(): void {
            clipboardPopup.openTab("emoji");
        }

        function openKaomoji(): void {
            clipboardPopup.openTab("kaomoji");
        }

        function openSymbols(): void {
            clipboardPopup.openTab("symbols");
        }

        function toggle(): void {
            clipboardPopup.toggle();
        }
    }

    IpcHandler {
        target: "snipping"

        function open(): void {
            snippingController.openOverlay();
        }

        function menu(): void {
            snippingController.openOverlay();
        }

        function close(): void {
            snippingController.closeOverlay();
        }

        function toggle(): void {
            snippingController.toggleOverlay();
        }
    }

    IpcHandler {
        target: "wallpaper"

        function open(): void {
            wallpaperPicker.open();
        }

        function close(): void {
            wallpaperPicker.close();
        }

        function toggle(): void {
            wallpaperPicker.toggle();
        }
    }

    IpcHandler {
        target: "settings"

        function open(tab: string): void {
            controlCenter.open(tab);
        }

        function close(): void {
            controlCenter.close();
        }

        function toggle(): void {
            controlCenter.toggle();
        }
    }

    IpcHandler {
        target: "popups"

        function toggleQuickSettings(): void {
            quickSettingsPopup.toggle();
        }

        function toggleAudioMenu(): void {
            audioMenuPopup.toggle();
        }

        function togglePowerMenu(): void {
            powerMenuPopup.toggle();
        }

        function closeAll(): void {
            root.closeAllOverlays("");
        }

        function showOsd(kind: string, value: int, muted: bool): void {
            osdOverlay.show(kind, value, muted);
        }

        function showVolume(): void {
            osdOverlay.showVolume();
        }

        function showMic(): void {
            osdOverlay.showMic();
        }

        function showBrightness(): void {
            osdOverlay.showBrightness();
        }

        function togglePerfOverlay(): void {
            perfOverlay.toggle();
        }
    }

    IpcHandler {
        target: "edges"

        function toggleRight(): void {
            const mon = Hyprland.focusedMonitor;
            const list = rightEdgeVariants.instances;
            for (let i = 0; i < list.length; i++) {
                if (!mon || list[i].screenName === mon.name) {
                    list[i].toggle();
                    if (mon)
                        break;
                }
            }
        }

        function toggleBottom(): void {
            const mon = Hyprland.focusedMonitor;
            const list = bottomEdgeVariants.instances;
            for (let i = 0; i < list.length; i++) {
                if (!mon || list[i].screenName === mon.name) {
                    list[i].toggle();
                    if (mon)
                        break;
                }
            }
        }

        function closeAll(): void {
            const rList = rightEdgeVariants.instances;
            for (let i = 0; i < rList.length; i++)
                rList[i].closeNow();
            const bList = bottomEdgeVariants.instances;
            for (let j = 0; j < bList.length; j++)
                bList[j].closeNow();
        }
    }
}
