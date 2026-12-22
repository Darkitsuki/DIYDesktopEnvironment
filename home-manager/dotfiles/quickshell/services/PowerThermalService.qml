pragma Singleton
pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import QtQuick

QtObject {
    id: root

    // Driven by PowerThermalPage visibility or QuickSettingsPopup retain/release; zero polling when false
    property bool active: false
    property int _popupRefCount: 0
    readonly property bool effectiveActive: root.active || root._popupRefCount > 0

    // Battery (dynamic sysfs discovery; strictly D3cold-safe)
    property bool batteryPresent: false
    property int batteryPercent: 0
    property string batteryStatus: ""
    property real batteryWatts: -1
    property int batteryHealthPercent: -1
    property real batteryFullWh: -1
    property real batteryDesignWh: -1
    property real batteryNowWh: -1
    property int batteryCycleCount: -1
    property int batteryChargeLimit: -1
    property string batteryPowerText: ""
    property string batteryTimeRemainingText: ""

    // CPU package temperature (dynamic hwmon/thermal_zone discovery)
    property int cpuTempC: -1

    // Power profiles (powerprofilesctl via PATH)
    property bool powerProfilesAvailable: false
    property string activeProfile: ""
    property var availableProfiles: []
    property bool profileBusy: false

    // Fan Boost (diy-fan-boost via EnvConfig PATH probe)
    property bool fanBoostAvailable: false
    property bool fanBoostEnabled: false
    property string fanRpmText: ""
    property bool fanBoostBusy: false
    property bool _fanToggleTarget: false
    property bool _fanToggleParsed: false

    function retain() {
        root._popupRefCount = root._popupRefCount + 1;
    }

    function release() {
        root._popupRefCount = Math.max(0, root._popupRefCount - 1);
    }

    onEffectiveActiveChanged: {
        if (root.effectiveActive)
            root.refresh();
    }

    function refresh() {
        if (!root.pollProc.running)
            root.pollProc.running = true;
    }

    function setPowerProfile(profile) {
        if (!root.powerProfilesAvailable || !profile || root.profileBusy || root.profileSetProc.running)
            return;
        root.profileBusy = true;
        root.activeProfile = profile;
        StateOverrides.setPower("profile", profile);
        root.profileSetProc.command = ["powerprofilesctl", "set", profile];
        root.profileSetProc.running = true;
    }

    function toggleFanBoost() {
        if (!EnvConfig.hasFanBoost || !root.fanBoostAvailable || root.fanBoostBusy || root.fanToggleProc.running)
            return;
        root.fanBoostBusy = true;
        root._fanToggleTarget = !root.fanBoostEnabled;
        root._fanToggleParsed = false;
        root.fanToggleProc.command = ["sudo", "-n", EnvConfig.fanBoostPath, "toggle"];
        root.fanToggleProc.running = true;
    }

    // Session power actions (portable via PATH / UWSM-aware)
    function lock() {
        Quickshell.execDetached([
            "sh", "-c",
            "cfg=\"${XDG_CONFIG_HOME:-$HOME/.config}/hypr/scripts/hyprlock-smart.sh\"; " +
            "if [ -x \"$cfg\" ]; then exec \"$cfg\"; " +
            "elif command -v hyprlock-smart.sh >/dev/null 2>&1; then exec hyprlock-smart.sh; " +
            "else exec hyprlock; fi"
        ]);
    }

    function suspend() {
        Quickshell.execDetached(["systemctl", "suspend"]);
    }

    function logout() {
        Quickshell.execDetached([
            "sh", "-c",
            "if command -v uwsm >/dev/null 2>&1 && uwsm check is-active >/dev/null 2>&1; then uwsm stop; else hyprctl dispatch exit; fi"
        ]);
    }

    function reboot() {
        Quickshell.execDetached(["systemctl", "reboot"]);
    }

    function shutdown() {
        Quickshell.execDetached(["systemctl", "poweroff"]);
    }

    function _formatHours(hours, suffix): string {
        if (isNaN(hours) || !isFinite(hours) || hours <= 0)
            return "";
        const totalMin = Math.max(1, Math.round(hours * 60));
        const h = Math.floor(totalMin / 60);
        const m = totalMin % 60;
        if (h === 0)
            return m + "m " + suffix;
        if (m === 0)
            return h + "h " + suffix;
        return h + "h " + m + "m " + suffix;
    }

    function _parseFanJson(raw) {
        const trimmed = (raw || "").trim();
        if (trimmed.indexOf("{") !== 0) {
            root.fanBoostAvailable = false;
            root.fanBoostEnabled = false;
            root.fanRpmText = "";
            return;
        }
        try {
            const p = JSON.parse(trimmed);
            const avail = Boolean(p.available);
            root.fanBoostAvailable = avail;
            root.fanBoostEnabled = avail && Boolean(p.active);
            const r1 = (typeof p.fan1_rpm === "number" && isFinite(p.fan1_rpm)) ? Math.round(p.fan1_rpm) : -1;
            const r2 = (typeof p.fan2_rpm === "number" && isFinite(p.fan2_rpm)) ? Math.round(p.fan2_rpm) : -1;
            if (r1 >= 0 && r2 >= 0)
                root.fanRpmText = r1 + " / " + r2 + " RPM";
            else if (r1 >= 0)
                root.fanRpmText = r1 + " RPM";
            else if (r2 >= 0)
                root.fanRpmText = r2 + " RPM";
            else
                root.fanRpmText = "";
        } catch (e) {
            root.fanBoostAvailable = false;
            root.fanBoostEnabled = false;
            root.fanRpmText = "";
        }
    }

    readonly property Timer pollTimer: Timer {
        interval: 4000
        running: root.effectiveActive
        repeat: true
        onTriggered: root.refresh()
    }

    readonly property Process pollProc: Process {
        command: [
            "sh",
            "-c",
            // 1. Dynamic battery discovery
            "bat=''; " +
            "if [ -n \"$1\" ] && [ -f \"/sys/class/power_supply/$1/capacity\" ]; then bat=\"/sys/class/power_supply/$1\"; fi; " +
            "if [ -z \"$bat\" ]; then " +
            "  for d in /sys/class/power_supply/*; do " +
            "    [ -f \"$d/capacity\" ] || continue; " +
            "    t=$(cat \"$d/type\" 2>/dev/null || true); [ \"$t\" = \"Battery\" ] || continue; " +
            "    sc=$(cat \"$d/scope\" 2>/dev/null || true); [ \"$sc\" = \"Device\" ] && continue; " +
            "    bat=\"$d\"; break; " +
            "  done; " +
            "fi; " +
            "if [ -n \"$bat\" ]; then " +
            "  cap=$(cat \"$bat/capacity\" 2>/dev/null || echo 0); " +
            "  st=$(cat \"$bat/status\" 2>/dev/null || echo Unknown); " +
            "  pw=$(cat \"$bat/power_now\" 2>/dev/null || true); " +
            "  cn=$(cat \"$bat/current_now\" 2>/dev/null || true); " +
            "  vn=$(cat \"$bat/voltage_now\" 2>/dev/null || true); " +
            "  ef=$(cat \"$bat/energy_full\" 2>/dev/null || true); " +
            "  efd=$(cat \"$bat/energy_full_design\" 2>/dev/null || true); " +
            "  en=$(cat \"$bat/energy_now\" 2>/dev/null || true); " +
            "  cf=$(cat \"$bat/charge_full\" 2>/dev/null || true); " +
            "  cfd=$(cat \"$bat/charge_full_design\" 2>/dev/null || true); " +
            "  chn=$(cat \"$bat/charge_now\" 2>/dev/null || true); " +
            "  cyc=$(cat \"$bat/cycle_count\" 2>/dev/null || true); " +
            "  lim=$(cat \"$bat/charge_control_end_threshold\" 2>/dev/null || true); " +
            "  printf 'BAT:%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s\\n' \"$cap\" \"$st\" \"$pw\" \"$cn\" \"$vn\" \"$ef\" \"$efd\" \"$en\" \"$cf\" \"$cfd\" \"$chn\" \"$cyc\" \"$lim\"; " +
            "else echo 'NO_BAT'; fi; " +
            "echo '---SEP---'; " +
            // 2. Dynamic CPU package temperature discovery
            "temp=''; " +
            "for h in /sys/class/hwmon/hwmon*; do " +
            "  nm=$(cat \"$h/name\" 2>/dev/null || true); " +
            "  case \"$nm\" in coretemp|k10temp|zenpower|fam15h_power) " +
            "    if [ -r \"$h/temp1_input\" ]; then temp=$(cat \"$h/temp1_input\" 2>/dev/null || true); break; fi ;; " +
            "  esac; " +
            "done; " +
            "if [ -z \"$temp\" ]; then " +
            "  for z in /sys/class/thermal/thermal_zone*; do " +
            "    zt=$(cat \"$z/type\" 2>/dev/null || true); " +
            "    if [ \"$zt\" = \"x86_pkg_temp\" ] && [ -r \"$z/temp\" ]; then temp=$(cat \"$z/temp\" 2>/dev/null || true); break; fi; " +
            "  done; " +
            "fi; " +
            "if [ -z \"$temp\" ]; then " +
            "  for z in /sys/class/thermal/thermal_zone*; do " +
            "    if [ -r \"$z/temp\" ]; then temp=$(cat \"$z/temp\" 2>/dev/null || true); break; fi; " +
            "  done; " +
            "fi; " +
            "printf '%s\\n' \"$temp\"; " +
            "echo '---SEP---'; " +
            // 3. Power profiles
            "if command -v powerprofilesctl >/dev/null 2>&1; then " +
            "  echo 'PP_OK'; powerprofilesctl list 2>/dev/null || true; " +
            "else echo 'PP_MISSING'; fi; " +
            "echo '---SEP---'; " +
            // 4. Optional fan boost
            "if [ -n \"$2\" ]; then sudo -n \"$2\" status 2>/dev/null || true; fi",
            "--",
            EnvConfig.batteryDevice,
            EnvConfig.hasFanBoost ? EnvConfig.fanBoostPath : ""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const chunks = text.split("---SEP---");

                // 1. Battery
                const batLine = (chunks[0] || "").trim();
                if (batLine.indexOf("BAT:") === 0) {
                    const p = batLine.slice(4).split("|");
                    root.batteryPresent = true;
                    root.batteryPercent = Math.max(0, Math.min(100, parseInt(p[0], 10) || 0));
                    const st = (p[1] || "Unknown").trim();
                    root.batteryStatus = st;

                    const pw = parseFloat(p[2] || "");
                    const cn = parseFloat(p[3] || "");
                    const vn = parseFloat(p[4] || "");
                    const ef = parseFloat(p[5] || "");
                    const efd = parseFloat(p[6] || "");
                    const en = parseFloat(p[7] || "");
                    const cf = parseFloat(p[8] || "");
                    const cfd = parseFloat(p[9] || "");
                    const chn = parseFloat(p[10] || "");
                    const cyc = parseInt(p[11] || "", 10);
                    const lim = parseInt(p[12] || "", 10);

                    let watts = -1;
                    if (!isNaN(pw) && pw > 0)
                        watts = pw / 1000000.0;
                    else if (!isNaN(cn) && !isNaN(vn) && cn > 0 && vn > 0)
                        watts = (cn * vn) / 1000000000000.0;
                    root.batteryWatts = watts >= 0 ? (Math.round(watts * 10) / 10) : -1;

                    let fullWh = -1;
                    if (!isNaN(ef) && ef > 0)
                        fullWh = ef / 1000000.0;
                    else if (!isNaN(cf) && !isNaN(vn) && cf > 0 && vn > 0)
                        fullWh = (cf * vn) / 1000000000000.0;

                    let designWh = -1;
                    if (!isNaN(efd) && efd > 0)
                        designWh = efd / 1000000.0;
                    else if (!isNaN(cfd) && !isNaN(vn) && cfd > 0 && vn > 0)
                        designWh = (cfd * vn) / 1000000000000.0;

                    let nowWh = -1;
                    if (!isNaN(en) && en >= 0)
                        nowWh = en / 1000000.0;
                    else if (!isNaN(chn) && !isNaN(vn) && chn >= 0 && vn > 0)
                        nowWh = (chn * vn) / 1000000000000.0;

                    root.batteryFullWh = fullWh >= 0 ? (Math.round(fullWh * 10) / 10) : -1;
                    root.batteryDesignWh = designWh >= 0 ? (Math.round(designWh * 10) / 10) : -1;
                    root.batteryNowWh = nowWh >= 0 ? (Math.round(nowWh * 10) / 10) : -1;

                    if (fullWh > 0 && designWh > 0)
                        root.batteryHealthPercent = Math.max(0, Math.min(100, Math.round((fullWh / designWh) * 100)));
                    else
                        root.batteryHealthPercent = -1;

                    root.batteryCycleCount = (!isNaN(cyc) && cyc >= 0) ? cyc : -1;
                    root.batteryChargeLimit = (!isNaN(lim) && lim > 0 && lim <= 100) ? lim : -1;

                    const stLow = st.toLowerCase();
                    if (stLow === "discharging" && root.batteryWatts > 0.05)
                        root.batteryPowerText = "Discharging · " + root.batteryWatts.toFixed(1) + " W";
                    else if (stLow === "charging" && root.batteryWatts > 0.05)
                        root.batteryPowerText = "Charging · " + root.batteryWatts.toFixed(1) + " W";
                    else if (stLow === "full" || stLow === "not charging")
                        root.batteryPowerText = "AC Power";
                    else if (stLow === "discharging" || stLow === "charging")
                        root.batteryPowerText = st;
                    else
                        root.batteryPowerText = "AC Power";

                    if (watts > 0.5 && nowWh >= 0) {
                        if (stLow === "discharging" && nowWh > 0)
                            root.batteryTimeRemainingText = root._formatHours(nowWh / watts, "remaining");
                        else if (stLow === "charging" && fullWh > nowWh)
                            root.batteryTimeRemainingText = root._formatHours((fullWh - nowWh) / watts, "to full");
                        else
                            root.batteryTimeRemainingText = "";
                    } else {
                        root.batteryTimeRemainingText = "";
                    }
                } else {
                    root.batteryPresent = false;
                    root.batteryPercent = 0;
                    root.batteryStatus = "";
                    root.batteryWatts = -1;
                    root.batteryHealthPercent = -1;
                    root.batteryFullWh = -1;
                    root.batteryDesignWh = -1;
                    root.batteryNowWh = -1;
                    root.batteryCycleCount = -1;
                    root.batteryChargeLimit = -1;
                    root.batteryPowerText = "";
                    root.batteryTimeRemainingText = "";
                }

                // 2. CPU Temp
                const rawTemp = parseInt((chunks[1] || "").trim(), 10);
                if (!isNaN(rawTemp) && rawTemp > 0)
                    root.cpuTempC = rawTemp > 1000 ? Math.round(rawTemp / 1000.0) : rawTemp;
                else
                    root.cpuTempC = -1;

                // 3. Power profiles
                const ppRaw = (chunks[2] || "").trim();
                if (ppRaw.indexOf("PP_OK") === 0) {
                    root.powerProfilesAvailable = true;
                    const lines = ppRaw.split("\n");
                    const profs = [];
                    let activeProf = root.activeProfile;
                    for (let i = 1; i < lines.length; i++) {
                        const m = lines[i].match(/^(\*?)\s+(power-saver|balanced|performance):/);
                        if (m) {
                            const name = m[2];
                            if (profs.indexOf(name) === -1)
                                profs.push(name);
                            if (m[1] === "*")
                                activeProf = name;
                        }
                    }
                    // Order predictably: power-saver, balanced, performance
                    const ordered = [];
                    const pref = ["power-saver", "balanced", "performance"];
                    for (let j = 0; j < pref.length; j++) {
                        if (profs.indexOf(pref[j]) !== -1)
                            ordered.push(pref[j]);
                    }
                    root.availableProfiles = ordered;
                    root.activeProfile = activeProf;
                } else {
                    root.powerProfilesAvailable = false;
                    root.availableProfiles = [];
                    root.activeProfile = "";
                }

                // 4. Fan boost
                root._parseFanJson(chunks[3] || "");
            }
        }
    }

    readonly property Process profileSetProc: Process {
        onExited: function(exitCode, exitStatus) {
            root.profileBusy = false;
            root.refresh();
        }
    }

    readonly property Process fanToggleProc: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim().indexOf("{") === 0) {
                    root._parseFanJson(text);
                    if (root.fanBoostAvailable) {
                        root._fanToggleParsed = true;
                        StateOverrides.setPower("fanBoost", root.fanBoostEnabled);
                    }
                }
            }
        }
        onExited: function(exitCode, exitStatus) {
            if (exitCode === 0 && !root._fanToggleParsed)
                StateOverrides.setPower("fanBoost", root._fanToggleTarget);
            root.fanBoostBusy = false;
            root.refresh();
        }
    }
}
