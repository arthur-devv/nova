import QtQuick
import QtQuick.Effects
Image {
    property bool colored:UiPreferences.colorfulControls
    property bool active:false
    property string iconName:"settings"
    source:iconName?Qt.resolvedUrl("icons/"+iconName+(active?"-active":colored?"-accent":"")+".svg"):""
    // Only Nova glyphs are neutralised. App icons and media retain their artwork.
    layer.enabled: NovaColors.onyx
    layer.effect: MultiEffect { saturation: -1 }
    cache:false
    sourceSize:Qt.size(40,40)
    fillMode:Image.PreserveAspectFit
    width:20;height:20
}
