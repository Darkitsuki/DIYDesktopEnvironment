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
import "clipboard/InsertCatalog.js" as InsertCatalog

PanelWindow {
    id: root

    property bool isOpen: false
    property bool windowPinned: false
    property bool forceHideNow: false
    property bool temporarilyUnfocusedForPaste: false

    property string activeTab: "clipboard" // "clipboard" | "emoji" | "kaomoji" | "symbols"
    property string clipboardFilter: "all" // "all" | "pinned" | "images"
    property string emojiCategory: "All"
    property string kaomojiCategory: "All"
    property string symbolCategory: "All"
    property int selectedIndex: 0
    property string hoveredLabel: ""
    property bool clearConfirmActive: false

    property real dragOffsetX: 0
    property real dragOffsetY: 0

    // Clipboard state
    property var pinnedClipboardKeys: ({})
    property string pendingClipPinsSavePayload: ""
    property var clipboardEntries: []
    property bool clipboardLoading: false
    property var decodedPreviews: ({})
    property int previewRevision: 0
    property var previewQueue: []
    property string activePreviewId: ""
    property string activePreviewOutPath: ""

    // Recents state (up to 24 per kind)
    property var recentsMap: ({ emoji: [], kaomoji: [], symbols: [] })
    property string pendingRecentsSavePayload: ""

    // Context menu state
    property bool contextMenuOpen: false
    property var contextMenuItem: null
    property real contextMenuAnchorX: 0
    property real contextMenuAnchorY: 0

    readonly property string stateDir: ShellConfig.stateDir
    readonly property string clipPinsFilePath: stateDir.length > 0 ? (stateDir + "/clipboard-pins.json") : ""
    readonly property string legacyClipPinsFilePath: EnvConfig.homeDir.length > 0 ? (EnvConfig.homeDir + "/.local/state/quickshell-clipboard-pins.json") : ""
    readonly property string recentsFilePath: stateDir.length > 0 ? (stateDir + "/clipboard-recents.json") : ""

    readonly property var tabs: [
        { id: "clipboard", label: "Clipboard", icon: "󰅌", placeholder: "Search clipboard..." },
        { id: "emoji",     label: "Emoji",     icon: "󰞅", placeholder: "Search emoji..." },
        { id: "kaomoji",   label: "Kaomoji",   icon: "󰇳", placeholder: "Search kaomoji..." },
        { id: "symbols",   label: "Symbols",   icon: "Ω",  placeholder: "Search symbols..." }
    ]

    readonly property int activeTabIndex: {
        for (let i = 0; i < tabs.length; i++) {
            if (tabs[i].id === root.activeTab)
                return i;
        }
        return 0;
    }

    readonly property string activePlaceholder: {
        const t = tabs[root.activeTabIndex];
        return t ? t.placeholder : "Search clipboard...";
    }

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
        loadClipPins();
        loadRecents();
    }

    onIsOpenChanged: {
        if (!root.isOpen) {
            root.previewQueue = [];
            previewNextTimer.stop();
            root.clearConfirmActive = false;
            clearConfirmTimer.stop();
        }
    }

    onActiveTabChanged: {
        root.hoveredLabel = "";
        root.clearConfirmActive = false;
        clearConfirmTimer.stop();
        if (root.activeTab !== "clipboard") {
            root.previewQueue = [];
            previewNextTimer.stop();
        }
    }

    // -------------------------------------------------------------------------
    // Computed Counts & Filtered Models
    // -------------------------------------------------------------------------
    readonly property int totalClipboardCount: root.clipboardEntries.length

    readonly property int pinnedClipboardCount: {
        const pins = root.pinnedClipboardKeys;
        let count = 0;
        for (let i = 0; i < root.clipboardEntries.length; i++) {
            if (pins[root.clipboardEntries[i].rawLine])
                count++;
        }
        return count;
    }

    readonly property int imageClipboardCount: {
        let count = 0;
        for (let i = 0; i < root.clipboardEntries.length; i++) {
            if (root.clipboardEntries[i].isImage)
                count++;
        }
        return count;
    }

    readonly property var filteredClipboard: {
        const pins = root.pinnedClipboardKeys;
        const q = searchInput.text.trim().toLowerCase();
        const filter = root.clipboardFilter;
        const pinnedMatches = [];
        const regularMatches = [];

        for (let i = 0; i < root.clipboardEntries.length; i++) {
            const base = root.clipboardEntries[i];
            const isPinned = !!pins[base.rawLine];
            if (filter === "pinned" && !isPinned)
                continue;
            if (filter === "images" && !base.isImage)
                continue;
            if (q.length > 0 && base.searchText.indexOf(q) === -1)
                continue;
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

    readonly property var activeCategoryList: {
        if (root.activeTab === "emoji")
            return ["All", "Recent"].concat(InsertCatalog.EMOJI_CATEGORIES);
        if (root.activeTab === "kaomoji")
            return ["All", "Recent"].concat(InsertCatalog.KAOMOJI_CATEGORIES);
        if (root.activeTab === "symbols")
            return ["All", "Recent"].concat(InsertCatalog.SYMBOL_CATEGORIES);
        return [];
    }

    readonly property string activeCategory: {
        if (root.activeTab === "emoji")
            return root.emojiCategory;
        if (root.activeTab === "kaomoji")
            return root.kaomojiCategory;
        if (root.activeTab === "symbols")
            return root.symbolCategory;
        return "All";
    }

    function setActiveCategory(cat) {
        if (root.activeTab === "emoji")
            root.emojiCategory = cat;
        else if (root.activeTab === "kaomoji")
            root.kaomojiCategory = cat;
        else if (root.activeTab === "symbols")
            root.symbolCategory = cat;
        root.selectedIndex = 0;
        root.hoveredLabel = "";
        syncViewScroll();
        searchInput.forceActiveFocus();
    }

    function filterCatalog(entries, recentsKey, selectedCat, queryRaw) {
        const q = (queryRaw || "").trim().toLowerCase();
        const tokens = q.length > 0
            ? q.split(/\s+/).filter(function(t) { return t.length > 0; })
            : [];

        let sourceList = [];
        if (selectedCat === "Recent") {
            const recentVals = (root.recentsMap && Array.isArray(root.recentsMap[recentsKey]))
                ? root.recentsMap[recentsKey]
                : [];
            const byVal = {};
            for (let i = 0; i < entries.length; i++)
                byVal[entries[i].value] = entries[i];
            for (let j = 0; j < recentVals.length; j++) {
                const v = recentVals[j];
                if (byVal[v])
                    sourceList.push(byVal[v]);
                else if (typeof v === "string" && v.length > 0)
                    sourceList.push({ value: v, name: v, keywords: "", category: "Recent" });
            }
        } else if (selectedCat === "All") {
            sourceList = entries;
        } else {
            for (let i = 0; i < entries.length; i++) {
                if (entries[i].category === selectedCat)
                    sourceList.push(entries[i]);
            }
        }

        if (tokens.length === 0)
            return sourceList;

        const exactMatches = [];
        const otherMatches = [];
        for (let i = 0; i < sourceList.length; i++) {
            const item = sourceList[i];
            const hay = (item.name + " " + item.keywords + " " + item.category + " " + item.value).toLowerCase();
            let allMatch = true;
            for (let t = 0; t < tokens.length; t++) {
                if (hay.indexOf(tokens[t]) === -1) {
                    allMatch = false;
                    break;
                }
            }
            if (!allMatch)
                continue;
            const lowerName = (item.name || "").toLowerCase();
            if (lowerName.indexOf(q) === 0 || item.value === q)
                exactMatches.push(item);
            else
                otherMatches.push(item);
        }
        return exactMatches.concat(otherMatches);
    }

    readonly property var filteredEmojis: filterCatalog(InsertCatalog.EMOJIS, "emoji", root.emojiCategory, searchInput.text)
    readonly property var filteredKaomojis: filterCatalog(InsertCatalog.KAOMOJIS, "kaomoji", root.kaomojiCategory, searchInput.text)
    readonly property var filteredSymbols: filterCatalog(InsertCatalog.SYMBOLS, "symbols", root.symbolCategory, searchInput.text)

    readonly property var activeItems: {
        if (root.activeTab === "clipboard")
            return root.filteredClipboard;
        if (root.activeTab === "emoji")
            return root.filteredEmojis;
        if (root.activeTab === "kaomoji")
            return root.filteredKaomojis;
        return root.filteredSymbols;
    }

    readonly property var selectedClipboardItem: {
        if (root.activeTab !== "clipboard")
            return null;
        if (root.selectedIndex < 0 || root.selectedIndex >= root.filteredClipboard.length)
            return null;
        return root.filteredClipboard[root.selectedIndex];
    }

    readonly property string selectedCatalogPreviewText: {
        if (root.hoveredLabel.length > 0)
            return root.hoveredLabel;
        const items = root.activeItems;
        if (!items || items.length === 0 || root.selectedIndex < 0 || root.selectedIndex >= items.length)
            return "";
        const it = items[root.selectedIndex];
        if (!it)
            return "";
        return it.value + "  " + it.name + (it.category ? ("  ·  " + it.category) : "");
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

    onSelectedClipboardItemChanged: {
        if (root.isOpen && root.activeTab === "clipboard" && selectedClipboardItem && selectedClipboardItem.isImage)
            root.requestImagePreview(selectedClipboardItem);
    }

    // -------------------------------------------------------------------------
    // Persistent Clipboard Pins & Recents (Deferred 0ms Save Queues)
    // -------------------------------------------------------------------------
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

    function writeClipPinsPayload(payload) {
        if (root.clipPinsFilePath.length === 0)
            return;
        if (clipPinsSaveProc.running) {
            root.pendingClipPinsSavePayload = payload;
            return;
        }
        clipPinsSaveProc.command = [
            "sh", "-c",
            "mkdir -p \"$(dirname \"$1\")\" && printf '%s\\n' \"$2\" > \"$1\"",
            "_", root.clipPinsFilePath, payload
        ];
        clipPinsSaveProc.running = true;
    }

    function saveClipPins(pinsMap) {
        writeClipPinsPayload(JSON.stringify(Object.keys(pinsMap)));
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

    function loadRecents() {
        if (recentsLoadProc.running || root.recentsFilePath.length === 0)
            return;
        recentsLoadProc.command = [
            "sh", "-c",
            "[ -r \"$1\" ] && cat \"$1\" || printf '{\"emoji\":[],\"kaomoji\":[],\"symbols\":[]}'",
            "_", root.recentsFilePath
        ];
        recentsLoadProc.running = true;
    }

    function writeRecentsPayload(payload) {
        if (root.recentsFilePath.length === 0)
            return;
        if (recentsSaveProc.running) {
            root.pendingRecentsSavePayload = payload;
            return;
        }
        recentsSaveProc.command = [
            "sh", "-c",
            "mkdir -p \"$(dirname \"$1\")\" && printf '%s\\n' \"$2\" > \"$1\"",
            "_", root.recentsFilePath, payload
        ];
        recentsSaveProc.running = true;
    }

    function recordRecent(kind, value) {
        if ((kind !== "emoji" && kind !== "kaomoji" && kind !== "symbols") || !value)
            return;
        const prev = (root.recentsMap && Array.isArray(root.recentsMap[kind]))
            ? root.recentsMap[kind]
            : [];
        const nextList = [value];
        for (let i = 0; i < prev.length && nextList.length < 24; i++) {
            if (prev[i] !== value && typeof prev[i] === "string" && prev[i].length > 0)
                nextList.push(prev[i]);
        }
        const nextMap = {
            emoji: kind === "emoji" ? nextList : ((root.recentsMap && root.recentsMap.emoji) ? root.recentsMap.emoji : []),
            kaomoji: kind === "kaomoji" ? nextList : ((root.recentsMap && root.recentsMap.kaomoji) ? root.recentsMap.kaomoji : []),
            symbols: kind === "symbols" ? nextList : ((root.recentsMap && root.recentsMap.symbols) ? root.recentsMap.symbols : [])
        };
        root.recentsMap = nextMap;
        writeRecentsPayload(JSON.stringify(nextMap));
    }

    // -------------------------------------------------------------------------
    // Clipboard Parsing & Thumbnail Decode Queue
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
        if (root.isOpen && root.activeTab === "clipboard") {
            const list = root.filteredClipboard;
            let queued = 0;
            for (let j = 0; j < list.length && queued < 6; j++) {
                if (list[j].isImage) {
                    root.requestImagePreview(list[j]);
                    queued++;
                }
            }
        }
    }

    function refreshClipboard() {
        if (clipListProc.running)
            return;
        root.clipboardLoading = true;
        clipListProc.running = true;
    }

    function requestImagePreview(item) {
        if (!root.isOpen || root.activeTab !== "clipboard")
            return;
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
        if (!root.isOpen || root.activeTab !== "clipboard" || previewDecoderProc.running || root.previewQueue.length === 0)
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
        const _rev = root.previewRevision;
        if (!itemId || _rev < 0)
            return "";
        const val = root.decodedPreviews[itemId];
        if (!val || val === "error")
            return "";
        return val;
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

    // -------------------------------------------------------------------------
    // Processes & Timers (Zero Synchronous Restart Inside onExited)
    // -------------------------------------------------------------------------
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
        onExited: function() {
            if (root.pendingClipPinsSavePayload.length > 0)
                clipPinsSaveRetryTimer.restart();
        }
    }

    Timer {
        id: clipPinsSaveRetryTimer
        interval: 0
        repeat: false
        onTriggered: {
            if (root.pendingClipPinsSavePayload.length === 0 || clipPinsSaveProc.running)
                return;
            const nextPayload = root.pendingClipPinsSavePayload;
            root.pendingClipPinsSavePayload = "";
            root.writeClipPinsPayload(nextPayload);
        }
    }

    Process {
        id: recentsLoadProc
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = text.trim();
                const clean = { emoji: [], kaomoji: [], symbols: [] };
                if (!raw) {
                    root.recentsMap = clean;
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
                        const kinds = ["emoji", "kaomoji", "symbols"];
                        for (let k = 0; k < kinds.length; k++) {
                            const key = kinds[k];
                            if (Array.isArray(parsed[key])) {
                                const arr = [];
                                for (let i = 0; i < parsed[key].length && arr.length < 24; i++) {
                                    if (typeof parsed[key][i] === "string" && parsed[key][i].length > 0)
                                        arr.push(parsed[key][i]);
                                }
                                clean[key] = arr;
                            }
                        }
                    }
                } catch (e) {
                    // Keep empty defaults on malformed file
                }
                root.recentsMap = clean;
            }
        }
    }

    Process {
        id: recentsSaveProc
        onExited: function() {
            if (root.pendingRecentsSavePayload.length > 0)
                recentsSaveRetryTimer.restart();
        }
    }

    Timer {
        id: recentsSaveRetryTimer
        interval: 0
        repeat: false
        onTriggered: {
            if (root.pendingRecentsSavePayload.length === 0 || recentsSaveProc.running)
                return;
            const nextPayload = root.pendingRecentsSavePayload;
            root.pendingRecentsSavePayload = "";
            root.writeRecentsPayload(nextPayload);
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
            if (root.isOpen && root.activeTab === "clipboard" && root.previewQueue.length > 0)
                previewNextTimer.restart();
        }
    }

    Timer {
        id: previewNextTimer
        interval: 0
        repeat: false
        onTriggered: root.processNextPreview()
    }

    Process {
        id: clipDeleteProc
        onExited: function() {
            clipRefreshTimer.restart();
        }
    }

    Timer {
        id: clipRefreshTimer
        interval: 0
        repeat: false
        onTriggered: root.refreshClipboard()
    }

    Process {
        id: clipWipeProc
        onExited: function() {
            root.clipboardEntries = [];
            root.selectedIndex = 0;
        }
    }

    Timer {
        id: clearConfirmTimer
        interval: 3000
        repeat: false
        onTriggered: root.clearConfirmActive = false
    }

    // Exact 85 ms / 140 ms focus-release + paste dispatch pipeline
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
    // Context Menu Actions
    // -------------------------------------------------------------------------
    readonly property var contextMenuActions: {
        const clip = root.contextMenuItem;
        if (!clip)
            return [];
        const actions = [
            { id: "clip_paste", label: "Paste Now", icon: "󰆒", destructive: false },
            { id: "clip_copy", label: "Copy Only", icon: "󰆏", destructive: false }
        ];
        if (!clip.isImage) {
            actions.push({ id: "clip_copy_trimmed", label: "Copy Trimmed Text", icon: "󰃢", destructive: false });
        }
        if (clip.kind === "URL") {
            actions.push({ id: "clip_open_url", label: "Open in Browser", icon: "󰖟", destructive: false });
        }
        if (clip.isImage) {
            actions.push({ id: "clip_save_image", label: "Save Image to Pictures", icon: "󰋩", destructive: false });
        }
        actions.push({
            id: "clip_pin",
            label: clip.pinned ? "Unpin" : "Pin to Top",
            icon: clip.pinned ? "󰐄" : "󰐃",
            destructive: false
        });
        actions.push({ id: "clip_delete", label: "Delete Entry", icon: "", destructive: true });
        return actions;
    }

    function openContextMenu(item, sourceItem, localX, localY) {
        if (!item || !sourceItem)
            return;
        const mapped = sourceItem.mapToItem(paletteCard, localX, localY);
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

        if (actionId === "clip_paste") {
            pasteCliphistEntry(item);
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
        } else if (actionId === "clip_pin") {
            toggleClipboardPin(item);
            searchInput.forceActiveFocus();
        } else if (actionId === "clip_delete") {
            deleteClipboardItem(item);
            searchInput.forceActiveFocus();
        }
    }

    // -------------------------------------------------------------------------
    // Public API & Actions
    // -------------------------------------------------------------------------
    function normalizeTab(tabName) {
        if (tabName === "emoji" || tabName === "kaomoji" || tabName === "symbols" || tabName === "clipboard")
            return tabName;
        return "clipboard";
    }

    function openTab(tabName) {
        const target = normalizeTab(tabName);
        closeContextMenu();
        root.clearConfirmActive = false;
        clearConfirmTimer.stop();
        root.forceHideNow = false;
        root.temporarilyUnfocusedForPaste = false;

        if (root.isOpen) {
            if (root.activeTab === target) {
                close();
                return;
            }
            switchTab(target);
            return;
        }

        if (!root.windowPinned) {
            root.dragOffsetX = 0;
            root.dragOffsetY = 0;
        }

        root.activeTab = target;
        searchInput.text = "";
        root.selectedIndex = 0;
        root.hoveredLabel = "";
        root.isOpen = true;
        if (target === "clipboard") {
            loadClipPins();
            refreshClipboard();
        }
        focusTimer.restart();
    }

    function open() {
        if (!root.isOpen)
            openTab(root.activeTab || "clipboard");
        else
            focusTimer.restart();
    }

    function close() {
        closeContextMenu();
        root.clearConfirmActive = false;
        clearConfirmTimer.stop();
        root.previewQueue = [];
        previewNextTimer.stop();
        root.isOpen = false;
    }

    function toggle() {
        if (root.isOpen)
            close();
        else
            openTab(root.activeTab || "clipboard");
    }

    function switchTab(tabName) {
        const target = normalizeTab(tabName);
        closeContextMenu();
        root.clearConfirmActive = false;
        clearConfirmTimer.stop();
        if (root.activeTab === target) {
            searchInput.forceActiveFocus();
            return;
        }
        root.activeTab = target;
        root.selectedIndex = 0;
        root.hoveredLabel = "";
        if (target === "clipboard") {
            loadClipPins();
            refreshClipboard();
        }
        syncViewScroll();
        searchInput.forceActiveFocus();
    }

    function cycleTab(step) {
        const nextIdx = (root.activeTabIndex + step + root.tabs.length) % root.tabs.length;
        switchTab(root.tabs[nextIdx].id);
    }

    function toggleWindowPin() {
        root.windowPinned = !root.windowPinned;
        searchInput.forceActiveFocus();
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

    function syncViewScroll() {
        const idx = root.selectedIndex;
        if (idx < 0 || idx >= root.activeItems.length)
            return;
        if (root.activeTab === "clipboard")
            clipboardList.positionViewAtIndex(idx, ListView.Contain);
        else if (root.activeTab === "emoji")
            emojiGrid.positionViewAtIndex(idx, GridView.Contain);
        else if (root.activeTab === "kaomoji")
            kaomojiGrid.positionViewAtIndex(idx, GridView.Contain);
        else
            symbolsGrid.positionViewAtIndex(idx, GridView.Contain);
    }

    function moveSelection(delta) {
        const total = root.activeItems.length;
        if (total <= 0)
            return;
        const next = Math.max(0, Math.min(total - 1, root.selectedIndex + delta));
        root.selectedIndex = next;
        root.hoveredLabel = "";
        syncViewScroll();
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

    function triggerPasteSequence() {
        if (!root.windowPinned) {
            root.forceHideNow = true;
            close();
        } else {
            root.temporarilyUnfocusedForPaste = true;
            restoreFocusTimer.restart();
        }
        pasteDispatchTimer.restart();
    }

    function pasteCliphistEntry(entry) {
        const rawLine = (typeof entry === "string") ? entry : (entry && entry.rawLine ? entry.rawLine : "");
        if (!rawLine)
            return;
        copyEntryOnly(rawLine);
        triggerPasteSequence();
    }

    function pastePlainText(text, kind) {
        if (!text || text.length === 0)
            return;
        Quickshell.execDetached(["wl-copy", "--", text]);
        if (kind === "emoji" || kind === "kaomoji" || kind === "symbols")
            recordRecent(kind, text);
        triggerPasteSequence();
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

    function handleClearAllClick() {
        if (root.clipboardEntries.length === 0)
            return;
        if (!root.clearConfirmActive) {
            root.clearConfirmActive = true;
            clearConfirmTimer.restart();
            return;
        }
        root.clearConfirmActive = false;
        clearConfirmTimer.stop();
        wipeClipboard();
    }

    function wipeClipboard() {
        if (clipWipeProc.running || clipDeleteProc.running)
            return;
        root.decodedPreviews = ({});
        root.previewQueue = [];
        previewNextTimer.stop();
        root.pinnedClipboardKeys = ({});
        saveClipPins({});
        clipWipeProc.command = [
            "sh", "-c",
            "cliphist wipe && rm -f /tmp/qs-cliphist-preview-*.png && if command -v notify-send >/dev/null 2>&1; then notify-send -u low -t 2000 \"Clipboard\" \"History cleared\"; fi"
        ];
        clipWipeProc.running = true;
    }

    function activateCurrent() {
        const items = root.activeItems;
        if (!items || items.length === 0 || root.selectedIndex < 0 || root.selectedIndex >= items.length)
            return;
        const item = items[root.selectedIndex];
        if (!item)
            return;
        if (root.activeTab === "clipboard")
            pasteCliphistEntry(item);
        else
            pastePlainText(item.value, root.activeTab);
    }

    function handleKeyPress(event) {
        const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
        const shift = (event.modifiers & Qt.ShiftModifier) !== 0;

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

        if (root.contextMenuOpen)
            closeContextMenu();

        if (ctrl && event.key === Qt.Key_1) {
            event.accepted = true;
            switchTab("clipboard");
            return;
        }
        if (ctrl && event.key === Qt.Key_2) {
            event.accepted = true;
            switchTab("emoji");
            return;
        }
        if (ctrl && event.key === Qt.Key_3) {
            event.accepted = true;
            switchTab("kaomoji");
            return;
        }
        if (ctrl && event.key === Qt.Key_4) {
            event.accepted = true;
            switchTab("symbols");
            return;
        }

        if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
            event.accepted = true;
            cycleTab((event.key === Qt.Key_Backtab || shift) ? -1 : 1);
            return;
        }

        if (root.activeTab === "clipboard") {
            if (event.key === Qt.Key_Down || (ctrl && (event.key === Qt.Key_N || event.key === Qt.Key_J))) {
                event.accepted = true;
                moveSelection(1);
            } else if (event.key === Qt.Key_Up || (ctrl && (event.key === Qt.Key_P || event.key === Qt.Key_K))) {
                event.accepted = true;
                moveSelection(-1);
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                event.accepted = true;
                activateCurrent();
            } else if (event.key === Qt.Key_Delete) {
                event.accepted = true;
                if (root.selectedClipboardItem)
                    deleteClipboardItem(root.selectedClipboardItem);
            }
        } else {
            const cols = root.activeTab === "kaomoji" ? 2 : 7;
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
            }
        }
    }

    // -------------------------------------------------------------------------
    // Layer-Shell Window Configuration
    // -------------------------------------------------------------------------
    visible: !root.forceHideNow && (root.isOpen || paletteCard.opacity > 0.01)
    color: "transparent"
    screen: root.focusedScreen

    WlrLayershell.namespace: "quickshell-clipboard"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: (root.isOpen && !root.temporarilyUnfocusedForPaste) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    WlrLayershell.exclusionMode: ExclusionMode.Ignore

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    // Transparent backdrop: click outside closes unless windowPinned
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

    // Vertical Windows 11-inspired Flat Borderless Soft Tonal Panel (380 x 480 px)
    Rectangle {
        id: paletteCard

        readonly property real baseCenterX: Math.round((root.width - width) / 2)
        readonly property real baseCenterY: Math.round((root.height - height) / 2)

        width: 380
        height: 480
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

        // Top centered accentActive pill indicator when pinned
        Rectangle {
            anchors.top: parent.top
            anchors.topMargin: 3
            anchors.horizontalCenter: parent.horizontalCenter
            width: root.windowPinned ? 56 : 0
            height: 3
            radius: Theme.radiusPill
            color: Theme.accentActive
            opacity: root.windowPinned ? 0.92 : 0.0
            z: 6

            Behavior on width {
                Anim { kind: "spatialFast" }
            }

            Behavior on opacity {
                Anim { kind: "effects" }
            }
        }

        // Background drag & click absorber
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
            // Zone 1: Top Chrome (28 px) — Drag Handle + Pin + Close
            // -----------------------------------------------------------------
            Item {
                id: topChrome
                Layout.fillWidth: true
                implicitHeight: 28

                MouseArea {
                    id: headerDragArea
                    anchors.fill: parent
                    hoverEnabled: true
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

                // Centered drag handle pill
                Rectangle {
                    anchors.centerIn: parent
                    width: 36
                    height: 4
                    radius: Theme.radiusPill
                    color: Theme.surface2
                    opacity: (headerDragArea.containsMouse || headerDragArea.dragging) ? 0.95 : 0.65

                    Behavior on opacity {
                        Anim { kind: "effectsFast" }
                    }
                }

                // Right-aligned Pin & Close buttons
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4

                    Rectangle {
                        id: pinWindowBtn
                        width: 26
                        height: 26
                        radius: Theme.radiusPill
                        border.width: 0
                        scale: pinWindowMouse.pressed ? Theme.pressScale : 1.0
                        color: {
                            if (root.windowPinned)
                                return Qt.rgba(Theme.accentActive.r, Theme.accentActive.g, Theme.accentActive.b, pinWindowMouse.containsMouse ? 0.34 : 0.24);
                            return pinWindowMouse.containsMouse
                                ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.55)
                                : "transparent";
                        }

                        Behavior on color {
                            CAnim { kind: "effectsFast" }
                        }

                        Behavior on scale {
                            Anim { kind: "spatialFast" }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: root.windowPinned ? "󰐃" : "󰐄"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSm
                            color: root.windowPinned ? Theme.accent : (pinWindowMouse.containsMouse ? Theme.text : Theme.subtext0)

                            Behavior on color {
                                CAnim { kind: "effectsFast" }
                            }
                        }

                        MouseArea {
                            id: pinWindowMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggleWindowPin()
                        }
                    }

                    Rectangle {
                        id: closeWindowBtn
                        width: 26
                        height: 26
                        radius: Theme.radiusPill
                        border.width: 0
                        scale: closeWindowMouse.pressed ? Theme.pressScale : 1.0
                        color: closeWindowMouse.containsMouse
                            ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.22)
                            : "transparent"

                        Behavior on color {
                            CAnim { kind: "effectsFast" }
                        }

                        Behavior on scale {
                            Anim { kind: "spatialFast" }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: ""
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSm
                            color: closeWindowMouse.containsMouse ? Theme.red : Theme.subtext0

                            Behavior on color {
                                CAnim { kind: "effectsFast" }
                            }
                        }

                        MouseArea {
                            id: closeWindowMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.windowPinned = false;
                                root.close();
                            }
                        }
                    }
                }
            }

            // -----------------------------------------------------------------
            // Zone 2: 4-Tab Icon Bar (Segmented Soft Tonal Track on Theme.crust)
            // -----------------------------------------------------------------
            Rectangle {
                id: tabBarTrack
                Layout.fillWidth: true
                implicitHeight: 34
                radius: Theme.radiusMd
                color: Qt.rgba(Theme.crust.r, Theme.crust.g, Theme.crust.b, 0.52)
                border.width: 0

                // Sliding active pill
                Rectangle {
                    id: tabSlidePill
                    y: 3
                    height: parent.height - 6
                    width: (parent.width - 6) / 4
                    x: 3 + root.activeTabIndex * width
                    radius: Theme.radiusSm + 2
                    color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22)
                    border.width: 0

                    Behavior on x {
                        Anim { kind: "spatialFast" }
                    }
                }

                Row {
                    anchors.fill: parent
                    anchors.margins: 3

                    Repeater {
                        model: root.tabs

                        delegate: Item {
                            id: tabDelegate
                            required property var modelData
                            required property int index

                            readonly property bool isActive: root.activeTab === tabDelegate.modelData.id

                            width: (tabBarTrack.width - 6) / 4
                            height: tabBarTrack.height - 6

                            Rectangle {
                                anchors.fill: parent
                                radius: Theme.radiusSm + 2
                                color: (!tabDelegate.isActive && tabMouse.containsMouse)
                                    ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.35)
                                    : "transparent"

                                Behavior on color {
                                    CAnim { kind: "effectsFast" }
                                }
                            }

                            Row {
                                anchors.centerIn: parent
                                spacing: 4

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: tabDelegate.modelData.icon
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeMd
                                    color: tabDelegate.isActive ? Theme.accent : (tabMouse.containsMouse ? Theme.text : Theme.subtext0)

                                    Behavior on color {
                                        CAnim { kind: "effectsFast" }
                                    }
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: tabDelegate.modelData.label
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeXs
                                    font.weight: tabDelegate.isActive ? Font.DemiBold : Font.Medium
                                    color: tabDelegate.isActive ? Theme.accent : (tabMouse.containsMouse ? Theme.text : Theme.subtext0)

                                    Behavior on color {
                                        CAnim { kind: "effectsFast" }
                                    }
                                }
                            }

                            MouseArea {
                                id: tabMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.switchTab(tabDelegate.modelData.id)
                            }
                        }
                    }
                }
            }

            // -----------------------------------------------------------------
            // Zone 3: Shared Search Input Well (Theme.crust, borderless)
            // -----------------------------------------------------------------
            Rectangle {
                id: searchWell
                Layout.fillWidth: true
                implicitHeight: 34
                radius: Theme.radiusMd
                color: Qt.rgba(Theme.crust.r, Theme.crust.g, Theme.crust.b, searchInput.activeFocus ? 0.62 : 0.44)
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
                            text: root.activePlaceholder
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
                                root.selectedIndex = 0;
                                root.hoveredLabel = "";
                            }

                            Keys.onPressed: function(event) {
                                root.handleKeyPress(event);
                            }
                        }
                    }

                    Rectangle {
                        visible: searchInput.text.length > 0
                        implicitWidth: 22
                        implicitHeight: 22
                        radius: Theme.radiusPill
                        border.width: 0
                        color: clearSearchMouse.containsMouse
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
                            color: clearSearchMouse.containsMouse ? Theme.text : Theme.subtext0
                        }

                        MouseArea {
                            id: clearSearchMouse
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

            // -----------------------------------------------------------------
            // Zone 4: Context Sub-header (26 px)
            // -----------------------------------------------------------------
            Item {
                id: contextSubHeader
                Layout.fillWidth: true
                implicitHeight: 26

                // Clipboard filter chips + 2-click Clear all
                RowLayout {
                    anchors.fill: parent
                    visible: root.activeTab === "clipboard"
                    spacing: 6

                    Row {
                        Layout.fillWidth: true
                        spacing: 4

                        Repeater {
                            model: [
                                { id: "all",    label: "All",    count: root.totalClipboardCount },
                                { id: "pinned", label: "Pinned", count: root.pinnedClipboardCount },
                                { id: "images", label: "Images", count: root.imageClipboardCount }
                            ]

                            delegate: Rectangle {
                                id: clipChipDelegate
                                required property var modelData

                                readonly property bool active: root.clipboardFilter === clipChipDelegate.modelData.id

                                height: 24
                                width: clipChipRow.implicitWidth + 14
                                radius: Theme.radiusPill
                                border.width: 0
                                color: {
                                    if (clipChipDelegate.active)
                                        return Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22);
                                    return clipChipMouse.containsMouse
                                        ? Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.85)
                                        : Qt.rgba(Theme.surface0.r, Theme.surface0.g, Theme.surface0.b, 0.75);
                                }

                                Behavior on color {
                                    CAnim { kind: "effectsFast" }
                                }

                                Row {
                                    id: clipChipRow
                                    anchors.centerIn: parent
                                    spacing: 4

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: clipChipDelegate.modelData.label
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: clipChipDelegate.active ? Font.DemiBold : Font.Medium
                                        color: clipChipDelegate.active ? Theme.accent : Theme.subtext1
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: clipChipDelegate.modelData.count.toString()
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 9
                                        font.weight: Font.Bold
                                        color: clipChipDelegate.active ? Theme.accent : Theme.overlay1
                                    }
                                }

                                MouseArea {
                                    id: clipChipMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.clipboardFilter = clipChipDelegate.modelData.id;
                                        root.selectedIndex = 0;
                                        root.syncViewScroll();
                                        searchInput.forceActiveFocus();
                                    }
                                }
                            }
                        }
                    }

                    // 2-click inline Clear all confirmation button
                    Rectangle {
                        id: clearAllBtn
                        visible: root.clipboardEntries.length > 0
                        implicitHeight: 24
                        implicitWidth: clearAllLabel.implicitWidth + 14
                        radius: Theme.radiusPill
                        border.width: 0
                        scale: clearAllMouse.pressed ? Theme.pressScale : 1.0
                        color: {
                            if (root.clearConfirmActive)
                                return Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, clearAllMouse.containsMouse ? 0.34 : 0.24);
                            return clearAllMouse.containsMouse
                                ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.16)
                                : "transparent";
                        }

                        Behavior on color {
                            CAnim { kind: "effectsFast" }
                        }

                        Behavior on scale {
                            Anim { kind: "spatialFast" }
                        }

                        Text {
                            id: clearAllLabel
                            anchors.centerIn: parent
                            text: root.clearConfirmActive ? "Confirm clear?" : "Clear all"
                            font.family: Theme.fontFamilySans
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: root.clearConfirmActive ? Font.DemiBold : Font.Medium
                            color: (root.clearConfirmActive || clearAllMouse.containsMouse) ? Theme.red : Theme.subtext0

                            Behavior on color {
                                CAnim { kind: "effectsFast" }
                            }
                        }

                        MouseArea {
                            id: clearAllMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.handleClearAllClick()
                        }
                    }
                }

                // Horizontally scrollable category chips for Emoji / Kaomoji / Symbols
                Flickable {
                    id: categoryFlickable
                    anchors.fill: parent
                    visible: root.activeTab !== "clipboard"
                    contentWidth: categoryRow.implicitWidth
                    contentHeight: height
                    clip: true
                    flickableDirection: Flickable.HorizontalFlick
                    boundsBehavior: Flickable.StopAtBounds

                    WheelHandler {
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        onWheel: function(event) {
                            const delta = event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x;
                            const maxX = Math.max(0, categoryFlickable.contentWidth - categoryFlickable.width);
                            categoryFlickable.contentX = Math.max(0, Math.min(maxX, categoryFlickable.contentX - delta * 0.5));
                            event.accepted = true;
                        }
                    }

                    Row {
                        id: categoryRow
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        Repeater {
                            model: root.activeCategoryList

                            delegate: Rectangle {
                                id: catChipDelegate
                                required property string modelData

                                readonly property bool active: root.activeCategory === catChipDelegate.modelData

                                height: 24
                                width: catChipText.implicitWidth + 14
                                radius: Theme.radiusPill
                                border.width: 0
                                color: {
                                    if (catChipDelegate.active)
                                        return Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22);
                                    return catChipMouse.containsMouse
                                        ? Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.85)
                                        : Qt.rgba(Theme.surface0.r, Theme.surface0.g, Theme.surface0.b, 0.75);
                                }

                                Behavior on color {
                                    CAnim { kind: "effectsFast" }
                                }

                                Text {
                                    id: catChipText
                                    anchors.centerIn: parent
                                    text: catChipDelegate.modelData
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeXs
                                    font.weight: catChipDelegate.active ? Font.DemiBold : Font.Medium
                                    color: catChipDelegate.active ? Theme.accent : Theme.subtext1
                                }

                                MouseArea {
                                    id: catChipMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.setActiveCategory(catChipDelegate.modelData)
                                }
                            }
                        }
                    }
                }
            }

            // -----------------------------------------------------------------
            // Zone 5: Tab Views
            // -----------------------------------------------------------------
            Item {
                id: contentContainer
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                // --- 5A. Clipboard Tab (Vertical Card List) ---
                ListView {
                    id: clipboardList
                    anchors.fill: parent
                    visible: root.activeTab === "clipboard"
                    model: root.filteredClipboard
                    spacing: 6
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: Rectangle {
                        id: clipCard
                        required property var modelData
                        required property int index

                        readonly property bool isSelected: root.selectedIndex === clipCard.index
                        readonly property string previewUrl: clipCard.modelData.isImage
                            ? root.previewSourceFor(clipCard.modelData.id)
                            : ""

                        Component.onCompleted: {
                            if (clipCard.modelData && clipCard.modelData.isImage && root.isOpen && root.activeTab === "clipboard")
                                root.requestImagePreview(clipCard.modelData);
                        }

                        onModelDataChanged: {
                            if (clipCard.modelData && clipCard.modelData.isImage && root.isOpen && root.activeTab === "clipboard")
                                root.requestImagePreview(clipCard.modelData);
                        }

                        width: clipboardList.width
                        implicitHeight: clipCard.modelData.isImage
                            ? 142
                            : Math.max(58, textCardCol.implicitHeight + 16)
                        radius: Theme.radiusMd
                        border.width: 0
                        scale: clipCardMouse.pressed ? 0.985 : 1.0
                        color: {
                            if (clipCard.isSelected)
                                return Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.18);
                            if (clipCardMouse.containsMouse)
                                return Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.92);
                            if (clipCard.modelData.pinned)
                                return Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.08);
                            return Theme.surface0;
                        }

                        Behavior on color {
                            CAnim { kind: "effectsFast" }
                        }

                        Behavior on scale {
                            Anim { kind: "spatialFast" }
                        }

                        MouseArea {
                            id: clipCardMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.selectedIndex = clipCard.index
                            onClicked: function(mouse) {
                                root.selectedIndex = clipCard.index;
                                if (mouse.button === Qt.RightButton) {
                                    root.openContextMenu(clipCard.modelData, clipCard, mouse.x, mouse.y);
                                    return;
                                }
                                root.pasteCliphistEntry(clipCard.modelData);
                            }
                        }

                        // Image Card Content
                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 8
                            visible: clipCard.modelData.isImage
                            spacing: 6

                            ClippingRectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 104
                                radius: Theme.radiusSm
                                color: Qt.rgba(Theme.crust.r, Theme.crust.g, Theme.crust.b, 0.72)
                                border.width: 0

                                Image {
                                    id: clipThumbImg
                                    anchors.fill: parent
                                    anchors.margins: 3
                                    visible: clipCard.previewUrl !== "" && status === Image.Ready
                                    source: clipCard.previewUrl
                                    fillMode: Image.PreserveAspectFit
                                    asynchronous: true
                                    cache: false
                                }

                                Text {
                                    anchors.centerIn: parent
                                    visible: !clipThumbImg.visible
                                    text: "󰋩"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 24
                                    color: Theme.mauve
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                Layout.rightMargin: 28
                                spacing: 6

                                Rectangle {
                                    implicitHeight: 16
                                    implicitWidth: imgBadgeTxt.implicitWidth + 10
                                    radius: Theme.radiusPill
                                    color: Qt.rgba(Theme.mauve.r, Theme.mauve.g, Theme.mauve.b, 0.18)

                                    Text {
                                        id: imgBadgeTxt
                                        anchors.centerIn: parent
                                        text: "IMAGE"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 9
                                        font.weight: Font.Bold
                                        color: Theme.mauve
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: clipCard.modelData.imageCompactMeta || clipCard.modelData.imageMeta
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.subtext0
                                    elide: Text.ElideRight
                                }
                            }
                        }

                        // Text / URL / Code Card Content
                        ColumnLayout {
                            id: textCardCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 10
                            anchors.topMargin: 8
                            anchors.rightMargin: 34
                            visible: !clipCard.modelData.isImage
                            spacing: 6

                            Text {
                                Layout.fillWidth: true
                                text: clipCard.modelData.displayTitle
                                font.family: clipCard.modelData.kind === "CODE" ? Theme.fontFamily : Theme.fontFamilySans
                                font.pixelSize: clipCard.modelData.kind === "CODE" ? Theme.fontSizeSm : Theme.fontSizeMd
                                color: Theme.text
                                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                maximumLineCount: 3
                                elide: Text.ElideRight
                            }

                            Row {
                                spacing: 6

                                Rectangle {
                                    readonly property color badgeColor: root.badgeColorFor(clipCard.modelData.kind)
                                    implicitHeight: 16
                                    implicitWidth: typeBadgeTxt.implicitWidth + 10
                                    radius: Theme.radiusPill
                                    color: Qt.rgba(badgeColor.r, badgeColor.g, badgeColor.b, 0.16)

                                    Text {
                                        id: typeBadgeTxt
                                        anchors.centerIn: parent
                                        text: clipCard.modelData.kind
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 9
                                        font.weight: Font.Bold
                                        color: root.badgeColorFor(clipCard.modelData.kind)
                                    }
                                }
                            }
                        }

                        // Top-right "..." Context Menu Button
                        Rectangle {
                            id: cardMoreBtn
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.topMargin: 6
                            anchors.rightMargin: 6
                            width: 22
                            height: 22
                            radius: Theme.radiusPill
                            border.width: 0
                            z: 3
                            color: cardMoreMouse.containsMouse
                                ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.85)
                                : Qt.rgba(Theme.crust.r, Theme.crust.g, Theme.crust.b, clipCard.modelData.isImage ? 0.55 : 0.0)

                            Behavior on color {
                                CAnim { kind: "effectsFast" }
                            }

                            Text {
                                anchors.centerIn: parent
                                text: "⋯"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeMd
                                font.weight: Font.Bold
                                color: cardMoreMouse.containsMouse ? Theme.text : Theme.subtext0
                            }

                            MouseArea {
                                id: cardMoreMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(mouse) {
                                    mouse.accepted = true;
                                    root.selectedIndex = clipCard.index;
                                    root.openContextMenu(clipCard.modelData, cardMoreBtn, 0, cardMoreBtn.height + 2);
                                }
                            }
                        }

                        // Bottom-right 1-click Pin Button
                        Rectangle {
                            id: cardPinBtn
                            anchors.bottom: parent.bottom
                            anchors.right: parent.right
                            anchors.bottomMargin: 6
                            anchors.rightMargin: 6
                            width: 22
                            height: 22
                            radius: Theme.radiusPill
                            border.width: 0
                            z: 3
                            color: {
                                if (clipCard.modelData.pinned)
                                    return Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, cardPinMouse.containsMouse ? 0.32 : 0.20);
                                return cardPinMouse.containsMouse
                                    ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.72)
                                    : "transparent";
                            }

                            Behavior on color {
                                CAnim { kind: "effectsFast" }
                            }

                            Text {
                                anchors.centerIn: parent
                                text: clipCard.modelData.pinned ? "󰐃" : "󰐄"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSm
                                color: clipCard.modelData.pinned ? Theme.accent : (cardPinMouse.containsMouse ? Theme.text : Theme.overlay1)

                                Behavior on color {
                                    CAnim { kind: "effectsFast" }
                                }
                            }

                            MouseArea {
                                id: cardPinMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(mouse) {
                                    mouse.accepted = true;
                                    root.toggleClipboardPin(clipCard.modelData);
                                    searchInput.forceActiveFocus();
                                }
                            }
                        }
                    }
                }

                // --- 5B. Emoji Tab (7-Column GridView + Name Preview Bar) ---
                ColumnLayout {
                    anchors.fill: parent
                    visible: root.activeTab === "emoji"
                    spacing: 4

                    GridView {
                        id: emojiGrid
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        model: root.filteredEmojis
                        cellWidth: Math.max(44, Math.floor(width / 7))
                        cellHeight: 44
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        delegate: Item {
                            id: emojiDelegate
                            required property var modelData
                            required property int index

                            readonly property bool isSelected: root.selectedIndex === emojiDelegate.index

                            width: emojiGrid.cellWidth
                            height: emojiGrid.cellHeight

                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: 2
                                radius: Theme.radiusSm
                                border.width: 0
                                scale: emojiMouse.pressed ? 0.90 : 1.0
                                color: {
                                    if (emojiDelegate.isSelected)
                                        return Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22);
                                    return emojiMouse.containsMouse
                                        ? Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.85)
                                        : "transparent";
                                }

                                Behavior on color {
                                    CAnim { kind: "effectsFast" }
                                }

                                Behavior on scale {
                                    Anim { kind: "spatialFast" }
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: emojiDelegate.modelData.value
                                    font.pixelSize: 22
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                }

                                MouseArea {
                                    id: emojiMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: {
                                        root.selectedIndex = emojiDelegate.index;
                                        root.hoveredLabel = emojiDelegate.modelData.value + "  " + emojiDelegate.modelData.name + "  ·  " + emojiDelegate.modelData.category;
                                    }
                                    onExited: root.hoveredLabel = ""
                                    onClicked: root.pastePlainText(emojiDelegate.modelData.value, "emoji")
                                }
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 18
                        visible: root.filteredEmojis.length > 0
                        text: root.selectedCatalogPreviewText
                        font.family: Theme.fontFamilySans
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.subtext0
                        elide: Text.ElideRight
                        verticalAlignment: Text.AlignVCenter
                    }
                }

                // --- 5C. Kaomoji Tab (2-Column GridView + Name Preview Bar) ---
                ColumnLayout {
                    anchors.fill: parent
                    visible: root.activeTab === "kaomoji"
                    spacing: 4

                    GridView {
                        id: kaomojiGrid
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        model: root.filteredKaomojis
                        cellWidth: Math.max(160, Math.floor(width / 2))
                        cellHeight: 44
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        delegate: Item {
                            id: kaomojiDelegate
                            required property var modelData
                            required property int index

                            readonly property bool isSelected: root.selectedIndex === kaomojiDelegate.index

                            width: kaomojiGrid.cellWidth
                            height: kaomojiGrid.cellHeight

                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: 3
                                radius: Theme.radiusSm
                                border.width: 0
                                scale: kaomojiMouse.pressed ? Theme.pressScale : 1.0
                                color: {
                                    if (kaomojiDelegate.isSelected)
                                        return Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20);
                                    return kaomojiMouse.containsMouse
                                        ? Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.90)
                                        : Theme.surface0;
                                }

                                Behavior on color {
                                    CAnim { kind: "effectsFast" }
                                }

                                Behavior on scale {
                                    Anim { kind: "spatialFast" }
                                }

                                Text {
                                    anchors.fill: parent
                                    anchors.leftMargin: 6
                                    anchors.rightMargin: 6
                                    text: kaomojiDelegate.modelData.value
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSm
                                    color: kaomojiDelegate.isSelected ? Theme.accent : Theme.text
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                    elide: Text.ElideRight
                                }

                                MouseArea {
                                    id: kaomojiMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: {
                                        root.selectedIndex = kaomojiDelegate.index;
                                        root.hoveredLabel = kaomojiDelegate.modelData.name + "  ·  " + kaomojiDelegate.modelData.category;
                                    }
                                    onExited: root.hoveredLabel = ""
                                    onClicked: root.pastePlainText(kaomojiDelegate.modelData.value, "kaomoji")
                                }
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 18
                        visible: root.filteredKaomojis.length > 0
                        text: root.selectedCatalogPreviewText
                        font.family: Theme.fontFamilySans
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.subtext0
                        elide: Text.ElideRight
                        verticalAlignment: Text.AlignVCenter
                    }
                }

                // --- 5D. Symbols Tab (7-Column GridView + Name Preview Bar) ---
                ColumnLayout {
                    anchors.fill: parent
                    visible: root.activeTab === "symbols"
                    spacing: 4

                    GridView {
                        id: symbolsGrid
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        model: root.filteredSymbols
                        cellWidth: Math.max(44, Math.floor(width / 7))
                        cellHeight: 44
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        delegate: Item {
                            id: symbolDelegate
                            required property var modelData
                            required property int index

                            readonly property bool isSelected: root.selectedIndex === symbolDelegate.index

                            width: symbolsGrid.cellWidth
                            height: symbolsGrid.cellHeight

                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: 2
                                radius: Theme.radiusSm
                                border.width: 0
                                scale: symbolMouse.pressed ? 0.90 : 1.0
                                color: {
                                    if (symbolDelegate.isSelected)
                                        return Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22);
                                    return symbolMouse.containsMouse
                                        ? Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.85)
                                        : Qt.rgba(Theme.surface0.r, Theme.surface0.g, Theme.surface0.b, 0.55);
                                }

                                Behavior on color {
                                    CAnim { kind: "effectsFast" }
                                }

                                Behavior on scale {
                                    Anim { kind: "spatialFast" }
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: symbolDelegate.modelData.value
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 18
                                    color: symbolDelegate.isSelected ? Theme.accent : Theme.text
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                }

                                MouseArea {
                                    id: symbolMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: {
                                        root.selectedIndex = symbolDelegate.index;
                                        root.hoveredLabel = symbolDelegate.modelData.value + "  " + symbolDelegate.modelData.name + "  ·  " + symbolDelegate.modelData.category;
                                    }
                                    onExited: root.hoveredLabel = ""
                                    onClicked: root.pastePlainText(symbolDelegate.modelData.value, "symbols")
                                }
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 18
                        visible: root.filteredSymbols.length > 0
                        text: root.selectedCatalogPreviewText
                        font.family: Theme.fontFamilySans
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.subtext0
                        elide: Text.ElideRight
                        verticalAlignment: Text.AlignVCenter
                    }
                }

                // Empty State Overlay
                Column {
                    anchors.centerIn: parent
                    visible: root.activeItems.length === 0
                    spacing: 6

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: {
                            if (root.activeTab === "clipboard")
                                return root.clipboardLoading ? "󰔟" : "󰅌";
                            if (root.activeTab === "emoji")
                                return "󰞅";
                            if (root.activeTab === "kaomoji")
                                return "󰇳";
                            return "Ω";
                        }
                        font.family: Theme.fontFamily
                        font.pixelSize: 28
                        color: Theme.overlay0
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: {
                            if (root.activeTab === "clipboard") {
                                if (root.clipboardLoading)
                                    return "Loading clipboard...";
                                if (root.clipboardEntries.length === 0)
                                    return "Clipboard history is empty";
                                if (root.clipboardFilter === "pinned")
                                    return "No pinned entries";
                                if (root.clipboardFilter === "images")
                                    return "No image entries";
                                return "No matching clipboard entries";
                            }
                            if (root.activeCategory === "Recent")
                                return "No recent items yet";
                            return "No matching items";
                        }
                        font.family: Theme.fontFamilySans
                        font.pixelSize: Theme.fontSizeSm
                        color: Theme.overlay1
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // Internal Floating Soft Tonal Context Menu Overlay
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
            width: 210
            implicitHeight: ctxMenuColumn.implicitHeight + Theme.spaceSm
            x: Math.max(8, Math.min(paletteCard.width - width - 8, root.contextMenuAnchorX - width + 24))
            y: Math.max(8, Math.min(paletteCard.height - height - 8, root.contextMenuAnchorY))
            radius: 12
            color: Qt.rgba(Theme.crust.r, Theme.crust.g, Theme.crust.b, 0.96)
            border.width: 0
            clip: true

            transformOrigin: Item.TopRight
            opacity: root.contextMenuOpen ? 1.0 : 0.0
            scale: root.contextMenuOpen ? 1.0 : 0.92

            Behavior on opacity {
                Anim { kind: "effectsFast" }
            }

            Behavior on scale {
                Anim { kind: "spatialFast" }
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
                        border.width: 0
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
