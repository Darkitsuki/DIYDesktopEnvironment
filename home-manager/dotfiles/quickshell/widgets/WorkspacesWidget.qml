pragma ComponentBehavior: Bound

import Quickshell.Hyprland
import QtQuick
import QtQuick.Layouts
import ".."

Rectangle {
    id: root

    required property string screenName

    readonly property var targetMonitor: {
        const mons = Hyprland.monitors.values;
        for (let i = 0; i < mons.length; i++) {
            if (mons[i] && mons[i].name === root.screenName)
                return mons[i];
        }
        return null;
    }

    readonly property int activeWorkspaceId: {
        if (targetMonitor && targetMonitor.activeWorkspace)
            return targetMonitor.activeWorkspace.id;
        if (Hyprland.focusedWorkspace)
            return Hyprland.focusedWorkspace.id;
        return 1;
    }

    readonly property var workspaceItems: {
        const workspaces = Hyprland.workspaces.values;
        const byId = {};
        const ids = {};

        for (let i = 0; i < workspaces.length; i++) {
            const ws = workspaces[i];
            if (!ws || ws.id <= 0)
                continue;
            byId[ws.id] = ws;
            if (!ws.monitor || ws.monitor.name === root.screenName)
                ids[ws.id] = true;
        }

        // Persistent workspaces 1..5 unless explicitly assigned to another monitor
        for (let p = 1; p <= 5; p++) {
            const existing = byId[p];
            if (!existing || !existing.monitor || existing.monitor.name === root.screenName)
                ids[p] = true;
        }

        const sortedIds = Object.keys(ids).map(k => parseInt(k, 10)).sort((a, b) => a - b);
        const result = [];
        for (let j = 0; j < sortedIds.length; j++) {
            const id = sortedIds[j];
            const wsObj = byId[id] || null;
            result.push({
                id: id,
                active: id === root.activeWorkspaceId,
                populated: wsObj !== null,
                urgent: wsObj ? wsObj.urgent : false
            });
        }
        return result;
    }

    function switchWorkspace(target) {
        if (typeof target === "number")
            Hyprland.dispatch("hl.dsp.focus({ workspace = " + target + " })");
        else
            Hyprland.dispatch("hl.dsp.focus({ workspace = \"" + target + "\" })");
    }

    property real trailStart: 0
    property real trailEnd: 0
    property bool trailInitialized: false
    property int startAnimDuration: Theme.animSpatial
    property int endAnimDuration: Theme.animSpatial

    Behavior on trailStart {
        enabled: root.trailInitialized
        Anim {
            kind: "spatial"
            duration: root.startAnimDuration
        }
    }

    Behavior on trailEnd {
        enabled: root.trailInitialized
        Anim {
            kind: "spatial"
            duration: root.endAnimDuration
        }
    }

    function syncTrail() {
        let activeIdx = -1;
        for (let i = 0; i < root.workspaceItems.length; i++) {
            if (root.workspaceItems[i].active) {
                activeIdx = i;
                break;
            }
        }
        if (activeIdx < 0 || activeIdx >= wsRepeater.count)
            return;
        const item = wsRepeater.itemAt(activeIdx);
        if (!item || item.width <= 0)
            return;

        const targetStart = item.x;
        const targetEnd = item.x + item.width;

        if (!root.trailInitialized) {
            root.trailStart = targetStart;
            root.trailEnd = targetEnd;
            root.trailInitialized = true;
            return;
        }

        const leading = Theme.animSpatial;
        const trailing = Math.round(Theme.animSpatial * 1.45);
        if (targetStart > root.trailStart + 0.5) {
            root.endAnimDuration = leading;
            root.startAnimDuration = trailing;
        } else if (targetStart < root.trailStart - 0.5) {
            root.startAnimDuration = leading;
            root.endAnimDuration = trailing;
        } else {
            root.startAnimDuration = leading;
            root.endAnimDuration = leading;
        }
        root.trailStart = targetStart;
        root.trailEnd = targetEnd;
    }

    onActiveWorkspaceIdChanged: Qt.callLater(root.syncTrail)
    onWorkspaceItemsChanged: Qt.callLater(root.syncTrail)
    Component.onCompleted: Qt.callLater(root.syncTrail)

    implicitHeight: Theme.pillHeight
    implicitWidth: wsRow.implicitWidth + Theme.spaceSm * 2
    radius: Theme.radiusLg
    color: Theme.surfaceTranslucent
    border.width: Theme.borderWidth
    border.color: Theme.glassBorder

    Behavior on implicitWidth {
        Anim { kind: "spatial" }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        property var wsWheelState: ({ accum: 0 })
        onWheel: function(wheel) {
            const step = Theme.consumeWheelStep(wsWheelState, wheel);
            if (step < 0)
                root.switchWorkspace("e+1");
            else if (step > 0)
                root.switchWorkspace("e-1");
        }
    }

    Rectangle {
        id: activeTrail
        z: 0
        anchors.verticalCenter: parent.verticalCenter
        x: wsRow.x + root.trailStart
        width: Math.max(0, root.trailEnd - root.trailStart)
        height: 22
        radius: Theme.radiusMd
        color: Theme.accentActive
        visible: root.trailInitialized && width > 0
    }

    RowLayout {
        id: wsRow
        z: 1
        anchors.centerIn: parent
        spacing: Theme.spaceXs

        Repeater {
            id: wsRepeater
            model: root.workspaceItems

            delegate: Rectangle {
                id: wsPill
                required property var modelData

                readonly property bool isActive: modelData.active
                readonly property bool isPopulated: modelData.populated
                readonly property bool isUrgent: modelData.urgent
                readonly property bool hovered: wsMouse.containsMouse

                onXChanged: if (isActive) Qt.callLater(root.syncTrail)
                onWidthChanged: if (isActive) Qt.callLater(root.syncTrail)

                implicitHeight: 22
                implicitWidth: isActive ? 34 : 24
                radius: Theme.radiusMd
                scale: wsMouse.pressed ? Theme.pressScale : 1.0

                color: {
                    if (isActive)
                        return "transparent";
                    if (isUrgent)
                        return Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.28);
                    if (hovered)
                        return Theme.surfaceHover;
                    return "transparent";
                }

                border.width: Theme.borderWidth
                border.color: {
                    if (isUrgent && !isActive)
                        return Theme.red;
                    if (isActive)
                        return "transparent";
                    if (hovered)
                        return Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45);
                    return "transparent";
                }

                Behavior on implicitWidth {
                    Anim { kind: "spatialFast" }
                }

                Behavior on scale {
                    Anim { kind: "spatialFast" }
                }

                Behavior on color {
                    CAnim { kind: "effects" }
                }

                Behavior on border.color {
                    CAnim { kind: "effects" }
                }

                Text {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: (wsPill.isPopulated && !wsPill.isActive) ? -1 : 0
                    text: wsPill.modelData.id.toString()
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeMd
                    font.weight: wsPill.isActive ? Font.Bold : (wsPill.isPopulated ? Font.DemiBold : Font.Normal)
                    color: {
                        if (wsPill.isActive)
                            return Theme.accentForeground;
                        if (wsPill.isUrgent)
                            return Theme.red;
                        if (wsPill.hovered)
                            return Theme.accent;
                        if (wsPill.isPopulated)
                            return Theme.text;
                        return Theme.overlay0;
                    }

                    Behavior on color {
                        CAnim { kind: "effects" }
                    }
                }

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 2
                    width: 4
                    height: 2
                    radius: 1
                    opacity: (wsPill.isPopulated && !wsPill.isActive) ? 1.0 : 0.0
                    color: wsPill.isUrgent ? Theme.red : (wsPill.hovered ? Theme.accent : Theme.subtext0)

                    Behavior on opacity {
                        Anim { kind: "effectsFast" }
                    }

                    Behavior on color {
                        CAnim { kind: "effects" }
                    }
                }

                MouseArea {
                    id: wsMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.switchWorkspace(wsPill.modelData.id)
                }
            }
        }
    }
}
