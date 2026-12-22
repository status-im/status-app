import json

type APIConfig* = object
  apiModules*: string
  connectorEnabled*: bool

proc defaultAPIConfig*(): APIConfig =
  result.apiModules = "connector"
  result.connectorEnabled = true

proc toJson*(self: APIConfig): JsonNode =
  return %* {
    "apiModules": self.apiModules,
    "connectorEnabled": self.connectorEnabled
  }
