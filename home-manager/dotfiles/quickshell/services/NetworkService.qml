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
        uuid: "",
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
        autoconnectPriority: 0,
        metered: false,
        ipv4Method: "auto",
        ipv4Addresses: "",
        ipv4Gateway: "",
        ipv6Method: "auto",
        clonedMac: "preserve",
        keyMgmt: ""
    })
    property bool savedWifiLoading: false
    property var savedWifiConnections: []

    // Ephemeral on-demand Wi-Fi PSK state (never logged or persisted)
    property string wifiRevealedPsk: ""
    property string wifiPskState: "hidden"
    property string wifiPskError: ""

    // On-demand Hotspot details & config state
    property bool hotspotBusy: false
    property bool hotspotSaving: false
    property string hotspotError: ""
    property bool hotspotPassLoading: false
    property bool hotspotPassLoaded: false
    property string hotspotCurrentPass: ""
    property bool hotspotConfExists: false
    property bool hotspotConfWritable: false
    property var hotspotDetails: ({
        active: false,
        ssid: "",
        band: "5",
        channel: 0,
        iface: "",
        ip: "",
        clients: []
    })

    signal hotspotConfigSaved(bool restarted)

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
    property string _wifiActionErrBuf: ""
    property bool _wifiActionErrDone: false
    property bool _wifiActionExited: false
    property int _wifiActionExitCode: -1
    property string _wifiDetailDevice: ""
    property string _wifiDetailConn: ""
    property bool _wifiDetailDevStreamDone: false
    property bool _wifiDetailDevExited: false
    property bool _wifiDetailLinkStreamDone: false
    property bool _wifiDetailLinkExited: false
    property bool _wifiDetailConStreamDone: false
    property bool _wifiDetailConExited: false
    property string _tmpDetailUuid: ""
    property string _tmpDetailIp4: ""
    property string _tmpDetailGateway: ""
    property string _tmpDetailDns: ""
    property string _tmpDetailProfileDns: ""
    property bool _tmpDetailIgnoreAutoDns: false
    property string _tmpDetailMac: ""
    property string _tmpDetailFreq: ""
    property string _tmpDetailRate: ""
    property bool _tmpDetailAutoconnect: true
    property int _tmpDetailAutoconnectPriority: 0
    property bool _tmpDetailMetered: false
    property string _tmpDetailIpv4Method: "auto"
    property string _tmpDetailIpv4Addresses: ""
    property string _tmpDetailIpv4Gateway: ""
    property string _tmpDetailIpv6Method: "auto"
    property string _tmpDetailClonedMac: "preserve"
    property string _tmpDetailKeyMgmt: ""
    property string _wifiPskBuf: ""
    property string _wifiPskErrBuf: ""
    property bool _wifiPskOutDone: false
    property bool _wifiPskErrDone: false
    property bool _wifiPskExited: false
    property int _wifiPskExitCode: -1
    property string _hsConfProbeBuf: ""
    property bool _hsConfProbeOutDone: false
    property bool _hsConfProbeExited: false
    property string _hsPassBuf: ""
    property bool _hsPassOutDone: false
    property bool _hsPassExited: false
    property int _hsPassExitCode: -1
    property bool _hsSaveRestartAfter: false
    property string _hsSavePendingPass: ""
    property string _hsSaveErrBuf: ""
    property bool _hsSaveErrDone: false
    property bool _hsSaveExited: false
    property int _hsSaveExitCode: -1
    property string _hsRestartErrBuf: ""
    property bool _hsRestartErrDone: false
    property bool _hsRestartExited: false
    property int _hsRestartExitCode: -1
    property string _btActionLabel: ""
    property bool _btPendingPowerActive: false
    property bool _btPendingPowerTarget: false

    function _isUuid(val): bool {
        return /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(String(val || "").trim());
    }

    function _startWifiAction(label, cmd): void {
        root.wifiBusy = true;
        root.wifiError = "";
        root._wifiActionLabel = label;
        root._wifiActionErrBuf = "";
        root._wifiActionErrDone = false;
        root._wifiActionExited = false;
        root._wifiActionExitCode = -1;
        root.wifiActionProc.command = cmd;
        root.wifiActionProc.running = true;
    }

    function _maybeFinishWifiAction(): void {
        if (!root._wifiActionErrDone || !root._wifiActionExited)
            return;
        const code = root._wifiActionExitCode;
        const errText = (root._wifiActionErrBuf || "").trim();
        const label = root._wifiActionLabel;
        root._wifiActionErrBuf = "";
        root._wifiActionErrDone = false;
        root._wifiActionExited = false;
        root._wifiActionExitCode = -1;
        root.wifiBusy = false;

        if (code !== 0) {
            const firstLine = errText.length > 0 ? errText.split("\n")[0].trim() : "";
            root.wifiError = firstLine.length > 0
                ? firstLine
                : ((label.length > 0 ? label : "Wi-Fi operation") + " failed.");
        } else {
            root.wifiError = "";
        }
        root.refresh();
        root.refreshWifi(false);
        root.refreshSavedWifi();
        if (root.netType === "wifi" && root.netDevice.length > 0)
            root.refreshActiveWifiDetails();
    }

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
                uuid: "",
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
                autoconnectPriority: 0,
                metered: false,
                ipv4Method: "auto",
                ipv4Addresses: "",
                ipv4Gateway: "",
                ipv6Method: "auto",
                clonedMac: "preserve",
                keyMgmt: ""
            };
            root.wifiDetailsLoading = false;
            return;
        }
        if (root.wifiDetailDevProc.running || root.wifiDetailLinkProc.running || root.wifiDetailConProc.running)
            return;

        root.wifiDetailsLoading = true;
        root._wifiDetailDevice = root.netDevice;
        root._wifiDetailConn = root.netConnection;
        root._wifiDetailDevStreamDone = false;
        root._wifiDetailDevExited = false;
        root._wifiDetailLinkStreamDone = false;
        root._wifiDetailLinkExited = false;
        root._wifiDetailConStreamDone = false;
        root._wifiDetailConExited = false;
        root._tmpDetailUuid = "";
        root._tmpDetailIp4 = "";
        root._tmpDetailGateway = "";
        root._tmpDetailDns = "";
        root._tmpDetailProfileDns = "";
        root._tmpDetailIgnoreAutoDns = false;
        root._tmpDetailMac = "";
        root._tmpDetailFreq = "";
        root._tmpDetailRate = "";
        root._tmpDetailAutoconnect = true;
        root._tmpDetailAutoconnectPriority = 0;
        root._tmpDetailMetered = false;
        root._tmpDetailIpv4Method = "auto";
        root._tmpDetailIpv4Addresses = "";
        root._tmpDetailIpv4Gateway = "";
        root._tmpDetailIpv6Method = "auto";
        root._tmpDetailClonedMac = "preserve";
        root._tmpDetailKeyMgmt = "";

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
            "nmcli", "-g",
            "connection.uuid,connection.autoconnect,connection.autoconnect-priority,connection.metered,ipv4.method,ipv4.addresses,ipv4.gateway,ipv4.dns,ipv4.ignore-auto-dns,ipv6.method,802-11-wireless.cloned-mac-address,802-11-wireless-security.key-mgmt",
            "connection", "show", root._wifiDetailConn
        ];

        root.wifiDetailDevProc.running = true;
        root.wifiDetailLinkProc.running = true;
        root.wifiDetailConProc.running = true;
    }

    function _commitWifiDetailsIfReady() {
        if (!root._wifiDetailDevStreamDone || !root._wifiDetailDevExited
            || !root._wifiDetailLinkStreamDone || !root._wifiDetailLinkExited
            || !root._wifiDetailConStreamDone || !root._wifiDetailConExited)
            return;
        const rawIp = root._tmpDetailIp4;
        const slashIdx = rawIp.indexOf("/");
        const cleanIp = slashIdx > 0 ? rawIp.slice(0, slashIdx) : rawIp;
        root.wifiActiveDetails = {
            uuid: root._tmpDetailUuid,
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
            autoconnectPriority: root._tmpDetailAutoconnectPriority,
            metered: root._tmpDetailMetered,
            ipv4Method: root._tmpDetailIpv4Method,
            ipv4Addresses: root._tmpDetailIpv4Addresses,
            ipv4Gateway: root._tmpDetailIpv4Gateway,
            ipv6Method: root._tmpDetailIpv6Method,
            clonedMac: root._tmpDetailClonedMac,
            keyMgmt: root._tmpDetailKeyMgmt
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
        const nextState = root.wifiEnabled ? "off" : "on";
        root._startWifiAction("Wi-Fi radio toggle", ["nmcli", "radio", "wifi", nextState]);
    }

    function connectWifi(ssid, password) {
        if (!ssid || ssid.length === 0 || root.wifiBusy || root.wifiActionProc.running)
            return;
        const cmd = (password && password.length > 0)
            ? ["nmcli", "device", "wifi", "connect", ssid, "password", password]
            : ["nmcli", "device", "wifi", "connect", ssid];
        root._startWifiAction("Wi-Fi connection", cmd);
    }

    function connectHiddenWifi(ssid, password) {
        const cleanSsid = (ssid || "").trim();
        if (cleanSsid.length === 0 || root.wifiBusy || root.wifiActionProc.running)
            return;
        const cmd = (password && password.length > 0)
            ? ["nmcli", "device", "wifi", "connect", cleanSsid, "password", password, "hidden", "yes"]
            : ["nmcli", "device", "wifi", "connect", cleanSsid, "hidden", "yes"];
        root._startWifiAction("hidden Wi-Fi connection", cmd);
    }

    function disconnectWifi() {
        if (root.wifiBusy || root.wifiActionProc.running)
            return;
        if (!root.netDevice || root.netDevice.length === 0)
            return;
        root._startWifiAction("Wi-Fi disconnect", ["nmcli", "device", "disconnect", root.netDevice]);
    }

    function setWifiAutoconnect(conName, enabled) {
        if (!conName || conName.length === 0 || root.wifiBusy || root.wifiActionProc.running)
            return;
        root._startWifiAction("Auto-connect update", [
            "nmcli", "connection", "modify", conName,
            "connection.autoconnect", enabled ? "yes" : "no"
        ]);
    }

    function setWifiMetered(conName, enabled) {
        if (!conName || conName.length === 0 || root.wifiBusy || root.wifiActionProc.running)
            return;
        root._startWifiAction("Metered mode update", [
            "nmcli", "connection", "modify", conName,
            "connection.metered", enabled ? "yes" : "no"
        ]);
    }

    function setWifiDns(conName, deviceName, dnsListStr, ignoreAutoDns): void {
        const cleanCon = (conName || "").trim();
        const cleanDev = (deviceName || root.netDevice || "").trim();
        if (cleanCon.length === 0 || root.wifiBusy || root.wifiActionProc.running)
            return;
        const rawTokens = String(dnsListStr || "").split(/[,\s]+/).filter(function(t) { return t.length > 0; });
        const dnsValue = rawTokens.join(",");
        const ignoreFlag = Boolean(ignoreAutoDns) && dnsValue.length > 0 ? "yes" : "no";

        root._startWifiAction("DNS update", [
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
        ]);
    }

    function setWifiIpv4(conUuidOrName, deviceName, method, addressCidr, gateway): void {
        const target = String(conUuidOrName || "").trim();
        const cleanDev = String(deviceName || root.netDevice || "").trim();
        const mode = String(method || "").trim().toLowerCase();
        if (target.length === 0 || (mode !== "auto" && mode !== "manual") || root.wifiBusy || root.wifiActionProc.running)
            return;
        const isUuid = root._isUuid(target) ? "1" : "0";
        const cidr = mode === "manual" ? String(addressCidr || "").trim() : "";
        const gw = mode === "manual" ? String(gateway || "").trim() : "";

        root._startWifiAction("IPv4 configuration update", [
            "sh",
            "-c",
            "is_uuid=\"$1\"; target=\"$2\"; mode=\"$3\"; cidr=\"$4\"; gw=\"$5\"; dev=\"$6\"; " +
            "if [ \"$is_uuid\" = \"1\" ]; then " +
            "  nmcli connection modify uuid \"$target\" ipv4.method \"$mode\" ipv4.addresses \"$cidr\" ipv4.gateway \"$gw\" || exit $?; " +
            "  if [ -n \"$dev\" ]; then nmcli device reapply \"$dev\" >/dev/null 2>&1 || nmcli connection up uuid \"$target\" >/dev/null 2>&1; " +
            "  else nmcli connection up uuid \"$target\" >/dev/null 2>&1; fi; " +
            "else " +
            "  nmcli connection modify \"$target\" ipv4.method \"$mode\" ipv4.addresses \"$cidr\" ipv4.gateway \"$gw\" || exit $?; " +
            "  if [ -n \"$dev\" ]; then nmcli device reapply \"$dev\" >/dev/null 2>&1 || nmcli connection up \"$target\" >/dev/null 2>&1; " +
            "  else nmcli connection up \"$target\" >/dev/null 2>&1; fi; " +
            "fi",
            "--",
            isUuid,
            target,
            mode,
            cidr,
            gw,
            cleanDev
        ]);
    }

    function setWifiClonedMac(conUuidOrName, deviceName, mode): void {
        const target = String(conUuidOrName || "").trim();
        const cleanDev = String(deviceName || root.netDevice || "").trim();
        const cleanMode = String(mode || "").trim().toLowerCase();
        if (target.length === 0
            || (cleanMode !== "preserve" && cleanMode !== "random" && cleanMode !== "stable")
            || root.wifiBusy || root.wifiActionProc.running)
            return;
        const isUuid = root._isUuid(target) ? "1" : "0";

        root._startWifiAction("MAC privacy update", [
            "sh",
            "-c",
            "is_uuid=\"$1\"; target=\"$2\"; mode=\"$3\"; dev=\"$4\"; " +
            "if [ \"$is_uuid\" = \"1\" ]; then " +
            "  nmcli connection modify uuid \"$target\" 802-11-wireless.cloned-mac-address \"$mode\" || exit $?; " +
            "  nmcli connection up uuid \"$target\" >/dev/null 2>&1 || ( [ -n \"$dev\" ] && nmcli device reapply \"$dev\" >/dev/null 2>&1 ); " +
            "else " +
            "  nmcli connection modify \"$target\" 802-11-wireless.cloned-mac-address \"$mode\" || exit $?; " +
            "  nmcli connection up \"$target\" >/dev/null 2>&1 || ( [ -n \"$dev\" ] && nmcli device reapply \"$dev\" >/dev/null 2>&1 ); " +
            "fi",
            "--",
            isUuid,
            target,
            cleanMode,
            cleanDev
        ]);
    }

    function setWifiIpv6Method(conUuidOrName, deviceName, method): void {
        const target = String(conUuidOrName || "").trim();
        const cleanDev = String(deviceName || root.netDevice || "").trim();
        const cleanMethod = String(method || "").trim().toLowerCase();
        if (target.length === 0
            || (cleanMethod !== "auto" && cleanMethod !== "disabled")
            || root.wifiBusy || root.wifiActionProc.running)
            return;
        const isUuid = root._isUuid(target) ? "1" : "0";

        root._startWifiAction("IPv6 mode update", [
            "sh",
            "-c",
            "is_uuid=\"$1\"; target=\"$2\"; method=\"$3\"; dev=\"$4\"; " +
            "if [ \"$is_uuid\" = \"1\" ]; then " +
            "  nmcli connection modify uuid \"$target\" ipv6.method \"$method\" || exit $?; " +
            "  if [ -n \"$dev\" ]; then nmcli device reapply \"$dev\" >/dev/null 2>&1 || nmcli connection up uuid \"$target\" >/dev/null 2>&1; " +
            "  else nmcli connection up uuid \"$target\" >/dev/null 2>&1; fi; " +
            "else " +
            "  nmcli connection modify \"$target\" ipv6.method \"$method\" || exit $?; " +
            "  if [ -n \"$dev\" ]; then nmcli device reapply \"$dev\" >/dev/null 2>&1 || nmcli connection up \"$target\" >/dev/null 2>&1; " +
            "  else nmcli connection up \"$target\" >/dev/null 2>&1; fi; " +
            "fi",
            "--",
            isUuid,
            target,
            cleanMethod,
            cleanDev
        ]);
    }

    function setWifiAutoconnectPriority(conUuidOrName, priority): void {
        const target = String(conUuidOrName || "").trim();
        if (target.length === 0 || root.wifiBusy || root.wifiActionProc.running)
            return;
        const clamped = Math.max(-10, Math.min(100, Math.round(Number(priority) || 0)));
        const cmd = root._isUuid(target)
            ? ["nmcli", "connection", "modify", "uuid", target, "connection.autoconnect-priority", String(clamped)]
            : ["nmcli", "connection", "modify", target, "connection.autoconnect-priority", String(clamped)];
        root._startWifiAction("Auto-connect priority update", cmd);
    }

    function fetchWifiPassword(conUuidOrName): void {
        const target = String(conUuidOrName || "").trim();
        if (target.length === 0 || root.wifiPskProc.running)
            return;
        root.wifiRevealedPsk = "";
        root.wifiPskError = "";
        root.wifiPskState = "loading";
        root._wifiPskBuf = "";
        root._wifiPskErrBuf = "";
        root._wifiPskOutDone = false;
        root._wifiPskErrDone = false;
        root._wifiPskExited = false;
        root._wifiPskExitCode = -1;
        root.wifiPskProc.command = root._isUuid(target)
            ? ["nmcli", "-s", "-g", "802-11-wireless-security.psk", "connection", "show", "uuid", target]
            : ["nmcli", "-s", "-g", "802-11-wireless-security.psk", "connection", "show", target];
        root.wifiPskProc.running = true;
    }

    function _maybeFinishWifiPsk(): void {
        if (!root._wifiPskOutDone || !root._wifiPskErrDone || !root._wifiPskExited)
            return;
        const outText = (root._wifiPskBuf || "").replace(/\r/g, "").trim();
        const errText = (root._wifiPskErrBuf || "").trim();
        const code = root._wifiPskExitCode;
        root._wifiPskBuf = "";
        root._wifiPskErrBuf = "";
        root._wifiPskOutDone = false;
        root._wifiPskErrDone = false;
        root._wifiPskExited = false;
        root._wifiPskExitCode = -1;

        if (code !== 0) {
            root.wifiRevealedPsk = "";
            root.wifiPskState = "error";
            root.wifiPskError = errText.length > 0 ? errText.split("\n")[0].trim() : "Unable to retrieve Wi-Fi password.";
        } else if (outText.length === 0) {
            root.wifiRevealedPsk = "";
            root.wifiPskState = "empty";
            root.wifiPskError = "";
        } else {
            root.wifiRevealedPsk = outText;
            root.wifiPskState = "shown";
            root.wifiPskError = "";
        }
    }

    function clearWifiPassword(): void {
        root.wifiRevealedPsk = "";
        root.wifiPskState = "hidden";
        root.wifiPskError = "";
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
        root._startWifiAction("Forget network", ["nmcli", "connection", "delete", conName]);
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

    function probeHotspotConfig(): void {
        if (root.hotspotConfProbeProc.running)
            return;
        root._hsConfProbeBuf = "";
        root._hsConfProbeOutDone = false;
        root._hsConfProbeExited = false;
        root.hotspotConfProbeProc.running = true;
    }

    function _maybeFinishHotspotConfProbe(): void {
        if (!root._hsConfProbeOutDone || !root._hsConfProbeExited)
            return;
        const txt = root._hsConfProbeBuf || "";
        root._hsConfProbeBuf = "";
        root._hsConfProbeOutDone = false;
        root._hsConfProbeExited = false;
        root.hotspotConfExists = txt.indexOf("EXISTS=1") !== -1;
        root.hotspotConfWritable = txt.indexOf("WRITABLE=1") !== -1;
    }

    function loadHotspotPassword(): void {
        if (!EnvConfig.hasHotspot || root.hotspotPassProc.running)
            return;
        root.hotspotPassLoading = true;
        root._hsPassBuf = "";
        root._hsPassOutDone = false;
        root._hsPassExited = false;
        root._hsPassExitCode = -1;
        root.hotspotPassProc.command = ["sudo", "-n", EnvConfig.hotspotPath, "password"];
        root.hotspotPassProc.running = true;
    }

    function _maybeFinishHotspotPass(): void {
        if (!root._hsPassOutDone || !root._hsPassExited)
            return;
        const txt = (root._hsPassBuf || "").replace(/\r/g, "").replace(/\n+$/, "");
        const code = root._hsPassExitCode;
        root._hsPassBuf = "";
        root._hsPassOutDone = false;
        root._hsPassExited = false;
        root._hsPassExitCode = -1;
        root.hotspotPassLoading = false;
        if (code === 0 && txt.length > 0) {
            root.hotspotCurrentPass = txt;
            root.hotspotPassLoaded = true;
        } else {
            root.hotspotCurrentPass = "";
            root.hotspotPassLoaded = false;
        }
    }

    function clearHotspotPassword(): void {
        root.hotspotCurrentPass = "";
        root.hotspotPassLoaded = false;
    }

    function saveHotspotConfig(ssid, passphrase, band, restartAfter): void {
        if (root.hotspotSaving || root.hotspotSaveProc.running || root.hotspotRestartProc.running)
            return;
        const cleanSsid = String(ssid || "").trim();
        const cleanPass = String(passphrase || "");
        const cleanBand = (String(band || "") === "2.4") ? "2.4" : "5";

        const pyScript = [
            "import os, stat, sys, tempfile",
            "conf_path, new_ssid, new_pass, new_band = sys.argv[1:5]",
            "prefer_5 = '1' if new_band == '5' else '0'",
            "updates = {",
            "    'SSID': new_ssid,",
            "    'FREQ_BAND': new_band,",
            "    'PREFER_5GHZ': prefer_5,",
            "    'P2P_GO_5GHZ': prefer_5,",
            "}",
            "if len(new_pass) > 0:",
            "    updates['PASSPHRASE'] = new_pass",
            "existing_lines = []",
            "orig_stat = None",
            "has_existing_pass = False",
            "if os.path.exists(conf_path):",
            "    orig_stat = os.stat(conf_path)",
            "    with open(conf_path, 'r', encoding='utf-8') as f:",
            "        existing_lines = f.readlines()",
            "    for ln in existing_lines:",
            "        s = ln.strip()",
            "        if s.startswith('PASSPHRASE='):",
            "            has_existing_pass = True",
            "if 'PASSPHRASE' not in updates and not has_existing_pass:",
            "    sys.stderr.write('Passphrase is required for new hotspot configuration\\n')",
            "    sys.exit(2)",
            "seen = set()",
            "out_lines = []",
            "for ln in existing_lines:",
            "    stripped = ln.strip()",
            "    if not stripped or stripped.startswith('#') or '=' not in stripped:",
            "        out_lines.append(ln)",
            "        continue",
            "    key = stripped.split('=', 1)[0].strip()",
            "    if key in updates:",
            "        out_lines.append(f'{key}=\"{updates[key]}\"\\n')",
            "        seen.add(key)",
            "    else:",
            "        out_lines.append(ln)",
            "for key in ('SSID', 'PASSPHRASE', 'FREQ_BAND', 'PREFER_5GHZ', 'P2P_GO_5GHZ'):",
            "    if key in updates and key not in seen:",
            "        out_lines.append(f'{key}=\"{updates[key]}\"\\n')",
            "conf_dir = os.path.dirname(conf_path) or '.'",
            "tmp_path = None",
            "try:",
            "    with tempfile.NamedTemporaryFile(mode='w', encoding='utf-8', dir=conf_dir, prefix='.diy-hotspot.conf.', delete=False) as tf:",
            "        tmp_path = tf.name",
            "        tf.writelines(out_lines)",
            "        tf.flush()",
            "        os.fsync(tf.fileno())",
            "    if orig_stat is not None:",
            "        os.chmod(tmp_path, stat.S_IMODE(orig_stat.st_mode))",
            "        try:",
            "            os.chown(tmp_path, orig_stat.st_uid, orig_stat.st_gid)",
            "        except PermissionError:",
            "            pass",
            "    else:",
            "        os.chmod(tmp_path, 0o600)",
            "    os.replace(tmp_path, conf_path)",
            "    tmp_path = None",
            "finally:",
            "    if tmp_path and os.path.exists(tmp_path):",
            "        try:",
            "            os.unlink(tmp_path)",
            "        except OSError:",
            "            pass"
        ].join("\n");

        root.hotspotSaving = true;
        root.hotspotError = "";
        root._hsSaveRestartAfter = Boolean(restartAfter);
        root._hsSavePendingPass = cleanPass;
        root._hsSaveErrBuf = "";
        root._hsSaveErrDone = false;
        root._hsSaveExited = false;
        root._hsSaveExitCode = -1;

        const baseCmd = ["python3", "-c", pyScript, "/etc/diy-hotspot.conf", cleanSsid, cleanPass, cleanBand];
        root.hotspotSaveProc.command = root.hotspotConfWritable ? baseCmd : ["pkexec"].concat(baseCmd);
        root.hotspotSaveProc.running = true;
    }

    function _maybeFinishHotspotSave(): void {
        if (!root._hsSaveErrDone || !root._hsSaveExited)
            return;
        const code = root._hsSaveExitCode;
        const errText = (root._hsSaveErrBuf || "").trim();
        const wantRestart = root._hsSaveRestartAfter;
        const pendingPass = root._hsSavePendingPass;
        root._hsSaveErrBuf = "";
        root._hsSaveErrDone = false;
        root._hsSaveExited = false;
        root._hsSaveExitCode = -1;
        root._hsSaveRestartAfter = false;
        root._hsSavePendingPass = "";

        if (code === 126 || code === 127) {
            root.hotspotSaving = false;
            root.hotspotError = "Authorization cancelled.";
            return;
        }
        if (code !== 0) {
            root.hotspotSaving = false;
            const detail = errText.length > 0 ? errText.split("\n")[0].trim() : ("exit code " + code);
            root.hotspotError = "Failed to save hotspot configuration: " + detail;
            return;
        }

        if (pendingPass.length > 0) {
            root.hotspotCurrentPass = pendingPass;
            root.hotspotPassLoaded = true;
        }
        root.hotspotConfExists = true;

        if (wantRestart && root.hotspotActive && EnvConfig.hasHotspot) {
            root._hsRestartErrBuf = "";
            root._hsRestartErrDone = false;
            root._hsRestartExited = false;
            root._hsRestartExitCode = -1;
            root.hotspotRestartProc.command = [
                "sh", "-c",
                "sudo -n \"$1\" stop >/dev/null 2>&1; sudo -n \"$1\" start",
                "--",
                EnvConfig.hotspotPath
            ];
            root.hotspotRestartProc.running = true;
        } else {
            root.hotspotSaving = false;
            root.hotspotError = "";
            root.refresh();
            root.refreshHotspotDetails();
            root.hotspotConfigSaved(false);
        }
    }

    function _maybeFinishHotspotRestart(): void {
        if (!root._hsRestartErrDone || !root._hsRestartExited)
            return;
        const code = root._hsRestartExitCode;
        const errText = (root._hsRestartErrBuf || "").trim();
        root._hsRestartErrBuf = "";
        root._hsRestartErrDone = false;
        root._hsRestartExited = false;
        root._hsRestartExitCode = -1;
        root.hotspotSaving = false;

        if (code !== 0) {
            const detail = errText.length > 0 ? errText.split("\n")[0].trim() : ("exit code " + code);
            root.hotspotError = "Saved config, but failed to restart hotspot: " + detail;
        } else {
            root.hotspotError = "";
            root.hotspotConfigSaved(true);
        }
        root.refresh();
        root.refreshHotspotDetails();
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
                root._wifiDetailDevStreamDone = true;
                root._commitWifiDetailsIfReady();
            }
        }
        onExited: {
            root._wifiDetailDevExited = true;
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
                root._wifiDetailLinkStreamDone = true;
                root._commitWifiDetailsIfReady();
            }
        }
        onExited: {
            root._wifiDetailLinkExited = true;
            root._commitWifiDetailsIfReady();
        }
    }

    readonly property Process wifiDetailConProc: Process {
        stdout: StdioCollector {
            id: wifiDetailConOut
            onStreamFinished: {
                const lines = wifiDetailConOut.text.replace(/\r/g, "").split("\n");
                if (lines.length >= 1)
                    root._tmpDetailUuid = lines[0].trim();
                if (lines.length >= 2)
                    root._tmpDetailAutoconnect = lines[1].trim().toLowerCase() === "yes";
                if (lines.length >= 3)
                    root._tmpDetailAutoconnectPriority = parseInt(lines[2].trim(), 10) || 0;
                if (lines.length >= 4) {
                    const m = lines[3].trim().toLowerCase();
                    root._tmpDetailMetered = (m === "yes" || m === "guess-yes");
                }
                if (lines.length >= 5) {
                    const m4 = lines[4].trim().toLowerCase();
                    root._tmpDetailIpv4Method = (m4 === "manual") ? "manual" : "auto";
                }
                if (lines.length >= 6)
                    root._tmpDetailIpv4Addresses = lines[5].trim();
                if (lines.length >= 7)
                    root._tmpDetailIpv4Gateway = lines[6].trim();
                if (lines.length >= 8)
                    root._tmpDetailProfileDns = lines[7].trim();
                if (lines.length >= 9)
                    root._tmpDetailIgnoreAutoDns = lines[8].trim().toLowerCase() === "yes";
                if (lines.length >= 10) {
                    const m6 = lines[9].trim().toLowerCase();
                    root._tmpDetailIpv6Method = (m6 === "disabled" || m6 === "ignore") ? "disabled" : "auto";
                }
                if (lines.length >= 11) {
                    const cm = lines[10].trim().toLowerCase();
                    if (cm === "random")
                        root._tmpDetailClonedMac = "random";
                    else if (cm === "stable")
                        root._tmpDetailClonedMac = "stable";
                    else
                        root._tmpDetailClonedMac = "preserve";
                }
                if (lines.length >= 12)
                    root._tmpDetailKeyMgmt = lines[11].trim().toLowerCase();
                root._wifiDetailConStreamDone = true;
                root._commitWifiDetailsIfReady();
            }
        }
        onExited: {
            root._wifiDetailConExited = true;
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
        stderr: StdioCollector {
            id: wifiActionErr
            onStreamFinished: {
                root._wifiActionErrBuf = wifiActionErr.text;
                root._wifiActionErrDone = true;
                root._maybeFinishWifiAction();
            }
        }
        onExited: function(exitCode, exitStatus) {
            root._wifiActionExitCode = exitCode;
            root._wifiActionExited = true;
            root._maybeFinishWifiAction();
        }
    }

    readonly property Process wifiPskProc: Process {
        stdout: StdioCollector {
            id: wifiPskOut
            onStreamFinished: {
                root._wifiPskBuf = wifiPskOut.text;
                root._wifiPskOutDone = true;
                root._maybeFinishWifiPsk();
            }
        }
        stderr: StdioCollector {
            id: wifiPskErr
            onStreamFinished: {
                root._wifiPskErrBuf = wifiPskErr.text;
                root._wifiPskErrDone = true;
                root._maybeFinishWifiPsk();
            }
        }
        onExited: function(exitCode, exitStatus) {
            root._wifiPskExitCode = exitCode;
            root._wifiPskExited = true;
            root._maybeFinishWifiPsk();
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

    readonly property Process hotspotConfProbeProc: Process {
        command: [
            "sh", "-c",
            "[ -f /etc/diy-hotspot.conf ] && echo 'EXISTS=1' || echo 'EXISTS=0'; " +
            "[ -w /etc/diy-hotspot.conf ] && echo 'WRITABLE=1' || echo 'WRITABLE=0'"
        ]
        stdout: StdioCollector {
            id: hotspotConfProbeOut
            onStreamFinished: {
                root._hsConfProbeBuf = hotspotConfProbeOut.text;
                root._hsConfProbeOutDone = true;
                root._maybeFinishHotspotConfProbe();
            }
        }
        onExited: {
            root._hsConfProbeExited = true;
            root._maybeFinishHotspotConfProbe();
        }
    }

    readonly property Process hotspotPassProc: Process {
        stdout: StdioCollector {
            id: hotspotPassOut
            onStreamFinished: {
                root._hsPassBuf = hotspotPassOut.text;
                root._hsPassOutDone = true;
                root._maybeFinishHotspotPass();
            }
        }
        onExited: function(exitCode, exitStatus) {
            root._hsPassExitCode = exitCode;
            root._hsPassExited = true;
            root._maybeFinishHotspotPass();
        }
    }

    readonly property Process hotspotSaveProc: Process {
        stderr: StdioCollector {
            id: hotspotSaveErr
            onStreamFinished: {
                root._hsSaveErrBuf = hotspotSaveErr.text;
                root._hsSaveErrDone = true;
                root._maybeFinishHotspotSave();
            }
        }
        onExited: function(exitCode, exitStatus) {
            root._hsSaveExitCode = exitCode;
            root._hsSaveExited = true;
            root._maybeFinishHotspotSave();
        }
    }

    readonly property Process hotspotRestartProc: Process {
        stderr: StdioCollector {
            id: hotspotRestartErr
            onStreamFinished: {
                root._hsRestartErrBuf = hotspotRestartErr.text;
                root._hsRestartErrDone = true;
                root._maybeFinishHotspotRestart();
            }
        }
        onExited: function(exitCode, exitStatus) {
            root._hsRestartExitCode = exitCode;
            root._hsRestartExited = true;
            root._maybeFinishHotspotRestart();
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
