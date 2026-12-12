.pragma library

// Clear models before closing live notifications, whose closed signals can re-enter removal.
function clear(live, history, popups) {
    const notifications = Object.keys(live || {}).map(key => live[key]);
    history.clear();
    popups.clear();
    for (const notification of notifications) {
        try { if (notification && typeof notification.close === "function") notification.close(); }
        catch (error) { console.warn("Notification dismissal failed:", error); }
    }
}
