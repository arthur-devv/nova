pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
QtObject {
    id:root
    property bool enabled:false
    property var state:FileView {
        path:Quickshell.env("XDG_RUNTIME_DIR")+"/quickshell/screen-mode.json"
        watchChanges:true
        onFileChanged:reload()
        preload:true
        blockLoading:true
        printErrors:false
        onLoaded:{
            try {let data=JSON.parse(text());root.enabled=data.enabled===true&&data.instance===Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE");}
            catch(error){root.enabled=false;}
        }
        onLoadFailed:root.enabled=false
    }
}
