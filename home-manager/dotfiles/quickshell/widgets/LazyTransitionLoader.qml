pragma ComponentBehavior: Bound

import QtQuick

Loader {
    id: root

    property bool shouldBeActive: false

    active: false
    opacity: 0

    states: State {
        name: "active"
        when: root.shouldBeActive

        PropertyChanges {
            root.active: true
            root.opacity: 1
        }
    }

    transitions: [
        Transition {
            from: ""
            to: "active"

            SequentialAnimation {
                PropertyAction {
                    property: "active"
                }
                Anim {
                    kind: "effects"
                    property: "opacity"
                }
            }
        },
        Transition {
            from: "active"
            to: ""

            SequentialAnimation {
                Anim {
                    kind: "effects"
                    property: "opacity"
                }
                PropertyAction {
                    property: "active"
                }
            }
        }
    ]
}
