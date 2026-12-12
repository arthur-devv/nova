#include <hyprland/src/config/ConfigValue.hpp>
#include <hyprland/src/desktop/state/FocusState.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/managers/input/InputManager.hpp>
#include <hyprland/src/managers/input/UnifiedWorkspaceSwipeGesture.hpp>
#include <hyprland/src/output/Monitor.hpp>
#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/protocols/InputCapture.hpp>
#include <hyprland/src/workspace/HLWorkspace.hpp>

#include <algorithm>
#include <cmath>
#include <linux/input-event-codes.h>
#include <stdexcept>

namespace {
constexpr Config::INTEGER swipeDistance = 650;
constexpr uint32_t firstWorkspace = 1;
constexpr uint32_t lastWorkspace = 6;

// The native engine reads the touchpad settings synchronously in update/end.
// Give the mouse chord its own policy for those calls and restore the options
// before returning to Hyprland's input loop.
template <typename T>
class ScopedOption {
public:
    ScopedOption(const CConfigValue<T>& option, T value)
        : setting(option.ptr()), previous(*setting) {
        *setting = value;
    }
    ~ScopedOption() { *setting = previous; }
    ScopedOption(const ScopedOption&) = delete;
    ScopedOption& operator=(const ScopedOption&) = delete;

private:
    T* const setting;
    const T previous;
};

struct MouseSwipeOptions {
    static inline const CConfigValue<Config::INTEGER> distance{"gestures:workspace_swipe_distance"};
    static inline const CConfigValue<Config::FLOAT> ratio{"gestures:workspace_swipe_cancel_ratio"};
    static inline const CConfigValue<Config::INTEGER> speed{"gestures:workspace_swipe_min_speed_to_force"};
    static inline const CConfigValue<Config::BOOL> directionLock{"gestures:workspace_swipe_direction_lock"};
    static inline const CConfigValue<Config::BOOL> forever{"gestures:workspace_swipe_forever"};
    static inline const CConfigValue<Config::BOOL> numbered{"gestures:workspace_swipe_use_r"};
    static inline const CConfigValue<Config::BOOL> create{"gestures:workspace_swipe_create_new"};

    explicit MouseSwipeOptions(bool continueSwipe = false) : mouseForever(forever, continueSwipe) {}

