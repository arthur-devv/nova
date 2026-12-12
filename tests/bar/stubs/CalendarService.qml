pragma Singleton
import QtQuick
// Test stand-in for the calendar service: the bar reads events and needsSignIn.
QtObject {
    property var events: []
    property bool needsSignIn: false
}
