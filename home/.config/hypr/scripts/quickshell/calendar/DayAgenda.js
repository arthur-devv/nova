.pragma library

function ordered(events) {
    return events.slice().sort(function(a, b) {
        const aTime = new Date(a.start).getTime(), bTime = new Date(b.start).getTime();
        const aValid = Number.isFinite(aTime), bValid = Number.isFinite(bTime);
        if (aValid !== bValid) return aValid ? -1 : 1;
        return aValid ? aTime - bTime : 0;
    });
}
function state(event, now) {
    if (event.allDay) return "All day";
    const start = new Date(event.start).getTime(), end = new Date(event.end).getTime();
    if (!Number.isFinite(start) || !Number.isFinite(end)) return "Event";
    if (end <= now) return "Finished";
    return start <= now ? "Now" : "Upcoming";
}
function overview(events, now) {
    const timed = ordered(events).filter(e => !e.allDay && Number.isFinite(new Date(e.start).getTime()) && Number.isFinite(new Date(e.end).getTime()));
    const current = timed.filter(e => new Date(e.start).getTime() <= now && new Date(e.end).getTime() > now);
    const next = timed.find(e => new Date(e.start).getTime() > now) || null;
    return { current: current, next: next };
}
function focusIndex(events, now) {
    const active = events.findIndex(e => state(e, now) === "Now");
    if (active >= 0) return active;
    const next = events.findIndex(e => state(e, now) === "Upcoming");
    return next >= 0 ? next : 0;
}
