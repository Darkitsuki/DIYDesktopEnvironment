pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import "../.."
import "../../services"

PanelWindow {
    id: root

    property bool isOpen: false

    // On-demand telemetry state (zero background polling when hidden)
    property int cpuPct: 0
    property int cpuTempC: -1
    property string ramText: "--/-- GiB"
    property int ramPct: 0
    property bool batteryPresent: false
    property int batteryPercent: 0
    property real batteryWatts: -1
    property bool dgpuPresent: false
    property string dgpuStatus: "unavailable"
    property string fanRpmText: ""

    property double _prevCpuIdle: -1
    property double _prevCpuTotal: -1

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

    function toggle(): void {
        root.isOpen = !root.isOpen;
        if (!root.isOpen) {
            root._prevCpuIdle = -1;
            root._prevCpuTotal = -1;
        }
    }

    function close(): void {
        root.isOpen = false;
        root._prevCpuIdle = -1;
        root._prevCpuTotal = -1;
    }

    Timer {
        id: hudPollTimer
        interval: 1800
        running: root.isOpen
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (!hudPollProc.running)
                hudPollProc.running = true;
        }
    }

    Process {
        id: hudPollProc
        command: [
            "sh",
            "-c",
            // 1. /proc/stat CPU line
            "head -n 1 /proc/stat 2>/dev/null || true; " +
            "echo '---SEP---'; " +
            // 2. Dynamic CPU temp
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
            "printf '%s\\n' \"$temp\"; " +
            "echo '---SEP---'; " +
            // 3. /proc/meminfo
            "grep -E '^(MemTotal|MemAvailable):' /proc/meminfo 2>/dev/null || true; " +
            "echo '---SEP---'; " +
            // 4. Dynamic battery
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
            "  printf 'BAT:%s|%s|%s|%s\\n' \"$(cat \"$bat/capacity\" 2>/dev/null || echo 0)\" \"$(cat \"$bat/power_now\" 2>/dev/null || true)\" \"$(cat \"$bat/current_now\" 2>/dev/null || true)\" \"$(cat \"$bat/voltage_now\" 2>/dev/null || true)\"; " +
            "else echo 'NO_BAT'; fi; " +
            "echo '---SEP---'; " +
            // 5. D3cold-safe dGPU sysfs runtime_status (never nvidia-smi / never PCI hardcode)
            "found=0; for d in /sys/bus/pci/devices/*; do " +
            "  v=$(cat \"$d/vendor\" 2>/dev/null || true); " +
            "  c=$(cat \"$d/class\" 2>/dev/null || true); " +
            "  if [ \"$v\" = \"0x10de\" ] && { [ \"$c\" = \"0x030000\" ] || [ \"$c\" = \"0x030200\" ]; }; then " +
            "    printf 'GPU:%s\\n' \"$(cat \"$d/power/runtime_status\" 2>/dev/null || echo unknown)\"; found=1; break; " +
            "  fi; " +
            "done; " +
            "if [ \"$found\" = \"0\" ]; then echo 'NO_GPU'; fi; " +
            "echo '---SEP---'; " +
            // 6. Optional fan RPM
            "if [ -n \"$2\" ]; then sudo -n \"$2\" status 2>/dev/null || true; fi",
            "--",
            EnvConfig.batteryDevice,
            EnvConfig.hasFanBoost ? EnvConfig.fanBoostPath : ""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const chunks = text.split("---SEP---");

                // 1. CPU delta
                const statParts = (chunks[0] || "").trim().split(/\s+/);
                if (statParts.length >= 5) {
                    let total = 0;
                    for (let i = 1; i < statParts.length; i++) {
                        const v = parseFloat(statParts[i]);
                        if (!isNaN(v))
                            total += v;
                    }
                    const idle = (parseFloat(statParts[4]) || 0) + (parseFloat(statParts[5]) || 0);
                    if (root._prevCpuTotal >= 0 && total > root._prevCpuTotal) {
                        const dTotal = total - root._prevCpuTotal;
                        const dIdle = idle - root._prevCpuIdle;
                        root.cpuPct = Math.max(0, Math.min(100, Math.round(((dTotal - dIdle) / dTotal) * 100)));
                    }
                    root._prevCpuIdle = idle;
                    root._prevCpuTotal = total;
                }

                // 2. CPU temp
                const rawTemp = parseInt((chunks[1] || "").trim(), 10);
                root.cpuTempC = (!isNaN(rawTemp) && rawTemp > 0)
                    ? (rawTemp > 1000 ? Math.round(rawTemp / 1000.0) : rawTemp)
                    : -1;

                // 3. RAM
                let totalKb = 0;
                let availKb = 0;
                const memLines = (chunks[2] || "").trim().split("\n");
                for (let j = 0; j < memLines.length; j++) {
                    if (memLines[j].indexOf("MemTotal:") === 0)
                        totalKb = parseInt(memLines[j].replace(/[^0-9]/g, ""), 10) || 0;
                    else if (memLines[j].indexOf("MemAvailable:") === 0)
                        availKb = parseInt(memLines[j].replace(/[^0-9]/g, ""), 10) || 0;
                }
                if (totalKb > 0) {
                    const usedKb = Math.max(0, totalKb - availKb);
                    root.ramPct = Math.round((usedKb / totalKb) * 100);
                    root.ramText = (usedKb / 1048576.0).toFixed(1) + "/" + (totalKb / 1048576.0).toFixed(1) + "G";
                }

                // 4. Battery
                const batLine = (chunks[3] || "").trim();
                if (batLine.indexOf("BAT:") === 0) {
                    const bp = batLine.slice(4).split("|");
                    root.batteryPresent = true;
                    root.batteryPercent = Math.max(0, Math.min(100, parseInt(bp[0], 10) || 0));
                    const pw = parseFloat(bp[1] || "");
                    const cn = parseFloat(bp[2] || "");
                    const vn = parseFloat(bp[3] || "");
                    if (!isNaN(pw) && pw > 0)
                        root.batteryWatts = Math.round((pw / 1000000.0) * 10) / 10;
                    else if (!isNaN(cn) && !isNaN(vn) && cn > 0 && vn > 0)
                        root.batteryWatts = Math.round(((cn * vn) / 1000000000000.0) * 10) / 10;
                    else
                        root.batteryWatts = -1;
                } else {
                    root.batteryPresent = false;
                    root.batteryWatts = -1;
                }

                // 5. dGPU sysfs
                const gpuLine = (chunks[4] || "").trim();
                if (gpuLine.indexOf("GPU:") === 0) {
                    root.dgpuPresent = true;
                    root.dgpuStatus = gpuLine.slice(4).trim().toLowerCase();
                } else {
                    root.dgpuPresent = false;
                    root.dgpuStatus = "unavailable";
                }

                // 6. Optional fan RPM
                const fanRaw = (chunks[5] || "").trim();
                if (fanRaw.indexOf("{") === 0) {
                    try {
                        const f = JSON.parse(fanRaw);
                        const r1 = (typeof f.fan1_rpm === "number" && isFinite(f.fan1_rpm)) ? Math.round(f.fan1_rpm) : -1;
                        const r2 = (typeof f.fan2_rpm === "number" && isFinite(f.fan2_rpm)) ? Math.round(f.fan2_rpm) : -1;
                        if (r1 >= 0 && r2 >= 0)
                            root.fanRpmText = r1 + "/" + r2 + " RPM";
                        else if (r1 >= 0)
                            root.fanRpmText = r1 + " RPM";
                        else if (r2 >= 0)
                            root.fanRpmText = r2 + " RPM";
                        else
                            root.fanRpmText = "";
                    } catch (e) {
                        root.fanRpmText = "";
                    }
                } else {
                    root.fanRpmText = "";
                }
            }
        }
    }

    screen: focusedScreen
    visible: root.isOpen
    implicitWidth: hudCard.implicitWidth
    implicitHeight: hudCard.implicitHeight
    color: "transparent"

    anchors {
        top: true
        left: true
    }

    margins {
        top: Theme.barMargin + Theme.barHeight + 8
        left: 12
    }

    // Click-through & non-focus-stealing HUD
    mask: Region {}

    WlrLayershell.namespace: "quickshell-perf-overlay"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Rectangle {
        id: hudCard
        implicitWidth: hudRow.implicitWidth + Theme.spaceMd * 2
        implicitHeight: hudRow.implicitHeight + Theme.spaceSm * 2
        radius: Theme.radiusMd
        color: Qt.rgba(Theme.crust.r, Theme.crust.g, Theme.crust.b, 0.86)
        border.width: Theme.borderWidth
        border.color: Theme.borderColor

        RowLayout {
            id: hudRow
            anchors.centerIn: parent
            spacing: Theme.spaceMd

            // CPU % + Temp
            Text {
                text: "CPU " + root.cpuPct + "%" + (root.cpuTempC >= 0 ? (" · " + root.cpuTempC + "°C") : "")
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSm
                font.weight: Font.DemiBold
                color: root.cpuTempC >= 85
                    ? Theme.red
                    : (root.cpuTempC >= 70 || root.cpuPct >= 85 ? Theme.yellow : Theme.accent)
            }

            // RAM
            Text {
                text: "RAM " + root.ramText + " (" + root.ramPct + "%)"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSm
                color: root.ramPct >= 90 ? Theme.red : (root.ramPct >= 80 ? Theme.yellow : Theme.text)
            }

            // dGPU Sysfs State
            Text {
                visible: root.dgpuPresent
                text: root.dgpuStatus === "suspended" ? "GPU D3cold" : ("GPU " + root.dgpuStatus)
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSm
                color: root.dgpuStatus === "suspended" ? Theme.green : Theme.yellow
            }

            // Battery / Power Draw
            Text {
                visible: root.batteryPresent
                text: "BAT " + root.batteryPercent + "%" + (root.batteryWatts >= 0 ? (" · " + root.batteryWatts.toFixed(1) + "W") : "")
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSm
                color: root.batteryPercent <= 15 ? Theme.red : Theme.subtext1
            }

            // Optional Fan RPM
            Text {
                visible: root.fanRpmText.length > 0
                text: "FAN " + root.fanRpmText
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSm
                color: Theme.subtext1
            }
        }
    }
}
