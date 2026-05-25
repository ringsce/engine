//
// Created by Pedro Dias Vicente on 20/10/2025.
//

// ============================================================================
// SDLWidget.h - Enhanced with Anbernic support + Dear ImGui overlay
// ============================================================================

#ifndef SDLWIDGET_H
#define SDLWIDGET_H

#include <QWidget>
#include <QTimer>
#include <SDL.h>
#include "ANBERNIC_CONFIG.h"

#ifdef USE_IMGUI
#include "ImGuiLayer.h"          // provided by the `imgui` target's include dir
#endif

class SDLWidget : public QWidget {
    Q_OBJECT

public:
    explicit SDLWidget(QWidget *parent = nullptr);
    ~SDLWidget() override;

    SDL_Renderer* getRenderer() { return renderer; }
    SDL_Window* getWindow() { return sdlWindow; }
    bool isRunningOnAnbernic() const { return anbernicDevice != AnbernicDevice::Unknown; }
    AnbernicDevice getAnbernicDevice() const { return anbernicDevice; }

protected:
    void showEvent(QShowEvent *event) override;
    void resizeEvent(QResizeEvent *event) override;
    QPaintEngine* paintEngine() const override { return nullptr; }

#ifdef USE_IMGUI
    // Qt owns the event loop, so mouse input is forwarded into ImGui here.
    // (Controller input reaches ImGui through the SDL poll loop instead.)
    void mouseMoveEvent(QMouseEvent *event) override;
    void mousePressEvent(QMouseEvent *event) override;
    void mouseReleaseEvent(QMouseEvent *event) override;
    void wheelEvent(QWheelEvent *event) override;
    void keyPressEvent(QKeyEvent *event) override;
#endif

private slots:
    void updateSDL();

private:
    void initializeSDL();
    void cleanupSDL();
    void renderSDL();
    void setupAnbernicControls();
    void handleAnbernicInput();

    SDL_Window *sdlWindow = nullptr;
    SDL_Renderer *renderer = nullptr;
    QTimer *updateTimer = nullptr;
    bool initialized = false;

    // Anbernic specific
    AnbernicDevice anbernicDevice = AnbernicDevice::Unknown;
    AnbernicDeviceInfo deviceInfo;
    SDL_GameController *gameController = nullptr;

#ifdef USE_IMGUI
    ImGuiLayer imguiLayer;   // debug overlay; torn down explicitly in cleanupSDL()
#endif
};

#endif // SDLWIDGET_H