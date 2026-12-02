import QtQuick
import QtTest

import mainui

Item {
    id: root

    Component {
        id: stateComponent

        BackgroundLaunchWindowState {}
    }

    SignalSpy {
        id: hideSpy
        signalName: "hideWindowRequested"
    }

    SignalSpy {
        id: showSpy
        signalName: "showWindowRequested"
    }

    TestCase {
        name: "BackgroundLaunchWindowState"

        function createState(props) {
            const state = createTemporaryObject(stateComponent, root, props)
            hideSpy.clear()
            showSpy.clear()
            hideSpy.target = state
            showSpy.target = state
            return state
        }

        function backgroundLaunch(extra) {
            return createState(Object.assign({
                resumeAfterRestartEnabled: true,
                backgroundLaunchRequested: true
            }, extra || {}))
        }

        function test_startKeepsWindowHidden_data() {
            return [
                { tag: "background launch", flag: true, arg: true, hidden: true, held: true },
                { tag: "flag off", flag: false, arg: true, hidden: false, held: false },
                { tag: "no argument", flag: true, arg: false, hidden: false, held: false },
            ]
        }

        function test_startKeepsWindowHidden(data) {
            const state = createState({
                resumeAfterRestartEnabled: data.flag,
                backgroundLaunchRequested: data.arg,
                keepWindowHidden: true
            })
            compare(state.start(), data.hidden)
            compare(state.windowHeld, data.held)
        }

        // The tray or the silent login came up after the window was shown (Linux tray)
        function test_lateKeepWindowHiddenHidesWindow() {
            const state = backgroundLaunch()
            verify(!state.start())
            state.windowVisibility = Window.Windowed

            state.keepWindowHidden = true

            compare(hideSpy.count, 1)
            verify(state.windowHeld)
        }

        function test_lateKeepWindowHiddenIgnoredWithoutBackgroundLaunch_data() {
            return [
                { tag: "flag off", flag: false, arg: true },
                { tag: "no argument", flag: true, arg: false },
            ]
        }

        function test_lateKeepWindowHiddenIgnoredWithoutBackgroundLaunch(data) {
            const state = createState({
                resumeAfterRestartEnabled: data.flag,
                backgroundLaunchRequested: data.arg
            })
            state.start()

            state.keepWindowHidden = true

            compare(hideSpy.count, 0)
            verify(!state.windowHeld)
        }

        function test_lateKeepWindowHiddenIgnoredAfterUserShowedWindow() {
            const state = backgroundLaunch()
            state.start()
            state.release()

            state.keepWindowHidden = true

            compare(hideSpy.count, 0)
        }

        function test_lateKeepWindowHiddenIgnoredAfterLogin() {
            const state = backgroundLaunch()
            state.start()
            state.userLoggedIn = true

            state.keepWindowHidden = true

            compare(hideSpy.count, 0)
        }

        function test_failedSilentLoginShowsWindow() {
            const state = backgroundLaunch({ keepWindowHidden: true })
            verify(state.start())

            state.keepWindowHidden = false

            compare(showSpy.count, 1)
            verify(!state.windowHeld)
        }

        function test_completedLoginStaysInTray() {
            const state = backgroundLaunch({ keepWindowHidden: true })
            verify(state.start())

            state.userLoggedIn = true
            state.keepWindowHidden = false

            compare(showSpy.count, 0)
            verify(!state.windowHeld)
        }

        function test_releaseEndsHold() {
            const state = backgroundLaunch({ keepWindowHidden: true })
            verify(state.start())

            state.release()
            state.keepWindowHidden = false

            verify(!state.windowHeld)
            compare(showSpy.count, 0)
        }

        // Flag off: the current visibility is stored, as on master
        function test_visibilityToStoreFlagOff_data() {
            return [
                { tag: "hidden", visibility: Window.Hidden },
                { tag: "minimized", visibility: Window.Minimized },
                { tag: "maximized", visibility: Window.Maximized },
            ]
        }

        function test_visibilityToStoreFlagOff(data) {
            const state = createState({ resumeAfterRestartEnabled: false })
            compare(state.visibilityToStore(data.visibility, Window.FullScreen), data.visibility)
        }

        // A background launch that never showed the window keeps the stored state
        function test_visibilityToStoreNeverShown() {
            const state = backgroundLaunch({ keepWindowHidden: true })
            state.start()

            compare(state.visibilityToStore(Window.Hidden, Window.Maximized), null)
        }

        function test_visibilityToStoreShown_data() {
            return [
                { tag: "tray, shown maximized", visibility: Window.Hidden, lastShown: Window.Maximized, stored: Window.Maximized },
                { tag: "minimized, shown full screen", visibility: Window.Minimized, lastShown: Window.FullScreen, stored: Window.FullScreen },
                { tag: "tray, no shown state", visibility: Window.Hidden, lastShown: Window.Hidden, stored: Window.Windowed },
                { tag: "maximized", visibility: Window.Maximized, lastShown: Window.Maximized, stored: Window.Maximized },
            ]
        }

        function test_visibilityToStoreShown(data) {
            const state = createState({ resumeAfterRestartEnabled: true })
            state.windowVisibility = Window.Windowed
            state.windowVisibility = data.visibility

            compare(state.visibilityToStore(data.visibility, data.lastShown), data.stored)
        }
    }
}
