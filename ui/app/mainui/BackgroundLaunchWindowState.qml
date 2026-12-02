import QtQuick

import StatusQ.Core.Utils as SQUtils

/**
  * Background launch (desktop): decides when the main window stays hidden in the
  * tray while the silent login runs, and which visibility to store on quit.
  * With RESUME_AFTER_RESTART_ENABLED off it does nothing: master behaviour.
  */
SQUtils.QObject {
    id: root

    property bool resumeAfterRestartEnabled
    // Started with the background launch argument
    property bool backgroundLaunchRequested
    // The session's silent login runs with a tray to come back from
    property bool keepWindowHidden
    property bool userLoggedIn
    property int windowVisibility: Window.Hidden

    // The window is held hidden in the tray
    readonly property bool windowHeld: d.held

    signal hideWindowRequested()
    signal showWindowRequested()

    // Called once on startup: true keeps the window hidden. Until the user shows
    // the window or logs in, a later keepWindowHidden still hides it.
    function start(): bool {
        if (!root.resumeAfterRestartEnabled || !root.backgroundLaunchRequested || root.userLoggedIn)
            return false
        d.armed = true
        d.held = root.keepWindowHidden
        return d.held
    }

    // The user brought the window up
    function release() {
        d.armed = false
        d.held = false
    }

    // The visibility to store on quit, null keeps the stored state
    function visibilityToStore(visibility: int, lastShownVisibility: int): var {
        if (!root.resumeAfterRestartEnabled)
            return visibility
        if (!d.shown)
            return null
        if (visibility === Window.Hidden || visibility === Window.Minimized)
            return lastShownVisibility !== Window.Hidden ? lastShownVisibility : Window.Windowed
        return visibility
    }

    onKeepWindowHiddenChanged: {
        if (!d.armed)
            return
        if (root.keepWindowHidden && !d.held) {
            d.held = true
            root.hideWindowRequested()
        } else if (!root.keepWindowHidden && d.held && !root.userLoggedIn) {
            root.release()
            root.showWindowRequested()
        }
    }

    onUserLoggedInChanged: {
        if (root.userLoggedIn)
            root.release()
    }

    onWindowVisibilityChanged: {
        if (root.windowVisibility !== Window.Hidden)
            d.shown = true
    }

    QtObject {
        id: d

        property bool armed: false
        property bool held: false
        property bool shown: false
    }
}
