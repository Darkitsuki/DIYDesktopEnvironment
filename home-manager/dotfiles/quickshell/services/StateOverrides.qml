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

    property var data: ({ hypr: {}, input: {}, power: {}, display: {}, network: {} })
    property bool loaded: false
    property int overrideCount: 0
    readonly property bool hasOverrides: root.overrideCount > 0

    property bool _startupRequested: false
    property bool _appliedHyprInput: false
    property bool _appliedTouchpadDevice: false
    property bool _appliedProfile: false
    property bool _appliedFanBoost: false
    property bool _appliedNightLight: false
    property bool _appliedMonitors: false
    property bool _appliedBluetooth: false
    property bool _saveQueued: false

    // Synchronized Process + StdioCollector state (prevents onExited vs onStreamFinished races)
    property string _readBuffer: ""
    property bool _readStreamDone: false
    property bool _readExited: false
    property int _readExitCode: -1

    property string _hyprFallbackBatch: ""
    property bool _hyprUsedFallback: false
    property string _hyprOutBuffer: ""
    property bool _hyprStreamDone: false
    property bool _hyprExited: false

    property string _devQueryBuffer: ""
    property bool _devQueryStreamDone: false
    property bool _devQueryExited: false
    property int _devQueryExitCode: -1
    property bool _tpDeviceApplyQueued: false

    property string _tpApplyFallbackBatch: ""
    property bool _tpApplyUsedFallback: false
    property string _tpApplyOutBuffer: ""
    property bool _tpApplyStreamDone: false
    property bool _tpApplyExited: false

    property string _scrollApplyFallbackKw: ""
    property bool _scrollApplyUsedFallback: false
    property string _scrollApplyOutBuffer: ""
    property bool _scrollApplyStreamDone: false
    property bool _scrollApplyExited: false
    property string _scrollSyncPendingLua: ""
    property string _scrollSyncPendingFallbackKw: ""

    readonly property var scrollSyncRuleDefaults: ({
        "scroll-sync-chromium": 0.20,
        "scroll-sync-firefox": 0.70,
        "scroll-sync-terminal": 1.40
    })

    property string _monQueryBuffer: ""
    property bool _monQueryStreamDone: false
    property bool _monQueryExited: false
    property int _monQueryExitCode: -1

    property var _pendingMonitorCmds: []
    property string _monApplyCurrentFallback: ""
    property bool _monApplyUsedFallback: false
    property string _monApplyOutBuffer: ""
    property bool _monApplyStreamDone: false
    property bool _monApplyExited: false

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

    function _cloneInput(obj): var {
        const out = {};
        if (!obj || typeof obj !== "object")
            return out;
        const keys = Object.keys(obj);
        for (let i = 0; i < keys.length; i++) {
            const k = keys[i];
            if (k === "scroll_sync_ratios") {
                const rawRatios = obj.scroll_sync_ratios;
                if (rawRatios && typeof rawRatios === "object") {
                    const rClone = {};
                    const rKeys = Object.keys(rawRatios);
                    for (let j = 0; j < rKeys.length; j++) {
                        const rk = rKeys[j];
                        if (root.scrollSyncRuleDefaults[rk] !== undefined) {
                            const num = Number(rawRatios[rk]);
                            if (!isNaN(num))
                                rClone[rk] = Math.max(0.05, Math.min(3.0, Math.round(num * 100) / 100));
                        }
                    }
                    if (Object.keys(rClone).length > 0)
                        out.scroll_sync_ratios = rClone;
                }
            } else {
                out[k] = obj[k];
            }
        }
        return out;
    }

    function _cloneDisplay(obj): var {
        const out = {};
        if (!obj || typeof obj !== "object")
            return out;
        const keys = Object.keys(obj);
        for (let i = 0; i < keys.length; i++) {
            const k = keys[i];
            if (k === "monitors") {
                const rawMons = obj.monitors;
                if (rawMons && typeof rawMons === "object") {
                    const mClone = {};
                    const mKeys = Object.keys(rawMons);
                    for (let j = 0; j < mKeys.length; j++) {
                        const mk = mKeys[j];
                        if (rawMons[mk] && typeof rawMons[mk] === "object")
                            mClone[mk] = root._cloneSection(rawMons[mk]);
                    }
                    if (Object.keys(mClone).length > 0)
                        out.monitors = mClone;
                }
            } else {
                out[k] = obj[k];
            }
        }
        return out;
    }

    function _recount(): void {
        const d = root.data || {};
        const h = (d.hypr && typeof d.hypr === "object") ? Object.keys(d.hypr).length : 0;
        let inp = 0;
        if (d.input && typeof d.input === "object") {
            const iKeys = Object.keys(d.input);
            for (let q = 0; q < iKeys.length; q++) {
                const ik = iKeys[q];
                if (ik === "scroll_sync_ratios" && d.input.scroll_sync_ratios && typeof d.input.scroll_sync_ratios === "object")
                    inp += Object.keys(d.input.scroll_sync_ratios).length;
                else if (ik !== "scroll_sync_ratios")
                    inp += 1;
            }
        }
        const p = (d.power && typeof d.power === "object") ? Object.keys(d.power).length : 0;
        const net = (d.network && typeof d.network === "object") ? Object.keys(d.network).length : 0;
        let disp = 0;
        if (d.display && typeof d.display === "object") {
            const dKeys = Object.keys(d.display);
            for (let i = 0; i < dKeys.length; i++) {
                const dk = dKeys[i];
                if (dk === "monitors" && d.display.monitors && typeof d.display.monitors === "object")
                    disp += Object.keys(d.display.monitors).length;
                else if (dk !== "monitors")
                    disp += 1;
            }
        }
        root.overrideCount = h + inp + p + disp + net;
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
            } else if (k === "scroll_sync_ratios" && v && typeof v === "object") {
                const cleanRatios = {};
                const allowKeys = Object.keys(root.scrollSyncRuleDefaults);
                for (let r = 0; r < allowKeys.length; r++) {
                    const rk = allowKeys[r];
                    if (v[rk] === undefined)
                        continue;
                    const num = Number(v[rk]);
                    if (isNaN(num))
                        continue;
                    const clamped = Math.max(0.05, Math.min(3.0, Math.round(num * 100) / 100));
                    if (Math.abs(clamped - root.scrollSyncRuleDefaults[rk]) >= 0.001)
                        cleanRatios[rk] = clamped;
                }
                if (Object.keys(cleanRatios).length > 0)
                    out.scroll_sync_ratios = cleanRatios;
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
        const inp = root._cloneInput(d.input);
        const p = root._cloneSection(d.power);
        const disp = root._cloneDisplay(d.display);
        const net = root._cloneSection(d.network);
        if (Object.keys(h).length > 0)
            sparse.hypr = h;
        if (Object.keys(inp).length > 0)
            sparse.input = inp;
        if (Object.keys(p).length > 0)
            sparse.power = p;
        if (Object.keys(disp).length > 0)
            sparse.display = disp;
        if (Object.keys(net).length > 0)
            sparse.network = net;
        if (Object.keys(sparse).length === 0)
            return "";
        return JSON.stringify(sparse, null, 2) + "\n";
    }

    function _saveNow(): void {
        if (root.stateDir.length === 0 || root.overridesPath.length === 0)
            return;
        // Write guard: never overwrite overrides.json before initial disk load completes
        if (!root.loaded) {
            root._saveQueued = true;
            return;
        }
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
        const d = root.data || { hypr: {}, input: {}, power: {}, display: {}, network: {} };
        const nextHypr = root._cloneSection(d.hypr);
        nextHypr[k] = value;
        root.data = {
            hypr: nextHypr,
            input: root._cloneInput(d.input),
            power: root._cloneSection(d.power),
            display: root._cloneDisplay(d.display),
            network: root._cloneSection(d.network)
        };
        root._recount();
        root._saveNow();
    }

    function setInput(key, value): void {
        if (!key || String(key).trim().length === 0)
            return;
        const k = String(key).trim();
        const d = root.data || { hypr: {}, input: {}, power: {}, display: {}, network: {} };
        const nextInput = root._cloneInput(d.input);
        nextInput[k] = value;
        root.data = {
            hypr: root._cloneSection(d.hypr),
            input: nextInput,
            power: root._cloneSection(d.power),
            display: root._cloneDisplay(d.display),
            network: root._cloneSection(d.network)
        };
        root._recount();
        root._saveNow();
    }

    function _dispatchScrollSyncEval(luaExpr, fallbackKw): void {
        if (root.scrollSyncApplyProc.running) {
            root._scrollSyncPendingLua = luaExpr;
            root._scrollSyncPendingFallbackKw = fallbackKw || "";
            return;
        }
        root._scrollSyncPendingLua = "";
        root._scrollSyncPendingFallbackKw = "";
        root._scrollApplyFallbackKw = fallbackKw || "";
        root._scrollApplyUsedFallback = false;
        root._scrollApplyOutBuffer = "";
        root._scrollApplyStreamDone = false;
        root._scrollApplyExited = false;
        root.scrollSyncApplyProc.command = ["hyprctl", "eval", luaExpr];
        root.scrollSyncApplyProc.running = true;
    }

    function setTouchpadSensitivity(val): void {
        const num = Number(val);
        if (isNaN(num))
            return;
        const clamped = Math.max(-1.0, Math.min(1.0, Math.round(num * 10) / 10));
        root.setInput("touchpad.sensitivity", clamped);
        root._applyTouchpadDeviceOverrides();
    }

    function setTouchpadAccelProfile(profile): void {
        const p = String(profile || "").trim().toLowerCase();
        if (p !== "flat" && p !== "adaptive")
            return;
        root.setInput("touchpad.accel_profile", p);
        root._applyTouchpadDeviceOverrides();
    }

    function setTouchpadScrollFactor(val): void {
        const num = Number(val);
        if (isNaN(num))
            return;
        const clamped = Math.max(0.1, Math.min(2.0, Math.round(num * 10) / 10));
        const fixed = clamped.toFixed(1);
        root.setInput("touchpad.scroll_factor", clamped);
        root._dispatchScrollSyncEval(
            "hl.config({ input = { touchpad = { scroll_factor = " + fixed + " } } }); " +
            "pcall(function() require(\"scroll-sync\").set_base_touchpad(" + fixed + ") end)",
            fixed
        );
    }

    function getScrollSyncRatio(ruleName, fallback): real {
        const key = String(ruleName || "").trim();
        const defVal = (root.scrollSyncRuleDefaults[key] !== undefined)
            ? Number(root.scrollSyncRuleDefaults[key])
            : Number(fallback || 1.0);
        const ratios = (root.data && root.data.input && root.data.input.scroll_sync_ratios
            && typeof root.data.input.scroll_sync_ratios === "object")
            ? root.data.input.scroll_sync_ratios
            : null;
        if (ratios && ratios[key] !== undefined) {
            const num = Number(ratios[key]);
            if (!isNaN(num))
                return Math.max(0.05, Math.min(3.0, Math.round(num * 100) / 100));
        }
        return defVal;
    }

    function setScrollSyncRatio(ruleName, ratio): void {
        const key = String(ruleName || "").trim();
        if (root.scrollSyncRuleDefaults[key] === undefined)
            return;
        const num = Number(ratio);
        if (isNaN(num))
            return;
        const clamped = Math.max(0.05, Math.min(3.0, Math.round(num * 100) / 100));
        const defVal = Number(root.scrollSyncRuleDefaults[key]);

        const d = root.data || { hypr: {}, input: {}, power: {}, display: {}, network: {} };
        const nextInput = root._cloneInput(d.input);
        const nextRatios = (nextInput.scroll_sync_ratios && typeof nextInput.scroll_sync_ratios === "object")
            ? root._cloneSection(nextInput.scroll_sync_ratios)
            : {};

        if (Math.abs(clamped - defVal) < 0.001)
            delete nextRatios[key];
        else
            nextRatios[key] = clamped;

        if (Object.keys(nextRatios).length > 0)
            nextInput.scroll_sync_ratios = nextRatios;
        else
            delete nextInput.scroll_sync_ratios;

        root.data = {
            hypr: root._cloneSection(d.hypr),
            input: nextInput,
            power: root._cloneSection(d.power),
            display: root._cloneDisplay(d.display),
            network: root._cloneSection(d.network)
        };
        root._recount();
        root._saveNow();

        root._dispatchScrollSyncEval(
            "pcall(function() require(\"scroll-sync\").set_rule_ratio(\"" + root._escapeLuaString(key) + "\", " + clamped.toFixed(2) + ") end)",
            ""
        );
    }

    function resetScrollSyncRatios(): void {
        const d = root.data || { hypr: {}, input: {}, power: {}, display: {}, network: {} };
        const nextInput = root._cloneInput(d.input);
        delete nextInput.scroll_sync_ratios;
        root.data = {
            hypr: root._cloneSection(d.hypr),
            input: nextInput,
            power: root._cloneSection(d.power),
            display: root._cloneDisplay(d.display),
            network: root._cloneSection(d.network)
        };
        root._recount();
        root._saveNow();

        root._dispatchScrollSyncEval(
            "pcall(function() require(\"scroll-sync\").reset_ratios() end)",
            ""
        );
    }

    function setPower(key, value): void {
        if (!key || String(key).trim().length === 0)
            return;
        const k = String(key).trim();
        const d = root.data || { hypr: {}, input: {}, power: {}, display: {}, network: {} };
        const nextPower = root._cloneSection(d.power);
        nextPower[k] = value;
        root.data = {
            hypr: root._cloneSection(d.hypr),
            input: root._cloneInput(d.input),
            power: nextPower,
            display: root._cloneDisplay(d.display),
            network: root._cloneSection(d.network)
        };
        root._recount();
        root._saveNow();
    }

    function setDisplay(key, value): void {
        if (!key || String(key).trim().length === 0)
            return;
        const k = String(key).trim();
        const d = root.data || { hypr: {}, input: {}, power: {}, display: {}, network: {} };
        const nextDisplay = root._cloneDisplay(d.display);
        nextDisplay[k] = value;
        root.data = {
            hypr: root._cloneSection(d.hypr),
            input: root._cloneInput(d.input),
            power: root._cloneSection(d.power),
            display: nextDisplay,
            network: root._cloneSection(d.network)
        };
        root._recount();
        root._saveNow();
    }

    function setMonitor(monitorName, spec): void {
        const name = (monitorName || "").trim();
        if (name.length === 0 || !spec || typeof spec !== "object")
            return;
        const w = Math.round(Number(spec.width));
        const h = Math.round(Number(spec.height));
        const hz = Math.round(Number(spec.refreshRate) * 100) / 100;
        const sc = Math.round(Number(spec.scale) * 100) / 100;
        if (isNaN(w) || isNaN(h) || isNaN(hz) || isNaN(sc) || w <= 0 || h <= 0 || hz <= 0 || sc <= 0)
            return;

        const d = root.data || { hypr: {}, input: {}, power: {}, display: {}, network: {} };
        const nextDisplay = root._cloneDisplay(d.display);
        const nextMons = (nextDisplay.monitors && typeof nextDisplay.monitors === "object")
            ? nextDisplay.monitors
            : {};
        const entry = {
            width: w,
            height: h,
            refreshRate: hz,
            scale: Math.max(0.5, Math.min(4.0, sc))
        };
        if (spec.transform !== undefined && spec.transform !== null && !isNaN(Number(spec.transform)))
            entry.transform = Math.max(0, Math.min(7, Math.round(Number(spec.transform))));
        if (spec.vrr !== undefined && spec.vrr !== null && !isNaN(Number(spec.vrr)))
            entry.vrr = Math.max(0, Math.min(2, Math.round(Number(spec.vrr))));
        nextMons[name] = entry;
        nextDisplay.monitors = nextMons;

        root.data = {
            hypr: root._cloneSection(d.hypr),
            input: root._cloneInput(d.input),
            power: root._cloneSection(d.power),
            display: nextDisplay,
            network: root._cloneSection(d.network)
        };
        root._recount();
        root._saveNow();
    }

    function setNetwork(key, value): void {
        if (!key || String(key).trim().length === 0)
            return;
        const k = String(key).trim();
        const d = root.data || { hypr: {}, input: {}, power: {}, display: {}, network: {} };
        const nextNetwork = root._cloneSection(d.network);
        nextNetwork[k] = value;
        root.data = {
            hypr: root._cloneSection(d.hypr),
            input: root._cloneInput(d.input),
            power: root._cloneSection(d.power),
            display: root._cloneDisplay(d.display),
            network: nextNetwork
        };
        root._recount();
        root._saveNow();
    }

    function clearAll(): void {
        root.data = { hypr: {}, input: {}, power: {}, display: {}, network: {} };
        root._recount();
        root._saveNow();
        if (!root.reloadProc.running)
            root.reloadProc.running = true;
    }

    function reloadAndReapply(): void {
        if (!root.reloadReapplyProc.running)
            root.reloadReapplyProc.running = true;
    }

    function applyAllOnStartup(): void {
        if (root._startupRequested)
            return;
        root._startupRequested = true;
        if (root.overridesPath.length === 0) {
            root.loaded = true;
            if (root._saveQueued)
                root._saveNow();
            return;
        }
        if (!root.readProc.running) {
            root._readBuffer = "";
            root._readStreamDone = false;
            root._readExited = false;
            root._readExitCode = -1;
            root.readProc.command = ["cat", root.overridesPath];
            root.readProc.running = true;
        }
    }

    function _maybeFinishRead(): void {
        if (!root._readStreamDone || !root._readExited)
            return;
        const exitCode = root._readExitCode;
        const buf = root._readBuffer;
        root._readBuffer = "";
        root._readStreamDone = false;
        root._readExited = false;
        root._readExitCode = -1;
        root._parseLoadedJson(exitCode === 0 ? buf : "");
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
                    const loadedDisplay = root._cloneDisplay(parsed.display);
                    const loadedNetwork = root._cloneSection(parsed.network);

                    // Merge without clobbering any edits made before initial read completed
                    const cur = root.data || { hypr: {}, input: {}, power: {}, display: {}, network: {} };
                    const mergedHypr = root._cloneSection(loadedHypr);
                    const curHKeys = Object.keys(cur.hypr || {});
                    for (let i = 0; i < curHKeys.length; i++)
                        mergedHypr[curHKeys[i]] = cur.hypr[curHKeys[i]];

                    const mergedInput = root._cloneInput(loadedInput);
                    const curI = (cur.input && typeof cur.input === "object") ? cur.input : {};
                    const curIKeys = Object.keys(curI);
                    for (let j = 0; j < curIKeys.length; j++) {
                        const ik = curIKeys[j];
                        if (ik === "scroll_sync_ratios" && curI.scroll_sync_ratios && typeof curI.scroll_sync_ratios === "object") {
                            const mergedRatios = (mergedInput.scroll_sync_ratios && typeof mergedInput.scroll_sync_ratios === "object")
                                ? root._cloneSection(mergedInput.scroll_sync_ratios)
                                : {};
                            const crKeys = Object.keys(curI.scroll_sync_ratios);
                            for (let r = 0; r < crKeys.length; r++) {
                                const rk = crKeys[r];
                                if (root.scrollSyncRuleDefaults[rk] !== undefined)
                                    mergedRatios[rk] = curI.scroll_sync_ratios[rk];
                            }
                            if (Object.keys(mergedRatios).length > 0)
                                mergedInput.scroll_sync_ratios = mergedRatios;
                        } else {
                            mergedInput[ik] = curI[ik];
                        }
                    }

                    const mergedPower = root._cloneSection(loadedPower);
                    const curPKeys = Object.keys(cur.power || {});
                    for (let k = 0; k < curPKeys.length; k++)
                        mergedPower[curPKeys[k]] = cur.power[curPKeys[k]];

                    const mergedDisplay = root._cloneDisplay(loadedDisplay);
                    const curD = (cur.display && typeof cur.display === "object") ? cur.display : {};
                    const curDKeys = Object.keys(curD);
                    for (let m = 0; m < curDKeys.length; m++) {
                        const dk = curDKeys[m];
                        if (dk === "monitors" && curD.monitors && typeof curD.monitors === "object") {
                            const mergedMons = (mergedDisplay.monitors && typeof mergedDisplay.monitors === "object")
                                ? mergedDisplay.monitors
                                : {};
                            const cmKeys = Object.keys(curD.monitors);
                            for (let n = 0; n < cmKeys.length; n++)
                                mergedMons[cmKeys[n]] = root._cloneSection(curD.monitors[cmKeys[n]]);
                            mergedDisplay.monitors = mergedMons;
                        } else {
                            mergedDisplay[dk] = curD[dk];
                        }
                    }

                    const mergedNetwork = root._cloneSection(loadedNetwork);
                    const curNKeys = Object.keys(cur.network || {});
                    for (let q = 0; q < curNKeys.length; q++)
                        mergedNetwork[curNKeys[q]] = cur.network[curNKeys[q]];

                    root.data = {
                        hypr: mergedHypr,
                        input: mergedInput,
                        power: mergedPower,
                        display: mergedDisplay,
                        network: mergedNetwork
                    };
                    root._recount();
                }
            } catch (e) {
                // Corrupt or unreadable state file: leave defaults untouched
            }
        }
        root.loaded = true;
        if (root._saveQueued)
            root._saveNow();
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
        let scrollSyncVal = "";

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
                scrollSyncVal = v;
            }
        }

        const ratioEntries = [];
        const savedRatios = (inp.scroll_sync_ratios && typeof inp.scroll_sync_ratios === "object")
            ? inp.scroll_sync_ratios
            : null;
        if (savedRatios) {
            const allowKeys = Object.keys(root.scrollSyncRuleDefaults);
            for (let r = 0; r < allowKeys.length; r++) {
                const rk = allowKeys[r];
                if (savedRatios[rk] === undefined)
                    continue;
                const num = Number(savedRatios[rk]);
                if (isNaN(num))
                    continue;
                const clamped = Math.max(0.05, Math.min(3.0, Math.round(num * 100) / 100));
                ratioEntries.push('["' + root._escapeLuaString(rk) + '"] = ' + clamped.toFixed(2));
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

        if (topSections.length === 0 && scrollSyncVal.length === 0 && ratioEntries.length === 0)
            return { luaExpr: "", batchStr: "" };

        const luaParts = [];
        if (topSections.length > 0)
            luaParts.push("hl.config({ " + topSections.join(", ") + " })");
        if (scrollSyncVal.length > 0 || ratioEntries.length > 0) {
            const baseArg = scrollSyncVal.length > 0 ? scrollSyncVal : "nil";
            const ratiosArg = ratioEntries.length > 0 ? ("{ " + ratioEntries.join(", ") + " }") : "nil";
            luaParts.push("pcall(function() require(\"scroll-sync\").set_state(" + baseArg + ", " + ratiosArg + ") end)");
        }

        return {
            luaExpr: luaParts.join("; "),
            batchStr: kwBatch.join(";")
        };
    }

    function _buildMonitorRestoreCommand(liveMon, saved): var {
        const name = String(liveMon.name || "").trim();
        const w = Math.round(Number(saved.width));
        const h = Math.round(Number(saved.height));
        const hzNum = Number(saved.refreshRate);
        const scaleVal = Math.max(0.5, Math.min(4.0, Math.round(Number(saved.scale) * 100) / 100));
        if (name.length === 0 || isNaN(w) || isNaN(h) || isNaN(hzNum) || isNaN(scaleVal) || w <= 0 || h <= 0 || hzNum <= 0)
            return null;

        const liveW = Number(liveMon.width || 0);
        const liveH = Number(liveMon.height || 0);
        const liveHz = Number(liveMon.refreshRate || 0);
        const liveScale = Number(liveMon.scale || 1);
        const liveTransform = Math.max(0, Math.min(7, Math.round(Number(liveMon.transform || 0))));
        const liveVrr = (typeof liveMon.vrr === "number")
            ? Math.max(0, Math.min(2, Math.round(liveMon.vrr)))
            : (liveMon.vrr ? 1 : 0);

        const transformVal = (saved.transform !== undefined && saved.transform !== null && !isNaN(Number(saved.transform)))
            ? Math.max(0, Math.min(7, Math.round(Number(saved.transform))))
            : liveTransform;
        const vrrVal = (saved.vrr !== undefined && saved.vrr !== null && !isNaN(Number(saved.vrr)))
            ? Math.max(0, Math.min(2, Math.round(Number(saved.vrr))))
            : liveVrr;

        if (liveW === w
            && liveH === h
            && Math.abs(liveHz - hzNum) < 0.5
            && Math.abs(liveScale - scaleVal) < 0.02
            && liveTransform === transformVal
            && liveVrr === vrrVal)
            return null;

        const modeStr = w + "x" + h + "@" + hzNum.toFixed(2);
        const posStr = Math.round(Number(liveMon.x || 0)) + "x" + Math.round(Number(liveMon.y || 0));
        const curFmt = String(liveMon.currentFormat || "");
        const bitdepthVal = /(2101010|101010)/.test(curFmt) ? 10 : 8;
        const cmStr = String(liveMon.colorManagementPreset || "srgb").trim() || "srgb";
        const sdrBright = (liveMon.sdrBrightness !== undefined && !isNaN(Number(liveMon.sdrBrightness)))
            ? Math.max(0.1, Math.min(4.0, Math.round(Number(liveMon.sdrBrightness) * 100) / 100))
            : 1.0;
        const sdrSat = (liveMon.sdrSaturation !== undefined && !isNaN(Number(liveMon.sdrSaturation)))
            ? Math.max(0.0, Math.min(4.0, Math.round(Number(liveMon.sdrSaturation) * 100) / 100))
            : 1.0;

        const outEsc = root._escapeLuaString(name);
        const modeEsc = root._escapeLuaString(modeStr);
        const posEsc = root._escapeLuaString(posStr);
        const cmEsc = root._escapeLuaString(cmStr);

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
            name,
            modeStr,
            posStr,
            String(scaleVal),
            "transform", String(transformVal),
            "bitdepth", String(bitdepthVal),
            "cm", cmStr,
            "sdrbrightness", String(sdrBright),
            "sdrsaturation", String(sdrSat),
            "vrr", String(vrrVal)
        ];

        return {
            luaExpr: "hl.monitor({ " + luaFields.join(", ") + " })",
            keywordArg: kwParts.join(",")
        };
    }

    function _dispatchNextMonitorRestore(): void {
        if (root.monApplyProc.running)
            return;
        if (!Array.isArray(root._pendingMonitorCmds) || root._pendingMonitorCmds.length === 0)
            return;
        const nextList = root._pendingMonitorCmds.slice();
        const item = nextList.shift();
        root._pendingMonitorCmds = nextList;
        if (!item || !item.luaExpr) {
            root._dispatchNextMonitorRestore();
            return;
        }
        root._monApplyCurrentFallback = item.keywordArg || "";
        root._monApplyUsedFallback = false;
        root._monApplyOutBuffer = "";
        root._monApplyStreamDone = false;
        root._monApplyExited = false;
        root.monApplyProc.command = ["hyprctl", "eval", item.luaExpr];
        root.monApplyProc.running = true;
    }

    function _maybeFinishMonitorQuery(): void {
        if (!root._monQueryStreamDone || !root._monQueryExited)
            return;
        const exitCode = root._monQueryExitCode;
        const rawText = root._monQueryBuffer;
        root._monQueryBuffer = "";
        root._monQueryStreamDone = false;
        root._monQueryExited = false;
        root._monQueryExitCode = -1;

        if (exitCode !== 0)
            return;
        const savedMons = (root.data && root.data.display && root.data.display.monitors && typeof root.data.display.monitors === "object")
            ? root.data.display.monitors
            : null;
        if (!savedMons)
            return;

        try {
            const liveList = JSON.parse((rawText || "[]").trim());
            if (!Array.isArray(liveList))
                return;
            const queue = [];
            for (let i = 0; i < liveList.length; i++) {
                const m = liveList[i];
                if (!m || m.disabled || !m.name)
                    continue;
                const saved = savedMons[String(m.name)];
                if (!saved || typeof saved !== "object")
                    continue;
                const cmd = root._buildMonitorRestoreCommand(m, saved);
                if (cmd)
                    queue.push(cmd);
            }
            if (queue.length > 0) {
                root._pendingMonitorCmds = queue;
                root._dispatchNextMonitorRestore();
            }
        } catch (e) {}
    }

    function _isTouchpadName(name): bool {
        const lower = String(name || "").trim().toLowerCase();
        return lower.indexOf("touchpad") !== -1
            || lower.indexOf("trackpad") !== -1
            || lower.indexOf("glidepoint") !== -1;
    }

    function _applyTouchpadDeviceOverrides(): void {
        const inp = (root.data && root.data.input && typeof root.data.input === "object")
            ? root.data.input
            : null;
        if (!inp || (inp["touchpad.sensitivity"] === undefined && inp["touchpad.accel_profile"] === undefined))
            return;
        if (root.devQueryProc.running || root.touchpadApplyProc.running) {
            root._tpDeviceApplyQueued = true;
            return;
        }
        root._tpDeviceApplyQueued = false;
        root._devQueryBuffer = "";
        root._devQueryStreamDone = false;
        root._devQueryExited = false;
        root._devQueryExitCode = -1;
        root.devQueryProc.running = true;
    }

    function _maybeFinishDeviceQuery(): void {
        if (!root._devQueryStreamDone || !root._devQueryExited)
            return;
        const exitCode = root._devQueryExitCode;
        const rawText = root._devQueryBuffer;
        root._devQueryBuffer = "";
        root._devQueryStreamDone = false;
        root._devQueryExited = false;
        root._devQueryExitCode = -1;

        if (exitCode !== 0)
            return;
        const inp = (root.data && root.data.input && typeof root.data.input === "object")
            ? root.data.input
            : null;
        if (!inp)
            return;

        let hasSens = false;
        let sensStr = "";
        if (inp["touchpad.sensitivity"] !== undefined) {
            const num = Number(inp["touchpad.sensitivity"]);
            if (!isNaN(num)) {
                hasSens = true;
                sensStr = Math.max(-1.0, Math.min(1.0, Math.round(num * 10) / 10)).toFixed(1);
            }
        }
        let hasAccel = false;
        let accelStr = "";
        if (inp["touchpad.accel_profile"] !== undefined) {
            const p = String(inp["touchpad.accel_profile"]).trim().toLowerCase();
            if (p === "flat" || p === "adaptive") {
                hasAccel = true;
                accelStr = p;
            }
        }
        if (!hasSens && !hasAccel)
            return;

        try {
            const parsed = JSON.parse((rawText || "{}").trim());
            const mice = Array.isArray(parsed.mice) ? parsed.mice : [];
            const luaCalls = [];
            const kwBatch = [];
            for (let i = 0; i < mice.length; i++) {
                const m = mice[i];
                if (!m || !m.name)
                    continue;
                const devName = String(m.name).trim();
                if (!root._isTouchpadName(devName))
                    continue;

                const fields = ['name = "' + root._escapeLuaString(devName) + '"'];
                if (hasSens) {
                    fields.push("sensitivity = " + sensStr);
                    kwBatch.push("keyword device[" + devName + "]:sensitivity " + sensStr);
                }
                if (hasAccel) {
                    fields.push('accel_profile = "' + root._escapeLuaString(accelStr) + '"');
                    kwBatch.push("keyword device[" + devName + "]:accel_profile " + accelStr);
                }
                luaCalls.push("hl.device({ " + fields.join(", ") + " })");
            }

            if (luaCalls.length > 0 && !root.touchpadApplyProc.running) {
                root._tpApplyFallbackBatch = kwBatch.join(";");
                root._tpApplyUsedFallback = false;
                root._tpApplyOutBuffer = "";
                root._tpApplyStreamDone = false;
                root._tpApplyExited = false;
                root.touchpadApplyProc.command = ["hyprctl", "eval", luaCalls.join("; ")];
                root.touchpadApplyProc.running = true;
            }
        } catch (e) {}
    }

    function _maybeFinishTouchpadApply(): void {
        if (!root._tpApplyStreamDone || !root._tpApplyExited)
            return;
        const outText = (root._tpApplyOutBuffer || "").trim().toLowerCase();
        root._tpApplyOutBuffer = "";
        root._tpApplyStreamDone = false;
        root._tpApplyExited = false;

        if (!root._tpApplyUsedFallback
            && outText.indexOf("unknown request") !== -1
            && root._tpApplyFallbackBatch.length > 0) {
            root._tpApplyUsedFallback = true;
            root.touchpadApplyProc.command = ["hyprctl", "--batch", root._tpApplyFallbackBatch];
            root.touchpadApplyProc.running = true;
            return;
        }
        if (root._tpDeviceApplyQueued)
            root._applyTouchpadDeviceOverrides();
    }

    function _maybeFinishScrollSyncApply(): void {
        if (!root._scrollApplyStreamDone || !root._scrollApplyExited)
            return;
        const outText = (root._scrollApplyOutBuffer || "").trim().toLowerCase();
        root._scrollApplyOutBuffer = "";
        root._scrollApplyStreamDone = false;
        root._scrollApplyExited = false;

        if (!root._scrollApplyUsedFallback
            && outText.indexOf("unknown request") !== -1
            && root._scrollApplyFallbackKw.length > 0) {
            root._scrollApplyUsedFallback = true;
            root.scrollSyncApplyProc.command = ["hyprctl", "keyword", "input:touchpad:scroll_factor", root._scrollApplyFallbackKw];
            root.scrollSyncApplyProc.running = true;
            return;
        }

        if (root._scrollSyncPendingLua.length > 0) {
            const nextLua = root._scrollSyncPendingLua;
            const nextKw = root._scrollSyncPendingFallbackKw;
            root._scrollSyncPendingLua = "";
            root._scrollSyncPendingFallbackKw = "";
            root._dispatchScrollSyncEval(nextLua, nextKw);
        }
    }

    function _maybeFinishHyprApply(): void {
        if (!root._hyprStreamDone || !root._hyprExited)
            return;
        const outText = (root._hyprOutBuffer || "").trim().toLowerCase();
        root._hyprOutBuffer = "";
        root._hyprStreamDone = false;
        root._hyprExited = false;

        if (!root._hyprUsedFallback
            && outText.indexOf("unknown request") !== -1
            && root._hyprFallbackBatch.length > 0) {
            root._hyprUsedFallback = true;
            root.hyprApplyProc.command = ["hyprctl", "--batch", root._hyprFallbackBatch];
            root.hyprApplyProc.running = true;
        }
    }

    function _maybeFinishMonitorApply(): void {
        if (!root._monApplyStreamDone || !root._monApplyExited)
            return;
        const outText = (root._monApplyOutBuffer || "").trim().toLowerCase();
        root._monApplyOutBuffer = "";
        root._monApplyStreamDone = false;
        root._monApplyExited = false;

        if (!root._monApplyUsedFallback
            && outText.indexOf("unknown request") !== -1
            && root._monApplyCurrentFallback.length > 0) {
            root._monApplyUsedFallback = true;
            root.monApplyProc.command = ["hyprctl", "keyword", "monitor", root._monApplyCurrentFallback];
            root.monApplyProc.running = true;
            return;
        }
        root._dispatchNextMonitorRestore();
    }

    function _applyLoadedOverrides(): void {
        if (!root._appliedHyprInput) {
            root._appliedHyprInput = true;
            const cmds = root._buildHyprCommands();
            if (cmds.luaExpr.length > 0 && !root.hyprApplyProc.running) {
                root._hyprFallbackBatch = cmds.batchStr;
                root._hyprUsedFallback = false;
                root._hyprOutBuffer = "";
                root._hyprStreamDone = false;
                root._hyprExited = false;
                root.hyprApplyProc.command = ["hyprctl", "eval", cmds.luaExpr];
                root.hyprApplyProc.running = true;
            }
        }

        if (!root._appliedTouchpadDevice) {
            root._appliedTouchpadDevice = true;
            root._applyTouchpadDeviceOverrides();
        }

        if (!root._appliedMonitors) {
            root._appliedMonitors = true;
            const savedMons = (root.data && root.data.display && root.data.display.monitors && typeof root.data.display.monitors === "object")
                ? root.data.display.monitors
                : null;
            if (savedMons && Object.keys(savedMons).length > 0 && !root.monQueryProc.running) {
                root._monQueryBuffer = "";
                root._monQueryStreamDone = false;
                root._monQueryExited = false;
                root._monQueryExitCode = -1;
                root.monQueryProc.running = true;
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

        if (!root._appliedBluetooth) {
            root._appliedBluetooth = true;
            const net = (root.data && root.data.network && typeof root.data.network === "object")
                ? root.data.network
                : null;
            if (net && typeof net.bluetoothPowered === "boolean" && !root.btApplyProc.running) {
                root.btApplyProc.command = [
                    "sh",
                    "-c",
                    "if command -v bluetoothctl >/dev/null 2>&1; then bluetoothctl power \"$1\" >/dev/null 2>&1 || true; fi",
                    "--",
                    net.bluetoothPowered ? "on" : "off"
                ];
                root.btApplyProc.running = true;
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

    readonly property Timer reloadReapplyTimer: Timer {
        interval: 150
        repeat: false
        onTriggered: {
            root._appliedHyprInput = false;
            root._appliedTouchpadDevice = false;
            root._appliedMonitors = false;
            if (root.loaded)
                root._applyLoadedOverrides();
        }
    }

    readonly property Process readProc: Process {
        stdout: StdioCollector {
            id: readOut
            onStreamFinished: {
                root._readBuffer = readOut.text;
                root._readStreamDone = true;
                root._maybeFinishRead();
            }
        }
        onExited: function(exitCode) {
            root._readExitCode = exitCode;
            root._readExited = true;
            root._maybeFinishRead();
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
            onStreamFinished: {
                root._hyprOutBuffer = hyprApplyOut.text;
                root._hyprStreamDone = true;
                root._maybeFinishHyprApply();
            }
        }
        onExited: {
            root._hyprExited = true;
            root._maybeFinishHyprApply();
        }
    }

    readonly property Process monQueryProc: Process {
        command: ["hyprctl", "monitors", "-j"]
        stdout: StdioCollector {
            id: monQueryOut
            onStreamFinished: {
                root._monQueryBuffer = monQueryOut.text;
                root._monQueryStreamDone = true;
                root._maybeFinishMonitorQuery();
            }
        }
        onExited: function(exitCode) {
            root._monQueryExitCode = exitCode;
            root._monQueryExited = true;
            root._maybeFinishMonitorQuery();
        }
    }

    readonly property Process monApplyProc: Process {
        stdout: StdioCollector {
            id: monApplyOut
            onStreamFinished: {
                root._monApplyOutBuffer = monApplyOut.text;
                root._monApplyStreamDone = true;
                root._maybeFinishMonitorApply();
            }
        }
        onExited: {
            root._monApplyExited = true;
            root._maybeFinishMonitorApply();
        }
    }

    readonly property Process devQueryProc: Process {
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            id: devQueryOut
            onStreamFinished: {
                root._devQueryBuffer = devQueryOut.text;
                root._devQueryStreamDone = true;
                root._maybeFinishDeviceQuery();
            }
        }
        onExited: function(exitCode) {
            root._devQueryExitCode = exitCode;
            root._devQueryExited = true;
            root._maybeFinishDeviceQuery();
        }
    }

    readonly property Process touchpadApplyProc: Process {
        stdout: StdioCollector {
            id: tpApplyOut
            onStreamFinished: {
                root._tpApplyOutBuffer = tpApplyOut.text;
                root._tpApplyStreamDone = true;
                root._maybeFinishTouchpadApply();
            }
        }
        onExited: {
            root._tpApplyExited = true;
            root._maybeFinishTouchpadApply();
        }
    }

    readonly property Process scrollSyncApplyProc: Process {
        stdout: StdioCollector {
            id: scrollApplyOut
            onStreamFinished: {
                root._scrollApplyOutBuffer = scrollApplyOut.text;
                root._scrollApplyStreamDone = true;
                root._maybeFinishScrollSyncApply();
            }
        }
        onExited: {
            root._scrollApplyExited = true;
            root._maybeFinishScrollSyncApply();
        }
    }

    readonly property Process powerProfileApplyProc: Process {}

    readonly property Process fanBoostApplyProc: Process {}

    readonly property Process nightLightApplyProc: Process {}

    readonly property Process btApplyProc: Process {}

    readonly property Process reloadProc: Process {
        command: ["hyprctl", "reload"]
        onExited: root.overridesReset()
    }

    readonly property Process reloadReapplyProc: Process {
        command: ["hyprctl", "reload"]
        onExited: root.reloadReapplyTimer.restart()
    }
}
