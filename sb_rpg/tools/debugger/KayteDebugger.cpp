#include "KayteDebugger.h"
#include "KayteEditor.h"
#include "KayteSyntaxHighlighter.h"

#include <QApplication>
#include <QFileInfo>
#include <QStandardPaths>
#include <QMenuBar>
#include <QToolBar>
#include <QDockWidget>
#include <QSplitter>
#include <QFileDialog>
#include <QFile>
#include <QTextStream>
#include <QTableWidget>
#include <QListWidget>
#include <QLabel>
#include <QPushButton>
#include <QJSEngine>
#include <QJSValueIterator>
#include <QThread>
#include <QStatusBar>
#include <QHeaderView>
#include <QTextBlock>
#include <QTextCursor>

// ── UI Setup ────────────────────────────────────────────────────────────────

KayteDebugger::KayteDebugger(QWidget *parent) : QMainWindow(parent)
{
    setWindowTitle("Kayte Debugger");
    resize(1300, 800);
    setupUI();
    setupMenuBar();
    setupToolBar();
}

KayteDebugger::~KayteDebugger()
{
    stopScript();
}

void KayteDebugger::setupUI()
{
    // Central: editor
    editor = new KayteEditor(this);
    highlighter = new KayteSyntaxHighlighter(editor->document());
    connect(editor, &KayteEditor::breakpointToggled,
            this,   &KayteDebugger::toggleBreakpoint);

    // Console output dock
    consoleOut = new QPlainTextEdit;
    consoleOut->setReadOnly(true);
    consoleOut->setMaximumBlockCount(2000);
    QFont cf("Cascadia Code", 10); cf.setFixedPitch(true);
    consoleOut->setFont(cf);
    consoleOut->setStyleSheet("background:#0C0C0C; color:#CCCCCC;");

    auto *consoleDock = new QDockWidget("Console", this);
    consoleDock->setWidget(consoleOut);
    addDockWidget(Qt::BottomDockWidgetArea, consoleDock);

    // Variables watch dock
    watchTable = new QTableWidget(0, 2);
    watchTable->setHorizontalHeaderLabels({"Name", "Value"});
    watchTable->horizontalHeader()->setStretchLastSection(true);
    watchTable->setStyleSheet("background:#252526; color:#D4D4D4;");

    auto *watchDock = new QDockWidget("Variables", this);
    watchDock->setWidget(watchTable);
    addDockWidget(Qt::RightDockWidgetArea, watchDock);

    // Call stack dock
    callStackList = new QListWidget;
    callStackList->setStyleSheet("background:#252526; color:#D4D4D4;");

    auto *stackDock = new QDockWidget("Call Stack", this);
    stackDock->setWidget(callStackList);
    addDockWidget(Qt::RightDockWidgetArea, stackDock);

    setCentralWidget(editor);

    // Status bar
    statusLabel = new QLabel("Ready");
    statusBar()->addWidget(statusLabel);
}

void KayteDebugger::setupMenuBar()
{
    auto *file = menuBar()->addMenu("&File");
    file->addAction("Open .kayte…", this, &KayteDebugger::openFile, QKeySequence::Open);
    file->addAction("Save",         this, &KayteDebugger::saveFile, QKeySequence::Save);
    file->addSeparator();
    file->addAction("Quit", qApp, &QApplication::quit);
}

void KayteDebugger::setupToolBar()
{
    auto *tb = addToolBar("Debug");
    tb->setMovable(false);

    runBtn      = new QPushButton("▶  Run");
    stopBtn     = new QPushButton("⏹  Stop");
    stepBtn     = new QPushButton("⤵  Step");
    continueBtn = new QPushButton("⏩  Continue");

    for (auto *b : {runBtn, stopBtn, stepBtn, continueBtn})
        tb->addWidget(b);

    stopBtn->setEnabled(false);
    stepBtn->setEnabled(false);
    continueBtn->setEnabled(false);

    connect(runBtn,      &QPushButton::clicked, this, &KayteDebugger::runScript);
    connect(stopBtn,     &QPushButton::clicked, this, &KayteDebugger::stopScript);
    connect(stepBtn,     &QPushButton::clicked, this, &KayteDebugger::stepOver);
    connect(continueBtn, &QPushButton::clicked, this, &KayteDebugger::continueExecution);
}

// ── File I/O ────────────────────────────────────────────────────────────────

