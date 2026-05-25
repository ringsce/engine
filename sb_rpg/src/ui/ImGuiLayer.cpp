//
// ImGuiLayer.cpp - Dear ImGui integration for the Valkyrie Engine.
//
// The SDL platform backend (SDL2 vs SDL3) follows the USE_SDL3 define set by
// CMake. The renderer backend follows the IMGUI_RENDERER_* define set by
// CMake from -DIMGUI_RENDERER. See ImGuiLayer.h.
//

#include "ImGuiLayer.h"

#include "imgui.h"

// --- SDL platform backend -------------------------------------------------
// USE_SDL3 is defined by CMake (add_definitions(-DUSE_SDL3)) when SDL3 is used.
#ifdef USE_SDL3
    #include <SDL3/SDL.h>
    #include "imgui_impl_sdl3.h"
    // Alias so the rest of this file is written once for both SDL versions.
    #define SDLBACKEND(fn) ImGui_ImplSDL3_##fn
#else
    #include <SDL.h>
    #include "imgui_impl_sdl2.h"
    #define SDLBACKEND(fn) ImGui_ImplSDL2_##fn
#endif

// --- Renderer backend -----------------------------------------------------
#if defined(IMGUI_RENDERER_OPENGL3)
    #include "imgui_impl_opengl3.h"
#elif defined(IMGUI_RENDERER_SDLRENDERER2)
    #include "imgui_impl_sdlrenderer2.h"
#elif defined(IMGUI_RENDERER_VULKAN)
    #include "imgui_impl_vulkan.h"
#else
    #error "No IMGUI_RENDERER_* backend defined. Configure with -DIMGUI_RENDERER=opengl3|sdlrenderer2|vulkan"
#endif

#include <cstdio>

// ==========================================================================

ImGuiLayer::~ImGuiLayer() {
    shutdown();
}

bool ImGuiLayer::init(SDL_Window* window, void* rendererContext) {
    if (m_initialized) return true;
    if (window == nullptr) {
        std::fprintf(stderr, "[ImGuiLayer] init failed: null SDL_Window\n");
        return false;
    }

    m_window          = window;
    m_rendererContext = rendererContext;

    IMGUI_CHECKVERSION();
    ImGui::CreateContext();

    ImGuiIO& io = ImGui::GetIO();
    io.ConfigFlags |= ImGuiConfigFlags_NavEnableKeyboard;
    io.ConfigFlags |= ImGuiConfigFlags_NavEnableGamepad;   // useful on Anbernic
    io.IniFilename  = nullptr;   // do not drop an imgui.ini next to the binary

    ImGui::StyleColorsDark();

#if defined(IMGUI_RENDERER_OPENGL3)
    // rendererContext is the SDL_GLContext (a void*).
    if (!SDLBACKEND(InitForOpenGL)(window, rendererContext)) {
        std::fprintf(stderr, "[ImGuiLayer] SDL OpenGL backend init failed\n");
        ImGui::DestroyContext();
        return false;
    }
    // nullptr -> the backend picks a sensible GLSL version (desktop GL or ES).
    if (!ImGui_ImplOpenGL3_Init(nullptr)) {
        std::fprintf(stderr, "[ImGuiLayer] OpenGL3 renderer init failed\n");
        SDLBACKEND(Shutdown)();
        ImGui::DestroyContext();
        return false;
    }

#elif defined(IMGUI_RENDERER_SDLRENDERER2)
    SDL_Renderer* renderer = static_cast<SDL_Renderer*>(rendererContext);
    if (renderer == nullptr) {
        std::fprintf(stderr, "[ImGuiLayer] init failed: null SDL_Renderer\n");
        ImGui::DestroyContext();
        return false;
    }
    if (!SDLBACKEND(InitForSDLRenderer)(window, renderer)) {
        std::fprintf(stderr, "[ImGuiLayer] SDL renderer backend init failed\n");
        ImGui::DestroyContext();
        return false;
    }
    if (!ImGui_ImplSDLRenderer2_Init(renderer)) {
        std::fprintf(stderr, "[ImGuiLayer] SDLRenderer2 init failed\n");
        SDLBACKEND(Shutdown)();
        ImGui::DestroyContext();
        return false;
    }

#elif defined(IMGUI_RENDERER_VULKAN)
    // The Vulkan backend needs an ImGui_ImplVulkan_InitInfo populated with the
    // engine's VkInstance / VkPhysicalDevice / VkDevice / VkQueue, a descriptor
    // pool and a render pass. Wire that to the Valkyrie Vulkan context here.
    // Until then ImGui is intentionally left inactive rather than crashing.
    (void)window;
    (void)rendererContext;
    std::fprintf(stderr,
        "[ImGuiLayer] Vulkan backend selected but not wired - "
        "ImGui disabled. See ImGuiLayer.cpp.\n");
    ImGui::DestroyContext();
    return false;
#endif

    m_initialized = true;
    return true;
}

