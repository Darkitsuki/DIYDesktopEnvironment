pragma ComponentBehavior: Bound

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

    property bool optionsLoading: false
    property bool devicesLoading: false
    readonly property bool loading: pageRoot.optionsLoading || pageRoot.devicesLoading
    property bool writing: false
    property string actionError: ""
    property bool showAllDevices: false
    readonly property int collapsedDevicesLimit: 6

    // Live Hyprland input options
    property string kbLayout: ""
    property string activeKeymap: ""
    property string primaryKeyboardName: ""
    property int repeatRate: 25
    property int repeatDelay: 600

    property real sensitivity: 0.0
    property string accelProfile: ""
    property bool mouseNaturalScroll: false

    property bool touchpadNaturalScroll: true
    property bool touchpadTapToClick: true
    property bool touchpadDisableWhileTyping: true
    property real touchpadScrollFactor: 0.5
    property real touchpadSensitivity: 0.5
    property string touchpadAccelProfile: "flat"

    // Connected devices summary
    property var connectedDevices: []
    property var detectedTouchpads: []
    readonly property bool hasTouchpadDevice: pageRoot.detectedTouchpads.length > 0

    readonly property var accelOptions: [
        { id: "default", label: "Default", luaVal: "adaptive", kwVal: "" },
        { id: "adaptive", label: "Adaptive", luaVal: "adaptive", kwVal: "adaptive" },
        { id: "flat", label: "Flat", luaVal: "flat", kwVal: "flat" }
    ]

    readonly property var touchpadAccelOptions: [
        { id: "flat", label: "Flat" },
        { id: "adaptive", label: "Adaptive" }
    ]

    readonly property var scrollSyncRules: [
        {
            id: "scroll-sync-chromium",
            label: "Chromium & Electron",
            apps: "Brave, Chrome, Edge, Code, Antigravity, Electron",
            defaultRatio: 0.20,
            icon: "󰖟"
        },
        {
            id: "scroll-sync-firefox",
            label: "Firefox & Zen",
            apps: "Firefox, Zen Browser",
            defaultRatio: 0.70,
            icon: "󰈹"
        },
        {
            id: "scroll-sync-terminal",
            label: "Terminals",
            apps: "Kitty, Alacritty, Foot",
            defaultRatio: 1.40,
            icon: "󰆍"
        }
    ]

    readonly property var savedScrollRatios: {
        const d = StateOverrides.data;
        if (d && d.input && d.input.scroll_sync_ratios && typeof d.input.scroll_sync_ratios === "object")
            return d.input.scroll_sync_ratios;
        return ({});
    }

    readonly property int customizedScrollRuleCount: {
        let count = 0;
        const ratios = pageRoot.savedScrollRatios;
        for (let i = 0; i < pageRoot.scrollSyncRules.length; i++) {
            const r = pageRoot.scrollSyncRules[i];
            if (ratios[r.id] !== undefined) {
                const num = Number(ratios[r.id]);
                if (!isNaN(num) && Math.abs(num - r.defaultRatio) >= 0.005)
                    count++;
            }
        }
        return count;
    }

    function openScrollSyncSubPage(): void {
        if (typeof pageRoot.openSubPage === "function")
            pageRoot.openSubPage("input-scroll-sync", "Scroll Sync Rules", {});
    }

    function effectiveRatioForRule(rule): real {
        if (!rule)
            return 1.0;
        const ratios = pageRoot.savedScrollRatios;
        if (ratios && ratios[rule.id] !== undefined) {
            const num = Number(ratios[rule.id]);
            if (!isNaN(num))
                return Math.max(0.05, Math.min(3.0, Math.round(num * 100) / 100));
        }
        return Number(rule.defaultRatio);
    }

    readonly property bool hasMultipleLayouts: {
        const parts = pageRoot.kbLayout.split(",");
        let nonEmpty = 0;
        for (let i = 0; i < parts.length; i++) {
            if (parts[i].trim().length > 0)
                nonEmpty++;
        }
        return nonEmpty > 1;
    }

    readonly property var visibleDevices: {
        const list = pageRoot.connectedDevices || [];
        if (pageRoot.showAllDevices || list.length <= pageRoot.collapsedDevicesLimit)
            return list;
        return list.slice(0, pageRoot.collapsedDevicesLimit);
    }

    readonly property bool isTwoCol: pageRoot.width >= 940
    readonly property int sidePad: pageRoot.width < 680 ? 16 : (pageRoot.width >= 1060 ? 32 : 24)

    contentWidth: width
    contentHeight: contentCol.implicitHeight + pageRoot.sidePad * 2
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Component.onCompleted: {
        pageRoot.syncTouchpadOverridesFromState();
        pageRoot.refreshAll();
    }

    Connections {
        target: StateOverrides
        function onLoadedChanged() {
            pageRoot.syncTouchpadOverridesFromState();
        }
        function onDataChanged() {
            pageRoot.syncTouchpadOverridesFromState();
        }
        function onOverridesReset() {
            pageRoot.syncTouchpadOverridesFromState();
            pageRoot.refreshOptions();
        }
    }

    function syncTouchpadOverridesFromState(): void {
        const inp = (StateOverrides.data && StateOverrides.data.input && typeof StateOverrides.data.input === "object")
            ? StateOverrides.data.input
            : null;
        if (inp && inp["touchpad.sensitivity"] !== undefined) {
            const num = Number(inp["touchpad.sensitivity"]);
            if (!isNaN(num))
                pageRoot.touchpadSensitivity = Math.max(-1.0, Math.min(1.0, Math.round(num * 10) / 10));
        } else {
            pageRoot.touchpadSensitivity = 0.5;
        }

        if (inp && typeof inp["touchpad.accel_profile"] === "string") {
            const p = inp["touchpad.accel_profile"].trim().toLowerCase();
            pageRoot.touchpadAccelProfile = (p === "adaptive") ? "adaptive" : "flat";
        } else {
            pageRoot.touchpadAccelProfile = "flat";
        }
    }

    function refreshAll(): void {
        pageRoot.refreshOptions();
        pageRoot.refreshDevices();
    }

    function refreshOptions(): void {
        if (optionsProc.running)
            return;
        pageRoot.optionsLoading = true;
        optionsProc.running = true;
    }

    function refreshDevices(): void {
        if (devicesProc.running)
            return;
        pageRoot.devicesLoading = true;
        devicesProc.running = true;
    }

    function parseBoolOption(obj, fallback): bool {
        if (obj.bool !== undefined)
            return Boolean(obj.bool);
        if (obj.int !== undefined)
            return Number(obj.int) !== 0;
        return fallback;
    }

    function parseOptionsBatch(rawText): void {
        const text = (rawText || "").trim();
        if (text.length === 0)
            return;

        const matches = text.match(/\{[\s\S]*?\}/g);
        if (!matches)
            return;

        for (let i = 0; i < matches.length; i++) {
            try {
                const obj = JSON.parse(matches[i]);
                if (!obj || !obj.option)
                    continue;

                const opt = String(obj.option);
                if (opt === "input:sensitivity" && obj.float !== undefined) {
                    const v = Math.max(-1.0, Math.min(1.0, Math.round(Number(obj.float) * 10) / 10));
                    if (!isNaN(v))
                        pageRoot.sensitivity = v;
                } else if (opt === "input:accel_profile" && obj.str !== undefined) {
                    pageRoot.accelProfile = String(obj.str || "").trim().toLowerCase();
                } else if (opt === "input:natural_scroll") {
                    pageRoot.mouseNaturalScroll = pageRoot.parseBoolOption(obj, pageRoot.mouseNaturalScroll);
                } else if (opt === "input:touchpad:natural_scroll") {
                    pageRoot.touchpadNaturalScroll = pageRoot.parseBoolOption(obj, pageRoot.touchpadNaturalScroll);
                } else if (opt === "input:touchpad:tap-to-click") {
                    pageRoot.touchpadTapToClick = pageRoot.parseBoolOption(obj, pageRoot.touchpadTapToClick);
                } else if (opt === "input:touchpad:disable_while_typing") {
                    pageRoot.touchpadDisableWhileTyping = pageRoot.parseBoolOption(obj, pageRoot.touchpadDisableWhileTyping);
                } else if (opt === "input:touchpad:scroll_factor" && obj.float !== undefined) {
                    const sf = Math.max(0.1, Math.min(2.0, Math.round(Number(obj.float) * 10) / 10));
                    if (!isNaN(sf))
                        pageRoot.touchpadScrollFactor = sf;
                } else if (opt === "input:repeat_rate" && obj.int !== undefined) {
                    const rr = Math.max(1, Math.min(100, Math.round(Number(obj.int))));
                    if (!isNaN(rr))
                        pageRoot.repeatRate = rr;
                } else if (opt === "input:repeat_delay" && obj.int !== undefined) {
                    const rd = Math.max(100, Math.min(2000, Math.round(Number(obj.int))));
                    if (!isNaN(rd))
                        pageRoot.repeatDelay = rd;
                } else if (opt === "input:kb_layout" && obj.str !== undefined) {
                    pageRoot.kbLayout = String(obj.str || "").trim();
                }
            } catch (e) {
                // Skip malformed chunk
            }
        }
    }

    function parseDevicesJson(rawText): void {
        const trimmed = (rawText || "").trim();
        if (trimmed.length === 0) {
            pageRoot.connectedDevices = [];
            return;
        }
        try {
            const data = JSON.parse(trimmed);
            const primaryList = [];
            const secondaryList = [];
            let foundPrimaryKb = "";
            let foundKeymap = "";

            const keyboards = Array.isArray(data.keyboards) ? data.keyboards : [];
            for (let i = 0; i < keyboards.length; i++) {
                const kb = keyboards[i];
                if (!kb || !kb.name)
                    continue;
                const name = String(kb.name).trim();
                const isMain = Boolean(kb.main);
                const keymap = String(kb.active_keymap || "").trim();
                if (isMain && foundPrimaryKb.length === 0) {
                    foundPrimaryKb = name;
                    foundKeymap = keymap;
                }
                const entry = {
                    name: name,
                    typeLabel: isMain ? "Primary Keyboard" : "Keyboard",
                    detail: keymap.length > 0 ? keymap : String(kb.layout || ""),
                    icon: "󰌌",
                    isPrimary: isMain
                };
                if (isMain)
                    primaryList.push(entry);
                else
                    secondaryList.push(entry);
            }

            const mice = Array.isArray(data.mice) ? data.mice : [];
            const tpNames = [];
            for (let i = 0; i < mice.length; i++) {
                const m = mice[i];
                if (!m || !m.name)
                    continue;
                const name = String(m.name).trim();
                const lower = name.toLowerCase();
                const isTouchpad = lower.indexOf("touchpad") !== -1
                    || lower.indexOf("trackpad") !== -1
                    || lower.indexOf("glidepoint") !== -1;
                if (isTouchpad)
                    tpNames.push(name);
                primaryList.push({
                    name: name,
                    typeLabel: isTouchpad ? "Touchpad" : "Mouse",
                    detail: "",
                    icon: isTouchpad ? "󰟸" : "󰍽",
                    isPrimary: false
                });
            }

            pageRoot.primaryKeyboardName = foundPrimaryKb;
            pageRoot.activeKeymap = foundKeymap;
            pageRoot.detectedTouchpads = tpNames;
            pageRoot.connectedDevices = primaryList.concat(secondaryList);
        } catch (e) {
            pageRoot.detectedTouchpads = [];
            pageRoot.connectedDevices = [];
        }
    }

    function applyInputOption(luaExpr, kwOption, kwValue): void {
        if (writeProc.running)
            return;
        pageRoot.actionError = "";
        pageRoot.writing = true;
        writeProc.fallbackKwOption = kwOption;
        writeProc.fallbackKwValue = String(kwValue);
        writeProc.usedFallback = false;
        writeProc.command = ["hyprctl", "eval", luaExpr];
        writeProc.running = true;
    }

    function setRepeatRate(val): void {
        const clamped = Math.max(10, Math.min(100, Math.round(Number(val))));
        if (isNaN(clamped))
            return;
        pageRoot.repeatRate = clamped;
        StateOverrides.setInput("repeat_rate", clamped);
        pageRoot.applyInputOption(
            "hl.config({ input = { repeat_rate = " + clamped + " } })",
            "input:repeat_rate",
            clamped
        );
    }

    function setRepeatDelay(val): void {
        const clamped = Math.max(100, Math.min(2000, Math.round(Number(val))));
        if (isNaN(clamped))
            return;
        pageRoot.repeatDelay = clamped;
        StateOverrides.setInput("repeat_delay", clamped);
        pageRoot.applyInputOption(
            "hl.config({ input = { repeat_delay = " + clamped + " } })",
            "input:repeat_delay",
            clamped
        );
    }

    function setSensitivity(val): void {
        const num = Number(val);
        if (isNaN(num))
            return;
        const clamped = Math.max(-1.0, Math.min(1.0, Math.round(num * 10) / 10));
        pageRoot.sensitivity = clamped;
        StateOverrides.setInput("sensitivity", clamped);
        pageRoot.applyInputOption(
            "hl.config({ input = { sensitivity = " + clamped.toFixed(1) + " } })",
            "input:sensitivity",
            clamped.toFixed(1)
        );
    }

    function setAccelProfile(opt): void {
        if (!opt)
            return;
        pageRoot.accelProfile = opt.luaVal;
        StateOverrides.setInput("accel_profile", opt.luaVal);
        pageRoot.applyInputOption(
            "hl.config({ input = { accel_profile = \"" + opt.luaVal + "\" } })",
            "input:accel_profile",
            opt.kwVal
        );
    }

    function setMouseNaturalScroll(enabled): void {
        const flag = Boolean(enabled);
        pageRoot.mouseNaturalScroll = flag;
        StateOverrides.setInput("natural_scroll", flag);
        pageRoot.applyInputOption(
            "hl.config({ input = { natural_scroll = " + (flag ? "true" : "false") + " } })",
            "input:natural_scroll",
            flag ? "true" : "false"
        );
    }

    function setTouchpadNaturalScroll(enabled): void {
        const flag = Boolean(enabled);
        pageRoot.touchpadNaturalScroll = flag;
        StateOverrides.setInput("touchpad.natural_scroll", flag);
        pageRoot.applyInputOption(
            "hl.config({ input = { touchpad = { natural_scroll = " + (flag ? "true" : "false") + " } } })",
            "input:touchpad:natural_scroll",
            flag ? "true" : "false"
        );
    }

    function setTouchpadTapToClick(enabled): void {
        const flag = Boolean(enabled);
        pageRoot.touchpadTapToClick = flag;
        StateOverrides.setInput("touchpad.tap_to_click", flag);
        pageRoot.applyInputOption(
            "hl.config({ input = { touchpad = { tap_to_click = " + (flag ? "true" : "false") + " } } })",
            "input:touchpad:tap-to-click",
            flag ? "true" : "false"
        );
    }

    function setTouchpadDisableWhileTyping(enabled): void {
        const flag = Boolean(enabled);
        pageRoot.touchpadDisableWhileTyping = flag;
        StateOverrides.setInput("touchpad.disable_while_typing", flag);
        pageRoot.applyInputOption(
            "hl.config({ input = { touchpad = { disable_while_typing = " + (flag ? "true" : "false") + " } } })",
            "input:touchpad:disable_while_typing",
            flag ? "true" : "false"
        );
    }

    function setTouchpadSensitivity(val): void {
        const num = Number(val);
        if (isNaN(num))
            return;
        const clamped = Math.max(-1.0, Math.min(1.0, Math.round(num * 10) / 10));
        pageRoot.touchpadSensitivity = clamped;
        StateOverrides.setTouchpadSensitivity(clamped);
    }

    function setTouchpadAccelProfile(opt): void {
        if (!opt || !opt.id)
            return;
        const p = String(opt.id).trim().toLowerCase();
        if (p !== "flat" && p !== "adaptive")
            return;
        pageRoot.touchpadAccelProfile = p;
        StateOverrides.setTouchpadAccelProfile(p);
    }

    function setTouchpadScrollFactor(val): void {
        const num = Number(val);
        if (isNaN(num))
            return;
        const clamped = Math.max(0.1, Math.min(2.0, Math.round(num * 10) / 10));
        const fixed = clamped.toFixed(1);
        pageRoot.touchpadScrollFactor = clamped;
        StateOverrides.setInput("touchpad.scroll_factor", clamped);
        pageRoot.applyInputOption(
            "hl.config({ input = { touchpad = { scroll_factor = " + fixed + " } } }); " +
            "pcall(function() require(\"scroll-sync\").set_base_touchpad(" + fixed + ") end)",
            "input:touchpad:scroll_factor",
            fixed
        );
    }

    function switchKeyboardLayout(): void {
        if (layoutSwitchProc.running)
            return;
        pageRoot.actionError = "";
        const target = pageRoot.primaryKeyboardName.length > 0 ? pageRoot.primaryKeyboardName : "current";
        layoutSwitchProc.command = ["hyprctl", "switchxkblayout", target, "next"];
        layoutSwitchProc.running = true;
    }

    Process {
        id: optionsProc
        command: [
            "hyprctl", "--batch",
            "j/getoption input:sensitivity;" +
            "j/getoption input:accel_profile;" +
            "j/getoption input:natural_scroll;" +
            "j/getoption input:touchpad:natural_scroll;" +
            "j/getoption input:touchpad:tap-to-click;" +
            "j/getoption input:touchpad:disable_while_typing;" +
            "j/getoption input:touchpad:scroll_factor;" +
            "j/getoption input:repeat_rate;" +
            "j/getoption input:repeat_delay;" +
            "j/getoption input:kb_layout"
        ]

        stdout: StdioCollector {
            id: optionsOut
            onStreamFinished: pageRoot.parseOptionsBatch(optionsOut.text)
        }

        onExited: pageRoot.optionsLoading = false
    }

    Process {
        id: devicesProc
        command: ["hyprctl", "devices", "-j"]

        stdout: StdioCollector {
            id: devicesOut
            onStreamFinished: pageRoot.parseDevicesJson(devicesOut.text)
        }

        onExited: pageRoot.devicesLoading = false
    }

    Process {
        id: writeProc
        property string fallbackKwOption: ""
        property string fallbackKwValue: ""
        property bool usedFallback: false

        stdout: StdioCollector {
            id: writeOut
        }

        stderr: StdioCollector {
            id: writeErr
        }

        onExited: function(exitCode) {
            const outText = (writeOut.text || "").trim();
            const errText = (writeErr.text || "").trim();

            if (!writeProc.usedFallback && outText.toLowerCase().indexOf("unknown request") !== -1 && writeProc.fallbackKwOption.length > 0) {
                writeProc.usedFallback = true;
                writeProc.command = ["hyprctl", "keyword", writeProc.fallbackKwOption, writeProc.fallbackKwValue];
                writeProc.running = true;
                return;
            }

            pageRoot.writing = false;
            const hasError = exitCode !== 0
                || outText.toLowerCase().indexOf("error") === 0
                || outText.toLowerCase().indexOf("unknown request") !== -1;

            if (hasError) {
                const detail = errText.length > 0
                    ? errText.split("\n")[0]
                    : (outText.length > 0 ? outText.split("\n")[0] : ("exit code " + exitCode));
                pageRoot.actionError = "Failed to update input setting: " + detail;
            } else {
                pageRoot.actionError = "";
            }
            pageRoot.refreshOptions();
        }
    }

    Process {
        id: layoutSwitchProc

        stderr: StdioCollector {
            id: layoutSwitchErr
        }

        onExited: function(exitCode) {
            if (exitCode !== 0) {
                const errText = (layoutSwitchErr.text || "").trim();
                pageRoot.actionError = "Failed to switch keyboard layout" + (errText.length > 0 ? (": " + errText.split("\n")[0]) : ".");
            } else {
                pageRoot.actionError = "";
            }
            pageRoot.refreshDevices();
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
        // Inline Error Banner (when a live hyprctl write fails)
        // ---------------------------------------------------------------------
        Rectangle {
            visible: pageRoot.actionError.length > 0
            Layout.fillWidth: true
            implicitHeight: errRow.implicitHeight + 18
            radius: Theme.radiusMd
            color: Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.14)
            border.width: 0
            border.color: Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.55)

            RowLayout {
                id: errRow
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
                    text: pageRoot.actionError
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
                        onClicked: pageRoot.actionError = ""
                    }
                }
            }
        }

        // =====================================================================
        // LEVEL 1: Input Overview
        // =====================================================================
        GridLayout {
            visible: pageRoot.activeSubPage === ""
            Layout.fillWidth: true
            columns: pageRoot.isTwoCol ? 2 : 1
            columnSpacing: 24
            rowSpacing: 20

            // Left Column: Keyboard, Mouse & Pointer
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

        // ---------------------------------------------------------------------
        // 1. Keyboard
        // ---------------------------------------------------------------------
        PrefGroup {
            title: "Keyboard"
            description: "Key repeat tuning and active XKB layout (live for the current session)."

            headerAction: [
                Rectangle {
                    implicitWidth: refreshLbl.implicitWidth + 18
                    implicitHeight: 26
                    radius: 8
                    opacity: pageRoot.loading ? 0.6 : 1.0
                    scale: refreshMouse.pressed ? Theme.pressScale : 1.0
                    color: refreshMouse.containsMouse
                        ? Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.72)
                        : Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.48)
                    border.width: 0
                    border.color: refreshMouse.containsMouse ? Theme.accent : Theme.glassBorder

                    Behavior on scale { Anim { kind: "spatialFast" } }
                    Behavior on color { CAnim { kind: "effectsFast" } }
                    Behavior on border.color { CAnim { kind: "effectsFast" } }

                    Text {
                        id: refreshLbl
                        anchors.centerIn: parent
                        text: pageRoot.loading ? "Refreshing..." : "󰑐 Refresh"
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
            ]

            PrefRow {
                title: "Keyboard Layout"
                subtitle: pageRoot.activeKeymap.length > 0
                    ? (pageRoot.activeKeymap + " (input:kb_layout = " + (pageRoot.kbLayout.length > 0 ? pageRoot.kbLayout : "default") + ")")
                    : ("Configured layout: " + (pageRoot.kbLayout.length > 0 ? pageRoot.kbLayout : "default"))

                Rectangle {
                    implicitWidth: layoutBadgeText.implicitWidth + 16
                    implicitHeight: 24
                    radius: Theme.radiusPill
                    color: Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.42)
                    border.width: 0
                    border.color: Theme.glassBorder

                    Text {
                        id: layoutBadgeText
                        anchors.centerIn: parent
                        text: pageRoot.kbLayout.length > 0 ? pageRoot.kbLayout.toUpperCase() : "US"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: Font.DemiBold
                        color: Theme.text
                    }
                }

                Rectangle {
                    visible: pageRoot.hasMultipleLayouts
                    implicitWidth: switchLbl.implicitWidth + 18
                    implicitHeight: 28
                    radius: 8
                    scale: switchMouse.pressed ? Theme.pressScale : 1.0
                    color: switchMouse.containsMouse
                        ? Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.72)
                        : Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.48)
                    border.width: 0
                    border.color: switchMouse.containsMouse ? Theme.accent : Theme.glassBorder

                    Behavior on scale { Anim { kind: "spatialFast" } }
                    Behavior on color { CAnim { kind: "effectsFast" } }

                    Text {
                        id: switchLbl
                        anchors.centerIn: parent
                        text: "Switch Layout"
                        font.family: Theme.fontFamilySans
                        font.pixelSize: Theme.fontSizeSm
                        font.weight: Font.Medium
                        color: Theme.text
                    }

                    MouseArea {
                        id: switchMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: pageRoot.switchKeyboardLayout()
                    }
                }
            }

            PrefRow {
                showDivider: true
                title: "Repeat Rate"
                helperText: "Key repeats per second while held (input:repeat_rate)"

                PrefStepper {
                    enabled: !pageRoot.writing
                    value: pageRoot.repeatRate
                    from: 10
                    to: 100
                    step: 5
                    suffix: " /s"
                    onValueModified: function(newVal) { pageRoot.setRepeatRate(newVal); }
                }
            }

            PrefRow {
                showDivider: true
                title: "Repeat Delay"
                helperText: "Delay before held keys begin repeating (input:repeat_delay)"

                PrefStepper {
                    enabled: !pageRoot.writing
                    value: pageRoot.repeatDelay
                    from: 150
                    to: 1200
                    step: 50
                    suffix: " ms"
                    onValueModified: function(newVal) { pageRoot.setRepeatDelay(newVal); }
                }
            }
        }

        // ---------------------------------------------------------------------
        // 2. Mouse & Pointer
        // ---------------------------------------------------------------------
        PrefGroup {
            title: "Mouse & Pointer"
            description: "Global pointer speed, acceleration curve, and wheel scroll direction."

            PrefRow {
                title: "Pointer Speed"
                helperText: "Global pointer sensitivity from -1.0 to 1.0 (input:sensitivity)"

                PrefStepper {
                    enabled: !pageRoot.writing
                    value: pageRoot.sensitivity
                    from: -1.0
                    to: 1.0
                    step: 0.1
                    decimals: 1
                    onValueModified: function(newVal) { pageRoot.setSensitivity(newVal); }
                }
            }

            PrefRow {
                showDivider: true
                stackOnCompact: true
                title: "Acceleration Profile"
                helperText: "libinput pointer acceleration curve (input:accel_profile)"

                SegmentedTrack {
                    Repeater {
                        model: pageRoot.accelOptions

                        delegate: Rectangle {
                            id: accelPill
                            required property var modelData
                            readonly property bool selected: {
                                if (accelPill.modelData.id === "default")
                                    return pageRoot.accelProfile.length === 0;
                                return pageRoot.accelProfile === accelPill.modelData.id;
                            }

                            implicitWidth: accelLbl.implicitWidth + 16
                            implicitHeight: 26
                            radius: 7
                            border.width: 0
                            opacity: pageRoot.writing ? 0.6 : 1.0
                            scale: accelMouse.pressed ? Theme.pressScale : 1.0
                            color: accelPill.selected
                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20)
                                : (accelMouse.containsMouse
                                    ? Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.50)
                                    : "transparent")

                            Behavior on scale { Anim { kind: "spatialFast" } }
                            Behavior on color { CAnim { kind: "effectsFast" } }

                            Text {
                                id: accelLbl
                                anchors.centerIn: parent
                                text: accelPill.modelData.label
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeSm
                                font.weight: accelPill.selected ? Font.DemiBold : Font.Medium
                                color: accelPill.selected ? Theme.accent : (accelMouse.containsMouse ? Theme.text : Theme.subtext1)
                            }

                            MouseArea {
                                id: accelMouse
                                anchors.fill: parent
                                enabled: !pageRoot.writing
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: pageRoot.setAccelProfile(accelPill.modelData)
                            }
                        }
                    }
                }
            }

            PrefRow {
                showDivider: true
                title: "Natural Scroll"
                helperText: "Invert mouse wheel scroll direction (input:natural_scroll)"

                PrefSwitch {
                    busy: pageRoot.writing
                    checked: pageRoot.mouseNaturalScroll
                    onToggled: pageRoot.setMouseNaturalScroll(!pageRoot.mouseNaturalScroll)
                }
            }
        }
            } // end Left Column

            // Right Column: Touchpad, Connected Devices, Persistent Configuration
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

        // ---------------------------------------------------------------------
        // 3. Touchpad
        // ---------------------------------------------------------------------
        PrefGroup {
            title: "Touchpad"
            description: "Touchpad scrolling, tap behavior, and palm rejection."

            PrefRow {
                title: "Natural Scroll"
                helperText: "Scroll content in the direction of finger movement (input:touchpad:natural_scroll)"

                PrefSwitch {
                    busy: pageRoot.writing
                    checked: pageRoot.touchpadNaturalScroll
                    onToggled: pageRoot.setTouchpadNaturalScroll(!pageRoot.touchpadNaturalScroll)
                }
            }

            PrefRow {
                showDivider: true
                title: "Tap to Click"
                helperText: "Tap the touchpad surface to register clicks (input:touchpad:tap-to-click)"

                PrefSwitch {
                    busy: pageRoot.writing
                    checked: pageRoot.touchpadTapToClick
                    onToggled: pageRoot.setTouchpadTapToClick(!pageRoot.touchpadTapToClick)
                }
            }

            PrefRow {
                showDivider: true
                title: "Disable While Typing"
                helperText: "Ignore accidental touchpad input while typing (input:touchpad:disable_while_typing)"

                PrefSwitch {
                    busy: pageRoot.writing
                    checked: pageRoot.touchpadDisableWhileTyping
                    onToggled: pageRoot.setTouchpadDisableWhileTyping(!pageRoot.touchpadDisableWhileTyping)
                }
            }

            PrefRow {
                visible: pageRoot.hasTouchpadDevice
                showDivider: true
                title: "Pointer Speed"
                helperText: "Per-device touchpad sensitivity from -1.0 to 1.0"

                PrefStepper {
                    enabled: !pageRoot.writing
                    value: pageRoot.touchpadSensitivity
                    from: -1.0
                    to: 1.0
                    step: 0.1
                    decimals: 1
                    onValueModified: function(newVal) { pageRoot.setTouchpadSensitivity(newVal); }
                }
            }

            PrefRow {
                visible: pageRoot.hasTouchpadDevice
                showDivider: true
                stackOnCompact: true
                title: "Acceleration Profile"
                helperText: "Per-device touchpad pointer acceleration curve"

                SegmentedTrack {
                    Repeater {
                        model: pageRoot.touchpadAccelOptions

                        delegate: Rectangle {
                            id: tpAccelPill
                            required property var modelData
                            readonly property bool selected: pageRoot.touchpadAccelProfile === tpAccelPill.modelData.id

                            implicitWidth: tpAccelLbl.implicitWidth + 16
                            implicitHeight: 26
                            radius: 7
                            border.width: 0
                            opacity: pageRoot.writing ? 0.6 : 1.0
                            scale: tpAccelMouse.pressed ? Theme.pressScale : 1.0
                            color: tpAccelPill.selected
                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20)
                                : (tpAccelMouse.containsMouse
                                    ? Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.50)
                                    : "transparent")

                            Behavior on scale { Anim { kind: "spatialFast" } }
                            Behavior on color { CAnim { kind: "effectsFast" } }

                            Text {
                                id: tpAccelLbl
                                anchors.centerIn: parent
                                text: tpAccelPill.modelData.label
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeSm
                                font.weight: tpAccelPill.selected ? Font.DemiBold : Font.Medium
                                color: tpAccelPill.selected ? Theme.accent : (tpAccelMouse.containsMouse ? Theme.text : Theme.subtext1)
                            }

                            MouseArea {
                                id: tpAccelMouse
                                anchors.fill: parent
                                enabled: !pageRoot.writing
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: pageRoot.setTouchpadAccelProfile(tpAccelPill.modelData)
                            }
                        }
                    }
                }
            }

            PrefRow {
                showDivider: true
                title: "Scroll Factor"
                helperText: "Touchpad scroll speed multiplier & scroll-sync scaling (input:touchpad:scroll_factor)"

                PrefStepper {
                    enabled: !pageRoot.writing
                    value: pageRoot.touchpadScrollFactor
                    from: 0.1
                    to: 2.0
                    step: 0.1
                    decimals: 1
                    suffix: "x"
                    onValueModified: function(newVal) { pageRoot.setTouchpadScrollFactor(newVal); }
                }
            }

            // Level-2 navigation row: Per-App Scroll Sync Rules
            PrefRow {
                showDivider: true
                clickable: true
                showChevron: true
                icon: "󰒓"
                iconColor: Theme.accent
                title: "Scroll Sync Rules"
                subtitle: pageRoot.customizedScrollRuleCount > 0
                    ? ("Per-app touchpad scroll ratios · " + pageRoot.customizedScrollRuleCount + " customized")
                    : "Per-app touchpad scroll ratios · Default"
                onClicked: pageRoot.openScrollSyncSubPage()

                Rectangle {
                    visible: pageRoot.customizedScrollRuleCount > 0
                    implicitWidth: customRuleBadgeLbl.implicitWidth + 14
                    implicitHeight: 22
                    radius: Theme.radiusPill
                    color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)
                    border.width: 0
                    border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45)

                    Text {
                        id: customRuleBadgeLbl
                        anchors.centerIn: parent
                        text: pageRoot.customizedScrollRuleCount + " custom"
                        font.family: Theme.fontFamilySans
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: Font.DemiBold
                        color: Theme.accent
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // 4. Connected Devices (Read-Only Summary)
        // ---------------------------------------------------------------------
        PrefGroup {
            visible: pageRoot.connectedDevices.length > 0
            title: "Connected Devices"
            inlineDescription: true
            description: pageRoot.connectedDevices.length + (pageRoot.connectedDevices.length === 1 ? " detected input device" : " detected input devices")

            Repeater {
                model: pageRoot.visibleDevices

                delegate: PrefRow {
                    id: devRow
                    required property var modelData
                    required property int index

                    showDivider: devRow.index > 0
                    icon: devRow.modelData.icon
                    iconColor: devRow.modelData.isPrimary ? Theme.accent : Theme.subtext1
                    title: devRow.modelData.name
                    subtitle: devRow.modelData.detail

                    Rectangle {
                        implicitWidth: devTypeLbl.implicitWidth + 14
                        implicitHeight: 22
                        radius: Theme.radiusPill
                        color: devRow.modelData.isPrimary
                            ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)
                            : Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.42)
                        border.width: 0
                        border.color: devRow.modelData.isPrimary
                            ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45)
                            : Theme.glassBorder

                        Text {
                            id: devTypeLbl
                            anchors.centerIn: parent
                            text: devRow.modelData.typeLabel
                            font.family: Theme.fontFamilySans
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: devRow.modelData.isPrimary ? Font.DemiBold : Font.Medium
                            color: devRow.modelData.isPrimary ? Theme.accent : Theme.subtext1
                        }
                    }
                }
            }

            PrefRow {
                visible: pageRoot.connectedDevices.length > pageRoot.collapsedDevicesLimit
                showDivider: true
                clickable: true
                showChevron: false
                title: pageRoot.showAllDevices
                    ? "Show fewer devices"
                    : ("Show all (" + pageRoot.connectedDevices.length + ")")
                titleColor: Theme.accent
                onClicked: pageRoot.showAllDevices = !pageRoot.showAllDevices
            }
        }

        // ---------------------------------------------------------------------
        // 5. Persistent Config (Optional HyprMod Link)
        // ---------------------------------------------------------------------
        PrefGroup {
            visible: EnvConfig.hasHyprmod
            title: "Persistent Configuration"
            description: "Steppers and switches above apply live for the current Hyprland session."

            PrefRow {
                icon: "󰒓"
                iconColor: Theme.accent
                title: "Edit Input in HyprMod"
                helperText: "Open HyprMod to save persistent input overrides across restarts"
                clickable: true
                onClicked: {
                    ThemeHyprService.launchHyprmod();
                    pageRoot.closeWindow();
                }
            }
        }
            } // end Right Column
        } // end Level 1 Adaptive GridLayout

        // =====================================================================
        // LEVEL 2: Per-Rule Scroll Sync Editor ("input-scroll-sync")
        // =====================================================================
        GridLayout {
            visible: pageRoot.activeSubPage === "input-scroll-sync"
            Layout.fillWidth: true
            columns: pageRoot.isTwoCol ? 2 : 1
            columnSpacing: 24
            rowSpacing: 20

            // Left Column: Per-App Scroll Rules
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

                PrefGroup {
                    title: "Scroll Sync Rules"
                    description: "Tune per-app touchpad scroll ratios applied dynamically by scroll-sync.lua."

                    headerAction: [
                        Rectangle {
                            id: resetAllRulesBtn
                            readonly property bool canReset: pageRoot.customizedScrollRuleCount > 0

                            implicitWidth: resetAllRulesLbl.implicitWidth + 18
                            implicitHeight: 26
                            radius: 8
                            opacity: resetAllRulesBtn.canReset ? 1.0 : 0.45
                            scale: (resetAllRulesBtn.canReset && resetAllRulesMouse.pressed) ? Theme.pressScale : 1.0
                            color: (resetAllRulesBtn.canReset && resetAllRulesMouse.containsMouse)
                                ? Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.72)
                                : Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.48)
                            border.width: 0
                            border.color: (resetAllRulesBtn.canReset && resetAllRulesMouse.containsMouse)
                                ? Theme.accent
                                : Theme.glassBorder

                            Behavior on scale { Anim { kind: "spatialFast" } }
                            Behavior on color { CAnim { kind: "effectsFast" } }
                            Behavior on border.color { CAnim { kind: "effectsFast" } }

                            Text {
                                id: resetAllRulesLbl
                                anchors.centerIn: parent
                                text: "󰑐 Reset All"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: resetAllRulesBtn.canReset ? Font.Medium : Font.Normal
                                color: resetAllRulesBtn.canReset ? Theme.accent : Theme.subtext1
                            }

                            MouseArea {
                                id: resetAllRulesMouse
                                anchors.fill: parent
                                enabled: resetAllRulesBtn.canReset
                                hoverEnabled: true
                                cursorShape: resetAllRulesBtn.canReset ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: StateOverrides.resetScrollSyncRatios()
                            }
                        }
                    ]

                    Repeater {
                        model: pageRoot.scrollSyncRules

                        delegate: PrefRow {
                            id: ruleRow
                            required property var modelData
                            required property int index
                            readonly property real currentRatio: pageRoot.effectiveRatioForRule(ruleRow.modelData)
                            readonly property bool isCustomized: Math.abs(ruleRow.currentRatio - ruleRow.modelData.defaultRatio) >= 0.005
                            readonly property real effectiveMultiplier: pageRoot.touchpadScrollFactor * ruleRow.currentRatio

                            showDivider: ruleRow.index > 0
                            stackOnCompact: true
                            icon: ruleRow.modelData.icon
                            iconColor: ruleRow.isCustomized ? Theme.accent : Theme.subtext1
                            title: ruleRow.modelData.label
                            subtitle: ruleRow.modelData.apps
                                + " · Default " + ruleRow.modelData.defaultRatio.toFixed(2) + "x"
                                + " · Effective: " + ruleRow.effectiveMultiplier.toFixed(2)
                                + " (base " + pageRoot.touchpadScrollFactor.toFixed(1) + ")"

                            Rectangle {
                                visible: ruleRow.isCustomized
                                implicitWidth: resetRuleLbl.implicitWidth + 14
                                implicitHeight: 26
                                radius: 8
                                scale: resetRuleMouse.pressed ? Theme.pressScale : 1.0
                                color: resetRuleMouse.containsMouse
                                    ? Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.72)
                                    : Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.48)
                                border.width: 0
                                border.color: resetRuleMouse.containsMouse ? Theme.accent : Theme.glassBorder

                                Behavior on scale { Anim { kind: "spatialFast" } }
                                Behavior on color { CAnim { kind: "effectsFast" } }

                                Text {
                                    id: resetRuleLbl
                                    anchors.centerIn: parent
                                    text: "Reset"
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeXs
                                    font.weight: Font.Medium
                                    color: resetRuleMouse.containsMouse ? Theme.text : Theme.subtext1
                                }

                                MouseArea {
                                    id: resetRuleMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: StateOverrides.setScrollSyncRatio(ruleRow.modelData.id, ruleRow.modelData.defaultRatio)
                                }
                            }

                            PrefStepper {
                                value: ruleRow.currentRatio
                                from: 0.05
                                to: 3.00
                                step: 0.05
                                decimals: 2
                                suffix: "x"
                                onValueModified: function(newVal) {
                                    StateOverrides.setScrollSyncRatio(ruleRow.modelData.id, newVal);
                                }
                            }
                        }
                    }
                }
            } // end Level-2 Left Column

            // Right Column: Base Factor & Reference
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

                PrefGroup {
                    title: "Base Factor & Reference"
                    description: "Base touchpad scroll multiplier and native toolkit reference."

                    PrefRow {
                        icon: "󰟸"
                        iconColor: Theme.accent
                        title: "Base Touchpad Scroll Factor"
                        helperText: "Scales all scroll-sync rules proportionally (input:touchpad:scroll_factor)"

                        PrefStepper {
                            enabled: !pageRoot.writing
                            value: pageRoot.touchpadScrollFactor
                            from: 0.1
                            to: 2.0
                            step: 0.1
                            decimals: 1
                            suffix: "x"
                            onValueModified: function(newVal) { pageRoot.setTouchpadScrollFactor(newVal); }
                        }
                    }

                    PrefRow {
                        showDivider: true
                        icon: "󰍹"
                        iconColor: Theme.subtext1
                        title: "GTK & Qt Apps"
                        subtitle: "Inherit input:touchpad:scroll_factor directly · Ratio 1.00x · Effective: " + pageRoot.touchpadScrollFactor.toFixed(2)

                        Rectangle {
                            implicitWidth: gtkRefPillLbl.implicitWidth + 14
                            implicitHeight: 22
                            radius: Theme.radiusPill
                            color: Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.42)
                            border.width: 0
                            border.color: Theme.glassBorder

                            Text {
                                id: gtkRefPillLbl
                                anchors.centerIn: parent
                                text: "1.00x"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Font.DemiBold
                                color: Theme.subtext1
                            }
                        }
                    }

                    PrefRow {
                        showDivider: true
                        icon: "󰒓"
                        iconColor: Theme.subtext1
                        title: "Persistence"
                        helperText: "Custom ratios are saved sparsely in overrides.json and re-applied atomically on login and Reload Hyprland."
                    }
                }
            } // end Level-2 Right Column
        } // end Level-2 GridLayout
    }
}
