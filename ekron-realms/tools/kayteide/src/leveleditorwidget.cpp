#include "leveleditorwidget.h"
#include "levelviewport3d.h"
#include "levelviewport2d.h"
#include "levelmapio.h"
#include "ddsinfo.h"
#include "kaytesyntaxhighlighter.h"
#include "cppsyntaxhighlighter.h"
#include "pascalsyntaxhighlighter.h"

#include <QVBoxLayout>
#include <QHBoxLayout>
#include <QFormLayout>
#include <QSplitter>
#include <QToolBar>
#include <QAction>
#include <QTabWidget>
#include <QGroupBox>
#include <QListWidget>
#include <QTableWidget>
#include <QHeaderView>
#include <QLineEdit>
#include <QDoubleSpinBox>
#include <QComboBox>
#include <QPlainTextEdit>
#include <QPushButton>
#include <QLabel>
#include <QFileDialog>
#include <QMessageBox>
#include <QFileInfo>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QImage>
#include <QPixmap>
#include <QIcon>
#include <algorithm>

namespace {
QIcon ddsThumbnailIcon(const QString &path)
{
    QFile f(path);
    if (f.open(QIODevice::ReadOnly)) {
        const QByteArray raw = f.readAll();
        DdsInfo info = parseDdsHeader(raw);
        QImage img = decodeDdsPreview(raw, info);
        if (!img.isNull())
            return QIcon(QPixmap::fromImage(img).scaled(64, 64, Qt::KeepAspectRatio, Qt::SmoothTransformation));
    }
    // Generic placeholder for anything not decodable (BC2/4/5/6/7, uncompressed,
    // unreadable) - matches the 3D viewport's missing-texture checkerboard so the
    // browser and the viewport agree on what "no preview" looks like.
    QImage ph(64, 64, QImage::Format_RGBA8888);
    for (int y = 0; y < 64; ++y)
        for (int x = 0; x < 64; ++x)
            ph.setPixel(x, y, ((x / 8) + (y / 8)) % 2 == 0 ? qRgba(255, 0, 255, 255) : qRgba(0, 0, 0, 255));
    return QIcon(QPixmap::fromImage(ph));
}
}

LevelEditorWidget::LevelEditorWidget(QWidget *parent)
    : QWidget(parent)
{
    buildUi();
    selectObject(-1);
}

