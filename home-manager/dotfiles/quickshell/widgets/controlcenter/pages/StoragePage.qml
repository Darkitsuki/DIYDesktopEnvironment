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

    // 2-level navigation properties (wired dynamically by ControlCenterWindow)
    property string activeSubPage: ""
    property var activeSubPageContext: ({})
    property var openSubPage: null
    property var closeSubPage: null

    property bool loading: false
    property string loadError: ""
    property string actionError: ""
    property string busyDevice: ""
    property string busyAction: ""

    property bool hasUdisksctl: false
    property bool hasXdgOpen: false

    property var mountedVolumes: []
    property var externalDrives: []
    property var physicalDisks: []

    // Quick Cleanup (Storage Sense — strictly on-demand, zero background polling)
    property bool cleanupScanning: false
    property bool cleanupScannedOnce: false
    property real lastCleanupBytes: 0
    property string lastJournalSize: ""
    property string armedCleanupId: ""
    property string busyCleanupId: ""
    property string _activeCleanupId: ""
    property bool hasPaccache: false
    property bool hasPkexec: false
    property bool hasJournalctl: false
    property var cleanupItems: []

    // Hoisted Process + StdioCollector sync state for cleanup scan/exec
    property string _cleanupScanBuf: ""
    property bool _cleanupScanStreamDone: false
    property bool _cleanupScanExited: false
    property string _cleanupExecErrBuf: ""
    property bool _cleanupExecStreamDone: false
    property bool _cleanupExecExited: false
    property int _cleanupExecExitCode: -1

    readonly property bool isTwoCol: pageRoot.width >= 940
    readonly property int sidePad: pageRoot.width < 680 ? 16 : (pageRoot.width >= 1060 ? 32 : 24)

    contentWidth: width
    contentHeight: contentCol.implicitHeight + pageRoot.sidePad * 2
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Component.onCompleted: {
        udisksProbe.running = true;
        xdgOpenProbe.running = true;
        pageRoot.refreshStorage();
    }

    onActiveSubPageChanged: {
        if (pageRoot.activeSubPage !== "storage-cleanup")
            pageRoot.cancelCleanup();
    }

    function openCleanupSubPage(): void {
        if (typeof pageRoot.openSubPage === "function")
            pageRoot.openSubPage("storage-cleanup", "Storage Cleanup", {});
    }

    function cleanupSummarySubtitle(): string {
        if (pageRoot.cleanupScanning)
            return "Scanning caches and logs...";
        if (!pageRoot.cleanupScannedOnce)
            return "Scan & clean caches on demand";
        const base = "Last scan: " + pageRoot.formatBytes(pageRoot.lastCleanupBytes) + " in caches";
        return pageRoot.lastJournalSize.length > 0
            ? (base + " · Journal " + pageRoot.lastJournalSize)
            : base;
    }

    function refreshStorage(): void {
        if (lsblkProc.running)
            return;
        pageRoot.loading = true;
        pageRoot.loadError = "";
        lsblkProc.running = true;
    }

    function formatBytes(rawBytes): string {
        const bytes = Number(rawBytes);
        if (isNaN(bytes) || bytes < 0)
            return "0 B";
        const units = ["B", "KiB", "MiB", "GiB", "TiB", "PiB"];
        let value = bytes;
        let idx = 0;
        while (value >= 1024 && idx < units.length - 1) {
            value /= 1024;
            idx++;
        }
        return (idx === 0 ? String(Math.round(value)) : value.toFixed(value >= 100 ? 0 : 1)) + " " + units[idx];
    }

    function isSystemMount(mp): bool {
        const p = (mp || "").trim();
        if (p.length === 0)
            return false;
        if (p === "/" || p === "/home" || p === "/boot" || p === "/boot/efi"
            || p === "/var" || p === "/usr" || p === "/nix" || p === "[SWAP]") {
            return true;
        }
        return p.indexOf("/usr/") === 0 || p.indexOf("/nix/") === 0;
    }

    function mountDisplayName(label, mountpoint, kname): string {
        const lbl = (label || "").trim();
        if (lbl.length > 0)
            return lbl;
        const mp = (mountpoint || "").trim();
        if (mp === "/")
            return "Root (/)";
        if (mp === "/home")
            return "Home (/home)";
        if (mp === "/boot")
            return "Boot (/boot)";
        if (mp === "/boot/efi")
            return "Boot EFI (/boot/efi)";
        if (mp.length > 0) {
            const parts = mp.split("/").filter(function(seg) { return seg.length > 0; });
            if (parts.length > 0)
                return parts[parts.length - 1];
        }
        return kname || "Volume";
    }

    function formatTransport(tran): string {
        const t = (tran || "").trim().toLowerCase();
        if (t === "nvme")
            return "NVMe";
        if (t === "sata")
            return "SATA";
        if (t === "usb")
            return "USB";
        if (t === "mmc")
            return "MMC";
        if (t === "scsi")
            return "SCSI";
        if (t === "sas")
            return "SAS";
        if (t === "virtio")
            return "VirtIO";
        return t.length > 0 ? t.toUpperCase() : "Disk";
    }

    function isUnmountableContainer(fstype): bool {
        const f = (fstype || "").trim().toLowerCase();
        return f.length === 0
            || f === "swap"
            || f === "crypto_luks"
            || f === "bitlocker"
            || f === "lvm2_member"
            || f === "linux_raid_member";
    }

    function extractPrimaryMount(node): string {
        const list = Array.isArray(node.mountpoints) ? node.mountpoints : [];
        for (let i = 0; i < list.length; i++) {
            const mp = (list[i] || "").trim();
            if (mp.length > 0 && mp !== "[SWAP]")
                return mp;
        }
        const single = (node.mountpoint || "").trim();
        return (single.length > 0 && single !== "[SWAP]") ? single : "";
    }

    function hasAnySystemMount(node): bool {
        if (pageRoot.isSystemMount(node.mountpoint))
            return true;
        const list = Array.isArray(node.mountpoints) ? node.mountpoints : [];
        for (let i = 0; i < list.length; i++) {
            if (pageRoot.isSystemMount(list[i]))
                return true;
        }
        return false;
    }

    function parseUsagePercent(node): int {
        const rawPct = node["fsuse%"];
        if (rawPct !== null && rawPct !== undefined) {
            const parsed = parseInt(String(rawPct).replace("%", "").trim(), 10);
            if (!isNaN(parsed))
                return Math.max(0, Math.min(100, parsed));
        }
        const used = Number(node.fsused);
        const total = Number(node.size);
        if (!isNaN(used) && !isNaN(total) && total > 0 && used >= 0)
            return Math.max(0, Math.min(100, Math.round((used / total) * 100)));
        return -1;
    }

    function collectPartitions(node, parentDisk, outList): void {
        const children = Array.isArray(node.children) ? node.children : [];
        if (children.length === 0) {
            // Whole-disk filesystem (e.g., superfloppy USB)
            const fstype = (node.fstype || "").trim();
            if (fstype.length > 0) {
                outList.push({ node: node, parentDisk: parentDisk });
            }
            return;
        }
        for (let i = 0; i < children.length; i++) {
            const child = children[i];
            if (!child)
                continue;
            const childType = String(child.type || "").toLowerCase();
            if (childType === "part" || childType === "crypt" || childType === "lvm") {
                outList.push({ node: child, parentDisk: parentDisk });
            }
            if (Array.isArray(child.children) && child.children.length > 0)
                pageRoot.collectPartitions(child, parentDisk, outList);
        }
    }

    function parseLsblkJson(rawText): void {
        const trimmed = (rawText || "").trim();
        if (trimmed.length === 0) {
            pageRoot.mountedVolumes = [];
            pageRoot.externalDrives = [];
            pageRoot.physicalDisks = [];
            pageRoot.loadError = "No block device data returned by lsblk.";
            return;
        }

        try {
            const data = JSON.parse(trimmed);
            const devices = Array.isArray(data.blockdevices) ? data.blockdevices : [];

            const disks = [];
            const mounted = [];
            const external = [];
            const seenKnames = {};

            for (let i = 0; i < devices.length; i++) {
                const dev = devices[i];
                if (!dev)
                    continue;

                const kname = String(dev.kname || dev.name || "").trim();
                const type = String(dev.type || "").toLowerCase();
                if (kname.length === 0 || type === "loop" || kname.indexOf("loop") === 0 || kname.indexOf("zram") === 0)
                    continue;

                const tran = String(dev.tran || "").trim().toLowerCase();
                const isRm = Boolean(dev.rm);
                const isHotplug = Boolean(dev.hotplug);
                const isExternalDisk = isRm || isHotplug || tran === "usb" || tran === "mmc";
                const isEjectableDisk = isRm || tran === "usb";

                const parts = [];
                pageRoot.collectPartitions(dev, dev, parts);

                let diskHasMountedChild = false;
                let diskHasSystemMount = pageRoot.hasAnySystemMount(dev);
                for (let p = 0; p < parts.length; p++) {
                    const pn = parts[p].node;
                    if (pageRoot.extractPrimaryMount(pn).length > 0)
                        diskHasMountedChild = true;
                    if (pageRoot.hasAnySystemMount(pn))
                        diskHasSystemMount = true;
                }

                if (type === "disk") {
                    const modelRaw = String(dev.model || "").trim();
                    const vendorRaw = String(dev.vendor || "").trim();
                    const tranLabel = pageRoot.formatTransport(tran);
                    const diskTitle = modelRaw.length > 0
                        ? modelRaw
                        : (vendorRaw.length > 0 ? (vendorRaw + " (" + kname + ")") : (tranLabel + " Disk (" + kname + ")"));

                    disks.push({
                        kname: kname,
                        title: diskTitle,
                        subtitle: "/dev/" + kname + " · " + parts.length + (parts.length === 1 ? " partition" : " partitions"),
                        transport: tranLabel,
                        sizeText: pageRoot.formatBytes(dev.size),
                        isExternal: isExternalDisk
                    });
                }

                for (let p = 0; p < parts.length; p++) {
                    const pn = parts[p].node;
                    const pkname = String(pn.kname || pn.name || "").trim();
                    if (pkname.length === 0 || seenKnames[pkname])
                        continue;

                    const fstype = String(pn.fstype || "").trim();
                    if (fstype.toLowerCase() === "swap")
                        continue;

                    const mountpoint = pageRoot.extractPrimaryMount(pn);
                    const isMounted = mountpoint.length > 0;
                    const isSysMount = pageRoot.hasAnySystemMount(pn);
                    const pTran = String(pn.tran || tran || "").trim().toLowerCase();
                    const pExternal = isExternalDisk || Boolean(pn.rm) || Boolean(pn.hotplug) || pTran === "usb" || pTran === "mmc";
                    const pEjectable = isEjectableDisk || Boolean(pn.rm) || pTran === "usb";

                    const usagePct = isMounted ? pageRoot.parseUsagePercent(pn) : -1;
                    const totalText = pageRoot.formatBytes(pn.size);
                    const usedText = (pn.fsused !== null && pn.fsused !== undefined)
                        ? pageRoot.formatBytes(pn.fsused)
                        : "";

                    const title = pageRoot.mountDisplayName(pn.label, mountpoint, pkname);

                    if (isMounted && !pExternal) {
                        seenKnames[pkname] = true;
                        const subParts = [mountpoint];
                        if (fstype.length > 0)
                            subParts.push(fstype);
                        subParts.push("/dev/" + pkname);
                        if (usedText.length > 0)
                            subParts.push(usedText + " / " + totalText);
                        else
                            subParts.push(totalText);

                        mounted.push({
                            kname: pkname,
                            devicePath: "/dev/" + pkname,
                            title: title,
                            subtitle: subParts.join(" · "),
                            mountpoint: mountpoint,
                            usagePct: usagePct,
                            isSystem: isSysMount
                        });
                    } else if (pExternal && (isMounted || !pageRoot.isUnmountableContainer(fstype))) {
                        seenKnames[pkname] = true;
                        const extParts = [];
                        if (isMounted) {
                            extParts.push(mountpoint);
                            if (fstype.length > 0)
                                extParts.push(fstype);
                            extParts.push("/dev/" + pkname);
                            if (usedText.length > 0)
                                extParts.push(usedText + " / " + totalText);
                            else
                                extParts.push(totalText);
                        } else {
                            extParts.push(fstype);
                            extParts.push(totalText);
                            extParts.push("/dev/" + pkname);
                            extParts.push("Unmounted");
                        }

                        external.push({
                            kname: pkname,
                            devicePath: "/dev/" + pkname,
                            parentDiskPath: "/dev/" + kname,
                            title: title,
                            subtitle: extParts.join(" · "),
                            mountpoint: mountpoint,
                            isMounted: isMounted,
                            usagePct: usagePct,
                            canUnmount: isMounted && !isSysMount,
                            canEject: pEjectable && !diskHasMountedChild && !diskHasSystemMount
                        });
                    } else if (!isMounted && !isSysMount && !pageRoot.isUnmountableContainer(fstype)) {
                        seenKnames[pkname] = true;
                        external.push({
                            kname: pkname,
                            devicePath: "/dev/" + pkname,
                            parentDiskPath: "/dev/" + kname,
                            title: title,
                            subtitle: fstype + " · " + totalText + " · /dev/" + pkname + " · Unmounted",
                            mountpoint: "",
                            isMounted: false,
                            usagePct: -1,
                            canUnmount: false,
                            canEject: false
                        });
                    }
                }
            }

            pageRoot.mountedVolumes = mounted;
            pageRoot.externalDrives = external;
            pageRoot.physicalDisks = disks;
            pageRoot.loadError = "";
        } catch (e) {
            pageRoot.mountedVolumes = [];
            pageRoot.externalDrives = [];
            pageRoot.physicalDisks = [];
            pageRoot.loadError = "Failed to parse lsblk storage layout.";
        }
    }

    function openMountpoint(mountpoint): void {
        const mp = (mountpoint || "").trim();
        if (mp.length === 0 || !pageRoot.hasXdgOpen)
            return;
        Quickshell.execDetached(["xdg-open", mp]);
    }

    function runUdisksAction(action, devicePath, displayKey): void {
        if (!pageRoot.hasUdisksctl || actionProc.running)
            return;
        if (action !== "mount" && action !== "unmount" && action !== "power-off")
            return;

        pageRoot.actionError = "";
        pageRoot.busyDevice = displayKey;
        pageRoot.busyAction = action;
        actionProc.targetAction = action;
        actionProc.targetDevice = devicePath;
        actionProc.command = ["udisksctl", action, "-b", devicePath];
        actionProc.running = true;
    }

    function scanCleanup(): void {
        if (cleanupScanProc.running)
            return;
        pageRoot.cleanupScanning = true;
        pageRoot._cleanupScanBuf = "";
        pageRoot._cleanupScanStreamDone = false;
        pageRoot._cleanupScanExited = false;
        cleanupScanProc.running = true;
    }

    function _maybeFinishCleanupScan(): void {
        if (!pageRoot._cleanupScanStreamDone || !pageRoot._cleanupScanExited)
            return;
        const buf = pageRoot._cleanupScanBuf;
        pageRoot._cleanupScanBuf = "";
        pageRoot._cleanupScanStreamDone = false;
        pageRoot._cleanupScanExited = false;
        pageRoot.cleanupScanning = false;
        pageRoot.parseCleanupScan(buf);
        pageRoot.cleanupScannedOnce = true;
    }

    function armCleanup(itemId): void {
        pageRoot.armedCleanupId = itemId;
        cleanupConfirmTimer.restart();
    }

    function cancelCleanup(): void {
        pageRoot.armedCleanupId = "";
        cleanupConfirmTimer.stop();
    }

    function parseCleanupScan(rawText): void {
        const lines = (rawText || "").split("\n");
        let hasPac = false;
        let hasPk = false;
        let hasJ = false;
        let thumbBytes = 0;
        let trashBytes = 0;
        let yayExists = false;
        let yayBytes = 0;
        let paruExists = false;
        let paruBytes = 0;
        let pacmanExists = false;
        let pacmanBytes = 0;
        let journalRaw = "";

        for (let i = 0; i < lines.length; i++) {
            const line = lines[i].trim();
            if (line.indexOf("HAS_PACCACHE=") === 0)
                hasPac = (line.slice(13) === "1");
            else if (line.indexOf("HAS_PKEXEC=") === 0)
                hasPk = (line.slice(11) === "1");
            else if (line.indexOf("HAS_JOURNALCTL=") === 0)
                hasJ = (line.slice(15) === "1");
            else if (line.indexOf("THUMB=") === 0)
                thumbBytes = Math.max(0, parseInt(line.slice(6), 10) || 0);
            else if (line.indexOf("TRASH=") === 0)
                trashBytes = Math.max(0, parseInt(line.slice(6), 10) || 0);
            else if (line.indexOf("YAY=") === 0) {
                const yp = line.slice(4).split(":");
                yayExists = (yp[0] === "1");
                yayBytes = Math.max(0, parseInt(yp[1] || "0", 10) || 0);
            } else if (line.indexOf("PARU=") === 0) {
                const pp = line.slice(5).split(":");
                paruExists = (pp[0] === "1");
                paruBytes = Math.max(0, parseInt(pp[1] || "0", 10) || 0);
            } else if (line.indexOf("PACMAN=") === 0) {
                const mp = line.slice(7).split(":");
                pacmanExists = (mp[0] === "1");
                pacmanBytes = Math.max(0, parseInt(mp[1] || "0", 10) || 0);
            } else if (line.indexOf("JOURNAL=") === 0) {
                journalRaw = line.slice(8).trim();
            }
        }

        pageRoot.hasPaccache = hasPac;
        pageRoot.hasPkexec = hasPk;
        pageRoot.hasJournalctl = hasJ;
        pageRoot.lastCleanupBytes = thumbBytes + trashBytes + yayBytes + paruBytes + pacmanBytes;

        let journalSizeStr = "";
        const items = [];
        items.push({
            id: "thumbnails",
            icon: "󰋩",
            title: "Thumbnails",
            subtitle: "Cached image and file manager previews",
            sizeText: pageRoot.formatBytes(thumbBytes),
            canClean: thumbBytes > 0,
            actionLabel: "Clean",
            readOnly: false
        });
        items.push({
            id: "trash",
            icon: "󰩺",
            title: "Trash",
            subtitle: "Deleted files in user Trash",
            sizeText: pageRoot.formatBytes(trashBytes),
            canClean: trashBytes > 0,
            actionLabel: "Clean",
            readOnly: false
        });
        if (yayExists) {
            items.push({
                id: "yay",
                icon: "󰏗",
                title: "AUR Cache (yay)",
                subtitle: "Cached AUR sources and build artifacts",
                sizeText: pageRoot.formatBytes(yayBytes),
                canClean: yayBytes > 0,
                actionLabel: "Clean",
                readOnly: false
            });
        }
        if (paruExists) {
            items.push({
                id: "paru",
                icon: "󰏗",
                title: "AUR Cache (paru)",
                subtitle: "Cached AUR sources and build artifacts",
                sizeText: pageRoot.formatBytes(paruBytes),
                canClean: paruBytes > 0,
                actionLabel: "Clean",
                readOnly: false
            });
        }
        if (pacmanExists) {
            const canPac = hasPac && hasPk;
            items.push({
                id: "pacman",
                icon: "󰏖",
                title: "Pacman Cache",
                subtitle: canPac
                    ? "Keep 2 latest package versions (paccache)"
                    : "Package cache (read-only; paccache/pkexec required)",
                sizeText: pageRoot.formatBytes(pacmanBytes),
                canClean: canPac && pacmanBytes > 0,
                actionLabel: "Keep 2",
                readOnly: !canPac
            });
        }
        if (hasJ) {
            const jMatch = journalRaw.match(/take up\s+([0-9.]+\s*[KMGTP]?i?B?)/i);
            const jSize = (jMatch && jMatch[1]) ? jMatch[1].trim() : "Unknown";
            journalSizeStr = (jMatch && jMatch[1]) ? jMatch[1].trim() : "";
            items.push({
                id: "journal",
                icon: "󱂅",
                title: "Systemd Journal",
                subtitle: hasPk
                    ? "Vacuum logs down to 200M (pkexec)"
                    : "System logs (read-only; pkexec required)",
                sizeText: jSize,
                canClean: hasPk,
                actionLabel: "Vacuum 200M",
                readOnly: !hasPk
            });
        }

        pageRoot.lastJournalSize = journalSizeStr;
        pageRoot.cleanupItems = items;
    }

    function executeCleanup(itemId): void {
        if (cleanupExecProc.running)
            return;
        pageRoot.armedCleanupId = "";
        cleanupConfirmTimer.stop();
        pageRoot.actionError = "";

        let cmd = null;
        if (itemId === "thumbnails") {
            cmd = [
                "sh", "-c",
                "d=\"${XDG_CACHE_HOME:-$HOME/.cache}/thumbnails\"; " +
                "[ -d \"$d\" ] && find \"$d\" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +"
            ];
        } else if (itemId === "trash") {
            cmd = [
                "sh", "-c",
                "base=\"${XDG_DATA_HOME:-$HOME/.local/share}/Trash\"; " +
                "for sub in files info; do [ -d \"$base/$sub\" ] && find \"$base/$sub\" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +; done"
            ];
        } else if (itemId === "yay") {
            cmd = [
                "sh", "-c",
                "d=\"${XDG_CACHE_HOME:-$HOME/.cache}/yay\"; " +
                "[ -d \"$d\" ] && find \"$d\" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +"
            ];
        } else if (itemId === "paru") {
            cmd = [
                "sh", "-c",
                "d=\"${XDG_CACHE_HOME:-$HOME/.cache}/paru\"; " +
                "[ -d \"$d\" ] && find \"$d\" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +"
            ];
        } else if (itemId === "pacman" && pageRoot.hasPaccache && pageRoot.hasPkexec) {
            cmd = ["pkexec", "paccache", "-rk2"];
        } else if (itemId === "journal" && pageRoot.hasJournalctl && pageRoot.hasPkexec) {
            cmd = ["pkexec", "journalctl", "--vacuum-size=200M"];
        }

        if (!cmd)
            return;

        pageRoot.busyCleanupId = itemId;
        pageRoot._activeCleanupId = itemId;
        pageRoot._cleanupExecErrBuf = "";
        pageRoot._cleanupExecStreamDone = false;
        pageRoot._cleanupExecExited = false;
        pageRoot._cleanupExecExitCode = -1;
        cleanupExecProc.command = cmd;
        cleanupExecProc.running = true;
    }

    function _maybeFinishCleanupExec(): void {
        if (!pageRoot._cleanupExecStreamDone || !pageRoot._cleanupExecExited)
            return;
        const doneId = pageRoot._activeCleanupId;
        const errText = (pageRoot._cleanupExecErrBuf || "").trim();
        const exitCode = pageRoot._cleanupExecExitCode;
        pageRoot._cleanupExecErrBuf = "";
        pageRoot._cleanupExecStreamDone = false;
        pageRoot._cleanupExecExited = false;
        pageRoot._cleanupExecExitCode = -1;
        pageRoot.busyCleanupId = "";
        pageRoot._activeCleanupId = "";

        if (exitCode !== 0) {
            if ((doneId === "pacman" || doneId === "journal") && (exitCode === 126 || exitCode === 127)) {
                pageRoot.actionError = "Cleanup authorization cancelled for " + doneId + ".";
            } else {
                const detail = errText.length > 0 ? errText.split("\n")[0] : ("exit code " + exitCode);
                pageRoot.actionError = "Cleanup failed (" + doneId + "): " + detail;
            }
        } else {
            pageRoot.actionError = "";
        }
        pageRoot.scanCleanup();
        pageRoot.refreshStorage();
    }

    Timer {
        id: cleanupConfirmTimer
        interval: 5000
        repeat: false
        onTriggered: pageRoot.armedCleanupId = ""
    }

    component ActionButton: Rectangle {
        id: btnRoot

        property string text: ""
        property bool danger: false
        property bool activeEnabled: true

        signal clicked()

        implicitWidth: btnLbl.implicitWidth + 16
        implicitHeight: 26
        radius: 7
        opacity: btnRoot.activeEnabled ? 1.0 : 0.45
        scale: (btnRoot.activeEnabled && btnMouse.pressed) ? Theme.pressScale : 1.0
        color: {
            if (btnRoot.danger) {
                return (btnRoot.activeEnabled && btnMouse.containsMouse)
                    ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.24)
                    : Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.14);
            }
            return (btnRoot.activeEnabled && btnMouse.containsMouse)
                ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.72)
                : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.50);
        }
        border.width: 0
        border.color: {
            if (btnRoot.activeEnabled && btnMouse.containsMouse)
                return btnRoot.danger ? Theme.red : Theme.accent;
            return Theme.glassBorder;
        }

        Behavior on scale { Anim { kind: "spatialFast" } }
        Behavior on color { CAnim { kind: "effectsFast" } }
        Behavior on border.color { CAnim { kind: "effectsFast" } }

        Text {
            id: btnLbl
            anchors.centerIn: parent
            text: btnRoot.text
            font.family: Theme.fontFamilySans
            font.pixelSize: Theme.fontSizeXs
            font.weight: Font.Medium
            color: {
                if (btnRoot.danger)
                    return Theme.red;
                return (btnRoot.activeEnabled && btnMouse.containsMouse) ? Theme.text : Theme.subtext1;
            }
        }

        MouseArea {
            id: btnMouse
            anchors.fill: parent
            enabled: btnRoot.activeEnabled
            hoverEnabled: true
            cursorShape: btnRoot.activeEnabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: btnRoot.clicked()
        }
    }

    component UsageMeter: Row {
        id: meterRoot

        property int percent: 0

        readonly property color fillColor: {
            if (meterRoot.percent >= 90)
                return Theme.red;
            if (meterRoot.percent >= 80)
                return Theme.peach;
            return Theme.accent;
        }

        spacing: 8

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: 74
            implicitHeight: 6
            radius: Theme.radiusPill
            color: Theme.surface1

            Rectangle {
                height: parent.height
                width: Math.max(0, Math.min(parent.width, Math.round(parent.width * (meterRoot.percent / 100.0))))
                radius: Theme.radiusPill
                color: meterRoot.fillColor

                Behavior on width { Anim { kind: "spatialFast" } }
                Behavior on color { CAnim { kind: "effectsFast" } }
            }
        }

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: pctText.implicitWidth + 12
            implicitHeight: 22
            radius: Theme.radiusPill
            color: Qt.rgba(meterRoot.fillColor.r, meterRoot.fillColor.g, meterRoot.fillColor.b, 0.14)
            border.width: 0
            border.color: Qt.rgba(meterRoot.fillColor.r, meterRoot.fillColor.g, meterRoot.fillColor.b, 0.45)

            Text {
                id: pctText
                anchors.centerIn: parent
                text: meterRoot.percent + "%"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeXs
                font.weight: Font.DemiBold
                color: meterRoot.fillColor
            }
        }
    }

    Process {
        id: udisksProbe
        command: ["udisksctl", "help"]
        onExited: function(exitCode) {
            pageRoot.hasUdisksctl = (exitCode === 0);
        }
    }

    Process {
        id: xdgOpenProbe
        command: ["xdg-open", "--version"]
        onExited: function(exitCode) {
            pageRoot.hasXdgOpen = (exitCode === 0);
        }
    }

    Process {
        id: lsblkProc
        command: [
            "lsblk", "-J", "-b", "-o",
            "NAME,KNAME,TYPE,SIZE,FSUSED,FSAVAIL,FSUSE%,FSTYPE,LABEL,MOUNTPOINT,MOUNTPOINTS,RM,HOTPLUG,TRAN,MODEL,VENDOR"
        ]

        stdout: StdioCollector {
            id: lsblkOut
            onStreamFinished: pageRoot.parseLsblkJson(lsblkOut.text)
        }

        onExited: pageRoot.loading = false
    }

    Process {
        id: actionProc
        property string targetAction: ""
        property string targetDevice: ""

        stderr: StdioCollector {
            id: actionErrOut
        }

        onExited: function(exitCode) {
            const doneAction = actionProc.targetAction;
            const doneDev = actionProc.targetDevice;
            const errText = (actionErrOut.text || "").trim();

            pageRoot.busyDevice = "";
            pageRoot.busyAction = "";
            actionProc.targetAction = "";
            actionProc.targetDevice = "";

            if (exitCode !== 0) {
                const detail = errText.length > 0 ? errText.split("\n")[0] : ("exit code " + exitCode);
                pageRoot.actionError = "Failed to " + doneAction + " " + doneDev + ": " + detail;
            } else {
                pageRoot.actionError = "";
            }
            pageRoot.refreshStorage();
        }
    }

    Process {
        id: cleanupScanProc
        command: [
            "sh",
            "-c",
            "cache_home=\"${XDG_CACHE_HOME:-$HOME/.cache}\"; " +
            "data_home=\"${XDG_DATA_HOME:-$HOME/.local/share}\"; " +
            "thumb_dir=\"$cache_home/thumbnails\"; " +
            "trash_dir=\"$data_home/Trash/files\"; " +
            "yay_dir=\"$cache_home/yay\"; " +
            "paru_dir=\"$cache_home/paru\"; " +
            "pacman_dir='/var/cache/pacman/pkg'; " +
            "command -v paccache >/dev/null 2>&1 && echo 'HAS_PACCACHE=1' || echo 'HAS_PACCACHE=0'; " +
            "command -v pkexec >/dev/null 2>&1 && echo 'HAS_PKEXEC=1' || echo 'HAS_PKEXEC=0'; " +
            "command -v journalctl >/dev/null 2>&1 && echo 'HAS_JOURNALCTL=1' || echo 'HAS_JOURNALCTL=0'; " +
            "if [ -d \"$thumb_dir\" ]; then sz=$(du -sb \"$thumb_dir\" 2>/dev/null | awk '{print $1}'); printf 'THUMB=%s\\n' \"${sz:-0}\"; else echo 'THUMB=0'; fi; " +
            "if [ -d \"$trash_dir\" ]; then sz=$(du -sb \"$trash_dir\" 2>/dev/null | awk '{print $1}'); printf 'TRASH=%s\\n' \"${sz:-0}\"; else echo 'TRASH=0'; fi; " +
            "if [ -d \"$yay_dir\" ]; then sz=$(du -sb \"$yay_dir\" 2>/dev/null | awk '{print $1}'); printf 'YAY=1:%s\\n' \"${sz:-0}\"; else echo 'YAY=0:0'; fi; " +
            "if [ -d \"$paru_dir\" ]; then sz=$(du -sb \"$paru_dir\" 2>/dev/null | awk '{print $1}'); printf 'PARU=1:%s\\n' \"${sz:-0}\"; else echo 'PARU=0:0'; fi; " +
            "if [ -d \"$pacman_dir\" ]; then sz=$(du -sb \"$pacman_dir\" 2>/dev/null | awk '{print $1}'); printf 'PACMAN=1:%s\\n' \"${sz:-0}\"; else echo 'PACMAN=0:0'; fi; " +
            "if command -v journalctl >/dev/null 2>&1; then jout=$(journalctl --disk-usage 2>/dev/null || true); printf 'JOURNAL=%s\\n' \"$jout\"; else echo 'JOURNAL='; fi"
        ]
        stdout: StdioCollector {
            id: cleanupScanOut
            onStreamFinished: {
                pageRoot._cleanupScanBuf = cleanupScanOut.text;
                pageRoot._cleanupScanStreamDone = true;
                pageRoot._maybeFinishCleanupScan();
            }
        }
        onExited: {
            pageRoot._cleanupScanExited = true;
            pageRoot._maybeFinishCleanupScan();
        }
    }

    Process {
        id: cleanupExecProc
        stderr: StdioCollector {
            id: cleanupExecErr
            onStreamFinished: {
                pageRoot._cleanupExecErrBuf = cleanupExecErr.text;
                pageRoot._cleanupExecStreamDone = true;
                pageRoot._maybeFinishCleanupExec();
            }
        }
        onExited: function(exitCode) {
            pageRoot._cleanupExecExitCode = exitCode;
            pageRoot._cleanupExecExited = true;
            pageRoot._maybeFinishCleanupExec();
        }
    }

    ColumnLayout {
        id: contentCol
        width: Math.min(pageRoot.width - pageRoot.sidePad * 2, pageRoot.isTwoCol ? 1160 : 720)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: pageRoot.sidePad
        spacing: 20

        // ---------------------------------------------------------------------
        // Compact Summary Header + Refresh (Level 1 Only)
        // ---------------------------------------------------------------------
        RowLayout {
            visible: pageRoot.activeSubPage === ""
            Layout.fillWidth: true
            spacing: Theme.spaceSm

            Text {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: pageRoot.loading
                    ? "Scanning storage devices..."
                    : (pageRoot.mountedVolumes.length + " mounted · "
                        + pageRoot.externalDrives.length + " removable/unmounted · "
                        + pageRoot.physicalDisks.length + (pageRoot.physicalDisks.length === 1 ? " disk" : " disks"))
                font.family: Theme.fontFamilySans
                font.pixelSize: Theme.fontSizeMd
                color: Theme.subtext0
            }

            Rectangle {
                implicitWidth: refreshLbl.implicitWidth + 18
                implicitHeight: 28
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
                    onClicked: pageRoot.refreshStorage()
                }
            }
        }

        // ---------------------------------------------------------------------
        // Inline Error Banner
        // ---------------------------------------------------------------------
        Rectangle {
            visible: pageRoot.actionError.length > 0 || pageRoot.loadError.length > 0
            Layout.fillWidth: true
            implicitHeight: errBannerRow.implicitHeight + 18
            radius: Theme.radiusMd
            color: Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.14)
            border.width: 0
            border.color: Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.55)

            RowLayout {
                id: errBannerRow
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
                    text: pageRoot.actionError.length > 0 ? pageRoot.actionError : pageRoot.loadError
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
                        onClicked: {
                            pageRoot.actionError = "";
                            pageRoot.loadError = "";
                        }
                    }
                }
            }
        }

        // =====================================================================
        // LEVEL 1: Storage Overview
        // =====================================================================
        GridLayout {
            visible: pageRoot.activeSubPage === ""
            Layout.fillWidth: true
            columns: pageRoot.isTwoCol ? 2 : 1
            columnSpacing: 24
            rowSpacing: 20

            // Left Column: Mounted Volumes, Removable & External Drives
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

        // ---------------------------------------------------------------------
        // 1. Mounted Volumes
        // ---------------------------------------------------------------------
        PrefGroup {
            title: "Mounted Volumes"
            description: "Active local filesystems and storage usage."

            Repeater {
                model: pageRoot.mountedVolumes

                delegate: PrefRow {
                    id: volRow
                    required property var modelData
                    required property int index

                    showDivider: volRow.index > 0
                    stackOnCompact: true
                    icon: "󰋊"
                    iconColor: Theme.accent
                    title: volRow.modelData.title
                    subtitle: volRow.modelData.subtitle

                    UsageMeter {
                        visible: volRow.modelData.usagePct >= 0
                        percent: volRow.modelData.usagePct >= 0 ? volRow.modelData.usagePct : 0
                    }

                    ActionButton {
                        visible: pageRoot.hasXdgOpen
                        text: "Open"
                        onClicked: pageRoot.openMountpoint(volRow.modelData.mountpoint)
                    }
                }
            }

            PrefRow {
                visible: !pageRoot.loading && pageRoot.mountedVolumes.length === 0
                icon: "󰋊"
                iconColor: Theme.subtext0
                title: "No mounted local volumes detected"
                subtitle: "Click Refresh to query block devices again."
            }
        }

        // ---------------------------------------------------------------------
        // 2. Removable & External Drives
        // ---------------------------------------------------------------------
        PrefGroup {
            title: "Removable & External Drives"
            inlineDescription: true
            description: pageRoot.hasUdisksctl
                ? "External media and unmounted partitions managed safely via udisks2."
                : "External media and unmounted partitions (read-only; udisksctl not found)."

            Repeater {
                model: pageRoot.externalDrives

                delegate: PrefRow {
                    id: extRow
                    required property var modelData
                    required property int index
                    readonly property bool isBusy: pageRoot.busyDevice === extRow.modelData.kname

                    showDivider: extRow.index > 0
                    stackOnCompact: true
                    icon: extRow.modelData.isMounted ? "󱊟" : "󱊞"
                    iconColor: extRow.modelData.isMounted ? Theme.accent : Theme.subtext1
                    title: extRow.modelData.title
                    subtitle: extRow.modelData.subtitle

                    UsageMeter {
                        visible: extRow.modelData.isMounted && extRow.modelData.usagePct >= 0
                        percent: extRow.modelData.usagePct >= 0 ? extRow.modelData.usagePct : 0
                    }

                    ActionButton {
                        visible: extRow.modelData.isMounted && pageRoot.hasXdgOpen
                        text: "Open"
                        activeEnabled: !extRow.isBusy
                        onClicked: pageRoot.openMountpoint(extRow.modelData.mountpoint)
                    }

                    ActionButton {
                        visible: extRow.modelData.canUnmount && pageRoot.hasUdisksctl
                        text: (extRow.isBusy && pageRoot.busyAction === "unmount") ? "Unmounting..." : "Unmount"
                        danger: true
                        activeEnabled: !extRow.isBusy && !actionProc.running
                        onClicked: pageRoot.runUdisksAction("unmount", extRow.modelData.devicePath, extRow.modelData.kname)
                    }

                    ActionButton {
                        visible: !extRow.modelData.isMounted && pageRoot.hasUdisksctl
                        text: (extRow.isBusy && pageRoot.busyAction === "mount") ? "Mounting..." : "Mount"
                        activeEnabled: !extRow.isBusy && !actionProc.running
                        onClicked: pageRoot.runUdisksAction("mount", extRow.modelData.devicePath, extRow.modelData.kname)
                    }

                    ActionButton {
                        visible: extRow.modelData.canEject && pageRoot.hasUdisksctl
                        text: (extRow.isBusy && pageRoot.busyAction === "power-off") ? "Ejecting..." : "Eject"
                        danger: true
                        activeEnabled: !extRow.isBusy && !actionProc.running
                        onClicked: pageRoot.runUdisksAction("power-off", extRow.modelData.parentDiskPath, extRow.modelData.kname)
                    }
                }
            }

            PrefRow {
                visible: !pageRoot.loading && pageRoot.externalDrives.length === 0
                icon: "󱊞"
                iconColor: Theme.subtext0
                title: "No removable drives connected"
                subtitle: "Connect a USB drive or SD card and click Refresh."
            }
        }
            } // end Left Column

            // Right Column: Storage Cleanup Navigation Summary & Physical Disks
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

        // ---------------------------------------------------------------------
        // 3. Storage Cleanup (Level-2 Navigation Summary Row)
        // ---------------------------------------------------------------------
        PrefGroup {
            title: "Cleanup & Caches"
            description: "Inspect and reclaim space from user caches, Trash, package cache, and journal."

            PrefRow {
                clickable: true
                showChevron: true
                icon: "󰃢"
                iconColor: Theme.accent
                title: "Storage Cleanup"
                subtitle: pageRoot.cleanupSummarySubtitle()
                onClicked: pageRoot.openCleanupSubPage()

                Rectangle {
                    visible: pageRoot.cleanupScannedOnce
                    implicitWidth: cleanupBadgeLbl.implicitWidth + 14
                    implicitHeight: 22
                    radius: Theme.radiusPill
                    color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)
                    border.width: 0
                    border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45)

                    Text {
                        id: cleanupBadgeLbl
                        anchors.centerIn: parent
                        text: pageRoot.formatBytes(pageRoot.lastCleanupBytes)
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: Font.DemiBold
                        color: Theme.accent
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // 4. Physical Disks
        // ---------------------------------------------------------------------
        PrefGroup {
            visible: pageRoot.physicalDisks.length > 0
            title: "Physical Disks"
            description: "Detected block storage hardware."

            Repeater {
                model: pageRoot.physicalDisks

                delegate: PrefRow {
                    id: diskRow
                    required property var modelData
                    required property int index

                    showDivider: diskRow.index > 0
                    icon: diskRow.modelData.isExternal ? "󱊟" : "󰋊"
                    iconColor: Theme.subtext1
                    title: diskRow.modelData.title
                    subtitle: diskRow.modelData.subtitle

                    Rectangle {
                        implicitWidth: tranLbl.implicitWidth + 14
                        implicitHeight: 22
                        radius: Theme.radiusPill
                        color: Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.42)
                        border.width: 0
                        border.color: Theme.glassBorder

                        Text {
                            id: tranLbl
                            anchors.centerIn: parent
                            text: diskRow.modelData.transport
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: Font.DemiBold
                            color: Theme.subtext1
                        }
                    }

                    Text {
                        text: diskRow.modelData.sizeText
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSm
                        font.weight: Font.Medium
                        color: Theme.text
                    }
                }
            }
        }
            } // end Right Column
        } // end Level 1 Adaptive GridLayout

        // =====================================================================
        // LEVEL 2: Storage Cleanup ("storage-cleanup")
        // =====================================================================
        GridLayout {
            visible: pageRoot.activeSubPage === "storage-cleanup"
            Layout.fillWidth: true
            columns: pageRoot.isTwoCol ? 2 : 1
            columnSpacing: 24
            rowSpacing: 20

            // Left Column: On-Demand Cache & Log Cleanup Controls
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

                PrefGroup {
                    title: "Storage Cleanup"
                    description: "On-demand cache and log cleanup with 2-step 5-second confirmation (zero background polling)."

                    headerAction: [
                        Rectangle {
                            implicitWidth: scanLbl.implicitWidth + 18
                            implicitHeight: 26
                            radius: 8
                            opacity: pageRoot.cleanupScanning ? 0.6 : 1.0
                            scale: scanMouse.pressed ? Theme.pressScale : 1.0
                            color: scanMouse.containsMouse
                                ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.72)
                                : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.50)
                            border.width: 0
                            border.color: scanMouse.containsMouse ? Theme.accent : Theme.glassBorder

                            Behavior on scale { Anim { kind: "spatialFast" } }
                            Behavior on color { CAnim { kind: "effectsFast" } }
                            Behavior on border.color { CAnim { kind: "effectsFast" } }

                            Text {
                                id: scanLbl
                                anchors.centerIn: parent
                                text: pageRoot.cleanupScanning ? "Scanning..." : "󰑐 Scan"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeXs
                                color: scanMouse.containsMouse ? Theme.text : Theme.subtext1
                            }

                            MouseArea {
                                id: scanMouse
                                anchors.fill: parent
                                enabled: !pageRoot.cleanupScanning && !cleanupExecProc.running
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: pageRoot.scanCleanup()
                            }
                        }
                    ]

                    PrefRow {
                        visible: !pageRoot.cleanupScannedOnce && !pageRoot.cleanupScanning
                        icon: "󰃢"
                        iconColor: Theme.accent
                        title: "Ready to scan"
                        subtitle: "Strictly on-demand · Click Scan above to measure Thumbnails, Trash, AUR, Pacman cache, and Systemd Journal."
                    }

                    PrefRow {
                        visible: pageRoot.cleanupScanning && pageRoot.cleanupItems.length === 0
                        icon: "󰃢"
                        iconColor: Theme.subtext0
                        title: "Measuring cache and log directories..."
                        titleColor: Theme.subtext0
                    }

                    Repeater {
                        model: pageRoot.cleanupItems

                        delegate: PrefRow {
                            id: cleanRow
                            required property var modelData
                            required property int index
                            readonly property bool isArmed: pageRoot.armedCleanupId === cleanRow.modelData.id
                            readonly property bool isBusy: pageRoot.busyCleanupId === cleanRow.modelData.id

                            showDivider: cleanRow.index > 0
                            stackOnCompact: true
                            icon: cleanRow.modelData.icon
                            iconColor: cleanRow.isArmed ? Theme.red : Theme.accent
                            title: cleanRow.modelData.title
                            subtitle: cleanRow.isArmed
                                ? "Click Confirm within 5 seconds to clean"
                                : cleanRow.modelData.subtitle

                            Rectangle {
                                implicitWidth: szLbl.implicitWidth + 14
                                implicitHeight: 22
                                radius: Theme.radiusPill
                                color: Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.42)
                                border.width: 0
                                border.color: Theme.glassBorder

                                Text {
                                    id: szLbl
                                    anchors.centerIn: parent
                                    text: cleanRow.modelData.sizeText
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeXs
                                    font.weight: Font.DemiBold
                                    color: Theme.subtext1
                                }
                            }

                            Text {
                                visible: cleanRow.modelData.readOnly
                                text: "Read-only"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.subtext0
                            }

                            ActionButton {
                                visible: cleanRow.modelData.canClean && !cleanRow.isArmed
                                text: cleanRow.isBusy ? "Cleaning..." : cleanRow.modelData.actionLabel
                                danger: true
                                activeEnabled: !cleanRow.isBusy && !cleanupExecProc.running && !pageRoot.cleanupScanning
                                onClicked: pageRoot.armCleanup(cleanRow.modelData.id)
                            }

                            Rectangle {
                                visible: cleanRow.isArmed
                                implicitWidth: confirmCleanLbl.implicitWidth + 16
                                implicitHeight: 26
                                radius: 7
                                scale: confirmCleanMouse.pressed ? Theme.pressScale : 1.0
                                color: Theme.red

                                Behavior on scale { Anim { kind: "spatialFast" } }

                                Text {
                                    id: confirmCleanLbl
                                    anchors.centerIn: parent
                                    text: "Confirm"
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeXs
                                    font.weight: Font.DemiBold
                                    color: Theme.accentForeground
                                }

                                MouseArea {
                                    id: confirmCleanMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: pageRoot.executeCleanup(cleanRow.modelData.id)
                                }
                            }

                            ActionButton {
                                visible: cleanRow.isArmed
                                text: "Cancel"
                                onClicked: pageRoot.cancelCleanup()
                            }
                        }
                    }
                }
            } // end Level-2 Left Column

            // Right Column: Cleanup Summary & Safety Info
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

                PrefGroup {
                    title: "Scan Summary & Safety"
                    description: "Overview of last measured caches and confirmation safeguards."

                    PrefRow {
                        icon: "󰋊"
                        iconColor: pageRoot.cleanupScannedOnce ? Theme.accent : Theme.subtext1
                        title: "Measured Cache Footprint"
                        subtitle: pageRoot.cleanupScanning
                            ? "Scanning user and package cache directories..."
                            : (pageRoot.cleanupScannedOnce
                                ? "Total across Thumbnails, Trash, AUR, and Pacman cache"
                                : "Not scanned yet · Run Scan to measure reclaimable space")

                        Text {
                            text: pageRoot.cleanupScannedOnce
                                ? pageRoot.formatBytes(pageRoot.lastCleanupBytes)
                                : "—"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeMd
                            font.weight: Font.DemiBold
                            color: pageRoot.cleanupScannedOnce ? Theme.accent : Theme.subtext0
                        }
                    }

                    PrefRow {
                        visible: pageRoot.cleanupScannedOnce && pageRoot.lastJournalSize.length > 0
                        showDivider: true
                        icon: "󱂅"
                        iconColor: Theme.subtext1
                        title: "Systemd Journal Size"
                        subtitle: "Vacuum retains the most recent 200M of system logs"

                        Text {
                            text: pageRoot.lastJournalSize
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSm
                            font.weight: Font.DemiBold
                            color: Theme.text
                        }
                    }

                    PrefRow {
                        showDivider: true
                        icon: "󰒃"
                        iconColor: Theme.subtext1
                        title: "2-Step Confirmation"
                        subtitle: "Every cleanup target arms a 5-second confirmation prompt. Pacman cache and journal actions prompt via pkexec."
                    }
                }
            } // end Level-2 Right Column
        } // end Level-2 GridLayout
    }
}
