#include "KayteSyntaxHighlighter.h"

KayteSyntaxHighlighter::KayteSyntaxHighlighter(QTextDocument *parent)
    : QSyntaxHighlighter(parent)
{
    HighlightingRule rule;

    // --- Keywords ---
    keywordFormat.setForeground(QColor("#569CD6")); // VS Code blue
    keywordFormat.setFontWeight(QFont::Bold);
    const QStringList keywords = {
        "if", "else", "elif", "while", "for", "foreach",
        "func", "return", "var", "let", "const", "class",
        "import", "export", "new", "delete", "null", "nil",
        "and", "or", "not", "in", "is", "break", "continue",
        "do", "end", "then", "pass", "self", "super"
    };
    for (const QString &kw : keywords) {
        rule.pattern = QRegularExpression(QStringLiteral("\\b%1\\b").arg(kw));
        rule.format  = keywordFormat;
        highlightingRules.append(rule);
    }

    // --- Boolean literals ---
    booleanLiteralFormat.setForeground(QColor("#569CD6"));
    booleanLiteralFormat.setFontWeight(QFont::Bold);
    rule.pattern = QRegularExpression(R"(\b(true|false)\b)");
    rule.format  = booleanLiteralFormat;
    highlightingRules.append(rule);

    // --- Directives  (#include, #define, @decorator …) ---
    directiveFormat.setForeground(QColor("#C586C0")); // purple
    rule.pattern = QRegularExpression(R"(^\s*(#|@)\w+)");
    rule.format  = directiveFormat;
    highlightingRules.append(rule);

    // --- Numbers (int, float, hex, binary) ---
    numberFormat.setForeground(QColor("#B5CEA8")); // light green
    rule.pattern = QRegularExpression(
        R"(\b(0x[0-9A-Fa-f]+|0b[01]+|\d+(\.\d+)?([eE][+-]?\d+)?)\b)");
    rule.format  = numberFormat;
    highlightingRules.append(rule);

    // --- Operators ---
    operatorFormat.setForeground(QColor("#D4D4D4"));
    operatorFormat.setFontWeight(QFont::Bold);
    rule.pattern = QRegularExpression(R"([+\-*/%=<>!&|^~?:]+)");
    rule.format  = operatorFormat;
    highlightingRules.append(rule);

    // --- Strings (double and single quoted, with escape sequences) ---
    stringFormat.setForeground(QColor("#CE9178")); // orange-brown
    rule.pattern = QRegularExpression(R"("([^"\\]|\\.)*"|'([^'\\]|\\.)*')");
    rule.format  = stringFormat;
    highlightingRules.append(rule);

    // --- Identifiers (function calls) ---
    identifierFormat.setForeground(QColor("#DCDCAA")); // yellow
    rule.pattern = QRegularExpression(R"(\b([a-zA-Z_]\w*)\s*(?=\())");
    rule.format  = identifierFormat;
    highlightingRules.append(rule);

    // --- Single-line comments (// and #!) ---
    commentFormat.setForeground(QColor("#6A9955")); // green
    commentFormat.setFontItalic(true);
    rule.pattern = QRegularExpression(R"((//|#!)[^\n]*)");
    rule.format  = commentFormat;
    highlightingRules.append(rule);

    // --- Error format (used programmatically, not as a rule) ---
    errorFormat.setForeground(QColor("#F44747")); // red
    errorFormat.setUnderlineStyle(QTextCharFormat::WaveUnderline);
    errorFormat.setUnderlineColor(QColor("#F44747"));
}

void KayteSyntaxHighlighter::highlightBlock(const QString &text)
{
    for (const HighlightingRule &rule : std::as_const(highlightingRules)) {
        QRegularExpressionMatchIterator it = rule.pattern.globalMatch(text);
        while (it.hasNext()) {
            QRegularExpressionMatch match = it.next();
            setFormat(match.capturedStart(), match.capturedLength(), rule.format);
        }
    }

    // --- Multi-line block comments: /* ... */ ---
    setCurrentBlockState(0);
    static const QRegularExpression blockStart(R"(/\*)");
    static const QRegularExpression blockEnd(R"(\*/)");

    int start = (previousBlockState() == 1) ? 0
                : text.indexOf(blockStart);

    while (start >= 0) {
        QRegularExpressionMatch endMatch = blockEnd.match(text, start);
        int end   = endMatch.hasMatch() ? endMatch.capturedEnd() : text.length();
        int len   = end - start;
        setFormat(start, len, commentFormat);
        if (!endMatch.hasMatch()) {
            setCurrentBlockState(1); // still inside block comment
            break;
        }
        start = text.indexOf(blockStart, end);
    }
}