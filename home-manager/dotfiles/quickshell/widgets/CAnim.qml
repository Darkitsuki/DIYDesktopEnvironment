pragma ComponentBehavior: Bound

import QtQuick
import ".."

ColorAnimation {
    property string kind: "effects"

    duration: {
        if (kind === "effectsFast")
            return Theme.animEffectsFast;
        if (kind === "effectsSlow")
            return Theme.animEffectsSlow;
        return Theme.animEffects;
    }

    easing.type: Easing.BezierSpline
    easing.bezierCurve: {
        if (kind === "effectsFast")
            return Theme.curveEffectsFast;
        if (kind === "effectsSlow")
            return Theme.curveEffectsSlow;
        return Theme.curveEffects;
    }
}
