#pragma once

#include <QMainWindow>
#include <QSemaphore>
#include <QSet>

class QPlainTextEdit;
class QTableWidget;
class QListWidget;
class QLabel;
class QPushButton;
class KayteSyntaxHighlighter;
class KayteEditor;

class KayteDebugger : public QMainWindow
{
    Q_OBJECT

public:
    explicit KayteDebugger(QWidget *parent = nullptr);
    ~KayteDebugger();

    signals:
        void executionFinished();

public slots:
    // Load a file directly from path — used by main.cpp (argv) and drag-drop.
    // Does NOT show a dialog. Safe to call via QMetaObject::invokeMethod.
    void loadFile(const QString &path);

private slots:
    void openFile();        // shows native file dialog, then calls loadFile()
    void saveFile();
    void runScript();
    void stopScript();
    void stepOver();
    void continueExecution();
    void onBreakpointHit(int line, const QString &scope);
    void onScriptError(const QString &msg, int line);
    void toggleBreakpoint(int line);

private:
    void setupUI();
    void setupMenuBar();
    void setupToolBar();
    QString instrumentScript(const QString &source);
    void highlightCurrentLine(int line);
    void clearHighlight();
    bool isBreakpointLine(int line) const;

    // Widgets
    KayteEditor      *editor       = nullptr;
    QPlainTextEdit   *consoleOut   = nullptr;
    QTableWidget     *watchTable   = nullptr;
    QListWidget      *callStackList = nullptr;
    QLabel           *statusLabel  = nullptr;
    QPushButton      *runBtn, *stopBtn, *stepBtn, *continueBtn;

    // Syntax highlighter
    KayteSyntaxHighlighter *highlighter = nullptr;

    // Debugger state
    QSet<int>   breakpoints;
    QSemaphore  pauseSemaphore;
    QThread    *scriptThread  = nullptr;
    bool        stepping      = false;
    bool        stopRequested = false;
    QString     currentFile;
};