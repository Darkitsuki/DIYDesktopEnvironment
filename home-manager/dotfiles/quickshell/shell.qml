pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import QtQuick
import "widgets"

ShellRoot {
    id: root

    Variants {
        model: Quickshell.screens

        BarWindow {}
    }

    LauncherPopup {
        id: launcherPopup
    }

    Item {
        id: snippingController

        property bool isOpen: false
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

        function startFreeze() {
            Quickshell.execDetached([
                "sh",
                "-c",
                "pkill -x hyprpicker 2>/dev/null || true; exec hyprpicker -r -z >/dev/null 2>&1"
            ]);
            freezeActive = true;
        }

        function stopFreeze() {
            Quickshell.execDetached(["pkill", "-x", "hyprpicker"]);
            freezeActive = false;
        }

        function openOverlay() {
            captureTimer.stop();
            mapAfterFreezeTimer.stop();
            userSwitchedMode = false;
            pendingSubcommand = "";
            pendingArg = "";
            initialCursorX = -1;
            initialCursorY = -1;
            isOpen = false;
            forceHideNow = true;

            const mon = Hyprland.focusedMonitor;
            focusedMonitorName = mon ? mon.name : "";

            startFreeze();
            loadSavedMode();
            if (!monitorsProc.running)
                monitorsProc.running = true;
            if (!clientsProc.running)
                clientsProc.running = true;
            if (!cursorPosProc.running)
                cursorPosProc.running = true;

            mapAfterFreezeTimer.restart();
        }

        function closeOverlay() {
            mapAfterFreezeTimer.stop();
            captureTimer.stop();
            pendingSubcommand = "";
            pendingArg = "";
            isOpen = false;
            forceHideNow = true;
            stopFreeze();
        }

        function toggleOverlay() {
            if (isOpen || mapAfterFreezeTimer.running)
                closeOverlay();
            else
                openOverlay();
        }

        function triggerCapture(subcommand, arg) {
            if (pendingSubcommand !== "")
                return;
            mapAfterFreezeTimer.stop();
            pendingSubcommand = subcommand;
            pendingArg = arg || "";
            // Hide overlay immediately before grim runs; keep hyprpicker alive until grim finishes.
            forceHideNow = true;
            isOpen = false;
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

        Timer {
            id: mapAfterFreezeTimer
            interval: 85
            repeat: false
            onTriggered: {
                snippingController.forceHideNow = false;
                snippingController.isOpen = true;
            }
        }

        Timer {
            id: captureTimer
            interval: 60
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
            launcherPopup.openMode("clipboard");
        }

        function toggle(): void {
            launcherPopup.toggleCurrent();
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
}
