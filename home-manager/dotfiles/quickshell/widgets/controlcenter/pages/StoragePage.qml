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

    component ActionButton: Rectangle {
        id: btnRoot

        property string text: ""
        property bool danger: false
        property bool activeEnabled: true

        signal clicked()

        implicitWidth: btnLbl.implicitWidth + 16
        implicitHeight: 26
        radius: Theme.radiusSm
        opacity: btnRoot.activeEnabled ? 1.0 : 0.45
        scale: (btnRoot.activeEnabled && btnMouse.pressed) ? Theme.pressScale : 1.0
        color: {
            if (btnRoot.activeEnabled && btnMouse.containsMouse) {
                return btnRoot.danger
                    ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.18)
                    : Theme.surfaceHover;
            }
            return Theme.surfaceElevated;
        }
        border.width: Theme.borderWidth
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
            color: (btnRoot.danger && btnRoot.activeEnabled && btnMouse.containsMouse) ? Theme.red : Theme.subtext1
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
            border.width: Theme.borderWidth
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

    ColumnLayout {
        id: contentCol
        width: Math.min(pageRoot.width - pageRoot.sidePad * 2, pageRoot.isTwoCol ? 1160 : 720)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: pageRoot.sidePad
        spacing: 20

        // ---------------------------------------------------------------------
        // Compact Summary Header + Refresh
        // ---------------------------------------------------------------------
        RowLayout {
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
                color: refreshMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated
                border.width: Theme.borderWidth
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
                    color: Theme.subtext1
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
            border.width: Theme.borderWidth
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

        GridLayout {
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

            // Right Column: Physical Disks
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

        // ---------------------------------------------------------------------
        // 3. Physical Disks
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
                        color: Theme.surfaceElevated
                        border.width: Theme.borderWidth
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
        } // end Adaptive GridLayout
    }
}
