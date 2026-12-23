import AppLayouts.Profile.stores as ProfileStores

ResyncFromDevicePopup {
    id: root

    required property ProfileStores.DevicesStore devicesStore
    required property ProfileStores.ProfileStore profileStore

    resyncInProgress: root.devicesStore.resyncInProgress
    localPairingState: root.devicesStore.localPairingState
    localPairingErrorCode: root.devicesStore.localPairingErrorCode
    localPairingError: root.devicesStore.localPairingError

    devicesModel: root.devicesStore.devicesModel
    installationId: root.devicesStore.localPairingInstallationId
    installationName: root.devicesStore.localPairingInstallationName
    installationDeviceType: root.devicesStore.localPairingInstallationDeviceType

    userDisplayName: root.profileStore.displayName
    usesDefaultName: root.profileStore.usesDefaultName
    userPublicKey: root.profileStore.pubKey
    userImage: root.profileStore.icon
    userColorId: root.profileStore.colorId

    validateConnectionString: (connectionString) => root.devicesStore.validateConnectionString(connectionString) === ""
    onResyncRequested: (connectionString) => root.devicesStore.inputConnectionStringForResyncing(connectionString)
}
