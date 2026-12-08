import QtQuick
import QtTest

import StatusQ.Core

TestCase {
    name: "NativeSplash"

    function test_desktopHoldsNoNativeSplash() {
        compare(SystemUtils.holdsNativeSplash(), false)
    }

    function test_noNativeSplashHasBeenHeldOnDesktop() {
        compare(SystemUtils.nativeSplashHeldMs(), 0)
    }

    function test_releaseIsHarmlessWithoutNativeSplash() {
        SystemUtils.releaseNativeSplash()
        compare(SystemUtils.holdsNativeSplash(), false)
    }
}
