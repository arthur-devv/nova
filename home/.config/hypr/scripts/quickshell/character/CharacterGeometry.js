.pragma library

function preferred(layout, screenWidth, screenHeight, saved, maximized) {
    let result = Object.assign({}, layout);
    if (maximized) {
        result.w = Math.max(1, screenWidth - 24);
        result.h = Math.max(1, screenHeight - 68);
        result.rx = 12;
        result.ry = 56;
    } else {
        if (saved.width > 0) { result.w = saved.width; result.h = saved.height; }
        result.w = Math.min(result.w, screenWidth - 24);
        result.h = Math.min(result.h, screenHeight - 56);
        result.rx = (screenWidth - result.w) / 2;
        result.ry = Math.max(44, (screenHeight - result.h) / 2);
    }
    return result;
}

function resized(x, y, width, height, dx, dy, screenWidth, screenHeight, density) {
    return {
        width: Math.max(1, Math.min(screenWidth - x - 12, Math.max(760 * density, width + dx))),
        height: Math.max(1, Math.min(screenHeight - y - 12, Math.max(480 * density, height + dy)))
    };
}
