#pragma once

#include "StatusQ/markdownast.h"
#include "StatusQ/spellchecker.h"

#include <QAbstractListModel>
#include <QColor>
#include <QQmlParserStatus>
#include <QSet>
#include <QQuickTextDocument>
#include <QSyntaxHighlighter>
#include <QTextCharFormat>
#include <QVariantList>
#include <QVariantMap>
#include <QVector>

class ChatInputLinksModel : public QAbstractListModel {
    Q_OBJECT
public:
    struct LinkItem { int start; int length; QString text; };
    enum Roles { TextRole = Qt::UserRole + 1, StartRole, LengthRole };

    explicit ChatInputLinksModel(QObject* parent = nullptr);
    int rowCount(const QModelIndex& parent = {}) const override;
    QVariant data(const QModelIndex& index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;
    void setLinks(const QVector<LinkItem>& links);
    const QVector<LinkItem>& links() const { return m_links; }

private:
    QVector<LinkItem> m_links;
};

// The inline links of the document, one row per inline link. Rows are reset only
// when the inline links change; an inline link that just moves keeps its row and gets its new
// position, so its overlay stays.
class ChatInputInlineLinksModel : public QAbstractListModel {
    Q_OBJECT
public:
    struct InlineLinkItem {
        int position;
        QString url;
        bool operator==(const InlineLinkItem& other) const {
            return position == other.position && url == other.url;
        }
    };
    enum Roles { PositionRole = Qt::UserRole + 1, UrlRole };

    explicit ChatInputInlineLinksModel(QObject* parent = nullptr);
    int rowCount(const QModelIndex& parent = {}) const override;
    QVariant data(const QModelIndex& index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;
    void setInlineLinks(const QVector<InlineLinkItem>& links);
    const QVector<InlineLinkItem>& inlineLinks() const { return m_inlineLinks; }

private:
    QVector<InlineLinkItem> m_inlineLinks;
};

class ChatInputMentionsModel : public QAbstractListModel {
    Q_OBJECT
public:
    struct MentionItem { int position; QString name; QString pubKey; };
    enum Roles { PositionRole = Qt::UserRole + 1, NameRole, PubKeyRole };

    explicit ChatInputMentionsModel(QObject* parent = nullptr);
    int rowCount(const QModelIndex& parent = {}) const override;
    QVariant data(const QModelIndex& index, int role) const override;
    QHash<int, QByteArray> roleNames() const override;
    void setMentions(const QVector<MentionItem>& mentions);

private:
    QVector<MentionItem> m_mentions;
};

class ChatInputHighlighter : public QSyntaxHighlighter
{
    Q_OBJECT
    Q_PROPERTY(QQuickTextDocument* quickTextDocument
               READ quickTextDocument WRITE setQuickTextDocument
               NOTIFY quickTextDocumentChanged)
    Q_PROPERTY(QColor codeBackground
               READ codeBackground WRITE setCodeBackground
               NOTIFY codeBackgroundChanged)
    Q_PROPERTY(QColor delimiterColor
               READ delimiterColor WRITE setDelimiterColor
               NOTIFY delimiterColorChanged)
    Q_PROPERTY(QColor linkColor
               READ linkColor WRITE setLinkColor
               NOTIFY linkColorChanged)
    Q_PROPERTY(QColor quoteTextColor
               READ quoteTextColor WRITE setQuoteTextColor
               NOTIFY quoteTextColorChanged)
    Q_PROPERTY(QColor textColor
               READ textColor WRITE setTextColor
               NOTIFY textColorChanged)
    Q_PROPERTY(QColor spellCheckUnderlineColor
               READ spellCheckUnderlineColor WRITE setSpellCheckUnderlineColor
               NOTIFY spellCheckUnderlineColorChanged)
    Q_PROPERTY(bool formatUnclosedCodeFence
               READ formatUnclosedCodeFence WRITE setFormatUnclosedCodeFence
               NOTIFY formatUnclosedCodeFenceChanged)
    Q_PROPERTY(bool fullLineHeightEmojis
               READ fullLineHeightEmojis WRITE setFullLineHeightEmojis
               NOTIFY fullLineHeightEmojisChanged)
    // When false, nothing creates mention pills: insertMention is a no-op, pasting the private
    // clipboard MIME inserts each mention as its name and setTextWithMentions keeps "@0x…" as
    // text. Inline links are unaffected.
    Q_PROPERTY(bool mentionsEnabled
               READ mentionsEnabled WRITE setMentionsEnabled
               NOTIFY mentionsEnabledChanged)
    Q_PROPERTY(QAbstractListModel* linksModel READ linksModel CONSTANT)
    Q_PROPERTY(QAbstractListModel* mentionsModel READ mentionsModel CONSTANT)
    Q_PROPERTY(QAbstractListModel* inlineLinksModel READ inlineLinksModel CONSTANT)
    // Bumped when the embedded objects may have moved or resized while the
    // text area's size stayed the same, so overlays placed by
    // positionToRectangle() can follow. Bumped on the next event-loop pass
    // after the change (scheduleLayoutRevision()), once per pass.
    Q_PROPERTY(int layoutRevision READ layoutRevision NOTIFY layoutRevisionChanged)
    Q_PROPERTY(SpellChecker* spellChecker READ spellChecker CONSTANT)

public:
    explicit ChatInputHighlighter(QObject* parent = nullptr);

