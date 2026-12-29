pragma Singleton
pragma ComponentBehavior: Bound

import Quickshell.Io
import QtQuick

QtObject {
    id: root

    // Google Drive Sync State (waybar-gdrive-sync 4s poll)
    property string gdriveText: ""
    property string gdriveTooltip: ""
    property string gdriveClass: "disabled"

    // fcitx5 Input Method State (event-driven on tray change + click)
    property string fcitxImName: ""
    readonly property bool isVietnamese: fcitxImName.indexOf("unikey") !== -1
        || fcitxImName.indexOf("bamboo") !== -1
        || fcitxImName.indexOf("viet") !== -1

    function refreshFcitx() {
        if (!root.fcitxProc.running)
            root.fcitxProc.running = true;
    }

    function scheduleFcitxRefresh() {
        root.fcitxRefreshDelay.restart();
    }

    readonly property Process fcitxProc: Process {
        command: ["fcitx5-remote", "-n"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.fcitxImName = text.trim().toLowerCase();
            }
        }
    }

    readonly property Timer fcitxRefreshDelay: Timer {
        interval: 80
        repeat: false
        onTriggered: root.refreshFcitx()
    }

    readonly property Process gdriveProcess: Process {
        command: [EnvConfig.scriptPath("waybar-gdrive-sync")]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = text.trim();
                if (!raw) {
                    root.gdriveText = "";
                    root.gdriveTooltip = "";
                    root.gdriveClass = "disabled";
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    root.gdriveText = parsed.text || "";
                    root.gdriveTooltip = parsed.tooltip || "";
                    root.gdriveClass = parsed.class || "idle";
                } catch (e) {
                    root.gdriveText = "";
                    root.gdriveTooltip = "";
                    root.gdriveClass = "disabled";
                }
            }
        }
    }

    readonly property Timer gdriveTimer: Timer {
        interval: 4000
        running: ShellConfig.showGdrive
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (!root.gdriveProcess.running)
                root.gdriveProcess.running = true;
        }
    }

    Component.onCompleted: root.refreshFcitx()
}
