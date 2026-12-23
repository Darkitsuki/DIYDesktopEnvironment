pragma ComponentBehavior: Bound

import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import "../.."
import "../../.."
import "../../../services"
import "../components"

Flickable {
    id: pageRoot

    required property var closeWindow

    property bool loading: false
    property string loadError: ""
    property string searchQuery: ""
    property string activeCategory: "All"
    property var allBindings: []

    readonly property var filterCategories: ["All", "Shell & Apps", "Windows", "Workspaces", "Media & Hardware"]
    readonly property var groupOrder: ["Shell & Apps", "Windows", "Workspaces", "Media & Hardware"]

    readonly property var filteredBindings: {
        const q = pageRoot.searchQuery.trim().toLowerCase();
        const cat = pageRoot.activeCategory;
        const out = [];
        for (let i = 0; i < pageRoot.allBindings.length; i++) {
            const b = pageRoot.allBindings[i];
            if (cat !== "All" && b.category !== cat)
                continue;
            if (q.length > 0 && b.searchText.indexOf(q) === -1)
                continue;
            out.push(b);
        }
        return out;
    }

    readonly property var visibleGroups: {
        const grouped = {};
        for (let i = 0; i < pageRoot.filteredBindings.length; i++) {
            const b = pageRoot.filteredBindings[i];
            if (!grouped[b.category])
                grouped[b.category] = [];
            grouped[b.category].push(b);
        }
        const sections = [];
        for (let i = 0; i < pageRoot.groupOrder.length; i++) {
            const name = pageRoot.groupOrder[i];
            if (grouped[name] && grouped[name].length > 0) {
                sections.push({
                    name: name,
                    items: grouped[name]
                });
            }
        }
        return sections;
    }

    readonly property int sidePad: pageRoot.width < 680 ? 16 : (pageRoot.width >= 1060 ? 32 : 24)

    contentWidth: width
    contentHeight: contentCol.implicitHeight + pageRoot.sidePad * 2
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Component.onCompleted: pageRoot.refreshBinds()

    function refreshBinds(): void {
        if (bindsProc.running)
            return;
        pageRoot.loading = true;
        pageRoot.loadError = "";
        bindsProc.running = true;
    }

    function cleanDispatcher(raw): string {
        const d = (raw || "").trim();
        const match = d.match(/^HL\.Dispatcher\((.+)\)$/);
        return match ? match[1] : d;
    }

    function decodeModifiers(modmask): var {
        const mask = Number(modmask) || 0;
        const mods = [];
        if (mask & 64)
            mods.push("SUPER");
        if (mask & 4)
            mods.push("CTRL");
        if (mask & 8)
            mods.push("ALT");
        if (mask & 1)
            mods.push("SHIFT");
        return mods;
    }

    function formatKeyLabel(rawKey, keycode): string {
        const k = (rawKey || "").trim();
        if (k.length === 0)
            return (keycode && Number(keycode) > 0) ? ("Key " + keycode) : "";

        const map = {
            "mouse:272": "Mouse Left",
            "mouse:273": "Mouse Right",
            "mouse:274": "Mouse Middle",
            "mouse_down": "Scroll Down",
            "mouse_up": "Scroll Up",
            "grave": "`",
            "Return": "Enter",
            "Escape": "Esc",
            "BackSpace": "Backspace",
            "space": "Space",
            "Tab": "Tab",
            "Print": "Print",
            "left": "Left",
            "right": "Right",
            "up": "Up",
            "down": "Down",
            "Left": "Left",
            "Right": "Right",
            "Up": "Up",
            "Down": "Down",
            "XF86AudioRaiseVolume": "Vol Up",
            "XF86AudioLowerVolume": "Vol Down",
            "XF86AudioMute": "Mute",
            "XF86AudioMicMute": "Mic Mute",
            "XF86MonBrightnessUp": "Bright Up",
            "XF86MonBrightnessDown": "Bright Down",
            "XF86AudioNext": "Next",
            "XF86AudioPrev": "Prev",
            "XF86AudioPlay": "Play",
            "XF86AudioPause": "Pause"
        };
        if (map[k] !== undefined)
            return map[k];
        if (k.indexOf("XF86") === 0)
            return k.slice(4);
        if (k.length === 1)
            return k.toUpperCase();
        return k;
    }

    function classifyBinding(rawKey, dispatcher, description, arg): string {
        const k = (rawKey || "").trim();
        const d = dispatcher.toLowerCase();
        const desc = (description || "").toLowerCase();
        const a = (arg || "").toLowerCase();
        const combined = desc + " " + a;

        if (k.indexOf("XF86") === 0
            || combined.indexOf("volume") !== -1
            || combined.indexOf("brightness") !== -1
            || combined.indexOf("backlight") !== -1
            || combined.indexOf("audio") !== -1
            || combined.indexOf("media") !== -1
            || combined.indexOf("mute") !== -1
            || combined.indexOf("hdr") !== -1) {
            return "Media & Hardware";
        }

        if (desc.indexOf("workspace") !== -1
            || desc.indexOf("scratchpad") !== -1
            || d === "workspace"
            || d === "movetoworkspace"
            || d === "movetoworkspacesilent"
            || d === "togglespecialworkspace"
            || d === "toggle_special"
            || (/^[0-9]$/.test(k) && (d === "exec_cmd" || d === "move" || d === "workspace"))
            || k === "mouse_down"
            || k === "mouse_up") {
            return "Workspaces";
        }

        if (d === "close"
            || d === "killactive"
            || d === "float"
            || d === "togglefloating"
            || d === "fullscreen"
            || d === "pseudo"
            || d === "layout"
            || d === "togglesplit"
            || d === "focus"
            || d === "move"
            || d === "movewindow"
            || d === "drag"
            || d === "resize"
            || d === "resizewindow"
            || d === "swapwindow"
            || d === "pin"
            || d === "centerwindow") {
            return "Windows";
        }

        return "Shell & Apps";
    }

    function fallbackTitle(rawKey, keyLabel, dispatcher, arg): string {
        const k = (rawKey || "").trim();
        const d = dispatcher.toLowerCase();

        const xfMap = {
            "XF86AudioRaiseVolume": "Volume Up",
            "XF86AudioLowerVolume": "Volume Down",
            "XF86AudioMute": "Toggle Audio Mute",
            "XF86AudioMicMute": "Toggle Mic Mute",
            "XF86MonBrightnessUp": "Brightness Up",
            "XF86MonBrightnessDown": "Brightness Down",
            "XF86AudioNext": "Next Track",
            "XF86AudioPrev": "Previous Track",
            "XF86AudioPlay": "Play Media",
            "XF86AudioPause": "Pause Media"
        };
        if (xfMap[k] !== undefined)
            return xfMap[k];

        if (/^[0-9]$/.test(k)) {
            const ws = k === "0" ? "10" : k;
            if (d === "move" || d === "movetoworkspace" || d === "movetoworkspacesilent")
                return "Move Window to Workspace " + ws;
            return "Switch to Workspace " + ws;
        }

        if (d === "close" || d === "killactive")
            return "Close Active Window";
        if (d === "float" || d === "togglefloating")
            return "Toggle Floating Window";
        if (d === "fullscreen")
            return "Toggle Fullscreen";
        if (d === "pseudo")
            return "Toggle Pseudotile";
        if (d === "layout" || d === "togglesplit")
            return "Toggle Split Layout";
        if (d === "drag" || d === "movewindow")
            return "Drag Window";
        if (d === "resize" || d === "resizewindow")
            return "Resize Window";
        if (d === "toggle_special" || d === "togglespecialworkspace")
            return "Toggle Scratchpad";
        if (d === "focus" && (k === "mouse_down" || k === "mouse_up"))
            return "Cycle Workspace (" + keyLabel + ")";
        if (d === "focus")
            return "Focus Window " + keyLabel;
        if (d === "move")
            return "Move Window " + keyLabel;

        const cleanArg = (arg || "").trim();
        if (cleanArg.length > 0 && !/^\d+$/.test(cleanArg))
            return dispatcher + " " + cleanArg;
        return dispatcher.length > 0 ? dispatcher : "Keybind";
    }

    function truncateText(text, maxLen): string {
        if (!text || text.length <= maxLen)
            return text || "";
        return text.slice(0, maxLen - 1) + "…";
    }

    function parseBindsJson(rawText): void {
        const trimmed = (rawText || "").trim();
        if (trimmed.length === 0) {
            pageRoot.allBindings = [];
            pageRoot.loadError = "No keybind data returned by Hyprland.";
            return;
        }

        try {
            const parsed = JSON.parse(trimmed);
            if (!Array.isArray(parsed)) {
                pageRoot.allBindings = [];
                pageRoot.loadError = "Unexpected keybind payload format.";
                return;
            }

            const results = [];
            for (let i = 0; i < parsed.length; i++) {
                const entry = parsed[i];
                if (!entry)
                    continue;

                const rawKey = (entry.key || "").trim();
                const keycode = Number(entry.keycode) || 0;
                const keyLabel = pageRoot.formatKeyLabel(rawKey, keycode);
                if (keyLabel.length === 0)
                    continue;

                const mods = pageRoot.decodeModifiers(entry.modmask);
                const keycaps = mods.concat([keyLabel]);
                const comboText = keycaps.join(" + ");

                const rawDispatcher = (entry.dispatcher || "").trim();
                const dispatcher = pageRoot.cleanDispatcher(rawDispatcher);
                const arg = (entry.arg !== undefined && entry.arg !== null) ? String(entry.arg).trim() : "";
                const description = (entry.description || "").trim();
                const submap = (entry.submap || "").trim();

                const title = description.length > 0
                    ? description
                    : pageRoot.fallbackTitle(rawKey, keyLabel, dispatcher, arg);

                // Suppress purely numeric Hyprland-Lua internal callback IDs
                const meaningfulArg = (arg.length > 0 && !/^\d+$/.test(arg)) ? arg : "";
                let subtitle = "";
                if (description.length > 0) {
                    if (meaningfulArg.length > 0)
                        subtitle = dispatcher.length > 0 ? (dispatcher + " · " + meaningfulArg) : meaningfulArg;
                    if (submap.length > 0)
                        subtitle = subtitle.length > 0 ? (subtitle + " · submap: " + submap) : ("submap: " + submap);
                } else {
                    subtitle = dispatcher;
                    if (meaningfulArg.length > 0)
                        subtitle = subtitle.length > 0 ? (subtitle + " · " + meaningfulArg) : meaningfulArg;
                    if (submap.length > 0)
                        subtitle = subtitle.length > 0 ? (subtitle + " · submap: " + submap) : ("submap: " + submap);
                }

                const category = pageRoot.classifyBinding(rawKey, dispatcher, description, meaningfulArg);
                const searchText = (title + " " + comboText + " " + rawKey + " " + dispatcher + " " + meaningfulArg + " " + submap + " " + category).toLowerCase();

                results.push({
                    title: title,
                    subtitle: pageRoot.truncateText(subtitle, 72),
                    keycaps: keycaps,
                    category: category,
                    searchText: searchText
                });
            }

            pageRoot.allBindings = results;
            pageRoot.loadError = "";
        } catch (e) {
            pageRoot.allBindings = [];
            pageRoot.loadError = "Failed to parse Hyprland keybinds.";
        }
    }

    Process {
        id: bindsProc
        command: ["hyprctl", "binds", "-j"]

        stdout: StdioCollector {
            onStreamFinished: pageRoot.parseBindsJson(text)
        }

        onExited: pageRoot.loading = false
    }

    ColumnLayout {
        id: contentCol
        width: Math.min(pageRoot.width - pageRoot.sidePad * 2, pageRoot.width >= 940 ? 860 : 720)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: pageRoot.sidePad
        spacing: 20

        // ---------------------------------------------------------------------
        // Search, Count, Refresh & Category Filter Controls
        // ---------------------------------------------------------------------
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 36
                    radius: 10
                    color: Qt.rgba(Theme.mantle.r, Theme.mantle.g, Theme.mantle.b, 0.72)
                    border.width: searchField.activeFocus ? 1.5 : 0
                    border.color: Theme.accent

                    Behavior on border.color { CAnim { kind: "effectsFast" } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 10
                        spacing: 8

                        Text {
                            text: "󰍉"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSm
                            color: Theme.subtext0
                        }

                        TextInput {
                            id: searchField
                            Layout.fillWidth: true
                            color: Theme.text
                            selectionColor: Theme.accent
                            font.family: Theme.fontFamilySans
                            font.pixelSize: 12
                            clip: true
                            text: pageRoot.searchQuery

                            onTextEdited: pageRoot.searchQuery = searchField.text

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: searchField.text.length === 0
                                text: "Search keybinds, shortcuts, or dispatchers..."
                                font.family: Theme.fontFamilySans
                                font.pixelSize: 12
                                color: Theme.overlay1
                            }
                        }

                        Text {
                            visible: pageRoot.searchQuery.length > 0
                            text: "✕"
                            font.family: Theme.fontFamilySans
                            font.pixelSize: 11
                            color: Theme.subtext0

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: pageRoot.searchQuery = ""
                            }
                        }
                    }
                }

                // Live binding count pill
                Rectangle {
                    implicitWidth: countText.implicitWidth + 18
                    implicitHeight: 36
                    radius: 10
                    color: Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.42)
                    border.width: 0
                    border.color: Theme.glassBorder

                    Text {
                        id: countText
                        anchors.centerIn: parent
                        text: pageRoot.loading
                            ? "Loading..."
                            : (pageRoot.filteredBindings.length + " bindings")
                        font.family: Theme.fontFamilySans
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: Theme.subtext1
                    }
                }

                // On-demand Refresh button
                Rectangle {
                    implicitWidth: refreshLbl.implicitWidth + 20
                    implicitHeight: 36
                    radius: 8
                    opacity: pageRoot.loading ? 0.6 : 1.0
                    scale: refreshMouse.pressed ? Theme.pressScale : 1.0
                    color: refreshMouse.containsMouse
                        ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.72)
                        : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.50)
                    border.width: 0
                    border.color: refreshMouse.containsMouse ? Theme.accent : Theme.glassBorder

                    Behavior on scale { Anim { kind: "spatialFast" } }
                    Behavior on color { CAnim { kind: "effectsFast" } }
                    Behavior on border.color { CAnim { kind: "effectsFast" } }

                    Text {
                        id: refreshLbl
                        anchors.centerIn: parent
                        text: "󰑐 Refresh"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeXs
                        color: refreshMouse.containsMouse ? Theme.text : Theme.subtext1
                    }

                    MouseArea {
                        id: refreshMouse
                        anchors.fill: parent
                        enabled: !pageRoot.loading
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: pageRoot.refreshBinds()
                    }
                }
            }

            // Category filter pills
            Flow {
                Layout.fillWidth: true
                spacing: 8

                Repeater {
                    model: pageRoot.filterCategories

                    delegate: Rectangle {
                        id: catPill
                        required property string modelData
                        readonly property bool active: pageRoot.activeCategory === catPill.modelData

                        implicitWidth: catLbl.implicitWidth + 22
                        implicitHeight: 28
                        radius: Theme.radiusPill
                        scale: catMouse.pressed ? Theme.pressScale : 1.0
                        color: catPill.active
                            ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.18)
                            : (catMouse.containsMouse
                                ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.72)
                                : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.50))
                        border.width: 0
                        border.color: catPill.active
                            ? Theme.accent
                            : Theme.glassBorder

                        Behavior on scale { Anim { kind: "spatialFast" } }
                        Behavior on color { CAnim { kind: "effectsFast" } }
                        Behavior on border.color { CAnim { kind: "effectsFast" } }

                        Text {
                            id: catLbl
                            anchors.centerIn: parent
                            text: catPill.modelData
                            font.family: Theme.fontFamilySans
                            font.pixelSize: 12
                            font.weight: catPill.active ? Font.DemiBold : Font.Normal
                            color: catPill.active ? Theme.accent : (catMouse.containsMouse ? Theme.text : Theme.subtext1)
                        }

                        MouseArea {
                            id: catMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: pageRoot.activeCategory = catPill.modelData
                        }
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // Grouped Live Keybinds
        // ---------------------------------------------------------------------
        Repeater {
            model: pageRoot.visibleGroups

            delegate: PrefGroup {
                id: groupCard
                required property var modelData

                title: groupCard.modelData.name
                inlineDescription: true
                description: groupCard.modelData.items.length + (groupCard.modelData.items.length === 1 ? " shortcut" : " shortcuts")

                Repeater {
                    model: groupCard.modelData.items

                    delegate: PrefRow {
                        id: bindRow
                        required property var modelData
                        required property int index

                        showDivider: bindRow.index > 0
                        title: bindRow.modelData.title
                        subtitle: bindRow.modelData.subtitle

                        Row {
                            spacing: 4

                            Repeater {
                                model: bindRow.modelData.keycaps

                                delegate: Rectangle {
                                    id: keycap
                                    required property string modelData

                                    implicitWidth: keycapText.implicitWidth + 14
                                    implicitHeight: 24
                                    radius: 6
                                    color: Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.42)
                                    border.width: 0
                                    border.color: Theme.glassBorder

                                    Text {
                                        id: keycapText
                                        anchors.centerIn: parent
                                        text: keycap.modelData
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: Font.DemiBold
                                        color: Theme.text
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // Empty / Error State
        // ---------------------------------------------------------------------
        PrefGroup {
            visible: !pageRoot.loading && pageRoot.visibleGroups.length === 0
            title: pageRoot.loadError.length > 0 ? "Unable to Load Keybinds" : "No Matching Keybinds"

            PrefRow {
                icon: "󰌌"
                iconColor: Theme.subtext0
                title: pageRoot.loadError.length > 0
                    ? pageRoot.loadError
                    : "No bindings match the current filter."
                subtitle: pageRoot.loadError.length > 0
                    ? "Click Refresh to query Hyprland again."
                    : "Try clearing the search query or switching back to All."
            }
        }

        // ---------------------------------------------------------------------
        // Optional HyprMod Handoff
        // ---------------------------------------------------------------------
        PrefGroup {
            visible: EnvConfig.hasHyprmod
            title: "Keybind Editor"
            description: "Keybinds here are read live from Hyprland."

            PrefRow {
                icon: "󰌌"
                iconColor: Theme.accent
                title: "Edit Keybinds in HyprMod"
                subtitle: "Open HyprMod to customize persistent Hyprland bindings"
                clickable: true
                onClicked: {
                    ThemeHyprService.launchHyprmod();
                    pageRoot.closeWindow();
                }
            }
        }
    }
}
