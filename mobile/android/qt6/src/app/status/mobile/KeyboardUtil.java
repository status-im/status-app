package app.status.mobile;

import android.app.Activity;
import android.content.Context;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.util.Log;
import android.view.View;
import android.view.Window;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.view.inputmethod.InputMethodManager;
import java.util.List;
import androidx.core.graphics.Insets;
import androidx.core.view.ViewCompat;
import androidx.core.view.WindowInsetsAnimationCompat;
import androidx.core.view.WindowInsetsCompat;
import androidx.core.view.WindowInsetsControllerCompat;

public class KeyboardUtil {
    private static final String TAG = "StatusKeyboardUtil";
    private static boolean started = false;
    private static int lastKeyboardHeight = 0;

    public static void start(Activity activity) {
        if (activity == null) return;

        activity.runOnUiThread(() -> {
            if (started) {
                pushKeyboardHeight(lastKeyboardHeight);
                return;
            }

            Window window = activity.getWindow();
            if (window == null) return;

            // Qt takes the decor view's single insets listener and animation callback, so
            // listen alongside it, as Qt does for keyboard visibility
            View decorView = window.getDecorView();
            decorView.getViewTreeObserver().addOnGlobalLayoutListener(
                    () -> updateKeyboardHeight(ViewCompat.getRootWindowInsets(decorView)));

            // Qt dispatches the decor's insets animations on to the subtree
            View content = activity.findViewById(android.R.id.content);
            if (content != null) {
                ViewCompat.setWindowInsetsAnimationCallback(content,
                        new WindowInsetsAnimationCompat.Callback(
                                WindowInsetsAnimationCompat.Callback.DISPATCH_MODE_CONTINUE_ON_SUBTREE) {
                    private WindowInsetsCompat lastInsets;

                    @Override
                    public WindowInsetsCompat onProgress(WindowInsetsCompat insets,
                                                         List<WindowInsetsAnimationCompat> animations) {
                        lastInsets = insets;
                        return insets;
                    }

                    @Override
                    public void onEnd(WindowInsetsAnimationCompat animation) {
                        // The root insets can still be stale here
                        updateKeyboardHeight(lastInsets != null ? lastInsets
                                                                : ViewCompat.getRootWindowInsets(decorView));
                        lastInsets = null;
                    }
                });
            }

            started = true;
            updateKeyboardHeight(ViewCompat.getRootWindowInsets(decorView));
            pushKeyboardHeight(lastKeyboardHeight);
        });
    }

    private static void updateKeyboardHeight(WindowInsetsCompat insets) {
        if (insets == null) return;
        int height = insets.getInsets(WindowInsetsCompat.Type.ime()).bottom;
        if (height != lastKeyboardHeight) {
            lastKeyboardHeight = height;
            pushKeyboardHeight(height);
        }
    }

    private static void pushKeyboardHeight(int height) {
        try {
            nativeOnKeyboardHeightChanged(height);
        } catch (UnsatisfiedLinkError e) {
            Log.w(TAG, "nativeOnKeyboardHeightChanged not yet registered", e);
        }
    }

    // Force a keyboard show request. This helps on Android 16 when Qt misses the first request.
    public static void requestKeyboardShow(Activity activity) {
        if (activity == null) return;

        activity.runOnUiThread(() -> {
            View focusView = activity.getCurrentFocus();
            if (focusView == null) {
                Window window = activity.getWindow();
                if (window != null) {
                    focusView = window.getDecorView();
                }
            }
            requestKeyboardShowOnUiThread(activity, focusView, true);
        });
    }

    public static void requestKeyboardShow(Activity activity, View targetView, boolean allowRefocus) {
        if (activity == null || targetView == null) return;

        if (Looper.myLooper() == Looper.getMainLooper()) {
            requestKeyboardShowOnUiThread(activity, targetView, allowRefocus);
            return;
        }

        activity.runOnUiThread(() -> requestKeyboardShowOnUiThread(activity, targetView, allowRefocus));
    }

    private static void requestKeyboardShowOnUiThread(Activity activity, View targetView, boolean allowRefocus) {
        if (activity == null || targetView == null) return;

        if (!targetView.isFocused()) {
            targetView.requestFocus();
        }

        InputMethodManager imm = (InputMethodManager) activity.getSystemService(Context.INPUT_METHOD_SERVICE);
        if (imm != null) {
            imm.showSoftInput(targetView, InputMethodManager.SHOW_IMPLICIT);
        }

        WindowInsetsControllerCompat compatController = new WindowInsetsControllerCompat(activity.getWindow(), targetView);
        compatController.show(WindowInsetsCompat.Type.ime());

        if (Build.VERSION.SDK_INT >= 30) {
            WindowInsetsController controller = activity.getWindow().getInsetsController();
            if (controller != null) {
                controller.show(WindowInsets.Type.ime());
            }
        }

        if (allowRefocus && Build.VERSION.SDK_INT >= 36 && targetView.onCheckIsTextEditor()) {
            Handler handler = new Handler(Looper.getMainLooper());
            handler.postDelayed(() -> {
                targetView.clearFocus();
                handler.postDelayed(targetView::requestFocus, 50);
            }, 100);
        }
    }

    private static native void nativeOnKeyboardHeightChanged(int height);
}
