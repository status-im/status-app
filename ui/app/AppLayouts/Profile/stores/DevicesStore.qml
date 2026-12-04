import QtQuick
import QtCore
import utils

import StatusQ.Core.Utils 0.1 as StatusQUtils
import StatusQ.Core.Backpressure
import QtModelsToolkit

QtObject {
    id: root

    property var devicesModule
    property var syncModule
    property bool localBackupEnabled: false

    // Module Properties
    property bool isDeviceSetup: devicesModule ? devicesModule.isDeviceSetup : false

    // Devices properties
    readonly property var devicesModel: devicesModule ?  devicesModule.model : null
    readonly property int totalDevicesCount: devicesModel ? devicesModel.ModelCount.count : 0
    readonly property int pairedDevicesCount: devicesModel ? devicesModel.pairedCount : 0

    readonly property bool resyncInProgress: devicesModule?.resyncInProgress ?? false
    readonly property int localPairingState: devicesModule ? devicesModule.localPairingState : -1
    readonly property string localPairingError: devicesModule ? devicesModule.localPairingError : ""
    readonly property int localPairingErrorCode: devicesModule ? devicesModule.localPairingErrorCode : Constants.LocalPairingErrorCode.None
    readonly property string localPairingInstallationId: devicesModule ? devicesModule.localPairingInstallationId : ""
    readonly property string localPairingInstallationName: devicesModule ? devicesModule.localPairingInstallationName : ""
    readonly property string localPairingInstallationDeviceType: devicesModule ? devicesModule.localPairingInstallationDeviceType : ""
    
    // Backup import properties
    readonly property int backupImportState: syncModule ? syncModule.backupImportState : 0
    readonly property int backupDataState: syncModule ? syncModule.backupDataState : 0
    readonly property string backupImportError: syncModule ? syncModule.backupImportError : ""
    readonly property string backupDataError: syncModule ? syncModule.backupDataError : ""
    readonly property url backupPath: {
        if (!d.localAccountSettingsInst.localBackupChosenPath) {
            return ""
        }
        return toFileUri(d.localAccountSettingsInst.localBackupChosenPath)
    }
    readonly property bool messagesBackupEnabled: d.appSettingsInst.messagesBackupEnabled

    readonly property QtObject _d: StatusQUtils.QObject {
        id: d
        readonly property var appSettingsInst: appSettings
        readonly property var localAccountSettingsInst: localAccountSettings
        readonly property var globalUtilsInst: globalUtils

        property bool waitingForAuthentication: false

        /* Migration flow from the old backup path to the new public,writable location on iOS */
        readonly property url defaultIosBackupPath: StandardPaths.writableLocation(StandardPaths.DocumentsLocation) + "/backups"
        onAppSettingsInstChanged: d.migrateBackupPathToDefaultIosPath()
        Component.onCompleted: d.migrateBackupPathToDefaultIosPath()

        function migrateBackupPathToDefaultIosPath() {
            if (StatusQUtils.Utils.isIOS && !!d.appSettingsInst) {
                d.appSettingsInst.setBackupPath(d.defaultIosBackupPath)
            }
        }
        /* End of migration flow */
    }

    signal localBackupExportCompleted(bool success)
    signal localBackupImportCompleted(bool success)

    readonly property Connections syncModuleConnections: Connections {
        target: root.syncModule

        function onLocalBackupExportCompleted(success: bool) {
            root.localBackupExportCompleted(success)
        }
        function onLocalBackupImportCompleted(success: bool) {
            root.localBackupImportCompleted(success)
        }
    }

    function setBackupPath(path) {
        if (StatusQUtils.Utils.isIOS) {
            console.warn("setBackupPath on iOS is not supported, using default path")
            return
        }
        d.appSettingsInst.setBackupPath(path)
    }

    function setMessagesBackupEnabled(enabled) {
        d.appSettingsInst.setMessagesBackupEnabled(enabled)
    }

    function toFileUri(path) {
        return d.globalUtilsInst.toFileUri(path)
    }

    function loadDevices() {
        return root.devicesModule.loadDevices()
    }

    function setInstallationName(installationId, name) {
        return root.devicesModule.setInstallationName(installationId, name)
    }

    function syncAll() {
        root.devicesModule.syncAll()
    }

    function advertise() {
        root.devicesModule.advertise()
    }

    function generateConnectionStringAndRunSetupSyncingPopup(messageSyncingEnabled) {
        root.devicesModule.generateConnectionStringAndRunSetupSyncingPopup(messageSyncingEnabled)
    }

    readonly property Connections _authRequestConnections: Connections {
        target: root.devicesModule
        function onAuthenticationRequested(keyUid: string) {
            d.waitingForAuthentication = true
            Global.openAuthenticationPopup(Constants.authenticationReason.syncDevice, keyUid, true)
        }
    }
    readonly property Connections _authResultConnections: Connections {
        target: Global
        enabled: d.waitingForAuthentication
        function onAuthenticationResult(reason: string, password: string, pin: string, keyUid: string, chatPrivateKey: string) {
            if (reason !== Constants.authenticationReason.syncDevice)
                return
            d.waitingForAuthentication = false
            root.devicesModule.authenticationCompleted(password, pin, keyUid, chatPrivateKey)
        }
    }

    function validateConnectionString(connectionString) {
        return root.devicesModule.validateConnectionString(connectionString)
    }

    function inputConnectionStringForResyncing(connectionString) {
        root.devicesModule.inputConnectionStringForResyncing(connectionString)
    }

    function pairDevice(installationId) {
        return root.devicesModule.pairDevice(installationId)
    }

    function unpairDevice(installationId) {
        return root.devicesModule.unpairDevice(installationId)
    }

    function deleteDevice(installationId) {
        return root.devicesModule.deleteDevice(installationId)
    }

    function importLocalBackupFile(filePath: string) {
        root.syncModule.importLocalBackupFile(filePath)
    }

    function performLocalBackup() {
        root.syncModule.performLocalBackup()
        Backpressure.debounce(this, 5000, () => {
            resetBackupDataState()
        })()
    }

    function resetBackupDataState() {
        root.syncModule.resetBackupDataState()
    }
}
