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

    // Default Apps state (xdg-mime + XDG .desktop discovery)
    property bool defaultsLoading: false
    property bool hasXdgMime: true
    property var defaultRoles: []
    property string expandedRole: ""
    property string busyRole: ""
    property string actionError: ""

    // Hoisted Process + StdioCollector sync state for defaults scan/set
    property string _defScanBuf: ""
    property bool _defScanStreamDone: false
    property bool _defScanExited: false
    property int _defScanExitCode: -1

    property string _defSetErrBuf: ""
    property bool _defSetStreamDone: false
    property bool _defSetExited: false
    property int _defSetExitCode: -1
    property string _defSetRoleLabel: ""

    // System Updates state (strictly on-demand; zero background polling)
    property bool updatesChecking: false
    property bool updatesCheckedOnce: false
    property bool hasCheckupdates: false
    property string aurHelper: ""
    property string terminalBin: ""
    property int officialCount: 0
    property int aurCount: 0
    property var pendingPackages: []
    property bool packagesExpanded: false
    property string updatesError: ""

    // Hoisted Process + StdioCollector sync state for updates check
    property string _updBuf: ""
    property bool _updStreamDone: false
    property bool _updExited: false
    property int _updExitCode: -1

    readonly property int totalUpdates: pageRoot.officialCount + pageRoot.aurCount
    readonly property int visiblePackageLimit: 25
    readonly property var visiblePendingPackages: pageRoot.pendingPackages.slice(0, pageRoot.visiblePackageLimit)

    readonly property bool isTwoCol: pageRoot.width >= 940
    readonly property int sidePad: pageRoot.width < 680 ? 16 : (pageRoot.width >= 1060 ? 32 : 24)

    contentWidth: width
    contentHeight: contentCol.implicitHeight + pageRoot.sidePad * 2
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Component.onCompleted: pageRoot.refreshDefaults()

    function refreshDefaults(): void {
        if (defaultsScanProc.running)
            return;
        pageRoot.defaultsLoading = true;
        pageRoot._defScanBuf = "";
        pageRoot._defScanStreamDone = false;
        pageRoot._defScanExited = false;
        pageRoot._defScanExitCode = -1;

        const pyScript = [
            "import json, os, shutil, subprocess",
            "ROLES = [",
            "    {'id': 'web', 'label': 'Web Browser', 'icon': '󰖟', 'mimes': ['x-scheme-handler/http', 'x-scheme-handler/https', 'text/html']},",
            "    {'id': 'files', 'label': 'File Manager', 'icon': '󰉋', 'mimes': ['inode/directory']},",
            "    {'id': 'pdf', 'label': 'PDF Viewer', 'icon': '󰈦', 'mimes': ['application/pdf']},",
            "    {'id': 'image', 'label': 'Image Viewer', 'icon': '󰋩', 'mimes': ['image/png', 'image/jpeg', 'image/webp']},",
            "    {'id': 'video', 'label': 'Video Player', 'icon': '󰕧', 'mimes': ['video/mp4', 'video/x-matroska', 'video/webm']},",
            "    {'id': 'editor', 'label': 'Text Editor', 'icon': '󰷈', 'mimes': ['text/plain']},",
            "]",
            "xdg_mime = shutil.which('xdg-mime')",
            "home = os.path.expanduser('~')",
            "data_home = os.environ.get('XDG_DATA_HOME', '').strip() or os.path.join(home, '.local', 'share')",
            "data_dirs = [d for d in os.environ.get('XDG_DATA_DIRS', '').split(':') if d.strip()]",
            "fallback_share = os.path.join(os.sep, 'usr', 'share')",
            "if fallback_share not in data_dirs:",
            "    data_dirs.append(fallback_share)",
            "app_dirs = [os.path.join(data_home, 'applications')] + [os.path.join(d, 'applications') for d in data_dirs]",
            "entries = {}",
            "for adir in app_dirs:",
            "    if not os.path.isdir(adir):",
            "        continue",
            "    try:",
            "        names = sorted(os.listdir(adir))",
            "    except OSError:",
            "        continue",
            "    for fname in names:",
            "        if not fname.endswith('.desktop') or fname in entries:",
            "            continue",
            "        fpath = os.path.join(adir, fname)",
            "        if not os.path.isfile(fpath):",
            "            continue",
            "        in_de = False",
            "        name = ''",
            "        mimes = []",
            "        hidden = False",
            "        nodisplay = False",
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
            "                    elif k == 'MimeType':",
            "                        mimes = [m.strip() for m in v.split(';') if m.strip()]",
            "                    elif k == 'Hidden' and v.lower() == 'true':",
            "                        hidden = True",
            "                    elif k == 'NoDisplay' and v.lower() == 'true':",
            "                        nodisplay = True",
            "        except OSError:",
            "            continue",
            "        entries[fname] = {",
            "            'id': fname,",
            "            'name': name or fname[:-8],",
            "            'mimes': set(mimes),",
            "            'skip': hidden or nodisplay,",
            "        }",
            "out_roles = []",
            "for r in ROLES:",
            "    primary = r['mimes'][0]",
            "    cur_id = ''",
            "    if xdg_mime:",
            "        try:",
            "            res = subprocess.run([xdg_mime, 'query', 'default', primary], capture_output=True, text=True, timeout=3)",
            "            if res.returncode == 0:",
            "                cur_id = res.stdout.strip().splitlines()[0].strip() if res.stdout.strip() else ''",
            "        except Exception:",
            "            cur_id = ''",
            "    cands = []",
            "    seen_ids = set()",
            "    for fid, info in entries.items():",
            "        if info['skip'] and fid != cur_id:",
            "            continue",
            "        if primary in info['mimes'] or fid == cur_id:",
            "            if fid not in seen_ids:",
            "                seen_ids.add(fid)",
            "                cands.append({'id': fid, 'name': info['name']})",
            "    cands.sort(key=lambda x: x['name'].lower())",
            "    cur_name = entries[cur_id]['name'] if cur_id in entries else (cur_id[:-8] if cur_id.endswith('.desktop') else cur_id)",
            "    out_roles.append({",
            "        'id': r['id'],",
            "        'label': r['label'],",
            "        'icon': r['icon'],",
            "        'mimes': r['mimes'],",
            "        'currentId': cur_id,",
            "        'currentName': cur_name or 'Not set',",
            "        'candidates': cands,",
            "    })",
            "print(json.dumps({'hasXdgMime': bool(xdg_mime), 'roles': out_roles}, ensure_ascii=False))"
        ].join("\n");

        defaultsScanProc.command = ["python3", "-c", pyScript];
        defaultsScanProc.running = true;
    }

    function _maybeFinishDefaultsScan(): void {
        if (!pageRoot._defScanStreamDone || !pageRoot._defScanExited)
            return;
        const buf = pageRoot._defScanBuf;
        const code = pageRoot._defScanExitCode;
        pageRoot._defScanBuf = "";
        pageRoot._defScanStreamDone = false;
        pageRoot._defScanExited = false;
        pageRoot._defScanExitCode = -1;
        pageRoot.defaultsLoading = false;

        if (code !== 0) {
            pageRoot.actionError = "Failed to query default applications.";
            return;
        }
        try {
            const parsed = JSON.parse((buf || "").trim());
            pageRoot.hasXdgMime = Boolean(parsed.hasXdgMime);
            pageRoot.defaultRoles = Array.isArray(parsed.roles) ? parsed.roles : [];
        } catch (e) {
            pageRoot.actionError = "Failed to parse default application list.";
        }
    }

    function applyDefaultApp(role, candidateId): void {
        if (!pageRoot.hasXdgMime || defaultsSetProc.running || !role || !candidateId)
            return;
        const mimes = (role.mimes && typeof role.mimes.length === "number") ? role.mimes : [];
        if (mimes.length === 0)
            return;
        const cmd = ["xdg-mime", "default", String(candidateId)];
        for (let i = 0; i < mimes.length; i++)
            cmd.push(String(mimes[i]));

        pageRoot.actionError = "";
        pageRoot.busyRole = role.id;
        pageRoot._defSetRoleLabel = role.label;
        pageRoot._defSetErrBuf = "";
        pageRoot._defSetStreamDone = false;
        pageRoot._defSetExited = false;
        pageRoot._defSetExitCode = -1;
        defaultsSetProc.command = cmd;
        defaultsSetProc.running = true;
    }

    function _maybeFinishDefaultsSet(): void {
        if (!pageRoot._defSetStreamDone || !pageRoot._defSetExited)
            return;
        const errText = (pageRoot._defSetErrBuf || "").trim();
        const code = pageRoot._defSetExitCode;
        const roleLabel = pageRoot._defSetRoleLabel;
        pageRoot._defSetErrBuf = "";
        pageRoot._defSetStreamDone = false;
        pageRoot._defSetExited = false;
        pageRoot._defSetExitCode = -1;
        pageRoot._defSetRoleLabel = "";
        pageRoot.busyRole = "";

        if (code !== 0) {
            const detail = errText.length > 0 ? errText.split("\n")[0] : ("exit code " + code);
            pageRoot.actionError = "Failed to update " + roleLabel + ": " + detail;
        } else {
            pageRoot.expandedRole = "";
        }
        pageRoot.refreshDefaults();
    }

    function checkUpdates(): void {
        if (updatesCheckProc.running)
            return;
        pageRoot.updatesChecking = true;
        pageRoot.updatesError = "";
        pageRoot._updBuf = "";
        pageRoot._updStreamDone = false;
        pageRoot._updExited = false;
        pageRoot._updExitCode = -1;

        updatesCheckProc.command = [
            "sh",
            "-c",
            "has_cu=0; command -v checkupdates >/dev/null 2>&1 && has_cu=1; " +
            "aur=''; " +
            "if command -v yay >/dev/null 2>&1; then aur='yay'; " +
            "elif command -v paru >/dev/null 2>&1; then aur='paru'; fi; " +
            "term=''; " +
            "if [ -n \"${TERMINAL:-}\" ] && command -v \"$TERMINAL\" >/dev/null 2>&1; then term=\"$TERMINAL\"; " +
            "elif command -v kitty >/dev/null 2>&1; then term='kitty'; " +
            "elif command -v foot >/dev/null 2>&1; then term='foot'; " +
            "elif command -v alacritty >/dev/null 2>&1; then term='alacritty'; fi; " +
            "printf 'HAS_CHECKUPDATES=%s\\nAUR_HELPER=%s\\nTERMINAL_BIN=%s\\n' \"$has_cu\" \"$aur\" \"$term\"; " +
            "echo '---SEP---'; " +
            "if [ \"$has_cu\" = '1' ]; then checkupdates 2>/dev/null || true; fi; " +
            "echo '---SEP---'; " +
            "if [ -n \"$aur\" ]; then \"$aur\" -Qua 2>/dev/null || true; fi"
        ];
        updatesCheckProc.running = true;
    }

    function _parseUpdateLines(rawBlock, sourceTag): var {
        const lines = (rawBlock || "").split("\n");
        const out = [];
        for (let i = 0; i < lines.length; i++) {
            const line = lines[i].trim();
            if (line.length === 0)
                continue;
            const m = line.match(/^(\S+)\s+(\S+)\s*->\s*(\S+)/);
            if (m) {
                out.push({
                    name: m[1],
                    oldVer: m[2],
                    newVer: m[3],
                    source: sourceTag
                });
            } else {
                const parts = line.split(/\s+/);
                if (parts.length >= 1) {
                    out.push({
                        name: parts[0],
                        oldVer: parts.length >= 2 ? parts[1] : "",
                        newVer: parts.length >= 4 ? parts[3] : "",
                        source: sourceTag
                    });
                }
            }
        }
        return out;
    }

    function _maybeFinishUpdatesCheck(): void {
        if (!pageRoot._updStreamDone || !pageRoot._updExited)
            return;
        const raw = pageRoot._updBuf;
        pageRoot._updBuf = "";
        pageRoot._updStreamDone = false;
        pageRoot._updExited = false;
        pageRoot._updExitCode = -1;
        pageRoot.updatesChecking = false;
        pageRoot.updatesCheckedOnce = true;

        const chunks = (raw || "").split("---SEP---");
        const metaLines = (chunks[0] || "").split("\n");
        let hasCu = false;
        let aur = "";
        let term = "";
        for (let i = 0; i < metaLines.length; i++) {
            const l = metaLines[i].trim();
            if (l.indexOf("HAS_CHECKUPDATES=") === 0)
                hasCu = (l.slice(17).trim() === "1");
            else if (l.indexOf("AUR_HELPER=") === 0)
                aur = l.slice(11).trim();
            else if (l.indexOf("TERMINAL_BIN=") === 0)
                term = l.slice(13).trim();
        }
        pageRoot.hasCheckupdates = hasCu;
        pageRoot.aurHelper = aur;
        pageRoot.terminalBin = term;

        const offPkgs = pageRoot._parseUpdateLines(chunks[1] || "", "Official");
        const aurPkgs = pageRoot._parseUpdateLines(chunks[2] || "", "AUR");
        pageRoot.officialCount = offPkgs.length;
        pageRoot.aurCount = aurPkgs.length;
        pageRoot.pendingPackages = offPkgs.concat(aurPkgs);
        if (pageRoot.pendingPackages.length === 0)
            pageRoot.packagesExpanded = false;
    }

    function updatesSummaryTitle(): string {
        if (pageRoot.updatesChecking)
            return "Checking repositories...";
        if (!pageRoot.updatesCheckedOnce)
            return "Update Check Ready";
        if (!pageRoot.hasCheckupdates && pageRoot.aurHelper.length === 0)
            return "Update Check Unavailable";
        if (pageRoot.totalUpdates === 0)
            return "System is up to date";
        const parts = [];
        if (pageRoot.officialCount > 0)
            parts.push(pageRoot.officialCount + " official");
        if (pageRoot.aurCount > 0)
            parts.push(pageRoot.aurCount + " AUR");
        return parts.join(" · ");
    }

    function updatesSummarySubtitle(): string {
        if (pageRoot.updatesChecking)
            return "Querying official Arch and AUR package lists";
        if (!pageRoot.updatesCheckedOnce)
            return "On-demand only · Click Check Updates to scan repositories";
        if (!pageRoot.hasCheckupdates && pageRoot.aurHelper.length === 0)
            return "Install pacman-contrib (checkupdates) to check official updates";
        if (!pageRoot.hasCheckupdates && pageRoot.aurHelper.length > 0)
            return "AUR checked via " + pageRoot.aurHelper + " · Install pacman-contrib for official repo counts";
        if (pageRoot.totalUpdates === 0)
            return pageRoot.aurHelper.length > 0
                ? ("Checked official repos and AUR (" + pageRoot.aurHelper + ")")
                : "Checked official repositories";
        return pageRoot.terminalBin.length > 0
            ? ("Ready to upgrade interactively in " + pageRoot.terminalBin)
            : "Run your package manager in a terminal to apply updates";
    }

    function launchTerminalUpgrade(): void {
        if (pageRoot.terminalBin.length === 0)
            return;
        const upgradeCmd = pageRoot.aurHelper.length > 0
            ? (pageRoot.aurHelper + " -Syu")
            : "sudo pacman -Syu";
        const shellCmd = upgradeCmd + "; printf '\\nPress Enter to close...'; read -r _";
        Quickshell.execDetached([pageRoot.terminalBin, "-e", "sh", "-c", shellCmd]);
    }

    Process {
        id: defaultsScanProc
        stdout: StdioCollector {
            id: defScanOut
            onStreamFinished: {
                pageRoot._defScanBuf = defScanOut.text;
                pageRoot._defScanStreamDone = true;
                pageRoot._maybeFinishDefaultsScan();
            }
        }
        onExited: function(exitCode) {
            pageRoot._defScanExitCode = exitCode;
            pageRoot._defScanExited = true;
            pageRoot._maybeFinishDefaultsScan();
        }
    }

    Process {
        id: defaultsSetProc
        stderr: StdioCollector {
            id: defSetErr
            onStreamFinished: {
                pageRoot._defSetErrBuf = defSetErr.text;
                pageRoot._defSetStreamDone = true;
                pageRoot._maybeFinishDefaultsSet();
            }
        }
        onExited: function(exitCode) {
            pageRoot._defSetExitCode = exitCode;
            pageRoot._defSetExited = true;
            pageRoot._maybeFinishDefaultsSet();
        }
    }

    Process {
        id: updatesCheckProc
        stdout: StdioCollector {
            id: updOut
            onStreamFinished: {
                pageRoot._updBuf = updOut.text;
                pageRoot._updStreamDone = true;
                pageRoot._maybeFinishUpdatesCheck();
            }
        }
        onExited: function(exitCode) {
            pageRoot._updExitCode = exitCode;
            pageRoot._updExited = true;
            pageRoot._maybeFinishUpdatesCheck();
        }
    }

    ColumnLayout {
        id: contentCol
        width: Math.min(pageRoot.width - pageRoot.sidePad * 2, pageRoot.isTwoCol ? 1160 : 720)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: pageRoot.sidePad
        spacing: 20

        // Inline Error Banner
        Rectangle {
            visible: pageRoot.actionError.length > 0 || pageRoot.updatesError.length > 0
            Layout.fillWidth: true
            implicitHeight: errRow.implicitHeight + 18
            radius: Theme.radiusMd
            color: Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.14)
            border.width: Theme.borderWidth
            border.color: Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.55)

            RowLayout {
                id: errRow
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
                    text: pageRoot.actionError.length > 0 ? pageRoot.actionError : pageRoot.updatesError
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
                        onClicked: {
                            pageRoot.actionError = "";
                            pageRoot.updatesError = "";
                        }
                    }
                }
            }
        }

        GridLayout {
            Layout.fillWidth: true
            columns: pageRoot.isTwoCol ? 2 : 1
            columnSpacing: 24
            rowSpacing: 20

            // Left Column: Default Apps (xdg-mime)
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

                PrefGroup {
                    title: "Default Apps"
                    description: pageRoot.hasXdgMime
                        ? "Manage default desktop handlers via xdg-mime."
                        : "xdg-mime not found in PATH; default app editing is unavailable."

                    headerAction: [
                        Rectangle {
                            implicitWidth: defRefLbl.implicitWidth + 18
                            implicitHeight: 26
                            radius: 8
                            opacity: pageRoot.defaultsLoading ? 0.6 : 1.0
                            scale: defRefMouse.pressed ? Theme.pressScale : 1.0
                            color: defRefMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated
                            border.width: Theme.borderWidth
                            border.color: defRefMouse.containsMouse ? Theme.accent : Theme.glassBorder

                            Behavior on scale { Anim { kind: "spatialFast" } }
                            Behavior on color { CAnim { kind: "effectsFast" } }
                            Behavior on border.color { CAnim { kind: "effectsFast" } }

                            Text {
                                id: defRefLbl
                                anchors.centerIn: parent
                                text: "󰑐 Refresh"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.subtext1
                            }

                            MouseArea {
                                id: defRefMouse
                                anchors.fill: parent
                                enabled: !pageRoot.defaultsLoading
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: pageRoot.refreshDefaults()
                            }
                        }
                    ]

                    PrefRow {
                        visible: pageRoot.defaultsLoading && pageRoot.defaultRoles.length === 0
                        icon: "󰀻"
                        iconColor: Theme.subtext0
                        title: "Discovering installed default handlers..."
                        titleColor: Theme.subtext0
                    }

                    Repeater {
                        model: pageRoot.defaultRoles

                        delegate: ColumnLayout {
                            id: roleDelegate
                            required property var modelData
                            required property int index
                            readonly property bool isExpanded: pageRoot.expandedRole === roleDelegate.modelData.id
                            readonly property bool isBusy: pageRoot.busyRole === roleDelegate.modelData.id
                            readonly property var cands: (roleDelegate.modelData.candidates && typeof roleDelegate.modelData.candidates.length === "number")
                                ? roleDelegate.modelData.candidates
                                : []

                            Layout.fillWidth: true
                            spacing: 0

                            PrefRow {
                                showDivider: roleDelegate.index > 0
                                stackOnCompact: true
                                icon: roleDelegate.modelData.icon
                                iconColor: Theme.accent
                                title: roleDelegate.modelData.label
                                subtitle: roleDelegate.isBusy
                                    ? "Updating default..."
                                    : roleDelegate.modelData.currentName

                                Rectangle {
                                    visible: pageRoot.hasXdgMime && roleDelegate.cands.length > 0
                                    implicitWidth: changeRow.implicitWidth + 16
                                    implicitHeight: 28
                                    radius: 8
                                    opacity: roleDelegate.isBusy ? 0.6 : 1.0
                                    scale: changeMouse.pressed ? Theme.pressScale : 1.0
                                    color: roleDelegate.isExpanded
                                        ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.18)
                                        : (changeMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated)
                                    border.width: Theme.borderWidth
                                    border.color: (roleDelegate.isExpanded || changeMouse.containsMouse)
                                        ? Theme.accent
                                        : Theme.glassBorder

                                    Behavior on scale { Anim { kind: "spatialFast" } }
                                    Behavior on color { CAnim { kind: "effectsFast" } }
                                    Behavior on border.color { CAnim { kind: "effectsFast" } }

                                    Row {
                                        id: changeRow
                                        anchors.centerIn: parent
                                        spacing: 5

                                        Text {
                                            text: "Change"
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: Theme.fontSizeXs
                                            font.weight: Font.Medium
                                            color: roleDelegate.isExpanded ? Theme.accent : Theme.subtext1
                                        }

                                        Text {
                                            text: roleDelegate.isExpanded ? "▴" : "▾"
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: Theme.fontSizeXs
                                            color: roleDelegate.isExpanded ? Theme.accent : Theme.subtext0
                                        }
                                    }

                                    MouseArea {
                                        id: changeMouse
                                        anchors.fill: parent
                                        enabled: !roleDelegate.isBusy && !defaultsSetProc.running
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            pageRoot.expandedRole = roleDelegate.isExpanded
                                                ? ""
                                                : roleDelegate.modelData.id;
                                        }
                                    }
                                }
                            }

                            // Inline expandable handler chooser drawer (flat 1.5-level)
                            Rectangle {
                                visible: roleDelegate.isExpanded
                                Layout.fillWidth: true
                                implicitHeight: candCol.implicitHeight + 16
                                color: Theme.surfaceElevated

                                Rectangle {
                                    anchors.top: parent.top
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    height: 1
                                    color: Theme.glassBorder
                                }

                                ColumnLayout {
                                    id: candCol
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.leftMargin: 16
                                    anchors.rightMargin: 16
                                    anchors.topMargin: 8
                                    spacing: 4

                                    Repeater {
                                        model: roleDelegate.cands

                                        delegate: Rectangle {
                                            id: candItem
                                            required property var modelData
                                            readonly property bool isCurrent: candItem.modelData.id === roleDelegate.modelData.currentId

                                            Layout.fillWidth: true
                                            implicitHeight: 34
                                            radius: Theme.radiusSm
                                            scale: candMouse.pressed ? Theme.pressScale : 1.0
                                            color: candItem.isCurrent
                                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)
                                                : (candMouse.containsMouse ? Theme.surfaceHover : "transparent")
                                            border.width: Theme.borderWidth
                                            border.color: candItem.isCurrent
                                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.50)
                                                : "transparent"

                                            Behavior on scale { Anim { kind: "spatialFast" } }
                                            Behavior on color { CAnim { kind: "effectsFast" } }

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 10
                                                anchors.rightMargin: 10
                                                spacing: 8

                                                Text {
                                                    Layout.fillWidth: true
                                                    elide: Text.ElideRight
                                                    text: candItem.modelData.name
                                                    font.family: Theme.fontFamilySans
                                                    font.pixelSize: Theme.fontSizeSm
                                                    font.weight: candItem.isCurrent ? Font.DemiBold : Font.Normal
                                                    color: candItem.isCurrent ? Theme.accent : Theme.text
                                                }

                                                Text {
                                                    visible: candItem.isCurrent
                                                    text: "󰄬 Default"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fontSizeXs
                                                    color: Theme.accent
                                                }
                                            }

                                            MouseArea {
                                                id: candMouse
                                                anchors.fill: parent
                                                enabled: !candItem.isCurrent && !defaultsSetProc.running
                                                hoverEnabled: true
                                                cursorShape: candItem.isCurrent ? Qt.ArrowCursor : Qt.PointingHandCursor
                                                onClicked: pageRoot.applyDefaultApp(roleDelegate.modelData, candItem.modelData.id)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            } // end Left Column

            // Right Column: System Updates (On-Demand Only)
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

                PrefGroup {
                    title: "System Updates"
                    description: "On-demand Arch and AUR package update check (zero background polling)."

                    headerAction: [
                        Rectangle {
                            implicitWidth: chkBtnLbl.implicitWidth + 18
                            implicitHeight: 26
                            radius: 8
                            opacity: pageRoot.updatesChecking ? 0.6 : 1.0
                            scale: chkBtnMouse.pressed ? Theme.pressScale : 1.0
                            color: chkBtnMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated
                            border.width: Theme.borderWidth
                            border.color: chkBtnMouse.containsMouse ? Theme.accent : Theme.glassBorder

                            Behavior on scale { Anim { kind: "spatialFast" } }
                            Behavior on color { CAnim { kind: "effectsFast" } }
                            Behavior on border.color { CAnim { kind: "effectsFast" } }

                            Text {
                                id: chkBtnLbl
                                anchors.centerIn: parent
                                text: pageRoot.updatesChecking ? "Checking..." : "󰑐 Check Updates"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.subtext1
                            }

                            MouseArea {
                                id: chkBtnMouse
                                anchors.fill: parent
                                enabled: !pageRoot.updatesChecking
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: pageRoot.checkUpdates()
                            }
                        }
                    ]

                    PrefRow {
                        stackOnCompact: true
                        icon: {
                            if (!pageRoot.updatesCheckedOnce)
                                return "󰏗";
                            if (pageRoot.totalUpdates > 0)
                                return "󰚰";
                            return "󰄬";
                        }
                        iconColor: {
                            if (!pageRoot.updatesCheckedOnce)
                                return Theme.accent;
                            if (pageRoot.totalUpdates > 0)
                                return Theme.yellow;
                            return Theme.green;
                        }
                        title: pageRoot.updatesSummaryTitle()
                        subtitle: pageRoot.updatesSummarySubtitle()

                        Rectangle {
                            visible: !pageRoot.updatesCheckedOnce || pageRoot.totalUpdates === 0
                            implicitWidth: checkRowLbl.implicitWidth + 18
                            implicitHeight: 28
                            radius: Theme.radiusSm
                            opacity: pageRoot.updatesChecking ? 0.6 : 1.0
                            scale: checkRowMouse.pressed ? Theme.pressScale : 1.0
                            color: checkRowMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated
                            border.width: Theme.borderWidth
                            border.color: checkRowMouse.containsMouse ? Theme.accent : Theme.glassBorder

                            Behavior on scale { Anim { kind: "spatialFast" } }
                            Behavior on color { CAnim { kind: "effectsFast" } }

                            Text {
                                id: checkRowLbl
                                anchors.centerIn: parent
                                text: pageRoot.updatesChecking ? "Checking..." : "Check Updates"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Font.Medium
                                color: Theme.text
                            }

                            MouseArea {
                                id: checkRowMouse
                                anchors.fill: parent
                                enabled: !pageRoot.updatesChecking
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: pageRoot.checkUpdates()
                            }
                        }

                        Rectangle {
                            visible: pageRoot.totalUpdates > 0 && pageRoot.terminalBin.length > 0
                            implicitWidth: upgLbl.implicitWidth + 18
                            implicitHeight: 28
                            radius: Theme.radiusSm
                            scale: upgMouse.pressed ? Theme.pressScale : 1.0
                            color: upgMouse.containsMouse ? Theme.accentActive : Theme.accent

                            Behavior on scale { Anim { kind: "spatialFast" } }
                            Behavior on color { CAnim { kind: "effectsFast" } }

                            Text {
                                id: upgLbl
                                anchors.centerIn: parent
                                text: "󰆍 Upgrade in Terminal"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Font.DemiBold
                                color: Theme.accentForeground
                            }

                            MouseArea {
                                id: upgMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: pageRoot.launchTerminalUpgrade()
                            }
                        }
                    }

                    // Expandable Pending Packages Drawer Toggle
                    PrefRow {
                        visible: pageRoot.totalUpdates > 0
                        showDivider: true
                        clickable: true
                        showChevron: false
                        icon: "󰏖"
                        iconColor: Theme.subtext1
                        title: "Pending Packages (" + pageRoot.totalUpdates + ")"
                        subtitle: pageRoot.packagesExpanded
                            ? "Showing up to " + pageRoot.visiblePackageLimit + " queued updates"
                            : "Click to inspect pending package versions"
                        onClicked: pageRoot.packagesExpanded = !pageRoot.packagesExpanded

                        Text {
                            text: pageRoot.packagesExpanded ? "▴" : "▾"
                            font.family: Theme.fontFamilySans
                            font.pixelSize: Theme.fontSizeSm
                            color: Theme.subtext0
                        }
                    }

                    // Inline Pending Packages Drawer (max 25 rows)
                    Rectangle {
                        visible: pageRoot.totalUpdates > 0 && pageRoot.packagesExpanded
                        Layout.fillWidth: true
                        implicitHeight: pkgListCol.implicitHeight + 16
                        color: Theme.surfaceElevated

                        Rectangle {
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 1
                            color: Theme.glassBorder
                        }

                        ColumnLayout {
                            id: pkgListCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            anchors.topMargin: 8
                            spacing: 6

                            Repeater {
                                model: pageRoot.visiblePendingPackages

                                delegate: RowLayout {
                                    id: pkgRow
                                    required property var modelData

                                    Layout.fillWidth: true
                                    spacing: 8

                                    Text {
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        text: pkgRow.modelData.name
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeXs
                                        font.weight: Font.Medium
                                        color: Theme.text
                                    }

                                    Text {
                                        elide: Text.ElideMiddle
                                        Layout.maximumWidth: 180
                                        text: pkgRow.modelData.oldVer + " → " + pkgRow.modelData.newVer
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeXs
                                        color: Theme.subtext0
                                    }

                                    Rectangle {
                                        id: srcTagPill
                                        readonly property bool isAur: pkgRow.modelData.source === "AUR"
                                        readonly property color tagColor: srcTagPill.isAur ? Theme.mauve : Theme.accent
                                        implicitWidth: srcTagLbl.implicitWidth + 10
                                        implicitHeight: 18
                                        radius: Theme.radiusPill
                                        color: Qt.rgba(srcTagPill.tagColor.r, srcTagPill.tagColor.g, srcTagPill.tagColor.b, 0.14)

                                        Text {
                                            id: srcTagLbl
                                            anchors.centerIn: parent
                                            text: pkgRow.modelData.source
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: 10
                                            font.weight: Font.DemiBold
                                            color: srcTagPill.tagColor
                                        }
                                    }
                                }
                            }

                            Text {
                                visible: pageRoot.pendingPackages.length > pageRoot.visiblePackageLimit
                                Layout.topMargin: 4
                                text: "… and " + (pageRoot.pendingPackages.length - pageRoot.visiblePackageLimit) + " more packages"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.subtext0
                            }
                        }
                    }
                }
            } // end Right Column
        } // end Adaptive GridLayout
    }
}
