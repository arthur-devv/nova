.pragma library

function parse(query) {
    let text = query.replace(/^\s+/, "");
    const prefixes = {app:"Apps", apps:"Apps", file:"Files", files:"Files", setting:"Settings", settings:"Settings", clip:"Clipboard", clipboard:"Clipboard", command:"Actions", commands:"Actions", web:"Web"};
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
    if(intent.category === "All") {
        const apps = matches.filter(row => row.sectionLabel === "Apps" && row.name.toLowerCase().includes(q));
        const exact = apps.filter(row => row.name.toLowerCase() === q);
        const website = matches.find(row => row.appId === "aurora-web" && row.score === 0);
        if(website) return [website];
        if(apps.length) matches = exact.length ? exact : apps;
        else matches = matches.filter(row => !["Clipboard","Shortcuts","Apps"].includes(row.sectionLabel));
        if(matches.some(row => row.sectionLabel !== "Web")) matches = matches.filter(row => row.sectionLabel !== "Web");
    }
    const order = ["Calculations","Apps","Settings","Actions","Files","Windows","Clipboard","Web","Shortcuts"];
    matches.sort((a,b) => a.score-b.score || order.indexOf(a.sectionLabel)-order.indexOf(b.sectionLabel) || a.name.localeCompare(b.name));
    let seen = {};
    return matches.filter(row => {if(seen[row.appId])return false;seen[row.appId]=true;return true;}).slice(0,12);
}

// Empty-state feedback follows the source being searched, including its async work.
function emptyMessage(query, appsLoaded, appsFailed, searching, searchFailed) {
    const intent = parse(query), category = intent.category;
    if (!intent.text && category === "Web") return "Type a web search after ?";
    if (!intent.text && category === "Files") return "Type a filename after files";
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