    SpellChecker* spellChecker() const { return m_spellChecker; }
    Q_INVOKABLE QVariantMap replaceSpellingSuggestion(const QString& replacement,
                                                      int selectionStart, int selectionEnd);

    QQuickTextDocument* quickTextDocument() const;
    void setQuickTextDocument(QQuickTextDocument*);

    QColor codeBackground() const;
    void setCodeBackground(QColor color);

    QColor delimiterColor() const;
    void setDelimiterColor(QColor color);

    QColor linkColor() const;
    void setLinkColor(QColor color);

    QColor quoteTextColor() const;
    void setQuoteTextColor(QColor color);

    QColor textColor() const;
    void setTextColor(QColor color);

    QColor spellCheckUnderlineColor() const;
    void setSpellCheckUnderlineColor(const QColor& color);

    bool formatUnclosedCodeFence() const;
    void setFormatUnclosedCodeFence(bool enabled);

    bool fullLineHeightEmojis() const;
    void setFullLineHeightEmojis(bool enabled);

    bool mentionsEnabled() const;
    void setMentionsEnabled(bool enabled);

    QAbstractListModel* linksModel() const;
    QAbstractListModel* mentionsModel() const;
    QAbstractListModel* inlineLinksModel() const;
    int layoutRevision() const { return m_layoutRevision; }

    // Replaces bare links with inline links, all of them as one undo step.
    // `links` is [{start, length, text}] as currentLinks() returns them, `text`
    // being the link's URL. A link whose range no longer holds that URL is left
    // as it is. Undo puts the caret back at `caret`. With `joinPrevious` the change is
    // part of the previous undo step, so undo takes both back. Returns the
    // number of inline links inserted.
    Q_INVOKABLE int insertInlineLinks(const QVariantList& links, int caret = -1,
                                      bool joinPrevious = false);

    // Turns the inline link at `position` back into its URL text, as one undo step.
    // Returns the position after the URL, -1 if there is no chip, or -2 if expansion
    // would exceed characterLimit.
    Q_INVOKABLE int expandInlineLink(int position, int characterLimit);

    // The URL of the inline link at `position`, or "" when there is none.
    Q_INVOKABLE QString inlineLinkAt(int position) const;

    // The laid-out width of the character at `position`, measured on its own
    // line, so an object followed by a line break still has its width. Used to
    // size the mention and inline link overlays.
    Q_INVOKABLE qreal objectWidthAt(int position) const;

    // Sets the width the inline links of `url` take, as their overlay measures it.
    //
    // An inline link is one U+FFFC character, and the text is laid out with the
    // width its InlineLinkTextObject reports. Only the QML overlay knows how wide
    // the link has to be (its label, icons, font and padding), so the width goes
    // from QML to C++ and back:
    //  1. A row in inlineLinksModel creates the overlay, which measures the
    //     width of its whole label and passes it here.
    //  2. It's stored per URL and the inline links of that URL are laid out
    //     again (markContentsDirty: no undo step, the text stays the same).
    //  3. InlineLinkTextObject::intrinsicSize() reads the stored width. Until the
    //     overlay has passed one, the link is as wide as its URL.
    //  4. layoutRevision changes, so the overlays read their place and width
    //     again (positionToRectangle(), objectWidthAt()).
    // The overlay measures its label alone, so its width doesn't feed back into
    // the measurement. A width is dropped once no inline link has its URL.
    Q_INVOKABLE void setInlineLinkWidth(const QString& url, qreal width);

    // The links detected in the document, [{text, start, length}], as in linksModel.
    Q_INVOKABLE QVariantList currentLinks() const;

    // Inserts a mention (an embedded object) carrying `name`/`pubKey` at `position`.
    Q_INVOKABLE void insertMention(int position, const QString& name,
                                   const QString& pubKey);

