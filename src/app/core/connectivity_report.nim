## What the app reports to status-go (ConnectionChange) for the OS network state.

import std/options

type
  NetworkReachability* {.pure.} = enum
    Unknown, Disconnected, Local, Site, Online

  NetworkTransport* {.pure.} = enum
    Unknown, Ethernet, Cellular, WiFi, Bluetooth

  ConnectivityReport* = object
    connectionType*: string
    expensive*: bool

proc connectivityReport*(reachability: NetworkReachability, transport: NetworkTransport, metered: bool,
    last = none(ConnectivityReport)): ConnectivityReport =
  ## Only Disconnected is offline: Unknown is what some backends report when
  ## they cannot tell (e.g. NetworkManager without its connectivity check), and
  ## treating it as offline would hold outgoing messages indefinitely. After
  ## Disconnected it is no sign of a network either: NetworkManager reports it
  ## while connecting, so `last` stays offline until there is one.
  let stillOffline = reachability == NetworkReachability.Unknown and
    last.isSome and last.get.connectionType == "none"
  if reachability == NetworkReachability.Disconnected or stillOffline:
    return ConnectivityReport(connectionType: "none", expensive: false)
  let connectionType =
    case transport
    of NetworkTransport.Cellular: "cellular"
    of NetworkTransport.WiFi, NetworkTransport.Ethernet: "wifi"
    else: "unknown"
  ConnectivityReport(connectionType: connectionType, expensive: metered or transport == NetworkTransport.Cellular)

proc takeIfChanged*(last: var Option[ConnectivityReport], next: ConnectivityReport): Option[ConnectivityReport] =
  if last == some(next):
    return none(ConnectivityReport)
  last = some(next)
  some(next)
