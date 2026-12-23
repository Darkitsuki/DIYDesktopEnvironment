pragma ComponentBehavior: Bound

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

    readonly property var scalePresets: [1.0, 1.25, 1.5, 1.75, 2.0]
    readonly property var rotationPresets: [
        { value: 0, label: "0° Normal" },
        { value: 1, label: "90°" },
        { value: 2, label: "180°" },
        { value: 3, label: "270°" }
    ]
    readonly property var vrrPresets: [
        { value: 0, label: "Off" },
        { value: 1, label: "On" },
        { value: 2, label: "Fullscreen" }
    ]

    readonly property var targetMonitor: {
        const list = DisplayService.monitors || [];
        if (list.length === 0)
            return null;
        const ctxName = (pageRoot.activeSubPageContext && pageRoot.activeSubPageContext.monitorName)
            ? String(pageRoot.activeSubPageContext.monitorName).trim()
            : "";
        if (ctxName.length > 0) {
            for (let i = 0; i < list.length; i++) {
                if (list[i] && list[i].name === ctxName)
                    return list[i];
            }
        }
        for (let j = 0; j < list.length; j++) {
            if (list[j] && list[j].focused)
                return list[j];
        }
        return list[0];
    }

    readonly property var targetRefreshModes: {
        const mon = pageRoot.targetMonitor;
        if (!mon)
            return [];
        const resList = (mon.resolutions && typeof mon.resolutions.length === "number") ? mon.resolutions : [];
        for (let i = 0; i < resList.length; i++) {
            if (resList[i] && resList[i].width === mon.width && resList[i].height === mon.height)
                return resList[i].modes || [];
        }
        return (mon.refreshModes && typeof mon.refreshModes.length === "number") ? mon.refreshModes : [];
    }

    readonly property bool isTwoCol: pageRoot.width >= 940
    readonly property int sidePad: pageRoot.width < 680 ? 16 : (pageRoot.width >= 1060 ? 32 : 24)

    contentWidth: width
    contentHeight: contentCol.implicitHeight + pageRoot.sidePad * 2
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Component.onCompleted: DisplayService.active = true
    Component.onDestruction: DisplayService.active = false

    function openDisplayMode(monName): void {
        if (typeof pageRoot.openSubPage === "function")
            pageRoot.openSubPage("display-mode", "Display Mode & Color", { monitorName: monName });
    }

    function formatScale(val): string {
        const n = Number(val);
        if (isNaN(n))
            return "1.0x";
        if (Math.abs(n - Math.round(n)) < 0.01)
            return n.toFixed(1) + "x";
        return n.toFixed(2).replace(/0$/, "") + "x";
    }

    function rotationLabel(t): string {
        const v = Math.round(Number(t) || 0);
        if (v === 1) return "90°";
        if (v === 2) return "180°";
        if (v === 3) return "270°";
        return "0° Normal";
    }

    function vrrLabel(v): string {
        const n = Math.round(Number(v) || 0);
        if (n === 1) return "On";
        if (n === 2) return "Fullscreen";
        return "Off";
    }

    ColumnLayout {
        id: contentCol
        width: Math.min(pageRoot.width - pageRoot.sidePad * 2, pageRoot.isTwoCol ? 1160 : 720)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: pageRoot.sidePad
        spacing: 20

        // =====================================================================
        // Pinned 10-second Keep / Revert Safety Banner (Level 1 & Level 2)
        // =====================================================================
        Rectangle {
            visible: DisplayService.modeRevertPending
            Layout.fillWidth: true
            implicitHeight: revertBannerRow.implicitHeight + 22
            radius: Theme.radiusMd
            color: Qt.rgba(Theme.yellow.r, Theme.yellow.g, Theme.yellow.b, 0.14)
            border.width: 0
            border.color: Qt.rgba(Theme.yellow.r, Theme.yellow.g, Theme.yellow.b, 0.50)

            Flow {
                id: revertBannerRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                spacing: 10

                RowLayout {
                    spacing: 8

                    Text {
                        text: "󰀦"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeMd
                        color: Theme.yellow
                    }

                    Text {
                        text: "Keep changes on " + DisplayService.modeRevertMonitor
                            + "? Reverting in " + DisplayService.modeRevertSeconds + "s"
                        font.family: Theme.fontFamilySans
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: Theme.text
                    }
                }

                Row {
                    spacing: 8

                    Rectangle {
                        implicitWidth: keepLbl.implicitWidth + 18
                        implicitHeight: 26
                        radius: Theme.radiusSm
                        scale: keepMouse.pressed ? Theme.pressScale : 1.0
                        border.width: 0
                        color: keepMouse.containsMouse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.30) : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20)

                        Behavior on scale { Anim { kind: "spatialFast" } }
                        Behavior on color { CAnim { kind: "effectsFast" } }

                        Text {
                            id: keepLbl
                            anchors.centerIn: parent
                            text: "Keep"
                            font.family: Theme.fontFamilySans
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: Font.DemiBold
                            color: Theme.accent
                        }

                        MouseArea {
                            id: keepMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: DisplayService.confirmMonitorChange()
                        }
                    }

                    Rectangle {
                        implicitWidth: revertLbl.implicitWidth + 18
                        implicitHeight: 26
                        radius: 7
                        scale: revertMouse.pressed ? Theme.pressScale : 1.0
                        color: revertMouse.containsMouse
                            ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.24)
                            : Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.14)
                        border.width: 0
                        border.color: revertMouse.containsMouse ? Theme.red : Theme.glassBorder

                        Behavior on scale { Anim { kind: "spatialFast" } }
                        Behavior on color { CAnim { kind: "effectsFast" } }

                        Text {
                            id: revertLbl
                            anchors.centerIn: parent
                            text: "Revert"
                            font.family: Theme.fontFamilySans
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: Font.Medium
                            color: Theme.red
                        }

                        MouseArea {
                            id: revertMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: DisplayService.revertMonitorChange()
                        }
                    }
                }
            }
        }

        // =====================================================================
        // LEVEL 1: Display & Graphics Overview
        // =====================================================================
        GridLayout {
            visible: pageRoot.activeSubPage === ""
            Layout.fillWidth: true
            columns: pageRoot.isTwoCol ? 2 : 1
            columnSpacing: 24
            rowSpacing: 20

            // Left Column: Connected Displays
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

                PrefGroup {
                    title: "Connected Displays"
                    description: "Active Hyprland monitors, optional external HDR, and mode configuration."

                    headerAction: [
                        Rectangle {
                            implicitWidth: monRefLbl.implicitWidth + 18
                            implicitHeight: 26
                            radius: 8
                            color: monRefMouse.containsMouse
                                ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.72)
                                : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.50)
                            border.width: 0
                            border.color: Theme.glassBorder

                            Behavior on color { CAnim { kind: "effectsFast" } }

                            Text {
                                id: monRefLbl
                                anchors.centerIn: parent
                                text: "󰑐 Refresh"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeXs
                                color: monRefMouse.containsMouse ? Theme.text : Theme.subtext1
                            }

                            MouseArea {
                                id: monRefMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: DisplayService.refresh()
                            }
                        }
                    ]

                    PrefRow {
                        visible: DisplayService.monitors.length === 0
                        title: "Detecting connected displays..."
                        titleColor: Theme.subtext0
                    }

                    Repeater {
                        model: DisplayService.monitors

                        delegate: PrefRow {
                            id: monRow
                            required property var modelData
                            required property int index
                            readonly property bool showHdrSwitch: DisplayService.hdrSupported
                                && monRow.modelData.isExternal
                                && !DisplayService.hdrDisconnected

                            showDivider: monRow.index > 0
                            stackOnCompact: true
                            highlighted: monRow.modelData.focused
                            icon: monRow.modelData.isExternal ? "󰍹" : "󰌢"
                            title: monRow.modelData.name + (monRow.modelData.focused ? " · Focused" : "")
                            subtitle: monRow.modelData.width + "×" + monRow.modelData.height +
                                " @ " + monRow.modelData.refreshRate + " Hz · Scale " +
                                pageRoot.formatScale(monRow.modelData.scale)

                            Text {
                                visible: monRow.showHdrSwitch
                                text: DisplayService.hdrActive ? "HDR" : "SDR"
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                color: DisplayService.hdrActive ? Theme.accent : Theme.subtext0
                            }

                            PrefSwitch {
                                visible: monRow.showHdrSwitch
                                checked: DisplayService.hdrActive
                                busy: DisplayService.hdrBusy
                                onToggled: DisplayService.toggleHdr(monRow.modelData.name)
                            }

                            Rectangle {
                                implicitWidth: cfgBtnLbl.implicitWidth + 16
                                implicitHeight: 28
                                radius: 8
                                scale: cfgBtnMouse.pressed ? Theme.pressScale : 1.0
                                color: cfgBtnMouse.containsMouse
                                    ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.72)
                                    : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.50)
                                border.width: 0
                                border.color: cfgBtnMouse.containsMouse ? Theme.accent : Theme.glassBorder

                                Behavior on scale { Anim { kind: "spatialFast" } }
                                Behavior on color { CAnim { kind: "effectsFast" } }
                                Behavior on border.color { CAnim { kind: "effectsFast" } }

                                Text {
                                    id: cfgBtnLbl
                                    anchors.centerIn: parent
                                    text: "Configure ›"
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeXs
                                    font.weight: Font.Medium
                                    color: cfgBtnMouse.containsMouse ? Theme.accent : Theme.text
                                }

                                MouseArea {
                                    id: cfgBtnMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: pageRoot.openDisplayMode(monRow.modelData.name)
                                }
                            }
                        }
                    }
                }
            } // end Left Column

            // Right Column: Night Light, Brightness, Hybrid Graphics
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

                PrefGroup {
                    title: "Night Light"
                    description: "Warmer display color temperature for reduced eye strain at night."

                    PrefRow {
                        visible: !DisplayService.nightLightAvailable
                        icon: "󰖔"
                        iconColor: Theme.subtext0
                        title: "Night Light"
                        titleColor: Theme.subtext0
                        subtitle: "Install hyprsunset to enable Night Light"

                        PrefSwitch {
                            enabled: false
                            checked: false
                        }
                    }

                    PrefRow {
                        visible: DisplayService.nightLightAvailable
                        icon: "󰖔"
                        iconColor: DisplayService.nightLightEnabled ? Theme.peach : Theme.subtext1
                        title: "Enable Night Light"
                        subtitle: DisplayService.nightLightEnabled
                            ? ("Active · " + DisplayService.nightLightTemp + " K (" + DisplayService.nightLightBackend + ")")
                            : ("Off · Ready (" + DisplayService.nightLightBackend + ")")

                        PrefSwitch {
                            checked: DisplayService.nightLightEnabled
                            busy: DisplayService.nightLightBusy
                            onToggled: DisplayService.setNightLightEnabled(!DisplayService.nightLightEnabled)
                        }
                    }

                    PrefRow {
                        visible: DisplayService.nightLightAvailable
                        showDivider: true
                        stackOnCompact: true
                        icon: "󰔏"
                        iconColor: DisplayService.nightLightEnabled ? Theme.peach : Theme.subtext1
                        title: "Color Temperature"
                        subtitle: "Warmer (2500 K) to Neutral (6500 K)"

                        PrefStepper {
                            value: DisplayService.nightLightTemp
                            from: 2500
                            to: 6500
                            step: 250
                            suffix: " K"
                            onValueModified: function(newVal) { DisplayService.setNightLightTemp(newVal); }
                        }
                    }
                }

                PrefGroup {
                    visible: DisplayService.backlightAvailable || DisplayService.ddcAvailable
                    title: "Brightness"
                    description: "Built-in panel backlight and optional external DDC/CI monitor control."

                    PrefRow {
                        visible: DisplayService.backlightAvailable
                        stackOnCompact: true
                        icon: "󰃠"
                        iconColor: Theme.accent
                        title: "Built-in Display"
                        subtitle: DisplayService.brightnessPercent + "%"

                        Item {
                            id: backlightSlider
                            implicitWidth: 180
                            implicitHeight: 24
                            readonly property real norm: Math.max(0, Math.min(1, DisplayService.brightnessPercent / 100.0))

                            function applyX(px): void {
                                const ratio = Math.max(0, Math.min(1, px / Math.max(1, width)));
                                DisplayService.setBacklight(Math.max(1, Math.round(ratio * 100)));
                            }

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.right: parent.right
                                height: 6
                                radius: Theme.radiusPill
                                color: Theme.surface1

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    anchors.bottom: parent.bottom
                                    width: Math.max(6, parent.width * backlightSlider.norm)
                                    radius: Theme.radiusPill
                                    color: Theme.accent
                                }
                            }

                            Rectangle {
                                width: 16
                                height: 16
                                radius: 8
                                anchors.verticalCenter: parent.verticalCenter
                                x: Math.max(0, Math.min(parent.width - width, backlightSlider.norm * (parent.width - width)))
                                color: Theme.text
                                border.width: 2
                                border.color: Theme.accent
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onPressed: function(mouse) { backlightSlider.applyX(mouse.x); }
                                onPositionChanged: function(mouse) {
                                    if (pressed)
                                        backlightSlider.applyX(mouse.x);
                                }
                            }
                        }
                    }

                    PrefRow {
                        visible: DisplayService.ddcAvailable
                        showDivider: DisplayService.backlightAvailable
                        stackOnCompact: true
                        icon: "󰍹"
                        iconColor: Theme.accent
                        title: "External (" + (DisplayService.externalMonitorName.length > 0 ? DisplayService.externalMonitorName : "DDC/CI") + ")"
                        subtitle: DisplayService.ddcBusy ? "Syncing via DDC/CI..." : (DisplayService.externalBrightness + "%")

                        Rectangle {
                            implicitWidth: 28
                            implicitHeight: 28
                            radius: 8
                            opacity: DisplayService.ddcBusy ? 0.6 : 1.0
                            color: ddcRefMouse.containsMouse
                                ? Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.72)
                                : Qt.rgba(Theme.surface2.r, Theme.surface2.g, Theme.surface2.b, 0.50)
                            border.width: 0
                            border.color: Theme.glassBorder

                            Behavior on color { CAnim { kind: "effectsFast" } }

                            Text {
                                anchors.centerIn: parent
                                text: "󰑐"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSm
                                color: ddcRefMouse.containsMouse ? Theme.text : Theme.subtext1
                            }

                            MouseArea {
                                id: ddcRefMouse
                                anchors.fill: parent
                                enabled: !DisplayService.ddcBusy
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: DisplayService.refreshDdc()
                            }
                        }

                        Item {
                            id: ddcSlider
                            implicitWidth: 150
                            implicitHeight: 24
                            readonly property real norm: Math.max(0, Math.min(1, DisplayService.externalBrightness / 100.0))

                            function applyX(px): void {
                                const ratio = Math.max(0, Math.min(1, px / Math.max(1, width)));
                                DisplayService.setExternalBrightness(Math.round(ratio * 100));
                            }

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.right: parent.right
                                height: 6
                                radius: Theme.radiusPill
                                color: Theme.surface1

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    anchors.bottom: parent.bottom
                                    width: Math.max(6, parent.width * ddcSlider.norm)
                                    radius: Theme.radiusPill
                                    color: Theme.accent
                                }
                            }

                            Rectangle {
                                width: 16
                                height: 16
                                radius: 8
                                anchors.verticalCenter: parent.verticalCenter
                                x: Math.max(0, Math.min(parent.width - width, ddcSlider.norm * (parent.width - width)))
                                color: Theme.text
                                border.width: 2
                                border.color: Theme.accent
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onPressed: function(mouse) { ddcSlider.applyX(mouse.x); }
                                onPositionChanged: function(mouse) {
                                    if (pressed)
                                        ddcSlider.applyX(mouse.x);
                                }
                            }
                        }
                    }
                }

                PrefGroup {
                    title: "Hybrid Graphics"
                    description: "Read-only PCI sysfs runtime_status telemetry (zero dGPU wakeup; nvidia-smi is never invoked)."

                    PrefRow {
                        icon: "󰢮"
                        iconColor: DisplayService.dgpuStatus === "suspended" ? Theme.green : Theme.yellow
                        title: "Discrete GPU Power State"
                        helperText: "Dynamic PCI sysfs discovery"

                        Rectangle {
                            id: gpuStatusPill
                            readonly property bool isSuspended: DisplayService.dgpuStatus === "suspended"
                            readonly property bool isActive: DisplayService.dgpuStatus === "active"
                            readonly property color pillColor: gpuStatusPill.isSuspended ? Theme.green : (gpuStatusPill.isActive ? Theme.yellow : Theme.overlay1)

                            implicitWidth: gpuPillText.implicitWidth + 16
                            implicitHeight: 24
                            radius: Theme.radiusPill
                            border.width: 0
                            color: Qt.rgba(gpuStatusPill.pillColor.r, gpuStatusPill.pillColor.g, gpuStatusPill.pillColor.b, 0.16)

                            Text {
                                id: gpuPillText
                                anchors.centerIn: parent
                                text: {
                                    if (!DisplayService.dgpuPresent)
                                        return "No dGPU Detected";
                                    if (DisplayService.dgpuStatus === "suspended")
                                        return "Suspended (D3cold)";
                                    if (DisplayService.dgpuStatus === "active")
                                        return "Active";
                                    return DisplayService.dgpuStatus;
                                }
                                font.family: Theme.fontFamilySans
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                color: gpuStatusPill.pillColor
                            }
                        }
                    }
                }
            } // end Right Column
        }

        // =====================================================================
        // LEVEL 2: Display Mode & Color ("display-mode")
        // =====================================================================
        GridLayout {
            visible: pageRoot.activeSubPage === "display-mode"
            Layout.fillWidth: true
            columns: pageRoot.isTwoCol ? 2 : 1
            columnSpacing: 24
            rowSpacing: 20

            // Left Column: Resolution, Refresh Rate, Scale
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

                PrefGroup {
                    title: "Display Mode"
                    inlineDescription: true
                    description: pageRoot.targetMonitor
                        ? (pageRoot.targetMonitor.name + " · " + pageRoot.targetMonitor.description)
                        : "Select a connected display to configure."

                    PrefRow {
                        visible: !pageRoot.targetMonitor
                        icon: "󰍹"
                        iconColor: Theme.subtext0
                        title: "No connected display detected"
                        titleColor: Theme.subtext0
                    }

                    // Monitor Selector Row when multiple displays are connected
                    Rectangle {
                        visible: DisplayService.monitors.length > 1
                        Layout.fillWidth: true
                        implicitHeight: monSwitchCol.implicitHeight + 20
                        color: "transparent"

                        ColumnLayout {
                            id: monSwitchCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            anchors.topMargin: 10
                            spacing: 6

                            Text {
                                text: "Target Display"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Font.DemiBold
                                color: Theme.subtext1
                            }

                            SegmentedTrack {
                                wrap: true
                                maxWidth: monSwitchCol.width

                                Repeater {
                                    model: DisplayService.monitors

                                    delegate: Rectangle {
                                        id: monSelPill
                                        required property var modelData
                                        readonly property bool isSelected: pageRoot.targetMonitor
                                            && pageRoot.targetMonitor.name === monSelPill.modelData.name

                                        implicitWidth: monSelLbl.implicitWidth + 16
                                        implicitHeight: 26
                                        radius: 7
                                        border.width: 0
                                        scale: monSelMouse.pressed ? Theme.pressScale : 1.0
                                        color: monSelPill.isSelected
                                            ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20)
                                            : (monSelMouse.containsMouse
                                                ? Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.50)
                                                : "transparent")

                                        Behavior on scale { Anim { kind: "spatialFast" } }
                                        Behavior on color { CAnim { kind: "effectsFast" } }

                                        Text {
                                            id: monSelLbl
                                            anchors.centerIn: parent
                                            text: monSelPill.modelData.name
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fontSizeXs
                                            font.weight: monSelPill.isSelected ? Font.DemiBold : Font.Medium
                                            color: monSelPill.isSelected ? Theme.accent : (monSelMouse.containsMouse ? Theme.text : Theme.subtext1)
                                        }

                                        MouseArea {
                                            id: monSelMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: pageRoot.openDisplayMode(monSelPill.modelData.name)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Resolution, Refresh Rate, Scale controls
                    Rectangle {
                        visible: Boolean(pageRoot.targetMonitor)
                        Layout.fillWidth: true
                        implicitHeight: modeControlsCol.implicitHeight + 24
                        color: "transparent"

                        Rectangle {
                            visible: DisplayService.monitors.length > 1
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            height: 1
                            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.055)
                        }

                        ColumnLayout {
                            id: modeControlsCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            anchors.topMargin: 12
                            spacing: 14

                            // Resolution Pills
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    text: "Resolution"
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeXs
                                    font.weight: Font.DemiBold
                                    color: Theme.subtext1
                                }

                                SegmentedTrack {
                                    wrap: true
                                    maxWidth: modeControlsCol.width

                                    Repeater {
                                        model: (pageRoot.targetMonitor && pageRoot.targetMonitor.resolutions)
                                            ? pageRoot.targetMonitor.resolutions : []

                                        delegate: Rectangle {
                                            id: resPill
                                            required property var modelData
                                            readonly property bool isActive: pageRoot.targetMonitor
                                                && pageRoot.targetMonitor.width === resPill.modelData.width
                                                && pageRoot.targetMonitor.height === resPill.modelData.height

                                            implicitWidth: resLbl.implicitWidth + 16
                                            implicitHeight: 26
                                            radius: 7
                                            border.width: 0
                                            opacity: DisplayService.modeApplying ? 0.6 : 1.0
                                            scale: resMouse.pressed ? Theme.pressScale : 1.0
                                            color: resPill.isActive
                                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20)
                                                : (resMouse.containsMouse
                                                    ? Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.50)
                                                    : "transparent")

                                            Behavior on scale { Anim { kind: "spatialFast" } }
                                            Behavior on color { CAnim { kind: "effectsFast" } }

                                            Text {
                                                id: resLbl
                                                anchors.centerIn: parent
                                                text: resPill.modelData.label
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fontSizeXs
                                                font.weight: resPill.isActive ? Font.DemiBold : Font.Medium
                                                color: resPill.isActive ? Theme.accent : (resMouse.containsMouse ? Theme.text : Theme.subtext1)
                                            }

                                            MouseArea {
                                                id: resMouse
                                                anchors.fill: parent
                                                enabled: !DisplayService.modeApplying && !resPill.isActive && pageRoot.targetMonitor !== null
                                                hoverEnabled: true
                                                cursorShape: resPill.isActive ? Qt.ArrowCursor : Qt.PointingHandCursor
                                                onClicked: {
                                                    const modes = resPill.modelData.modes;
                                                    const token = (modes && modes.length > 0) ? modes[0].modeToken : "";
                                                    if (token.length > 0 && pageRoot.targetMonitor) {
                                                        DisplayService.applyMonitorMode(
                                                            pageRoot.targetMonitor.name,
                                                            pageRoot.targetMonitor.scale,
                                                            token,
                                                            pageRoot.targetMonitor.transform,
                                                            pageRoot.targetMonitor.vrr
                                                        );
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // Refresh Rate Pills
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    text: pageRoot.targetMonitor
                                        ? ("Refresh Rate (" + pageRoot.targetMonitor.width + "×" + pageRoot.targetMonitor.height + ")")
                                        : "Refresh Rate"
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeXs
                                    font.weight: Font.DemiBold
                                    color: Theme.subtext1
                                }

                                SegmentedTrack {
                                    wrap: true
                                    maxWidth: modeControlsCol.width

                                    Repeater {
                                        model: pageRoot.targetRefreshModes

                                        delegate: Rectangle {
                                            id: hzPill
                                            required property var modelData
                                            readonly property bool isActive: pageRoot.targetMonitor
                                                && Math.abs(pageRoot.targetMonitor.exactRefreshRate - hzPill.modelData.hz) < 1.0

                                            implicitWidth: hzLbl.implicitWidth + 16
                                            implicitHeight: 26
                                            radius: 7
                                            border.width: 0
                                            opacity: DisplayService.modeApplying ? 0.6 : 1.0
                                            scale: hzMouse.pressed ? Theme.pressScale : 1.0
                                            color: hzPill.isActive
                                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20)
                                                : (hzMouse.containsMouse
                                                    ? Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.50)
                                                    : "transparent")

                                            Behavior on scale { Anim { kind: "spatialFast" } }
                                            Behavior on color { CAnim { kind: "effectsFast" } }

                                            Text {
                                                id: hzLbl
                                                anchors.centerIn: parent
                                                text: hzPill.modelData.label
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fontSizeXs
                                                font.weight: hzPill.isActive ? Font.DemiBold : Font.Medium
                                                color: hzPill.isActive ? Theme.accent : (hzMouse.containsMouse ? Theme.text : Theme.subtext1)
                                            }

                                            MouseArea {
                                                id: hzMouse
                                                anchors.fill: parent
                                                enabled: !DisplayService.modeApplying && !hzPill.isActive && pageRoot.targetMonitor !== null
                                                hoverEnabled: true
                                                cursorShape: hzPill.isActive ? Qt.ArrowCursor : Qt.PointingHandCursor
                                                onClicked: DisplayService.applyMonitorMode(
                                                    pageRoot.targetMonitor.name,
                                                    pageRoot.targetMonitor.scale,
                                                    hzPill.modelData.modeToken,
                                                    pageRoot.targetMonitor.transform,
                                                    pageRoot.targetMonitor.vrr
                                                )
                                            }
                                        }
                                    }
                                }
                            }

                            // Display Scale Pills
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    text: "Display Scale"
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeXs
                                    font.weight: Font.DemiBold
                                    color: Theme.subtext1
                                }

                                SegmentedTrack {
                                    wrap: true
                                    maxWidth: modeControlsCol.width

                                    Repeater {
                                        model: pageRoot.scalePresets

                                        delegate: Rectangle {
                                            id: scalePill
                                            required property real modelData
                                            readonly property bool isActive: pageRoot.targetMonitor
                                                && Math.abs(pageRoot.targetMonitor.scale - scalePill.modelData) < 0.03

                                            implicitWidth: scaleLbl.implicitWidth + 16
                                            implicitHeight: 26
                                            radius: 7
                                            border.width: 0
                                            opacity: DisplayService.modeApplying ? 0.6 : 1.0
                                            scale: scaleMouse.pressed ? Theme.pressScale : 1.0
                                            color: scalePill.isActive
                                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20)
                                                : (scaleMouse.containsMouse
                                                    ? Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.50)
                                                    : "transparent")

                                            Behavior on scale { Anim { kind: "spatialFast" } }
                                            Behavior on color { CAnim { kind: "effectsFast" } }

                                            Text {
                                                id: scaleLbl
                                                anchors.centerIn: parent
                                                text: pageRoot.formatScale(scalePill.modelData)
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fontSizeXs
                                                font.weight: scalePill.isActive ? Font.DemiBold : Font.Medium
                                                color: scalePill.isActive ? Theme.accent : (scaleMouse.containsMouse ? Theme.text : Theme.subtext1)
                                            }

                                            MouseArea {
                                                id: scaleMouse
                                                anchors.fill: parent
                                                enabled: !DisplayService.modeApplying && !scalePill.isActive && pageRoot.targetMonitor !== null
                                                hoverEnabled: true
                                                cursorShape: scalePill.isActive ? Qt.ArrowCursor : Qt.PointingHandCursor
                                                onClicked: DisplayService.applyMonitorMode(
                                                    pageRoot.targetMonitor.name,
                                                    scalePill.modelData,
                                                    "",
                                                    pageRoot.targetMonitor.transform,
                                                    pageRoot.targetMonitor.vrr
                                                )
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Right Column: Orientation, VRR & Color Profile
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

                PrefGroup {
                    visible: Boolean(pageRoot.targetMonitor)
                    title: "Orientation & Sync"
                    description: "Rotation transform, adaptive sync (VRR), and active color profile."

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: orientCol.implicitHeight + 24
                        color: "transparent"

                        ColumnLayout {
                            id: orientCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            anchors.topMargin: 12
                            spacing: 14

                            // Rotation (transform) Pills
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    text: "Rotation (Transform)"
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeXs
                                    font.weight: Font.DemiBold
                                    color: Theme.subtext1
                                }

                                SegmentedTrack {
                                    wrap: true
                                    maxWidth: orientCol.width

                                    Repeater {
                                        model: pageRoot.rotationPresets

                                        delegate: Rectangle {
                                            id: rotPill
                                            required property var modelData
                                            readonly property bool isActive: pageRoot.targetMonitor
                                                && pageRoot.targetMonitor.transform === rotPill.modelData.value

                                            implicitWidth: rotLbl.implicitWidth + 16
                                            implicitHeight: 26
                                            radius: 7
                                            border.width: 0
                                            opacity: DisplayService.modeApplying ? 0.6 : 1.0
                                            scale: rotMouse.pressed ? Theme.pressScale : 1.0
                                            color: rotPill.isActive
                                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20)
                                                : (rotMouse.containsMouse
                                                    ? Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.50)
                                                    : "transparent")

                                            Behavior on scale { Anim { kind: "spatialFast" } }
                                            Behavior on color { CAnim { kind: "effectsFast" } }

                                            Text {
                                                id: rotLbl
                                                anchors.centerIn: parent
                                                text: rotPill.modelData.label
                                                font.family: Theme.fontFamilySans
                                                font.pixelSize: Theme.fontSizeXs
                                                font.weight: rotPill.isActive ? Font.DemiBold : Font.Medium
                                                color: rotPill.isActive ? Theme.accent : (rotMouse.containsMouse ? Theme.text : Theme.subtext1)
                                            }

                                            MouseArea {
                                                id: rotMouse
                                                anchors.fill: parent
                                                enabled: !DisplayService.modeApplying && !rotPill.isActive && pageRoot.targetMonitor !== null
                                                hoverEnabled: true
                                                cursorShape: rotPill.isActive ? Qt.ArrowCursor : Qt.PointingHandCursor
                                                onClicked: DisplayService.applyMonitorMode(
                                                    pageRoot.targetMonitor.name,
                                                    pageRoot.targetMonitor.scale,
                                                    "",
                                                    rotPill.modelData.value,
                                                    pageRoot.targetMonitor.vrr
                                                )
                                            }
                                        }
                                    }
                                }
                            }

                            // VRR (Adaptive Sync) Pills
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    text: "VRR (Adaptive Sync)"
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeXs
                                    font.weight: Font.DemiBold
                                    color: Theme.subtext1
                                }

                                SegmentedTrack {
                                    wrap: true
                                    maxWidth: orientCol.width

                                    Repeater {
                                        model: pageRoot.vrrPresets

                                        delegate: Rectangle {
                                            id: vrrPill
                                            required property var modelData
                                            readonly property bool isActive: pageRoot.targetMonitor
                                                && pageRoot.targetMonitor.vrr === vrrPill.modelData.value

                                            implicitWidth: vrrLbl.implicitWidth + 16
                                            implicitHeight: 26
                                            radius: 7
                                            border.width: 0
                                            opacity: DisplayService.modeApplying ? 0.6 : 1.0
                                            scale: vrrMouse.pressed ? Theme.pressScale : 1.0
                                            color: vrrPill.isActive
                                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20)
                                                : (vrrMouse.containsMouse
                                                    ? Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.50)
                                                    : "transparent")

                                            Behavior on scale { Anim { kind: "spatialFast" } }
                                            Behavior on color { CAnim { kind: "effectsFast" } }

                                            Text {
                                                id: vrrLbl
                                                anchors.centerIn: parent
                                                text: vrrPill.modelData.label
                                                font.family: Theme.fontFamilySans
                                                font.pixelSize: Theme.fontSizeXs
                                                font.weight: vrrPill.isActive ? Font.DemiBold : Font.Normal
                                                color: vrrPill.isActive ? Theme.accent : Theme.text
                                            }

                                            MouseArea {
                                                id: vrrMouse
                                                anchors.fill: parent
                                                enabled: !DisplayService.modeApplying && !vrrPill.isActive && pageRoot.targetMonitor !== null
                                                hoverEnabled: true
                                                cursorShape: vrrPill.isActive ? Qt.ArrowCursor : Qt.PointingHandCursor
                                                onClicked: DisplayService.applyMonitorMode(
                                                    pageRoot.targetMonitor.name,
                                                    pageRoot.targetMonitor.scale,
                                                    "",
                                                    pageRoot.targetMonitor.transform,
                                                    vrrPill.modelData.value
                                                )
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    PrefRow {
                        showDivider: true
                        icon: "󰏘"
                        iconColor: Theme.accent
                        title: "Color Management"
                        subtitle: pageRoot.targetMonitor
                            ? ("Preset: " + pageRoot.targetMonitor.cm + " · " + pageRoot.targetMonitor.bitdepth + "-bit · Position " + pageRoot.targetMonitor.x + "," + pageRoot.targetMonitor.y)
                            : ""

                        Text {
                            visible: pageRoot.targetMonitor !== null
                                && DisplayService.hdrSupported
                                && pageRoot.targetMonitor.isExternal
                                && !DisplayService.hdrDisconnected
                            text: DisplayService.hdrActive ? "HDR" : "SDR"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            color: DisplayService.hdrActive ? Theme.accent : Theme.subtext0
                        }

                        PrefSwitch {
                            visible: pageRoot.targetMonitor !== null
                                && DisplayService.hdrSupported
                                && pageRoot.targetMonitor.isExternal
                                && !DisplayService.hdrDisconnected
                            checked: DisplayService.hdrActive
                            busy: DisplayService.hdrBusy
                            onToggled: {
                                if (pageRoot.targetMonitor)
                                    DisplayService.toggleHdr(pageRoot.targetMonitor.name);
                            }
                        }
                    }
                }
            }
        }
    }
}
