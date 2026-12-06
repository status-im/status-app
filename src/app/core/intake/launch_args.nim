## What a desktop launch hands over on the command line: the `--uri` link and
## the URLs or paths "Open with" passes: a `.desktop` entry's `%U` on Linux,
## the `"%1"` of a file type's open command on Windows.
## Each becomes one intake URL; a path becomes a percent-encoded file: URL, so
## it survives the single-instance line protocol and decodes back exactly.

import std/[os, strutils, uri]

proc fileUrlFromPath*(path: string): string =
  ## An absolute path as a file: URL, every segment percent-encoded.
  let slashed = when defined(windows): path.replace('\\', '/') else: path
  var segments = slashed.split('/')
  for segment in segments.mitems:
    let isDrive = segment.len == 2 and segment[1] == ':' and segment[0].isAlphaAscii
    if not isDrive:
      segment = encodeUrl(segment, usePlus = false)
  let encoded = segments.join("/")
  if encoded.startsWith("//"):
    # A network share, \\server\share\a.png: the server is the URL's host.
    "file:" & encoded
  elif encoded.startsWith("/"):
    "file://" & encoded
  else:
    "file:///" & encoded

proc launchUri*(arg, cwd: string): string =
  ## A URL is kept as given; a path (or a name that only looks like a URL but
  ## is a file here) becomes a file: URL, resolved against `cwd`.
  let path = absolutePath(arg, cwd)
  let scheme = parseUri(arg).scheme
  if scheme.len > 1 and not fileExists(path):
    return arg
  fileUrlFromPath(path)

proc launchUris*(uri: string, args: openArray[string], cwd: string): seq[string] =
  ## `--uri` first, then the positional arguments in order.
  if uri.len > 0:
    result.add(uri)
  for arg in args:
    if arg.len > 0:
      result.add(launchUri(arg, cwd))