void LevelEditorWidget::buildUi()
{
    auto *mainLayout = new QVBoxLayout(this);
    mainLayout->setContentsMargins(0, 0, 0, 0);
    mainLayout->setSpacing(0);

    auto *toolbar = new QToolBar(tr("Level Editor"), this);
    QAction *newAct    = toolbar->addAction(tr("New"));
    QAction *openAct   = toolbar->addAction(tr("Open…"));
    QAction *saveAct   = toolbar->addAction(tr("Save"));
    QAction *saveAsAct = toolbar->addAction(tr("Save As…"));
    toolbar->addSeparator();
    QAction *addBoxAct = toolbar->addAction(tr("Add Box"));
    QAction *delAct    = toolbar->addAction(tr("Delete"));
    toolbar->addSeparator();
    QAction *texFolderAct = toolbar->addAction(tr("Texture Folder…"));
    toolbar->addSeparator();
    QAction *compileAct = toolbar->addAction(tr("Compile Level"));
    compileAct->setToolTip(tr("Save, then compile this level's .map into a .bsp via qbsp"));

    connect(newAct,      &QAction::triggered, this, &LevelEditorWidget::onNewLevel);
    connect(openAct,     &QAction::triggered, this, &LevelEditorWidget::onOpenLevel);
    connect(saveAct,     &QAction::triggered, this, &LevelEditorWidget::onSaveLevel);
    connect(saveAsAct,   &QAction::triggered, this, &LevelEditorWidget::onSaveLevelAs);
    connect(addBoxAct,   &QAction::triggered, this, &LevelEditorWidget::onAddBox);
    connect(delAct,      &QAction::triggered, this, &LevelEditorWidget::onDeleteSelected);
    connect(texFolderAct,&QAction::triggered, this, &LevelEditorWidget::onChooseTextureFolder);
    connect(compileAct,  &QAction::triggered, this, &LevelEditorWidget::onCompileLevel);

    mainLayout->addWidget(toolbar);

    auto *hSplitter = new QSplitter(Qt::Horizontal, this);

    auto *vSplitter = new QSplitter(Qt::Vertical, hSplitter);
    m_view3d = new LevelViewport3D(vSplitter);
    m_view2d = new LevelViewport2D(vSplitter);
    vSplitter->addWidget(m_view3d);
    vSplitter->addWidget(m_view2d);
    vSplitter->setStretchFactor(0, 3);
    vSplitter->setStretchFactor(1, 2);

    m_view3d->setObjects(&m_objects);
    m_view2d->setObjects(&m_objects);
    connect(m_view3d, &LevelViewport3D::objectClicked, this, &LevelEditorWidget::onViewportObjectClicked);
    connect(m_view2d, &LevelViewport2D::selectionRequested, this, &LevelEditorWidget::onViewportObjectClicked);
    connect(m_view2d, &LevelViewport2D::objectMoved, this, &LevelEditorWidget::onViewportObjectMoved);

    hSplitter->addWidget(vSplitter);

    auto *rightPanel = new QWidget(hSplitter);
    auto *rightLayout = new QVBoxLayout(rightPanel);
    rightLayout->setContentsMargins(4, 4, 4, 4);

    auto *outlinerBox = new QGroupBox(tr("Outliner"), rightPanel);
    auto *outlinerLayout = new QVBoxLayout(outlinerBox);
    m_outliner = new QListWidget(outlinerBox);
    connect(m_outliner, &QListWidget::currentRowChanged, this, [this](int) { onOutlinerSelectionChanged(); });
    outlinerLayout->addWidget(m_outliner);
    rightLayout->addWidget(outlinerBox, 1);

    auto *inspectorBox = new QGroupBox(tr("Inspector"), rightPanel);
    auto *inspectorLayout = new QVBoxLayout(inspectorBox);
    inspectorLayout->addWidget(buildInspector(inspectorBox));
    rightLayout->addWidget(inspectorBox, 2);

    auto *texBox = new QGroupBox(tr("Texture Browser"), rightPanel);
    auto *texLayout = new QVBoxLayout(texBox);
    m_textureBrowser = new QListWidget(texBox);
    m_textureBrowser->setViewMode(QListView::IconMode);
    m_textureBrowser->setIconSize(QSize(64, 64));
    m_textureBrowser->setResizeMode(QListView::Adjust);
    connect(m_textureBrowser, &QListWidget::currentItemChanged, this, &LevelEditorWidget::onTextureBrowserSelectionChanged);
    texLayout->addWidget(m_textureBrowser);
    rightLayout->addWidget(texBox, 2);

    hSplitter->addWidget(rightPanel);
    hSplitter->setStretchFactor(0, 3);
    hSplitter->setStretchFactor(1, 1);

    mainLayout->addWidget(hSplitter, 1);
}

