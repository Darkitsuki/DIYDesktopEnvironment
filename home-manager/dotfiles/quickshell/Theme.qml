pragma Singleton

import QtQuick

QtObject {
    readonly property string name: "Catppuccin Mocha (Electric Blue)"

    // Catppuccin Mocha palette
    readonly property color base: "#1e1e2e"
    readonly property color baseTranslucent: Qt.rgba(30 / 255, 30 / 255, 46 / 255, 0.92)
    readonly property color taskbarBg: Qt.rgba(17 / 255, 17 / 255, 27 / 255, 0.88)
    readonly property color surfaceTranslucent: Qt.rgba(49 / 255, 50 / 255, 68 / 255, 0.92)
    readonly property color surfaceElevated: Qt.rgba(36 / 255, 37 / 255, 56 / 255, 0.96)
    readonly property color surfaceHover: Qt.rgba(69 / 255, 71 / 255, 90 / 255, 0.68)
    readonly property color mantle: "#181825"
    readonly property color crust: "#11111b"
    readonly property color surface0: "#313244"
    readonly property color surface1: "#45475a"
    readonly property color surface2: "#585b70"
    readonly property color overlay0: "#6c7086"
    readonly property color overlay1: "#7f849c"
    readonly property color text: "#cdd6f4"
    readonly property color subtext1: "#bac2de"
    readonly property color subtext0: "#a6adc8"

    // Electric Blue & semantic accents
    readonly property color accent: "#89b4fa"
    readonly property color accentActive: "#288cff"
    readonly property color blue: "#89b4fa"
    readonly property color sapphire: "#74c7ec"
    readonly property color teal: "#94e2d5"
    readonly property color green: "#a6e3a1"
    readonly property color yellow: "#f9e2af"
    readonly property color peach: "#fab387"
    readonly property color red: "#f38ba8"
    readonly property color mauve: "#cba6f7"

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
    readonly property color glassBorder: Qt.rgba(205 / 255, 214 / 255, 244 / 255, 0.08)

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
}
