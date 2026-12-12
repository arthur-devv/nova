import QtQuick
Item {
    focus: true
    Keys.onEscapePressed: event => { event.accepted = true }
}
