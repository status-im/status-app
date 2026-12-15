#pragma once

#include "StatusQ/markdownast.h"

#include <QString>

namespace Markdown {

struct Options {
    // When true, an unclosed ``` fence formats everything after it as a code
    // block (and suppresses emphasis there).
    bool formatUnclosedCodeFence = false;

    // When true (default), auto-detect http(s) and status-app URLs and emit Link nodes.
    bool detectLinks = true;
};

// Parses `text` into a Document-rooted AST according to the simplified markdown
// dialect used by the chat input. Emphasis, code spans and links may span
// multiple lines. Pure function, no Qt GUI dependencies.
Node parse(const QString& text, const Options& options = {});

// The length of the bare link `text` starts with, as parse() detects links, or
// 0 when it doesn't start with one.
qsizetype bareLinkLength(QStringView text);

// Whether a letter or a digit (any script) starts at `pos`; same classes as status-go's
// unicode.IsLetter / unicode.IsDigit. Directly after a mention id, it makes the id plain text.
bool isLetterOrDigitAt(QStringView text, qsizetype pos);

// Returns the start position of the first unclosed ``` triple-backtick run, or
// -1 if every fence is paired. Independent of Options::formatUnclosedCodeFence.
qsizetype findUnclosedCodeFence(const QString& text);

} // namespace Markdown
