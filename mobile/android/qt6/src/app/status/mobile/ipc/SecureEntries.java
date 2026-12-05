package app.status.mobile.ipc;

import android.content.Context;

import app.status.mobile.SecureStorageHelper;

/**
 * Secure-store reads as BootLogin sees them. Kept out of StatusGoService, whose static init
 * loads libstatus: BOOT_COMPLETED checks the record through here in a process that may have
 * nothing to resume.
 */
final class SecureEntries {
    private SecureEntries() {}

    /** The value, null when absent, or a throw. */
    static String read(int status, String[] out) throws BootLogin.StoreException {
        if (status == SecureStorageHelper.STATUS_OK) return out[0];
        if (status == SecureStorageHelper.STATUS_NOT_FOUND) return null;
        throw new BootLogin.StoreException(false);
    }

    /** Presence at rest, see BootLogin.entryExists. */
    static boolean exists(Context context, String account) throws BootLogin.StoreException {
        final SecureStorageHelper store = SecureStorageHelper.getInstance(context);
        return BootLogin.entryExists(new BootLogin.EntryStore() {
            @Override
            public boolean hasIncompletePair(String entry) {
                return store.hasIncompletePair(entry);
            }

            @Override
            public boolean exists(String entry) throws BootLogin.StoreException {
                final int status = store.hasCredential(entry);
                if (status == SecureStorageHelper.STATUS_OK) return true;
                if (status == SecureStorageHelper.STATUS_NOT_FOUND) return false;
                throw new BootLogin.StoreException(false);
            }
        }, account);
    }
}
