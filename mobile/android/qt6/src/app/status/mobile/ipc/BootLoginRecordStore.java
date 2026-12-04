package app.status.mobile.ipc;

import android.content.Context;

import app.status.mobile.SecureStorageHelper;

/** The boot login's entries in the prompt-free secure store (see SecureStorageHelper). */
final class BootLoginRecordStore implements BootLogin.Store {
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

    private SecureStorageHelper store() {
        return SecureStorageHelper.getInstance(context);
    }
}
