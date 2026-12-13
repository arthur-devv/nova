.pragma library

function parse(query) {
    let text = query.replace(/^\s+/, "");
    const prefixes = {window:"Windows", windows:"Windows",app:"Apps", apps:"Apps", file:"Files", files:"Files", setting:"Settings", settings:"Settings", clip:"Clipboard", clipboard:"Clipboard", command:"Actions", commands:"Actions", web:"Web"};
    const scope = text.match(/^(recent|contents?)(?:\s+|$)/i);
    if (scope) return {category:"Files", text:text.slice(scope[0].length).trim(), scope:scope[1].toLowerCase() === "recent" ? "recent" : "content"};
    if(/^clip(?:board)?$/i.test(text.trim())) return {category:"Clipboard", text:""};
    if(/^run(?:\s|$)/i.test(text)) return {category:"Terminal", text:text.slice(3).trim()};
    if(text.startsWith("=")) return {category:"Calculations", text:text.slice(1).trim()};
    if(text.startsWith("?")) return {category:"Web", text:text.slice(1).trim()};
    if(text.startsWith(">")) return {category:"Actions", text:text.slice(1).trim()};
    let match = text.match(/^(\w+)\s+(.*)$/);
    if(match && prefixes[match[1].toLowerCase()]) return {category:prefixes[match[1].toLowerCase()],text:match[2].trim()};
    return {category:"All",text:text.trim()};
}

function rank(rows, query) {
    const intent = parse(query), q = intent.text.toLowerCase();
    let matches = rows.filter(row => intent.category === "All" || row.sectionLabel === intent.category);
    if (intent.category === "All") {
        matches = matches.filter(r => !["Clipboard", "Shortcuts"].includes(r.sectionLabel));
        if (matches.some(r => r.sectionLabel !== "Web"))
            matches = matches.filter(r => r.sectionLabel !== "Web" || (r.score === 0 && r.exec.includes("://")));
    }
    const order = ["Calculations","Apps","Windows","Settings","Actions","Files","Clipboard","Web","Shortcuts"];
    function score(r) {
        if (intent.scope === "recent") return r.score;
        if (r.sectionLabel === "Calculations") return -3;
        if (q && r.name.toLowerCase() === q) return -2;
        if (r.sectionLabel === "Files") return r.score >= 100 ? 5 : r.name.toLowerCase().startsWith(q) ? 1 : 3;
        return r.score;
    }
    matches.sort((a,b) => score(a)-score(b) || order.indexOf(a.sectionLabel)-order.indexOf(b.sectionLabel)
        || a.score-b.score || a.name.localeCompare(b.name));
    // Reserve room for each source, with the strongest section first.
    const groups = [], seen = new Set();
    for (const row of matches) {
        if (seen.has(row.appId)) continue;
        seen.add(row.appId);
        let group = groups.find(g => g[0].sectionLabel === row.sectionLabel);
        if (!group) { group = []; groups.push(group); }
        group.push(row);
    }
    let remaining = 12;
    return groups.reduce((out, group, i) => {
        const reserve = groups.slice(i+1).reduce((n,g) => n + Math.min(3,g.length), 0);
        const take = Math.min(group.length, Math.max(1, remaining - reserve));
        remaining -= take;
        return out.concat(group.slice(0,take));
    }, []);
}

// Empty-state feedback follows the source being searched, including its async work.
function emptyMessage(query, appsLoaded, appsFailed, searching, searchFailed) {
    const intent = parse(query), category = intent.category;
    if (!intent.text && category === "Web") return "Type a web search after ?";
    if (intent.scope && intent.scope !== "recent" && intent.text.length < 3) return "Type at least three characters to search inside documents";
    if (!intent.text && category === "Files" && !intent.scope) return "Type a filename after files";
    if (category === "Terminal") return "Type a command after run";
    if (category === "Calculations" && !intent.text) return "Type a calculation, such as 24 × (3 + 2)";
    const usesExtras = ["All", "Files", "Clipboard", "Web", "Calculations"].includes(category);
    if (usesExtras && searching) return "Searching…";
    if (usesExtras && searchFailed) return "Search unavailable — try typing again";
    if (category === "Calculations") return "Enter a valid calculation";
    if (category === "Clipboard") return "No matching clipboard items";
    if (category === "Files") return "No matching files";
    if (category === "Web") return "No web result — try another search";
    if (category === "All" || category === "Apps") {
        if (appsFailed) return "Applications unavailable";
        if (!appsLoaded) return "Loading applications…";
    }
    return "No results — try another search";
}
