pragma ComponentBehavior: Bound

import QtQuick
import ".."

NumberAnimation {
    property string kind: "spatial"

    duration: {
        if (kind === "spatialFast")
            return Theme.animSpatialFast;
        if (kind === "spatialSlow")
            return Theme.animSpatialSlow;
        if (kind === "effectsFast")
            return Theme.animEffectsFast;
        if (kind === "effects")
            return Theme.animEffects;
        if (kind === "effectsSlow")
            return Theme.animEffectsSlow;
        return Theme.animSpatial;
    }

    easing.type: Easing.BezierSpline
    easing.bezierCurve: {
        if (kind === "spatialFast")
            return Theme.curveSpatialFast;
        if (kind === "spatialSlow")
            return Theme.curveSpatialSlow;
        if (kind === "effectsFast")
            return Theme.curveEffectsFast;
        if (kind === "effects")
            return Theme.curveEffects;
        if (kind === "effectsSlow")
            return Theme.curveEffectsSlow;
        return Theme.curveSpatial;
    }
}
