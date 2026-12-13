pragma Singleton
import QtQuick
import "NovaThemeLogic.js" as Logic

// Test stand-in for the CR-007 singleton (the real one needs the Quickshell
// core plugin): same functions, same maths from the real NovaThemeLogic.js.
QtObject {
    property real textScale: 1.0
    property string density: "comfortable"
    property var _tokens: Logic.BUILTIN_THEME.tokens
    readonly property var _params: Logic.scaleParams({}, textScale, density, false)
    readonly property real factor: _params.factor
    function motion(name) { return UiPreferences.reducedMotion ? 0 : Logic.scaledToken(_params, _tokens, "motion", name) }
    function px(n) { return Logic.px(_params, n) }
    function font(n) { return Logic.font(_params, n) }
    function space(name) { return Logic.scaledToken(_params, _tokens, "space", name) }
    function radius(name) { return Logic.scaledToken(_params, _tokens, "radius", name) }
}