    // Replaces `[start, end)` with `text`; the removal and the insertion form a single undo step.
    Q_INVOKABLE void replaceText(int start, int end, const QString& text);

    // A mention directly followed by a letter or a digit is sent as plain text (the raw key),
    // so the editor keeps the two apart with a space.
    // True when inserting `text` at `position` would glue it to the mention before it.
    Q_INVOKABLE bool needsSpaceAfterMention(int position, const QString& text) const;
    // True when removing `[start, end)` would glue the text after it to the mention before it.
    Q_INVOKABLE bool removalGluesToMention(int start, int end) const;

    // The other end of what the text control removes from `position`, without a selection, for
    // `standardKey`: Delete, DeleteStartOfWord or DeleteEndOfWord (QKeySequence::StandardKey).
    Q_INVOKABLE int deletionTarget(int position, int standardKey) const;

    // Copies `[start, end)` to the clipboard in two forms: a custom MIME that rebuilds
    // mentions verbatim when pasted back into the editor, and plain text (each mention as
    // its name) for pasting into other applications.
    Q_INVOKABLE void copySelectionToClipboard(int start, int end) const;

    // Pastes the clipboard at the caret (replacing `[selectionStart, selectionEnd)` first).
    // The custom MIME restores mentions and, when enabled, inline links as objects.
    // With `spaceLink`, plain text that is a single URL is pasted trimmed, with a space
    // before and after it unless whitespace, or the start of a line before it, is there
    // already, so the link stands apart from the text around it.
    // Returns the inserted length, or -1 if the paste would exceed the limit.
    Q_INVOKABLE int pasteFromClipboard(int start, int end, int characterLimit,
                                       bool spaceLink, bool inlineLinksEnabled);

    // True when the whole trimmed `text` is exactly one auto-detected URL (a single full-span
    // link, no surrounding text, no bracket/paren characters). Used to decide whether a paste
    // over a selection should wrap it as a markdown link label.
    Q_INVOKABLE bool isSingleUrl(const QString& text) const;

    // True when `[start, end)` contains only plain text — no mention pills or paragraph/line
    // breaks. Guards the "wrap only clean text" rule for link paste.
    Q_INVOKABLE bool isPlainTextRange(int start, int end) const;

    // Wraps `[start, end)` as a markdown link label: inserts "[" at start and "](url)" at end,
    // preserving the selected text as the label, as a single undo step. The caller repositions
    // the caret (typically to just after the closing ")").
    Q_INVOKABLE void wrapSelectionInLink(int start, int end, const QString& url);

    // Returns the whole document as plain text, each mention pill rendered as its "@"+pubKey
    // wire form, each inline link as its URL and paragraph separators as '\n'. Inverse of
    // setTextWithMentions, which leaves links as text.
    Q_INVOKABLE QString sendableText() const;

    // Replaces the document with `text`, converting textual mentions ("@0x…", "@0x00001")
    // detected by the parser into mention pills. `names` maps pubKey → display name (the
    // system tag falls back to "everyone", unknown keys to the pub key itself).
    // The load starts a fresh undo/redo history: the replaced content is not reachable by undo.
    Q_INVOKABLE void setTextWithMentions(const QString& text, const QVariantMap& names = {});

    // Returns [{start, end, bold, italic, strikethrough}, ...] — for unit tests
    Q_INVOKABLE QVariantList parseFormats(const QString& text) const;

    // Returns [{start, end}, ...] for each matched delimiter run — for unit tests
    Q_INVOKABLE QVariantList parseDelimiters(const QString& text) const;

    // Returns [{start, end}, ...] for each matched code span content region — for unit tests
    Q_INVOKABLE QVariantList parseCodeSpans(const QString& text) const;

    // Returns [{text, start, length}, ...] for detected URLs — for unit tests
    Q_INVOKABLE QVariantList parseLinks(const QString& text) const;

    // Returns [{start, end}, ...] for each quote group — for unit tests
    Q_INVOKABLE QVariantList parseQuoteBlocks(const QString& text) const;

    // Returns true when `position` falls inside an unclosed ``` region in the document
    Q_INVOKABLE bool inUnclosedCodeFence(int position) const;

    // Returns {bold, italic, strikethrough} booleans for the given document position
    Q_INVOKABLE QVariantMap emphasisAt(int position) const;

    // Returns {bold, italic, strikethrough, quote, codeSpan, codeBlock} booleans describing which
    // formatting nodes contain the caret at `position`, derived from the cached AST (no reparse).
    // Unlike emphasisAt (per-character render bits), a node's full range — delimiters included —
    // counts as inside, using strict containment (node.start < position < node.end). So a caret
    // next to a delimiter (e.g. `*italics|*`) still reports the surrounding emphasis.
    Q_INVOKABLE QVariantMap nodeAt(int position) const;

