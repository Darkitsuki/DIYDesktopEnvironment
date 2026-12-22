pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import QtQuick

QtObject {
    id: root

    // Instant, zero-subprocess PipeWire volume/mute state
    readonly property PwObjectTracker pwTracker: PwObjectTracker {
        objects: {
            const list = [];
            if (Pipewire.defaultAudioSink)
                list.push(Pipewire.defaultAudioSink);
            if (Pipewire.defaultAudioSource)
                list.push(Pipewire.defaultAudioSource);
            return list;
        }
    }

    readonly property var defaultSinkNode: Pipewire.defaultAudioSink
    readonly property var defaultSourceNode: Pipewire.defaultAudioSource

    readonly property bool sinkMuted: defaultSinkNode && defaultSinkNode.audio ? defaultSinkNode.audio.muted : false
    readonly property int sinkVolumePct: {
        if (!defaultSinkNode || !defaultSinkNode.audio || isNaN(defaultSinkNode.audio.volume))
            return 0;
        return Math.max(0, Math.min(100, Math.round(defaultSinkNode.audio.volume * 100)));
    }

    readonly property bool hasSource: defaultSourceNode !== null && defaultSourceNode !== undefined
    readonly property bool sourceMuted: defaultSourceNode && defaultSourceNode.audio ? defaultSourceNode.audio.muted : false
    readonly property int sourceVolumePct: {
        if (!defaultSourceNode || !defaultSourceNode.audio || isNaN(defaultSourceNode.audio.volume))
            return 0;
        return Math.max(0, Math.min(100, Math.round(defaultSourceNode.audio.volume * 100)));
    }

    // On-demand pactl device & application stream lists
    property var sinks: []
    property var sources: []
    property var sinkInputs: []
    property bool refreshing: false

    function _getHardwareDeviceName(node) {
        const props = node.properties || {};
        const devDesc = (props["device.description"] || "").trim();
        const cardName = (props["alsa.card_name"] || "").trim();
        const product = (props["device.product.name"] || "").trim();
        const alias = (props["device.alias"] || "").trim();
        const nick = (props["node.nick"] || "").trim();
        const bus = (props["device.bus"] || "").toLowerCase();

        if (bus === "bluetooth" || (node.name || "").indexOf("bluez_") === 0)
            return devDesc || alias || product || nick || "Bluetooth Audio";

        if (cardName === "sof-hda-dsp" || /alder lake|sof-hda-dsp/i.test(devDesc))
            return "Built-in Audio";

        if (cardName === "HDA NVidia" || /GA107|NVIDIA/i.test(devDesc))
            return (nick && !/^HDMI/i.test(nick)) ? nick : "NVIDIA HDMI";

        return devDesc || product || cardName || nick || "";
    }

    function _getActivePort(node) {
        if (!node || !Array.isArray(node.ports))
            return null;
        for (let i = 0; i < node.ports.length; i++) {
            if (node.ports[i] && node.ports[i].name === node.active_port)
                return node.ports[i];
        }
        return null;
    }

    function _hasOnlyUnavailablePorts(node) {
        const ports = node.ports;
        if (!Array.isArray(ports) || ports.length === 0)
            return false;
        for (let i = 0; i < ports.length; i++) {
            if (ports[i] && ports[i].availability !== "not available")
                return false;
        }
        return true;
    }

    function _isMonitorSource(node) {
        if (node.monitor_of !== null && node.monitor_of !== undefined)
            return true;
        if ((node.name || "").slice(-8) === ".monitor")
            return true;
        if (node.properties && node.properties["device.class"] === "monitor")
            return true;
        return false;
    }

    function _formatNodeLabel(node, isInput) {
        const activePort = root._getActivePort(node);
        const portTitle = (activePort && activePort.description ? activePort.description : "").trim();
        const hwName = root._getHardwareDeviceName(node);
        const rawDesc = (node.description || node.name || (isInput ? "Unknown Microphone" : "Unknown Output")).trim();
        const nick = (node.properties && node.properties["node.nick"] ? node.properties["node.nick"] : "").trim();

        let primary = portTitle || rawDesc;
        if (!isInput && activePort && activePort.type === "HDMI" && nick && !/^HDMI\s*\d*$/i.test(nick)) {
            primary = nick + " (HDMI)";
        } else if (!portTitle) {
            primary = rawDesc
                .replace(/^Alder Lake PCH-P High Definition Audio Controller\s*/i, "")
                .replace(/^GA107 High Definition Audio Controller\s*/i, "")
                .replace(/^High Definition Audio Controller\s*/i, "")
                .trim() || rawDesc;
        }

        let label = primary;
        if (
            hwName.length > 0 &&
            primary.toLowerCase().indexOf(hwName.toLowerCase()) === -1 &&
            hwName.toLowerCase().indexOf(primary.toLowerCase()) === -1
        ) {
            label = primary + " · " + hwName;
        } else if (isInput && hwName.length === 0 && rawDesc.length > 0 && rawDesc !== primary) {
            label = primary + " · " + rawDesc;
        }

        const dedupKey = (primary + "|" + (hwName || rawDesc)).toLowerCase().replace(/\s+/g, " ").trim();
        return { label: label, dedupKey: dedupKey };
    }

    function _getDeviceIcon(node, isInput) {
        const name = (node.name || "").toLowerCase();
        const bus = (node.properties && node.properties["device.bus"] ? node.properties["device.bus"] : "").toLowerCase();
        const desc = (node.description || "").toLowerCase();
        const activePort = root._getActivePort(node);
        const portType = (activePort && activePort.type ? activePort.type : "").toLowerCase();

        if (bus === "bluetooth" || name.indexOf("bluez_") === 0)
            return "󰂯";
        if (isInput)
            return (portType.indexOf("headset") !== -1 || desc.indexOf("headset") !== -1) ? "󰋎" : "󰍬";
        if (portType === "headphones" || portType === "headset" || /headphone|headset/.test(desc))
            return "󰋋";
        if (portType === "hdmi" || /hdmi|displayport/.test(desc))
            return "󰍹";
        return "󰓃";
    }

    function _deduplicateDevices(items) {
        const map = {};
        const order = [];
        for (let i = 0; i < items.length; i++) {
            const item = items[i];
            const existing = map[item.dedupKey];
            if (!existing) {
                order.push(item.dedupKey);
                map[item.dedupKey] = item;
            } else if ((item.isDefault && !existing.isDefault) || (item.available && !existing.available && !existing.isDefault)) {
                map[item.dedupKey] = item;
            }
        }
        const out = [];
        for (let j = 0; j < order.length; j++) {
            const it = map[order[j]];
            out.push({
                name: it.name,
                label: it.label,
                icon: it.icon,
                isDefault: it.isDefault,
                available: it.available
            });
        }
        out.sort(function(a, b) {
            if (a.isDefault !== b.isDefault)
                return a.isDefault ? -1 : 1;
            if (a.available !== b.available)
                return a.available ? -1 : 1;
            return a.label.localeCompare(b.label);
        });
        return out;
    }

    function _parseAvgVolumePct(volMap) {
        if (!volMap || typeof volMap !== "object")
            return 100;
        const keys = Object.keys(volMap);
        let sum = 0;
        let count = 0;
        for (let i = 0; i < keys.length; i++) {
            const ch = volMap[keys[i]];
            if (ch && typeof ch.value_percent === "string") {
                const parsed = parseInt(ch.value_percent.replace("%", ""), 10);
                if (!isNaN(parsed)) {
                    sum += parsed;
                    count++;
                }
            }
        }
        if (count === 0)
            return 100;
        return Math.max(0, Math.min(100, Math.round(sum / count)));
    }

    // -------------------------------------------------------------------------
    // Public Actions
    // -------------------------------------------------------------------------
    function refreshAll() {
        if (root.refreshProc.running)
            return;
        root.refreshing = true;
        root.refreshProc.running = true;
    }

    function setDefaultSink(name) {
        if (!name || name.length === 0)
            return;
        Quickshell.execDetached(["pactl", "set-default-sink", name]);
        root.postActionRefreshTimer.restart();
    }

    function setDefaultSource(name) {
        if (!name || name.length === 0)
            return;
        Quickshell.execDetached(["pactl", "set-default-source", name]);
        root.postActionRefreshTimer.restart();
    }

    function setSinkVolume(pct) {
        const clamped = Math.max(0, Math.min(100, Math.round(Number(pct))));
        if (isNaN(clamped))
            return;
        if (root.defaultSinkNode && root.defaultSinkNode.audio)
            root.defaultSinkNode.audio.volume = clamped / 100.0;
        else
            Quickshell.execDetached(["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", clamped + "%"]);
    }

    function toggleSinkMute() {
        if (root.defaultSinkNode && root.defaultSinkNode.audio)
            root.defaultSinkNode.audio.muted = !root.defaultSinkNode.audio.muted;
        else
            Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"]);
    }

    function setSourceVolume(pct) {
        const clamped = Math.max(0, Math.min(100, Math.round(Number(pct))));
        if (isNaN(clamped))
            return;
        if (root.defaultSourceNode && root.defaultSourceNode.audio)
            root.defaultSourceNode.audio.volume = clamped / 100.0;
        else
            Quickshell.execDetached(["wpctl", "set-volume", "@DEFAULT_AUDIO_SOURCE@", clamped + "%"]);
    }

    function toggleSourceMute() {
        if (root.defaultSourceNode && root.defaultSourceNode.audio)
            root.defaultSourceNode.audio.muted = !root.defaultSourceNode.audio.muted;
        else
            Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle"]);
    }

    function setStreamVolume(index, pct) {
        const clamped = Math.max(0, Math.min(100, Math.round(Number(pct))));
        if (isNaN(clamped))
            return;
        const next = [];
        for (let i = 0; i < root.sinkInputs.length; i++) {
            const s = root.sinkInputs[i];
            if (s.index === index || s.id === index) {
                next.push({
                    id: s.id,
                    index: s.index,
                    name: s.name,
                    appName: s.appName,
                    mediaName: s.mediaName,
                    volume: clamped,
                    mute: s.mute,
                    muted: s.muted
                });
            } else {
                next.push(s);
            }
        }
        root.sinkInputs = next;
        Quickshell.execDetached(["pactl", "set-sink-input-volume", String(index), clamped + "%"]);
    }

    function toggleStreamMute(index) {
        const next = [];
        for (let i = 0; i < root.sinkInputs.length; i++) {
            const s = root.sinkInputs[i];
            if (s.index === index || s.id === index) {
                const nextMuted = !Boolean(s.muted);
                next.push({
                    id: s.id,
                    index: s.index,
                    name: s.name,
                    appName: s.appName,
                    mediaName: s.mediaName,
                    volume: s.volume,
                    mute: nextMuted,
                    muted: nextMuted
                });
            } else {
                next.push(s);
            }
        }
        root.sinkInputs = next;
        Quickshell.execDetached(["pactl", "set-sink-input-mute", String(index), "toggle"]);
        root.postActionRefreshTimer.restart();
    }

    function openPavucontrol() {
        Quickshell.execDetached(["pavucontrol"]);
    }

    readonly property Timer postActionRefreshTimer: Timer {
        interval: 180
        repeat: false
        onTriggered: root.refreshAll()
    }

    readonly property Process refreshProc: Process {
        command: [
            "sh",
            "-c",
            "pactl -f json list sinks 2>/dev/null || echo '[]'; " +
            "echo '---SEP---'; " +
            "pactl -f json list sources 2>/dev/null || echo '[]'; " +
            "echo '---SEP---'; " +
            "pactl -f json list sink-inputs 2>/dev/null || echo '[]'; " +
            "echo '---SEP---'; " +
            "pactl get-default-sink 2>/dev/null || true; " +
            "echo '---SEP---'; " +
            "pactl get-default-source 2>/dev/null || true"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const chunks = text.split("---SEP---");
                const defaultSink = (chunks[3] || "").trim();
                const defaultSource = (chunks[4] || "").trim();

                try {
                    const parsedSinks = JSON.parse((chunks[0] || "[]").trim());
                    const candSinks = [];
                    if (Array.isArray(parsedSinks)) {
                        for (let i = 0; i < parsedSinks.length; i++) {
                            const s = parsedSinks[i];
                            if (!s || typeof s.name !== "string" || s.name.length === 0)
                                continue;
                            const isDef = (s.name === defaultSink);
                            const unavail = root._hasOnlyUnavailablePorts(s);
                            if (!isDef && unavail)
                                continue;
                            const fmt = root._formatNodeLabel(s, false);
                            candSinks.push({
                                name: s.name,
                                label: fmt.label,
                                icon: root._getDeviceIcon(s, false),
                                isDefault: isDef,
                                available: !unavail,
                                dedupKey: fmt.dedupKey
                            });
                        }
                    }
                    root.sinks = root._deduplicateDevices(candSinks);
                } catch (e) {}

                try {
                    const parsedSources = JSON.parse((chunks[1] || "[]").trim());
                    const candSources = [];
                    if (Array.isArray(parsedSources)) {
                        for (let i = 0; i < parsedSources.length; i++) {
                            const s = parsedSources[i];
                            if (!s || typeof s.name !== "string" || s.name.length === 0)
                                continue;
                            if (root._isMonitorSource(s))
                                continue;
                            const isDef = (s.name === defaultSource);
                            const unavail = root._hasOnlyUnavailablePorts(s);
                            if (!isDef && unavail)
                                continue;
                            const fmt = root._formatNodeLabel(s, true);
                            candSources.push({
                                name: s.name,
                                label: fmt.label,
                                icon: root._getDeviceIcon(s, true),
                                isDefault: isDef,
                                available: !unavail,
                                dedupKey: fmt.dedupKey
                            });
                        }
                    }
                    root.sources = root._deduplicateDevices(candSources);
                } catch (e) {}

                try {
                    const parsedInputs = JSON.parse((chunks[2] || "[]").trim());
                    const streams = [];
                    if (Array.isArray(parsedInputs)) {
                        for (let i = 0; i < parsedInputs.length; i++) {
                            const item = parsedInputs[i];
                            if (!item || typeof item.index !== "number")
                                continue;
                            const props = item.properties || {};
                            const rawApp = (props["application.name"] || "").trim();
                            const rawMedia = (props["media.name"] || "").trim();
                            const rawNode = (props["node.name"] || "").trim();
                            const displayName = rawApp || rawMedia || rawNode || ("Stream #" + item.index);
                            const mediaName = (rawMedia.length > 0 && rawMedia.toLowerCase() !== displayName.toLowerCase()) ? rawMedia : "";
                            const isMuted = Boolean(item.mute);
                            streams.push({
                                id: item.index,
                                index: item.index,
                                name: displayName,
                                appName: displayName,
                                mediaName: mediaName,
                                volume: root._parseAvgVolumePct(item.volume),
                                mute: isMuted,
                                muted: isMuted
                            });
                        }
                    }
                    root.sinkInputs = streams;
                } catch (e) {}
            }
        }
        onExited: function(exitCode, exitStatus) {
            root.refreshing = false;
        }
    }
}
