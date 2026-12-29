pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

QtObject {
    id: root

    // Portable environment values (resolved dynamically; never hardcoded)
    readonly property string homeDir: (Quickshell.env("HOME") || "").trim()
    readonly property string scriptsDir: {
        const configured = (Quickshell.env("DIY_SCRIPTS_DIR") || "").trim();
        if (configured.length > 0)
            return configured;
        return homeDir.length > 0 ? (homeDir + "/.local/bin") : "";
    }
    readonly property string primaryMonitor: (Quickshell.env("DIY_PRIMARY_MONITOR") || "").trim()
    readonly property string externalMonitor: (Quickshell.env("DIY_EXTERNAL_MONITOR") || "").trim()
    readonly property string externalDdcDisplay: {
        const configured = (Quickshell.env("DIY_EXTERNAL_DDC_DISPLAY") || "").trim();
        return configured.length > 0 ? configured : "1";
    }
    readonly property string batteryDevice: (Quickshell.env("DIY_BATTERY_DEVICE") || "").trim()
    readonly property string sdCardMount: (Quickshell.env("DIY_SD_CARD_MOUNT") || "").trim()
    readonly property string googleDriveDir: {
        const mount = sdCardMount.replace(/\/+$/, "");
        if (mount.length === 0)
            return homeDir;
        return /\/Google Drive$/.test(mount) ? mount : (mount + "/Google Drive");
    }

    // Resolved executable paths from startup PATH probe
    property string hotspotPath: ""
    property string fanBoostPath: ""
    property string hyprmodPath: ""
    property string ddcutilPath: ""
    property string hdrTogglePath: ""
    property string fdPath: ""
    property string findPath: ""

    // Boolean feature flags
    readonly property bool hasHotspot: hotspotPath.length > 0
    readonly property bool hasFanBoost: fanBoostPath.length > 0
    readonly property bool hasHyprmod: hyprmodPath.length > 0
    readonly property bool hasDdcutil: ddcutilPath.length > 0
    readonly property bool hasHdrToggle: hdrTogglePath.length > 0
    readonly property bool hasFd: fdPath.length > 0
    readonly property bool hasFind: findPath.length > 0
    property bool hasRcloneSync: false
    property bool probed: false

    function scriptPath(name) {
        if (!name || name.length === 0)
            return "";
        return scriptsDir.length > 0 ? (scriptsDir + "/" + name) : name;
    }

    readonly property Process capabilityProbe: Process {
        running: true
        command: [
            "sh",
            "-c",
            "if [ -n \"$1\" ]; then PATH=\"$1:$PATH\"; fi; " +
            "for cmd in diy-hotspot diy-fan-boost hyprmod ddcutil hypr-hdr-toggle fd fdfind find; do " +
            "  p=$(command -v \"$cmd\" 2>/dev/null || true); " +
            "  printf '%s=%s\\n' \"$cmd\" \"$p\"; " +
            "done; " +
            "if systemctl --user cat rclone-config-sync.service >/dev/null 2>&1; then " +
            "  printf 'rclone-sync=1\\n'; " +
            "else " +
            "  printf 'rclone-sync=0\\n'; " +
            "fi",
            "--",
            root.scriptsDir
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                for (let i = 0; i < lines.length; i++) {
                    const eq = lines[i].indexOf("=");
                    if (eq <= 0)
                        continue;
                    const key = lines[i].slice(0, eq).trim();
                    const val = lines[i].slice(eq + 1).trim();
                    if (key === "diy-hotspot")
                        root.hotspotPath = val;
                    else if (key === "diy-fan-boost")
                        root.fanBoostPath = val;
                    else if (key === "hyprmod")
                        root.hyprmodPath = val;
                    else if (key === "ddcutil")
                        root.ddcutilPath = val;
                    else if (key === "hypr-hdr-toggle")
                        root.hdrTogglePath = val;
                    else if (key === "fd")
                        root.fdPath = val;
                    else if (key === "fdfind" && root.fdPath.length === 0)
                        root.fdPath = val;
                    else if (key === "find")
                        root.findPath = val;
                    else if (key === "rclone-sync")
                        root.hasRcloneSync = (val === "1");
                }
                root.probed = true;
            }
        }
    }
}
