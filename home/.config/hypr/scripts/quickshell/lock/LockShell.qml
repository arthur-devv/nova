import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import ".."
import "LockLogic.js" as Logic

// Stand-alone locker entry (B1, B2).  Started by `nova-lock` as its own
// Quickshell instance.  Locks on start, exits after a successful unlock.
Scope {
    id: root

    // Locked from the start; only a successful unlock clears it.
    property bool locked: true
    property bool capsLock: false
    property string displayName: login
    readonly property string login: String(Quickshell.env("USER") || Quickshell.env("LOGNAME") || "")

    // Test hooks: a stand-in for the session lock, and what runs after unlock.
    property var sessionLock: null
    property var exitHook: function () { Qt.quit() }

    readonly property alias auth: lockAuth
    readonly property Component surfaceContent: surfaceContentComponent

    LockAuth {
        id: lockAuth
        onUnlocked: {
            root.locked = false
            exitTimer.start()
        }
    }

    // Give the compositor a moment to receive the unlock before exiting.
    Timer {
        id: exitTimer
        interval: 100
        onTriggered: root.exitHook()
    }

    Component {
        id: surfaceContentComponent
        LockSurface {
            auth: lockAuth
            displayName: root.displayName
            capsLock: root.capsLock
        }
    }

    WlSessionLock {
        id: realLock
        locked: root.locked && root.sessionLock === null
        surface: Component {
            WlSessionLockSurface {
                color: NovaColors.background
                LockSurface {
                    anchors.fill: parent
                    auth: lockAuth
                    displayName: root.displayName
                    capsLock: root.capsLock
                }
            }
        }
    }

    Binding {
        target: root.sessionLock
        property: "locked"
        value: root.locked
        when: root.sessionLock !== null
    }

    // The account's real name, read once; the login name is used until then.
    Process {
        id: passwd
        command: ["getent", "passwd", "--", root.login]
        running: Logic.validLogin(root.login)
        stdout: StdioCollector {
            onStreamFinished: root.displayName = Logic.displayName(text, root.login)
        }
    }
}
