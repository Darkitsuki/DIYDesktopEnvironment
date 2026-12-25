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
    readonly property bool showingHiddenApps: root.activeMode === "apps" && searchInput.text.trim().toLowerCase().startsWith(":hidden")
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

    readonly property var calcMatch: root.evaluateExpression(searchInput.text)
    readonly property bool calcTakesEnter: calcMatch !== null && (calcMatch.explicit || activeItems.length === 0)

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
        const rawQ = searchInput.text.trim().toLowerCase();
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

            let rank = 0;
            if (q.length > 0) {
                const nameL = name.toLowerCase();
                const genericL = genericName.toLowerCase();
                const commentL = comment.toLowerCase();
                const kwL = keywords.toLowerCase();
                const idL = id.toLowerCase();

                if (nameL === q)
                    rank = 0;
                else if (nameL.startsWith(q))
                    rank = 1;
                else if (nameL.indexOf(" " + q) !== -1 || nameL.indexOf("-" + q) !== -1)
                    rank = 2;
                else if (nameL.indexOf(q) !== -1)
                    rank = 3;
                else if (genericL.indexOf(q) !== -1 || kwL.indexOf(q) !== -1 || idL.indexOf(q) !== -1)
                    rank = 4;
                else if (commentL.indexOf(q) !== -1)
                    rank = 5;
                else
                    continue;
            }

            const execCmd = entry.execString || (entry.command && entry.command.length > 0 ? entry.command.join(" ") : "");

            matches.push({
                entry: entry,
                id: id,
                name: name || id,
                subtitle: comment || genericName || id,
                category: root.pickCategory(entry.categories),
                iconName: entry.icon || "",
                execCommand: execCmd,
                pinned: !!(id && pins[id]),
                hidden: isHidden,
                rank: rank
            });
        }

        matches.sort(function(a, b) {
            if (a.pinned !== b.pinned)
                return a.pinned ? -1 : 1;
            if (a.rank !== b.rank)
                return a.rank - b.rank;
            return a.name.localeCompare(b.name);
        });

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

    readonly property var activeItems: root.activeMode === "apps" ? root.filteredApps : root.filteredClipboard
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

        if (actionId === "app_open") {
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
            activateAppItem(item);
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
                                text: ""
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.iconSizeSm
                                color: searchInput.activeFocus ? Theme.accent : Theme.subtext0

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
                                          ? "Search apps or type = to calculate..."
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
                                        visible: root.filteredApps.length > 0
                                        implicitHeight: 14
                                        implicitWidth: appsCountText.implicitWidth + 6
                                        radius: Theme.radiusPill
                                        color: root.activeMode === "apps"
                                               ? Qt.rgba(Theme.accentForeground.r, Theme.accentForeground.g, Theme.accentForeground.b, 0.20)
                                               : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.50)

                                        Text {
                                            id: appsCountText
                                            anchors.centerIn: parent
                                            text: root.filteredApps.length.toString()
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
                                    root.openContextMenu(
                                        rowDelegate.isApps ? "apps" : "clipboard",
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
                                    root.activateAppItem(rowDelegate.modelData);
                                else
                                    root.activateClipboardItem(rowDelegate.modelData);
                            }
                        }

                        // Apps List Row Content (44 px)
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

                                Text {
                                    anchors.centerIn: parent
                                    visible: appIcon.status !== Image.Ready
                                    text: "󰣆"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 20
                                    color: rowDelegate.isSelected ? Theme.accent : Theme.subtext0
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1

                                Text {
                                    Layout.fillWidth: true
                                    text: rowDelegate.isApps ? rowDelegate.modelData.name : ""
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeMd
                                    font.weight: Font.Bold
                                    color: rowDelegate.isSelected ? Theme.text : Theme.subtext1
                                    elide: Text.ElideRight
                                }

                                Text {
                                    Layout.fillWidth: true
                                    visible: text.length > 0
                                    text: rowDelegate.isApps ? rowDelegate.modelData.subtitle : ""
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.subtext0
                                    elide: Text.ElideRight
                                }
                            }

                            Text {
                                visible: rowDelegate.isApps && rowDelegate.modelData.pinned
                                text: "󰐃"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSm
                                color: Theme.accent
                            }

                            Rectangle {
                                visible: rowDelegate.isApps && rowDelegate.modelData.hidden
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
                                visible: rowDelegate.isApps && rowDelegate.modelData.category.length > 0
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
                                    text: rowDelegate.isApps ? rowDelegate.modelData.category : ""
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeXs
                                    color: rowDelegate.isSelected ? Theme.accent : Theme.subtext0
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
                                    root.openContextMenu(
                                        gridDelegate.isApps ? "apps" : "clipboard",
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
                                    root.activateAppItem(gridDelegate.modelData);
                                else
                                    root.activateClipboardItem(gridDelegate.modelData);
                            }
                        }

                        // Apps Grid Card Content (76 px card)
                        Item {
                            visible: gridDelegate.isApps
                            anchors.fill: gridCard
                            anchors.margins: 6

                            Text {
                                anchors.top: parent.top
                                anchors.right: parent.right
                                visible: gridDelegate.isApps && gridDelegate.modelData.pinned
                                text: "󰐃"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.accent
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

                                    Text {
                                        anchors.centerIn: parent
                                        visible: gridAppIcon.status !== Image.Ready
                                        text: "󰣆"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 24
                                        color: gridDelegate.isSelected ? Theme.accent : Theme.subtext0
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    text: gridDelegate.isApps ? gridDelegate.modelData.name : ""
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
                    visible: root.activeItems.length === 0 && !root.clipboardLoading
                    spacing: Theme.spaceXs

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.activeMode === "apps" ? "󰍉" : "󰅌"
                        font.family: Theme.fontFamily
                        font.pixelSize: 26
                        color: Theme.overlay0
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.activeMode === "apps"
                              ? (root.showingHiddenApps
                                 ? "No hidden applications"
                                 : (root.calcMatch ? "Press Enter to copy calculation result" : "No matching applications"))
                              : (root.clipboardEntries.length === 0 ? "No clipboard history" : "No matching items")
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
