pragma Singleton
import QtQuick
// Inert stand-in: the real service must never run in tests.
QtObject {
    property var power: null
    property var profile: null
    function setProfile(name) { return false }
}
