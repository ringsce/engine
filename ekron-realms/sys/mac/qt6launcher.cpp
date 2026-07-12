// Native Qt6 renderer-picker window for the macOS launcher.
//
// Deliberately bypasses Lazarus's LCL/Qt6 widgetset entirely - this is a
// minimal, self-contained bridge straight against Qt6Widgets/Qt6Gui/Qt6Core
// (built via build_qt6launcher_mac_aarch64.sh), exposing a single flat C
// entry point that engine/launcher.pas loads dynamically at runtime
// (dynlibs.LoadLibrary, mirroring how sys/mac/vid_macos.pas loads the
// ref_*.dylib renderer plugins). No MOC step is needed: the click handlers
// are plain lambdas connected via the modern functor-based QObject::connect
// overload, not custom QObject subclasses with declared slots.
//
// Returns the index of the clicked button (0=Software, 1=OpenGL 1,
// 2=OpenGL 2), or -1 if the window was closed/escaped without a choice.
#include <QApplication>
#include <QWidget>
#include <QPushButton>
#include <QVBoxLayout>
#include <QLabel>
#include <QString>

extern "C" int Qt6Launcher_Run(int argc, char **argv) {
    QApplication app(argc, argv);

    QWidget window;
    window.setWindowTitle("Select Renderer");
    window.setFixedSize(360, 360);

    QVBoxLayout *layout = new QVBoxLayout(&window);
    layout->setSpacing(16);
    layout->setContentsMargins(36, 28, 36, 28);

    int chosen = -1;

    static const struct { const char *label; const char *color; } choices[3] = {
        { "Software", "#be4646" },
        { "OpenGL 1", "#4678be" },
        { "OpenGL 2", "#46aa64" },
    };

    for (int i = 0; i < 3; ++i) {
        QPushButton *btn = new QPushButton(choices[i].label);
        btn->setMinimumHeight(70);
        btn->setStyleSheet(QString(
            "background-color: %1; color: white; font-size: 16px; "
            "font-weight: bold; border-radius: 6px;").arg(choices[i].color));
        layout->addWidget(btn);

        QObject::connect(btn, &QPushButton::clicked, [&chosen, &app, i]() {
            chosen = i;
            app.quit();
        });
    }

    QLabel *footer = new QLabel(
        "Click a renderer to launch.\nClose this window to use the existing default.");
    footer->setAlignment(Qt::AlignCenter);
    footer->setWordWrap(true);
    footer->setStyleSheet("color: #888;");
    layout->addWidget(footer);

    window.show();
    app.exec();

    return chosen;
}
