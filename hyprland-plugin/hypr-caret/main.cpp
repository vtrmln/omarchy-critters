// hypr-caret: broadcasts where the text cursor (caret) is in the focused app.
//
// Apps that support text input (foot, GTK, Qt, browsers with IME support)
// tell the compositor where their caret is so input-method popups can be
// placed next to it. Hyprland keeps that rectangle to itself; this plugin
// posts it on the IPC event socket (socket2) whenever it changes:
//
//   caret>>x,y,w,h     caret rectangle, in the focused surface's own logical
//                      coordinates (add the window position for screen coords)
//   caret>>none        no focused text input reports a caret
//
// `hyprctl eval 'hl.plugin.caret.refresh()'` re-posts the current value.
//
// Only the position is shared, never any text.

#include <string>

#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/managers/input/InputManager.hpp>
// Hyprland 0.57 moved IPC events from the global event manager to socket2.
#if __has_include(<hyprland/src/ipc/s2/S2.hpp>)
#include <hyprland/src/ipc/s2/S2.hpp>
static void postCaret(const std::string& data) {
    IPC::Socket2::sock()->postEvent({.event = "caret", .data = data});
}
#else
#include <hyprland/src/managers/EventManager.hpp>
static void postCaret(const std::string& data) {
    g_pEventManager->postEvent(SHyprIPCEvent{.event = "caret", .data = data});
}
#endif
#include <hyprland/src/event/EventBus.hpp>

#include <cmath>
#include <format>
#include <stdexcept>

inline HANDLE PHANDLE = nullptr;

static CHyprSignalListener g_onFrame;
static std::string         g_last;

static void checkCaret() {
    std::string now = "none";

    if (auto* ti = g_pInputManager->m_relay.getFocusedTextInput(); ti && ti->isEnabled() && ti->hasCursorRectangle()) {
        const CBox box = ti->cursorBox();
        now            = std::format("{},{},{},{}", (int)std::round(box.x), (int)std::round(box.y), (int)std::round(box.w), (int)std::round(box.h));
    }

    if (now == g_last)
        return;

    g_last = now;
    postCaret(now);
}

APICALL EXPORT std::string PLUGIN_API_VERSION() {
    return HYPRLAND_API_VERSION;
}

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle) {
    PHANDLE = handle;

    // Built against a different Hyprland: refuse to load instead of crashing.
    if (std::string{__hyprland_api_get_hash()} != __hyprland_api_get_client_hash()) {
        HyprlandAPI::addNotification(PHANDLE, "[hypr-caret] Built for a different Hyprland version; rebuild it (make -C hyprland-plugin/hypr-caret).",
                                     CHyprColor{1.0, 0.2, 0.2, 1.0}, 8000);
        throw std::runtime_error("[hypr-caret] version mismatch");
    }

    // A caret move redraws the app, so checking once per rendered frame catches
    // every move without any polling.
    g_onFrame = Event::bus()->m_events.render.pre.listen([](PHLMONITOR) { checkCaret(); });

    // hl.plugin.caret.refresh() re-posts the current caret, for listeners that
    // just started.
    HyprlandAPI::addLuaFunction(PHANDLE, "caret", "refresh", [](lua_State*) -> int {
        g_last.clear();
        checkCaret();
        return 0;
    });

    return {"hypr-caret", "Posts the focused text cursor position as a 'caret' IPC event", "vtrmln", "1.0"};
}

APICALL EXPORT void PLUGIN_EXIT() {
    g_onFrame.reset();
}
