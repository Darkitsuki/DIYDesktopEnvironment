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

    // Battery (dynamic sysfs discovery)
    property bool batteryPresent: false
    property int batteryPercent: 0
    property string batteryStatus: ""
    property real batteryWatts: -1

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
            "  printf 'BAT:%s|%s|%s|%s|%s\\n' \"$cap\" \"$st\" \"$pw\" \"$cn\" \"$vn\"; " +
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
                    root.batteryStatus = (p[1] || "Unknown").trim();
                    const pw = parseFloat(p[2] || "");
                    const cn = parseFloat(p[3] || "");
                    const vn = parseFloat(p[4] || "");
                    if (!isNaN(pw) && pw > 0)
                        root.batteryWatts = Math.round((pw / 1000000.0) * 10) / 10;
                    else if (!isNaN(cn) && !isNaN(vn) && cn > 0 && vn > 0)
                        root.batteryWatts = Math.round(((cn * vn) / 1000000000000.0) * 10) / 10;
                    else
                        root.batteryWatts = -1;
                } else {
                    root.batteryPresent = false;
                    root.batteryPercent = 0;
                    root.batteryStatus = "";
                    root.batteryWatts = -1;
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
