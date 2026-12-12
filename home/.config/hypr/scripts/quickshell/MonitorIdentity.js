.pragma library
// `serials` lists this machine's PC screens in priority order. They come from the
// machine-local displays.json (read by BarDisplay) and are never committed.
function mainScreen(screens, monitors, serials) {
    const preferred = (serials || []).filter(s => !!s);
    const connected = screens || [];
    const live = monitors || [];
    for (let serial of preferred) {
        for (let screen of connected) {
            let monitor = live.find(m => m.name === screen.name);
            let info = monitor ? monitor.lastIpcObject : null;
            if ((info && info.serial === serial) || screen.serialNumber === serial)
                return screen;
        }
    }
    // Stable temporary fallback, independent of connector enumeration order.
    return connected.slice().sort((a,b) => a.name.localeCompare(b.name))[0] || null;
}
