pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

QtObject {
    id: root

    readonly property bool pollingEnabled: ShellConfig.showNetwork

    // Phase 1 bar state (consumed by StatusCluster.qml)
    property string netType: "none"
    property string netConnection: ""
    property string netDevice: ""
    property int netSignal: 0
    property bool hotspotActive: false
    property string hotspotSsid: ""
    property real netRxBps: 0
    property real netTxBps: 0

    property double _prevRxBytes: -1
    property double _prevTxBytes: -1
    property string _prevNetDevice: ""
    property double _prevSampleMs: 0

    // Phase 3A on-demand Wi-Fi state
    property bool wifiEnabled: true
    property bool wifiBusy: false
    property bool wifiScanning: false
    property var wifiNetworks: []
    property string wifiError: ""

    // Phase 3A on-demand Hotspot details state
    property bool hotspotBusy: false
    property var hotspotDetails: ({
        active: false,
        ssid: "",
        band: "5",
        channel: 0,
        iface: "ap0",
        clients: []
    })

    // Phase 3A on-demand Bluetooth state
    property bool btAvailable: false
    property bool btPowered: false
    property bool btScanning: false
    property bool btBusy: false
    property var btDevices: []

    function formatNetSpeed(bps) {
        if (bps < 1024)
            return "0K";
        const kbps = bps / 1024;
        if (kbps < 1024)
            return Math.round(kbps) + "K";
        const mbps = kbps / 1024;
        if (mbps < 10)
            return mbps.toFixed(1) + "M";
        if (mbps < 1024)
            return Math.round(mbps) + "M";
        const gbps = mbps / 1024;
        return gbps.toFixed(1) + "G";
    }

    function refresh() {
        if (!root.pollingEnabled)
            return;
        if (!root.nmcliProcess.running)
            root.nmcliProcess.running = true;
    }

    // -------------------------------------------------------------------------
    // On-Demand Wi-Fi Actions
    // -------------------------------------------------------------------------
    function refreshWifi(rescan) {
        if (root.wifiListProc.running)
            return;
        root.wifiScanning = Boolean(rescan);
        root.wifiListProc.command = [
            "sh",
            "-c",
            "radio=$(nmcli radio wifi 2>/dev/null || echo disabled); " +
            "printf 'RADIO:%s\\n' \"$radio\"; " +
            "if [ \"$radio\" = \"enabled\" ]; then " +
            "  if [ \"$1\" = \"1\" ]; then nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY dev wifi list --rescan yes 2>/dev/null || true; " +
            "  else nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY dev wifi list --rescan no 2>/dev/null || true; fi; " +
            "fi",
            "--",
            rescan ? "1" : "0"
        ];
        root.wifiListProc.running = true;
    }

    function toggleWifi() {
        if (root.wifiBusy || root.wifiActionProc.running)
            return;
        root.wifiBusy = true;
        root.wifiError = "";
        const nextState = root.wifiEnabled ? "off" : "on";
        root.wifiActionProc.command = ["nmcli", "radio", "wifi", nextState];
        root.wifiActionProc.running = true;
    }

    function connectWifi(ssid, password) {
        if (!ssid || ssid.length === 0 || root.wifiBusy || root.wifiActionProc.running)
            return;
        root.wifiBusy = true;
        root.wifiError = "";
        if (password && password.length > 0) {
            root.wifiActionProc.command = ["nmcli", "dev", "wifi", "connect", ssid, "password", password];
        } else {
            root.wifiActionProc.command = ["nmcli", "dev", "wifi", "connect", ssid];
        }
        root.wifiActionProc.running = true;
    }

    function disconnectWifi() {
        if (root.wifiBusy || root.wifiActionProc.running)
            return;
        if (!root.netDevice || root.netDevice.length === 0)
            return;
        root.wifiBusy = true;
        root.wifiError = "";
        root.wifiActionProc.command = ["nmcli", "dev", "disconnect", root.netDevice];
        root.wifiActionProc.running = true;
    }

    function openNmtui() {
        Quickshell.execDetached(["kitty", "--title", "nmtui", "-e", "nmtui"]);
    }

    // -------------------------------------------------------------------------
    // On-Demand Hotspot Actions (guarded by EnvConfig.hasHotspot)
    // -------------------------------------------------------------------------
    function refreshHotspotDetails() {
        if (!EnvConfig.hasHotspot || root.hotspotDetailsProc.running)
            return;
        root.hotspotDetailsProc.command = ["sudo", "-n", EnvConfig.hotspotPath, "details"];
        root.hotspotDetailsProc.running = true;
    }

    function toggleHotspot() {
        if (!EnvConfig.hasHotspot || root.hotspotBusy || root.hotspotToggleProc.running)
            return;
        root.hotspotBusy = true;
        root.hotspotToggleProc.command = ["sudo", "-n", EnvConfig.hotspotPath, "toggle"];
        root.hotspotToggleProc.running = true;
    }

    // -------------------------------------------------------------------------
    // On-Demand Bluetooth Actions (graceful degradation when absent)
    // -------------------------------------------------------------------------
    function refreshBluetooth() {
        if (root.btRefreshProc.running)
            return;
        root.btRefreshProc.running = true;
    }

    function toggleBluetooth() {
        if (!root.btAvailable || root.btBusy || root.btActionProc.running)
            return;
        root.btBusy = true;
        root.btActionProc.command = ["bluetoothctl", "power", root.btPowered ? "off" : "on"];
        root.btActionProc.running = true;
    }

    function scanBluetooth() {
        if (!root.btAvailable || !root.btPowered || root.btScanning || root.btScanProc.running)
            return;
        root.btScanning = true;
        root.btScanProc.running = true;
    }

    function connectBtDevice(mac) {
        if (!root.btAvailable || !mac || root.btBusy || root.btActionProc.running)
            return;
        root.btBusy = true;
        root.btActionProc.command = ["bluetoothctl", "connect", mac];
        root.btActionProc.running = true;
    }

    function disconnectBtDevice(mac) {
        if (!root.btAvailable || !mac || root.btBusy || root.btActionProc.running)
            return;
        root.btBusy = true;
        root.btActionProc.command = ["bluetoothctl", "disconnect", mac];
        root.btActionProc.running = true;
    }

    function pairBtDevice(mac) {
        if (!root.btAvailable || !mac || root.btBusy || root.btActionProc.running)
            return;
        root.btBusy = true;
        root.btActionProc.command = [
            "sh", "-c",
            "bluetoothctl pair \"$1\" && bluetoothctl trust \"$1\" && bluetoothctl connect \"$1\"",
            "--", mac
        ];
        root.btActionProc.running = true;
    }

    readonly property Connections envProbeWatcher: Connections {
        target: EnvConfig
        function onProbedChanged() {
            if (EnvConfig.probed && root.pollingEnabled)
                root.refresh();
        }
    }

    // -------------------------------------------------------------------------
    // Phase 1 Background Bar Processes & Timers
    // -------------------------------------------------------------------------
    readonly property Process nmcliProcess: Process {
        command: [
            "sh",
            "-c",
            "nmcli -t -f DEVICE,TYPE,STATE,CONNECTION device; " +
            "echo '---DIY-HOTSPOT---'; " +
            "if [ -n \"$1\" ]; then sudo -n \"$1\" status 2>/dev/null || true; fi; " +
            "echo '---MODE---'; " +
            "nmcli -t -f TYPE,UUID connection show --active | while IFS=: read -r t u; do " +
            "  if [ \"$t\" = \"802-11-wireless\" ]; then " +
            "    m=$(nmcli -g 802-11-wireless.mode connection show uuid \"$u\" 2>/dev/null || true); " +
            "    if [ \"$m\" = \"ap\" ]; then " +
            "      s=$(nmcli -g 802-11-wireless.ssid connection show uuid \"$u\" 2>/dev/null || true); " +
            "      printf 'ap:%s\\n' \"$s\"; " +
            "      break; " +
            "    fi; " +
            "  fi; " +
            "done; " +
            "echo '---SIG---'; " +
            "nmcli -t -f ACTIVE,SIGNAL dev wifi | grep '^yes:' | head -n 1",
            "--",
            EnvConfig.hasHotspot ? EnvConfig.hotspotPath : ""
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const diySplit = text.split("---DIY-HOTSPOT---");
                const modeSplit = (diySplit[1] || "").split("---MODE---");
                const sigSplit = (modeSplit[1] || "").split("---SIG---");
                const lines = (diySplit[0] || "").trim().split("\n");

                let hsActive = false;
                let hsSsid = "";
                let hsIface = "ap0";
                const diyRaw = (modeSplit[0] || "").trim();
                if (diyRaw.indexOf("{") === 0) {
                    try {
                        const parsed = JSON.parse(diyRaw);
                        hsActive = Boolean(parsed.active);
                        hsSsid = (parsed.ssid || "").trim();
                        if (parsed.iface)
                            hsIface = parsed.iface.trim();
                    } catch (e) {}
                } else {
                    const modeLine = (sigSplit[0] || "").trim();
                    if (modeLine.indexOf("ap:") === 0) {
                        hsActive = true;
                        hsSsid = modeLine.slice(3).trim();
                    }
                }

                let detectedType = "none";
                let detectedConn = "";
                let detectedDev = "";
                for (let i = 0; i < lines.length; i++) {
                    const parts = lines[i].split(":");
                    if (parts.length < 4)
                        continue;
                    const devName = parts[0];
                    const devType = parts[1];
                    const devState = parts[2];
                    const connName = parts.slice(3).join(":");
                    if (devState === "connected") {
                        if (devType === "wifi" && devName !== "ap0" && devName !== hsIface) {
                            detectedType = "wifi";
                            detectedConn = connName;
                            detectedDev = devName;
                            break;
                        } else if (devType === "ethernet" && detectedType === "none") {
                            detectedType = "ethernet";
                            detectedConn = connName;
                            detectedDev = devName;
                        }
                    }
                }

                if (detectedType === "none" && hsActive) {
                    detectedType = "hotspot";
                    detectedConn = hsSsid.length > 0 ? hsSsid : "Hotspot";
                    detectedDev = hsIface;
                }

                let detectedSig = 0;
                const sigLine = (sigSplit[1] || "").trim();
                if (sigLine.indexOf("yes:") === 0) {
                    const parsed = parseInt(sigLine.slice(4), 10);
                    if (!isNaN(parsed))
                        detectedSig = Math.max(0, Math.min(100, parsed));
                }

                root.hotspotActive = hsActive;
                root.hotspotSsid = hsActive ? (hsSsid.length > 0 ? hsSsid : "Hotspot") : "";
                root.netType = detectedType;
                root.netConnection = detectedConn;
                root.netDevice = detectedDev;
                root.netSignal = (detectedType === "wifi") ? detectedSig : 0;

                if (detectedType === "none" || detectedDev.length === 0) {
                    root.netRxBps = 0;
                    root.netTxBps = 0;
                    root._prevRxBytes = -1;
                    root._prevTxBytes = -1;
                    root._prevNetDevice = "";
                }
            }
        }
    }

    readonly property Timer nmcliTimer: Timer {
        interval: 5000
        running: root.pollingEnabled
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (!root.nmcliProcess.running)
                root.nmcliProcess.running = true;
        }
    }

    readonly property Process netSpeedProc: Process {
        command: [
            "sh",
            "-c",
            "cat /sys/class/net/\"$1\"/statistics/rx_bytes /sys/class/net/\"$1\"/statistics/tx_bytes 2>/dev/null",
            "sh",
            root.netDevice
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                if (lines.length < 2) {
                    root.netRxBps = 0;
                    root.netTxBps = 0;
                    return;
                }
                const rx = parseFloat(lines[0]);
                const tx = parseFloat(lines[1]);
                const now = Date.now();
                if (isNaN(rx) || isNaN(tx))
                    return;

                if (root._prevNetDevice === root.netDevice && root._prevRxBytes >= 0 && root._prevSampleMs > 0) {
                    const dt = (now - root._prevSampleMs) / 1000.0;
                    if (dt > 0.2) {
                        const dRx = rx - root._prevRxBytes;
                        const dTx = tx - root._prevTxBytes;
                        root.netRxBps = dRx >= 0 ? (dRx / dt) : 0;
                        root.netTxBps = dTx >= 0 ? (dTx / dt) : 0;
                    }
                } else {
                    root.netRxBps = 0;
                    root.netTxBps = 0;
                }

                root._prevNetDevice = root.netDevice;
                root._prevRxBytes = rx;
                root._prevTxBytes = tx;
                root._prevSampleMs = now;
            }
        }
    }

    readonly property Timer netSpeedTimer: Timer {
        interval: 2000
        running: root.pollingEnabled && root.netType !== "none" && root.netDevice.length > 0
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (!root.netSpeedProc.running)
                root.netSpeedProc.running = true;
        }
    }

    // -------------------------------------------------------------------------
    // Phase 3A On-Demand Processes
    // -------------------------------------------------------------------------
    readonly property Process wifiListProc: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n");
                const bySsid = {};
                let enabled = root.wifiEnabled;

                for (let i = 0; i < lines.length; i++) {
                    const raw = lines[i];
                    if (raw.indexOf("RADIO:") === 0) {
                        enabled = (raw.slice(6).trim() === "enabled");
                        continue;
                    }
                    if (!raw || raw.trim().length === 0)
                        continue;

                    // Split unescaped colons (nmcli -t escapes literal ':' as '\:')
                    const fields = [];
                    let cur = "";
                    for (let j = 0; j < raw.length; j++) {
                        if (raw[j] === "\\" && j + 1 < raw.length && raw[j + 1] === ":") {
                            cur += ":";
                            j++;
                        } else if (raw[j] === ":") {
                            fields.push(cur);
                            cur = "";
                        } else {
                            cur += raw[j];
                        }
                    }
                    fields.push(cur);
                    if (fields.length < 4)
                        continue;

                    const inUse = fields[0].trim() === "*";
                    const ssid = fields[1].trim();
                    const sig = Math.max(0, Math.min(100, parseInt(fields[2], 10) || 0));
                    const sec = fields.slice(3).join(":").trim();

                    if (ssid.length === 0)
                        continue;

                    const prev = bySsid[ssid];
                    if (!prev || (inUse && !prev.inUse) || (inUse === prev.inUse && sig > prev.signal)) {
                        bySsid[ssid] = {
                            ssid: ssid,
                            signal: sig,
                            security: sec,
                            inUse: inUse
                        };
                    }
                }

                const list = [];
                const keys = Object.keys(bySsid);
                for (let k = 0; k < keys.length; k++)
                    list.push(bySsid[keys[k]]);

                list.sort(function(a, b) {
                    if (a.inUse !== b.inUse)
                        return a.inUse ? -1 : 1;
                    if (b.signal !== a.signal)
                        return b.signal - a.signal;
                    return a.ssid.localeCompare(b.ssid);
                });

                root.wifiEnabled = enabled;
                root.wifiNetworks = enabled ? list : [];
            }
        }
        onExited: function(exitCode, exitStatus) {
            root.wifiScanning = false;
        }
    }

    readonly property Process wifiActionProc: Process {
        onExited: function(exitCode, exitStatus) {
            root.wifiBusy = false;
            if (exitCode !== 0)
                root.wifiError = "Wi-Fi operation failed (check password or signal).";
            root.refresh();
            root.refreshWifi(false);
        }
    }

    readonly property Process hotspotDetailsProc: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = text.trim();
                if (raw.indexOf("{") !== 0)
                    return;
                try {
                    const parsed = JSON.parse(raw);
                    const rawClients = Array.isArray(parsed.clients) ? parsed.clients : [];
                    const cleanClients = [];
                    for (let i = 0; i < rawClients.length; i++) {
                        const c = rawClients[i] || {};
                        cleanClients.push({
                            mac: String(c.mac || ""),
                            ip: String(c.ip || ""),
                            hostname: String(c.hostname || "Unknown device") || "Unknown device"
                        });
                    }
                    const details = {
                        active: Boolean(parsed.active),
                        ssid: String(parsed.ssid || ""),
                        band: parsed.band === "2.4" ? "2.4" : "5",
                        channel: Number(parsed.channel || 0),
                        iface: String(parsed.iface || "ap0"),
                        clients: cleanClients
                    };
                    root.hotspotDetails = details;
                    root.hotspotActive = details.active;
                    root.hotspotSsid = details.active ? (details.ssid.length > 0 ? details.ssid : "Hotspot") : "";
                } catch (e) {}
            }
        }
    }

    readonly property Process hotspotToggleProc: Process {
        onExited: function(exitCode, exitStatus) {
            root.hotspotBusy = false;
            root.refresh();
            root.refreshHotspotDetails();
        }
    }

    readonly property Process btRefreshProc: Process {
        command: [
            "sh",
            "-c",
            "if ! command -v bluetoothctl >/dev/null 2>&1; then echo 'BT_MISSING'; exit 0; fi; " +
            "show_out=$(bluetoothctl show 2>/dev/null || true); " +
            "if ! printf '%s\\n' \"$show_out\" | grep -q '^Controller '; then echo 'BT_NO_CTRL'; exit 0; fi; " +
            "if printf '%s\\n' \"$show_out\" | grep -q 'Powered: yes'; then echo 'POWERED:1'; else echo 'POWERED:0'; fi; " +
            "echo '---PAIRED---'; bluetoothctl devices Paired 2>/dev/null || true; " +
            "echo '---CONNECTED---'; bluetoothctl devices Connected 2>/dev/null || true; " +
            "echo '---ALL---'; bluetoothctl devices 2>/dev/null || true"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = text.trim();
                if (raw.indexOf("BT_MISSING") === 0 || raw.indexOf("BT_NO_CTRL") === 0 || raw.length === 0) {
                    root.btAvailable = false;
                    root.btPowered = false;
                    root.btDevices = [];
                    return;
                }

                root.btAvailable = true;
                const pairedSplit = raw.split("---PAIRED---");
                const connSplit = (pairedSplit[1] || "").split("---CONNECTED---");
                const allSplit = (connSplit[1] || "").split("---ALL---");

                root.btPowered = (pairedSplit[0] || "").indexOf("POWERED:1") !== -1;

                const pairedSet = {};
                const connSet = {};
                const deviceMap = {};

                function parseDeviceLines(section, targetSet) {
                    const lines = (section || "").trim().split("\n");
                    for (let i = 0; i < lines.length; i++) {
                        const line = lines[i].trim();
                        if (line.indexOf("Device ") !== 0)
                            continue;
                        const rest = line.slice(7);
                        const sp = rest.indexOf(" ");
                        if (sp <= 0)
                            continue;
                        const mac = rest.slice(0, sp).trim();
                        const name = rest.slice(sp + 1).trim();
                        if (mac.length === 0)
                            continue;
                        if (targetSet)
                            targetSet[mac] = true;
                        if (!deviceMap[mac] || (name.length > 0 && name !== mac))
                            deviceMap[mac] = name.length > 0 ? name : mac;
                    }
                }

                parseDeviceLines(connSplit[0], pairedSet);
                parseDeviceLines(allSplit[0], connSet);
                parseDeviceLines(allSplit[1], null);

                const list = [];
                const macs = Object.keys(deviceMap);
                for (let j = 0; j < macs.length; j++) {
                    const mac = macs[j];
                    list.push({
                        mac: mac,
                        name: deviceMap[mac],
                        paired: Boolean(pairedSet[mac]),
                        connected: Boolean(connSet[mac])
                    });
                }

                list.sort(function(a, b) {
                    if (a.connected !== b.connected)
                        return a.connected ? -1 : 1;
                    if (a.paired !== b.paired)
                        return a.paired ? -1 : 1;
                    return a.name.localeCompare(b.name);
                });

                root.btDevices = list;
            }
        }
    }

    readonly property Process btActionProc: Process {
        onExited: function(exitCode, exitStatus) {
            root.btBusy = false;
            root.refreshBluetooth();
        }
    }

    readonly property Process btScanProc: Process {
        command: ["bluetoothctl", "--timeout", "6", "scan", "on"]
        onExited: function(exitCode, exitStatus) {
            root.btScanning = false;
            root.refreshBluetooth();
        }
    }
}