QWidget *LevelEditorWidget::buildInspector(QWidget *parent)
{
    auto *tabs = new QTabWidget(parent);

    // ── Transform tab ──────────────────────────────────────────────────────
    auto *transformTab = new QWidget(tabs);
    auto *form = new QFormLayout(transformTab);

    m_nameEdit = new QLineEdit(transformTab);
    connect(m_nameEdit, &QLineEdit::editingFinished, this, &LevelEditorWidget::onInspectorFieldChanged);
    form->addRow(tr("Name"), m_nameEdit);

    auto *posRow = new QWidget(transformTab);
    auto *posLayout = new QHBoxLayout(posRow);
    posLayout->setContentsMargins(0, 0, 0, 0);
    const char *axisLabels[3] = { "X", "Y", "Z" };
    for (int i = 0; i < 3; ++i) {
        m_posSpin[i] = new QDoubleSpinBox(posRow);
        m_posSpin[i]->setRange(-1.0e6, 1.0e6);
        m_posSpin[i]->setPrefix(QString(axisLabels[i]) + QStringLiteral(": "));
        connect(m_posSpin[i], &QDoubleSpinBox::valueChanged, this, &LevelEditorWidget::onInspectorFieldChanged);
        posLayout->addWidget(m_posSpin[i]);
    }
    form->addRow(tr("Position"), posRow);

    auto *sizeRow = new QWidget(transformTab);
    auto *sizeLayout = new QHBoxLayout(sizeRow);
    sizeLayout->setContentsMargins(0, 0, 0, 0);
    for (int i = 0; i < 3; ++i) {
        m_sizeSpin[i] = new QDoubleSpinBox(sizeRow);
        m_sizeSpin[i]->setRange(4.0, 1.0e6); // no degenerate/zero-size boxes
        m_sizeSpin[i]->setPrefix(QString(axisLabels[i]) + QStringLiteral(": "));
        connect(m_sizeSpin[i], &QDoubleSpinBox::valueChanged, this, &LevelEditorWidget::onInspectorFieldChanged);
        sizeLayout->addWidget(m_sizeSpin[i]);
    }
    form->addRow(tr("Size"), sizeRow);

    m_faceTable = new QTableWidget(FaceCount, 2, transformTab);
    m_faceTable->setHorizontalHeaderLabels({ tr("Face"), tr("Texture") });
    m_faceTable->horizontalHeader()->setStretchLastSection(true);
    m_faceTable->verticalHeader()->setVisible(false);
    m_faceTable->setEditTriggers(QAbstractItemView::NoEditTriggers);
    m_faceTable->setSelectionBehavior(QAbstractItemView::SelectRows);
    for (int f = 0; f < FaceCount; ++f) {
        auto *faceItem = new QTableWidgetItem(QString::fromLatin1(levelFaceName(f)));
        faceItem->setFlags(faceItem->flags() & ~Qt::ItemIsEditable);
        m_faceTable->setItem(f, 0, faceItem);
        m_faceTable->setItem(f, 1, new QTableWidgetItem(tr("(none)")));
    }
    connect(m_faceTable, &QTableWidget::cellDoubleClicked, this, [this](int row, int) {
        onApplyTextureToFace(row);
    });
    form->addRow(tr("Faces (double-click a row to apply the\nselected texture browser entry)"), m_faceTable);

    auto *applyAllBtn = new QPushButton(tr("Apply Selected Texture to All Faces"), transformTab);
    connect(applyAllBtn, &QPushButton::clicked, this, &LevelEditorWidget::onApplyTextureToAllFaces);
    form->addRow(applyAllBtn);

    tabs->addTab(transformTab, tr("Transform"));

    // ── Script tab ──────────────────────────────────────────────────────────
    auto *scriptTab = new QWidget(tabs);
    auto *scriptLayout = new QVBoxLayout(scriptTab);

    auto *langRow = new QWidget(scriptTab);
    auto *langLayout = new QHBoxLayout(langRow);
    langLayout->setContentsMargins(0, 0, 0, 0);
    langLayout->addWidget(new QLabel(tr("Language:"), langRow));
    m_scriptLangCombo = new QComboBox(langRow);
    m_scriptLangCombo->addItems({ QStringLiteral("Kayte"), QStringLiteral("C"), QStringLiteral("C++"), QStringLiteral("Pascal") });
    connect(m_scriptLangCombo, &QComboBox::currentTextChanged, this, &LevelEditorWidget::onScriptLanguageChanged);
    langLayout->addWidget(m_scriptLangCombo);
    langLayout->addStretch();
    scriptLayout->addWidget(langRow);

    m_scriptEdit = new QPlainTextEdit(scriptTab);
    m_scriptEdit->setPlaceholderText(tr("Authoring-only script attached to the selected object.\n"
                                         "Not executed by KayteIDE or the engine (yet) - this is just\n"
                                         "a place to keep object logic alongside its geometry while\n"
                                         "designing the level."));
    connect(m_scriptEdit, &QPlainTextEdit::textChanged, this, &LevelEditorWidget::onScriptTextChanged);
    scriptLayout->addWidget(m_scriptEdit, 1);

    m_kayteHighlighter = new KayteSyntaxHighlighter(m_scriptEdit->document());
    m_cppHighlighter = new CppSyntaxHighlighter(m_scriptEdit->document());
    m_pascalHighlighter = new PascalSyntaxHighlighter(m_scriptEdit->document());
    m_kayteHighlighter->setDocument(nullptr);
    m_cppHighlighter->setDocument(nullptr);
    m_pascalHighlighter->setDocument(nullptr);
    m_activeScriptHighlighter = nullptr;

    tabs->addTab(scriptTab, tr("Script"));

    m_inspectorTabs = tabs;
    tabs->setEnabled(false); // re-enabled once something is selected, see refreshInspectorFromSelection()
    return tabs;
}

