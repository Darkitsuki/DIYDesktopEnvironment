pragma ComponentBehavior: Bound

import Quickshell
import QtQuick
import QtQuick.Layouts
import ".."
import "../.."
import "../../services"
import "pages"

Scope {
    id: root

    property bool isOpen: false
    property string activeTab: "appearance"
    property bool searchVisible: false
    property string searchQuery: ""

    readonly property var navSections: [
        {
            category: "CONNECTIVITY",
            items: [
                {
                    id: "network",
                    icon: "󰤨",
                    label: "Network & Bluetooth",
                    keywords: "network wifi wi-fi bluetooth hotspot nmtui wireless internet devices"
                }
            ]
        },
        {
            category: "HARDWARE",
            items: [
                {
                    id: "sound",
                    icon: "󰕾",
                    label: "Sound",
                    keywords: "sound audio volume speaker output input microphone mic mixer pavucontrol"
                },
                {
                    id: "display",
                    icon: "󰍹",
                    label: "Display & Graphics",
                    keywords: "display monitor screen brightness backlight ddc hdr gpu nvidia d3cold graphics"
                },
                {
                    id: "power",
                    icon: "󰁹",
                    label: "Power & Thermal",
                    keywords: "power battery thermal cpu temp profile performance balanced saver fan boost cooling lock suspend logout reboot shutdown"
                }
            ]
        },
        {
            category: "DESKTOP",
            items: [
                {
                    id: "appearance",
                    icon: "󰏘",
                    label: "Appearance & Shell",
                    keywords: "appearance theme matugen catppuccin wallpaper bar modules workspaces clock mpris tray opacity dark gtk"
                }
            ]
        },
        {
            category: "SYSTEM",
            items: [
                {
                    id: "hyprland",
                    icon: "󰒓",
                    label: "Hyprland & System",
                    keywords: "hyprland compositor gaps rounding opacity blur hyprmod cloud sync rclone"
                }
            ]
        }
    ]

    readonly property var allTabIds: ["network", "sound", "display", "power", "appearance", "hyprland"]

    function normalizeTab(tab) {
        const candidate = (tab || "").trim().toLowerCase();
        if (root.allTabIds.indexOf(candidate) !== -1)
            return candidate;
        return "appearance";
    }

    function activeTabLabel() {
        for (let i = 0; i < root.navSections.length; i++) {
            const items = root.navSections[i].items;
            for (let j = 0; j < items.length; j++) {
                if (items[j].id === root.activeTab)
                    return items[j].label;
            }
        }
        return "Appearance & Shell";
    }

    function itemMatchesSearch(item) {
        const q = root.searchQuery.trim().toLowerCase();
        if (q.length === 0)
            return true;
        return item.label.toLowerCase().indexOf(q) !== -1
            || item.keywords.toLowerCase().indexOf(q) !== -1;
    }

    function sectionHasMatch(section) {
        const items = section.items;
        for (let i = 0; i < items.length; i++) {
            if (root.itemMatchesSearch(items[i]))
                return true;
        }
        return false;
    }

    function jumpToFirstMatch() {
        for (let i = 0; i < root.navSections.length; i++) {
            const items = root.navSections[i].items;
            for (let j = 0; j < items.length; j++) {
                if (root.itemMatchesSearch(items[j])) {
                    root.activeTab = items[j].id;
                    return;
                }
            }
        }
    }

    function open(tab): void {
        root.activeTab = root.normalizeTab(tab);
        root.isOpen = true;
    }

    function close(): void {
        root.searchVisible = false;
        root.searchQuery = "";
        root.isOpen = false;
    }

    function toggle(): void {
        if (root.isOpen)
            root.close();
        else
            root.open(root.activeTab);
    }

    LazyLoader {
        id: windowLoader
        active: root.isOpen

        FloatingWindow {
            id: win

            title: "Control Center"
            implicitWidth: 940
            implicitHeight: 640
            minimumSize: Qt.size(680, 480)
            color: "transparent"
            visible: true

            onVisibleChanged: {
                if (!win.visible && root.isOpen)
                    root.close();
            }

            Rectangle {
                id: windowRoot
                anchors.fill: parent
                color: Qt.rgba(Theme.base.r, Theme.base.g, Theme.base.b, Math.max(0.70, Math.min(1.0, ShellConfig.surfaceOpacity)))
                focus: true

                Component.onCompleted: forceActiveFocus()

                Keys.onPressed: function(event) {
                    if (event.key === Qt.Key_Escape) {
                        if (root.searchVisible) {
                            root.searchVisible = false;
                            root.searchQuery = "";
                        } else {
                            root.close();
                        }
                        event.accepted = true;
                    } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_F) {
                        root.searchVisible = true;
                        event.accepted = true;
                    }
                }

                Behavior on color { CAnim { kind: "effects" } }

                RowLayout {
                    anchors.fill: parent
                    spacing: 0

                    // =========================================================
                    // Left Categorized Sidebar (HyprMod / libadwaita SplitView)
                    // =========================================================
                    Rectangle {
                        id: navRail
                        Layout.fillHeight: true
                        Layout.preferredWidth: win.width < 760 ? 204 : 248
                        color: Qt.rgba(Theme.mantle.r, Theme.mantle.g, Theme.mantle.b, 0.88)

                        ColumnLayout {
                            anchors.fill: parent
                            spacing: 0

                            // Top Sidebar Header (48px)
                            Item {
                                Layout.fillWidth: true
                                implicitHeight: 48

                                MouseArea {
                                    anchors.fill: parent
                                    z: 0
                                    onPressed: win.startSystemMove()
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: "Control Center"
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                    color: Theme.text
                                }

                                Rectangle {
                                    id: searchToggleBtn
                                    z: 1
                                    anchors.right: parent.right
                                    anchors.rightMargin: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    implicitWidth: 28
                                    implicitHeight: 28
                                    radius: Theme.radiusPill
                                    color: root.searchVisible
                                        ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20)
                                        : (searchToggleMouse.containsMouse ? Theme.surfaceHover : "transparent")

                                    Behavior on color { CAnim { kind: "effectsFast" } }

                                    Text {
                                        anchors.centerIn: parent
                                        text: "󰍉"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSizeMd
                                        color: root.searchVisible ? Theme.accent : Theme.subtext1
                                    }

                                    MouseArea {
                                        id: searchToggleMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            root.searchVisible = !root.searchVisible;
                                            if (!root.searchVisible)
                                                root.searchQuery = "";
                                        }
                                    }
                                }
                            }

                            // Collapsible Quick Search Box
                            Item {
                                visible: root.searchVisible
                                Layout.fillWidth: true
                                implicitHeight: visible ? 42 : 0

                                Rectangle {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    anchors.bottomMargin: 8
                                    radius: 8
                                    color: Theme.surfaceElevated
                                    border.width: Theme.borderWidth
                                    border.color: searchInput.activeFocus ? Theme.accent : Theme.glassBorder

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 8
                                        spacing: 6

                                        Text {
                                            text: "󰍉"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: Theme.fontSizeSm
                                            color: Theme.subtext0
                                        }

                                        TextInput {
                                            id: searchInput
                                            Layout.fillWidth: true
                                            color: Theme.text
                                            selectionColor: Theme.accent
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: 12
                                            clip: true
                                            text: root.searchQuery

                                            onTextEdited: root.searchQuery = searchInput.text
                                            onVisibleChanged: {
                                                if (visible)
                                                    forceActiveFocus();
                                            }
                                            Keys.onReturnPressed: root.jumpToFirstMatch()
                                            Keys.onEscapePressed: {
                                                root.searchVisible = false;
                                                root.searchQuery = "";
                                                windowRoot.forceActiveFocus();
                                            }

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                visible: searchInput.text.length === 0
                                                text: "Filter settings..."
                                                font.family: Theme.fontFamilySans
                                                font.pixelSize: 12
                                                color: Theme.overlay1
                                            }
                                        }

                                        Text {
                                            visible: root.searchQuery.length > 0
                                            text: "✕"
                                            font.family: Theme.fontFamilySans
                                            font.pixelSize: 11
                                            color: Theme.subtext0

                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: root.searchQuery = ""
                                            }
                                        }
                                    }
                                }
                            }

                            // Categorized Single-Line Navigation List
                            Flickable {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                contentWidth: width
                                contentHeight: navCol.implicitHeight + 16
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds

                                ColumnLayout {
                                    id: navCol
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    anchors.topMargin: 4
                                    spacing: 12

                                    Repeater {
                                        model: root.navSections

                                        delegate: ColumnLayout {
                                            id: sectionCol
                                            required property var modelData
                                            visible: root.sectionHasMatch(sectionCol.modelData)
                                            Layout.fillWidth: true
                                            spacing: 4

                                            Text {
                                                Layout.leftMargin: 10
                                                Layout.bottomMargin: 2
                                                text: sectionCol.modelData.category
                                                font.family: Theme.fontFamilySans
                                                font.pixelSize: 10
                                                font.weight: Font.Bold
                                                font.letterSpacing: 0.8
                                                color: Theme.overlay1
                                            }

                                            Repeater {
                                                model: sectionCol.modelData.items

                                                delegate: Rectangle {
                                                    id: navItem
                                                    required property var modelData
                                                    readonly property bool selected: root.activeTab === navItem.modelData.id

                                                    visible: root.itemMatchesSearch(navItem.modelData)
                                                    Layout.fillWidth: true
                                                    implicitHeight: visible ? 40 : 0
                                                    radius: 10
                                                    scale: navMouse.pressed ? Theme.pressScale : 1.0
                                                    color: navItem.selected
                                                        ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)
                                                        : (navMouse.containsMouse ? Theme.surfaceHover : "transparent")
                                                    border.width: Theme.borderWidth
                                                    border.color: navItem.selected
                                                        ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45)
                                                        : "transparent"

                                                    Behavior on scale { Anim { kind: "spatialFast" } }
                                                    Behavior on color { CAnim { kind: "effectsFast" } }
                                                    Behavior on border.color { CAnim { kind: "effectsFast" } }

                                                    RowLayout {
                                                        anchors.fill: parent
                                                        anchors.leftMargin: 12
                                                        anchors.rightMargin: 10
                                                        spacing: 10

                                                        Text {
                                                            text: navItem.modelData.icon
                                                            font.family: Theme.fontFamily
                                                            font.pixelSize: Theme.fontSizeMd
                                                            color: navItem.selected ? Theme.accent : Theme.subtext1
                                                        }

                                                        Text {
                                                            Layout.fillWidth: true
                                                            elide: Text.ElideRight
                                                            text: navItem.modelData.label
                                                            font.family: Theme.fontFamilySans
                                                            font.pixelSize: 13
                                                            font.weight: navItem.selected ? Font.DemiBold : Font.Normal
                                                            color: navItem.selected ? Theme.text : Theme.subtext1
                                                        }
                                                    }

                                                    MouseArea {
                                                        id: navMouse
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: root.activeTab = navItem.modelData.id
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Full-height 1px vertical hairline divider
                    Rectangle {
                        Layout.fillHeight: true
                        implicitWidth: 1
                        color: Theme.glassBorder
                    }

                    // =========================================================
                    // Right Content Pane (Centered Titlebar + 680px Clamped Pages)
                    // =========================================================
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 0

                        // Top Content Header (48px, centered title + circular close)
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 48

                            MouseArea {
                                anchors.fill: parent
                                z: 0
                                onPressed: win.startSystemMove()
                            }

                            Text {
                                anchors.centerIn: parent
                                text: root.activeTabLabel()
                                font.family: Theme.fontFamilySans
                                font.pixelSize: 15
                                font.weight: Font.DemiBold
                                color: Theme.text
                            }

                            Rectangle {
                                id: closeBtn
                                z: 1
                                anchors.right: parent.right
                                anchors.rightMargin: 12
                                anchors.verticalCenter: parent.verticalCenter
                                implicitWidth: 28
                                implicitHeight: 28
                                radius: 14
                                scale: closeMouse.pressed ? Theme.pressScale : 1.0
                                color: closeMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceTranslucent
                                border.width: Theme.borderWidth
                                border.color: closeMouse.containsMouse ? Theme.accent : Theme.glassBorder

                                Behavior on scale { Anim { kind: "spatialFast" } }
                                Behavior on color { CAnim { kind: "effectsFast" } }
                                Behavior on border.color { CAnim { kind: "effectsFast" } }

                                Text {
                                    anchors.centerIn: parent
                                    text: "✕"
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: 12
                                    color: Theme.subtext1
                                }

                                MouseArea {
                                    id: closeMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.close()
                                }
                            }
                        }

                        // 1px header divider
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 1
                            color: Theme.glassBorder
                        }

                        // Lazy-loaded active page stack
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true

                            LazyTransitionLoader {
                                id: networkPageLoader
                                anchors.fill: parent
                                shouldBeActive: root.activeTab === "network"

                                sourceComponent: Component {
                                    NetworkBluetoothPage {
                                        closeWindow: function() { root.close(); }
                                    }
                                }
                            }

                            LazyTransitionLoader {
                                id: soundPageLoader
                                anchors.fill: parent
                                shouldBeActive: root.activeTab === "sound"

                                sourceComponent: Component {
                                    SoundPage {
                                        closeWindow: function() { root.close(); }
                                    }
                                }
                            }

                            LazyTransitionLoader {
                                id: displayPageLoader
                                anchors.fill: parent
                                shouldBeActive: root.activeTab === "display"

                                sourceComponent: Component {
                                    DisplayGraphicsPage {
                                        closeWindow: function() { root.close(); }
                                    }
                                }
                            }

                            LazyTransitionLoader {
                                id: powerPageLoader
                                anchors.fill: parent
                                shouldBeActive: root.activeTab === "power"

                                sourceComponent: Component {
                                    PowerThermalPage {
                                        closeWindow: function() { root.close(); }
                                    }
                                }
                            }

                            LazyTransitionLoader {
                                id: appearancePageLoader
                                anchors.fill: parent
                                shouldBeActive: root.activeTab === "appearance"

                                sourceComponent: Component {
                                    AppearancePage {
                                        closeWindow: function() { root.close(); }
                                    }
                                }
                            }

                            LazyTransitionLoader {
                                id: hyprlandPageLoader
                                anchors.fill: parent
                                shouldBeActive: root.activeTab === "hyprland"

                                sourceComponent: Component {
                                    HyprlandSystemPage {
                                        closeWindow: function() { root.close(); }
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
