import std/strutils

proc isEthSecondLevelName*(name: string): bool =
  let labels = name.toLowerAscii().split('.')
  return labels.len == 2 and labels[0].len > 0 and labels[1] == "eth"
