pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import "../.."
import "../../.."
import "../components"

Flickable {
    id: pageRoot

    required property var closeWindow

    property bool hasWlCopy: false
    property bool copied: false

    // System fields
    property string osName: "Linux"
    property string osId: ""
    property string dmiVendor: ""
    property string dmiProduct: ""
    property string hostname: ""
    property string kernelRelease: ""
    property string kernelArch: ""
    property string uptimeText: ""

    // Desktop & Shell fields
    property string compositorVersion: ""
    property string shellVersion: ""
    property string qtVersion: ""

    readonly property string sessionText: {
        const desktop = (Quickshell.env("XDG_CURRENT_DESKTOP") || "").trim();
        const type = (Quickshell.env("XDG_SESSION_TYPE") || "").trim();
        if (desktop.length > 0 && type.length > 0)
            return desktop + " · " + type;
        if (desktop.length > 0)
            return desktop;
        if (type.length > 0)
            return type;
        return "Unknown";
    }

    // Hardware fields
    property string cpuText: ""
    property string memoryText: ""
    property var gpuList: []

    // Loading flags
    property int pendingReads: 0
    readonly property bool loading: pageRoot.pendingReads > 0

    readonly property string deviceModel: {
        const v = pageRoot.dmiVendor.trim();
        const p = pageRoot.dmiProduct.trim();
        if (p.length > 0 && v.length > 0) {
            if (p.toLowerCase().indexOf(v.toLowerCase()) !== -1)
                return p;
            return v + " " + p;
        }
        return p.length > 0 ? p : v;
    }

    readonly property string osEmblem: {
        const id = pageRoot.osId.toLowerCase();
        if (id === "arch" || id === "cachyos" || id === "endeavouros")
            return "󰣇";
        if (id === "nixos")
            return "";
        if (id === "fedora")
            return "";
        if (id === "ubuntu")
            return "";
        if (id === "debian")
            return "";
        if (id.indexOf("opensuse") === 0 || id === "suse")
            return "";
        if (id === "gentoo")
            return "";
        return "";
    }

    readonly property string heroSubtitle: {
        const parts = [];
        if (pageRoot.deviceModel.length > 0)
            parts.push(pageRoot.deviceModel);
        if (pageRoot.hostname.length > 0)
            parts.push(pageRoot.hostname);
        return parts.length > 0 ? parts.join(" · ") : pageRoot.sessionText;
    }

    readonly property bool isTwoCol: pageRoot.width >= 940
    readonly property int sidePad: pageRoot.width < 680 ? 16 : (pageRoot.width >= 1060 ? 32 : 24)

    contentWidth: width
    contentHeight: contentCol.implicitHeight + pageRoot.sidePad * 2
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Component.onCompleted: {
        wlCopyProbe.running = true;
        pageRoot.refreshAll();
    }

    function startProc(proc): void {
        if (proc.running)
            return;
        pageRoot.pendingReads++;
        proc.running = true;
    }

    function finishProc(): void {
        if (pageRoot.pendingReads > 0)
            pageRoot.pendingReads--;
    }

    function refreshAll(): void {
        pageRoot.startProc(osReleaseProc);
        pageRoot.startProc(dmiVendorProc);
        pageRoot.startProc(dmiProductProc);
        pageRoot.startProc(hostnameProc);
        pageRoot.startProc(unameProc);
        pageRoot.startProc(uptimeProc);
        pageRoot.startProc(hyprVersionProc);
        pageRoot.startProc(qsVersionProc);
        pageRoot.startProc(qtVersionProc);
        pageRoot.startProc(cpuinfoProc);
        pageRoot.startProc(meminfoProc);
        pageRoot.startProc(lspciProc);
    }

    function stripQuotes(val): string {
        const s = (val || "").trim();
        if (s.length >= 2 && ((s[0] === "\"" && s[s.length - 1] === "\"") || (s[0] === "'" && s[s.length - 1] === "'")))
            return s.slice(1, -1);
        return s;
    }

    function parseOsRelease(rawText): void {
        const lines = (rawText || "").split("\n");
        let pretty = "";
        let id = "";
        for (let i = 0; i < lines.length; i++) {
            const line = lines[i].trim();
            if (line.indexOf("PRETTY_NAME=") === 0)
                pretty = pageRoot.stripQuotes(line.slice(12));
            else if (line.indexOf("ID=") === 0)
                id = pageRoot.stripQuotes(line.slice(3));
        }
        if (pretty.length > 0)
            pageRoot.osName = pretty;
        pageRoot.osId = id;
    }

    function parseUname(rawText): void {
        const parts = (rawText || "").trim().split(/\s+/);
        pageRoot.kernelRelease = parts.length > 0 ? parts[0] : "";
        pageRoot.kernelArch = parts.length > 1 ? parts[1] : "";
    }

    function parseUptime(rawText): void {
        const first = (rawText || "").trim().split(/\s+/)[0];
        const totalSec = Math.floor(Number(first));
        if (isNaN(totalSec) || totalSec < 0) {
            pageRoot.uptimeText = "Unknown";
            return;
        }
        const days = Math.floor(totalSec / 86400);
        const hours = Math.floor((totalSec % 86400) / 3600);
        const mins = Math.floor((totalSec % 3600) / 60);
        const parts = [];
        if (days > 0)
            parts.push(days + "d");
        if (hours > 0 || days > 0)
            parts.push(hours + "h");
        parts.push(mins + "m");
        pageRoot.uptimeText = parts.join(" ");
    }

    function parseHyprVersion(rawText): void {
        const trimmed = (rawText || "").trim();
        if (trimmed.length === 0) {
            pageRoot.compositorVersion = "Unavailable";
            return;
        }
        try {
            const obj = JSON.parse(trimmed);
            const ver = String(obj.version || obj.tag || "").trim();
            if (ver.length > 0) {
                pageRoot.compositorVersion = "Hyprland " + ver.replace(/^v/, "");
                return;
            }
        } catch (e) {
            // Fall back to plain-text parsing
        }
        const firstLine = trimmed.split("\n")[0].trim();
        pageRoot.compositorVersion = firstLine.length > 0 ? firstLine : "Unavailable";
    }

    function parseQuickshellVersion(rawText): void {
        const line = (rawText || "").trim().split("\n")[0].trim();
        if (line.length === 0) {
            pageRoot.shellVersion = "Unavailable";
            return;
        }
        const parenIdx = line.indexOf("(");
        pageRoot.shellVersion = parenIdx > 0 ? line.slice(0, parenIdx).trim() : line;
    }

    function parseCpuInfo(rawText): void {
        const lines = (rawText || "").split("\n");
        let model = "";
        let threads = 0;
        for (let i = 0; i < lines.length; i++) {
            const line = lines[i];
            if (/^processor\s*:/.test(line)) {
                threads++;
            } else if (model.length === 0 && /^(model name|Hardware)\s*:/.test(line)) {
                const idx = line.indexOf(":");
                if (idx !== -1)
                    model = line.slice(idx + 1).trim().replace(/\s+/g, " ");
            }
        }
        if (model.length > 0 && threads > 0)
            pageRoot.cpuText = model + " (" + threads + " threads)";
        else if (model.length > 0)
            pageRoot.cpuText = model;
        else if (threads > 0)
            pageRoot.cpuText = threads + " logical CPUs";
        else
            pageRoot.cpuText = "Unknown";
    }

    function parseMemInfo(rawText): void {
        const lines = (rawText || "").split("\n");
        let totalKb = 0;
        let availKb = -1;
        let freeKb = 0;
        for (let i = 0; i < lines.length; i++) {
            const m = lines[i].match(/^(\w+):\s+(\d+)/);
            if (!m)
                continue;
            const key = m[1];
            const val = Number(m[2]);
            if (key === "MemTotal")
                totalKb = val;
            else if (key === "MemAvailable")
                availKb = val;
            else if (key === "MemFree")
                freeKb = val;
        }
        if (totalKb <= 0) {
            pageRoot.memoryText = "Unknown";
            return;
        }
        const effectiveAvail = availKb >= 0 ? availKb : freeKb;
        const usedKb = Math.max(0, totalKb - effectiveAvail);
        const totalGiB = (totalKb / 1048576.0).toFixed(1);
        const usedGiB = (usedKb / 1048576.0).toFixed(1);
        pageRoot.memoryText = totalGiB + " GiB (" + usedGiB + " / " + totalGiB + " GiB used)";
    }

    function shortenVendor(vendor): string {
        const v = (vendor || "").trim();
        return v
            .replace(/\s+Corporation$/i, "")
            .replace(/\s+Inc\.?$/i, "")
            .replace(/\s+Ltd\.?$/i, "")
            .replace(/\s+Co\.,?\s*Ltd\.?$/i, "")
            .trim();
    }

    function parseLspci(rawText): void {
        const lines = (rawText || "").split("\n");
        const gpus = [];
        for (let i = 0; i < lines.length; i++) {
            const line = lines[i].trim();
            if (line.length === 0)
                continue;

            const slotMatch = line.match(/^(\S+)/);
            const slot = slotMatch ? slotMatch[1] : "";

            const quoted = [];
            const re = /"([^"]*)"/g;
            let m = re.exec(line);
            while (m !== null) {
                quoted.push(m[1]);
                m = re.exec(line);
            }
            if (quoted.length < 3)
                continue;

            const devClass = quoted[0];
            if (!/^(VGA|3D|Display)/i.test(devClass))
                continue;

            const vendorShort = pageRoot.shortenVendor(quoted[1]);
            const devName = quoted[2].trim();
            let title = devName;
            if (vendorShort.length > 0 && devName.toLowerCase().indexOf(vendorShort.toLowerCase()) === -1)
                title = vendorShort + " " + devName;

            gpus.push({
                title: title.length > 0 ? title : "Graphics Controller",
                subtitle: devClass + (slot.length > 0 ? (" · PCI " + slot) : "")
            });
        }
        pageRoot.gpuList = gpus;
    }

    function buildSummaryText(): string {
        const lines = [];
        lines.push("OS: " + pageRoot.osName);
        if (pageRoot.deviceModel.length > 0)
            lines.push("Device: " + pageRoot.deviceModel);
        if (pageRoot.hostname.length > 0)
            lines.push("Hostname: " + pageRoot.hostname);
        if (pageRoot.kernelRelease.length > 0)
            lines.push("Kernel: " + pageRoot.kernelRelease + (pageRoot.kernelArch.length > 0 ? (" (" + pageRoot.kernelArch + ")") : ""));
        if (pageRoot.uptimeText.length > 0)
            lines.push("Uptime: " + pageRoot.uptimeText);
        if (pageRoot.compositorVersion.length > 0)
            lines.push("Compositor: " + pageRoot.compositorVersion);
        if (pageRoot.shellVersion.length > 0)
            lines.push("Shell: " + pageRoot.shellVersion);
        if (pageRoot.qtVersion.length > 0)
            lines.push("Qt: " + pageRoot.qtVersion);
        lines.push("Session: " + pageRoot.sessionText);
        if (pageRoot.cpuText.length > 0)
            lines.push("CPU: " + pageRoot.cpuText);
        if (pageRoot.memoryText.length > 0)
            lines.push("Memory: " + pageRoot.memoryText);
        for (let i = 0; i < pageRoot.gpuList.length; i++)
            lines.push("GPU " + (i + 1) + ": " + pageRoot.gpuList[i].title);
        return lines.join("\n") + "\n";
    }

    function copySystemInfo(): void {
        if (!pageRoot.hasWlCopy)
            return;
        Quickshell.execDetached(["wl-copy", "--", pageRoot.buildSummaryText()]);
        pageRoot.copied = true;
        copiedResetTimer.restart();
    }

    Timer {
        id: copiedResetTimer
        interval: 2000
        repeat: false
        onTriggered: pageRoot.copied = false
    }

    // One-shot capability probe
    Process {
        id: wlCopyProbe
        command: ["wl-copy", "--version"]
        onExited: function(exitCode) {
            pageRoot.hasWlCopy = (exitCode === 0);
        }
    }

    // On-demand D3cold-safe info readers (direct argv, no sh -c)
    Process {
        id: osReleaseProc
        command: ["cat", "/etc/os-release"]
        stdout: StdioCollector {
            id: osReleaseOut
            onStreamFinished: pageRoot.parseOsRelease(osReleaseOut.text)
        }
        onExited: pageRoot.finishProc()
    }

    Process {
        id: dmiVendorProc
        command: ["cat", "/sys/devices/virtual/dmi/id/sys_vendor"]
        stdout: StdioCollector {
            id: dmiVendorOut
            onStreamFinished: pageRoot.dmiVendor = (dmiVendorOut.text || "").trim()
        }
        onExited: pageRoot.finishProc()
    }

    Process {
        id: dmiProductProc
        command: ["cat", "/sys/devices/virtual/dmi/id/product_name"]
        stdout: StdioCollector {
            id: dmiProductOut
            onStreamFinished: pageRoot.dmiProduct = (dmiProductOut.text || "").trim()
        }
        onExited: pageRoot.finishProc()
    }

    Process {
        id: hostnameProc
        command: ["cat", "/proc/sys/kernel/hostname"]
        stdout: StdioCollector {
            id: hostnameOut
            onStreamFinished: pageRoot.hostname = (hostnameOut.text || "").trim()
        }
        onExited: pageRoot.finishProc()
    }

    Process {
        id: unameProc
        command: ["uname", "-rm"]
        stdout: StdioCollector {
            id: unameOut
            onStreamFinished: pageRoot.parseUname(unameOut.text)
        }
        onExited: pageRoot.finishProc()
    }

    Process {
        id: uptimeProc
        command: ["cat", "/proc/uptime"]
        stdout: StdioCollector {
            id: uptimeOut
            onStreamFinished: pageRoot.parseUptime(uptimeOut.text)
        }
        onExited: pageRoot.finishProc()
    }

    Process {
        id: hyprVersionProc
        command: ["hyprctl", "version", "-j"]
        stdout: StdioCollector {
            id: hyprVersionOut
            onStreamFinished: pageRoot.parseHyprVersion(hyprVersionOut.text)
        }
        onExited: pageRoot.finishProc()
    }

    Process {
        id: qsVersionProc
        command: ["quickshell", "--version"]
        stdout: StdioCollector {
            id: qsVersionOut
            onStreamFinished: pageRoot.parseQuickshellVersion(qsVersionOut.text)
        }
        onExited: pageRoot.finishProc()
    }

    Process {
        id: qtVersionProc
        command: ["qmake6", "-query", "QT_VERSION"]
        stdout: StdioCollector {
            id: qtVersionOut
            onStreamFinished: {
                const v = (qtVersionOut.text || "").trim();
                pageRoot.qtVersion = v.length > 0 ? ("Qt " + v) : "Unavailable";
            }
        }
        onExited: pageRoot.finishProc()
    }

    Process {
        id: cpuinfoProc
        command: ["cat", "/proc/cpuinfo"]
        stdout: StdioCollector {
            id: cpuinfoOut
            onStreamFinished: pageRoot.parseCpuInfo(cpuinfoOut.text)
        }
        onExited: pageRoot.finishProc()
    }

    Process {
        id: meminfoProc
        command: ["cat", "/proc/meminfo"]
        stdout: StdioCollector {
            id: meminfoOut
            onStreamFinished: pageRoot.parseMemInfo(meminfoOut.text)
        }
        onExited: pageRoot.finishProc()
    }

    Process {
        id: lspciProc
        command: ["lspci", "-mm"]
        stdout: StdioCollector {
            id: lspciOut
            onStreamFinished: pageRoot.parseLspci(lspciOut.text)
        }
        onExited: pageRoot.finishProc()
    }

    ColumnLayout {
        id: contentCol
        width: Math.min(pageRoot.width - pageRoot.sidePad * 2, pageRoot.isTwoCol ? 1160 : 720)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: pageRoot.sidePad
        spacing: 20

        // ---------------------------------------------------------------------
        // Top Hero / Identity Card
        // ---------------------------------------------------------------------
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: heroRow.implicitHeight + 36
            radius: Theme.radiusLg
            color: Theme.surfaceTranslucent
            border.width: 0
            border.color: Theme.glassBorder

            RowLayout {
                id: heroRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 20
                anchors.rightMargin: 20
                spacing: 16

                Rectangle {
                    implicitWidth: 52
                    implicitHeight: 52
                    radius: Theme.radiusMd
                    color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)
                    border.width: 0
                    border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45)

                    Text {
                        anchors.centerIn: parent
                        text: pageRoot.osEmblem
                        font.family: Theme.fontFamily
                        font.pixelSize: 24
                        color: Theme.accent
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3

                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: pageRoot.osName
                        font.family: Theme.fontFamilySans
                        font.pixelSize: 17
                        font.weight: Font.DemiBold
                        color: Theme.text
                    }

                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: pageRoot.heroSubtitle
                        font.family: Theme.fontFamilySans
                        font.pixelSize: Theme.fontSizeMd
                        color: Theme.subtext0
                    }
                }

                // Copy System Info button
                Rectangle {
                    visible: pageRoot.hasWlCopy
                    implicitWidth: copyLbl.implicitWidth + 20
                    implicitHeight: 32
                    radius: 8
                    scale: copyMouse.pressed ? Theme.pressScale : 1.0
                    color: pageRoot.copied
                        ? Qt.rgba(Theme.green.r, Theme.green.g, Theme.green.b, 0.18)
                        : (copyMouse.containsMouse
                            ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.72)
                            : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.50))
                    border.width: 0
                    border.color: pageRoot.copied
                        ? Theme.green
                        : (copyMouse.containsMouse ? Theme.accent : Theme.glassBorder)

                    Behavior on scale { Anim { kind: "spatialFast" } }
                    Behavior on color { CAnim { kind: "effectsFast" } }
                    Behavior on border.color { CAnim { kind: "effectsFast" } }

                    Text {
                        id: copyLbl
                        anchors.centerIn: parent
                        text: pageRoot.copied ? "󰄬 Copied" : "󰆏 Copy System Info"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: Font.Medium
                        color: pageRoot.copied ? Theme.green : Theme.text
                    }

                    MouseArea {
                        id: copyMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: pageRoot.copySystemInfo()
                    }
                }

                // Refresh button
                Rectangle {
                    implicitWidth: refreshLbl.implicitWidth + 18
                    implicitHeight: 32
                    radius: 8
                    opacity: pageRoot.loading ? 0.6 : 1.0
                    scale: refreshMouse.pressed ? Theme.pressScale : 1.0
                    color: refreshMouse.containsMouse
                        ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.72)
                        : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.50)
                    border.width: 0
                    border.color: refreshMouse.containsMouse ? Theme.accent : Theme.glassBorder

                    Behavior on scale { Anim { kind: "spatialFast" } }
                    Behavior on color { CAnim { kind: "effectsFast" } }
                    Behavior on border.color { CAnim { kind: "effectsFast" } }

                    Text {
                        id: refreshLbl
                        anchors.centerIn: parent
                        text: "󰑐 Refresh"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeXs
                        color: refreshMouse.containsMouse ? Theme.text : Theme.subtext1
                    }

                    MouseArea {
                        id: refreshMouse
                        anchors.fill: parent
                        enabled: !pageRoot.loading
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: pageRoot.refreshAll()
                    }
                }
            }
        }

        GridLayout {
            Layout.fillWidth: true
            columns: pageRoot.isTwoCol ? 2 : 1
            columnSpacing: 24
            rowSpacing: 20

            // Left Column: System, Desktop & Shell
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

        // ---------------------------------------------------------------------
        // 1. System
        // ---------------------------------------------------------------------
        PrefGroup {
            title: "System"
            description: "Operating system, host identity, and kernel runtime."

            PrefRow {
                title: "Operating System"
                subtitle: pageRoot.osName
            }

            PrefRow {
                visible: pageRoot.deviceModel.length > 0
                showDivider: true
                title: "Device Model"
                subtitle: pageRoot.deviceModel
            }

            PrefRow {
                showDivider: true
                title: "Hostname"
                subtitle: pageRoot.hostname.length > 0 ? pageRoot.hostname : "Unknown"
            }

            PrefRow {
                showDivider: true
                title: "Kernel"
                subtitle: pageRoot.kernelRelease.length > 0
                    ? (pageRoot.kernelRelease + (pageRoot.kernelArch.length > 0 ? (" · " + pageRoot.kernelArch) : ""))
                    : "Unknown"
            }

            PrefRow {
                showDivider: true
                title: "Uptime"
                subtitle: pageRoot.uptimeText.length > 0 ? pageRoot.uptimeText : "Unknown"
            }
        }

        // ---------------------------------------------------------------------
        // 2. Desktop & Shell
        // ---------------------------------------------------------------------
        PrefGroup {
            title: "Desktop & Shell"
            description: "Wayland compositor, desktop shell, and toolkit runtime."

            PrefRow {
                title: "Compositor"
                subtitle: pageRoot.compositorVersion.length > 0 ? pageRoot.compositorVersion : "Unknown"
            }

            PrefRow {
                showDivider: true
                title: "Desktop Shell"
                subtitle: pageRoot.shellVersion.length > 0 ? pageRoot.shellVersion : "Unknown"
            }

            PrefRow {
                showDivider: true
                title: "Qt Runtime"
                subtitle: pageRoot.qtVersion.length > 0 ? pageRoot.qtVersion : "Unknown"
            }

            PrefRow {
                showDivider: true
                title: "Session"
                subtitle: pageRoot.sessionText
            }
        }
            } // end Left Column

            // Right Column: Hardware
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

        // ---------------------------------------------------------------------
        // 3. Hardware (D3cold-Safe PCI / Procfs Read)
        // ---------------------------------------------------------------------
        PrefGroup {
            title: "Hardware"
            description: "Processor, memory, and PCI display adapters."

            PrefRow {
                icon: "󰻠"
                title: "Processor"
                subtitle: pageRoot.cpuText.length > 0 ? pageRoot.cpuText : "Unknown"
            }

            PrefRow {
                showDivider: true
                icon: "󰍛"
                title: "Memory"
                subtitle: pageRoot.memoryText.length > 0 ? pageRoot.memoryText : "Unknown"
            }

            Repeater {
                model: pageRoot.gpuList

                delegate: PrefRow {
                    id: gpuRow
                    required property var modelData
                    required property int index

                    showDivider: true
                    icon: "󰢮"
                    title: pageRoot.gpuList.length > 1 ? ("Graphics " + (gpuRow.index + 1)) : "Graphics"
                    subtitle: gpuRow.modelData.title + " · " + gpuRow.modelData.subtitle
                }
            }

            PrefRow {
                visible: !pageRoot.loading && pageRoot.gpuList.length === 0
                showDivider: true
                icon: "󰢮"
                title: "Graphics"
                subtitle: "No PCI display controllers detected"
            }
        }
            } // end Right Column
        } // end Adaptive GridLayout
    }
}
