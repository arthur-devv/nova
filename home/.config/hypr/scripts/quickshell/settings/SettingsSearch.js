.pragma library

// A small, deterministic category search. Catalogue objects are never mutated.
function normalize(value) {
    return String(value || "").toLowerCase().replace(/wi[\s-]*fi/g, "wifi")
        .replace(/[&/\-]+/g, " ").replace(/\s+/g, " ").trim();
}
function results(categories, query) {
    const text = normalize(query);
    if (!text) return categories.slice();
    const words = text.split(" ");
    return categories.map((category, index) => {
        const name = normalize(category.name);
        const detail = normalize(category.detail);
        const keywords = normalize(category.words);
        const all = name + " " + detail + " " + keywords;
        if (!words.every(word => all.includes(word))) return null;
        let rank = name === text ? 1000 : name.startsWith(text) ? 700 : name.includes(text) ? 500 : 0;
        words.forEach(word => {
            rank += name.split(" ").includes(word) ? 80 : name.includes(word) ? 40 : detail.includes(word) ? 10 : 5;
        });
        return {category: category, index: index, rank: rank};
    }).filter(row => row !== null).sort((a,b) => b.rank-a.rank || a.index-b.index)
        .map(row => row.category);
}