void ImGuiLayer::shutdown() {
    if (!m_initialized) return;

#if defined(IMGUI_RENDERER_OPENGL3)
    ImGui_ImplOpenGL3_Shutdown();
#elif defined(IMGUI_RENDERER_SDLRENDERER2)
    ImGui_ImplSDLRenderer2_Shutdown();
#endif
    SDLBACKEND(Shutdown)();
    ImGui::DestroyContext();

    m_initialized     = false;
    m_window          = nullptr;
    m_rendererContext = nullptr;
}

void ImGuiLayer::processEvent(const SDL_Event& event) {
    if (!m_initialized) return;
    SDLBACKEND(ProcessEvent)(&event);
}

void ImGuiLayer::injectMousePos(float x, float y) {
    if (!m_initialized) return;
    ImGui::GetIO().AddMousePosEvent(x, y);
}

void ImGuiLayer::injectMouseButton(int button, bool down) {
    if (!m_initialized) return;
    ImGui::GetIO().AddMouseButtonEvent(button, down);
}

void ImGuiLayer::injectMouseWheel(float dx, float dy) {
    if (!m_initialized) return;
    ImGui::GetIO().AddMouseWheelEvent(dx, dy);
}

void ImGuiLayer::beginFrame() {
    if (!m_initialized) return;

#if defined(IMGUI_RENDERER_OPENGL3)
    ImGui_ImplOpenGL3_NewFrame();
#elif defined(IMGUI_RENDERER_SDLRENDERER2)
    ImGui_ImplSDLRenderer2_NewFrame();
#endif
    SDLBACKEND(NewFrame)();
    ImGui::NewFrame();

    if (m_showOverlay)    drawDebugOverlay();
    if (m_showDemoWindow) ImGui::ShowDemoWindow(&m_showDemoWindow);
}

void ImGuiLayer::endFrame() {
    if (!m_initialized) return;

    ImGui::Render();

#if defined(IMGUI_RENDERER_OPENGL3)
    ImGui_ImplOpenGL3_RenderDrawData(ImGui::GetDrawData());
#elif defined(IMGUI_RENDERER_SDLRENDERER2)
    ImGui_ImplSDLRenderer2_RenderDrawData(
        ImGui::GetDrawData(),
        static_cast<SDL_Renderer*>(m_rendererContext));
#endif
}

bool ImGuiLayer::wantCaptureMouse() const {
    return m_initialized && ImGui::GetIO().WantCaptureMouse;
}

bool ImGuiLayer::wantCaptureKeyboard() const {
    return m_initialized && ImGui::GetIO().WantCaptureKeyboard;
}

void ImGuiLayer::drawDebugOverlay() {
    const ImGuiIO& io = ImGui::GetIO();

    // Pin a small translucent panel to the top-right of the viewport.
    const float pad = 10.0f;
    const ImGuiViewport* vp = ImGui::GetMainViewport();
    const ImVec2 pos(vp->WorkPos.x + vp->WorkSize.x - pad,
                     vp->WorkPos.y + pad);
    ImGui::SetNextWindowPos(pos, ImGuiCond_Always, ImVec2(1.0f, 0.0f));
    ImGui::SetNextWindowBgAlpha(0.55f);

    const ImGuiWindowFlags flags =
        ImGuiWindowFlags_NoDecoration      | ImGuiWindowFlags_NoMove |
        ImGuiWindowFlags_NoSavedSettings   | ImGuiWindowFlags_AlwaysAutoResize |
        ImGuiWindowFlags_NoFocusOnAppearing | ImGuiWindowFlags_NoNav;

    if (ImGui::Begin("Valkyrie Debug", nullptr, flags)) {
        ImGui::TextUnformatted("Valkyrie Engine");
        ImGui::Separator();
        ImGui::Text("%.1f FPS  (%.2f ms/frame)",
                    io.Framerate,
                    io.Framerate > 0.0f ? 1000.0f / io.Framerate : 0.0f);
        ImGui::Text("Display: %.0f x %.0f", io.DisplaySize.x, io.DisplaySize.y);
        ImGui::Separator();
        ImGui::Checkbox("ImGui demo window", &m_showDemoWindow);
    }
    ImGui::End();
}