    ScopedOption<Config::INTEGER> mouseDistance{distance, swipeDistance};
    ScopedOption<Config::FLOAT> mouseRatio{ratio, 0.5F};
    ScopedOption<Config::INTEGER> mouseSpeed{speed, 0};
    ScopedOption<Config::BOOL> mouseDirectionLock{directionLock, false};
    ScopedOption<Config::BOOL> mouseForever;
    ScopedOption<Config::BOOL> mouseNumbered{numbered, true};
    ScopedOption<Config::BOOL> mouseCreate{create, true};
};

PHLMONITORREF originMonitor;
PHLMONITORREF committingMonitor;
WP<IPointer> capturedPointer;
uint64_t session = 0;
double displacement = 0;
CFunctionHook* motionHook = nullptr;
CFunctionHook* buttonHook = nullptr;
CHyprSignalListener key, pointerMove, pointerDestroyed, axis, touch, tablet, swipe, pinch, lock, reload, focus, workspace, special, layout;
std::vector<CHyprSignalListener> keyboards;

bool ownsSwipe() {
    return session && session == g_pUnifiedWorkspaceSwipe->sessionID();
}

void finishDrag(const PHLMONITOR& monitor, bool released) {
    const bool owned = ownsSwipe();
    session = 0;
    displacement = 0;
    if (!owned)
        return;

    if (released) {
        const MouseSwipeOptions options;
        committingMonitor = monitor;
        g_pUnifiedWorkspaceSwipe->end();
        committingMonitor.reset();
    } else {
        g_pUnifiedWorkspaceSwipe->cancel();
    }
}

void finish(bool released = false) {
    const auto monitor = originMonitor.lock();
    originMonitor.reset();
    keyboards.clear();
    finishDrag(monitor, released);
}

bool isAltKey(uint32_t keycode) {
    return keycode == KEY_LEFTALT || keycode == KEY_RIGHTALT;
}

bool altKeyHeld(const SP<IKeyboard>& keyboard) {
    return keyboard->getPressed(KEY_LEFTALT) || keyboard->getPressed(KEY_RIGHTALT);
}

int begin(lua_State*) {
    if (!originMonitor.expired() || !capturedPointer.expired() || g_pSessionLockManager->isSessionLocked() ||
        PROTO::inputCapture->isCaptured() || g_pInputManager->isLocked() ||
        g_pInputManager->hasHeldButtons() || g_pUnifiedWorkspaceSwipe->isGestureInProgress())
        return 0;

    const auto monitor = Desktop::focusState()->monitor();
    if (!monitor || !monitor->m_enabled || !monitor->m_activeWorkspace || monitor->m_activeSpecialWorkspace)
        return 0;

    originMonitor = monitor;
    for (const auto& keyboard : g_pInputManager->m_keyboards) {
        if (keyboard->getPressed(KEY_TAB) || altKeyHeld(keyboard))
            keyboards.push_back(keyboard->m_events.destroy.listen([] { finish(); }));
    }
    return 0;
}

bool handleMotion(const IPointer::SMotionEvent& event) {
    const auto monitor = originMonitor.lock();
    const auto pointer = capturedPointer.lock();
    if (!monitor || !pointer || pointer != event.device)
        return false;
    if ((session && !ownsSwipe()) || !monitor->m_activeWorkspace || PROTO::inputCapture->isCaptured()) {
        finish();
        return false;
    }

    static const CConfigValue<Config::BOOL> noAccel{"input:force_no_accel"};
    double delta = *noAccel ? event.unaccel.x : event.delta.x;
    if (event.device && event.device->m_isTouchpad && event.device->m_flipX)
        delta = -delta;
    // Drag the current workspace left to reveal the next one on its right.
    delta = -delta;
    const auto limit = static_cast<double>(swipeDistance);
    // Bound the work one input event can do, even with an unusually large delta.
    const auto maxMotion = limit * (lastWorkspace - firstWorkspace + 1);
    delta = std::clamp(delta, -maxMotion, maxMotion);

    while (delta != 0) {
        const auto active = monitor->m_activeWorkspace;
        const auto workspaceID = active->numberedID();
        const auto minimum = workspaceID == firstWorkspace ? 0.0 : -limit;
        const auto maximum = workspaceID == lastWorkspace ? 0.0 : limit;
        const auto nextDisplacement = std::clamp(displacement + delta, minimum, maximum);
        if (nextDisplacement == displacement)
            break;

        if (!session) {
            if (!g_pUnifiedWorkspaceSwipe->begin(monitor)) {
                finish();
                return false;
            }
            session = g_pUnifiedWorkspaceSwipe->sessionID();
        }

        const auto swipeSession = session;
        delta -= nextDisplacement - displacement;
        displacement = nextDisplacement;
        const bool fullPage = std::abs(displacement) == limit;
        {
            const MouseSwipeOptions options(fullPage);
            if (fullPage)
                committingMonitor = monitor;
            g_pUnifiedWorkspaceSwipe->update(displacement);
            committingMonitor.reset();
        }

        if (!ownsSwipe()) {
            // A focus callback may have ended our chord while Hyprland was
            // handing off between pages. Clean up any rearmed native session.
            if (g_pUnifiedWorkspaceSwipe->sessionID() == swipeSession)
                g_pUnifiedWorkspaceSwipe->cancel();
            finish();
            break;
        }
        if (!fullPage)
            break;

        // The native swipe has begun a new segment under the same session ID.
        // Apply any remaining motion against that workspace's own boundaries.
        displacement = 0;
        if (monitor->m_activeWorkspace == active)
            break;
    }
    return true;
}

bool handleButton(const IPointer::SButtonEvent& event, const SP<IPointer>& pointer) {
    if (event.button == BTN_LEFT && pointer && capturedPointer == pointer) {
        // Consume the matching release even if the chord ended first.
        if (event.state == WL_POINTER_BUTTON_STATE_RELEASED) {
            capturedPointer.reset();
            pointerDestroyed.reset();
            finishDrag(originMonitor.lock(), true);
        }
        return true;
    }

    if (event.button != BTN_LEFT || event.state != WL_POINTER_BUTTON_STATE_PRESSED ||
        !pointer || originMonitor.expired() || !capturedPointer.expired() ||
        PROTO::inputCapture->isCaptured() || g_pInputManager->hasHeldButtons() ||
        g_pInputManager->isLocked() || g_pSessionLockManager->isSessionLocked() ||
        g_pUnifiedWorkspaceSwipe->isGestureInProgress()) {
        finish();
        return false;
    }

    capturedPointer = pointer;
    pointerDestroyed = pointer->m_events.destroy.listen([] {
        capturedPointer.reset();
        pointerDestroyed.reset();
        finish();
    });
    return true;
}

// Capture the press before Hyprland dispatches clicks or Super+left window
// drags. The input entry point also identifies which pointer owns the release.
void onMouseButton(CInputManager* input, IPointer::SButtonEvent event, SP<IPointer> pointer) {
    if (!handleButton(event, pointer)) {
        using Original = void (*)(CInputManager*, IPointer::SButtonEvent, SP<IPointer>);
        reinterpret_cast<Original>(buttonHook->m_original)(input, event, std::move(pointer));
    }
}

// The mouse.move event exposes a rounded cursor position after Hyprland has
// delivered relative motion. Intercept the relative event at its entry point
// so the swipe keeps working at screen edges without moving the seat cursor.
void onMouseMoved(CInputManager* input, IPointer::SMotionEvent event) {
    if (!handleMotion(event)) {
        using Original = void (*)(CInputManager*, IPointer::SMotionEvent);
        reinterpret_cast<Original>(motionHook->m_original)(input, std::move(event));
    }
}
}

