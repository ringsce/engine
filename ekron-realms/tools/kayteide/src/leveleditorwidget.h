#ifndef LEVELEDITORWIDGET_H
#define LEVELEDITORWIDGET_H

#include <QWidget>
#include <QVector>
#include "levelobject.h"

class QToolBar;
class QListWidget;
class QListWidgetItem;
class QTableWidget;
class QLineEdit;
class QDoubleSpinBox;
class QComboBox;
class QPlainTextEdit;
class QSyntaxHighlighter;
class KayteSyntaxHighlighter;
class CppSyntaxHighlighter;
class PascalSyntaxHighlighter;

class LevelViewport3D;
class LevelViewport2D;

// The GtkRadiant-style level/object editor: a 3D camera view + 2D top-down
// view of axis-aligned box objects (see levelobject.h), an outliner, an
// inspector (transform + per-face .dds textures + an attached
// Kayte/C/C++/Pascal script), and a .dds texture browser. Saves/loads via
// LevelMapIO (.map + sidecar JSON - see levelmapio.h for the format and its
// deliberate limitations).
//
// This widget owns the object list outright; the two viewports only ever
// see it through a borrowed const pointer and report intent (selection,
// drag) via signals - see their headers for why.
class LevelEditorWidget : public QWidget
{
    Q_OBJECT
public:
    explicit LevelEditorWidget(QWidget *parent = nullptr);

    QString documentTitle() const; // e.g. "level1.map*" or "Untitled Level*"
    QString filePath() const { return m_filePath; } // '' if never saved
    bool isModified() const { return m_modified; }
    bool saveCurrent(); // false if it had to prompt for a path and the user cancelled

signals:
    void documentChanged(); // filePath/modified state changed - update dock title
    void compileRequested(const QString &mapFilePath); // "Compile Level" clicked, already saved

private slots:
    void onNewLevel();
    void onOpenLevel();
    void onSaveLevel();
    void onSaveLevelAs();
    void onAddBox();
    void onDeleteSelected();
    void onChooseTextureFolder();
    void onCompileLevel();

    void onOutlinerSelectionChanged();
    void onViewportObjectClicked(int index);
    void onViewportObjectMoved(int index, const QVector3D &newPosition);

    void onInspectorFieldChanged();
    void onApplyTextureToFace(int face);
    void onApplyTextureToAllFaces();
    void onTextureBrowserSelectionChanged(QListWidgetItem *current);
    void onScriptLanguageChanged(const QString &language);
    void onScriptTextChanged();

private:
    void buildUi();
    QWidget *buildInspector(QWidget *parent);
    void refreshOutliner();
    void refreshViewports();
    void refreshInspectorFromSelection();
    void selectObject(int index, bool fromOutliner = false);
    void markModified();
    void scanTextureFolder(const QString &folder);
    QString uniqueObjectName(const QString &base) const;
    void setScriptHighlighter(const QString &language);

    QVector<LevelObject> m_objects;
    int m_selectedIndex { -1 };
    QString m_filePath;
    bool m_modified { false };
    QString m_textureFolder;
    QString m_currentBrowserTexturePath;
    bool m_updatingInspector { false };

    LevelViewport3D *m_view3d { nullptr };
    LevelViewport2D *m_view2d { nullptr };
    QListWidget *m_outliner { nullptr };
    QListWidget *m_textureBrowser { nullptr };
    QWidget *m_inspectorTabs { nullptr };

    QLineEdit *m_nameEdit { nullptr };
    QDoubleSpinBox *m_posSpin[3] { nullptr, nullptr, nullptr };
    QDoubleSpinBox *m_sizeSpin[3] { nullptr, nullptr, nullptr };
    QTableWidget *m_faceTable { nullptr };

    QComboBox *m_scriptLangCombo { nullptr };
    QPlainTextEdit *m_scriptEdit { nullptr };
    QSyntaxHighlighter *m_activeScriptHighlighter { nullptr };
    KayteSyntaxHighlighter *m_kayteHighlighter { nullptr };
    CppSyntaxHighlighter *m_cppHighlighter { nullptr };
    PascalSyntaxHighlighter *m_pascalHighlighter { nullptr };
};

#endif // LEVELEDITORWIDGET_H
