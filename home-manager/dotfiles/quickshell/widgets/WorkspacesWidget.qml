pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick
import QtQuick.Layouts
import ".."

Rectangle {
    id: root

    required property string screenName
    property var wsPopout: null

    property var clientsByWorkspace: ({})
    property var specialMagicClients: []
    property bool specialMagicActive: false
    property string activeWindowAddress: ""
    property bool clientsRefreshPending: false

    readonly property bool showScratchpad: root.specialMagicClients.length > 0 || root.specialMagicActive

    readonly property var targetMonitor: {
        const mons = Hyprland.monitors.values;
        for (let i = 0; i < mons.length; i++) {
            if (mons[i] && mons[i].name === root.screenName)
                return mons[i];
        }
        return null;
    }

    readonly property int activeWorkspaceId: {
        if (targetMonitor && targetMonitor.activeWorkspace)
            return targetMonitor.activeWorkspace.id;
        if (Hyprland.focusedWorkspace)
            return Hyprland.focusedWorkspace.id;
        return 1;
    }

    function iconForClass(cls) {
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

    function compactIconsForClients(clients) {
        if (!clients || clients.length === 0)
            return [];
        const icons = [];
        const seen = {};
        for (let i = 0; i < clients.length && icons.length < 3; i++) {
            const ic = clients[i].icon || "󰣆";
            if (!seen[ic]) {
                seen[ic] = true;
                icons.push(ic);
            }
        }
        return icons;
    }

    function refreshClients() {
        if (clientsProc.running) {
            root.clientsRefreshPending = true;
            return;
        }
        root.clientsRefreshPending = false;
        clientsProc.running = true;
    }

    function applyClientsJson(raw) {
        if (!raw || raw.trim().length === 0)
            return;
        try {
            const parsed = JSON.parse(raw);
            if (!Array.isArray(parsed))
                return;

            const byWs = {};
            const magic = [];
            let focusedAddr = root.activeWindowAddress;

            for (let i = 0; i < parsed.length; i++) {
                const c = parsed[i];
                if (!c || !c.workspace)
                    continue;
                if (c.focusHistoryID === 0 && c.address)
                    focusedAddr = c.address;
            }
            root.activeWindowAddress = focusedAddr;

            for (let i = 0; i < parsed.length; i++) {
                const c = parsed[i];
                if (!c || !c.workspace)
                    continue;
                const cls = c["class"] || c.initialClass || "";
                const entry = {
                    address: c.address || "",
                    className: cls,
                    title: c.title || c.initialTitle || cls || "Window",
                    icon: root.iconForClass(cls),
                    active: c.address === focusedAddr,
                    focusOrder: typeof c.focusHistoryID === "number" ? c.focusHistoryID : 9999
                };
                const wsName = c.workspace.name || "";
                const wsId = c.workspace.id;
                if (wsName === "special:magic") {
                    magic.push(entry);
                } else if (wsId > 0) {
                    const key = String(wsId);
                    if (!byWs[key])
                        byWs[key] = [];
                    byWs[key].push(entry);
                }
            }

            const sortByFocus = (a, b) => a.focusOrder - b.focusOrder;
            magic.sort(sortByFocus);
            const wsKeys = Object.keys(byWs);
            for (let k = 0; k < wsKeys.length; k++)
                byWs[wsKeys[k]].sort(sortByFocus);

            root.clientsByWorkspace = byWs;
            root.specialMagicClients = magic;

            if (root.wsPopout) {
                const openKey = root.wsPopout.targetKey || root.wsPopout.pendingKey;
                if (openKey === "special:magic")
                    root.wsPopout.updateClientsForKey("special:magic", magic);
                else if (openKey && openKey.length > 0)
                    root.wsPopout.updateClientsForKey(openKey, byWs[openKey] || []);
            }
        } catch (e) {
            // Keep last known inventory on partial output
        }
    }

    Process {
        id: clientsProc
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.applyClientsJson(text);
                if (root.clientsRefreshPending) {
                    root.clientsRefreshPending = false;
                    clientsRefreshTimer.restart();
                }
            }
        }
    }

    Timer {
        id: clientsRefreshTimer
        interval: 80
        repeat: false
        onTriggered: root.refreshClients()
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (!event || !event.name)
                return;
            const n = event.name;
            if (n === "activespecial") {
                const parts = (event.data || "").split(",");
                if (parts.length >= 2 && parts[1] === root.screenName)
                    root.specialMagicActive = (parts[0] === "special:magic");
                clientsRefreshTimer.restart();
                return;
            }
            if (n === "activespecialv2") {
                const parts = (event.data || "").split(",");
                if (parts.length >= 3 && parts[2] === root.screenName)
                    root.specialMagicActive = (parts[1] === "special:magic");
                clientsRefreshTimer.restart();
                return;
            }
            if (n === "activewindowv2") {
                const addr = (event.data || "").trim();
                root.activeWindowAddress = addr.length > 0 ? ("0x" + addr) : "";
                clientsRefreshTimer.restart();
                return;
            }
            if (
                n === "openwindow"
                || n === "closewindow"
                || n === "movewindow"
                || n === "movewindowv2"
                || n === "windowtitle"
                || n === "windowtitlev2"
                || n === "activewindow"
                || n === "workspace"
                || n === "workspacev2"
                || n === "focusedmon"
                || n === "focusedmonv2"
            ) {
                clientsRefreshTimer.restart();
            }
        }
    }

    readonly property var workspaceItems: {
        const workspaces = Hyprland.workspaces.values;
        const byId = {};
        const ids = {};

        for (let i = 0; i < workspaces.length; i++) {
            const ws = workspaces[i];
            if (!ws || ws.id <= 0)
                continue;
            byId[ws.id] = ws;
            if (!ws.monitor || ws.monitor.name === root.screenName)
                ids[ws.id] = true;
        }

        // Persistent workspaces 1..5 unless explicitly assigned to another monitor
        for (let p = 1; p <= 5; p++) {
            const existing = byId[p];
            if (!existing || !existing.monitor || existing.monitor.name === root.screenName)
                ids[p] = true;
        }

        const sortedIds = Object.keys(ids).map(k => parseInt(k, 10)).sort((a, b) => a - b);
        const result = [];
        for (let j = 0; j < sortedIds.length; j++) {
            const id = sortedIds[j];
            const wsObj = byId[id] || null;
            const clients = root.clientsByWorkspace[String(id)] || [];
            result.push({
                id: id,
                active: id === root.activeWorkspaceId,
                populated: wsObj !== null || clients.length > 0,
                urgent: wsObj ? wsObj.urgent : false,
                clients: clients,
                icons: root.compactIconsForClients(clients),
                extraCount: clients.length > 3 ? (clients.length - 3) : 0
            });
        }
        return result;
    }

    function switchWorkspace(target) {
        if (root.wsPopout)
            root.wsPopout.closeImmediate();
        if (typeof target === "number") {
            if (Theme.homeDir !== "")
                Quickshell.execDetached([Theme.homeDir + "/.config/hypr/scripts/ws-glide.sh", String(target)]);
            else
                Hyprland.dispatch("hl.dsp.focus({ workspace = " + target + " })");
        } else {
            Hyprland.dispatch("hl.dsp.focus({ workspace = \"" + target + "\" })");
        }
    }

    function toggleScratchpad() {
        if (root.wsPopout)
            root.wsPopout.closeImmediate();
        Hyprland.dispatch("hl.dsp.workspace.toggle_special(\"magic\")");
    }

    property real trailStart: 0
    property real trailEnd: 0
    property bool trailInitialized: false
    property int startAnimDuration: Theme.animSpatial
    property int endAnimDuration: Theme.animSpatial

    Behavior on trailStart {
        enabled: root.trailInitialized
        Anim {
            kind: "spatial"
            duration: root.startAnimDuration
        }
    }

    Behavior on trailEnd {
        enabled: root.trailInitialized
        Anim {
            kind: "spatial"
            duration: root.endAnimDuration
        }
    }

    function syncTrail() {
        let activeIdx = -1;
        for (let i = 0; i < root.workspaceItems.length; i++) {
            if (root.workspaceItems[i].active) {
                activeIdx = i;
                break;
            }
        }
        if (activeIdx < 0 || activeIdx >= wsRepeater.count)
            return;
        const item = wsRepeater.itemAt(activeIdx);
        if (!item || item.width <= 0)
            return;

        const targetStart = item.x;
        const targetEnd = item.x + item.width;

        if (!root.trailInitialized) {
            root.trailStart = targetStart;
            root.trailEnd = targetEnd;
            root.trailInitialized = true;
            return;
        }

        const leading = Theme.animSpatial;
        const trailing = Math.round(Theme.animSpatial * 1.45);
        if (targetStart > root.trailStart + 0.5) {
            root.endAnimDuration = leading;
            root.startAnimDuration = trailing;
        } else if (targetStart < root.trailStart - 0.5) {
            root.startAnimDuration = leading;
            root.endAnimDuration = trailing;
        } else {
            root.startAnimDuration = leading;
            root.endAnimDuration = leading;
        }
        root.trailStart = targetStart;
        root.trailEnd = targetEnd;
    }

    onActiveWorkspaceIdChanged: Qt.callLater(root.syncTrail)
    onWorkspaceItemsChanged: Qt.callLater(root.syncTrail)
    onClientsByWorkspaceChanged: Qt.callLater(root.syncTrail)
    Component.onCompleted: {
        root.refreshClients();
        Qt.callLater(root.syncTrail);
    }

    implicitHeight: Theme.pillHeight
    implicitWidth: wsRow.implicitWidth + Theme.spaceXs * 2
    radius: Theme.radiusLg
    color: Theme.surfaceTranslucent
    border.width: Theme.borderWidth
    border.color: Theme.glassBorder

    Behavior on implicitWidth {
        Anim { kind: "spatial" }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        property var wsWheelState: ({ accum: 0 })
        onWheel: function(wheel) {
            const step = Theme.consumeWheelStep(wsWheelState, wheel);
            if (step < 0)
                root.switchWorkspace("e+1");
            else if (step > 0)
                root.switchWorkspace("e-1");
        }
    }

    Rectangle {
        id: activeTrail
        z: 0
        anchors.verticalCenter: parent.verticalCenter
        x: wsRow.x + root.trailStart
        width: Math.max(0, root.trailEnd - root.trailStart)
        height: 20
        radius: Theme.radiusMd
        color: Theme.accentActive
        visible: root.trailInitialized && width > 0
    }

    RowLayout {
        id: wsRow
        z: 1
        anchors.centerIn: parent
        spacing: 3

        Repeater {
            id: wsRepeater
            model: root.workspaceItems

            delegate: Rectangle {
                id: wsPill
                required property var modelData

                readonly property bool isActive: modelData.active
                readonly property bool isPopulated: modelData.populated
                readonly property bool isUrgent: modelData.urgent
                readonly property var clients: modelData.clients || []
                readonly property var icons: modelData.icons || []
                readonly property int extraCount: modelData.extraCount || 0
                readonly property bool hasIcons: icons.length > 0
                readonly property bool hovered: wsMouse.containsMouse

                onXChanged: if (isActive) Qt.callLater(root.syncTrail)
                onWidthChanged: if (isActive) Qt.callLater(root.syncTrail)

                implicitHeight: 20
                implicitWidth: hasIcons
                    ? Math.max(32, pillContent.implicitWidth + (isActive ? 16 : 14))
                    : 32
                radius: Theme.radiusMd
                scale: wsMouse.pressed ? Theme.pressScale : 1.0

                color: {
                    if (isActive)
                        return "transparent";
                    if (isUrgent)
                        return Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.28);
                    if (hovered)
                        return Theme.surfaceHover;
                    if (isPopulated)
                        return Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.42);
                    return "transparent";
                }

                border.width: Theme.borderWidth
                border.color: {
                    if (isUrgent && !isActive)
                        return Theme.red;
                    if (isActive)
                        return "transparent";
                    if (hovered)
                        return Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45);
                    if (isPopulated)
                        return Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06);
                    return "transparent";
                }

                Behavior on implicitWidth {
                    Anim { kind: "spatialFast" }
                }

                Behavior on scale {
                    Anim { kind: "spatialFast" }
                }

                Behavior on color {
                    CAnim { kind: "effects" }
                }

                Behavior on border.color {
                    CAnim { kind: "effects" }
                }

                RowLayout {
                    id: pillContent
                    anchors.centerIn: parent
                    spacing: 5

                    Text {
                        text: wsPill.modelData.id.toString()
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeMd
                        font.weight: wsPill.isActive ? Font.Bold : (wsPill.isPopulated ? Font.DemiBold : Font.Normal)
                        verticalAlignment: Text.AlignVCenter
                        color: {
                            if (wsPill.isActive)
                                return Theme.accentForeground;
                            if (wsPill.isUrgent)
                                return Theme.red;
                            if (wsPill.hovered)
                                return Theme.accent;
                            if (wsPill.isPopulated)
                                return Theme.text;
                            return Theme.overlay0;
                        }

                        Behavior on color {
                            CAnim { kind: "effects" }
                        }
                    }

                    Repeater {
                        model: wsPill.icons

                        delegate: Text {
                            id: iconText
                            required property string modelData
                            text: modelData
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSm
                            verticalAlignment: Text.AlignVCenter
                            opacity: wsPill.isActive ? 0.92 : 0.88
                            color: {
                                if (wsPill.isActive)
                                    return Theme.accentForeground;
                                if (wsPill.isUrgent)
                                    return Theme.red;
                                if (wsPill.hovered)
                                    return Theme.accent;
                                return Theme.subtext1;
                            }

                            Behavior on color {
                                CAnim { kind: "effects" }
                            }
                        }
                    }

                    Text {
                        visible: wsPill.extraCount > 0
                        text: "+" + wsPill.extraCount.toString()
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: Font.DemiBold
                        verticalAlignment: Text.AlignVCenter
                        color: wsPill.isActive ? Theme.accentForeground : Theme.subtext0

                        Behavior on color {
                            CAnim { kind: "effects" }
                        }
                    }
                }

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 2
                    width: 4
                    height: 2
                    radius: 1
                    opacity: (wsPill.isPopulated && !wsPill.isActive && !wsPill.hasIcons) ? 1.0 : 0.0
                    color: wsPill.isUrgent ? Theme.red : (wsPill.hovered ? Theme.accent : Theme.subtext0)

                    Behavior on opacity {
                        Anim { kind: "effectsFast" }
                    }

                    Behavior on color {
                        CAnim { kind: "effects" }
                    }
                }

                MouseArea {
                    id: wsMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.switchWorkspace(wsPill.modelData.id)
                    onContainsMouseChanged: {
                        if (!root.wsPopout)
                            return;
                        const key = String(wsPill.modelData.id);
                        if (containsMouse) {
                            if (wsPill.clients.length > 0)
                                root.wsPopout.scheduleOpen(key, key, false, wsPill.clients, wsPill);
                            else
                                root.wsPopout.closeImmediate();
                        } else {
                            root.wsPopout.notifyPillExited(key);
                        }
                    }
                }
            }
        }

        Rectangle {
            visible: root.showScratchpad
            implicitWidth: 1
            implicitHeight: 11
            Layout.leftMargin: 2
            Layout.rightMargin: 2
            Layout.alignment: Qt.AlignVCenter
            color: Theme.surface1
        }

        Rectangle {
            id: scratchpadPill
            visible: root.showScratchpad

            readonly property bool hovered: scratchMouse.containsMouse

            implicitHeight: 20
            implicitWidth: scratchContent.implicitWidth + 14
            radius: Theme.radiusMd
            scale: scratchMouse.pressed ? Theme.pressScale : 1.0

            color: {
                if (root.specialMagicActive)
                    return Qt.rgba(Theme.mauve.r, Theme.mauve.g, Theme.mauve.b, 0.24);
                if (hovered)
                    return Theme.surfaceHover;
                return Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.42);
            }

            border.width: Theme.borderWidth
            border.color: {
                if (root.specialMagicActive)
                    return Theme.mauve;
                if (hovered)
                    return Qt.rgba(Theme.mauve.r, Theme.mauve.g, Theme.mauve.b, 0.45);
                return Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06);
            }

            Behavior on implicitWidth {
                Anim { kind: "spatialFast" }
            }
            Behavior on scale {
                Anim { kind: "spatialFast" }
            }
            Behavior on color {
                CAnim { kind: "effects" }
            }
            Behavior on border.color {
                CAnim { kind: "effects" }
            }

            RowLayout {
                id: scratchContent
                anchors.centerIn: parent
                spacing: 4

                Text {
                    text: "󰠮"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSm
                    color: root.specialMagicActive ? Theme.mauve : (scratchpadPill.hovered ? Theme.mauve : Theme.subtext1)

                    Behavior on color {
                        CAnim { kind: "effects" }
                    }
                }

                Text {
                    text: root.specialMagicClients.length.toString()
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSm
                    font.weight: root.specialMagicActive ? Font.Bold : Font.DemiBold
                    color: root.specialMagicActive ? Theme.mauve : (scratchpadPill.hovered ? Theme.mauve : Theme.subtext1)

                    Behavior on color {
                        CAnim { kind: "effects" }
                    }
                }
            }

            MouseArea {
                id: scratchMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.toggleScratchpad()
                onContainsMouseChanged: {
                    if (!root.wsPopout)
                        return;
                    if (containsMouse) {
                        if (root.specialMagicClients.length > 0)
                            root.wsPopout.scheduleOpen("special:magic", "Scratchpad", true, root.specialMagicClients, scratchpadPill);
                        else
                            root.wsPopout.closeImmediate();
                    } else {
                        root.wsPopout.notifyPillExited("special:magic");
                    }
                }
            }
        }
    }
}