    // Removes the formatting `kind` around `position` by deleting the delimiters of the AST node of
    // that kind strictly containing the caret (same containment rule as nodeAt), leaving the content
    // intact. `kind` is one of "bold", "italic", "strikethrough", "quote", "codeSpan", "codeBlock".
    // A no-op when the caret is not inside such a node. The whole strip is a single undo step and the
    // editor caret follows the deletions automatically.
    Q_INVOKABLE void removeFormatting(int position, const QString& kind);

    // Swaps the delimiters of the `fromKind` element around `position` for `toKind`'s, keeping the
    // content (e.g. a code span's single backticks → a code block's triple backticks). Finds the
    // `fromKind` AST node containing the caret (like removeFormatting) and, failing that, falls back
    // to the raw delimiter run flanking the caret (so a just-added empty "`|`" span still upgrades).
    // One undo step. Returns {selectionStart, selectionEnd} for the resulting content (equal ⇒ a
    // caret) so the editor can restore the selection; a no-op returns the input position unchanged.
    Q_INVOKABLE QVariantMap replaceFormatting(int position, const QString& fromKind,
                                              const QString& toKind);

    // Returns {bold, italic, strikethrough, codeSpan, codeBlock} booleans describing the formatting
    // implied by the delimiter run that immediately surrounds `position`, using only the local text
    // — no AST. The characters just before and after the caret must be the same delimiter char; its
    // run length maps to flags: "*" → italic (odd length) / bold (>= 2), "~" → strikethrough (>= 2),
    // "`" → codeSpan (1-2) / codeBlock (>= 3). E.g. "**|**" → bold, "***|***" → bold+italic, and
    // "```code *|* code```" → italic (context-free, ignoring the enclosing code block). All false
    // when the caret is not enclosed by a matching delimiter run.
    Q_INVOKABLE QVariantMap delimitersAt(int position) const;

    // delimitersAt generalized to a selection ([selectionStart, selectionEnd), "|B|" marking bounds).
    // First expands the context past every delimiter flanking the selection on both ends (so the
    // selection's own edge delimiters merge with the outer ones — "B *|*D**E|" expands to "**D**E").
    // Then returns {bold, italic, strikethrough, codeSpan, codeBlock, quote} for the formatting the
    // outermost delimiter char at each end denotes (its inward run, both ends the same char): so
    // "**|B|**" → bold, "***|B|***" → bold+italic, "**|B|*`*" → italic, "*|A`B`C|*" → italic (inner
    // backticks don't count), "~`~|A|~*~" → none. `quote` is the exception: it is not about
    // surrounding delimiters but true when every line the selection at least partially covers begins
    // with "> " (e.g. "> A |B| C" and "> A | C\n> D |" → quote; "> A | B\nC|" → not, C's line isn't).
    Q_INVOKABLE QVariantMap delimitersAtSelection(int selectionStart, int selectionEnd) const;

    // Removes the formatting `kind` accounts for across the selection — the counterpart to
    // delimitersAtSelection. For a delimiter kind ("bold"/"italic"/"strikethrough"/"codeSpan"/
    // "codeBlock") it strips that kind's share from the outermost run at each end of the expanded
    // context ("**|B|**" + "bold" → "B", "***|B|***" + "italic" → "**B**"). For "quote" it strips the
    // "> " prefix from every line the selection covers. A no-op when the kind is not present. Single
    // undo step.
    Q_INVOKABLE void removeDelimitersAtSelection(int selectionStart, int selectionEnd,
                                                 const QString& kind);

    // Adds the formatting `kind`. Selection and caret are handled uniformly (a caret is a zero-width
    // selection): for a delimiter kind ("bold"/"italic"/"strikethrough"/"codeSpan"/"codeBlock") it
    // wraps [selectionStart, selectionEnd) in that kind's delimiters (so a caret ends up between
    // them, "A|B" + bold → "A**|**B"). "quote" is the exception: it adds a "> " prefix to every line
    // the selection at least partially covers. Returns {selectionStart, selectionEnd} for where the
    // editor should place the caret/selection afterwards (the wrapped content, shifted past the
    // inserted delimiters). Single undo step.
    Q_INVOKABLE QVariantMap addFormatting(int selectionStart, int selectionEnd, const QString& kind);

