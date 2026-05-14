#include "KayteEditor.h"
#include <QPainter>
#include <QTextBlock>
#include <QMouseEvent>


KayteEditor::KayteEditor(QWidget *parent) : QPlainTextEdit(parent)
{
    lineNumberArea = new LineNumberArea(this);

    // Dark theme font
    QFont font("Cascadia Code", 11);
    font.setFixedPitch(true);
    setFont(font);
    setTabStopDistance(QFontMetricsF(font).horizontalAdvance(' ') * 4);

    // Dark background
    QPalette p = palette();
    p.setColor(QPalette::Base,  QColor("#1E1E1E"));
    p.setColor(QPalette::Text,  QColor("#D4D4D4"));
    setPalette(p);

    connect(this, &KayteEditor::blockCountChanged,
            this, &KayteEditor::updateLineNumberAreaWidth);
    connect(this, &KayteEditor::updateRequest,
            this, &KayteEditor::updateLineNumberArea);

    updateLineNumberAreaWidth(0);
}

int KayteEditor::lineNumberAreaWidth() const
{
    int digits = QString::number(qMax(1, blockCount())).length();
    return 48 + fontMetrics().horizontalAdvance('9') * digits; // 48px for breakpoint dot
}

void KayteEditor::updateLineNumberAreaWidth(int) {
    setViewportMargins(lineNumberAreaWidth(), 0, 0, 0);
}

void KayteEditor::updateLineNumberArea(const QRect &rect, int dy) {
    if (dy) lineNumberArea->scroll(0, dy);
    else     lineNumberArea->update(0, rect.y(), lineNumberArea->width(), rect.height());
    if (rect.contains(viewport()->rect())) updateLineNumberAreaWidth(0);
}

void KayteEditor::resizeEvent(QResizeEvent *e) {
    QPlainTextEdit::resizeEvent(e);
    QRect cr = contentsRect();
    lineNumberArea->setGeometry(cr.left(), cr.top(), lineNumberAreaWidth(), cr.height());
}

void KayteEditor::lineNumberAreaPaintEvent(QPaintEvent *event)
{
    QPainter painter(lineNumberArea);
    painter.fillRect(event->rect(), QColor("#252526"));

    QTextBlock block     = firstVisibleBlock();
    int        blockNum  = block.blockNumber();
    int        top       = qRound(blockBoundingGeometry(block).translated(contentOffset()).top());
    int        bottom    = top + qRound(blockBoundingRect(block).height());
    int        lineH     = fontMetrics().height();

    while (block.isValid() && top <= event->rect().bottom()) {
        if (block.isVisible() && bottom >= event->rect().top()) {
            int lineNum = blockNum + 1;

            // Draw breakpoint dot
            if (breakpoints.contains(lineNum)) {
                painter.setBrush(QColor("#E51400"));
                painter.setPen(Qt::NoPen);
                int cy = top + lineH / 2;
                painter.drawEllipse(QPoint(20, cy), 7, 7);
            }

            // Draw line number
            painter.setPen(QColor("#858585"));
            painter.drawText(32, top, lineNumberArea->width() - 36, lineH,
                             Qt::AlignRight, QString::number(lineNum));
        }
        block  = block.next();
        top    = bottom;
        bottom = top + qRound(blockBoundingRect(block).height());
        ++blockNum;
    }
}

void LineNumberArea::mousePressEvent(QMouseEvent *e)
{
    QTextBlock block   = codeEditor->firstVisibleBlockPublic();
    int        top     = qRound(codeEditor->blockBoundingGeometryPublic(block)
                                .translated(codeEditor->contentOffsetPublic()).top());
    int        lineH   = codeEditor->fontMetrics().height();
    int        lineNum = block.blockNumber() + 1;

    while (block.isValid()) {
        if (e->pos().y() >= top && e->pos().y() < top + lineH) {
            emit codeEditor->breakpointToggled(lineNum);
            return;
        }
        top += qRound(codeEditor->blockBoundingRectPublic(block).height());
        block = block.next();
        ++lineNum;
    }
}