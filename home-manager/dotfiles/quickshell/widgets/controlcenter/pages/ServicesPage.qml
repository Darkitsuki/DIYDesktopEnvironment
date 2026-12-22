pragma ComponentBehavior: Bound

import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import "../.."
import "../../.."
import "../components"

Flickable {
    id: pageRoot

    required property var closeWindow

    property bool unitsLoading: false
    property bool unitFilesLoading: false
    readonly property bool loading: pageRoot.unitsLoading || pageRoot.unitFilesLoading
    property string loadError: ""
    property string actionError: ""
    property string busyUnit: ""
    property string busyAction: ""
    property string searchQuery: ""
    property string activeFilter: "All"
    property bool showAllInactive: false
    readonly property int collapsedInactiveLimit: 5

    property var rawUnits: []
    property var unitFileStates: ({})
    property var allServices: []

    property string logUnit: ""
    property string logText: ""
    property bool logLoading: false
    property string pendingLogUnit: ""

    readonly property var filterOptions: ["All", "Active", "Failed", "Inactive"]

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

    Component.onCompleted: pageRoot.refreshServices()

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

            const shortName = unit.replace(/\.service$/, "");
            const active = String(entry.active || "").trim();
            const sub = String(entry.sub || "").trim();
            const description = String(entry.description || "").trim();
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

    function fetchLogs(unit): void {
        if (!unit)
            return;
        pageRoot.logUnit = unit;
        pageRoot.pendingLogUnit = unit;
        pageRoot.logText = "";
        pageRoot.logLoading = true;
        if (logsProc.running)
            logsProc.running = false;
        logsProc.command = ["journalctl", "--user", "-u", unit, "-n", "30", "--no-pager", "--output=short-iso"];
        logsProc.running = true;
    }

    function toggleLogs(unit): void {
        if (pageRoot.logUnit === unit) {
            pageRoot.closeLogs();
            return;
        }
        pageRoot.fetchLogs(unit);
    }

    function closeLogs(): void {
        if (logsProc.running)
            logsProc.running = false;
        pageRoot.logUnit = "";
        pageRoot.pendingLogUnit = "";
        pageRoot.logText = "";
        pageRoot.logLoading = false;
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
        radius: Theme.radiusSm
        opacity: pillRoot.activeEnabled ? 1.0 : 0.45
        scale: (pillRoot.activeEnabled && pillMouse.pressed) ? Theme.pressScale : 1.0
        color: {
            if (pillRoot.highlighted)
                return Qt.rgba(pillRoot.accentColor.r, pillRoot.accentColor.g, pillRoot.accentColor.b, 0.18);
            if (pillRoot.activeEnabled && pillMouse.containsMouse) {
                return pillRoot.danger
                    ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.18)
                    : Theme.surfaceHover;
            }
            return Theme.surfaceElevated;
        }
        border.width: Theme.borderWidth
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
                if (pillRoot.danger && pillRoot.activeEnabled && pillMouse.containsMouse)
                    return Theme.red;
                return Theme.subtext1;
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
                border.width: Theme.borderWidth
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
                    ? Theme.surfaceElevated
                    : Qt.rgba(entryRoot.statusColor.r, entryRoot.statusColor.g, entryRoot.statusColor.b, 0.14)
                border.width: Theme.borderWidth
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
                text: "Logs"
                highlighted: entryRoot.logsOpen
                onClicked: pageRoot.toggleLogs(entryRoot.svc.unit)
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

        // Collapsible inline journal viewer directly beneath the selected row
        Item {
            visible: entryRoot.logsOpen
            Layout.fillWidth: true
            implicitHeight: entryRoot.logsOpen ? (logCard.implicitHeight + 16) : 0

            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: Theme.glassBorder
            }

            Rectangle {
                id: logCard
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                anchors.topMargin: 8
                implicitHeight: logInner.implicitHeight
                radius: Theme.radiusSm
                color: Theme.crust
                border.width: Theme.borderWidth
                border.color: Theme.glassBorder

                ColumnLayout {
                    id: logInner
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    spacing: 0

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 10
                        Layout.rightMargin: 8
                        Layout.topMargin: 6
                        Layout.bottomMargin: 6
                        spacing: Theme.spaceSm

                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: "Journal · " + entryRoot.svc.shortName + " (last 30 lines)"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: Font.DemiBold
                            color: Theme.subtext1
                        }

                        ActionPill {
                            text: pageRoot.logLoading ? "Loading..." : "Refresh"
                            activeEnabled: !pageRoot.logLoading
                            onClicked: pageRoot.fetchLogs(entryRoot.svc.unit)
                        }

                        ActionPill {
                            text: "Close"
                            onClicked: pageRoot.closeLogs()
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 1
                        color: Theme.glassBorder
                    }

                    Flickable {
                        Layout.fillWidth: true
                        implicitHeight: Math.min(240, Math.max(72, logEdit.contentHeight + 16))
                        contentWidth: width
                        contentHeight: logEdit.contentHeight + 16
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        TextEdit {
                            id: logEdit
                            x: 10
                            y: 8
                            width: Math.max(0, parent.width - 20)
                            readOnly: true
                            selectByMouse: true
                            wrapMode: TextEdit.WrapAnywhere
                            text: pageRoot.logLoading
                                ? "Loading journal entries..."
                                : pageRoot.logText
                            color: pageRoot.logLoading ? Theme.overlay1 : Theme.subtext1
                            selectionColor: Theme.accent
                            selectedTextColor: Theme.accentForeground
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeXs
                        }
                    }
                }
            }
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
            if (pageRoot.logUnit.length > 0 && pageRoot.logUnit === doneUnit)
                pageRoot.fetchLogs(doneUnit);
        }
    }

    Process {
        id: logsProc

        stdout: StdioCollector {
            id: logsOut
            onStreamFinished: {
                if (pageRoot.logUnit !== pageRoot.pendingLogUnit)
                    return;
                const cleaned = (logsOut.text || "").trim();
                pageRoot.logText = cleaned.length > 0 ? cleaned : "No recent journal entries.";
            }
        }

        onExited: pageRoot.logLoading = false
    }

    ColumnLayout {
        id: contentCol
        width: Math.min(pageRoot.width - pageRoot.sidePad * 2, pageRoot.width >= 940 ? 860 : 720)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: pageRoot.sidePad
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
                    border.width: Theme.borderWidth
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
                    color: Theme.surfaceTranslucent
                    border.width: Theme.borderWidth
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
                    radius: Theme.radiusMd
                    opacity: pageRoot.loading ? 0.6 : 1.0
                    scale: refreshMouse.pressed ? Theme.pressScale : 1.0
                    color: refreshMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated
                    border.width: Theme.borderWidth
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
                        color: Theme.subtext1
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
                            : (filterMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated)
                        border.width: Theme.borderWidth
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
                            color: (filterPill.active || filterPill.isFailedHighlight) ? filterPill.pillAccent : Theme.subtext1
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
            border.width: Theme.borderWidth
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
        // Empty / Error State
        // ---------------------------------------------------------------------
        PrefGroup {
            visible: !pageRoot.loading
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
    }
}
