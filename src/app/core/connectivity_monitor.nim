## Reports the OS network state to status-go for the app's whole lifetime,
## whatever the UI is doing and in privacy mode too: QNetworkInformation only
## asks the OS and sends no traffic of its own. Android reports from its
## status-go service process instead (StatusGoService).

import std/[json, options]
import chronicles
import status_go
import seaqt/qnetworkinformation

import app/core/connectivity_report

logScope:
  topics = "connectivity"

type ConnectivityMonitor* = ref object
  netinfo: QNetworkInformation
  reports: ptr Channel[ConnectivityReport]
  sender: Thread[ptr Channel[ConnectivityReport]]
  last: Option[ConnectivityReport]

proc toReachability(value: cint): NetworkReachability =
  case value
  of QNetworkInformationReachabilityEnum.Disconnected: NetworkReachability.Disconnected
  of QNetworkInformationReachabilityEnum.Local: NetworkReachability.Local
  of QNetworkInformationReachabilityEnum.Site: NetworkReachability.Site
  of QNetworkInformationReachabilityEnum.Online: NetworkReachability.Online
  else: NetworkReachability.Unknown

proc toTransport(value: cint): NetworkTransport =
  case value
  of QNetworkInformationTransportMediumEnum.Ethernet: NetworkTransport.Ethernet
  of QNetworkInformationTransportMediumEnum.Cellular: NetworkTransport.Cellular
  of QNetworkInformationTransportMediumEnum.WiFi: NetworkTransport.WiFi
  of QNetworkInformationTransportMediumEnum.Bluetooth: NetworkTransport.Bluetooth
  else: NetworkTransport.Unknown

proc sendToStatusGo(report: ConnectivityReport) =
  try:
    let response = status_go.connectionChange($(%*{"type": report.connectionType, "expensive": report.expensive}))
    let rpcError = response.parseJson(){"error"}
    if not rpcError.isNil and rpcError.kind == JString and rpcError.getStr != "":
      error "status-go rejected the connectivity change", error = rpcError.getStr
  except CatchableError as e:
    error "failed to report connectivity to status-go", msg = e.msg

proc sendReports(reports: ptr Channel[ConnectivityReport]) {.thread.} =
  while true:
    var report = reports[].recv()
    # Only the latest state matters after a wait.
    while true:
      let (available, newer) = reports[].tryRecv()
      if not available:
        break
      report = newer
    sendToStatusGo(report)

proc report(self: ConnectivityMonitor) =
  let next = connectivityReport(
    toReachability(self.netinfo.reachability()),
    toTransport(self.netinfo.transportMedium()),
    self.netinfo.isMetered(),
    self.last)
  if takeIfChanged(self.last, next).isNone:
    return
  info "connectivity changed", connectionType = next.connectionType, expensive = next.expensive
  self.reports[].send(next)

proc startConnectivityMonitor*(): ConnectivityMonitor =
  ## Needs the QGuiApplication; call on the GUI thread.
  result = ConnectivityMonitor()
  # Without a platform plugin Qt loads a dummy backend that supports nothing.
  if not QNetworkInformation.loadDefaultBackend() or
      not QNetworkInformation.instance().supports(QNetworkInformationFeatureEnum.Reachability):
    warn "no network information backend: status-go gets no connectivity updates"
    return
  let monitor = result
  # status-go blocks this call while it logs in or migrates a database, which
  # must not freeze the UI. One thread keeps the reports in order.
  monitor.reports = createShared(Channel[ConnectivityReport])
  monitor.reports[].open()
  createThread(monitor.sender, sendReports, monitor.reports)
  monitor.netinfo = QNetworkInformation.instance()
  info "network information backend loaded", backend = monitor.netinfo.backendName()
  # seaqt keeps slot closures for the process lifetime, like the monitor itself.
  monitor.netinfo.onReachabilityChanged(proc(_: cint) = monitor.report())
  monitor.netinfo.onTransportMediumChanged(proc(_: cint) = monitor.report())
  monitor.netinfo.onIsMeteredChanged(proc(_: bool) = monitor.report())
  monitor.report()
