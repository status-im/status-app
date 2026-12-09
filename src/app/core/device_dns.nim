import std/os

const FALLBACK_MOBILE_NAMESERVER* = "8.8.8.8"

when defined(android) or defined(ios):
  proc statusq_deviceDnsServer(buf: cstring, size: cint): cint {.cdecl, importc: "statusq_deviceDnsServer".}

  proc deviceDnsServer*(): string =
    var buf = newString(64)
    let n = statusq_deviceDnsServer(buf.cstring, buf.len.cint)
    if n <= 0:
      return ""
    buf.setLen(n)
    buf
else:
  proc deviceDnsServer*(): string = ""

proc chooseMobileNameserver*(override, device: string): string =
  if override.len > 0: override
  elif device.len > 0: device
  else: FALLBACK_MOBILE_NAMESERVER

proc mobileWakuNameserver*(): string =
  ## WAKU_V2_NAMESERVER override, then the device's DNS server, then the public fallback.
  chooseMobileNameserver(getEnv("WAKU_V2_NAMESERVER"), deviceDnsServer())