QString LevelEditorWidget::documentTitle() const
{
    QString base = m_filePath.isEmpty() ? tr("Untitled Level") : QFileInfo(m_filePath).fileName();
    return m_modified ? base + QStringLiteral("*") : base;
}

void LevelEditorWidget::markModified()
{
    m_modified = true;
    emit documentChanged();
}

QString LevelEditorWidget::uniqueObjectName(const QString &base) const
{
    QString candidate = base;
    int suffix = 1;
    while (std::any_of(m_objects.begin(), m_objects.end(),
                        [&](const LevelObject &o) { return o.name == candidate; })) {
        candidate = base + QStringLiteral("_%1").arg(suffix++);
    }
    return candidate;
}

void LevelEditorWidget::onNewLevel()
{
    if (m_modified) {
        auto reply = QMessageBox::question(this, tr("New Level"),
            tr("Discard unsaved changes to \"%1\"?").arg(documentTitle()),
            QMessageBox::Yes | QMessageBox::Cancel);
        if (reply != QMessageBox::Yes) return;
    }
    m_objects.clear();
    m_filePath.clear();
    m_modified = false;
    selectObject(-1);
    refreshOutliner();
    refreshViewports();
    emit documentChanged();
}

void LevelEditorWidget::onOpenLevel()
{
    const QString path = QFileDialog::getOpenFileName(this, tr("Open Level"), QString(),
        tr("Quake-style Map Files (*.map);;All Files (*)"));
    if (path.isEmpty()) return;

    QVector<LevelObject> loaded;
    QString error;
    if (!LevelMapIO::readMapFile(path, loaded, &error)) {
        QMessageBox::critical(this, tr("Open Level Failed"), error);
        return;
    }

    m_objects = loaded;
    m_filePath = path;
    m_modified = false;
    selectObject(-1);
    refreshOutliner();
    refreshViewports();
    emit documentChanged();
}

bool LevelEditorWidget::saveCurrent()
{
    if (m_filePath.isEmpty()) {
        onSaveLevelAs();
        return !m_filePath.isEmpty();
    }
    onSaveLevel();
    return true;
}

void LevelEditorWidget::onSaveLevel()
{
    if (m_filePath.isEmpty()) { onSaveLevelAs(); return; }
    QString error;
    if (!LevelMapIO::writeMapFile(m_filePath, m_objects, &error)) {
        QMessageBox::critical(this, tr("Save Level Failed"), error);
        return;
    }
    m_modified = false;
    emit documentChanged();
}

void LevelEditorWidget::onSaveLevelAs()
{
    QString path = QFileDialog::getSaveFileName(this, tr("Save Level As"), m_filePath,
        tr("Quake-style Map Files (*.map)"));
    if (path.isEmpty()) return;
    if (!path.endsWith(QStringLiteral(".map"), Qt::CaseInsensitive))
        path += QStringLiteral(".map");

    QString error;
    if (!LevelMapIO::writeMapFile(path, m_objects, &error)) {
        QMessageBox::critical(this, tr("Save Level Failed"), error);
        return;
    }
    m_filePath = path;
    m_modified = false;
    emit documentChanged();
}