void KayteDebugger::loadFile(const QString &path)
{
    if (path.isEmpty()) return;

    QFile f(path);
    if (!f.open(QIODevice::ReadOnly | QIODevice::Text)) {
        statusLabel->setText("Error: cannot read " + path);
        return;
    }

    currentFile = path;
    editor->setPlainText(QTextStream(&f).readAll());
    setWindowTitle(QString("Kayte Debugger — %1").arg(QFileInfo(path).fileName()));
    consoleOut->clear();
    statusLabel->setText("Loaded: " + path);
}

void KayteDebugger::openFile()
{
    const QString startDir = !currentFile.isEmpty()
        ? QFileInfo(currentFile).absolutePath()
        : QStandardPaths::writableLocation(QStandardPaths::HomeLocation);

    // Ensure our window is in front before the sheet attaches — without this,
    // the native macOS dialog can silently fail to appear on Apple Silicon.
    raise();
    activateWindow();
    QApplication::processEvents();

    const QString path = QFileDialog::getOpenFileName(
        this,
        tr("Open Kayte Script"),
        startDir,
        tr("Kayte Scripts (*.kayte);;All Files (*)"));

    loadFile(path);
}

void KayteDebugger::saveFile()
{
    if (currentFile.isEmpty()) {
        const QString startPath =
            QStandardPaths::writableLocation(QStandardPaths::HomeLocation)
            + "/untitled.kayte";

        raise();
        activateWindow();
        QApplication::processEvents();

        currentFile = QFileDialog::getSaveFileName(
            this,
            tr("Save Kayte Script"),
            startPath,
            tr("Kayte Scripts (*.kayte);;All Files (*)"));
    }

    if (currentFile.isEmpty()) return;

    if (!currentFile.endsWith(".kayte", Qt::CaseInsensitive))
        currentFile += ".kayte";

    QFile f(currentFile);
    if (!f.open(QIODevice::WriteOnly | QIODevice::Text)) {
        statusLabel->setText("Error: cannot write " + currentFile);
        return;
    }

    QTextStream(&f) << editor->toPlainText();
    setWindowTitle(QString("Kayte Debugger — %1").arg(QFileInfo(currentFile).fileName()));
    statusLabel->setText("Saved: " + currentFile);
}

// ── Breakpoints ──────────────────────────────────────────────────────────────

void KayteDebugger::toggleBreakpoint(int line)
{
    if (breakpoints.contains(line)) breakpoints.remove(line);
    else                             breakpoints.insert(line);
    editor->setBreakpoints(breakpoints);
}

bool KayteDebugger::isBreakpointLine(int line) const
{
    return breakpoints.contains(line);
}

// ── Script Instrumentation ───────────────────────────────────────────────────

QString KayteDebugger::instrumentScript(const QString &source)
{
    QStringList lines   = source.split('\n');
    QStringList result;

    for (int i = 0; i < lines.size(); i++) {
        const QString trimmed = lines[i].trimmed();
        // Skip blank lines, pure comments, and directives
        bool isComment   = trimmed.startsWith("//") || trimmed.startsWith("/*")
                           || trimmed.startsWith("*") || trimmed.startsWith("#!");
        bool isDirective = trimmed.startsWith("#") || trimmed.startsWith("@");
        bool isEmpty     = trimmed.isEmpty();

        if (!isEmpty && !isComment && !isDirective)
            result << QString("__kdbg__(%1);").arg(i + 1) + lines[i];
        else
            result << lines[i];
    }
    return result.join('\n');
}

// ── Run / Stop ───────────────────────────────────────────────────────────────

