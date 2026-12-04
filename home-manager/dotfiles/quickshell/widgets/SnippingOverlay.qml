pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Wayland
import QtQuick
import ".."

PanelWindow {
    id: root

    required property var modelData
    required property var controller

    property bool isDragging: false
    property real dragStartX: 0
    property real dragStartY: 0
    property real dragCurrentX: 0
    property real dragCurrentY: 0
    property real hoverX: -1
    property real hoverY: -1
    property int hoveredPillIndex: -1

    readonly property string screenName: (modelData && modelData.name) ? modelData.name : ""

    readonly property bool isFocusedScreen: {
        if (root.controller.focusedMonitorName !== "")
            return root.screenName === root.controller.focusedMonitorName;
        const screens = Quickshell.screens;
        if (screens && screens.length > 0 && screens[0])
            return root.screenName === screens[0].name;
        return true;
    }

    readonly property var monitorInfo: {
        const list = root.controller.monitorList;
        if (list) {
            for (let i = 0; i < list.length; i++) {
                if (list[i].name === root.screenName)
                    return list[i];
            }
        }
        return {
            name: root.screenName,
            x: (modelData && modelData.x !== undefined) ? modelData.x : 0,
            y: (modelData && modelData.y !== undefined) ? modelData.y : 0,
            logicalW: root.width,
            logicalH: root.height,
            activeWorkspaceId: -1
        };
    }

    readonly property var hoveredWindowRect: {
        if (!root.controller.isOpen || root.controller.activeMode !== "window")
            return null;
        if (root.hoverX < 0 || root.hoverY < 0)
            return null;

        const mon = root.monitorInfo;
        const gx = mon.x + root.hoverX;
        const gy = mon.y + root.hoverY;
        const wins = root.controller.windowList;
        if (!wins)
            return null;

        for (let i = 0; i < wins.length; i++) {
            const w = wins[i];
            if (mon.activeWorkspaceId >= 0 && w.workspaceId !== mon.activeWorkspaceId)
                continue;
            if (gx >= w.x && gx <= w.x + w.w && gy >= w.y && gy <= w.y + w.h) {
                const x1 = Math.max(mon.x, w.x);
                const y1 = Math.max(mon.y, w.y);
                const x2 = Math.min(mon.x + root.width, w.x + w.w);
                const y2 = Math.min(mon.y + root.height, w.y + w.h);
                if (x2 <= x1 || y2 <= y1)
                    continue;
                const gw = Math.round(x2 - x1);
                const gh = Math.round(y2 - y1);
                return {
                    localX: x1 - mon.x,
                    localY: y1 - mon.y,
                    w: gw,
                    h: gh,
                    globalGeom: Math.round(x1) + "," + Math.round(y1) + " " + gw + "x" + gh
                };
            }
        }
        return null;
    }

    readonly property var activeSelectionRect: {
        if (!root.controller.isOpen)
            return null;
        const mode = root.controller.activeMode;
        if (mode === "region" && root.isDragging) {
            const sx = Math.min(root.dragStartX, root.dragCurrentX);
            const sy = Math.min(root.dragStartY, root.dragCurrentY);
            const sw = Math.abs(root.dragCurrentX - root.dragStartX);
            const sh = Math.abs(root.dragCurrentY - root.dragStartY);
            return { x: sx, y: sy, w: sw, h: sh };
        }
        if (mode === "window" && root.hoveredWindowRect !== null) {
            return {
                x: root.hoveredWindowRect.localX,
                y: root.hoveredWindowRect.localY,
                w: root.hoveredWindowRect.w,
                h: root.hoveredWindowRect.h
            };
        }
        if (mode === "screen" && (canvasMouse.containsMouse || (root.hoverX >= 0 && root.hoverY >= 0))) {
            return { x: 0, y: 0, w: root.width, h: root.height };
        }
        if (mode === "full") {
            return { x: 0, y: 0, w: root.width, h: root.height };
        }
        return null;
    }

    Connections {
        target: root.controller
        function onActiveModeChanged() {
            root.isDragging = false;
        }
        function onIsOpenChanged() {
            if (root.controller.isOpen) {
                root.applyInitialCursor();
                if (root.isFocusedScreen) {
                    keyScope.forceActiveFocus();
                    focusTimer.restart();
                }
            } else {
                root.resetInteractionState();
            }
        }
    }

    function applyInitialCursor() {
        const cx = root.controller.initialCursorX;
        const cy = root.controller.initialCursorY;
        const mon = root.monitorInfo;
        if (cx >= mon.x && cx <= mon.x + root.width && cy >= mon.y && cy <= mon.y + root.height) {
            root.hoverX = cx - mon.x;
            root.hoverY = cy - mon.y;
        }
    }

    function resetInteractionState() {
        root.isDragging = false;
        root.dragStartX = 0;
        root.dragStartY = 0;
        root.dragCurrentX = 0;
        root.dragCurrentY = 0;
        root.hoverX = -1;
        root.hoverY = -1;
        root.hoveredPillIndex = -1;
    }

    onVisibleChanged: {
        if (visible && root.controller.isOpen) {
            applyInitialCursor();
            if (root.isFocusedScreen) {
                keyScope.forceActiveFocus();
                focusTimer.restart();
            }
        } else {
            resetInteractionState();
        }
    }

    Timer {
        id: focusTimer
        interval: 16
        repeat: false
        onTriggered: {
            if (root.visible && root.controller.isOpen && root.isFocusedScreen)
                keyScope.forceActiveFocus();
        }
    }

    screen: modelData
    visible: !root.controller.forceHideNow && (root.controller.isOpen || root.controller.isPreCapturing)
    color: "transparent"

    WlrLayershell.namespace: "quickshell-snipping"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: (root.controller.isOpen && root.isFocusedScreen)
        ? WlrKeyboardFocus.Exclusive
        : (root.controller.isOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None)
    WlrLayershell.exclusionMode: ExclusionMode.Ignore

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: true

        Keys.onEscapePressed: function(event) {
            event.accepted = true;
            root.controller.closeOverlay();
        }

        Keys.onLeftPressed: function(event) {
            event.accepted = true;
            root.controller.stepMode(-1);
        }

        Keys.onBacktabPressed: function(event) {
            event.accepted = true;
            root.controller.stepMode(-1);
        }

        Keys.onRightPressed: function(event) {
            event.accepted = true;
            root.controller.stepMode(1);
        }

        Keys.onTabPressed: function(event) {
            event.accepted = true;
            root.controller.stepMode(1);
        }

        Keys.onPressed: function(event) {
            if (event.key === Qt.Key_H) {
                event.accepted = true;
                root.controller.stepMode(-1);
            } else if (event.key === Qt.Key_L) {
                event.accepted = true;
                root.controller.stepMode(1);
            } else if (event.key === Qt.Key_1) {
                event.accepted = true;
                root.controller.setMode("region");
            } else if (event.key === Qt.Key_2) {
                event.accepted = true;
                root.controller.setMode("window");
            } else if (event.key === Qt.Key_3) {
                event.accepted = true;
                root.controller.setMode("screen");
            } else if (event.key === Qt.Key_4) {
                event.accepted = true;
                root.controller.setMode("full");
            }
        }

        // Force a minimal surface buffer commit during pre-capture so BlankCursor takes pointer focus before grim -t ppm.
        Rectangle {
            width: 1
            height: 1
            color: "#01000000"
            visible: root.controller.isPreCapturing && !root.controller.isOpen
        }

        // Full-screen dim scrim when no active cutout is shown.
        Rectangle {
            anchors.fill: parent
            visible: root.controller.isOpen && root.activeSelectionRect === null
            color: "#7311111b"
        }

        // 4-rect scrim surrounding the active selection/window/screen cutout + border.
        Item {
            anchors.fill: parent
            visible: root.controller.isOpen && root.activeSelectionRect !== null

            readonly property real sx: root.activeSelectionRect ? root.activeSelectionRect.x : 0
            readonly property real sy: root.activeSelectionRect ? root.activeSelectionRect.y : 0
            readonly property real sw: root.activeSelectionRect ? root.activeSelectionRect.w : 0
            readonly property real sh: root.activeSelectionRect ? root.activeSelectionRect.h : 0

            Rectangle {
                x: 0
                y: 0
                width: parent.width
                height: Math.max(0, parent.sy)
                color: "#7311111b"
            }

            Rectangle {
                x: 0
                y: parent.sy + parent.sh
                width: parent.width
                height: Math.max(0, parent.height - (parent.sy + parent.sh))
                color: "#7311111b"
            }

            Rectangle {
                x: 0
                y: parent.sy
                width: Math.max(0, parent.sx)
                height: parent.sh
                color: "#7311111b"
            }

            Rectangle {
                x: parent.sx + parent.sw
                y: parent.sy
                width: Math.max(0, parent.width - (parent.sx + parent.sw))
                height: parent.sh
                color: "#7311111b"
            }

            Rectangle {
                x: parent.sx
                y: parent.sy
                width: parent.sw
                height: parent.sh
                color: root.controller.activeMode === "region" ? "transparent" : "#1489b4fa"
                border.width: 2
                border.color: Theme.accent
            }
        }

        // Direct interactive capture canvas behind the 4-icon floating pill.
        MouseArea {
            id: canvasMouse
            anchors.fill: parent
            enabled: root.controller.isOpen || root.controller.isPreCapturing
            hoverEnabled: true
            preventStealing: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: (root.controller.isOpen && !root.controller.forceHideNow) ? Qt.CrossCursor : Qt.BlankCursor

            onPressed: function(mouse) {
                if (!root.controller.isOpen)
                    return;
                if (mouse.button === Qt.RightButton) {
                    root.isDragging = false;
                    root.controller.closeOverlay();
                    return;
                }
                if (mouse.button === Qt.LeftButton && root.controller.activeMode === "region") {
                    root.dragStartX = mouse.x;
                    root.dragStartY = mouse.y;
                    root.dragCurrentX = mouse.x;
                    root.dragCurrentY = mouse.y;
                    root.isDragging = true;
                }
            }

            onPositionChanged: function(mouse) {
                root.hoverX = mouse.x;
                root.hoverY = mouse.y;
                if (root.isDragging) {
                    root.dragCurrentX = Math.max(0, Math.min(root.width, mouse.x));
                    root.dragCurrentY = Math.max(0, Math.min(root.height, mouse.y));
                }
            }

            onExited: {
                if (!root.isDragging) {
                    root.hoverX = -1;
                    root.hoverY = -1;
                }
            }

            onReleased: function(mouse) {
                if (!root.controller.isOpen || mouse.button !== Qt.LeftButton)
                    return;

                const mode = root.controller.activeMode;
                if (mode === "region") {
                    if (!root.isDragging)
                        return;
                    root.isDragging = false;
                    root.dragCurrentX = Math.max(0, Math.min(root.width, mouse.x));
                    root.dragCurrentY = Math.max(0, Math.min(root.height, mouse.y));
                    const sx = Math.min(root.dragStartX, root.dragCurrentX);
                    const sy = Math.min(root.dragStartY, root.dragCurrentY);
                    const dragW = Math.abs(root.dragCurrentX - root.dragStartX);
                    const dragH = Math.abs(root.dragCurrentY - root.dragStartY);
                    if (dragW < 8 || dragH < 8) {
                        root.controller.closeOverlay();
                        return;
                    }

                    const mon = root.monitorInfo;
                    const gx = Math.round(mon.x + sx);
                    const gy = Math.round(mon.y + sy);
                    const gw = Math.round(dragW);
                    const gh = Math.round(dragH);
                    root.controller.triggerCapture("capture-region", gx + "," + gy + " " + gw + "x" + gh);
                } else if (mode === "window") {
                    const win = root.hoveredWindowRect;
                    if (win)
                        root.controller.triggerCapture("capture-region", win.globalGeom);
                } else if (mode === "screen") {
                    if (root.screenName !== "")
                        root.controller.triggerCapture("capture-screen", root.screenName);
                } else if (mode === "full") {
                    root.controller.triggerCapture("capture-full", "");
                }
            }

            onCanceled: {
                root.isDragging = false;
            }
        }

        // Compact 4-icon floating mode selector bar on the focused monitor.
        Rectangle {
            id: pillCard
            visible: root.controller.isOpen && root.isFocusedScreen
            anchors.top: parent.top
            anchors.topMargin: 56
            anchors.horizontalCenter: parent.horizontalCenter
            implicitWidth: pillRow.implicitWidth + 12
            implicitHeight: pillRow.implicitHeight + 12
            radius: Theme.radiusLg
            color: Theme.baseTranslucent
            border.width: Theme.borderWidth
            border.color: Theme.surface1

            // Absorb pointer clicks/hovers on pill padding so they never hit canvasMouse.
            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                cursorShape: Qt.ArrowCursor
            }

            Row {
                id: pillRow
                anchors.centerIn: parent
                spacing: 6

                Repeater {
                    model: root.controller.modes

                    delegate: Rectangle {
                        id: modeButton
                        required property var modelData
                        required property int index

                        readonly property bool isActive: modelData.id === root.controller.activeMode
                        readonly property bool isHovered: modeMouse.containsMouse

                        width: 42
                        height: 42
                        radius: 11
                        scale: modeMouse.pressed ? Theme.pressScale : 1.0
                        color: isHovered ? Theme.surfaceHover : (isActive ? "#26288cff" : "transparent")
                        border.width: Theme.borderWidth
                        border.color: isActive ? Theme.accent : (isHovered ? Theme.surface2 : "transparent")

                        Behavior on scale {
                            NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutQuint }
                        }

                        Behavior on color {
                            ColorAnimation { duration: Theme.animFast }
                        }

                        Behavior on border.color {
                            ColorAnimation { duration: Theme.animFast }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: modeButton.modelData.icon
                            font.family: Theme.fontFamily
                            font.pixelSize: 18
                            color: (modeButton.isHovered || modeButton.isActive) ? Theme.accent : Theme.text

                            Behavior on color {
                                ColorAnimation { duration: Theme.animFast }
                            }
                        }

                        MouseArea {
                            id: modeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton
                            cursorShape: Qt.PointingHandCursor

                            onEntered: root.hoveredPillIndex = modeButton.index
                            onExited: {
                                if (root.hoveredPillIndex === modeButton.index)
                                    root.hoveredPillIndex = -1;
                            }
                            onClicked: root.controller.setMode(modeButton.modelData.id)
                        }
                    }
                }
            }
        }
    }
}
