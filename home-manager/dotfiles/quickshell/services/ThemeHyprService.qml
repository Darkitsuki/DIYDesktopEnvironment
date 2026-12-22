pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import ".."

QtObject {
    id: root

    // Theme state & script resolution
    readonly property string themeMode: Theme.themeMode
    readonly property string configDir: {
        const xdg = (Quickshell.env("XDG_CONFIG_HOME") || "").trim();
        if (xdg.length > 0)
            return xdg;
        return EnvConfig.homeDir.length > 0 ? (EnvConfig.homeDir + "/.config") : "";
    }
    readonly property string themeApplyScript: configDir.length > 0
        ? (configDir + "/hypr/scripts/diy-theme-apply.sh")
        : ""

    // Safe Hyprland live controls (loaded on demand when Hyprland tab opens)
    property int gapsIn: 5
    property int rounding: 14
    property real inactiveOpacity: 0.90
    property bool blurEnabled: true
    property bool hyprLoaded: false

    // Optional rclone-config-sync.service state
    property string rcloneStatus: "Idle"
    property string rcloneLastRun: ""
    property bool rcloneSyncing: false

    function setThemeMode(mode) {
        if (mode !== "static" && mode !== "dynamic")
            return;
        if (root.themeApplyScript.length === 0)
            return;
        Quickshell.execDetached([root.themeApplyScript, "--mode", mode]);
    }

    function openWallpaperPicker() {
        Quickshell.execDetached(["quickshell", "ipc", "call", "wallpaper", "open"]);
    }

    function refreshHyprOptions() {
        if (!root.hyprReadProc.running)
            root.hyprReadProc.running = true;
    }

    function setGapsIn(val) {
        const clamped = Math.max(0, Math.min(24, Math.round(Number(val))));
        if (isNaN(clamped))
            return;
        root.gapsIn = clamped;
        StateOverrides.setHypr("gaps_in", clamped);
        Quickshell.execDetached([
            "hyprctl", "eval",
            "hl.config({ general = { gaps_in = " + clamped + " } })"
        ]);
    }

    function setRounding(val) {
        const clamped = Math.max(0, Math.min(28, Math.round(Number(val))));
        if (isNaN(clamped))
            return;
        root.rounding = clamped;
        StateOverrides.setHypr("rounding", clamped);
        Quickshell.execDetached([
            "hyprctl", "eval",
            "hl.config({ decoration = { rounding = " + clamped + " } })"
        ]);
    }

    function setInactiveOpacity(val) {
        const num = Number(val);
        if (isNaN(num))
            return;
        const clamped = Math.max(0.5, Math.min(1.0, Math.round(num * 100) / 100));
        root.inactiveOpacity = clamped;
        StateOverrides.setHypr("inactive_opacity", clamped);
        Quickshell.execDetached([
            "hyprctl", "eval",
            "hl.config({ decoration = { inactive_opacity = " + clamped.toFixed(2) + " } })"
        ]);
    }

    function setBlurEnabled(enabled) {
        const flag = Boolean(enabled);
        root.blurEnabled = flag;
        StateOverrides.setHypr("blur.enabled", flag);
        Quickshell.execDetached([
            "hyprctl", "eval",
            "hl.config({ decoration = { blur = { enabled = " + (flag ? "true" : "false") + " } } })"
        ]);
    }

    function launchHyprmod() {
        if (!EnvConfig.hasHyprmod)
            return;
        Quickshell.execDetached([EnvConfig.hyprmodPath]);
    }

    function refreshRcloneStatus() {
        if (!EnvConfig.hasRcloneSync)
            return;
        if (!root.rcloneStatusProc.running)
            root.rcloneStatusProc.running = true;
    }

    function triggerRcloneSync() {
        if (!EnvConfig.hasRcloneSync || root.rcloneSyncing)
            return;
        root.rcloneSyncing = true;
        root.rcloneStatus = "Syncing...";
        if (!root.rcloneStartProc.running)
            root.rcloneStartProc.running = true;
    }

    readonly property Process hyprReadProc: Process {
        command: [
            "sh",
            "-c",
            "hyprctl getoption general:gaps_in -j; " +
            "echo '---SEP---'; " +
            "hyprctl getoption decoration:rounding -j; " +
            "echo '---SEP---'; " +
            "hyprctl getoption decoration:inactive_opacity -j; " +
            "echo '---SEP---'; " +
            "hyprctl getoption decoration:blur:enabled -j"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const chunks = text.split("---SEP---");
                if (chunks.length >= 1) {
                    try {
                        const g = JSON.parse(chunks[0].trim());
                        if (g.int !== undefined) {
                            root.gapsIn = Math.max(0, Math.min(24, Number(g.int)));
                        } else if (typeof g.css === "string") {
                            const first = parseInt(g.css.trim().split(/\s+/)[0], 10);
                            if (!isNaN(first))
                                root.gapsIn = Math.max(0, Math.min(24, first));
                        }
                    } catch (e) {}
                }
                if (chunks.length >= 2) {
                    try {
                        const r = JSON.parse(chunks[1].trim());
                        if (r.int !== undefined)
                            root.rounding = Math.max(0, Math.min(28, Number(r.int)));
                    } catch (e) {}
                }
                if (chunks.length >= 3) {
                    try {
                        const o = JSON.parse(chunks[2].trim());
                        if (o.float !== undefined)
                            root.inactiveOpacity = Math.max(0.5, Math.min(1.0, Math.round(Number(o.float) * 100) / 100));
                    } catch (e) {}
                }
                if (chunks.length >= 4) {
                    try {
                        const b = JSON.parse(chunks[3].trim());
                        if (b.bool !== undefined)
                            root.blurEnabled = Boolean(b.bool);
                        else if (b.int !== undefined)
                            root.blurEnabled = Number(b.int) !== 0;
                    } catch (e) {}
                }
                root.hyprLoaded = true;
            }
        }
    }

    readonly property Process rcloneStatusProc: Process {
        command: [
            "systemctl", "--user", "show", "rclone-config-sync.service",
            "-p", "ActiveState", "-p", "Result", "-p", "ExecMainExitTimestamp",
            "--value"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                const activeState = (lines[0] || "").trim();
                const result = (lines[1] || "").trim();
                const ts = (lines[2] || "").trim();
                if (activeState === "activating" || activeState === "active") {
                    root.rcloneSyncing = true;
                    root.rcloneStatus = "Syncing...";
                } else {
                    root.rcloneSyncing = false;
                    if (result === "success")
                        root.rcloneStatus = "Synced";
                    else if (result.length > 0 && result !== "none")
                        root.rcloneStatus = "Status: " + result;
                    else
                        root.rcloneStatus = "Idle";
                }
                root.rcloneLastRun = (ts.length > 0 && ts !== "n/a") ? ts : "";
            }
        }
    }

    readonly property Process rcloneStartProc: Process {
        command: ["systemctl", "--user", "start", "rclone-config-sync.service"]
        onExited: function(exitCode, exitStatus) {
            root.rcloneSyncing = false;
            if (exitCode !== 0)
                root.rcloneStatus = "Sync failed (code " + exitCode + ")";
            root.refreshRcloneStatus();
        }
    }
}
