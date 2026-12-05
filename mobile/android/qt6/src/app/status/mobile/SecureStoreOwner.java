package app.status.mobile;

import org.json.JSONObject;

/**
 * The single owner of the prompt-free secure store's entries: the "Stay logged in" credentials
 * and the boot-login record. It lives in the :statusgo process, and every caller, there or in the
 * UI process (through SecureStoreProvider), reaches it through client(), so no second process
 * ever commits a stale copy of the store over the owner's writes. One lock serializes every
 * operation, so a read-check-delete never interleaves with another write.
 */
public final class SecureStoreOwner {
    // Kept in sync with securestorage_android.cpp (see SecureStorageHelper).
    public static final int STATUS_OK = 1;
    public static final int STATUS_NOT_FOUND = 2;
    public static final int STATUS_ERROR = -1;

    // Account entries are keyed by key UID ("0x..."), so this can never collide with one.
    public static final String BOOT_LOGIN_RECORD_KEY = "status.bootLoginRecord";

    static final String SET_CREDENTIAL = "setCredential";
    static final String GET_CREDENTIAL = "getCredential";
    static final String HAS_CREDENTIAL = "hasCredential";
    static final String DELETE_CREDENTIAL = "deleteCredential";
    static final String SET_BOOT_LOGIN_RECORD = "setBootLoginRecord";
    static final String GET_BOOT_LOGIN_RECORD = "getBootLoginRecord";
    static final String DELETE_BOOT_LOGIN_RECORD = "deleteBootLoginRecord";
    static final String DELETE_BOOT_LOGIN_RECORD_FOR = "deleteBootLoginRecordFor";

    /** The encrypted entries at rest, used by the owner only. */
    public interface Entries {
        int set(String key, String value);

        /** On STATUS_OK the value is written to out[0]. */
        int get(String key, String[] out);

        int has(String key);

        int delete(String key);
    }

    public interface VersionCode {
        long get() throws Exception;
    }

    /** Writes the stamped boot-login record, under the owner's lock. */
    public interface RecordWriter {
        int write(String stampedRecordJson);
    }

    /** The store's operations, the same whether run by the owner or forwarded to it. */
    public interface Ops {
        int setCredential(String account, String secret);

        int getCredential(String account, String[] out);

        int hasCredential(String account);

        int deleteCredential(String account);

        /** Stamps the record with the owner's versionCode, so a later version can tell it is older. */
        int setBootLoginRecord(String recordJson);

        int getBootLoginRecord(String[] out);

        int deleteBootLoginRecord();

        /** Deletes the record only when it belongs to keyUid; STATUS_NOT_FOUND otherwise. */
        int deleteBootLoginRecordFor(String keyUid);
    }

    public static final class Reply {
        public final int status;
        public final String value;

        public Reply(int status, String value) {
            this.status = status;
            this.value = value;
        }
    }

    /** One call to the owner; null or a throw when the owner cannot be reached. */
    public interface Transport {
        Reply call(String method, String arg, String value) throws Exception;
    }

    private final Object lock = new Object();
    private final Entries entries;
    private final VersionCode versionCode;
    private final RecordWriter recordWriter;

    public SecureStoreOwner(Entries entries, VersionCode versionCode) {
        this(entries, versionCode, null);
    }

    /** recordWriter: null writes the stamped record as the BOOT_LOGIN_RECORD_KEY entry. */
    public SecureStoreOwner(Entries entries, VersionCode versionCode, RecordWriter recordWriter) {
        this.entries = entries;
        this.versionCode = versionCode;
        this.recordWriter = recordWriter != null ? recordWriter
                : stamped -> entries.set(BOOT_LOGIN_RECORD_KEY, stamped);
    }

    /** A read of the entries at rest that is not one of the operations. */
    public interface Read {
        boolean get();
    }

    /** Runs read under the operations' lock, so no write lands halfway through it. */
    public boolean underLock(Read read) {
        synchronized (lock) {
            return read.get();
        }
    }

    /** The owner side of a Transport call, in the owner process; never throws. */
    public Reply dispatch(String method, String arg, String value) {
        final String[] out = new String[1];
        final int status;
        if (SET_CREDENTIAL.equals(method)) {
            status = setCredential(arg, value);
        } else if (GET_CREDENTIAL.equals(method)) {
            status = getCredential(arg, out);
        } else if (HAS_CREDENTIAL.equals(method)) {
            status = hasCredential(arg);
        } else if (DELETE_CREDENTIAL.equals(method)) {
            status = deleteCredential(arg);
        } else if (SET_BOOT_LOGIN_RECORD.equals(method)) {
            status = setBootLoginRecord(value);
        } else if (GET_BOOT_LOGIN_RECORD.equals(method)) {
            status = getBootLoginRecord(out);
        } else if (DELETE_BOOT_LOGIN_RECORD.equals(method)) {
            status = deleteBootLoginRecord();
        } else if (DELETE_BOOT_LOGIN_RECORD_FOR.equals(method)) {
            status = deleteBootLoginRecordFor(arg);
        } else {
            status = STATUS_ERROR;
        }
        return new Reply(status, status == STATUS_OK ? out[0] : null);
    }

