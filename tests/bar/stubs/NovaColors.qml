pragma Singleton
import QtQuick
import "NovaThemeLogic.js" as Logic

QtObject {
    readonly property var _full: Logic.resolveFull(Logic.BUILTIN_THEME, null, {}, false)
    readonly property string surface: _full.roles.surface
    readonly property string border: _full.roles.border
    readonly property string surfaceRaised: _full.roles.surfaceRaised
    readonly property string textMuted: _full.roles.textMuted
    readonly property string focusRing: _full.roles.focusRing
    readonly property string textPrimary: _full.roles.textPrimary
    readonly property string textSecondary: _full.roles.textSecondary
    readonly property string accent: _full.roles.accent
    readonly property string warning: _full.roles.warning
    readonly property string danger: _full.roles.danger
    readonly property string background: _full.roles.background
}
