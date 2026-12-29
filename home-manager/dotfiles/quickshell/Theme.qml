pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

QtObject {
    id: root

    readonly property string name: themeMode === "dynamic" ? "Dynamic (Matugen)" : "Catppuccin Mocha (Electric Blue)"
    property string themeMode: "static"
    property int themeTransitionMs: 2000

    readonly property string homeDir: Quickshell.env("HOME") || ""
    readonly property string colorsFilePath: homeDir !== "" ? (homeDir + "/.cache/diy-theme/colors.json") : ""

    // Palette tokens (live-updated from ~/.cache/diy-theme/colors.json; defaults to Catppuccin Mocha + Electric Blue)
    property color base: "#1e1e2e"
    property color mantle: "#181825"
    property color crust: "#11111b"
    property color surface0: "#313244"
    property color surface1: "#45475a"
    property color surface2: "#585b70"
    property color overlay0: "#6c7086"
    property color overlay1: "#7f849c"
    property color text: "#cdd6f4"
    property color subtext1: "#bac2de"
    property color subtext0: "#a6adc8"

    Behavior on base { ColorAnimation { duration: root.themeTransitionMs; easing.type: Easing.InOutCubic } }
    Behavior on mantle { ColorAnimation { duration: root.themeTransitionMs; easing.type: Easing.InOutCubic } }
    Behavior on crust { ColorAnimation { duration: root.themeTransitionMs; easing.type: Easing.InOutCubic } }
    Behavior on surface0 { ColorAnimation { duration: root.themeTransitionMs; easing.type: Easing.InOutCubic } }
    Behavior on surface1 { ColorAnimation { duration: root.themeTransitionMs; easing.type: Easing.InOutCubic } }
    Behavior on surface2 { ColorAnimation { duration: root.themeTransitionMs; easing.type: Easing.InOutCubic } }
    Behavior on overlay0 { ColorAnimation { duration: root.themeTransitionMs; easing.type: Easing.InOutCubic } }
    Behavior on overlay1 { ColorAnimation { duration: root.themeTransitionMs; easing.type: Easing.InOutCubic } }
    Behavior on text { ColorAnimation { duration: root.themeTransitionMs; easing.type: Easing.InOutCubic } }
    Behavior on subtext1 { ColorAnimation { duration: root.themeTransitionMs; easing.type: Easing.InOutCubic } }
    Behavior on subtext0 { ColorAnimation { duration: root.themeTransitionMs; easing.type: Easing.InOutCubic } }

    // Translucent & glass tokens derived from active palette
    property real surfaceOpacity: 0.92
    readonly property real clampedSurfaceOpacity: Math.max(0.50, Math.min(1.00, isNaN(surfaceOpacity) ? 0.92 : surfaceOpacity))
    readonly property color baseTranslucent: Qt.rgba(base.r, base.g, base.b, clampedSurfaceOpacity)
    readonly property color taskbarBg: Qt.rgba(crust.r, crust.g, crust.b, 0.88)
    readonly property color surfaceTranslucent: Qt.rgba(surface0.r, surface0.g, surface0.b, clampedSurfaceOpacity)
    readonly property color surfaceElevated: Qt.rgba(mantle.r, mantle.g, mantle.b, 0.96)
    readonly property color surfaceHover: Qt.rgba(surface1.r, surface1.g, surface1.b, 0.68)

    // Electric Blue & semantic accents
    property color accent: "#89b4fa"
    property color accentActive: "#288cff"
    property color accentForeground: "#11111b"
    property color blue: "#89b4fa"
    property color sapphire: "#74c7ec"
    property color teal: "#94e2d5"
    property color green: "#a6e3a1"
    property color yellow: "#f9e2af"
    property color peach: "#fab387"
    property color red: "#f38ba8"
    property color mauve: "#cba6f7"

    Behavior on accent { ColorAnimation { duration: root.themeTransitionMs; easing.type: Easing.InOutCubic } }
    Behavior on accentActive { ColorAnimation { duration: root.themeTransitionMs; easing.type: Easing.InOutCubic } }
    Behavior on accentForeground { ColorAnimation { duration: root.themeTransitionMs; easing.type: Easing.InOutCubic } }
    Behavior on blue { ColorAnimation { duration: root.themeTransitionMs; easing.type: Easing.InOutCubic } }
    Behavior on sapphire { ColorAnimation { duration: root.themeTransitionMs; easing.type: Easing.InOutCubic } }
    Behavior on teal { ColorAnimation { duration: root.themeTransitionMs; easing.type: Easing.InOutCubic } }
    Behavior on red { ColorAnimation { duration: root.themeTransitionMs; easing.type: Easing.InOutCubic } }
    Behavior on mauve { ColorAnimation { duration: root.themeTransitionMs; easing.type: Easing.InOutCubic } }

    // Typography
    readonly property string fontFamily: "JetBrainsMono Nerd Font"
    readonly property string fontFamilySans: "Roboto"
    readonly property int fontSizeXs: 10
    readonly property int fontSizeSm: 11
    readonly property int fontSizeMd: 12
    readonly property int fontSizeLg: 14
    readonly property int fontSizeXl: 16
    readonly property int iconSizeSm: 14
    readonly property int iconSizeMd: 16
    readonly property int iconSizeLg: 20

    // Spacing & layout
    readonly property int spaceXs: 4
    readonly property int spaceSm: 8
    readonly property int spaceMd: 12
    readonly property int spaceLg: 16
    readonly property int spaceXl: 24
    readonly property int barHeight: 30
    readonly property int barMargin: 8
    readonly property int pillHeight: 28

    // Corner radii & borders
    readonly property int radiusSm: 6
    readonly property int radiusMd: 10
    readonly property int radiusLg: 16
    readonly property int radiusPill: 999
    readonly property int borderWidth: 1
    readonly property color borderColor: surface1
    readonly property color borderActive: accent
    readonly property color glassBorder: Qt.rgba(text.r, text.g, text.b, 0.08)

    // Motion & micro-interactions (One UI OutQuint + Spatial/Effects Bezier)
    readonly property int animFast: 130
    readonly property int animNormal: 220
    readonly property int animGlide: 280
    readonly property int animSlow: 320
    readonly property real pressScale: 0.96

    // Spatial (movement, sizing, scale, workspace trail — subtle expressive overshoot)
    readonly property int animSpatialFast: 260
    readonly property var curveSpatialFast: [0.34, 1.24, 0.24, 1.0, 1, 1]
    readonly property int animSpatial: 360
    readonly property var curveSpatial: [0.36, 1.16, 0.22, 1.0, 1, 1]
    readonly property int animSpatialSlow: 460
    readonly property var curveSpatialSlow: [0.38, 1.20, 0.30, 1.0, 1, 1]

    // Effects (opacity, color, hover — zero overshoot, clean deceleration)
    readonly property int animEffectsFast: 140
    readonly property var curveEffectsFast: [0.31, 0.94, 0.34, 1.0, 1, 1]
    readonly property int animEffects: 200
    readonly property var curveEffects: [0.34, 0.84, 0.34, 1.0, 1, 1]
    readonly property int animEffectsSlow: 280
    readonly property var curveEffectsSlow: [0.34, 0.88, 0.34, 1.0, 1, 1]

    // Wheel & touchpad scroll step normalization
    readonly property int wheelStepThreshold: 120
    readonly property bool invertTouchpadBar: false

    function consumeWheelStep(state, wheel) {
        if (!state || !wheel || wheel.angleDelta.y === 0)
            return 0;
        const dy = wheel.angleDelta.y;
        const isTouchpad = (wheel.pixelDelta.y !== 0) || (Math.abs(dy) % 120 !== 0);
        const signedDy = (isTouchpad && root.invertTouchpadBar) ? -dy : dy;
        if ((state.accum > 0 && signedDy < 0) || (state.accum < 0 && signedDy > 0))
            state.accum = 0;
        state.accum += signedDy;
        if (Math.abs(state.accum) >= root.wheelStepThreshold) {
            const steps = Math.trunc(state.accum / root.wheelStepThreshold);
            state.accum -= steps * root.wheelStepThreshold;
            return steps;
        }
        return 0;
    }

    function resetDefaults() {
        themeMode = "static";
        base = "#1e1e2e";
        mantle = "#181825";
        crust = "#11111b";
        surface0 = "#313244";
        surface1 = "#45475a";
        surface2 = "#585b70";
        overlay0 = "#6c7086";
        overlay1 = "#7f849c";
        text = "#cdd6f4";
        subtext1 = "#bac2de";
        subtext0 = "#a6adc8";
        accent = "#89b4fa";
        accentActive = "#288cff";
        accentForeground = "#11111b";
        blue = "#89b4fa";
        sapphire = "#74c7ec";
        teal = "#94e2d5";
        green = "#a6e3a1";
        yellow = "#f9e2af";
        peach = "#fab387";
        red = "#f38ba8";
        mauve = "#cba6f7";
    }

    function applyColorsText(raw) {
        if (!raw || raw.trim() === "")
            return;
        try {
            const c = JSON.parse(raw);
            if (!c || typeof c !== "object")
                return;
            if (c.transitionDurationMs !== undefined) {
                const ms = Math.round(Number(c.transitionDurationMs));
                if (!isNaN(ms))
                    themeTransitionMs = Math.max(0, Math.min(10000, ms));
            }
            if (c.mode) themeMode = String(c.mode);
            if (c.base) base = c.base;
            if (c.mantle) mantle = c.mantle;
            if (c.crust) crust = c.crust;
            if (c.surface0) surface0 = c.surface0;
            if (c.surface1) surface1 = c.surface1;
            if (c.surface2) surface2 = c.surface2;
            if (c.overlay0) overlay0 = c.overlay0;
            if (c.overlay1) overlay1 = c.overlay1;
            if (c.text) text = c.text;
            if (c.subtext1) subtext1 = c.subtext1;
            if (c.subtext0) subtext0 = c.subtext0;
            if (c.accent) accent = c.accent;
            if (c.accentActive) accentActive = c.accentActive;
            if (c.onAccent) accentForeground = c.onAccent;
            if (c.blue) blue = c.blue;
            if (c.sapphire) sapphire = c.sapphire;
            if (c.teal) teal = c.teal;
            if (c.green) green = c.green;
            if (c.yellow) yellow = c.yellow;
            if (c.peach) peach = c.peach;
            if (c.red) red = c.red;
            if (c.mauve) mauve = c.mauve;
        } catch (e) {
            // Keep active palette on malformed partial writes
        }
    }

    readonly property FileView colorsWatcher: FileView {
        path: root.colorsFilePath
        watchChanges: root.colorsFilePath !== ""
        onFileChanged: reload()
        onLoaded: root.applyColorsText(text())
        onLoadFailed: root.resetDefaults()
    }
}
