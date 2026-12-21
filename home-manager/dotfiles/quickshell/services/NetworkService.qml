pragma Singleton

import Quickshell.Io
import QtQuick

QtObject {
    id: root

    readonly property bool pollingEnabled: ShellConfig.showNetwork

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
        if (!nmcliProcess.running)
            nmcliProcess.running = true;
    }

    readonly property Connections envProbeWatcher: Connections {
        target: EnvConfig
        function onProbedChanged() {
            if (EnvConfig.probed && root.pollingEnabled)
                root.refresh();
        }
    }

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
}
