import QtQuick
Item {
    required property Item targetItem
    property bool hovering: false
    property string text: ""
    property bool ready: false
    objectName: "stubTooltip"
}
