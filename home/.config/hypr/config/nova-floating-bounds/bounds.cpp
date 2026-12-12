#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/layout/LayoutManager.hpp>
#include <hyprland/src/layout/supplementary/DragController.hpp>
#include <hyprland/src/output/Monitor.hpp>
#include <hyprland/src/state/MonitorState.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/managers/fullscreen/FullscreenController.hpp>
#include <hyprutils/math/Region.hpp>
#include <set>

namespace {
CHyprSignalListener motion;
std::vector<CBox> areas, spans;

// Cache rectangles fully contained in the combined usable desktop. A legal
// window can straddle monitors, including monitors with different bar heights.
void refreshSpans() {
    std::vector<CBox> next;
    for (const auto& monitor : State::monitorState()->monitors())
        next.push_back(monitor->logicalBoxMinusReserved());
    if (next == areas)
        return;
    areas = std::move(next);
    spans.clear();
    CRegion desktop;
    std::set<int> xs, ys;
    for (const auto& a : areas) {
        desktop.add(a);
        xs.insert(std::ceil(a.x));
        xs.insert(std::floor(a.x + a.w));
        ys.insert(std::ceil(a.y));
        ys.insert(std::floor(a.y + a.h));
    }
    for (int l : xs) for (int r : xs) for (int t : ys) for (int b : ys) {
        if (r <= l || b <= t) continue;
        pixman_box32_t rect{l,t,r,b};
        if (pixman_region32_contains_rectangle(desktop.pixman(), &rect) == PIXMAN_REGION_IN)
            spans.emplace_back(l,t,r-l,b-t);
    }
}

void constrainDrag() {
    const auto& drag = g_layoutManager->dragController();
    auto target = drag->target();
    if (!target || !target->floating()) return;
    auto win = target->window();
    if (!win || Fullscreen::controller()->isFullscreen(win)) return;
    refreshSpans();
    const auto ext = win->getWindowExtentsUnified(Desktop::View::RESERVED_EXTENTS | Desktop::View::INPUT_EXTENTS);
    const auto box = target->position().copy().addExtents(ext);
    CBox best = box;
    double bestLoss = INFINITY, bestDistance = INFINITY;
    for (const auto& area : spans) {
        double width = std::min(box.w, area.w), height = std::min(box.h, area.h);
        double x = std::clamp(box.x, area.x, area.x+area.w-width);
        double y = std::clamp(box.y, area.y, area.y+area.h-height);
        if (drag->mode() != MBIND_MOVE) {
            x = std::max(box.x, area.x);
            y = std::max(box.y, area.y);
            width = std::min(box.x+box.w, area.x+area.w)-x;
            height = std::min(box.y+box.h, area.y+area.h)-y;
        }
        if (width <= ext.topLeft.x+ext.bottomRight.x || height <= ext.topLeft.y+ext.bottomRight.y) continue;
        const double loss = box.w*box.h-width*height;
        const double distance = (x-box.x)*(x-box.x)+(y-box.y)*(y-box.y);
        if (loss < bestLoss || (loss == bestLoss && distance < bestDistance)) {
            best = CBox{x,y,width,height};
            bestLoss = loss;
            bestDistance = distance;
        }
    }
    if (best == box) return;
    target->damageEntire();
    best.addExtents({-ext.topLeft,-ext.bottomRight});
    target->setPositionGlobal(best);
    target->warpPositionSize();
    target->damageEntire();
}
}
APICALL EXPORT std::string PLUGIN_API_VERSION() { return HYPRLAND_API_VERSION; }
APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE) {
    if (std::string(__hyprland_api_get_hash()) != __hyprland_api_get_client_hash())
        throw std::runtime_error("Rebuild Nova floating bounds for this Hyprland version");
    motion = g_layoutManager->dragController()->m_events.motion.listen(constrainDrag);
    return {"nova-floating-bounds","Bound floating and tiled window drags","Nova","1.1"};
}
APICALL EXPORT void PLUGIN_EXIT() { motion.reset(); }
