pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../.."

Rectangle {
    id: root

    property bool wrap: false
    property real maxWidth: 0
    default property alias content: innerFlow.data

    readonly property real naturalWidth: {
        let total = 0;
        let count = 0;
        const kids = innerFlow.children;
        for (let i = 0; i < kids.length; i++) {
            const ch = kids[i];
            if (ch && ch.visible && ch.implicitWidth > 0) {
                total += ch.implicitWidth;
                count++;
            }
        }
        if (count > 1)
            total += (count - 1) * innerFlow.spacing;
        return total;
    }

    Layout.fillWidth: false
    implicitWidth: innerFlow.implicitWidth + 4
    implicitHeight: innerFlow.implicitHeight + 4
    radius: 9
    border.width: 0
    color: Qt.rgba(Theme.crust.r, Theme.crust.g, Theme.crust.b, 0.34)

    Flow {
        id: innerFlow
        x: 2
        y: 2
        spacing: 2
        width: (root.wrap && root.maxWidth > 4 && root.naturalWidth > 0)
            ? Math.min(root.maxWidth - 4, root.naturalWidth)
            : root.naturalWidth
    }
}
