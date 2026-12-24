#!/usr/bin/env python3
"""Generates ui/i18n/qml_sr_Latn.ts from ui/i18n/qml_sr.ts by transliterating the translations."""
import re
from pathlib import Path

I18N_DIR = Path(__file__).resolve().parent.parent / "ui" / "i18n"

LETTERS = dict(zip("абвгдђежзијклмнопрстћуфхцчш", "abvgdđežzijklmnoprstćufhcčš"))
LETTERS.update({c.upper(): latin.upper() for c, latin in LETTERS.items()})
DIGRAPHS = {"љ": "lj", "њ": "nj", "џ": "dž"}


def transliterate(text):
    def digraph(match):
        letter = match[0]
        latin = DIGRAPHS[letter.lower()]
        if letter.islower():
            return latin
        before = text[match.start() - 1:match.start()]
        after = text[match.end():match.end() + 1]
        all_caps = after.isupper() or (before.isupper() and not after.islower())
        return latin.upper() if all_caps else latin.capitalize()  # ЊУЈОРК -> NJUJORK, Њујорк -> Njujork

    text = re.sub("[љњџЉЊЏ]", digraph, text)
    return "".join(LETTERS.get(c, c) for c in text)


def main():
    source = (I18N_DIR / "qml_sr.ts").read_text(encoding="utf-8")
    result = source.replace('language="sr"', 'language="sr_Latn"', 1)
    result = re.sub(r"<translation\b[^>]*>.*?</translation>", lambda m: transliterate(m[0]), result, flags=re.S)

    leftover = re.findall("[\u0400-\u04ff]+", result)
    if leftover:
        raise SystemExit(f"Not Serbian Cyrillic, fix in qml_sr.ts: {leftover}")

    (I18N_DIR / "qml_sr_Latn.ts").write_text(result, encoding="utf-8")


if __name__ == "__main__":
    main()
