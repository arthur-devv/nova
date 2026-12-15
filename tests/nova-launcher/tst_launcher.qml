import QtQuick
import QtTest
import "../"
import "../applauncher"
import "../applauncher/LauncherRows.js" as Rows
import "../applauncher/LauncherSearch.js" as Search

// CR-017 launcher tests (AT-07 .. AT-14, AT-16, AT-17). Runs against stub
// AppIndex/WindowIndex (no processes, no Hyprland) and a fake script runner.
TestCase {
    id: tc
    name: "Launcher"
    width: 700; height: 600
    visible: true
    when: windowShown

    Component { id: launcherComponent; Launcher { width: 640; height: 560 } }
    SignalSpy { id: navSpy; target: DesktopNavigation; signalName: "commandRequested" }

    property var calls: []
    property var launched: []
    property var dispatched: []

    function app(name, exec, extra) {
        return Object.assign({name: name, appId: name.toLowerCase().replace(/ /g, "-") + ".desktop", exec: exec || name.toLowerCase(),
            icon: "", comment: "", genericName: "", keywords: [], categories: [], terminal: false, path: ""}, extra || {});
    }
    function make(apps, windows) {
        AppIndex.apps = apps || [];
        WindowIndex.windows = windows || [];
        calls = []; launched = []; dispatched = [];
        navSpy.clear();
        var l = createTemporaryObject(launcherComponent, tc, {
            runner: function (argv, cb) { calls.push({argv: argv, cb: cb}); },
            launchHook: function (argv, cwd) { launched.push({argv: argv, cwd: cwd}); },
            dispatchHook: function (d) { dispatched.push(d); },
            iconLookup: function (n) { return n === "known" ? "/themes/known.png" : ""; },
            scriptsDir: "/s", homeDir: "/h"
        });
        verify(l !== null);
        return l;
    }
    function closes() {
        var n = 0;
        for (var i = 0; i < navSpy.count; i++) if (navSpy.signalArguments[i][0] === "close") n++;
        return n;
    }
    function find(item, objectName) {
        if (item.objectName === objectName) return item;
        var kids = item.children || [];
        if (item.contentItem) kids = kids.concat(item.contentItem.children);
        for (var i = 0; i < kids.length; i++) { var f = find(kids[i], objectName); if (f) return f; }
        return null;
    }
    function ids(rows) { return rows.map(function (r) { return r.appId; }); }
    function key(l, k, mod) { l.searchFocused; keyClick(k, mod === undefined ? Qt.NoModifier : mod); }

    function test_onyxTheme() {
        var original = NovaColors.accent;
        var warning = NovaColors.warning;
        var danger = NovaColors.danger;
        try {
            NovaColors.desktopWallpaper = "/Pictures/Onyx-2560x1440.png";
            verify(NovaColors.onyx);
            compare(NovaColors.accent, "#9db2e0");
            compare(NovaColors._full.palette.surface0, "#222222");
            compare(NovaColors.background, "#101010");
            compare(NovaColors.warning, warning);
            compare(NovaColors.danger, danger);
            verify(NovaColors.contrastRatio(NovaColors.textPrimary, NovaColors.surface) >= 7);
            NovaColors.desktopHighContrast = true;
            verify(!NovaColors.onyx);
            compare(NovaColors.accent, original);
            NovaColors.desktopHighContrast = false;
            verify(NovaColors.onyx);
            NovaColors.desktopWallpaper = "/Pictures/nova-onyx-3840x2160.png";
            verify(NovaColors.onyx);
            NovaColors.desktopWallpaper = "/Pictures/nova-midnight-3840x2160.png";
            verify(!NovaColors.onyx);
            compare(NovaColors.accent, original);
        } finally {
            NovaColors.desktopHighContrast = false;
            NovaColors.desktopWallpaper = "";
        }
    }

    function test_delayedActivity() {
        var launcher = make([]);
        var track = find(launcher, "menuActivity");
        verify(track !== null);
        launcher.query = "short";
        wait(40);
        compare(track.visible, false);
        launcher.query = "";
        wait(250);
        compare(track.visible, false);
        launcher.query = "long";
        tryCompare(track, "visible", true);
        var marker = track.children[0];
        var start = marker.x;
        wait(100);
        compare(marker.x, start); // reduced motion
        launcher.query = "";
        tryCompare(track, "visible", false);
    }

    // AT-07
    function test_AT07_rows() {
        var l = make([app("Firefox"), app("Open Fire Tool"), app("Campfire"), app("Calculator"), app("Terminal", "t", {keywords: ["shell"]})]);
        l.query = "fire";
        compare(l.rows.map(function (r) { return r.name + ":" + r.score; }), ["Firefox:0", "Open Fire Tool:1", "Campfire:2"]);
        compare(l.rows[0].sectionLabel, "Apps");
        // a keyword-only match scores 2 in the built rows
        var kw = Rows.buildRows("shell", [app("Terminal", "t", {keywords: ["shell"]})], [], []);
        compare(kw.map(function (r) { return r.name + ":" + r.score; }), ["Terminal:2"]);

        var all = Rows.buildRows("n", [app("Nano", "nano", {genericName: "Text Editor", icon: "known"})],
            [{address: "0x1", title: "Notes", app: "Editor"}, {address: "0x2", title: "Notes", app: "Editor"}], []);
        var win = all.filter(function (r) { return r.sectionLabel === "Windows"; });
        compare(win.length, 2);
        compare(win[0].appId, "window:0x1");
        compare(win[0].subtitle, "Editor");
        compare(win[0].name, "Notes");
        var settings = all.filter(function (r) { return r.sectionLabel === "Settings"; });
        verify(settings.length >= 3);
        settings.forEach(function (r) { verify(r.appId.indexOf("setting:") === 0); verify(r.subtitle.length > 0); });
        var a = all.filter(function (r) { return r.sectionLabel === "Apps"; })[0];
        compare(a.subtitle, "Text Editor");
        compare(a.icon, "known");
        var seen = {};
        all.forEach(function (r) { verify(!seen[r.appId], r.appId); seen[r.appId] = true; });
        var panels = {};
        Rows.CATEGORIES.forEach(function (c) { panels[c.name] = c.panel; });
        compare(panels, {Network: "network", Bluetooth: "bluetooth", Sound: "volume", Displays: "monitors",
            Notifications: "notifications", Wallpapers: "wallpaper", Appearance: "settings", Clipboard: "clipboard"});
        // windows and settings show when no app matches
        l.query = "notes";
        WindowIndex.windows = [{address: "0x1", title: "Notes", app: "Editor"}];
        compare(ids(l.rows), ["window:0x1", "setting:settings:about"]);
        l.query = "netw";
        compare(ids(l.rows), ["setting:network"]);
        l.query = "wallpaper";
        compare(l.rows[0].appId, "setting:wallpaper");
    }

    function test_nova_search() {
        var l = make([app("Visual Studio Code"), app("Notes")],
                     [{address:"0xa", title:"Notes for tomorrow", app:"Editor"}]);
        l.query = "vsc";
        compare(l.rows[0].name, "Visual Studio Code");
        l.query = "notes";
        l.backendRows = [{name:"notes.md", appId:"doc", sectionLabel:"Files", score:40}];
        verify(ids(l.rows).includes("doc"));
        verify(ids(l.rows).includes("window:0xa"));
        compare(l.rows[0].name, "Notes");
        mouseClick(find(l, "scopeContents"));
        compare(l.query, "content notes");
        verify(l.searchFocused);
        mouseClick(find(l, "scopeAll"));
        compare(l.query, "notes");
        l.query = "settings keyboard";
        l.activateSelected();
        compare(Array.prototype.slice.call(navSpy.signalArguments[0]), ["navigate","settings","keyboard"]);
        l.query = "recent";
        compare(Search.parse(l.query).category, "Files");
        compare(Search.parse("windows test").category, "Windows");
    }

    // AT-08
    function test_AT08_debounce_and_stale() {
        var l = make();
        var q = "fire";
        for (var i = 1; i <= 4; i++) { l.query = q.substring(0, i); wait(20); }
        l.query = "firef";
        compare(calls.length, 0);
        tryCompare(calls, "length", 1, 1000);
        compare(calls[0].argv, ["python3", "/s/aurora-command.py", "search", "firef"]);
        wait(300);
        compare(calls.length, 1);

        // older reply after newer is ignored
        l.query = "a"; tryCompare(calls, "length", 2, 1000);
        l.query = "ab"; tryCompare(calls, "length", 3, 1000);
        var row = function (n) { return JSON.stringify({query: n, rows: [{name: n, appId: "x-" + n, exec: "e", subtitle: "", sectionLabel: "Files", score: 40}]}); };
        calls[2].cb(true, row("ab"));
        calls[1].cb(true, row("a"));
        compare(ids(l.backendRows), ["x-ab"]);
        verify(!l.searchFailed);

        // failure
        l.query = "zzz"; tryCompare(calls, "length", 4, 1000);
        verify(l.searching);
        calls[3].cb(false, "");
        verify(l.searchFailed);
        verify(!l.searching);
        compare(l.emptyText, Search.emptyMessage("zzz", true, false, false, true));
        compare(l.emptyText, "Search unavailable — try typing again");
        // empty query makes no call
        var n = calls.length;
        l.query = "";
        wait(300);
        compare(calls.length, n);
    }

    // AT-09
    function test_AT09_run_row() {
        var l = make();
        l.query = "run htop";
        compare(l.rows.length, 1);
        compare(l.rows[0].appId, "nova-run");
        compare(l.rows[0].sectionLabel, "Terminal");
        compare(l.rows[0].name, "Open a terminal and run: htop");
        verify(Search.rank(Rows.buildRows("run htop", [], [], []), "run htop").length === 1);
        l.query = "run";
        compare(l.rows.length, 0);
        compare(l.emptyText, "Type a command after run");
        l.query = "run htop";
        tryCompare(calls, "length", 1, 1000);
        calls = [];
        l.activateSelected();
        compare(calls.length, 1);
        compare(calls[0].argv, ["python3", "/s/aurora-command.py", "terminal", "htop"]);
        compare(closes(), 0);
        calls[0].cb(true, '{"message":"Terminal opened"}');
        compare(closes(), 1);
    }

    // AT-10
    function test_AT10_app_launch() {
        var l = make([app("Foo", 'foo --bar "a b"'), app("Fooz", "fooz", {terminal: true})]);
        l.query = "foo";
        compare(l.rows[0].appId, "foo.desktop");
        l.searchFocused;
        key(l, Qt.Key_Return);
        compare(launched.length, 1);
        compare(launched[0].argv, ["foo", "--bar", "a b"]);
        compare(launched[0].cwd, "/h");
        compare(closes(), 1);
        l.query = "fooz";
        l.activateSelected();
        compare(launched[1].argv, ["kitty", "-e", "fooz"]);
        compare(closes(), 2);
        compare(Rows.splitExec('a  "b \\"c\\" d" e\\f ""'), ["a", 'b "c" d', "e\\f", ""]);
        compare(Rows.splitExec("   "), []);
        // an empty Exec never launches
        var l2 = make([app("Empty", "   ")]);
        l2.query = "empty"; l2.activateSelected();
        compare(launched.length, 0);
        compare(closes(), 0);
    }

    // AT-11
    function test_AT11_activation() {
        var l = make([], [{address: "0x1", title: "Notes", app: "Editor"}]);
        l.query = "notes";
        l.activateSelected();
        compare(dispatched, ["focuswindow address:0x1"]);
        compare(closes(), 1);

        navSpy.clear();
        l.query = "network";
        l.activateSelected();
        compare(navSpy.count, 1);
        compare(Array.prototype.slice.call(navSpy.signalArguments[0]), ["navigate", "network", ""]);

        var cases = [
            [{name: "2*36 = 72", appId: "aurora-calculation", exec: "aurora-calc:72", sectionLabel: "Calculations"}, "aurora-command.py", ["copy", "72"]],
            [{name: "clip", appId: "aurora-clip-7", exec: "aurora-clip:7", sectionLabel: "Clipboard"}, "aurora-clipboard.py", ["copy", "7"]],
            [{name: "web", appId: "aurora-web", exec: "aurora-web:nova docs", sectionLabel: "Web"}, "aurora-command.py", ["web", "nova docs"]],
            [{name: "f", appId: "aurora-file-/d/a b.txt", exec: "aurora-file:/d/a b.txt", sectionLabel: "Files"}, "aurora-command.py", ["open-file", "/d/a b.txt"]],
            [{name: "f", appId: "x", exec: "/d/plain.txt", sectionLabel: "Files"}, "aurora-command.py", ["open-file", "/d/plain.txt"]]
        ];
        cases.forEach(function (c) {
            calls = []; navSpy.clear();
            l.activateRow(c[0]);
            compare(calls.length, 1);
            compare(calls[0].argv, ["python3", "/s/" + c[1]].concat(c[2]));
            compare(closes(), 0);
            calls[0].cb(true, '{"message":"ok"}');
            compare(closes(), 1);
        });
        calls = []; navSpy.clear();
        l.activateRow(cases[0][0]);
        calls[0].cb(true, '{"error":"x"}');
        compare(closes(), 0);
        compare(l.errorText, "x");
        compare(find(l, "errorLine").text, "x");
        verify(find(l, "errorLine").visible);
        l.query = "q";   // typing clears the message
        compare(l.errorText, "");
        // a failed process without a JSON body also stays open
        calls = []; l.activateRow(cases[2][0]); calls[0].cb(false, "");
        compare(closes(), 0);
        verify(l.errorText !== "");
    }

    // AT-12
    function test_AT12_keys() {
        var apps = [];
        for (var i = 1; i <= 8; i++) apps.push(app("App" + i));
        var l = make(apps);
        l.query = "apps app";
        compare(l.rows.length, 8);
        compare(l.selectedIndex, 0);
        key(l, Qt.Key_Up); compare(l.selectedIndex, 0);
        key(l, Qt.Key_Down); compare(l.selectedIndex, 1);
        key(l, Qt.Key_N, Qt.ControlModifier); compare(l.selectedIndex, 2);
        key(l, Qt.Key_P, Qt.ControlModifier); compare(l.selectedIndex, 1);
        key(l, Qt.Key_PageDown); compare(l.selectedIndex, 6);
        key(l, Qt.Key_PageDown); compare(l.selectedIndex, 7);
        key(l, Qt.Key_Down); compare(l.selectedIndex, 7);
        key(l, Qt.Key_PageUp); compare(l.selectedIndex, 2);
        key(l, Qt.Key_PageUp); compare(l.selectedIndex, 0);
        // Escape clears, then closes
        compare(l.query, "apps app");
        key(l, Qt.Key_Escape);
        compare(l.query, ""); compare(closes(), 0);
        key(l, Qt.Key_Escape);
        compare(closes(), 1);

        var m = make([], [{address: "0x1", title: "Notes", app: "Editor"}]);
        m.query = "n";
        compare(m.rows[0].sectionLabel, "Windows");
        var starts = Rows.sectionStarts(m.rows);
        verify(starts.length >= 2);
        compare(m.selectedIndex, 0);
        key(m, Qt.Key_Tab); compare(m.selectedIndex, starts[1]);
        for (var k = 2; k < starts.length; k++) { key(m, Qt.Key_Tab); compare(m.selectedIndex, starts[k]); }
        key(m, Qt.Key_Tab); compare(m.selectedIndex, 0);
        key(m, Qt.Key_Backtab); compare(m.selectedIndex, starts[starts.length - 1]);
        // typing text does not get swallowed
        m.query = "";
        keyClick(Qt.Key_X);
        compare(m.query, "x");
    }

    // AT-13
    function test_AT13_icons() {
        var l = make([app("Alpha", "a", {icon: "known"}), app("Beta", "b", {icon: "unknown-name"}), app("Gamma", "g", {icon: "/no/such dir/g.png"}), app("Delta", "d")]);
        compare(l.iconSourceFor("known"), "/themes/known.png");
        compare(l.iconSourceFor("unknown-name"), "");
        compare(l.iconSourceFor("/usr/share/x y/a#b.png"), "file:///usr/share/x%20y/a%23b.png");
        compare(l.iconSourceFor(""), "");
        compare(Rows.iconKind("x"), "theme"); compare(Rows.iconKind("/x"), "file"); compare(Rows.iconKind(""), "letter");
        l.query = "apps ";
        tryVerify(function () { return l.rowItem(3) !== null; });
        var byName = {};
        for (var i = 0; i < 4; i++) byName[l.rows[i].name] = l.rowItem(i);
        verify(byName["Alpha"].image.source.toString().indexOf("known.png") >= 0);
        verify(byName["Beta"].badge.visible);
        verify(byName["Delta"].badge.visible);
        compare(byName["Delta"].badge.children[0].text, "D");
        tryVerify(function () { return byName["Gamma"].badge.visible; });   // missing file -> letter
    }

    // AT-14
    function test_AT14_refresh() {
        var l = make();
        var now = 1000000;
        l.clock = function () { return now; };
        var c = AppIndex.refreshCount;
        l.lastLoadAt = now - 10000; l.opened();
        compare(AppIndex.refreshCount, c);
        l.lastLoadAt = now - 60000; l.opened();
        compare(AppIndex.refreshCount, c);
        l.lastLoadAt = now - 61000; l.opened();
        compare(AppIndex.refreshCount, c + 1);
        // a finished load counts as fresh
        AppIndex.apps = [app("New")];
        compare(l.lastLoadAt, now);
        l.opened();
        compare(AppIndex.refreshCount, c + 1);
        // showing the panel again counts as opening it
        l.lastLoadAt = now - 90000;
        l.visible = false; l.visible = true;
        compare(AppIndex.refreshCount, c + 2);
        // a fresh panel with an unknown load time asks for a refresh
        var before = AppIndex.refreshCount;
        make();
        compare(AppIndex.refreshCount, before + 1);
    }

    function test_launcher_motion() {
        UiPreferences.reducedMotion = false;
        try {
            var l = make([app("Firefox"), app("Files"), app("Find")]);
            var panel = find(l, "searchPanel");
            var list = find(l, "resultList");
            var initial = panel.height;
            verify(panel.opacity < 1 && panel.scale < 1);
            tryCompare(panel, "opacity", 1);
            fuzzyCompare(panel.scale, 1, 0.001);
            l.query = "apps fi";
            var expanded = initial + 3 * l.rowHeight + l.sectionHeight + NovaScale.space("medium");
            tryVerify(function() { return panel.height > initial && panel.height < expanded; });
            compare(panel.y + panel.height / 2, l.height / 2);
            tryCompare(panel, "height", expanded);
            tryCompare(list, "opacity", 1);
            key(l, Qt.Key_Down);
            tryVerify(function() { return l.rowItem(1).background.color.a > 0; });
            l.query = "fire";
            tryVerify(function() { return panel.height < expanded; });
            l.query = "";
            tryCompare(panel, "height", initial);
            compare(panel.y + panel.height / 2, l.height / 2);
            verify(l.searchFocused);
        } finally {
            UiPreferences.reducedMotion = true;
        }
    }

    function test_search_only_on_open() {
        var l = make([app("Firefox")]);
        var panel = find(l, "searchPanel");
        var initial = panel.height;
        verify(initial < 140);
        compare(panel.x + panel.width / 2, l.width / 2);
        compare(panel.y + panel.height / 2, l.height / 2);
        verify(!panel.showHeader);
        verify(!find(l, "resultList").visible);
        verify(!find(l, "emptyText").visible);
        compare(l.selectedIndex, -1);
        key(l, Qt.Key_Return);
        compare(launched.length, 0);
        l.query = "   ";
        compare(l.rows.length, 0);
        key(l, Qt.Key_F);
        tryVerify(function() { return panel.height > initial; });
        compare(l.rows[0].name, "Firefox");
        compare(panel.y + panel.height / 2, l.height / 2);
        l.height = 440;
        compare(panel.y + panel.height / 2, l.height / 2);
        key(l, Qt.Key_Escape);
        compare(panel.height, initial);
        compare(panel.y + panel.height / 2, l.height / 2);
        compare(l.rows.length, 0);
        verify(l.searchFocused);
    }

    function test_activate_beyond_fifth_match() {
        var apps = [];
        for (var i = 0; i < 8; i++) apps.push(app("Tool " + i));
        var l = make(apps);
        l.query = "tool";
        key(l, Qt.Key_PageDown);
        key(l, Qt.Key_Return);
        compare(launched[0].argv, ["tool", "5"]);
    }

    function test_centre_as_results_change() {
        var apps = [];
        for (var i = 0; i < 12; i++) apps.push(app("Tool " + i));
        var l = make(apps);
        var panel = find(l, "searchPanel");
        l.query = "tool";
        var list = find(l, "resultList");
        tryCompare(list, "count", 5);
        compare(l.rows.length, 12);
        compare(list.height, 5 * l.rowHeight + l.sectionHeight);
        compare(panel.y + panel.height / 2, l.height / 2);
        key(l, Qt.Key_PageDown);
        compare(l.selectedIndex, 5);
        compare(l.visibleRows[4].appId, l.rows[5].appId);
        compare(list.count, 5);
        wait(30);
        mouseWheel(list, 100, 100, 0, -120);
        tryCompare(l, "firstResult", 2);
        l.scrollResults(10);
        compare(l.visibleRows[4].appId, l.rows[11].appId);
        compare(list.count, 5);
        compare(panel.y + panel.height / 2, l.height / 2);
        l.query = "tool 5";
        compare(l.firstResult, 0);
        tryCompare(list, "count", 1);
        tryVerify(function() { return panel.height < l.height; });
        compare(panel.y + panel.height / 2, l.height / 2);
        l.query = "zzz";
        tryCompare(calls, "length", 1, 1000);
        calls[0].cb(true, '{"query":"zzz","rows":[]}');
        verify(find(l, "emptyText").visible);
        compare(panel.y + panel.height / 2, l.height / 2);
    }

    // AT-16
    function test_AT16_panel() {
        var l = make();
        compare(l.title, "Nova Search");
        tryVerify(function () { return l.searchFocused; });
        l.query = "zzz";
        var empty = find(l, "emptyText");
        verify(empty.visible);
        compare(empty.text, Search.emptyMessage("zzz", true, false, true, false));
        tryCompare(calls, "length", 1, 1000);
        calls[0].cb(true, '{"query":"zzz","rows":[]}');
        compare(empty.text, Search.emptyMessage("zzz", true, false, false, false));
        compare(empty.text, "No results — try another search");
        AppIndex.loaded = false;
        l.query = "zz";
        compare(l.emptyText, Search.emptyMessage("zz", false, false, true, false));
        AppIndex.loaded = true;
    }

    // AT-17
    function test_AT17_look() {
        var l = make([app("Alpha", "a", {genericName: "First"}), app("Alps", "b", {comment: "Second"})]);
        l.query = "al";
        tryVerify(function () { return l.rowItem(1) !== null; });
        var sel = l.rowItem(0), other = l.rowItem(1);
        var bg = sel.background.color;
        var accent = Qt.color(NovaColors.accent);
        verify(bg.a > 0 && bg.a < 1);
        fuzzyCompare(bg.r, accent.r, 0.01); fuzzyCompare(bg.g, accent.g, 0.01); fuzzyCompare(bg.b, accent.b, 0.01);
        compare(other.background.color.a, 0);
        verify(Qt.colorEqual(sel.subtitleItem.color, NovaColors.textSecondary));
        compare(sel.labelItem.font.pixelSize, NovaScale.type("detail"));
        compare(sel.labelItem.text, "Apps");
        verify(sel.labelItem.visible);
        verify(!other.labelItem.visible);
        compare(sel.badge.width, 32 * NovaScale.factor);
        compare(sel.badge.height, sel.badge.width);
        compare(l.iconSize, NovaScale.icon("application"));
        compare(sel.subtitleItem.text, "First");
        compare(other.subtitleItem.text, "Second");
        // hover moves the selection
        mouseMove(l, 100, 120);
        verify(l.selectedIndex >= 0);
    }
}
