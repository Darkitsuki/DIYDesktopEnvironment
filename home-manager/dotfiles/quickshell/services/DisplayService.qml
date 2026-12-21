pragma Singleton
pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import QtQuick

QtObject {
    id: root

    // Driven by DisplayGraphicsPage visibility or QuickSettingsPopup retain/release; zero polling when false
    property bool active: false
    property int _popupRefCount: 0
    readonly property bool effectiveActive: root.active || root._popupRefCount > 0

    // Connected monitors from hyprctl monitors -j
    property var monitors: []
    property bool hasExternalMonitor: false
    property string externalMonitorName: ""

    // HDR state (via hypr-hdr-toggle resolved from PATH)
    readonly property bool hdrSupported: EnvConfig.hasHdrToggle
    property bool hdrActive: false
    property bool hdrDisconnected: true
    property string hdrLabel: "SDR"
    property bool hdrBusy: false

    // Built-in backlight (brightnessctl)
    property bool backlightAvailable: false
    property int brightnessPercent: 50
    property int _pendingBacklight: -1

    // External DDC/CI brightness (ddcutil, strictly on-demand + debounced)
    readonly property bool ddcAvailable: EnvConfig.hasDdcutil && root.hasExternalMonitor
    property int externalBrightness: 100
    property bool ddcBusy: false
    property bool _ddcFetchedOnce: false
    property int _pendingDdc: -1

    // Hybrid GPU sysfs telemetry (strictly D3cold-safe: sysfs only, never nvidia-smi/PCI hardcode)
    property bool dgpuPresent: false
    property string dgpuStatus: "unavailable"

    function retain() {
        root._popupRefCount = root._popupRefCount + 1;
    }

    function release() {
        root._popupRefCount = Math.max(0, root._popupRefCount - 1);
    }

    onEffectiveActiveChanged: {
        if (root.effectiveActive) {
            root._ddcFetchedOnce = false;
            root.refresh();
        }
    }

    function refresh() {
        if (!root.pollProc.running)
            root.pollProc.running = true;
    }

    function setBacklight(percent) {
        if (!root.backlightAvailable)
            return;
        const clamped = Math.max(1, Math.min(100, Math.round(Number(percent))));
        if (isNaN(clamped))
            return;
        root.brightnessPercent = clamped;
        root._pendingBacklight = clamped;
        root.backlightDebounce.restart();
    }

    function refreshDdc() {
        if (!root.ddcAvailable || root.ddcReadProc.running)
            return;
        root.ddcBusy = true;
        root.ddcReadProc.command = [
            EnvConfig.ddcutilPath, "--display", EnvConfig.externalDdcDisplay, "getvcp", "10"
        ];
        root.ddcReadProc.running = true;
    }

    function setExternalBrightness(percent) {
        if (!root.ddcAvailable)
            return;
        const clamped = Math.max(0, Math.min(100, Math.round(Number(percent))));
        if (isNaN(clamped))
            return;
        root.externalBrightness = clamped;
        root._pendingDdc = clamped;
        root.ddcDebounce.restart();
    }

    function toggleHdr(monitorName) {
        if (!EnvConfig.hasHdrToggle || root.hdrBusy || root.hdrToggleProc.running)
            return;
        root.hdrBusy = true;
        root.hdrToggleProc.command = [EnvConfig.hdrTogglePath, "--toggle"];
        root.hdrToggleProc.running = true;
    }

    readonly property Timer pollTimer: Timer {
        interval: 4000
        running: root.effectiveActive
        repeat: true
        onTriggered: root.refresh()
    }

    readonly property Timer backlightDebounce: Timer {
        interval: 60
        repeat: false
        onTriggered: {
            if (root._pendingBacklight >= 1) {
                Quickshell.execDetached(["brightnessctl", "set", root._pendingBacklight + "%"]);
                root._pendingBacklight = -1;
            }
        }
    }

    readonly property Timer ddcDebounce: Timer {
        interval: 180
        repeat: false
        onTriggered: {
            if (root._pendingDdc >= 0 && EnvConfig.hasDdcutil && !root.ddcWriteProc.running) {
                root.ddcBusy = true;
                root.ddcWriteProc.command = [
                    EnvConfig.ddcutilPath, "--display", EnvConfig.externalDdcDisplay,
                    "setvcp", "10", String(root._pendingDdc)
                ];
                root._pendingDdc = -1;
                root.ddcWriteProc.running = true;
            }
        }
    }

    readonly property Process pollProc: Process {
        command: [
            "sh",
            "-c",
            "hyprctl monitors -j 2>/dev/null || echo '[]'; " +
            "echo '---SEP---'; " +
            "if command -v brightnessctl >/dev/null 2>&1; then brightnessctl -m 2>/dev/null || true; fi; " +
            "echo '---SEP---'; " +
            "if [ -n \"$1\" ]; then \"$1\" --status 2>/dev/null || true; fi; " +
            "echo '---SEP---'; " +
            "found=0; for d in /sys/bus/pci/devices/*; do " +
            "  v=$(cat \"$d/vendor\" 2>/dev/null || true); " +
            "  c=$(cat \"$d/class\" 2>/dev/null || true); " +
            "  if [ \"$v\" = \"0x10de\" ] && { [ \"$c\" = \"0x030000\" ] || [ \"$c\" = \"0x030200\" ]; }; then " +
            "    st=$(cat \"$d/power/runtime_status\" 2>/dev/null || echo unknown); " +
            "    printf 'PRESENT:%s\\n' \"$st\"; found=1; break; " +
            "  fi; " +
            "done; " +
            "if [ \"$found\" = \"0\" ]; then echo 'ABSENT'; fi",
            "--",
            EnvConfig.hasHdrToggle ? EnvConfig.hdrTogglePath : ""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const chunks = text.split("---SEP---");

                // 1. Monitors
                let extName = "";
                try {
                    const parsed = JSON.parse((chunks[0] || "[]").trim());
                    const list = [];
                    if (Array.isArray(parsed)) {
                        for (let i = 0; i < parsed.length; i++) {
                            const m = parsed[i];
                            if (!m || m.disabled)
                                continue;
                            const name = String(m.name || "");
                            const isInternal = (EnvConfig.primaryMonitor.length > 0 && name === EnvConfig.primaryMonitor)
                                || name.indexOf("eDP") === 0 || name.indexOf("LVDS") === 0;
                            const isExternal = (EnvConfig.externalMonitor.length > 0 && name === EnvConfig.externalMonitor)
                                || !isInternal;
                            if (isExternal && extName.length === 0)
                                extName = name;
                            list.push({
                                name: name,
                                description: String(m.description || m.model || name),
                                width: Number(m.width || 0),
                                height: Number(m.height || 0),
                                refreshRate: Math.round(Number(m.refreshRate || 0)),
                                scale: Number(m.scale || 1),
                                focused: Boolean(m.focused),
                                isExternal: isExternal
                            });
                        }
                    }
                    root.monitors = list;
                    root.hasExternalMonitor = extName.length > 0;
                    root.externalMonitorName = extName;
                } catch (e) {}

                // 2. Backlight
                const brightLine = (chunks[1] || "").trim().split("\n")[0] || "";
                const bParts = brightLine.split(",");
                if (bParts.length >= 4) {
                    const pct = parseInt(bParts[3].replace("%", ""), 10);
                    if (!isNaN(pct)) {
                        root.backlightAvailable = true;
                        if (root._pendingBacklight < 0)
                            root.brightnessPercent = Math.max(0, Math.min(100, pct));
                    }
                } else {
                    root.backlightAvailable = false;
                }

                // 3. HDR status
                const hdrRaw = (chunks[2] || "").trim();
                if (hdrRaw.indexOf("{") === 0) {
                    try {
                        const h = JSON.parse(hdrRaw);
                        const disc = (h.class === "disconnected");
                        const on = (h.class === "on");
                        root.hdrDisconnected = disc;
                        root.hdrActive = on;
                        root.hdrLabel = on ? "HDR" : (disc ? "N/A" : "SDR");
                    } catch (e) {}
                } else {
                    root.hdrDisconnected = true;
                    root.hdrActive = false;
                    root.hdrLabel = "N/A";
                }

                // 4. dGPU sysfs runtime_status
                const gpuLine = (chunks[3] || "").trim();
                if (gpuLine.indexOf("PRESENT:") === 0) {
                    root.dgpuPresent = true;
                    root.dgpuStatus = gpuLine.slice(8).trim().toLowerCase();
                } else {
                    root.dgpuPresent = false;
                    root.dgpuStatus = "unavailable";
                }

                // Fetch DDC/CI once on tab open if external monitor + ddcutil are available
                if (root.active && root.ddcAvailable && !root._ddcFetchedOnce) {
                    root._ddcFetchedOnce = true;
                    root.refreshDdc();
                }
            }
        }
    }

    readonly property Process ddcReadProc: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                const m = text.match(/current value\s*=\s*(\d+)/);
                if (m && m[1]) {
                    const val = parseInt(m[1], 10);
                    if (!isNaN(val))
                        root.externalBrightness = Math.max(0, Math.min(100, val));
                }
            }
        }
        onExited: function(exitCode, exitStatus) {
            root.ddcBusy = false;
        }
    }

    readonly property Process ddcWriteProc: Process {
        onExited: function(exitCode, exitStatus) {
            root.ddcBusy = false;
            if (root._pendingDdc >= 0)
                root.ddcDebounce.restart();
        }
    }

    readonly property Process hdrToggleProc: Process {
        onExited: function(exitCode, exitStatus) {
            root.hdrBusy = false;
            root.refresh();
        }
    }
}
