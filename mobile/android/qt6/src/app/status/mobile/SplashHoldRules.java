package app.status.mobile;

final class SplashHoldRules {
    // Last resort for a Qt that is not up or is stuck: its watchdog is 5 s shorter, from the same start
    static final long MAX_HOLD_MS = 20000L;

    private SplashHoldRules() {}

    // Android 12 leaves the logo out when another app starts this one; from 13 the theme asks for it
    static boolean holdsUntilReleased(int sdk, boolean startedFromLauncher) {
        return sdk >= 33 || (sdk >= 31 && startedFromLauncher);
    }

    static boolean keepOnScreen(boolean released, long heldMs) {
        return !released && heldMs < MAX_HOLD_MS;
    }
}
