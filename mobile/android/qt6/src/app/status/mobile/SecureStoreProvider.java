package app.status.mobile;

import android.content.ContentProvider;
import android.content.ContentValues;
import android.database.Cursor;
import android.net.Uri;
import android.os.Bundle;

/**
 * The secure store's owner (SecureStoreOwner) as reached from the UI process: runs in :statusgo
 * and is not exported. Reachable whether or not StatusGoService is running; the calls arrive on
 * binder threads and the owner serializes them.
 */
public final class SecureStoreProvider extends ContentProvider {
    static final String EXTRA_STATUS = "status";
    static final String EXTRA_VALUE = "value";

    @Override
    public boolean onCreate() {
        return true;
    }

    @Override
    public Bundle call(String method, String arg, Bundle extras) {
        final SecureStoreOwner.Reply reply = SecureStorageHelper.getInstance(getContext())
                .dispatchAsOwner(method, arg, extras == null ? null : extras.getString(EXTRA_VALUE));
        final Bundle out = new Bundle();
        out.putInt(EXTRA_STATUS, reply.status);
        out.putString(EXTRA_VALUE, reply.value);
        return out;
    }

    @Override
    public Cursor query(Uri uri, String[] projection, String selection, String[] selectionArgs, String sortOrder) {
        return null;
    }

    @Override
    public String getType(Uri uri) {
        return null;
    }

    @Override
    public Uri insert(Uri uri, ContentValues values) {
        return null;
    }

    @Override
    public int delete(Uri uri, String selection, String[] selectionArgs) {
        return 0;
    }

    @Override
    public int update(Uri uri, ContentValues values, String selection, String[] selectionArgs) {
        return 0;
    }
}
