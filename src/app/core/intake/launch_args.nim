## What a desktop launch hands over on the command line: the `--uri` link and
## the URLs or paths "Open with" passes: a `.desktop` entry's `%U` on Linux,
## the `"%1"` of a file type's open command on Windows.
## Each becomes one intake URL; a path becomes a percent-encoded file: URL, so
## it survives the single-instance line protocol and decodes back exactly.

import std/[os, uri]
import seaqt/qurl

proc fileUrlFromPath*(path: string): string =
  ## An absolute path as a percent-encoded file: URL; the server of a
  ## network share (`//server/share/a.png`) becomes the URL's host.
  cast[string](QUrl.fromLocalFile(path).toEncoded())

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
