#include <QApplication>
#include "KayteDebugger.h"

int main(int argc, char *argv[])
{
    QApplication app(argc, argv);
    app.setStyle("Fusion");

    KayteDebugger w;
    w.show();

    // If a .kayte file was passed as argument, load it directly (no dialog).
    // Otherwise do nothing — user opens via File > Open.
    if (argc > 1) {
        const QString path = QString::fromLocal8Bit(argv[1]);
        QMetaObject::invokeMethod(&w, "loadFile",
            Qt::QueuedConnection,           // after event loop starts
            Q_ARG(QString, path));
    }

    return app.exec();
}