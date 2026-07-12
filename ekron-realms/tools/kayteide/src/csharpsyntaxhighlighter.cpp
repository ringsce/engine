#include "csharpsyntaxhighlighter.h"
#include <QTextDocument>
#include <QColor>
#include <utility>

CSharpSyntaxHighlighter::CSharpSyntaxHighlighter(QTextDocument *parent)
    : QSyntaxHighlighter(parent)
{
    setupFormats();
    setupRules();
}

void CSharpSyntaxHighlighter::setupFormats()
{
    keywordFormat.setForeground(QColor("#0000FF"));
    keywordFormat.setFontWeight(QFont::Bold);

    typeFormat.setForeground(QColor("#008080"));

    classFormat.setForeground(QColor("#2B91AF"));
    classFormat.setFontWeight(QFont::Bold);

    singleLineCommentFormat.setForeground(QColor("#008000"));
    singleLineCommentFormat.setFontItalic(true);

    // /// XML doc comments get the same colour but stand out from plain //
    xmlDocCommentFormat.setForeground(QColor("#608B4E"));
    xmlDocCommentFormat.setFontItalic(true);

    multiLineCommentFormat.setForeground(QColor("#008000"));
    multiLineCommentFormat.setFontItalic(true);

    quotationFormat.setForeground(QColor("#A31515"));

    // @"verbatim strings" use a slightly lighter red so they're visually distinct
    verbatimStringFormat.setForeground(QColor("#C0392B"));

    functionFormat.setForeground(QColor("#795E26"));

    preprocessorFormat.setForeground(QColor("#800000"));
    preprocessorFormat.setFontWeight(QFont::Bold);

    numberFormat.setForeground(QColor("#B000B0"));

    // [Attributes] in the same cyan as class names - they're type references
    attributeFormat.setForeground(QColor("#2B91AF"));

    boolNullFormat.setForeground(QColor("#FF8C00"));
    boolNullFormat.setFontWeight(QFont::Bold);
}

