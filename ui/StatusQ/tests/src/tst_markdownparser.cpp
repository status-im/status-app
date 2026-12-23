#include <QTest>

#include <StatusQ/markdownast.h>
#include <StatusQ/markdownparser.h>

using namespace Markdown;

class TestMarkdownParser : public QObject
{
    Q_OBJECT

    static QString d(const QString& text, const Options& opts = {})
    {
        return dump(parse(text, opts));
    }

    static int countNodes(const Node& n, NodeKind kind)
    {
        int c = (n.kind == kind) ? 1 : 0;
        for (const auto& ch : n.children)
            c += countNodes(ch, kind);
        return c;
    }

private slots:
    void bold()
    {
        auto expected = R"(
Document [0,18)
  Paragraph [0,18)
    Text [0,5) "Some "
    Strong [5,13)
      Delimiter [5,7) "**"
      Text [7,11) "bold"
      Delimiter [11,13) "**"
    Text [13,18) " text"
)";
        QCOMPARE(d("Some **bold** text"),
                 QString::fromUtf8(expected).trimmed());
    }

    void italic()
    {
        auto expected = R"(
Document [0,4)
  Paragraph [0,4)
    Emphasis [0,4)
      Delimiter [0,1) "*"
      Text [1,3) "hi"
      Delimiter [3,4) "*"
)";
        QCOMPARE(d("*hi*"),
                 QString::fromUtf8(expected).trimmed());
    }

    void strikethrough()
    {
        auto expected = R"(
Document [0,6)
  Paragraph [0,6)
    Strikethrough [0,6)
      Delimiter [0,2) "~~"
      Text [2,4) "hi"
      Delimiter [4,6) "~~"
)";
        QCOMPARE(d("~~hi~~"),
                 QString::fromUtf8(expected).trimmed());
    }

    void boldItalicNesting()
    {
        auto expected = R"(
Document [0,9)
  Paragraph [0,9)
    Emphasis [0,9)
      Delimiter [0,1) "*"
      Strong [1,8)
        Delimiter [1,3) "**"
        Text [3,6) "foo"
        Delimiter [6,8) "**"
      Delimiter [8,9) "*"
)";
        QCOMPARE(d("***foo***"),
                 QString::fromUtf8(expected).trimmed());
    }

    void inlineCode()
    {
        auto expected = R"(
Document [0,4)
  Paragraph [0,4)
    CodeSpan [0,4)
      Delimiter [0,1) "`"
      Text [1,3) "hi"
      Delimiter [3,4) "`"
)";
        QCOMPARE(d("`hi`"),
                 QString::fromUtf8(expected).trimmed());
    }

    void delimiterPairing_data()
    {
        QTest::addColumn<QString>("text");
        QTest::addColumn<int>("emphasis");
        QTest::addColumn<int>("strong");
        QTest::addColumn<int>("strike");
        QTest::newRow("partial-triple") << "***a***" << 1 << 1 << 0;
        QTest::newRow("strong-in-italic") << "*a **b** c*" << 1 << 1 << 0;
        QTest::newRow("italic-in-strong") << "**a *b* c**" << 1 << 1 << 0;
        QTest::newRow("italic-in-strike") << "~~*a*~~" << 1 << 0 << 1;
        QTest::newRow("strike-in-italic") << "*~~a~~*" << 1 << 0 << 1;
        QTest::newRow("unmatched-prefix")
            << QStringLiteral("!*a ").repeated(128) + QStringLiteral("~~b~~ ").repeated(128)
            << 0 << 0 << 128;
        QTest::newRow("siblings")
            << QStringLiteral("*a* **b** ~~c~~ ***d*** ").repeated(128)
            << 256 << 256 << 128;
    }

    void delimiterPairing()
    {
        QFETCH(QString, text);
        QFETCH(int, emphasis);
        QFETCH(int, strong);
        QFETCH(int, strike);
        const Node doc = parse(text);
        QCOMPARE(countNodes(doc, NodeKind::Emphasis), emphasis);
        QCOMPARE(countNodes(doc, NodeKind::Strong), strong);
        QCOMPARE(countNodes(doc, NodeKind::Strikethrough), strike);
    }

    void backtickPairing_data()
    {
        QTest::addColumn<QString>("text");
        QTest::addColumn<int>("spans");
        QTest::addColumn<int>("blocks");
        QTest::addColumn<qsizetype>("unclosedFence");
        QTest::newRow("single-around-double") << "`a``b`" << 1 << 0 << qsizetype(-1);
        QTest::newRow("double-around-single") << "``a`b``" << 0 << 0 << qsizetype(-1);
        QTest::newRow("single-around-triples")
            << "`a```b```c`" << 1 << 0 << qsizetype(-1);
        QTest::newRow("triple-around-singles")
            << "```a`b`c```" << 0 << 1 << qsizetype(-1);
        QTest::newRow("unmatched-before-single")
            << "``a`b`" << 1 << 0 << qsizetype(-1);
        QTest::newRow("unsupported-around-emphasis")
            << "``*a*``" << 0 << 0 << qsizetype(-1);
        QTest::newRow("four-is-not-a-fence")
            << "````a````" << 0 << 0 << qsizetype(-1);
        QTest::newRow("closed-then-open")
            << "```a``` b ```c" << 0 << 1 << qsizetype(10);
        QTest::newRow("unmatched-lengths") << "` `` ``` ````" << 0 << 0 << qsizetype(5);
    }

    void backtickPairing()
    {
        QFETCH(QString, text);
        QFETCH(int, spans);
        QFETCH(int, blocks);
        QFETCH(qsizetype, unclosedFence);
        const Node doc = parse(text);
        QCOMPARE(countNodes(doc, NodeKind::CodeSpan), spans);
        QCOMPARE(countNodes(doc, NodeKind::CodeBlock), blocks);
        QCOMPARE(countNodes(doc, NodeKind::Emphasis), 0);
        QCOMPARE(findUnclosedCodeFence(text), unclosedFence);
    }

    void codeFence()
    {
        // A code block is part of the paragraph's inline run (so emphasis can span
        // across it), hence wrapped in a Paragraph.
        auto expected = R"(
Document [0,8)
  Paragraph [0,8)
    CodeBlock [0,8)
      Delimiter [0,3) "```"
      Text [3,5) "hi"
      Delimiter [5,8) "```"
)";
        QCOMPARE(d("```hi```"),
                 QString::fromUtf8(expected).trimmed());
    }

    void emphasisAcrossCodeBlock()
    {
        // Bold spans across a fenced code block at the top level, same as inside a
        // quote: A and C are bold, B is code, the ** are delimiters.
        auto input = R"(
**
A
```
B
```
C
**
)";

        auto expected = R"(
