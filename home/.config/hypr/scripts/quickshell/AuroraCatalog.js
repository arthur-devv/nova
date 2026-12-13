.pragma library
var settings = [
    {key:"character",name:"Character",detail:"Progression, activity detection, privacy and data",words:"nova xp rpg quests skills profile tracking backup",icon:"◇",tint:"#83b5ff",group:"Everyday"},
    {key:"reading",name:"Reading & comfort",detail:"Text, spacing, colour and still menus",words:"accessibility easy reading autism dyslexia font motion",icon:"󰗚",tint:"#79d0ae",group:"Desktop"},
    {key:"layouts",name:"Workspace sessions",detail:"Apps, layouts, workspaces and sound",words:"coding study music workspaces windows restore",icon:"󰍹",tint:"#85b7f7",group:"Desktop"},
    {
        "key": "overview",
        "name": "Overview",
        "detail": "Find a setting or choose a category",
        "words": "home all",
        "icon": "󰋜",
        "tint": "#8dafff",
        "group": "Desktop"
    },
    {
        "key": "appearance",
        "name": "Appearance",
        "detail": "Wallpaper, scale, contrast and motion",
        "words": "theme accessibility colour font",
        "icon": "󰏘",
        "tint": "#c19bef",
        "group": "Desktop"
    },
    {
        "key": "displays",
        "name": "Displays",
        "detail": "Monitor arrangement, resolution and brightness",
        "words": "screen refresh rate resolution",
        "icon": "󰍹",
        "tint": "#85b7f7",
        "group": "Desktop"
    },
    {
        "key": "sound",
        "name": "Sound",
        "detail": "Speakers, microphone and application volume",
        "words": "audio output input mute headphones",
        "icon": "󰕾",
        "tint": "#ee8caa",
        "group": "Connections"
    },
    {
        "key": "network",
        "name": "Network",
        "detail": "Ethernet and Wi-Fi connections",
        "words": "internet wifi wireless",
        "icon": "󰖩",
        "tint": "#80b8f2",
        "group": "Connections"
    },
    {
        "key": "bluetooth",
        "name": "Bluetooth",
        "detail": "Pair and manage wireless devices",
        "words": "earbuds headphones devices",
        "icon": "󰂯",
        "tint": "#879dfa",
        "group": "Connections"
    },
    {
        "key": "notifications",
        "name": "Notifications",
        "detail": "Quiet mode and notification popups",
        "words": "alerts do not disturb dnd history",
        "icon": "󰂚",
        "tint": "#e2909f",
        "group": "Everyday"
    },
    {
        "key": "calendar",
        "name": "Calendar",
        "detail": "Account, selected calendars and event syncing",
        "words": "agenda google schedule",
        "icon": "󰃭",
        "tint": "#e88883",
        "group": "Everyday"
    },
    {
        "key": "power",
        "name": "Power & locking",
        "detail": "Keep Awake, automatic locking and sleep",
        "words": "idle suspend reboot shutdown",
        "icon": "󰐥",
        "tint": "#86c4a0",
        "group": "Everyday"
    },
    {
        "key": "keyboard",
        "name": "Keyboard & shortcuts",
        "detail": "Keyboard layouts and desktop key bindings",
        "words": "language input hotkeys",
        "icon": "󰌌",
        "tint": "#aba4ed",
        "group": "Everyday"
    },
    {
        "key": "startup",
        "name": "Startup apps",
        "detail": "Choose what opens when you sign in",
        "words": "autostart login applications",
        "icon": "󰐊",
        "tint": "#94b7ed",
        "group": "Everyday"
    },
    {
        "key": "workflow",
        "name": "Launcher & tools",
        "detail": "App favourites, clipboard and desktop guide",
        "words": "search launch clipboard help guide",
        "icon": "󰍉",
        "tint": "#a0bdd9",
        "group": "Everyday"
    },
    {
        "key": "health",
        "name": "System health",
        "detail": "Disk space, drive health and stopped services",
        "words": "health storage disk space clean cache drive smart failed service doctor",
        "icon": "󰗶",
        "tint": "#9fd3a8",
        "group": "Nova"
    },
    {
        "key": "updates",
        "name": "Software updates",
        "detail": "Install system and app updates",
        "words": "update upgrade pacman flatpak aur packages kernel",
        "icon": "󰚰",
        "tint": "#8fb8f0",
        "group": "Nova"
    },
    {
        "key": "recovery",
        "name": "Desktop recovery",
        "detail": "Restore the bar and check desktop health",
        "words": "repair status troubleshooting",
        "icon": "󰁯",
        "tint": "#a9b9c9",
        "group": "Nova"
    },
    {
        "key": "profiles",
        "name": "Personal profiles",
        "detail": "Optional Work, Gaming and Quiet presets",
        "words": "focus mode presets",
        "icon": "󰙋",
        "tint": "#b5a0e7",
        "group": "Nova"
    },
    {
        "key": "versions",
        "name": "Versions & recovery",
        "detail": "Save a snapshot or restore an earlier setup",
        "words": "release backup rollback restore",
        "icon": "󰁯",
        "tint": "#8cbdc9",
        "group": "Nova"
    },
    {
        "key": "about",
        "name": "About this desktop",
        "detail": "Desktop version, system and release notes",
        "words": "version changelog linux hyprland",
        "icon": "󰋽",
        "tint": "#adb7c8",
        "group": "Nova"
    }
];

// User-facing action names; commands remain searchable without appearing as captions.
function shortcutLabel(binding) {
    var command = binding.command || "", dispatcher = binding.dispatcher || "";
    if (binding.description) return binding.description;
    var actions = [[/hyprctl\s+dispatch\s+killactive/, "Close window"], [/local\/bin\/tasks.*--quick-add/, "Add a task"], [/local\/bin\/tasks/, "Open Tasks"], [/toggle-floating/, "Float or tile the window"], [/toggle-screen-mode/, "Fullscreen with the bar hidden"], [/lifedashboard/, "Your day dashboard"], [/screenshot/, "Screenshot snip"], [/clipboard/, "Clipboard history"], [/local\/bin\/files/, "Open Files"], [/applauncher/, "Search apps, settings and shortcuts"], [/settings/, "Open Settings"], [/kitty/, "Open Terminal"], [/zen-browser-bin\/zen-bin|(^|\s)zen([\s-]|$)/, "Open Zen Browser"], [/firefox/, "Open Firefox"], [/obsidian/, "Open Obsidian"], [/spotify/, "Open Spotify"], [/volume|wpctl/, "Adjust sound"], [/reload/, "Reload desktop"]];
    for (var i=0;i<actions.length;i++) if(actions[i][0].test(command)) return actions[i][1];
    var names={togglefloating:"Toggle floating window",fullscreen:"Toggle fullscreen",killactive:"Close window",movefocus:"Move window focus",movewindow:"Move window",workspace:"Switch workspace",movetoworkspace:"Move window to workspace",exit:"Sign out",resizeactive:"Resize window",togglesplit:"Change window split",pseudo:"Toggle window layout",exec:"Open application"};
    if(dispatcher === "workspace" || dispatcher === "movetoworkspace") return names[dispatcher]+" "+command;
    return names[dispatcher] || "Desktop shortcut";
}
