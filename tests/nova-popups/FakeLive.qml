import QtQuick
// Stand-in for a Quickshell Notification (urgency 0 low, 1 normal, 2 critical;
// expireTimeout in seconds).
QtObject {
    property string appName: "Mail"
    property string summary: "Hello"
    property string body: "Body"
    property string appIcon: ""
    property string image: ""
    property int urgency: 1
    property bool lastGeneration: false
    property bool hintTransient: false
    property real expireTimeout: 0
    property var actions: []
    signal closed(int reason)
}