Document [0,19)
  Paragraph [0,19)
    Strong [0,19)
      Delimiter [0,2) "**"
      Text [2,5) "\nA\n"
      CodeBlock [5,14)
        Delimiter [5,8) "```"
        Text [8,11) "\nB\n"
        Delimiter [11,14) "```"
      Text [14,17) "\nC\n"
      Delimiter [17,19) "**"
)";
        QCOMPARE(d(QString(input).trimmed()),
                 QString::fromUtf8(expected).trimmed());
    }

    // A "**" run abutting a code span's backtick still closes/opens, so emphasis hugs the
    // code span: **`A`**B**C** is two sibling Strongs with plain "B" between (not nested).
    void boldSiblingsAroundCodeSpan()
    {
        auto expected = R"(
Document [0,14)
  Paragraph [0,14)
    Strong [0,7)
      Delimiter [0,2) "**"
      CodeSpan [2,5)
        Delimiter [2,3) "`"
        Text [3,4) "A"
        Delimiter [4,5) "`"
      Delimiter [5,7) "**"
    Text [7,9) "B\n"
    Strong [9,14)
      Delimiter [9,11) "**"
      Text [11,12) "C"
      Delimiter [12,14) "**"
)";
        QCOMPARE(d("**`A`**B\n**C**"),
                 QString::fromUtf8(expected).trimmed());
    }

    // A "**" run abutting a "~~" run still closes, so bold hugs the strikethrough:
    // **~~A~~**B is Strong > Strikethrough(A), with plain "B" after.
    void boldHugsStrikethrough()
    {
        auto expected = R"(
Document [0,10)
  Paragraph [0,10)
    Strong [0,9)
      Delimiter [0,2) "**"
      Strikethrough [2,7)
        Delimiter [2,4) "~~"
        Text [4,5) "A"
        Delimiter [5,7) "~~"
      Delimiter [7,9) "**"
    Text [9,10) "B"
)";
        QCOMPARE(d("**~~A~~**B"),
                 QString::fromUtf8(expected).trimmed());
    }

    // An opening "**" run followed by a code fence still opens (preceded by text "B"):
    // B**```A```** is plain "B" then Strong > CodeBlock.
    void boldHugsCodeBlockAfterText()
    {
        auto expected = R"(
Document [0,12)
  Paragraph [0,12)
    Text [0,1) "B"
    Strong [1,12)
      Delimiter [1,3) "**"
      CodeBlock [3,10)
        Delimiter [3,6) "```"
        Text [6,7) "A"
        Delimiter [7,10) "```"
      Delimiter [10,12) "**"
)";
        QCOMPARE(d("B**```A```**"),
                 QString::fromUtf8(expected).trimmed());
    }

    void link()
    {
        // moc mis-parses "//" inside a raw string literal as a comment, so the
        // scheme separator is substituted via %1.
        auto expected = QString(R"(
Document [0,21)
  Paragraph [0,21)
    Text [0,4) "see "
    Link [4,21) "https:%1status.im"
      Text [4,21) "https:%1status.im"
)").arg(QStringLiteral("//"));
        QCOMPARE(d("see https://status.im"),
                 expected.trimmed());
    }

    void bareLinkLength_data()
    {
        QTest::addColumn<QString>("text");
        QTest::addColumn<int>("length");

        QTest::newRow("link alone") << "https://status.app/u/abc" << 24;
        QTest::newRow("ends at a space") << "https://status.app/u/abc next" << 24;
        QTest::newRow("drops trailing punctuation") << "https://status.app/u/abc." << 24;
        QTest::newRow("takes in punctuation before more") << "https://status.app/u/abc.foo" << 28;
        QTest::newRow("takes in a mention") << "https://status.app/u/abc@0x04" << 29;
        QTest::newRow("ends at an embedded object") << QStringLiteral("https://status.app/u/abc\uFFFC") << 24;
        QTest::newRow("not at the start") << "see https://status.app" << 0;
        QTest::newRow("no link") << "status.app" << 0;
    }

    void bareLinkLength()
    {
        QFETCH(QString, text);
        QFETCH(int, length);
        QCOMPARE(Markdown::bareLinkLength(text), length);
    }

    // Explicit [label](url): the label becomes a Text child, the url the destination, and the
    // brackets / parenthesized url are Delimiter children (rendered live, skipped when static).
    void explicitLink()
    {
        // moc mis-parses "//" inside a raw string literal as a comment, so "//" is
        // substituted via %1. A custom raw-string delimiter is used because a node literal
        // ends in ')', which would otherwise close the default R"(...)" early at )".
        auto expected = QString(R"DUMP(
Document [0,28)
  Paragraph [0,28)
    Link [0,28) "https:%1google.com"
      Delimiter [0,1) "["
      Text [1,7) "google"
      Delimiter [7,28) "](https:%1google.com)"
)DUMP").arg(QStringLiteral("//"));
        QCOMPARE(d("[google](https://google.com)"), expected.trimmed());
    }

    // Formatting inside the label is ignored: the '*' stay literal in a single Text child.
    void explicitLinkLabelFormattingIgnored()
    {
        auto expected = QString(R"DUMP(
Document [0,29)
  Paragraph [0,29)
    Link [0,29) "https:%1google.com"
      Delimiter [0,1) "["
      Text [1,8) "*label*"
      Delimiter [8,29) "](https:%1google.com)"
)DUMP").arg(QStringLiteral("//"));
        QCOMPARE(d("[*label*](https://google.com)"), expected.trimmed());
    }

    // The whole [label](url) still obeys outer formatting: **[label](url)** is bold.
    void explicitLinkInsideBold()
    {
        auto expected = QString(R"DUMP(
Document [0,32)
  Paragraph [0,32)
    Strong [0,32)
      Delimiter [0,2) "**"
      Link [2,30) "https:%1google.com"
        Delimiter [2,3) "["
        Text [3,9) "google"
        Delimiter [9,30) "](https:%1google.com)"
      Delimiter [30,32) "**"
)DUMP").arg(QStringLiteral("//"));
        QCOMPARE(d("**[google](https://google.com)**"), expected.trimmed());
    }

    // A non-http(s) target is not a link: the whole thing stays literal text.
    void explicitLinkRejectsNonUrl()
    {
        auto expected = R"DUMP(
Document [0,8)
  Paragraph [0,8)
    Text [0,8) "[a](foo)"
)DUMP";
        QCOMPARE(d("[a](foo)"), QString::fromUtf8(expected).trimmed());
    }

    // The url inside an explicit link is not additionally auto-linkified (single Link node).
    void explicitLinkNoDoubleLink()
    {
        const QString dump = d("[google](https://google.com)");
        QCOMPARE(dump.count(QStringLiteral("Link [")), 1);
    }

    void explicitLinkUrlScan_data()
    {
        QTest::addColumn<QString>("text");
        QTest::addColumn<int>("links");
        QTest::newRow("url-in-label")
            << "[https://label.im](https://target.im)" << 1;
        QTest::newRow("adjacent-links")
            << "[a](https://a.im)[b](https://b.im)" << 2;
        QTest::newRow("preceding-auto-link")
            << "https://before.im/path[a](https://target.im)" << 2;
        QTest::newRow("invalid-then-valid")
            << "[a](invalid) [b](https://target.im)" << 1;
        QTest::newRow("url-with-trailing-punctuation")
            << "[a](https://target.im/path.) [b](https://valid.im)" << 2;
        QTest::newRow("unicode-label-and-path")
            << QString::fromUtf8("[\U0001F600](https://target.im/\U0001F469\u200D\U0001F4BB)") << 1;
        QTest::newRow("excluded-code")
            << "`[a](https://code.im)` [b](https://target.im)" << 1;
        QTest::newRow("internal-deep-link")
            << "Before status-app://m/group?message-id=message after" << 1;
        QTest::newRow("internal-thread-link")
            << "Before status-app://p/?thread-id=thread after" << 1;
        QTest::newRow("internal-community-link")
            << "Before status-app://c#community after" << 1;
        QTest::newRow("internal-authored-link")
            << "[Plans](status-app://g/?a2=group&thread-id=thread)" << 1;
        QTest::newRow("internal-code-link")
            << "`status-app://m/group?message-id=message`" << 0;
        QTest::newRow("unsupported-scheme")
            << "custom://m/group?message-id=message" << 0;
    }

    void explicitLinkUrlScan()
    {
        QFETCH(QString, text);
        QFETCH(int, links);
        QCOMPARE(countNodes(parse(text), NodeKind::Link), links);
    }

    void mixedExclusions()
    {
        const QString unit = QStringLiteral(
            "[**alice.eth**](https://target.im/@0x00001) "
            "`**alice.eth** @0x00001 https://code.im` "
            "**alice.eth** @0x00001\n"
            "> [label](https://quote.im) `alice.eth` **@0x00001 **\n\n");
        const Node doc = parse(unit.repeated(64));
        QCOMPARE(countNodes(doc, NodeKind::Link), 128);
        QCOMPARE(countNodes(doc, NodeKind::WalletLink), 64);
        QCOMPARE(countNodes(doc, NodeKind::Mention), 128);
        QCOMPARE(countNodes(doc, NodeKind::Strong), 128);
        QCOMPARE(countNodes(doc, NodeKind::QuoteBlock), 64);
    }

    void sourceOwnership()
    {
        QString text = QString::fromUtf8(
            "\U0001F600 **bold** [label](https://target.im)\n"
            "> `code` @0x00001\n\noutside");
        const Node doc = parse(text);
        const QString expected = dump(doc);
        text.fill(QLatin1Char('x'));
        text.clear();
        QCOMPARE(dump(doc), expected);
    }

    void quoteBlock()
    {
        // Quote blocks are part of the paragraph's inline run, hence wrapped in a
        // Paragraph (so emphasis can span across them).
        auto expected = R"(
Document [0,15)
  Paragraph [0,15)
    QuoteBlock [0,15)
      Delimiter [0,2) "> "
      Strong [2,10)
        Delimiter [2,4) "**"
        Text [4,8) "bold"
        Delimiter [8,10) "**"
      Text [10,15) " text"
)";
        QCOMPARE(d("> **bold** text"),
                 QString::fromUtf8(expected).trimmed());
    }

    void quotedEmphasis()
    {
        // A multi-line emphasis inside a quote nests the "> " prefixes as delimiters.
        auto input = R"(
> *
> A
> *
)";

        auto expected = R"(