void CSharpSyntaxHighlighter::setupRules()
{
    HighlightingRule rule;

    // C# keywords (control flow + modifiers + type-system)
    const QStringList keywords = {
        "\\babstract\\b", "\\bas\\b",       "\\bbase\\b",      "\\bbreak\\b",
        "\\bcase\\b",     "\\bcatch\\b",     "\\bchecked\\b",   "\\bclass\\b",
        "\\bcontinue\\b", "\\bdefault\\b",   "\\bdelegate\\b",  "\\bdo\\b",
        "\\belse\\b",     "\\benum\\b",      "\\bevent\\b",     "\\bexplicit\\b",
        "\\bextern\\b",   "\\bfinally\\b",   "\\bfixed\\b",     "\\bfor\\b",
        "\\bforeach\\b",  "\\bgoto\\b",      "\\bif\\b",        "\\bimplicit\\b",
        "\\bin\\b",       "\\binterface\\b", "\\binternal\\b",  "\\bis\\b",
        "\\block\\b",     "\\bnamespace\\b", "\\bnew\\b",       "\\boperator\\b",
        "\\bout\\b",      "\\boverride\\b",  "\\bparams\\b",    "\\bprivate\\b",
        "\\bprotected\\b","\\bpublic\\b",    "\\breadonly\\b",  "\\bref\\b",
        "\\breturn\\b",   "\\bsealed\\b",    "\\bsizeof\\b",    "\\bstackalloc\\b",
        "\\bstatic\\b",   "\\bstruct\\b",    "\\bswitch\\b",    "\\bthis\\b",
        "\\bthrow\\b",    "\\btry\\b",       "\\btypeof\\b",    "\\bunchecked\\b",
        "\\bunsafe\\b",   "\\busing\\b",     "\\bvirtual\\b",   "\\bvolatile\\b",
        "\\bwhile\\b",
        // contextual keywords
        "\\basync\\b",    "\\bawait\\b",     "\\bvar\\b",       "\\bdynamic\\b",
        "\\byield\\b",    "\\bfrom\\b",      "\\bselect\\b",    "\\bwhere\\b",
        "\\bgroup\\b",    "\\bby\\b",        "\\binto\\b",      "\\bjoin\\b",
        "\\bon\\b",       "\\bequals\\b",    "\\borderby\\b",   "\\bascending\\b",
        "\\bdescending\\b","\\blet\\b",      "\\bwhen\\b",      "\\binit\\b",
        "\\brecord\\b",   "\\bwith\\b",      "\\bfile\\b",      "\\brequired\\b",
        "\\bscoped\\b",   "\\bunmanaged\\b", "\\bmanaged\\b",   "\\bnotnull\\b",
        "\\bglobal\\b",   "\\bpartial\\b",   "\\bget\\b",       "\\bset\\b",
        "\\badd\\b",      "\\bremove\\b",    "\\bvalue\\b",
    };
    for (const QString &kw : keywords) {
        rule.pattern = QRegularExpression(kw);
        rule.format  = keywordFormat;
        highlightingRules.append(rule);
    }

    // Primitive types (teal, not bold - same as C++ highlighter's typeFormat)
    const QStringList types = {
        "\\bbool\\b",   "\\bbyte\\b",    "\\bchar\\b",    "\\bdecimal\\b",
        "\\bdouble\\b", "\\bfloat\\b",   "\\bint\\b",     "\\blong\\b",
        "\\bsbyte\\b",  "\\bshort\\b",   "\\bstring\\b",  "\\buint\\b",
        "\\bulong\\b",  "\\bushort\\b",  "\\bvoid\\b",    "\\bobject\\b",
    };
    for (const QString &t : types) {
        rule.pattern = QRegularExpression(t);
        rule.format  = typeFormat;
        highlightingRules.append(rule);
    }

    // true / false / null
    rule.pattern = QRegularExpression("\\b(true|false|null)\\b");
    rule.format  = boolNullFormat;
    highlightingRules.append(rule);

    // Numbers: 0x hex, 0b binary, plain int/float, suffixes (L, UL, f, d, m …)
    rule.pattern = QRegularExpression(
        "\\b(?:0[xX][0-9a-fA-F_]+|0[bB][01_]+|[0-9][0-9_]*(?:\\.[0-9_]+)?(?:[eE][+-]?[0-9_]+)?)"
        "(?:[uUlLfFdDmM]{0,3})\\b");
    rule.format = numberFormat;
    highlightingRules.append(rule);

    // [Attributes] — anything in square brackets on its own, before a declaration
    rule.pattern = QRegularExpression("\\[[A-Za-z][A-Za-z0-9_.,\\s\"()]*\\]");
    rule.format  = attributeFormat;
    highlightingRules.append(rule);

    // Preprocessor: #region, #endregion, #if, #else, #elif, #endif, #define …
    rule.pattern = QRegularExpression(
        "^\\s*#\\s*(?:region|endregion|if|else|elif|endif|define|undef|warning|error|pragma|nullable|line)\\b.*");
    rule.format = preprocessorFormat;
    highlightingRules.append(rule);

    // Verbatim strings  @"..."  (must come before plain strings so it wins)
    rule.pattern = QRegularExpression("@\"(?:[^\"]|\"\")*\"");
    rule.format  = verbatimStringFormat;
    highlightingRules.append(rule);

    // Interpolated strings  $"..."  — highlight as regular strings; the {expr}
    // parts end up string-coloured too, which is a reasonable trade-off without
    // a full tokeniser.
    rule.pattern = QRegularExpression("\\$\"(?:\\\\.|[^\\\\\"])*\"");
    rule.format  = quotationFormat;
    highlightingRules.append(rule);

    // Plain double-quoted strings
    rule.pattern = QRegularExpression("\"(?:\\\\.|[^\\\\\"])*\"");
    rule.format  = quotationFormat;
    highlightingRules.append(rule);

    // Single-quoted char literals
    rule.pattern = QRegularExpression("'(?:\\\\.|[^\\\\'])'");
    rule.format  = quotationFormat;
    highlightingRules.append(rule);

    // Identifiers followed by '(' → function/method calls
    rule.pattern = QRegularExpression("\\b[A-Za-z_][A-Za-z0-9_]*(?=\\s*\\()");
    rule.format  = functionFormat;
    highlightingRules.append(rule);

    // XML doc comments ///  (must be tested before plain // so it gets the
    // doc-comment colour, not the regular comment colour)
    rule.pattern = QRegularExpression("///[^\n]*");
    rule.format  = xmlDocCommentFormat;
    highlightingRules.append(rule);

    // Single-line comments //
    rule.pattern = QRegularExpression("//[^\n]*");
    rule.format  = singleLineCommentFormat;
    highlightingRules.append(rule);

    // Multi-line comment delimiters (the body is handled in highlightBlock)
    commentStartExpression = QRegularExpression("/\\*");
    commentEndExpression   = QRegularExpression("\\*/");
}

void CSharpSyntaxHighlighter::highlightBlock(const QString &text)
{
    for (const HighlightingRule &rule : std::as_const(highlightingRules)) {
        QRegularExpressionMatchIterator it = rule.pattern.globalMatch(text);
        while (it.hasNext()) {
            QRegularExpressionMatch m = it.next();
            setFormat(m.capturedStart(), m.capturedLength(), rule.format);
        }
    }

    // Multi-line /* ... */ comments, tracked via block state 1 = inside comment
    setCurrentBlockState(0);
    int startIndex = (previousBlockState() != 1)
                     ? text.indexOf(commentStartExpression)
                     : 0;

    while (startIndex >= 0) {
        QRegularExpressionMatch endMatch = commentEndExpression.match(text, startIndex);
        int endIndex    = endMatch.capturedStart();
        int commentLen  = 0;
        if (endIndex == -1) {
            setCurrentBlockState(1);
            commentLen = text.length() - startIndex;
        } else {
            commentLen = endIndex - startIndex + endMatch.capturedLength();
        }
        setFormat(startIndex, commentLen, multiLineCommentFormat);
        startIndex = text.indexOf(commentStartExpression, startIndex + commentLen);
    }
}
