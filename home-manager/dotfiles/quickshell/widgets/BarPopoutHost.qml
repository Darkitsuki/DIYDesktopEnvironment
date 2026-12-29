pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import ".."
import "../services"

PanelWindow {
    id: root

    required property var modelData
    property var barWindow: null

    property bool isOpen: false
    property bool wasOpen: false
    property string activeKind: ""
    property real anchorCenterX: 380

    property string gdriveText: ""
    property string gdriveTooltip: ""
    property string gdriveClass: "disabled"

    property int monthOffset: 0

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

    readonly property string dataDir: {
        const xdg = (Quickshell.env("XDG_DATA_HOME") || "").trim();
        if (xdg.length > 0)
            return xdg;
        return EnvConfig.homeDir.length > 0 ? (EnvConfig.homeDir + "/.local/share") : "";
    }

    onHasFullscreenChanged: {
        if (hasFullscreen && root.isOpen)
            root.close();
    }

    function open(kind, triggerItem) {
        if (root.hasFullscreen)
            return;
        if (triggerItem && root.barWindow && root.barWindow.width > 0) {
            const pt = triggerItem.mapToItem(null, triggerItem.width / 2, 0);
            const distFromRight = root.barWindow.width - pt.x;
            root.anchorCenterX = root.width - distFromRight;
        }
        root.activeKind = kind;
        root.isOpen = true;
        if (!root.wasOpen) {
            Qt.callLater(() => {
                if (root.isOpen)
                    root.wasOpen = true;
            });
        }
    }

    function close() {
        root.isOpen = false;
        root.activeKind = "";
    }

    function toggle(kind, triggerItem) {
        if (root.isOpen && root.activeKind === kind)
            root.close();
        else
            root.open(kind, triggerItem);
    }

    function switchIfOpen(kind, triggerItem) {
        if (root.isOpen && root.activeKind !== kind)
            root.open(kind, triggerItem);
    }

    onIsOpenChanged: {
        if (!root.isOpen)
            root.monthOffset = 0;
    }

    onActiveKindChanged: {
        if (root.activeKind !== "calendar")
            root.monthOffset = 0;
    }

    onVisibleChanged: {
        if (!root.visible)
            root.wasOpen = false;
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    readonly property date displayDate: new Date(clock.date.getFullYear(), clock.date.getMonth() + root.monthOffset, 1)

    readonly property var calendarModel: {
        const now = clock.date;
        const todayYear = now.getFullYear();
        const todayMonth = now.getMonth();
        const todayDate = now.getDate();

        const target = root.displayDate;
        const year = target.getFullYear();
        const month = target.getMonth();
        const isCurrentMonth = (year === todayYear && month === todayMonth);

        const firstDay = new Date(year, month, 1);
        // Convert Sunday=0..Saturday=6 to Monday=0..Sunday=6
        const startOffset = (firstDay.getDay() + 6) % 7;
        const daysInMonth = new Date(year, month + 1, 0).getDate();
        const prevMonthDays = new Date(year, month, 0).getDate();

        const cells = [];
        for (let i = startOffset - 1; i >= 0; i--) {
            cells.push({
                day: prevMonthDays - i,
                inMonth: false,
                isToday: false
            });
        }
        for (let d = 1; d <= daysInMonth; d++) {
            cells.push({
                day: d,
                inMonth: true,
                isToday: isCurrentMonth && d === todayDate
            });
        }
        while (cells.length % 7 !== 0) {
            cells.push({
                day: cells.length - (startOffset + daysInMonth) + 1,
                inMonth: false,
                isToday: false
            });
        }
        return cells;
    }

    readonly property bool gdriveVisible: root.gdriveText.length > 0 && root.gdriveClass !== "disabled"

    screen: modelData
    implicitWidth: 460
    implicitHeight: 420
    color: "transparent"

    WlrLayershell.namespace: "quickshell-popout"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors {
        top: true
        right: true
    }

    margins {
        top: Theme.barMargin + Theme.barHeight + 4
        right: 10
    }

    visible: root.isOpen || driveLoader.active || calendarLoader.active || popoutCard.opacity > 0.01

    mask: Region {
        item: popoutCard
    }

    HyprlandFocusGrab {
        active: root.isOpen
        windows: root.barWindow ? [root, root.barWindow] : [root]
        onCleared: root.close()
    }

    Rectangle {
        id: popoutCard

        readonly property var activeContentItem: {
            if (root.activeKind === "calendar" && calendarLoader.item)
                return calendarLoader.item;
            if (root.activeKind === "drive" && driveLoader.item)
                return driveLoader.item;
            if (calendarLoader.item)
                return calendarLoader.item;
            if (driveLoader.item)
                return driveLoader.item;
            return null;
        }

        readonly property real targetWidth: activeContentItem
            ? (activeContentItem.implicitWidth + Theme.spaceMd * 2)
            : 256
        readonly property real targetHeight: activeContentItem
            ? (activeContentItem.implicitHeight + Theme.spaceMd * 2)
            : 180

        x: Math.max(0, Math.min(root.width - width, root.anchorCenterX - width / 2))
        y: 0
        width: targetWidth
        height: targetHeight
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
        Behavior on width {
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

        // ---------------------------------------------------------------------
        // Content 1: Google Drive Sync Card
        // ---------------------------------------------------------------------
        LazyTransitionLoader {
            id: driveLoader
            anchors.centerIn: parent
            shouldBeActive: root.isOpen && root.activeKind === "drive"

            sourceComponent: Component {
                ColumnLayout {
                    id: driveCol
                    width: 240
                    spacing: Theme.spaceXs

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Theme.spaceSm

                        Text {
                            text: "󰊶"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeLg
                            color: {
                                if (root.gdriveClass === "syncing")
                                    return Theme.accent;
                                if (root.gdriveClass === "error")
                                    return Theme.red;
                                if (root.gdriveClass === "synced")
                                    return Theme.green;
                                return Theme.text;
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: root.gdriveText.length > 0 ? root.gdriveText : "Google Drive"
                            font.family: Theme.fontFamilySans
                            font.pixelSize: Theme.fontSizeMd
                            font.weight: Font.DemiBold
                            color: {
                                if (root.gdriveClass === "syncing")
                                    return Theme.accent;
                                if (root.gdriveClass === "error")
                                    return Theme.red;
                                if (root.gdriveClass === "synced")
                                    return Theme.green;
                                return Theme.text;
                            }
                        }
                    }

                    Text {
                        visible: root.gdriveTooltip.length > 0
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        maximumLineCount: 4
                        elide: Text.ElideRight
                        text: root.gdriveTooltip
                        font.family: Theme.fontFamilySans
                        font.pixelSize: Theme.fontSizeXs
                        color: Theme.subtext0
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: Theme.spaceXs
                        spacing: Theme.spaceXs

                        Rectangle {
                            id: syncNowBtn
                            Layout.fillWidth: true
                            implicitHeight: 28
                            radius: Theme.radiusSm
                            scale: syncNowMouse.pressed ? Theme.pressScale : 1.0
                            color: syncNowMouse.containsMouse ? Theme.accentActive : Theme.surface1

                            Behavior on scale {
                                Anim { kind: "spatialFast" }
                            }
                            Behavior on color {
                                CAnim { kind: "effectsFast" }
                            }

                            Text {
                                anchors.centerIn: parent
                                text: "Sync Now"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeSm
                                font.weight: Font.DemiBold
                                color: syncNowMouse.containsMouse ? Theme.accentForeground : Theme.text
                            }

                            MouseArea {
                                id: syncNowMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    const syncScript = root.dataDir.length > 0
                                        ? (root.dataDir + "/nautilus/scripts/Sync Google Drive Now")
                                        : "";
                                    if (syncScript.length > 0)
                                        Quickshell.execDetached([syncScript]);
                                    root.close();
                                }
                            }
                        }

                        Rectangle {
                            id: openFolderBtn
                            Layout.fillWidth: true
                            implicitHeight: 28
                            radius: Theme.radiusSm
                            scale: openFolderMouse.pressed ? Theme.pressScale : 1.0
                            color: openFolderMouse.containsMouse ? Theme.surfaceHover : Theme.surface0
                            border.width: 0

                            Behavior on scale {
                                Anim { kind: "spatialFast" }
                            }
                            Behavior on color {
                                CAnim { kind: "effectsFast" }
                            }

                            Text {
                                anchors.centerIn: parent
                                text: "Open Folder"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeSm
                                font.weight: Font.Medium
                                color: openFolderMouse.containsMouse ? Theme.accent : Theme.subtext1
                            }

                            MouseArea {
                                id: openFolderMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    const gdriveDir = EnvConfig.sdCardMount.length > 0
                                        ? (/\/Google Drive\/?$/.test(EnvConfig.sdCardMount)
                                            ? EnvConfig.sdCardMount
                                            : (EnvConfig.sdCardMount + "/Google Drive"))
                                        : EnvConfig.homeDir;
                                    if (gdriveDir.length > 0)
                                        Quickshell.execDetached(["nautilus", gdriveDir]);
                                    root.close();
                                }
                            }
                        }
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // Content 2: Calendar
        // ---------------------------------------------------------------------
        LazyTransitionLoader {
            id: calendarLoader
            anchors.centerIn: parent
            shouldBeActive: root.isOpen && root.activeKind === "calendar"

            sourceComponent: Component {
                ColumnLayout {
                    id: calendarCol
                    spacing: Theme.spaceSm

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Theme.spaceXs

                        Rectangle {
                            id: prevMonthBtn
                            implicitWidth: 24
                            implicitHeight: 22
                            radius: Theme.radiusSm
                            scale: prevMonthMouse.pressed ? Theme.pressScale : 1.0
                            color: prevMonthMouse.containsMouse ? Theme.surfaceHover : "transparent"

                            Behavior on scale {
                                Anim { kind: "spatialFast" }
                            }
                            Behavior on color {
                                CAnim { kind: "effectsFast" }
                            }

                            Text {
                                anchors.centerIn: parent
                                text: "<"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeMd
                                font.weight: Font.Bold
                                color: prevMonthMouse.containsMouse ? Theme.accent : Theme.subtext1
                            }

                            MouseArea {
                                id: prevMonthMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.monthOffset -= 1
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            text: root.monthOffset === 0
                                ? Qt.formatDateTime(clock.date, "dddd, dd MMM yyyy")
                                : Qt.formatDateTime(root.displayDate, "MMMM yyyy")
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeMd
                            font.weight: Font.Bold
                            color: Theme.accent
                        }

                        Rectangle {
                            id: todayBtn
                            visible: root.monthOffset !== 0
                            implicitWidth: todayBtnLabel.implicitWidth + Theme.spaceSm
                            implicitHeight: 22
                            radius: Theme.radiusSm
                            scale: todayMouse.pressed ? Theme.pressScale : 1.0
                            color: todayMouse.containsMouse ? Theme.surfaceHover : Theme.surface0
                            border.width: 0

                            Behavior on scale {
                                Anim { kind: "spatialFast" }
                            }
                            Behavior on color {
                                CAnim { kind: "effectsFast" }
                            }

                            Text {
                                id: todayBtnLabel
                                anchors.centerIn: parent
                                text: "Today"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeXs
                                font.weight: Font.DemiBold
                                color: Theme.accent
                            }

                            MouseArea {
                                id: todayMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.monthOffset = 0
                            }
                        }

                        Rectangle {
                            id: nextMonthBtn
                            implicitWidth: 24
                            implicitHeight: 22
                            radius: Theme.radiusSm
                            scale: nextMonthMouse.pressed ? Theme.pressScale : 1.0
                            color: nextMonthMouse.containsMouse ? Theme.surfaceHover : "transparent"

                            Behavior on scale {
                                Anim { kind: "spatialFast" }
                            }
                            Behavior on color {
                                CAnim { kind: "effectsFast" }
                            }

                            Text {
                                anchors.centerIn: parent
                                text: ">"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeMd
                                font.weight: Font.Bold
                                color: nextMonthMouse.containsMouse ? Theme.accent : Theme.subtext1
                            }

                            MouseArea {
                                id: nextMonthMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.monthOffset += 1
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 1
                        color: Theme.surface1
                    }

                    GridLayout {
                        id: calGrid
                        columns: 7
                        columnSpacing: Theme.spaceXs
                        rowSpacing: Theme.spaceXs

                        Repeater {
                            model: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
                            delegate: Text {
                                required property string modelData
                                Layout.preferredWidth: 26
                                horizontalAlignment: Text.AlignHCenter
                                text: modelData
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSm
                                font.weight: Font.Bold
                                color: Theme.accent
                            }
                        }

                        Repeater {
                            model: root.calendarModel
                            delegate: Rectangle {
                                id: dayCell
                                required property var modelData
                                Layout.preferredWidth: 26
                                Layout.preferredHeight: 24
                                radius: Theme.radiusSm
                                color: dayCell.modelData.isToday
                                    ? Theme.accentActive
                                    : (dayHover.hovered ? Theme.surfaceHover : "transparent")

                                Behavior on color {
                                    CAnim { kind: "effectsFast" }
                                }

                                HoverHandler {
                                    id: dayHover
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: dayCell.modelData.day.toString()
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSm
                                    font.weight: dayCell.modelData.isToday ? Font.Bold : Font.Normal
                                    color: {
                                        if (dayCell.modelData.isToday)
                                            return Theme.accentForeground;
                                        if (dayCell.modelData.inMonth)
                                            return Theme.text;
                                        return Theme.overlay0;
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