Document [0,11)
  Paragraph [0,11)
    QuoteBlock [0,11)
      Delimiter [0,2) "> "
      Emphasis [2,11)
        Delimiter [2,3) "*"
        Text [3,4) "\n"
        Delimiter [4,6) "> "
        Text [6,8) "A\n"
        Delimiter [8,10) "> "
        Delimiter [10,11) "*"
)";
        QCOMPARE(d(QString(input).trimmed()),
                 QString::fromUtf8(expected).trimmed());
    }

    void quotedCodeBlock()
    {
        // A fenced code block inside a quote: QuoteBlock containing a CodeBlock,
        // with the "> " prefixes nested as delimiters (same shape as quotedEmphasis).
        auto input = R"(
> ```
> A
> ```
)";

        auto expected = R"(
Document [0,15)
  Paragraph [0,15)
    QuoteBlock [0,15)
      Delimiter [0,2) "> "
      CodeBlock [2,15)
        Delimiter [2,5) "```"
        Text [5,6) "\n"
        Delimiter [6,8) "> "
        Text [8,10) "A\n"
        Delimiter [10,12) "> "
        Delimiter [12,15) "```"
)";
        QCOMPARE(d(QString(input).trimmed()),
                 QString::fromUtf8(expected).trimmed());
    }

    void emphasisAcrossQuoteBlock()
    {
        // Bold spans across a quote block at the top level: A is bold and the
        // QuoteBlock nests inside the Strong (symmetric to emphasisAcrossCodeBlock).
        auto input = R"(
**
A
> B
**
)";

        auto expected = R"(
