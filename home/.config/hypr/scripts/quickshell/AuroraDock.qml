import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtCore
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
PanelWindow {
    id: dock
    screen:BarDisplay.screen
    visible:BarDisplay.screen!==null&&UiPreferences.dockEnabled
    WlrLayershell.namespace:"qs-aurora-dock"
    WlrLayershell.layer:WlrLayer.Top
    WlrLayershell.keyboardFocus:WlrKeyboardFocus.None
    exclusionMode:ExclusionMode.Ignore
    color:"transparent"
    anchors {bottom:true}
    implicitWidth:dockRow.implicitWidth+32
    implicitHeight:84
    margins.bottom:0
    MenuTheme {id:horizonColors}
    IpcHandler {target:"aurora-dock";function status():string{return JSON.stringify({expanded:dock.expanded,hovered:dock.hovered,menu:dock.activeMenu,fullscreen:dock.fullscreen,apps:dock.pinned.length})}}
    property var apps:[]
    property var clients:[]
    property bool fullscreen:false
    property bool hovered:false
    property bool revealed:!UiPreferences.dockAutoHide
    property string activeMenu:"hidden"
    readonly property bool expanded:(revealed||!UiPreferences.dockAutoHide)&&!fullscreen&&(activeMenu==="hidden"||activeMenu==="")
    readonly property var fallback:["firefox.desktop","org.kde.dolphin.desktop","kitty.desktop","discord.desktop","spotify-launcher.desktop","code-oss.desktop"]
    property var favoriteIds:[]
    readonly property var pinned:(favoriteIds.length?favoriteIds:fallback).slice(0,8).map(id=>apps.find(a=>a.appId===id)).filter(a=>!!a)
    Loader {
        id:favoritesLoader
        sourceComponent:Component {
            Settings {location:"file://"+Quickshell.env("HOME")+"/.config/hypr/launcher-favourites.ini";category:"Launcher";property string favoritesJson:"[]";Component.onCompleted:{try{dock.favoriteIds=JSON.parse(favoritesJson)}catch(_){dock.favoriteIds=[]}}}
        }
    }
    FileView {path:Quickshell.env("HOME")+"/.config/hypr/launcher-favourites.ini";watchChanges:true;onFileChanged:{favoritesLoader.active=false;Qt.callLater(()=>favoritesLoader.active=true)}}
    FileView {path:Quickshell.env("XDG_RUNTIME_DIR")+"/quickshell/current_widget";watchChanges:true;onFileChanged:reload();onLoaded:dock.activeMenu=text().trim()}
    Process {
        command:["python3",Quickshell.env("HOME")+"/.config/hypr/scripts/quickshell/applauncher/app_fetcher.py"];running:true
        stdout:StdioCollector {onStreamFinished:{try{dock.apps=JSON.parse(text)}catch(_){dock.apps=[]}}}
    }
    Process {
        id:clientReader;command:["python3","-c","import subprocess,json; print(json.dumps({'clients':json.loads(subprocess.check_output(['hyprctl','clients','-j'])),'monitors':json.loads(subprocess.check_output(['hyprctl','monitors','-j']))}))"];running:true
        stdout:StdioCollector {onStreamFinished:{try{let data=JSON.parse(text);dock.clients=data.clients;let m=data.monitors.find(m=>dock.screen&&m.name===dock.screen.name);dock.fullscreen=!!m&&dock.clients.some(c=>c.monitor===m.id&&c.workspace.id===m.activeWorkspace.id&&c.fullscreen>0&&c.mapped)}catch(_){dock.clients=[]}}}
    }
    Timer {interval:2000;running:dock.visible;repeat:true;onTriggered:if(!clientReader.running)clientReader.running=true}
    Timer {id:hideDelay;interval:700;onTriggered:if(!dock.hovered)dock.revealed=false}
    function matches(app) {
        let id=app.appId.replace(/\.desktop$/," ").trim().toLowerCase();
        return clients.filter(c=>c.mapped&&(c.class||"").toLowerCase()!==""&&(id===(c.class||"").toLowerCase()||id.endsWith("."+(c.class||"").toLowerCase())||app.name.toLowerCase()===(c.class||"").toLowerCase()))
    }
    function launch(app) {
        let found=matches(app);
        if(found.length)Quickshell.execDetached(["hyprctl","dispatch","focuswindow","address:"+found[0].address]);
        else Quickshell.execDetached(["hyprctl","dispatch","exec","--",app.exec]);
    }
    function menu(name) {Quickshell.execDetached(["bash",Quickshell.env("HOME")+"/.config/hypr/scripts/qs_bar.sh","toggle",name])}
    mask:Region {item:hitArea}
    Item {id:hitArea;anchors.bottom:parent.bottom;width:parent.width;height:dock.fullscreen?0:dock.expanded?84:10}
    HoverHandler {onHoveredChanged:{dock.hovered=hovered;if(hovered){hideDelay.stop();dock.revealed=true}else hideDelay.restart()}}
    Rectangle {
        id:tray
        x:8;y:dock.expanded?8:88;width:parent.width-16;height:64;radius:horizonColors.radiusPanel
        color:horizonColors.panel;border.width:1;border.color:horizonColors.panelOutline
        Behavior on y {NumberAnimation {duration:UiPreferences.reducedMotion?0:170;easing.type:Easing.OutCubic}}
        Row {
            id:dockRow;anchors.centerIn:parent;spacing:4
            Button {
                objectName:"auroraDockSearch";width:96;height:48;Accessible.name:"Nova Search";hoverEnabled:true
                contentItem:Row {spacing:8;Image {width:24;height:24;anchors.verticalCenter:parent.verticalCenter;cache:false;source:"AuroraMark.svg";fillMode:Image.PreserveAspectFit;sourceSize:Qt.size(48,48)} Text {text:"Search";font.family:UiPreferences.fontFamily;font.pixelSize:14;color:horizonColors.text;anchors.verticalCenter:parent.verticalCenter}}
                background:Rectangle {radius:horizonColors.radiusControl;color:parent.hovered?horizonColors.selection:"transparent"}
                onClicked:dock.menu("applauncher")
                ToolTip.visible:false;ToolTip.text:"Nova Search";ToolTip.delay:450
            }
            Rectangle {width:1;height:28;anchors.verticalCenter:parent.verticalCenter;color:horizonColors.outline}
            Repeater {
                model:dock.pinned
                Button {
                    id:app;required property var modelData
                    width:86;height:48;hoverEnabled:true;Accessible.name:"Open "+modelData.name
                    onClicked:dock.launch(modelData)
                    
                    contentItem:Item {
                        Image {id:icon;anchors.horizontalCenter:parent.horizontalCenter;y:0;width:28;height:28;source:app.modelData.icon.startsWith("/")?"file://"+app.modelData.icon:app.modelData.icon?"image://icon/"+app.modelData.icon:"";fillMode:Image.PreserveAspectFit;sourceSize:Qt.size(80,80);asynchronous:true}
                        Text {font.family:UiPreferences.fontFamily;anchors.centerIn:parent;visible:icon.status!==Image.Ready;text:app.modelData.name.slice(0,1);font.pixelSize:24;color:horizonColors.text}
                        Text {anchors.horizontalCenter:parent.horizontalCenter;y:29;width:parent.width;text:app.modelData.name;elide:Text.ElideRight;horizontalAlignment:Text.AlignHCenter;font.family:UiPreferences.fontFamily;font.pixelSize:UiPreferences.fontSize(12);color:horizonColors.subtext0}
                        Rectangle {visible:dock.matches(app.modelData).length>0;anchors.horizontalCenter:parent.horizontalCenter;y:45;width:24;height:2;radius:1;color:horizonColors.blue}
                    }
                    background:Rectangle {radius:horizonColors.radiusControl;color:app.hovered?Qt.alpha(horizonColors.text,0.07):"transparent"}
                    ToolTip.visible:false;ToolTip.text:modelData.name;ToolTip.delay:450
                }
            }
            Rectangle {width:1;height:28;anchors.verticalCenter:parent.verticalCenter;color:horizonColors.outline}
            Button {
                objectName:"auroraDockSettings";width:72;height:48;hoverEnabled:true;Accessible.name:"Nova Settings"
                contentItem:Column {spacing:2;Text {width:parent.width;text:"󰒓";font.family:"Iosevka Nerd Font";font.pixelSize:24;color:horizonColors.subtext0;horizontalAlignment:Text.AlignHCenter}Text {width:parent.width;text:"Settings";font.family:UiPreferences.fontFamily;font.pixelSize:UiPreferences.fontSize(12);color:horizonColors.subtext0;horizontalAlignment:Text.AlignHCenter}}
                background:Rectangle {radius:horizonColors.radiusControl;color:parent.hovered?horizonColors.selection:"transparent"}
                onClicked:dock.menu("settings")
                ToolTip.visible:false;ToolTip.text:"Settings";ToolTip.delay:450
            }
        }
    }
}
