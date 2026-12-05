package app.status.mobile.ipc;

/** How StatusGoService stops: after a boot login with nothing to resume, or for good. */
final class ServiceStop {
    interface Service {
        boolean stopSelfResult(int startId);

        void stopSelf();

        void leaveForeground();

        void killProcess();
    }

    private ServiceStop() {}

    /** Nothing to resume: stops only while no later start (UI, FCM) arrived after startId. */
    static void stopForStart(Service service, int startId) {
        if (!service.stopSelfResult(startId)) return;
        service.leaveForeground();
    }

    /** Quit or restart: stops whatever starts came after, then ends the process. */
    static void stopAndEndProcess(Service service) {
        service.leaveForeground();
        service.stopSelf();
        service.killProcess();
    }
}