Document [0,11)
  Paragraph [0,11)
    Strong [0,11)
      Delimiter [0,2) "**"
      Text [2,5) "\nA\n"
      QuoteBlock [5,9)
        Delimiter [5,7) "> "
        Text [7,9) "B\n"
      Delimiter [9,11) "**"
)";
        QCOMPARE(d(QString(input).trimmed()),
                 QString::fromUtf8(expected).trimmed());
    }

    void plainText()
    {
        auto expected = R"(
Document [0,5)
  Paragraph [0,5)
    Text [0,5) "hello"
)";
        QCOMPARE(d("hello"),
                 QString::fromUtf8(expected).trimmed());
    }

    void mention()
    {
        // An embedded object (U+FFFC) becomes a one-char Mention leaf, opaque to
        // markdown — emphasis spans across it.
        const QString fffc{QChar(QChar::ObjectReplacementCharacter)};
        auto expected = R"(
Document [0,7)
  Paragraph [0,7)
    Strong [0,7)
      Delimiter [0,2) "**"
      Text [2,3) "x"
      Mention [3,4)
      Text [4,5) "y"
      Delimiter [5,7) "**"
)";
        QCOMPARE(d("**x" + fffc + "y**"),
                 QString::fromUtf8(expected).trimmed());
    }

    // A "**" run abutting a mention object (U+FFFC) still opens/closes — the mention is a
    // word-like content token for flanking — so A**<mention>B** is bold and the next line's
    // **C** pairs independently (both stay bold; regression for the flanking fix).
    void boldHugsMention()
    {
        const QString fffc{QChar(QChar::ObjectReplacementCharacter)};
        auto expected = R"(
Document [0,13)
  Paragraph [0,13)
    Text [0,1) "A"
    Strong [1,7)
      Delimiter [1,3) "**"
      Mention [3,4)
      Text [4,5) "B"
      Delimiter [5,7) "**"
    Text [7,8) "\n"
    Strong [8,13)
      Delimiter [8,10) "**"
      Text [10,11) "C"
      Delimiter [11,13) "**"
)";
        QCOMPARE(d("A**" + fffc + "B**\n**C**"),
                 QString::fromUtf8(expected).trimmed());
    }

    void crossLineBold()
    {
        // Emphasis always spans lines; the newline is escaped in the dumped literal.
        auto input = R"(
**a
b**
)";

        auto expected = R"(
