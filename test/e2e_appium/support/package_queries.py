"""What the Android package and shortcut services say about an app, read
through `adb shell` as the share sheet and the launcher read them.

Each parser accepts only the output shapes it knows and raises on anything
else, so a changed or failed command can never read as "nothing found".
"""

import re
from dataclasses import dataclass, field

_ACTIVITIES_FOUND = re.compile(r"^(\d+) activities found:$")
_NO_ACTIVITIES = "No activities found"
_COMPONENT = re.compile(r"^\s+([A-Za-z0-9_.]+)/([A-Za-z0-9_.$]+)$")

# ShortcutManager match flags, as `cmd shortcut get-shortcuts --flags` takes them.
SHORTCUTS_MANIFEST = 1
SHORTCUTS_DYNAMIC = 2
SHORTCUTS_PINNED = 4
SHORTCUTS_CACHED = 8


def _shell(driver, command: str, args: list[str]) -> str:
    output = driver.execute_script("mobile: shell", {"command": command, "args": args})
    if output is None:
        raise RuntimeError(f"`{command} {' '.join(args)}` returned nothing")
    return output


def sdk_level(driver) -> str:
    """The device's API level, as `getprop ro.build.version.sdk` gives it."""
    return _shell(driver, "getprop", ["ro.build.version.sdk"]).strip()


def packages_resolving(driver, action: str, mime_type: str) -> list[str]:
    """Packages whose activities match an intent with this action and type, as
    the share sheet asks the package manager for its app targets: only
    activities that accept the default category, as with MATCH_DEFAULT_ONLY."""
    args = [
        "package", "query-activities", "--brief",
        "-a", action, "-c", "android.intent.category.DEFAULT", "-t", mime_type,
    ]
    lines = [line.rstrip() for line in _shell(driver, "cmd", args).splitlines() if line.strip()]
    if not lines:
        raise RuntimeError(f"No output from `cmd {' '.join(args)}`")
    if lines[0].strip() == _NO_ACTIVITIES:
        return []
    header = _ACTIVITIES_FOUND.match(lines[0].strip())
    if not header:
        raise RuntimeError(f"Unexpected `cmd {' '.join(args)}` output: {lines[0]!r}")
    packages = [m.group(1) for m in map(_COMPONENT.match, lines[1:]) if m]
    if len(packages) != int(header.group(1)):
        raise RuntimeError(
            f"`cmd {' '.join(args)}` said {header.group(1)} activities but listed {len(packages)}: {lines!r}"
        )
    return packages


@dataclass
class Shortcut:
    id: str
    flags: str
    short_label: str | None = None
    long_label: str | None = None
    categories: set[str] = field(default_factory=set)
    has_persons: bool = False
    intents: str = ""


def _field(block: str, name: str) -> str | None:
    match = re.search(rf"^\s*{name}=(.*)$", block, re.MULTILINE)
    return match.group(1).strip() if match else None


def _label(raw: str | None) -> str | None:
    if raw is None:
        return None
    text = raw.split(", resId=", 1)[0]
    return None if text == "null" else text


def _categories(raw: str | None) -> set[str]:
    # The dump prints "categories=null" for none; a missing field is a format change.
    if raw is None:
        raise RuntimeError("Shortcut has no categories field")
    if raw == "null":
        return set()
    if not (raw.startswith("{") and raw.endswith("}")):
        raise RuntimeError(f"Unexpected shortcut categories field: {raw!r}")
    return {c.strip() for c in raw[1:-1].split(",") if c.strip()}


def _persons(raw: str | None) -> bool:
    if raw in (None, "null", "[]"):
        return False
    if raw.startswith("[") and raw.endswith("]"):
        return True
    raise RuntimeError(f"Unexpected shortcut persons field: {raw!r}")


def shortcuts(driver, package: str, flags: int) -> list[Shortcut]:
    """The package's shortcuts that match the flags, as launchers and the share
    sheet get them from the shortcut service."""
    args = ["shortcut", "get-shortcuts", "--flags", str(flags), package]
    output = _shell(driver, "cmd", args)
    lines = [line for line in output.splitlines() if line.strip()]
    if not lines or lines[-1].strip() != "Success":
        raise RuntimeError(f"`cmd {' '.join(args)}` did not end in Success: {output!r}")
    body = "\n".join(lines[:-1])
    if not body.strip():
        return []
    blocks = re.split(r"(?m)^(?=ShortcutInfo \{)", body)
    if blocks[0].strip():
        raise RuntimeError(f"Unexpected text before the first shortcut: {blocks[0]!r}")
    result = []
    for block in blocks[1:]:
        head = re.match(r"ShortcutInfo \{id=([^,]+), flags=(\S+)", block)
        if not head:
            raise RuntimeError(f"Unexpected shortcut block: {block[:200]!r}")
        result.append(Shortcut(
            id=head.group(1),
            flags=head.group(2),
            short_label=_label(_field(block, "shortLabel")),
            long_label=_label(_field(block, "longLabel")),
            categories=_categories(_field(block, "categories")),
            has_persons=_persons(_field(block, "persons")),
            intents=_field(block, "intents") or "",
        ))
    return result
