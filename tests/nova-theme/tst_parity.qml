// AT-09 harness (Q level).  Runs inside Quickshell (headless): applies each
// case from the JSON file named by NOVA_TEST_CASES to the real singletons and
// prints one "DUMP <id> <json>" line per case, then "DONE".  test_qml.py
// compares the dumps with the Python implementation.
import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    id: root

    property var cases: []
    property int index: 0

    FileView {
        id: casesFile
        path: String(Quickshell.env("NOVA_TEST_CASES"))
        blockLoading: true
    }

    function apply(c) {
        NovaColors.overridePath = c.override
        NovaColors.themePath = c.theme
        NovaColors.settingsPath = c.settings
        NovaColors.highContrast = c.highContrast
        NovaScale.themePath = c.theme
        NovaScale.settingsPath = c.settings
        NovaScale.textScale = c.textScale
        NovaScale.density = c.density
        NovaScale.reducedMotion = c.reducedMotion
    }

    function dump(c) {
        var out = { roles: {}, properties: {}, features: {}, scale: {} }
        var names = NovaColors.roleNames
        for (var i = 0; i < names.length; i++) {
            out.roles[names[i]] = NovaColors.role(names[i])
            // QML cannot declare a property called onAccent; it is textOnAccent.
            if (names[i] !== "onAccent")
                out.properties[names[i]] = NovaColors[names[i]]
        }
        out.properties.textOnAccent = NovaColors.textOnAccent
        out.adjusted = NovaColors.adjusted
        for (i = 0; i < c.features.length; i++)
            out.features[c.features[i]] = NovaColors.feature(c.features[i])
        out.scale.factor = NovaScale.factor
        out.scale.px = c.numbers.map(function (n) { return NovaScale.px(n) })
        out.scale.font = c.numbers.map(function (n) { return NovaScale.font(n) })
        var kinds = ["radius", "space", "icon", "type", "motion"]
        for (i = 0; i < kinds.length; i++)
            out.scale[kinds[i]] = c.tokens.map(function (t) { return NovaScale[kinds[i]](t) })
        out.helpers = {
            ratio: NovaColors.contrastRatio("#777777", "#ffffff"),
            mix: NovaColors.mix("#ff0000", "#0000ff", 0.25),
            alpha: NovaColors.alpha("#123456", 0.5)
        }
        return out
    }

    Timer {
        id: step
        interval: 150
        repeat: true
        running: false
        onTriggered: {
            if (root.index > 0) {
                var previous = root.cases[root.index - 1]
                console.log("DUMP " + previous.id + " " + JSON.stringify(root.dump(previous)))
            }
            if (root.index >= root.cases.length) {
                step.stop()
                console.log("DONE")
                return
            }
            root.apply(root.cases[root.index])
            root.index += 1
        }
    }

    Component.onCompleted: {
        cases = JSON.parse(casesFile.text())
        step.start()
    }
}
