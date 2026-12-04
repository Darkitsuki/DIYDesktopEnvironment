pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Hyprland
import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts
import ".."

PopupWindow {
    id: root

    property var anchorItem: null
    property var trayItemData: null
    property var hostWindow: null
    property bool isOpen: false
    property var menuStack: []

    readonly property var currentMenuHandle: {
        if (menuStack.length > 0)
            return menuStack[menuStack.length - 1].handle;
        return trayItemData ? trayItemData.menu : null;
    }

    readonly property string currentTitle: {
        if (menuStack.length > 0)
            return menuStack[menuStack.length - 1].title;
        if (!trayItemData)
            return "";
        return trayItemData.title || trayItemData.id || "";
    }

    function openNativeFallback() {
        if (!trayItemData || !trayItemData.hasMenu || !hostWindow || !anchorItem)
            return;
        const pos = anchorItem.mapToItem(null, 0, anchorItem.height);
        trayItemData.display(hostWindow, Math.round(pos.x), Math.round(pos.y));
    }

    function openFor(item, trayData) {
        if (!trayData || !trayData.hasMenu)
            return;
        if (root.isOpen && root.trayItemData === trayData) {
            closeMenu();
            return;
        }
        root.anchorItem = item;
        root.trayItemData = trayData;
        root.menuStack = [];
        if (!trayData.menu) {
            root.isOpen = false;
            openNativeFallback();
            return;
        }
        root.isOpen = true;
        fallbackTimer.restart();
    }

    function closeMenu() {
        fallbackTimer.stop();
        root.isOpen = false;
    }

    function drillDown(entry) {
        const next = root.menuStack.slice();
        next.push({
            title: (entry.text || "Submenu").replace(/&/g, ""),
            handle: entry
        });
        root.menuStack = next;
    }

    function drillUp() {
        if (root.menuStack.length === 0)
            return;
        root.menuStack = root.menuStack.slice(0, root.menuStack.length - 1);
    }

    visible: root.isOpen || menuLoader.active
    color: "transparent"
    implicitWidth: Math.max(190, (menuLoader.active ? menuLoader.implicitWidth : 182) + 8)
    implicitHeight: (menuLoader.active ? menuLoader.implicitHeight : 40) + 14

    anchor.item: root.anchorItem
    anchor.edges: Edges.Bottom
    anchor.gravity: Edges.Bottom
    anchor.margins.top: 0

    QsMenuOpener {
        id: menuOpener
        menu: root.currentMenuHandle
    }

    Timer {
        id: fallbackTimer
        interval: 260
        repeat: false
        onTriggered: {
            if (root.isOpen && root.menuStack.length === 0 && menuLoader.item && menuLoader.item.entryCount === 0) {
                root.closeMenu();
                root.openNativeFallback();
            }
        }
    }

    HyprlandFocusGrab {
        active: root.isOpen
        windows: [root]
        onCleared: root.closeMenu()
    }

    LazyTransitionLoader {
        id: menuLoader
        shouldBeActive: root.isOpen

        sourceComponent: Component {
            Rectangle {
                id: menuCard
                readonly property alias entryCount: menuRepeater.count

                x: 4
                y: 10
                implicitWidth: Math.max(182, menuCol.implicitWidth + Theme.spaceSm * 2)
                implicitHeight: menuCol.implicitHeight + Theme.spaceSm * 2
                radius: Theme.radiusLg
                color: Theme.baseTranslucent
                border.width: Theme.borderWidth
                border.color: Theme.borderColor
                scale: root.isOpen ? 1.0 : 0.96
                transformOrigin: Item.Top

                Behavior on scale {
                    Anim { kind: "spatialFast" }
                }

                transform: Translate {
                    y: root.isOpen ? 0 : -8

                    Behavior on y {
                        Anim { kind: "spatialFast" }
                    }
                }

                ColumnLayout {
                    id: menuCol
                    anchors.centerIn: parent
                    width: Math.max(166, implicitWidth)
                    spacing: 2

                    Rectangle {
                        id: backHeader
                        visible: root.menuStack.length > 0
                        Layout.fillWidth: true
                        implicitHeight: 28
                        radius: Theme.radiusSm
                        scale: backMouse.pressed ? Theme.pressScale : 1.0
                        color: backMouse.containsMouse ? Theme.surfaceHover : "transparent"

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
                            spacing: Theme.spaceXs

                            Text {
                                text: "← Back"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSm
                                font.weight: Font.Bold
                                color: Theme.accent
                            }

                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                horizontalAlignment: Text.AlignRight
                                text: root.currentTitle
                                font.family: Theme.fontFamilySans
                                font.pixelSize: Theme.fontSizeSm
                                color: Theme.subtext0
                            }
                        }

                        MouseArea {
                            id: backMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.drillUp()
                        }
                    }

                    Rectangle {
                        visible: root.menuStack.length > 0
                        Layout.fillWidth: true
                        Layout.topMargin: 2
                        Layout.bottomMargin: 2
                        implicitHeight: 1
                        color: Theme.surface1
                    }

                    Repeater {
                        id: menuRepeater
                        model: menuOpener.children

                        delegate: Item {
                            id: entryItem
                            required property QsMenuEntry modelData

                            readonly property bool isSep: entryItem.modelData ? entryItem.modelData.isSeparator : false
                            readonly property bool isEnabled: entryItem.modelData ? entryItem.modelData.enabled : false
                            readonly property bool hasSubmenu: entryItem.modelData ? entryItem.modelData.hasChildren : false
                            readonly property string cleanText: entryItem.modelData && entryItem.modelData.text
                                ? entryItem.modelData.text.replace(/&/g, "")
                                : ""
                            readonly property bool hasCheckOrRadio: entryItem.modelData
                                ? (entryItem.modelData.buttonType === QsMenuButtonType.CheckBox
                                   || entryItem.modelData.buttonType === QsMenuButtonType.RadioButton)
                                : false

                            Layout.fillWidth: true
                            implicitHeight: isSep ? 7 : 28
                            implicitWidth: isSep ? 160 : (rowContent.implicitWidth + Theme.spaceSm * 2)

                            Rectangle {
                                visible: entryItem.isSep
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.leftMargin: Theme.spaceXs
                                anchors.rightMargin: Theme.spaceXs
                                height: 1
                                color: Theme.surface1
                            }

                            Rectangle {
                                visible: !entryItem.isSep
                                anchors.fill: parent
                                radius: Theme.radiusSm
                                scale: (entryMouse.pressed && entryItem.isEnabled) ? Theme.pressScale : 1.0
                                opacity: entryItem.isEnabled ? 1.0 : 0.45
                                color: (entryMouse.containsMouse && entryItem.isEnabled) ? Theme.surfaceHover : "transparent"

                                Behavior on scale {
                                    Anim { kind: "spatialFast" }
                                }
                                Behavior on color {
                                    CAnim { kind: "effectsFast" }
                                }

                                RowLayout {
                                    id: rowContent
                                    anchors.fill: parent
                                    anchors.leftMargin: Theme.spaceSm
                                    anchors.rightMargin: Theme.spaceSm
                                    spacing: Theme.spaceSm

                                    Text {
                                        visible: entryItem.hasCheckOrRadio
                                        Layout.preferredWidth: 14
                                        horizontalAlignment: Text.AlignHCenter
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeSm
                                        color: (entryItem.modelData && entryItem.modelData.checkState === Qt.Checked)
                                            ? Theme.accent
                                            : Theme.subtext0
                                        text: {
                                            if (!entryItem.modelData)
                                                return "";
                                            const checked = entryItem.modelData.checkState === Qt.Checked;
                                            if (entryItem.modelData.buttonType === QsMenuButtonType.RadioButton)
                                                return checked ? "●" : "○";
                                            return checked ? "☑" : "☐";
                                        }
                                    }

                                    IconImage {
                                        visible: !entryItem.hasCheckOrRadio
                                                 && entryItem.modelData !== null
                                                 && entryItem.modelData.icon.length > 0
                                        source: (entryItem.modelData && entryItem.modelData.icon) ? entryItem.modelData.icon : ""
                                        implicitSize: Theme.iconSizeSm
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        Layout.maximumWidth: 260
                                        elide: Text.ElideRight
                                        text: entryItem.cleanText
                                        font.family: Theme.fontFamilySans
                                        font.pixelSize: Theme.fontSizeMd
                                        color: (entryMouse.containsMouse && entryItem.isEnabled) ? Theme.text : Theme.subtext1

                                        Behavior on color {
                                            CAnim { kind: "effectsFast" }
                                        }
                                    }

                                    Text {
                                        visible: entryItem.hasSubmenu
                                        text: "›"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeMd
                                        font.weight: Font.Bold
                                        color: entryMouse.containsMouse ? Theme.accent : Theme.subtext0
                                    }
                                }

                                MouseArea {
                                    id: entryMouse
                                    anchors.fill: parent
                                    enabled: !entryItem.isSep && entryItem.isEnabled
                                    hoverEnabled: true
                                    cursorShape: entryItem.isEnabled ? Qt.PointingHandCursor : Qt.ArrowCursor

                                    onClicked: {
                                        if (!entryItem.modelData || !entryItem.isEnabled)
                                            return;
                                        if (entryItem.hasSubmenu) {
                                            root.drillDown(entryItem.modelData);
                                        } else {
                                            entryItem.modelData.triggered();
                                            root.closeMenu();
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
