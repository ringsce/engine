#pragma once
#include <QPlainTextEdit>
#include <QSet>
#include <QTextBlock>   // required for inline wrappers below

class LineNumberArea;

// Editor widget with clickable breakpoint gutter
class KayteEditor : public QPlainTextEdit
{
    Q_OBJECT
public:
    explicit KayteEditor(QWidget *parent = nullptr);

    void lineNumberAreaPaintEvent(QPaintEvent *event);
    int  lineNumberAreaWidth() const;
    void setBreakpoints(const QSet<int> &bps) { breakpoints = bps; update(); }

    // ── Public wrappers for protected QPlainTextEdit members ──────────────
    // LineNumberArea is a separate class and cannot access protected directly
    QTextBlock firstVisibleBlockPublic()                         const { return firstVisibleBlock(); }
    QRectF     blockBoundingGeometryPublic(const QTextBlock &b)  const { return blockBoundingGeometry(b); }
    QPointF    contentOffsetPublic()                             const { return contentOffset(); }
    QRectF     blockBoundingRectPublic(const QTextBlock &b)      const { return blockBoundingRect(b); }

    signals:
        void breakpointToggled(int line);

protected:
    void resizeEvent(QResizeEvent *event) override;

private slots:
    void updateLineNumberAreaWidth(int newBlockCount);
    void updateLineNumberArea(const QRect &rect, int dy);

private:
    LineNumberArea *lineNumberArea;
    QSet<int>       breakpoints;
};

// Thin gutter widget drawn beside the editor
class LineNumberArea : public QWidget
{
public:
    explicit LineNumberArea(KayteEditor *editor) : QWidget(editor), codeEditor(editor) {}
    QSize sizeHint() const override {
        return {codeEditor->lineNumberAreaWidth(), 0};
    }
protected:
    void paintEvent(QPaintEvent *e) override { codeEditor->lineNumberAreaPaintEvent(e); }
    void mousePressEvent(QMouseEvent *e) override;
private:
    KayteEditor *codeEditor;
};