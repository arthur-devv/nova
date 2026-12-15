import QtQuick
QtObject {
    // Resolved palette (theme file + wallpaper override) from NovaColors (CR-007).
    readonly property var desktopPalette: NovaColors._full.palette
    readonly property color base: UiPreferences.highContrast ? AuroraTheme.contrast.base : desktopPalette.base
    readonly property color mantle: UiPreferences.highContrast ? desktopPalette.mantle : desktopPalette.mantle
    readonly property color crust: UiPreferences.highContrast ? desktopPalette.crust : desktopPalette.crust
    readonly property color text: desktopPalette.text
    readonly property color subtext0: UiPreferences.highContrast ? AuroraTheme.contrast.subtext0 : desktopPalette.subtext0
    readonly property color subtext1: UiPreferences.highContrast ? AuroraTheme.contrast.subtext1 : desktopPalette.subtext1
    readonly property color surface0: desktopPalette.surface0
    readonly property color surface1: desktopPalette.surface1
    readonly property color surface2: desktopPalette.surface2
    readonly property color blue: desktopPalette.blue
    readonly property color red: desktopPalette.red
    readonly property color peach: desktopPalette.peach
    readonly property color green: desktopPalette.green
    readonly property color mauve: desktopPalette.mauve
    readonly property color sapphire: desktopPalette.sapphire
    readonly property color pink: desktopPalette.pink
    readonly property color yellow: desktopPalette.yellow
    readonly property color teal: desktopPalette.teal
    readonly property color maroon: desktopPalette.maroon
    readonly property color sky: blue
    readonly property color overlay0: desktopPalette.overlay0
    readonly property color overlay1: desktopPalette.overlay1
    readonly property color overlay2: desktopPalette.overlay2
    readonly property color outline: UiPreferences.highContrast ? AuroraTheme.contrast.outline : Qt.alpha(desktopPalette.text, 0.10)
    readonly property color controlOutline: UiPreferences.highContrast ? AuroraTheme.contrast.outline : Qt.alpha(desktopPalette.text, 0.12)
    readonly property color hoverOutline: Qt.alpha(desktopPalette.text, 0.18)
    readonly property color focusRing: desktopPalette.sapphire
    readonly property int buttonTextSize: typeBody
    readonly property int detailTextSize: typeDetail
    readonly property int buttonHeight: Math.max(auroraTokens.controlHeight, Math.round(auroraTokens.controlHeight * UiPreferences.densityFactor))
    readonly property int panelRadius: radiusPanel
    readonly property int buttonRadius: radiusControl
    
    property var auroraTokens:AuroraStyle {}
    // Aurora Horizon: geometry and type roles shared by every first-party surface.
    readonly property int radiusControl: auroraTokens.radiusControl
    readonly property int radiusCard: auroraTokens.radiusCard + spaceUnit
    readonly property int radiusPanel: auroraTokens.radiusPanel + spaceUnit
    readonly property int spaceUnit: auroraTokens.spaceUnit
    readonly property int spaceSmall: auroraTokens.spaceSmall
    readonly property int spaceRow: spaceSmall + spaceUnit
    readonly property int spaceMedium: auroraTokens.spaceMedium
    readonly property int spaceLarge: auroraTokens.spaceLarge
    readonly property int typeDetail: auroraTokens.typeDetail
    readonly property int typeBody: UiPreferences.fontSize(14)
    readonly property int typeSection: auroraTokens.typeSection
    readonly property int typeTitle: auroraTokens.typeTitle
    readonly property int iconSmall: auroraTokens.iconSmall
    readonly property int iconNavigation: auroraTokens.iconNavigation
    readonly property int motionFast: auroraTokens.motionFast
    readonly property int motionExit: auroraTokens.motionExit
    readonly property int motionPanel: auroraTokens.motionPanel


    readonly property color onAccent: AuroraTheme.onAccent(blue)
    readonly property real disabledOpacity: UiPreferences.highContrast?1.0:auroraTokens.disabledOpacity
    readonly property int iconApplication: auroraTokens.iconApplication
    // Shared state hierarchy: selection stays recognisable while pressing/hovering.
    function controlSurface(pressed, hovered, selected, quiet) {
        if (selected) return Qt.tint(selection, Qt.alpha(blue, pressed ? 0.18 : hovered ? 0.10 : 0))
        if (pressed) return Qt.tint(surface1, Qt.alpha(blue, 0.18))
        if (hovered) return UiPreferences.highContrast ? surface2 : Qt.tint(surface0, Qt.alpha(blue, 0.12))
        return quiet ? "transparent" : surface0
    }
    readonly property color panel: UiPreferences.highContrast ? base : Qt.tint(crust, Qt.alpha(base, 0.28))
    // A restrained elevation scale for panels, cards and icon wells.
    readonly property color panelHighlight: UiPreferences.highContrast ? panel : Qt.tint(panel, Qt.alpha(NovaColors.onyx ? "#cdcdcd" : blue, 0.075))
    readonly property color cardHighlight: UiPreferences.highContrast ? surface0 : Qt.tint(panel, Qt.alpha(text, 0.065))
    readonly property color cardOutline: UiPreferences.highContrast ? outline : Qt.alpha(text,0.065)
    readonly property color iconWell: UiPreferences.highContrast ? surface1 : Qt.alpha(blue, 0.12)
    readonly property color panelOutline: UiPreferences.highContrast ? outline : Qt.alpha(text,0.14)
    readonly property color sidebar: UiPreferences.highContrast ? mantle : Qt.tint(panel, Qt.alpha(text, 0.035))
    readonly property color selection: UiPreferences.highContrast ? Qt.alpha(blue,0.30) : Qt.tint(panel, Qt.alpha(blue,0.21))
}
