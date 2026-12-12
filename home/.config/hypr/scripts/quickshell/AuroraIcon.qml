import QtQuick
Image {
    property bool colored:UiPreferences.colorfulControls
    property bool active:false
    property string iconName:"settings"
    source:iconName?Qt.resolvedUrl("icons/"+iconName+(active?"-active":colored?"-accent":"")+".svg"):""
    cache:false
    sourceSize:Qt.size(40,40)
    fillMode:Image.PreserveAspectFit
    width:20;height:20
}
