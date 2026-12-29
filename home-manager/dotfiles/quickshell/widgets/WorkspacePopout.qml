pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import ".."

PanelWindow {
    id: root

    required property var modelData
    property var barWindow: null

    property bool isOpen: false
    property bool wasOpen: false
    property string targetKey: ""
    property string workspaceLabel: ""
    property bool isScratchpad: false
    property var clients: []
    property real anchorCenterX: 0

    property bool pillHovered: false

    property string pendingKey: ""
    property string pendingLabel: ""
    property bool pendingScratchpad: false
    property var pendingClients: []
    property real pendingAnchorX: 0

    readonly property string screenName: (modelData && modelData.name) ? modelData.name : ""

    readonly property var targetMonitor: {
        const mons = Hyprland.monitors.values;
        for (let i = 0; i < mons.length; i++) {
            if (mons[i] && mons[i].name === root.screenName)
                return mons[i];
        }
        return null;
    }

    readonly property bool hasFullscreen: {
        if (targetMonitor && targetMonitor.activeWorkspace)
            return !!targetMonitor.activeWorkspace.hasFullscreen;
        if (Hyprland.focusedWorkspace)
            return !!Hyprland.focusedWorkspace.hasFullscreen;
        return false;
    }

    onHasFullscreenChanged: {
        if (hasFullscreen)
            root.closeImmediate();
    }

    function computeAnchorX(triggerItem) {
        if (triggerItem) {
            const pt = triggerItem.mapToItem(null, triggerItem.width / 2, 0);
            return pt.x;
        }
        return root.anchorCenterX;
    }

    function applyOpen(key, label, scratchpad, clientList, anchorX) {
        root.targetKey = key;
        root.workspaceLabel = label;
        root.isScratchpad = scratchpad;
        root.clients = clientList;
        root.anchorCenterX = anchorX;
        root.isOpen = true;
        if (!root.wasOpen) {
            Qt.callLater(() => {
                if (root.isOpen)
                    root.wasOpen = true;
            });
        }
    }

    function scheduleOpen(key, label, scratchpad, clientList, triggerItem) {
        if (root.hasFullscreen || !clientList || clientList.length === 0) {
            root.closeImmediate();
            return;
        }
        const ax = root.computeAnchorX(triggerItem);
        root.pillHovered = true;
        closeTimer.stop();

        if (root.isOpen) {
            openTimer.stop();
            root.applyOpen(key, label, scratchpad, clientList, ax);
            return;
        }

        root.pendingKey = key;
        root.pendingLabel = label;
        root.pendingScratchpad = scratchpad;
        root.pendingClients = clientList;
        root.pendingAnchorX = ax;
        openTimer.restart();
    }

    function notifyPillExited(key) {
        if (openTimer.running && root.pendingKey === key)
            openTimer.stop();
        root.pillHovered = false;
        if (root.isOpen && !cardHover.hovered)
            closeTimer.restart();
    }

    function updateClientsForKey(key, clientList) {
        const list = clientList || [];
        if (root.isOpen && root.targetKey === key) {
            if (list.length === 0)
                root.closeImmediate();
            else
                root.clients = list;
        }
        if (openTimer.running && root.pendingKey === key) {
            if (list.length === 0)
                openTimer.stop();
            else
                root.pendingClients = list;
        }
    }

    function closeImmediate() {
        openTimer.stop();
        closeTimer.stop();
        root.pillHovered = false;
        root.isOpen = false;
        root.targetKey = "";
    }

    function focusWindow(address) {
        if (!address || address.length === 0)
            return;
        Hyprland.dispatch("hl.dsp.focus({ window = \"address:" + address + "\" })");
        root.closeImmediate();
    }

    function closeWindow(address) {
        if (!address || address.length === 0)
            return;
        Hyprland.dispatch("hl.dsp.window.close({ window = \"address:" + address + "\" })");
    }

    onVisibleChanged: {
        if (!root.visible)
            root.wasOpen = false;
    }

    Timer {
        id: openTimer
        interval: 200
        repeat: false
        onTriggered: {
            if (root.pillHovered && root.pendingClients && root.pendingClients.length > 0) {
                root.applyOpen(
                    root.pendingKey,
                    root.pendingLabel,
                    root.pendingScratchpad,
                    root.pendingClients,
                    root.pendingAnchorX
                );
            }
        }
    }

    Timer {
        id: closeTimer
        interval: 240
        repeat: false
        onTriggered: {
            if (!root.pillHovered && !cardHover.hovered) {
                root.isOpen = false;
                root.targetKey = "";
            }
        }
    }

    screen: modelData
    implicitWidth: root.barWindow && root.barWindow.width > 0 ? Math.min(root.barWindow.width, 960) : 960
    implicitHeight: 420
    color: "transparent"

    WlrLayershell.namespace: "quickshell-ws-popout"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors {
        top: true
        left: true
    }

    margins {
        top: Theme.barMargin + Theme.barHeight + 4
        left: 10
    }

    visible: root.isOpen || popoutCard.opacity > 0.01

    mask: Region {
        item: popoutCard
    }

    Rectangle {
        id: popoutCard

        readonly property real cardWidth: 284
        readonly property real maxListHeight: 300

        x: Math.max(0, Math.min(root.width - width, root.anchorCenterX - width / 2))
        y: 0
        width: cardWidth
        height: contentCol.implicitHeight + Theme.spaceMd * 2
        radius: Theme.radiusLg
        color: Theme.surfaceElevated
        border.width: 0
        clip: true

        opacity: root.isOpen ? 1.0 : 0.0
        scale: root.isOpen ? 1.0 : 0.96
        transformOrigin: Item.Top

        Behavior on x {
            enabled: root.wasOpen
            Anim { kind: "spatial" }
        }
        Behavior on height {
            enabled: root.wasOpen
            Anim { kind: "spatial" }
        }
        Behavior on opacity {
            Anim { kind: "effects" }
        }
        Behavior on scale {
            Anim { kind: "spatialFast" }
        }

        transform: Translate {
            y: root.isOpen ? 0 : -8

            Behavior on y {
                Anim { kind: "spatialFast" }
            }
        }

        HoverHandler {
            id: cardHover
            onHoveredChanged: {
                if (hovered)
                    closeTimer.stop();
                else if (root.isOpen && !root.pillHovered)
                    closeTimer.restart();
            }
        }

        ColumnLayout {
            id: contentCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Theme.spaceMd
            spacing: Theme.spaceSm

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.spaceXs

                Text {
                    text: root.isScratchpad ? "󰠮" : "󰖯"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeMd
                    color: root.isScratchpad ? Theme.mauve : Theme.accent
                }

                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: root.isScratchpad ? "Scratchpad" : ("Workspace " + root.workspaceLabel)
                    font.family: Theme.fontFamilySans
                    font.pixelSize: Theme.fontSizeMd
                    font.weight: Font.DemiBold
                    color: root.isScratchpad ? Theme.mauve : Theme.text
                }

                Rectangle {
                    implicitWidth: countText.implicitWidth + Theme.spaceSm
                    implicitHeight: 18
                    radius: Theme.radiusPill
                    color: Theme.surface0

                    Text {
                        id: countText
                        anchors.centerIn: parent
                        text: root.clients.length.toString()
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: Font.Bold
                        color: root.isScratchpad ? Theme.mauve : Theme.accent
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 1
                color: Theme.surface1
            }

            Flickable {
                id: listFlick
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(windowListCol.implicitHeight, popoutCard.maxListHeight)
                contentWidth: width
                contentHeight: windowListCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                interactive: contentHeight > height

                ColumnLayout {
                    id: windowListCol
                    width: listFlick.width
                    spacing: Theme.spaceXs

                    Repeater {
                        model: root.clients

                        delegate: Rectangle {
                            id: winRow
                            required property var modelData

                            readonly property bool isActiveWin: !!modelData.active
                            readonly property bool hovered: rowMouse.containsMouse

                            Layout.fillWidth: true
                            implicitHeight: 30
                            radius: Theme.radiusSm
                            scale: rowMouse.pressed ? Theme.pressScale : 1.0

                            color: {
                                if (hovered)
                                    return Theme.surfaceHover;
                                if (isActiveWin)
                                    return Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.18);
                                return "transparent";
                            }

                            border.width: 0

                            Behavior on scale {
                                Anim { kind: "spatialFast" }
                            }
                            Behavior on color {
                                CAnim { kind: "effectsFast" }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: Theme.spaceSm
                                anchors.rightMargin: Theme.spaceSm
                                spacing: Theme.spaceSm

                                Text {
                                    text: winRow.modelData.icon || "󰣆"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeMd
                                    color: winRow.isActiveWin
                                        ? (root.isScratchpad ? Theme.mauve : Theme.accent)
                                        : (winRow.hovered ? Theme.accent : Theme.subtext1)

                                    Behavior on color {
                                        CAnim { kind: "effectsFast" }
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: {
                                        const t = winRow.modelData.title || "";
                                        const c = winRow.modelData.className || "";
                                        return t.length > 0 ? t : (c.length > 0 ? c : "Window");
                                    }
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeSm
                                    font.weight: winRow.isActiveWin ? Font.DemiBold : Font.Normal
                                    color: winRow.isActiveWin || winRow.hovered ? Theme.text : Theme.subtext1

                                    Behavior on color {
                                        CAnim { kind: "effectsFast" }
                                    }
                                }
                            }

                            MouseArea {
                                id: rowMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                onClicked: function(mouse) {
                                    if (mouse.button === Qt.LeftButton)
                                        root.focusWindow(winRow.modelData.address);
                                    else if (mouse.button === Qt.MiddleButton)
                                        root.closeWindow(winRow.modelData.address);
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