Document [0,7)
  Paragraph [0,7)
    Strong [0,7)
      Delimiter [0,2) "**"
      Text [2,5) "a\nb"
      Delimiter [5,7) "**"
)";
        QCOMPARE(d(QString(input).trimmed()),
                 QString::fromUtf8(expected).trimmed());
    }

    void unclosedFence_withFlag()
    {
        Options uf;
        uf.formatUnclosedCodeFence = true;
        auto expected = R"(
Document [0,7)
  Paragraph [0,7)
    CodeBlock [0,7)
      Delimiter [0,3) "```"
      Text [3,7) "code"
)";
        QCOMPARE(d("```code", uf),
                 QString::fromUtf8(expected).trimmed());
    }

    void quoteScopedFence_off()
    {
        // A fence opened in a quote and one opened outside are two separate
        // unclosed fences — with the flag off, neither becomes a code block.
        auto input = R"(
> ```
> A
B
```
C
)";

        auto expected = R"(
Document [0,17)
  Paragraph [0,17)
    QuoteBlock [0,10)
      Delimiter [0,2) "> "
      Text [2,6) "```\n"
      Delimiter [6,8) "> "
      Text [8,10) "A\n"
    Text [10,17) "B\n```\nC"
)";
        QCOMPARE(d(QString(input).trimmed()),
                 QString::fromUtf8(expected).trimmed());
    }

    void quoteScopedFence_on()
    {
        // With the flag on, the quote's unclosed fence covers A (bounded by the
        // quote) and the top-level unclosed fence covers C; B stays plain.
        Options uf;
        uf.formatUnclosedCodeFence = true;
        auto input = R"(
> ```
> A
B
```
C
)";

        auto expected = R"(