void KayteDebugger::runScript()
{
    if (scriptThread && scriptThread->isRunning()) return;

    stopRequested = false;
    stepping      = false;
    consoleOut->clear();
    watchTable->setRowCount(0);
    callStackList->clear();
    clearHighlight();
    pauseSemaphore.acquire(pauseSemaphore.available()); // drain

    runBtn->setEnabled(false);
    stopBtn->setEnabled(true);
    stepBtn->setEnabled(true);
    continueBtn->setEnabled(true);
    statusLabel->setText("Running…");

    const QString source = instrumentScript(editor->toPlainText());

    scriptThread = QThread::create([this, source]() {
        QJSEngine engine;
        engine.installExtensions(QJSEngine::ConsoleExtension);

        // Inject __kdbg__ probe
        QObject *ctx = this;
        engine.globalObject().setProperty("__kdbg__",
            engine.newQObject(new QObject)  // placeholder — see below
        );

        // Use a lambda-based callable via evaluate + a native Qt function
        // We expose a QObject method instead:
        struct Probe : QObject {
            KayteDebugger *dbg;
            QJSEngine     *eng;
            Q_INVOKABLE void call(int line) {
                if (dbg->stopRequested) return;
                if (dbg->stepping || dbg->isBreakpointLine(line)) {
                    // Tell UI thread
                    QMetaObject::invokeMethod(dbg,
                        "onBreakpointHit",
                        Qt::BlockingQueuedConnection,   // ← pauses this thread
                        Q_ARG(int, line),
                        Q_ARG(QString, QString("line %1").arg(line)));
                }
            }
        };

        auto *probe = new Probe;
        probe->dbg  = this;
        probe->eng  = &engine;
        engine.globalObject().setProperty("__kdbg__",
            engine.newQObject(probe)
        );

        // Override console.log to pipe into our console widget
        engine.evaluate(R"(
            var __origLog = console.log;
            console.log = function() {
                __origLog.apply(console, arguments);
            };
        )");

        QJSValue result = engine.evaluate(source,
                                          currentFile.isEmpty() ? "script.kayte" : currentFile);

        if (result.isError()) {
            int    line = result.property("lineNumber").toInt();
            QString msg = result.toString();
            QMetaObject::invokeMethod(this, "onScriptError",
                Qt::QueuedConnection,
                Q_ARG(QString, msg), Q_ARG(int, line));
        }

        QMetaObject::invokeMethod(this, "executionFinished", Qt::QueuedConnection);
    });

    connect(this, &KayteDebugger::executionFinished, this, [this]() {
        statusLabel->setText("Finished.");
        runBtn->setEnabled(true);
        stopBtn->setEnabled(false);
        stepBtn->setEnabled(false);
        continueBtn->setEnabled(false);
        clearHighlight();
    });

    scriptThread->start();
}

void KayteDebugger::stopScript()
{
    stopRequested = true;
    pauseSemaphore.release(1); // unblock if paused
    if (scriptThread) {
        scriptThread->wait(2000);
        scriptThread = nullptr;
    }
    statusLabel->setText("Stopped.");
    runBtn->setEnabled(true);
    stopBtn->setEnabled(false);
    stepBtn->setEnabled(false);
    continueBtn->setEnabled(false);
    clearHighlight();
}

// ── Step / Continue ──────────────────────────────────────────────────────────

void KayteDebugger::stepOver()
{
    stepping = true;
    pauseSemaphore.release(1);
}

void KayteDebugger::continueExecution()
{
    stepping = false;
    pauseSemaphore.release(1);
}

// ── Breakpoint Hit (called from script thread via BlockingQueuedConnection) ──

void KayteDebugger::onBreakpointHit(int line, const QString &)
{
    highlightCurrentLine(line);
    statusLabel->setText(QString("Paused at line %1").arg(line));

    callStackList->clear();
    callStackList->addItem(QString("→ line %1  [%2]")
        .arg(line)
        .arg(currentFile.isEmpty() ? "script.kayte"
                                   : QFileInfo(currentFile).fileName()));

    // Block here until Step or Continue is pressed
    pauseSemaphore.acquire();
}

void KayteDebugger::onScriptError(const QString &msg, int line)
{
    consoleOut->appendHtml(
        QString("<span style='color:#F44747'>Error (line %1): %2</span>")
            .arg(line).arg(msg.toHtmlEscaped()));
    highlightCurrentLine(line);
    statusLabel->setText(QString("Error at line %1").arg(line));
}

// ── Editor Helpers ───────────────────────────────────────────────────────────

void KayteDebugger::highlightCurrentLine(int line)
{
    QList<QTextEdit::ExtraSelection> selections;
    QTextEdit::ExtraSelection sel;
    sel.format.setBackground(QColor("#264F78")); // VS Code current-line blue
    sel.format.setProperty(QTextFormat::FullWidthSelection, true);
    sel.cursor = editor->textCursor();
    sel.cursor.movePosition(QTextCursor::Start);
    sel.cursor.movePosition(QTextCursor::Down,
                            QTextCursor::MoveAnchor, line - 1);
    editor->setTextCursor(sel.cursor);
    editor->ensureCursorVisible();
    selections.append(sel);
    editor->setExtraSelections(selections);
}

void KayteDebugger::clearHighlight()
{
    editor->setExtraSelections({});
}