APICALL EXPORT std::string PLUGIN_API_VERSION() { return HYPRLAND_API_VERSION; }

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle) {
    if (std::string(__hyprland_api_get_hash()) != __hyprland_api_get_client_hash())
        throw std::runtime_error("Rebuild Nova workspace swipe for this Hyprland version");

    const auto motionFunctions = HyprlandAPI::findFunctionsByName(handle, "_ZN13CInputManager12onMouseMovedEN8IPointer12SMotionEventE");
    const auto buttonFunctions = HyprlandAPI::findFunctionsByName(handle, "_ZN13CInputManager13onMouseButtonEN8IPointer12SButtonEventEN9Hyprutils6Memory14CSharedPointerIS0_EE");
    if (motionFunctions.size() != 1 || buttonFunctions.size() != 1)
        throw std::runtime_error("Nova workspace swipe could not find Hyprland's pointer handlers");

    motionHook = HyprlandAPI::createFunctionHook(handle, motionFunctions.front().address, reinterpret_cast<void*>(onMouseMoved));
    buttonHook = HyprlandAPI::createFunctionHook(handle, buttonFunctions.front().address, reinterpret_cast<void*>(onMouseButton));
    if (!motionHook || !buttonHook || !motionHook->hook() || !buttonHook->hook() ||
        !HyprlandAPI::addLuaFunction(handle, "nova_workspace_swipe", "begin", begin))
        throw std::runtime_error("Nova workspace swipe could not register with Hyprland");

    auto& events = Event::bus()->m_events;
    key = events.input.keyboard.key.listen([](IKeyboard::SKeyEvent event, Event::SCallbackInfo&) {
        if (originMonitor.expired())
            return;
        if (event.state == WL_KEYBOARD_KEY_STATE_RELEASED) {
            // Hyprland updates the physical key state before the key event
            // and the XKB modifier mask afterwards.
            if (event.keycode == KEY_TAB || (isAltKey(event.keycode) &&
                !std::ranges::any_of(g_pInputManager->m_keyboards, altKeyHeld)))
                finish(true);
        } else if (event.keycode != KEY_TAB && !isAltKey(event.keycode)) {
            finish();
        }
    });

    // Leave existing input gestures and bindings free to handle their events.
    const auto cancel = [] { finish(); };
    pointerMove = events.input.mouse.move.listen([](Vector2D position, Event::SCallbackInfo& info) {
        // Native workspace commits refocus the pointer, which may be on a
        // different output from the keyboard-focused monitor that began the swipe.
        if (const auto monitor = committingMonitor.lock(); monitor && !monitor->logicalBox().containsPoint(position))
            info.cancelled = true;
    });
    axis = events.input.mouse.axis.listen(cancel);
    touch = events.input.touch.down.listen(cancel);
    tablet = events.input.tablet.proximity.listen(cancel);
    swipe = events.gesture.swipe.begin.listen(cancel);
    pinch = events.gesture.pinch.begin.listen(cancel);
    lock = g_pSessionLockManager->m_events.lock.listen(cancel);
    reload = events.config.preReload.listen(cancel);
    focus = events.monitor.focused.listen(cancel);
    workspace = events.workspace.active.listen([](const PHLWORKSPACE& active) {
        if (const auto monitor = originMonitor.lock(); monitor && committingMonitor != monitor && monitor->m_activeWorkspace == active)
            finish();
    });
    special = events.workspace.specialActive.listen([](const PHLWORKSPACE&, const PHLMONITOR& monitor) {
        if (originMonitor == monitor)
            finish();
    });
    layout = events.monitor.layoutChanged.listen(cancel);
    return {"nova-workspace-swipe", "Interactive mouse-driven workspace switching", "Nova", "1.4.0"};
}

APICALL EXPORT void PLUGIN_EXIT() {
    finish();
    key.reset();
    pointerMove.reset();
    pointerDestroyed.reset();
    capturedPointer.reset();
    axis.reset();
    touch.reset();
    tablet.reset();
    swipe.reset();
    pinch.reset();
    lock.reset();
    reload.reset();
    focus.reset();
    workspace.reset();
    special.reset();
    layout.reset();
}
