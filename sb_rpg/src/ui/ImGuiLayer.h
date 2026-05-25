#pragma once
//
// ImGuiLayer.h - Dear ImGui integration for the Valkyrie Engine SDL surface.
//
// This is pure SDL + ImGui glue and contains NO Qt code, so it is compiled
// into the `imgui` static library (see CMakeLists.txt). SDLWidget (Qt) owns
// an ImGuiLayer instance and drives it from its render loop.
//
// The renderer backend is chosen at BUILD time by CMake, which defines one of:
//   IMGUI_RENDERER_OPENGL3 | IMGUI_RENDERER_SDLRENDERER2 | IMGUI_RENDERER_VULKAN
// (controlled with -DIMGUI_RENDERER=... - see CMakeLists.txt).
//
// Typical per-frame use inside SDLWidget:
//   imgui.beginFrame();        // start ImGui frame (+ built-in debug overlay)
//   // ... your own ImGui::Begin()/End() windows ...
//   // ... the game renders ...
//   imgui.endFrame();          // issues ImGui draw calls; do this BEFORE
//                              // SDL_GL_SwapWindow() / SDL_RenderPresent()
//

// Opaque SDL forward declarations - keeps SDL/ImGui headers out of this file.
struct SDL_Window;
struct SDL_Renderer;
union  SDL_Event;

class ImGuiLayer {
public:
    ImGuiLayer() = default;
    ~ImGuiLayer();

    ImGuiLayer(const ImGuiLayer&)            = delete;
    ImGuiLayer& operator=(const ImGuiLayer&) = delete;

    // Initialise ImGui against an existing SDL window.
    //   rendererContext depends on the renderer backend selected at build time:
    //     OpenGL3      -> the SDL_GLContext  (SDL_GLContext is a void*, pass it)
    //     SDLRenderer2 -> the SDL_Renderer*
    //     Vulkan       -> not wired here (see ImGuiLayer.cpp); init() returns
    //                     false so the rest of the engine keeps working.
    // Returns false if ImGui could not be initialised.
    bool init(SDL_Window* window, void* rendererContext);

    // Tears down ImGui. Safe to call repeatedly. Also called by the destructor.
    void shutdown();

    // --- Input: pick ONE of the two paths below ---------------------------
    //
    // Path A - SDL owns input: if SDLWidget runs an SDL_PollEvent() loop, call
    // processEvent() for every event BEFORE the game consumes it.
    void processEvent(const SDL_Event& event);
    //
    // Path B - Qt owns input: if SDLWidget gets input through Qt event
    // overrides (mousePressEvent, etc.) instead of an SDL pump, forward those
    // with the inject* helpers. Coordinates are in SDL-window pixels.
    void injectMousePos(float x, float y);
    void injectMouseButton(int button, bool down);   // 0=Left 1=Right 2=Middle
    void injectMouseWheel(float dx, float dy);
    // (Keyboard/text injection for ImGui text fields is not wired here - the
    //  debug overlay is mouse-driven. Ask if you need ImGui keyboard input.)

    // Per-frame. See the header comment for ordering.
    void beginFrame();
    void endFrame();

    bool isInitialized() const { return m_initialized; }

    // True while ImGui is using the input - the game should then ignore it so
    // a click on a debug window does not also move the player.
    bool wantCaptureMouse()    const;
    bool wantCaptureKeyboard() const;

    // Built-in debug overlay (FPS + display info + ImGui-demo toggle).
    void setOverlayVisible(bool v) { m_showOverlay = v; }
    void toggleOverlay()           { m_showOverlay = !m_showOverlay; }
    bool overlayVisible() const    { return m_showOverlay; }

private:
    void drawDebugOverlay();

    SDL_Window* m_window          = nullptr;
    void*       m_rendererContext = nullptr;
    bool        m_initialized     = false;
    bool        m_showOverlay     = true;
    bool        m_showDemoWindow  = false;
};