    private int setCredential(String account, String secret) {
        synchronized (lock) {
            try {
                return entries.set(account, secret);
            } catch (Throwable t) {
                return STATUS_ERROR;
            }
        }
    }

    private int getCredential(String account, String[] out) {
        synchronized (lock) {
            return get(account, out);
        }
    }

    private int hasCredential(String account) {
        synchronized (lock) {
            try {
                return entries.has(account);
            } catch (Throwable t) {
                return STATUS_ERROR;
            }
        }
    }

    private int deleteCredential(String account) {
        synchronized (lock) {
            return delete(account);
        }
    }

    private int setBootLoginRecord(String recordJson) {
        synchronized (lock) {
            try {
                final JSONObject record = new JSONObject(recordJson);
                record.put("versionCode", versionCode.get());
                return recordWriter.write(record.toString());
            } catch (Throwable t) {
                return STATUS_ERROR;
            }
        }
    }

    private int getBootLoginRecord(String[] out) {
        synchronized (lock) {
            return get(BOOT_LOGIN_RECORD_KEY, out);
        }
    }

    private int deleteBootLoginRecord() {
        synchronized (lock) {
            return delete(BOOT_LOGIN_RECORD_KEY);
        }
    }

    private int deleteBootLoginRecordFor(String keyUid) {
        synchronized (lock) {
            final String[] out = new String[1];
            final int status = get(BOOT_LOGIN_RECORD_KEY, out);
            if (status != STATUS_OK) return status;
            if (!app.status.mobile.ipc.BootLogin.recordBelongsTo(out[0], keyUid)) return STATUS_NOT_FOUND;
            return delete(BOOT_LOGIN_RECORD_KEY);
        }
    }

    private int get(String key, String[] out) {
        try {
            if (out == null || out.length < 1) return STATUS_ERROR;
            out[0] = null;
            final int status = entries.get(key, out);
            if (status != STATUS_OK) out[0] = null;
            return status;
        } catch (Throwable t) {
            out[0] = null;
            return STATUS_ERROR;
        }
    }

    private int delete(String key) {
        try {
            return entries.delete(key);
        } catch (Throwable t) {
            return STATUS_ERROR;
        }
    }

    /**
     * The store as seen from a process that is not the owner: every call goes through transport.
     * An unreachable owner (DeadObjectException) reports STATUS_ERROR even for a write it may
     * have committed: the JNI status contract has no indeterminate result, so a write error
     * means "unknown", not "not written".
     */
    public static Ops client(Transport transport) {
        return new Ops() {
            @Override
            public int setCredential(String account, String secret) {
                return status(call(SET_CREDENTIAL, account, secret));
            }

            @Override
            public int getCredential(String account, String[] out) {
                return value(call(GET_CREDENTIAL, account, null), out);
            }

            @Override
            public int hasCredential(String account) {
                return status(call(HAS_CREDENTIAL, account, null));
            }

            @Override
            public int deleteCredential(String account) {
                return status(call(DELETE_CREDENTIAL, account, null));
            }

            @Override
            public int setBootLoginRecord(String recordJson) {
                return status(call(SET_BOOT_LOGIN_RECORD, null, recordJson));
            }

            @Override
            public int getBootLoginRecord(String[] out) {
                return value(call(GET_BOOT_LOGIN_RECORD, null, null), out);
            }

            @Override
            public int deleteBootLoginRecord() {
                return status(call(DELETE_BOOT_LOGIN_RECORD, null, null));
            }

            @Override
            public int deleteBootLoginRecordFor(String keyUid) {
                return status(call(DELETE_BOOT_LOGIN_RECORD_FOR, keyUid, null));
            }

            private Reply call(String method, String arg, String value) {
                try {
                    return transport.call(method, arg, value);
                } catch (Throwable t) {
                    return null;
                }
            }
        };
    }

    private static int status(Reply reply) {
        return reply == null ? STATUS_ERROR : reply.status;
    }

    private static int value(Reply reply, String[] out) {
        if (out == null || out.length < 1) return STATUS_ERROR;
        out[0] = reply != null && reply.status == STATUS_OK ? reply.value : null;
        return status(reply);
    }
}
