pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic as QQC
import "../../.."

QQC.ToolTip {
    id: root

    delay: 260
    timeout: 5000
    horizontalPadding: 12
    verticalPadding: 8
    margins: 8

    TextMetrics {
        id: tipMetrics
        font: tipText.font
        text: root.text
    }

    contentItem: Item {
        implicitWidth: tipText.width
        implicitHeight: tipText.implicitHeight

        Text {
            id: tipText
            width: Math.min(310, Math.ceil(tipMetrics.advanceWidth) + 2)
            text: root.text
            font.family: Theme.fontFamilySans
            font.pixelSize: 12
            color: Theme.text
            wrapMode: Text.WordWrap
        }
    }

    background: Rectangle {
        radius: 10
        border.width: 0
        color: Qt.rgba(Theme.crust.r, Theme.crust.g, Theme.crust.b, 0.96)
    }
}