Document [0,17)
  Paragraph [0,17)
    QuoteBlock [0,10)
      Delimiter [0,2) "> "
      CodeBlock [2,10)
        Delimiter [2,5) "```"
        Text [5,6) "\n"
        Delimiter [6,8) "> "
        Text [8,10) "A\n"
    Text [10,12) "B\n"
    CodeBlock [12,17)
      Delimiter [12,15) "```"
      Text [15,17) "\nC"
)";
        QCOMPARE(d(QString(input).trimmed(), uf),
                 QString::fromUtf8(expected).trimmed());
    }

    void quoteAfterUnclosedFence_off()
    {
        // An unclosed standalone fence is plain text with the flag off, so it must
        // not swallow the following quote line.
        auto input = R"(
```
> A
)";

        auto expected = R"(
Document [0,7)
  Paragraph [0,7)
    Text [0,4) "```\n"
    QuoteBlock [4,7)
      Delimiter [4,6) "> "
      Text [6,7) "A"
)";
        QCOMPARE(d(QString(input).trimmed()),
                 QString::fromUtf8(expected).trimmed());
    }

    void quoteAfterUnclosedFence_on()
    {
        // With the flag on, the unclosed fence consumes the rest, so "> A" is code.
        Options uf;
        uf.formatUnclosedCodeFence = true;
        auto input = R"(
```
> A
)";

        auto expected = R"(
Document [0,7)
  Paragraph [0,7)
    CodeBlock [0,7)
      Delimiter [0,3) "```"
      Text [3,7) "\n> A"
)";
        QCOMPARE(d(QString(input).trimmed(), uf),
                 QString::fromUtf8(expected).trimmed());
    }

    void topUnclosedFenceOverQuotedFence_formatUnclosedCodeFenceOff()
    {
        // Snippet:
        //   ```          <- top-level opening fence (no "> " prefix)
        //   > ```
        //   > quoted
        //   > ```
        //   normal text
        //
        // Surprising resolution (flag off): the top-level ``` on line 1 pairs with the ``` on
        // line 2 *across* its "> " prefix, forming a CodeBlock over "```\n> ```" (content "\n> ").
        // Lines 3-4 then form a QuoteBlock — its own ``` on line 4 stays plain text (unclosed
        // within the quote, flag off) — and "normal text" is trailing plain text.
        auto input = R"(
```
> ```
> quoted
> ```
normal text
)";

        auto expected = R"(
Document [0,36)
  Paragraph [0,36)
    CodeBlock [0,9)
      Delimiter [0,3) "```"
      Text [3,6) "\n> "
      Delimiter [6,9) "```"
    Text [9,10) "\n"
    QuoteBlock [10,25)
      Delimiter [10,12) "> "
      Text [12,19) "quoted\n"
      Delimiter [19,21) "> "
      Text [21,25) "```\n"
    Text [25,36) "normal text"
)";
        QCOMPARE(d(QString(input).trimmed()),
                 QString::fromUtf8(expected).trimmed());
    }

    void topUnclosedFenceOverQuotedFence_formatUnclosedCodeFenceOn()
    {
        // Same snippet with formatUnclosedCodeFence on: identical to the flag-off case except
        // line 4's ``` (unclosed within the quote) is now formatted as a CodeBlock inside the
        // QuoteBlock. Line 1's fence still pairs with line 2's, so it is not treated as unclosed.
        Options uf;
        uf.formatUnclosedCodeFence = true;
        auto input = R"(
```
> ```
> quoted
> ```
normal text
)";

        auto expected = R"(
Document [0,36)
  Paragraph [0,36)
    CodeBlock [0,9)
      Delimiter [0,3) "```"
      Text [3,6) "\n> "
      Delimiter [6,9) "```"
    Text [9,10) "\n"
    QuoteBlock [10,25)
      Delimiter [10,12) "> "
      Text [12,19) "quoted\n"
      Delimiter [19,21) "> "
      CodeBlock [21,25)
        Delimiter [21,24) "```"
        Text [24,25) "\n"
    Text [25,36) "normal text"
)";
        QCOMPARE(d(QString(input).trimmed(), uf),
                 QString::fromUtf8(expected).trimmed());
    }

    void unclosedFence_withoutFlag()
    {
        // Without the flag, an unclosed fence is plain text.
        auto expected = R"(
Document [0,7)
  Paragraph [0,7)
    Text [0,7) "```code"
)";
        QCOMPARE(d("```code"),
                 QString::fromUtf8(expected).trimmed());
    }

    void dumpWithoutRanges()
    {
        auto expected = R"(
Document
  Paragraph
    Text "Some "
    Strong
      Delimiter "**"
      Text "bold"
      Delimiter "**"
    Text " text"
)";
        QCOMPARE(dump(parse("Some **bold** text"), false),
                 QString::fromUtf8(expected).trimmed());
    }

    // ── textual mentions (status-go grammar) ────────────────────────────────────

    // "@0x04" + 128 hex → a Mention leaf carrying the pub key; the "@…" text is not a child.
    void mentionUncompressed()
    {
        const QString key = QStringLiteral("0x04") + QString(128, QLatin1Char('a'));
        const int mEnd = 3 + 1 + int(key.size()); // "hi " + "@" + key
        const int docEnd = mEnd + 1;              // + "!"
        const QString expected = QStringLiteral(
            "Document [0,%1)\n"
            "  Paragraph [0,%1)\n"
            "    Text [0,3) \"hi \"\n"
            "    Mention [3,%2) \"%3\"\n"
            "    Text [%2,%1) \"!\"").arg(docEnd).arg(mEnd).arg(key);
        QCOMPARE(d("hi @" + key + "!"), expected);
    }

    // The only supported system tag: everyone (0x00001).
    void mentionEveryone()
    {
        auto expected = R"(
Document [0,12)
  Paragraph [0,12)
    Mention [0,8) "0x00001"
    Text [8,12) " all"
)";
        QCOMPARE(d("@0x00001 all"), QString::fromUtf8(expected).trimmed());
    }

    // A mention may sit mid-text and be closed by end-of-text or a punctuation terminator.
    void mentionTerminators()
    {
        QVERIFY(d("@0x00001").contains(QLatin1String("Mention [0,8) \"0x00001\"")));   // eol
        QVERIFY(d("@0x00001.").contains(QLatin1String("Mention [0,8) \"0x00001\""))); // '.'
        QVERIFY(d("say @0x00001, ok").contains(QLatin1String("Mention [4,12) \"0x00001\"")));
        // other punctuation directly after the tag closes it too
        QVERIFY(d("(@0x00001)").contains(QLatin1String("Mention [1,9) \"0x00001\"")));
        QVERIFY(d("@0x00001's").contains(QLatin1String("Mention [0,8) \"0x00001\"")));
        QVERIFY(d("@0x00001-team").contains(QLatin1String("Mention [0,8) \"0x00001\"")));
    }

    // Anything but a letter or a digit may directly follow a public key:
    // the chat input sends a pill as "@0x…" glued to the next typed char (#23430, #23380).
    void mentionUncompressedFollowedByNonWord_data()
    {
        QTest::addColumn<QString>("before");
        QTest::addColumn<QString>("after");

        QTest::newRow("closing paren") << "(" << ")";
        QTest::newRow("apostrophe s") << "" << "'s reply";
        QTest::newRow("typographic apostrophe") << "" << QString::fromUtf8("’s");
        QTest::newRow("bracket") << "[" << "]";
        QTest::newRow("double quote") << "\"" << "\"";
        QTest::newRow("dash") << "" << "-ish";
        QTest::newRow("slash") << "" << "/bob";
        QTest::newRow("underscore") << "" << "_x";
        QTest::newRow("emoji") << "" << QString::fromUtf8("\U0001F600");
        QTest::newRow("whitespace") << "" << " ok";
        QTest::newRow("eol") << "hi " << "";
    }

    void mentionUncompressedFollowedByNonWord()
    {
        QFETCH(QString, before);
        QFETCH(QString, after);

        const QString key = QStringLiteral("0x04") + QString(128, QLatin1Char('b'));
        const qsizetype start = before.size();
        const qsizetype end = start + 1 + key.size();
        const QString expected = QStringLiteral("Mention [%1,%2) \"%3\"").arg(start).arg(end).arg(key);

        const QString tree = d(before + "@" + key + after);
        QVERIFY2(tree.contains(expected), qPrintable(tree));
        if (!after.isEmpty())
            QVERIFY2(tree.contains(QStringLiteral("Text [%1,").arg(end)), qPrintable(tree));
    }

    // An id directly followed by a letter or a digit (any script) is plain text, so a longer
    // word or hex run (e.g. an address starting with the everyone tag) is never cut into a mention.
    void mentionRejectsFollowingLetterOrDigit_data()
    {
        QTest::addColumn<QString>("after");

        QTest::newRow("letter") << "s";
        QTest::newRow("letters") << "xyz";
        QTest::newRow("digit") << "2";
        QTest::newRow("hex") << "f3a9c";
        QTest::newRow("uppercase hex") << "F";
        QTest::newRow("long hex") << QString(125, QLatin1Char('a'));
        QTest::newRow("non-ASCII letter") << QString::fromUtf8("ś");
        QTest::newRow("non-ASCII digit") << QString::fromUtf8("\u0663");
        QTest::newRow("non-BMP letter") << QString::fromUtf8("\U00010400");
    }

    void mentionRejectsFollowingLetterOrDigit()
    {
        QFETCH(QString, after);

        const QString key = QStringLiteral("0x04") + QString(128, QLatin1Char('b'));
        for (const QString& id : {key, QStringLiteral("0x00001")}) {
            const QString tree = d("see @" + id + after);
            QVERIFY2(!tree.contains(QLatin1String("Mention")), qPrintable(tree));
        }
    }

    // A mention wins over an ENS name / address that would start inside it, but a URL wins
    // over a mention.
    void mentionBeforeWalletLinks()
    {
        const QString key = QStringLiteral("0x04") + QString(128, QLatin1Char('a'));
        const QString mention = QStringLiteral("Mention [0,133) \"%1\"").arg(key);

        QString tree = d("@" + key + "-fan.eth");
        QVERIFY2(tree.contains(mention), qPrintable(tree));
        QVERIFY2(!tree.contains(QLatin1String("WalletLink")), qPrintable(tree));

        tree = d("@0x00001-fan.eth");
        QVERIFY2(tree.contains(QLatin1String("Mention [0,8) \"0x00001\"")), qPrintable(tree));
        QVERIFY2(!tree.contains(QLatin1String("WalletLink")), qPrintable(tree));

        // a separate ENS name next to a mention is still linked
        tree = d("@" + key + " bob.eth");
        QVERIFY2(tree.contains(mention), qPrintable(tree));
        QVERIFY2(tree.contains(QLatin1String("WalletLink [134,141)")), qPrintable(tree));

        // an address starting with the everyone tag is an address, not a mention
        tree = d("@0x00001" + QString(35, QLatin1Char('a')));
        QVERIFY2(tree.contains(QLatin1String("WalletLink [1,43)")), qPrintable(tree));
        QVERIFY2(!tree.contains(QLatin1String("Mention")), qPrintable(tree));

        tree = d("https://status.app/@" + key);
        QVERIFY2(!tree.contains(QLatin1String("Mention")), qPrintable(tree));
    }

    // Two pills typed back to back are both recognised.
    void mentionAdjacentMentions()
    {
        const QString a = QStringLiteral("0x04") + QString(128, QLatin1Char('a'));
        const QString b = QStringLiteral("0x04") + QString(128, QLatin1Char('b'));
        const QString tree = d("@" + a + "@" + b + "@0x00001");
        QVERIFY2(tree.contains(QStringLiteral("Mention [0,133) \"%1\"").arg(a)), qPrintable(tree));
        QVERIFY2(tree.contains(QStringLiteral("Mention [133,266) \"%1\"").arg(b)), qPrintable(tree));
        QVERIFY2(tree.contains(QStringLiteral("Mention [266,274) \"0x00001\"")), qPrintable(tree));
    }

    // Shapes that must NOT be recognised as mentions.
    void mentionRejectsNonMentions()
    {
        QVERIFY(!d("@alice").contains(QLatin1String("Mention")));    // plain name
        QVERIFY(!d("@0x1234").contains(QLatin1String("Mention")));   // too short
        // "everyone" (0x00001) is the only system tag; other short ids are plain text
        QVERIFY(!d("@0x00000 ").contains(QLatin1String("Mention")));
        QVERIFY(!d("@0x00002 ").contains(QLatin1String("Mention")));
        QVERIFY(!d("@0x12345").contains(QLatin1String("Mention")));
        QVERIFY(!d("(@0x12345)").contains(QLatin1String("Mention")));
        QVERIFY(!d("@0x12345abc").contains(QLatin1String("Mention")));
        // a key must start with 0x04 (SEC1 uncompressed)
        QVERIFY(!d("@0x05" + QString(128, QLatin1Char('a'))).contains(QLatin1String("Mention")));
        // a truncated/uppercase key is not misread as a mention
        QVERIFY(!d("@0x04123abcdef").contains(QLatin1String("Mention")));
        QVERIFY(!d("@0x04123" + QString(125, QLatin1Char('A'))).contains(QLatin1String("Mention")));
    }

    // Mentions are not detected inside inline code or fenced code blocks.
    void mentionNotInCode()
    {
        QVERIFY(!d("`@0x00001`").contains(QLatin1String("Mention")));
        QVERIFY(!d("```\n@0x00001\n```").contains(QLatin1String("Mention")));
    }

    void isOnlyEmojiDetection()
    {
        QVERIFY(isOnlyEmoji(QString::fromUtf8("\U0001F600\U0001F600")));       // two emojis
        QVERIFY(isOnlyEmoji(QString::fromUtf8("  \U0001F600 \U0001F600  ")));  // whitespace around
        QVERIFY(isOnlyEmoji(QString::fromUtf8("\U0001F600\n\U0001F600")));     // line break between

        QVERIFY(!isOnlyEmoji(QString::fromUtf8("\U0001F600 hi"))); // emoji + text
        QVERIFY(!isOnlyEmoji(QStringLiteral("hi")));               // text only
        QVERIFY(!isOnlyEmoji(QString()));                          // empty
        QVERIFY(!isOnlyEmoji(QStringLiteral("   ")));              // whitespace only
        QVERIFY(!isOnlyEmoji(QStringLiteral("@0x1234")));          // mention-like text
    }

    // A bare wallet address and a bare ENS name each become a WalletLink node whose
    // destination is the raw match (the "//send-via-personal-chat//" prefix is added by
    // the HTML renderer, not stored in the AST) with a Text child covering the same range.
    void walletLink()
    {
        auto address = R"(
Document [0,42)
  Paragraph [0,42)
    WalletLink [0,42) "0x1234567890abcdef1234567890abcdef12345678"
      Text [0,42) "0x1234567890abcdef1234567890abcdef12345678"
)";
        QCOMPARE(d("0x1234567890abcdef1234567890abcdef12345678"),
                 QString::fromUtf8(address).trimmed());

        auto ens = R"(
