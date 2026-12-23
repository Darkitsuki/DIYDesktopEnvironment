pragma ComponentBehavior: Bound

import Quickshell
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

    // 2-level navigation properties (wired dynamically by ControlCenterWindow)
    property string activeSubPage: ""
    property var activeSubPageContext: ({})
    property var openSubPage: null
    property var closeSubPage: null

    property string armedAction: ""

    // Screen Lock & Idle (hypridle.service + hypridle.conf, on-demand only)
    readonly property string hypridleConfPath: {
        const xdg = (Quickshell.env("XDG_CONFIG_HOME") || "").trim();
        if (xdg.length > 0)
            return xdg + "/hypr/hypridle.conf";
        const home = (Quickshell.env("HOME") || "").trim();
        return home.length > 0 ? (home + "/.config/hypr/hypridle.conf") : "";
    }

    property bool hypridleActive: false
    property bool idleStatusLoading: false
    property bool idleToggleBusy: false
    property bool idleConfLoaded: false
    property bool idleSaving: false
    property bool idleSaved: false
    property string idleError: ""

    property bool hasDimListener: false
    property bool hasLockListener: false
    property bool hasDpmsListener: false
    property bool hasSuspendListener: false
    property int savedDimSec: 150
    property int savedLockSec: 300
    property int dpmsSec: 0
    property int suspendSec: 0
    property int dimSec: 150
    property int lockSec: 300

    // Hoisted Process + StdioCollector sync state for hypridle checks/actions
    property string _idleStatusBuf: ""
    property bool _idleStatusStreamDone: false
    property bool _idleStatusExited: false
    property int _idleStatusExitCode: -1
    property string _idleToggleAction: ""
    property string _idleToggleErrBuf: ""
    property bool _idleToggleStreamDone: false
    property bool _idleToggleExited: false
    property int _idleToggleExitCode: -1
    property string _idleSaveErrBuf: ""
    property bool _idleSaveStreamDone: false
    property bool _idleSaveExited: false
    property int _idleSaveExitCode: -1
    property string _idleRestartErrBuf: ""
    property bool _idleRestartStreamDone: false
    property bool _idleRestartExited: false
    property int _idleRestartExitCode: -1

    readonly property bool idleRangeInvalid: pageRoot.hasDimListener
        && pageRoot.hasLockListener
        && pageRoot.dimSec >= pageRoot.lockSec

    readonly property bool hasPendingIdleChanges: pageRoot.idleConfLoaded && (
        (pageRoot.hasDimListener && pageRoot.dimSec !== pageRoot.savedDimSec)
        || (pageRoot.hasLockListener && pageRoot.lockSec !== pageRoot.savedLockSec)
    )

    readonly property bool isTwoCol: pageRoot.width >= 940
    readonly property int sidePad: pageRoot.width < 680 ? 16 : (pageRoot.width >= 1060 ? 32 : 24)

    contentWidth: width
    contentHeight: contentCol.implicitHeight + pageRoot.sidePad * 2
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Component.onCompleted: {
        PowerThermalService.active = true;
        pageRoot.refreshIdleState();
    }
    Component.onDestruction: PowerThermalService.active = false

    onActiveSubPageChanged: {
        if (pageRoot.activeSubPage === "power-idle")
            pageRoot.refreshIdleState();
    }

    function openIdleSubPage(): void {
        if (typeof pageRoot.openSubPage === "function")
            pageRoot.openSubPage("power-idle", "Screen Lock & Idle", {});
    }

    function idleSummarySubtitle(): string {
        if (pageRoot.idleStatusLoading && !pageRoot.idleConfLoaded)
            return "Checking hypridle status...";
        const parts = [pageRoot.hypridleActive ? "Active" : "Disabled"];
        if (pageRoot.hasDimListener)
            parts.push("Dim " + pageRoot.formatDuration(pageRoot.savedDimSec));
        if (pageRoot.hasLockListener)
            parts.push("Lock " + pageRoot.formatDuration(pageRoot.savedLockSec));
        if (pageRoot.hasDpmsListener)
            parts.push("DPMS " + pageRoot.formatDuration(pageRoot.dpmsSec));
        if (pageRoot.hasSuspendListener)
            parts.push("Suspend " + pageRoot.formatDuration(pageRoot.suspendSec));
        return parts.join(" · ");
    }

    Timer {
        id: confirmResetTimer
        interval: 4000
        repeat: false
        onTriggered: pageRoot.armedAction = ""
    }

    Timer {
        id: savedResetTimer
        interval: 2000
        repeat: false
        onTriggered: pageRoot.idleSaved = false
    }

    function formatDuration(sec): string {
        const total = Math.max(0, Math.round(Number(sec) || 0));
        const mins = Math.floor(total / 60);
        const rem = total % 60;
        if (mins === 0)
            return rem + "s";
        if (rem === 0)
            return mins + "m";
        return mins + "m " + rem + "s";
    }

    function refreshIdleState(): void {
        if (!idleStatusProc.running) {
            pageRoot.idleStatusLoading = true;
            pageRoot._idleStatusBuf = "";
            pageRoot._idleStatusStreamDone = false;
            pageRoot._idleStatusExited = false;
            pageRoot._idleStatusExitCode = -1;
            idleStatusProc.running = true;
        }
        if (pageRoot.hypridleConfPath.length > 0 && !idleConfReadProc.running) {
            idleConfReadProc.command = ["cat", pageRoot.hypridleConfPath];
            idleConfReadProc.running = true;
        }
    }

    function _maybeFinishIdleStatus(): void {
        if (!pageRoot._idleStatusStreamDone || !pageRoot._idleStatusExited)
            return;
        const txt = (pageRoot._idleStatusBuf || "").trim();
        const code = pageRoot._idleStatusExitCode;
        pageRoot._idleStatusBuf = "";
        pageRoot._idleStatusStreamDone = false;
        pageRoot._idleStatusExited = false;
        pageRoot._idleStatusExitCode = -1;
        pageRoot.idleStatusLoading = false;
        pageRoot.hypridleActive = (code === 0 && txt === "active");
    }

    function parseHypridleConf(rawText): void {
        const lines = (rawText || "").split("\n");
        let inListener = false;
        let curTimeout = -1;
        let curOnTimeout = "";
        let foundDim = false;
        let foundLock = false;
        let foundDpms = false;
        let foundSuspend = false;
        let dimVal = pageRoot.savedDimSec;
        let lockVal = pageRoot.savedLockSec;
        let dpmsVal = 0;
        let suspendVal = 0;

        for (let i = 0; i < lines.length; i++) {
            const stripped = lines[i].trim();
            if (stripped.length === 0 || stripped.indexOf("#") === 0)
                continue;

            if (!inListener && /^listener\s*\{/.test(stripped)) {
                inListener = true;
                curTimeout = -1;
                curOnTimeout = "";
                continue;
            }

            if (inListener) {
                if (stripped === "}") {
                    const cmd = curOnTimeout.toLowerCase();
                    if (curTimeout > 0) {
                        if (!foundDim && (cmd.indexOf("brightnessctl") !== -1 || cmd.indexOf("dim") !== -1) && cmd.indexOf("dpms") === -1) {
                            foundDim = true;
                            dimVal = curTimeout;
                        } else if (!foundLock && (cmd.indexOf("lock-session") !== -1 || cmd.indexOf("hyprlock") !== -1)) {
                            foundLock = true;
                            lockVal = curTimeout;
                        } else if (!foundDpms && cmd.indexOf("dpms") !== -1) {
                            foundDpms = true;
                            dpmsVal = curTimeout;
                        } else if (!foundSuspend && cmd.indexOf("suspend") !== -1) {
                            foundSuspend = true;
                            suspendVal = curTimeout;
                        }
                    }
                    inListener = false;
                    continue;
                }

                const tMatch = stripped.match(/^timeout\s*=\s*(\d+)/);
                if (tMatch) {
                    curTimeout = parseInt(tMatch[1], 10);
                    continue;
                }

                const cMatch = stripped.match(/^on-timeout\s*=\s*(.+)$/);
                if (cMatch)
                    curOnTimeout = cMatch[1].trim();
            }
        }

        pageRoot.hasDimListener = foundDim;
        pageRoot.hasLockListener = foundLock;
        pageRoot.hasDpmsListener = foundDpms;
        pageRoot.hasSuspendListener = foundSuspend;
        pageRoot.dpmsSec = foundDpms ? dpmsVal : 0;
        pageRoot.suspendSec = foundSuspend ? suspendVal : 0;
        if (foundDim) {
            pageRoot.savedDimSec = dimVal;
            pageRoot.dimSec = dimVal;
        }
        if (foundLock) {
            pageRoot.savedLockSec = lockVal;
            pageRoot.lockSec = lockVal;
        }
        pageRoot.idleConfLoaded = foundDim || foundLock;
    }

    function toggleHypridle(): void {
        if (pageRoot.idleToggleBusy || idleToggleProc.running)
            return;
        pageRoot.idleError = "";
        pageRoot.idleToggleBusy = true;
        const action = pageRoot.hypridleActive ? "disable" : "enable";
        pageRoot._idleToggleAction = action;
        pageRoot._idleToggleErrBuf = "";
        pageRoot._idleToggleStreamDone = false;
        pageRoot._idleToggleExited = false;
        pageRoot._idleToggleExitCode = -1;
        idleToggleProc.command = ["systemctl", "--user", action, "--now", "hypridle.service"];
        idleToggleProc.running = true;
    }

    function _maybeFinishIdleToggle(): void {
        if (!pageRoot._idleToggleStreamDone || !pageRoot._idleToggleExited)
            return;
        const code = pageRoot._idleToggleExitCode;
        const errText = pageRoot._idleToggleErrBuf;
        const action = pageRoot._idleToggleAction;
        pageRoot._idleToggleErrBuf = "";
        pageRoot._idleToggleStreamDone = false;
        pageRoot._idleToggleExited = false;
        pageRoot._idleToggleExitCode = -1;
        pageRoot._idleToggleAction = "";
        pageRoot.idleToggleBusy = false;

        if (code !== 0) {
            const detail = (errText || "").trim().split("\n")[0];
            pageRoot.idleError = "Failed to " + action + " hypridle.service" + (detail.length > 0 ? (": " + detail) : ".");
        } else {
            pageRoot.idleError = "";
        }
        if (!idleStatusProc.running) {
            pageRoot.idleStatusLoading = true;
            pageRoot._idleStatusBuf = "";
            pageRoot._idleStatusStreamDone = false;
            pageRoot._idleStatusExited = false;
            pageRoot._idleStatusExitCode = -1;
            idleStatusProc.running = true;
        }
    }

    function updateDimSec(newVal): void {
        const clamped = Math.max(30, Math.min(1800, Math.round(Number(newVal))));
        if (isNaN(clamped))
            return;
        if (pageRoot.hasLockListener && clamped >= pageRoot.lockSec)
            pageRoot.dimSec = Math.max(30, pageRoot.lockSec - 30);
        else
            pageRoot.dimSec = clamped;
        pageRoot.idleSaved = false;
    }

    function updateLockSec(newVal): void {
        const clamped = Math.max(60, Math.min(3600, Math.round(Number(newVal))));
        if (isNaN(clamped))
            return;
        pageRoot.lockSec = clamped;
        if (pageRoot.hasDimListener && pageRoot.dimSec >= clamped)
            pageRoot.dimSec = Math.max(30, clamped - 30);
        pageRoot.idleSaved = false;
    }

    function applyIdleTimeouts(): void {
        if (!pageRoot.hasPendingIdleChanges || pageRoot.idleRangeInvalid || pageRoot.idleSaving || idleSaveProc.running)
            return;
        if (pageRoot.hypridleConfPath.length === 0)
            return;

        pageRoot.idleError = "";
        pageRoot.idleSaved = false;
        pageRoot.idleSaving = true;

        const pyScript = [
            "import os, re, sys",
            "conf_path = sys.argv[1]",
            "dim_sec = int(sys.argv[2])",
            "lock_sec = int(sys.argv[3])",
            "real_path = os.path.realpath(conf_path)",
            "if not os.path.isfile(real_path):",
            "    sys.stderr.write('hypridle.conf not found\\n')",
            "    sys.exit(1)",
            "with open(real_path, 'r', encoding='utf-8') as f:",
            "    lines = f.readlines()",
            "in_listener = False",
            "block_timeout_idx = -1",
            "block_cmd = ''",
            "updated_dim = False",
            "updated_lock = False",
            "for i, line in enumerate(lines):",
            "    s = line.strip()",
            "    if not s or s.startswith('#'):",
            "        continue",
            "    if not in_listener and re.match(r'^listener\\s*\\{', s):",
            "        in_listener = True",
            "        block_timeout_idx = -1",
            "        block_cmd = ''",
            "        continue",
            "    if in_listener:",
            "        if s == '}':",
            "            cmd_l = block_cmd.lower()",
            "            if block_timeout_idx >= 0:",
            "                if not updated_dim and ('brightnessctl' in cmd_l or 'dim' in cmd_l) and 'dpms' not in cmd_l:",
            "                    lines[block_timeout_idx] = re.sub(r'^(?P<p>\\s*timeout\\s*=\\s*)\\d+', lambda m: m.group('p') + str(dim_sec), lines[block_timeout_idx], count=1)",
            "                    updated_dim = True",
            "                elif not updated_lock and ('lock-session' in cmd_l or 'hyprlock' in cmd_l):",
            "                    lines[block_timeout_idx] = re.sub(r'^(?P<p>\\s*timeout\\s*=\\s*)\\d+', lambda m: m.group('p') + str(lock_sec), lines[block_timeout_idx], count=1)",
            "                    updated_lock = True",
            "            in_listener = False",
            "            continue",
            "        if re.match(r'^timeout\\s*=\\s*\\d+', s):",
            "            block_timeout_idx = i",
            "        elif re.match(r'^on-timeout\\s*=', s):",
            "            block_cmd = s.split('=', 1)[1].strip()",
            "if not updated_dim and not updated_lock:",
            "    sys.stderr.write('No matching dim/lock listener blocks found\\n')",
            "    sys.exit(2)",
            "with open(real_path, 'w', encoding='utf-8') as f:",
            "    f.writelines(lines)"
        ].join("\n");

        pageRoot._idleSaveErrBuf = "";
        pageRoot._idleSaveStreamDone = false;
        pageRoot._idleSaveExited = false;
        pageRoot._idleSaveExitCode = -1;
        idleSaveProc.command = [
            "python3", "-c", pyScript,
            pageRoot.hypridleConfPath,
            String(pageRoot.dimSec),
            String(pageRoot.lockSec)
        ];
        idleSaveProc.running = true;
    }

    function _maybeFinishIdleSave(): void {
        if (!pageRoot._idleSaveStreamDone || !pageRoot._idleSaveExited)
            return;
        const code = pageRoot._idleSaveExitCode;
        const errText = pageRoot._idleSaveErrBuf;
        pageRoot._idleSaveErrBuf = "";
        pageRoot._idleSaveStreamDone = false;
        pageRoot._idleSaveExited = false;
        pageRoot._idleSaveExitCode = -1;

        if (code !== 0) {
            pageRoot.idleSaving = false;
            const detail = (errText || "").trim().split("\n")[0];
            pageRoot.idleError = "Failed to update hypridle.conf" + (detail.length > 0 ? (": " + detail) : ".");
            return;
        }

        pageRoot.savedDimSec = pageRoot.dimSec;
        pageRoot.savedLockSec = pageRoot.lockSec;
        pageRoot.idleError = "";

        if (pageRoot.hypridleActive && !idleRestartProc.running) {
            pageRoot._idleRestartErrBuf = "";
            pageRoot._idleRestartStreamDone = false;
            pageRoot._idleRestartExited = false;
            pageRoot._idleRestartExitCode = -1;
            idleRestartProc.running = true;
        } else {
            pageRoot.idleSaving = false;
            pageRoot.idleSaved = true;
            savedResetTimer.restart();
        }
    }

    function _maybeFinishIdleRestart(): void {
        if (!pageRoot._idleRestartStreamDone || !pageRoot._idleRestartExited)
            return;
        const code = pageRoot._idleRestartExitCode;
        const errText = pageRoot._idleRestartErrBuf;
        pageRoot._idleRestartErrBuf = "";
        pageRoot._idleRestartStreamDone = false;
        pageRoot._idleRestartExited = false;
        pageRoot._idleRestartExitCode = -1;
        pageRoot.idleSaving = false;

        if (code !== 0) {
            const detail = (errText || "").trim().split("\n")[0];
            pageRoot.idleError = "Saved config, but failed to restart hypridle.service" + (detail.length > 0 ? (": " + detail) : ".");
        } else {
            pageRoot.idleError = "";
            pageRoot.idleSaved = true;
            savedResetTimer.restart();
        }
        if (!idleStatusProc.running) {
            pageRoot.idleStatusLoading = true;
            pageRoot._idleStatusBuf = "";
            pageRoot._idleStatusStreamDone = false;
            pageRoot._idleStatusExited = false;
            pageRoot._idleStatusExitCode = -1;
            idleStatusProc.running = true;
        }
    }

    Process {
        id: idleStatusProc
        command: ["systemctl", "--user", "is-active", "hypridle.service"]
        stdout: StdioCollector {
            id: idleStatusOut
            onStreamFinished: {
                pageRoot._idleStatusBuf = idleStatusOut.text;
                pageRoot._idleStatusStreamDone = true;
                pageRoot._maybeFinishIdleStatus();
            }
        }
        onExited: function(exitCode) {
            pageRoot._idleStatusExitCode = exitCode;
            pageRoot._idleStatusExited = true;
            pageRoot._maybeFinishIdleStatus();
        }
    }

    Process {
        id: idleConfReadProc
        stdout: StdioCollector {
            id: idleConfOut
            onStreamFinished: pageRoot.parseHypridleConf(idleConfOut.text)
        }
    }

    Process {
        id: idleToggleProc
        stderr: StdioCollector {
            id: idleToggleErr
            onStreamFinished: {
                pageRoot._idleToggleErrBuf = idleToggleErr.text;
                pageRoot._idleToggleStreamDone = true;
                pageRoot._maybeFinishIdleToggle();
            }
        }
        onExited: function(exitCode) {
            pageRoot._idleToggleExitCode = exitCode;
            pageRoot._idleToggleExited = true;
            pageRoot._maybeFinishIdleToggle();
        }
    }

    Process {
        id: idleSaveProc
        stderr: StdioCollector {
            id: idleSaveErr
            onStreamFinished: {
                pageRoot._idleSaveErrBuf = idleSaveErr.text;
                pageRoot._idleSaveStreamDone = true;
                pageRoot._maybeFinishIdleSave();
            }
        }
        onExited: function(exitCode) {
            pageRoot._idleSaveExitCode = exitCode;
            pageRoot._idleSaveExited = true;
            pageRoot._maybeFinishIdleSave();
        }
    }

    Process {
        id: idleRestartProc
        command: ["systemctl", "--user", "restart", "hypridle.service"]
        stderr: StdioCollector {
            id: idleRestartErr
            onStreamFinished: {
                pageRoot._idleRestartErrBuf = idleRestartErr.text;
                pageRoot._idleRestartStreamDone = true;
                pageRoot._maybeFinishIdleRestart();
            }
        }
        onExited: function(exitCode) {
            pageRoot._idleRestartExitCode = exitCode;
            pageRoot._idleRestartExited = true;
            pageRoot._maybeFinishIdleRestart();
        }
    }

    function executeSessionAction(actionId) {
        pageRoot.armedAction = "";
        confirmResetTimer.stop();
        pageRoot.closeWindow();
        if (actionId === "lock") PowerThermalService.lock();
        else if (actionId === "suspend") PowerThermalService.suspend();
        else if (actionId === "logout") PowerThermalService.logout();
        else if (actionId === "reboot") PowerThermalService.reboot();
        else if (actionId === "shutdown") PowerThermalService.shutdown();
    }

    function profileLabel(prof) {
        if (prof === "power-saver") return "Power Saver";
        if (prof === "performance") return "Performance";
        return "Balanced";
    }

    function profileIcon(prof) {
        if (prof === "power-saver") return "󰌪";
        if (prof === "performance") return "󰓅";
        return "󰗑";
    }

    ColumnLayout {
        id: contentCol
        width: Math.min(pageRoot.width - pageRoot.sidePad * 2, pageRoot.isTwoCol ? 1160 : 720)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: pageRoot.sidePad
        spacing: 20

        // =====================================================================
        // LEVEL 1: Power & Thermal Overview
        // =====================================================================
        GridLayout {
            visible: pageRoot.activeSubPage === ""
            Layout.fillWidth: true
            columns: pageRoot.isTwoCol ? 2 : 1
            columnSpacing: 24
            rowSpacing: 20

            // Left Column: Battery & Thermal, Power Profile, Cooling & Fan
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

        // ---------------------------------------------------------------------
        // 1. Battery Health & Power Group (Hidden cleanly if no battery exists)
        // ---------------------------------------------------------------------
        PrefGroup {
            visible: PowerThermalService.batteryPresent
            title: "Battery Health & Power"
            description: "Live charge telemetry, power draw, and battery capacity health via sysfs."

            PrefRow {
                icon: PowerThermalService.batteryStatus === "Charging" ? "󰂄" : "󰁹"
                iconColor: PowerThermalService.batteryPercent <= 15
                    ? Theme.red
                    : (PowerThermalService.batteryStatus === "Charging" || PowerThermalService.batteryStatus === "Full"
                        ? Theme.green
                        : Theme.accent)
                title: "Battery & Live Power"
                subtitle: PowerThermalService.batteryPowerText
                    + (PowerThermalService.batteryTimeRemainingText.length > 0
                        ? (" · " + PowerThermalService.batteryTimeRemainingText)
                        : "")

                Text {
                    text: PowerThermalService.batteryPercent + "%"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeMd
                    font.weight: Font.DemiBold
                    color: PowerThermalService.batteryPercent <= 15 ? Theme.red : Theme.text
                }
            }

            PrefRow {
                visible: PowerThermalService.batteryHealthPercent >= 0
                showDivider: true
                stackOnCompact: true
                icon: "󱈏"
                iconColor: PowerThermalService.batteryHealthPercent >= 80
                    ? Theme.green
                    : (PowerThermalService.batteryHealthPercent >= 60 ? Theme.yellow : Theme.red)
                title: "Battery Health"
                subtitle: (PowerThermalService.batteryFullWh >= 0 && PowerThermalService.batteryDesignWh >= 0)
                    ? (PowerThermalService.batteryFullWh.toFixed(1) + " Wh / " + PowerThermalService.batteryDesignWh.toFixed(1) + " Wh design")
                    : "Full charge vs. design capacity"

                Row {
                    id: healthMeterRow
                    readonly property color healthColor: PowerThermalService.batteryHealthPercent >= 80
                        ? Theme.green
                        : (PowerThermalService.batteryHealthPercent >= 60 ? Theme.yellow : Theme.red)
                    spacing: 8

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        implicitWidth: 84
                        implicitHeight: 6
                        radius: Theme.radiusPill
                        color: Theme.surface1

                        Rectangle {
                            height: parent.height
                            width: Math.max(0, Math.min(parent.width, Math.round(parent.width * (Math.max(0, PowerThermalService.batteryHealthPercent) / 100.0))))
                            radius: Theme.radiusPill
                            color: healthMeterRow.healthColor

                            Behavior on width { Anim { kind: "spatialFast" } }
                            Behavior on color { CAnim { kind: "effectsFast" } }
                        }
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        implicitWidth: healthPctLbl.implicitWidth + 12
                        implicitHeight: 22
                        radius: Theme.radiusPill
                        color: Qt.rgba(healthMeterRow.healthColor.r, healthMeterRow.healthColor.g, healthMeterRow.healthColor.b, 0.14)
                        border.width: 0
                        border.color: Qt.rgba(healthMeterRow.healthColor.r, healthMeterRow.healthColor.g, healthMeterRow.healthColor.b, 0.45)

                        Text {
                            id: healthPctLbl
                            anchors.centerIn: parent
                            text: PowerThermalService.batteryHealthPercent + "%"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: Font.DemiBold
                            color: healthMeterRow.healthColor
                        }
                    }
                }
            }

            PrefRow {
                visible: PowerThermalService.batteryCycleCount >= 0 || PowerThermalService.batteryChargeLimit > 0
                showDivider: true
                icon: "󰦖"
                iconColor: Theme.subtext1
                title: "Wear & Charge Threshold"
                subtitle: {
                    const parts = [];
                    if (PowerThermalService.batteryCycleCount >= 0)
                        parts.push(PowerThermalService.batteryCycleCount + (PowerThermalService.batteryCycleCount === 1 ? " cycle" : " cycles"));
                    if (PowerThermalService.batteryChargeLimit > 0)
                        parts.push("Charge limit " + PowerThermalService.batteryChargeLimit + "%");
                    return parts.join(" · ");
                }
            }
        }

        // ---------------------------------------------------------------------
        // 1b. Thermal Telemetry Group
        // ---------------------------------------------------------------------
        PrefGroup {
            title: "Thermal Telemetry"
            description: "Live CPU package temperature sensor."

            PrefRow {
                icon: "󰔏"
                iconColor: PowerThermalService.cpuTempC >= 85
                    ? Theme.red
                    : (PowerThermalService.cpuTempC >= 70 ? Theme.yellow : Theme.accent)
                title: "CPU Package Temperature"
                helperText: "Dynamic hwmon / thermal_zone sensor"

                Text {
                    text: PowerThermalService.cpuTempC >= 0 ? (PowerThermalService.cpuTempC + " °C") : "Unavailable"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeMd
                    font.weight: Font.DemiBold
                    color: PowerThermalService.cpuTempC >= 85
                        ? Theme.red
                        : (PowerThermalService.cpuTempC >= 70 ? Theme.yellow : Theme.accent)
                }
            }
        }

        // ---------------------------------------------------------------------
        // 2. Power Profile Group
        // ---------------------------------------------------------------------
        PrefGroup {
            visible: PowerThermalService.powerProfilesAvailable && PowerThermalService.availableProfiles.length > 0
            title: "Power Profile"
            description: "Platform performance and efficiency mode via powerprofilesctl."

            PrefRow {
                stackOnCompact: true
                title: "Active Profile"
                subtitle: pageRoot.profileLabel(PowerThermalService.activeProfile)

                SegmentedTrack {
                    Repeater {
                        model: PowerThermalService.availableProfiles

                        delegate: Rectangle {
                            id: profBtn
                            required property var modelData
                            readonly property bool selected: PowerThermalService.activeProfile === profBtn.modelData

                            implicitWidth: profRowInner.implicitWidth + 16
                            implicitHeight: 28
                            radius: 7
                            border.width: 0
                            opacity: PowerThermalService.profileBusy ? 0.6 : 1.0
                            scale: profMouse.pressed ? Theme.pressScale : 1.0
                            color: profBtn.selected
                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20)
                                : (profMouse.containsMouse
                                    ? Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.50)
                                    : "transparent")

                            Behavior on scale { Anim { kind: "spatialFast" } }
                            Behavior on color { CAnim { kind: "effectsFast" } }

                            RowLayout {
                                id: profRowInner
                                anchors.centerIn: parent
                                spacing: 5

                                Text {
                                    text: pageRoot.profileIcon(profBtn.modelData)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSm
                                    color: profBtn.selected ? Theme.accent : Theme.subtext1
                                }

                                Text {
                                    text: pageRoot.profileLabel(profBtn.modelData)
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeSm
                                    font.weight: profBtn.selected ? Font.DemiBold : Font.Medium
                                    color: profBtn.selected ? Theme.accent : (profMouse.containsMouse ? Theme.text : Theme.subtext1)
                                }
                            }

                            MouseArea {
                                id: profMouse
                                anchors.fill: parent
                                enabled: !PowerThermalService.profileBusy
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: PowerThermalService.setPowerProfile(profBtn.modelData)
                            }
                        }
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // 3. Cooling & Fan Group (Optional diy-fan-boost)
        // ---------------------------------------------------------------------
        PrefGroup {
            visible: EnvConfig.hasFanBoost
            title: "Cooling & Fan"
            description: "Override BIOS fan curve for maximum cooling airflow."

            PrefRow {
                icon: "󰈐"
                iconColor: PowerThermalService.fanBoostEnabled ? Theme.accent : Theme.subtext1
                title: "Max Fan Boost"
                subtitle: {
                    if (!PowerThermalService.fanBoostAvailable)
                        return "Hardware fan control unavailable";
                    const mode = PowerThermalService.fanBoostEnabled ? "Full-speed boost active" : "BIOS Auto fan curve";
                    return PowerThermalService.fanRpmText.length > 0
                        ? (mode + " · " + PowerThermalService.fanRpmText)
                        : mode;
                }

                PrefSwitch {
                    checked: PowerThermalService.fanBoostEnabled
                    enabled: PowerThermalService.fanBoostAvailable
                    busy: PowerThermalService.fanBoostBusy
                    onToggled: PowerThermalService.toggleFanBoost()
                }
            }
        }
            } // end Left Column

            // Right Column: Screen Lock & Idle summary row, Session Actions
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

        // ---------------------------------------------------------------------
        // 4. Screen Lock & Idle (Level-2 Navigation Summary Row)
        // ---------------------------------------------------------------------
        PrefGroup {
            title: "Idle & Lock"
            description: "Configure hypridle service and screen dim/lock timeouts."

            PrefRow {
                clickable: true
                showChevron: true
                icon: "󰌾"
                iconColor: pageRoot.hypridleActive ? Theme.accent : Theme.subtext1
                title: "Screen Lock & Idle"
                subtitle: pageRoot.idleSummarySubtitle()
                onClicked: pageRoot.openIdleSubPage()

                Rectangle {
                    id: idleStatusPill
                    readonly property color pillColor: pageRoot.hypridleActive ? Theme.green : Theme.subtext0
                    implicitWidth: idlePillLbl.implicitWidth + 14
                    implicitHeight: 22
                    radius: Theme.radiusPill
                    color: Qt.rgba(idleStatusPill.pillColor.r, idleStatusPill.pillColor.g, idleStatusPill.pillColor.b, 0.14)
                    border.width: 0
                    border.color: Qt.rgba(idleStatusPill.pillColor.r, idleStatusPill.pillColor.g, idleStatusPill.pillColor.b, 0.45)

                    Text {
                        id: idlePillLbl
                        anchors.centerIn: parent
                        text: pageRoot.idleStatusLoading && !pageRoot.idleConfLoaded
                            ? "Checking..."
                            : (pageRoot.hypridleActive ? "Active" : "Disabled")
                        font.family: Theme.fontFamilySans
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: Font.DemiBold
                        color: idleStatusPill.pillColor
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // 5. Session Actions Group (Inline 2-Step Confirmation)
        // ---------------------------------------------------------------------
        PrefGroup {
            title: "Session Actions"
            description: "Logout, Reboot, and Shutdown require a second click within 4 seconds to confirm."

            Repeater {
                model: [
                    { id: "lock", label: "Lock Screen", desc: "Lock the current Wayland session", icon: "󰌾", confirm: false, danger: false },
                    { id: "suspend", label: "Suspend", desc: "Put the machine into low-power sleep", icon: "󰒲", confirm: false, danger: false },
                    { id: "logout", label: "Logout", desc: "End the active Hyprland / UWSM session", icon: "󰍃", confirm: true, danger: false },
                    { id: "reboot", label: "Reboot", desc: "Restart the computer", icon: "󰜉", confirm: true, danger: true },
                    { id: "shutdown", label: "Shutdown", desc: "Power off the computer", icon: "󰐥", confirm: true, danger: true }
                ]

                delegate: PrefRow {
                    id: actRow
                    required property var modelData
                    required property int index
                    readonly property bool isArmed: pageRoot.armedAction === actRow.modelData.id

                    showDivider: actRow.index > 0
                    icon: actRow.modelData.icon
                    iconColor: actRow.isArmed ? Theme.red : (actRow.modelData.danger ? Theme.red : Theme.accent)
                    title: actRow.modelData.label
                    helperText: actRow.modelData.desc
                    subtitle: actRow.isArmed ? "Click Confirm within 4 seconds to proceed" : ""

                    Rectangle {
                        implicitWidth: actBtnText.implicitWidth + 24
                        implicitHeight: 30
                        radius: 8
                        scale: actMouse.pressed ? Theme.pressScale : 1.0
                        color: {
                            if (actRow.isArmed)
                                return Theme.red;
                            if (actRow.modelData.danger) {
                                return actMouse.containsMouse
                                    ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.24)
                                    : Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.14);
                            }
                            return actMouse.containsMouse
                                ? Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.72)
                                : Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.48);
                        }
                        border.width: 0
                        border.color: actRow.isArmed
                            ? Theme.red
                            : (actRow.modelData.danger ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.4) : Theme.glassBorder)

                        Behavior on scale { Anim { kind: "spatialFast" } }
                        Behavior on color { CAnim { kind: "effectsFast" } }

                        Text {
                            id: actBtnText
                            anchors.centerIn: parent
                            text: actRow.isArmed ? "Confirm?" : actRow.modelData.label
                            font.family: Theme.fontFamilySans
                            font.pixelSize: 12
                            font.weight: actRow.isArmed ? Font.DemiBold : Font.Medium
                            color: actRow.isArmed
                                ? Theme.accentForeground
                                : (actRow.modelData.danger ? Theme.red : Theme.text)
                        }

                        MouseArea {
                            id: actMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!actRow.modelData.confirm || actRow.isArmed) {
                                    pageRoot.executeSessionAction(actRow.modelData.id);
                                } else {
                                    pageRoot.armedAction = actRow.modelData.id;
                                    confirmResetTimer.restart();
                                }
                            }
                        }
                    }
                }
            }
        }
            } // end Right Column
        } // end Level 1 Adaptive GridLayout

        // =====================================================================
        // LEVEL 2: Screen Lock & Idle ("power-idle")
        // =====================================================================
        GridLayout {
            visible: pageRoot.activeSubPage === "power-idle"
            Layout.fillWidth: true
            columns: pageRoot.isTwoCol ? 2 : 1
            columnSpacing: 24
            rowSpacing: 20

            // Left Column: hypridle Service & Timeout Controls
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

                PrefGroup {
                    title: "Screen Lock & Idle"
                    description: "Manage hypridle dim and auto-lock timeouts (DPMS & auto-suspend remain disabled)."

                    headerAction: [
                        Rectangle {
                            implicitWidth: idleRefLbl.implicitWidth + 16
                            implicitHeight: 26
                            radius: 8
                            opacity: pageRoot.idleStatusLoading ? 0.6 : 1.0
                            scale: idleRefMouse.pressed ? Theme.pressScale : 1.0
                            color: idleRefMouse.containsMouse
                                ? Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.72)
                                : Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.48)
                            border.width: 0
                            border.color: idleRefMouse.containsMouse ? Theme.accent : Theme.glassBorder

                            Behavior on scale { Anim { kind: "spatialFast" } }
                            Behavior on color { CAnim { kind: "effectsFast" } }

                            Text {
                                id: idleRefLbl
                                anchors.centerIn: parent
                                text: "󰑐"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSm
                                color: idleRefMouse.containsMouse ? Theme.text : Theme.subtext1
                            }

                            MouseArea {
                                id: idleRefMouse
                                anchors.fill: parent
                                enabled: !pageRoot.idleStatusLoading && !pageRoot.idleSaving
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: pageRoot.refreshIdleState()
                            }
                        },
                        Rectangle {
                            id: applyIdleBtn
                            visible: pageRoot.idleConfLoaded
                            readonly property bool canApply: pageRoot.hasPendingIdleChanges
                                && !pageRoot.idleRangeInvalid
                                && !pageRoot.idleSaving

                            implicitWidth: applyIdleLbl.implicitWidth + 20
                            implicitHeight: 26
                            radius: 8
                            opacity: (applyIdleBtn.canApply || pageRoot.idleSaved || pageRoot.idleSaving) ? 1.0 : 0.45
                            scale: (applyIdleBtn.canApply && applyIdleMouse.pressed) ? Theme.pressScale : 1.0
                            color: {
                                if (pageRoot.idleSaved)
                                    return Qt.rgba(Theme.green.r, Theme.green.g, Theme.green.b, 0.18);
                                if (applyIdleBtn.canApply)
                                    return applyIdleMouse.containsMouse
                                        ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.30)
                                        : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20);
                                return Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.48);
                            }
                            border.width: 0
                            border.color: {
                                if (pageRoot.idleSaved)
                                    return Theme.green;
                                if (applyIdleBtn.canApply)
                                    return Theme.accent;
                                return Theme.glassBorder;
                            }

                            Behavior on scale { Anim { kind: "spatialFast" } }
                            Behavior on color { CAnim { kind: "effectsFast" } }
                            Behavior on border.color { CAnim { kind: "effectsFast" } }

                            Text {
                                id: applyIdleLbl
                                anchors.centerIn: parent
                                text: pageRoot.idleSaving
                                    ? "Saving..."
                                    : (pageRoot.idleSaved ? "󰄬 Saved" : "Apply")
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeSm
                                font.weight: (pageRoot.hasPendingIdleChanges || pageRoot.idleSaved) ? Font.DemiBold : Font.Medium
                                color: {
                                    if (pageRoot.idleSaved)
                                        return Theme.green;
                                    if (pageRoot.hasPendingIdleChanges && !pageRoot.idleRangeInvalid)
                                        return Theme.accent;
                                    return Theme.subtext1;
                                }
                            }

                            MouseArea {
                                id: applyIdleMouse
                                anchors.fill: parent
                                enabled: applyIdleBtn.canApply
                                hoverEnabled: true
                                cursorShape: applyIdleBtn.canApply ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: pageRoot.applyIdleTimeouts()
                            }
                        }
                    ]

                    // Inline error notice if toggle/save/restart fails
                    PrefRow {
                        visible: pageRoot.idleError.length > 0
                        icon: "󰀦"
                        iconColor: Theme.red
                        title: pageRoot.idleError
                        titleColor: Theme.red
                        subtitle: "Click to dismiss"
                        clickable: true
                        showChevron: false
                        onClicked: pageRoot.idleError = ""
                    }

                    PrefRow {
                        showDivider: pageRoot.idleError.length > 0
                        icon: "󰌾"
                        iconColor: pageRoot.hypridleActive ? Theme.accent : Theme.subtext1
                        title: "Idle Daemon (hypridle)"
                        subtitle: pageRoot.hypridleActive
                            ? "Active · Automatically dims and locks screen when idle"
                            : "Stopped · Automatic dim and lock timers are paused"

                        PrefSwitch {
                            checked: pageRoot.hypridleActive
                            busy: pageRoot.idleToggleBusy || pageRoot.idleStatusLoading
                            onToggled: pageRoot.toggleHypridle()
                        }
                    }

                    PrefRow {
                        visible: pageRoot.hasDimListener
                        showDivider: true
                        icon: "󰃞"
                        iconColor: Theme.subtext1
                        title: "Dim Screen After"
                        subtitle: "Dim backlight after " + pageRoot.formatDuration(pageRoot.dimSec)
                            + (pageRoot.dimSec !== pageRoot.savedDimSec ? " (unsaved)" : "")

                        PrefStepper {
                            enabled: !pageRoot.idleSaving
                            value: pageRoot.dimSec
                            from: 30
                            to: pageRoot.hasLockListener ? Math.max(30, pageRoot.lockSec - 30) : 1800
                            step: 30
                            suffix: " s"
                            onValueModified: function(newVal) { pageRoot.updateDimSec(newVal); }
                        }
                    }

                    PrefRow {
                        visible: pageRoot.hasLockListener
                        showDivider: true
                        icon: "󰷛"
                        iconColor: pageRoot.idleRangeInvalid ? Theme.red : Theme.subtext1
                        title: "Lock Screen After"
                        subtitle: pageRoot.idleRangeInvalid
                            ? "Lock timeout must be greater than dim timeout"
                            : ("Lock session after " + pageRoot.formatDuration(pageRoot.lockSec)
                                + (pageRoot.lockSec !== pageRoot.savedLockSec ? " (unsaved)" : ""))

                        PrefStepper {
                            enabled: !pageRoot.idleSaving
                            value: pageRoot.lockSec
                            from: 60
                            to: 3600
                            step: 30
                            suffix: " s"
                            onValueModified: function(newVal) { pageRoot.updateLockSec(newVal); }
                        }
                    }
                }
            } // end Level-2 Left Column

            // Right Column: DPMS & Auto-Suspend Policy Overview
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

                PrefGroup {
                    title: "DPMS & Suspend Policy"
                    description: "Read-only summary of display sleep and auto-suspend listeners in hypridle.conf."

                    PrefRow {
                        icon: "󰍹"
                        iconColor: pageRoot.hasDpmsListener ? Theme.accent : Theme.subtext1
                        title: "Display Power (DPMS)"
                        subtitle: pageRoot.hasDpmsListener
                            ? ("Turns displays off after " + pageRoot.formatDuration(pageRoot.dpmsSec))
                            : "Disabled in hypridle.conf to keep external monitors responsive"

                        Rectangle {
                            id: dpmsPill
                            readonly property color pillColor: pageRoot.hasDpmsListener ? Theme.accent : Theme.subtext0
                            implicitWidth: dpmsPillLbl.implicitWidth + 14
                            implicitHeight: 22
                            radius: Theme.radiusPill
                            color: Qt.rgba(dpmsPill.pillColor.r, dpmsPill.pillColor.g, dpmsPill.pillColor.b, 0.14)
                            border.width: 0
                            border.color: Qt.rgba(dpmsPill.pillColor.r, dpmsPill.pillColor.g, dpmsPill.pillColor.b, 0.45)

                            Text {
                                id: dpmsPillLbl
                                anchors.centerIn: parent
                                text: pageRoot.hasDpmsListener
                                    ? pageRoot.formatDuration(pageRoot.dpmsSec)
                                    : "Disabled"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Font.DemiBold
                                color: dpmsPill.pillColor
                            }
                        }
                    }

                    PrefRow {
                        showDivider: true
                        icon: "󰒲"
                        iconColor: pageRoot.hasSuspendListener ? Theme.accent : Theme.subtext1
                        title: "Auto-Suspend"
                        subtitle: pageRoot.hasSuspendListener
                            ? ("Suspends system after " + pageRoot.formatDuration(pageRoot.suspendSec))
                            : "Disabled in hypridle.conf · Use Session Actions for manual sleep"

                        Rectangle {
                            id: suspPill
                            readonly property color pillColor: pageRoot.hasSuspendListener ? Theme.accent : Theme.subtext0
                            implicitWidth: suspPillLbl.implicitWidth + 14
                            implicitHeight: 22
                            radius: Theme.radiusPill
                            color: Qt.rgba(suspPill.pillColor.r, suspPill.pillColor.g, suspPill.pillColor.b, 0.14)
                            border.width: 0
                            border.color: Qt.rgba(suspPill.pillColor.r, suspPill.pillColor.g, suspPill.pillColor.b, 0.45)

                            Text {
                                id: suspPillLbl
                                anchors.centerIn: parent
                                text: pageRoot.hasSuspendListener
                                    ? pageRoot.formatDuration(pageRoot.suspendSec)
                                    : "Disabled"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Font.DemiBold
                                color: suspPill.pillColor
                            }
                        }
                    }

                    PrefRow {
                        showDivider: true
                        icon: "󰒓"
                        iconColor: Theme.subtext1
                        title: "Persistence"
                        subtitle: "Timeouts write directly to hypr/hypridle.conf and restart hypridle.service when active."
                    }
                }
            } // end Level-2 Right Column
        } // end Level-2 GridLayout
    }
}
