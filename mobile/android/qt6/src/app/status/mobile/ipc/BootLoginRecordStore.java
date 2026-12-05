package app.status.mobile.ipc;

import android.content.Context;

import app.status.mobile.SecureStorageHelper;

/** The boot login's entries in the prompt-free secure store (see SecureStorageHelper). */
public final class BootLoginRecordStore implements BootLogin.Store {
    /** The UI process's record write, see BootLogin.writeFromUi. */
    public static boolean writeFromUi(Context context, String recordJson) {
        return BootLogin.writeFromUi(new BootLoginRecordStore(context), recordJson);
    }

    private final Context context;

    BootLoginRecordStore(Context context) {
        this.context = context;
    }

    @Override
    public boolean recordExists() throws BootLogin.StoreException {
        return SecureEntries.exists(context, SecureStorageHelper.BOOT_LOGIN_RECORD_KEY);
    }

    @Override
    public String readRecord() throws BootLogin.StoreException {
        final String[] out = new String[1];
        return SecureEntries.read(store().getBootLoginRecord(out), out);
    }

    @Override
    public boolean writeRecord(String recordJson) {
        return store().setCredential(SecureStorageHelper.BOOT_LOGIN_RECORD_KEY, recordJson)
                == SecureStorageHelper.STATUS_OK;
    }

    @Override
    public void deleteRecord() {
        store().deleteBootLoginRecord();
    }

    @Override
    public boolean credentialExists(String keyUid) throws BootLogin.StoreException {
        return SecureEntries.exists(context, keyUid);
    }

    @Override
    public String readCredential(String keyUid) throws BootLogin.StoreException {
        final String[] out = new String[1];
        return SecureEntries.read(store().getCredential(keyUid, out), out);
    }

    @Override
    public String attempt() throws BootLogin.StoreException {
        try {
            return store().getBootLoginAttempt();
        } catch (RuntimeException e) {
            throw new BootLogin.StoreException(false);
        }
    }

    @Override
    public boolean markAttempt(String stamp) {
        return store().setBootLoginAttempt(stamp);
    }

    @Override
    public void clearAttempt() {
        store().setBootLoginAttempt(null);
    }

    @Override
    public String replays() throws BootLogin.StoreException {
        try {
            return store().getBootLoginReplays();
        } catch (RuntimeException e) {
            throw new BootLogin.StoreException(false);
        }
    }

    @Override
    public boolean setReplays(String entry) {
        return store().setBootLoginReplays(entry);
    }

    private SecureStorageHelper store() {
        return SecureStorageHelper.getInstance(context);
    }
}
