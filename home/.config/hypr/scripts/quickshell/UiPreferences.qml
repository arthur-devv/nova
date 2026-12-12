pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
QtObject {
    id: root
    property string density:"comfortable"
    readonly property real densityFactor:density==="compact"?0.9:density==="large"?1.15:1.0
    property real textScale:1.0
    property string fontFamily:"Inter"
    property bool readingSpace:false
    property bool colorfulControls:true
    property bool extraReadingTime:false
    readonly property real letterSpacing:readingSpace?0.3:0
    readonly property real wordSpacing:readingSpace?1.2:0
    readonly property real lineHeight:readingSpace?1.45:1.2
    function fontSize(base){return Math.max(base<=15?14:base,Math.round(base*textScale));}
    function controlColor(role){return AuroraTheme.controlColour(role);}
    property bool showCalendar:true
    property bool showMedia:true
    property bool showTray:true
    property bool showDate:true
    property bool reducedMotion: false
    property bool highContrast: false
    property bool dockEnabled: true
    property bool dockAutoHide: true
    property var reader: FileView {
        path: Quickshell.env("AURORA_CONFIG_ROOT")?Quickshell.env("AURORA_CONFIG_ROOT")+"/desktop-menu.json":Quickshell.env("HOME")+"/.config/hypr/desktop-menu.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try { let d = JSON.parse(text()); root.textScale=[1,1.12,1.25].includes(d.textScale)?d.textScale:1;root.fontFamily=["Inter","Noto Sans"].includes(d.fontFamily)?d.fontFamily:"Inter";root.readingSpace=!!d.readingSpace;root.colorfulControls=d.colorfulControls!==false;root.extraReadingTime=!!d.extraReadingTime;root.density=["compact","comfortable","large"].includes(d.density)?d.density:"comfortable"; root.showCalendar=d.showCalendar!==false;root.showMedia=d.showMedia!==false;root.showTray=d.showTray!==false;root.showDate=d.showDate!==false;root.reducedMotion = !!d.reducedMotion; root.highContrast = !!d.highContrast; root.dockEnabled = d.dockEnabled !== false; root.dockAutoHide = d.dockAutoHide !== false; } catch (_) {}
        }
    }
}
