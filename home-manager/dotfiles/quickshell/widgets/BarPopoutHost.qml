pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts
import ".."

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

    function open(kind, triggerItem) {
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
        trayMenuPopup.closeMenu();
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

    visible: root.isOpen || overflowLoader.active || calendarLoader.active || popoutCard.opacity > 0.01

    mask: Region {
        item: popoutCard
    }

    TrayMenuPopup {
        id: trayMenuPopup
        hostWindow: root
    }

    HyprlandFocusGrab {
        active: root.isOpen && !trayMenuPopup.isOpen
        windows: root.barWindow ? [root, root.barWindow] : [root]
        onCleared: root.close()
    }

    Rectangle {
        id: popoutCard

        readonly property var activeContentItem: {
            if (root.activeKind === "calendar" && calendarLoader.item)
                return calendarLoader.item;
            if (root.activeKind === "overflow" && overflowLoader.item)
                return overflowLoader.item;
            if (calendarLoader.item)
                return calendarLoader.item;
            if (overflowLoader.item)
                return overflowLoader.item;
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
        border.width: Theme.borderWidth
        border.color: Theme.borderColor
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
        // Content 1: System Tray & Google Drive Overflow
        // ---------------------------------------------------------------------
        LazyTransitionLoader {
            id: overflowLoader
            anchors.centerIn: parent
            shouldBeActive: root.isOpen && root.activeKind === "overflow"

            sourceComponent: Component {
                ColumnLayout {
                    id: overflowCol
                    width: Math.max(216, implicitWidth)
                    spacing: Theme.spaceSm

                    GridLayout {
                        id: trayGrid
                        visible: trayRepeater.count > 0
                        Layout.alignment: Qt.AlignHCenter
                        columns: 6
                        columnSpacing: Theme.spaceXs
                        rowSpacing: Theme.spaceXs

                        Repeater {
                            id: trayRepeater
                            model: SystemTray.items

                            delegate: Rectangle {
                                id: trayItem
                                required property SystemTrayItem modelData

                                readonly property bool iconMissing: !trayItem.modelData.icon
                                    || trayIcon.source.toString().length === 0
                                    || trayIcon.status === Image.Error
                                    || (trayIcon.status === Image.Ready && trayIcon.backer.implicitWidth <= 0)
                                readonly property string trayMeta: (
                                    (trayItem.modelData.id || "") + " " +
                                    (trayItem.modelData.title || "") + " " +
                                    (trayItem.modelData.icon || "")
                                ).toLowerCase()
                                readonly property string fallbackGlyph: (trayMeta.indexOf("fcitx") !== -1 || trayMeta.indexOf("keyboard") !== -1)
                                    ? ""
                                    : "󰀻"

                                implicitWidth: 30
                                implicitHeight: 30
                                radius: Theme.radiusPill
                                color: trayMouse.containsMouse ? Theme.surfaceHover : "transparent"
                                scale: trayMouse.pressed ? Theme.pressScale : 1.0

                                Behavior on color {
                                    CAnim { kind: "effectsFast" }
                                }
                                Behavior on scale {
                                    Anim { kind: "spatialFast" }
                                }

                                function openMenu() {
                                    if (!trayItem.modelData.hasMenu)
                                        return;
                                    trayMenuPopup.openFor(trayItem, trayItem.modelData);
                                }

                                IconImage {
                                    id: trayIcon
                                    anchors.centerIn: parent
                                    source: trayItem.modelData.icon
                                    implicitSize: Theme.iconSizeMd
                                    visible: !trayItem.iconMissing
                                }

                                Text {
                                    id: trayFallback
                                    anchors.centerIn: parent
                                    visible: trayItem.iconMissing
                                    text: trayItem.fallbackGlyph
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeMd
                                    color: Theme.text
                                }

                                MouseArea {
                                    id: trayMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

                                    onClicked: function(mouse) {
                                        if (mouse.button === Qt.LeftButton) {
                                            if ((trayItem.modelData.onlyMenu
                                                    || typeof trayItem.modelData.activate !== "function")
                                                && trayItem.modelData.hasMenu) {
                                                trayItem.openMenu();
                                            } else {
                                                trayItem.modelData.activate();
                                                root.close();
                                            }
                                        } else if (mouse.button === Qt.MiddleButton) {
                                            trayItem.modelData.secondaryActivate();
                                            root.close();
                                        } else if (mouse.button === Qt.RightButton) {
                                            if (trayItem.modelData.hasMenu) {
                                                trayItem.openMenu();
                                            } else {
                                                trayItem.modelData.activate();
                                                root.close();
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Text {
                        visible: trayRepeater.count === 0
                        Layout.alignment: Qt.AlignHCenter
                        text: "No tray icons"
                        font.family: Theme.fontFamilySans
                        font.pixelSize: Theme.fontSizeSm
                        color: Theme.overlay0
                    }

                    Rectangle {
                        visible: root.gdriveVisible
                        Layout.fillWidth: true
                        implicitHeight: 1
                        color: Theme.surface1
                    }

                    Rectangle {
                        id: gdriveCard
                        visible: root.gdriveVisible
                        Layout.fillWidth: true
                        implicitWidth: 232
                        implicitHeight: gdriveCol.implicitHeight + Theme.spaceSm * 2
                        radius: Theme.radiusMd
                        color: Qt.rgba(Theme.surface0.r, Theme.surface0.g, Theme.surface0.b, 0.55)
                        border.width: Theme.borderWidth
                        border.color: Theme.glassBorder

                        ColumnLayout {
                            id: gdriveCol
                            anchors.fill: parent
                            anchors.margins: Theme.spaceSm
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
                                    text: root.gdriveText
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
                                maximumLineCount: 3
                                elide: Text.ElideRight
                                text: root.gdriveTooltip
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeXs
                                color: Theme.subtext0
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                Layout.topMargin: 2
                                spacing: Theme.spaceXs

                                Rectangle {
                                    id: syncNowBtn
                                    Layout.fillWidth: true
                                    implicitHeight: 26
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
                                        color: syncNowMouse.containsMouse ? Theme.crust : Theme.text
                                    }

                                    MouseArea {
                                        id: syncNowMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            Quickshell.execDetached(["/home/HoaHung/.local/share/nautilus/scripts/Sync Google Drive Now"]);
                                            root.close();
                                        }
                                    }
                                }

                                Rectangle {
                                    id: openFolderBtn
                                    Layout.fillWidth: true
                                    implicitHeight: 26
                                    radius: Theme.radiusSm
                                    scale: openFolderMouse.pressed ? Theme.pressScale : 1.0
                                    color: openFolderMouse.containsMouse ? Theme.surfaceHover : Theme.surface0
                                    border.width: Theme.borderWidth
                                    border.color: Theme.glassBorder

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
                                            Quickshell.execDetached(["nautilus", "/run/media/HoaHung/08444857444849A0/Google Drive"]);
                                            root.close();
                                        }
                                    }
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
                            border.width: Theme.borderWidth
                            border.color: Theme.glassBorder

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
                                            return Theme.crust;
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
