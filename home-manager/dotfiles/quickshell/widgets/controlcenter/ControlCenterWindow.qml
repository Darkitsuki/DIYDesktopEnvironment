pragma ComponentBehavior: Bound

import Quickshell
import QtQuick
import QtQuick.Layouts
import ".."
import "../.."
import "../../services"
// Required so Quickshell's VFS indexes pages/ and ../components/ for dynamic Loader.setSource()
// qmllint disable unused-imports
import "pages"
// qmllint enable unused-imports

Scope {
    id: root

    property bool isOpen: false
    property string activeTab: "appearance"
    property bool searchVisible: false
    property string searchQuery: ""

    readonly property var tabs: [
        {
            id: "network",
            category: "CONNECTIVITY",
            icon: "󰤨",
            label: "Network & Bluetooth",
            pageFile: "NetworkBluetoothPage.qml",
            keywords: "network wifi wi-fi bluetooth hotspot nmtui wireless internet devices"
        },
        {
            id: "sound",
            category: "HARDWARE",
            icon: "󰕾",
            label: "Sound",
            pageFile: "SoundPage.qml",
            keywords: "sound audio volume speaker output input microphone mic mixer pavucontrol"
        },
        {
            id: "display",
            category: "HARDWARE",
            icon: "󰍹",
            label: "Display & Graphics",
            pageFile: "DisplayGraphicsPage.qml",
            keywords: "display monitor screen brightness backlight ddc hdr gpu nvidia d3cold graphics"
        },
        {
            id: "power",
            category: "HARDWARE",
            icon: "󰁹",
            label: "Power & Thermal",
            pageFile: "PowerThermalPage.qml",
            keywords: "power battery thermal cpu temp profile performance balanced saver fan boost cooling lock suspend logout reboot shutdown idle screen dim timeout hypridle"
        },
        {
            id: "input",
            category: "HARDWARE",
            icon: "󰍽",
            label: "Input",
            pageFile: "InputPage.qml",
            keywords: "input keyboard mouse touchpad pointer sensitivity accel acceleration natural scroll tap click repeat rate delay layout devices"
        },
        {
            id: "storage",
            category: "HARDWARE",
            icon: "󰋊",
            label: "Storage",
            pageFile: "StoragePage.qml",
            keywords: "storage disk drive mount unmount eject usb sd card nvme partition space usage lsblk"
        },
        {
            id: "appearance",
            category: "DESKTOP",
            icon: "󰏘",
            label: "Appearance & Shell",
            pageFile: "AppearancePage.qml",
            keywords: "appearance theme matugen catppuccin wallpaper bar modules workspaces clock mpris tray opacity dark gtk"
        },
        {
            id: "keybinds",
            category: "DESKTOP",
            icon: "󰌌",
            label: "Keybinds",
            pageFile: "KeybindsPage.qml",
            keywords: "keybinds shortcuts hotkeys keyboard bindings super alt hyprland"
        },
        {
            id: "hyprland",
            category: "SYSTEM",
            icon: "󰒓",
            label: "Hyprland & System",
            pageFile: "HyprlandSystemPage.qml",
            keywords: "hyprland compositor gaps rounding opacity blur hyprmod cloud sync rclone"
        },
        {
            id: "services",
            category: "SYSTEM",
            icon: "󰒋",
            label: "Services",
            pageFile: "ServicesPage.qml",
            keywords: "services systemd daemon units user logs journalctl restart start stop failed"
        },
        {
            id: "about",
            category: "SYSTEM",
            icon: "󰋼",
            label: "About",
            pageFile: "AboutPage.qml",
            keywords: "about system info os kernel hardware cpu memory gpu hyprland quickshell qt version uptime copy"
        }
    ]

    readonly property var navSections: {
        const sections = [];
        const byCategory = {};
        for (let i = 0; i < root.tabs.length; i++) {
            const tab = root.tabs[i];
            if (!byCategory[tab.category]) {
                const section = {
                    category: tab.category,
                    items: []
                };
                byCategory[tab.category] = section;
                sections.push(section);
            }
            byCategory[tab.category].items.push(tab);
        }
        return sections;
    }

    function findTab(tabId) {
        const candidate = (tabId || "").trim().toLowerCase();
        for (let i = 0; i < root.tabs.length; i++) {
            if (root.tabs[i].id === candidate)
                return root.tabs[i];
        }
        return root.tabs[0];
    }

    function normalizeTab(tab) {
        return root.findTab(tab).id;
    }

    function activeTabLabel() {
        return root.findTab(root.activeTab).label;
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
                    return true;
                }
            }
        }
        return false;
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

            readonly property bool isCompact: win.width < 780
            readonly property int sidebarWidth: win.width >= 1180 ? 248 : 220
            property bool drawerOpen: false

            title: "Control Center"
            implicitWidth: 940
            implicitHeight: 640
            minimumSize: Qt.size(540, 480)
            color: "transparent"
            visible: true

            onIsCompactChanged: {
                if (!win.isCompact)
                    win.drawerOpen = false;
            }

            onVisibleChanged: {
                if (!win.visible) {
                    win.drawerOpen = false;
                    pageLoader.source = "";
                    if (root.isOpen)
                        root.close();
                }
            }

            Rectangle {
                id: windowRoot
                anchors.fill: parent
                color: Qt.rgba(Theme.base.r, Theme.base.g, Theme.base.b, Math.max(0.70, Math.min(1.0, ShellConfig.surfaceOpacity)))
                focus: true
                clip: true

                Component.onCompleted: forceActiveFocus()

                Keys.onPressed: function(event) {
                    if (event.key === Qt.Key_Escape) {
                        if (root.searchVisible) {
                            root.searchVisible = false;
                            root.searchQuery = "";
                        } else if (win.isCompact && win.drawerOpen) {
                            win.drawerOpen = false;
                        } else {
                            root.close();
                        }
                        event.accepted = true;
                    } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_F) {
                        root.searchVisible = true;
                        if (win.isCompact)
                            win.drawerOpen = true;
                        searchInput.forceActiveFocus();
                        event.accepted = true;
                    }
                }

                Behavior on color { CAnim { kind: "effects" } }

                // =============================================================
                // Main Content Pane (Full width on compact; offset when docked)
                // =============================================================
                ColumnLayout {
                    id: contentPane
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.right: parent.right
                    anchors.left: parent.left
                    anchors.leftMargin: win.isCompact ? 0 : win.sidebarWidth
                    spacing: 0

                    // Top Content Header (48px, optional drawer toggle + centered title + circular close)
                    Item {
                        Layout.fillWidth: true
                        implicitHeight: 48

                        MouseArea {
                            anchors.fill: parent
                            z: 0
                            onPressed: win.startSystemMove()
                        }

                        // Compact-mode sidebar drawer toggle (☰)
                        Rectangle {
                            id: drawerToggleBtn
                            visible: win.isCompact
                            z: 1
                            anchors.left: parent.left
                            anchors.leftMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            implicitWidth: 30
                            implicitHeight: 30
                            radius: 8
                            scale: drawerToggleMouse.pressed ? Theme.pressScale : 1.0
                            color: win.drawerOpen
                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20)
                                : (drawerToggleMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceTranslucent)
                            border.width: Theme.borderWidth
                            border.color: (win.drawerOpen || drawerToggleMouse.containsMouse) ? Theme.accent : Theme.glassBorder

                            Behavior on scale { Anim { kind: "spatialFast" } }
                            Behavior on color { CAnim { kind: "effectsFast" } }
                            Behavior on border.color { CAnim { kind: "effectsFast" } }

                            Text {
                                anchors.centerIn: parent
                                text: "☰"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: 13
                                color: win.drawerOpen ? Theme.accent : Theme.subtext1
                            }

                            MouseArea {
                                id: drawerToggleMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: win.drawerOpen = !win.drawerOpen
                            }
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

                    // Registry-driven dynamic page loader
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true

                        Loader {
                            id: pageLoader
                            anchors.fill: parent
                            opacity: 0.0

                            Anim {
                                id: fadeInAnim
                                target: pageLoader
                                property: "opacity"
                                from: 0.0
                                to: 1.0
                                kind: "effectsFast"
                            }

                            function loadActivePage(): void {
                                if (!root.isOpen) {
                                    fadeInAnim.stop();
                                    pageLoader.source = "";
                                    return;
                                }
                                const tab = root.findTab(root.activeTab);
                                fadeInAnim.stop();
                                pageLoader.opacity = 0.0;
                                pageLoader.setSource(Qt.resolvedUrl("pages/" + tab.pageFile), {
                                    closeWindow: function() { root.close(); }
                                });
                            }

                            onLoaded: fadeInAnim.restart()
                            Component.onCompleted: pageLoader.loadActivePage()
                            Component.onDestruction: pageLoader.source = ""

                            Connections {
                                target: root

                                function onActiveTabChanged() {
                                    pageLoader.loadActivePage();
                                }

                                function onIsOpenChanged() {
                                    if (!root.isOpen) {
                                        fadeInAnim.stop();
                                        pageLoader.source = "";
                                    }
                                }
                            }
                        }
                    }
                }

                // =============================================================
                // Compact-Mode Translucent Scrim (Click-to-Dismiss)
                // =============================================================
                Rectangle {
                    id: drawerScrim
                    z: 19
                    anchors.fill: parent
                    visible: win.isCompact && drawerScrim.opacity > 0.001
                    opacity: (win.isCompact && win.drawerOpen) ? 1.0 : 0.0
                    color: Qt.rgba(Theme.crust.r, Theme.crust.g, Theme.crust.b, 0.52)

                    Behavior on opacity { Anim { kind: "effectsFast" } }

                    MouseArea {
                        anchors.fill: parent
                        enabled: win.isCompact && win.drawerOpen
                        onClicked: win.drawerOpen = false
                    }
                }

                // =============================================================
                // Responsive Categorized Sidebar (Docked or Slide-Over Drawer)
                // =============================================================
                Rectangle {
                    id: navRail
                    z: 20
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: win.isCompact
                        ? Math.min(264, Math.max(220, Math.round(windowRoot.width * 0.68)))
                        : win.sidebarWidth
                    x: (!win.isCompact || win.drawerOpen) ? 0 : (-navRail.width - 2)
                    visible: !win.isCompact || navRail.x > -navRail.width
                    color: Qt.rgba(Theme.mantle.r, Theme.mantle.g, Theme.mantle.b, win.isCompact ? 0.96 : 0.88)

                    Behavior on x { Anim { kind: "spatialFast" } }
                    Behavior on width { Anim { kind: "spatialFast" } }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.rightMargin: 1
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
                                        Keys.onReturnPressed: {
                                            if (root.jumpToFirstMatch() && win.isCompact)
                                                win.drawerOpen = false;
                                        }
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
                                                    onClicked: {
                                                        root.activeTab = navItem.modelData.id;
                                                        if (win.isCompact)
                                                            win.drawerOpen = false;
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Right-edge 1px hairline divider
                    Rectangle {
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.right: parent.right
                        width: 1
                        color: Theme.glassBorder
                    }
                }
            }
        }
    }
}
