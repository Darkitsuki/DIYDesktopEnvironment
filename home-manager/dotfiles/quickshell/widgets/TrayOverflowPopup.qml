pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts
import ".."

PopupWindow {
    id: root

    property var anchorItem: null
    property var hostWindow: null
    property bool isOpen: false

    property string gdriveText: ""
    property string gdriveTooltip: ""
    property string gdriveClass: "disabled"

    function toggle() {
        root.isOpen = !root.isOpen;
    }

    function close() {
        root.isOpen = false;
    }

    readonly property bool gdriveVisible: root.gdriveText.length > 0 && root.gdriveClass !== "disabled"

    visible: root.isOpen || overflowLoader.active
    color: "transparent"
    implicitWidth: Math.max(240, (overflowLoader.active ? overflowLoader.implicitWidth : 240) + 8)
    implicitHeight: (overflowLoader.active ? overflowLoader.implicitHeight : 120) + 14

    anchor.item: root.anchorItem
    anchor.edges: Edges.Bottom
    anchor.gravity: Edges.Bottom
    anchor.margins.top: 6

    TrayMenuPopup {
        id: trayMenuPopup
        hostWindow: root.hostWindow
    }

    HyprlandFocusGrab {
        active: root.isOpen && !trayMenuPopup.isOpen
        windows: [root]
        onCleared: root.close()
    }

    LazyTransitionLoader {
        id: overflowLoader
        shouldBeActive: root.isOpen

        sourceComponent: Component {
            Rectangle {
                id: overflowCard
                x: 4
                y: 2
                implicitWidth: Math.max(240, contentCol.implicitWidth + Theme.spaceMd * 2)
                implicitHeight: contentCol.implicitHeight + Theme.spaceMd * 2
                radius: Theme.radiusLg
                color: Theme.surfaceElevated
                border.width: Theme.borderWidth
                border.color: Theme.borderColor
                scale: root.isOpen ? 1.0 : 0.96
                transformOrigin: Item.Top

                Behavior on scale {
                    Anim { kind: "spatial" }
                }

                transform: Translate {
                    y: root.isOpen ? 0 : -8

                    Behavior on y {
                        Anim { kind: "spatial" }
                    }
                }

                ColumnLayout {
                    id: contentCol
                    anchors.centerIn: parent
                    width: Math.max(216, implicitWidth)
                    spacing: Theme.spaceSm

                    // ---------------------------------------------------------
                    // Section 1: System Tray Icons
                    // ---------------------------------------------------------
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
                                    if (!trayItem.modelData.hasMenu || !root.hostWindow)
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

                    // ---------------------------------------------------------
                    // Divider
                    // ---------------------------------------------------------
                    Rectangle {
                        visible: root.gdriveVisible
                        Layout.fillWidth: true
                        implicitHeight: 1
                        color: Theme.surface1
                    }

                    // ---------------------------------------------------------
                    // Section 2: Google Drive Sync Card
                    // ---------------------------------------------------------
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
                                        color: syncNowMouse.containsMouse ? Theme.accentForeground : Theme.text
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
    }
}
