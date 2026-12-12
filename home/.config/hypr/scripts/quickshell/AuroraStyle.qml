import QtQuick
QtObject {
 readonly property int radiusControl: AuroraTheme.tokens.radiusControl
 readonly property int radiusCard: AuroraTheme.tokens.radiusCard
 readonly property int radiusPanel: AuroraTheme.tokens.radiusPanel
 readonly property int spaceUnit: AuroraTheme.tokens.spaceUnit
 readonly property int spaceSmall: AuroraTheme.tokens.spaceSmall
 readonly property int spaceMedium: AuroraTheme.tokens.spaceMedium
 readonly property int spaceLarge: AuroraTheme.tokens.spaceLarge
 readonly property int typeDetail: UiPreferences.fontSize(AuroraTheme.tokens.typeDetail)
 readonly property int typeBody: UiPreferences.fontSize(AuroraTheme.tokens.typeBody)
 readonly property int typeSection: UiPreferences.fontSize(AuroraTheme.tokens.typeSection)
 readonly property int typeTitle: UiPreferences.fontSize(AuroraTheme.tokens.typeTitle)
 readonly property int iconSmall: AuroraTheme.tokens.iconSmall
 readonly property int iconNavigation: AuroraTheme.tokens.iconNavigation
 readonly property int iconApplication: AuroraTheme.tokens.iconApplication
 readonly property int motionFast: UiPreferences.reducedMotion?0:AuroraTheme.tokens.motionFast
 readonly property int motionPanel: UiPreferences.reducedMotion?0:AuroraTheme.tokens.motionPanel
 readonly property int motionExit: UiPreferences.reducedMotion?0:AuroraTheme.tokens.motionExit
 readonly property int controlHeight: AuroraTheme.tokens.controlHeight
 readonly property real disabledOpacity: AuroraTheme.tokens.disabledOpacity
 readonly property real panelOpacity: AuroraTheme.tokens.panelOpacity
 readonly property real barOpacity: AuroraTheme.tokens.barOpacity
 readonly property real shadowBlur: AuroraTheme.tokens.shadowBlur
 readonly property real shadowOpacity: AuroraTheme.tokens.shadowOpacity
 readonly property int shadowOffset: AuroraTheme.tokens.shadowOffset
 readonly property int applicationFontPoints: AuroraTheme.tokens.applicationFontPoints
 readonly property string fontFamily:UiPreferences.fontFamily
}
