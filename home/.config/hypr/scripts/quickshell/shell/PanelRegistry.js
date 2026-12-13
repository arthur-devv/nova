.pragma library

// Panel table (CR-011 B2). Data plus a lookup function. To add a panel, add a
// row to PANELS; to add an alias, add its name to `names`.
//   file             path relative to the shell folder
//   placement        "corner" | "centre" | "full"
//   width, height    logical pixels before scaling (ignored for "full")
//   argumentProperty panel property that receives the argument (optional)
//   fixedArgument    argument used when none is given (optional)
//   resizable        panel may be moved and resized by the host (optional)
var NAME_PATTERN = /^[a-z][a-z0-9-]{0,31}$/

function row(names, file, placement, width, height, extra) {
    var r = { names: names, file: file, placement: placement, width: width, height: height }
    for (var k in (extra || {}))
        r[k] = extra[k]
    return r
}

var PANELS = [
    row(["settings"], "settings/SettingsHome.qml", "centre", 920, 660, { argumentProperty: "activeMode" }),
    row(["wallpaper"], "settings/SettingsHome.qml", "centre", 920, 660, { argumentProperty: "activeMode", fixedArgument: "appearance" }),
    row(["desktopsettings"], "premium/DesktopSettings.qml", "centre", 920, 660),
    row(["volume"], "volume/VolumePopup.qml", "corner", 420, 640),
    row(["notifications"], "premium/NotificationsPopup.qml", "corner", 440, 660),
    row(["quietmode"], "controlcenter/QuietMode.qml", "corner", 420, 520),
    row(["controlcenter", "power"], "premium/ControlPopup.qml", "corner", 440, 700),
    row(["music"], "music/MusicPopup.qml", "corner", 440, 620),
    row(["musiceffects"], "music/MusicEffects.qml", "corner", 440, 620),
    row(["clock"], "premium/ClockPopup.qml", "corner", 380, 440),
    row(["monthcalendar", "calendar"], "premium/MonthPopup.qml", "centre", 880, 620),
    row(["agenda"], "calendar/Agenda.qml", "centre", 760, 620),
    row(["network"], "premium/NetworkPopup.qml", "corner", 440, 620, { argumentProperty: "initialMode" }),
    row(["bluetooth"], "premium/NetworkPopup.qml", "corner", 440, 620,
        { argumentProperty: "initialMode", fixedArgument: "bt" }),
    row(["windowoverview"], "premium/WindowOverview.qml", "full", 0, 0),
    row(["lifedashboard"], "premium/LifeDashboard.qml", "centre", 960, 700),
    row(["character"], "character/CharacterPopover.qml", "centre", 760, 660, { resizable: true }),
    row(["clipboard"], "clipboard/ClipboardManager.qml", "centre", 680, 620),
    row(["monitors"], "premium/DisplayManager.qml", "centre", 860, 620),
    row(["tray", "traymenu"], "premium/TrayPopup.qml", "corner", 380, 460),
    row(["workspaces", "workspace"], "premium/WorkspacePopup.qml", "corner", 420, 520),
    // Further original Nova panels (maintainer additions).
    row(["notificationactions"], "premium/NotificationActions.qml", "corner", 440, 620),
    row(["windowlayouts"], "premium/WindowLayouts.qml", "centre", 860, 620),
    row(["screenshotreview"], "premium/ScreenshotReview.qml", "centre", 900, 640),
    row(["characterquick"], "character/CharacterQuick.qml", "corner", 420, 560),
    row(["applauncher"], "applauncher/Launcher.qml", "centre", 640, 560),
    row(["battery"], "battery/BatteryPanel.qml", "corner", 400, 480),
    row(["advancedsettings"], "settings/SettingsPopup.qml", "centre", 880, 640,
        { argumentProperty: "currentTab" }),
    row(["guide"], "guide/GuidePanel.qml", "centre", 720, 600, { argumentProperty: "page" })
]

// Names used by other Nova parts that have no panel yet.
var RESERVED = []

function validName(name) {
    return typeof name === "string" && NAME_PATTERN.test(name)
}

// Returns {status: "ok", name, entry}, {status: "not-installed", name}, or null.
function lookup(name) {
    if (!validName(name))
        return null
    for (var i = 0; i < PANELS.length; i++) {
        if (PANELS[i].names.indexOf(name) >= 0) {
            var e = {}
            for (var k in PANELS[i])
                e[k] = PANELS[i][k]
            return { status: "ok", name: name, entry: e }
        }
    }
    if (RESERVED.indexOf(name) >= 0)
        return { status: "not-installed", name: name }
    return null
}
