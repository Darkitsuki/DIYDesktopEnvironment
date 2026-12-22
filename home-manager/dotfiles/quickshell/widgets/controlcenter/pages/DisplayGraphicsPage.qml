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

    property string expandedMonitor: ""
    readonly property var scalePresets: [1.0, 1.25, 1.5, 1.75, 2.0]

    readonly property bool isTwoCol: pageRoot.width >= 940
    readonly property int sidePad: pageRoot.width < 680 ? 16 : (pageRoot.width >= 1060 ? 32 : 24)

    contentWidth: width
    contentHeight: contentCol.implicitHeight + pageRoot.sidePad * 2
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Component.onCompleted: DisplayService.active = true
    Component.onDestruction: DisplayService.active = false

    function formatScale(val): string {
        const n = Number(val);
        if (isNaN(n))
            return "1.0x";
        if (Math.abs(n - Math.round(n)) < 0.01)
            return n.toFixed(1) + "x";
        return n.toFixed(2).replace(/0$/, "") + "x";
    }

    ColumnLayout {
        id: contentCol
        width: Math.min(pageRoot.width - pageRoot.sidePad * 2, pageRoot.isTwoCol ? 1160 : 720)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: pageRoot.sidePad
        spacing: 20

        GridLayout {
            Layout.fillWidth: true
            columns: pageRoot.isTwoCol ? 2 : 1
            columnSpacing: 24
            rowSpacing: 20

            // Left Column: Connected Displays (with inline Mode & Scale drawer)
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

        // ---------------------------------------------------------------------
        // 1. Connected Displays, Mode & Scale, and HDR
        // ---------------------------------------------------------------------
        PrefGroup {
            title: "Connected Displays"
            description: "Active Hyprland monitors, inline scale/refresh controls, and optional HDR."

            headerAction: [
                Rectangle {
                    implicitWidth: monRefLbl.implicitWidth + 18
                    implicitHeight: 26
                    radius: 8
                    color: monRefMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated
                    border.width: Theme.borderWidth
                    border.color: Theme.glassBorder

                    Text {
                        id: monRefLbl
                        anchors.centerIn: parent
                        text: "󰑐 Refresh"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.subtext1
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

            // Inline 10-second Keep / Revert Safety Banner
            Rectangle {
                visible: DisplayService.modeRevertPending
                Layout.fillWidth: true
                implicitHeight: revertBannerRow.implicitHeight + 20
                color: Qt.rgba(Theme.yellow.r, Theme.yellow.g, Theme.yellow.b, 0.14)

                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 1
                    color: Qt.rgba(Theme.yellow.r, Theme.yellow.g, Theme.yellow.b, 0.35)
                }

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
                            color: keepMouse.containsMouse ? Theme.accentActive : Theme.accent

                            Behavior on scale { Anim { kind: "spatialFast" } }
                            Behavior on color { CAnim { kind: "effectsFast" } }

                            Text {
                                id: keepLbl
                                anchors.centerIn: parent
                                text: "Keep"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Font.DemiBold
                                color: Theme.accentForeground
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
                            radius: Theme.radiusSm
                            scale: revertMouse.pressed ? Theme.pressScale : 1.0
                            color: revertMouse.containsMouse
                                ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.22)
                                : Theme.surfaceElevated
                            border.width: Theme.borderWidth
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
                                color: revertMouse.containsMouse ? Theme.red : Theme.text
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

            PrefRow {
                visible: DisplayService.monitors.length === 0
                title: "Detecting connected displays..."
                titleColor: Theme.subtext0
            }

            Repeater {
                model: DisplayService.monitors

                delegate: ColumnLayout {
                    id: monDelegate
                    required property var modelData
                    required property int index
                    readonly property bool isExpanded: pageRoot.expandedMonitor === monDelegate.modelData.name
                    readonly property bool showHdrSwitch: DisplayService.hdrSupported
                        && monDelegate.modelData.isExternal
                        && !DisplayService.hdrDisconnected

                    Layout.fillWidth: true
                    spacing: 0

                    PrefRow {
                        id: monRow
                        showDivider: monDelegate.index > 0
                        stackOnCompact: true
                        highlighted: monDelegate.modelData.focused
                        icon: monDelegate.modelData.isExternal ? "󰍹" : "󰌢"
                        title: monDelegate.modelData.name + (monDelegate.modelData.focused ? " · Focused" : "")
                        subtitle: monDelegate.modelData.width + "×" + monDelegate.modelData.height +
                            " @ " + monDelegate.modelData.refreshRate + " Hz · Scale " +
                            pageRoot.formatScale(monDelegate.modelData.scale)

                        Text {
                            visible: monDelegate.showHdrSwitch
                            text: DisplayService.hdrActive ? "HDR" : "SDR"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            color: DisplayService.hdrActive ? Theme.accent : Theme.subtext0
                        }

                        PrefSwitch {
                            visible: monDelegate.showHdrSwitch
                            checked: DisplayService.hdrActive
                            busy: DisplayService.hdrBusy
                            onToggled: DisplayService.toggleHdr(monDelegate.modelData.name)
                        }

                        Rectangle {
                            implicitWidth: modeToggleRow.implicitWidth + 16
                            implicitHeight: 28
                            radius: 8
                            scale: modeToggleMouse.pressed ? Theme.pressScale : 1.0
                            color: monDelegate.isExpanded
                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.18)
                                : (modeToggleMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated)
                            border.width: Theme.borderWidth
                            border.color: (monDelegate.isExpanded || modeToggleMouse.containsMouse)
                                ? Theme.accent
                                : Theme.glassBorder

                            Behavior on scale { Anim { kind: "spatialFast" } }
                            Behavior on color { CAnim { kind: "effectsFast" } }
                            Behavior on border.color { CAnim { kind: "effectsFast" } }

                            Row {
                                id: modeToggleRow
                                anchors.centerIn: parent
                                spacing: 5

                                Text {
                                    text: "Mode & Scale"
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeXs
                                    font.weight: Font.Medium
                                    color: monDelegate.isExpanded ? Theme.accent : Theme.subtext1
                                }

                                Text {
                                    text: monDelegate.isExpanded ? "▴" : "▾"
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeXs
                                    color: monDelegate.isExpanded ? Theme.accent : Theme.subtext0
                                }
                            }

                            MouseArea {
                                id: modeToggleMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    pageRoot.expandedMonitor = monDelegate.isExpanded
                                        ? ""
                                        : monDelegate.modelData.name;
                                }
                            }
                        }
                    }

                    // Inline Expandable Mode & Scale Drawer (Flat 1.5-level)
                    Rectangle {
                        visible: monDelegate.isExpanded
                        Layout.fillWidth: true
                        implicitHeight: drawerCol.implicitHeight + 24
                        color: Theme.surfaceElevated

                        Rectangle {
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 1
                            color: Theme.glassBorder
                        }

                        ColumnLayout {
                            id: drawerCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            anchors.topMargin: 12
                            spacing: 12

                            // Scale Presets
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

                                Flow {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Repeater {
                                        model: pageRoot.scalePresets

                                        delegate: Rectangle {
                                            id: scalePill
                                            required property real modelData
                                            readonly property bool isActive: Math.abs(monDelegate.modelData.scale - scalePill.modelData) < 0.03

                                            implicitWidth: scaleLbl.implicitWidth + 18
                                            implicitHeight: 28
                                            radius: Theme.radiusPill
                                            opacity: DisplayService.modeApplying ? 0.6 : 1.0
                                            scale: scaleMouse.pressed ? Theme.pressScale : 1.0
                                            color: scalePill.isActive
                                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22)
                                                : (scaleMouse.containsMouse ? Theme.surfaceHover : Theme.surface0)
                                            border.width: Theme.borderWidth
                                            border.color: scalePill.isActive ? Theme.accent : Theme.glassBorder

                                            Behavior on scale { Anim { kind: "spatialFast" } }
                                            Behavior on color { CAnim { kind: "effectsFast" } }

                                            Text {
                                                id: scaleLbl
                                                anchors.centerIn: parent
                                                text: pageRoot.formatScale(scalePill.modelData)
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fontSizeXs
                                                font.weight: scalePill.isActive ? Font.DemiBold : Font.Normal
                                                color: scalePill.isActive ? Theme.accent : Theme.text
                                            }

                                            MouseArea {
                                                id: scaleMouse
                                                anchors.fill: parent
                                                enabled: !DisplayService.modeApplying && !scalePill.isActive
                                                hoverEnabled: true
                                                cursorShape: scalePill.isActive ? Qt.ArrowCursor : Qt.PointingHandCursor
                                                onClicked: DisplayService.applyMonitorMode(
                                                    monDelegate.modelData.name,
                                                    scalePill.modelData,
                                                    ""
                                                )
                                            }
                                        }
                                    }
                                }
                            }

                            // Refresh Rate Presets (dynamic from availableModes matching current resolution)
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    text: "Refresh Rate (" + monDelegate.modelData.width + "×" + monDelegate.modelData.height + ")"
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeXs
                                    font.weight: Font.DemiBold
                                    color: Theme.subtext1
                                }

                                Text {
                                    visible: !monDelegate.modelData.refreshModes || monDelegate.modelData.refreshModes.length === 0
                                    text: "No alternate refresh rates reported for current resolution."
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeXs
                                    color: Theme.subtext0
                                }

                                Flow {
                                    visible: monDelegate.modelData.refreshModes && monDelegate.modelData.refreshModes.length > 0
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Repeater {
                                        model: monDelegate.modelData.refreshModes || []

                                        delegate: Rectangle {
                                            id: hzPill
                                            required property var modelData
                                            readonly property bool isActive: Math.abs(monDelegate.modelData.exactRefreshRate - hzPill.modelData.hz) < 1.0

                                            implicitWidth: hzLbl.implicitWidth + 18
                                            implicitHeight: 28
                                            radius: Theme.radiusPill
                                            opacity: DisplayService.modeApplying ? 0.6 : 1.0
                                            scale: hzMouse.pressed ? Theme.pressScale : 1.0
                                            color: hzPill.isActive
                                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22)
                                                : (hzMouse.containsMouse ? Theme.surfaceHover : Theme.surface0)
                                            border.width: Theme.borderWidth
                                            border.color: hzPill.isActive ? Theme.accent : Theme.glassBorder

                                            Behavior on scale { Anim { kind: "spatialFast" } }
                                            Behavior on color { CAnim { kind: "effectsFast" } }

                                            Text {
                                                id: hzLbl
                                                anchors.centerIn: parent
                                                text: hzPill.modelData.label
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fontSizeXs
                                                font.weight: hzPill.isActive ? Font.DemiBold : Font.Normal
                                                color: hzPill.isActive ? Theme.accent : Theme.text
                                            }

                                            MouseArea {
                                                id: hzMouse
                                                anchors.fill: parent
                                                enabled: !DisplayService.modeApplying && !hzPill.isActive
                                                hoverEnabled: true
                                                cursorShape: hzPill.isActive ? Qt.ArrowCursor : Qt.PointingHandCursor
                                                onClicked: DisplayService.applyMonitorMode(
                                                    monDelegate.modelData.name,
                                                    monDelegate.modelData.scale,
                                                    hzPill.modelData.modeToken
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
        }
            } // end Left Column

            // Right Column: Night Light, Brightness, Hybrid Graphics
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 20

        // ---------------------------------------------------------------------
        // 2. Night Light Group (hyprsunset / wlsunset)
        // ---------------------------------------------------------------------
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

        // ---------------------------------------------------------------------
        // 3. Brightness Group
        // ---------------------------------------------------------------------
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
                    color: ddcRefMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceElevated
                    border.width: Theme.borderWidth
                    border.color: Theme.glassBorder

                    Text {
                        anchors.centerIn: parent
                        text: "󰑐"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSm
                        color: Theme.subtext1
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

        // ---------------------------------------------------------------------
        // 4. Hybrid Graphics Telemetry (Read-Only, D3cold-Safe Sysfs)
        // ---------------------------------------------------------------------
        PrefGroup {
            title: "Hybrid Graphics"
            description: "Read-only PCI sysfs runtime_status telemetry (zero dGPU wakeup; nvidia-smi is never invoked)."

            PrefRow {
                icon: "󰢮"
                iconColor: DisplayService.dgpuStatus === "suspended" ? Theme.green : Theme.yellow
                title: "Discrete GPU Power State"
                subtitle: "Dynamic PCI sysfs discovery"

                Rectangle {
                    id: gpuStatusPill
                    readonly property bool isSuspended: DisplayService.dgpuStatus === "suspended"
                    readonly property bool isActive: DisplayService.dgpuStatus === "active"
                    readonly property color pillColor: gpuStatusPill.isSuspended ? Theme.green : (gpuStatusPill.isActive ? Theme.yellow : Theme.overlay1)

                    implicitWidth: gpuPillText.implicitWidth + 16
                    implicitHeight: 24
                    radius: Theme.radiusPill
                    color: Qt.rgba(gpuStatusPill.pillColor.r, gpuStatusPill.pillColor.g, gpuStatusPill.pillColor.b, 0.16)
                    border.width: 1
                    border.color: Qt.rgba(gpuStatusPill.pillColor.r, gpuStatusPill.pillColor.g, gpuStatusPill.pillColor.b, 0.45)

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
        } // end Adaptive GridLayout
    }
}
