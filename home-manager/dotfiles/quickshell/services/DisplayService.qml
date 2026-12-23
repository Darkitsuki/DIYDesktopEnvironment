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

    // Night Light (dynamic PATH probe: hyprsunset preferred, wlsunset fallback)
    property string nightLightBackend: ""
    readonly property bool nightLightAvailable: root.nightLightBackend.length > 0
    property bool nightLightEnabled: false
    property int nightLightTemp: 4000
    property bool nightLightBusy: false
    property bool _nightLightProbed: false
    property bool _nightLightSyncedFromOverrides: false
    property bool _nightLightApplyQueued: false

    // Monitor scale & refresh rate safety revert state (10-second Keep/Revert)
    property bool modeApplying: false
    property bool modeRevertPending: false
    property string modeRevertMonitor: ""
    property int modeRevertSeconds: 0
    property var _revertSpec: null
    property var _pendingConfirmedSpec: null
    property string _monitorFallbackArg: ""
    property bool _monitorUsedFallback: false
    property bool _monitorApplyingRevert: false
    property string _monApplyOutBuffer: ""
    property bool _monApplyStreamDone: false
    property bool _monApplyExited: false

    Component.onCompleted: {
        root._syncNightLightFromOverrides();
        if (!root.nightLightProbeProc.running)
            root.nightLightProbeProc.running = true;
    }

    function _syncNightLightFromOverrides(): void {
        if (!StateOverrides.loaded || root._nightLightSyncedFromOverrides)
            return;
        root._nightLightSyncedFromOverrides = true;
        const disp = (StateOverrides.data && StateOverrides.data.display && typeof StateOverrides.data.display === "object")
            ? StateOverrides.data.display
            : null;
        if (!disp)
            return;
        if (disp.nightLightTemp !== undefined) {
            const rawT = Number(disp.nightLightTemp);
            if (!isNaN(rawT))
                root.nightLightTemp = Math.max(2500, Math.min(6500, Math.round(rawT / 250) * 250));
        }
        if (typeof disp.nightLightEnabled === "boolean")
            root.nightLightEnabled = disp.nightLightEnabled;
    }

    function setNightLightEnabled(enabled): void {
        if (!root.nightLightAvailable)
            return;
        const flag = Boolean(enabled);
        root.nightLightEnabled = flag;
        StateOverrides.setDisplay("nightLightEnabled", flag);
        StateOverrides.setDisplay("nightLightTemp", root.nightLightTemp);
        root.nightLightDebounce.stop();
        root._applyNightLightNow();
    }

    function setNightLightTemp(temp): void {
        const raw = Number(temp);
        if (isNaN(raw))
            return;
        const clamped = Math.max(2500, Math.min(6500, Math.round(raw / 250) * 250));
        root.nightLightTemp = clamped;
        StateOverrides.setDisplay("nightLightTemp", clamped);
        if (root.nightLightAvailable && root.nightLightEnabled)
            root.nightLightDebounce.restart();
    }

    function _applyNightLightNow(): void {
        if (!root.nightLightAvailable)
            return;
        if (root.nightLightApplyProc.running) {
            root._nightLightApplyQueued = true;
            return;
        }
        root._nightLightApplyQueued = false;
        root.nightLightBusy = true;
        const backend = root.nightLightBackend;
        const enableFlag = root.nightLightEnabled ? "1" : "0";
        const tempStr = String(root.nightLightTemp);
        root.nightLightApplyProc.command = [
            "sh",
            "-c",
            "backend=\"$1\"; enable=\"$2\"; temp=\"$3\"; " +
            "if [ \"$backend\" = \"hyprsunset\" ]; then " +
            "  if [ \"$enable\" = \"1\" ]; then " +
            "    if pgrep -x hyprsunset >/dev/null 2>&1; then " +
            "      hyprctl hyprsunset temperature \"$temp\" >/dev/null 2>&1 || { pkill -x hyprsunset 2>/dev/null || true; sleep 0.1; nohup hyprsunset -t \"$temp\" >/dev/null 2>&1 & }; " +
            "    else " +
            "      nohup hyprsunset -t \"$temp\" >/dev/null 2>&1 & " +
            "    fi; " +
            "  else " +
            "    if pgrep -x hyprsunset >/dev/null 2>&1; then " +
            "      hyprctl hyprsunset identity >/dev/null 2>&1 || true; " +
            "      pkill -x hyprsunset 2>/dev/null || true; " +
            "    fi; " +
            "  fi; " +
            "elif [ \"$backend\" = \"wlsunset\" ]; then " +
            "  pkill -x wlsunset 2>/dev/null || true; " +
            "  if [ \"$enable\" = \"1\" ]; then " +
            "    hi=$(( temp + 1 )); " +
            "    nohup wlsunset -t \"$temp\" -T \"$hi\" >/dev/null 2>&1 & " +
            "  fi; " +
            "fi",
            "--",
            backend,
            enableFlag,
            tempStr
        ];
        root.nightLightApplyProc.running = true;
    }

    function _escapeLuaStr(str): string {
        return String(str).replace(/\\/g, "\\\\").replace(/"/g, "\\\"");
    }

    function _parseResolutions(rawModes): var {
        const resMap = {};
        const resList = [];
        if (!Array.isArray(rawModes))
            return resList;
        for (let i = 0; i < rawModes.length; i++) {
            const entry = String(rawModes[i] || "").trim();
            const m = entry.match(/^(\d+)x(\d+)@([0-9.]+)Hz$/i);
            if (!m)
                continue;
            const w = parseInt(m[1], 10);
            const h = parseInt(m[2], 10);
            const hz = parseFloat(m[3]);
            if (isNaN(w) || isNaN(h) || isNaN(hz) || w <= 0 || h <= 0 || hz <= 0)
                continue;
            const key = w + "x" + h;
            if (!resMap[key]) {
                resMap[key] = {
                    key: key,
                    width: w,
                    height: h,
                    label: w + " × " + h,
                    byHz: {},
                    modes: []
                };
                resList.push(resMap[key]);
            }
            const rounded = Math.round(hz);
            const hzKey = String(rounded);
            if (!resMap[key].byHz[hzKey]) {
                resMap[key].byHz[hzKey] = true;
                resMap[key].modes.push({
                    label: rounded + " Hz",
                    hz: hz,
                    roundedHz: rounded,
                    modeToken: w + "x" + h + "@" + m[3]
                });
            }
        }
        const out = [];
        for (let j = 0; j < resList.length; j++) {
            const r = resList[j];
            r.modes.sort(function(a, b) { return b.hz - a.hz; });
            out.push({
                key: r.key,
                width: r.width,
                height: r.height,
                label: r.label,
                modes: r.modes
            });
        }
        out.sort(function(a, b) {
            const areaDiff = (b.width * b.height) - (a.width * a.height);
            return areaDiff !== 0 ? areaDiff : (b.width - a.width);
        });
        return out;
    }

    function _parseRefreshModes(rawModes, curW, curH): var {
        const byHz = {};
        const list = [];
        if (!Array.isArray(rawModes) || curW <= 0 || curH <= 0)
            return list;
        for (let i = 0; i < rawModes.length; i++) {
            const entry = String(rawModes[i] || "").trim();
            const m = entry.match(/^(\d+)x(\d+)@([0-9.]+)Hz$/i);
            if (!m)
                continue;
            const w = parseInt(m[1], 10);
            const h = parseInt(m[2], 10);
            const hz = parseFloat(m[3]);
            if (w !== curW || h !== curH || isNaN(hz) || hz <= 0)
                continue;
            const rounded = Math.round(hz);
            const key = String(rounded);
            if (!byHz[key]) {
                byHz[key] = true;
                list.push({
                    label: rounded + " Hz",
                    hz: hz,
                    roundedHz: rounded,
                    modeToken: w + "x" + h + "@" + m[3]
                });
            }
        }
        list.sort(function(a, b) { return b.hz - a.hz; });
        return list;
    }

    function _findMonitor(monitorName): var {
        for (let i = 0; i < root.monitors.length; i++) {
            if (root.monitors[i] && root.monitors[i].name === monitorName)
                return root.monitors[i];
        }
        return null;
    }

    function _specFromMonitor(mon): var {
        const hzStr = mon.exactRefreshRate > 0 ? mon.exactRefreshRate.toFixed(2) : String(mon.refreshRate);
        return {
            output: mon.name,
            mode: mon.width + "x" + mon.height + "@" + hzStr,
            position: mon.x + "x" + mon.y,
            scale: mon.scale,
            transform: mon.transform,
            bitdepth: mon.bitdepth,
            cm: mon.cm,
            sdrBrightness: mon.sdrBrightness,
            sdrSaturation: mon.sdrSaturation,
            vrr: Number(mon.vrr || 0)
        };
    }

    function _buildMonitorCommands(spec): var {
        const outEsc = root._escapeLuaStr(spec.output);
        const modeEsc = root._escapeLuaStr(spec.mode);
        const posEsc = root._escapeLuaStr(spec.position);
        const cmEsc = root._escapeLuaStr(spec.cm || "srgb");
        const scaleVal = Math.max(0.5, Math.min(4.0, Math.round(Number(spec.scale) * 100) / 100));
        const bitdepthVal = (spec.bitdepth === 10) ? 10 : 8;
        const transformVal = Math.max(0, Math.min(7, Math.round(Number(spec.transform) || 0)));
        const sdrBright = Math.max(0.1, Math.min(4.0, Math.round(Number(spec.sdrBrightness || 1) * 100) / 100));
        const sdrSat = Math.max(0.0, Math.min(4.0, Math.round(Number(spec.sdrSaturation || 1) * 100) / 100));
        const vrrVal = Math.max(0, Math.min(2, Math.round(Number(spec.vrr) || 0)));

        const luaFields = [
            'output = "' + outEsc + '"',
            'mode = "' + modeEsc + '"',
            'position = "' + posEsc + '"',
            'scale = ' + scaleVal,
            'transform = ' + transformVal,
            'bitdepth = ' + bitdepthVal,
            'cm = "' + cmEsc + '"',
            'sdrbrightness = ' + sdrBright,
            'sdrsaturation = ' + sdrSat,
            'vrr = ' + vrrVal
        ];

        const kwParts = [
            spec.output,
            spec.mode,
            spec.position,
            String(scaleVal),
            "transform", String(transformVal),
            "bitdepth", String(bitdepthVal),
            "cm", (spec.cm || "srgb"),
            "sdrbrightness", String(sdrBright),
            "sdrsaturation", String(sdrSat),
            "vrr", String(vrrVal)
        ];

        return {
            luaExpr: "hl.monitor({ " + luaFields.join(", ") + " })",
            keywordArg: kwParts.join(",")
        };
    }

    function _dispatchMonitorSpec(spec, isRevert): void {
        if (!spec || !spec.output || root.monitorApplyProc.running)
            return;
        const cmds = root._buildMonitorCommands(spec);
        root.modeApplying = true;
        root._monitorApplyingRevert = Boolean(isRevert);
        root._monitorFallbackArg = cmds.keywordArg;
        root._monitorUsedFallback = false;
        root._monApplyOutBuffer = "";
        root._monApplyStreamDone = false;
        root._monApplyExited = false;
        root.monitorApplyProc.command = ["hyprctl", "eval", cmds.luaExpr];
        root.monitorApplyProc.running = true;
    }

    function _maybeFinishMonitorApply(): void {
        if (!root._monApplyStreamDone || !root._monApplyExited)
            return;
        const outText = (root._monApplyOutBuffer || "").trim().toLowerCase();
        root._monApplyOutBuffer = "";
        root._monApplyStreamDone = false;
        root._monApplyExited = false;

        if (!root._monitorUsedFallback
            && outText.indexOf("unknown request") !== -1
            && root._monitorFallbackArg.length > 0) {
            root._monitorUsedFallback = true;
            root.monitorApplyProc.command = ["hyprctl", "keyword", "monitor", root._monitorFallbackArg];
            root.monitorApplyProc.running = true;
            return;
        }
        root.modeApplying = false;
        root._monitorApplyingRevert = false;
        root.refresh();
    }

    function applyMonitorMode(monitorName, newScale, newModeToken, newTransform, newVrr): void {
        const mon = root._findMonitor(monitorName);
        if (!mon || root.monitorApplyProc.running)
            return;

        // Preserve original confirmed monitor spec when tweaking again inside active countdown
        if (!root.modeRevertPending || root.modeRevertMonitor !== monitorName || !root._revertSpec) {
            root._revertSpec = root._specFromMonitor(mon);
            root.modeRevertMonitor = monitorName;
        }

        const nextSpec = root._specFromMonitor(mon);
        if (newScale !== undefined && newScale !== null && !isNaN(Number(newScale)) && Number(newScale) > 0)
            nextSpec.scale = Number(newScale);
        if (newModeToken && String(newModeToken).trim().length > 0)
            nextSpec.mode = String(newModeToken).trim();
        if (newTransform !== undefined && newTransform !== null && !isNaN(Number(newTransform)))
            nextSpec.transform = Math.max(0, Math.min(7, Math.round(Number(newTransform))));
        if (newVrr !== undefined && newVrr !== null && !isNaN(Number(newVrr)))
            nextSpec.vrr = Math.max(0, Math.min(2, Math.round(Number(newVrr))));

        let confirmW = mon.width;
        let confirmH = mon.height;
        let confirmHz = mon.exactRefreshRate > 0 ? mon.exactRefreshRate : mon.refreshRate;
        const modeMatch = String(nextSpec.mode || "").match(/^(\d+)x(\d+)@([0-9.]+)/);
        if (modeMatch) {
            confirmW = parseInt(modeMatch[1], 10);
            confirmH = parseInt(modeMatch[2], 10);
            confirmHz = parseFloat(modeMatch[3]);
        }
        root._pendingConfirmedSpec = {
            name: monitorName,
            width: confirmW,
            height: confirmH,
            refreshRate: confirmHz,
            scale: nextSpec.scale,
            transform: nextSpec.transform,
            vrr: nextSpec.vrr
        };

        root.modeRevertPending = true;
        root.modeRevertSeconds = 10;
        root.modeRevertTimer.restart();
        root._dispatchMonitorSpec(nextSpec, false);
    }

    function confirmMonitorChange(): void {
        root.modeRevertTimer.stop();
        const confirmed = root._pendingConfirmedSpec;
        root.modeRevertPending = false;
        root.modeRevertMonitor = "";
        root.modeRevertSeconds = 0;
        root._revertSpec = null;
        root._pendingConfirmedSpec = null;
        if (confirmed && confirmed.name) {
            StateOverrides.setMonitor(confirmed.name, {
                width: confirmed.width,
                height: confirmed.height,
                refreshRate: confirmed.refreshRate,
                scale: confirmed.scale,
                transform: confirmed.transform,
                vrr: confirmed.vrr
            });
        }
    }

    function revertMonitorChange(): void {
        root.modeRevertTimer.stop();
        const prev = root._revertSpec;
        root.modeRevertPending = false;
        root.modeRevertMonitor = "";
        root.modeRevertSeconds = 0;
        root._revertSpec = null;
        root._pendingConfirmedSpec = null;
        if (prev)
            root._dispatchMonitorSpec(prev, true);
    }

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

    readonly property Timer nightLightDebounce: Timer {
        interval: 180
        repeat: false
        onTriggered: root._applyNightLightNow()
    }

    readonly property Timer modeRevertTimer: Timer {
        interval: 1000
        repeat: true
        onTriggered: {
            if (!root.modeRevertPending) {
                root.modeRevertTimer.stop();
                return;
            }
            if (root.modeRevertSeconds <= 1) {
                root.revertMonitorChange();
            } else {
                root.modeRevertSeconds = root.modeRevertSeconds - 1;
            }
        }
    }

    readonly property Connections overridesConn: Connections {
        target: StateOverrides
        function onLoadedChanged() {
            root._syncNightLightFromOverrides();
        }
        function onOverridesReset() {
            root.nightLightTemp = 4000;
            if (root.nightLightEnabled) {
                root.nightLightEnabled = false;
                root._applyNightLightNow();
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
                            const curW = Number(m.width || 0);
                            const curH = Number(m.height || 0);
                            const exactHz = Number(m.refreshRate || 0);
                            const curFmt = String(m.currentFormat || "");
                            const bitdepth = /(2101010|101010)/.test(curFmt) ? 10 : 8;
                            const cmPreset = String(m.colorManagementPreset || "srgb").trim() || "srgb";
                            const sdrBright = (m.sdrBrightness !== undefined && !isNaN(Number(m.sdrBrightness))) ? Number(m.sdrBrightness) : 1.0;
                            const sdrSat = (m.sdrSaturation !== undefined && !isNaN(Number(m.sdrSaturation))) ? Number(m.sdrSaturation) : 1.0;
                            const vrrVal = (typeof m.vrr === "number")
                                ? Math.max(0, Math.min(2, Math.round(m.vrr)))
                                : (m.vrr ? 1 : 0);
                            list.push({
                                name: name,
                                description: String(m.description || m.model || name),
                                width: curW,
                                height: curH,
                                refreshRate: Math.round(exactHz),
                                exactRefreshRate: exactHz,
                                scale: Number(m.scale || 1),
                                x: Number(m.x || 0),
                                y: Number(m.y || 0),
                                transform: Number(m.transform || 0),
                                vrr: vrrVal,
                                bitdepth: bitdepth,
                                cm: cmPreset,
                                sdrBrightness: sdrBright,
                                sdrSaturation: sdrSat,
                                resolutions: root._parseResolutions(m.availableModes),
                                refreshModes: root._parseRefreshModes(m.availableModes, curW, curH),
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

    readonly property Process nightLightProbeProc: Process {
        command: [
            "sh",
            "-c",
            "if command -v hyprsunset >/dev/null 2>&1; then " +
            "  printf 'BACKEND:hyprsunset\\n'; " +
            "  pgrep -x hyprsunset >/dev/null 2>&1 && echo 'RUNNING:1' || echo 'RUNNING:0'; " +
            "elif command -v wlsunset >/dev/null 2>&1; then " +
            "  printf 'BACKEND:wlsunset\\n'; " +
            "  pgrep -x wlsunset >/dev/null 2>&1 && echo 'RUNNING:1' || echo 'RUNNING:0'; " +
            "else " +
            "  echo 'BACKEND:'; echo 'RUNNING:0'; " +
            "fi"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = (text || "").trim().split("\n");
                let backend = "";
                let running = false;
                for (let i = 0; i < lines.length; i++) {
                    if (lines[i].indexOf("BACKEND:") === 0)
                        backend = lines[i].slice(8).trim();
                    else if (lines[i].indexOf("RUNNING:") === 0)
                        running = (lines[i].slice(8).trim() === "1");
                }
                root.nightLightBackend = backend;
                root._nightLightProbed = true;
                if (backend.length === 0) {
                    root.nightLightEnabled = false;
                } else if (running) {
                    root.nightLightEnabled = true;
                }
            }
        }
    }

    readonly property Process nightLightApplyProc: Process {
        onExited: function(exitCode, exitStatus) {
            root.nightLightBusy = false;
            if (root._nightLightApplyQueued)
                root._applyNightLightNow();
        }
    }

    readonly property Process monitorApplyProc: Process {
        stdout: StdioCollector {
            id: monitorApplyOut
            onStreamFinished: {
                root._monApplyOutBuffer = monitorApplyOut.text;
                root._monApplyStreamDone = true;
                root._maybeFinishMonitorApply();
            }
        }
        onExited: function(exitCode, exitStatus) {
            root._monApplyExited = true;
            root._maybeFinishMonitorApply();
        }
    }
}
