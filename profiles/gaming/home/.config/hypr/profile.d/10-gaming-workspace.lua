-- Use initialClass from `hyprctl clients -j`. Entries are case-insensitive RE2
-- patterns matched against the entire class. Escape literal dots with `[.]`.
local gaming_classes = {
    -- Storefronts and frontends
    "steam", "steamwebhelper", "com[.]valvesoftware[.]Steam",
    "heroic", "heroicgameslauncher", "com[.]heroicgameslauncher[.]hgl",
    "lutris", "net[.]lutris[.]Lutris",
    "EpicGamesLauncher([.]exe)?", "io[.]github[.]derrod[.]legendary",
    "retro", "pegasus-fe", "org[.]pegasus_frontend[.]Pegasus",
    "Flarial[.]Launcher",

    -- Standalone emulators and their packaged app IDs
    "retroarch", "com[.]libretro[.]RetroArch",
    "dolphin-emu(-qt2)?", "org[.]DolphinEmu[.]dolphin-emu",
    "ppsspp(sdl|qt)?", "org[.]ppsspp[.]PPSSPP",
    "mame", "org[.]mamedev[.]MAME",
    "pcsx2(-qt)?", "net[.]pcsx2[.]PCSX2",
    "duckstation(-qt)?", "org[.]duckstation[.]DuckStation",
    "rpcs3", "net[.]rpcs3[.]RPCS3",
    "cemu", "info[.]cemu[.]Cemu",
    "mgba(-qt)?", "io[.]mgba[.]mGBA",
    "melonds", "net[.]kukuruzka165[.]melonDS",
    "desmume(-gtk)?", "org[.]desmume[.]DeSmuME",
    "dosbox(-staging|-x)?", "io[.]github[.]dosbox-staging",
    "scummvm", "org[.]scummvm[.]ScummVM",
    "xemu", "app[.]xemu[.]xemu",
    "ryujinx", "org[.]ryujinx[.]Ryujinx",

    -- Steam and Proton game IDs, plus known game classes for direct launches
    "steam_app_[1-9][0-9]*",
    "hades[.]exe", "bloonstd6[.]exe", "marvel-win64-shipping[.]exe",
    "minecraft[.]windows[.]exe",
}

local function route_game(name, match)
    hl.window_rule({
        name = name,
        match = match,
        workspace = "6 silent",
        -- Keep the launch quiet even if workspace 6 is already focused.
        -- no_initial_focus would discard fullscreen requests made before map.
        monitor = "current silent",
        focus_on_activate = false,
        group = "barred",
        -- Keep client fullscreen requests, but use workspace 6's output.
        suppress_event = "activatefocus fullscreenoutput",
    })
end

route_game("nova-gaming-class", {
    initial_class = "(?i)^(" .. table.concat(gaming_classes, "|") .. ")$",
})
route_game("nova-gaming-content", { content = "game" })
