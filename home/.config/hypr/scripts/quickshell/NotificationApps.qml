pragma Singleton
import QtQuick
import Quickshell
import "shell/NotificationPopupLogic.js" as Logic

Singleton {
    function entry(name, desktopId) {
        const id = String(desktopId || "").replace(/\.desktop$/i, "")
        return (id && DesktopEntries.byId(id)) ||
               (name && DesktopEntries.heuristicLookup(name)) || null
    }

    function logo(name, desktopId) {
        const app = entry(name, desktopId)
        if (app && app.icon) return app.icon
        if (/^(nova|aurora)$/i.test(name)) return Qt.resolvedUrl("AuroraMark.svg").toString()
        return ""
    }

    function target(name, desktopId) {
        return Logic.matchWindow(WindowIndex.windows, name, desktopId, entry(name, desktopId))
    }
}
