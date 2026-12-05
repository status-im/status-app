package app.status.mobile;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNull;
import static org.junit.Assert.assertTrue;

import org.json.JSONObject;
import org.junit.Test;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.CountDownLatch;

public class SecureStoreOwnerTest {
    private static final String KEY_UID = "0xabc";
    private static final String OTHER_KEY_UID = "0xdef";

    /** Plain map store, like SecureStorageHelper's encrypted entries without the encryption. */
    private static class MapEntries implements SecureStoreOwner.Entries {
        final Map<String, String> map = new HashMap<>();
        final List<String> log = new ArrayList<>();

        @Override
        public synchronized int set(String key, String value) {
            log.add("set " + key);
            map.put(key, value);
            return SecureStoreOwner.STATUS_OK;
        }

        @Override
        public int get(String key, String[] out) {
            synchronized (this) {
                log.add("get " + key);
            }
            onGet();
            synchronized (this) {
                out[0] = map.get(key);
                return out[0] == null ? SecureStoreOwner.STATUS_NOT_FOUND : SecureStoreOwner.STATUS_OK;
            }
        }

        @Override
        public synchronized int has(String key) {
            return map.containsKey(key) ? SecureStoreOwner.STATUS_OK : SecureStoreOwner.STATUS_NOT_FOUND;
        }

        @Override
        public synchronized int delete(String key) {
            log.add("delete " + key);
            return map.remove(key) != null ? SecureStoreOwner.STATUS_OK : SecureStoreOwner.STATUS_NOT_FOUND;
        }

        void onGet() {}
    }

    private static SecureStoreOwner owner(SecureStoreOwner.Entries entries) {
        return new SecureStoreOwner(entries, () -> 42L);
    }

    /** The UI process's view: every call crosses the provider boundary as strings. */
    private static SecureStoreOwner.Ops client(SecureStoreOwner owner) {
        return SecureStoreOwner.client(owner::dispatch);
    }

    private static String record(String keyUid) {
        return "{\"keyUid\":\"" + keyUid + "\"}";
    }

    @Test
    public void credentialsWrittenByTheUiAreTheOwnersEntries() {
        final MapEntries entries = new MapEntries();
        final SecureStoreOwner.Ops ui = client(owner(entries));

        assertEquals(SecureStoreOwner.STATUS_OK, ui.setCredential(KEY_UID, "secret"));
        assertEquals("secret", entries.map.get(KEY_UID));
        assertEquals(SecureStoreOwner.STATUS_OK, ui.hasCredential(KEY_UID));
        final String[] out = new String[1];
        assertEquals(SecureStoreOwner.STATUS_OK, ui.getCredential(KEY_UID, out));
        assertEquals("secret", out[0]);

        assertEquals(SecureStoreOwner.STATUS_OK, ui.deleteCredential(KEY_UID));
        assertFalse(entries.map.containsKey(KEY_UID));
        assertEquals(SecureStoreOwner.STATUS_NOT_FOUND, ui.hasCredential(KEY_UID));
        assertEquals(SecureStoreOwner.STATUS_NOT_FOUND, ui.getCredential(KEY_UID, out));
        assertNull(out[0]);
        assertEquals(SecureStoreOwner.STATUS_NOT_FOUND, ui.deleteCredential(KEY_UID));
    }

    @Test
    public void theOwnerStampsTheRecordWithItsVersionCode() throws Exception {
        final MapEntries entries = new MapEntries();
        final SecureStoreOwner.Ops ui = client(owner(entries));

        assertEquals(SecureStoreOwner.STATUS_OK, ui.setBootLoginRecord(record(KEY_UID)));

        final String[] out = new String[1];
        assertEquals(SecureStoreOwner.STATUS_OK, ui.getBootLoginRecord(out));
        final JSONObject stored = new JSONObject(out[0]);
        assertEquals(KEY_UID, stored.getString("keyUid"));
        assertEquals(42L, stored.getLong("versionCode"));
        assertEquals(out[0], entries.map.get(SecureStoreOwner.BOOT_LOGIN_RECORD_KEY));
    }

    @Test
    public void aRecordThatCannotBeStampedIsNotWritten() {
        final MapEntries entries = new MapEntries();
        final SecureStoreOwner owner = new SecureStoreOwner(entries, () -> {
            throw new IllegalStateException("no package info");
        });

        assertEquals(SecureStoreOwner.STATUS_ERROR, client(owner).setBootLoginRecord(record(KEY_UID)));
        assertEquals(SecureStoreOwner.STATUS_ERROR, client(owner(entries)).setBootLoginRecord("not json"));
        assertTrue(entries.map.isEmpty());
    }

    @Test
    public void deletingAnotherProfilesRecordKeepsIt() {
        final MapEntries entries = new MapEntries();
        final SecureStoreOwner.Ops ui = client(owner(entries));
        ui.setBootLoginRecord(record(KEY_UID));

        assertEquals(SecureStoreOwner.STATUS_NOT_FOUND, ui.deleteBootLoginRecordFor(OTHER_KEY_UID));
        assertTrue(entries.map.containsKey(SecureStoreOwner.BOOT_LOGIN_RECORD_KEY));

        assertEquals(SecureStoreOwner.STATUS_OK, ui.deleteBootLoginRecordFor(KEY_UID));
        assertFalse(entries.map.containsKey(SecureStoreOwner.BOOT_LOGIN_RECORD_KEY));
        assertEquals(SecureStoreOwner.STATUS_NOT_FOUND, ui.deleteBootLoginRecordFor(KEY_UID));
    }

