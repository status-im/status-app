package app.status.mobile;

import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;

import org.junit.Test;

public class SplashHoldRulesTest {
    @Test
    public void android13ShowsTheLogoHoweverTheAppIsStarted() {
        assertTrue(SplashHoldRules.holdsUntilReleased(33, false));
        assertTrue(SplashHoldRules.holdsUntilReleased(33, true));
    }

    @Test
    public void android12ShowsTheLogoOnlyWhenStartedFromTheLauncher() {
        assertTrue(SplashHoldRules.holdsUntilReleased(31, true));
        assertTrue(SplashHoldRules.holdsUntilReleased(32, true));
        assertFalse(SplashHoldRules.holdsUntilReleased(31, false));
        assertFalse(SplashHoldRules.holdsUntilReleased(32, false));
    }

    @Test
    public void thereIsNoSplashToHoldBeforeAndroid12() {
        assertFalse(SplashHoldRules.holdsUntilReleased(30, true));
    }

    @Test
    public void theSplashStaysUntilQtReleasesIt() {
        assertTrue(SplashHoldRules.keepOnScreen(false, 0));
        assertTrue(SplashHoldRules.keepOnScreen(false, SplashHoldRules.MAX_HOLD_MS - 1));
    }

    @Test
    public void theSplashGoesOnceQtReleasesIt() {
        assertFalse(SplashHoldRules.keepOnScreen(true, 0));
    }

    @Test
    public void theSplashGoesWhenQtNeverReleasesIt() {
        assertFalse(SplashHoldRules.keepOnScreen(false, SplashHoldRules.MAX_HOLD_MS));
    }
}