Document [0,9)
  Paragraph [0,9)
    WalletLink [0,9) "alice.eth"
      Text [0,9) "alice.eth"
)";
        QCOMPARE(d("alice.eth"),
                 QString::fromUtf8(ens).trimmed());
    }

    // Detection matches the legacy behavior exercised by tst_StatusMessage's
    // test_different_address_formats, plus cases proving addresses/ENS names are NOT
    // detected inside inline code spans or fenced code blocks.
    void walletLinkDetection_data()
    {
        QTest::addColumn<QString>("text");
        QTest::addColumn<int>("expected");

        // ── wallet addresses ──
        QTest::newRow("addr valid")
            << "0x1234567890abcdef1234567890abcdef12345678" << 1;
        QTest::newRow("addr three")
            << "0x1234567890abcdef1234567890abcdef12345678, "
               "0x16437e05858c1a34f0ae63c9ca960d61a5583d5e, "
               "0x75d5673fc25bb4993ea1218d9d415487c3656853" << 3;
        QTest::newRow("addr mixed case")
            << "0xAbCdEf1234567890abcdef1234567890AbCdEf12" << 1;
        QTest::newRow("addr too short") << "0x123" << 0;
        QTest::newRow("addr no 0x")     << "1234567890abcdef1234567890abcdef12345678" << 0;

        // ── ENS names ──
        QTest::newRow("ens stateofus")    << "qwerty.stateofus.eth" << 1;
        QTest::newRow("ens alice")        << "alice.eth" << 1;
        QTest::newRow("ens bob")          << "bob.eth" << 1;
        QTest::newRow("ens subdomain")    << "sub.alice.eth" << 1;
        QTest::newRow("ens bob sub")      << "bob.stateofus.eth" << 1;
        QTest::newRow("ens multi sub")    << "ens.sub.sub.eth" << 1;
        QTest::newRow("dns com")          << "example.com" << 0;
        QTest::newRow("dns xyz")          << "another.example.xyz" << 0;
        QTest::newRow("dns io")           << "my-site.io" << 0;
        QTest::newRow("ens-like suffix")  << "invalid.ethaddress" << 0;
        QTest::newRow("ens invalid tld")  << "bob.eth.invalid" << 0;

        // ── mixed in sentences ──
        QTest::newRow("sentence addr+ens")
            << "My wallet is 0x1234567890abcdef1234567890abcdef12345678, and my ENS is alice.eth." << 2;
        QTest::newRow("sentence ens+addr")
            << "You can find me at bob.eth or contact me via 0xAbCdEf1234567890abcdef1234567890AbCdEf12." << 2;
        QTest::newRow("sentence invalid addr valid ens")
            << "Invalid address: 0x12345 and valid ENS: sub.alice.eth." << 1;
        QTest::newRow("sentence dns + invalid addr")
            << "Check 0x123GHIJKLMNOPQRSTUVWXYZ and visit example.com." << 0;
        QTest::newRow("four mixed")
            << "0x1234567890abcdef1234567890abcdef12345678, qwerty.stateofus.eth,  "
               "0x16437e05858c1a34f0ae63c9ca960d61a5583d5e, 0x75d5673fc25bb4993ea1218d9d415487c3656853" << 4;

        // ── not detected inside code (spans or blocks) ──
        QTest::newRow("addr in code span") << "`0x1234567890abcdef1234567890abcdef12345678`" << 0;
        QTest::newRow("ens in code span")  << "`alice.eth`" << 0;
        QTest::newRow("addr in code block")
            << "```\n0x1234567890abcdef1234567890abcdef12345678\n```" << 0;
        QTest::newRow("addr code + plain")
            << "`0x1234567890abcdef1234567890abcdef12345678` and "
               "0x16437e05858c1a34f0ae63c9ca960d61a5583d5e" << 1;
    }

    void walletLinkDetection()
    {
        QFETCH(QString, text);
        QFETCH(int, expected);
        QCOMPARE(countNodes(parse(text), NodeKind::WalletLink), expected);
    }
};

QTEST_GUILESS_MAIN(TestMarkdownParser)
#include "tst_markdownparser.moc"