    @Test
    public void deleteRecordRemovesItAndThenReportsAbsence() {
        final MapEntries entries = new MapEntries();
        final SecureStoreOwner.Ops ui = client(owner(entries));
        ui.setBootLoginRecord(record(KEY_UID));

        assertEquals(SecureStoreOwner.STATUS_OK, ui.deleteBootLoginRecord());
        assertEquals(SecureStoreOwner.STATUS_NOT_FOUND, ui.deleteBootLoginRecord());
        assertEquals(SecureStoreOwner.STATUS_NOT_FOUND, ui.getBootLoginRecord(new String[1]));
    }

    /**
     * The UI's "delete my record" (read, check, delete) and the service's write of a new record
     * come in on different binder threads: the owner runs one to completion before the other, so
     * the newer record is never deleted by a check made against the older one.
     */
    @Test
    public void aRecordWriteWaitsForAnOwnershipCheckedDeleteInProgress() throws Exception {
        final CountDownLatch inGet = new CountDownLatch(1);
        final CountDownLatch release = new CountDownLatch(1);
        final MapEntries entries = new MapEntries() {
            @Override
            void onGet() {
                if (inGet.getCount() == 0) return;
                inGet.countDown();
                try {
                    release.await();
                } catch (InterruptedException e) {
                    Thread.currentThread().interrupt();
                }
            }
        };
        final SecureStoreOwner owner = owner(entries);
        entries.map.put(SecureStoreOwner.BOOT_LOGIN_RECORD_KEY, record(KEY_UID));

        final int[] deleteStatus = new int[1];
        final Thread delete = new Thread(() -> deleteStatus[0] = client(owner).deleteBootLoginRecordFor(KEY_UID));
        delete.start();
        inGet.await();

        final Thread write = new Thread(() -> client(owner).setBootLoginRecord(record(OTHER_KEY_UID)));
        write.start();
        while (write.getState() != Thread.State.BLOCKED && write.isAlive()) Thread.yield();
        assertFalse(entries.log.contains("set " + SecureStoreOwner.BOOT_LOGIN_RECORD_KEY));

        release.countDown();
        delete.join();
        write.join();

        assertEquals(SecureStoreOwner.STATUS_OK, deleteStatus[0]);
        final String[] out = new String[1];
        assertEquals(SecureStoreOwner.STATUS_OK, client(owner).getBootLoginRecord(out));
        assertEquals(OTHER_KEY_UID, new JSONObject(out[0]).getString("keyUid"));
    }

    /** The boot login's half-pair check reads the entries at rest: a write must not land halfway through it. */
    @Test
    public void aReadUnderTheLockKeepsACredentialWriteOut() throws Exception {
        final MapEntries entries = new MapEntries();
        final SecureStoreOwner owner = owner(entries);
        final Thread[] write = new Thread[1];

        final boolean read = owner.underLock(() -> {
            write[0] = new Thread(() -> client(owner).setCredential(KEY_UID, "secret"));
            write[0].start();
            while (write[0].getState() != Thread.State.BLOCKED && write[0].isAlive()) Thread.yield();
            return !entries.log.contains("set " + KEY_UID);
        });
        write[0].join();

        assertTrue("the write waited for the read", read);
        assertEquals("secret", entries.map.get(KEY_UID));
    }

    @Test
    public void anUnreachableOwnerIsAnErrorNeverAbsence() {
        final SecureStoreOwner.Ops ui = SecureStoreOwner.client((method, arg, value) -> {
            throw new IllegalStateException("provider process died");
        });
        assertUnreachable(ui);

        assertUnreachable(SecureStoreOwner.client((method, arg, value) -> null));
    }

    private static void assertUnreachable(SecureStoreOwner.Ops ui) {
        final String[] out = {"stale"};
        assertEquals(SecureStoreOwner.STATUS_ERROR, ui.setCredential(KEY_UID, "secret"));
        assertEquals(SecureStoreOwner.STATUS_ERROR, ui.getCredential(KEY_UID, out));
        assertNull(out[0]);
        assertEquals(SecureStoreOwner.STATUS_ERROR, ui.hasCredential(KEY_UID));
        assertEquals(SecureStoreOwner.STATUS_ERROR, ui.deleteCredential(KEY_UID));
        assertEquals(SecureStoreOwner.STATUS_ERROR, ui.setBootLoginRecord(record(KEY_UID)));
        out[0] = "stale";
        assertEquals(SecureStoreOwner.STATUS_ERROR, ui.getBootLoginRecord(out));
        assertNull(out[0]);
        assertEquals(SecureStoreOwner.STATUS_ERROR, ui.deleteBootLoginRecord());
        assertEquals(SecureStoreOwner.STATUS_ERROR, ui.deleteBootLoginRecordFor(KEY_UID));
    }

    @Test
    public void aThrowingStoreIsAnError() {
        final SecureStoreOwner.Entries broken = new SecureStoreOwner.Entries() {
            @Override
            public int set(String key, String value) {
                throw new IllegalStateException();
            }

            @Override
            public int get(String key, String[] out) {
                throw new IllegalStateException();
            }

            @Override
            public int has(String key) {
                throw new IllegalStateException();
            }

            @Override
            public int delete(String key) {
                throw new IllegalStateException();
            }
        };
        assertUnreachable(client(owner(broken)));
    }

    @Test
    public void anUnknownCallIsAnError() {
        final SecureStoreOwner.Reply reply = owner(new MapEntries()).dispatch("wipeEverything", null, null);
        assertEquals(SecureStoreOwner.STATUS_ERROR, reply.status);
        assertNull(reply.value);
    }
}
