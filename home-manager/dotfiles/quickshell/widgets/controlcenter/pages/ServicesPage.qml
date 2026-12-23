pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import "../.."
import "../../.."
import "../components"

Flickable {
    id: pageRoot

    required property var closeWindow

    // 2-level navigation properties (wired dynamically by ControlCenterWindow)
    property string activeSubPage: ""
    property var activeSubPageContext: ({})
    property var openSubPage: null
    property var closeSubPage: null

    property bool unitsLoading: false
    property bool unitFilesLoading: false
    property bool autostartLoading: false
    readonly property bool loading: pageRoot.unitsLoading || pageRoot.unitFilesLoading || pageRoot.autostartLoading
    property string loadError: ""
    property string actionError: ""
    property string busyUnit: ""
    property string busyAction: ""
    property string busyAutostart: ""
    property string searchQuery: ""
    property string activeFilter: "All"
    property bool showAllInactive: false
    readonly property int collapsedInactiveLimit: 5

    property var rawUnits: []
    property var unitFileStates: ({})
    property var allServices: []
    property var autostartApps: []

    // Hoisted Process + StdioCollector sync state for autostart scan/toggle
    property string _asScanBuf: ""
    property bool _asScanStreamDone: false
    property bool _asScanExited: false
    property int _asScanExitCode: -1

    property string _asTogErrBuf: ""
    property bool _asTogStreamDone: false
    property bool _asTogExited: false
    property int _asTogExitCode: -1
    property string _asTogName: ""

    property string logUnit: ""
    property string logText: ""
    property bool logLoading: false
    property string pendingLogUnit: ""
    property int logLineCount: 100
    readonly property var logLineOptions: [50, 100, 200]
    property bool hasWlCopy: false
    property bool logsCopied: false
    property string _logBuf: ""
    property bool _logStreamDone: false
    property bool _logExited: false

    readonly property var activeLogService: {
        const target = (pageRoot.activeSubPageContext && pageRoot.activeSubPageContext.unit)
            ? String(pageRoot.activeSubPageContext.unit).trim()
            : pageRoot.logUnit;
        if (target.length === 0)
            return null;
        for (let i = 0; i < pageRoot.allServices.length; i++) {
            if (pageRoot.allServices[i] && pageRoot.allServices[i].unit === target)
                return pageRoot.allServices[i];
        }
        return null;
    }

    readonly property string activeLogUnit: {
        if (pageRoot.activeSubPageContext && pageRoot.activeSubPageContext.unit)
            return String(pageRoot.activeSubPageContext.unit).trim();
        return pageRoot.logUnit;
    }

    readonly property string activeLogDisplayName: {
        if (pageRoot.activeLogService)
            return pageRoot.activeLogService.shortName;
        if (pageRoot.activeSubPageContext && pageRoot.activeSubPageContext.displayName)
            return String(pageRoot.activeSubPageContext.displayName).trim();
        return pageRoot.unescapeSystemdName(pageRoot.activeLogUnit.replace(/\.service$/, ""));
    }

    readonly property var filterOptions: ["All", "Active", "Failed", "Inactive", "Autostart"]

    readonly property int failedCount: {
        let count = 0;
        for (let i = 0; i < pageRoot.allServices.length; i++) {
            if (pageRoot.allServices[i].stateGroup === "Failed")
                count++;
        }
        return count;
    }

    readonly property var filteredServices: {
        const q = pageRoot.searchQuery.trim().toLowerCase();
        const f = pageRoot.activeFilter;
        if (f === "Autostart")
            return [];
        const out = [];
        for (let i = 0; i < pageRoot.allServices.length; i++) {
            const s = pageRoot.allServices[i];
            if (f !== "All" && s.stateGroup !== f)
                continue;
            if (q.length > 0 && s.searchText.indexOf(q) === -1)
                continue;
            out.push(s);
        }
        return out;
    }

    readonly property var filteredAutostartApps: {
        const q = pageRoot.searchQuery.trim().toLowerCase();
        const out = [];
        for (let i = 0; i < pageRoot.autostartApps.length; i++) {
            const a = pageRoot.autostartApps[i];
            if (q.length > 0 && a.searchText.indexOf(q) === -1)
                continue;
            out.push(a);
        }
        return out;
    }

    readonly property var failedServices: pageRoot.filterAndSort("Failed")
    readonly property var activeServices: pageRoot.filterAndSort("Active")
    readonly property var inactiveServices: pageRoot.filterAndSort("Inactive")

    readonly property bool shouldCollapseInactive: pageRoot.activeFilter === "All"
        && pageRoot.searchQuery.trim().length === 0
        && !pageRoot.showAllInactive
        && pageRoot.inactiveServices.length > pageRoot.collapsedInactiveLimit

    readonly property var visibleInactiveServices: pageRoot.shouldCollapseInactive
        ? pageRoot.inactiveServices.slice(0, pageRoot.collapsedInactiveLimit)
        : pageRoot.inactiveServices

    readonly property int sidePad: pageRoot.width < 680 ? 16 : (pageRoot.width >= 1060 ? 32 : 24)

    contentWidth: width
    contentHeight: contentCol.implicitHeight + pageRoot.sidePad * 2
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Component.onCompleted: {
        wlCopyProbe.running = true;
        pageRoot.refreshServices();
    }

    onActiveSubPageChanged: {
        if (pageRoot.activeSubPage === "service-logs") {
            const u = pageRoot.activeLogUnit;
            if (u.length > 0)
                pageRoot.fetchLogs(u, pageRoot.logLineCount);
        } else if (pageRoot.activeSubPage === "" && logsProc.running) {
            logsProc.running = false;
            pageRoot.logLoading = false;
        }
    }

    function filterAndSort(group): var {
        const list = [];
        for (let i = 0; i < pageRoot.filteredServices.length; i++) {
            const s = pageRoot.filteredServices[i];
            if (s.stateGroup === group)
                list.push(s);
        }
        list.sort(function(a, b) {
            return a.shortName.toLowerCase().localeCompare(b.shortName.toLowerCase());
        });
        return list;
    }

    function truncateText(text, maxLen): string {
        if (!text || text.length <= maxLen)
            return text || "";
        return text.slice(0, maxLen - 1) + "…";
    }

    function unescapeSystemdName(raw): string {
        return String(raw || "").replace(/\\x([0-9a-fA-F]{2})/g, function(_, hex) {
            const code = parseInt(hex, 16);
            return isNaN(code) ? _ : String.fromCharCode(code);
        });
    }

    function refreshServices(): void {
        pageRoot.loadError = "";
        if (!unitsProc.running) {
            pageRoot.unitsLoading = true;
            unitsProc.running = true;
        }
        if (!unitFilesProc.running) {
            pageRoot.unitFilesLoading = true;
            unitFilesProc.running = true;
        }
        pageRoot.refreshAutostart();
    }

    function refreshAutostart(): void {
        if (autostartScanProc.running)
            return;
        pageRoot.autostartLoading = true;
        pageRoot._asScanBuf = "";
        pageRoot._asScanStreamDone = false;
        pageRoot._asScanExited = false;
        pageRoot._asScanExitCode = -1;

        const pyScript = [
            "import json, os",
            "cfg = os.environ.get('XDG_CONFIG_HOME', '').strip() or os.path.join(os.path.expanduser('~'), '.config')",
            "adir = os.path.join(cfg, 'autostart')",
            "items = []",
            "if os.path.isdir(adir):",
            "    for fname in sorted(os.listdir(adir)):",
            "        if not fname.endswith('.desktop'):",
            "            continue",
            "        fpath = os.path.join(adir, fname)",
            "        if not os.path.isfile(fpath):",
            "            continue",
            "        in_de = False",
            "        name = ''",
            "        comment = ''",
            "        exec_cmd = ''",
            "        hidden = False",
            "        gnome_enabled = True",
            "        try:",
            "            with open(fpath, 'r', encoding='utf-8', errors='replace') as fh:",
            "                for raw in fh:",
            "                    s = raw.strip()",
            "                    if not s or s.startswith('#'):",
            "                        continue",
            "                    if s.startswith('['):",
            "                        in_de = (s == '[Desktop Entry]')",
            "                        continue",
            "                    if not in_de or '=' not in s:",
            "                        continue",
            "                    k, v = s.split('=', 1)",
            "                    k = k.strip()",
            "                    v = v.strip()",
            "                    if k == 'Name' and not name:",
            "                        name = v",
            "                    elif k == 'Comment' and not comment:",
            "                        comment = v",
            "                    elif k == 'Exec' and not exec_cmd:",
            "                        exec_cmd = v",
            "                    elif k == 'Hidden':",
            "                        hidden = (v.lower() == 'true')",
            "                    elif k == 'X-GNOME-Autostart-enabled':",
            "                        gnome_enabled = (v.lower() != 'false')",
            "        except OSError:",
            "            continue",
            "        is_link = os.path.islink(fpath)",
            "        real_p = os.path.realpath(fpath)",
            "        ro_link = is_link and (not os.access(real_p, os.W_OK) or real_p.startswith('/nix/store/'))",
            "        writable = (not ro_link) and os.access(fpath, os.W_OK)",
            "        items.append({",
            "            'fileName': fname,",
            "            'path': fpath,",
            "            'name': name or fname[:-8],",
            "            'comment': comment,",
            "            'exec': exec_cmd,",
            "            'enabled': (not hidden) and gnome_enabled,",
            "            'writable': writable,",
            "            'managed': not writable,",
            "        })",
            "items.sort(key=lambda x: x['name'].lower())",
            "print(json.dumps(items, ensure_ascii=False))"
        ].join("\n");

        autostartScanProc.command = ["python3", "-c", pyScript];
        autostartScanProc.running = true;
    }

    function _maybeFinishAutostartScan(): void {
        if (!pageRoot._asScanStreamDone || !pageRoot._asScanExited)
            return;
        const buf = pageRoot._asScanBuf;
        const code = pageRoot._asScanExitCode;
        pageRoot._asScanBuf = "";
        pageRoot._asScanStreamDone = false;
        pageRoot._asScanExited = false;
        pageRoot._asScanExitCode = -1;
        pageRoot.autostartLoading = false;

        if (code !== 0) {
            pageRoot.autostartApps = [];
            return;
        }
        try {
            const parsed = JSON.parse((buf || "[]").trim());
            const out = [];
            if (Array.isArray(parsed)) {
                for (let i = 0; i < parsed.length; i++) {
                    const it = parsed[i];
                    if (!it || !it.path)
                        continue;
                    const subParts = [];
                    if (it.comment && String(it.comment).trim().length > 0)
                        subParts.push(String(it.comment).trim());
                    else if (it.exec && String(it.exec).trim().length > 0)
                        subParts.push(String(it.exec).trim());
                    if (it.managed)
                        subParts.push("Managed");
                    const searchStr = (
                        String(it.name || "") + " " +
                        String(it.fileName || "") + " " +
                        String(it.comment || "") + " " +
                        String(it.exec || "") + " autostart"
                    ).toLowerCase();
                    out.push({
                        fileName: String(it.fileName || ""),
                        path: String(it.path || ""),
                        name: String(it.name || ""),
                        subtitle: pageRoot.truncateText(subParts.join(" · "), 96),
                        enabled: Boolean(it.enabled),
                        writable: Boolean(it.writable),
                        managed: Boolean(it.managed),
                        searchText: searchStr
                    });
                }
            }
            pageRoot.autostartApps = out;
        } catch (e) {
            pageRoot.autostartApps = [];
        }
    }

    function toggleAutostart(entry): void {
        if (!entry || !entry.writable || autostartToggleProc.running)
            return;
        const nextEnabled = !entry.enabled;
        pageRoot.actionError = "";
        pageRoot.busyAutostart = entry.path;
        pageRoot._asTogName = entry.name;
        pageRoot._asTogErrBuf = "";
        pageRoot._asTogStreamDone = false;
        pageRoot._asTogExited = false;
        pageRoot._asTogExitCode = -1;

        const pyScript = [
            "import os, sys, tempfile",
            "target = sys.argv[1]",
            "enable = (sys.argv[2] == '1')",
            "if not os.path.isfile(target):",
            "    sys.stderr.write('Desktop entry not found\\n')",
            "    sys.exit(1)",
            "with open(target, 'r', encoding='utf-8', errors='replace') as fh:",
            "    lines = fh.readlines()",
            "out = []",
            "in_de = False",
            "saw_de = False",
            "wrote_hidden = False",
            "hidden_line = 'Hidden=false\\n' if enable else 'Hidden=true\\n'",
            "for raw in lines:",
            "    s = raw.strip()",
            "    if s.startswith('['):",
            "        if in_de and not wrote_hidden:",
            "            out.append(hidden_line)",
            "            wrote_hidden = True",
            "        in_de = (s == '[Desktop Entry]')",
            "        if in_de:",
            "            saw_de = True",
            "        out.append(raw)",
            "        continue",
            "    if in_de and '=' in s and not s.startswith('#'):",
            "        k = s.split('=', 1)[0].strip()",
            "        v = s.split('=', 1)[1].strip()",
            "        if k == 'Hidden':",
            "            if not wrote_hidden:",
            "                out.append(hidden_line)",
            "                wrote_hidden = True",
            "            continue",
            "        if enable and k == 'X-GNOME-Autostart-enabled' and v.lower() == 'false':",
            "            continue",
            "    out.append(raw)",
            "if not saw_de:",
            "    out.append('[Desktop Entry]\\n')",
            "    out.append(hidden_line)",
            "elif not wrote_hidden:",
            "    if out and not out[-1].endswith('\\n'):",
            "        out[-1] = out[-1] + '\\n'",
            "    out.append(hidden_line)",
            "parent = os.path.dirname(target)",
            "fd, tmp = tempfile.mkstemp(prefix='.autostart-', suffix='.tmp', dir=parent)",
            "try:",
            "    with os.fdopen(fd, 'w', encoding='utf-8') as wf:",
            "        wf.writelines(out)",
            "    os.replace(tmp, target)",
            "except Exception:",
            "    if os.path.exists(tmp):",
            "        os.remove(tmp)",
            "    raise"
        ].join("\n");

        autostartToggleProc.command = ["python3", "-c", pyScript, entry.path, nextEnabled ? "1" : "0"];
        autostartToggleProc.running = true;
    }

    function _maybeFinishAutostartToggle(): void {
        if (!pageRoot._asTogStreamDone || !pageRoot._asTogExited)
            return;
        const errText = (pageRoot._asTogErrBuf || "").trim();
        const code = pageRoot._asTogExitCode;
        const appName = pageRoot._asTogName;
        pageRoot._asTogErrBuf = "";
        pageRoot._asTogStreamDone = false;
        pageRoot._asTogExited = false;
        pageRoot._asTogExitCode = -1;
        pageRoot._asTogName = "";
        pageRoot.busyAutostart = "";

        if (code !== 0) {
            const detail = errText.length > 0 ? errText.split("\n")[0] : ("exit code " + code);
            pageRoot.actionError = "Failed to toggle autostart for " + appName + ": " + detail;
        }
        pageRoot.refreshAutostart();
    }

    function parseUnitsJson(rawText): void {
        const trimmed = (rawText || "").trim();
        if (trimmed.length === 0) {
            pageRoot.rawUnits = [];
            pageRoot.loadError = "No user service data returned by systemd.";
            pageRoot.rebuildServices();
            return;
        }
        try {
            const parsed = JSON.parse(trimmed);
            if (!Array.isArray(parsed)) {
                pageRoot.rawUnits = [];
                pageRoot.loadError = "Unexpected systemd unit payload format.";
                pageRoot.rebuildServices();
                return;
            }
            pageRoot.rawUnits = parsed;
            pageRoot.loadError = "";
            pageRoot.rebuildServices();
        } catch (e) {
            pageRoot.rawUnits = [];
            pageRoot.loadError = "Failed to parse systemd user services.";
            pageRoot.rebuildServices();
        }
    }

    function parseUnitFilesJson(rawText): void {
        const trimmed = (rawText || "").trim();
        if (trimmed.length === 0)
            return;
        try {
            const parsed = JSON.parse(trimmed);
            if (!Array.isArray(parsed))
                return;
            const map = {};
            for (let i = 0; i < parsed.length; i++) {
                const entry = parsed[i];
                if (!entry || !entry.unit_file)
                    continue;
                map[String(entry.unit_file)] = entry.state ? String(entry.state) : "";
            }
            pageRoot.unitFileStates = map;
            pageRoot.rebuildServices();
        } catch (e) {
            // Non-fatal: unit-file enabled state is optional enrichment.
        }
    }

    function rebuildServices(): void {
        const units = pageRoot.rawUnits || [];
        const fileStates = pageRoot.unitFileStates || {};
        const out = [];

        for (let i = 0; i < units.length; i++) {
            const entry = units[i];
            if (!entry || !entry.unit)
                continue;
            const load = (entry.load || "").trim();
            if (load === "not-found")
                continue;

            const unit = String(entry.unit).trim();
            if (unit.length === 0)
                continue;

            const shortName = pageRoot.unescapeSystemdName(unit.replace(/\.service$/, ""));
            const active = String(entry.active || "").trim();
            const sub = String(entry.sub || "").trim();
            const description = pageRoot.unescapeSystemdName(String(entry.description || "").trim());
            const unitFileState = fileStates[unit] ? String(fileStates[unit]) : "";

            let stateGroup = "Inactive";
            if (active === "failed" || sub === "failed")
                stateGroup = "Failed";
            else if (active === "active" || active === "activating" || active === "reloading")
                stateGroup = "Active";

            const stateLabel = sub.length > 0 ? (active + " (" + sub + ")") : active;
            const parts = [];
            if (description.length > 0)
                parts.push(description);
            if (stateLabel.length > 0)
                parts.push(stateLabel);
            if (unitFileState.length > 0)
                parts.push(unitFileState);

            const isSelfShell = unit === "quickshell.service";
            const searchText = (unit + " " + shortName + " " + description + " " + active + " " + sub + " " + unitFileState + " " + stateGroup).toLowerCase();

            out.push({
                unit: unit,
                shortName: shortName,
                description: description,
                active: active,
                sub: sub,
                unitFileState: unitFileState,
                stateGroup: stateGroup,
                subtitle: pageRoot.truncateText(parts.join(" · "), 96),
                isSelfShell: isSelfShell,
                searchText: searchText
            });
        }

        pageRoot.allServices = out;
    }

    function runServiceAction(unit, action): void {
        if (!unit || !action)
            return;
        if (unit === "quickshell.service" && action === "stop")
            return;
        if (actionProc.running)
            return;

        pageRoot.actionError = "";
        pageRoot.busyUnit = unit;
        pageRoot.busyAction = action;
        actionProc.targetUnit = unit;
        actionProc.targetAction = action;
        actionProc.command = ["systemctl", "--user", action, unit];
        actionProc.running = true;
    }

    function openLogSubPage(svc): void {
        if (!svc || !svc.unit)
            return;
        pageRoot.fetchLogs(svc.unit, pageRoot.logLineCount);
        if (typeof pageRoot.openSubPage === "function") {
            pageRoot.openSubPage("service-logs", "Service Logs", {
                unit: svc.unit,
                displayName: svc.shortName
            });
        }
    }

    function fetchLogs(unit, lineCount): void {
        if (!unit)
            return;
        const lines = (lineCount !== undefined && !isNaN(Number(lineCount)))
            ? Math.max(10, Math.min(500, Math.round(Number(lineCount))))
            : pageRoot.logLineCount;
        pageRoot.logLineCount = lines;
        pageRoot.logUnit = unit;
        pageRoot.pendingLogUnit = unit;
        pageRoot.logText = "";
        pageRoot.logLoading = true;
        pageRoot._logBuf = "";
        pageRoot._logStreamDone = false;
        pageRoot._logExited = false;
        if (logsProc.running)
            logsProc.running = false;
        logsProc.command = ["journalctl", "--user", "-u", unit, "-n", String(lines), "--no-pager", "--output=short-iso"];
        logsProc.running = true;
    }

    function _maybeFinishLogs(): void {
        if (!pageRoot._logStreamDone || !pageRoot._logExited)
            return;
        const buf = pageRoot._logBuf;
        pageRoot._logBuf = "";
        pageRoot._logStreamDone = false;
        pageRoot._logExited = false;
        pageRoot.logLoading = false;
        if (pageRoot.logUnit !== pageRoot.pendingLogUnit)
            return;
        const cleaned = (buf || "").trim();
        pageRoot.logText = cleaned.length > 0 ? cleaned : "No recent journal entries.";
    }

    function copyActiveLogs(): void {
        if (!pageRoot.hasWlCopy || pageRoot.logText.length === 0)
            return;
        Quickshell.execDetached(["wl-copy", "--", pageRoot.logText]);
        pageRoot.logsCopied = true;
        logsCopiedTimer.restart();
    }

    component ActionPill: Rectangle {
        id: pillRoot

        property string text: ""
        property color accentColor: Theme.accent
        property bool highlighted: false
        property bool danger: false
        property bool activeEnabled: true

        signal clicked()

        implicitWidth: pillLbl.implicitWidth + 16
        implicitHeight: 24
        radius: 7
        opacity: pillRoot.activeEnabled ? 1.0 : 0.45
        scale: (pillRoot.activeEnabled && pillMouse.pressed) ? Theme.pressScale : 1.0
        color: {
            if (pillRoot.highlighted)
                return Qt.rgba(pillRoot.accentColor.r, pillRoot.accentColor.g, pillRoot.accentColor.b, 0.18);
            if (pillRoot.danger) {
                return (pillRoot.activeEnabled && pillMouse.containsMouse)
                    ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.24)
                    : Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.14);
            }
            return (pillRoot.activeEnabled && pillMouse.containsMouse)
                ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.72)
                : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.50);
        }
        border.width: 0
        border.color: {
            if (pillRoot.highlighted)
                return pillRoot.accentColor;
            if (pillRoot.activeEnabled && pillMouse.containsMouse)
                return pillRoot.danger ? Theme.red : Theme.accent;
            return Theme.glassBorder;
        }

        Behavior on scale { Anim { kind: "spatialFast" } }
        Behavior on color { CAnim { kind: "effectsFast" } }
        Behavior on border.color { CAnim { kind: "effectsFast" } }

        Text {
            id: pillLbl
            anchors.centerIn: parent
            text: pillRoot.text
            font.family: Theme.fontFamilySans
            font.pixelSize: Theme.fontSizeXs
            font.weight: pillRoot.highlighted ? Font.DemiBold : Font.Medium
            color: {
                if (pillRoot.highlighted)
                    return pillRoot.accentColor;
                if (pillRoot.danger)
                    return Theme.red;
                return (pillRoot.activeEnabled && pillMouse.containsMouse) ? Theme.text : Theme.subtext1;
            }
        }

        MouseArea {
            id: pillMouse
            anchors.fill: parent
            enabled: pillRoot.activeEnabled
            hoverEnabled: true
            cursorShape: pillRoot.activeEnabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: pillRoot.clicked()
        }
    }

    component ServiceEntry: ColumnLayout {
        id: entryRoot

        required property var svc
        required property bool showDivider

        readonly property bool isBusy: pageRoot.busyUnit === entryRoot.svc.unit
        readonly property bool logsOpen: pageRoot.logUnit === entryRoot.svc.unit
        readonly property color statusColor: {
            if (entryRoot.svc.stateGroup === "Failed")
                return Theme.red;
            if (entryRoot.svc.stateGroup === "Active")
                return Theme.green;
            return Theme.subtext0;
        }

        Layout.fillWidth: true
        spacing: 0

        PrefRow {
            showDivider: entryRoot.showDivider
            stackOnCompact: true
            title: entryRoot.svc.shortName
            subtitle: entryRoot.svc.subtitle

            // Subtle self-protection shell indicator
            Rectangle {
                visible: entryRoot.svc.isSelfShell
                implicitWidth: shellLbl.implicitWidth + 12
                implicitHeight: 22
                radius: Theme.radiusPill
                color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)
                border.width: 0
                border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45)

                Text {
                    id: shellLbl
                    anchors.centerIn: parent
                    text: "Shell"
                    font.family: Theme.fontFamilySans
                    font.pixelSize: Theme.fontSizeXs
                    font.weight: Font.DemiBold
                    color: Theme.accent
                }
            }

            // Status pill
            Rectangle {
                implicitWidth: statusLbl.implicitWidth + 14
                implicitHeight: 22
                radius: Theme.radiusPill
                color: entryRoot.svc.stateGroup === "Inactive"
                    ? Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.42)
                    : Qt.rgba(entryRoot.statusColor.r, entryRoot.statusColor.g, entryRoot.statusColor.b, 0.14)
                border.width: 0
                border.color: entryRoot.svc.stateGroup === "Inactive"
                    ? Theme.glassBorder
                    : Qt.rgba(entryRoot.statusColor.r, entryRoot.statusColor.g, entryRoot.statusColor.b, 0.45)

                Text {
                    id: statusLbl
                    anchors.centerIn: parent
                    text: entryRoot.svc.stateGroup
                    font.family: Theme.fontFamilySans
                    font.pixelSize: Theme.fontSizeXs
                    font.weight: Font.DemiBold
                    color: entryRoot.statusColor
                }
            }

            ActionPill {
                text: "Logs ›"
                onClicked: pageRoot.openLogSubPage(entryRoot.svc)
            }

            ActionPill {
                visible: entryRoot.svc.stateGroup !== "Active"
                text: (entryRoot.isBusy && pageRoot.busyAction === "start") ? "Starting..." : "Start"
                activeEnabled: !entryRoot.isBusy && !actionProc.running
                onClicked: pageRoot.runServiceAction(entryRoot.svc.unit, "start")
            }

            ActionPill {
                visible: entryRoot.svc.stateGroup === "Active" || entryRoot.svc.stateGroup === "Failed"
                text: (entryRoot.isBusy && pageRoot.busyAction === "restart") ? "Restarting..." : "Restart"
                activeEnabled: !entryRoot.isBusy && !actionProc.running
                onClicked: pageRoot.runServiceAction(entryRoot.svc.unit, "restart")
            }

            ActionPill {
                visible: entryRoot.svc.stateGroup === "Active" && !entryRoot.svc.isSelfShell
                text: (entryRoot.isBusy && pageRoot.busyAction === "stop") ? "Stopping..." : "Stop"
                danger: true
                activeEnabled: !entryRoot.isBusy && !actionProc.running
                onClicked: pageRoot.runServiceAction(entryRoot.svc.unit, "stop")
            }
        }
    }

    Timer {
        id: logsCopiedTimer
        interval: 2000
        repeat: false
        onTriggered: pageRoot.logsCopied = false
    }

    Process {
        id: wlCopyProbe
        command: ["wl-copy", "--version"]
        onExited: function(exitCode) {
            pageRoot.hasWlCopy = (exitCode === 0);
        }
    }

    Process {
        id: unitsProc
        command: ["systemctl", "--user", "list-units", "--type=service", "--all", "--output=json"]

        stdout: StdioCollector {
            id: unitsOut
            onStreamFinished: pageRoot.parseUnitsJson(unitsOut.text)
        }

        onExited: pageRoot.unitsLoading = false
    }

    Process {
        id: unitFilesProc
        command: ["systemctl", "--user", "list-unit-files", "--type=service", "--output=json"]

        stdout: StdioCollector {
            id: unitFilesOut
            onStreamFinished: pageRoot.parseUnitFilesJson(unitFilesOut.text)
        }

        onExited: pageRoot.unitFilesLoading = false
    }

    Process {
        id: actionProc
        property string targetUnit: ""
        property string targetAction: ""

        stderr: StdioCollector {
            id: actionErrOut
        }

        onExited: function(exitCode) {
            const doneUnit = actionProc.targetUnit;
            const doneAction = actionProc.targetAction;
            const errText = (actionErrOut.text || "").trim();

            pageRoot.busyUnit = "";
            pageRoot.busyAction = "";
            actionProc.targetUnit = "";
            actionProc.targetAction = "";

            if (exitCode !== 0) {
                const detail = errText.length > 0 ? errText.split("\n")[0] : ("exit code " + exitCode);
                pageRoot.actionError = "Failed to " + doneAction + " " + doneUnit + ": " + detail;
            } else {
                pageRoot.actionError = "";
            }

            pageRoot.refreshServices();
            if (pageRoot.activeSubPage === "service-logs" && pageRoot.activeLogUnit === doneUnit)
                pageRoot.fetchLogs(doneUnit, pageRoot.logLineCount);
        }
    }

    Process {
        id: logsProc

        stdout: StdioCollector {
            id: logsOut
            onStreamFinished: {
                pageRoot._logBuf = logsOut.text;
                pageRoot._logStreamDone = true;
                pageRoot._maybeFinishLogs();
            }
        }

        onExited: {
            pageRoot._logExited = true;
            pageRoot._maybeFinishLogs();
        }
    }

    Process {
        id: autostartScanProc

        stdout: StdioCollector {
            id: asScanOut
            onStreamFinished: {
                pageRoot._asScanBuf = asScanOut.text;
                pageRoot._asScanStreamDone = true;
                pageRoot._maybeFinishAutostartScan();
            }
        }

        onExited: function(exitCode) {
            pageRoot._asScanExitCode = exitCode;
            pageRoot._asScanExited = true;
            pageRoot._maybeFinishAutostartScan();
        }
    }

    Process {
        id: autostartToggleProc

        stderr: StdioCollector {
            id: asTogErr
            onStreamFinished: {
                pageRoot._asTogErrBuf = asTogErr.text;
                pageRoot._asTogStreamDone = true;
                pageRoot._maybeFinishAutostartToggle();
            }
        }

        onExited: function(exitCode) {
            pageRoot._asTogExitCode = exitCode;
            pageRoot._asTogExited = true;
            pageRoot._maybeFinishAutostartToggle();
        }
    }

    ColumnLayout {
        id: contentCol
        width: Math.min(pageRoot.width - pageRoot.sidePad * 2, pageRoot.width >= 940 ? 960 : 720)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: pageRoot.sidePad
        spacing: 20

        // ---------------------------------------------------------------------
        // LEVEL 1: Services & Autostart List
        // ---------------------------------------------------------------------
        ColumnLayout {
            visible: pageRoot.activeSubPage === ""
            Layout.fillWidth: true
            spacing: 20

        // ---------------------------------------------------------------------
        // Search, Count, Refresh & State Filter Controls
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
                    radius: Theme.radiusMd
                    color: Theme.surfaceElevated
                    border.width: 0
                    border.color: searchField.activeFocus ? Theme.accent : Theme.glassBorder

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
                            font.pixelSize: Theme.fontSizeMd
                            clip: true
                            text: pageRoot.searchQuery

                            onTextEdited: pageRoot.searchQuery = searchField.text

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: searchField.text.length === 0
                                text: "Search user services..."
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeMd
                                color: Theme.overlay1
                            }
                        }

                        Text {
                            visible: pageRoot.searchQuery.length > 0
                            text: "✕"
                            font.family: Theme.fontFamilySans
                            font.pixelSize: Theme.fontSizeSm
                            color: Theme.subtext0

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: pageRoot.searchQuery = ""
                            }
                        }
                    }
                }

                // Live service count pill
                Rectangle {
                    implicitWidth: countText.implicitWidth + 18
                    implicitHeight: 36
                    radius: Theme.radiusMd
                    color: Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.42)
                    border.width: 0
                    border.color: Theme.glassBorder

                    Text {
                        id: countText
                        anchors.centerIn: parent
                        text: pageRoot.loading
                            ? "Loading..."
                            : (pageRoot.filteredServices.length + (pageRoot.filteredServices.length === 1 ? " service" : " services"))
                        font.family: Theme.fontFamilySans
                        font.pixelSize: Theme.fontSizeMd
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
                        onClicked: pageRoot.refreshServices()
                    }
                }
            }

            // State filter pills
            Flow {
                Layout.fillWidth: true
                spacing: 8

                Repeater {
                    model: pageRoot.filterOptions

                    delegate: Rectangle {
                        id: filterPill
                        required property string modelData
                        readonly property bool active: pageRoot.activeFilter === filterPill.modelData
                        readonly property bool isFailedHighlight: filterPill.modelData === "Failed" && pageRoot.failedCount > 0
                        readonly property color pillAccent: filterPill.isFailedHighlight ? Theme.red : Theme.accent

                        implicitWidth: filterLbl.implicitWidth + 22
                        implicitHeight: 28
                        radius: Theme.radiusPill
                        scale: filterMouse.pressed ? Theme.pressScale : 1.0
                        color: (filterPill.active || filterPill.isFailedHighlight)
                            ? Qt.rgba(filterPill.pillAccent.r, filterPill.pillAccent.g, filterPill.pillAccent.b, filterPill.active ? 0.18 : 0.10)
                            : (filterMouse.containsMouse
                                ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.72)
                                : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.50))
                        border.width: 0
                        border.color: (filterPill.active || filterPill.isFailedHighlight)
                            ? filterPill.pillAccent
                            : Theme.glassBorder

                        Behavior on scale { Anim { kind: "spatialFast" } }
                        Behavior on color { CAnim { kind: "effectsFast" } }
                        Behavior on border.color { CAnim { kind: "effectsFast" } }

                        Text {
                            id: filterLbl
                            anchors.centerIn: parent
                            text: filterPill.isFailedHighlight
                                ? ("Failed (" + pageRoot.failedCount + ")")
                                : filterPill.modelData
                            font.family: Theme.fontFamilySans
                            font.pixelSize: Theme.fontSizeMd
                            font.weight: (filterPill.active || filterPill.isFailedHighlight) ? Font.DemiBold : Font.Normal
                            color: (filterPill.active || filterPill.isFailedHighlight)
                                ? filterPill.pillAccent
                                : (filterMouse.containsMouse ? Theme.text : Theme.subtext1)
                        }

                        MouseArea {
                            id: filterMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: pageRoot.activeFilter = filterPill.modelData
                        }
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // Inline Action Error Banner
        // ---------------------------------------------------------------------
        Rectangle {
            visible: pageRoot.actionError.length > 0
            Layout.fillWidth: true
            implicitHeight: errBannerRow.implicitHeight + 18
            radius: Theme.radiusMd
            color: Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.14)
            border.width: 0
            border.color: Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.55)

            RowLayout {
                id: errBannerRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 14
                anchors.rightMargin: 12
                spacing: Theme.spaceSm

                Text {
                    text: "󰀦"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeMd
                    color: Theme.red
                }

                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: pageRoot.actionError
                    font.family: Theme.fontFamilySans
                    font.pixelSize: Theme.fontSizeSm
                    color: Theme.text
                }

                Text {
                    text: "✕"
                    font.family: Theme.fontFamilySans
                    font.pixelSize: Theme.fontSizeSm
                    color: Theme.subtext1

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: pageRoot.actionError = ""
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // 1. Failed Services (shown only when failed units exist)
        // ---------------------------------------------------------------------
        PrefGroup {
            visible: pageRoot.failedServices.length > 0
            title: "Failed"
            inlineDescription: true
            description: pageRoot.failedServices.length + (pageRoot.failedServices.length === 1 ? " failed unit" : " failed units")

            Repeater {
                model: pageRoot.failedServices

                delegate: ServiceEntry {
                    required property var modelData
                    required property int index

                    svc: modelData
                    showDivider: index > 0
                }
            }
        }

        // ---------------------------------------------------------------------
        // 2. Active Services
        // ---------------------------------------------------------------------
        PrefGroup {
            visible: pageRoot.activeServices.length > 0
            title: "Active"
            inlineDescription: true
            description: pageRoot.activeServices.length + (pageRoot.activeServices.length === 1 ? " active service" : " active services")

            Repeater {
                model: pageRoot.activeServices

                delegate: ServiceEntry {
                    required property var modelData
                    required property int index

                    svc: modelData
                    showDivider: index > 0
                }
            }
        }

        // ---------------------------------------------------------------------
        // 3. Inactive Services (collapsed to top 5 when unfiltered)
        // ---------------------------------------------------------------------
        PrefGroup {
            visible: pageRoot.inactiveServices.length > 0
            title: "Inactive"
            inlineDescription: true
            description: pageRoot.inactiveServices.length + (pageRoot.inactiveServices.length === 1 ? " inactive service" : " inactive services")

            Repeater {
                model: pageRoot.visibleInactiveServices

                delegate: ServiceEntry {
                    required property var modelData
                    required property int index

                    svc: modelData
                    showDivider: index > 0
                }
            }

            PrefRow {
                visible: pageRoot.activeFilter === "All"
                    && pageRoot.searchQuery.trim().length === 0
                    && pageRoot.inactiveServices.length > pageRoot.collapsedInactiveLimit
                showDivider: true
                clickable: true
                showChevron: false
                title: pageRoot.showAllInactive
                    ? "Show fewer services"
                    : ("Show all (" + pageRoot.inactiveServices.length + ")")
                titleColor: Theme.accent
                onClicked: pageRoot.showAllInactive = !pageRoot.showAllInactive
            }
        }

        // ---------------------------------------------------------------------
        // 4. Autostart Apps (XDG ~/.config/autostart/*.desktop)
        // ---------------------------------------------------------------------
        PrefGroup {
            visible: pageRoot.activeFilter === "All" || pageRoot.activeFilter === "Autostart"
            title: "Autostart Apps"
            description: "Desktop applications launched automatically on login via XDG autostart."

            PrefRow {
                visible: !pageRoot.autostartLoading && pageRoot.filteredAutostartApps.length === 0
                icon: "󰑓"
                iconColor: Theme.subtext0
                title: pageRoot.searchQuery.trim().length > 0
                    ? "No matching XDG autostart entries"
                    : "No XDG autostart entries found"
                titleColor: Theme.subtext0
            }

            Repeater {
                model: pageRoot.filteredAutostartApps

                delegate: PrefRow {
                    id: asRow
                    required property var modelData
                    required property int index
                    readonly property bool isBusy: pageRoot.busyAutostart === asRow.modelData.path

                    showDivider: asRow.index > 0
                    icon: "󰑓"
                    iconColor: asRow.modelData.enabled ? Theme.accent : Theme.subtext0
                    title: asRow.modelData.name
                    subtitle: asRow.modelData.subtitle

                    Rectangle {
                        visible: asRow.modelData.managed
                        implicitWidth: mgdLbl.implicitWidth + 12
                        implicitHeight: 22
                        radius: Theme.radiusPill
                        color: Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.42)
                        border.width: 0
                        border.color: Theme.glassBorder

                        Text {
                            id: mgdLbl
                            anchors.centerIn: parent
                            text: "Managed"
                            font.family: Theme.fontFamilySans
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: Font.Medium
                            color: Theme.subtext0
                        }
                    }

                    PrefSwitch {
                        checked: asRow.modelData.enabled
                        enabled: asRow.modelData.writable
                        busy: asRow.isBusy
                        onToggled: pageRoot.toggleAutostart(asRow.modelData)
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // Empty / Error State
        // ---------------------------------------------------------------------
        PrefGroup {
            visible: !pageRoot.loading
                && pageRoot.activeFilter !== "Autostart"
                && pageRoot.failedServices.length === 0
                && pageRoot.activeServices.length === 0
                && pageRoot.inactiveServices.length === 0
            title: pageRoot.loadError.length > 0 ? "Unable to Load Services" : "No Matching Services"

            PrefRow {
                icon: "󰒋"
                iconColor: Theme.subtext0
                title: pageRoot.loadError.length > 0
                    ? pageRoot.loadError
                    : "No user services match the current filter."
                subtitle: pageRoot.loadError.length > 0
                    ? "Click Refresh to query systemd again."
                    : "Try clearing the search query or switching back to All."
            }
        }
        } // end Level 1

        // ---------------------------------------------------------------------
        // LEVEL 2: Full-Pane Service Logs ("service-logs")
        // ---------------------------------------------------------------------
        ColumnLayout {
            visible: pageRoot.activeSubPage === "service-logs"
            Layout.fillWidth: true
            spacing: 20

            // Inline error notice in Level 2
            Rectangle {
                visible: pageRoot.actionError.length > 0
                Layout.fillWidth: true
                implicitHeight: errBannerRow2.implicitHeight + 18
                radius: Theme.radiusMd
                color: Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.14)
                border.width: 0
                border.color: Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.55)

                RowLayout {
                    id: errBannerRow2
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 14
                    anchors.rightMargin: 12
                    spacing: Theme.spaceSm

                    Text {
                        text: "󰀦"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeMd
                        color: Theme.red
                    }

                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        text: pageRoot.actionError
                        font.family: Theme.fontFamilySans
                        font.pixelSize: Theme.fontSizeSm
                        color: Theme.text
                    }

                    Text {
                        text: "✕"
                        font.family: Theme.fontFamilySans
                        font.pixelSize: Theme.fontSizeSm
                        color: Theme.subtext1

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: pageRoot.actionError = ""
                        }
                    }
                }
            }

            // Unit Status & Quick Actions Card
            PrefGroup {
                title: pageRoot.activeLogDisplayName.length > 0 ? pageRoot.activeLogDisplayName : "Service"
                inlineDescription: true
                description: pageRoot.activeLogUnit

                PrefRow {
                    id: logSvcRow
                    readonly property var svc: pageRoot.activeLogService
                    readonly property bool isBusy: pageRoot.busyUnit === pageRoot.activeLogUnit
                    readonly property bool isSelf: pageRoot.activeLogUnit === "quickshell.service"
                    readonly property string stGroup: logSvcRow.svc ? logSvcRow.svc.stateGroup : "Unknown"
                    readonly property color stColor: {
                        if (logSvcRow.stGroup === "Failed") return Theme.red;
                        if (logSvcRow.stGroup === "Active") return Theme.green;
                        return Theme.subtext0;
                    }

                    stackOnCompact: true
                    icon: "󰒋"
                    iconColor: logSvcRow.stColor
                    title: logSvcRow.stGroup
                    subtitle: logSvcRow.svc ? logSvcRow.svc.subtitle : "User systemd unit"

                    Rectangle {
                        visible: logSvcRow.isSelf
                        implicitWidth: selfShellLbl.implicitWidth + 12
                        implicitHeight: 22
                        radius: Theme.radiusPill
                        color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)
                        border.width: 0
                        border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45)

                        Text {
                            id: selfShellLbl
                            anchors.centerIn: parent
                            text: "Shell"
                            font.family: Theme.fontFamilySans
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: Font.DemiBold
                            color: Theme.accent
                        }
                    }

                    ActionPill {
                        visible: logSvcRow.stGroup !== "Active" && pageRoot.activeLogUnit.length > 0
                        text: (logSvcRow.isBusy && pageRoot.busyAction === "start") ? "Starting..." : "Start"
                        activeEnabled: !logSvcRow.isBusy && !actionProc.running
                        onClicked: pageRoot.runServiceAction(pageRoot.activeLogUnit, "start")
                    }

                    ActionPill {
                        visible: (logSvcRow.stGroup === "Active" || logSvcRow.stGroup === "Failed") && pageRoot.activeLogUnit.length > 0
                        text: (logSvcRow.isBusy && pageRoot.busyAction === "restart") ? "Restarting..." : "Restart"
                        activeEnabled: !logSvcRow.isBusy && !actionProc.running
                        onClicked: pageRoot.runServiceAction(pageRoot.activeLogUnit, "restart")
                    }

                    ActionPill {
                        visible: logSvcRow.stGroup === "Active" && !logSvcRow.isSelf && pageRoot.activeLogUnit.length > 0
                        text: (logSvcRow.isBusy && pageRoot.busyAction === "stop") ? "Stopping..." : "Stop"
                        danger: true
                        activeEnabled: !logSvcRow.isBusy && !actionProc.running
                        onClicked: pageRoot.runServiceAction(pageRoot.activeLogUnit, "stop")
                    }
                }
            }

            // Full-Pane Monospace Journal Output Card
            PrefGroup {
                title: "Journal Output"
                inlineDescription: true
                description: "journalctl --user -u " + pageRoot.activeLogUnit + " -n " + pageRoot.logLineCount

                headerAction: [
                    Row {
                        spacing: 4

                        Repeater {
                            model: pageRoot.logLineOptions

                            delegate: ActionPill {
                                id: lineOptPill
                                required property int modelData
                                text: String(lineOptPill.modelData)
                                highlighted: pageRoot.logLineCount === lineOptPill.modelData
                                activeEnabled: !pageRoot.logLoading
                                onClicked: pageRoot.fetchLogs(pageRoot.activeLogUnit, lineOptPill.modelData)
                            }
                        }
                    },
                    ActionPill {
                        text: pageRoot.logLoading ? "Loading..." : "󰑐 Refresh"
                        activeEnabled: !pageRoot.logLoading && pageRoot.activeLogUnit.length > 0
                        onClicked: pageRoot.fetchLogs(pageRoot.activeLogUnit, pageRoot.logLineCount)
                    },
                    ActionPill {
                        visible: pageRoot.hasWlCopy
                        text: pageRoot.logsCopied ? "󰄬 Copied" : "󰆏 Copy Logs"
                        highlighted: pageRoot.logsCopied
                        activeEnabled: !pageRoot.logLoading && pageRoot.logText.length > 0
                        onClicked: pageRoot.copyActiveLogs()
                    }
                ]

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: Math.max(320, pageRoot.height - 290)
                    color: Theme.crust

                    Flickable {
                        anchors.fill: parent
                        contentWidth: width
                        contentHeight: fullLogEdit.contentHeight + 24
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        TextEdit {
                            id: fullLogEdit
                            x: 14
                            y: 12
                            width: Math.max(0, parent.width - 28)
                            readOnly: true
                            selectByMouse: true
                            wrapMode: TextEdit.WrapAnywhere
                            text: pageRoot.logLoading
                                ? "Loading journal entries..."
                                : pageRoot.logText
                            color: pageRoot.logLoading ? Theme.overlay1 : Theme.subtext1
                            selectionColor: Theme.accent
                            selectedTextColor: Theme.accent
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeXs
                        }
                    }
                }
            }
        }
    }
}
