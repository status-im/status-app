import QtQml
import QtQml.Models

import StatusQ.Core.Utils as SQUtils

import QtModelsToolkit

import AppLayouts.Profile.helpers
import utils

/**
  Places a navigation link can open, with what a picker needs to show them.

  Model structure:

    key         [string] - what follows the link prefix, e.g. "wallet" or "settings/keycard"
    link        [string] - status-app://<key>
    webLink     [string] - https://status.app/<key>
    name        [string] - localized name; empty for a section that does not exist
    icon        [string] - icon name
    parentPath  [string] - key of the place this one belongs to, if any
    available   [bool]   - whether the link can be opened now

  The rows also carry kind, target and linkKey, which only serve the joins below.
*/
SQUtils.QObject {
    id: root

    // RootStore.navigationLinks
    required property var navigationLinks

    // Expected roles: id, sectionType, name, icon, enabled
    required property var sectionsModel

    required property SettingsEntriesModel settingsEntriesModel

    // Expected roles: key, name, icon, parentPath, available
    required property var actionsModel

    required property bool browserEnabled

    readonly property var model: ObjectProxyModel {
        sourceModel: ListModel {
            id: rowsModel
        }

        delegate: QtObject {
            readonly property bool isSection: model.kind === "Section"
            readonly property bool isSettingsSubsection: model.kind === "SettingsSubsection"
            readonly property bool isAction: model.kind === "Action"

            readonly property ModelEntry sectionEntry: ModelEntry {
                sourceModel: isSection || isSettingsSubsection ? root.sectionsModel : null
                key: "id"
                value: model.target
            }
            readonly property ModelEntry settingsEntry: ModelEntry {
                sourceModel: isSettingsSubsection ? root.settingsEntriesModel : null
                key: "linkKey"
                value: model.linkKey
            }
            readonly property ModelEntry actionEntry: ModelEntry {
                sourceModel: isAction ? root.actionsModel : null
                key: "key"
                value: model.target
            }
            // also set while the entry is hidden
            readonly property var settingsData: isSettingsSubsection
                    ? root.settingsEntriesModel.entries.find(entry => entry.linkKey === model.linkKey) : undefined

            readonly property bool sectionAvailable: sectionEntry.available && sectionEntry.item.enabled
                    && (sectionEntry.item.sectionType !== Constants.appSection.browser || root.browserEnabled)

            readonly property string link: Constants.deepLinkPrefix + model.key
            readonly property string webLink: Constants.externalStatusLinkWithHttps + "/" + model.key

            readonly property string name: {
                switch (model.kind) {
                case "Section":
                    return sectionEntry.available
                            ? Utils.translatedSectionName(sectionEntry.item.sectionType, sectionEntry.item.name) : ""
                case "SettingsSubsection":
                    return settingsData?.text ?? ""
                case "Action":
                    return actionEntry.available ? actionEntry.item.name : ""
                case "Chats":
                    return Utils.translatedSectionName(Constants.appSection.chat)
                case "ActivityCenter":
                    return qsTr("Activity Center")
                case "ContactRequests":
                    return qsTr("Contact requests")
                }
                return ""
            }

            readonly property string icon: {
                switch (model.kind) {
                case "Section":
                    return sectionEntry.available ? sectionEntry.item.icon : ""
                case "SettingsSubsection":
                    return settingsData?.icon ?? ""
                case "Action":
                    return actionEntry.available ? actionEntry.item.icon : ""
                case "Chats":
                    return "chat"
                case "ActivityCenter":
                    return "notification"
                case "ContactRequests":
                    return "contact"
                }
                return ""
            }

            readonly property string parentPath: {
                if (isSettingsSubsection)
                    return model.sectionPath
                return actionEntry.available ? actionEntry.item.parentPath : ""
            }

            readonly property bool available: {
                switch (model.kind) {
                case "Section":
                    return sectionAvailable
                case "SettingsSubsection":
                    return sectionAvailable && settingsEntry.available
                case "Action":
                    return actionEntry.available && actionEntry.item.available
                case "Chats":
                case "ActivityCenter":
                case "ContactRequests":
                    return true
                }
                return false
            }
        }

        expectedRoles: ["key", "kind", "target", "linkKey", "sectionPath"]
        exposedRoles: ["link", "webLink", "name", "icon", "parentPath", "available"]
    }

    QtObject {
        id: d

        // changes only when the set of settings link keys does
        readonly property string settingsLinkKeys:
            root.settingsEntriesModel.entries.map(entry => entry.linkKey).filter(linkKey => !!linkKey).join(",")

        readonly property var rows: {
            const settingsLinkKeys = d.settingsLinkKeys ? d.settingsLinkKeys.split(",") : []
            const rows = []
            for (const entry of root.navigationLinks) {
                rows.push({ key: entry.name, kind: entry.kind, target: entry.target, linkKey: "", sectionPath: "" })
                if (!entry.hasSubPaths)
                    continue
                // only Settings has sub-paths
                for (const linkKey of settingsLinkKeys) {
                    rows.push({
                        key: entry.name + "/" + linkKey,
                        kind: "SettingsSubsection",
                        target: entry.target,
                        linkKey: linkKey,
                        sectionPath: entry.name
                    })
                }
            }
            return rows
        }

        onRowsChanged: {
            rowsModel.clear()
            rowsModel.append(d.rows)
        }
    }
}
