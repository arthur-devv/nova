.pragma library

// Pure helpers for the lock screen (no side effects).

// Display name from one `getent passwd` line: first comma part of the GECOS
// field, else the login name.
function displayName(passwdLine, login) {
    var fallback = typeof login === "string" ? login : ""
    if (typeof passwdLine !== "string")
        return fallback
    var fields = passwdLine.replace(/\n+$/, "").split(":")
    if (fields.length < 5)
        return fallback
    var gecos = fields[4].split(",")[0].trim()
    return gecos.length > 0 ? gecos : fallback
}

// Only plain account names are handed to `getent` (as one argument).
function validLogin(login) {
    return typeof login === "string" && /^[A-Za-z0-9._][A-Za-z0-9._-]{0,63}$/.test(login)
}

// First line of the wallpaper pointer file when it is an absolute path, else "".
function wallpaperPath(text) {
    if (typeof text !== "string")
        return ""
    var line = text.split("\n")[0].trim()
    return line.charAt(0) === "/" ? line : ""
}

// True when a Qt time format uses a 12-hour clock.
function uses12Hour(timeFormat) {
    return /(^|[^A-Za-z'])(AP|ap|A|a)([^A-Za-z']|$)/.test(String(timeFormat).replace(/'[^']*'/g, ""))
}