void LevelEditorWidget::onCompileLevel()
{
    if (m_objects.isEmpty()) {
        QMessageBox::information(this, tr("Compile Level"), tr("Nothing to compile - add some geometry first."));
        return;
    }
    // Don't compile a stale .map.
    if (!saveCurrent())
        return; // user cancelled the Save As prompt

    emit compileRequested(m_filePath);
}

void LevelEditorWidget::onAddBox()
{
    LevelObject obj;
    obj.name = uniqueObjectName(QStringLiteral("box"));
    obj.position = QVector3D(float((m_objects.size() % 8) * 96), float((m_objects.size() / 8) * 96), 0.0f);
    m_objects.append(obj);
    markModified();
    refreshOutliner();
    refreshViewports();
    selectObject(m_objects.size() - 1);
}

void LevelEditorWidget::onDeleteSelected()
{
    if (m_selectedIndex < 0 || m_selectedIndex >= m_objects.size()) return;
    m_objects.remove(m_selectedIndex);
    markModified();
    selectObject(-1);
    refreshOutliner();
    refreshViewports();
}

void LevelEditorWidget::onChooseTextureFolder()
{
    const QString dir = QFileDialog::getExistingDirectory(this, tr("Choose Texture Folder"), m_textureFolder);
    if (dir.isEmpty()) return;
    scanTextureFolder(dir);
}

void LevelEditorWidget::scanTextureFolder(const QString &folder)
{
    m_textureFolder = folder;
    m_textureBrowser->clear();

    QDirIterator it(folder, { QStringLiteral("*.dds") }, QDir::Files, QDirIterator::Subdirectories);
    int count = 0;
    while (it.hasNext() && count < 5000) {
        const QString path = it.next();
        auto *item = new QListWidgetItem(ddsThumbnailIcon(path), QFileInfo(path).fileName());
        item->setData(Qt::UserRole, path);
        item->setToolTip(path);
        m_textureBrowser->addItem(item);
        ++count;
    }
}

void LevelEditorWidget::onOutlinerSelectionChanged()
{
    selectObject(m_outliner->currentRow(), /*fromOutliner=*/true);
}

void LevelEditorWidget::onViewportObjectClicked(int index)
{
    selectObject(index);
}

void LevelEditorWidget::onViewportObjectMoved(int index, const QVector3D &newPosition)
{
    if (index < 0 || index >= m_objects.size()) return;
    m_objects[index].position = newPosition;
    markModified();
    if (index == m_selectedIndex) {
        m_updatingInspector = true;
        m_posSpin[0]->setValue(newPosition.x());
        m_posSpin[1]->setValue(newPosition.y());
        m_posSpin[2]->setValue(newPosition.z());
        m_updatingInspector = false;
    }
    m_view3d->update();
    m_view2d->update();
}

void LevelEditorWidget::selectObject(int index, bool fromOutliner)
{
    if (index < 0 || index >= m_objects.size()) index = -1;
    m_selectedIndex = index;

    if (!fromOutliner) {
        m_outliner->blockSignals(true);
        m_outliner->setCurrentRow(index);
        m_outliner->blockSignals(false);
    }

    m_view3d->setSelectedIndex(index);
    m_view2d->setSelectedIndex(index);
    refreshInspectorFromSelection();
}

void LevelEditorWidget::refreshOutliner()
{
    m_outliner->blockSignals(true);
    m_outliner->clear();
    for (const LevelObject &obj : m_objects)
        m_outliner->addItem(obj.name);
    m_outliner->blockSignals(false);
}

void LevelEditorWidget::refreshViewports()
{
    m_view3d->update();
    m_view2d->update();
}

