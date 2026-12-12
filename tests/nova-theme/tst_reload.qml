// AT-10 harness (Q level).  Signal spy: prints an "EVENT <name> <value>" line
// whenever a notifiable property of the singletons changes, including values
// read through bindings in a consumer.  test_qml.py rewrites the input files
// (theme copy, override palette, settings under XDG_*) and checks the events
// arrive within one second.
import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    id: root

    // Consumer-style bindings that must re-evaluate.
    property string boundBackground: NovaColors.background
    property string boundText: NovaColors.textPrimary
    property string boundBorder: NovaColors.border
    property string boundFeature: NovaColors.feature("network")
    property int boundPx: NovaScale.px(10)
    property int boundFont: NovaScale.font(10)
    property int boundMotion: NovaScale.motion("fast")
    property int boundRadius: NovaScale.radius("control")

    function emit(name, value) { console.log("EVENT " + name + " " + value) }

    onBoundBackgroundChanged: emit("background", boundBackground)
    onBoundTextChanged: emit("textPrimary", boundText)
    onBoundBorderChanged: emit("border", boundBorder)
    onBoundFeatureChanged: emit("feature", boundFeature)
    onBoundPxChanged: emit("px", boundPx)
    onBoundFontChanged: emit("font", boundFont)
    onBoundMotionChanged: emit("motion", boundMotion)
    onBoundRadiusChanged: emit("radius", boundRadius)

    Connections {
        target: NovaColors
        function onAccentChanged() { root.emit("accent", NovaColors.accent) }
        function onHighContrastActiveChanged() { root.emit("highContrastActive", NovaColors.highContrastActive) }
    }
    Connections {
        target: NovaScale
        function onFactorChanged() { root.emit("factor", NovaScale.factor) }
    }

    Component.onCompleted: {
        NovaColors.themePath = String(Quickshell.env("NOVA_TEST_THEME"))
        NovaScale.themePath = String(Quickshell.env("NOVA_TEST_THEME"))
        console.log("INIT background=" + NovaColors.background + " factor=" + NovaScale.factor)
        console.log("READY")
    }
}
