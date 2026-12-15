import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import Quickshell.Wayland
import "../" as Shell

// The Nova bottom bar window (CR-013).
PanelWindow {
    id: bar
    objectName: "novaBar"

    // The notification store's model, given by Shell.qml (B10).
    property var notifModel: null

    screen: Shell.BarDisplay.screen
    visible: Shell.BarDisplay.screen !== null
    anchors { bottom: true; left: true; right: true }
    implicitHeight: Shell.NovaScale.px(46)
    exclusiveZone: implicitHeight
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "nova-bar"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    color: content.onyx ? content.colors.surface : Qt.alpha(Shell.NovaColors.surface, Shell.NovaScale._tokens.panelOpacity ?? 0.96)

    readonly property var monitor: screen ? Hyprland.monitorFor(screen) : null

    // Workspaces on this monitor, as plain data for BarLogic.
    readonly property var workspaceList: {
        var out = []
        var all = Hyprland.workspaces.values
        for (var i = 0; i < all.length; i++) {
            var w = all[i]
            if (w.monitor !== monitor) continue
            out.push({ id: w.id, name: w.name, windows: w.toplevels ? w.toplevels.values.length : 0 })
        }
        return out
    }

    Rectangle {
        id: topLine
        objectName: "topLine"
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: 1
        color: content.colors.border
    }

    Shell.WorkspacePreview {
        screen: bar.screen
        button: bar.visible && content.activeWidget === "hidden" && !Shell.AuroraControl.desktopLocked
                ? content.previewButton : null
    }

    BarContent {
        id: content
        onyx: Shell.NovaColors.onyx
        anchors.fill: parent
        notifModel: bar.notifModel
        workspaces: bar.workspaceList
        activeWorkspaceId: bar.monitor && bar.monitor.activeWorkspace ? bar.monitor.activeWorkspace.id : null
        trayItems: SystemTray.items.values
        hostWindow: bar
        hasPlayer: Shell.MediaService.player !== null && Shell.MediaService.player !== undefined
        onHyprDispatch: command => Shell.HyprDispatch.dispatch(command)
    }
}
