import QtQuick
import QtQuick.Effects
import SddmComponents

Item {
    id: root
    width: 1920
    height: 1080
    opacity: 0.0

    // Catppuccin Mocha & Electric Blue palette (from hyprlock.conf)
    readonly property color colBase:     "#1e1e2e"
    readonly property color colMantle:   "#181825"
    readonly property color colText:     "#cdd6f4"
    readonly property color colSubtext0: "#a6adc8"
    readonly property color colBlue:     "#89b4fa"
    readonly property color colElectric: "#288cff"
    readonly property color colGreen:    "#a6e3a1"
    readonly property color colYellow:   "#f9e2af"
    readonly property color colRed:      "#f38ba8"
    readonly property color colShadow:   Qt.rgba(17 / 255, 17 / 255, 27 / 255, 0.65)

    // Exact bezier curves from hyprlock.conf
    readonly property var curveOneUiGlide:     [0.22, 1.0,  0.36, 1.0, 1.0, 1.0]
    readonly property var curveEaseInOutCubic: [0.65, 0.05, 0.36, 1.0, 1.0, 1.0]
    readonly property var curveSnappy:         [0.2,  0.0,  0.0,  1.0, 1.0, 1.0]

    readonly property bool fadeOnEmpty: config.FadeOnEmpty !== "false"
    readonly property bool hideCursor:  config.HideCursor !== "false"

    // Resolve user & session from /var/lib/sddm/state.conf
    property string currentUser: {
        if (userModel && userModel.lastUser && userModel.lastUser.length > 0)
            return userModel.lastUser;
        if (userModel && userModel.count > 0) {
            var idx = userModel.lastIndex >= 0 ? userModel.lastIndex : 0;
            return userModel.data(userModel.index(idx, 0), 257);
        }
        return "HoaHung";
    }
    property int currentSessionIndex: (sessionModel && sessionModel.lastIndex >= 0) ? sessionModel.lastIndex : 0

    // Auth & keyboard states: "idle" | "checking" | "failed"
    property string authState: "idle"
    property int failAttempts: 0
    property bool capsLockOn: keyboard ? keyboard.capsLock : false
    property bool fieldHidden: fadeOnEmpty
    property date now: new Date()

    // Continuous dot counter (matching hyprlock inputFieldDots: 200ms oneUiGlide)
    property real animatedDotCount: 0.0
    Behavior on animatedDotCount {
        NumberAnimation {
            duration: 200
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.curveOneUiGlide
        }
    }
    onAnimatedDotCountChanged: dotsCanvas.requestPaint()

    // Smooth border colors (matching hyprlock inputFieldColors: 300ms snappy)
    property color borderColorA: authState === "checking" ? colGreen
                               : authState === "failed"   ? colRed
                               : capsLockOn               ? colYellow
                               : colBlue
    property color borderColorB: authState === "checking" ? colGreen
                               : authState === "failed"   ? colRed
                               : capsLockOn               ? colYellow
                               : colElectric

    Behavior on borderColorA {
        ColorAnimation {
            duration: 300
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.curveSnappy
        }
    }
    Behavior on borderColorB {
        ColorAnimation {
            duration: 300
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.curveSnappy
        }
    }
    onBorderColorAChanged: borderCanvas.requestPaint()
    onBorderColorBChanged: borderCanvas.requestPaint()

    // fadeIn: 400ms oneUiGlide
    NumberAnimation {
        id: fadeInAnim
        target: root
        property: "opacity"
        from: 0.0
        to: 1.0
        duration: 400
        easing.type: Easing.BezierSpline
        easing.bezierCurve: root.curveOneUiGlide
    }

    // fadeOut: 600ms easeInOutCubic
    NumberAnimation {
        id: fadeOutAnim
        target: root
        property: "opacity"
        to: 0.0
        duration: 600
        easing.type: Easing.BezierSpline
        easing.bezierCurve: root.curveEaseInOutCubic
    }

    function submitLogin() {
        if (passwordInput.text.length === 0 || authState === "checking")
            return;
        authState = "checking";
        fieldHidden = false;
        sddm.login(currentUser, passwordInput.text, currentSessionIndex);
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.now = new Date()
    }

    Timer {
        id: fadeTimer
        interval: 1000
        running: false
        repeat: false
        onTriggered: {
            if (passwordInput.text.length === 0 && root.authState === "idle")
                root.fieldHidden = true;
        }
    }

    Connections {
        target: sddm
        function onLoginSucceeded() {
            fadeOutAnim.start();
        }
        function onLoginFailed() {
            root.failAttempts += 1;
            root.authState = "failed";
            root.fieldHidden = false;
            passwordInput.text = "";
            passwordInput.forceActiveFocus();
        }
    }

    Connections {
        target: keyboard
        ignoreUnknownSignals: true
        function onCapsLockChanged() {
            root.capsLockOn = keyboard.capsLock;
        }
    }

    // 1. Base fallback color ($base)
    Rectangle {
        anchors.fill: parent
        color: root.colBase
    }

    // 2. Wallpaper + Frosted-Glass Blur
    Image {
        id: wallpaper
        anchors.fill: parent
        source: config.Wallpaper || "backgrounds/wallpaper.jpg"
        fillMode: Image.PreserveAspectCrop
        smooth: true
        mipmap: true
        visible: false
    }

    MultiEffect {
        anchors.fill: parent
        source: wallpaper
        blurEnabled: true
        blur: 1
        blurMax: 8
        brightness: 0
        contrast: 0
        saturation: 0
        autoPaddingEnabled: false
    }

    Rectangle {
        anchors.fill: parent
        color: root.colBase
        opacity: 0.18
    }

    // 3. Vertical Clock — Hours (Top, position = 0, 210)
    Text {
        id: hoursText
        text: Qt.formatTime(root.now, "HH")
        color: root.colText
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: 128
        font.weight: Font.Bold
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -210
        visible: false
    }
    MultiEffect {
        source: hoursText
        anchors.fill: hoursText
        shadowEnabled: true
        shadowColor: root.colShadow
        shadowBlur: 0.4
        shadowVerticalOffset: 4
        shadowHorizontalOffset: 0
    }

    // 4. Vertical Clock — Minutes (Bottom, Electric Blue, position = 0, 85)
    Text {
        id: minutesText
        text: Qt.formatTime(root.now, "mm")
        color: root.colBlue
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: 128
        font.weight: Font.Bold
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -85
        visible: false
    }
    MultiEffect {
        source: minutesText
        anchors.fill: minutesText
        shadowEnabled: true
        shadowColor: root.colShadow
        shadowBlur: 0.4
        shadowVerticalOffset: 4
        shadowHorizontalOffset: 0
    }

    // 5. Date Label ("Monday, 07 Dec", position = 0, -15)
    Text {
        id: dateText
        text: Qt.locale("en_US").toString(root.now, "dddd, dd MMM")
        color: root.colSubtext0
        font.family: "Roboto"
        font.pixelSize: 20
        font.weight: Font.Normal
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 15
    }

    // 6. User Badge above Password Field (position = 0, 175 from bottom)
    Text {
        id: userBadge
        text: "\uf2be   " + root.currentUser
        color: root.colSubtext0
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: 16
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 167
    }

    // 7. Pill Password Input Field (inputFieldFade + inputFieldWidth: 300ms oneUiGlide)
    Item {
        id: passwordContainer
        readonly property bool isVisibleState: !(root.fadeOnEmpty && root.fieldHidden && passwordInput.text.length === 0 && root.authState === "idle")

        width: Math.max(280, statusText.visible ? Math.ceil(statusText.implicitWidth) + 56 : 280)
        height: 46
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 92
        opacity: isVisibleState ? 1.0 : 0.0

        Behavior on opacity {
            NumberAnimation {
                duration: 300
                easing.type: Easing.BezierSpline
                easing.bezierCurve: root.curveOneUiGlide
            }
        }
        Behavior on width {
            NumberAnimation {
                duration: 300
                easing.type: Easing.BezierSpline
                easing.bezierCurve: root.curveOneUiGlide
            }
        }

        // Inner fill: rgba(24, 24, 37, 0.85)
        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: height / 2
            color: Qt.rgba(24 / 255, 24 / 255, 37 / 255, 0.85)
        }

        // 2px Pill Border with smooth 45deg Gradient (inputFieldColors: 300ms snappy)
        Canvas {
            id: borderCanvas
            anchors.fill: parent
            antialiasing: true
            onWidthChanged: requestPaint()
            onPaint: {
                var ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);

                var lw = 2;
                var r = (height - lw) / 2;
                var x1 = lw / 2 + r;
                var x2 = width - lw / 2 - r;
                var cy = height / 2;

                ctx.beginPath();
                ctx.arc(x1, cy, r, Math.PI * 0.5, Math.PI * 1.5, false);
                ctx.lineTo(x2, lw / 2);
                ctx.arc(x2, cy, r, -Math.PI * 0.5, Math.PI * 0.5, false);
                ctx.closePath();

                var grad = ctx.createLinearGradient(0, height, width, 0);
                grad.addColorStop(0.0, root.borderColorA);
                grad.addColorStop(1.0, root.borderColorB);
                ctx.strokeStyle = grad;
                ctx.lineWidth = lw;
                ctx.stroke();
            }
            Component.onCompleted: requestPaint()
        }

        // Placeholder / Status text
        Text {
            id: statusText
            anchors.centerIn: parent
            visible: (passwordInput.text.length === 0 && root.animatedDotCount < 0.05) || root.authState === "checking"
            font.family: "Roboto"
            font.pixelSize: 15
            font.italic: true
            color: root.authState === "checking" ? root.colGreen
                 : root.authState === "failed"   ? root.colRed
                 : root.colSubtext0
            text: root.authState === "checking" ? "Verifying..."
                : root.authState === "failed"   ? "Authentication failed (" + root.failAttempts + ")"
                : "Enter Password..."
        }

        // Continuous Hyprlock-style Dots Canvas (dots_size = 0.24, dots_spacing = 0.35, dots_center = true)
        Canvas {
            id: dotsCanvas
            anchors.fill: parent
            antialiasing: true
            opacity: root.authState === "checking" ? 0.0 : 1.0
            onWidthChanged: requestPaint()

            Behavior on opacity {
                NumberAnimation {
                    duration: 200
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: root.curveOneUiGlide
                }
            }

            onPaint: {
                var ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);

                var count = root.animatedDotCount;
                if (count <= 0.001)
                    return;

                var dotSize = height * 0.24;          // 11.04px
                var dotSpacing = dotSize * 0.35;      // 3.86px
                var stride = dotSize + dotSpacing;
                var maxVisible = Math.floor((width - 40) / stride);
                var visibleCount = Math.min(count, maxVisible);

                var totalWidth = visibleCount * stride - dotSpacing;
                var startX = (width - totalWidth) / 2;
                var cy = height / 2;
                var baseR = dotSize / 2;

                var fullDots = Math.floor(visibleCount);
                var frac = visibleCount - fullDots;

                ctx.fillStyle = root.colText;

                for (var i = 0; i < fullDots; i++) {
                    ctx.globalAlpha = 1.0;
                    ctx.beginPath();
                    ctx.arc(startX + i * stride + baseR, cy, baseR, 0, Math.PI * 2, false);
                    ctx.fill();
                }

                if (frac > 0.001) {
                    ctx.globalAlpha = frac;
                    ctx.beginPath();
                    ctx.arc(startX + fullDots * stride + baseR, cy, baseR * frac, 0, Math.PI * 2, false);
                    ctx.fill();
                }

                ctx.globalAlpha = 1.0;
            }
        }

        // Hidden TextInput chỉ nhận sự kiện bàn phím
        TextInput {
            id: passwordInput
            anchors.fill: parent
            echoMode: TextInput.Password
            selectByMouse: false
            cursorVisible: false
            cursorDelegate: Item {}
            opacity: 0.0
            focus: true
            enabled: root.authState !== "checking"

            onTextChanged: {
                root.animatedDotCount = text.length;
                if (text.length > 0) {
                    fadeTimer.stop();
                    root.fieldHidden = false;
                    if (root.authState === "failed")
                        root.authState = "idle";
                } else if (root.fadeOnEmpty && root.authState === "idle") {
                    fadeTimer.restart();
                }
            }

            Keys.onReturnPressed: root.submitLogin()
            Keys.onEnterPressed:  root.submitLogin()
            Keys.onEscapePressed: {
                fadeTimer.stop();
                text = "";
                root.authState = "idle";
                if (root.fadeOnEmpty)
                    root.fieldHidden = true;
            }
            Keys.onPressed: function(event) {
                if (event.key === Qt.Key_CapsLock && keyboard)
                    root.capsLockOn = keyboard.capsLock;
            }
        }
    }

    // Lớp phủ giữ ẩn con trỏ chuột toàn màn hình và giữ focus gõ phím
    MouseArea {
        anchors.fill: parent
        z: 999
        hoverEnabled: true
        cursorShape: root.hideCursor ? Qt.BlankCursor : Qt.ArrowCursor
        onClicked: passwordInput.forceActiveFocus()
    }

    Component.onCompleted: {
        passwordInput.forceActiveFocus();
        fadeInAnim.start();
    }
}
