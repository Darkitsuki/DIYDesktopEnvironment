pragma ComponentBehavior: Bound

import Quickshell
import QtQuick
import QtQuick.Layouts
import ".."

Rectangle {
    id: root

    property bool pinned: false
    property int monthOffset: 0
    readonly property bool popupVisible: pinned || clockMouse.containsMouse || popupHover.hovered

    onPopupVisibleChanged: {
        if (!popupVisible)
            monthOffset = 0;
    }

    SystemClock {
        id: clock
        precision: SystemClock.Seconds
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

    implicitHeight: Theme.pillHeight
    implicitWidth: clockCol.implicitWidth + Theme.spaceMd * 2
    radius: Theme.radiusLg
    scale: clockMouse.pressed ? Theme.pressScale : 1.0
    color: (clockMouse.containsMouse || pinned) ? Theme.surfaceHover : Theme.surfaceTranslucent
    border.width: Theme.borderWidth
    border.color: (clockMouse.containsMouse || pinned) ? Theme.accent : Theme.glassBorder

    Behavior on implicitWidth {
        Anim { kind: "spatial" }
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

    ColumnLayout {
        id: clockCol
        anchors.centerIn: parent
        spacing: 0

        Text {
            Layout.alignment: Qt.AlignRight
            text: Qt.formatDateTime(clock.date, "HH:mm")
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeMd
            font.weight: Font.DemiBold
            color: Theme.text
        }

        Text {
            Layout.alignment: Qt.AlignRight
            text: Qt.formatDateTime(clock.date, "dd/MM/yyyy")
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeXs
            color: Theme.subtext0
        }
    }

    MouseArea {
        id: clockMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.pinned = !root.pinned
    }

    PopupWindow {
        id: calendarPopup

        visible: root.popupVisible || calendarLoader.active
        color: "transparent"
        implicitWidth: Math.max(220, calendarLoader.active ? calendarLoader.implicitWidth : 220)
        implicitHeight: (calendarLoader.active ? calendarLoader.implicitHeight : 180) + 12

        anchor.item: root
        anchor.edges: Edges.Bottom
        anchor.gravity: Edges.Bottom
        anchor.margins.top: 6

        HoverHandler {
            id: popupHover
        }

        LazyTransitionLoader {
            id: calendarLoader
            shouldBeActive: root.popupVisible

            sourceComponent: Component {
                Rectangle {
                    id: calendarCard
                    y: 10
                    implicitWidth: calendarCol.implicitWidth + Theme.spaceLg * 2
                    implicitHeight: calendarCol.implicitHeight + Theme.spaceMd * 2
                    radius: Theme.radiusLg
                    color: Theme.surfaceElevated
                    border.width: Theme.borderWidth
                    border.color: Theme.borderColor
                    scale: root.popupVisible ? 1.0 : 0.96
                    transformOrigin: Item.Top

                    Behavior on scale {
                        Anim { kind: "spatialFast" }
                    }

                    transform: Translate {
                        y: root.popupVisible ? 0 : -8

                        Behavior on y {
                            Anim { kind: "spatialFast" }
                        }
                    }

                    ColumnLayout {
                        id: calendarCol
                        anchors.centerIn: parent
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
}
