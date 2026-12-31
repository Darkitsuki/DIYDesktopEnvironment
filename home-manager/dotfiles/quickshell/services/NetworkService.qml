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
    property string activeWifiIpv6Address: ""
    property string activeWifiIpv6AddressClean: ""
    property string activeWifiIpv6Gateway: ""
    property string activeWifiIpv6Dns: ""
    property string activeWifiIpv6Method: "auto"
    property string activeWifiIpv6ManualAddr: ""
    property string activeWifiIpv6ManualGw: ""
    property string activeWifiIpv6ConfigDns: ""
    property bool activeWifiIpv6IgnoreAutoDns: false
    property string activeWifiBand: ""
    property string activeWifiPinnedBssid: ""
    property var activeWifiSameSsidAps: []
    property string wifiBandNotice: ""
    property bool wifiQualityTesting: false
    property string wifiQualityMode: ""
    property string wifiQualityError: ""
    property var wifiQualityResult: ({
        tested: false,
        mode: "",
        rating: "",
        signalDbm: 0,
        signalPct: 0,
        txRate: "",
        rxRate: "",
        gwHost: "",
        gwRttMs: -1,
        gwJitterMs: -1,
        gwLossPct: -1,
        inetRttMs: -1,
        inetJitterMs: -1,
        inetLossPct: -1,
        downMbps: -1,
        upMbps: -1,
        downBytes: 0,
        upBytes: 0,
        testedAt: ""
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
    property string btAlias: ""
    property int btDiscoverableTimeout: 180
    property bool btScanning: false
    property bool btBusy: false
    property string btError: ""
    property var btDevices: []
    property bool hideUnnamedBle: true
    property bool pactlAvailable: false
    property bool btAudioCardsLoading: false
    property var btAudioCards: ({})

    // Hoisted helper state for Process callbacks (Qt6 qmllint safe)
    property string _wifiActionLabel: ""
    property var _wifiActionQueue: []
    property var _wifiActionFallbackCmd: null
    property var _pendingWifiActionCmd: null
    property var _pendingWifiActionFallback: null
    property bool _refreshDetailsAfterNextPoll: false
    property bool _rerunNmcliAfterFinish: false
    property bool _wifiDetailsRefreshQueued: false
    property string _pendingPreferredBand: ""
    property string _wifiActionErrBuf: ""
    property bool _wifiActionErrDone: false
    property bool _wifiActionExited: false
    property int _wifiActionExitCode: -1
    property string _wifiDetailDevice: ""
    property string _wifiDetailConn: ""
    property bool _wifiDetailRescanPending: false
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
    property string _tmpDetailIp6: ""
    property string _tmpDetailIp6Gateway: ""
    property string _tmpDetailIp6Dns: ""
    property string _tmpDetailIpv6Addresses: ""
    property string _tmpDetailIpv6Gateway: ""
    property string _tmpDetailIpv6ConfigDns: ""
    property bool _tmpDetailIpv6IgnoreAutoDns: false
    property string _tmpDetailSsid: ""
    property string _tmpDetailBand: ""
    property string _tmpDetailPinnedBssid: ""
    property var _tmpScannedAps: []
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
    property string _wifiQualityOutBuf: ""
    property string _wifiQualityErrBuf: ""
    property bool _wifiQualityOutDone: false
    property bool _wifiQualityErrDone: false
    property bool _wifiQualityExited: false
    property int _wifiQualityExitCode: -1
    property bool _wifiQualityCancelled: false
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
    property string _btActionErrBuf: ""
    property bool _btActionErrDone: false
    property bool _btActionExited: false
    property int _btActionExitCode: -1
    property bool _btActionRefreshAudio: false
    property bool _btPendingPowerActive: false
    property bool _btPendingPowerTarget: false
    property string _btRefreshBuf: ""
    property bool _btRefreshOutDone: false
    property bool _btRefreshExited: false
    property string _btAudioBuf: ""
    property bool _btAudioOutDone: false
    property bool _btAudioExited: false
    property int _btAudioExitCode: -1

    function _isUuid(val): bool {
        return /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(String(val || "").trim());
    }

    function isValidIpv6(addr: string): bool {
        const s = String(addr || "").trim();
        if (s.length === 0 || s.length > 39)
            return false;
        if (/[^0-9a-fA-F:]/.test(s))
            return false;
        if (s.indexOf(":::") !== -1)
            return false;
        const dblIdx = s.indexOf("::");
        if (dblIdx !== -1) {
            if (s.indexOf("::", dblIdx + 2) !== -1)
                return false;
            const leftStr = s.slice(0, dblIdx);
            const rightStr = s.slice(dblIdx + 2);
            const left = leftStr.length > 0 ? leftStr.split(":") : [];
            const right = rightStr.length > 0 ? rightStr.split(":") : [];
            if (left.length + right.length >= 8)
                return false;
            for (let i = 0; i < left.length; i++) {
                if (!/^[0-9a-fA-F]{1,4}$/.test(left[i]))
                    return false;
            }
            for (let j = 0; j < right.length; j++) {
                if (!/^[0-9a-fA-F]{1,4}$/.test(right[j]))
                    return false;
            }
            return true;
        }
        const groups = s.split(":");
        if (groups.length !== 8)
            return false;
        for (let k = 0; k < groups.length; k++) {
            if (!/^[0-9a-fA-F]{1,4}$/.test(groups[k]))
                return false;
        }
        return true;
    }

    function isValidIpv6Cidr(raw: string): bool {
        const s = String(raw || "").trim();
        const parts = s.split("/");
        if (parts.length !== 2)
            return false;
        if (!root.isValidIpv6(parts[0]))
            return false;
        if (!/^\d{1,3}$/.test(parts[1]))
            return false;
        const prefix = parseInt(parts[1], 10);
        return !isNaN(prefix) && prefix >= 0 && prefix <= 128;
    }

    function isValidMacAddress(mac: string): bool {
        return /^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$/.test(String(mac || "").trim());
    }

    function _bandLabelFromFreqMhz(freqMhz: int): string {
        if (freqMhz >= 5925 && freqMhz <= 7125)
            return "6 GHz";
        if (freqMhz >= 4900 && freqMhz < 5925)
            return "5 GHz";
        if (freqMhz >= 2400 && freqMhz < 2500)
            return "2.4 GHz";
        return "";
    }

    function _bandRank(bandLabel: string): int {
        if (bandLabel === "6 GHz")
            return 3;
        if (bandLabel === "5 GHz")
            return 2;
        if (bandLabel === "2.4 GHz")
            return 1;
        return 0;
    }

    function _bandMatchesLock(bandLabel: string, lockCode: string): bool {
        if (lockCode === "a")
            return bandLabel === "5 GHz";
        if (lockCode === "bg")
            return bandLabel === "2.4 GHz";
        return true;
    }

    function _launchWifiActionStep(cmd: var, fallbackCmd: var): void {
        root._wifiActionFallbackCmd = fallbackCmd || null;
        root._wifiActionErrBuf = "";
        root._wifiActionErrDone = false;
        root._wifiActionExited = false;
        root._wifiActionExitCode = -1;
        root.wifiActionProc.command = cmd;
        root.wifiActionProc.running = true;
    }

    function _startWifiActionQueue(label: string, steps: var): void {
        if (!steps || typeof steps.length !== "number" || steps.length === 0)
            return;
        root.wifiBusy = true;
        root.wifiError = "";
        root._wifiActionLabel = label;
        const first = steps[0];
        root._wifiActionQueue = steps.slice(1);
        root._launchWifiActionStep(first.cmd, first.fallbackCmd || null);
    }

    function _startWifiAction(label, cmd): void {
        root._startWifiActionQueue(label, [{ cmd: cmd, fallbackCmd: null }]);
    }

    function _maybeFinishWifiAction(): void {
        if (!root._wifiActionErrDone || !root._wifiActionExited)
            return;
        const code = root._wifiActionExitCode;
        const errText = (root._wifiActionErrBuf || "").trim();
        const label = root._wifiActionLabel;
        const fallbackCmd = root._wifiActionFallbackCmd;
        root._wifiActionErrBuf = "";
        root._wifiActionErrDone = false;
        root._wifiActionExited = false;
        root._wifiActionExitCode = -1;

        if (code !== 0 && fallbackCmd !== null) {
            root._pendingWifiActionCmd = fallbackCmd;
            root._pendingWifiActionFallback = null;
            root.wifiActionNextTimer.restart();
            return;
        }
        if (code === 0 && root._wifiActionQueue.length > 0) {
            const nextStep = root._wifiActionQueue[0];
            root._wifiActionQueue = root._wifiActionQueue.slice(1);
            root._pendingWifiActionCmd = nextStep.cmd;
            root._pendingWifiActionFallback = nextStep.fallbackCmd || null;
            root.wifiActionNextTimer.restart();
            return;
        }

        root._wifiActionQueue = [];
        root._wifiActionFallbackCmd = null;
        root._pendingWifiActionCmd = null;
        root._pendingWifiActionFallback = null;
        root.wifiBusy = false;

        if (code !== 0) {
            const firstLine = errText.length > 0 ? errText.split("\n")[0].trim() : "";
            root.wifiError = firstLine.length > 0
                ? firstLine
                : ((label.length > 0 ? label : "Wi-Fi operation") + " failed.");
            root.wifiBandNoticeTimer.stop();
            root.wifiBandNotice = "";
            root._pendingPreferredBand = "";
        } else {
            root.wifiError = "";
            if (root._pendingPreferredBand.length === 0) {
                root.wifiBandNoticeTimer.stop();
                root.wifiBandNotice = "";
            }
            root._refreshDetailsAfterNextPoll = true;
        }
        if (root.nmcliProcess.running)
            root._rerunNmcliAfterFinish = true;
        else
            root.refresh();
        root.refreshWifi(false);
        root.refreshSavedWifi();
        if (root.netType === "wifi" && root.netDevice.length > 0 && root.netConnection.length > 0)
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

    function rescanActiveWifiDetails(): void {
        root._wifiDetailRescanPending = true;
        root.refreshActiveWifiDetails();
    }

    function refreshActiveWifiDetails(): void {
        if (root.netType !== "wifi" || root.netDevice.length === 0 || root.netConnection.length === 0) {
            root._wifiDetailRescanPending = false;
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
            root.activeWifiIpv6Address = "";
            root.activeWifiIpv6AddressClean = "";
            root.activeWifiIpv6Gateway = "";
            root.activeWifiIpv6Dns = "";
            root.activeWifiIpv6Method = "auto";
            root.activeWifiIpv6ManualAddr = "";
            root.activeWifiIpv6ManualGw = "";
            root.activeWifiIpv6ConfigDns = "";
            root.activeWifiIpv6IgnoreAutoDns = false;
            root.activeWifiBand = "";
            root.activeWifiPinnedBssid = "";
            root.activeWifiSameSsidAps = [];
            root.wifiBandNotice = "";
            root.cancelWifiQualityTest();
            root.clearWifiQualityResult();
            root.wifiDetailsLoading = false;
            return;
        }
        if (root.wifiDetailDevProc.running || root.wifiDetailLinkProc.running || root.wifiDetailConProc.running) {
            root._wifiDetailsRefreshQueued = true;
            return;
        }

        const rescanFlag = root._wifiDetailRescanPending ? "yes" : "no";
        root._wifiDetailRescanPending = false;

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
        root._tmpDetailIp6 = "";
        root._tmpDetailIp6Gateway = "";
        root._tmpDetailIp6Dns = "";
        root._tmpDetailIpv6Addresses = "";
        root._tmpDetailIpv6Gateway = "";
        root._tmpDetailIpv6ConfigDns = "";
        root._tmpDetailIpv6IgnoreAutoDns = false;
        root._tmpDetailSsid = "";
        root._tmpDetailBand = "";
        root._tmpDetailPinnedBssid = "";
        root._tmpScannedAps = [];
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
            "GENERAL.DEVICE,GENERAL.HWADDR,IP4.ADDRESS,IP4.GATEWAY,IP4.DNS,IP6.ADDRESS,IP6.GATEWAY,IP6.DNS",
            "device", "show", root._wifiDetailDevice
        ];
        root.wifiDetailLinkProc.command = [
            "nmcli", "-t", "-f", "ACTIVE,IN-USE,SSID,BSSID,FREQ,CHAN,SIGNAL,RATE",
            "device", "wifi", "list", "--rescan", rescanFlag
        ];
        const conSelector = root._isUuid(root._wifiDetailConn)
            ? ["uuid", root._wifiDetailConn]
            : ["id", root._wifiDetailConn];
        root.wifiDetailConProc.command = [
            "nmcli", "-t", "-f",
            "connection.uuid,connection.autoconnect,connection.autoconnect-priority,connection.metered,ipv4.method,ipv4.addresses,ipv4.gateway,ipv4.dns,ipv4.ignore-auto-dns,ipv6.method,ipv6.addresses,ipv6.gateway,ipv6.dns,ipv6.ignore-auto-dns,802-11-wireless.ssid,802-11-wireless.band,802-11-wireless.bssid,802-11-wireless.cloned-mac-address,802-11-wireless-security.key-mgmt",
            "connection", "show"
        ].concat(conSelector);

        root.wifiDetailDevProc.running = true;
        root.wifiDetailLinkProc.running = true;
        root.wifiDetailConProc.running = true;
    }

    function _commitWifiDetailsIfReady(): void {
        if (!root._wifiDetailDevStreamDone || !root._wifiDetailDevExited
            || !root._wifiDetailLinkStreamDone || !root._wifiDetailLinkExited
            || !root._wifiDetailConStreamDone || !root._wifiDetailConExited)
            return;
        const rawIp = root._tmpDetailIp4;
        const slashIdx = rawIp.indexOf("/");
        const cleanIp = slashIdx > 0 ? rawIp.slice(0, slashIdx) : rawIp;

        const rawIp6 = root._tmpDetailIp6;
        const slash6Idx = rawIp6.indexOf("/");
        const cleanIp6 = slash6Idx > 0 ? rawIp6.slice(0, slash6Idx) : rawIp6;

        const activeSsid = root._tmpDetailSsid.length > 0 ? root._tmpDetailSsid : root._wifiDetailConn;
        const scanned = root._tmpScannedAps || [];
        const sameAps = [];
        for (let i = 0; i < scanned.length; i++) {
            const ap = scanned[i];
            if (ap && ap.ssid === activeSsid) {
                sameAps.push({
                    bssid: ap.bssid,
                    freq: ap.freq,
                    freqMhz: ap.freqMhz,
                    bandLabel: ap.bandLabel,
                    channel: ap.channel,
                    signal: ap.signal,
                    inUse: ap.inUse
                });
            }
        }
        sameAps.sort(function(a, b) {
            const br = root._bandRank(b.bandLabel) - root._bandRank(a.bandLabel);
            if (br !== 0)
                return br;
            if (b.signal !== a.signal)
                return b.signal - a.signal;
            if (a.inUse !== b.inUse)
                return a.inUse ? -1 : 1;
            return a.bssid.localeCompare(b.bssid);
        });

        root.activeWifiIpv6Address = rawIp6;
        root.activeWifiIpv6AddressClean = cleanIp6;
        root.activeWifiIpv6Gateway = root._tmpDetailIp6Gateway;
        root.activeWifiIpv6Dns = root._tmpDetailIp6Dns;
        root.activeWifiIpv6Method = root._tmpDetailIpv6Method;
        root.activeWifiIpv6ManualAddr = root._tmpDetailIpv6Addresses;
        root.activeWifiIpv6ManualGw = root._tmpDetailIpv6Gateway;
        root.activeWifiIpv6ConfigDns = root._tmpDetailIpv6ConfigDns;
        root.activeWifiIpv6IgnoreAutoDns = root._tmpDetailIpv6IgnoreAutoDns;
        root.activeWifiBand = root._tmpDetailBand;
        root.activeWifiPinnedBssid = root._tmpDetailPinnedBssid;
        root.activeWifiSameSsidAps = sameAps;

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

        if (root._pendingPreferredBand.length > 0) {
            const requestedBand = root._pendingPreferredBand;
            root._pendingPreferredBand = "";
            let actualBand = "";
            let activeBssid = "";
            for (let j = 0; j < sameAps.length; j++) {
                if (sameAps[j] && sameAps[j].inUse) {
                    actualBand = String(sameAps[j].bandLabel || "");
                    activeBssid = String(sameAps[j].bssid || "");
                    break;
                }
            }
            if (actualBand.length === 0)
                actualBand = root._bandLabelFromFreqMhz(parseInt(String(root._tmpDetailFreq || ""), 10) || 0);

            root.wifiBandNoticeTimer.stop();
            if (actualBand === requestedBand) {
                root.wifiBandNotice = "Switched to " + actualBand
                    + (activeBssid.length > 0 ? (" (" + activeBssid + ")") : "") + ".";
                root.wifiBandNoticeTimer.restart();
            } else if (actualBand.length > 0) {
                root.wifiBandNotice = "Router steered connection back to " + actualBand
                    + "; use Band Lock to enforce " + requestedBand + ".";
            } else {
                root.wifiBandNotice = "Connected, but could not verify active band; try Rescan APs.";
            }
        }

        if (root._wifiDetailsRefreshQueued) {
            root._wifiDetailsRefreshQueued = false;
            root.wifiDetailsRetryTimer.restart();
        }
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

    function setWifiIpv6Config(profileName: string, method: string, cidr: string, gateway: string): void {
        const target = String(profileName || "").trim();
        const cleanMethod = String(method || "").trim().toLowerCase();
        if (target.length === 0
            || (cleanMethod !== "auto" && cleanMethod !== "manual" && cleanMethod !== "disabled")
            || root.wifiBusy || root.wifiActionProc.running)
            return;

        const selector = root._isUuid(target) ? ["uuid", target] : ["id", target];
        let modifyArgs = [];
        if (cleanMethod === "manual") {
            const cleanCidr = String(cidr || "").trim();
            const cleanGw = String(gateway || "").trim();
            if (!root.isValidIpv6Cidr(cleanCidr)) {
                root.wifiError = "Enter a valid IPv6/CIDR address (e.g. 2001:db8::10/64).";
                return;
            }
            if (cleanGw.length > 0 && !root.isValidIpv6(cleanGw)) {
                root.wifiError = "Enter a valid IPv6 gateway address.";
                return;
            }
            modifyArgs = [
                "ipv6.method", "manual",
                "ipv6.addresses", cleanCidr,
                "ipv6.gateway", cleanGw
            ];
        } else if (cleanMethod === "disabled") {
            modifyArgs = [
                "ipv6.method", "disabled",
                "ipv6.addresses", "",
                "ipv6.gateway", "",
                "ipv6.dns", "",
                "ipv6.ignore-auto-dns", "no"
            ];
        } else {
            modifyArgs = [
                "ipv6.method", "auto",
                "ipv6.addresses", "",
                "ipv6.gateway", ""
            ];
        }

        const modifyCmd = ["nmcli", "connection", "modify"].concat(selector).concat(modifyArgs);
        const upCmd = ["nmcli", "connection", "up"].concat(selector);
        const applyStep = root.netDevice.length > 0
            ? { cmd: ["nmcli", "device", "reapply", root.netDevice], fallbackCmd: upCmd }
            : { cmd: upCmd, fallbackCmd: null };

        root._startWifiActionQueue("IPv6 configuration update", [
            { cmd: modifyCmd, fallbackCmd: null },
            applyStep
        ]);
    }

    function setWifiIpv6Method(conUuidOrName, deviceName, method): void {
        root.setWifiIpv6Config(String(conUuidOrName || ""), String(method || ""), "", "");
    }

    function setWifiIpv6Dns(profileName: string, serversCsv: string): void {
        const target = String(profileName || "").trim();
        if (target.length === 0 || root.wifiBusy || root.wifiActionProc.running)
            return;

        const selector = root._isUuid(target) ? ["uuid", target] : ["id", target];
        const raw = String(serversCsv || "").trim();
        const tokens = raw.length > 0
            ? raw.split(/[,\s]+/).filter(function(t) { return t.length > 0; })
            : [];

        let modifyArgs = [];
        if (tokens.length === 0) {
            modifyArgs = ["ipv6.dns", "", "ipv6.ignore-auto-dns", "no"];
        } else {
            const unique = [];
            for (let i = 0; i < tokens.length; i++) {
                const tok = tokens[i];
                if (!root.isValidIpv6(tok)) {
                    root.wifiError = "Invalid IPv6 DNS server: " + tok;
                    return;
                }
                if (unique.indexOf(tok) === -1)
                    unique.push(tok);
            }
            modifyArgs = ["ipv6.dns", unique.join(","), "ipv6.ignore-auto-dns", "yes"];
        }

        const modifyCmd = ["nmcli", "connection", "modify"].concat(selector).concat(modifyArgs);
        const upCmd = ["nmcli", "connection", "up"].concat(selector);
        const applyStep = root.netDevice.length > 0
            ? { cmd: ["nmcli", "device", "reapply", root.netDevice], fallbackCmd: upCmd }
            : { cmd: upCmd, fallbackCmd: null };

        root._startWifiActionQueue("IPv6 DNS update", [
            { cmd: modifyCmd, fallbackCmd: null },
            applyStep
        ]);
    }

    function setWifiBandLock(profileName: string, band: string): void {
        const target = String(profileName || "").trim();
        const cleanBand = String(band || "").trim().toLowerCase();
        if (target.length === 0
            || (cleanBand !== "" && cleanBand !== "a" && cleanBand !== "bg")
            || root.wifiBusy || root.wifiActionProc.running)
            return;

        const selector = root._isUuid(target) ? ["uuid", target] : ["id", target];
        const modifyArgs = ["802-11-wireless.band", cleanBand];

        if (cleanBand.length > 0 && root.activeWifiPinnedBssid.length > 0) {
            let pinnedBand = "";
            const aps = root.activeWifiSameSsidAps || [];
            for (let i = 0; i < aps.length; i++) {
                if (aps[i] && String(aps[i].bssid || "").toUpperCase() === root.activeWifiPinnedBssid) {
                    pinnedBand = String(aps[i].bandLabel || "");
                    break;
                }
            }
            if (pinnedBand.length === 0 || !root._bandMatchesLock(pinnedBand, cleanBand)) {
                modifyArgs.push("802-11-wireless.bssid");
                modifyArgs.push("");
            }
        }

        root.wifiBandNoticeTimer.stop();
        root._pendingPreferredBand = "";
        root.wifiBandNotice = "";
        const modifyCmd = ["nmcli", "connection", "modify"].concat(selector).concat(modifyArgs);
        const upCmd = ["nmcli", "connection", "up"].concat(selector);

        root._startWifiActionQueue("Wi-Fi band lock update", [
            { cmd: modifyCmd, fallbackCmd: null },
            { cmd: upCmd, fallbackCmd: null }
        ]);
    }

    function preferWifiBand(profileName: string, targetBand: string): void {
        const target = String(profileName || "").trim();
        const wantedBand = String(targetBand || "").trim();
        if (target.length === 0
            || (wantedBand !== "5 GHz" && wantedBand !== "2.4 GHz" && wantedBand !== "6 GHz")
            || root.wifiBusy || root.wifiActionProc.running)
            return;

        const aps = root.activeWifiSameSsidAps || [];
        let bestAp = null;
        for (let i = 0; i < aps.length; i++) {
            const ap = aps[i];
            if (ap && ap.bandLabel === wantedBand) {
                if (!bestAp || ap.signal > bestAp.signal)
                    bestAp = ap;
            }
        }

        if (!bestAp || !root.isValidMacAddress(bestAp.bssid)) {
            root.wifiBandNoticeTimer.stop();
            root._pendingPreferredBand = "";
            root.wifiBandNotice = "No " + wantedBand + " access point is currently detected for this SSID. Try Rescan APs.";
            return;
        }

        const selector = root._isUuid(target) ? ["uuid", target] : ["id", target];
        const modifyCmd = ["nmcli", "connection", "modify"].concat(selector).concat([
            "802-11-wireless.band", "",
            "802-11-wireless.bssid", ""
        ]);
        const upCmd = root.netDevice.length > 0
            ? ["nmcli", "connection", "up"].concat(selector).concat(["ifname", root.netDevice, "ap", bestAp.bssid])
            : ["nmcli", "connection", "up"].concat(selector).concat(["ap", bestAp.bssid]);

        root.wifiBandNoticeTimer.stop();
        root._pendingPreferredBand = wantedBand;
        root.wifiBandNotice = "Switching to " + wantedBand + " (" + bestAp.bssid + " · " + bestAp.signal + "%)...";
        root._startWifiActionQueue("Wi-Fi band preference switch", [
            { cmd: modifyCmd, fallbackCmd: null },
            { cmd: upCmd, fallbackCmd: null }
        ]);
    }

    function setWifiPinnedBssid(profileName: string, bssid: string): void {
        const target = String(profileName || "").trim();
        const cleanBssid = String(bssid || "").trim().toUpperCase();
        if (target.length === 0 || root.wifiBusy || root.wifiActionProc.running)
            return;
        if (cleanBssid.length > 0 && !root.isValidMacAddress(cleanBssid)) {
            root.wifiError = "Invalid BSSID format (expected XX:XX:XX:XX:XX:XX).";
            return;
        }

        const selector = root._isUuid(target) ? ["uuid", target] : ["id", target];
        const modifyArgs = ["802-11-wireless.bssid", cleanBssid];

        if (cleanBssid.length > 0 && root.activeWifiBand.length > 0) {
            let apBand = "";
            const aps = root.activeWifiSameSsidAps || [];
            for (let i = 0; i < aps.length; i++) {
                if (aps[i] && String(aps[i].bssid || "").toUpperCase() === cleanBssid) {
                    apBand = String(aps[i].bandLabel || "");
                    break;
                }
            }
            if (apBand.length > 0 && !root._bandMatchesLock(apBand, root.activeWifiBand)) {
                modifyArgs.push("802-11-wireless.band");
                modifyArgs.push("");
            }
        }

        root.wifiBandNoticeTimer.stop();
        root._pendingPreferredBand = "";
        root.wifiBandNotice = "";
        const modifyCmd = ["nmcli", "connection", "modify"].concat(selector).concat(modifyArgs);
        const upCmd = ["nmcli", "connection", "up"].concat(selector);

        root._startWifiActionQueue(cleanBssid.length > 0 ? "Pin Wi-Fi BSSID" : "Unpin Wi-Fi BSSID", [
            { cmd: modifyCmd, fallbackCmd: null },
            { cmd: upCmd, fallbackCmd: null }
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

    function clearWifiQualityResult(): void {
        root.wifiQualityError = "";
        root.wifiQualityResult = {
            tested: false,
            mode: "",
            rating: "",
            signalDbm: 0,
            signalPct: 0,
            txRate: "",
            rxRate: "",
            gwHost: "",
            gwRttMs: -1,
            gwJitterMs: -1,
            gwLossPct: -1,
            inetRttMs: -1,
            inetJitterMs: -1,
            inetLossPct: -1,
            downMbps: -1,
            upMbps: -1,
            downBytes: 0,
            upBytes: 0,
            testedAt: ""
        };
    }

    function cancelWifiQualityTest(): void {
        if (!root.wifiQualityTesting && !root.wifiQualityProc.running)
            return;
        root._wifiQualityCancelled = true;
        root.wifiQualityProc.running = false;
        root.wifiQualityTesting = false;
        root.wifiQualityMode = "";
        root.wifiQualityError = "";
    }

    function runWifiQualityTest(): void {
        root._startWifiQualityProbe("quick");
    }

    function runWifiSpeedTest(): void {
        root._startWifiQualityProbe("speed");
    }

    function _startWifiQualityProbe(mode: string): void {
        const cleanMode = (String(mode || "").trim().toLowerCase() === "speed") ? "speed" : "quick";
        if (root.wifiQualityTesting || root.wifiQualityProc.running
            || root.netType !== "wifi" || root.netDevice.length === 0)
            return;

        const gatewayIp = String(root.wifiActiveDetails.gateway || "").trim();
        const pyScript = [
            "import concurrent.futures, http.client, json, re, shutil, ssl, subprocess, sys, threading, time",
            "iface, gw_host, sig_pct_str, mode = sys.argv[1:5]",
            "try:",
            "    sig_pct = max(0, min(100, int(sig_pct_str)))",
            "except Exception:",
            "    sig_pct = 0",
            "signal_dbm = 0",
            "tx_rate = ''",
            "rx_rate = ''",
            "iw_bin = shutil.which('iw')",
            "if iw_bin and iface:",
            "    try:",
            "        out = subprocess.check_output([iw_bin, 'dev', iface, 'link'], stderr=subprocess.DEVNULL, text=True, timeout=2)",
            "        m_sig = re.search(r'signal:\\s*(-?\\d+)\\s*dBm', out)",
            "        if m_sig:",
            "            signal_dbm = int(m_sig.group(1))",
            "        m_tx = re.search(r'tx bitrate:\\s*([0-9.]+)\\s*([A-Za-z]+/s)', out)",
            "        if m_tx:",
            "            tx_rate = f\"{m_tx.group(1)} {m_tx.group(2).replace('MBit/s', 'Mbit/s')}\"",
            "        m_rx = re.search(r'rx bitrate:\\s*([0-9.]+)\\s*([A-Za-z]+/s)', out)",
            "        if m_rx:",
            "            rx_rate = f\"{m_rx.group(1)} {m_rx.group(2).replace('MBit/s', 'Mbit/s')}\"",
            "    except Exception:",
            "        pass",
            "def parse_ping(out_text):",
            "    loss = 100.0",
            "    rtt = -1.0",
            "    jitter = -1.0",
            "    m_loss = re.search(r'([0-9.]+)%\\s*packet loss', out_text)",
            "    if m_loss:",
            "        loss = round(float(m_loss.group(1)), 1)",
            "    m_rtt = re.search(r'=\\s*([0-9.]+)/([0-9.]+)/([0-9.]+)/([0-9.]+)\\s*ms', out_text)",
            "    if m_rtt:",
            "        rtt = round(float(m_rtt.group(2)), 1)",
            "        jitter = round(float(m_rtt.group(4)), 1)",
            "    return rtt, jitter, loss",
            "ping_bin = shutil.which('ping')",
            "gw_proc = None",
            "inet_proc = None",
            "if ping_bin:",
            "    if gw_host:",
            "        gw_proc = subprocess.Popen([ping_bin, '-n', '-c', '5', '-i', '0.2', '-W', '1', gw_host], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)",
            "    inet_proc = subprocess.Popen([ping_bin, '-n', '-c', '5', '-i', '0.2', '-W', '2', '1.1.1.1'], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)",
            "gw_rtt, gw_jitter, gw_loss = -1.0, -1.0, -1.0",
            "if gw_proc is not None:",
            "    try:",
            "        gw_out, _ = gw_proc.communicate(timeout=3)",
            "        gw_rtt, gw_jitter, gw_loss = parse_ping(gw_out or '')",
            "    except Exception:",
            "        try:",
            "            gw_proc.kill()",
            "        except Exception:",
            "            pass",
            "        gw_rtt, gw_jitter, gw_loss = -1.0, -1.0, 100.0",
            "inet_rtt, inet_jitter, inet_loss = -1.0, -1.0, 100.0",
            "if inet_proc is not None:",
            "    try:",
            "        inet_out, _ = inet_proc.communicate(timeout=4)",
            "        inet_rtt, inet_jitter, inet_loss = parse_ping(inet_out or '')",
            "    except Exception:",
            "        try:",
            "            inet_proc.kill()",
            "        except Exception:",
            "            pass",
            "        inet_rtt, inet_jitter, inet_loss = -1.0, -1.0, 100.0",
            "down_mbps, up_mbps, down_bytes, up_bytes = -1.0, -1.0, 0, 0",
            "if mode == 'speed' and inet_rtt >= 0:",
            "    ua = 'DIYDesktop-NetCheck/1.0'",
            "    ssl_ctx = ssl.create_default_context()",
            "    dl_t0 = time.monotonic()",
            "    dl_deadline = dl_t0 + 3.0",
            "    def dl_worker():",
            "        got = 0",
            "        conn = None",
            "        try:",
            "            conn = http.client.HTTPSConnection('speed.cloudflare.com', timeout=4, context=ssl_ctx)",
            "            conn.request('GET', '/__down?bytes=10000000', headers={'User-Agent': ua})",
            "            resp = conn.getresponse()",
            "            if resp.status == 200:",
            "                while time.monotonic() < dl_deadline:",
            "                    chunk = resp.read(65536)",
            "                    if not chunk:",
            "                        break",
            "                    got += len(chunk)",
            "        except Exception:",
            "            pass",
            "        finally:",
            "            if conn is not None:",
            "                try:",
            "                    conn.close()",
            "                except Exception:",
            "                    pass",
            "        return got",
            "    try:",
            "        with concurrent.futures.ThreadPoolExecutor(max_workers=3) as ex:",
            "            futs = [ex.submit(dl_worker) for _ in range(3)]",
            "            for f in futs:",
            "                down_bytes += int(f.result() or 0)",
            "        dl_elapsed = max(time.monotonic() - dl_t0, 0.05)",
            "        if down_bytes > 0:",
            "            down_mbps = round((down_bytes * 8.0) / (dl_elapsed * 1_000_000.0), 1)",
            "    except Exception:",
            "        pass",
            "    ul_t0 = time.monotonic()",
            "    ul_deadline = ul_t0 + 3.0",
            "    ul_cap = 6 * 1024 * 1024",
            "    ul_lock = threading.Lock()",
            "    ul_total = [0]",
            "    payload = b'\\x00' * 262144",
            "    def ul_worker():",
            "        conn = None",
            "        try:",
            "            conn = http.client.HTTPSConnection('speed.cloudflare.com', timeout=4, context=ssl_ctx)",
            "            while time.monotonic() < ul_deadline:",
            "                with ul_lock:",
            "                    if ul_total[0] >= ul_cap:",
            "                        break",
            "                conn.request('POST', '/__up', body=payload, headers={'User-Agent': ua, 'Content-Type': 'application/octet-stream', 'Connection': 'keep-alive'})",
            "                resp = conn.getresponse()",
            "                resp.read()",
            "                if 200 <= resp.status < 300:",
            "                    with ul_lock:",
            "                        ul_total[0] += len(payload)",
            "                else:",
            "                    break",
            "        except Exception:",
            "            pass",
            "        finally:",
            "            if conn is not None:",
            "                try:",
            "                    conn.close()",
            "                except Exception:",
            "                    pass",
            "    try:",
            "        with concurrent.futures.ThreadPoolExecutor(max_workers=2) as ex:",
            "            futs = [ex.submit(ul_worker) for _ in range(2)]",
            "            for f in futs:",
            "                f.result()",
            "        up_bytes = ul_total[0]",
            "        ul_elapsed = max(time.monotonic() - ul_t0, 0.05)",
            "        if up_bytes > 0:",
            "            up_mbps = round((up_bytes * 8.0) / (ul_elapsed * 1_000_000.0), 1)",
            "    except Exception:",
            "        pass",
            "if (inet_loss >= 10 or inet_rtt < 0) or (gw_loss >= 5) or (inet_rtt > 150) or (signal_dbm < 0 and signal_dbm <= -80):",
            "    rating = 'Poor'",
            "elif (inet_loss > 0) or (gw_rtt > 15) or (inet_rtt > 80) or (inet_jitter > 20) or (signal_dbm < 0 and signal_dbm <= -70):",
            "    rating = 'Fair'",
            "elif (inet_rtt > 40) or (inet_jitter > 10) or (signal_dbm < 0 and signal_dbm <= -62):",
            "    rating = 'Good'",
            "else:",
            "    rating = 'Excellent'",
            "print(json.dumps({",
            "    'tested': True,",
            "    'mode': mode,",
            "    'rating': rating,",
            "    'signalDbm': signal_dbm,",
            "    'signalPct': sig_pct,",
            "    'txRate': tx_rate,",
            "    'rxRate': rx_rate,",
            "    'gwHost': gw_host,",
            "    'gwRttMs': gw_rtt,",
            "    'gwJitterMs': gw_jitter,",
            "    'gwLossPct': gw_loss,",
            "    'inetRttMs': inet_rtt,",
            "    'inetJitterMs': inet_jitter,",
            "    'inetLossPct': inet_loss,",
            "    'downMbps': down_mbps,",
            "    'upMbps': up_mbps,",
            "    'downBytes': down_bytes,",
            "    'upBytes': up_bytes,",
            "    'testedAt': time.strftime('%H:%M:%S')",
            "}))"
        ].join("\n");

        root._wifiQualityCancelled = false;
        root.wifiQualityTesting = true;
        root.wifiQualityMode = cleanMode;
        root.wifiQualityError = "";
        root._wifiQualityOutBuf = "";
        root._wifiQualityErrBuf = "";
        root._wifiQualityOutDone = false;
        root._wifiQualityErrDone = false;
        root._wifiQualityExited = false;
        root._wifiQualityExitCode = -1;
        root.wifiQualityProc.command = [
            "python3", "-c", pyScript,
            root.netDevice,
            gatewayIp,
            String(root.netSignal),
            cleanMode
        ];
        root.wifiQualityProc.running = true;
    }

    function _maybeFinishWifiQuality(): void {
        if (!root._wifiQualityOutDone || !root._wifiQualityErrDone || !root._wifiQualityExited)
            return;
        const wasCancelled = root._wifiQualityCancelled;
        const outText = (root._wifiQualityOutBuf || "").trim();
        const errText = (root._wifiQualityErrBuf || "").trim();
        const code = root._wifiQualityExitCode;
        root._wifiQualityCancelled = false;
        root._wifiQualityOutBuf = "";
        root._wifiQualityErrBuf = "";
        root._wifiQualityOutDone = false;
        root._wifiQualityErrDone = false;
        root._wifiQualityExited = false;
        root._wifiQualityExitCode = -1;
        root.wifiQualityTesting = false;
        root.wifiQualityMode = "";

        if (wasCancelled)
            return;

        if (code !== 0 || outText.length === 0) {
            const firstLine = errText.length > 0 ? errText.split("\n")[0].trim() : "";
            root.wifiQualityError = firstLine.length > 0 ? firstLine : "Wi-Fi quality test failed.";
            return;
        }
        try {
            const parsed = JSON.parse(outText);
            root.wifiQualityResult = {
                tested: Boolean(parsed.tested),
                mode: String(parsed.mode || "quick"),
                rating: String(parsed.rating || ""),
                signalDbm: Number(parsed.signalDbm || 0),
                signalPct: Number(parsed.signalPct || 0),
                txRate: String(parsed.txRate || ""),
                rxRate: String(parsed.rxRate || ""),
                gwHost: String(parsed.gwHost || ""),
                gwRttMs: parsed.gwRttMs !== undefined ? Number(parsed.gwRttMs) : -1,
                gwJitterMs: parsed.gwJitterMs !== undefined ? Number(parsed.gwJitterMs) : -1,
                gwLossPct: parsed.gwLossPct !== undefined ? Number(parsed.gwLossPct) : -1,
                inetRttMs: parsed.inetRttMs !== undefined ? Number(parsed.inetRttMs) : -1,
                inetJitterMs: parsed.inetJitterMs !== undefined ? Number(parsed.inetJitterMs) : -1,
                inetLossPct: parsed.inetLossPct !== undefined ? Number(parsed.inetLossPct) : -1,
                downMbps: parsed.downMbps !== undefined ? Number(parsed.downMbps) : -1,
                upMbps: parsed.upMbps !== undefined ? Number(parsed.upMbps) : -1,
                downBytes: Number(parsed.downBytes || 0),
                upBytes: Number(parsed.upBytes || 0),
                testedAt: String(parsed.testedAt || "")
            };
            root.wifiQualityError = "";
        } catch (e) {
            root.wifiQualityError = "Unable to parse Wi-Fi quality test result.";
        }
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
    function _parseBtTimeout(raw): int {
        const s = String(raw || "").trim();
        if (s.length === 0)
            return 180;
        const paren = s.match(/\((\d+)\)/);
        if (paren && paren[1]) {
            const parsed = parseInt(paren[1], 10);
            if (!isNaN(parsed) && parsed >= 0)
                return parsed;
        }
        if (/^\d+$/.test(s)) {
            const dec = parseInt(s, 10);
            if (!isNaN(dec) && dec >= 0)
                return dec;
        }
        if (/^0x[0-9a-f]+$/i.test(s)) {
            const hexVal = parseInt(s, 16);
            if (!isNaN(hexVal) && hexVal >= 0)
                return hexVal;
        }
        return 180;
    }

    function _startBtAction(label, cmd, refreshAudio): void {
        root.btBusy = true;
        root.btError = "";
        root._btActionLabel = label;
        root._btActionErrBuf = "";
        root._btActionErrDone = false;
        root._btActionExited = false;
        root._btActionExitCode = -1;
        root._btActionRefreshAudio = Boolean(refreshAudio);
        root.btActionProc.command = cmd;
        root.btActionProc.running = true;
    }

    function _maybeFinishBtAction(): void {
        if (!root._btActionErrDone || !root._btActionExited)
            return;
        const wasPower = root._btPendingPowerActive;
        const powerTarget = root._btPendingPowerTarget;
        const code = root._btActionExitCode;
        const errText = (root._btActionErrBuf || "").trim();
        const label = root._btActionLabel;
        const shouldRefreshAudio = root._btActionRefreshAudio;

        root._btPendingPowerActive = false;
        root._btActionErrBuf = "";
        root._btActionErrDone = false;
        root._btActionExited = false;
        root._btActionExitCode = -1;
        root._btActionRefreshAudio = false;
        root.btBusy = false;

        if (code !== 0) {
            const firstLine = errText.length > 0 ? errText.split("\n")[0].trim() : "";
            root.btError = firstLine.length > 0
                ? firstLine
                : ((label.length > 0 ? label : "Bluetooth action") + " failed.");
        } else {
            root.btError = "";
            if (wasPower)
                StateOverrides.setNetwork("bluetoothPowered", powerTarget);
        }
        root.refreshBluetooth();
        if (shouldRefreshAudio)
            root.refreshBtAudioCards();
    }

    function refreshBluetooth() {
        if (root.btRefreshProc.running)
            return;
        root._btRefreshBuf = "";
        root._btRefreshOutDone = false;
        root._btRefreshExited = false;
        root.btRefreshProc.running = true;
    }

    function _maybeFinishBtRefresh(): void {
        if (!root._btRefreshOutDone || !root._btRefreshExited)
            return;
        const raw = (root._btRefreshBuf || "").trim();
        root._btRefreshBuf = "";
        root._btRefreshOutDone = false;
        root._btRefreshExited = false;

        if (raw.indexOf("BT_MISSING") === 0 || raw.indexOf("BT_NO_CTRL") === 0 || raw.length === 0) {
            root.btAvailable = false;
            root.btPowered = false;
            root.btDiscoverable = false;
            root.btPairable = false;
            root.btAlias = "";
            root.btDiscoverableTimeout = 180;
            root.btDevices = [];
            root.btAudioCards = ({});
            return;
        }

        root.btAvailable = true;
        const pairedSplit = raw.split("---PAIRED---");
        const connSplit = (pairedSplit[1] || "").split("---CONNECTED---");
        const allSplit = (connSplit[1] || "").split("---ALL---");
        const infoSplit = (allSplit[1] || "").split("---INFO---");

        const headerLines = (pairedSplit[0] || "").split("\n");
        let parsedAlias = root.btAlias;
        let parsedTimeout = root.btDiscoverableTimeout;
        let parsedPowered = false;
        let parsedDisc = false;
        let parsedPair = false;
        for (let h = 0; h < headerLines.length; h++) {
            const hl = headerLines[h].trim();
            if (hl.indexOf("POWERED:") === 0)
                parsedPowered = (hl.slice(8).trim() === "1");
            else if (hl.indexOf("DISCOVERABLE:") === 0)
                parsedDisc = (hl.slice(13).trim() === "1");
            else if (hl.indexOf("PAIRABLE:") === 0)
                parsedPair = (hl.slice(9).trim() === "1");
            else if (hl.indexOf("ALIAS:") === 0)
                parsedAlias = hl.slice(6).trim();
            else if (hl.indexOf("DISC_TIMEOUT:") === 0)
                parsedTimeout = root._parseBtTimeout(hl.slice(13).trim());
        }
        root.btPowered = parsedPowered;
        root.btDiscoverable = parsedDisc;
        root.btPairable = parsedPair;
        root.btAlias = parsedAlias;
        root.btDiscoverableTimeout = parsedTimeout;

        const pairedSet = {};
        const connSet = {};
        const deviceMap = {};
        const trustedMap = {};
        const blockedMap = {};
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
            if (parts.length < 4)
                continue;
            const mac = parts[0].trim();
            trustedMap[mac] = parts[1].trim().toLowerCase() === "yes";
            blockedMap[mac] = parts[2].trim().toLowerCase() === "yes";
            const pct = parseInt(parts[3].trim(), 10);
            batteryMap[mac] = (!isNaN(pct) && pct >= 0 && pct <= 100) ? pct : -1;
        }

        const list = [];
        const macs = Object.keys(deviceMap);
        let anyConnected = false;
        for (let j = 0; j < macs.length; j++) {
            const mac = macs[j];
            const isConn = Boolean(connSet[mac]);
            if (isConn)
                anyConnected = true;
            list.push({
                mac: mac,
                name: deviceMap[mac],
                paired: Boolean(pairedSet[mac]),
                connected: isConn,
                trusted: Boolean(trustedMap[mac]),
                blocked: Boolean(blockedMap[mac]),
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
        if (root.btPowered && anyConnected)
            root.refreshBtAudioCards();
        else if (!root.btPowered || !anyConnected)
            root.btAudioCards = ({});
    }

    function setBluetoothPower(enabled): void {
        if (!root.btAvailable || root.btBusy || root.btActionProc.running)
            return;
        const target = Boolean(enabled);
        root._btPendingPowerActive = true;
        root._btPendingPowerTarget = target;
        root._startBtAction("Bluetooth power", ["bluetoothctl", "power", target ? "on" : "off"], false);
    }

    function toggleBluetooth(): void {
        root.setBluetoothPower(!root.btPowered);
    }

    function toggleBtDiscoverable() {
        if (!root.btAvailable || !root.btPowered || root.btBusy || root.btActionProc.running)
            return;
        root._startBtAction("Discoverable mode", ["bluetoothctl", "discoverable", root.btDiscoverable ? "off" : "on"], false);
    }

    function toggleBtPairable() {
        if (!root.btAvailable || !root.btPowered || root.btBusy || root.btActionProc.running)
            return;
        root._startBtAction("Pairable mode", ["bluetoothctl", "pairable", root.btPairable ? "off" : "on"], false);
    }

    function setBluetoothAlias(alias): void {
        if (!root.btAvailable || !root.btPowered || root.btBusy || root.btActionProc.running)
            return;
        const clean = String(alias || "").trim();
        if (clean.length < 1 || clean.length > 64 || /[\x00-\x1F\x7F]/.test(clean))
            return;
        root._startBtAction("Adapter alias update", ["bluetoothctl", "system-alias", clean], false);
    }

    function setBluetoothDiscoverableTimeout(seconds): void {
        if (!root.btAvailable || !root.btPowered || root.btBusy || root.btActionProc.running)
            return;
        const sec = Math.round(Number(seconds));
        if (isNaN(sec) || sec < 0)
            return;
        root._startBtAction("Discoverable timeout update", ["bluetoothctl", "discoverable-timeout", String(sec)], false);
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
        root._startBtAction("Connect device", ["bluetoothctl", "connect", String(mac)], true);
    }

    function disconnectBtDevice(mac) {
        if (!root.btAvailable || !mac || root.btBusy || root.btActionProc.running)
            return;
        root._startBtAction("Disconnect device", ["bluetoothctl", "disconnect", String(mac)], true);
    }

    function pairBtDevice(mac) {
        if (!root.btAvailable || !mac || root.btBusy || root.btActionProc.running)
            return;
        root._startBtAction("Pair device", ["bluetoothctl", "pair", String(mac)], false);
    }

    function setBluetoothTrusted(mac, trusted): void {
        if (!root.btAvailable || !mac || root.btBusy || root.btActionProc.running)
            return;
        const enable = Boolean(trusted);
        root._startBtAction(enable ? "Trust device" : "Untrust device", ["bluetoothctl", enable ? "trust" : "untrust", String(mac)], false);
    }

    function toggleBtTrust(mac, currentlyTrusted) {
        root.setBluetoothTrusted(mac, !currentlyTrusted);
    }

    function setBluetoothBlocked(mac, blocked): void {
        if (!root.btAvailable || !mac || root.btBusy || root.btActionProc.running)
            return;
        const enable = Boolean(blocked);
        root._startBtAction(enable ? "Block device" : "Unblock device", ["bluetoothctl", enable ? "block" : "unblock", String(mac)], false);
    }

    function removeBluetoothDevice(mac): void {
        if (!root.btAvailable || !mac || root.btBusy || root.btActionProc.running)
            return;
        root._startBtAction("Remove device", ["bluetoothctl", "remove", String(mac)], true);
    }

    function removeBtDevice(mac) {
        root.removeBluetoothDevice(mac);
    }

    function refreshBtAudioCards(): void {
        if (root.btAudioCardsProc.running)
            return;
        root.btAudioCardsLoading = true;
        root._btAudioBuf = "";
        root._btAudioOutDone = false;
        root._btAudioExited = false;
        root._btAudioExitCode = -1;
        root.btAudioCardsProc.running = true;
    }

    function _maybeFinishBtAudioCards(): void {
        if (!root._btAudioOutDone || !root._btAudioExited)
            return;
        const raw = (root._btAudioBuf || "").trim();
        root._btAudioBuf = "";
        root._btAudioOutDone = false;
        root._btAudioExited = false;
        root._btAudioExitCode = -1;
        root.btAudioCardsLoading = false;

        if (raw === "PACTL_MISSING" || raw.length === 0) {
            root.pactlAvailable = false;
            root.btAudioCards = ({});
            return;
        }
        root.pactlAvailable = true;
        if (raw === "PACTL_ERR" || raw.indexOf("[") !== 0) {
            root.btAudioCards = ({});
            return;
        }

        try {
            const cards = JSON.parse(raw);
            if (!Array.isArray(cards)) {
                root.btAudioCards = ({});
                return;
            }
            const cardsMap = {};
            for (let i = 0; i < cards.length; i++) {
                const c = cards[i];
                if (!c || typeof c.name !== "string" || c.name.indexOf("bluez_card.") !== 0)
                    continue;
                const mac = c.name.slice(11).replace(/_/g, ":").toUpperCase();
                const activeProf = String(c.active_profile || "");
                const profDict = c.profiles;
                const profList = [];
                if (profDict && typeof profDict === "object") {
                    const keys = Object.keys(profDict);
                    for (let k = 0; k < keys.length; k++) {
                        const pk = keys[k];
                        const pv = profDict[pk];
                        if (!pv || typeof pv !== "object")
                            continue;
                        const avail = pv.available;
                        if (avail === false || String(avail).toLowerCase() === "no")
                            continue;
                        profList.push({
                            name: pk,
                            description: String(pv.description || pk)
                        });
                    }
                }
                profList.sort(function(a, b) {
                    if (a.name === "off" && b.name !== "off")
                        return 1;
                    if (b.name === "off" && a.name !== "off")
                        return -1;
                    return a.description.localeCompare(b.description);
                });
                cardsMap[mac] = {
                    cardName: c.name,
                    activeProfile: activeProf,
                    profiles: profList
                };
            }
            root.btAudioCards = cardsMap;
        } catch (e) {
            root.btAudioCards = ({});
        }
    }

    function setBluetoothAudioProfile(cardName, profileName): void {
        const card = String(cardName || "").trim();
        const prof = String(profileName || "").trim();
        if (!root.pactlAvailable || card.length === 0 || prof.length === 0 || root.btBusy || root.btActionProc.running)
            return;
        root._startBtAction("Bluetooth audio profile switch", ["pactl", "set-card-profile", card, prof], true);
    }

    function btAudioCardForMac(mac): var {
        const key = String(mac || "").trim().toUpperCase();
        if (key.length === 0 || !root.btAudioCards)
            return null;
        return root.btAudioCards[key] || null;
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
            "if [ -n \"$1\" ] && command -v iw >/dev/null 2>&1; then " +
            "  ap_if=$(iw dev 2>/dev/null | awk '$1==\"Interface\"{iface=$2;typ=\"\";has_chan=0} $1==\"type\"{typ=$2} $1==\"channel\"{has_chan=1} (typ==\"P2P-GO\" && has_chan) || typ==\"AP\"{print iface; exit}'); " +
            "  if [ -z \"$ap_if\" ] && iw dev ap0 info >/dev/null 2>&1; then ap_if=\"ap0\"; fi; " +
            "  if [ -n \"$ap_if\" ]; then " +
            "    hs_ssid=$(iw dev \"$ap_if\" info 2>/dev/null | sed -n 's/^[[:space:]]*ssid //p' | head -n 1 | sed 's/\\\\/\\\\\\\\/g; s/\"/\\\\\"/g'); " +
            "    hs_if=$(printf '%s' \"$ap_if\" | sed 's/\\\\/\\\\\\\\/g; s/\"/\\\\\"/g'); " +
            "    printf '{\"active\":true,\"ssid\":\"%s\",\"iface\":\"%s\"}\\n' \"$hs_ssid\" \"$hs_if\"; " +
            "  else " +
            "    printf '{\"active\":false,\"ssid\":\"\",\"iface\":\"\"}\\n'; " +
            "  fi; " +
            "fi; " +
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
                }
                if (!hsActive) {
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

                const prevType = root.netType;
                const prevConn = root.netConnection;

                root.hotspotActive = hsActive;
                root.hotspotSsid = hsActive ? (hsSsid.length > 0 ? hsSsid : "Hotspot") : "";

                if (detectedType === "none" && root.wifiBusy && prevType === "wifi" && prevConn.length > 0) {
                    return;
                }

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
                    root.cancelWifiQualityTest();
                    root.clearWifiQualityResult();
                } else if (detectedType === "wifi" && detectedConn.length > 0) {
                    if (prevType !== "wifi" || prevConn !== detectedConn) {
                        root.cancelWifiQualityTest();
                        root.clearWifiQualityResult();
                    }
                    if (root._refreshDetailsAfterNextPoll || prevType !== "wifi" || prevConn !== detectedConn) {
                        root._refreshDetailsAfterNextPoll = false;
                        root.refreshActiveWifiDetails();
                    }
                }
            }
        }
        onExited: {
            if (root._rerunNmcliAfterFinish) {
                root._rerunNmcliAfterFinish = false;
                root.nmcliRerunTimer.restart();
            }
        }
    }

    readonly property Timer nmcliRerunTimer: Timer {
        interval: 0
        repeat: false
        onTriggered: root.refresh()
    }

    readonly property Timer wifiActionNextTimer: Timer {
        interval: 0
        repeat: false
        onTriggered: {
            const cmd = root._pendingWifiActionCmd;
            const fb = root._pendingWifiActionFallback;
            root._pendingWifiActionCmd = null;
            root._pendingWifiActionFallback = null;
            if (cmd)
                root._launchWifiActionStep(cmd, fb);
        }
    }

    readonly property Timer wifiDetailsRetryTimer: Timer {
        interval: 0
        repeat: false
        onTriggered: root.refreshActiveWifiDetails()
    }

    readonly property Timer wifiBandNoticeTimer: Timer {
        interval: 5000
        repeat: false
        onTriggered: root.wifiBandNotice = ""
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
                const dns4List = [];
                const dns6List = [];
                for (let i = 0; i < lines.length; i++) {
                    const line = lines[i].trim();
                    const colon = line.indexOf(":");
                    if (colon <= 0)
                        continue;
                    const key = line.slice(0, colon).trim();
                    const val = line.slice(colon + 1).trim().replace(/\\:/g, ":");
                    if (val.length === 0)
                        continue;
                    if (key === "GENERAL.HWADDR")
                        root._tmpDetailMac = val;
                    else if (key.indexOf("IP4.ADDRESS") === 0 && root._tmpDetailIp4.length === 0)
                        root._tmpDetailIp4 = val;
                    else if (key === "IP4.GATEWAY" && root._tmpDetailGateway.length === 0)
                        root._tmpDetailGateway = val;
                    else if (key.indexOf("IP4.DNS") === 0 && dns4List.indexOf(val) === -1)
                        dns4List.push(val);
                    else if (key.indexOf("IP6.ADDRESS") === 0 && root._tmpDetailIp6.length === 0)
                        root._tmpDetailIp6 = val;
                    else if (key === "IP6.GATEWAY" && root._tmpDetailIp6Gateway.length === 0)
                        root._tmpDetailIp6Gateway = val;
                    else if (key.indexOf("IP6.DNS") === 0 && dns6List.indexOf(val) === -1)
                        dns6List.push(val);
                }
                root._tmpDetailDns = dns4List.join(", ");
                root._tmpDetailIp6Dns = dns6List.join(", ");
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
                const byBssid = {};
                const apList = [];
                for (let i = 0; i < lines.length; i++) {
                    const raw = lines[i];
                    if (!raw || raw.trim().length === 0)
                        continue;
                    const parts = root._splitNmcliEscaped(raw);
                    if (parts.length < 8)
                        continue;
                    const activeStr = parts[0].trim().toLowerCase();
                    const inUseStr = parts[1].trim();
                    const inUse = (activeStr === "yes" || inUseStr === "*");
                    const ssid = parts[2].trim();
                    const bssid = parts[3].trim().toUpperCase();
                    const freq = parts[4].trim();
                    const chan = parseInt(parts[5].trim(), 10) || 0;
                    const sig = Math.max(0, Math.min(100, parseInt(parts[6].trim(), 10) || 0));
                    const rate = parts.slice(7).join(":").trim();

                    if (inUse && root._tmpDetailFreq.length === 0) {
                        root._tmpDetailFreq = freq;
                        root._tmpDetailRate = rate;
                    }
                    if (ssid.length === 0 || !root.isValidMacAddress(bssid))
                        continue;

                    const freqMhz = parseInt(freq, 10) || 0;
                    const bandLabel = root._bandLabelFromFreqMhz(freqMhz);
                    const prev = byBssid[bssid];
                    if (!prev || (inUse && !prev.inUse) || (inUse === prev.inUse && sig > prev.signal)) {
                        byBssid[bssid] = {
                            ssid: ssid,
                            bssid: bssid,
                            freq: freq,
                            freqMhz: freqMhz,
                            bandLabel: bandLabel,
                            channel: chan,
                            signal: sig,
                            inUse: inUse
                        };
                    }
                }
                const keys = Object.keys(byBssid);
                for (let k = 0; k < keys.length; k++)
                    apList.push(byBssid[keys[k]]);
                root._tmpScannedAps = apList;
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
                for (let i = 0; i < lines.length; i++) {
                    const line = lines[i];
                    const colon = line.indexOf(":");
                    if (colon <= 0)
                        continue;
                    const key = line.slice(0, colon).trim();
                    const val = line.slice(colon + 1).trim().replace(/\\:/g, ":");
                    if (key === "connection.uuid") {
                        root._tmpDetailUuid = val;
                    } else if (key === "connection.autoconnect") {
                        root._tmpDetailAutoconnect = val.toLowerCase() === "yes";
                    } else if (key === "connection.autoconnect-priority") {
                        root._tmpDetailAutoconnectPriority = parseInt(val, 10) || 0;
                    } else if (key === "connection.metered") {
                        const m = val.toLowerCase();
                        root._tmpDetailMetered = (m === "yes" || m === "guess-yes");
                    } else if (key === "ipv4.method") {
                        root._tmpDetailIpv4Method = (val.toLowerCase() === "manual") ? "manual" : "auto";
                    } else if (key === "ipv4.addresses") {
                        root._tmpDetailIpv4Addresses = val;
                    } else if (key === "ipv4.gateway") {
                        root._tmpDetailIpv4Gateway = val;
                    } else if (key === "ipv4.dns") {
                        root._tmpDetailProfileDns = val;
                    } else if (key === "ipv4.ignore-auto-dns") {
                        root._tmpDetailIgnoreAutoDns = val.toLowerCase() === "yes";
                    } else if (key === "ipv6.method") {
                        const m6 = val.toLowerCase();
                        if (m6 === "disabled" || m6 === "ignore")
                            root._tmpDetailIpv6Method = "disabled";
                        else if (m6 === "manual")
                            root._tmpDetailIpv6Method = "manual";
                        else
                            root._tmpDetailIpv6Method = m6.length > 0 ? m6 : "auto";
                    } else if (key === "ipv6.addresses") {
                        root._tmpDetailIpv6Addresses = val;
                    } else if (key === "ipv6.gateway") {
                        root._tmpDetailIpv6Gateway = val;
                    } else if (key === "ipv6.dns") {
                        root._tmpDetailIpv6ConfigDns = val;
                    } else if (key === "ipv6.ignore-auto-dns") {
                        root._tmpDetailIpv6IgnoreAutoDns = val.toLowerCase() === "yes";
                    } else if (key === "802-11-wireless.ssid") {
                        root._tmpDetailSsid = val;
                    } else if (key === "802-11-wireless.band") {
                        const b = val.toLowerCase();
                        root._tmpDetailBand = (b === "a" || b === "bg") ? b : "";
                    } else if (key === "802-11-wireless.bssid") {
                        root._tmpDetailPinnedBssid = val.toUpperCase();
                    } else if (key === "802-11-wireless.cloned-mac-address") {
                        const cm = val.toLowerCase();
                        if (cm === "random")
                            root._tmpDetailClonedMac = "random";
                        else if (cm === "stable")
                            root._tmpDetailClonedMac = "stable";
                        else
                            root._tmpDetailClonedMac = "preserve";
                    } else if (key === "802-11-wireless-security.key-mgmt") {
                        root._tmpDetailKeyMgmt = val.toLowerCase();
                    }
                }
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

    readonly property Process wifiQualityProc: Process {
        stdout: StdioCollector {
            id: wifiQualityOut
            onStreamFinished: {
                root._wifiQualityOutBuf = wifiQualityOut.text;
                root._wifiQualityOutDone = true;
                root._maybeFinishWifiQuality();
            }
        }
        stderr: StdioCollector {
            id: wifiQualityErr
            onStreamFinished: {
                root._wifiQualityErrBuf = wifiQualityErr.text;
                root._wifiQualityErrDone = true;
                root._maybeFinishWifiQuality();
            }
        }
        onExited: function(exitCode, exitStatus) {
            root._wifiQualityExitCode = exitCode;
            root._wifiQualityExited = true;
            root._maybeFinishWifiQuality();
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
    // On-Demand Bluetooth Processes (adapter metadata, device info, pactl cards)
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
            "alias_val=$(printf '%s\\n' \"$show_out\" | sed -n 's/^[[:space:]]*Alias:[[:space:]]*//p' | head -n 1); " +
            "disc_to=$(printf '%s\\n' \"$show_out\" | sed -n 's/^[[:space:]]*DiscoverableTimeout:[[:space:]]*//p' | head -n 1); " +
            "printf 'POWERED:%s\\nDISCOVERABLE:%s\\nPAIRABLE:%s\\nALIAS:%s\\nDISC_TIMEOUT:%s\\n' \"$powered\" \"$disc\" \"$pair\" \"$alias_val\" \"$disc_to\"; " +
            "echo '---PAIRED---'; bluetoothctl devices Paired 2>/dev/null || true; " +
            "echo '---CONNECTED---'; bluetoothctl devices Connected 2>/dev/null || true; " +
            "echo '---ALL---'; all_out=$(bluetoothctl devices 2>/dev/null || true); printf '%s\\n' \"$all_out\"; " +
            "echo '---INFO---'; " +
            "if [ \"$powered\" = \"1\" ]; then " +
            "  printf '%s\\n' \"$all_out\" | awk '/^Device / {print $2}' | head -n 16 | while read -r mac; do " +
            "    [ -n \"$mac\" ] || continue; " +
            "    info=$(bluetoothctl info \"$mac\" 2>/dev/null || true); " +
            "    trusted=$(printf '%s\\n' \"$info\" | awk '/Trusted:/ {print $2; exit}'); " +
            "    blocked=$(printf '%s\\n' \"$info\" | awk '/Blocked:/ {print $2; exit}'); " +
            "    bat=$(printf '%s\\n' \"$info\" | sed -n 's/.*Battery Percentage:.*(\\([0-9][0-9]*\\)).*/\\1/p' | head -n 1); " +
            "    printf '%s|%s|%s|%s\\n' \"$mac\" \"${trusted:-no}\" \"${blocked:-no}\" \"${bat:--1}\"; " +
            "  done; " +
            "fi"
        ]
        stdout: StdioCollector {
            id: btRefreshOut
            onStreamFinished: {
                root._btRefreshBuf = btRefreshOut.text;
                root._btRefreshOutDone = true;
                root._maybeFinishBtRefresh();
            }
        }
        onExited: {
            root._btRefreshExited = true;
            root._maybeFinishBtRefresh();
        }
    }

    readonly property Process btActionProc: Process {
        stderr: StdioCollector {
            id: btActionErr
            onStreamFinished: {
                root._btActionErrBuf = btActionErr.text;
                root._btActionErrDone = true;
                root._maybeFinishBtAction();
            }
        }
        onExited: function(exitCode, exitStatus) {
            root._btActionExitCode = exitCode;
            root._btActionExited = true;
            root._maybeFinishBtAction();
        }
    }

    readonly property Process btAudioCardsProc: Process {
        command: [
            "sh",
            "-c",
            "if ! command -v pactl >/dev/null 2>&1; then echo 'PACTL_MISSING'; exit 0; fi; " +
            "pactl -f json list cards 2>/dev/null || echo 'PACTL_ERR'"
        ]
        stdout: StdioCollector {
            id: btAudioCardsOut
            onStreamFinished: {
                root._btAudioBuf = btAudioCardsOut.text;
                root._btAudioOutDone = true;
                root._maybeFinishBtAudioCards();
            }
        }
        onExited: function(exitCode, exitStatus) {
            root._btAudioExitCode = exitCode;
            root._btAudioExited = true;
            root._maybeFinishBtAudioCards();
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
