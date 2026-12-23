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

    property string pendingPasswordSsid: ""
    property bool showAllWifi: false
    readonly property int collapsedWifiLimit: 5

    // Level-2 Saved Wi-Fi filter
    property string savedWifiFilter: ""

    // Level-2 Custom DNS, IPv4 & IPv6 state
    property string dnsMode: "auto"
    property string dnsDraft: ""
    property string dnsValidationError: ""
    property string ipv4ModeDraft: "auto"
    property string ipv4AddressDraft: ""
    property string ipv4GatewayDraft: ""
    property string ipv4ValidationError: ""
    property string ipv6ModeDraft: "auto"
    property string ipv6AddressDraft: ""
    property string ipv6GatewayDraft: ""
    property string ipv6ValidationError: ""
    property string ipv6DnsMode: "auto"
    property string ipv6DnsDraft: ""
    property string ipv6DnsValidationError: ""
    readonly property var dnsPresets: [
        { id: "auto", label: "Auto (DHCP)", servers: "", ignoreAuto: false },
        { id: "cloudflare", label: "Cloudflare 1.1.1.1", servers: "1.1.1.1, 1.0.0.1", ignoreAuto: true },
        { id: "google", label: "Google 8.8.8.8", servers: "8.8.8.8, 8.8.4.4", ignoreAuto: true },
        { id: "quad9", label: "Quad9 9.9.9.9", servers: "9.9.9.9, 149.112.112.112", ignoreAuto: true },
        { id: "custom", label: "Custom", servers: "", ignoreAuto: true }
    ]
    readonly property var ipv6DnsPresets: [
        { id: "auto", label: "Auto", servers: "" },
        { id: "cloudflare", label: "Cloudflare", servers: "2606:4700:4700::1111, 2606:4700:4700::1001" },
        { id: "google", label: "Google", servers: "2001:4860:4860::8888, 2001:4860:4860::8844" },
        { id: "quad9", label: "Quad9", servers: "2620:fe::fe, 2620:fe::9" },
        { id: "custom", label: "Custom", servers: "" }
    ]

    // Level-2 Hotspot Settings form state (ephemeral; passphrase cleared on exit)
    property string hsSsidDraft: ""
    property string hsPassDraft: ""
    property string hsBandDraft: "5"
    property bool hsShowPass: false
    property bool hsFormDirty: false
    property string hsValidationError: ""
    property string hsSavedNotice: ""

    // 2-step 4s destructive confirmation states
    property string armedForgetWifi: ""
    property string armedRemoveBt: ""

    // Level-2 Bluetooth Adapter Settings state
    property string btAliasDraft: ""
    property bool btAliasDirty: false
    property string btAliasValidationError: ""
    readonly property var btTimeoutPresets: [
        { sec: 120, label: "2m" },
        { sec: 180, label: "3m" },
        { sec: 300, label: "5m" },
        { sec: 0, label: "Always" }
    ]

    // Copy capability & feedback
    property bool hasWlCopy: false
    property bool ipCopied: false
    property bool ip6Copied: false
    property bool pskCopied: false
    property string copiedClientIp: ""

    readonly property int sameSsidApCount: (NetworkService.activeWifiSameSsidAps
        && typeof NetworkService.activeWifiSameSsidAps.length === "number")
        ? NetworkService.activeWifiSameSsidAps.length
        : 0

    readonly property bool has5GhzAp: {
        const list = NetworkService.activeWifiSameSsidAps;
        if (!list || typeof list.length !== "number")
            return false;
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].bandLabel === "5 GHz")
                return true;
        }
        return false;
    }

    readonly property bool has24GhzAp: {
        const list = NetworkService.activeWifiSameSsidAps;
        if (!list || typeof list.length !== "number")
            return false;
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].bandLabel === "2.4 GHz")
                return true;
        }
        return false;
    }

    readonly property bool has6GhzAp: {
        const list = NetworkService.activeWifiSameSsidAps;
        if (!list || typeof list.length !== "number")
            return false;
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].bandLabel === "6 GHz")
                return true;
        }
        return false;
    }

    readonly property bool hasMultiBandAps: (pageRoot.has5GhzAp && pageRoot.has24GhzAp)
        || (pageRoot.has5GhzAp && pageRoot.has6GhzAp)
        || (pageRoot.has24GhzAp && pageRoot.has6GhzAp)

    readonly property string activeWifiApBand: {
        const list = NetworkService.activeWifiSameSsidAps;
        if (list && typeof list.length === "number") {
            for (let i = 0; i < list.length; i++) {
                if (list[i] && list[i].inUse && String(list[i].bandLabel || "").length > 0)
                    return String(list[i].bandLabel);
            }
        }
        const freqMhz = parseInt(String(NetworkService.wifiActiveDetails.freq || ""), 10) || 0;
        if (freqMhz >= 5925 && freqMhz <= 7125)
            return "6 GHz";
        if (freqMhz >= 4900 && freqMhz < 5925)
            return "5 GHz";
        if (freqMhz >= 2400 && freqMhz < 2500)
            return "2.4 GHz";
        return "";
    }

    readonly property bool wifiDetailsAvailable: (NetworkService.netType === "wifi" && NetworkService.netConnection.length > 0)
        || (NetworkService.wifiBusy && String(NetworkService.wifiActiveDetails.connection || "").length > 0)

    readonly property var visibleWifiNetworks: {
        const list = NetworkService.wifiNetworks || [];
        if (pageRoot.showAllWifi || list.length <= pageRoot.collapsedWifiLimit)
            return list;
        return list.slice(0, pageRoot.collapsedWifiLimit);
    }

    readonly property var filteredSavedWifi: {
        const list = NetworkService.savedWifiConnections || [];
        const q = pageRoot.savedWifiFilter.trim().toLowerCase();
        if (q.length === 0)
            return list;
        const out = [];
        for (let i = 0; i < list.length; i++) {
            if (String(list[i].name || "").toLowerCase().indexOf(q) !== -1)
                out.push(list[i]);
        }
        return out;
    }

    readonly property var visibleBtDevices: {
        const list = NetworkService.btDevices || [];
        if (!NetworkService.hideUnnamedBle)
            return list;
        const out = [];
        for (let i = 0; i < list.length; i++) {
            if (!NetworkService.isUnnamedBleDevice(list[i]))
                out.push(list[i]);
        }
        return out;
    }

    readonly property int hiddenUnnamedBleCount: {
        const list = NetworkService.btDevices || [];
        let hidden = 0;
        for (let i = 0; i < list.length; i++) {
            if (NetworkService.isUnnamedBleDevice(list[i]))
                hidden++;
        }
        return hidden;
    }

    readonly property bool isTwoCol: pageRoot.width >= 940
    readonly property int sidePad: pageRoot.width < 680 ? 16 : (pageRoot.width >= 1060 ? 32 : 24)

    contentWidth: width
    contentHeight: contentCol.implicitHeight + pageRoot.sidePad * 2
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Component.onCompleted: {
        wlCopyProbe.running = true;
        NetworkService.refreshWifi(false);
        NetworkService.refreshSavedWifi();
        if (EnvConfig.hasHotspot)
            NetworkService.refreshHotspotDetails();
        NetworkService.refreshBluetooth();
        if (pageRoot.activeSubPage === "wifi-details") {
            NetworkService.refreshActiveWifiDetails();
            pageRoot.syncDnsFromDetails();
            pageRoot.syncIpv4FromDetails();
            pageRoot.syncIpv6FromDetails();
            pageRoot.syncIpv6DnsFromDetails();
        } else if (pageRoot.activeSubPage === "hotspot-config") {
            pageRoot.enterHotspotConfig();
        } else if (pageRoot.activeSubPage === "bluetooth-advanced") {
            pageRoot.enterBluetoothAdvanced();
        }
    }

    Component.onDestruction: {
        NetworkService.clearWifiPassword();
        NetworkService.cancelWifiQualityTest();
        NetworkService.clearHotspotPassword();
        pageRoot.hsPassDraft = "";
    }

    onActiveSubPageChanged: {
        if (pageRoot.activeSubPage !== "wifi-details") {
            NetworkService.clearWifiPassword();
            NetworkService.cancelWifiQualityTest();
            pageRoot.dnsValidationError = "";
            pageRoot.ipv4ValidationError = "";
            pageRoot.ipv6ValidationError = "";
            pageRoot.ipv6DnsValidationError = "";
            NetworkService.wifiBandNotice = "";
        }
        if (pageRoot.activeSubPage !== "hotspot-config") {
            NetworkService.clearHotspotPassword();
            pageRoot.hsPassDraft = "";
            pageRoot.hsShowPass = false;
            pageRoot.hsFormDirty = false;
            pageRoot.hsValidationError = "";
            pageRoot.hsSavedNotice = "";
            NetworkService.hotspotError = "";
        }
        if (pageRoot.activeSubPage !== "bluetooth-advanced") {
            pageRoot.btAliasDirty = false;
            pageRoot.btAliasValidationError = "";
        }

        if (pageRoot.activeSubPage === "wifi-details") {
            NetworkService.refreshActiveWifiDetails();
            pageRoot.syncDnsFromDetails();
            pageRoot.syncIpv4FromDetails();
            pageRoot.syncIpv6FromDetails();
            pageRoot.syncIpv6DnsFromDetails();
        } else if (pageRoot.activeSubPage === "saved-wifi") {
            NetworkService.refreshSavedWifi();
        } else if (pageRoot.activeSubPage === "hotspot-config") {
            pageRoot.enterHotspotConfig();
        } else if (pageRoot.activeSubPage === "bluetooth-advanced") {
            pageRoot.enterBluetoothAdvanced();
        }
    }

    Connections {
        target: NetworkService
        function onWifiActiveDetailsChanged() {
            pageRoot.syncDnsFromDetails();
            pageRoot.syncIpv4FromDetails();
            pageRoot.syncIpv6FromDetails();
            pageRoot.syncIpv6DnsFromDetails();
        }
        function onNetTypeChanged() {
            if (pageRoot.activeSubPage === "wifi-details"
                && NetworkService.netType === "wifi"
                && NetworkService.netConnection.length > 0)
                NetworkService.refreshActiveWifiDetails();
        }
        function onNetConnectionChanged() {
            NetworkService.clearWifiPassword();
            NetworkService.cancelWifiQualityTest();
            NetworkService.clearWifiQualityResult();
            if (pageRoot.activeSubPage === "wifi-details"
                && NetworkService.netType === "wifi"
                && NetworkService.netConnection.length > 0)
                NetworkService.refreshActiveWifiDetails();
        }
        function onHotspotDetailsChanged() {
            if (!pageRoot.hsFormDirty)
                pageRoot.syncHotspotFromDetails();
        }
        function onHotspotCurrentPassChanged() {
            if (!pageRoot.hsFormDirty && NetworkService.hotspotPassLoaded)
                pageRoot.hsPassDraft = NetworkService.hotspotCurrentPass;
        }
        function onHotspotConfigSaved(restarted) {
            pageRoot.hsFormDirty = false;
            pageRoot.hsSavedNotice = restarted
                ? "Configuration saved & hotspot restarted"
                : "Configuration saved";
            hsSavedTimer.restart();
        }
        function onBtAliasChanged() {
            if (!pageRoot.btAliasDirty)
                pageRoot.btAliasDraft = NetworkService.btAlias;
        }
    }

    function enterBluetoothAdvanced(): void {
        pageRoot.btAliasDirty = false;
        pageRoot.btAliasValidationError = "";
        pageRoot.btAliasDraft = NetworkService.btAlias;
        NetworkService.refreshBluetooth();
        NetworkService.refreshBtAudioCards();
    }

    function formatBtTimeoutLabel(sec): string {
        const s = Math.max(0, Math.round(Number(sec) || 0));
        if (s === 0)
            return "Always visible (no timeout)";
        const mins = Math.floor(s / 60);
        const rem = s % 60;
        if (mins === 0)
            return s + " seconds";
        if (rem === 0)
            return mins + (mins === 1 ? " minute" : " minutes");
        return mins + "m " + rem + "s";
    }

    function applyBluetoothAlias(): void {
        const clean = pageRoot.btAliasDraft.trim();
        if (clean.length < 1 || clean.length > 64) {
            pageRoot.btAliasValidationError = "Adapter alias must be 1–64 characters.";
            return;
        }
        if (/[\x00-\x1F\x7F]/.test(clean)) {
            pageRoot.btAliasValidationError = "Adapter alias cannot contain control characters.";
            return;
        }
        pageRoot.btAliasValidationError = "";
        pageRoot.btAliasDirty = false;
        NetworkService.setBluetoothAlias(clean);
    }

    function openSub(subId, subTitle, ctx): void {
        if (typeof pageRoot.openSubPage === "function")
            pageRoot.openSubPage(subId, subTitle, ctx || {});
    }

    function activeWifiTargetId(): string {
        const u = (NetworkService.wifiActiveDetails && NetworkService.wifiActiveDetails.uuid)
            ? String(NetworkService.wifiActiveDetails.uuid).trim()
            : "";
        return u.length > 0 ? u : NetworkService.netConnection;
    }

    function enterHotspotConfig(): void {
        pageRoot.hsFormDirty = false;
        pageRoot.hsShowPass = false;
        pageRoot.hsValidationError = "";
        pageRoot.hsSavedNotice = "";
        NetworkService.hotspotError = "";
        if (EnvConfig.hasHotspot) {
            NetworkService.probeHotspotConfig();
            NetworkService.refreshHotspotDetails();
            NetworkService.loadHotspotPassword();
            pageRoot.syncHotspotFromDetails();
        }
    }

    function syncHotspotFromDetails(): void {
        const d = NetworkService.hotspotDetails;
        if (!d)
            return;
        pageRoot.hsSsidDraft = (d.ssid && d.ssid.length > 0) ? d.ssid : NetworkService.hotspotSsid;
        pageRoot.hsBandDraft = d.band === "2.4" ? "2.4" : "5";
    }

    function syncIpv4FromDetails(): void {
        const d = NetworkService.wifiActiveDetails;
        if (!d)
            return;
        const m = d.ipv4Method === "manual" ? "manual" : "auto";
        pageRoot.ipv4ModeDraft = m;
        if (m === "manual") {
            const addrList = String(d.ipv4Addresses || "").split(",");
            pageRoot.ipv4AddressDraft = addrList.length > 0 ? addrList[0].trim() : "";
            pageRoot.ipv4GatewayDraft = String(d.ipv4Gateway || "").trim();
        } else {
            pageRoot.ipv4AddressDraft = String(d.ip4 || "").trim();
            pageRoot.ipv4GatewayDraft = String(d.gateway || "").trim();
        }
    }

    function syncDnsFromDetails(): void {
        const d = NetworkService.wifiActiveDetails;
        if (!d)
            return;
        const raw = String(d.dnsServers || "").trim();
        const ignoreAuto = Boolean(d.ignoreAutoDns);
        if (!ignoreAuto && raw.length === 0) {
            pageRoot.dnsMode = "auto";
            pageRoot.dnsDraft = "";
            return;
        }
        const norm = raw.replace(/\s+/g, "").replace(/,+/g, ",");
        pageRoot.dnsDraft = raw;
        if (norm === "1.1.1.1,1.0.0.1" || norm === "1.1.1.1")
            pageRoot.dnsMode = "cloudflare";
        else if (norm === "8.8.8.8,8.8.4.4" || norm === "8.8.8.8")
            pageRoot.dnsMode = "google";
        else if (norm === "9.9.9.9,149.112.112.112" || norm === "9.9.9.9")
            pageRoot.dnsMode = "quad9";
        else
            pageRoot.dnsMode = "custom";
    }

    function isValidIpv4(ip): bool {
        const m = String(ip || "").trim().match(/^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$/);
        if (!m)
            return false;
        for (let i = 1; i <= 4; i++) {
            const oct = parseInt(m[i], 10);
            if (isNaN(oct) || oct < 0 || oct > 255)
                return false;
        }
        return true;
    }

    function applyDnsPreset(preset): void {
        if (!preset || NetworkService.netType !== "wifi" || NetworkService.netConnection.length === 0)
            return;
        pageRoot.dnsValidationError = "";
        pageRoot.dnsMode = preset.id;
        if (preset.id === "custom") {
            if (pageRoot.dnsDraft.trim().length === 0 && NetworkService.wifiActiveDetails.dns.length > 0)
                pageRoot.dnsDraft = NetworkService.wifiActiveDetails.dns;
            return;
        }
        pageRoot.dnsDraft = preset.servers;
        NetworkService.setWifiDns(
            NetworkService.netConnection,
            NetworkService.netDevice,
            preset.servers,
            preset.ignoreAuto
        );
    }

    function applyCustomDns(): void {
        if (NetworkService.netType !== "wifi" || NetworkService.netConnection.length === 0)
            return;
        const tokens = pageRoot.dnsDraft.trim().split(/[,\s]+/).filter(function(t) { return t.length > 0; });
        if (tokens.length === 0) {
            pageRoot.dnsValidationError = "";
            pageRoot.dnsMode = "auto";
            NetworkService.setWifiDns(NetworkService.netConnection, NetworkService.netDevice, "", false);
            return;
        }
        for (let i = 0; i < tokens.length; i++) {
            if (!pageRoot.isValidIpv4(tokens[i])) {
                pageRoot.dnsValidationError = "Invalid IPv4 address: " + tokens[i];
                return;
            }
        }
        pageRoot.dnsValidationError = "";
        pageRoot.dnsMode = "custom";
        NetworkService.setWifiDns(
            NetworkService.netConnection,
            NetworkService.netDevice,
            tokens.join(", "),
            true
        );
    }

    function isValidIpv4Cidr(raw): bool {
        const s = String(raw || "").trim();
        const parts = s.split("/");
        if (parts.length !== 2)
            return false;
        if (!pageRoot.isValidIpv4(parts[0]))
            return false;
        if (!/^\d{1,2}$/.test(parts[1]))
            return false;
        const prefix = parseInt(parts[1], 10);
        return !isNaN(prefix) && prefix >= 1 && prefix <= 32;
    }

    function utf8ByteLength(str): int {
        return encodeURIComponent(String(str || "")).replace(/%[0-9A-F]{2}/gi, "x").length;
    }

    function applyIpv4Mode(mode): void {
        if (NetworkService.netType !== "wifi" || NetworkService.netConnection.length === 0)
            return;
        pageRoot.ipv4ValidationError = "";
        pageRoot.ipv4ModeDraft = mode;
        if (mode === "auto") {
            if (NetworkService.wifiActiveDetails.ipv4Method === "manual") {
                NetworkService.setWifiIpv4(
                    pageRoot.activeWifiTargetId(),
                    NetworkService.netDevice,
                    "auto",
                    "",
                    ""
                );
            }
        } else {
            if (pageRoot.ipv4AddressDraft.trim().length === 0)
                pageRoot.ipv4AddressDraft = NetworkService.wifiActiveDetails.ipv4Addresses || NetworkService.wifiActiveDetails.ip4 || "";
            if (pageRoot.ipv4GatewayDraft.trim().length === 0)
                pageRoot.ipv4GatewayDraft = NetworkService.wifiActiveDetails.ipv4Gateway || NetworkService.wifiActiveDetails.gateway || "";
        }
    }

    function applyManualIpv4(): void {
        if (NetworkService.netType !== "wifi" || NetworkService.netConnection.length === 0)
            return;
        const cidr = pageRoot.ipv4AddressDraft.trim();
        const gw = pageRoot.ipv4GatewayDraft.trim();
        if (!pageRoot.isValidIpv4Cidr(cidr)) {
            pageRoot.ipv4ValidationError = "Enter a valid IPv4/CIDR address (e.g. 192.168.1.50/24).";
            return;
        }
        if (gw.length > 0 && !pageRoot.isValidIpv4(gw)) {
            pageRoot.ipv4ValidationError = "Enter a valid IPv4 gateway address (e.g. 192.168.1.1).";
            return;
        }
        pageRoot.ipv4ValidationError = "";
        NetworkService.setWifiIpv4(
            pageRoot.activeWifiTargetId(),
            NetworkService.netDevice,
            "manual",
            cidr,
            gw
        );
    }

    function syncIpv6FromDetails(): void {
        const m = String(NetworkService.activeWifiIpv6Method || "auto").toLowerCase();
        if (m === "manual")
            pageRoot.ipv6ModeDraft = "manual";
        else if (m === "disabled" || m === "ignore")
            pageRoot.ipv6ModeDraft = "disabled";
        else
            pageRoot.ipv6ModeDraft = "auto";

        if (pageRoot.ipv6ModeDraft === "manual") {
            const addrList = String(NetworkService.activeWifiIpv6ManualAddr || "").split(",");
            pageRoot.ipv6AddressDraft = addrList.length > 0 ? addrList[0].trim() : "";
            pageRoot.ipv6GatewayDraft = String(NetworkService.activeWifiIpv6ManualGw || "").trim();
        } else {
            pageRoot.ipv6AddressDraft = String(NetworkService.activeWifiIpv6Address || "").trim();
            pageRoot.ipv6GatewayDraft = String(NetworkService.activeWifiIpv6Gateway || "").trim();
        }
    }

    function syncIpv6DnsFromDetails(): void {
        const raw = String(NetworkService.activeWifiIpv6ConfigDns || "").trim();
        const ignoreAuto = Boolean(NetworkService.activeWifiIpv6IgnoreAutoDns);
        if (!ignoreAuto && raw.length === 0) {
            pageRoot.ipv6DnsMode = "auto";
            pageRoot.ipv6DnsDraft = "";
            return;
        }
        const norm = raw.toLowerCase().replace(/\s+/g, "").replace(/,+/g, ",");
        pageRoot.ipv6DnsDraft = raw;
        if (norm === "2606:4700:4700::1111,2606:4700:4700::1001" || norm === "2606:4700:4700::1111")
            pageRoot.ipv6DnsMode = "cloudflare";
        else if (norm === "2001:4860:4860::8888,2001:4860:4860::8844" || norm === "2001:4860:4860::8888")
            pageRoot.ipv6DnsMode = "google";
        else if (norm === "2620:fe::fe,2620:fe::9" || norm === "2620:fe::fe")
            pageRoot.ipv6DnsMode = "quad9";
        else
            pageRoot.ipv6DnsMode = "custom";
    }

    function applyIpv6Mode(mode: string): void {
        if (NetworkService.netType !== "wifi" || NetworkService.netConnection.length === 0)
            return;
        const cleanMode = String(mode || "").trim().toLowerCase();
        pageRoot.ipv6ValidationError = "";
        pageRoot.ipv6ModeDraft = cleanMode;
        if (cleanMode === "auto" || cleanMode === "disabled") {
            if (NetworkService.activeWifiIpv6Method !== cleanMode) {
                NetworkService.setWifiIpv6Config(pageRoot.activeWifiTargetId(), cleanMode, "", "");
            }
        } else if (cleanMode === "manual") {
            if (pageRoot.ipv6AddressDraft.trim().length === 0)
                pageRoot.ipv6AddressDraft = NetworkService.activeWifiIpv6ManualAddr || NetworkService.activeWifiIpv6Address || "";
            if (pageRoot.ipv6GatewayDraft.trim().length === 0)
                pageRoot.ipv6GatewayDraft = NetworkService.activeWifiIpv6ManualGw || NetworkService.activeWifiIpv6Gateway || "";
        }
    }

    function applyManualIpv6(): void {
        if (NetworkService.netType !== "wifi" || NetworkService.netConnection.length === 0)
            return;
        const cidr = pageRoot.ipv6AddressDraft.trim();
        const gw = pageRoot.ipv6GatewayDraft.trim();
        if (!NetworkService.isValidIpv6Cidr(cidr)) {
            pageRoot.ipv6ValidationError = "Enter a valid IPv6/CIDR address (e.g. 2001:db8::10/64).";
            return;
        }
        if (gw.length > 0 && !NetworkService.isValidIpv6(gw)) {
            pageRoot.ipv6ValidationError = "Enter a valid IPv6 gateway address (e.g. 2001:db8::1).";
            return;
        }
        pageRoot.ipv6ValidationError = "";
        NetworkService.setWifiIpv6Config(pageRoot.activeWifiTargetId(), "manual", cidr, gw);
    }

    function applyIpv6DnsPreset(preset: var): void {
        if (!preset || NetworkService.netType !== "wifi" || NetworkService.netConnection.length === 0)
            return;
        pageRoot.ipv6DnsValidationError = "";
        pageRoot.ipv6DnsMode = preset.id;
        if (preset.id === "custom") {
            if (pageRoot.ipv6DnsDraft.trim().length === 0 && NetworkService.activeWifiIpv6Dns.length > 0)
                pageRoot.ipv6DnsDraft = NetworkService.activeWifiIpv6Dns;
            return;
        }
        pageRoot.ipv6DnsDraft = preset.servers;
        NetworkService.setWifiIpv6Dns(pageRoot.activeWifiTargetId(), preset.servers);
    }

    function applyCustomIpv6Dns(): void {
        if (NetworkService.netType !== "wifi" || NetworkService.netConnection.length === 0)
            return;
        const tokens = pageRoot.ipv6DnsDraft.trim().split(/[,\s]+/).filter(function(t) { return t.length > 0; });
        if (tokens.length === 0) {
            pageRoot.ipv6DnsValidationError = "";
            pageRoot.ipv6DnsMode = "auto";
            NetworkService.setWifiIpv6Dns(pageRoot.activeWifiTargetId(), "");
            return;
        }
        for (let i = 0; i < tokens.length; i++) {
            if (!NetworkService.isValidIpv6(tokens[i])) {
                pageRoot.ipv6DnsValidationError = "Invalid IPv6 address: " + tokens[i];
                return;
            }
        }
        pageRoot.ipv6DnsValidationError = "";
        pageRoot.ipv6DnsMode = "custom";
        NetworkService.setWifiIpv6Dns(pageRoot.activeWifiTargetId(), tokens.join(","));
    }

    function copyIpAddress(ip): void {
        const clean = (ip || "").trim();
        if (!pageRoot.hasWlCopy || clean.length === 0)
            return;
        Quickshell.execDetached(["wl-copy", "--", clean]);
        pageRoot.ipCopied = true;
        ipCopiedTimer.restart();
    }

    function copyIpv6Address(ip: string): void {
        const clean = String(ip || "").trim();
        if (!pageRoot.hasWlCopy || clean.length === 0)
            return;
        Quickshell.execDetached(["wl-copy", "--", clean]);
        pageRoot.ip6Copied = true;
        ip6CopiedTimer.restart();
    }

    function wifiQualityRatingColor(rating: string): color {
        if (rating === "Excellent")
            return Theme.green;
        if (rating === "Good")
            return Theme.accent;
        if (rating === "Fair")
            return Theme.yellow;
        if (rating === "Poor")
            return Theme.red;
        return Theme.subtext1;
    }

    function formatPingSummary(rttMs: real, jitterMs: real, lossPct: real, unreachableLabel: string): string {
        if (rttMs < 0)
            return unreachableLabel;
        const rttStr = Number(rttMs).toFixed(1) + " ms";
        const jitStr = jitterMs >= 0 ? (" · jitter " + Number(jitterMs).toFixed(1) + " ms") : "";
        const lossVal = lossPct >= 0 ? Number(lossPct) : 0;
        const lossStr = " · " + (Math.round(lossVal) === lossVal ? String(Math.round(lossVal)) : lossVal.toFixed(1)) + "% loss";
        return rttStr + jitStr + lossStr;
    }

    function formatRfLinkSummary(res: var): string {
        if (!res)
            return "—";
        const parts = [];
        const dbm = Number(res.signalDbm || 0);
        const pct = Number(res.signalPct || 0);
        if (dbm < 0)
            parts.push(dbm + " dBm" + (pct > 0 ? (" (" + pct + "%)") : ""));
        else if (pct > 0)
            parts.push(pct + "% signal");

        const tx = String(res.txRate || "").trim();
        const rx = String(res.rxRate || "").trim();
        if (tx.length > 0 && rx.length > 0)
            parts.push("TX " + tx.replace(/\s*Mbit\/s$/i, "") + " / RX " + rx);
        else if (tx.length > 0)
            parts.push("TX " + tx);
        else if (rx.length > 0)
            parts.push("RX " + rx);

        return parts.length > 0 ? parts.join(" · ") : "—";
    }

    function formatThroughputSummary(downMbps: real, upMbps: real): string {
        if (downMbps < 0 && upMbps < 0)
            return "Unavailable";
        const downStr = downMbps >= 0 ? ("↓ " + Number(downMbps).toFixed(1) + " Mbps") : "↓ Failed";
        const upStr = upMbps >= 0 ? ("↑ " + Number(upMbps).toFixed(1) + " Mbps") : "↑ Failed";
        return downStr + " · " + upStr;
    }

    function copyWifiPassword(): void {
        const psk = NetworkService.wifiRevealedPsk;
        if (!pageRoot.hasWlCopy || psk.length === 0)
            return;
        Quickshell.execDetached(["wl-copy", "--", psk]);
        pageRoot.pskCopied = true;
        pskCopiedTimer.restart();
    }

    function copyClientIp(ip): void {
        const clean = String(ip || "").trim();
        if (!pageRoot.hasWlCopy || clean.length === 0)
            return;
        Quickshell.execDetached(["wl-copy", "--", clean]);
        pageRoot.copiedClientIp = clean;
        clientIpCopiedTimer.restart();
    }

    function validateAndSaveHotspot(restartAfter): void {
        const ssid = pageRoot.hsSsidDraft.trim();
        const pass = pageRoot.hsPassDraft;
        const ssidBytes = pageRoot.utf8ByteLength(ssid);
        pageRoot.hsSavedNotice = "";

        if (ssidBytes < 1 || ssidBytes > 32) {
            pageRoot.hsValidationError = "SSID must be between 1 and 32 bytes.";
            return;
        }
        if (ssid.indexOf("\"") !== -1 || ssid.indexOf("\n") !== -1 || ssid.indexOf("\r") !== -1) {
            pageRoot.hsValidationError = "SSID cannot contain double quotes or newlines.";
            return;
        }
        const requirePass = !NetworkService.hotspotConfExists || NetworkService.hotspotPassLoaded || pass.length > 0;
        if (requirePass) {
            if (pass.length < 8 || pass.length > 63) {
                pageRoot.hsValidationError = "WPA2 passphrase must be between 8 and 63 characters.";
                return;
            }
            if (pass.indexOf("\"") !== -1 || pass.indexOf("\n") !== -1 || pass.indexOf("\r") !== -1) {
                pageRoot.hsValidationError = "WPA2 passphrase cannot contain double quotes or newlines.";
                return;
            }
        }
        pageRoot.hsValidationError = "";
        NetworkService.saveHotspotConfig(ssid, pass, pageRoot.hsBandDraft, restartAfter);
    }

    function armOrForgetWifi(conName): void {
        if (pageRoot.armedForgetWifi === conName) {
            pageRoot.armedForgetWifi = "";
            confirmResetTimer.stop();
            NetworkService.forgetWifiConnection(conName);
            if (pageRoot.activeSubPage === "wifi-details" && conName === NetworkService.netConnection && typeof pageRoot.closeSubPage === "function")
                pageRoot.closeSubPage();
        } else {
            pageRoot.armedForgetWifi = conName;
            pageRoot.armedRemoveBt = "";
            confirmResetTimer.restart();
        }
    }

    function armOrRemoveBt(mac): void {
        if (pageRoot.armedRemoveBt === mac) {
            pageRoot.armedRemoveBt = "";
            confirmResetTimer.stop();
            NetworkService.removeBtDevice(mac);
        } else {
            pageRoot.armedRemoveBt = mac;
            pageRoot.armedForgetWifi = "";
            confirmResetTimer.restart();
        }
    }

    Timer {
        id: confirmResetTimer
        interval: 4000
        repeat: false
        onTriggered: {
            pageRoot.armedForgetWifi = "";
            pageRoot.armedRemoveBt = "";
        }
    }

    Timer {
        id: ipCopiedTimer
        interval: 2000
        repeat: false
        onTriggered: pageRoot.ipCopied = false
    }

    Timer {
        id: ip6CopiedTimer
        interval: 2000
        repeat: false
        onTriggered: pageRoot.ip6Copied = false
    }

    Timer {
        id: pskCopiedTimer
        interval: 2000
        repeat: false
        onTriggered: pageRoot.pskCopied = false
    }

    Timer {
        id: clientIpCopiedTimer
        interval: 2000
        repeat: false
        onTriggered: pageRoot.copiedClientIp = ""
    }

    Timer {
        id: hsSavedTimer
        interval: 3500
        repeat: false
        onTriggered: pageRoot.hsSavedNotice = ""
    }

    Process {
        id: wlCopyProbe
        command: ["wl-copy", "--version"]
        onExited: function(exitCode) {
            pageRoot.hasWlCopy = (exitCode === 0);
        }
    }

    component CompactPillBtn: Rectangle {
        id: pillBtn

        property string text: ""
        property bool highlighted: false
        property bool emphasized: false
        property bool danger: false
        property bool armed: false
        property bool activeEnabled: true
        property bool inTrack: false

        signal clicked()

        implicitWidth: pillBtnLbl.implicitWidth + 16
        implicitHeight: 26
        radius: 7
        border.width: 0
        opacity: pillBtn.activeEnabled ? 1.0 : 0.45
        scale: (pillBtn.activeEnabled && pillBtnMouse.pressed) ? Theme.pressScale : 1.0
        color: {
            if (pillBtn.armed)
                return Theme.red;
            if (pillBtn.highlighted) {
                if (pillBtn.emphasized) {
                    return (pillBtn.activeEnabled && pillBtnMouse.containsMouse)
                        ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.36)
                        : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.26);
                }
                return (pillBtn.activeEnabled && pillBtnMouse.containsMouse)
                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.28)
                    : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20);
            }
            if (pillBtn.danger) {
                return (pillBtn.activeEnabled && pillBtnMouse.containsMouse)
                    ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.24)
                    : Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.14);
            }
            if (pillBtn.inTrack) {
                return (pillBtn.activeEnabled && pillBtnMouse.containsMouse)
                    ? Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.50)
                    : "transparent";
            }
            return (pillBtn.activeEnabled && pillBtnMouse.containsMouse)
                ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.72)
                : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.50);
        }

        Behavior on scale { Anim { kind: "spatialFast" } }
        Behavior on color { CAnim { kind: "effectsFast" } }

        Text {
            id: pillBtnLbl
            anchors.centerIn: parent
            text: pillBtn.text
            font.family: Theme.fontFamilySans
            font.pixelSize: Theme.fontSizeXs
            font.weight: (pillBtn.highlighted || pillBtn.armed) ? Font.DemiBold : Font.Medium
            color: {
                if (pillBtn.armed)
                    return Theme.accentForeground;
                if (pillBtn.highlighted)
                    return pillBtn.emphasized ? Theme.text : Theme.accent;
                if (pillBtn.danger)
                    return Theme.red;
                return (pillBtn.activeEnabled && pillBtnMouse.containsMouse) ? Theme.text : Theme.subtext1;
            }
        }

        MouseArea {
            id: pillBtnMouse
            anchors.fill: parent
            enabled: pillBtn.activeEnabled
            hoverEnabled: true
            cursorShape: pillBtn.activeEnabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: pillBtn.clicked()
        }
    }

    component DetailKvRow: RowLayout {
        id: kvRoot

        property string label: ""
        property string value: ""

        Layout.fillWidth: true
        spacing: Theme.spaceSm

        Text {
            text: kvRoot.label
            font.family: Theme.fontFamilySans
            font.pixelSize: Theme.fontSizeSm
            color: Theme.subtext0
        }

        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideRight
            text: kvRoot.value.length > 0 ? kvRoot.value : "—"
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSm
            color: Theme.text
        }
    }

    component BtDeviceRow: PrefRow {
        id: btRow
        required property var devData
        readonly property bool isRemoveArmed: pageRoot.armedRemoveBt === btRow.devData.mac

        showDivider: true
        highlighted: btRow.devData.connected
        stackOnCompact: true
        icon: btRow.devData.connected ? "󰂱" : "󰂯"
        title: btRow.devData.name
        subtitle: btRow.isRemoveArmed
            ? "Click Confirm within 4s to remove this device"
            : ((btRow.devData.connected ? "Connected" : (btRow.devData.paired ? "Paired" : "Discovered")) +
                (btRow.devData.trusted ? " · Trusted" : "") +
                " · " + btRow.devData.mac)

        Rectangle {
            visible: btRow.devData.battery >= 0
            implicitWidth: btBatLbl.implicitWidth + 12
            implicitHeight: 22
            radius: Theme.radiusPill
            color: btRow.devData.battery <= 20
                ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.16)
                : Qt.rgba(Theme.green.r, Theme.green.g, Theme.green.b, 0.14)
            border.width: 0
            border.color: btRow.devData.battery <= 20
                ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.5)
                : Qt.rgba(Theme.green.r, Theme.green.g, Theme.green.b, 0.45)

            Text {
                id: btBatLbl
                anchors.centerIn: parent
                text: "󰥉 " + btRow.devData.battery + "%"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeXs
                font.weight: Font.DemiBold
                color: btRow.devData.battery <= 20 ? Theme.red : Theme.green
            }
        }

        CompactPillBtn {
            visible: btRow.devData.paired
            text: btRow.devData.trusted ? "Trusted" : "Trust"
            highlighted: btRow.devData.trusted
            activeEnabled: !NetworkService.btBusy
            onClicked: NetworkService.toggleBtTrust(btRow.devData.mac, btRow.devData.trusted)
        }

        Rectangle {
            implicitWidth: btActLbl.implicitWidth + 20
            implicitHeight: 28
            radius: 8
            opacity: NetworkService.btBusy ? 0.6 : 1.0
            scale: btActMouse.pressed ? Theme.pressScale : 1.0
            color: btRow.devData.connected
                ? (btActMouse.containsMouse
                    ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.72)
                    : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.50))
                : (btActMouse.containsMouse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.30) : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20))
            border.width: 0
            border.color: Theme.glassBorder

            Behavior on scale { Anim { kind: "spatialFast" } }
            Behavior on color { CAnim { kind: "effectsFast" } }

            Text {
                id: btActLbl
                anchors.centerIn: parent
                text: btRow.devData.connected ? "Disconnect" : (btRow.devData.paired ? "Connect" : "Pair")
                font.family: Theme.fontFamilySans
                font.pixelSize: 12
                font.weight: Font.Medium
                color: btRow.devData.connected ? Theme.text : Theme.accent
            }

            MouseArea {
                id: btActMouse
                anchors.fill: parent
                enabled: !NetworkService.btBusy
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (btRow.devData.connected)
                        NetworkService.disconnectBtDevice(btRow.devData.mac);
                    else if (btRow.devData.paired)
                        NetworkService.connectBtDevice(btRow.devData.mac);
                    else
                        NetworkService.pairBtDevice(btRow.devData.mac);
                }
            }
        }

        CompactPillBtn {
            visible: btRow.devData.paired
            text: btRow.isRemoveArmed ? "Confirm?" : "Forget"
            danger: true
            armed: btRow.isRemoveArmed
            activeEnabled: !NetworkService.btBusy
            onClicked: pageRoot.armOrRemoveBt(btRow.devData.mac)
        }
    }

    component BtAdvancedDeviceItem: ColumnLayout {
        id: btAdvItem
        required property var devData
        required property int itemIndex
        readonly property bool isRemoveArmed: pageRoot.armedRemoveBt === btAdvItem.devData.mac
        readonly property bool showManageStrip: Boolean(btAdvItem.devData.paired || btAdvItem.devData.connected || btAdvItem.devData.blocked)
        readonly property var audioCard: btAdvItem.devData.connected
            ? NetworkService.btAudioCardForMac(btAdvItem.devData.mac)
            : null
        readonly property var audioProfiles: (btAdvItem.audioCard
            && btAdvItem.audioCard.profiles
            && typeof btAdvItem.audioCard.profiles.length === "number")
            ? btAdvItem.audioCard.profiles
            : []

        Layout.fillWidth: true
        spacing: 0

        PrefRow {
            showDivider: btAdvItem.itemIndex > 0
            highlighted: btAdvItem.devData.connected
            stackOnCompact: true
            icon: btAdvItem.devData.blocked ? "󰂭" : (btAdvItem.devData.connected ? "󰂱" : "󰂯")
            iconColor: btAdvItem.devData.blocked
                ? Theme.red
                : (btAdvItem.devData.connected ? Theme.accent : Theme.subtext1)
            title: btAdvItem.devData.name
            subtitle: btAdvItem.isRemoveArmed
                ? "Click Confirm within 4s to remove this device"
                : ((btAdvItem.devData.connected ? "Connected" : (btAdvItem.devData.paired ? "Paired" : "Discovered")) +
                    (btAdvItem.devData.trusted ? " · Trusted" : "") +
                    (btAdvItem.devData.blocked ? " · Blocked" : "") +
                    " · " + btAdvItem.devData.mac)

            Rectangle {
                visible: btAdvItem.devData.battery >= 0
                implicitWidth: advBatLbl.implicitWidth + 12
                implicitHeight: 22
                radius: Theme.radiusPill
                color: btAdvItem.devData.battery <= 20
                    ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.16)
                    : Qt.rgba(Theme.green.r, Theme.green.g, Theme.green.b, 0.14)
                border.width: 0
                border.color: btAdvItem.devData.battery <= 20
                    ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.5)
                    : Qt.rgba(Theme.green.r, Theme.green.g, Theme.green.b, 0.45)

                Text {
                    id: advBatLbl
                    anchors.centerIn: parent
                    text: "󰥉 " + btAdvItem.devData.battery + "%"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeXs
                    font.weight: Font.DemiBold
                    color: btAdvItem.devData.battery <= 20 ? Theme.red : Theme.green
                }
            }

            Rectangle {
                visible: btAdvItem.devData.blocked
                implicitWidth: advBlkBadgeLbl.implicitWidth + 12
                implicitHeight: 22
                radius: Theme.radiusPill
                color: Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.16)
                border.width: 0
                border.color: Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.45)

                Text {
                    id: advBlkBadgeLbl
                    anchors.centerIn: parent
                    text: "Blocked"
                    font.family: Theme.fontFamilySans
                    font.pixelSize: Theme.fontSizeXs
                    font.weight: Font.DemiBold
                    color: Theme.red
                }
            }

            Rectangle {
                visible: btAdvItem.devData.trusted && !btAdvItem.devData.blocked
                implicitWidth: advTrustBadgeLbl.implicitWidth + 12
                implicitHeight: 22
                radius: Theme.radiusPill
                color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)
                border.width: 0
                border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45)

                Text {
                    id: advTrustBadgeLbl
                    anchors.centerIn: parent
                    text: "Trusted"
                    font.family: Theme.fontFamilySans
                    font.pixelSize: Theme.fontSizeXs
                    font.weight: Font.DemiBold
                    color: Theme.accent
                }
            }

            Rectangle {
                visible: !btAdvItem.devData.blocked || btAdvItem.devData.connected
                implicitWidth: advActLbl.implicitWidth + 20
                implicitHeight: 28
                radius: 8
                opacity: NetworkService.btBusy ? 0.6 : 1.0
                scale: advActMouse.pressed ? Theme.pressScale : 1.0
                color: btAdvItem.devData.connected
                    ? (advActMouse.containsMouse
                        ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.72)
                        : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.50))
                    : (advActMouse.containsMouse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.30) : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20))
                border.width: 0
                border.color: Theme.glassBorder

                Behavior on scale { Anim { kind: "spatialFast" } }
                Behavior on color { CAnim { kind: "effectsFast" } }

                Text {
                    id: advActLbl
                    anchors.centerIn: parent
                    text: btAdvItem.devData.connected ? "Disconnect" : (btAdvItem.devData.paired ? "Connect" : "Pair")
                    font.family: Theme.fontFamilySans
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    color: btAdvItem.devData.connected ? Theme.text : Theme.accent
                }

                MouseArea {
                    id: advActMouse
                    anchors.fill: parent
                    enabled: !NetworkService.btBusy
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (btAdvItem.devData.connected)
                            NetworkService.disconnectBtDevice(btAdvItem.devData.mac);
                        else if (btAdvItem.devData.paired)
                            NetworkService.connectBtDevice(btAdvItem.devData.mac);
                        else
                            NetworkService.pairBtDevice(btAdvItem.devData.mac);
                    }
                }
            }

            CompactPillBtn {
                visible: !btAdvItem.showManageStrip
                text: "Block"
                danger: true
                activeEnabled: !NetworkService.btBusy
                onClicked: NetworkService.setBluetoothBlocked(btAdvItem.devData.mac, true)
            }
        }

        // Inline per-device management & on-demand Audio Profile switcher (Depth = 2 Max)
        Rectangle {
            visible: btAdvItem.showManageStrip
            Layout.fillWidth: true
            implicitHeight: btAdvItem.showManageStrip ? (advManageCol.implicitHeight + 18) : 0
            color: Qt.rgba(Theme.mantle.r, Theme.mantle.g, Theme.mantle.b, 0.35)

            ColumnLayout {
                id: advManageCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.leftMargin: 44
                anchors.rightMargin: 16
                anchors.topMargin: 8
                spacing: 8

                Flow {
                    Layout.fillWidth: true
                    spacing: 6

                    CompactPillBtn {
                        visible: btAdvItem.devData.paired || btAdvItem.devData.connected
                        text: btAdvItem.devData.trusted ? "Untrust" : "Trust"
                        highlighted: btAdvItem.devData.trusted
                        activeEnabled: !NetworkService.btBusy
                        onClicked: NetworkService.setBluetoothTrusted(btAdvItem.devData.mac, !btAdvItem.devData.trusted)
                    }

                    CompactPillBtn {
                        text: btAdvItem.devData.blocked ? "Unblock" : "Block"
                        danger: !btAdvItem.devData.blocked
                        highlighted: btAdvItem.devData.blocked
                        activeEnabled: !NetworkService.btBusy
                        onClicked: NetworkService.setBluetoothBlocked(btAdvItem.devData.mac, !btAdvItem.devData.blocked)
                    }

                    CompactPillBtn {
                        visible: btAdvItem.devData.paired || btAdvItem.devData.connected
                        text: btAdvItem.isRemoveArmed ? "Confirm?" : "Remove"
                        danger: true
                        armed: btAdvItem.isRemoveArmed
                        activeEnabled: !NetworkService.btBusy
                        onClicked: pageRoot.armOrRemoveBt(btAdvItem.devData.mac)
                    }
                }

                // Audio Profile Switcher (A2DP / HFP-HSP via pactl, strictly on-demand)
                ColumnLayout {
                    visible: btAdvItem.devData.connected
                        && Boolean(btAdvItem.audioCard)
                        && btAdvItem.audioProfiles.length > 0
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        text: "Audio Profile"
                        font.family: Theme.fontFamilySans
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: Font.DemiBold
                        color: Theme.subtext1
                    }

                    Flow {
                        Layout.fillWidth: true
                        spacing: 6

                        Repeater {
                            model: btAdvItem.audioProfiles

                            delegate: CompactPillBtn {
                                id: profPillBtn
                                required property var modelData
                                readonly property bool isActive: Boolean(btAdvItem.audioCard)
                                    && btAdvItem.audioCard.activeProfile === profPillBtn.modelData.name

                                text: profPillBtn.modelData.description
                                highlighted: profPillBtn.isActive
                                activeEnabled: !NetworkService.btBusy && !profPillBtn.isActive
                                onClicked: {
                                    if (btAdvItem.audioCard) {
                                        NetworkService.setBluetoothAudioProfile(
                                            btAdvItem.audioCard.cardName,
                                            profPillBtn.modelData.name
                                        );
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    ColumnLayout {
        id: contentCol
        width: Math.min(pageRoot.width - pageRoot.sidePad * 2, pageRoot.isTwoCol ? 1160 : 720)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: pageRoot.sidePad
        spacing: 20

        // =====================================================================
        // LEVEL 1: Network & Bluetooth Overview
        // =====================================================================
        GridLayout {
            visible: pageRoot.activeSubPage === ""
            Layout.fillWidth: true
            columns: pageRoot.isTwoCol ? 2 : 1
            columnSpacing: 24
            rowSpacing: 20

            // Left Column: Wi-Fi
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

                PrefGroup {
                    title: "Wi-Fi"
                    inlineDescription: true
                    description: {
                        if (!NetworkService.wifiEnabled)
                            return "Wireless radio is turned off.";
                        if (NetworkService.netType === "wifi" && NetworkService.netConnection.length > 0) {
                            return "Connected to " + NetworkService.netConnection + " · ↓" +
                                NetworkService.formatNetSpeed(NetworkService.netRxBps) + "/s ↑" +
                                NetworkService.formatNetSpeed(NetworkService.netTxBps) + "/s";
                        }
                        if (NetworkService.netType === "ethernet")
                            return "Ethernet connected · " + NetworkService.netConnection;
                        return "Select a wireless network to connect.";
                    }

                    headerAction: [
                        Rectangle {
                            visible: NetworkService.wifiEnabled
                            implicitWidth: scanLbl.implicitWidth + 18
                            implicitHeight: 26
                            radius: 8
                            opacity: NetworkService.wifiScanning ? 0.6 : 1.0
                            color: scanMouse.containsMouse
                                ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.72)
                                : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.50)
                            border.width: 0
                            border.color: Theme.glassBorder

                            Behavior on color { CAnim { kind: "effectsFast" } }

                            Text {
                                id: scanLbl
                                anchors.centerIn: parent
                                text: NetworkService.wifiScanning ? "Scanning..." : "󰑐 Scan"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeXs
                                color: scanMouse.containsMouse ? Theme.text : Theme.subtext1
                            }

                            MouseArea {
                                id: scanMouse
                                anchors.fill: parent
                                enabled: !NetworkService.wifiScanning
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: NetworkService.refreshWifi(true)
                            }
                        },
                        Rectangle {
                            implicitWidth: nmtuiLbl.implicitWidth + 18
                            implicitHeight: 26
                            radius: 8
                            color: nmtuiMouse.containsMouse
                                ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.72)
                                : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.50)
                            border.width: 0
                            border.color: Theme.glassBorder

                            Behavior on color { CAnim { kind: "effectsFast" } }

                            Text {
                                id: nmtuiLbl
                                anchors.centerIn: parent
                                text: "nmtui"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeXs
                                color: nmtuiMouse.containsMouse ? Theme.text : Theme.subtext1
                            }

                            MouseArea {
                                id: nmtuiMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    NetworkService.openNmtui();
                                    pageRoot.closeWindow();
                                }
                            }
                        }
                    ]

                    PrefRow {
                        icon: NetworkService.wifiEnabled ? "󰤨" : "󰤭"
                        iconColor: NetworkService.wifiEnabled ? Theme.accent : Theme.subtext0
                        title: "Wi-Fi Radio"
                        subtitle: NetworkService.wifiError.length > 0
                            ? NetworkService.wifiError
                            : (NetworkService.wifiEnabled ? "Enabled" : "Disabled")

                        PrefSwitch {
                            checked: NetworkService.wifiEnabled
                            busy: NetworkService.wifiBusy
                            onToggled: NetworkService.toggleWifi()
                        }
                    }

                    PrefRow {
                        visible: NetworkService.wifiEnabled && NetworkService.wifiNetworks.length === 0
                        showDivider: true
                        title: NetworkService.wifiScanning ? "Scanning for networks..." : "No Wi-Fi networks found"
                        titleColor: Theme.subtext0
                    }

                    Repeater {
                        model: NetworkService.wifiEnabled ? pageRoot.visibleWifiNetworks : []

                        delegate: ColumnLayout {
                            id: wifiItem
                            required property var modelData
                            readonly property bool isSecured: wifiItem.modelData.security.length > 0 && wifiItem.modelData.security !== "--"
                            readonly property bool showPasswordRow: pageRoot.pendingPasswordSsid === wifiItem.modelData.ssid && !wifiItem.modelData.inUse

                            Layout.fillWidth: true
                            spacing: 0

                            PrefRow {
                                showDivider: true
                                highlighted: wifiItem.modelData.inUse
                                stackOnCompact: wifiItem.modelData.inUse
                                title: wifiItem.modelData.ssid
                                subtitle: (wifiItem.modelData.inUse ? "Connected · " : "") +
                                    wifiItem.modelData.signal + "%" +
                                    (wifiItem.isSecured ? (" · 󰌾 " + wifiItem.modelData.security) : " · Open")

                                WifiSignalIcon {
                                    netType: "wifi"
                                    signal: wifiItem.modelData.signal
                                    hotspotActive: false
                                    activeColor: wifiItem.modelData.inUse ? Theme.accent : Theme.subtext1
                                }

                                CompactPillBtn {
                                    visible: wifiItem.modelData.inUse
                                    text: "Details & DNS ›"
                                    highlighted: true
                                    emphasized: true
                                    onClicked: pageRoot.openSub("wifi-details", "Wi-Fi Details & DNS", {})
                                }

                                Rectangle {
                                    implicitWidth: wifiActLbl.implicitWidth + 20
                                    implicitHeight: 28
                                    radius: 8
                                    opacity: NetworkService.wifiBusy ? 0.6 : 1.0
                                    scale: wifiActMouse.pressed ? Theme.pressScale : 1.0
                                    color: wifiItem.modelData.inUse
                                        ? (wifiActMouse.containsMouse
                                            ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.72)
                                            : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.50))
                                        : (wifiActMouse.containsMouse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.30) : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20))
                                    border.width: 0
                                    border.color: Theme.glassBorder

                                    Behavior on scale { Anim { kind: "spatialFast" } }
                                    Behavior on color { CAnim { kind: "effectsFast" } }

                                    Text {
                                        id: wifiActLbl
                                        anchors.centerIn: parent
                                        text: wifiItem.modelData.inUse ? "Disconnect" : (wifiItem.showPasswordRow ? "Cancel" : "Connect")
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: 12
                                        font.weight: Font.Medium
                                        color: wifiItem.modelData.inUse ? Theme.text : Theme.accent
                                    }

                                    MouseArea {
                                        id: wifiActMouse
                                        anchors.fill: parent
                                        enabled: !NetworkService.wifiBusy
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (wifiItem.modelData.inUse) {
                                                pageRoot.pendingPasswordSsid = "";
                                                NetworkService.disconnectWifi();
                                            } else if (!wifiItem.isSecured) {
                                                pageRoot.pendingPasswordSsid = "";
                                                NetworkService.connectWifi(wifiItem.modelData.ssid, "");
                                            } else if (wifiItem.showPasswordRow) {
                                                pageRoot.pendingPasswordSsid = "";
                                            } else {
                                                pageRoot.pendingPasswordSsid = wifiItem.modelData.ssid;
                                            }
                                        }
                                    }
                                }
                            }

                            // Inline masked password entry
                            Rectangle {
                                visible: wifiItem.showPasswordRow
                                Layout.fillWidth: true
                                implicitHeight: 46
                                color: Qt.rgba(Theme.mantle.r, Theme.mantle.g, Theme.mantle.b, 0.55)

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 16
                                    anchors.rightMargin: 16
                                    spacing: Theme.spaceSm

                                    Rectangle {
                                        Layout.fillWidth: true
                                        implicitHeight: 30
                                        radius: 10
                                        color: Qt.rgba(Theme.mantle.r, Theme.mantle.g, Theme.mantle.b, 0.72)
                                        border.width: passInput.activeFocus ? 1.5 : 0
                                        border.color: Theme.accent

                                        TextInput {
                                            id: passInput
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            verticalAlignment: Text.AlignVCenter
                                            echoMode: TextInput.Password
                                            color: Theme.text
                                            selectionColor: Theme.accent
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: 12
                                            clip: true

                                            onVisibleChanged: {
                                                if (visible) {
                                                    text = "";
                                                    forceActiveFocus();
                                                }
                                            }

                                            Keys.onReturnPressed: {
                                                const pw = passInput.text;
                                                passInput.text = "";
                                                pageRoot.pendingPasswordSsid = "";
                                                NetworkService.connectWifi(wifiItem.modelData.ssid, pw);
                                            }
                                            Keys.onEscapePressed: {
                                                passInput.text = "";
                                                pageRoot.pendingPasswordSsid = "";
                                            }

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                visible: passInput.text.length === 0
                                                text: "Password (leave blank if saved)"
                                                font.family: Theme.fontFamilySans
                                                font.pixelSize: 12
                                                color: Theme.overlay1
                                            }
                                        }
                                    }

                                    Rectangle {
                                        implicitWidth: joinLbl.implicitWidth + 20
                                        implicitHeight: 30
                                        radius: 8
                                        border.width: 0
                                        color: joinMouse.containsMouse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.30) : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20)

                                        Text {
                                            id: joinLbl
                                            anchors.centerIn: parent
                                            text: "Join"
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                            color: Theme.accent
                                        }

                                        MouseArea {
                                            id: joinMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                const pw = passInput.text;
                                                passInput.text = "";
                                                pageRoot.pendingPasswordSsid = "";
                                                NetworkService.connectWifi(wifiItem.modelData.ssid, pw);
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    PrefRow {
                        visible: NetworkService.wifiEnabled && NetworkService.wifiNetworks.length > pageRoot.collapsedWifiLimit
                        showDivider: true
                        clickable: true
                        showChevron: false
                        title: pageRoot.showAllWifi
                            ? "Show fewer networks"
                            : ("Show all (" + NetworkService.wifiNetworks.length + ")")
                        titleColor: Theme.accent
                        onClicked: pageRoot.showAllWifi = !pageRoot.showAllWifi
                    }

                    // Level-2 navigation row: Saved Wi-Fi Networks & Hidden SSID
                    PrefRow {
                        showDivider: true
                        clickable: true
                        showChevron: true
                        icon: "󰆓"
                        iconColor: Theme.accent
                        title: "Saved Wi-Fi Networks (" + NetworkService.savedWifiConnections.length + ")"
                        subtitle: "Manage stored profiles, auto-connect, and join hidden networks"
                        onClicked: pageRoot.openSub("saved-wifi", "Saved Wi-Fi Networks", {})
                    }
                }
            } // end Left Column

            // Right Column: Wi-Fi Hotspot + Bluetooth
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

                PrefGroup {
                    visible: EnvConfig.hasHotspot
                    title: "Wi-Fi Hotspot"
                    inlineDescription: true
                    description: "Share your connection over a local wireless access point."

                    headerAction: [
                        Rectangle {
                            implicitWidth: hsRefLbl.implicitWidth + 18
                            implicitHeight: 26
                            radius: 8
                            color: hsRefMouse.containsMouse
                                ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.72)
                                : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.50)
                            border.width: 0
                            border.color: Theme.glassBorder

                            Behavior on color { CAnim { kind: "effectsFast" } }

                            Text {
                                id: hsRefLbl
                                anchors.centerIn: parent
                                text: "󰑐 Refresh"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeXs
                                color: hsRefMouse.containsMouse ? Theme.text : Theme.subtext1
                            }

                            MouseArea {
                                id: hsRefMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: NetworkService.refreshHotspotDetails()
                            }
                        }
                    ]

                    PrefRow {
                        icon: "󰀃"
                        iconColor: NetworkService.hotspotActive ? Theme.accent : Theme.subtext0
                        title: "Access Point"
                        subtitle: {
                            const d = NetworkService.hotspotDetails;
                            const ssid = (d && d.ssid) ? d.ssid : NetworkService.hotspotSsid;
                            const band = (d && d.band) ? (d.band + " GHz") : "";
                            if (!NetworkService.hotspotActive) {
                                const cfg = [ssid, band].filter(function(x) { return x && x.length > 0; }).join(" · ");
                                return cfg.length > 0 ? ("Inactive · Configured: " + cfg) : "Inactive";
                            }
                            const ch = (d && d.channel > 0) ? ("Ch " + d.channel) : "";
                            const clients = (d && d.clients && typeof d.clients.length === "number") ? d.clients.length : 0;
                            const clientStr = clients + (clients === 1 ? " client" : " clients");
                            return [ssid, band, ch, clientStr].filter(function(x) { return x && x.length > 0; }).join(" · ");
                        }

                        PrefSwitch {
                            checked: NetworkService.hotspotActive
                            busy: NetworkService.hotspotBusy
                            onToggled: NetworkService.toggleHotspot()
                        }
                    }

                    // Level-2 navigation row: Editable Hotspot Settings & Clients
                    PrefRow {
                        showDivider: true
                        clickable: true
                        showChevron: true
                        icon: "󰒓"
                        iconColor: Theme.accent
                        title: "Hotspot Settings"
                        subtitle: "Configure SSID, WPA2 passphrase, band preference, and connected clients"
                        onClicked: pageRoot.openSub("hotspot-config", "Hotspot Settings", {})
                    }
                }

                // Bluetooth Group (Level 1)
                PrefGroup {
                    visible: NetworkService.btAvailable
                    title: "Bluetooth"
                    inlineDescription: true
                    description: "Paired peripherals and named nearby Bluetooth devices."

                    headerAction: [
                        Rectangle {
                            visible: NetworkService.btPowered
                            implicitWidth: btScanLbl.implicitWidth + 18
                            implicitHeight: 26
                            radius: 8
                            opacity: NetworkService.btScanning ? 0.6 : 1.0
                            color: btScanMouse.containsMouse
                                ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.72)
                                : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.50)
                            border.width: 0
                            border.color: NetworkService.btScanning ? Theme.accent : Theme.glassBorder

                            Behavior on color { CAnim { kind: "effectsFast" } }

                            Text {
                                id: btScanLbl
                                anchors.centerIn: parent
                                text: NetworkService.btScanning ? "Scanning (10s)..." : "󰂰 Scan"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeXs
                                color: NetworkService.btScanning ? Theme.accent : (btScanMouse.containsMouse ? Theme.text : Theme.subtext1)
                            }

                            MouseArea {
                                id: btScanMouse
                                anchors.fill: parent
                                enabled: !NetworkService.btScanning
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: NetworkService.scanBluetooth()
                            }
                        }
                    ]

                    PrefRow {
                        icon: NetworkService.btPowered ? "󰂯" : "󰂲"
                        iconColor: NetworkService.btPowered ? Theme.accent : Theme.subtext0
                        title: "Bluetooth Power"
                        subtitle: NetworkService.btError.length > 0
                            ? NetworkService.btError
                            : (NetworkService.btPowered
                                ? (NetworkService.btScanning ? "Scanning for nearby devices..." : "Powered on")
                                : "Powered off")

                        PrefSwitch {
                            checked: NetworkService.btPowered
                            busy: NetworkService.btBusy
                            onToggled: NetworkService.toggleBluetooth()
                        }
                    }

                    PrefRow {
                        visible: NetworkService.btPowered && pageRoot.visibleBtDevices.length === 0
                        showDivider: true
                        title: "No paired or named devices"
                        subtitle: pageRoot.hiddenUnnamedBleCount > 0
                            ? (pageRoot.hiddenUnnamedBleCount + (pageRoot.hiddenUnnamedBleCount === 1 ? " unnamed BLE device hidden" : " unnamed BLE devices hidden"))
                            : ""
                        titleColor: Theme.subtext0
                    }

                    Repeater {
                        model: NetworkService.btPowered ? pageRoot.visibleBtDevices : []

                        delegate: BtDeviceRow {
                            required property var modelData
                            devData: modelData
                        }
                    }

                    // Level-2 navigation row: Bluetooth Adapter & Devices
                    PrefRow {
                        showDivider: true
                        clickable: true
                        showChevron: true
                        icon: "󰂰"
                        iconColor: Theme.accent
                        title: "Adapter & Scan Settings"
                        subtitle: {
                            const parts = [];
                            if (NetworkService.btPowered) {
                                parts.push(NetworkService.btDiscoverable ? "Discoverable" : "Hidden");
                                parts.push(NetworkService.btPairable ? "Pairable" : "Not pairable");
                            } else {
                                parts.push("Adapter controls & BLE filtering");
                            }
                            if (NetworkService.hideUnnamedBle && pageRoot.hiddenUnnamedBleCount > 0)
                                parts.push(pageRoot.hiddenUnnamedBleCount + " unnamed BLE hidden");
                            return parts.join(" · ");
                        }
                        onClicked: pageRoot.openSub("bluetooth-advanced", "Bluetooth Adapter & Devices", {})
                    }
                }
            } // end Right Column
        }

        // =====================================================================
        // LEVEL 2A: Wi-Fi Details & Advanced Controls ("wifi-details")
        // =====================================================================
        GridLayout {
            visible: pageRoot.activeSubPage === "wifi-details"
            Layout.fillWidth: true
            columns: pageRoot.isTwoCol ? 2 : 1
            columnSpacing: 24
            rowSpacing: 20

            // Left Column: Connection Details, Wi-Fi Password, Profile Policy
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

                PrefGroup {
                    title: "Connection Details"
                    inlineDescription: true
                    description: pageRoot.wifiDetailsAvailable
                        ? (NetworkService.wifiBusy
                            ? ("Reconnecting Wi-Fi profile: " + (NetworkService.netConnection || NetworkService.wifiActiveDetails.connection))
                            : ("Active Wi-Fi profile: " + (NetworkService.netConnection || NetworkService.wifiActiveDetails.connection)))
                        : "Connect to a Wi-Fi network to view details and configure settings."

                    headerAction: [
                        CompactPillBtn {
                            visible: pageRoot.wifiDetailsAvailable
                            text: "󰑐 Refresh"
                            onClicked: NetworkService.refreshActiveWifiDetails()
                        }
                    ]

                    PrefRow {
                        visible: !pageRoot.wifiDetailsAvailable
                        icon: "󰤭"
                        iconColor: Theme.subtext0
                        title: "No active Wi-Fi connection"
                        subtitle: "Return to Network & Bluetooth to connect to a wireless network."
                        titleColor: Theme.subtext0
                    }

                    PrefRow {
                        visible: pageRoot.wifiDetailsAvailable
                        icon: "󰩟"
                        iconColor: Theme.accent
                        title: "IPv4 Address"
                        subtitle: NetworkService.wifiDetailsLoading
                            ? "Loading..."
                            : (NetworkService.wifiActiveDetails.ip4.length > 0 ? NetworkService.wifiActiveDetails.ip4 : "—")

                        CompactPillBtn {
                            visible: pageRoot.hasWlCopy && NetworkService.wifiActiveDetails.ip4Clean.length > 0
                            text: pageRoot.ipCopied ? "󰄬 Copied" : "Copy IP"
                            highlighted: pageRoot.ipCopied
                            onClicked: pageRoot.copyIpAddress(NetworkService.wifiActiveDetails.ip4Clean)
                        }
                    }

                    PrefRow {
                        visible: pageRoot.wifiDetailsAvailable
                        showDivider: true
                        icon: "󰖟"
                        iconColor: NetworkService.activeWifiIpv6Address.length > 0 ? Theme.accent : Theme.subtext0
                        title: "IPv6 Address"
                        subtitle: {
                            if (NetworkService.wifiDetailsLoading)
                                return "Loading...";
                            if (NetworkService.activeWifiIpv6Method === "disabled")
                                return "Disabled";
                            if (NetworkService.activeWifiIpv6Address.length > 0)
                                return NetworkService.activeWifiIpv6Address;
                            return "Not assigned";
                        }

                        CompactPillBtn {
                            visible: pageRoot.hasWlCopy && NetworkService.activeWifiIpv6AddressClean.length > 0
                            text: pageRoot.ip6Copied ? "󰄬 Copied" : "Copy"
                            highlighted: pageRoot.ip6Copied
                            onClicked: pageRoot.copyIpv6Address(NetworkService.activeWifiIpv6AddressClean)
                        }
                    }

                    Rectangle {
                        visible: pageRoot.wifiDetailsAvailable
                        Layout.fillWidth: true
                        implicitHeight: kvBlock.implicitHeight + 24
                        color: "transparent"

                        Rectangle {
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            height: 1
                            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.055)
                        }

                        ColumnLayout {
                            id: kvBlock
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            anchors.topMargin: 12
                            spacing: 8

                            DetailKvRow {
                                label: "Gateway"
                                value: NetworkService.wifiActiveDetails.gateway
                            }

                            DetailKvRow {
                                label: "Current DNS"
                                value: NetworkService.wifiActiveDetails.dns
                            }

                            DetailKvRow {
                                visible: NetworkService.activeWifiIpv6Gateway.length > 0
                                label: "IPv6 Gateway"
                                value: NetworkService.activeWifiIpv6Gateway
                            }

                            DetailKvRow {
                                visible: NetworkService.activeWifiIpv6Dns.length > 0
                                label: "IPv6 DNS"
                                value: NetworkService.activeWifiIpv6Dns
                            }

                            DetailKvRow {
                                label: "Frequency / Link"
                                value: {
                                    const f = NetworkService.wifiActiveDetails.freq || "";
                                    const r = NetworkService.wifiActiveDetails.rate || "";
                                    if (f.length > 0 && r.length > 0)
                                        return f + " · " + r;
                                    return f.length > 0 ? f : r;
                                }
                            }

                            DetailKvRow {
                                label: "MAC / Interface"
                                value: {
                                    const m = NetworkService.wifiActiveDetails.mac || "";
                                    const dev = NetworkService.wifiActiveDetails.device || NetworkService.netDevice;
                                    if (m.length > 0 && dev.length > 0)
                                        return m + " (" + dev + ")";
                                    return m.length > 0 ? m : dev;
                                }
                            }
                        }
                    }

                    // On-Demand Wi-Fi Password Reveal & Copy (merged into Connection Details; never auto-fetched)
                    PrefRow {
                        id: wifiPskRow
                        visible: pageRoot.wifiDetailsAvailable
                        showDivider: true
                        readonly property bool isOpenNet: NetworkService.wifiActiveDetails.keyMgmt.length === 0
                            || NetworkService.wifiActiveDetails.keyMgmt === "none"
                        stackOnCompact: true
                        icon: NetworkService.wifiPskState === "shown" ? "󰌿" : "󰌾"
                        iconColor: NetworkService.wifiPskState === "shown" ? Theme.accent : Theme.subtext1
                        title: {
                            if (wifiPskRow.isOpenNet || NetworkService.wifiPskState === "empty")
                                return "Wi-Fi Password: None";
                            if (NetworkService.wifiPskState === "loading")
                                return "Retrieving password...";
                            if (NetworkService.wifiPskState === "shown")
                                return NetworkService.wifiRevealedPsk;
                            return "Wi-Fi Password · ••••••••";
                        }
                        subtitle: {
                            if (wifiPskRow.isOpenNet || NetworkService.wifiPskState === "empty")
                                return "Open network or no saved pre-shared key";
                            if (NetworkService.wifiPskState === "error")
                                return NetworkService.wifiPskError;
                            if (NetworkService.wifiPskState === "shown")
                                return "Fetched on demand · hidden automatically on leave";
                            return "Hidden by default · fetched strictly on demand";
                        }

                        CompactPillBtn {
                            visible: NetworkService.wifiPskState !== "shown" && !wifiPskRow.isOpenNet
                            text: NetworkService.wifiPskState === "loading" ? "Loading..." : "Show Password"
                            activeEnabled: NetworkService.wifiPskState !== "loading"
                            onClicked: NetworkService.fetchWifiPassword(pageRoot.activeWifiTargetId())
                        }

                        CompactPillBtn {
                            visible: NetworkService.wifiPskState === "shown" && pageRoot.hasWlCopy
                            text: pageRoot.pskCopied ? "󰄬 Copied" : "Copy"
                            highlighted: pageRoot.pskCopied
                            onClicked: pageRoot.copyWifiPassword()
                        }

                        CompactPillBtn {
                            visible: NetworkService.wifiPskState === "shown"
                            text: "Hide"
                            onClicked: NetworkService.clearWifiPassword()
                        }
                    }
                }

                // On-Demand Wi-Fi Quality Check (RF link, gateway ping, internet ping, optional speed test)
                PrefGroup {
                    visible: pageRoot.wifiDetailsAvailable
                    title: "Wi-Fi Quality Check"
                    inlineDescription: NetworkService.wifiQualityTesting || NetworkService.wifiActiveDetails.metered
                    description: {
                        if (NetworkService.wifiQualityTesting) {
                            return NetworkService.wifiQualityMode === "speed"
                                ? "Running Speed Test (RF, ping, download & upload)..."
                                : "Running Quick Check (RF signal, gateway & internet ping)...";
                        }
                        return "On-demand signal, latency, and optional speed test."
                            + (NetworkService.wifiActiveDetails.metered ? " (Speed Test uses ~5–30 MB)" : "");
                    }

                    headerAction: [
                        Row {
                            spacing: 6

                            CompactPillBtn {
                                visible: !NetworkService.wifiQualityTesting
                                text: "󰓅 Quick Check"
                                activeEnabled: !NetworkService.wifiBusy
                                onClicked: NetworkService.runWifiQualityTest()
                            }

                            CompactPillBtn {
                                visible: !NetworkService.wifiQualityTesting
                                text: "󰓅 Speed Test"
                                activeEnabled: !NetworkService.wifiBusy
                                onClicked: NetworkService.runWifiSpeedTest()
                            }

                            CompactPillBtn {
                                visible: NetworkService.wifiQualityTesting
                                text: "✕ Cancel"
                                danger: true
                                onClicked: NetworkService.cancelWifiQualityTest()
                            }
                        }
                    ]

                    PrefRow {
                        visible: !NetworkService.wifiQualityResult.tested && NetworkService.wifiQualityError.length === 0
                        icon: "󰓅"
                        iconColor: Theme.subtext0
                        title: {
                            if (!NetworkService.wifiQualityTesting)
                                return "Ready to test";
                            return NetworkService.wifiQualityMode === "speed"
                                ? "Running Speed Test..."
                                : "Running Quick Check...";
                        }
                        subtitle: {
                            if (!NetworkService.wifiQualityTesting)
                                return "Tap \"Quick Check\" for latency or \"Speed Test\" for download/upload.";
                            return NetworkService.wifiQualityMode === "speed"
                                ? "Measuring RF link, latency, and Cloudflare download/upload throughput..."
                                : "Measuring RF signal, gateway RTT, and internet latency...";
                        }
                        titleColor: NetworkService.wifiQualityTesting ? Theme.accent : Theme.subtext1
                    }

                    Rectangle {
                        visible: NetworkService.wifiQualityError.length > 0
                        Layout.fillWidth: true
                        implicitHeight: qualErrRow.implicitHeight + 16
                        color: Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.10)

                        RowLayout {
                            id: qualErrRow
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 16
                            anchors.rightMargin: 14
                            spacing: Theme.spaceSm

                            Text {
                                text: "󰀦"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSm
                                color: Theme.red
                            }

                            Text {
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                text: NetworkService.wifiQualityError
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.red
                            }

                            Text {
                                text: "✕"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.subtext0

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: NetworkService.wifiQualityError = ""
                                }
                            }
                        }
                    }

                    PrefRow {
                        id: wifiQualitySummaryRow
                        visible: NetworkService.wifiQualityResult.tested
                        readonly property color ratingColor: pageRoot.wifiQualityRatingColor(
                            String(NetworkService.wifiQualityResult.rating || "")
                        )
                        icon: "󰓅"
                        iconColor: wifiQualitySummaryRow.ratingColor
                        title: "Overall Quality"
                        subtitle: {
                            if (NetworkService.wifiQualityTesting) {
                                return NetworkService.wifiQualityMode === "speed"
                                    ? "Re-running Speed Test..."
                                    : "Re-running Quick Check...";
                            }
                            const modeTag = String(NetworkService.wifiQualityResult.mode || "") === "speed"
                                ? " · Speed Test"
                                : " · Quick Check";
                            return "Tested at " + (NetworkService.wifiQualityResult.testedAt || "—") + modeTag;
                        }

                        Rectangle {
                            visible: String(NetworkService.wifiQualityResult.rating || "").length > 0
                            implicitWidth: qualBadgeLbl.implicitWidth + 16
                            implicitHeight: 24
                            radius: Theme.radiusPill
                            border.width: 0
                            color: Qt.rgba(
                                wifiQualitySummaryRow.ratingColor.r,
                                wifiQualitySummaryRow.ratingColor.g,
                                wifiQualitySummaryRow.ratingColor.b,
                                0.16
                            )

                            Text {
                                id: qualBadgeLbl
                                anchors.centerIn: parent
                                text: String(NetworkService.wifiQualityResult.rating || "")
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Font.DemiBold
                                color: wifiQualitySummaryRow.ratingColor
                            }
                        }
                    }

                    Rectangle {
                        visible: NetworkService.wifiQualityResult.tested
                        Layout.fillWidth: true
                        implicitHeight: qualMetricsCol.implicitHeight + 24
                        color: "transparent"

                        Rectangle {
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            height: 1
                            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.055)
                        }

                        ColumnLayout {
                            id: qualMetricsCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            anchors.topMargin: 12
                            spacing: 8

                            DetailKvRow {
                                label: "RF Signal & Link"
                                value: pageRoot.formatRfLinkSummary(NetworkService.wifiQualityResult)
                            }

                            DetailKvRow {
                                label: "Gateway Latency"
                                value: (String(NetworkService.wifiQualityResult.gwHost || "").length === 0
                                    && Number(NetworkService.wifiQualityResult.gwRttMs) < 0)
                                    ? "No gateway"
                                    : pageRoot.formatPingSummary(
                                        Number(NetworkService.wifiQualityResult.gwRttMs),
                                        Number(NetworkService.wifiQualityResult.gwJitterMs),
                                        Number(NetworkService.wifiQualityResult.gwLossPct),
                                        "Unreachable"
                                    )
                            }

                            DetailKvRow {
                                label: "Internet Latency (1.1.1.1)"
                                value: pageRoot.formatPingSummary(
                                    Number(NetworkService.wifiQualityResult.inetRttMs),
                                    Number(NetworkService.wifiQualityResult.inetJitterMs),
                                    Number(NetworkService.wifiQualityResult.inetLossPct),
                                    "Unreachable"
                                )
                            }

                            DetailKvRow {
                                visible: String(NetworkService.wifiQualityResult.mode || "") === "speed"
                                label: "Throughput"
                                value: pageRoot.formatThroughputSummary(
                                    Number(NetworkService.wifiQualityResult.downMbps),
                                    Number(NetworkService.wifiQualityResult.upMbps)
                                )
                            }
                        }
                    }
                }

                // Wi-Fi Band Lock, Soft Band Preference & Same-SSID AP Steering
                PrefGroup {
                    visible: pageRoot.wifiDetailsAvailable
                    title: "Wi-Fi Band & Steering"
                    inlineDescription: NetworkService.wifiBusy
                    description: NetworkService.wifiBusy
                        ? "Applying Wi-Fi steering change & reconnecting..."
                        : "Lock a frequency band or softly steer between access points sharing this SSID."

                    headerAction: [
                        CompactPillBtn {
                            text: NetworkService.wifiDetailsLoading ? "Scanning..." : "󰑐 Rescan APs"
                            activeEnabled: !NetworkService.wifiDetailsLoading && !NetworkService.wifiBusy
                            onClicked: NetworkService.rescanActiveWifiDetails()
                        }
                    ]

                    PrefRow {
                        stackOnCompact: true
                        icon: "󰖩"
                        iconColor: NetworkService.activeWifiBand.length > 0 ? Theme.accent : Theme.subtext1
                        title: "Band Lock"
                        helperText: "Auto allows roaming across all bands; locking restricts roaming to the selected band only."
                        subtitle: {
                            if (NetworkService.activeWifiBand === "a")
                                return "Locked to 5 GHz only";
                            if (NetworkService.activeWifiBand === "bg")
                                return "Locked to 2.4 GHz only";
                            return "";
                        }

                        SegmentedTrack {
                            CompactPillBtn {
                                inTrack: true
                                text: "Auto"
                                highlighted: NetworkService.activeWifiBand === ""
                                activeEnabled: !NetworkService.wifiBusy
                                onClicked: NetworkService.setWifiBandLock(pageRoot.activeWifiTargetId(), "")
                            }

                            CompactPillBtn {
                                inTrack: true
                                text: "Lock 5 GHz"
                                highlighted: NetworkService.activeWifiBand === "a"
                                activeEnabled: !NetworkService.wifiBusy
                                onClicked: NetworkService.setWifiBandLock(pageRoot.activeWifiTargetId(), "a")
                            }

                            CompactPillBtn {
                                inTrack: true
                                text: "Lock 2.4 GHz"
                                highlighted: NetworkService.activeWifiBand === "bg"
                                activeEnabled: !NetworkService.wifiBusy
                                onClicked: NetworkService.setWifiBandLock(pageRoot.activeWifiTargetId(), "bg")
                            }
                        }
                    }

                    PrefRow {
                        showDivider: true
                        stackOnCompact: true
                        icon: "󰒢"
                        iconColor: Theme.subtext1
                        title: "Prefer Band (Soft Switch)"
                        helperText: pageRoot.hasMultiBandAps
                            ? "Switch to the strongest AP on a band without hard-locking the profile."
                            : "Connect to the strongest detected AP on a band (allows fallback roaming)."

                        SegmentedTrack {
                            CompactPillBtn {
                                inTrack: true
                                text: "Prefer 5 GHz"
                                highlighted: pageRoot.activeWifiApBand === "5 GHz"
                                activeEnabled: !NetworkService.wifiBusy && pageRoot.has5GhzAp
                                onClicked: NetworkService.preferWifiBand(pageRoot.activeWifiTargetId(), "5 GHz")
                            }

                            CompactPillBtn {
                                inTrack: true
                                text: "Prefer 2.4 GHz"
                                highlighted: pageRoot.activeWifiApBand === "2.4 GHz"
                                activeEnabled: !NetworkService.wifiBusy && pageRoot.has24GhzAp
                                onClicked: NetworkService.preferWifiBand(pageRoot.activeWifiTargetId(), "2.4 GHz")
                            }
                        }
                    }

                    Rectangle {
                        visible: NetworkService.wifiError.length > 0
                        Layout.fillWidth: true
                        implicitHeight: bandErrRow.implicitHeight + 16
                        color: Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.10)

                        Rectangle {
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 1
                            color: Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.45)
                        }

                        RowLayout {
                            id: bandErrRow
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 16
                            anchors.rightMargin: 14
                            spacing: Theme.spaceSm

                            Text {
                                text: "󰀦"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSm
                                color: Theme.red
                            }

                            Text {
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                text: NetworkService.wifiError
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.red
                            }

                            Text {
                                text: "✕"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.subtext0

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: NetworkService.wifiError = ""
                                }
                            }
                        }
                    }

                    Rectangle {
                        visible: NetworkService.wifiBandNotice.length > 0
                        Layout.fillWidth: true
                        implicitHeight: bandNoticeRow.implicitHeight + 16
                        color: "transparent"

                        Rectangle {
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            height: 1
                            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.055)
                        }

                        RowLayout {
                            id: bandNoticeRow
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 16
                            anchors.rightMargin: 14
                            spacing: Theme.spaceSm

                            Text {
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                text: NetworkService.wifiBandNotice
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.accent
                            }

                            Text {
                                text: "✕"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.subtext0

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: NetworkService.wifiBandNotice = ""
                                }
                            }
                        }
                    }

                    Rectangle {
                        visible: pageRoot.sameSsidApCount > 1 || NetworkService.activeWifiPinnedBssid.length > 0
                        Layout.fillWidth: true
                        implicitHeight: apListCol.implicitHeight + 24
                        color: "transparent"

                        Rectangle {
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            height: 1
                            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.055)
                        }

                        ColumnLayout {
                            id: apListCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            anchors.topMargin: 12
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Theme.spaceSm

                                Text {
                                    text: "Detected APs for this SSID (" + pageRoot.sameSsidApCount + ")"
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeXs
                                    font.weight: Font.DemiBold
                                    color: Theme.subtext1
                                }

                                Item { Layout.fillWidth: true }

                                CompactPillBtn {
                                    visible: NetworkService.activeWifiPinnedBssid.length > 0
                                    text: "Unpin " + NetworkService.activeWifiPinnedBssid
                                    highlighted: true
                                    activeEnabled: !NetworkService.wifiBusy
                                    onClicked: NetworkService.setWifiPinnedBssid(pageRoot.activeWifiTargetId(), "")
                                }
                            }

                            Repeater {
                                model: NetworkService.activeWifiSameSsidAps

                                delegate: Rectangle {
                                    id: apItem
                                    required property var modelData
                                    readonly property bool isPinned: NetworkService.activeWifiPinnedBssid.length > 0
                                        && NetworkService.activeWifiPinnedBssid === String(apItem.modelData.bssid || "").toUpperCase()

                                    Layout.fillWidth: true
                                    implicitHeight: apRowLayout.implicitHeight + 14
                                    radius: 9
                                    border.width: 0
                                    color: apItem.modelData.inUse
                                        ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)
                                        : Qt.rgba(Theme.mantle.r, Theme.mantle.g, Theme.mantle.b, 0.50)

                                    RowLayout {
                                        id: apRowLayout
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        spacing: Theme.spaceSm

                                        Rectangle {
                                            visible: String(apItem.modelData.bandLabel || "").length > 0
                                            implicitWidth: apBandLbl.implicitWidth + 10
                                            implicitHeight: 20
                                            radius: Theme.radiusPill
                                            border.width: 0
                                            color: apItem.modelData.bandLabel === "5 GHz" || apItem.modelData.bandLabel === "6 GHz"
                                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.18)
                                                : Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.50)

                                            Text {
                                                id: apBandLbl
                                                anchors.centerIn: parent
                                                text: String(apItem.modelData.bandLabel || "")
                                                font.family: Theme.fontFamilySans
                                                font.pixelSize: Theme.fontSizeXs
                                                font.weight: Font.DemiBold
                                                color: apItem.modelData.bandLabel === "5 GHz" || apItem.modelData.bandLabel === "6 GHz"
                                                    ? Theme.accent
                                                    : Theme.subtext1
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 1

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 6

                                                Text {
                                                    elide: Text.ElideRight
                                                    text: String(apItem.modelData.bssid || "")
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: Theme.fontSizeXs
                                                    font.weight: Font.Medium
                                                    color: Theme.text
                                                }

                                                Rectangle {
                                                    visible: Boolean(apItem.modelData.inUse)
                                                    implicitWidth: apActBadgeLbl.implicitWidth + 10
                                                    implicitHeight: 18
                                                    radius: Theme.radiusPill
                                                    border.width: 0
                                                    color: Qt.rgba(Theme.green.r, Theme.green.g, Theme.green.b, 0.16)

                                                    Text {
                                                        id: apActBadgeLbl
                                                        anchors.centerIn: parent
                                                        text: "Active"
                                                        font.family: Theme.fontFamilySans
                                                        font.pixelSize: 10
                                                        font.weight: Font.DemiBold
                                                        color: Theme.green
                                                    }
                                                }
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                elide: Text.ElideRight
                                                text: {
                                                    const parts = [];
                                                    if (apItem.modelData.channel > 0)
                                                        parts.push("Ch " + apItem.modelData.channel);
                                                    if (String(apItem.modelData.freq || "").length > 0)
                                                        parts.push(String(apItem.modelData.freq));
                                                    return parts.join(" · ");
                                                }
                                                font.family: Theme.fontFamilySans
                                                font.pixelSize: Theme.fontSizeXs
                                                color: Theme.subtext0
                                            }
                                        }

                                        Text {
                                            text: apItem.modelData.signal + "%"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fontSizeXs
                                            font.weight: Font.DemiBold
                                            color: apItem.modelData.signal >= 60 ? Theme.green : (apItem.modelData.signal >= 35 ? Theme.subtext1 : Theme.subtext0)
                                        }

                                        CompactPillBtn {
                                            text: apItem.isPinned ? "Unpin" : "Pin"
                                            highlighted: apItem.isPinned
                                            activeEnabled: !NetworkService.wifiBusy
                                            onClicked: NetworkService.setWifiPinnedBssid(
                                                pageRoot.activeWifiTargetId(),
                                                apItem.isPinned ? "" : String(apItem.modelData.bssid || "")
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Right Column: IPv4 Mode, DNS Configuration, IPv6 & MAC Privacy
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

                // Inline nmcli Error Banner
                Rectangle {
                    visible: NetworkService.wifiError.length > 0
                    Layout.fillWidth: true
                    implicitHeight: wifiErrBannerRow.implicitHeight + 18
                    radius: Theme.radiusMd
                    border.width: 0
                    color: Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.14)

                    RowLayout {
                        id: wifiErrBannerRow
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
                            text: NetworkService.wifiError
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
                                onClicked: NetworkService.wifiError = ""
                            }
                        }
                    }
                }

                // IPv4 & DNS Configuration (merged card mirroring IPv6 Configuration)
                PrefGroup {
                    title: "IPv4 & DNS Configuration"
                    description: "Configure IPv4 addressing and DNS resolvers for the active Wi-Fi profile."

                    PrefRow {
                        visible: !pageRoot.wifiDetailsAvailable
                        icon: "󰇖"
                        iconColor: Theme.subtext0
                        title: "Connect to Wi-Fi to configure IPv4 and DNS"
                        titleColor: Theme.subtext0
                    }

                    PrefRow {
                        visible: pageRoot.wifiDetailsAvailable
                        stackOnCompact: true
                        icon: "󰩟"
                        iconColor: Theme.accent
                        title: "IPv4 Method"
                        subtitle: NetworkService.wifiActiveDetails.ipv4Method === "manual"
                            ? ("Manual (Static)" + (NetworkService.wifiActiveDetails.ipv4Addresses.length > 0 ? (" · " + NetworkService.wifiActiveDetails.ipv4Addresses) : ""))
                            : "Auto (DHCP)"

                        SegmentedTrack {
                            CompactPillBtn {
                                inTrack: true
                                text: "Auto (DHCP)"
                                highlighted: pageRoot.ipv4ModeDraft === "auto"
                                activeEnabled: !NetworkService.wifiBusy
                                onClicked: pageRoot.applyIpv4Mode("auto")
                            }

                            CompactPillBtn {
                                inTrack: true
                                text: "Manual (Static)"
                                highlighted: pageRoot.ipv4ModeDraft === "manual"
                                activeEnabled: !NetworkService.wifiBusy
                                onClicked: pageRoot.applyIpv4Mode("manual")
                            }
                        }
                    }

                    Rectangle {
                        visible: pageRoot.wifiDetailsAvailable && pageRoot.ipv4ModeDraft === "manual"
                        Layout.fillWidth: true
                        implicitHeight: ipv4FormCol.implicitHeight + 24
                        color: "transparent"

                        Rectangle {
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            height: 1
                            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.055)
                        }

                        ColumnLayout {
                            id: ipv4FormCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            anchors.topMargin: 12
                            spacing: 10

                            Text {
                                text: "IPv4 Address / CIDR"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Font.DemiBold
                                color: Theme.subtext1
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 34
                                radius: 10
                                color: Qt.rgba(Theme.mantle.r, Theme.mantle.g, Theme.mantle.b, 0.72)
                                border.width: ipv4AddrInput.activeFocus ? 1.5 : 0
                                border.color: Theme.accent

                                TextInput {
                                    id: ipv4AddrInput
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    verticalAlignment: Text.AlignVCenter
                                    color: Theme.text
                                    selectionColor: Theme.accent
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSm
                                    clip: true
                                    text: pageRoot.ipv4AddressDraft
                                    onTextEdited: {
                                        pageRoot.ipv4AddressDraft = ipv4AddrInput.text;
                                        pageRoot.ipv4ValidationError = "";
                                    }
                                    Keys.onReturnPressed: pageRoot.applyManualIpv4()

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: ipv4AddrInput.text.length === 0
                                        text: "e.g. 192.168.1.50/24"
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: Theme.fontSizeSm
                                        color: Theme.overlay1
                                    }
                                }
                            }

                            Text {
                                text: "Gateway"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Font.DemiBold
                                color: Theme.subtext1
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Theme.spaceSm

                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 34
                                    radius: 10
                                    color: Qt.rgba(Theme.mantle.r, Theme.mantle.g, Theme.mantle.b, 0.72)
                                    border.width: ipv4GwInput.activeFocus ? 1.5 : 0
                                    border.color: Theme.accent

                                    TextInput {
                                        id: ipv4GwInput
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        verticalAlignment: Text.AlignVCenter
                                        color: Theme.text
                                        selectionColor: Theme.accent
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSm
                                        clip: true
                                        text: pageRoot.ipv4GatewayDraft
                                        onTextEdited: {
                                            pageRoot.ipv4GatewayDraft = ipv4GwInput.text;
                                            pageRoot.ipv4ValidationError = "";
                                        }
                                        Keys.onReturnPressed: pageRoot.applyManualIpv4()

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            visible: ipv4GwInput.text.length === 0
                                            text: "e.g. 192.168.1.1"
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: Theme.fontSizeSm
                                            color: Theme.overlay1
                                        }
                                    }
                                }

                                Rectangle {
                                    implicitWidth: applyIpv4Lbl.implicitWidth + 20
                                    implicitHeight: 34
                                    radius: 8
                                    opacity: NetworkService.wifiBusy ? 0.6 : 1.0
                                    scale: applyIpv4Mouse.pressed ? Theme.pressScale : 1.0
                                    border.width: 0
                                    color: applyIpv4Mouse.containsMouse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.30) : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20)

                                    Behavior on scale { Anim { kind: "spatialFast" } }
                                    Behavior on color { CAnim { kind: "effectsFast" } }

                                    Text {
                                        id: applyIpv4Lbl
                                        anchors.centerIn: parent
                                        text: NetworkService.wifiBusy ? "Applying..." : "Apply IPv4"
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: Theme.fontSizeSm
                                        font.weight: Font.DemiBold
                                        color: Theme.accent
                                    }

                                    MouseArea {
                                        id: applyIpv4Mouse
                                        anchors.fill: parent
                                        enabled: !NetworkService.wifiBusy
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: pageRoot.applyManualIpv4()
                                    }
                                }
                            }

                            Text {
                                visible: pageRoot.ipv4ValidationError.length > 0
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                text: pageRoot.ipv4ValidationError
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.red
                            }
                        }
                    }

                    PrefRow {
                        visible: pageRoot.wifiDetailsAvailable
                        showDivider: true
                        icon: "󰇖"
                        iconColor: Theme.accent
                        title: "IPv4 DNS"
                        subtitle: NetworkService.wifiActiveDetails.ignoreAutoDns && NetworkService.wifiActiveDetails.dnsServers.length > 0
                            ? ("Custom · " + NetworkService.wifiActiveDetails.dnsServers)
                            : ("Auto (DHCP)" + (NetworkService.wifiActiveDetails.dns.length > 0 ? (" · " + NetworkService.wifiActiveDetails.dns) : ""))
                    }

                    Rectangle {
                        visible: pageRoot.wifiDetailsAvailable
                        Layout.fillWidth: true
                        implicitHeight: dnsInnerCol.implicitHeight + 24
                        color: "transparent"

                        Rectangle {
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            height: 1
                            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.055)
                        }

                        ColumnLayout {
                            id: dnsInnerCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            anchors.topMargin: 12
                            spacing: 12

                            Text {
                                text: "DNS Presets"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Font.DemiBold
                                color: Theme.subtext1
                            }

                            SegmentedTrack {
                                wrap: true
                                maxWidth: dnsInnerCol.width

                                Repeater {
                                    model: pageRoot.dnsPresets

                                    delegate: CompactPillBtn {
                                        id: dnsPresetBtn
                                        required property var modelData
                                        inTrack: true
                                        text: dnsPresetBtn.modelData.label
                                        highlighted: pageRoot.dnsMode === dnsPresetBtn.modelData.id
                                        activeEnabled: !NetworkService.wifiBusy
                                        onClicked: pageRoot.applyDnsPreset(dnsPresetBtn.modelData)
                                    }
                                }
                            }

                            Text {
                                text: "Custom IPv4 DNS Servers (comma or space separated)"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Font.DemiBold
                                color: Theme.subtext1
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Theme.spaceSm

                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 34
                                    radius: 10
                                    color: Qt.rgba(Theme.mantle.r, Theme.mantle.g, Theme.mantle.b, 0.72)
                                    border.width: dnsField.activeFocus ? 1.5 : 0
                                    border.color: Theme.accent

                                    TextInput {
                                        id: dnsField
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        verticalAlignment: Text.AlignVCenter
                                        color: Theme.text
                                        selectionColor: Theme.accent
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSm
                                        clip: true
                                        text: pageRoot.dnsDraft
                                        onTextEdited: {
                                            pageRoot.dnsDraft = dnsField.text;
                                            pageRoot.dnsMode = dnsField.text.trim().length > 0 ? "custom" : "auto";
                                            pageRoot.dnsValidationError = "";
                                        }
                                        Keys.onReturnPressed: pageRoot.applyCustomDns()

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            visible: dnsField.text.length === 0
                                            text: "e.g. 1.1.1.1, 1.0.0.1 (blank for DHCP)"
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: Theme.fontSizeSm
                                            color: Theme.overlay1
                                        }
                                    }
                                }

                                Rectangle {
                                    implicitWidth: applyDnsLbl.implicitWidth + 20
                                    implicitHeight: 34
                                    radius: 8
                                    opacity: NetworkService.wifiBusy ? 0.6 : 1.0
                                    scale: applyDnsMouse.pressed ? Theme.pressScale : 1.0
                                    border.width: 0
                                    color: applyDnsMouse.containsMouse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.30) : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20)

                                    Behavior on scale { Anim { kind: "spatialFast" } }
                                    Behavior on color { CAnim { kind: "effectsFast" } }

                                    Text {
                                        id: applyDnsLbl
                                        anchors.centerIn: parent
                                        text: NetworkService.wifiBusy ? "Applying..." : "Apply DNS"
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: Theme.fontSizeSm
                                        font.weight: Font.DemiBold
                                        color: Theme.accent
                                    }

                                    MouseArea {
                                        id: applyDnsMouse
                                        anchors.fill: parent
                                        enabled: !NetworkService.wifiBusy
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: pageRoot.applyCustomDns()
                                    }
                                }
                            }

                            Text {
                                visible: pageRoot.dnsValidationError.length > 0
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                text: pageRoot.dnsValidationError
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.red
                            }
                        }
                    }
                }

                // IPv6 Configuration & IPv6 DNS
                PrefGroup {
                    visible: pageRoot.wifiDetailsAvailable
                    title: "IPv6 Configuration"
                    description: "Configure IPv6 addressing mode and dedicated IPv6 DNS resolvers."

                    PrefRow {
                        stackOnCompact: true
                        icon: "󰖟"
                        iconColor: NetworkService.activeWifiIpv6Method === "disabled" ? Theme.subtext0 : Theme.accent
                        title: "IPv6 Method"
                        subtitle: {
                            if (NetworkService.activeWifiIpv6Method === "disabled")
                                return "Disabled on this Wi-Fi profile";
                            if (NetworkService.activeWifiIpv6Method === "manual") {
                                return "Manual (Static)" + (NetworkService.activeWifiIpv6ManualAddr.length > 0
                                    ? (" · " + NetworkService.activeWifiIpv6ManualAddr)
                                    : "");
                            }
                            return "Automatic (SLAAC / DHCPv6)";
                        }

                        SegmentedTrack {
                            CompactPillBtn {
                                inTrack: true
                                text: "Auto"
                                highlighted: pageRoot.ipv6ModeDraft === "auto"
                                activeEnabled: !NetworkService.wifiBusy
                                onClicked: pageRoot.applyIpv6Mode("auto")
                            }

                            CompactPillBtn {
                                inTrack: true
                                text: "Manual (Static)"
                                highlighted: pageRoot.ipv6ModeDraft === "manual"
                                activeEnabled: !NetworkService.wifiBusy
                                onClicked: pageRoot.applyIpv6Mode("manual")
                            }

                            CompactPillBtn {
                                inTrack: true
                                text: "Disabled"
                                highlighted: pageRoot.ipv6ModeDraft === "disabled"
                                activeEnabled: !NetworkService.wifiBusy
                                onClicked: pageRoot.applyIpv6Mode("disabled")
                            }
                        }
                    }

                    Rectangle {
                        visible: pageRoot.ipv6ModeDraft === "manual"
                        Layout.fillWidth: true
                        implicitHeight: ipv6FormCol.implicitHeight + 24
                        color: "transparent"

                        Rectangle {
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            height: 1
                            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.055)
                        }

                        ColumnLayout {
                            id: ipv6FormCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            anchors.topMargin: 12
                            spacing: 10

                            Text {
                                text: "IPv6 Address (CIDR)"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Font.DemiBold
                                color: Theme.subtext1
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 34
                                radius: 10
                                color: Qt.rgba(Theme.mantle.r, Theme.mantle.g, Theme.mantle.b, 0.72)
                                border.width: ipv6AddrInput.activeFocus ? 1.5 : 0
                                border.color: Theme.accent

                                TextInput {
                                    id: ipv6AddrInput
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    verticalAlignment: Text.AlignVCenter
                                    color: Theme.text
                                    selectionColor: Theme.accent
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSm
                                    clip: true
                                    text: pageRoot.ipv6AddressDraft
                                    onTextEdited: {
                                        pageRoot.ipv6AddressDraft = ipv6AddrInput.text;
                                        pageRoot.ipv6ValidationError = "";
                                    }
                                    Keys.onReturnPressed: pageRoot.applyManualIpv6()

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: ipv6AddrInput.text.length === 0
                                        text: "e.g. 2001:db8::10/64"
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: Theme.fontSizeSm
                                        color: Theme.overlay1
                                    }
                                }
                            }

                            Text {
                                text: "IPv6 Gateway (optional)"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Font.DemiBold
                                color: Theme.subtext1
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Theme.spaceSm

                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 34
                                    radius: 10
                                    color: Qt.rgba(Theme.mantle.r, Theme.mantle.g, Theme.mantle.b, 0.72)
                                    border.width: ipv6GwInput.activeFocus ? 1.5 : 0
                                    border.color: Theme.accent

                                    TextInput {
                                        id: ipv6GwInput
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        verticalAlignment: Text.AlignVCenter
                                        color: Theme.text
                                        selectionColor: Theme.accent
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSm
                                        clip: true
                                        text: pageRoot.ipv6GatewayDraft
                                        onTextEdited: {
                                            pageRoot.ipv6GatewayDraft = ipv6GwInput.text;
                                            pageRoot.ipv6ValidationError = "";
                                        }
                                        Keys.onReturnPressed: pageRoot.applyManualIpv6()

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            visible: ipv6GwInput.text.length === 0
                                            text: "e.g. 2001:db8::1"
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: Theme.fontSizeSm
                                            color: Theme.overlay1
                                        }
                                    }
                                }

                                Rectangle {
                                    implicitWidth: applyIpv6Lbl.implicitWidth + 20
                                    implicitHeight: 34
                                    radius: 8
                                    opacity: NetworkService.wifiBusy ? 0.6 : 1.0
                                    scale: applyIpv6Mouse.pressed ? Theme.pressScale : 1.0
                                    border.width: 0
                                    color: applyIpv6Mouse.containsMouse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.30) : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20)

                                    Behavior on scale { Anim { kind: "spatialFast" } }
                                    Behavior on color { CAnim { kind: "effectsFast" } }

                                    Text {
                                        id: applyIpv6Lbl
                                        anchors.centerIn: parent
                                        text: NetworkService.wifiBusy ? "Applying..." : "Apply IPv6"
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: Theme.fontSizeSm
                                        font.weight: Font.DemiBold
                                        color: Theme.accent
                                    }

                                    MouseArea {
                                        id: applyIpv6Mouse
                                        anchors.fill: parent
                                        enabled: !NetworkService.wifiBusy
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: pageRoot.applyManualIpv6()
                                    }
                                }
                            }

                            Text {
                                visible: pageRoot.ipv6ValidationError.length > 0
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                text: pageRoot.ipv6ValidationError
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.red
                            }
                        }
                    }

                    PrefRow {
                        visible: pageRoot.ipv6ModeDraft !== "disabled" && NetworkService.activeWifiIpv6Method !== "disabled"
                        showDivider: true
                        icon: "󰇖"
                        iconColor: Theme.accent
                        title: "IPv6 DNS"
                        subtitle: NetworkService.activeWifiIpv6IgnoreAutoDns && NetworkService.activeWifiIpv6ConfigDns.length > 0
                            ? ("Custom · " + NetworkService.activeWifiIpv6ConfigDns)
                            : ("Auto" + (NetworkService.activeWifiIpv6Dns.length > 0 ? (" · " + NetworkService.activeWifiIpv6Dns) : " (Router / DHCPv6)"))
                    }

                    Rectangle {
                        visible: pageRoot.ipv6ModeDraft !== "disabled" && NetworkService.activeWifiIpv6Method !== "disabled"
                        Layout.fillWidth: true
                        implicitHeight: ipv6DnsCol.implicitHeight + 24
                        color: "transparent"

                        Rectangle {
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            height: 1
                            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.055)
                        }

                        ColumnLayout {
                            id: ipv6DnsCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            anchors.topMargin: 12
                            spacing: 12

                            Text {
                                text: "IPv6 DNS Presets"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Font.DemiBold
                                color: Theme.subtext1
                            }

                            SegmentedTrack {
                                wrap: true
                                maxWidth: ipv6DnsCol.width

                                Repeater {
                                    model: pageRoot.ipv6DnsPresets

                                    delegate: CompactPillBtn {
                                        id: ipv6DnsPresetBtn
                                        required property var modelData
                                        inTrack: true
                                        text: ipv6DnsPresetBtn.modelData.label
                                        highlighted: pageRoot.ipv6DnsMode === ipv6DnsPresetBtn.modelData.id
                                        activeEnabled: !NetworkService.wifiBusy
                                        onClicked: pageRoot.applyIpv6DnsPreset(ipv6DnsPresetBtn.modelData)
                                    }
                                }
                            }

                            Text {
                                text: "Custom IPv6 DNS Servers (comma or space separated)"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Font.DemiBold
                                color: Theme.subtext1
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Theme.spaceSm

                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 34
                                    radius: 10
                                    color: Qt.rgba(Theme.mantle.r, Theme.mantle.g, Theme.mantle.b, 0.72)
                                    border.width: ipv6DnsField.activeFocus ? 1.5 : 0
                                    border.color: Theme.accent

                                    TextInput {
                                        id: ipv6DnsField
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        verticalAlignment: Text.AlignVCenter
                                        color: Theme.text
                                        selectionColor: Theme.accent
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSm
                                        clip: true
                                        text: pageRoot.ipv6DnsDraft
                                        onTextEdited: {
                                            pageRoot.ipv6DnsDraft = ipv6DnsField.text;
                                            pageRoot.ipv6DnsMode = ipv6DnsField.text.trim().length > 0 ? "custom" : "auto";
                                            pageRoot.ipv6DnsValidationError = "";
                                        }
                                        Keys.onReturnPressed: pageRoot.applyCustomIpv6Dns()

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            visible: ipv6DnsField.text.length === 0
                                            text: "e.g. 2606:4700:4700::1111, 2606:4700:4700::1001"
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: Theme.fontSizeSm
                                            color: Theme.overlay1
                                        }
                                    }
                                }

                                Rectangle {
                                    implicitWidth: applyIpv6DnsLbl.implicitWidth + 20
                                    implicitHeight: 34
                                    radius: 8
                                    opacity: NetworkService.wifiBusy ? 0.6 : 1.0
                                    scale: applyIpv6DnsMouse.pressed ? Theme.pressScale : 1.0
                                    border.width: 0
                                    color: applyIpv6DnsMouse.containsMouse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.30) : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20)

                                    Behavior on scale { Anim { kind: "spatialFast" } }
                                    Behavior on color { CAnim { kind: "effectsFast" } }

                                    Text {
                                        id: applyIpv6DnsLbl
                                        anchors.centerIn: parent
                                        text: NetworkService.wifiBusy ? "Applying..." : "Apply IPv6 DNS"
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: Theme.fontSizeSm
                                        font.weight: Font.DemiBold
                                        color: Theme.accent
                                    }

                                    MouseArea {
                                        id: applyIpv6DnsMouse
                                        anchors.fill: parent
                                        enabled: !NetworkService.wifiBusy
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: pageRoot.applyCustomIpv6Dns()
                                    }
                                }
                            }

                            Text {
                                visible: pageRoot.ipv6DnsValidationError.length > 0
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                text: pageRoot.ipv6DnsValidationError
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.red
                            }
                        }
                    }
                }

                // Profile Policy & Privacy (merged Profile Policy + MAC Privacy)
                PrefGroup {
                    visible: pageRoot.wifiDetailsAvailable
                    title: "Profile Policy & Privacy"
                    description: "Auto-connect priority, metered hint, MAC randomization, and profile removal."

                    PrefRow {
                        icon: "󰑓"
                        iconColor: Theme.subtext1
                        title: "Auto-Connect"
                        helperText: "Automatically join this network when in range."

                        PrefSwitch {
                            checked: NetworkService.wifiActiveDetails.autoconnect
                            busy: NetworkService.wifiBusy
                            onToggled: NetworkService.setWifiAutoconnect(
                                NetworkService.netConnection,
                                !NetworkService.wifiActiveDetails.autoconnect
                            )
                        }
                    }

                    PrefRow {
                        showDivider: true
                        stackOnCompact: true
                        icon: "󰒺"
                        iconColor: Theme.subtext1
                        title: "Auto-Connect Priority"
                        helperText: "Higher values are preferred when multiple saved networks are in range (-10 to 100)."

                        PrefStepper {
                            enabled: !NetworkService.wifiBusy
                            value: NetworkService.wifiActiveDetails.autoconnectPriority
                            from: -10
                            to: 100
                            step: 5
                            onValueModified: function(newVal) {
                                NetworkService.setWifiAutoconnectPriority(pageRoot.activeWifiTargetId(), newVal);
                            }
                        }
                    }

                    PrefRow {
                        showDivider: true
                        icon: "󰖩"
                        iconColor: Theme.subtext1
                        title: "Metered Connection"
                        helperText: "Hint to applications to limit background data usage."

                        PrefSwitch {
                            checked: NetworkService.wifiActiveDetails.metered
                            busy: NetworkService.wifiBusy
                            onToggled: NetworkService.setWifiMetered(
                                NetworkService.netConnection,
                                !NetworkService.wifiActiveDetails.metered
                            )
                        }
                    }

                    PrefRow {
                        showDivider: true
                        stackOnCompact: true
                        icon: "󰒃"
                        iconColor: Theme.subtext1
                        title: "MAC Privacy"
                        helperText: {
                            const cm = NetworkService.wifiActiveDetails.clonedMac;
                            if (cm === "random") return "Random MAC address on each connection.";
                            if (cm === "stable") return "Stable hashed MAC per network profile.";
                            return "Preserve hardware MAC address.";
                        }

                        SegmentedTrack {
                            CompactPillBtn {
                                inTrack: true
                                text: "Preserve"
                                highlighted: NetworkService.wifiActiveDetails.clonedMac === "preserve"
                                activeEnabled: !NetworkService.wifiBusy
                                onClicked: NetworkService.setWifiClonedMac(
                                    pageRoot.activeWifiTargetId(),
                                    NetworkService.netDevice,
                                    "preserve"
                                )
                            }

                            CompactPillBtn {
                                inTrack: true
                                text: "Random"
                                highlighted: NetworkService.wifiActiveDetails.clonedMac === "random"
                                activeEnabled: !NetworkService.wifiBusy
                                onClicked: NetworkService.setWifiClonedMac(
                                    pageRoot.activeWifiTargetId(),
                                    NetworkService.netDevice,
                                    "random"
                                )
                            }

                            CompactPillBtn {
                                inTrack: true
                                text: "Stable"
                                highlighted: NetworkService.wifiActiveDetails.clonedMac === "stable"
                                activeEnabled: !NetworkService.wifiBusy
                                onClicked: NetworkService.setWifiClonedMac(
                                    pageRoot.activeWifiTargetId(),
                                    NetworkService.netDevice,
                                    "stable"
                                )
                            }
                        }
                    }

                    PrefRow {
                        showDivider: true
                        icon: "󰩺"
                        iconColor: Theme.red
                        title: "Forget Network"
                        helperText: "Remove saved credentials and disconnect from this network."
                        subtitle: pageRoot.armedForgetWifi === NetworkService.netConnection
                            ? "Click Confirm within 4s to remove this saved profile"
                            : ""

                        CompactPillBtn {
                            text: pageRoot.armedForgetWifi === NetworkService.netConnection ? "Confirm?" : "Forget"
                            danger: true
                            armed: pageRoot.armedForgetWifi === NetworkService.netConnection
                            activeEnabled: !NetworkService.wifiBusy && NetworkService.netConnection.length > 0
                            onClicked: pageRoot.armOrForgetWifi(NetworkService.netConnection)
                        }
                    }
                }
            }
        }

        // =====================================================================
        // LEVEL 2B: Saved Wi-Fi Networks & Hidden SSID ("saved-wifi")
        // =====================================================================
        GridLayout {
            visible: pageRoot.activeSubPage === "saved-wifi"
            Layout.fillWidth: true
            columns: pageRoot.isTwoCol ? 2 : 1
            columnSpacing: 24
            rowSpacing: 20

            // Left Column: Saved Profiles with Search
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

                PrefGroup {
                    title: "Saved Wi-Fi Networks"
                    description: "Manage auto-connect preferences and forget stored NetworkManager profiles."

                    headerAction: [
                        Rectangle {
                            implicitWidth: svRefLbl.implicitWidth + 18
                            implicitHeight: 26
                            radius: 8
                            color: svRefMouse.containsMouse
                                ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.72)
                                : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.50)
                            border.width: 0
                            border.color: Theme.glassBorder

                            Behavior on color { CAnim { kind: "effectsFast" } }

                            Text {
                                id: svRefLbl
                                anchors.centerIn: parent
                                text: "󰑐 Refresh"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeXs
                                color: svRefMouse.containsMouse ? Theme.text : Theme.subtext1
                            }

                            MouseArea {
                                id: svRefMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: NetworkService.refreshSavedWifi()
                            }
                        }
                    ]

                    // Filter Input Row
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 50
                        color: "transparent"

                        Rectangle {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            anchors.topMargin: 8
                            anchors.bottomMargin: 8
                            radius: 10
                            color: Qt.rgba(Theme.mantle.r, Theme.mantle.g, Theme.mantle.b, 0.72)
                            border.width: savedFilterInput.activeFocus ? 1.5 : 0
                            border.color: Theme.accent

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 8
                                spacing: 6

                                Text {
                                    text: "󰍉"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSm
                                    color: Theme.subtext0
                                }

                                TextInput {
                                    id: savedFilterInput
                                    Layout.fillWidth: true
                                    color: Theme.text
                                    selectionColor: Theme.accent
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: 12
                                    clip: true
                                    text: pageRoot.savedWifiFilter
                                    onTextEdited: pageRoot.savedWifiFilter = savedFilterInput.text

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: savedFilterInput.text.length === 0
                                        text: "Filter saved networks..."
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: 12
                                        color: Theme.overlay1
                                    }
                                }

                                Text {
                                    visible: pageRoot.savedWifiFilter.length > 0
                                    text: "✕"
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: 11
                                    color: Theme.subtext0

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: pageRoot.savedWifiFilter = ""
                                    }
                                }
                            }
                        }
                    }

                    PrefRow {
                        visible: pageRoot.filteredSavedWifi.length === 0
                        showDivider: true
                        title: NetworkService.savedWifiLoading
                            ? "Loading saved profiles..."
                            : (pageRoot.savedWifiFilter.trim().length > 0 ? "No saved networks match filter" : "No saved Wi-Fi profiles")
                        titleColor: Theme.subtext0
                    }

                    Repeater {
                        model: pageRoot.filteredSavedWifi

                        delegate: PrefRow {
                            id: savedRow
                            required property var modelData
                            readonly property bool isArmed: pageRoot.armedForgetWifi === savedRow.modelData.name

                            showDivider: true
                            highlighted: savedRow.modelData.isActive
                            icon: savedRow.modelData.isActive ? "󰤨" : "󰤥"
                            title: savedRow.modelData.name
                            subtitle: savedRow.isArmed
                                ? "Click Confirm within 4s to forget this saved network"
                                : ((savedRow.modelData.isActive ? "Active · " : "") + (savedRow.modelData.autoconnect ? "Auto-connect on" : "Auto-connect off"))

                            PrefSwitch {
                                checked: savedRow.modelData.autoconnect
                                busy: NetworkService.wifiBusy
                                onToggled: NetworkService.setWifiAutoconnect(savedRow.modelData.name, !savedRow.modelData.autoconnect)
                            }

                            CompactPillBtn {
                                text: savedRow.isArmed ? "Confirm?" : "Forget"
                                danger: true
                                armed: savedRow.isArmed
                                activeEnabled: !NetworkService.wifiBusy
                                onClicked: pageRoot.armOrForgetWifi(savedRow.modelData.name)
                            }
                        }
                    }
                }
            }

            // Right Column: Join Hidden Network
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

                PrefGroup {
                    title: "Join Hidden Network"
                    description: "Connect to a wireless network that does not broadcast its SSID."

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: hiddenFormCol.implicitHeight + 24
                        color: "transparent"

                        ColumnLayout {
                            id: hiddenFormCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            anchors.topMargin: 12
                            spacing: 10

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 34
                                radius: 10
                                color: Qt.rgba(Theme.mantle.r, Theme.mantle.g, Theme.mantle.b, 0.72)
                                border.width: hiddenSsidInput.activeFocus ? 1.5 : 0
                                border.color: Theme.accent

                                TextInput {
                                    id: hiddenSsidInput
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    verticalAlignment: Text.AlignVCenter
                                    color: Theme.text
                                    selectionColor: Theme.accent
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: 12
                                    clip: true

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: hiddenSsidInput.text.length === 0
                                        text: "Network SSID"
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: 12
                                        color: Theme.overlay1
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 34
                                radius: 10
                                color: Qt.rgba(Theme.mantle.r, Theme.mantle.g, Theme.mantle.b, 0.72)
                                border.width: hiddenPassInput.activeFocus ? 1.5 : 0
                                border.color: Theme.accent

                                TextInput {
                                    id: hiddenPassInput
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    verticalAlignment: Text.AlignVCenter
                                    echoMode: TextInput.Password
                                    color: Theme.text
                                    selectionColor: Theme.accent
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: 12
                                    clip: true

                                    Keys.onReturnPressed: {
                                        const s = hiddenSsidInput.text.trim();
                                        const p = hiddenPassInput.text;
                                        if (s.length === 0)
                                            return;
                                        hiddenSsidInput.text = "";
                                        hiddenPassInput.text = "";
                                        NetworkService.connectHiddenWifi(s, p);
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: hiddenPassInput.text.length === 0
                                        text: "Password (optional)"
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: 12
                                        color: Theme.overlay1
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true

                                Text {
                                    Layout.fillWidth: true
                                    wrapMode: Text.WordWrap
                                    text: NetworkService.wifiError
                                    visible: NetworkService.wifiError.length > 0
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.red
                                }

                                Item { Layout.fillWidth: true; visible: NetworkService.wifiError.length === 0 }

                                Rectangle {
                                    implicitWidth: hiddenConnectLbl.implicitWidth + 24
                                    implicitHeight: 32
                                    radius: 8
                                    opacity: (hiddenSsidInput.text.trim().length > 0 && !NetworkService.wifiBusy && NetworkService.wifiEnabled) ? 1.0 : 0.45
                                    border.width: 0
                                    color: hiddenConnectMouse.containsMouse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.30) : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20)

                                    Text {
                                        id: hiddenConnectLbl
                                        anchors.centerIn: parent
                                        text: NetworkService.wifiBusy ? "Connecting..." : "Connect"
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                        color: Theme.accent
                                    }

                                    MouseArea {
                                        id: hiddenConnectMouse
                                        anchors.fill: parent
                                        enabled: hiddenSsidInput.text.trim().length > 0 && !NetworkService.wifiBusy && NetworkService.wifiEnabled
                                        hoverEnabled: true
                                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: {
                                            const s = hiddenSsidInput.text.trim();
                                            const p = hiddenPassInput.text;
                                            hiddenSsidInput.text = "";
                                            hiddenPassInput.text = "";
                                            NetworkService.connectHiddenWifi(s, p);
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // =====================================================================
        // LEVEL 2C: Bluetooth Adapter & Devices ("bluetooth-advanced")
        // =====================================================================
        GridLayout {
            visible: pageRoot.activeSubPage === "bluetooth-advanced"
            Layout.fillWidth: true
            columns: pageRoot.isTwoCol ? 2 : 1
            columnSpacing: 24
            rowSpacing: 20

            // Left Column: Adapter Settings, Alias, Discoverable Timeout & BLE Filter
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

                // Inline Bluetooth / pactl Error Banner
                Rectangle {
                    visible: NetworkService.btError.length > 0
                    Layout.fillWidth: true
                    implicitHeight: btErrBannerRow.implicitHeight + 18
                    radius: Theme.radiusMd
                    color: Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.14)
                    border.width: 0
                    border.color: Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.55)

                    RowLayout {
                        id: btErrBannerRow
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
                            text: NetworkService.btError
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
                                onClicked: NetworkService.btError = ""
                            }
                        }
                    }
                }

                PrefGroup {
                    title: "Adapter Settings"
                    description: "Bluetooth controller alias, discoverable timeout, visibility, and BLE noise filter."

                    headerAction: [
                        Rectangle {
                            implicitWidth: btAdvRefLbl.implicitWidth + 16
                            implicitHeight: 26
                            radius: 8
                            color: btAdvRefMouse.containsMouse
                                ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.72)
                                : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.50)
                            border.width: 0
                            border.color: Theme.glassBorder

                            Behavior on color { CAnim { kind: "effectsFast" } }

                            Text {
                                id: btAdvRefLbl
                                anchors.centerIn: parent
                                text: "󰑐"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSm
                                color: btAdvRefMouse.containsMouse ? Theme.text : Theme.subtext1
                            }

                            MouseArea {
                                id: btAdvRefMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    NetworkService.refreshBluetooth();
                                    NetworkService.refreshBtAudioCards();
                                }
                            }
                        },
                        Rectangle {
                            visible: NetworkService.btPowered
                            implicitWidth: btAdvScanLbl.implicitWidth + 18
                            implicitHeight: 26
                            radius: 8
                            opacity: NetworkService.btScanning ? 0.6 : 1.0
                            color: btAdvScanMouse.containsMouse
                                ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.72)
                                : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.50)
                            border.width: 0
                            border.color: NetworkService.btScanning ? Theme.accent : Theme.glassBorder

                            Behavior on color { CAnim { kind: "effectsFast" } }

                            Text {
                                id: btAdvScanLbl
                                anchors.centerIn: parent
                                text: NetworkService.btScanning ? "Scanning (10s)..." : "󰂰 Scan"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeXs
                                color: NetworkService.btScanning ? Theme.accent : (btAdvScanMouse.containsMouse ? Theme.text : Theme.subtext1)
                            }

                            MouseArea {
                                id: btAdvScanMouse
                                anchors.fill: parent
                                enabled: !NetworkService.btScanning
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: NetworkService.scanBluetooth()
                            }
                        }
                    ]

                    PrefRow {
                        icon: NetworkService.btPowered ? "󰂯" : "󰂲"
                        iconColor: NetworkService.btPowered ? Theme.accent : Theme.subtext0
                        title: "Bluetooth Power"
                        subtitle: NetworkService.btPowered ? "Powered on" : "Powered off"

                        PrefSwitch {
                            checked: NetworkService.btPowered
                            busy: NetworkService.btBusy
                            onToggled: NetworkService.toggleBluetooth()
                        }
                    }

                    // Editable Adapter Name (Alias)
                    Rectangle {
                        visible: NetworkService.btPowered
                        Layout.fillWidth: true
                        implicitHeight: btAliasCol.implicitHeight + 24
                        color: "transparent"

                        Rectangle {
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            height: 1
                            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.055)
                        }

                        ColumnLayout {
                            id: btAliasCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            anchors.topMargin: 12
                            spacing: 8

                            Text {
                                text: "Adapter Name (Alias)"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Font.DemiBold
                                color: Theme.subtext1
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Theme.spaceSm

                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 34
                                    radius: 10
                                    color: Qt.rgba(Theme.mantle.r, Theme.mantle.g, Theme.mantle.b, 0.72)
                                    border.width: btAliasInput.activeFocus ? 1.5 : 0
                                    border.color: Theme.accent

                                    TextInput {
                                        id: btAliasInput
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        verticalAlignment: Text.AlignVCenter
                                        color: Theme.text
                                        selectionColor: Theme.accent
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: Theme.fontSizeSm
                                        clip: true
                                        text: pageRoot.btAliasDraft
                                        onTextEdited: {
                                            pageRoot.btAliasDraft = btAliasInput.text;
                                            pageRoot.btAliasDirty = (btAliasInput.text.trim() !== NetworkService.btAlias);
                                            pageRoot.btAliasValidationError = "";
                                        }
                                        Keys.onReturnPressed: pageRoot.applyBluetoothAlias()

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            visible: btAliasInput.text.length === 0
                                            text: "Bluetooth controller name"
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: Theme.fontSizeSm
                                            color: Theme.overlay1
                                        }
                                    }
                                }

                                Rectangle {
                                    id: applyAliasBtn
                                    readonly property bool canApply: pageRoot.btAliasDirty
                                        && pageRoot.btAliasDraft.trim().length > 0
                                        && !NetworkService.btBusy

                                    implicitWidth: applyAliasLbl.implicitWidth + 20
                                    implicitHeight: 34
                                    radius: 8
                                    opacity: applyAliasBtn.canApply ? 1.0 : 0.45
                                    scale: (applyAliasBtn.canApply && applyAliasMouse.pressed) ? Theme.pressScale : 1.0
                                    color: applyAliasBtn.canApply
                                        ? (applyAliasMouse.containsMouse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.30) : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20))
                                        : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.50)
                                    border.width: 0
                                    border.color: Theme.glassBorder

                                    Behavior on scale { Anim { kind: "spatialFast" } }
                                    Behavior on color { CAnim { kind: "effectsFast" } }

                                    Text {
                                        id: applyAliasLbl
                                        anchors.centerIn: parent
                                        text: NetworkService.btBusy ? "Saving..." : "Apply"
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: Theme.fontSizeSm
                                        font.weight: Font.DemiBold
                                        color: applyAliasBtn.canApply ? Theme.accent : Theme.subtext1
                                    }

                                    MouseArea {
                                        id: applyAliasMouse
                                        anchors.fill: parent
                                        enabled: applyAliasBtn.canApply
                                        hoverEnabled: true
                                        cursorShape: applyAliasBtn.canApply ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: pageRoot.applyBluetoothAlias()
                                    }
                                }
                            }

                            Text {
                                visible: pageRoot.btAliasValidationError.length > 0
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                text: pageRoot.btAliasValidationError
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.red
                            }
                        }
                    }

                    PrefRow {
                        visible: NetworkService.btPowered
                        showDivider: true
                        icon: "󰂰"
                        iconColor: NetworkService.btDiscoverable ? Theme.accent : Theme.subtext1
                        title: "Discoverable"
                        subtitle: NetworkService.btDiscoverable ? "Visible to nearby Bluetooth devices" : "Hidden from nearby scans"

                        PrefSwitch {
                            checked: NetworkService.btDiscoverable
                            busy: NetworkService.btBusy
                            onToggled: NetworkService.toggleBtDiscoverable()
                        }
                    }

                    PrefRow {
                        visible: NetworkService.btPowered
                        showDivider: true
                        stackOnCompact: true
                        icon: "󰔟"
                        iconColor: Theme.subtext1
                        title: "Discoverable Timeout"
                        subtitle: pageRoot.formatBtTimeoutLabel(NetworkService.btDiscoverableTimeout)

                        Repeater {
                            model: pageRoot.btTimeoutPresets

                            delegate: CompactPillBtn {
                                id: btTimeoutBtn
                                required property var modelData
                                text: btTimeoutBtn.modelData.label
                                highlighted: NetworkService.btDiscoverableTimeout === btTimeoutBtn.modelData.sec
                                activeEnabled: !NetworkService.btBusy
                                onClicked: NetworkService.setBluetoothDiscoverableTimeout(btTimeoutBtn.modelData.sec)
                            }
                        }
                    }

                    PrefRow {
                        visible: NetworkService.btPowered
                        showDivider: true
                        icon: "󰂱"
                        iconColor: NetworkService.btPairable ? Theme.accent : Theme.subtext1
                        title: "Pairable"
                        subtitle: NetworkService.btPairable ? "Accepting new pairing requests" : "New pairing requests blocked"

                        PrefSwitch {
                            checked: NetworkService.btPairable
                            busy: NetworkService.btBusy
                            onToggled: NetworkService.toggleBtPairable()
                        }
                    }

                    PrefRow {
                        showDivider: true
                        icon: "󰈈"
                        iconColor: NetworkService.hideUnnamedBle ? Theme.accent : Theme.subtext1
                        title: "Hide unnamed BLE devices"
                        subtitle: pageRoot.hiddenUnnamedBleCount > 0
                            ? (pageRoot.hiddenUnnamedBleCount + (pageRoot.hiddenUnnamedBleCount === 1 ? " unnamed BLE device hidden" : " unnamed BLE devices hidden"))
                            : "Hides unpaired devices reporting only a raw MAC address"

                        PrefSwitch {
                            checked: NetworkService.hideUnnamedBle
                            onToggled: NetworkService.hideUnnamedBle = !NetworkService.hideUnnamedBle
                        }
                    }
                }
            }

            // Right Column: Full Paired & Discovered Devices
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

                PrefGroup {
                    title: "Paired & Discovered Devices"
                    description: NetworkService.btPowered
                        ? (pageRoot.visibleBtDevices.length + (pageRoot.visibleBtDevices.length === 1 ? " device shown" : " devices shown"))
                        : "Turn on Bluetooth to manage devices."

                    PrefRow {
                        visible: !NetworkService.btPowered || pageRoot.visibleBtDevices.length === 0
                        title: NetworkService.btPowered ? "No Bluetooth devices shown" : "Bluetooth is powered off"
                        subtitle: (NetworkService.btPowered && NetworkService.hideUnnamedBle && pageRoot.hiddenUnnamedBleCount > 0)
                            ? (pageRoot.hiddenUnnamedBleCount + (pageRoot.hiddenUnnamedBleCount === 1 ? " unnamed BLE device hidden" : " unnamed BLE devices hidden"))
                            : ""
                        titleColor: Theme.subtext0
                    }

                    Repeater {
                        model: NetworkService.btPowered ? pageRoot.visibleBtDevices : []

                        delegate: BtAdvancedDeviceItem {
                            required property var modelData
                            required property int index
                            devData: modelData
                            itemIndex: index
                        }
                    }
                }
            }
        }

        // =====================================================================
        // LEVEL 2D: Editable Hotspot Settings ("hotspot-config")
        // =====================================================================
        GridLayout {
            visible: pageRoot.activeSubPage === "hotspot-config"
            Layout.fillWidth: true
            columns: pageRoot.isTwoCol ? 2 : 1
            columnSpacing: 24
            rowSpacing: 20

            // Graceful fallback when diy-hotspot is not installed
            PrefGroup {
                visible: !EnvConfig.hasHotspot
                Layout.columnSpan: pageRoot.isTwoCol ? 2 : 1
                title: "Hotspot Settings"
                description: "Local wireless access point management."

                PrefRow {
                    icon: "󰀃"
                    iconColor: Theme.subtext0
                    title: "Hotspot helper unavailable"
                    subtitle: "diy-hotspot was not detected in PATH. Install diy-hotspot and /etc/diy-hotspot.conf to configure an access point."
                    titleColor: Theme.subtext0
                }
            }

            // Left Column: Hotspot Configuration Form
            ColumnLayout {
                visible: EnvConfig.hasHotspot
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

                PrefGroup {
                    title: "Hotspot Settings"
                    description: "Edit SSID, WPA2 passphrase, and preferred radio band in /etc/diy-hotspot.conf."

                    // Inline error or saved notice
                    PrefRow {
                        visible: pageRoot.hsValidationError.length > 0 || NetworkService.hotspotError.length > 0
                        icon: "󰀦"
                        iconColor: Theme.red
                        title: pageRoot.hsValidationError.length > 0 ? pageRoot.hsValidationError : NetworkService.hotspotError
                        titleColor: Theme.red
                        subtitle: "Click to dismiss"
                        clickable: true
                        showChevron: false
                        onClicked: {
                            pageRoot.hsValidationError = "";
                            NetworkService.hotspotError = "";
                        }
                    }

                    PrefRow {
                        visible: pageRoot.hsSavedNotice.length > 0
                        showDivider: pageRoot.hsValidationError.length > 0 || NetworkService.hotspotError.length > 0
                        icon: "󰄬"
                        iconColor: Theme.green
                        title: pageRoot.hsSavedNotice
                        titleColor: Theme.green
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: hsFormCol.implicitHeight + 24
                        color: "transparent"

                        Rectangle {
                            visible: pageRoot.hsValidationError.length > 0
                                || NetworkService.hotspotError.length > 0
                                || pageRoot.hsSavedNotice.length > 0
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            height: 1
                            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.055)
                        }

                        ColumnLayout {
                            id: hsFormCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            anchors.topMargin: 12
                            spacing: 12

                            Text {
                                text: "Network Name (SSID, 1–32 bytes)"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Font.DemiBold
                                color: Theme.subtext1
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 34
                                radius: 10
                                color: Qt.rgba(Theme.mantle.r, Theme.mantle.g, Theme.mantle.b, 0.72)
                                border.width: hsSsidInput.activeFocus ? 1.5 : 0
                                border.color: Theme.accent

                                TextInput {
                                    id: hsSsidInput
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    verticalAlignment: Text.AlignVCenter
                                    color: Theme.text
                                    selectionColor: Theme.accent
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeSm
                                    clip: true
                                    text: pageRoot.hsSsidDraft
                                    onTextEdited: {
                                        pageRoot.hsSsidDraft = hsSsidInput.text;
                                        pageRoot.hsFormDirty = true;
                                        pageRoot.hsValidationError = "";
                                        pageRoot.hsSavedNotice = "";
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: hsSsidInput.text.length === 0
                                        text: "Hotspot SSID"
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: Theme.fontSizeSm
                                        color: Theme.overlay1
                                    }
                                }
                            }

                            Text {
                                text: "WPA2 Passphrase (8–63 characters)"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Font.DemiBold
                                color: Theme.subtext1
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Theme.spaceSm

                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 34
                                    radius: 10
                                    color: Qt.rgba(Theme.mantle.r, Theme.mantle.g, Theme.mantle.b, 0.72)
                                    border.width: hsPassInput.activeFocus ? 1.5 : 0
                                    border.color: Theme.accent

                                    TextInput {
                                        id: hsPassInput
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        verticalAlignment: Text.AlignVCenter
                                        echoMode: pageRoot.hsShowPass ? TextInput.Normal : TextInput.Password
                                        color: Theme.text
                                        selectionColor: Theme.accent
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSm
                                        clip: true
                                        text: pageRoot.hsPassDraft
                                        onTextEdited: {
                                            pageRoot.hsPassDraft = hsPassInput.text;
                                            pageRoot.hsFormDirty = true;
                                            pageRoot.hsValidationError = "";
                                            pageRoot.hsSavedNotice = "";
                                        }

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            visible: hsPassInput.text.length === 0
                                            text: NetworkService.hotspotPassLoading
                                                ? "Loading..."
                                                : (NetworkService.hotspotConfExists && !NetworkService.hotspotPassLoaded
                                                    ? "Leave blank to keep current passphrase"
                                                    : "8–63 character WPA2 passphrase")
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: Theme.fontSizeSm
                                            color: Theme.overlay1
                                        }
                                    }
                                }

                                CompactPillBtn {
                                    text: pageRoot.hsShowPass ? "Hide" : "Show"
                                    highlighted: pageRoot.hsShowPass
                                    onClicked: pageRoot.hsShowPass = !pageRoot.hsShowPass
                                }
                            }

                            Text {
                                text: "Band Preference"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Font.DemiBold
                                color: Theme.subtext1
                            }

                            Flow {
                                Layout.fillWidth: true
                                spacing: 8

                                CompactPillBtn {
                                    text: "5 GHz (Preferred)"
                                    highlighted: pageRoot.hsBandDraft === "5"
                                    activeEnabled: !NetworkService.hotspotSaving
                                    onClicked: {
                                        pageRoot.hsBandDraft = "5";
                                        pageRoot.hsFormDirty = true;
                                        pageRoot.hsValidationError = "";
                                        pageRoot.hsSavedNotice = "";
                                    }
                                }

                                CompactPillBtn {
                                    text: "2.4 GHz"
                                    highlighted: pageRoot.hsBandDraft === "2.4"
                                    activeEnabled: !NetworkService.hotspotSaving
                                    onClicked: {
                                        pageRoot.hsBandDraft = "2.4";
                                        pageRoot.hsFormDirty = true;
                                        pageRoot.hsValidationError = "";
                                        pageRoot.hsSavedNotice = "";
                                    }
                                }
                            }

                            Flow {
                                Layout.fillWidth: true
                                Layout.topMargin: 4
                                spacing: 8

                                Rectangle {
                                    implicitWidth: hsSaveLbl.implicitWidth + 22
                                    implicitHeight: 34
                                    radius: 8
                                    opacity: NetworkService.hotspotSaving ? 0.6 : 1.0
                                    scale: hsSaveMouse.pressed ? Theme.pressScale : 1.0
                                    color: NetworkService.hotspotActive
                                        ? (hsSaveMouse.containsMouse
                                            ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.72)
                                            : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.50))
                                        : (hsSaveMouse.containsMouse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.30) : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20))
                                    border.width: 0
                                    border.color: hsSaveMouse.containsMouse ? Theme.accent : Theme.glassBorder

                                    Behavior on scale { Anim { kind: "spatialFast" } }
                                    Behavior on color { CAnim { kind: "effectsFast" } }

                                    Text {
                                        id: hsSaveLbl
                                        anchors.centerIn: parent
                                        text: NetworkService.hotspotSaving ? "Saving..." : "Save Configuration"
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: Theme.fontSizeSm
                                        font.weight: Font.DemiBold
                                        color: NetworkService.hotspotActive ? Theme.text : Theme.accent
                                    }

                                    MouseArea {
                                        id: hsSaveMouse
                                        anchors.fill: parent
                                        enabled: !NetworkService.hotspotSaving
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: pageRoot.validateAndSaveHotspot(false)
                                    }
                                }

                                Rectangle {
                                    visible: NetworkService.hotspotActive
                                    implicitWidth: hsSaveRestartLbl.implicitWidth + 22
                                    implicitHeight: 34
                                    radius: 8
                                    opacity: NetworkService.hotspotSaving ? 0.6 : 1.0
                                    scale: hsSaveRestartMouse.pressed ? Theme.pressScale : 1.0
                                    border.width: 0
                                    color: hsSaveRestartMouse.containsMouse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.30) : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20)

                                    Behavior on scale { Anim { kind: "spatialFast" } }
                                    Behavior on color { CAnim { kind: "effectsFast" } }

                                    Text {
                                        id: hsSaveRestartLbl
                                        anchors.centerIn: parent
                                        text: NetworkService.hotspotSaving ? "Applying..." : "Save & Restart"
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: Theme.fontSizeSm
                                        font.weight: Font.DemiBold
                                        color: Theme.accent
                                    }

                                    MouseArea {
                                        id: hsSaveRestartMouse
                                        anchors.fill: parent
                                        enabled: !NetworkService.hotspotSaving
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: pageRoot.validateAndSaveHotspot(true)
                                    }
                                }
                            }
                        }
                    }
                }
            } // end Level-2D Left Column

            // Right Column: Runtime Status & Connected Clients
            ColumnLayout {
                visible: EnvConfig.hasHotspot
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

                PrefGroup {
                    title: "Runtime Info"
                    description: "Live access point status, radio band, and interface telemetry."

                    headerAction: [
                        Rectangle {
                            implicitWidth: hsSubRefLbl.implicitWidth + 18
                            implicitHeight: 26
                            radius: 8
                            color: hsSubRefMouse.containsMouse
                                ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.72)
                                : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.50)
                            border.width: 0
                            border.color: Theme.glassBorder

                            Behavior on color { CAnim { kind: "effectsFast" } }

                            Text {
                                id: hsSubRefLbl
                                anchors.centerIn: parent
                                text: "󰑐 Refresh"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeXs
                                color: hsSubRefMouse.containsMouse ? Theme.text : Theme.subtext1
                            }

                            MouseArea {
                                id: hsSubRefMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: NetworkService.refreshHotspotDetails()
                            }
                        }
                    ]

                    PrefRow {
                        icon: "󰀃"
                        iconColor: NetworkService.hotspotActive ? Theme.accent : Theme.subtext0
                        title: "Access Point"
                        subtitle: NetworkService.hotspotActive ? "Active · Broadcasting" : "Stopped"

                        PrefSwitch {
                            checked: NetworkService.hotspotActive
                            busy: NetworkService.hotspotBusy || NetworkService.hotspotSaving
                            onToggled: NetworkService.toggleHotspot()
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: hsRuntimeKvCol.implicitHeight + 24
                        color: "transparent"

                        Rectangle {
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            height: 1
                            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.055)
                        }

                        ColumnLayout {
                            id: hsRuntimeKvCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            anchors.topMargin: 12
                            spacing: 8

                            DetailKvRow {
                                label: "Status"
                                value: NetworkService.hotspotActive ? "Active" : "Stopped"
                            }

                            DetailKvRow {
                                label: "Current SSID"
                                value: (NetworkService.hotspotDetails && NetworkService.hotspotDetails.ssid)
                                    ? NetworkService.hotspotDetails.ssid
                                    : (NetworkService.hotspotSsid.length > 0 ? NetworkService.hotspotSsid : "—")
                            }

                            DetailKvRow {
                                label: "Band & Channel"
                                value: {
                                    const d = NetworkService.hotspotDetails;
                                    if (!d)
                                        return "—";
                                    const b = d.band ? (d.band + " GHz") : "";
                                    const c = d.channel > 0 ? ("Channel " + d.channel) : "Auto";
                                    return b.length > 0 ? (b + " · " + c) : c;
                                }
                            }

                            DetailKvRow {
                                label: "Interface"
                                value: (NetworkService.hotspotDetails && NetworkService.hotspotDetails.iface)
                                    ? NetworkService.hotspotDetails.iface
                                    : "—"
                            }

                            DetailKvRow {
                                visible: NetworkService.hotspotDetails
                                    && NetworkService.hotspotDetails.ip
                                    && NetworkService.hotspotDetails.ip.length > 0
                                label: "AP Gateway IP"
                                value: (NetworkService.hotspotDetails && NetworkService.hotspotDetails.ip)
                                    ? NetworkService.hotspotDetails.ip
                                    : ""
                            }
                        }
                    }
                }

                PrefGroup {
                    id: hsClientsGroup
                    readonly property var clientList: (NetworkService.hotspotActive
                        && NetworkService.hotspotDetails
                        && NetworkService.hotspotDetails.clients
                        && typeof NetworkService.hotspotDetails.clients.length === "number")
                        ? NetworkService.hotspotDetails.clients
                        : []

                    title: "Connected Clients"
                    inlineDescription: true
                    description: NetworkService.hotspotActive
                        ? (hsClientsGroup.clientList.length + (hsClientsGroup.clientList.length === 1 ? " connected device" : " connected devices"))
                        : "Start the Access Point to view connected clients."

                    PrefRow {
                        visible: hsClientsGroup.clientList.length === 0
                        icon: "󰌘"
                        iconColor: Theme.subtext0
                        title: NetworkService.hotspotActive ? "No connected clients" : "Hotspot is stopped"
                        titleColor: Theme.subtext0
                    }

                    Repeater {
                        model: hsClientsGroup.clientList

                        delegate: PrefRow {
                            id: hsClientRow
                            required property var modelData
                            required property int index

                            showDivider: hsClientRow.index > 0
                            stackOnCompact: true
                            icon: "󰌘"
                            iconColor: Theme.accent
                            title: hsClientRow.modelData.hostname
                            subtitle: (hsClientRow.modelData.ip.length > 0 ? (hsClientRow.modelData.ip + " · ") : "")
                                + hsClientRow.modelData.mac

                            CompactPillBtn {
                                visible: pageRoot.hasWlCopy && hsClientRow.modelData.ip.length > 0
                                text: pageRoot.copiedClientIp === hsClientRow.modelData.ip ? "󰄬 Copied" : "Copy IP"
                                highlighted: pageRoot.copiedClientIp === hsClientRow.modelData.ip
                                onClicked: pageRoot.copyClientIp(hsClientRow.modelData.ip)
                            }
                        }
                    }
                }
            } // end Level-2D Right Column
        } // end Level-2D GridLayout
    }
}
