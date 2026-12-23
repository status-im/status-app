import std/[options, unittest]
import app/core/connectivity_report

suite "connectivity report for status-go":
  test "only a disconnected network is offline":
    check connectivityReport(NetworkReachability.Disconnected, NetworkTransport.WiFi, false) ==
      ConnectivityReport(connectionType: "none", expensive: false)
    for reachability in [NetworkReachability.Unknown, NetworkReachability.Local, NetworkReachability.Site, NetworkReachability.Online]:
      check connectivityReport(reachability, NetworkTransport.WiFi, false).connectionType == "wifi"

  test "the transport gives the connection type":
    check connectivityReport(NetworkReachability.Online, NetworkTransport.Ethernet, false).connectionType == "wifi"
    check connectivityReport(NetworkReachability.Online, NetworkTransport.Cellular, false).connectionType == "cellular"
    check connectivityReport(NetworkReachability.Online, NetworkTransport.Bluetooth, false).connectionType == "unknown"
    check connectivityReport(NetworkReachability.Online, NetworkTransport.Unknown, false).connectionType == "unknown"

  test "cellular or metered networks are expensive":
    check connectivityReport(NetworkReachability.Online, NetworkTransport.Cellular, false).expensive
    check connectivityReport(NetworkReachability.Online, NetworkTransport.WiFi, true).expensive
    check not connectivityReport(NetworkReachability.Online, NetworkTransport.WiFi, false).expensive

  test "a disconnected network stays offline until it is reachable again":
    # NetworkManager is Unknown to Qt while it connects.
    var last = none(ConnectivityReport)
    proc next(reachability: NetworkReachability): string =
      let report = connectivityReport(reachability, NetworkTransport.WiFi, false, last)
      discard takeIfChanged(last, report)
      report.connectionType
    check next(NetworkReachability.Unknown) == "wifi"
    check next(NetworkReachability.Disconnected) == "none"
    check next(NetworkReachability.Unknown) == "none"
    check next(NetworkReachability.Online) == "wifi"
    check next(NetworkReachability.Unknown) == "wifi"

  test "a report is sent only when it changes":
    var last = none(ConnectivityReport)
    let wifi = ConnectivityReport(connectionType: "wifi", expensive: false)
    check takeIfChanged(last, wifi) == some(wifi)
    check takeIfChanged(last, wifi).isNone
    let offline = ConnectivityReport(connectionType: "none", expensive: false)
    check takeIfChanged(last, offline) == some(offline)