    // Removes the delimiter chars for `kind` flanking the caret, using only the local text (mirrors
    // delimitersAt). `kind` is one of "bold", "italic", "strikethrough", "codeSpan", "codeBlock" and
    // is required to disambiguate stacked emphasis: on "***|***", "italic" strips one "*" each side
    // (→ "**|**") while "bold" strips two (→ "*|*"); the non-stacking kinds strip the whole run. A
    // no-op when `kind` is not present around the caret. Single undo step.
    Q_INVOKABLE void removeDelimitersAt(int position, const QString& kind);

    // Quote-editing queries (for the "> " continuation / deletion UX). All operate on
    // the live document and a fence-aware set of quote-line block starts.
    Q_INVOKABLE bool isInQuoteBlock(int position) const;        // block at pos is a quote line
    Q_INVOKABLE bool isQuoteContentStart(int position) const;   // pos == "> " end of a quote line
    Q_INVOKABLE bool isEmptyQuoteBlock(int position) const;     // quote line whose text is "> "
    Q_INVOKABLE bool isLineEndBeforeQuoteBlock(int position) const; // line end, next block is quote
    Q_INVOKABLE bool isBlockEmpty(int position) const;          // block at pos has empty text
    Q_INVOKABLE int  endOfPreviousBlock(int position) const;    // last position of the previous block
    Q_INVOKABLE int  snapToQuoteContent(int position) const;    // move pos out of the "> " prefix

    // Walks the cached AST for the node containing `position` and returns whether it falls
    // inside a code span or code block. Reuses the parsed tree (no reparse on caret moves).
    Q_INVOKABLE bool isInsideCode(int position) const;

signals:
    void quickTextDocumentChanged();
    void codeBackgroundChanged();
    void delimiterColorChanged();
    void linkColorChanged();
    void quoteTextColorChanged();
    void textColorChanged();
    void spellCheckUnderlineColorChanged();
    void formatUnclosedCodeFenceChanged();
    void fullLineHeightEmojisChanged();
    void mentionsEnabledChanged();
    void layoutRevisionChanged();
    // Emitted after linksModel and inlineLinksModel are refreshed for a changed text.
    void linksRefreshed();

protected:
    void highlightBlock(const QString& text) override;

private:
    SpellChecker* m_spellChecker;
    QTextCharFormat buildFormat(unsigned int bits) const;

    // Applies a hanging indent to quote-line blocks so wrapped lines align with
    // the quote content; resets non-quote blocks. `quoteLineStarts` holds the
    // document positions of each quote line's block start.
    void applyQuoteBlockFormats(const QSet<int>& quoteLineStarts);

    // Replaces mention objects and inline links that fall inside a code span/block with
    // their plain name or URL text. Runs queued (it edits the document), re-deriving
    // from the AST.
    void demoteObjectsInCode();

    // Fence-aware set of quote-line block-start positions for the current document.
    QSet<int> quoteLineStarts() const;

    // Returns the cached full-document AST, reparsing if the cache is stale (text/option
    // changed since it was last built in highlightBlock).
    const Markdown::Node& astForQuery() const;

    QQuickTextDocument* m_quickTextDocument{nullptr};
    QVector<unsigned int> m_flags; // per-document-character emphasis bits
    QString m_cachedText; // last full document text parsed into m_flags
    QString m_documentText;
    bool m_documentTextDirty{true};
    bool m_redoAvailable{false};
    mutable Markdown::Node m_ast;       // cached full-document AST (for position queries)
    mutable QString m_astText;          // document text the cached AST was parsed from
    mutable bool m_astValid{false};     // whether m_ast/m_astText are current
    QColor m_codeBackground{Qt::transparent};
    QColor m_delimiterColor{Qt::darkGray};
    QColor m_linkColor{Qt::blue};
    QColor m_quoteTextColor{}; // invalid = no quote-text dimming unless set
    QColor m_textColor{Qt::black};
    QColor m_spellCheckUnderlineColor{Qt::red};
    bool m_formatUnclosedCodeFence{false};
    bool m_fullLineHeightEmojis{true};
    bool m_mentionsEnabled{true};
    ChatInputLinksModel* m_linksModel{nullptr};
    ChatInputMentionsModel* m_mentionsModel{nullptr};
    ChatInputInlineLinksModel* m_inlineLinksModel{nullptr};
    QHash<QString, qreal> m_inlineLinkWidths;
    int m_layoutRevision{0};
    bool m_layoutRevisionPending{false};
    // The last id given to an embedded object (MentionTextObject::UniqueIdProperty).
    int m_objectCounter{0};

    int nextObjectId() { return ++m_objectCounter; }
    void scheduleLayoutRevision();
    // Drops the widths of URLs no inline link has any more.
    void pruneInlineLinkWidths();
};
