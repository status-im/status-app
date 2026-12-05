package app.status.mobile.ipc;

import static org.junit.Assert.assertEquals;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;

import org.junit.Test;

public class ServiceStopTest {
    private static final class FakeService implements ServiceStop.Service {
        final List<String> calls = new ArrayList<>();
        int newestStartId;

        FakeService(int newestStartId) {
            this.newestStartId = newestStartId;
        }

        @Override
        public boolean stopSelfResult(int startId) {
            calls.add("stopSelfResult(" + startId + ")");
            return startId == newestStartId;
        }

        @Override
        public void stopSelf() {
            calls.add("stopSelf");
        }

        @Override
        public void leaveForeground() {
            calls.add("leaveForeground");
        }

        @Override
        public void killProcess() {
            calls.add("killProcess");
        }
    }

    @Test
    public void theBootLoginsStopLeavesTheServiceToALaterStart() {
        FakeService service = new FakeService(5);
        ServiceStop.stopForStart(service, 3);
        assertEquals(Arrays.asList("stopSelfResult(3)"), service.calls);
    }

    @Test
    public void theBootLoginsStopStopsWhenNoLaterStartArrived() {
        FakeService service = new FakeService(3);
        ServiceStop.stopForStart(service, 3);
        assertEquals(Arrays.asList("stopSelfResult(3)", "leaveForeground"), service.calls);
    }

    @Test
    public void endingTheProcessStopsTheServiceDespiteLaterStarts() {
        // ACTION_STOP's own start is always newer than the boot login's
        FakeService service = new FakeService(7);
        ServiceStop.stopAndEndProcess(service);
        assertEquals(Arrays.asList("leaveForeground", "stopSelf", "killProcess"), service.calls);
    }
}
