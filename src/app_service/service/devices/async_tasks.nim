include ../../common/json_utils
include ../../../app/core/tasks/common

type
  AsyncLoadDevicesTaskArg = ref object of QObjectTaskArg

  AsyncEnableInstallationAndSyncArg = ref object of QObjectTaskArg
    installationId: string

type
  AsyncInputConnectionStringArg = ref object of QObjectTaskArg
    connectionString: string
    configJSON: JsonNode

type
  AsyncInputConnectionStringRequestArg = ref object of QObjectTaskArg
    requestJSON: JsonNode

proc asyncLoadDevicesTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[AsyncLoadDevicesTaskArg](argEncoded)
  try:
    let rpcResponse = status_installations.getOurInstallations()
    arg.finish(%* {
      "response": rpcResponse.result,
      "error": rpcResponse.error,
    })

  except Exception as e:
    arg.finish(%* {
      "error": e.msg,
    })

proc asyncEnableInstallationAndSyncTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[AsyncEnableInstallationAndSyncArg](argEncoded)
  var installations: JsonNode
  var notifications: JsonNode
  var failure = ""
  try:
    let response = status_installations.enableInstallationAndSync(arg.installationId)
    if response.error != nil:
      failure = response.error.message
      if failure.len == 0:
        failure = "Pair and Sync RPC failed"
    else:
      installations = response.result{"installations"}
      notifications = response.result{"activityCenterNotifications"}
  except Exception as e:
    failure = e.msg
  arg.finish(pairingSyncResult(arg.installationId, notifications, failure, installations))

proc asyncInputConnectionStringForBootstrappingTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[AsyncInputConnectionStringRequestArg](argEncoded)
  try:
    let response = status_go.inputConnectionStringForBootstrappingV2($arg.requestJSON)
    arg.finish(response)
  except Exception as e:
    arg.finish(%* {
      "error": e.msg,
    })

proc asyncInputConnectionStringForResyncingTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[AsyncInputConnectionStringRequestArg](argEncoded)
  try:
    let response = status_go.inputConnectionStringForResyncing($arg.requestJSON)
    arg.finish(response)
  except Exception as e:
    arg.finish(%* {
      "error": e.msg,
    })

proc asyncInputConnectionStringForImportingKeystoreTask(argEncoded: string) {.gcsafe, nimcall.} =
  let arg = decode[AsyncInputConnectionStringArg](argEncoded)
  try:
    let response = status_go.inputConnectionStringForImportingKeypairsKeystores(arg.connectionString, $arg.configJSON)
    arg.finish(response)
  except Exception as e:
    arg.finish(%* {
      "error": e.msg,
    })
