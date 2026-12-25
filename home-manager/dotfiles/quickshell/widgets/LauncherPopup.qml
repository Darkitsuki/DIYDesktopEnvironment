pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts
import ".."
import "../services"

PanelWindow {
    id: root

    property bool isOpen: false
    property bool windowPinned: false
    property bool forceHideNow: false
    property bool temporarilyUnfocusedForPaste: false

    property string activeMode: "apps" // "apps" | "clipboard"
    property string viewMode: "list"   // "list" | "grid"
    property int selectedIndex: 0

    property real dragOffsetX: 0
    property real dragOffsetY: 0

    property var pinnedAppIds: ({})
    property var pinnedClipboardKeys: ({})
    property var hiddenAppIds: ({})
    readonly property int hiddenAppCount: Object.keys(root.hiddenAppIds).length
    property string pendingHiddenSavePayload: ""
    readonly property string appsSubMode: {
        if (root.activeMode !== "apps")
            return "";
        const trimmedStart = (searchInput.text || "").replace(/^\s+/, "");
        if (trimmedStart.startsWith(">"))
            return "command";
        if (trimmedStart.startsWith("@"))
            return "window";
        if (trimmedStart.startsWith("?"))
            return "web";
        if (/^f\s+/i.test(trimmedStart) || trimmedStart.startsWith("~/") || trimmedStart.startsWith("/"))
            return "file";
        if (trimmedStart.toLowerCase().startsWith(":hidden"))
            return "hidden";
        return "apps";
    }
    readonly property bool showingHiddenApps: root.appsSubMode === "hidden"
    readonly property bool inCommandMode: root.appsSubMode === "command"
    readonly property bool inWindowMode: root.appsSubMode === "window"
    readonly property bool inWebMode: root.appsSubMode === "web"
    readonly property bool inFileMode: root.appsSubMode === "file"
    property var appUsageMap: ({})
    property string pendingUsageSavePayload: ""
    property var openWindows: []
    property bool windowsLoading: false
    property bool windowsRefreshPending: false
    property var fileResults: []
    property bool fileSearchLoading: false
    property string fileSearchError: ""
    property string fileSearchStatusHint: ""
    property int fileSearchSeq: 0
    property int activeFileSearchSeq: 0
    property bool fileSearchPendingRestart: false
    property var pendingFileSearchCommand: []
    property string pendingFileSearchBackend: ""
    property string activeFileSearchBackend: ""
    property var clipboardEntries: []
    property bool clipboardLoading: false
    property var decodedPreviews: ({})
    property int previewRevision: 0
    property var previewQueue: []
    property string activePreviewId: ""
    property string activePreviewOutPath: ""

    property bool contextMenuOpen: false
    property string contextMenuKind: ""
    property var contextMenuItem: null
    property real contextMenuAnchorX: 0
    property real contextMenuAnchorY: 0

    readonly property string stateDir: ShellConfig.stateDir
    readonly property string appPinsFilePath: stateDir.length > 0 ? (stateDir + "/launcher-pins.json") : ""
    readonly property string clipPinsFilePath: stateDir.length > 0 ? (stateDir + "/clipboard-pins.json") : ""
    readonly property string hiddenAppsFilePath: stateDir.length > 0 ? (stateDir + "/launcher-hidden.json") : ""
    readonly property string usageFilePath: stateDir.length > 0 ? (stateDir + "/launcher-usage.json") : ""
    readonly property string legacyAppPinsFilePath: EnvConfig.homeDir.length > 0 ? (EnvConfig.homeDir + "/.local/state/quickshell-launcher-pins.json") : ""
    readonly property string legacyClipPinsFilePath: EnvConfig.homeDir.length > 0 ? (EnvConfig.homeDir + "/.local/state/quickshell-clipboard-pins.json") : ""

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

    Component.onCompleted: {
        loadAppPins();
        loadClipPins();
        loadHiddenApps();
        loadAppUsage();
    }

    onAppsSubModeChanged: {
        root.selectedIndex = 0;
        if (root.appsSubMode === "window")
            root.refreshOpenWindows();
        if (root.appsSubMode === "file" && root.isOpen) {
            root.scheduleFileSearch();
        } else {
            fileSearchDebounceTimer.stop();
            root.fileSearchPendingRestart = false;
            if (fileSearchProc.running)
                fileSearchProc.running = false;
            root.fileSearchLoading = false;
        }
    }

    onIsOpenChanged: {
        if (!root.isOpen) {
            fileSearchDebounceTimer.stop();
            root.fileSearchPendingRestart = false;
            if (fileSearchProc.running)
                fileSearchProc.running = false;
            root.fileSearchLoading = false;
        }
    }

    onActiveItemsChanged: {
        const len = root.activeItems ? root.activeItems.length : 0;
        if (len === 0) {
            if (root.selectedIndex !== 0)
                root.selectedIndex = 0;
        } else if (root.selectedIndex >= len) {
            root.selectedIndex = len - 1;
        }
    }

    // -------------------------------------------------------------------------
    // Safe Arithmetic Evaluator (no eval)
    // -------------------------------------------------------------------------
    function evaluateExpression(rawText) {
        if (!rawText)
            return null;
        const trimmed = rawText.trim();
        if (!trimmed)
            return null;

        const explicit = trimmed.startsWith("=");
        let expr = explicit ? trimmed.slice(1).trim() : trimmed;
        if (!expr)
            return null;

        // Require at least one arithmetic operator or parenthesis unless prefixed with '='
        if (!explicit) {
            if (!/[+\-*/%^()]/.test(expr))
                return null;
            if (!/^[0-9.(+\-\s]/.test(expr))
                return null;
            if (!/^[0-9+\-*/%^().\s]+$/.test(expr))
                return null;
        }

        const normalized = expr.replace(/\*\*/g, "^");
        const tokens = tokenizeMath(normalized);
        if (!tokens || tokens.length === 0)
            return null;

        const state = { pos: 0, tokens: tokens };
        const value = parseAddSub(state);
        if (value === null || state.pos !== tokens.length || !Number.isFinite(value))
            return null;

        const formatted = Math.abs(value - Math.round(value)) < 1e-12
            ? Math.round(value).toString()
            : Number(value.toFixed(10)).toString();

        return {
            expr: expr,
            result: formatted,
            explicit: explicit
        };
    }

    function tokenizeMath(str) {
        const tokens = [];
        let i = 0;
        while (i < str.length) {
            const ch = str[i];
            if (ch === " " || ch === "\t") {
                i++;
                continue;
            }
            if ((ch >= "0" && ch <= "9") || ch === ".") {
                let numStr = "";
                let dots = 0;
                while (i < str.length && ((str[i] >= "0" && str[i] <= "9") || str[i] === ".")) {
                    if (str[i] === ".")
                        dots++;
                    if (dots > 1)
                        return null;
                    numStr += str[i];
                    i++;
                }
                if (numStr === ".")
                    return null;
                const val = Number(numStr);
                if (!Number.isFinite(val))
                    return null;
                tokens.push({ type: "num", value: val });
                continue;
            }
            if ((ch >= "a" && ch <= "z") || (ch >= "A" && ch <= "Z")) {
                let ident = "";
                while (i < str.length && ((str[i] >= "a" && str[i] <= "z") || (str[i] >= "A" && str[i] <= "Z"))) {
                    ident += str[i].toLowerCase();
                    i++;
                }
                if (ident === "pi")
                    tokens.push({ type: "num", value: Math.PI });
                else if (ident === "e")
                    tokens.push({ type: "num", value: Math.E });
                else if (ident === "sqrt" || ident === "abs" || ident === "round" || ident === "floor" || ident === "ceil")
                    tokens.push({ type: "fn", value: ident });
                else
                    return null;
                continue;
            }
            if ("+-*/%^()".indexOf(ch) !== -1) {
                tokens.push({ type: "op", value: ch });
                i++;
                continue;
            }
            return null;
        }
        return tokens;
    }

    function parseAddSub(state) {
        let left = parseMulDiv(state);
        if (left === null)
            return null;
        while (state.pos < state.tokens.length) {
            const tok = state.tokens[state.pos];
            if (tok.type === "op" && (tok.value === "+" || tok.value === "-")) {
                state.pos++;
                const right = parseMulDiv(state);
                if (right === null)
                    return null;
                left = tok.value === "+" ? (left + right) : (left - right);
            } else {
                break;
            }
        }
        return left;
    }

    function parseMulDiv(state) {
        let left = parsePower(state);
        if (left === null)
            return null;
        while (state.pos < state.tokens.length) {
            const tok = state.tokens[state.pos];
            if (tok.type === "op" && (tok.value === "*" || tok.value === "/" || tok.value === "%")) {
                state.pos++;
                const right = parsePower(state);
                if (right === null)
                    return null;
                if (tok.value === "*")
                    left = left * right;
                else if (tok.value === "/") {
                    if (right === 0)
                        return null;
                    left = left / right;
                } else {
                    if (right === 0)
                        return null;
                    left = left % right;
                }
            } else {
                break;
            }
        }
        return left;
    }

    function parsePower(state) {
        const base = parseUnary(state);
        if (base === null)
            return null;
        if (state.pos < state.tokens.length) {
            const tok = state.tokens[state.pos];
            if (tok.type === "op" && tok.value === "^") {
                state.pos++;
                const exp = parsePower(state);
                if (exp === null)
                    return null;
                return Math.pow(base, exp);
            }
        }
        return base;
    }

    function parseUnary(state) {
        if (state.pos < state.tokens.length) {
            const tok = state.tokens[state.pos];
            if (tok.type === "op" && (tok.value === "+" || tok.value === "-")) {
                state.pos++;
                const inner = parseUnary(state);
                if (inner === null)
                    return null;
                return tok.value === "-" ? -inner : inner;
            }
        }
        return parsePrimary(state);
    }

    function parsePrimary(state) {
        if (state.pos >= state.tokens.length)
            return null;
        const tok = state.tokens[state.pos];
        if (tok.type === "num") {
            state.pos++;
            return tok.value;
        }
        if (tok.type === "fn") {
            state.pos++;
            if (state.pos >= state.tokens.length || state.tokens[state.pos].type !== "op" || state.tokens[state.pos].value !== "(")
                return null;
            state.pos++;
            const arg = parseAddSub(state);
            if (arg === null || state.pos >= state.tokens.length || state.tokens[state.pos].type !== "op" || state.tokens[state.pos].value !== ")")
                return null;
            state.pos++;
            if (tok.value === "sqrt")
                return arg < 0 ? null : Math.sqrt(arg);
            if (tok.value === "abs")
                return Math.abs(arg);
            if (tok.value === "round")
                return Math.round(arg);
            if (tok.value === "floor")
                return Math.floor(arg);
            if (tok.value === "ceil")
                return Math.ceil(arg);
            return null;
        }
        if (tok.type === "op" && tok.value === "(") {
            state.pos++;
            const inner = parseAddSub(state);
            if (inner === null || state.pos >= state.tokens.length || state.tokens[state.pos].type !== "op" || state.tokens[state.pos].value !== ")")
                return null;
            state.pos++;
            return inner;
        }
        return null;
    }

    readonly property var calcMatch: (root.inCommandMode || root.inWindowMode || root.inWebMode || root.inFileMode || root.showingHiddenApps)
        ? null
        : root.evaluateExpression(searchInput.text)
    readonly property bool calcTakesEnter: calcMatch !== null && (calcMatch.explicit || root.filteredApps.length === 0)

    // -------------------------------------------------------------------------
    // Deterministic Pure-JS Fuzzy Matcher
    // -------------------------------------------------------------------------
    function isWordBoundary(str, idx) {
        if (idx <= 0)
            return true;
        const prev = str[idx - 1];
        if (prev === " " || prev === "-" || prev === "_" || prev === "." || prev === "/" || prev === ":" || prev === "&")
            return true;
        const ch = str[idx];
        return (ch >= "A" && ch <= "Z") && (prev >= "a" && prev <= "z");
    }

    function fuzzyScore(rawQuery, rawText, allowSubsequence) {
        if (!rawQuery || !rawText)
            return 0;
        const q = String(rawQuery).trim().toLowerCase();
        const orig = String(rawText);
        const t = orig.toLowerCase();
        if (q.length === 0 || t.length === 0 || q.length > t.length)
            return 0;

        if (t === q)
            return 1000;

        if (t.startsWith(q))
            return 850 - Math.min(80, t.length - q.length);

        let searchFrom = 0;
        let firstIdx = -1;
        while (searchFrom <= t.length - q.length) {
            const idx = t.indexOf(q, searchFrom);
            if (idx === -1)
                break;
            if (firstIdx === -1)
                firstIdx = idx;
            if (isWordBoundary(orig, idx))
                return 700 - Math.min(80, idx) - Math.min(40, t.length - q.length);
            searchFrom = idx + 1;
        }

        if (firstIdx !== -1)
            return 520 - Math.min(100, firstIdx * 2) - Math.min(40, t.length - q.length);

        if (allowSubsequence === false)
            return 0;

        // Ordered subsequence match (e.g. "ag" -> "Antigravity")
        let qi = 0;
        let prevMatch = -1;
        let score = 180;
        let gaps = 0;
        let boundaryHits = 0;
        for (let ti = 0; ti < t.length && qi < q.length; ti++) {
            if (t[ti] === q[qi]) {
                if (ti === 0) {
                    score += 30;
                    boundaryHits++;
                } else if (isWordBoundary(orig, ti)) {
                    score += 24;
                    boundaryHits++;
                }
                if (prevMatch !== -1) {
                    if (ti === prevMatch + 1)
                        score += 18;
                    else
                        gaps += (ti - prevMatch - 1);
                }
                prevMatch = ti;
                qi++;
            }
        }
        if (qi !== q.length)
            return 0;

        if (gaps > Math.max(6, q.length * 3))
            return 0;
        if (q.length >= 3 && boundaryHits === 0)
            return 0;

        score -= Math.min(110, gaps * 2);
        score -= Math.min(40, t.length - q.length);
        if (score <= 0)
            return 0;
        return Math.min(350, score);
    }

    function fuzzyMultiFieldScore(rawQuery, weightedFields) {
        if (!rawQuery || !weightedFields || weightedFields.length === 0)
            return 0;
        const q = String(rawQuery).trim().toLowerCase();
        if (q.length === 0)
            return 0;

        const bestForToken = function(tok) {
            let best = 0;
            for (let i = 0; i < weightedFields.length; i++) {
                const f = weightedFields[i];
                if (!f || !f.text)
                    continue;
                const s = root.fuzzyScore(tok, f.text, f.subseq !== false) * (f.weight || 1.0);
                if (s > best)
                    best = s;
            }
            return best;
        };

        const tokens = q.split(/\s+/).filter(function(tok) { return tok.length > 0; });
        if (tokens.length <= 1)
            return bestForToken(tokens[0] || q);

        let sum = 0;
        for (let i = 0; i < tokens.length; i++) {
            const s = bestForToken(tokens[i]);
            if (s <= 0)
                return 0;
            sum += s;
        }
        const avg = sum / tokens.length;
        return Math.max(avg, bestForToken(q));
    }

    // -------------------------------------------------------------------------
    // Persistent App/Clipboard Pinning & Hidden Apps
    // -------------------------------------------------------------------------
    function loadAppPins() {
        if (appPinsLoadProc.running || (root.appPinsFilePath.length === 0 && root.legacyAppPinsFilePath.length === 0))
            return;
        appPinsLoadProc.command = [
            "sh", "-c",
            "if [ -n \"$1\" ] && [ -r \"$1\" ]; then cat \"$1\"; elif [ -n \"$2\" ] && [ -r \"$2\" ]; then cat \"$2\"; else printf '[]'; fi",
            "_", root.appPinsFilePath, root.legacyAppPinsFilePath
        ];
        appPinsLoadProc.running = true;
    }

    function saveAppPins(pinsMap) {
        if (root.appPinsFilePath.length === 0)
            return;
        const payload = JSON.stringify(Object.keys(pinsMap));
        appPinsSaveProc.command = [
            "sh", "-c",
            "mkdir -p \"$(dirname \"$1\")\" && printf '%s\\n' \"$2\" > \"$1\"",
            "_", root.appPinsFilePath, payload
        ];
        appPinsSaveProc.running = true;
    }

    function toggleAppPin(appItem) {
        if (!appItem || !appItem.id)
            return;
        const updated = Object.assign({}, root.pinnedAppIds);
        if (updated[appItem.id])
            delete updated[appItem.id];
        else
            updated[appItem.id] = true;
        root.pinnedAppIds = updated;
        saveAppPins(updated);
    }

    function loadClipPins() {
        if (clipPinsLoadProc.running || (root.clipPinsFilePath.length === 0 && root.legacyClipPinsFilePath.length === 0))
            return;
        clipPinsLoadProc.command = [
            "sh", "-c",
            "if [ -n \"$1\" ] && [ -r \"$1\" ]; then cat \"$1\"; elif [ -n \"$2\" ] && [ -r \"$2\" ]; then cat \"$2\"; else printf '[]'; fi",
            "_", root.clipPinsFilePath, root.legacyClipPinsFilePath
        ];
        clipPinsLoadProc.running = true;
    }

    function saveClipPins(pinsMap) {
        if (root.clipPinsFilePath.length === 0)
            return;
        const payload = JSON.stringify(Object.keys(pinsMap));
        clipPinsSaveProc.command = [
            "sh", "-c",
            "mkdir -p \"$(dirname \"$1\")\" && printf '%s\\n' \"$2\" > \"$1\"",
            "_", root.clipPinsFilePath, payload
        ];
        clipPinsSaveProc.running = true;
    }

    function toggleClipboardPin(clipItem) {
        if (!clipItem || !clipItem.rawLine)
            return;
        const updated = Object.assign({}, root.pinnedClipboardKeys);
        if (updated[clipItem.rawLine])
            delete updated[clipItem.rawLine];
        else
            updated[clipItem.rawLine] = true;
        root.pinnedClipboardKeys = updated;
        saveClipPins(updated);
    }

    function loadHiddenApps() {
        if (hiddenAppsLoadProc.running || root.hiddenAppsFilePath.length === 0)
            return;
        hiddenAppsLoadProc.command = [
            "sh", "-c",
            "[ -r \"$1\" ] && cat \"$1\" || printf '[]'",
            "_", root.hiddenAppsFilePath
        ];
        hiddenAppsLoadProc.running = true;
    }

    function writeHiddenAppsPayload(payload) {
        if (root.hiddenAppsFilePath.length === 0)
            return;
        if (hiddenAppsSaveProc.running) {
            root.pendingHiddenSavePayload = payload;
            return;
        }
        hiddenAppsSaveProc.command = [
            "sh", "-c",
            "mkdir -p \"$(dirname \"$1\")\" && printf '%s\\n' \"$2\" > \"$1\"",
            "_", root.hiddenAppsFilePath, payload
        ];
        hiddenAppsSaveProc.running = true;
    }

    function saveHiddenApps(hiddenMap) {
        writeHiddenAppsPayload(JSON.stringify(Object.keys(hiddenMap)));
    }

    function hideApp(appItem) {
        if (!appItem || !appItem.id)
            return;
        const updated = Object.assign({}, root.hiddenAppIds);
        updated[appItem.id] = true;
        root.hiddenAppIds = updated;
        saveHiddenApps(updated);
        root.selectedIndex = Math.max(0, Math.min(root.selectedIndex, root.filteredApps.length - 1));
    }

    function unhideApp(appItem) {
        if (!appItem || !appItem.id)
            return;
        const updated = Object.assign({}, root.hiddenAppIds);
        delete updated[appItem.id];
        root.hiddenAppIds = updated;
        saveHiddenApps(updated);
        root.selectedIndex = Math.max(0, Math.min(root.selectedIndex, root.filteredApps.length - 1));
    }

    function unhideAllApps() {
        root.hiddenAppIds = ({});
        saveHiddenApps({});
        if (root.showingHiddenApps) {
            searchInput.text = "";
            root.selectedIndex = 0;
        }
    }

    function loadAppUsage() {
        if (appUsageLoadProc.running || root.usageFilePath.length === 0)
            return;
        appUsageLoadProc.command = [
            "sh", "-c",
            "[ -r \"$1\" ] && cat \"$1\" || printf '{}'",
            "_", root.usageFilePath
        ];
        appUsageLoadProc.running = true;
    }

    function writeAppUsagePayload(payload) {
        if (root.usageFilePath.length === 0)
            return;
        if (appUsageSaveProc.running) {
            root.pendingUsageSavePayload = payload;
            return;
        }
        appUsageSaveProc.command = [
            "sh", "-c",
            "mkdir -p \"$(dirname \"$1\")\" && printf '%s\\n' \"$2\" > \"$1\"",
            "_", root.usageFilePath, payload
        ];
        appUsageSaveProc.running = true;
    }

    function saveAppUsage(usageMap) {
        writeAppUsagePayload(JSON.stringify(usageMap));
    }

    function recordAppUsage(appId) {
        if (!appId || appId.length === 0)
            return;
        const nowSec = Math.floor(Date.now() / 1000);
        const updated = Object.assign({}, root.appUsageMap);
        const prev = updated[appId];
        const nextCount = (prev && typeof prev.count === "number" && prev.count > 0) ? (prev.count + 1) : 1;
        updated[appId] = { count: nextCount, lastUsed: nowSec };
        root.appUsageMap = updated;
        saveAppUsage(updated);
    }

    function clearAppUsage() {
        root.appUsageMap = ({});
        saveAppUsage({});
    }

    function frecencyScoreFor(appId, usageMap, nowSec) {
        if (!appId || !usageMap)
            return 0;
        const entry = usageMap[appId];
        if (!entry || typeof entry.count !== "number" || entry.count <= 0)
            return 0;
        const lastUsed = (typeof entry.lastUsed === "number" && entry.lastUsed > 0) ? entry.lastUsed : 0;
        const ageHours = Math.max(0, (nowSec - lastUsed) / 3600.0);
        const recencyWeight = 0.25 + 3.75 * Math.pow(0.5, ageHours / 72.0);
        return entry.count * recencyWeight;
    }

    // -------------------------------------------------------------------------
    // Command Palette (>) Registry & Open Window Switcher (@) Helpers
    // -------------------------------------------------------------------------
    readonly property var commandCatalog: {
        const list = [
            // All 13 Control Center Tabs (mirrored from ControlCenterWindow.qml)
            {
                itemKind: "command",
                id: "settings_home",
                name: "Home",
                subtitle: "Control Center overview, status & quick actions",
                category: "Settings",
                iconName: "",
                glyph: "󰋜",
                keywords: "settings control center home overview dashboard status quick actions summary",
                exec: ["quickshell", "ipc", "call", "settings", "open", "home"],
                action: "",
                pinned: false,
                hidden: false
            },
            {
                itemKind: "command",
                id: "settings_network",
                name: "Network & Bluetooth",
                subtitle: "Wi-Fi, hotspot, DNS, Bluetooth & diagnostics",
                category: "Settings",
                iconName: "",
                glyph: "󰤨",
                keywords: "settings network wifi wi-fi bluetooth hotspot nmtui wireless internet devices dns saved ble static dhcp ipv4 ipv6 speedtest",
                exec: ["quickshell", "ipc", "call", "settings", "open", "network"],
                action: "",
                pinned: false,
                hidden: false
            },
            {
                itemKind: "command",
                id: "settings_sound",
                name: "Sound",
                subtitle: "Audio output, input microphone & volume mixer",
                category: "Settings",
                iconName: "",
                glyph: "󰕾",
                keywords: "settings sound audio volume speaker output input microphone mic mixer pavucontrol",
                exec: ["quickshell", "ipc", "call", "settings", "open", "sound"],
                action: "",
                pinned: false,
                hidden: false
            },
            {
                itemKind: "command",
                id: "settings_display",
                name: "Display & Graphics",
                subtitle: "Monitors, brightness, Night Light, HDR & GPU",
                category: "Settings",
                iconName: "",
                glyph: "󰍹",
                keywords: "settings display monitor screen brightness backlight ddc hdr gpu nvidia d3cold graphics scale refresh night light rotation vrr resolution",
                exec: ["quickshell", "ipc", "call", "settings", "open", "display"],
                action: "",
                pinned: false,
                hidden: false
            },
            {
                itemKind: "command",
                id: "settings_power",
                name: "Power & Thermal",
                subtitle: "Battery health, power profiles, fan boost & idle lock",
                category: "Settings",
                iconName: "",
                glyph: "󰁹",
                keywords: "settings power battery thermal cpu temp profile performance balanced saver fan boost cooling lock suspend logout reboot shutdown idle screen dim dpms timeout hypridle",
                exec: ["quickshell", "ipc", "call", "settings", "open", "power"],
                action: "",
                pinned: false,
                hidden: false
            },
            {
                itemKind: "command",
                id: "settings_input",
                name: "Input",
                subtitle: "Keyboard, mouse, touchpad & scroll sync rules",
                category: "Settings",
                iconName: "",
                glyph: "󰍽",
                keywords: "settings input keyboard mouse touchpad pointer sensitivity accel acceleration natural scroll tap click repeat rate delay layout devices scroll-sync",
                exec: ["quickshell", "ipc", "call", "settings", "open", "input"],
                action: "",
                pinned: false,
                hidden: false
            },
            {
                itemKind: "command",
                id: "settings_storage",
                name: "Storage",
                subtitle: "Mounted volumes, removable drives & cleanup",
                category: "Settings",
                iconName: "",
                glyph: "󰋊",
                keywords: "settings storage disk drive mount unmount eject usb sd card nvme partition space usage lsblk cleanup clean cache pacman yay aur trash journal thumbnails",
                exec: ["quickshell", "ipc", "call", "settings", "open", "storage"],
                action: "",
                pinned: false,
                hidden: false
            },
            {
                itemKind: "command",
                id: "settings_appearance",
                name: "Appearance & Shell",
                subtitle: "Theme, Matugen palette, bar modules & opacity",
                category: "Settings",
                iconName: "",
                glyph: "󰏘",
                keywords: "settings appearance theme matugen catppuccin wallpaper bar modules workspaces clock mpris tray opacity dark gtk",
                exec: ["quickshell", "ipc", "call", "settings", "open", "appearance"],
                action: "",
                pinned: false,
                hidden: false
            },
            {
                itemKind: "command",
                id: "settings_keybinds",
                name: "Keybinds",
                subtitle: "Inspect & edit Hyprland keyboard shortcuts",
                category: "Settings",
                iconName: "",
                glyph: "󰌌",
                keywords: "settings keybinds shortcuts hotkeys keyboard bindings super alt hyprland",
                exec: ["quickshell", "ipc", "call", "settings", "open", "keybinds"],
                action: "",
                pinned: false,
                hidden: false
            },
            {
                itemKind: "command",
                id: "settings_hyprland",
                name: "Hyprland & System",
                subtitle: "Gaps, borders, blur, overrides & cloud sync",
                category: "Settings",
                iconName: "",
                glyph: "󰒓",
                keywords: "settings hyprland compositor gaps rounding opacity blur hyprmod cloud sync rclone overrides reset",
                exec: ["quickshell", "ipc", "call", "settings", "open", "hyprland"],
                action: "",
                pinned: false,
                hidden: false
            },
            {
                itemKind: "command",
                id: "settings_apps",
                name: "Apps & Defaults",
                subtitle: "Default MIME apps & system package updates",
                category: "Settings",
                iconName: "",
                glyph: "󰀻",
                keywords: "settings apps defaults browser file manager pdf image video editor mime xdg-mime update upgrade pacman checkupdates aur yay paru packages",
                exec: ["quickshell", "ipc", "call", "settings", "open", "apps"],
                action: "",
                pinned: false,
                hidden: false
            },
            {
                itemKind: "command",
                id: "settings_services",
                name: "Services",
                subtitle: "Systemd user units, logs & autostart apps",
                category: "Settings",
                iconName: "",
                glyph: "󰒋",
                keywords: "settings services systemd daemon units user logs journalctl restart start stop failed autostart startup login desktop apps",
                exec: ["quickshell", "ipc", "call", "settings", "open", "services"],
                action: "",
                pinned: false,
                hidden: false
            },
            {
                itemKind: "command",
                id: "settings_about",
                name: "About",
                subtitle: "OS, kernel, Hyprland, Quickshell & hardware info",
                category: "Settings",
                iconName: "",
                glyph: "󰋼",
                keywords: "settings about system info os kernel hardware cpu memory gpu hyprland quickshell qt version uptime copy",
                exec: ["quickshell", "ipc", "call", "settings", "open", "about"],
                action: "",
                pinned: false,
                hidden: false
            },
            // Core Shell & System Commands
            {
                itemKind: "command",
                id: "cmd_wallpaper",
                name: "Wallpaper & Theme Picker",
                subtitle: "Browse wallpapers and switch Static or Matugen theme",
                category: "Shell",
                iconName: "",
                glyph: "󰸉",
                keywords: "wallpaper theme picker matugen swww background catppuccin",
                exec: ["quickshell", "ipc", "call", "wallpaper", "toggle"],
                action: "",
                pinned: false,
                hidden: false
            },
            {
                itemKind: "command",
                id: "cmd_snipping",
                name: "Snipping Tool",
                subtitle: "Capture region, window, screen, or full desktop",
                category: "Shell",
                iconName: "",
                glyph: "󰆞",
                keywords: "screenshot snipping capture grim slurp screen region window",
                exec: ["quickshell", "ipc", "call", "snipping", "toggle"],
                action: "",
                pinned: false,
                hidden: false
            },
            {
                itemKind: "command",
                id: "cmd_quick_settings",
                name: "Quick Settings",
                subtitle: "Toggle quick settings control popup",
                category: "Shell",
                iconName: "",
                glyph: "󰒓",
                keywords: "quick settings popup toggles wifi bluetooth brightness",
                exec: ["quickshell", "ipc", "call", "popups", "toggleQuickSettings"],
                action: "",
                pinned: false,
                hidden: false
            },
            {
                itemKind: "command",
                id: "cmd_audio_menu",
                name: "Audio Menu",
                subtitle: "Toggle audio sinks, sources & mixer popup",
                category: "Shell",
                iconName: "",
                glyph: "󰕾",
                keywords: "audio sound volume mixer popup sinks output input",
                exec: ["quickshell", "ipc", "call", "popups", "toggleAudioMenu"],
                action: "",
                pinned: false,
                hidden: false
            },
            {
                itemKind: "command",
                id: "cmd_power_menu",
                name: "Power Menu",
                subtitle: "Toggle lock, suspend, reboot & shutdown menu",
                category: "Shell",
                iconName: "",
                glyph: "󰐥",
                keywords: "power menu shutdown reboot suspend logout lock session",
                exec: ["quickshell", "ipc", "call", "popups", "togglePowerMenu"],
                action: "",
                pinned: false,
                hidden: false
            },
            {
                itemKind: "command",
                id: "cmd_perf_overlay",
                name: "Performance Overlay",
                subtitle: "Toggle live CPU, RAM & GPU telemetry HUD",
                category: "Shell",
                iconName: "",
                glyph: "󰍛",
                keywords: "performance overlay hud telemetry fps cpu gpu ram monitor",
                exec: ["quickshell", "ipc", "call", "popups", "togglePerfOverlay"],
                action: "",
                pinned: false,
                hidden: false
            },
            {
                itemKind: "command",
                id: "cmd_lock",
                name: "Lock Screen",
                subtitle: "Lock active Wayland session",
                category: "System",
                iconName: "",
                glyph: "󰌾",
                keywords: "lock screen hyprlock session security",
                exec: [
                    "sh", "-c",
                    "cfg=\"${XDG_CONFIG_HOME:-$HOME/.config}/hypr/scripts/hyprlock-smart.sh\"; " +
                    "if [ -x \"$cfg\" ]; then exec \"$cfg\"; " +
                    "elif command -v hyprlock-smart.sh >/dev/null 2>&1; then exec hyprlock-smart.sh; " +
                    "else exec hyprlock; fi"
                ],
                action: "",
                pinned: false,
                hidden: false
            },
            {
                itemKind: "command",
                id: "cmd_hypr_reload",
                name: "Reload Hyprland",
                subtitle: "Reload Hyprland compositor configuration",
                category: "System",
                iconName: "",
                glyph: "󰑓",
                keywords: "reload hyprland compositor config refresh",
                exec: ["hyprctl", "reload"],
                action: "",
                pinned: false,
                hidden: false
            },
            {
                itemKind: "command",
                id: "cmd_qs_restart",
                name: "Restart Quickshell",
                subtitle: "Restart quickshell.service desktop shell",
                category: "System",
                iconName: "",
                glyph: "󰜉",
                keywords: "restart quickshell shell reload bar systemd",
                exec: ["systemctl", "--user", "restart", "quickshell.service"],
                action: "",
                pinned: false,
                hidden: false
            },
            {
                itemKind: "command",
                id: "cmd_clear_usage",
                name: "Clear App Usage History",
                subtitle: "Reset launcher frecency ranking data",
                category: "System",
                iconName: "",
                glyph: "󰃢",
                keywords: "clear reset app usage history frecency ranking stats",
                exec: [],
                action: "clear_usage",
                pinned: false,
                hidden: false
            }
        ];

        // Feature-gated optional commands (EnvConfig capability probes)
        if (EnvConfig.hasFanBoost) {
            list.push({
                itemKind: "command",
                id: "cmd_fan_boost",
                name: "Toggle Max Fan",
                subtitle: "Toggle cooling fan boost mode",
                category: "System",
                iconName: "",
                glyph: "󰈐",
                keywords: "fan boost max cooling thermal rpm",
                exec: ["sudo", "-n", EnvConfig.fanBoostPath, "toggle"],
                action: "",
                pinned: false,
                hidden: false
            });
        }
        if (EnvConfig.hasHotspot) {
            list.push({
                itemKind: "command",
                id: "cmd_hotspot",
                name: "Toggle Wi-Fi Hotspot",
                subtitle: "Start or stop local Wi-Fi access point",
                category: "System",
                iconName: "",
                glyph: "󱜠",
                keywords: "wifi wi-fi hotspot access point ap tether",
                exec: ["sudo", "-n", EnvConfig.hotspotPath, "toggle"],
                action: "",
                pinned: false,
                hidden: false
            });
        }
        if (EnvConfig.hasRcloneSync) {
            list.push({
                itemKind: "command",
                id: "cmd_rclone_sync",
                name: "Sync Config to Drive",
                subtitle: "Run 1-way config backup via rclone-config-sync.service",
                category: "System",
                iconName: "",
                glyph: "󰅟",
                keywords: "sync backup config google drive rclone cloud",
                exec: ["systemctl", "--user", "start", "rclone-config-sync.service"],
                action: "",
                pinned: false,
                hidden: false
            });
        }
        return list;
    }

    readonly property var filteredCommands: {
        const raw = (searchInput.text || "").replace(/^\s+/, "");
        const q = raw.startsWith(">") ? raw.slice(1).trim().toLowerCase() : "";
        const catalog = root.commandCatalog;
        if (q.length === 0)
            return catalog;

        const scored = [];
        for (let i = 0; i < catalog.length; i++) {
            const cmd = catalog[i];
            const score = root.fuzzyMultiFieldScore(q, [
                { text: cmd.name, weight: 1.0, subseq: true },
                { text: cmd.id, weight: 0.85, subseq: true },
                { text: cmd.category, weight: 0.75, subseq: false },
                { text: cmd.keywords, weight: 0.72, subseq: false },
                { text: cmd.subtitle, weight: 0.62, subseq: false }
            ]);
            if (score > 0)
                scored.push({ cmd: cmd, score: score });
        }
        scored.sort(function(a, b) {
            if (b.score !== a.score)
                return b.score - a.score;
            return a.cmd.name.localeCompare(b.cmd.name);
        });
        return scored.map(function(x) { return x.cmd; });
    }

    function iconForWindowClass(cls) {
        const c = (cls || "").toLowerCase();
        if (c.indexOf("firefox") !== -1 || c.indexOf("zen") !== -1 || c.indexOf("librewolf") !== -1 || c.indexOf("floorp") !== -1)
            return "󰈹";
        if (c.indexOf("brave") !== -1 || c.indexOf("chrom") !== -1 || c.indexOf("edge") !== -1 || c.indexOf("vivaldi") !== -1 || c.indexOf("opera") !== -1)
            return "󰖟";
        if (c.indexOf("kitty") !== -1 || c.indexOf("alacritty") !== -1 || c.indexOf("foot") !== -1 || c.indexOf("wezterm") !== -1 || c.indexOf("ghostty") !== -1 || c.indexOf("konsole") !== -1 || c.indexOf("terminal") !== -1)
            return "";
        if (c.indexOf("code") !== -1 || c.indexOf("antigravity") !== -1 || c.indexOf("cursor") !== -1 || c.indexOf("windsurf") !== -1 || c.indexOf("zed") !== -1 || c.indexOf("nvim") !== -1 || c.indexOf("neovim") !== -1)
            return "󰨞";
        if (c.indexOf("nautilus") !== -1 || c.indexOf("thunar") !== -1 || c.indexOf("dolphin") !== -1 || c.indexOf("nemo") !== -1 || c.indexOf("pcmanfm") !== -1 || c.indexOf("org.gnome.files") !== -1)
            return "󰉋";
        if (c.indexOf("steam") !== -1 || c.indexOf("lutris") !== -1 || c.indexOf("heroic") !== -1 || c.indexOf("prism") !== -1 || c.indexOf("minecraft") !== -1 || c.indexOf("gamescope") !== -1)
            return "󰓓";
        if (c.indexOf("discord") !== -1 || c.indexOf("vesktop") !== -1 || c.indexOf("webcord") !== -1 || c.indexOf("armcord") !== -1)
            return "󰙯";
        if (c.indexOf("telegram") !== -1)
            return "";
        if (c.indexOf("spotify") !== -1 || c.indexOf("music") !== -1)
            return "󰓇";
        if (c.indexOf("mpv") !== -1 || c.indexOf("vlc") !== -1 || c.indexOf("cava") !== -1 || c.indexOf("celluloid") !== -1)
            return "󰎁";
        if (c.indexOf("obsidian") !== -1 || c.indexOf("logseq") !== -1 || c.indexOf("notion") !== -1)
            return "󰎚";
        if (c.indexOf("libreoffice") !== -1 || c.indexOf("soffice") !== -1 || c.indexOf("zathura") !== -1 || c.indexOf("evince") !== -1 || c.indexOf("okular") !== -1)
            return "󰈙";
        if (c.indexOf("gimp") !== -1 || c.indexOf("inkscape") !== -1 || c.indexOf("blender") !== -1 || c.indexOf("krita") !== -1)
            return "󰏘";
        if (c.indexOf("obs") !== -1)
            return "󰑋";
        if (c.indexOf("pavucontrol") !== -1 || c.indexOf("easyeffects") !== -1)
            return "󰕾";
        return "󰣆";
    }

    function desktopIconForWindowClass(cls) {
        const c = (cls || "").trim().toLowerCase();
        if (c.length === 0)
            return "";
        const all = DesktopEntries.applications.values;
        if (!all || typeof all.length !== "number")
            return "";
        for (let i = 0; i < all.length; i++) {
            const e = all[i];
            if (!e || !e.icon)
                continue;
            const idL = (e.id || "").toLowerCase();
            const idBase = idL.replace(/\.desktop$/, "");
            const scL = (e.startupClass || "").toLowerCase();
            const nameL = (e.name || "").toLowerCase();
            if (scL === c || idL === c || idBase === c || nameL === c)
                return e.icon;
        }
        return "";
    }

    function formatWorkspaceLabel(wsId, wsName) {
        const nameStr = wsName ? String(wsName) : "";
        if (nameStr === "special:magic")
            return "Magic";
        if (nameStr.startsWith("special:"))
            return "Special: " + nameStr.slice(8);
        if (typeof wsId === "number" && wsId > 0)
            return "WS " + wsId;
        return nameStr;
    }

    function refreshOpenWindows() {
        if (windowListProc.running) {
            root.windowsRefreshPending = true;
            return;
        }
        root.windowsLoading = true;
        root.windowsRefreshPending = false;
        windowListProc.running = true;
    }

    function parseWindowClientsJson(raw) {
        if (!raw || raw.trim().length === 0) {
            root.openWindows = [];
            return;
        }
        try {
            const parsed = JSON.parse(raw);
            if (!Array.isArray(parsed)) {
                root.openWindows = [];
                return;
            }
            const list = [];
            for (let i = 0; i < parsed.length; i++) {
                const c = parsed[i];
                if (!c || !c.mapped || c.hidden || !c.address)
                    continue;
                const cls = c["class"] || c.initialClass || "";
                const title = c.title || c.initialTitle || cls || "Window";
                const wsId = (c.workspace && typeof c.workspace.id === "number") ? c.workspace.id : 0;
                const wsName = (c.workspace && c.workspace.name) ? String(c.workspace.name) : "";
                const wsLabel = root.formatWorkspaceLabel(wsId, wsName);
                const focusId = (typeof c.focusHistoryID === "number") ? c.focusHistoryID : 9999;
                list.push({
                    itemKind: "window",
                    id: String(c.address),
                    address: String(c.address),
                    name: String(title),
                    subtitle: cls ? String(cls) : wsLabel,
                    className: String(cls),
                    workspaceId: wsId,
                    workspaceName: wsName,
                    category: wsLabel,
                    focusHistoryID: focusId,
                    glyph: root.iconForWindowClass(cls),
                    iconName: root.desktopIconForWindowClass(cls),
                    pinned: false,
                    hidden: false
                });
            }
            list.sort(function(a, b) {
                return a.focusHistoryID - b.focusHistoryID;
            });
            root.openWindows = list;
        } catch (e) {
            root.openWindows = [];
        }
    }

    readonly property var filteredWindows: {
        const raw = (searchInput.text || "").replace(/^\s+/, "");
        const q = raw.startsWith("@") ? raw.slice(1).trim().toLowerCase() : "";
        const wins = root.openWindows;
        if (q.length === 0)
            return wins;

        const scored = [];
        for (let i = 0; i < wins.length; i++) {
            const w = wins[i];
            const score = root.fuzzyMultiFieldScore(q, [
                { text: w.name, weight: 1.0, subseq: true },
                { text: w.className, weight: 0.85, subseq: true },
                { text: w.category, weight: 0.72, subseq: false },
                { text: w.workspaceName, weight: 0.72, subseq: false }
            ]);
            if (score > 0)
                scored.push({ win: w, score: score });
        }
        scored.sort(function(a, b) {
            if (b.score !== a.score)
                return b.score - a.score;
            return a.win.focusHistoryID - b.win.focusHistoryID;
        });
        return scored.map(function(x) { return x.win; });
    }

    // -------------------------------------------------------------------------
    // Web Search (?), Fallback Commands & On-Demand File Search (f , ~/, /)
    // -------------------------------------------------------------------------
    readonly property var webEngines: [
        {
            id: "web_google",
            bang: "",
            name: "Google Search",
            glyph: "󰊭",
            category: "Web",
            urlPrefix: "https://www.google.com/search?q=",
            hint: "? <query>"
        },
        {
            id: "web_archwiki",
            bang: "aw",
            name: "Arch Wiki",
            glyph: "",
            category: "Arch",
            urlPrefix: "https://wiki.archlinux.org/index.php?search=",
            hint: "?aw <query>"
        },
        {
            id: "web_github",
            bang: "gh",
            name: "GitHub",
            glyph: "",
            category: "Code",
            urlPrefix: "https://github.com/search?q=",
            hint: "?gh <query>"
        },
        {
            id: "web_aur",
            bang: "aur",
            name: "AUR",
            glyph: "󰏗",
            category: "Arch",
            urlPrefix: "https://aur.archlinux.org/packages?K=",
            hint: "?aur <query>"
        },
        {
            id: "web_archpkg",
            bang: "pkg",
            name: "Arch Packages",
            glyph: "󰏖",
            category: "Arch",
            urlPrefix: "https://archlinux.org/packages/?q=",
            hint: "?pkg <query>"
        }
    ]

    readonly property var filteredWebActions: {
        const raw = (searchInput.text || "").replace(/^\s+/, "");
        const afterQ = raw.startsWith("?") ? raw.slice(1).replace(/^\s+/, "") : "";
        let matchedBang = "";
        let query = afterQ.trim();

        const bangMatch = afterQ.match(/^(aw|gh|aur|pkg)(?:\s+(.*))?$/i);
        if (bangMatch) {
            matchedBang = bangMatch[1].toLowerCase();
            query = (bangMatch[2] || "").trim();
        }

        const engines = root.webEngines;
        const ordered = [];
        for (let i = 0; i < engines.length; i++) {
            if (engines[i].bang === matchedBang)
                ordered.push(engines[i]);
        }
        for (let i = 0; i < engines.length; i++) {
            if (engines[i].bang !== matchedBang)
                ordered.push(engines[i]);
        }

        const encoded = query.length > 0 ? encodeURIComponent(query) : "";
        const items = [];
        for (let i = 0; i < ordered.length; i++) {
            const eng = ordered[i];
            const url = encoded.length > 0 ? (eng.urlPrefix + encoded) : "";
            items.push({
                itemKind: "web",
                id: eng.id,
                bang: eng.bang,
                name: query.length > 0 ? ("Search " + eng.name + " for \"" + query + "\"") : eng.name,
                subtitle: query.length > 0 ? url : ("Type " + eng.hint + " to search"),
                category: eng.category,
                iconName: "",
                glyph: eng.glyph,
                url: url,
                prefillText: eng.bang.length > 0 ? ("?" + eng.bang + " ") : "? ",
                pinned: false,
                hidden: false
            });
        }
        return items;
    }

    readonly property var fallbackItems: {
        if (root.appsSubMode !== "apps")
            return [];
        const q = (searchInput.text || "").trim();
        if (q.length === 0 || root.filteredApps.length > 0 || root.calcMatch !== null)
            return [];
        const encoded = encodeURIComponent(q);
        const terminalBin = (Quickshell.env("TERMINAL") || "").trim() || "kitty";
        return [
            {
                itemKind: "fallback",
                id: "fb_web",
                name: "Search Web for \"" + q + "\"",
                subtitle: "Open Google Search in default browser",
                category: "Web",
                iconName: "",
                glyph: "󰊭",
                action: "open_url",
                url: "https://www.google.com/search?q=" + encoded,
                rawQuery: q,
                pinned: false,
                hidden: false
            },
            {
                itemKind: "fallback",
                id: "fb_archwiki",
                name: "Search Arch Wiki for \"" + q + "\"",
                subtitle: "Open Arch Wiki search in default browser",
                category: "Arch",
                iconName: "",
                glyph: "",
                action: "open_url",
                url: "https://wiki.archlinux.org/index.php?search=" + encoded,
                rawQuery: q,
                pinned: false,
                hidden: false
            },
            {
                itemKind: "fallback",
                id: "fb_terminal",
                name: "Run \"" + q + "\" in Terminal",
                subtitle: "Execute command in " + terminalBin,
                category: "Terminal",
                iconName: "",
                glyph: "",
                action: "run_terminal",
                url: "",
                rawQuery: q,
                pinned: false,
                hidden: false
            }
        ];
    }

    function parseFileSearchQuery(rawText) {
        const trimmedStart = (rawText || "").replace(/^\s+/, "");
        const home = EnvConfig.homeDir;
        if (/^f\s+/i.test(trimmedStart)) {
            const pattern = trimmedStart.replace(/^f\s+/i, "").trim();
            if (home.length === 0)
                return { invalid: true, error: "HOME directory unavailable", needsInput: false, searchRoot: "", pattern: "", maxDepth: 6 };
            return {
                invalid: false,
                error: "",
                needsInput: pattern.length === 0,
                searchRoot: home,
                pattern: pattern,
                maxDepth: 6
            };
        }
        if (trimmedStart.startsWith("~/") || trimmedStart.startsWith("/")) {
            if (trimmedStart.startsWith("~/") && home.length === 0)
                return { invalid: true, error: "HOME directory unavailable", needsInput: false, searchRoot: "", pattern: "", maxDepth: 6 };
            const expanded = trimmedStart.startsWith("~/")
                ? (home + trimmedStart.slice(1))
                : trimmedStart;
            if (expanded.endsWith("/")) {
                const dirPath = expanded.length > 1 ? expanded.replace(/\/+$/, "") : "/";
                return {
                    invalid: false,
                    error: "",
                    needsInput: false,
                    searchRoot: dirPath,
                    pattern: "",
                    maxDepth: 1
                };
            }
            const lastSlash = expanded.lastIndexOf("/");
            const dirPath = lastSlash <= 0 ? "/" : expanded.slice(0, lastSlash);
            const pattern = expanded.slice(lastSlash + 1);
            return {
                invalid: false,
                error: "",
                needsInput: false,
                searchRoot: dirPath,
                pattern: pattern,
                maxDepth: 6
            };
        }
        return { invalid: true, error: "", needsInput: false, searchRoot: "", pattern: "", maxDepth: 6 };
    }

    function scheduleFileSearch() {
        if (!root.isOpen || !root.inFileMode)
            return;
        fileSearchDebounceTimer.restart();
    }

    function runFileSearch() {
        if (!root.isOpen || !root.inFileMode)
            return;
        const parsed = parseFileSearchQuery(searchInput.text);
        root.fileSearchSeq += 1;
        const seq = root.fileSearchSeq;

        if (parsed.needsInput) {
            root.fileResults = [];
            root.fileSearchLoading = false;
            root.fileSearchError = "";
            root.fileSearchStatusHint = "Type a filename after f to search your home folder";
            return;
        }
        if (parsed.invalid || !parsed.searchRoot) {
            root.fileResults = [];
            root.fileSearchLoading = false;
            root.fileSearchError = parsed.error || "Invalid search path";
            root.fileSearchStatusHint = "";
            return;
        }

        let cmd = [];
        let backend = "";
        if (EnvConfig.hasFd) {
            backend = "fd";
            cmd = [
                EnvConfig.fdPath,
                "--color=never",
                "--fixed-strings",
                "--max-results", "30",
                "--max-depth", String(parsed.maxDepth),
                "--exclude", ".git",
                "--exclude", "node_modules",
                "--exclude", ".cache",
                "--",
                parsed.pattern,
                parsed.searchRoot
            ];
        } else if (EnvConfig.hasFind) {
            backend = "find";
            if (parsed.pattern.length === 0) {
                cmd = [
                    "sh", "-c",
                    "find \"$1\" -mindepth 1 -maxdepth 1 -printf '%y\\t%p\\n' 2>/dev/null | head -n 30",
                    "_", parsed.searchRoot
                ];
            } else {
                const escGlob = parsed.pattern.replace(/([\\*?\[\]])/g, "\\$1");
                cmd = [
                    "sh", "-c",
                    "find \"$1\" -mindepth 1 -maxdepth \"$3\" \\( -name .git -o -name node_modules -o -name .cache \\) -prune -o -iname \"*$2*\" -printf '%y\\t%p\\n' 2>/dev/null | head -n 30",
                    "_", parsed.searchRoot, escGlob, String(parsed.maxDepth)
                ];
            }
        } else {
            root.fileResults = [];
            root.fileSearchLoading = false;
            root.fileSearchError = "File search requires fd (or find) in PATH";
            root.fileSearchStatusHint = "";
            return;
        }

        root.fileSearchLoading = true;
        root.fileSearchError = "";
        root.fileSearchStatusHint = "";

        if (fileSearchProc.running) {
            root.pendingFileSearchCommand = cmd;
            root.pendingFileSearchBackend = backend;
            root.fileSearchPendingRestart = true;
            fileSearchProc.running = false;
            return;
        }

        root.activeFileSearchSeq = seq;
        root.activeFileSearchBackend = backend;
        fileSearchProc.command = cmd;
        fileSearchProc.running = true;
    }

    function iconForFileExt(ext) {
        const e = (ext || "").toUpperCase();
        if (e === "QML" || e === "JS" || e === "TS" || e === "TSX" || e === "PY" || e === "RS" || e === "LUA" || e === "SH" || e === "NIX" || e === "JSON" || e === "TOML" || e === "YAML" || e === "YML" || e === "CSS" || e === "HTML" || e === "C" || e === "CPP" || e === "GO")
            return "";
        if (e === "MD" || e === "TXT" || e === "LOG" || e === "CONF" || e === "INI")
            return "󰈙";
        if (e === "PDF")
            return "󰈦";
        if (e === "PNG" || e === "JPG" || e === "JPEG" || e === "WEBP" || e === "SVG" || e === "GIF")
            return "󰋩";
        if (e === "MP4" || e === "MKV" || e === "WEBM" || e === "MP3" || e === "FLAC" || e === "OGG" || e === "WAV")
            return "󰎁";
        if (e === "ZIP" || e === "TAR" || e === "GZ" || e === "XZ" || e === "ZST" || e === "7Z")
            return "󰗄";
        return "󰈔";
    }

    function parseFileSearchOutput(rawText, backend) {
        if (!rawText || rawText.trim().length === 0) {
            root.fileResults = [];
            return;
        }
        const home = EnvConfig.homeDir;
        const lines = rawText.split("\n");
        const items = [];
        for (let i = 0; i < lines.length && items.length < 30; i++) {
            const line = lines[i].replace(/\r$/, "");
            if (line.length === 0)
                continue;
            let isDir = false;
            let rawPath = line;
            if (backend === "find") {
                const tabIdx = line.indexOf("\t");
                if (tabIdx <= 0)
                    continue;
                isDir = (line.slice(0, tabIdx) === "d");
                rawPath = line.slice(tabIdx + 1);
            } else {
                if (rawPath.length > 1 && rawPath.endsWith("/"))
                    isDir = true;
            }
            const fullPath = rawPath.length > 1 ? rawPath.replace(/\/+$/, "") : rawPath;
            if (fullPath.length === 0)
                continue;
            const lastSlash = fullPath.lastIndexOf("/");
            const baseName = lastSlash >= 0 ? (fullPath.slice(lastSlash + 1) || "/") : fullPath;
            const parentDir = lastSlash > 0 ? fullPath.slice(0, lastSlash) : "/";
            let displayPath = fullPath;
            if (home.length > 0) {
                if (fullPath === home)
                    displayPath = "~";
                else if (fullPath.startsWith(home + "/"))
                    displayPath = "~" + fullPath.slice(home.length);
            }
            let badge = "Folder";
            let glyph = "󰉋";
            if (!isDir) {
                const dotIdx = baseName.lastIndexOf(".");
                const ext = (dotIdx > 0 && dotIdx < baseName.length - 1)
                    ? baseName.slice(dotIdx + 1).toUpperCase().slice(0, 6)
                    : "";
                badge = ext.length > 0 ? ext : "File";
                glyph = root.iconForFileExt(ext);
            }
            items.push({
                itemKind: "file",
                id: fullPath,
                fullPath: fullPath,
                parentDir: parentDir,
                isDir: isDir,
                name: baseName,
                subtitle: displayPath,
                category: badge,
                iconName: "",
                glyph: glyph,
                pinned: false,
                hidden: false
            });
        }
        items.sort(function(a, b) {
            if (a.isDir !== b.isDir)
                return a.isDir ? -1 : 1;
            if (a.fullPath.length !== b.fullPath.length)
                return a.fullPath.length - b.fullPath.length;
            return a.name.localeCompare(b.name);
        });
        root.fileResults = items;
    }

    // -------------------------------------------------------------------------
    // Apps & Clipboard Models
    // -------------------------------------------------------------------------
    function pickCategory(categories) {
        if (!categories || categories.length === 0)
            return "";
        const skip = {
            "GTK": true, "Qt": true, "Application": true, "Core": true,
            "GNOME": true, "KDE": true, "XFCE": true, "ConsoleOnly": true
        };
        for (let i = 0; i < categories.length; i++) {
            const cat = categories[i];
            if (!cat || skip[cat] || cat.startsWith("X-"))
                continue;
            return cat;
        }
        return "";
    }

    readonly property var filteredApps: {
        const all = DesktopEntries.applications.values;
        const pins = root.pinnedAppIds;
        const hidden = root.hiddenAppIds;
        const usageMap = root.appUsageMap;
        const nowSec = Math.floor(Date.now() / 1000);
        const rawQ = (root.inCommandMode || root.inWindowMode || root.inWebMode || root.inFileMode) ? "" : searchInput.text.trim().toLowerCase();
        const hiddenView = rawQ.startsWith(":hidden");
        const q = hiddenView ? rawQ.slice(7).trim() : rawQ;
        const matches = [];

        for (let i = 0; i < all.length; i++) {
            const entry = all[i];
            if (!entry || entry.noDisplay)
                continue;

            const name = entry.name || "";
            const genericName = entry.genericName || "";
            const comment = entry.comment || "";
            const id = entry.id || "";
            const isHidden = !!(id && hidden[id]);
            if (hiddenView ? !isHidden : isHidden)
                continue;
            const keywords = entry.keywords ? entry.keywords.join(" ") : "";

            let matchScore = 0;
            if (q.length > 0) {
                matchScore = root.fuzzyMultiFieldScore(q, [
                    { text: name, weight: 1.0, subseq: true },
                    { text: genericName, weight: 0.78, subseq: false },
                    { text: keywords, weight: 0.72, subseq: false },
                    { text: id, weight: 0.68, subseq: true },
                    { text: comment, weight: 0.58, subseq: false }
                ]);
                if (matchScore <= 0)
                    continue;
            }

            const isPinned = !!(id && pins[id]);
            const frecency = root.frecencyScoreFor(id, usageMap, nowSec);
            const totalScore = q.length > 0
                ? (matchScore + (isPinned ? 35 : 0) + Math.min(45, Math.log(1 + frecency) * 14))
                : frecency;
            const execCmd = entry.execString || (entry.command && entry.command.length > 0 ? entry.command.join(" ") : "");

            matches.push({
                itemKind: "app",
                entry: entry,
                id: id,
                name: name || id,
                subtitle: comment || genericName || id,
                category: root.pickCategory(entry.categories),
                iconName: entry.icon || "",
                glyph: "󰣆",
                execCommand: execCmd,
                pinned: isPinned,
                hidden: isHidden,
                frecency: frecency,
                matchScore: matchScore,
                totalScore: totalScore
            });
        }

        if (q.length === 0) {
            matches.sort(function(a, b) {
                if (a.pinned !== b.pinned)
                    return a.pinned ? -1 : 1;
                if (a.pinned) {
                    if (b.frecency !== a.frecency)
                        return b.frecency - a.frecency;
                    return a.name.localeCompare(b.name);
                }
                const aUsed = a.frecency > 0;
                const bUsed = b.frecency > 0;
                if (aUsed !== bUsed)
                    return aUsed ? -1 : 1;
                if (aUsed && b.frecency !== a.frecency)
                    return b.frecency - a.frecency;
                return a.name.localeCompare(b.name);
            });
        } else {
            matches.sort(function(a, b) {
                if (b.totalScore !== a.totalScore)
                    return b.totalScore - a.totalScore;
                if (b.matchScore !== a.matchScore)
                    return b.matchScore - a.matchScore;
                if (b.frecency !== a.frecency)
                    return b.frecency - a.frecency;
                return a.name.localeCompare(b.name);
            });
        }

        return matches;
    }

    readonly property var filteredClipboard: {
        const pins = root.pinnedClipboardKeys;
        const q = searchInput.text.trim().toLowerCase();
        const pinnedMatches = [];
        const regularMatches = [];

        for (let i = 0; i < root.clipboardEntries.length; i++) {
            const base = root.clipboardEntries[i];
            if (q.length > 0 && base.searchText.indexOf(q) === -1)
                continue;
            const isPinned = !!pins[base.rawLine];
            const item = {
                id: base.id,
                rawLine: base.rawLine,
                preview: base.preview,
                displayTitle: base.displayTitle,
                kind: base.kind,
                isImage: base.isImage,
                imageMeta: base.imageMeta,
                imageCompactMeta: base.imageCompactMeta,
                searchText: base.searchText,
                pinned: isPinned
            };
            if (isPinned)
                pinnedMatches.push(item);
            else
                regularMatches.push(item);
        }
        return pinnedMatches.concat(regularMatches);
    }

    readonly property var activeItems: {
        if (root.activeMode === "clipboard")
            return root.filteredClipboard;
        if (root.inCommandMode)
            return root.filteredCommands;
        if (root.inWindowMode)
            return root.filteredWindows;
        if (root.inWebMode)
            return root.filteredWebActions;
        if (root.inFileMode)
            return root.fileResults;
        if (root.filteredApps.length === 0 && root.fallbackItems.length > 0)
            return root.fallbackItems;
        return root.filteredApps;
    }
    readonly property var selectedClipboardItem: {
        if (root.activeMode !== "clipboard")
            return null;
        if (root.selectedIndex < 0 || root.selectedIndex >= root.filteredClipboard.length)
            return null;
        return root.filteredClipboard[root.selectedIndex];
    }

    onSelectedClipboardItemChanged: {
        if (selectedClipboardItem && selectedClipboardItem.isImage)
            root.requestImagePreview(selectedClipboardItem);
    }

    // -------------------------------------------------------------------------
    // Clipboard Parsing & Decoding
    // -------------------------------------------------------------------------
    function formatCompactImageMeta(meta) {
        if (!meta)
            return "";
        const sizeMatch = meta.match(/(\d+\s*[KMG]i?B)/i);
        const dimMatch = meta.match(/(\d+x\d+)/i);
        const fmtMatch = meta.match(/\b(png|jpe?g|webp|gif|bmp|tiff|avif)\b/i);
        const parts = [];
        if (dimMatch)
            parts.push(dimMatch[1]);
        if (sizeMatch)
            parts.push(sizeMatch[1]);
        if (fmtMatch && parts.length < 2)
            parts.push(fmtMatch[1].toUpperCase());
        return parts.length > 0 ? parts.join(" · ") : meta;
    }

    function parseClipboardLine(line) {
        const tabIdx = line.indexOf("\t");
        if (tabIdx === -1)
            return null;
        const id = line.slice(0, tabIdx).trim();
        const preview = line.slice(tabIdx + 1);
        const trimmed = preview.trim();
        if (!id)
            return null;

        let kind = "TEXT";
        let isImage = false;
        let imageMeta = "";
        let imageCompactMeta = "";
        let displayTitle = trimmed;

        const imgMatch = trimmed.match(/^\[\[\s*binary data\s+(.+?)\s*\]\]$/i);
        if (imgMatch) {
            const meta = imgMatch[1].trim();
            if (/\b(png|jpe?g|webp|gif|bmp|tiff|avif|ico|svg)\b/i.test(meta)) {
                kind = "IMAGE";
                isImage = true;
                imageMeta = meta;
                imageCompactMeta = formatCompactImageMeta(meta);
                displayTitle = "Image  •  " + meta;
            }
        } else if (/^(https?:\/\/|www\.|ftp:\/\/|file:\/\/)\S+/i.test(trimmed)) {
            kind = "URL";
        } else if (
            /^#!/.test(trimmed) ||
            /^(const|let|var|function|import|export|class|def|fn|pub|struct|enum|SELECT|INSERT|UPDATE|DELETE|systemctl|hyprctl|git|nix|sudo)\b/.test(trimmed) ||
            /(=>|::|&&|\|\||<\/[a-zA-Z]+>|\$\{[A-Za-z_])/.test(trimmed) ||
            (/[{}();]/.test(trimmed) && /[=<>+\-*/]/.test(trimmed))
        ) {
            kind = "CODE";
        }

        return {
            id: id,
            rawLine: line,
            preview: preview,
            displayTitle: displayTitle,
            kind: kind,
            isImage: isImage,
            imageMeta: imageMeta,
            imageCompactMeta: imageCompactMeta,
            searchText: (displayTitle + " " + preview + " " + kind).toLowerCase()
        };
    }

    function parseClipboardOutput(rawText) {
        const lines = rawText.split("\n");
        const parsed = [];
        for (let i = 0; i < lines.length; i++) {
            const line = lines[i];
            if (!line || line.trim().length === 0)
                continue;
            const item = parseClipboardLine(line);
            if (item)
                parsed.push(item);
        }
        root.clipboardEntries = parsed;
        if (root.selectedIndex >= parsed.length)
            root.selectedIndex = Math.max(0, parsed.length - 1);
        if (root.activeMode === "clipboard" && root.filteredClipboard.length > 0 && root.filteredClipboard[0].isImage)
            root.requestImagePreview(root.filteredClipboard[0]);
    }

    function refreshClipboard() {
        if (clipListProc.running)
            return;
        root.clipboardLoading = true;
        clipListProc.running = true;
    }

    function requestImagePreview(item) {
        if (!item || !item.isImage || !item.id)
            return;
        if (root.decodedPreviews[item.id] !== undefined)
            return;
        if (root.activePreviewId === item.id)
            return;
        for (let i = 0; i < root.previewQueue.length; i++) {
            if (root.previewQueue[i].id === item.id)
                return;
        }
        const nextQueue = root.previewQueue.slice();
        nextQueue.push({ id: item.id, rawLine: item.rawLine });
        root.previewQueue = nextQueue;
        processNextPreview();
    }

    function processNextPreview() {
        if (previewDecoderProc.running || root.previewQueue.length === 0)
            return;
        const queueCopy = root.previewQueue.slice();
        let nextIdx = 0;
        if (root.selectedClipboardItem) {
            for (let i = 0; i < queueCopy.length; i++) {
                if (queueCopy[i].id === root.selectedClipboardItem.id) {
                    nextIdx = i;
                    break;
                }
            }
        }
        const next = queueCopy.splice(nextIdx, 1)[0];
        root.previewQueue = queueCopy;
        root.activePreviewId = next.id;
        root.activePreviewOutPath = "/tmp/qs-cliphist-preview-" + next.id + ".png";
        previewDecoderProc.command = [
            "sh", "-c",
            "out=\"$1\"; [ -s \"$out\" ] || printf '%s\\n' \"$2\" | cliphist decode > \"$out\"",
            "_", root.activePreviewOutPath, next.rawLine
        ];
        previewDecoderProc.running = true;
    }

    function previewSourceFor(itemId) {
        // Bind dependency to previewRevision so delegates update when decode completes
        const _rev = root.previewRevision;
        if (!itemId)
            return "";
        const val = root.decodedPreviews[itemId];
        if (!val || val === "error")
            return "";
        return val;
    }

    // -------------------------------------------------------------------------
    // Processes & Auto-Paste Timers
    // -------------------------------------------------------------------------
    Process {
        id: appPinsLoadProc
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = text.trim();
                if (!raw) {
                    root.pinnedAppIds = ({});
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    const map = {};
                    if (Array.isArray(parsed)) {
                        for (let i = 0; i < parsed.length; i++) {
                            if (typeof parsed[i] === "string" && parsed[i].length > 0)
                                map[parsed[i]] = true;
                        }
                    }
                    root.pinnedAppIds = map;
                } catch (e) {
                    root.pinnedAppIds = ({});
                }
            }
        }
    }

    Process {
        id: appPinsSaveProc
    }

    Process {
        id: clipPinsLoadProc
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = text.trim();
                if (!raw) {
                    root.pinnedClipboardKeys = ({});
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    const map = {};
                    if (Array.isArray(parsed)) {
                        for (let i = 0; i < parsed.length; i++) {
                            if (typeof parsed[i] === "string" && parsed[i].length > 0)
                                map[parsed[i]] = true;
                        }
                    }
                    root.pinnedClipboardKeys = map;
                } catch (e) {
                    root.pinnedClipboardKeys = ({});
                }
            }
        }
    }

    Process {
        id: clipPinsSaveProc
    }

    Process {
        id: hiddenAppsLoadProc
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = text.trim();
                if (!raw) {
                    root.hiddenAppIds = ({});
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    const map = {};
                    if (Array.isArray(parsed)) {
                        for (let i = 0; i < parsed.length; i++) {
                            if (typeof parsed[i] === "string" && parsed[i].length > 0)
                                map[parsed[i]] = true;
                        }
                    }
                    root.hiddenAppIds = map;
                } catch (e) {
                    root.hiddenAppIds = ({});
                }
            }
        }
    }

    Process {
        id: hiddenAppsSaveProc
        onExited: function() {
            if (root.pendingHiddenSavePayload.length > 0)
                hiddenAppsSaveRetryTimer.restart();
        }
    }

    Timer {
        id: hiddenAppsSaveRetryTimer
        interval: 0
        repeat: false
        onTriggered: {
            if (root.pendingHiddenSavePayload.length === 0 || hiddenAppsSaveProc.running)
                return;
            const nextPayload = root.pendingHiddenSavePayload;
            root.pendingHiddenSavePayload = "";
            root.writeHiddenAppsPayload(nextPayload);
        }
    }

    Process {
        id: appUsageLoadProc
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = text.trim();
                if (!raw) {
                    root.appUsageMap = ({});
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    const map = {};
                    if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
                        const keys = Object.keys(parsed);
                        for (let i = 0; i < keys.length; i++) {
                            const k = keys[i];
                            const v = parsed[k];
                            if (k && v && typeof v === "object" && typeof v.count === "number" && v.count > 0) {
                                map[k] = {
                                    count: Math.floor(v.count),
                                    lastUsed: (typeof v.lastUsed === "number" && v.lastUsed > 0) ? Math.floor(v.lastUsed) : 0
                                };
                            }
                        }
                    }
                    root.appUsageMap = map;
                } catch (e) {
                    root.appUsageMap = ({});
                }
            }
        }
    }

    Process {
        id: appUsageSaveProc
        onExited: function() {
            if (root.pendingUsageSavePayload.length > 0)
                appUsageSaveRetryTimer.restart();
        }
    }

    Timer {
        id: appUsageSaveRetryTimer
        interval: 0
        repeat: false
        onTriggered: {
            if (root.pendingUsageSavePayload.length === 0 || appUsageSaveProc.running)
                return;
            const nextPayload = root.pendingUsageSavePayload;
            root.pendingUsageSavePayload = "";
            root.writeAppUsagePayload(nextPayload);
        }
    }

    Process {
        id: windowListProc
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.parseWindowClientsJson(text);
                root.windowsLoading = false;
            }
        }
        onExited: function(exitCode) {
            if (exitCode !== 0) {
                root.openWindows = [];
                root.windowsLoading = false;
            }
            if (root.windowsRefreshPending) {
                root.windowsRefreshPending = false;
                windowRefreshTimer.restart();
            }
        }
    }

    Timer {
        id: windowRefreshTimer
        interval: 120
        repeat: false
        onTriggered: {
            if (root.isOpen && root.inWindowMode)
                root.refreshOpenWindows();
        }
    }

    Process {
        id: fileSearchProc
        stdout: StdioCollector {
            onStreamFinished: {
                if (root.activeFileSearchSeq !== root.fileSearchSeq || !root.isOpen || !root.inFileMode)
                    return;
                root.parseFileSearchOutput(text, root.activeFileSearchBackend);
                root.fileSearchLoading = false;
            }
        }
        onExited: function(exitCode) {
            if (root.fileSearchPendingRestart) {
                root.fileSearchPendingRestart = false;
                fileSearchRestartTimer.restart();
                return;
            }
            if (root.activeFileSearchSeq !== root.fileSearchSeq)
                return;
            root.fileSearchLoading = false;
            if (exitCode !== 0 && root.fileResults.length === 0)
                root.fileSearchError = "Folder not found or inaccessible";
        }
    }

    Timer {
        id: fileSearchDebounceTimer
        interval: 120
        repeat: false
        onTriggered: root.runFileSearch()
    }

    Timer {
        id: fileSearchRestartTimer
        interval: 0
        repeat: false
        onTriggered: {
            if (!root.isOpen || !root.inFileMode || fileSearchProc.running || root.pendingFileSearchCommand.length === 0)
                return;
            const cmd = root.pendingFileSearchCommand;
            const backend = root.pendingFileSearchBackend;
            root.pendingFileSearchCommand = [];
            root.pendingFileSearchBackend = "";
            root.activeFileSearchSeq = root.fileSearchSeq;
            root.activeFileSearchBackend = backend;
            fileSearchProc.command = cmd;
            fileSearchProc.running = true;
        }
    }

    Process {
        id: clipListProc
        command: ["cliphist", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.parseClipboardOutput(text);
                root.clipboardLoading = false;
            }
        }
        onExited: function(exitCode) {
            if (exitCode !== 0) {
                root.clipboardEntries = [];
                root.clipboardLoading = false;
            }
        }
    }

    Process {
        id: previewDecoderProc
        onExited: function(exitCode) {
            const updated = Object.assign({}, root.decodedPreviews);
            updated[root.activePreviewId] = (exitCode === 0) ? ("file://" + root.activePreviewOutPath) : "error";
            root.decodedPreviews = updated;
            root.previewRevision += 1;
            root.activePreviewId = "";
            root.processNextPreview();
        }
    }

    Process {
        id: clipDeleteProc
        onExited: function() {
            root.refreshClipboard();
        }
    }

    Process {
        id: clipWipeProc
        onExited: function() {
            root.clipboardEntries = [];
            root.selectedIndex = 0;
        }
    }

    Timer {
        id: pasteDispatchTimer
        interval: 85
        repeat: false
        onTriggered: {
            Quickshell.execDetached([
                "sh", "-c",
                "eval \"$(hyprctl activewindow -j 2>/dev/null | python3 -c 'import json,shlex,sys; d=json.load(sys.stdin); print(\"win_class=\"+shlex.quote((d.get(\"class\") or d.get(\"initialClass\") or \"\").lower())); print(\"win_addr=\"+shlex.quote(d.get(\"address\") or \"\"))' 2>/dev/null || true)\"; " +
                "target=\"activewindow\"; [ -n \"${win_addr:-}\" ] && target=\"address:$win_addr\"; " +
                "case \"${win_class:-}\" in " +
                "*kitty*|*alacritty*|*foot*|*wezterm*|*ghostty*|*konsole*|*gnome-terminal*) " +
                "  hyprctl dispatch \"hl.dsp.send_shortcut({ mods = \\\"CTRL SHIFT\\\", key = \\\"V\\\", window = \\\"$target\\\" })\" >/dev/null 2>&1 || " +
                "  { command -v wtype >/dev/null 2>&1 && wtype -M ctrl -M shift -k v -m shift -m ctrl; } ;; " +
                "*) " +
                "  hyprctl dispatch \"hl.dsp.send_shortcut({ mods = \\\"CTRL\\\", key = \\\"V\\\", window = \\\"$target\\\" })\" >/dev/null 2>&1 || " +
                "  { command -v wtype >/dev/null 2>&1 && wtype -M ctrl -k v -m ctrl; } ;; " +
                "esac"
            ]);
        }
    }

    Timer {
        id: restoreFocusTimer
        interval: 140
        repeat: false
        onTriggered: {
            root.temporarilyUnfocusedForPaste = false;
            if (root.isOpen)
                focusTimer.restart();
        }
    }

    // -------------------------------------------------------------------------
    // Context Menu Actions & Helpers
    // -------------------------------------------------------------------------
    readonly property var contextMenuActions: {
        if (!root.contextMenuItem)
            return [];
        if (root.contextMenuKind === "web") {
            const w = root.contextMenuItem;
            if (w.url && w.url.length > 0) {
                return [
                    {
                        id: "web_open",
                        label: "Open in Browser",
                        icon: "󰖟",
                        destructive: false
                    },
                    {
                        id: "web_copy_url",
                        label: "Copy URL",
                        icon: "󰆏",
                        destructive: false
                    }
                ];
            }
            return [
                {
                    id: "web_prefill",
                    label: "Use Search Engine",
                    icon: "󰍉",
                    destructive: false
                }
            ];
        }
        if (root.contextMenuKind === "fallback") {
            return [
                {
                    id: "fb_run",
                    label: "Run Action",
                    icon: "󰐊",
                    destructive: false
                }
            ];
        }
        if (root.contextMenuKind === "file") {
            const f = root.contextMenuItem;
            const actions = [
                {
                    id: "file_open",
                    label: "Open",
                    icon: "󰏌",
                    destructive: false
                },
                {
                    id: "file_open_parent",
                    label: "Open Containing Folder",
                    icon: "󰉋",
                    destructive: false
                },
                {
                    id: "file_copy_path",
                    label: "Copy Path",
                    icon: "󰆏",
                    destructive: false
                }
            ];
            if (f.isDir) {
                actions.push({
                    id: "file_open_terminal",
                    label: "Open in Terminal",
                    icon: "",
                    destructive: false
                });
            }
            return actions;
        }
        if (root.contextMenuKind === "command") {
            return [
                {
                    id: "cmd_run",
                    label: "Run Command",
                    icon: "󰐊",
                    destructive: false
                }
            ];
        }
        if (root.contextMenuKind === "window") {
            return [
                {
                    id: "win_focus",
                    label: "Focus Window",
                    icon: "󰖯",
                    destructive: false
                },
                {
                    id: "win_close",
                    label: "Close Window",
                    icon: "",
                    destructive: true
                }
            ];
        }
        if (root.contextMenuKind === "apps") {
            const app = root.contextMenuItem;
            const actions = [
                {
                    id: "app_open",
                    label: "Open",
                    icon: "󰏌",
                    destructive: false
                },
                {
                    id: "app_pin",
                    label: app.pinned ? "Unpin" : "Pin to Top",
                    icon: app.pinned ? "󰐄" : "󰐃",
                    destructive: false
                },
                {
                    id: "app_copy_cmd",
                    label: "Copy Command",
                    icon: "",
                    destructive: false
                },
                {
                    id: "app_copy_id",
                    label: "Copy Desktop ID",
                    icon: "󰌷",
                    destructive: false
                }
            ];
            if (app.id && app.id.length > 0) {
                actions.push({
                    id: app.hidden ? "app_unhide" : "app_hide",
                    label: app.hidden ? "Unhide App" : "Hide App",
                    icon: app.hidden ? "󰈈" : "󰈉",
                    destructive: false
                });
            }
            if (root.hiddenAppCount > 0) {
                actions.push({
                    id: "app_unhide_all",
                    label: "Unhide All (" + root.hiddenAppCount + ")",
                    icon: "󰈈",
                    destructive: false
                });
            }
            return actions;
        }
        if (root.contextMenuKind === "clipboard") {
            const clip = root.contextMenuItem;
            const actions = [
                {
                    id: "clip_paste",
                    label: "Paste Now",
                    icon: "󰆒",
                    destructive: false
                },
                {
                    id: "clip_copy",
                    label: "Copy Only",
                    icon: "󰆏",
                    destructive: false
                }
            ];
            if (clip.kind === "TEXT" || clip.kind === "URL" || clip.kind === "CODE") {
                actions.push({
                    id: "clip_copy_trimmed",
                    label: "Copy Trimmed Text",
                    icon: "󰃢",
                    destructive: false
                });
            }
            actions.push({
                id: "clip_pin",
                label: clip.pinned ? "Unpin" : "Pin to Top",
                icon: clip.pinned ? "󰐄" : "󰐃",
                destructive: false
            });
            if (clip.kind === "URL") {
                actions.push({
                    id: "clip_open_url",
                    label: "Open in Browser",
                    icon: "󰖟",
                    destructive: false
                });
            }
            if (clip.isImage) {
                actions.push({
                    id: "clip_save_image",
                    label: "Save Image to Pictures",
                    icon: "󰋩",
                    destructive: false
                });
            }
            actions.push({
                id: "clip_delete",
                label: "Delete Entry",
                icon: "",
                destructive: true
            });
            actions.push({
                id: "clip_wipe",
                label: "Clear All History",
                icon: "󰃨",
                destructive: true
            });
            return actions;
        }
        return [];
    }

    function openContextMenu(kind, item, sourceItem, localX, localY) {
        if (!item || !sourceItem)
            return;
        const mapped = sourceItem.mapToItem(paletteCard, localX, localY);
        root.contextMenuKind = kind;
        root.contextMenuItem = item;
        root.contextMenuAnchorX = mapped.x;
        root.contextMenuAnchorY = mapped.y;
        root.contextMenuOpen = true;
        searchInput.forceActiveFocus();
    }

    function closeContextMenu() {
        root.contextMenuOpen = false;
    }

    function runContextAction(actionId) {
        const item = root.contextMenuItem;
        closeContextMenu();
        if (!item)
            return;

        if (actionId === "web_open" || actionId === "web_prefill") {
            activateWebItem(item);
        } else if (actionId === "web_copy_url") {
            copyTextToClipboard(item.url || "");
            if (!root.windowPinned)
                close();
        } else if (actionId === "fb_run") {
            activateFallbackItem(item);
        } else if (actionId === "file_open") {
            activateFileItem(item);
        } else if (actionId === "file_open_parent") {
            openFileParentDir(item);
        } else if (actionId === "file_copy_path") {
            copyTextToClipboard(item.fullPath || "");
            if (!root.windowPinned)
                close();
        } else if (actionId === "file_open_terminal") {
            openDirInTerminal(item);
        } else if (actionId === "cmd_run") {
            activateCommandItem(item);
        } else if (actionId === "win_focus") {
            focusWindowItem(item);
        } else if (actionId === "win_close") {
            closeWindowItem(item);
            searchInput.forceActiveFocus();
        } else if (actionId === "app_open") {
            activateAppItem(item);
        } else if (actionId === "app_pin") {
            toggleAppPin(item);
            searchInput.forceActiveFocus();
        } else if (actionId === "app_copy_cmd") {
            copyTextToClipboard(item.execCommand || item.name);
            if (!root.windowPinned)
                close();
        } else if (actionId === "app_copy_id") {
            copyTextToClipboard(item.id || item.name);
            if (!root.windowPinned)
                close();
        } else if (actionId === "app_hide") {
            hideApp(item);
            searchInput.forceActiveFocus();
        } else if (actionId === "app_unhide") {
            unhideApp(item);
            searchInput.forceActiveFocus();
        } else if (actionId === "app_unhide_all") {
            unhideAllApps();
            searchInput.forceActiveFocus();
        } else if (actionId === "clip_paste") {
            copyAndPasteEntry(item.rawLine, !root.windowPinned);
        } else if (actionId === "clip_copy") {
            copyEntryOnly(item.rawLine);
            if (!root.windowPinned)
                close();
        } else if (actionId === "clip_copy_trimmed") {
            Quickshell.execDetached([
                "sh", "-c",
                "printf '%s\\n' \"$1\" | cliphist decode | python3 -c 'import sys; sys.stdout.write(sys.stdin.read().strip())' | wl-copy",
                "_", item.rawLine
            ]);
            if (!root.windowPinned)
                close();
        } else if (actionId === "clip_pin") {
            toggleClipboardPin(item);
            searchInput.forceActiveFocus();
        } else if (actionId === "clip_open_url") {
            Quickshell.execDetached([
                "sh", "-c",
                "url=$(printf '%s\\n' \"$1\" | cliphist decode | python3 -c 'import sys; sys.stdout.write(sys.stdin.read().strip())'); [ -n \"$url\" ] && exec xdg-open \"$url\"",
                "_", item.rawLine
            ]);
            if (!root.windowPinned)
                close();
        } else if (actionId === "clip_save_image") {
            Quickshell.execDetached([
                "sh", "-c",
                "mkdir -p \"$HOME/Pictures\" && fname=\"Clipboard-$(date +%Y%m%d-%H%M%S).png\" && out=\"$HOME/Pictures/$fname\" && printf '%s\\n' \"$1\" | cliphist decode > \"$out\" && if command -v notify-send >/dev/null 2>&1; then notify-send -u low -t 3000 \"Clipboard\" \"Image saved to ~/Pictures/$fname\"; fi",
                "_", item.rawLine
            ]);
            if (!root.windowPinned)
                close();
        } else if (actionId === "clip_delete") {
            deleteClipboardItem(item);
            searchInput.forceActiveFocus();
        } else if (actionId === "clip_wipe") {
            wipeClipboard();
            searchInput.forceActiveFocus();
        }
    }

    // -------------------------------------------------------------------------
    // Mode / View / Open / Close / Drag / Paste Actions
    // -------------------------------------------------------------------------
    function openMode(mode) {
        const targetMode = (mode === "clipboard") ? "clipboard" : "apps";
        closeContextMenu();
        root.forceHideNow = false;
        root.temporarilyUnfocusedForPaste = false;

        if (root.isOpen) {
            if (root.activeMode === targetMode) {
                close();
                return;
            }
            switchMode(targetMode);
            return;
        }

        if (!root.windowPinned) {
            root.dragOffsetX = 0;
            root.dragOffsetY = 0;
        }

        root.activeMode = targetMode;
        searchInput.text = "";
        root.selectedIndex = 0;
        if (targetMode === "clipboard")
            refreshClipboard();
        root.isOpen = true;
        focusTimer.restart();
    }

    function toggleCurrent() {
        if (root.isOpen)
            close();
        else
            openMode(root.activeMode);
    }

    function switchMode(mode) {
        const targetMode = (mode === "clipboard") ? "clipboard" : "apps";
        closeContextMenu();
        if (root.activeMode === targetMode) {
            searchInput.forceActiveFocus();
            return;
        }
        root.activeMode = targetMode;
        root.selectedIndex = 0;
        if (targetMode === "clipboard")
            refreshClipboard();
        syncViewScroll();
        searchInput.forceActiveFocus();
    }

    function setViewMode(mode) {
        const targetView = (mode === "grid") ? "grid" : "list";
        closeContextMenu();
        if (root.viewMode !== targetView) {
            root.viewMode = targetView;
            syncViewScroll();
        }
        searchInput.forceActiveFocus();
    }

    function toggleViewMode() {
        setViewMode(root.viewMode === "list" ? "grid" : "list");
    }

    function toggleWindowPin() {
        root.windowPinned = !root.windowPinned;
        searchInput.forceActiveFocus();
    }

    function syncViewScroll() {
        const idx = root.selectedIndex;
        if (idx < 0 || idx >= root.activeItems.length)
            return;
        if (root.viewMode === "list")
            resultsList.positionViewAtIndex(idx, ListView.Contain);
        else
            resultsGrid.positionViewAtIndex(idx, GridView.Contain);
    }

    function close() {
        closeContextMenu();
        root.isOpen = false;
    }

    function clampDragOffsets(nextX, nextY) {
        const minX = 12 - paletteCard.baseCenterX;
        const maxX = root.width - paletteCard.width - 12 - paletteCard.baseCenterX;
        const minY = 12 - paletteCard.baseCenterY;
        const maxY = root.height - paletteCard.height - 12 - paletteCard.baseCenterY;
        root.dragOffsetX = Math.max(minX, Math.min(maxX, nextX));
        root.dragOffsetY = Math.max(minY, Math.min(maxY, nextY));
    }

    function resetDragPosition() {
        root.dragOffsetX = 0;
        root.dragOffsetY = 0;
    }

    function moveSelection(delta) {
        const total = root.activeItems.length;
        if (total <= 0)
            return;
        const next = Math.max(0, Math.min(total - 1, root.selectedIndex + delta));
        root.selectedIndex = next;
        syncViewScroll();
    }

    function copyTextToClipboard(text) {
        if (!text)
            return;
        Quickshell.execDetached(["sh", "-c", "printf '%s' \"$1\" | wl-copy", "_", text]);
    }

    function copyEntryOnly(rawLine) {
        if (!rawLine)
            return;
        Quickshell.execDetached([
            "sh", "-c",
            "printf '%s\\n' \"$1\" | cliphist decode | wl-copy",
            "_", rawLine
        ]);
    }

    function copyAndPasteEntry(rawLine, closeAfter) {
        if (!rawLine)
            return;

        copyEntryOnly(rawLine);

        if (closeAfter && !root.windowPinned) {
            root.forceHideNow = true;
            close();
        } else {
            root.temporarilyUnfocusedForPaste = true;
            restoreFocusTimer.restart();
        }

        pasteDispatchTimer.restart();
    }

    function copyCalcResult() {
        if (!root.calcMatch)
            return;
        copyTextToClipboard(root.calcMatch.result);
        if (!root.windowPinned)
            close();
    }

    function isSteamDesktopEntry(entry, rawCmd) {
        const steamIds = { "steam": true, "steam-native": true, "steam-runtime": true };
        const idRaw = entry && entry.id ? String(entry.id).trim().toLowerCase() : "";
        const idBase = idRaw.replace(/\.desktop$/, "");
        if (idBase.length > 0 && steamIds[idBase])
            return true;
        if (rawCmd && rawCmd.length > 0) {
            const cmd0 = String(rawCmd[0]).trim();
            const slash = cmd0.lastIndexOf("/");
            const base = (slash >= 0 ? cmd0.slice(slash + 1) : cmd0).toLowerCase();
            if (base.length > 0 && steamIds[base])
                return true;
        }
        return false;
    }

    function activateAppItem(item) {
        if (!item || !item.entry)
            return;
        if (item.id && item.id.length > 0)
            recordAppUsage(item.id);
        const entry = item.entry;
        const rawCmd = entry.command;
        if (rawCmd && rawCmd.length > 0) {
            const wsId = (Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.id > 0)
                ? Hyprland.focusedWorkspace.id
                : 0;
            if (wsId > 0 && isSteamDesktopEntry(entry, rawCmd))
                Hyprland.dispatch("function() local ok, m = pcall(require, \"steam-ws-follow\"); if ok and m.note_steam_launch then m.note_steam_launch(" + wsId + ") end end");
            const shellQuote = s => "'" + String(s).replace(/'/g, "'\\''") + "'";
            const luaEscape = s => String(s)
                .replace(/\\/g, "\\\\")
                .replace(/"/g, "\\\"")
                .replace(/\r/g, "")
                .replace(/\n/g, "\\n");

            const argv = [];
            const terminalBin = (Quickshell.env("TERMINAL") || "").trim() || "kitty";
            if (entry.runInTerminal)
                argv.push(terminalBin, "-e");
            for (let i = 0; i < rawCmd.length; i++)
                argv.push(String(rawCmd[i]));

            const cmd0 = String(rawCmd[0]).trim();
            const cmd0Slash = cmd0.lastIndexOf("/");
            const cmd0Base = (cmd0Slash >= 0 ? cmd0.slice(cmd0Slash + 1) : cmd0).toLowerCase();

            const quotedArgv = argv.map(shellQuote).join(" ");
            let cmdStr = quotedArgv;
            if (!entry.runInTerminal && cmd0Base !== "uwsm") {
                cmdStr = "if command -v uwsm >/dev/null 2>&1 && uwsm check is-active >/dev/null 2>&1; then exec uwsm app -- " + quotedArgv + "; else exec " + quotedArgv + "; fi";
            }
            const workDir = entry.workingDirectory ? String(entry.workingDirectory).trim() : "";
            if (workDir.length > 0)
                cmdStr = "cd " + shellQuote(workDir) + " && " + cmdStr;

            const escapedCmd = luaEscape(cmdStr);
            if (wsId > 0)
                Hyprland.dispatch("hl.dsp.exec_cmd(\"" + escapedCmd + "\", { workspace = \"" + wsId + " silent\" })");
            else
                Hyprland.dispatch("hl.dsp.exec_cmd(\"" + escapedCmd + "\")");
        } else {
            entry.execute();
        }
        if (!root.windowPinned)
            close();
    }

    function activateCommandItem(item) {
        if (!item)
            return;
        if (item.action === "clear_usage")
            clearAppUsage();
        else if (item.exec && item.exec.length > 0)
            Quickshell.execDetached(item.exec);
        if (!root.windowPinned)
            close();
    }

    function focusWindowItem(item) {
        if (!item || !item.address || !/^0x[0-9a-fA-F]+$/.test(item.address))
            return;
        Hyprland.dispatch("hl.dsp.focus({ window = \"address:" + item.address + "\" })");
        if (!root.windowPinned)
            close();
    }

    function closeWindowItem(item) {
        if (!item || !item.address || !/^0x[0-9a-fA-F]+$/.test(item.address))
            return;
        Hyprland.dispatch("hl.dsp.window.close({ window = \"address:" + item.address + "\" })");
        root.openWindows = root.openWindows.filter(function(w) { return w.address !== item.address; });
        root.selectedIndex = Math.max(0, Math.min(root.selectedIndex, root.filteredWindows.length - 1));
        windowRefreshTimer.restart();
    }

    function activateWebItem(item) {
        if (!item)
            return;
        if (item.url && item.url.length > 0) {
            Quickshell.execDetached(["xdg-open", item.url]);
            if (!root.windowPinned)
                close();
        } else if (item.prefillText) {
            searchInput.text = item.prefillText;
            searchInput.cursorPosition = searchInput.text.length;
            searchInput.forceActiveFocus();
        }
    }

    function activateFallbackItem(item) {
        if (!item)
            return;
        if (item.action === "open_url" && item.url) {
            Quickshell.execDetached(["xdg-open", item.url]);
        } else if (item.action === "run_terminal" && item.rawQuery) {
            const terminalBin = (Quickshell.env("TERMINAL") || "").trim() || "kitty";
            Quickshell.execDetached([
                terminalBin, "-e",
                "sh", "-c",
                "sh -c \"$1\"; printf '\\n[Press Enter to close] '; read -r _",
                "_", item.rawQuery
            ]);
        }
        if (!root.windowPinned)
            close();
    }

    function activateFileItem(item) {
        if (!item || !item.fullPath)
            return;
        Quickshell.execDetached(["xdg-open", item.fullPath]);
        if (!root.windowPinned)
            close();
    }

    function openFileParentDir(item) {
        if (!item || !item.parentDir)
            return;
        Quickshell.execDetached(["xdg-open", item.parentDir]);
        if (!root.windowPinned)
            close();
    }

    function openDirInTerminal(item) {
        if (!item || !item.fullPath)
            return;
        const terminalBin = (Quickshell.env("TERMINAL") || "").trim() || "kitty";
        Quickshell.execDetached([
            "sh", "-c",
            "cd \"$1\" && exec \"$2\"",
            "_", item.fullPath, terminalBin
        ]);
        if (!root.windowPinned)
            close();
    }

    function activateAppsTabItem(item) {
        if (!item)
            return;
        if (item.itemKind === "command")
            activateCommandItem(item);
        else if (item.itemKind === "window")
            focusWindowItem(item);
        else if (item.itemKind === "web")
            activateWebItem(item);
        else if (item.itemKind === "fallback")
            activateFallbackItem(item);
        else if (item.itemKind === "file")
            activateFileItem(item);
        else
            activateAppItem(item);
    }

    function activateClipboardItem(item) {
        if (!item || !item.rawLine)
            return;
        copyAndPasteEntry(item.rawLine, !root.windowPinned);
    }

    function deleteClipboardItem(item) {
        if (!item || !item.rawLine || clipDeleteProc.running || clipWipeProc.running)
            return;
        const updated = Object.assign({}, root.decodedPreviews);
        delete updated[item.id];
        root.decodedPreviews = updated;

        if (root.pinnedClipboardKeys[item.rawLine]) {
            const pinsUpdated = Object.assign({}, root.pinnedClipboardKeys);
            delete pinsUpdated[item.rawLine];
            root.pinnedClipboardKeys = pinsUpdated;
            saveClipPins(pinsUpdated);
        }

        clipDeleteProc.command = [
            "sh", "-c",
            "printf '%s\\n' \"$1\" | cliphist delete && rm -f -- \"/tmp/qs-cliphist-preview-$2.png\"",
            "_", item.rawLine, item.id
        ];
        clipDeleteProc.running = true;
    }

    function wipeClipboard() {
        if (clipWipeProc.running || clipDeleteProc.running)
            return;
        root.decodedPreviews = ({});
        root.previewQueue = [];
        root.pinnedClipboardKeys = ({});
        saveClipPins({});
        clipWipeProc.command = [
            "sh", "-c",
            "cliphist wipe && rm -f /tmp/qs-cliphist-preview-*.png && if command -v notify-send >/dev/null 2>&1; then notify-send -u low -t 2000 \"Clipboard\" \"History cleared\"; fi"
        ];
        clipWipeProc.running = true;
    }

    function activateCurrent() {
        if (root.calcTakesEnter) {
            copyCalcResult();
            return;
        }
        const items = root.activeItems;
        if (items.length === 0 || root.selectedIndex < 0 || root.selectedIndex >= items.length)
            return;
        const item = items[root.selectedIndex];
        if (root.activeMode === "apps")
            activateAppsTabItem(item);
        else
            activateClipboardItem(item);
    }

    function handleKeyPress(event) {
        const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;

        if (event.key === Qt.Key_Escape) {
            event.accepted = true;
            if (root.contextMenuOpen) {
                closeContextMenu();
            } else {
                root.windowPinned = false;
                close();
            }
            return;
        }

        if (ctrl && event.key === Qt.Key_G) {
            event.accepted = true;
            toggleViewMode();
            return;
        }

        if (root.contextMenuOpen)
            closeContextMenu();

        if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
            event.accepted = true;
            switchMode(root.activeMode === "apps" ? "clipboard" : "apps");
        } else if (root.viewMode === "grid") {
            const cols = root.activeMode === "apps" ? 4 : 2;
            if (event.key === Qt.Key_Down || (ctrl && (event.key === Qt.Key_N || event.key === Qt.Key_J))) {
                event.accepted = true;
                moveSelection(cols);
            } else if (event.key === Qt.Key_Up || (ctrl && (event.key === Qt.Key_P || event.key === Qt.Key_K))) {
                event.accepted = true;
                moveSelection(-cols);
            } else if (event.key === Qt.Key_Right && (searchInput.text.length === 0 || ctrl || (searchInput.cursorPosition === searchInput.text.length && searchInput.selectedText.length === 0))) {
                event.accepted = true;
                moveSelection(1);
            } else if (event.key === Qt.Key_Left && (searchInput.text.length === 0 || ctrl || (searchInput.cursorPosition === 0 && searchInput.selectedText.length === 0))) {
                event.accepted = true;
                moveSelection(-1);
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                event.accepted = true;
                activateCurrent();
            } else if (event.key === Qt.Key_Delete && root.activeMode === "clipboard") {
                event.accepted = true;
                if (root.selectedClipboardItem)
                    deleteClipboardItem(root.selectedClipboardItem);
            } else if (event.key === Qt.Key_Delete && root.inWindowMode) {
                event.accepted = true;
                if (root.selectedIndex >= 0 && root.selectedIndex < root.filteredWindows.length)
                    closeWindowItem(root.filteredWindows[root.selectedIndex]);
            }
        } else {
            if (event.key === Qt.Key_Down || (ctrl && (event.key === Qt.Key_N || event.key === Qt.Key_J))) {
                event.accepted = true;
                moveSelection(1);
            } else if (event.key === Qt.Key_Up || (ctrl && (event.key === Qt.Key_P || event.key === Qt.Key_K))) {
                event.accepted = true;
                moveSelection(-1);
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                event.accepted = true;
                activateCurrent();
            } else if (event.key === Qt.Key_Delete && root.activeMode === "clipboard") {
                event.accepted = true;
                if (root.selectedClipboardItem)
                    deleteClipboardItem(root.selectedClipboardItem);
            } else if (event.key === Qt.Key_Delete && root.inWindowMode) {
                event.accepted = true;
                if (root.selectedIndex >= 0 && root.selectedIndex < root.filteredWindows.length)
                    closeWindowItem(root.filteredWindows[root.selectedIndex]);
            }
        }
    }

    function badgeColorFor(kind) {
        if (kind === "IMAGE")
            return Theme.mauve;
        if (kind === "URL")
            return Theme.accent;
        if (kind === "CODE")
            return Theme.green;
        return Theme.subtext0;
    }

    function badgeIconFor(kind) {
        if (kind === "IMAGE")
            return "󰋩";
        if (kind === "URL")
            return "󰖟";
        if (kind === "CODE")
            return "";
        return "󰈙";
    }

    Timer {
        id: focusTimer
        interval: 16
        repeat: false
        onTriggered: {
            if (root.isOpen && !root.temporarilyUnfocusedForPaste)
                searchInput.forceActiveFocus();
        }
    }

    onVisibleChanged: {
        if (visible && root.isOpen && !root.temporarilyUnfocusedForPaste)
            focusTimer.restart();
    }

    // -------------------------------------------------------------------------
    // Layer-Shell Window Configuration
    // -------------------------------------------------------------------------
    visible: !root.forceHideNow && (root.isOpen || paletteCard.opacity > 0.01)
    color: "transparent"
    screen: root.focusedScreen

    WlrLayershell.namespace: "quickshell-launcher"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: (root.isOpen && !root.temporarilyUnfocusedForPaste) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    WlrLayershell.exclusionMode: ExclusionMode.Ignore

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    // Transparent backdrop area: clicking outside closes unless windowPinned
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: {
            if (root.contextMenuOpen) {
                root.closeContextMenu();
                return;
            }
            if (!root.windowPinned)
                root.close();
        }
    }

    // Compact-plus draggable floating One UI palette container (640 x 440 px)
    Rectangle {
        id: paletteCard

        readonly property real baseCenterX: Math.round((root.width - width) / 2)
        readonly property real baseCenterY: Math.round((root.height - height) / 2)

        width: 640
        height: 440
        x: Math.max(12, Math.min(root.width - width - 12, baseCenterX + root.dragOffsetX))
        y: Math.max(12, Math.min(root.height - height - 12, baseCenterY + root.dragOffsetY))

        radius: Theme.radiusLg
        color: Theme.baseTranslucent
        border.width: 0
        clip: true

        opacity: root.isOpen ? 1.0 : 0.0
        scale: root.isOpen ? 1.0 : 0.96

        Behavior on opacity {
            Anim { kind: "effects" }
        }

        Behavior on scale {
            Anim { kind: "spatialFast" }
        }

        transform: Translate {
            y: root.isOpen ? 0 : 12

            Behavior on y {
                Anim { kind: "spatialFast" }
            }
        }

        // Subtle borderless top pin indicator pill
        Rectangle {
            anchors.top: parent.top
            anchors.topMargin: 3
            anchors.horizontalCenter: parent.horizontalCenter
            width: root.windowPinned ? 56 : 0
            height: 3
            radius: Theme.radiusPill
            color: Theme.accentActive
            opacity: root.windowPinned ? 0.92 : 0.0
            z: 5

            Behavior on width {
                Anim { kind: "spatialFast" }
            }

            Behavior on opacity {
                Anim { kind: "effects" }
            }
        }

        // Background drag / click-absorber inside card
        MouseArea {
            id: cardDragArea
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons

            property bool dragging: false
            property real startGlobalX: 0
            property real startGlobalY: 0
            property real startOffsetX: 0
            property real startOffsetY: 0

            onPressed: function(mouse) {
                mouse.accepted = true;
                if (root.contextMenuOpen)
                    root.closeContextMenu();
                if (mouse.button === Qt.LeftButton) {
                    const globalPt = cardDragArea.mapToItem(root.contentItem, mouse.x, mouse.y);
                    dragging = true;
                    startGlobalX = globalPt.x;
                    startGlobalY = globalPt.y;
                    startOffsetX = root.dragOffsetX;
                    startOffsetY = root.dragOffsetY;
                }
            }

            onPositionChanged: function(mouse) {
                if (!dragging)
                    return;
                const globalPt = cardDragArea.mapToItem(root.contentItem, mouse.x, mouse.y);
                root.clampDragOffsets(
                    startOffsetX + (globalPt.x - startGlobalX),
                    startOffsetY + (globalPt.y - startGlobalY)
                );
            }

            onReleased: {
                dragging = false;
                searchInput.forceActiveFocus();
            }

            onCanceled: {
                dragging = false;
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 8

            // -----------------------------------------------------------------
            // Zone 1: Compact Draggable Header Bar (34 px controls)
            // -----------------------------------------------------------------
            Item {
                id: headerBar
                Layout.fillWidth: true
                implicitHeight: 34

                // Header drag & double-click-to-center handler
                MouseArea {
                    id: headerDragArea
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton
                    cursorShape: dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor

                    property bool dragging: false
                    property real startGlobalX: 0
                    property real startGlobalY: 0
                    property real startOffsetX: 0
                    property real startOffsetY: 0

                    onPressed: function(mouse) {
                        if (root.contextMenuOpen)
                            root.closeContextMenu();
                        const globalPt = headerDragArea.mapToItem(root.contentItem, mouse.x, mouse.y);
                        dragging = true;
                        startGlobalX = globalPt.x;
                        startGlobalY = globalPt.y;
                        startOffsetX = root.dragOffsetX;
                        startOffsetY = root.dragOffsetY;
                    }

                    onPositionChanged: function(mouse) {
                        if (!dragging)
                            return;
                        const globalPt = headerDragArea.mapToItem(root.contentItem, mouse.x, mouse.y);
                        root.clampDragOffsets(
                            startOffsetX + (globalPt.x - startGlobalX),
                            startOffsetY + (globalPt.y - startGlobalY)
                        );
                    }

                    onReleased: {
                        dragging = false;
                        searchInput.forceActiveFocus();
                    }

                    onCanceled: {
                        dragging = false;
                    }

                    onDoubleClicked: {
                        dragging = false;
                        root.resetDragPosition();
                        searchInput.forceActiveFocus();
                    }
                }

                RowLayout {
                    anchors.fill: parent
                    spacing: 6

                    // Compact Recessed Search Input Well
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: Theme.radiusMd
                        color: Qt.rgba(Theme.crust.r, Theme.crust.g, Theme.crust.b, searchInput.activeFocus ? 0.56 : 0.42)
                        border.width: 0

                        Behavior on color {
                            CAnim { kind: "effectsFast" }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: Theme.spaceSm
                            anchors.rightMargin: 6
                            spacing: 6

                            Text {
                                text: root.inCommandMode
                                      ? ""
                                      : (root.inWindowMode
                                         ? "󰖯"
                                         : (root.inWebMode
                                            ? "󰖟"
                                            : (root.inFileMode
                                               ? "󰉋"
                                               : (root.showingHiddenApps ? "󰈉" : ""))))
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.iconSizeSm
                                color: (searchInput.activeFocus || root.inCommandMode || root.inWindowMode || root.inWebMode || root.inFileMode || root.showingHiddenApps)
                                       ? Theme.accent
                                       : Theme.subtext0

                                Behavior on color {
                                    CAnim { kind: "effectsFast" }
                                }
                            }

                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                clip: true

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    visible: searchInput.text.length === 0
                                    text: root.activeMode === "apps"
                                          ? "Apps, > cmd, @ win, ? web, f file, = calc"
                                          : "Search clipboard history..."
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeSm
                                    color: Theme.overlay1
                                    elide: Text.ElideRight
                                }

                                TextInput {
                                    id: searchInput
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    color: Theme.text
                                    selectionColor: Theme.accentActive
                                    selectedTextColor: Theme.accentForeground
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeMd
                                    clip: true

                                    onTextChanged: {
                                        if (root.activeMode === "apps" && text.startsWith("cb ")) {
                                            const remainder = text.slice(3);
                                            root.switchMode("clipboard");
                                            text = remainder;
                                            return;
                                        }
                                        root.selectedIndex = 0;
                                        if (root.isOpen && root.inFileMode)
                                            root.scheduleFileSearch();
                                    }

                                    Keys.onPressed: function(event) {
                                        root.handleKeyPress(event);
                                    }
                                }
                            }

                            // Clear Query Button
                            Rectangle {
                                visible: searchInput.text.length > 0
                                implicitWidth: 22
                                implicitHeight: 22
                                radius: Theme.radiusPill
                                border.width: 0
                                color: clearMouse.containsMouse
                                       ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.72)
                                       : "transparent"

                                Behavior on color {
                                    CAnim { kind: "effectsFast" }
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: ""
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeXs
                                    color: clearMouse.containsMouse ? Theme.text : Theme.subtext0
                                }

                                MouseArea {
                                    id: clearMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        searchInput.text = "";
                                        searchInput.forceActiveFocus();
                                    }
                                }
                            }
                        }
                    }

                    // Segmented View Toggle Pill (List / Grid, Ctrl+G)
                    Rectangle {
                        id: viewSwitcher
                        implicitWidth: 62
                        Layout.fillHeight: true
                        radius: Theme.radiusPill
                        color: Qt.rgba(Theme.crust.r, Theme.crust.g, Theme.crust.b, 0.42)
                        border.width: 0

                        Rectangle {
                            id: viewIndicator
                            y: 3
                            height: parent.height - 6
                            width: (parent.width - 6) / 2
                            x: root.viewMode === "list" ? 3 : 3 + width
                            radius: Theme.radiusPill
                            color: Theme.accentActive

                            Behavior on x {
                                Anim { kind: "spatialFast" }
                            }
                        }

                        Row {
                            anchors.fill: parent
                            anchors.margins: 3

                            Item {
                                width: parent.width / 2
                                height: parent.height

                                Text {
                                    anchors.centerIn: parent
                                    text: ""
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSm
                                    color: root.viewMode === "list" ? Theme.accentForeground : Theme.subtext0

                                    Behavior on color {
                                        CAnim { kind: "effectsFast" }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.setViewMode("list")
                                }
                            }

                            Item {
                                width: parent.width / 2
                                height: parent.height

                                Text {
                                    anchors.centerIn: parent
                                    text: "󰕰"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSm
                                    color: root.viewMode === "grid" ? Theme.accentForeground : Theme.subtext0

                                    Behavior on color {
                                        CAnim { kind: "effectsFast" }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.setViewMode("grid")
                                }
                            }
                        }
                    }

                    // Segmented Pill Mode Switcher (Apps | Clipboard)
                    Rectangle {
                        id: tabSwitcher
                        implicitWidth: 204
                        Layout.fillHeight: true
                        radius: Theme.radiusPill
                        color: Qt.rgba(Theme.crust.r, Theme.crust.g, Theme.crust.b, 0.42)
                        border.width: 0

                        Rectangle {
                            id: tabIndicator
                            y: 3
                            height: parent.height - 6
                            width: (parent.width - 6) / 2
                            x: root.activeMode === "apps" ? 3 : 3 + width
                            radius: Theme.radiusPill
                            color: Theme.accentActive

                            Behavior on x {
                                Anim { kind: "spatialFast" }
                            }
                        }

                        Row {
                            anchors.fill: parent
                            anchors.margins: 3

                            Item {
                                width: parent.width / 2
                                height: parent.height

                                Row {
                                    anchors.centerIn: parent
                                    spacing: 4

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "󰀻 Apps"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: root.activeMode === "apps" ? Font.Bold : Font.Medium
                                        color: root.activeMode === "apps" ? Theme.accentForeground : Theme.subtext0

                                        Behavior on color {
                                            CAnim { kind: "effectsFast" }
                                        }
                                    }

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: (root.activeMode === "apps" ? root.activeItems.length : root.filteredApps.length) > 0
                                        implicitHeight: 14
                                        implicitWidth: appsCountText.implicitWidth + 6
                                        radius: Theme.radiusPill
                                        color: root.activeMode === "apps"
                                               ? Qt.rgba(Theme.accentForeground.r, Theme.accentForeground.g, Theme.accentForeground.b, 0.20)
                                               : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.50)

                                        Text {
                                            id: appsCountText
                                            anchors.centerIn: parent
                                            text: (root.activeMode === "apps"
                                                   ? root.activeItems.length
                                                   : root.filteredApps.length).toString()
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 9
                                            font.weight: Font.Bold
                                            color: root.activeMode === "apps" ? Theme.accentForeground : Theme.subtext0
                                        }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.switchMode("apps")
                                }
                            }

                            Item {
                                width: parent.width / 2
                                height: parent.height

                                Row {
                                    anchors.centerIn: parent
                                    spacing: 4

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "󰅌 Clipboard"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: root.activeMode === "clipboard" ? Font.Bold : Font.Medium
                                        color: root.activeMode === "clipboard" ? Theme.accentForeground : Theme.subtext0

                                        Behavior on color {
                                            CAnim { kind: "effectsFast" }
                                        }
                                    }

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: root.clipboardEntries.length > 0
                                        implicitHeight: 14
                                        implicitWidth: clipCountText.implicitWidth + 6
                                        radius: Theme.radiusPill
                                        color: root.activeMode === "clipboard"
                                               ? Qt.rgba(Theme.accentForeground.r, Theme.accentForeground.g, Theme.accentForeground.b, 0.20)
                                               : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.50)

                                        Text {
                                            id: clipCountText
                                            anchors.centerIn: parent
                                            text: (root.activeMode === "clipboard"
                                                   ? root.filteredClipboard.length
                                                   : root.clipboardEntries.length).toString()
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 9
                                            font.weight: Font.Bold
                                            color: root.activeMode === "clipboard" ? Theme.accentForeground : Theme.subtext0
                                        }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.switchMode("clipboard")
                                }
                            }
                        }
                    }

                    // Pin Window Toggle Button
                    Rectangle {
                        id: pinWindowBtn
                        implicitWidth: 34
                        Layout.fillHeight: true
                        radius: Theme.radiusPill
                        border.width: 0
                        scale: pinBtnMouse.pressed ? Theme.pressScale : 1.0
                        color: root.windowPinned
                               ? Theme.accentActive
                               : (pinBtnMouse.containsMouse
                                  ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.72)
                                  : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.50))

                        Behavior on scale {
                            Anim { kind: "spatialFast" }
                        }

                        Behavior on color {
                            CAnim { kind: "effectsFast" }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: root.windowPinned ? "󰐃" : "󰐄"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.iconSizeSm
                            color: root.windowPinned ? Theme.accentForeground : (pinBtnMouse.containsMouse ? Theme.text : Theme.subtext0)
                        }

                        MouseArea {
                            id: pinBtnMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggleWindowPin()
                        }
                    }
                }
            }

            // Header Hairline Divider
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 1
                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.055)
            }

            // -----------------------------------------------------------------
            // Zone 2: Inline Calculator Strip (Conditional)
            // -----------------------------------------------------------------
            Rectangle {
                id: calcCard
                Layout.fillWidth: true
                visible: root.calcMatch !== null
                implicitHeight: visible ? 40 : 0
                radius: Theme.radiusMd
                border.width: 0
                color: calcMouse.containsMouse
                       ? Qt.rgba(Theme.accentActive.r, Theme.accentActive.g, Theme.accentActive.b, 0.24)
                       : Qt.rgba(Theme.accentActive.r, Theme.accentActive.g, Theme.accentActive.b, 0.16)

                Behavior on color {
                    CAnim { kind: "effectsFast" }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Theme.spaceMd
                    anchors.rightMargin: Theme.spaceMd
                    spacing: Theme.spaceSm

                    Text {
                        text: ""
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.iconSizeSm
                        color: Theme.accent
                    }

                    Text {
                        text: "Result"
                        font.family: Theme.fontFamilySans
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: Font.Bold
                        color: Theme.accent
                    }

                    Text {
                        text: root.calcMatch ? (root.calcMatch.expr + " =") : ""
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSm
                        color: Theme.subtext1
                        elide: Text.ElideLeft
                        Layout.maximumWidth: 180
                    }

                    Text {
                        Layout.fillWidth: true
                        text: root.calcMatch ? root.calcMatch.result : ""
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeLg
                        font.weight: Font.Bold
                        color: Theme.text
                        elide: Text.ElideRight
                    }

                    Rectangle {
                        implicitHeight: 20
                        implicitWidth: calcHintText.implicitWidth + Theme.spaceSm * 2
                        radius: Theme.radiusPill
                        color: Theme.accentActive

                        Text {
                            id: calcHintText
                            anchors.centerIn: parent
                            text: root.calcTakesEnter ? "Press Enter to copy" : "Click to copy"
                            font.family: Theme.fontFamilySans
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: Font.Bold
                            color: Theme.accentForeground
                        }
                    }
                }

                MouseArea {
                    id: calcMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.copyCalcResult()
                }
            }

            // -----------------------------------------------------------------
            // Hidden Apps Sub-header (Conditional, only when typing :hidden)
            // -----------------------------------------------------------------
            Item {
                Layout.fillWidth: true
                visible: root.showingHiddenApps
                implicitHeight: visible ? 24 : 0

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 2
                    anchors.rightMargin: 2
                    spacing: Theme.spaceSm

                    Text {
                        text: root.hiddenAppCount > 0
                              ? ("Hidden apps (" + root.hiddenAppCount + ") — right-click or click Unhide")
                              : "No hidden apps"
                        font.family: Theme.fontFamilySans
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.subtext0
                    }

                    Item {
                        Layout.fillWidth: true
                    }

                    Rectangle {
                        visible: root.hiddenAppCount > 0
                        implicitHeight: 22
                        implicitWidth: unhideAllLabel.implicitWidth + Theme.spaceSm * 2
                        radius: Theme.radiusPill
                        border.width: 0
                        color: unhideAllMouse.containsMouse
                               ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.72)
                               : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.50)

                        Behavior on color {
                            CAnim { kind: "effectsFast" }
                        }

                        Text {
                            id: unhideAllLabel
                            anchors.centerIn: parent
                            text: "󰈈 Unhide All"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: Font.DemiBold
                            color: unhideAllMouse.containsMouse ? Theme.text : Theme.subtext1
                        }

                        MouseArea {
                            id: unhideAllMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.unhideAllApps()
                        }
                    }
                }
            }

            // -----------------------------------------------------------------
            // Command / Window / Web / File Sub-header (Conditional)
            // -----------------------------------------------------------------
            Item {
                Layout.fillWidth: true
                visible: root.inCommandMode || root.inWindowMode || root.inWebMode || root.inFileMode
                implicitHeight: visible ? 24 : 0

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 2
                    anchors.rightMargin: 2
                    spacing: Theme.spaceSm

                    Text {
                        text: {
                            if (root.inCommandMode) {
                                const c = root.filteredCommands.length;
                                return "Command Palette — " + c + (c === 1 ? " command" : " commands");
                            }
                            if (root.inWebMode)
                                return "Web Search — ? default, ?aw, ?gh, ?aur, ?pkg";
                            if (root.inFileMode) {
                                if (root.fileSearchLoading)
                                    return "Searching files...";
                                if (root.fileSearchError.length > 0)
                                    return root.fileSearchError;
                                if (root.fileSearchStatusHint.length > 0)
                                    return root.fileSearchStatusHint;
                                const fCount = root.fileResults.length;
                                const tool = EnvConfig.hasFd ? "fd" : "find";
                                return "Files (" + tool + ") — " + fCount + (fCount === 1 ? " match" : " matches");
                            }
                            if (root.windowsLoading)
                                return "Loading open windows...";
                            const w = root.filteredWindows.length;
                            return "Open Windows — " + w + (w === 1 ? " window" : " windows") + " · Del to close";
                        }
                        font.family: Theme.fontFamilySans
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.subtext0
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    Item {
                        Layout.fillWidth: true
                    }

                    Rectangle {
                        visible: root.inWindowMode
                        implicitHeight: 22
                        implicitWidth: refreshWinLabel.implicitWidth + Theme.spaceSm * 2
                        radius: Theme.radiusPill
                        border.width: 0
                        color: refreshWinMouse.containsMouse
                               ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.72)
                               : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.50)

                        Behavior on color {
                            CAnim { kind: "effectsFast" }
                        }

                        Text {
                            id: refreshWinLabel
                            anchors.centerIn: parent
                            text: "󰑐 Refresh"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: Font.DemiBold
                            color: refreshWinMouse.containsMouse ? Theme.text : Theme.subtext1
                        }

                        MouseArea {
                            id: refreshWinMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.refreshOpenWindows()
                        }
                    }
                }
            }

            // -----------------------------------------------------------------
            // Clipboard Sub-header (Count + Clear All Button)
            // -----------------------------------------------------------------
            Item {
                Layout.fillWidth: true
                visible: root.activeMode === "clipboard"
                implicitHeight: visible ? 24 : 0

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 2
                    anchors.rightMargin: 2
                    spacing: Theme.spaceSm

                    Text {
                        text: {
                            if (root.clipboardLoading)
                                return "Loading clipboard history...";
                            const total = root.clipboardEntries.length;
                            const shown = root.filteredClipboard.length;
                            if (searchInput.text.trim().length > 0)
                                return shown + " / " + total + " matching";
                            return total + (total === 1 ? " item" : " items");
                        }
                        font.family: Theme.fontFamilySans
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.subtext0
                    }

                    Item {
                        Layout.fillWidth: true
                    }

                    Rectangle {
                        visible: root.clipboardEntries.length > 0
                        implicitHeight: 22
                        implicitWidth: wipeLabel.implicitWidth + Theme.spaceSm * 2
                        radius: Theme.radiusPill
                        border.width: 0
                        color: wipeMouse.containsMouse
                               ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.22)
                               : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.50)

                        Behavior on color {
                            CAnim { kind: "effectsFast" }
                        }

                        Text {
                            id: wipeLabel
                            anchors.centerIn: parent
                            text: " Clear All"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: Font.DemiBold
                            color: wipeMouse.containsMouse ? Theme.red : Theme.subtext1
                        }

                        MouseArea {
                            id: wipeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.wipeClipboard()
                        }
                    }
                }
            }

            // -----------------------------------------------------------------
            // Zone 3: Unified Results Viewport (ListView + GridView)
            // -----------------------------------------------------------------
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                // Compact List View (44 px Apps / 48 px Clipboard)
                ListView {
                    id: resultsList
                    anchors.fill: parent
                    visible: root.viewMode === "list"
                    clip: true
                    spacing: 4
                    boundsBehavior: Flickable.StopAtBounds
                    currentIndex: root.selectedIndex
                    model: root.viewMode === "list" ? root.activeItems : []

                    highlightFollowsCurrentItem: false
                    highlight: Rectangle {
                        width: resultsList.width
                        height: resultsList.currentItem ? resultsList.currentItem.height : 44
                        y: resultsList.currentItem ? resultsList.currentItem.y : 0
                        visible: resultsList.count > 0 && resultsList.currentItem !== null
                        radius: Theme.radiusMd
                        color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)
                        border.width: 0

                        Behavior on y {
                            Anim { kind: "spatialFast" }
                        }

                        Behavior on height {
                            Anim { kind: "spatialFast" }
                        }
                    }

                    delegate: Item {
                        id: rowDelegate
                        required property var modelData
                        required property int index

                        readonly property bool isSelected: index === root.selectedIndex
                        readonly property bool isApps: root.activeMode === "apps"

                        width: resultsList.width
                        height: isApps ? 44 : 48
                        scale: rowMouse.pressed ? Theme.pressScale : 1.0

                        Behavior on scale {
                            Anim { kind: "spatialFast" }
                        }

                        Component.onCompleted: {
                            if (!isApps && modelData && modelData.isImage)
                                root.requestImagePreview(modelData);
                        }

                        onModelDataChanged: {
                            if (!isApps && modelData && modelData.isImage)
                                root.requestImagePreview(modelData);
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: Theme.radiusMd
                            border.width: 0
                            color: (!rowDelegate.isSelected && rowMouse.containsMouse)
                                   ? Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.42)
                                   : "transparent"

                            Behavior on color {
                                CAnim { kind: "effectsFast" }
                            }
                        }

                        MouseArea {
                            id: rowMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onEntered: {
                                if (!root.contextMenuOpen)
                                    root.selectedIndex = rowDelegate.index;
                            }
                            onClicked: function(mouse) {
                                root.selectedIndex = rowDelegate.index;
                                if (mouse.button === Qt.RightButton) {
                                    const kindMap = { "command": "command", "window": "window", "web": "web", "file": "file", "fallback": "fallback" };
                                    const ctxKind = rowDelegate.isApps
                                        ? (kindMap[rowDelegate.modelData.itemKind] || "apps")
                                        : "clipboard";
                                    root.openContextMenu(
                                        ctxKind,
                                        rowDelegate.modelData,
                                        rowDelegate,
                                        mouse.x,
                                        mouse.y
                                    );
                                    return;
                                }
                                if (root.contextMenuOpen) {
                                    root.closeContextMenu();
                                    return;
                                }
                                if (rowDelegate.isApps)
                                    root.activateAppsTabItem(rowDelegate.modelData);
                                else
                                    root.activateClipboardItem(rowDelegate.modelData);
                            }
                        }

                        // Apps / Command / Window List Row Content (44 px)
                        RowLayout {
                            visible: rowDelegate.isApps
                            anchors.fill: parent
                            anchors.leftMargin: Theme.spaceSm
                            anchors.rightMargin: Theme.spaceSm
                            spacing: Theme.spaceSm

                            Item {
                                implicitWidth: 30
                                implicitHeight: 30

                                IconImage {
                                    id: appIcon
                                    anchors.fill: parent
                                    implicitSize: 30
                                    asynchronous: true
                                    source: (rowDelegate.isApps && rowDelegate.modelData.iconName)
                                            ? Quickshell.iconPath(rowDelegate.modelData.iconName, true)
                                            : ""
                                    visible: status === Image.Ready
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    visible: appIcon.status !== Image.Ready
                                    radius: Theme.radiusSm
                                    border.width: 0
                                    color: rowDelegate.isSelected
                                           ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22)
                                           : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.36)

                                    Text {
                                        anchors.centerIn: parent
                                        text: (rowDelegate.isApps && rowDelegate.modelData.glyph)
                                              ? rowDelegate.modelData.glyph
                                              : "󰣆"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: (rowDelegate.isApps && rowDelegate.modelData.itemKind === "app") ? 18 : 16
                                        color: rowDelegate.isSelected ? Theme.accent : Theme.subtext1
                                    }
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1

                                Text {
                                    Layout.fillWidth: true
                                    text: rowDelegate.isApps ? (rowDelegate.modelData.name || "") : ""
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeMd
                                    font.weight: Font.Bold
                                    color: rowDelegate.isSelected ? Theme.text : Theme.subtext1
                                    elide: Text.ElideRight
                                }

                                Text {
                                    Layout.fillWidth: true
                                    visible: text.length > 0
                                    text: rowDelegate.isApps ? (rowDelegate.modelData.subtitle || "") : ""
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.subtext0
                                    elide: Text.ElideRight
                                }
                            }

                            Text {
                                visible: rowDelegate.isApps && !!rowDelegate.modelData.pinned
                                text: "󰐃"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSm
                                color: Theme.accent
                            }

                            Rectangle {
                                visible: rowDelegate.isApps && !!rowDelegate.modelData.hidden
                                implicitHeight: 20
                                implicitWidth: rowUnhideLabel.implicitWidth + Theme.spaceSm * 2
                                radius: Theme.radiusPill
                                border.width: 0
                                color: rowUnhideMouse.containsMouse
                                       ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.72)
                                       : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.50)

                                Behavior on color {
                                    CAnim { kind: "effectsFast" }
                                }

                                Text {
                                    id: rowUnhideLabel
                                    anchors.centerIn: parent
                                    text: "Unhide"
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeXs
                                    font.weight: Font.DemiBold
                                    color: rowUnhideMouse.containsMouse ? Theme.text : Theme.subtext1
                                }

                                MouseArea {
                                    id: rowUnhideMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: function(mouse) {
                                        mouse.accepted = true;
                                        root.closeContextMenu();
                                        if (rowDelegate.isApps)
                                            root.unhideApp(rowDelegate.modelData);
                                    }
                                }
                            }

                            Rectangle {
                                visible: rowDelegate.isApps && !!rowDelegate.modelData.category && rowDelegate.modelData.category.length > 0
                                implicitHeight: 20
                                implicitWidth: catLabel.implicitWidth + Theme.spaceSm * 2
                                radius: Theme.radiusPill
                                border.width: 0
                                color: rowDelegate.isSelected
                                       ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20)
                                       : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.36)

                                Text {
                                    id: catLabel
                                    anchors.centerIn: parent
                                    text: rowDelegate.isApps ? (rowDelegate.modelData.category || "") : ""
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeXs
                                    color: rowDelegate.isSelected ? Theme.accent : Theme.subtext0
                                }
                            }

                            // Inline Close Window Button (Window Switcher mode only)
                            Rectangle {
                                visible: rowDelegate.isApps && rowDelegate.modelData.itemKind === "window"
                                         && (rowMouse.containsMouse || rowWinCloseMouse.containsMouse || rowDelegate.isSelected)
                                implicitWidth: 22
                                implicitHeight: 22
                                radius: Theme.radiusSm
                                border.width: 0
                                color: rowWinCloseMouse.containsMouse
                                       ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.22)
                                       : "transparent"

                                Behavior on color {
                                    CAnim { kind: "effectsFast" }
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: ""
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeXs
                                    color: rowWinCloseMouse.containsMouse ? Theme.red : Theme.overlay1
                                }

                                MouseArea {
                                    id: rowWinCloseMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: function(mouse) {
                                        mouse.accepted = true;
                                        root.closeContextMenu();
                                        if (rowDelegate.isApps)
                                            root.closeWindowItem(rowDelegate.modelData);
                                    }
                                }
                            }
                        }

                        // Clipboard List Row Content (48 px)
                        RowLayout {
                            visible: !rowDelegate.isApps
                            anchors.fill: parent
                            anchors.leftMargin: Theme.spaceSm
                            anchors.rightMargin: 6
                            spacing: Theme.spaceSm

                            // Left Type Badge / Thumbnail Preview
                            ClippingRectangle {
                                id: listThumbBox
                                implicitWidth: 58
                                implicitHeight: 34
                                radius: Theme.radiusSm
                                border.width: 0
                                color: rowThumb.visible
                                       ? Theme.crust
                                       : (!rowDelegate.isApps
                                          ? Qt.rgba(
                                                root.badgeColorFor(rowDelegate.modelData.kind).r,
                                                root.badgeColorFor(rowDelegate.modelData.kind).g,
                                                root.badgeColorFor(rowDelegate.modelData.kind).b,
                                                0.14
                                            )
                                          : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.36))

                                readonly property string thumbSource: (!rowDelegate.isApps && rowDelegate.modelData.isImage)
                                                                      ? root.previewSourceFor(rowDelegate.modelData.id)
                                                                      : ""

                                Image {
                                    id: rowThumb
                                    anchors.fill: parent
                                    visible: listThumbBox.thumbSource !== "" && status === Image.Ready
                                    source: listThumbBox.thumbSource
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    cache: false
                                }

                                Row {
                                    anchors.centerIn: parent
                                    spacing: 3
                                    visible: !rowThumb.visible

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: !rowDelegate.isApps ? root.badgeIconFor(rowDelegate.modelData.kind) : ""
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSm
                                        color: !rowDelegate.isApps ? root.badgeColorFor(rowDelegate.modelData.kind) : Theme.subtext0
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: !rowDelegate.isApps ? rowDelegate.modelData.kind : ""
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 9
                                        font.weight: Font.Bold
                                        color: !rowDelegate.isApps ? root.badgeColorFor(rowDelegate.modelData.kind) : Theme.subtext0
                                    }
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: !rowDelegate.isApps ? rowDelegate.modelData.displayTitle : ""
                                font.family: (!rowDelegate.isApps && (rowDelegate.modelData.kind === "CODE" || rowDelegate.modelData.kind === "URL"))
                                             ? Theme.fontFamily
                                             : Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeSm
                                font.weight: rowDelegate.isSelected ? Font.DemiBold : Font.Normal
                                color: rowDelegate.isSelected ? Theme.text : Theme.subtext1
                                elide: Text.ElideRight
                                maximumLineCount: 2
                                wrapMode: Text.WrapAnywhere
                            }

                            Text {
                                visible: !rowDelegate.isApps && rowDelegate.modelData.pinned
                                text: "󰐃"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSm
                                color: Theme.accent
                            }

                            // Inline Delete Button
                            Rectangle {
                                implicitWidth: 26
                                implicitHeight: 26
                                radius: Theme.radiusSm
                                border.width: 0
                                color: delMouse.containsMouse
                                       ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.22)
                                       : "transparent"

                                Behavior on color {
                                    CAnim { kind: "effectsFast" }
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: ""
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSm
                                    color: delMouse.containsMouse ? Theme.red : Theme.overlay1
                                }

                                MouseArea {
                                    id: delMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: function(mouse) {
                                        mouse.accepted = true;
                                        root.closeContextMenu();
                                        if (!rowDelegate.isApps)
                                            root.deleteClipboardItem(rowDelegate.modelData);
                                    }
                                }
                            }
                        }
                    }
                }

                // Grid View (4 cols x 76 px in Apps, 2 cols x 126 px card in Clipboard)
                GridView {
                    id: resultsGrid
                    anchors.fill: parent
                    visible: root.viewMode === "grid"
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    currentIndex: root.selectedIndex
                    model: root.viewMode === "grid" ? root.activeItems : []

                    readonly property int columns: root.activeMode === "apps" ? 4 : 2
                    cellWidth: Math.floor(width / columns)
                    cellHeight: root.activeMode === "apps" ? 84 : 134

                    highlightFollowsCurrentItem: false
                    highlight: Rectangle {
                        x: resultsGrid.currentItem ? resultsGrid.currentItem.x + 4 : 4
                        y: resultsGrid.currentItem ? resultsGrid.currentItem.y + 4 : 4
                        width: Math.max(0, resultsGrid.cellWidth - 8)
                        height: Math.max(0, resultsGrid.cellHeight - 8)
                        visible: resultsGrid.count > 0 && resultsGrid.currentItem !== null
                        radius: Theme.radiusMd
                        color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20)
                        border.width: 0
                        z: -1

                        Behavior on x {
                            Anim { kind: "spatialFast" }
                        }

                        Behavior on y {
                            Anim { kind: "spatialFast" }
                        }
                    }

                    delegate: Item {
                        id: gridDelegate
                        required property var modelData
                        required property int index

                        readonly property bool isSelected: index === root.selectedIndex
                        readonly property bool isApps: root.activeMode === "apps"

                        width: resultsGrid.cellWidth
                        height: resultsGrid.cellHeight
                        scale: gridMouse.pressed ? Theme.pressScale : 1.0

                        Behavior on scale {
                            Anim { kind: "spatialFast" }
                        }

                        Component.onCompleted: {
                            if (!isApps && modelData && modelData.isImage)
                                root.requestImagePreview(modelData);
                        }

                        onModelDataChanged: {
                            if (!isApps && modelData && modelData.isImage)
                                root.requestImagePreview(modelData);
                        }

                        // Card shell for Apps & non-image Clipboard items
                        Rectangle {
                            id: gridCard
                            anchors.fill: parent
                            anchors.margins: 4
                            radius: Theme.radiusMd
                            border.width: 0
                            color: (!gridDelegate.isApps && gridDelegate.modelData.isImage)
                                   ? "transparent"
                                   : (gridDelegate.isSelected
                                      ? "transparent"
                                      : (gridMouse.containsMouse
                                         ? Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.45)
                                         : Qt.rgba(Theme.surface0.r, Theme.surface0.g, Theme.surface0.b, 0.52)))

                            Behavior on color {
                                CAnim { kind: "effectsFast" }
                            }
                        }

                        MouseArea {
                            id: gridMouse
                            anchors.fill: gridCard
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onEntered: {
                                if (!root.contextMenuOpen)
                                    root.selectedIndex = gridDelegate.index;
                            }
                            onClicked: function(mouse) {
                                root.selectedIndex = gridDelegate.index;
                                if (mouse.button === Qt.RightButton) {
                                    const kindMap = { "command": "command", "window": "window", "web": "web", "file": "file", "fallback": "fallback" };
                                    const ctxKind = gridDelegate.isApps
                                        ? (kindMap[gridDelegate.modelData.itemKind] || "apps")
                                        : "clipboard";
                                    root.openContextMenu(
                                        ctxKind,
                                        gridDelegate.modelData,
                                        gridDelegate,
                                        mouse.x + 4,
                                        mouse.y + 4
                                    );
                                    return;
                                }
                                if (root.contextMenuOpen) {
                                    root.closeContextMenu();
                                    return;
                                }
                                if (gridDelegate.isApps)
                                    root.activateAppsTabItem(gridDelegate.modelData);
                                else
                                    root.activateClipboardItem(gridDelegate.modelData);
                            }
                        }

                        // Apps / Command / Window Grid Card Content (76 px card)
                        Item {
                            visible: gridDelegate.isApps
                            anchors.fill: gridCard
                            anchors.margins: 6

                            Text {
                                anchors.top: parent.top
                                anchors.right: parent.right
                                visible: gridDelegate.isApps && !!gridDelegate.modelData.pinned
                                text: "󰐃"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.accent
                            }

                            Rectangle {
                                anchors.top: parent.top
                                anchors.right: parent.right
                                visible: gridDelegate.isApps && gridDelegate.modelData.itemKind === "window"
                                         && !!gridDelegate.modelData.category && gridDelegate.modelData.category.length > 0
                                implicitHeight: 14
                                implicitWidth: gridWsLabel.implicitWidth + 8
                                radius: Theme.radiusPill
                                border.width: 0
                                color: gridDelegate.isSelected
                                       ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.24)
                                       : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.45)

                                Text {
                                    id: gridWsLabel
                                    anchors.centerIn: parent
                                    text: gridDelegate.isApps ? (gridDelegate.modelData.category || "") : ""
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 8
                                    font.weight: Font.Bold
                                    color: gridDelegate.isSelected ? Theme.accent : Theme.subtext1
                                }
                            }

                            ColumnLayout {
                                anchors.centerIn: parent
                                width: parent.width
                                spacing: 4

                                Item {
                                    Layout.alignment: Qt.AlignHCenter
                                    implicitWidth: 34
                                    implicitHeight: 34

                                    IconImage {
                                        id: gridAppIcon
                                        anchors.fill: parent
                                        implicitSize: 34
                                        asynchronous: true
                                        source: (gridDelegate.isApps && gridDelegate.modelData.iconName)
                                                ? Quickshell.iconPath(gridDelegate.modelData.iconName, true)
                                                : ""
                                        visible: status === Image.Ready
                                    }

                                    Rectangle {
                                        anchors.fill: parent
                                        visible: gridAppIcon.status !== Image.Ready
                                        radius: Theme.radiusSm
                                        border.width: 0
                                        color: gridDelegate.isSelected
                                               ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22)
                                               : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.36)

                                        Text {
                                            anchors.centerIn: parent
                                            text: (gridDelegate.isApps && gridDelegate.modelData.glyph)
                                                  ? gridDelegate.modelData.glyph
                                                  : "󰣆"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: (gridDelegate.isApps && gridDelegate.modelData.itemKind === "app") ? 20 : 18
                                            color: gridDelegate.isSelected ? Theme.accent : Theme.subtext1
                                        }
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    text: gridDelegate.isApps ? (gridDelegate.modelData.name || "") : ""
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeXs
                                    font.weight: gridDelegate.isSelected ? Font.Bold : Font.Medium
                                    color: gridDelegate.isSelected ? Theme.text : Theme.subtext1
                                    elide: Text.ElideRight
                                    maximumLineCount: 2
                                    wrapMode: Text.WordWrap
                                }
                            }
                        }

                        // Full-Bleed Clipboard IMAGE Card (126 px card, 10 px radius)
                        ClippingRectangle {
                            id: fullBleedImageCard
                            visible: !gridDelegate.isApps && gridDelegate.modelData.isImage
                            anchors.fill: gridCard
                            radius: Theme.radiusMd
                            color: Theme.crust
                            border.width: 0

                            readonly property string thumbSource: (!gridDelegate.isApps && gridDelegate.modelData.isImage)
                                                                  ? root.previewSourceFor(gridDelegate.modelData.id)
                                                                  : ""

                            Image {
                                id: gridFullBleedThumb
                                anchors.fill: parent
                                anchors.margins: 0
                                visible: fullBleedImageCard.thumbSource !== "" && status === Image.Ready
                                source: fullBleedImageCard.thumbSource
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                cache: false
                            }

                            Text {
                                anchors.centerIn: parent
                                visible: !gridFullBleedThumb.visible
                                text: "󰋩"
                                font.family: Theme.fontFamily
                                font.pixelSize: 28
                                color: Theme.mauve
                            }

                            // Subtle borderless tonal selection wash
                            Rectangle {
                                anchors.fill: parent
                                visible: gridDelegate.isSelected
                                color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)
                            }

                            // Top gradient scrim for floating badges
                            Rectangle {
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.right: parent.right
                                height: 38
                                gradient: Gradient {
                                    GradientStop { position: 0.0; color: Qt.rgba(Theme.crust.r, Theme.crust.g, Theme.crust.b, 0.85) }
                                    GradientStop { position: 1.0; color: "transparent" }
                                }
                            }

                            // Bottom gradient scrim for metadata pill
                            Rectangle {
                                anchors.bottom: parent.bottom
                                anchors.left: parent.left
                                anchors.right: parent.right
                                height: 30
                                visible: !gridDelegate.isApps && gridDelegate.modelData.imageCompactMeta.length > 0
                                gradient: Gradient {
                                    GradientStop { position: 0.0; color: "transparent" }
                                    GradientStop { position: 1.0; color: Qt.rgba(Theme.crust.r, Theme.crust.g, Theme.crust.b, 0.82) }
                                }
                            }

                            // Floating Top-Left IMAGE Badge (+ Pin icon)
                            Rectangle {
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.margins: 6
                                implicitHeight: 20
                                implicitWidth: imgBadgeRow.implicitWidth + 10
                                radius: Theme.radiusPill
                                border.width: 0
                                color: gridDelegate.isSelected
                                       ? Theme.accentActive
                                       : Qt.rgba(Theme.mantle.r, Theme.mantle.g, Theme.mantle.b, 0.84)

                                Row {
                                    id: imgBadgeRow
                                    anchors.centerIn: parent
                                    spacing: 4

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "󰋩"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeXs
                                        color: gridDelegate.isSelected ? Theme.accentForeground : Theme.mauve
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "IMAGE"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 9
                                        font.weight: Font.Bold
                                        color: gridDelegate.isSelected ? Theme.accentForeground : Theme.mauve
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: !gridDelegate.isApps && gridDelegate.modelData.pinned
                                        text: "󰐃"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeXs
                                        color: gridDelegate.isSelected ? Theme.accentForeground : Theme.accent
                                    }
                                }
                            }

                            // Floating Top-Right Delete Button
                            Rectangle {
                                visible: gridMouse.containsMouse || imgGridDelMouse.containsMouse || gridDelegate.isSelected
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.margins: 6
                                implicitWidth: 22
                                implicitHeight: 22
                                radius: Theme.radiusPill
                                border.width: 0
                                color: imgGridDelMouse.containsMouse
                                       ? Theme.red
                                       : Qt.rgba(Theme.mantle.r, Theme.mantle.g, Theme.mantle.b, 0.84)

                                Text {
                                    anchors.centerIn: parent
                                    text: ""
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeXs
                                    color: imgGridDelMouse.containsMouse ? Theme.accentForeground : Theme.text
                                }

                                MouseArea {
                                    id: imgGridDelMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: function(mouse) {
                                        mouse.accepted = true;
                                        root.closeContextMenu();
                                        if (!gridDelegate.isApps)
                                            root.deleteClipboardItem(gridDelegate.modelData);
                                    }
                                }
                            }

                            // Floating Bottom-Left Dimensions/Size Pill
                            Rectangle {
                                visible: !gridDelegate.isApps && gridDelegate.modelData.imageCompactMeta.length > 0
                                anchors.bottom: parent.bottom
                                anchors.left: parent.left
                                anchors.margins: 6
                                implicitHeight: 18
                                implicitWidth: imgMetaText.implicitWidth + 10
                                radius: Theme.radiusPill
                                border.width: 0
                                color: Qt.rgba(Theme.mantle.r, Theme.mantle.g, Theme.mantle.b, 0.84)

                                Text {
                                    id: imgMetaText
                                    anchors.centerIn: parent
                                    text: !gridDelegate.isApps ? gridDelegate.modelData.imageCompactMeta : ""
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 9
                                    color: Theme.subtext1
                                }
                            }
                        }

                        // Clipboard TEXT / URL / CODE Grid Card Content (126 px card)
                        ColumnLayout {
                            visible: !gridDelegate.isApps && !gridDelegate.modelData.isImage
                            anchors.fill: gridCard
                            anchors.margins: Theme.spaceSm
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 4

                                Rectangle {
                                    implicitHeight: 18
                                    implicitWidth: gridBadgeRow.implicitWidth + 10
                                    radius: Theme.radiusPill
                                    border.width: 0
                                    color: !gridDelegate.isApps
                                           ? Qt.rgba(
                                                 root.badgeColorFor(gridDelegate.modelData.kind).r,
                                                 root.badgeColorFor(gridDelegate.modelData.kind).g,
                                                 root.badgeColorFor(gridDelegate.modelData.kind).b,
                                                 0.15
                                             )
                                           : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.40)

                                    Row {
                                        id: gridBadgeRow
                                        anchors.centerIn: parent
                                        spacing: 3

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: !gridDelegate.isApps ? root.badgeIconFor(gridDelegate.modelData.kind) : ""
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fontSizeXs
                                            color: !gridDelegate.isApps ? root.badgeColorFor(gridDelegate.modelData.kind) : Theme.subtext0
                                        }

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: !gridDelegate.isApps ? gridDelegate.modelData.kind : ""
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 9
                                            font.weight: Font.Bold
                                            color: !gridDelegate.isApps ? root.badgeColorFor(gridDelegate.modelData.kind) : Theme.subtext0
                                        }
                                    }
                                }

                                Text {
                                    visible: !gridDelegate.isApps && gridDelegate.modelData.pinned
                                    text: "󰐃"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.accent
                                }

                                Item {
                                    Layout.fillWidth: true
                                }

                                Rectangle {
                                    visible: gridMouse.containsMouse || gridDelMouse.containsMouse || gridDelegate.isSelected
                                    implicitWidth: 20
                                    implicitHeight: 20
                                    radius: Theme.radiusSm
                                    border.width: 0
                                    color: gridDelMouse.containsMouse
                                           ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.22)
                                           : "transparent"

                                    Behavior on color {
                                        CAnim { kind: "effectsFast" }
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        text: ""
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeXs
                                        color: gridDelMouse.containsMouse ? Theme.red : Theme.overlay1
                                    }

                                    MouseArea {
                                        id: gridDelMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: function(mouse) {
                                            mouse.accepted = true;
                                            root.closeContextMenu();
                                            if (!gridDelegate.isApps)
                                                root.deleteClipboardItem(gridDelegate.modelData);
                                        }
                                    }
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                verticalAlignment: Text.AlignTop
                                text: !gridDelegate.isApps ? gridDelegate.modelData.displayTitle : ""
                                font.family: (!gridDelegate.isApps && (gridDelegate.modelData.kind === "CODE" || gridDelegate.modelData.kind === "URL"))
                                             ? Theme.fontFamily
                                             : Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeSm
                                color: gridDelegate.isSelected ? Theme.text : Theme.subtext1
                                elide: Text.ElideRight
                                maximumLineCount: 4
                                wrapMode: Text.WrapAnywhere
                            }
                        }
                    }
                }

                // Empty State
                ColumnLayout {
                    anchors.centerIn: parent
                    visible: root.activeItems.length === 0
                             && !root.clipboardLoading
                             && !(root.inWindowMode && root.windowsLoading)
                             && !(root.inFileMode && root.fileSearchLoading)
                    spacing: Theme.spaceXs

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.inCommandMode
                              ? ""
                              : (root.inWindowMode
                                 ? "󰖯"
                                 : (root.inWebMode
                                    ? "󰖟"
                                    : (root.inFileMode
                                       ? "󰉋"
                                       : (root.activeMode === "apps" ? "󰍉" : "󰅌"))))
                        font.family: Theme.fontFamily
                        font.pixelSize: 26
                        color: Theme.overlay0
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: {
                            if (root.inCommandMode)
                                return "No matching commands";
                            if (root.inWindowMode)
                                return root.openWindows.length === 0 ? "No open windows" : "No matching windows";
                            if (root.inWebMode)
                                return "Type a search query after ?";
                            if (root.inFileMode) {
                                if (root.fileSearchError.length > 0)
                                    return root.fileSearchError;
                                if (root.fileSearchStatusHint.length > 0)
                                    return root.fileSearchStatusHint;
                                return "No matching files";
                            }
                            if (root.activeMode === "apps") {
                                if (root.showingHiddenApps)
                                    return "No hidden applications";
                                return root.calcMatch ? "Press Enter to copy calculation result" : "No matching applications";
                            }
                            return root.clipboardEntries.length === 0 ? "No clipboard history" : "No matching items";
                        }
                        font.family: Theme.fontFamilySans
                        font.pixelSize: Theme.fontSizeSm
                        color: Theme.overlay1
                    }
                }
            }

            // -----------------------------------------------------------------
            // Inline Image Preview Card (Selected Clipboard Image in List View)
            // -----------------------------------------------------------------
            Rectangle {
                id: imagePreviewCard
                Layout.fillWidth: true
                visible: root.viewMode === "list" && root.selectedClipboardItem !== null && root.selectedClipboardItem.isImage
                implicitHeight: visible ? 76 : 0
                radius: Theme.radiusMd
                color: Qt.rgba(Theme.crust.r, Theme.crust.g, Theme.crust.b, 0.45)
                border.width: 0

                readonly property string previewUrl: root.selectedClipboardItem
                                                   ? root.previewSourceFor(root.selectedClipboardItem.id)
                                                   : ""

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 6
                    spacing: Theme.spaceSm

                    ClippingRectangle {
                        implicitWidth: 112
                        Layout.fillHeight: true
                        radius: Theme.radiusSm
                        color: Theme.crust
                        border.width: 0

                        Image {
                            id: largeThumb
                            anchors.fill: parent
                            anchors.margins: 2
                            visible: imagePreviewCard.previewUrl !== "" && status === Image.Ready
                            source: imagePreviewCard.previewUrl
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            cache: false
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: !largeThumb.visible
                            text: "󰋩"
                            font.family: Theme.fontFamily
                            font.pixelSize: 22
                            color: Theme.mauve
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            text: "Clipboard Image Preview"
                            font.family: Theme.fontFamilySans
                            font.pixelSize: Theme.fontSizeSm
                            font.weight: Font.Bold
                            color: Theme.mauve
                        }

                        Text {
                            text: root.selectedClipboardItem ? root.selectedClipboardItem.imageMeta : ""
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeXs
                            color: Theme.text
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        Text {
                            text: "Press Enter to paste  •  Del to delete"
                            font.family: Theme.fontFamilySans
                            font.pixelSize: Theme.fontSizeXs
                            color: Theme.subtext0
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // Internal Floating Right-Click Context Menu Overlay
        // ---------------------------------------------------------------------
        MouseArea {
            anchors.fill: parent
            visible: root.contextMenuOpen
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            onClicked: function(mouse) {
                mouse.accepted = true;
                root.closeContextMenu();
                searchInput.forceActiveFocus();
            }
        }

        Rectangle {
            id: contextMenuCard
            visible: root.contextMenuOpen || opacity > 0.01
            width: 214
            implicitHeight: ctxMenuColumn.implicitHeight + Theme.spaceSm
            x: Math.max(8, Math.min(paletteCard.width - width - 8, root.contextMenuAnchorX))
            y: Math.max(8, Math.min(paletteCard.height - height - 8, root.contextMenuAnchorY))
            radius: 12
            color: Qt.rgba(Theme.crust.r, Theme.crust.g, Theme.crust.b, 0.96)
            border.width: 0
            clip: true

            transformOrigin: Item.TopLeft
            opacity: root.contextMenuOpen ? 1.0 : 0.0
            scale: root.contextMenuOpen ? 1.0 : 0.92

            Behavior on opacity {
                NumberAnimation {
                    duration: 160
                    easing.type: Easing.OutQuint
                }
            }

            Behavior on scale {
                NumberAnimation {
                    duration: 160
                    easing.type: Easing.OutQuint
                }
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
                onClicked: function(mouse) {
                    mouse.accepted = true;
                }
            }

            ColumnLayout {
                id: ctxMenuColumn
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Theme.spaceXs
                spacing: 2

                Repeater {
                    model: root.contextMenuActions

                    delegate: Rectangle {
                        id: ctxActionDelegate
                        required property var modelData

                        Layout.fillWidth: true
                        implicitHeight: 30
                        radius: Theme.radiusSm
                        scale: ctxMouse.pressed ? Theme.pressScale : 1.0
                        color: ctxMouse.containsMouse ? Theme.surfaceHover : "transparent"

                        Behavior on scale {
                            Anim { kind: "spatialFast" }
                        }

                        Behavior on color {
                            CAnim { kind: "effectsFast" }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: Theme.spaceSm
                            anchors.rightMargin: Theme.spaceSm
                            spacing: Theme.spaceSm

                            Text {
                                text: ctxActionDelegate.modelData.icon
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.iconSizeSm
                                color: {
                                    if (ctxActionDelegate.modelData.destructive)
                                        return ctxMouse.containsMouse ? Theme.red : Theme.subtext0;
                                    return ctxMouse.containsMouse ? Theme.accent : Theme.subtext0;
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: ctxActionDelegate.modelData.label
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeSm
                                font.weight: ctxMouse.containsMouse ? Font.DemiBold : Font.Normal
                                color: {
                                    if (ctxActionDelegate.modelData.destructive)
                                        return ctxMouse.containsMouse ? Theme.red : Theme.text;
                                    return ctxMouse.containsMouse ? Theme.accent : Theme.text;
                                }
                                elide: Text.ElideRight
                            }
                        }

                        MouseArea {
                            id: ctxMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: function(mouse) {
                                mouse.accepted = true;
                                root.runContextAction(ctxActionDelegate.modelData.id);
                            }
                        }
                    }
                }
            }
        }
    }
}
