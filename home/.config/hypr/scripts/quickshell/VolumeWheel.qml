import QtQuick
import Quickshell

WheelHandler {
    id: root
    target: null
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    property real wheelRemainder: 0
    property int pendingSteps: 0
    onWheel: event => {
        const delta = event.angleDelta.y || event.pixelDelta.y * 3;
        if (!delta) return;
        wheelRemainder += delta;
        const steps = Math.trunc(wheelRemainder / 120);
        wheelRemainder -= steps * 120;
        pendingSteps += steps;
        if (steps) commit.restart();
        resetRemainder.restart();
        event.accepted = true;
    }
    property Timer commitTimer: Timer {
        id: commit
        interval: 40
        onTriggered: {
            const steps = root.pendingSteps;
            root.pendingSteps = 0;
            if (steps) Quickshell.execDetached(["wpctl", "set-volume", "--limit", "1.0", "@DEFAULT_AUDIO_SINK@", (Math.abs(steps) * 5) + (steps > 0 ? "%+" : "%-")]);
        }
    }
    property Timer remainderTimer: Timer { id: resetRemainder; interval: 300; onTriggered: root.wheelRemainder = 0 }
}
