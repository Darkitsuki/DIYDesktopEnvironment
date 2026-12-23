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
    property string activeTab: "home"
    property string activeSubPage: ""
    property string activeSubPageTitle: ""
    property var activeSubPageContext: ({})
    property bool searchVisible: false
    property string searchQuery: ""
    property string pendingGroupTitle: ""

    signal focusGroupRequested()
    signal subPageSyncRequested()

    readonly property var tabs: [
        {
            id: "home",
            category: "OVERVIEW",
            icon: "󰋜",
            label: "Home",
            pageFile: "HomePage.qml",
            keywords: "home overview dashboard status quick actions summary",
            sections: [
                {
                    label: "System Overview",
                    groupTitle: "System Overview",
                    keywords: "os distro hostname kernel uptime overrides summary"
                },
                {
                    label: "Connectivity",
                    groupTitle: "Connectivity",
                    keywords: "wifi wi-fi hotspot bluetooth toggle quick"
                },
                {
                    label: "Power & Performance",
                    groupTitle: "Power & Performance",
                    keywords: "battery health wattage profile performance balanced power-saver fan boost"
                },
                {
                    label: "Display & Quick Actions",
                    groupTitle: "Display & Quick Actions",
                    keywords: "brightness backlight night light lock screen reload hyprland"
                }
            ]
        },
        {
            id: "network",
            category: "CONNECTIVITY",
            icon: "󰤨",
            label: "Network & Bluetooth",
            pageFile: "NetworkBluetoothPage.qml",
            keywords: "network wifi wi-fi bluetooth hotspot nmtui wireless internet devices dns saved ble static dhcp ipv4 ipv6 ipv6 dns static ipv6 mac privacy random cloned password psk priority ssid wifi band 5 ghz 2.4 ghz 5ghz 2.4ghz band lock prefer band bssid band steering wifi quality ping latency jitter packet loss rssi signal diagnostics speed download upload throughput bandwidth speedtest clients alias rename timeout block a2dp hfp hsp handsfree headset codec",
            sections: [
                {
                    label: "Wi-Fi",
                    groupTitle: "Wi-Fi",
                    keywords: "wifi wi-fi wireless ssid connect disconnect nmtui"
                },
                {
                    label: "Wi-Fi Details & DNS",
                    groupTitle: "IPv4 & DNS Configuration",
                    subPage: "wifi-details",
                    subPageTitle: "Wi-Fi Details & DNS",
                    keywords: "dns custom dhcp static ipv4 ipv6 ipv6 dns static ipv6 cloudflare google quad9 ip gateway mac privacy random cloned password psk priority frequency rate autoconnect metered wifi band 5 ghz 2.4 ghz band lock prefer band bssid band steering wifi quality ping latency jitter packet loss rssi signal diagnostics speed download upload throughput bandwidth speedtest"
                },
                {
                    label: "Saved Wi-Fi Networks",
                    groupTitle: "Saved Wi-Fi Networks",
                    subPage: "saved-wifi",
                    subPageTitle: "Saved Wi-Fi Networks",
                    keywords: "saved profiles hidden ssid join forget autoconnect"
                },
                {
                    label: "Hotspot Settings",
                    groupTitle: "Hotspot Settings",
                    subPage: "hotspot-config",
                    subPageTitle: "Hotspot Settings",
                    keywords: "hotspot access point ap ssid password passphrase band 5ghz 2.4ghz clients share tether"
                },
                {
                    label: "Wi-Fi Hotspot",
                    groupTitle: "Wi-Fi Hotspot",
                    keywords: "hotspot access point toggle power"
                },
                {
                    label: "Bluetooth",
                    groupTitle: "Bluetooth",
                    keywords: "bluetooth bt headphones audio devices power scan"
                },
                {
                    label: "Bluetooth Adapter & Devices",
                    groupTitle: "Adapter Settings",
                    subPage: "bluetooth-advanced",
                    subPageTitle: "Bluetooth Adapter & Devices",
                    keywords: "bluetooth adapter alias rename timeout discoverable pairable trust untrust block unblock remove forget a2dp hfp hsp handsfree headset audio profile codec unnamed ble hide pair"
                }
            ]
        },
        {
            id: "sound",
            category: "HARDWARE",
            icon: "󰕾",
            label: "Sound",
            pageFile: "SoundPage.qml",
            keywords: "sound audio volume speaker output input microphone mic mixer pavucontrol",
            sections: [
                {
                    label: "Output",
                    groupTitle: "Output",
                    keywords: "output speaker headphones hdmi master volume mute sink"
                },
                {
                    label: "Input",
                    groupTitle: "Input",
                    keywords: "input microphone mic capture gain mute source"
                },
                {
                    label: "Volume Mixer",
                    groupTitle: "Volume Mixer",
                    keywords: "mixer volume per-app application stream playback mute"
                },
                {
                    label: "Open Pavucontrol",
                    groupTitle: "Open Pavucontrol",
                    keywords: "pavucontrol pulseaudio pipewire port routing"
                }
            ]
        },
        {
            id: "display",
            category: "HARDWARE",
            icon: "󰍹",
            label: "Display & Graphics",
            pageFile: "DisplayGraphicsPage.qml",
            keywords: "display monitor screen brightness backlight ddc hdr gpu nvidia d3cold graphics scale refresh night light rotation vrr resolution",
            sections: [
                {
                    label: "Connected Displays",
                    groupTitle: "Connected Displays",
                    keywords: "monitor display screen hdr sdr connected"
                },
                {
                    label: "Display Mode & Color",
                    groupTitle: "Display Mode",
                    subPage: "display-mode",
                    subPageTitle: "Display Mode & Color",
                    keywords: "resolution scale refresh rate hz rotation transform vrr adaptive sync color mode revert"
                },
                {
                    label: "Night Light",
                    groupTitle: "Night Light",
                    keywords: "night light color temperature kelvin warm blue light hyprsunset wlsunset"
                },
                {
                    label: "Brightness",
                    groupTitle: "Brightness",
                    keywords: "brightness backlight dim external ddc ddcutil"
                },
                {
                    label: "Hybrid Graphics",
                    groupTitle: "Hybrid Graphics",
                    keywords: "gpu graphics nvidia igpu dgpu d3cold suspended power state"
                }
            ]
        },
        {
            id: "power",
            category: "HARDWARE",
            icon: "󰁹",
            label: "Power & Thermal",
            pageFile: "PowerThermalPage.qml",
            keywords: "power battery thermal cpu temp profile performance balanced saver fan boost cooling lock suspend logout reboot shutdown idle screen dim dpms timeout hypridle",
            sections: [
                {
                    label: "Battery Health & Power",
                    groupTitle: "Battery Health & Power",
                    keywords: "battery health capacity wh design cycles cycle count charge limit threshold watt power draw time remaining"
                },
                {
                    label: "Thermal Telemetry",
                    groupTitle: "Thermal Telemetry",
                    keywords: "cpu temperature temp thermal sensor hwmon"
                },
                {
                    label: "Power Profile",
                    groupTitle: "Power Profile",
                    keywords: "power profile performance balanced power-saver efficiency"
                },
                {
                    label: "Cooling & Fan",
                    groupTitle: "Cooling & Fan",
                    keywords: "fan boost cooling rpm max airflow"
                },
                {
                    label: "Screen Lock & Idle",
                    groupTitle: "Screen Lock & Idle",
                    subPage: "power-idle",
                    subPageTitle: "Screen Lock & Idle",
                    keywords: "idle lock hypridle suspend dpms screen lock timeout dim sleep daemon"
                },
                {
                    label: "Session Actions",
                    groupTitle: "Session Actions",
                    keywords: "lock suspend logout reboot shutdown poweroff session"
                }
            ]
        },
        {
            id: "input",
            category: "HARDWARE",
            icon: "󰍽",
            label: "Input",
            pageFile: "InputPage.qml",
            keywords: "input keyboard mouse touchpad pointer sensitivity accel acceleration natural scroll tap click repeat rate delay layout devices scroll-sync ratio chromium brave chrome electron code firefox zen terminal kitty alacritty per-app",
            sections: [
                {
                    label: "Keyboard",
                    groupTitle: "Keyboard",
                    keywords: "keyboard layout variant repeat rate delay caps numlock"
                },
                {
                    label: "Mouse & Pointer",
                    groupTitle: "Mouse & Pointer",
                    keywords: "mouse pointer sensitivity accel acceleration flat adaptive natural scroll"
                },
                {
                    label: "Touchpad",
                    groupTitle: "Touchpad",
                    keywords: "touchpad tap click natural scroll disable while typing scroll factor"
                },
                {
                    label: "Scroll Sync Rules",
                    groupTitle: "Scroll Sync Rules",
                    subPage: "input-scroll-sync",
                    subPageTitle: "Scroll Sync Rules",
                    keywords: "scroll scroll-sync ratio chromium brave chrome electron code firefox zen terminal kitty alacritty per-app touchpad scroll"
                },
                {
                    label: "Connected Devices",
                    groupTitle: "Connected Devices",
                    keywords: "devices hid keyboard mouse touchpad list"
                },
                {
                    label: "Persistent Configuration",
                    groupTitle: "Persistent Configuration",
                    keywords: "input overrides save persist config"
                }
            ]
        },
        {
            id: "storage",
            category: "HARDWARE",
            icon: "󰋊",
            label: "Storage",
            pageFile: "StoragePage.qml",
            keywords: "storage disk drive mount unmount eject usb sd card nvme partition space usage lsblk cleanup clean cache pacman yay aur trash journal thumbnails",
            sections: [
                {
                    label: "Mounted Volumes",
                    groupTitle: "Mounted Volumes",
                    keywords: "mounted volume partition filesystem disk space usage root home"
                },
                {
                    label: "Removable & External Drives",
                    groupTitle: "Removable & External Drives",
                    keywords: "usb sd card removable external drive mount unmount eject udisks"
                },
                {
                    label: "Storage Cleanup",
                    groupTitle: "Storage Cleanup",
                    subPage: "storage-cleanup",
                    subPageTitle: "Storage Cleanup",
                    keywords: "cleanup clean cache pacman yay paru aur trash journal thumbnails paccache vacuum logs storage sense"
                },
                {
                    label: "Physical Disks",
                    groupTitle: "Physical Disks",
                    keywords: "disk nvme sata ssd hdd block device lsblk"
                }
            ]
        },
        {
            id: "appearance",
            category: "DESKTOP",
            icon: "󰏘",
            label: "Appearance & Shell",
            pageFile: "AppearancePage.qml",
            keywords: "appearance theme matugen catppuccin wallpaper bar modules workspaces clock mpris tray opacity dark gtk",
            sections: [
                {
                    label: "Theme",
                    groupTitle: "Theme",
                    keywords: "theme catppuccin mocha matugen dynamic static wallpaper picker colors"
                },
                {
                    label: "Bar Modules",
                    groupTitle: "Bar Modules",
                    keywords: "bar modules workspaces clock mpris tray network status"
                },
                {
                    label: "Window Surface",
                    groupTitle: "Window Surface",
                    keywords: "opacity surface transparency glass"
                },
                {
                    label: "Dark Theme Sync",
                    groupTitle: "Dark Theme Sync",
                    keywords: "dark gtk qt icon colloid theme sync"
                }
            ]
        },
        {
            id: "keybinds",
            category: "DESKTOP",
            icon: "󰌌",
            label: "Keybinds",
            pageFile: "KeybindsPage.qml",
            keywords: "keybinds shortcuts hotkeys keyboard bindings super alt hyprland",
            sections: [
                {
                    label: "Keybind Editor",
                    groupTitle: "Keybind Editor",
                    keywords: "keybind shortcut hotkey binding super alt edit hyprland"
                }
            ]
        },
        {
            id: "hyprland",
            category: "SYSTEM",
            icon: "󰒓",
            label: "Hyprland & System",
            pageFile: "HyprlandSystemPage.qml",
            keywords: "hyprland compositor gaps rounding opacity blur hyprmod cloud sync rclone overrides reset",
            sections: [
                {
                    label: "Gaps & Borders",
                    groupTitle: "Gaps & Borders",
                    keywords: "gaps border rounding corners layout"
                },
                {
                    label: "Window Effects",
                    groupTitle: "Window Effects",
                    keywords: "blur inactive opacity shadow effects"
                },
                {
                    label: "Control Center Overrides",
                    groupTitle: "Control Center Overrides",
                    keywords: "overrides saved reset defaults clear state"
                },
                {
                    label: "HyprMod & Cloud Sync",
                    groupTitle: "HyprMod & Cloud Sync",
                    keywords: "hyprmod rclone cloud backup gdrive sync reload"
                }
            ]
        },
        {
            id: "apps",
            category: "SYSTEM",
            icon: "󰀻",
            label: "Apps & Defaults",
            pageFile: "AppsDefaultsPage.qml",
            keywords: "apps defaults browser file manager pdf image video editor mime xdg-mime update upgrade pacman checkupdates aur yay paru packages",
            sections: [
                {
                    label: "Default Apps",
                    groupTitle: "Default Apps",
                    keywords: "default browser file manager pdf image video editor mime xdg-mime"
                },
                {
                    label: "System Updates",
                    groupTitle: "System Updates",
                    keywords: "update upgrade pacman checkupdates aur yay paru packages"
                }
            ]
        },
        {
            id: "services",
            category: "SYSTEM",
            icon: "󰒋",
            label: "Services",
            pageFile: "ServicesPage.qml",
            keywords: "services systemd daemon units user logs journalctl restart start stop failed autostart startup login desktop apps",
            sections: [
                {
                    label: "Failed",
                    groupTitle: "Failed",
                    keywords: "failed unit error systemd service crash"
                },
                {
                    label: "Active",
                    groupTitle: "Active",
                    keywords: "active running systemd daemon service restart stop logs journalctl"
                },
                {
                    label: "Inactive",
                    groupTitle: "Inactive",
                    keywords: "inactive stopped systemd unit start enable"
                },
                {
                    label: "Autostart Apps",
                    groupTitle: "Autostart Apps",
                    keywords: "autostart startup login desktop apps"
                }
            ]
        },
        {
            id: "about",
            category: "SYSTEM",
            icon: "󰋼",
            label: "About",
            pageFile: "AboutPage.qml",
            keywords: "about system info os kernel hardware cpu memory gpu hyprland quickshell qt version uptime copy",
            sections: [
                {
                    label: "System",
                    groupTitle: "System",
                    keywords: "os distro hostname kernel uptime arch linux"
                },
                {
                    label: "Desktop & Shell",
                    groupTitle: "Desktop & Shell",
                    keywords: "hyprland quickshell qt wayland version session"
                },
                {
                    label: "Hardware",
                    groupTitle: "Hardware",
                    keywords: "cpu memory ram gpu hardware copy specs"
                }
            ]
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

    function _queryTokens(rawQuery): var {
        const q = (rawQuery || "").trim().toLowerCase();
        if (q.length === 0)
            return [];
        return q.split(/\s+/).filter(function(t) { return t.length > 0; });
    }

    function _matchesAllTokens(haystack, tokens): bool {
        if (tokens.length === 0)
            return true;
        const text = (haystack || "").toLowerCase();
        for (let i = 0; i < tokens.length; i++) {
            if (text.indexOf(tokens[i]) === -1)
                return false;
        }
        return true;
    }

    function matchedSectionsForTab(item, queryStr): var {
        const tokens = root._queryTokens(queryStr !== undefined ? queryStr : root.searchQuery);
        const sections = (item && item.sections && typeof item.sections.length === "number")
            ? item.sections
            : null;
        if (tokens.length === 0 || !sections)
            return [];
        const directHits = [];
        const combinedHits = [];
        const tabHay = (item.label || "") + " " + (item.keywords || "");
        for (let i = 0; i < sections.length; i++) {
            const sec = sections[i];
            if (!sec)
                continue;
            const secHay = (sec.label || "") + " " + (sec.groupTitle || "") + " " + (sec.keywords || "");
            if (root._matchesAllTokens(secHay, tokens)) {
                directHits.push(sec);
            } else if (root._matchesAllTokens(tabHay + " " + secHay, tokens)) {
                // Only add combined hit if at least one token matched the section itself
                let secTouched = false;
                const secLow = secHay.toLowerCase();
                for (let k = 0; k < tokens.length; k++) {
                    if (secLow.indexOf(tokens[k]) !== -1) {
                        secTouched = true;
                        break;
                    }
                }
                if (secTouched)
                    combinedHits.push(sec);
            }
        }
        const merged = directHits.concat(combinedHits);
        return merged.slice(0, 3);
    }

    function itemMatchesSearch(item, queryStr): bool {
        const q = queryStr !== undefined ? queryStr : root.searchQuery;
        const tokens = root._queryTokens(q);
        if (tokens.length === 0)
            return true;
        if (!item)
            return false;
        const tabHay = (item.label || "") + " " + (item.keywords || "");
        if (root._matchesAllTokens(tabHay, tokens))
            return true;
        return root.matchedSectionsForTab(item, q).length > 0;
    }

    function sectionHasMatch(section, queryStr): bool {
        const q = queryStr !== undefined ? queryStr : root.searchQuery;
        const items = (section && section.items && typeof section.items.length === "number")
            ? section.items
            : null;
        if (!items)
            return false;
        for (let i = 0; i < items.length; i++) {
            if (root.itemMatchesSearch(items[i], q))
                return true;
        }
        return false;
    }

    function pushSubPage(subId, subTitle, ctx): void {
        const cleanId = (subId || "").trim();
        if (cleanId.length === 0) {
            root.popSubPage();
            return;
        }
        // Strict depth-2 cap: replaces any current sub-page rather than nesting deeper
        root.activeSubPage = cleanId;
        root.activeSubPageTitle = (subTitle || "").trim();
        root.activeSubPageContext = (ctx && typeof ctx === "object") ? ctx : ({});
        root.subPageSyncRequested();
    }

    function popSubPage(): void {
        if (root.activeSubPage.length === 0
            && root.activeSubPageTitle.length === 0)
            return;
        root.activeSubPage = "";
        root.activeSubPageTitle = "";
        root.activeSubPageContext = ({});
        root.subPageSyncRequested();
    }

    function navigateTo(tabId, groupTitle, subPage, subPageTitle, subCtx): void {
        const targetTab = root.normalizeTab(tabId);
        const targetSub = (subPage || "").trim();
        root.pendingGroupTitle = (groupTitle || "").trim();
        if (targetSub.length > 0) {
            root.activeSubPage = targetSub;
            root.activeSubPageTitle = (subPageTitle || "").trim();
            root.activeSubPageContext = (subCtx && typeof subCtx === "object") ? subCtx : ({});
        } else {
            root.activeSubPage = "";
            root.activeSubPageTitle = "";
            root.activeSubPageContext = ({});
        }

        if (root.activeTab === targetTab) {
            root.subPageSyncRequested();
            if (root.pendingGroupTitle.length > 0)
                root.focusGroupRequested();
        } else {
            root.activeTab = targetTab;
        }
    }

    function jumpToFirstMatch(): bool {
        let fallbackTab = "";
        for (let i = 0; i < root.navSections.length; i++) {
            const items = root.navSections[i].items;
            for (let j = 0; j < items.length; j++) {
                const tab = items[j];
                if (!root.itemMatchesSearch(tab))
                    continue;
                const secHits = root.matchedSectionsForTab(tab, root.searchQuery);
                if (secHits.length > 0) {
                    const hit = secHits[0];
                    root.navigateTo(
                        tab.id,
                        hit.groupTitle || "",
                        hit.subPage || "",
                        hit.subPageTitle || hit.label || "",
                        {}
                    );
                    return true;
                }
                if (fallbackTab.length === 0)
                    fallbackTab = tab.id;
            }
        }
        if (fallbackTab.length > 0) {
            root.navigateTo(fallbackTab, "", "", "", {});
            return true;
        }
        return false;
    }

    function open(tab): void {
        const requested = (tab || "").trim();
        root.pendingGroupTitle = "";
        root.activeSubPage = "";
        root.activeSubPageTitle = "";
        root.activeSubPageContext = ({});
        root.activeTab = requested.length > 0 ? root.normalizeTab(requested) : "home";
        root.isOpen = true;
    }

    function close(): void {
        root.searchVisible = false;
        root.searchQuery = "";
        root.pendingGroupTitle = "";
        root.activeSubPage = "";
        root.activeSubPageTitle = "";
        root.activeSubPageContext = ({});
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
                        } else if (root.activeSubPage.length > 0) {
                            root.popSubPage();
                        } else {
                            root.close();
                        }
                        event.accepted = true;
                    } else if ((event.modifiers & Qt.AltModifier) && event.key === Qt.Key_Left) {
                        if (root.activeSubPage.length > 0) {
                            root.popSubPage();
                            event.accepted = true;
                        }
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

                        // Level-2 Back button (‹) when inside a sub-page
                        Rectangle {
                            id: subBackBtn
                            visible: root.activeSubPage.length > 0
                            z: 1
                            anchors.left: parent.left
                            anchors.leftMargin: win.isCompact ? 50 : 12
                            anchors.verticalCenter: parent.verticalCenter
                            implicitWidth: backBtnRow.implicitWidth + 16
                            implicitHeight: 28
                            radius: 8
                            scale: subBackMouse.pressed ? Theme.pressScale : 1.0
                            color: subBackMouse.containsMouse ? Theme.surfaceHover : Theme.surfaceTranslucent
                            border.width: Theme.borderWidth
                            border.color: subBackMouse.containsMouse ? Theme.accent : Theme.glassBorder

                            Behavior on scale { Anim { kind: "spatialFast" } }
                            Behavior on color { CAnim { kind: "effectsFast" } }
                            Behavior on border.color { CAnim { kind: "effectsFast" } }

                            Row {
                                id: backBtnRow
                                anchors.centerIn: parent
                                spacing: 4

                                Text {
                                    text: "‹"
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: 15
                                    font.weight: Font.DemiBold
                                    color: subBackMouse.containsMouse ? Theme.accent : Theme.text
                                }

                                Text {
                                    text: "Back"
                                    font.family: Theme.fontFamilySans
                                    font.pixelSize: Theme.fontSizeSm
                                    font.weight: Font.Medium
                                    color: subBackMouse.containsMouse ? Theme.accent : Theme.subtext1
                                }
                            }

                            MouseArea {
                                id: subBackMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.popSubPage()
                            }
                        }

                        // Level-1 centered title OR Level-2 breadcrumb ([Tab] / [Sub-Page])
                        Row {
                            id: headerBreadcrumb
                            z: 1
                            anchors.centerIn: parent
                            spacing: 6

                            Text {
                                text: root.activeTabLabel()
                                font.family: Theme.fontFamilySans
                                font.pixelSize: root.activeSubPage.length > 0 ? 13 : 15
                                font.weight: root.activeSubPage.length > 0 ? Font.Medium : Font.DemiBold
                                color: root.activeSubPage.length > 0
                                    ? (crumbTabMouse.containsMouse ? Theme.accent : Theme.subtext0)
                                    : Theme.text

                                MouseArea {
                                    id: crumbTabMouse
                                    anchors.fill: parent
                                    enabled: root.activeSubPage.length > 0
                                    hoverEnabled: root.activeSubPage.length > 0
                                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: root.popSubPage()
                                }
                            }

                            Text {
                                visible: root.activeSubPage.length > 0
                                text: "/"
                                font.family: Theme.fontFamilySans
                                font.pixelSize: 13
                                color: Theme.overlay1
                            }

                            Text {
                                visible: root.activeSubPage.length > 0
                                text: root.activeSubPageTitle.length > 0 ? root.activeSubPageTitle : root.activeSubPage
                                font.family: Theme.fontFamilySans
                                font.pixelSize: 14
                                font.weight: Font.DemiBold
                                color: Theme.text
                            }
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

                            Timer {
                                id: focusPendingGroupTimer
                                interval: 90
                                repeat: false
                                onTriggered: pageLoader.scrollAndHighlightPending()
                            }

                            function findPrefGroup(node, targetLower, partialMatch): var {
                                if (!node)
                                    return null;
                                if (node.isPrefGroup === true && node.visible !== false) {
                                    const titleLow = String(node.title || "").trim().toLowerCase();
                                    if (!partialMatch && titleLow === targetLower)
                                        return node;
                                    if (partialMatch && titleLow.indexOf(targetLower) !== -1)
                                        return node;
                                }
                                if (node.contentItem && node.contentItem !== node) {
                                    const inContent = pageLoader.findPrefGroup(node.contentItem, targetLower, partialMatch);
                                    if (inContent)
                                        return inContent;
                                }
                                const kids = node.children;
                                if (kids && kids.length > 0) {
                                    for (let i = 0; i < kids.length; i++) {
                                        const found = pageLoader.findPrefGroup(kids[i], targetLower, partialMatch);
                                        if (found)
                                            return found;
                                    }
                                }
                                return null;
                            }

                            function scrollAndHighlightPending(): void {
                                const targetTitle = root.pendingGroupTitle.trim();
                                root.pendingGroupTitle = "";
                                if (targetTitle.length === 0 || !pageLoader.item)
                                    return;

                                const pageItem = pageLoader.item as Flickable;
                                const rootNode = pageItem ? pageItem : pageLoader.item;
                                const targetLow = targetTitle.toLowerCase();
                                let group = pageLoader.findPrefGroup(rootNode, targetLow, false);
                                if (!group)
                                    group = pageLoader.findPrefGroup(rootNode, targetLow, true);
                                if (!group)
                                    return;

                                if (pageItem && pageItem.contentItem) {
                                    const pos = group.mapToItem(pageItem.contentItem, 0, 0);
                                    const maxY = Math.max(0, pageItem.contentHeight - pageItem.height);
                                    pageItem.contentY = Math.max(0, Math.min(maxY, pos.y - 24));
                                }

                                if (typeof group.pulseHighlight === "function")
                                    group.pulseHighlight();
                            }

                            function _syncPageItem(pageObj: var, resetScroll: bool): void {
                                if (!pageObj)
                                    return;
                                if ("openSubPage" in pageObj) {
                                    pageObj.openSubPage = function(subId, subTitle, ctx) {
                                        root.pushSubPage(subId, subTitle, ctx);
                                    };
                                }
                                if ("closeSubPage" in pageObj) {
                                    pageObj.closeSubPage = function() {
                                        root.popSubPage();
                                    };
                                }
                                if ("activeSubPageContext" in pageObj)
                                    pageObj.activeSubPageContext = root.activeSubPageContext;
                                if ("activeSubPage" in pageObj)
                                    pageObj.activeSubPage = root.activeSubPage;

                                if (resetScroll && root.pendingGroupTitle.length === 0) {
                                    const flick = pageLoader.item as Flickable;
                                    if (flick)
                                        flick.contentY = 0;
                                }
                            }

                            function loadActivePage(): void {
                                if (!root.isOpen) {
                                    fadeInAnim.stop();
                                    focusPendingGroupTimer.stop();
                                    pageLoader.source = "";
                                    return;
                                }
                                const tab = root.findTab(root.activeTab);
                                fadeInAnim.stop();
                                focusPendingGroupTimer.stop();
                                pageLoader.opacity = 0.0;
                                pageLoader.setSource(Qt.resolvedUrl("pages/" + tab.pageFile), {
                                    closeWindow: function() { root.close(); }
                                });
                            }

                            onLoaded: {
                                pageLoader._syncPageItem(pageLoader.item, false);
                                fadeInAnim.restart();
                                if (root.pendingGroupTitle.length > 0)
                                    focusPendingGroupTimer.restart();
                            }
                            Component.onCompleted: pageLoader.loadActivePage()
                            Component.onDestruction: {
                                focusPendingGroupTimer.stop();
                                pageLoader.source = "";
                            }

                            Connections {
                                target: root

                                function onActiveTabChanged() {
                                    pageLoader.loadActivePage();
                                }

                                function onSubPageSyncRequested() {
                                    if (pageLoader.status === Loader.Ready) {
                                        pageLoader._syncPageItem(pageLoader.item, true);
                                        if (root.pendingGroupTitle.length > 0)
                                            focusPendingGroupTimer.restart();
                                    }
                                }

                                function onFocusGroupRequested() {
                                    if (root.pendingGroupTitle.length > 0 && pageLoader.status === Loader.Ready)
                                        focusPendingGroupTimer.restart();
                                }

                                function onIsOpenChanged() {
                                    if (!root.isOpen) {
                                        fadeInAnim.stop();
                                        focusPendingGroupTimer.stop();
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
                                            if (root.jumpToFirstMatch()) {
                                                if (win.isCompact)
                                                    win.drawerOpen = false;
                                                windowRoot.forceActiveFocus();
                                            }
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
                            id: navFlick
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            contentWidth: width
                            contentHeight: navCol.implicitHeight + 16
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds

                            Connections {
                                target: root
                                function onSearchQueryChanged() {
                                    navFlick.contentY = 0;
                                }
                            }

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
                                        visible: root.sectionHasMatch(sectionCol.modelData, root.searchQuery)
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

                                            delegate: ColumnLayout {
                                                id: navItemWrap
                                                required property var modelData
                                                readonly property bool selected: root.activeTab === navItemWrap.modelData.id
                                                readonly property var sectionHits: root.matchedSectionsForTab(navItemWrap.modelData, root.searchQuery)

                                                visible: root.itemMatchesSearch(navItemWrap.modelData, root.searchQuery)
                                                Layout.fillWidth: true
                                                spacing: 3

                                                Rectangle {
                                                    id: navItem
                                                    Layout.fillWidth: true
                                                    implicitHeight: 40
                                                    radius: 10
                                                    scale: navMouse.pressed ? Theme.pressScale : 1.0
                                                    color: navItemWrap.selected
                                                        ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)
                                                        : (navMouse.containsMouse ? Theme.surfaceHover : "transparent")
                                                    border.width: Theme.borderWidth
                                                    border.color: navItemWrap.selected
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
                                                            text: navItemWrap.modelData.icon
                                                            font.family: Theme.fontFamily
                                                            font.pixelSize: Theme.fontSizeMd
                                                            color: navItemWrap.selected ? Theme.accent : Theme.subtext1
                                                        }

                                                        Text {
                                                            Layout.fillWidth: true
                                                            elide: Text.ElideRight
                                                            text: navItemWrap.modelData.label
                                                            font.family: Theme.fontFamilySans
                                                            font.pixelSize: 13
                                                            font.weight: navItemWrap.selected ? Font.DemiBold : Font.Normal
                                                            color: navItemWrap.selected ? Theme.text : Theme.subtext1
                                                        }
                                                    }

                                                    MouseArea {
                                                        id: navMouse
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            const topHit = navItemWrap.sectionHits.length > 0
                                                                ? navItemWrap.sectionHits[0]
                                                                : null;
                                                            root.navigateTo(
                                                                navItemWrap.modelData.id,
                                                                topHit ? (topHit.groupTitle || "") : "",
                                                                topHit ? (topHit.subPage || "") : "",
                                                                topHit ? (topHit.subPageTitle || topHit.label || "") : "",
                                                                {}
                                                            );
                                                            if (win.isCompact)
                                                                win.drawerOpen = false;
                                                        }
                                                    }
                                                }

                                                // Inline clickable section match sub-hits when search is active
                                                Repeater {
                                                    model: navItemWrap.sectionHits

                                                    delegate: Rectangle {
                                                        id: subHit
                                                        required property var modelData

                                                        Layout.fillWidth: true
                                                        Layout.leftMargin: 20
                                                        Layout.rightMargin: 4
                                                        implicitHeight: 26
                                                        radius: Theme.radiusSm
                                                        scale: subHitMouse.pressed ? Theme.pressScale : 1.0
                                                        color: subHitMouse.containsMouse
                                                            ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)
                                                            : Qt.rgba(Theme.surface1.r, Theme.surface1.g, Theme.surface1.b, 0.35)
                                                        border.width: Theme.borderWidth
                                                        border.color: subHitMouse.containsMouse
                                                            ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.50)
                                                            : "transparent"

                                                        Behavior on scale { Anim { kind: "spatialFast" } }
                                                        Behavior on color { CAnim { kind: "effectsFast" } }

                                                        RowLayout {
                                                            anchors.fill: parent
                                                            anchors.leftMargin: 8
                                                            anchors.rightMargin: 8
                                                            spacing: 6

                                                            Text {
                                                                text: "↳"
                                                                font.family: Theme.fontFamilySans
                                                                font.pixelSize: Theme.fontSizeXs
                                                                color: Theme.accent
                                                            }

                                                            Text {
                                                                Layout.fillWidth: true
                                                                elide: Text.ElideRight
                                                                text: subHit.modelData.label
                                                                font.family: Theme.fontFamilySans
                                                                font.pixelSize: Theme.fontSizeSm
                                                                font.weight: Font.Medium
                                                                color: subHitMouse.containsMouse ? Theme.text : Theme.subtext1
                                                            }
                                                        }

                                                        MouseArea {
                                                            id: subHitMouse
                                                            anchors.fill: parent
                                                            hoverEnabled: true
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: {
                                                                root.navigateTo(
                                                                    navItemWrap.modelData.id,
                                                                    subHit.modelData.groupTitle || "",
                                                                    subHit.modelData.subPage || "",
                                                                    subHit.modelData.subPageTitle || subHit.modelData.label || "",
                                                                    {}
                                                                );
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
