pragma Singleton
pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import QtQuick

QtObject {
    id: root

    readonly property string stateDir: {
        const xdg = (Quickshell.env("XDG_STATE_HOME") || "").trim();
        if (xdg.length > 0)
            return xdg + "/quickshell";
        const home = (Quickshell.env("HOME") || "").trim();
        return home.length > 0 ? (home + "/.local/state/quickshell") : "";
    }
    readonly property string overridesPath: stateDir.length > 0 ? (stateDir + "/overrides.json") : ""

    property var data: ({ hypr: {}, input: {}, power: {}, display: {} })
    property bool loaded: false
    property int overrideCount: 0
    readonly property bool hasOverrides: root.overrideCount > 0

    property bool _startupRequested: false
    property bool _appliedHyprInput: false
    property bool _appliedProfile: false
    property bool _appliedFanBoost: false
    property bool _appliedNightLight: false
    property bool _saveQueued: false
    property string _hyprFallbackBatch: ""
    property bool _hyprUsedFallback: false

    signal overridesReset()

    function _cloneSection(obj): var {
        const out = {};
        if (!obj || typeof obj !== "object")
            return out;
        const keys = Object.keys(obj);
        for (let i = 0; i < keys.length; i++)
            out[keys[i]] = obj[keys[i]];
        return out;
    }

    function _recount(): void {
        const d = root.data || {};
        const h = (d.hypr && typeof d.hypr === "object") ? Object.keys(d.hypr).length : 0;
        const inp = (d.input && typeof d.input === "object") ? Object.keys(d.input).length : 0;
        const p = (d.power && typeof d.power === "object") ? Object.keys(d.power).length : 0;
        const disp = (d.display && typeof d.display === "object") ? Object.keys(d.display).length : 0;
        root.overrideCount = h + inp + p + disp;
    }

    function _normalizeLoadedInput(rawInput): var {
        const out = {};
        if (!rawInput || typeof rawInput !== "object")
            return out;
        const keys = Object.keys(rawInput);
        for (let i = 0; i < keys.length; i++) {
            const k = keys[i];
            const v = rawInput[k];
            if (k === "touchpad" && v && typeof v === "object") {
                const tpKeys = Object.keys(v);
                for (let j = 0; j < tpKeys.length; j++)
                    out["touchpad." + tpKeys[j]] = v[tpKeys[j]];
            } else {
                out[k] = v;
            }
        }
        return out;
    }

    function _normalizeLoadedHypr(rawHypr): var {
        const out = {};
        if (!rawHypr || typeof rawHypr !== "object")
            return out;
        const keys = Object.keys(rawHypr);
        for (let i = 0; i < keys.length; i++) {
            const k = keys[i];
            const v = rawHypr[k];
            if (k === "blur" && v && typeof v === "object" && v.enabled !== undefined)
                out["blur.enabled"] = Boolean(v.enabled);
            else if (k === "blur_enabled")
                out["blur.enabled"] = Boolean(v);
            else
                out[k] = v;
        }
        return out;
    }

    function _sparsePayloadString(): string {
        const d = root.data || {};
        const sparse = {};
        const h = root._cloneSection(d.hypr);
        const inp = root._cloneSection(d.input);
        const p = root._cloneSection(d.power);
        const disp = root._cloneSection(d.display);
        if (Object.keys(h).length > 0)
            sparse.hypr = h;
        if (Object.keys(inp).length > 0)
            sparse.input = inp;
        if (Object.keys(p).length > 0)
            sparse.power = p;
        if (Object.keys(disp).length > 0)
            sparse.display = disp;
        if (Object.keys(sparse).length === 0)
            return "";
        return JSON.stringify(sparse, null, 2) + "\n";
    }

    function _saveNow(): void {
        if (root.stateDir.length === 0 || root.overridesPath.length === 0)
            return;
        if (root.saveProc.running) {
            root._saveQueued = true;
            return;
        }
        root._saveQueued = false;
        const payload = root._sparsePayloadString();
        const pyWriter = [
            "import os, sys, tempfile",
            "state_dir, target, payload = sys.argv[1], sys.argv[2], sys.argv[3]",
            "if not payload:",
            "    if os.path.exists(target):",
            "        os.remove(target)",
            "    sys.exit(0)",
            "os.makedirs(state_dir, exist_ok=True)",
            "fd, tmp = tempfile.mkstemp(prefix='.overrides-', suffix='.tmp', dir=state_dir)",
            "try:",
            "    with os.fdopen(fd, 'w', encoding='utf-8') as f:",
            "        f.write(payload)",
            "    os.replace(tmp, target)",
            "except Exception:",
            "    if os.path.exists(tmp):",
            "        os.remove(tmp)",
            "    raise"
        ].join("\n");
        root.saveProc.command = ["python3", "-c", pyWriter, root.stateDir, root.overridesPath, payload];
        root.saveProc.running = true;
    }

    function setHypr(key, value): void {
        if (!key || String(key).trim().length === 0)
            return;
        const k = String(key).trim();
        const d = root.data || { hypr: {}, input: {}, power: {}, display: {} };
        const nextHypr = root._cloneSection(d.hypr);
        nextHypr[k] = value;
        root.data = {
            hypr: nextHypr,
            input: root._cloneSection(d.input),
            power: root._cloneSection(d.power),
            display: root._cloneSection(d.display)
        };
        root._recount();
        root._saveNow();
    }

    function setInput(key, value): void {
        if (!key || String(key).trim().length === 0)
            return;
        const k = String(key).trim();
        const d = root.data || { hypr: {}, input: {}, power: {}, display: {} };
        const nextInput = root._cloneSection(d.input);
        nextInput[k] = value;
        root.data = {
            hypr: root._cloneSection(d.hypr),
            input: nextInput,
            power: root._cloneSection(d.power),
            display: root._cloneSection(d.display)
        };
        root._recount();
        root._saveNow();
    }

    function setPower(key, value): void {
        if (!key || String(key).trim().length === 0)
            return;
        const k = String(key).trim();
        const d = root.data || { hypr: {}, input: {}, power: {}, display: {} };
        const nextPower = root._cloneSection(d.power);
        nextPower[k] = value;
        root.data = {
            hypr: root._cloneSection(d.hypr),
            input: root._cloneSection(d.input),
            power: nextPower,
            display: root._cloneSection(d.display)
        };
        root._recount();
        root._saveNow();
    }

    function setDisplay(key, value): void {
        if (!key || String(key).trim().length === 0)
            return;
        const k = String(key).trim();
        const d = root.data || { hypr: {}, input: {}, power: {}, display: {} };
        const nextDisplay = root._cloneSection(d.display);
        nextDisplay[k] = value;
        root.data = {
            hypr: root._cloneSection(d.hypr),
            input: root._cloneSection(d.input),
            power: root._cloneSection(d.power),
            display: nextDisplay
        };
        root._recount();
        root._saveNow();
    }

    function clearAll(): void {
        root.data = { hypr: {}, input: {}, power: {}, display: {} };
        root._recount();
        root._saveNow();
        if (!root.reloadProc.running)
            root.reloadProc.running = true;
    }

    function applyAllOnStartup(): void {
        if (root._startupRequested)
            return;
        root._startupRequested = true;
        if (root.overridesPath.length === 0) {
            root.loaded = true;
            return;
        }
        if (!root.readProc.running) {
            root.readProc.command = ["cat", root.overridesPath];
            root.readProc.running = true;
        }
    }

    function _parseLoadedJson(rawText): void {
        const trimmed = (rawText || "").trim();
        if (trimmed.length > 0) {
            try {
                const parsed = JSON.parse(trimmed);
                if (parsed && typeof parsed === "object") {
                    const loadedHypr = root._normalizeLoadedHypr(parsed.hypr);
                    const loadedInput = root._normalizeLoadedInput(parsed.input);
                    const loadedPower = root._cloneSection(parsed.power);
                    const loadedDisplay = root._cloneSection(parsed.display);

                    // Merge without clobbering any edits made before initial read completed
                    const cur = root.data || { hypr: {}, input: {}, power: {}, display: {} };
                    const mergedHypr = root._cloneSection(loadedHypr);
                    const curHKeys = Object.keys(cur.hypr || {});
                    for (let i = 0; i < curHKeys.length; i++)
                        mergedHypr[curHKeys[i]] = cur.hypr[curHKeys[i]];

                    const mergedInput = root._cloneSection(loadedInput);
                    const curIKeys = Object.keys(cur.input || {});
                    for (let j = 0; j < curIKeys.length; j++)
                        mergedInput[curIKeys[j]] = cur.input[curIKeys[j]];

                    const mergedPower = root._cloneSection(loadedPower);
                    const curPKeys = Object.keys(cur.power || {});
                    for (let k = 0; k < curPKeys.length; k++)
                        mergedPower[curPKeys[k]] = cur.power[curPKeys[k]];

                    const mergedDisplay = root._cloneSection(loadedDisplay);
                    const curDKeys = Object.keys(cur.display || {});
                    for (let m = 0; m < curDKeys.length; m++)
                        mergedDisplay[curDKeys[m]] = cur.display[curDKeys[m]];

                    root.data = {
                        hypr: mergedHypr,
                        input: mergedInput,
                        power: mergedPower,
                        display: mergedDisplay
                    };
                    root._recount();
                }
            } catch (e) {
                // Corrupt or unreadable state file: leave defaults untouched
            }
        }
        root.loaded = true;
        if (root._startupRequested)
            root._applyLoadedOverrides();
    }

    function _escapeLuaString(str): string {
        return String(str).replace(/\\/g, "\\\\").replace(/"/g, "\\\"");
    }

    function _buildHyprCommands(): var {
        const d = root.data || {};
        const h = d.hypr || {};
        const inp = d.input || {};

        const generalFields = [];
        const decorationFields = [];
        const blurFields = [];
        const inputFields = [];
        const touchpadFields = [];
        const kwBatch = [];

        if (h.gaps_in !== undefined) {
            const v = Math.max(0, Math.min(24, Math.round(Number(h.gaps_in))));
            if (!isNaN(v)) {
                generalFields.push("gaps_in = " + v);
                kwBatch.push("keyword general:gaps_in " + v);
            }
        }
        if (h.gaps_out !== undefined) {
            const v = Math.max(0, Math.min(48, Math.round(Number(h.gaps_out))));
            if (!isNaN(v)) {
                generalFields.push("gaps_out = " + v);
                kwBatch.push("keyword general:gaps_out " + v);
            }
        }
        if (h.rounding !== undefined) {
            const v = Math.max(0, Math.min(28, Math.round(Number(h.rounding))));
            if (!isNaN(v)) {
                decorationFields.push("rounding = " + v);
                kwBatch.push("keyword decoration:rounding " + v);
            }
        }
        if (h.inactive_opacity !== undefined) {
            const num = Number(h.inactive_opacity);
            if (!isNaN(num)) {
                const v = Math.max(0.5, Math.min(1.0, Math.round(num * 100) / 100)).toFixed(2);
                decorationFields.push("inactive_opacity = " + v);
                kwBatch.push("keyword decoration:inactive_opacity " + v);
            }
        }
        if (h["blur.enabled"] !== undefined) {
            const flag = Boolean(h["blur.enabled"]);
            blurFields.push("enabled = " + (flag ? "true" : "false"));
            kwBatch.push("keyword decoration:blur:enabled " + (flag ? "true" : "false"));
        }

        if (inp.repeat_rate !== undefined) {
            const v = Math.max(10, Math.min(100, Math.round(Number(inp.repeat_rate))));
            if (!isNaN(v)) {
                inputFields.push("repeat_rate = " + v);
                kwBatch.push("keyword input:repeat_rate " + v);
            }
        }
        if (inp.repeat_delay !== undefined) {
            const v = Math.max(100, Math.min(2000, Math.round(Number(inp.repeat_delay))));
            if (!isNaN(v)) {
                inputFields.push("repeat_delay = " + v);
                kwBatch.push("keyword input:repeat_delay " + v);
            }
        }
        if (inp.sensitivity !== undefined) {
            const num = Number(inp.sensitivity);
            if (!isNaN(num)) {
                const v = Math.max(-1.0, Math.min(1.0, Math.round(num * 10) / 10)).toFixed(1);
                inputFields.push("sensitivity = " + v);
                kwBatch.push("keyword input:sensitivity " + v);
            }
        }
        if (inp.accel_profile !== undefined) {
            const p = String(inp.accel_profile).trim().toLowerCase();
            if (p === "adaptive" || p === "flat") {
                inputFields.push("accel_profile = \"" + root._escapeLuaString(p) + "\"");
                kwBatch.push("keyword input:accel_profile " + p);
            }
        }
        if (inp.natural_scroll !== undefined) {
            const flag = Boolean(inp.natural_scroll);
            inputFields.push("natural_scroll = " + (flag ? "true" : "false"));
            kwBatch.push("keyword input:natural_scroll " + (flag ? "true" : "false"));
        }
        if (inp["touchpad.natural_scroll"] !== undefined) {
            const flag = Boolean(inp["touchpad.natural_scroll"]);
            touchpadFields.push("natural_scroll = " + (flag ? "true" : "false"));
            kwBatch.push("keyword input:touchpad:natural_scroll " + (flag ? "true" : "false"));
        }
        if (inp["touchpad.tap_to_click"] !== undefined) {
            const flag = Boolean(inp["touchpad.tap_to_click"]);
            touchpadFields.push("tap_to_click = " + (flag ? "true" : "false"));
            kwBatch.push("keyword input:touchpad:tap-to-click " + (flag ? "true" : "false"));
        }
        if (inp["touchpad.disable_while_typing"] !== undefined) {
            const flag = Boolean(inp["touchpad.disable_while_typing"]);
            touchpadFields.push("disable_while_typing = " + (flag ? "true" : "false"));
            kwBatch.push("keyword input:touchpad:disable_while_typing " + (flag ? "true" : "false"));
        }
        if (inp["touchpad.scroll_factor"] !== undefined) {
            const num = Number(inp["touchpad.scroll_factor"]);
            if (!isNaN(num)) {
                const v = Math.max(0.1, Math.min(2.0, Math.round(num * 10) / 10)).toFixed(1);
                touchpadFields.push("scroll_factor = " + v);
                kwBatch.push("keyword input:touchpad:scroll_factor " + v);
            }
        }

        if (blurFields.length > 0)
            decorationFields.push("blur = { " + blurFields.join(", ") + " }");
        if (touchpadFields.length > 0)
            inputFields.push("touchpad = { " + touchpadFields.join(", ") + " }");

        const topSections = [];
        if (generalFields.length > 0)
            topSections.push("general = { " + generalFields.join(", ") + " }");
        if (decorationFields.length > 0)
            topSections.push("decoration = { " + decorationFields.join(", ") + " }");
        if (inputFields.length > 0)
            topSections.push("input = { " + inputFields.join(", ") + " }");

        if (topSections.length === 0)
            return { luaExpr: "", batchStr: "" };

        return {
            luaExpr: "hl.config({ " + topSections.join(", ") + " })",
            batchStr: kwBatch.join(";")
        };
    }

    function _applyLoadedOverrides(): void {
        if (!root._appliedHyprInput) {
            root._appliedHyprInput = true;
            const cmds = root._buildHyprCommands();
            if (cmds.luaExpr.length > 0 && !root.hyprApplyProc.running) {
                root._hyprFallbackBatch = cmds.batchStr;
                root._hyprUsedFallback = false;
                root.hyprApplyProc.command = ["hyprctl", "eval", cmds.luaExpr];
                root.hyprApplyProc.running = true;
            }
        }

        if (!root._appliedProfile) {
            root._appliedProfile = true;
            const prof = (root.data && root.data.power && typeof root.data.power.profile === "string")
                ? root.data.power.profile.trim()
                : "";
            if ((prof === "power-saver" || prof === "balanced" || prof === "performance") && !root.powerProfileApplyProc.running) {
                root.powerProfileApplyProc.command = ["powerprofilesctl", "set", prof];
                root.powerProfileApplyProc.running = true;
            }
        }

        if (!root._appliedNightLight) {
            root._appliedNightLight = true;
            const disp = (root.data && root.data.display && typeof root.data.display === "object")
                ? root.data.display
                : null;
            if (disp && disp.nightLightEnabled === true && !root.nightLightApplyProc.running) {
                const rawTemp = Number(disp.nightLightTemp);
                const temp = (!isNaN(rawTemp) && rawTemp >= 2500 && rawTemp <= 6500)
                    ? Math.max(2500, Math.min(6500, Math.round(rawTemp / 250) * 250))
                    : 4000;
                root.nightLightApplyProc.command = [
                    "sh",
                    "-c",
                    "t=\"$1\"; " +
                    "if command -v hyprsunset >/dev/null 2>&1; then " +
                    "  if pgrep -x hyprsunset >/dev/null 2>&1; then " +
                    "    hyprctl hyprsunset temperature \"$t\" >/dev/null 2>&1 || { pkill -x hyprsunset 2>/dev/null || true; sleep 0.1; nohup hyprsunset -t \"$t\" >/dev/null 2>&1 & }; " +
                    "  else " +
                    "    nohup hyprsunset -t \"$t\" >/dev/null 2>&1 & " +
                    "  fi; " +
                    "elif command -v wlsunset >/dev/null 2>&1; then " +
                    "  pkill -x wlsunset 2>/dev/null || true; " +
                    "  hi=$(( t + 1 )); " +
                    "  nohup wlsunset -t \"$t\" -T \"$hi\" >/dev/null 2>&1 & " +
                    "fi",
                    "--",
                    String(temp)
                ];
                root.nightLightApplyProc.running = true;
            }
        }

        root._tryApplyFanBoost();
    }

    function _tryApplyFanBoost(): void {
        if (!root.loaded || !root._startupRequested || root._appliedFanBoost)
            return;
        if (!EnvConfig.probed)
            return;
        root._appliedFanBoost = true;
        if (!EnvConfig.hasFanBoost)
            return;
        if (root.data && root.data.power && typeof root.data.power.fanBoost === "boolean") {
            const cmd = root.data.power.fanBoost ? "on" : "off";
            if (!root.fanBoostApplyProc.running) {
                root.fanBoostApplyProc.command = ["sudo", "-n", EnvConfig.fanBoostPath, cmd];
                root.fanBoostApplyProc.running = true;
            }
        }
    }

    readonly property Connections envConn: Connections {
        target: EnvConfig
        function onProbedChanged() {
            root._tryApplyFanBoost();
        }
    }

    readonly property Process readProc: Process {
        stdout: StdioCollector {
            id: readOut
        }
        onExited: function(exitCode) {
            if (exitCode === 0)
                root._parseLoadedJson(readOut.text);
            else
                root._parseLoadedJson("");
        }
    }

    readonly property Process saveProc: Process {
        onExited: {
            if (root._saveQueued)
                root._saveNow();
        }
    }

    readonly property Process hyprApplyProc: Process {
        stdout: StdioCollector {
            id: hyprApplyOut
        }

        onExited: {
            const outText = (hyprApplyOut.text || "").trim().toLowerCase();
            if (!root._hyprUsedFallback
                && outText.indexOf("unknown request") !== -1
                && root._hyprFallbackBatch.length > 0) {
                root._hyprUsedFallback = true;
                root.hyprApplyProc.command = ["hyprctl", "--batch", root._hyprFallbackBatch];
                root.hyprApplyProc.running = true;
            }
        }
    }

    readonly property Process powerProfileApplyProc: Process {}

    readonly property Process fanBoostApplyProc: Process {}

    readonly property Process nightLightApplyProc: Process {}

    readonly property Process reloadProc: Process {
        command: ["hyprctl", "reload"]
        onExited: root.overridesReset()
    }
}
