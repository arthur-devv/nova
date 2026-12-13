pragma Singleton
import QtQuick
import Quickshell.Hyprland
QtObject {
    id:root
    function refresh() {Hyprland.refreshToplevels();Hyprland.refreshWorkspaces();}
    Component.onCompleted:refresh()
    property var refreshTimer:Timer {interval:120;onTriggered:refresh()}
    property var events:Connections {target:Hyprland;function onRawEvent(event){if(/^(activewindowv2|openwindow|closewindow|windowtitle|movewindow|workspace)/.test(event.name))refreshTimer.restart();}}
    readonly property var windows: Hyprland.toplevels.values.map(w=>({address:w.address.startsWith("0x")?w.address:"0x"+w.address,title:w.title || w.lastIpcObject.class || "Window",initialClass:w.lastIpcObject.initialClass,focusHistoryID:w.lastIpcObject.focusHistoryID,mapped:w.lastIpcObject.mapped,app:w.lastIpcObject.class || "Application",workspace:w.workspace?w.workspace.id:0,captureSource:w.wayland,monitor:w.monitor?w.monitor.name:""}))
    function inWorkspace(id) {return windows.filter(w=>String(w.workspace)===String(id));}
    function description(id) {let rows=inWorkspace(id);return rows.length?rows.map(w=>w.app+": "+w.title).join("\n"):"No open windows";}
    property string pendingAddress:""
    property int pendingWorkspace:0
    property string pendingMonitor:""
    property var focusTimer:Timer {interval:180;onTriggered:{
        if(root.pendingWorkspace>0)HyprDispatch.run([root.pendingMonitor?"focusmonitor "+root.pendingMonitor:"","workspace "+root.pendingWorkspace]);
        else if(root.windows.some(w=>w.address===root.pendingAddress))HyprDispatch.dispatch("focuswindow address:"+root.pendingAddress);
    }}
    function focus(address) {pendingAddress=address;pendingWorkspace=0;focusTimer.restart();}
    function switchWorkspace(id,monitor){pendingWorkspace=id;pendingMonitor=monitor;focusTimer.restart();}
}
