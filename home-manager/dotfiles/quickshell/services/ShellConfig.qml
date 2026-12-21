pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

QtObject {
    id: root

    readonly property string stateDir: {
        const xdg = (Quickshell.env("XDG_STATE_HOME") || "").trim();
        if (xdg.length > 0)
            return xdg + "/quickshell";
        return EnvConfig.homeDir.length > 0 ? (EnvConfig.homeDir + "/.local/state/quickshell") : "";
    }
    readonly property string settingsPath: stateDir.length > 0 ? (stateDir + "/settings.json") : ""

    property bool _pendingWrite: false

    // Typed bar module visibility & appearance settings (hot-reloaded via FileView + JsonAdapter)
    property alias showWorkspaces: settingsAdapter.showWorkspaces
    property alias showClock: settingsAdapter.showClock
    property alias showMpris: settingsAdapter.showMpris
    property alias showAudio: settingsAdapter.showAudio
    property alias showNetwork: settingsAdapter.showNetwork
    property alias showGdrive: settingsAdapter.showGdrive
    property alias showBattery: settingsAdapter.showBattery
    property alias showTray: settingsAdapter.showTray
    property alias showQuickSettings: settingsAdapter.showQuickSettings
    property alias surfaceOpacity: settingsAdapter.surfaceOpacity

    function writeAdapter() {
        if (root.stateDir.length === 0)
            return;
        root._pendingWrite = true;
        if (!root.ensureDirProc.running)
            root.ensureDirProc.running = true;
    }

    readonly property Process ensureDirProc: Process {
        command: ["mkdir", "-p", root.stateDir]
        onExited: function(exitCode, exitStatus) {
            if (exitCode === 0 && root._pendingWrite) {
                root._pendingWrite = false;
                root.settingsFile.writeAdapter();
            }
        }
    }

    readonly property FileView settingsFile: FileView {
        id: fileView
        path: root.settingsPath
        watchChanges: root.settingsPath.length > 0

        onFileChanged: reload()
        onLoadFailed: function(error) {
            if (error === FileViewError.FileNotFound)
                root.writeAdapter();
        }
        onAdapterUpdated: root.writeAdapter()

        JsonAdapter {
            id: settingsAdapter

            property bool showWorkspaces: true
            property bool showClock: true
            property bool showMpris: true
            property bool showAudio: true
            property bool showNetwork: true
            property bool showGdrive: true
            property bool showBattery: true
            property bool showTray: true
            property bool showQuickSettings: true
            property real surfaceOpacity: 0.92
        }
    }
}
