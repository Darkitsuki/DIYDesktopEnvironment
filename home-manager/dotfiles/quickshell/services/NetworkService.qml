pragma Singleton
pragma ComponentBehavior: Bound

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

    // On-demand Wi-Fi state
    property bool wifiEnabled: true
    property bool wifiBusy: false
    property bool wifiScanning: false
    property var wifiNetworks: []
    property string wifiError: ""

    // On-demand Wi-Fi active details & saved connections
    property bool wifiDetailsLoading: false
    property var wifiActiveDetails: ({
        device: "",
        connection: "",
        ip4: "",
        ip4Clean: "",
        gateway: "",
        dns: "",
        dnsServers: "",
        ignoreAutoDns: false,
        mac: "",
        freq: "",
        rate: "",
        autoconnect: true,
        metered: false
    })
    property bool savedWifiLoading: false
    property var savedWifiConnections: []

    // On-demand Hotspot details state
    property bool hotspotBusy: false
    property var hotspotDetails: ({
        active: false,
        ssid: "",
        band: "5",
        channel: 0,
        iface: "",
        ip: "",
        clients: []
    })

    // On-demand Bluetooth state
    property bool btAvailable: false
    property bool btPowered: false
    property bool btDiscoverable: false
    property bool btPairable: false
    property bool btScanning: false
    property bool btBusy: false
    property string btError: ""
    property var btDevices: []
    property bool hideUnnamedBle: true

    // Hoisted helper state for Process callbacks (Qt6 qmllint safe)
    property string _wifiActionLabel: ""
    property string _wifiDetailDevice: ""
    property string _wifiDetailConn: ""
    property bool _wifiDetailDevDone: false
    property bool _wifiDetailLinkDone: false
    property bool _wifiDetailConDone: false
    property string _tmpDetailIp4: ""
    property string _tmpDetailGateway: ""
    property string _tmpDetailDns: ""
    property string _tmpDetailProfileDns: ""
    property bool _tmpDetailIgnoreAutoDns: false
    property string _tmpDetailMac: ""
    property string _tmpDetailFreq: ""
    property string _tmpDetailRate: ""
    property bool _tmpDetailAutoconnect: true
    property bool _tmpDetailMetered: false
    property string _btActionLabel: ""
    property bool _btPendingPowerActive: false
    property bool _btPendingPowerTarget: false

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

    function _splitNmcliEscaped(rawLine) {
        const fields = [];
        let cur = "";
        for (let j = 0; j < rawLine.length; j++) {
            if (rawLine[j] === "\\" && j + 1 < rawLine.length && rawLine[j + 1] === ":") {
                cur += ":";
                j++;
            } else if (rawLine[j] === ":") {
                fields.push(cur);
                cur = "";
            } else {
                cur += rawLine[j];
            }
        }
        fields.push(cur);
        return fields;
    }

    function refresh() {
        if (!root.pollingEnabled)
            return;
        if (!root.nmcliProcess.running)
            root.nmcliProcess.running = true;
    }

    // -------------------------------------------------------------------------
    // On-Demand Wi-Fi Actions (direct argv Process; never log passwords)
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

    function refreshActiveWifiDetails() {
        if (root.netType !== "wifi" || root.netDevice.length === 0 || root.netConnection.length === 0) {
            root.wifiActiveDetails = {
                device: "",
                connection: "",
                ip4: "",
                ip4Clean: "",
                gateway: "",
                dns: "",
                dnsServers: "",
                ignoreAutoDns: false,
                mac: "",
                freq: "",
                rate: "",
                autoconnect: true,
                metered: false
            };
            root.wifiDetailsLoading = false;
            return;
        }
        if (root.wifiDetailDevProc.running || root.wifiDetailLinkProc.running || root.wifiDetailConProc.running)
            return;

        root.wifiDetailsLoading = true;
        root._wifiDetailDevice = root.netDevice;
        root._wifiDetailConn = root.netConnection;
        root._wifiDetailDevDone = false;
        root._wifiDetailLinkDone = false;
        root._wifiDetailConDone = false;
        root._tmpDetailIp4 = "";
        root._tmpDetailGateway = "";
        root._tmpDetailDns = "";
        root._tmpDetailProfileDns = "";
        root._tmpDetailIgnoreAutoDns = false;
        root._tmpDetailMac = "";
        root._tmpDetailFreq = "";
        root._tmpDetailRate = "";
        root._tmpDetailAutoconnect = true;
        root._tmpDetailMetered = false;

        root.wifiDetailDevProc.command = [
            "nmcli", "-t", "-f",
            "GENERAL.DEVICE,GENERAL.HWADDR,IP4.ADDRESS,IP4.GATEWAY,IP4.DNS",
            "device", "show", root._wifiDetailDevice
        ];
        root.wifiDetailLinkProc.command = [
            "nmcli", "-t", "-f", "ACTIVE,FREQ,RATE",
            "device", "wifi", "list", "--rescan", "no"
        ];
        root.wifiDetailConProc.command = [
            "nmcli", "-g", "connection.autoconnect,connection.metered,ipv4.dns,ipv4.ignore-auto-dns",
            "connection", "show", root._wifiDetailConn
        ];

        root.wifiDetailDevProc.running = true;
        root.wifiDetailLinkProc.running = true;
        root.wifiDetailConProc.running = true;
    }

    function _commitWifiDetailsIfReady() {
        if (!root._wifiDetailDevDone || !root._wifiDetailLinkDone || !root._wifiDetailConDone)
            return;
        const rawIp = root._tmpDetailIp4;
        const slashIdx = rawIp.indexOf("/");
        const cleanIp = slashIdx > 0 ? rawIp.slice(0, slashIdx) : rawIp;
        root.wifiActiveDetails = {
            device: root._wifiDetailDevice,
            connection: root._wifiDetailConn,
            ip4: rawIp,
            ip4Clean: cleanIp,
            gateway: root._tmpDetailGateway,
            dns: root._tmpDetailDns,
            dnsServers: root._tmpDetailProfileDns,
            ignoreAutoDns: root._tmpDetailIgnoreAutoDns,
            mac: root._tmpDetailMac,
            freq: root._tmpDetailFreq,
            rate: root._tmpDetailRate,
            autoconnect: root._tmpDetailAutoconnect,
            metered: root._tmpDetailMetered
        };
        root.wifiDetailsLoading = false;
    }

    function refreshSavedWifi() {
        if (root.savedWifiProc.running)
            return;
        root.savedWifiLoading = true;
        root.savedWifiProc.running = true;
    }

    function toggleWifi() {
        if (root.wifiBusy || root.wifiActionProc.running)
            return;
        root.wifiBusy = true;
        root.wifiError = "";
        root._wifiActionLabel = "Wi-Fi radio toggle";
        const nextState = root.wifiEnabled ? "off" : "on";
        root.wifiActionProc.command = ["nmcli", "radio", "wifi", nextState];
        root.wifiActionProc.running = true;
    }

    function connectWifi(ssid, password) {
        if (!ssid || ssid.length === 0 || root.wifiBusy || root.wifiActionProc.running)
            return;
        root.wifiBusy = true;
        root.wifiError = "";
        root._wifiActionLabel = "Wi-Fi connection";
        if (password && password.length > 0)
            root.wifiActionProc.command = ["nmcli", "device", "wifi", "connect", ssid, "password", password];
        else
            root.wifiActionProc.command = ["nmcli", "device", "wifi", "connect", ssid];
        root.wifiActionProc.running = true;
    }

    function connectHiddenWifi(ssid, password) {
        const cleanSsid = (ssid || "").trim();
        if (cleanSsid.length === 0 || root.wifiBusy || root.wifiActionProc.running)
            return;
        root.wifiBusy = true;
        root.wifiError = "";
        root._wifiActionLabel = "hidden Wi-Fi connection";
        if (password && password.length > 0)
            root.wifiActionProc.command = ["nmcli", "device", "wifi", "connect", cleanSsid, "password", password, "hidden", "yes"];
        else
            root.wifiActionProc.command = ["nmcli", "device", "wifi", "connect", cleanSsid, "hidden", "yes"];
        root.wifiActionProc.running = true;
    }

    function disconnectWifi() {
        if (root.wifiBusy || root.wifiActionProc.running)
            return;
        if (!root.netDevice || root.netDevice.length === 0)
            return;
        root.wifiBusy = true;
        root.wifiError = "";
        root._wifiActionLabel = "Wi-Fi disconnect";
        root.wifiActionProc.command = ["nmcli", "device", "disconnect", root.netDevice];
        root.wifiActionProc.running = true;
    }

    function setWifiAutoconnect(conName, enabled) {
        if (!conName || conName.length === 0 || root.wifiBusy || root.wifiActionProc.running)
            return;
        root.wifiBusy = true;
        root.wifiError = "";
        root._wifiActionLabel = "Auto-connect update";
        root.wifiActionProc.command = [
            "nmcli", "connection", "modify", conName,
            "connection.autoconnect", enabled ? "yes" : "no"
        ];
        root.wifiActionProc.running = true;
    }

    function setWifiMetered(conName, enabled) {
        if (!conName || conName.length === 0 || root.wifiBusy || root.wifiActionProc.running)
            return;
        root.wifiBusy = true;
        root.wifiError = "";
        root._wifiActionLabel = "Metered mode update";
        root.wifiActionProc.command = [
            "nmcli", "connection", "modify", conName,
            "connection.metered", enabled ? "yes" : "no"
        ];
        root.wifiActionProc.running = true;
    }

    function setWifiDns(conName, deviceName, dnsListStr, ignoreAutoDns): void {
        const cleanCon = (conName || "").trim();
        const cleanDev = (deviceName || root.netDevice || "").trim();
        if (cleanCon.length === 0 || root.wifiBusy || root.wifiActionProc.running)
            return;
        const rawTokens = String(dnsListStr || "").split(/[,\s]+/).filter(function(t) { return t.length > 0; });
        const dnsValue = rawTokens.join(",");
        const ignoreFlag = Boolean(ignoreAutoDns) && dnsValue.length > 0 ? "yes" : "no";

        root.wifiBusy = true;
        root.wifiError = "";
        root._wifiActionLabel = "DNS update";
        root.wifiActionProc.command = [
            "sh",
            "-c",
            "con=\"$1\"; dns=\"$2\"; ign=\"$3\"; dev=\"$4\"; " +
            "nmcli connection modify \"$con\" ipv4.dns \"$dns\" ipv4.ignore-auto-dns \"$ign\" || exit $?; " +
            "if [ -n \"$dev\" ]; then nmcli device reapply \"$dev\" >/dev/null 2>&1 || nmcli connection up \"$con\" >/dev/null 2>&1; " +
            "else nmcli connection up \"$con\" >/dev/null 2>&1; fi",
            "--",
            cleanCon,
            dnsValue,
            ignoreFlag,
            cleanDev
        ];
        root.wifiActionProc.running = true;
    }

    function isUnnamedBleDevice(dev): bool {
        if (!dev || dev.paired || dev.connected)
            return false;
        const nm = String(dev.name || "").trim();
        if (nm.length === 0)
            return true;
        return /^([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}$/.test(nm);
    }

    function forgetWifiConnection(conName) {
        if (!conName || conName.length === 0 || root.wifiBusy || root.wifiActionProc.running)
            return;
        root.wifiBusy = true;
        root.wifiError = "";
        root._wifiActionLabel = "Forget network";
        root.wifiActionProc.command = ["nmcli", "connection", "delete", conName];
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

    function setBluetoothPower(enabled): void {
        if (!root.btAvailable || root.btBusy || root.btActionProc.running)
            return;
        const target = Boolean(enabled);
        root.btBusy = true;
        root.btError = "";
        root._btActionLabel = "Bluetooth power";
        root._btPendingPowerActive = true;
        root._btPendingPowerTarget = target;
        root.btActionProc.command = ["bluetoothctl", "power", target ? "on" : "off"];
        root.btActionProc.running = true;
    }

    function toggleBluetooth(): void {
        root.setBluetoothPower(!root.btPowered);
    }

    function toggleBtDiscoverable() {
        if (!root.btAvailable || !root.btPowered || root.btBusy || root.btActionProc.running)
            return;
        root.btBusy = true;
        root.btError = "";
        root._btActionLabel = "Discoverable mode";
        root.btActionProc.command = ["bluetoothctl", "discoverable", root.btDiscoverable ? "off" : "on"];
        root.btActionProc.running = true;
    }

    function toggleBtPairable() {
        if (!root.btAvailable || !root.btPowered || root.btBusy || root.btActionProc.running)
            return;
        root.btBusy = true;
        root.btError = "";
        root._btActionLabel = "Pairable mode";
        root.btActionProc.command = ["bluetoothctl", "pairable", root.btPairable ? "off" : "on"];
        root.btActionProc.running = true;
    }

    function scanBluetooth() {
        if (!root.btAvailable || !root.btPowered || root.btScanning || root.btScanProc.running)
            return;
        root.btScanning = true;
        root.btError = "";
        root.btScanProc.running = true;
    }

    function connectBtDevice(mac) {
        if (!root.btAvailable || !mac || root.btBusy || root.btActionProc.running)
            return;
        root.btBusy = true;
        root.btError = "";
        root._btActionLabel = "Connect device";
        root.btActionProc.command = ["bluetoothctl", "connect", mac];
        root.btActionProc.running = true;
    }

    function disconnectBtDevice(mac) {
        if (!root.btAvailable || !mac || root.btBusy || root.btActionProc.running)
            return;
        root.btBusy = true;
        root.btError = "";
        root._btActionLabel = "Disconnect device";
        root.btActionProc.command = ["bluetoothctl", "disconnect", mac];
        root.btActionProc.running = true;
    }

    function pairBtDevice(mac) {
        if (!root.btAvailable || !mac || root.btBusy || root.btActionProc.running)
            return;
        root.btBusy = true;
        root.btError = "";
        root._btActionLabel = "Pair device";
        root.btActionProc.command = ["bluetoothctl", "pair", mac];
        root.btActionProc.running = true;
    }

    function toggleBtTrust(mac, currentlyTrusted) {
        if (!root.btAvailable || !mac || root.btBusy || root.btActionProc.running)
            return;
        root.btBusy = true;
        root.btError = "";
        root._btActionLabel = currentlyTrusted ? "Untrust device" : "Trust device";
        root.btActionProc.command = ["bluetoothctl", currentlyTrusted ? "untrust" : "trust", mac];
        root.btActionProc.running = true;
    }

    function removeBtDevice(mac) {
        if (!root.btAvailable || !mac || root.btBusy || root.btActionProc.running)
            return;
        root.btBusy = true;
        root.btError = "";
        root._btActionLabel = "Remove device";
        root.btActionProc.command = ["bluetoothctl", "remove", mac];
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
            id: nmcliOut
            onStreamFinished: {
                const diySplit = nmcliOut.text.split("---DIY-HOTSPOT---");
                const modeSplit = (diySplit[1] || "").split("---MODE---");
                const sigSplit = (modeSplit[1] || "").split("---SIG---");
                const lines = (diySplit[0] || "").trim().split("\n");

                let hsActive = false;
                let hsSsid = "";
                let hsIface = "";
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
                    const parts = root._splitNmcliEscaped(lines[i]);
                    if (parts.length < 4)
                        continue;
                    const devName = parts[0];
                    const devType = parts[1];
                    const devState = parts[2];
                    const connName = parts.slice(3).join(":");
                    if (devState === "connected") {
                        if (devType === "wifi" && devName !== "ap0" && (hsIface.length === 0 || devName !== hsIface)) {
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
            id: netSpeedOut
            onStreamFinished: {
                const lines = netSpeedOut.text.trim().split("\n");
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
    // On-Demand Wi-Fi Processes
    // -------------------------------------------------------------------------
    readonly property Process wifiListProc: Process {
        stdout: StdioCollector {
            id: wifiListOut
            onStreamFinished: {
                const lines = wifiListOut.text.split("\n");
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

                    const fields = root._splitNmcliEscaped(raw);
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

    readonly property Process wifiDetailDevProc: Process {
        stdout: StdioCollector {
            id: wifiDetailDevOut
            onStreamFinished: {
                const lines = wifiDetailDevOut.text.split("\n");
                const dnsList = [];
                for (let i = 0; i < lines.length; i++) {
                    const line = lines[i].trim();
                    const colon = line.indexOf(":");
                    if (colon <= 0)
                        continue;
                    const key = line.slice(0, colon).trim();
                    const val = line.slice(colon + 1).trim();
                    if (val.length === 0)
                        continue;
                    if (key === "GENERAL.HWADDR")
                        root._tmpDetailMac = val;
                    else if (key.indexOf("IP4.ADDRESS") === 0 && root._tmpDetailIp4.length === 0)
                        root._tmpDetailIp4 = val;
                    else if (key === "IP4.GATEWAY" && root._tmpDetailGateway.length === 0)
                        root._tmpDetailGateway = val;
                    else if (key.indexOf("IP4.DNS") === 0 && dnsList.indexOf(val) === -1)
                        dnsList.push(val);
                }
                root._tmpDetailDns = dnsList.join(", ");
            }
        }
        onExited: {
            root._wifiDetailDevDone = true;
            root._commitWifiDetailsIfReady();
        }
    }

    readonly property Process wifiDetailLinkProc: Process {
        stdout: StdioCollector {
            id: wifiDetailLinkOut
            onStreamFinished: {
                const lines = wifiDetailLinkOut.text.split("\n");
                for (let i = 0; i < lines.length; i++) {
                    const line = lines[i].trim();
                    if (line.indexOf("yes:") !== 0)
                        continue;
                    const parts = root._splitNmcliEscaped(line);
                    if (parts.length >= 2)
                        root._tmpDetailFreq = parts[1].trim();
                    if (parts.length >= 3)
                        root._tmpDetailRate = parts[2].trim();
                    break;
                }
            }
        }
        onExited: {
            root._wifiDetailLinkDone = true;
            root._commitWifiDetailsIfReady();
        }
    }

    readonly property Process wifiDetailConProc: Process {
        stdout: StdioCollector {
            id: wifiDetailConOut
            onStreamFinished: {
                const lines = wifiDetailConOut.text.replace(/\r/g, "").split("\n");
                if (lines.length >= 1)
                    root._tmpDetailAutoconnect = lines[0].trim().toLowerCase() === "yes";
                if (lines.length >= 2) {
                    const m = lines[1].trim().toLowerCase();
                    root._tmpDetailMetered = (m === "yes" || m === "guess-yes");
                }
                if (lines.length >= 3)
                    root._tmpDetailProfileDns = lines[2].trim();
                if (lines.length >= 4)
                    root._tmpDetailIgnoreAutoDns = lines[3].trim().toLowerCase() === "yes";
            }
        }
        onExited: {
            root._wifiDetailConDone = true;
            root._commitWifiDetailsIfReady();
        }
    }

    readonly property Process savedWifiProc: Process {
        command: ["nmcli", "-t", "-f", "NAME,TYPE,AUTOCONNECT,AUTOCONNECT-PRIORITY", "connection", "show"]
        stdout: StdioCollector {
            id: savedWifiOut
            onStreamFinished: {
                const lines = savedWifiOut.text.split("\n");
                const list = [];
                for (let i = 0; i < lines.length; i++) {
                    const raw = lines[i];
                    if (!raw || raw.trim().length === 0)
                        continue;
                    const fields = root._splitNmcliEscaped(raw);
                    if (fields.length < 3)
                        continue;
                    const name = fields[0].trim();
                    const type = fields[1].trim();
                    if (type !== "802-11-wireless" || name.length === 0)
                        continue;
                    const autoconnect = fields[2].trim().toLowerCase() === "yes";
                    const prio = fields.length >= 4 ? (parseInt(fields[3].trim(), 10) || 0) : 0;
                    list.push({
                        name: name,
                        autoconnect: autoconnect,
                        priority: prio,
                        isActive: root.netType === "wifi" && root.netConnection === name
                    });
                }
                list.sort(function(a, b) {
                    if (a.isActive !== b.isActive)
                        return a.isActive ? -1 : 1;
                    return a.name.toLowerCase().localeCompare(b.name.toLowerCase());
                });
                root.savedWifiConnections = list;
            }
        }
        onExited: root.savedWifiLoading = false
    }

    readonly property Process wifiActionProc: Process {
        onExited: function(exitCode, exitStatus) {
            root.wifiBusy = false;
            if (exitCode !== 0)
                root.wifiError = (root._wifiActionLabel.length > 0 ? root._wifiActionLabel : "Wi-Fi operation") + " failed.";
            else
                root.wifiError = "";
            root.refresh();
            root.refreshWifi(false);
            root.refreshSavedWifi();
            if (root.netType === "wifi" && root.netDevice.length > 0)
                root.refreshActiveWifiDetails();
        }
    }

    // -------------------------------------------------------------------------
    // On-Demand Hotspot Processes
    // -------------------------------------------------------------------------
    readonly property Process hotspotDetailsProc: Process {
        stdout: StdioCollector {
            id: hotspotDetailsOut
            onStreamFinished: {
                const raw = hotspotDetailsOut.text.trim();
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
                        iface: String(parsed.iface || ""),
                        ip: String(parsed.ip || ""),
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

    // -------------------------------------------------------------------------
    // On-Demand Bluetooth Processes (adapter flags + per-device trust & battery)
    // -------------------------------------------------------------------------
    readonly property Process btRefreshProc: Process {
        command: [
            "sh",
            "-c",
            "if ! command -v bluetoothctl >/dev/null 2>&1; then echo 'BT_MISSING'; exit 0; fi; " +
            "show_out=$(bluetoothctl show 2>/dev/null || true); " +
            "if ! printf '%s\\n' \"$show_out\" | grep -q '^Controller '; then echo 'BT_NO_CTRL'; exit 0; fi; " +
            "if printf '%s\\n' \"$show_out\" | grep -q 'Powered: yes'; then powered=1; else powered=0; fi; " +
            "if printf '%s\\n' \"$show_out\" | grep -q 'Discoverable: yes'; then disc=1; else disc=0; fi; " +
            "if printf '%s\\n' \"$show_out\" | grep -q 'Pairable: yes'; then pair=1; else pair=0; fi; " +
            "printf 'POWERED:%s\\nDISCOVERABLE:%s\\nPAIRABLE:%s\\n' \"$powered\" \"$disc\" \"$pair\"; " +
            "echo '---PAIRED---'; bluetoothctl devices Paired 2>/dev/null || true; " +
            "echo '---CONNECTED---'; bluetoothctl devices Connected 2>/dev/null || true; " +
            "echo '---ALL---'; all_out=$(bluetoothctl devices 2>/dev/null || true); printf '%s\\n' \"$all_out\"; " +
            "echo '---INFO---'; " +
            "if [ \"$powered\" = \"1\" ]; then " +
            "  printf '%s\\n' \"$all_out\" | awk '/^Device / {print $2}' | head -n 16 | while read -r mac; do " +
            "    [ -n \"$mac\" ] || continue; " +
            "    info=$(bluetoothctl info \"$mac\" 2>/dev/null || true); " +
            "    trusted=$(printf '%s\\n' \"$info\" | awk '/Trusted:/ {print $2; exit}'); " +
            "    bat=$(printf '%s\\n' \"$info\" | sed -n 's/.*Battery Percentage:.*(\\([0-9][0-9]*\\)).*/\\1/p' | head -n 1); " +
            "    printf '%s|%s|%s\\n' \"$mac\" \"${trusted:-no}\" \"${bat:--1}\"; " +
            "  done; " +
            "fi"
        ]
        stdout: StdioCollector {
            id: btRefreshOut
            onStreamFinished: {
                const raw = btRefreshOut.text.trim();
                if (raw.indexOf("BT_MISSING") === 0 || raw.indexOf("BT_NO_CTRL") === 0 || raw.length === 0) {
                    root.btAvailable = false;
                    root.btPowered = false;
                    root.btDiscoverable = false;
                    root.btPairable = false;
                    root.btDevices = [];
                    return;
                }

                root.btAvailable = true;
                const pairedSplit = raw.split("---PAIRED---");
                const connSplit = (pairedSplit[1] || "").split("---CONNECTED---");
                const allSplit = (connSplit[1] || "").split("---ALL---");
                const infoSplit = (allSplit[1] || "").split("---INFO---");

                const header = pairedSplit[0] || "";
                root.btPowered = header.indexOf("POWERED:1") !== -1;
                root.btDiscoverable = header.indexOf("DISCOVERABLE:1") !== -1;
                root.btPairable = header.indexOf("PAIRABLE:1") !== -1;

                const pairedSet = {};
                const connSet = {};
                const deviceMap = {};
                const trustedMap = {};
                const batteryMap = {};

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
                parseDeviceLines(infoSplit[0], null);

                const infoLines = (infoSplit[1] || "").trim().split("\n");
                for (let k = 0; k < infoLines.length; k++) {
                    const parts = infoLines[k].trim().split("|");
                    if (parts.length < 3)
                        continue;
                    const mac = parts[0].trim();
                    trustedMap[mac] = parts[1].trim().toLowerCase() === "yes";
                    const pct = parseInt(parts[2].trim(), 10);
                    batteryMap[mac] = (!isNaN(pct) && pct >= 0 && pct <= 100) ? pct : -1;
                }

                const list = [];
                const macs = Object.keys(deviceMap);
                for (let j = 0; j < macs.length; j++) {
                    const mac = macs[j];
                    list.push({
                        mac: mac,
                        name: deviceMap[mac],
                        paired: Boolean(pairedSet[mac]),
                        connected: Boolean(connSet[mac]),
                        trusted: Boolean(trustedMap[mac]),
                        battery: batteryMap[mac] !== undefined ? batteryMap[mac] : -1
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
            const wasPower = root._btPendingPowerActive;
            const powerTarget = root._btPendingPowerTarget;
            root._btPendingPowerActive = false;
            root.btBusy = false;
            if (exitCode !== 0) {
                root.btError = (root._btActionLabel.length > 0 ? root._btActionLabel : "Bluetooth action") + " failed.";
            } else {
                root.btError = "";
                if (wasPower)
                    StateOverrides.setNetwork("bluetoothPowered", powerTarget);
            }
            root.refreshBluetooth();
        }
    }

    readonly property Process btScanProc: Process {
        command: ["bluetoothctl", "--timeout", "10", "scan", "on"]
        onExited: function(exitCode, exitStatus) {
            root.btScanning = false;
            root.refreshBluetooth();
        }
    }
}