void LevelEditorWidget::refreshInspectorFromSelection()
{
    const bool hasSelection = (m_selectedIndex >= 0);
    if (m_inspectorTabs) m_inspectorTabs->setEnabled(hasSelection);

    if (!hasSelection) {
        m_updatingInspector = true;
        m_nameEdit->clear();
        for (int i = 0; i < 3; ++i) { m_posSpin[i]->setValue(0.0); m_sizeSpin[i]->setValue(64.0); }
        for (int f = 0; f < FaceCount; ++f) m_faceTable->item(f, 1)->setText(tr("(none)"));
        m_scriptEdit->clear();
        m_updatingInspector = false;
        return;
    }

    const LevelObject &obj = m_objects[m_selectedIndex];
    m_updatingInspector = true;
    m_nameEdit->setText(obj.name);
    m_posSpin[0]->setValue(obj.position.x());
    m_posSpin[1]->setValue(obj.position.y());
    m_posSpin[2]->setValue(obj.position.z());
    m_sizeSpin[0]->setValue(obj.size.x());
    m_sizeSpin[1]->setValue(obj.size.y());
    m_sizeSpin[2]->setValue(obj.size.z());
    for (int f = 0; f < FaceCount; ++f) {
        const QString &path = obj.faceTextures[f];
        m_faceTable->item(f, 1)->setText(path.isEmpty() ? tr("(none)") : QFileInfo(path).fileName());
    }
    m_scriptLangCombo->setCurrentText(obj.scriptLanguage);
    m_scriptEdit->setPlainText(obj.scriptCode);
    setScriptHighlighter(obj.scriptLanguage);
    m_updatingInspector = false;
}

void LevelEditorWidget::onInspectorFieldChanged()
{
    if (m_updatingInspector || m_selectedIndex < 0) return;
    LevelObject &obj = m_objects[m_selectedIndex];
    obj.name = m_nameEdit->text();
    obj.position = QVector3D(float(m_posSpin[0]->value()), float(m_posSpin[1]->value()), float(m_posSpin[2]->value()));
    obj.size = QVector3D(float(m_sizeSpin[0]->value()), float(m_sizeSpin[1]->value()), float(m_sizeSpin[2]->value()));
    markModified();
    refreshOutliner();
    m_outliner->blockSignals(true);
    m_outliner->setCurrentRow(m_selectedIndex);
    m_outliner->blockSignals(false);
    refreshViewports();
}

void LevelEditorWidget::onApplyTextureToFace(int face)
{
    if (m_selectedIndex < 0 || face < 0 || face >= FaceCount || m_currentBrowserTexturePath.isEmpty()) return;
    m_objects[m_selectedIndex].faceTextures[face] = m_currentBrowserTexturePath;
    markModified();
    refreshInspectorFromSelection();
    refreshViewports();
}

void LevelEditorWidget::onApplyTextureToAllFaces()
{
    if (m_selectedIndex < 0 || m_currentBrowserTexturePath.isEmpty()) return;
    for (int f = 0; f < FaceCount; ++f)
        m_objects[m_selectedIndex].faceTextures[f] = m_currentBrowserTexturePath;
    markModified();
    refreshInspectorFromSelection();
    refreshViewports();
}

void LevelEditorWidget::onTextureBrowserSelectionChanged(QListWidgetItem *current)
{
    m_currentBrowserTexturePath = current ? current->data(Qt::UserRole).toString() : QString();
}

void LevelEditorWidget::setScriptHighlighter(const QString &language)
{
    if (m_activeScriptHighlighter)
        m_activeScriptHighlighter->setDocument(nullptr);

    QSyntaxHighlighter *next = nullptr;
    if (language == QStringLiteral("Kayte")) next = m_kayteHighlighter;
    else if (language == QStringLiteral("C") || language == QStringLiteral("C++")) next = m_cppHighlighter;
    else if (language == QStringLiteral("Pascal")) next = m_pascalHighlighter;

    m_activeScriptHighlighter = next;
    if (next) {
        next->setDocument(m_scriptEdit->document());
        next->rehighlight();
    }
}

void LevelEditorWidget::onScriptLanguageChanged(const QString &language)
{
    if (m_updatingInspector || m_selectedIndex < 0) return;
    m_objects[m_selectedIndex].scriptLanguage = language;
    setScriptHighlighter(language);
    markModified();
}

void LevelEditorWidget::onScriptTextChanged()
{
    if (m_updatingInspector || m_selectedIndex < 0) return;
    m_objects[m_selectedIndex].scriptCode = m_scriptEdit->toPlainText();
    markModified();
}
