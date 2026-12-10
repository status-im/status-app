import QtQuick

QtObject {
    enum ArchiveProtocolMode {
        Disabled,
        LogosStorage,
        Torrent
    }

    property bool ensCommunityPermissionsEnabled: false
    property bool isManageCommunityOnTestModeEnabled: false
}
