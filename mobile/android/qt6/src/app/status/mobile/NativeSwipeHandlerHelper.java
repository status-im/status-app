package app.status.mobile;

import android.app.Activity;
import android.graphics.Rect;
import android.os.Build;
import android.os.SystemClock;
import android.view.MotionEvent;
import android.view.VelocityTracker;
import android.view.View;
import android.view.ViewGroup;
import android.view.ViewConfiguration;
import android.widget.FrameLayout;
import java.util.Collections;

public class NativeSwipeHandlerHelper {
    private final long nativePtr;
    private final Activity activity;
    private View touchOverlayView;

    // Track in screen coordinates so moving the overlay view during the gesture doesn't distort deltas.
    private float startRawX = 0.0f;
    private float lastRawX = 0.0f;
    private long lastEventTimeMs = 0;
    private float lastVx = 0.0f;
    private boolean active = false;
    private int activePointerId = -1;
    // VelocityTracker uses view-local coords; we compute velocity from rawX instead.
    private VelocityTracker velocityTracker;
    private boolean swiping = false;
    private int touchSlopPx = 0;
    private View passthroughTarget;
    private boolean dismissTapMode = false;
    private float startRawY = 0.0f;

    // Buffered-tap disambiguation: the initial DOWN is not forwarded to the
    // content immediately. We keep a copy and only replay it once the gesture is known to be a
    // tap (on release), a vertical scroll (on first vertical move) or a stationary hold (see
    // holdCommitRunnable). A potential drawer swipe never forwards it, so the content below cannot
    // arm a long-press during the open gesture (#22380).
    private MotionEvent bufferedDown;
    private boolean passthroughStarted = false;

    // Stationary-hold disambiguation (issue #22490): a finger that rests in the edge strip without
    // becoming a horizontal swipe is an intentional long-press (e.g. the chat input paste menu).
    // Once the settle delay elapses without a swipe, replay the buffered DOWN so the content can arm
    // its own long-press. A real drawer swipe crosses the touch slop before this fires, cancelling
    // the timer, so the DOWN is still never forwarded during an open gesture. NOTE: we can't rely on
    // dispatching ACTION_CANCEL on swipe start instead - a QML TapHandler.onLongPressed (message
    // context menu) ignores it and still fires, so withholding the DOWN is the only robust option.
    private Runnable holdCommitRunnable;
    private final int holdCommitDelayMs = ViewConfiguration.getTapTimeout();

    // Handler rect in parent pixels (contentView coordinates).
    private float handlerX = 0.0f;
    private float handlerY = 0.0f;
    private float handlerWidth = 20.0f;
    private float handlerHeight = 20.0f;

    private static native void nativeOnSwipeBegan(long ptr, float velocityX);
    private static native void nativeOnSwipeChanged(long ptr, float deltaX, float velocityX);
    private static native void nativeOnSwipeEnded(long ptr, float deltaX, float velocityX, boolean canceled);
    private static native void nativeOnTapToDismiss(long ptr);

    public NativeSwipeHandlerHelper(long ptr, Activity activity) {
        this.nativePtr = ptr;
        this.activity = activity;
        this.touchSlopPx = ViewConfiguration.get(activity).getScaledTouchSlop();

        createTouchOverlay();
    }

    private void createTouchOverlay() {
        activity.runOnUiThread(() -> {
            touchOverlayView = new View(activity);
            touchOverlayView.setBackgroundColor(0x00000000);

            ViewGroup contentView = (ViewGroup) activity.getWindow().getDecorView().findViewById(android.R.id.content);
            if (contentView == null)
                return;

            FrameLayout.LayoutParams params = new FrameLayout.LayoutParams(
                (int) Math.max(1, handlerWidth),
                (int) Math.max(1, handlerHeight)
            );
            touchOverlayView.setLayoutParams(params);
            touchOverlayView.setX(handlerX);
            touchOverlayView.setY(handlerY);
            touchOverlayView.setClickable(true);
            touchOverlayView.setLongClickable(false);
            touchOverlayView.setElevation(1f);

            holdCommitRunnable = () -> {
                // The finger rested in the edge strip without turning into a swipe or scroll:
                // hand the gesture to the content so it can arm its own long-press (#22490).
                if (active && !swiping && !passthroughStarted)
                    startPassthrough();
            };

            touchOverlayView.setOnTouchListener((v, event) -> {
                final int action = event.getActionMasked();

                if (action == MotionEvent.ACTION_DOWN) {
                    // The overlay view is sized/positioned to the swipe rect, so any DOWN here is in-bounds.
                    final float rawX = event.getRawX();
                    final float rawY = event.getRawY();

                    active = true;
                    swiping = false;
                    passthroughStarted = false;
                    activePointerId = event.getPointerId(0);
                    startRawX = rawX;
                    startRawY = rawY;
                    lastRawX = rawX;
                    lastEventTimeMs = event.getEventTime();
                    lastVx = 0.0f;
                    // Full-window dismiss mode must not forward to WebView, or taps never reach Qt.
                    passthroughTarget = dismissTapMode ? null : findPassthroughTarget(rawX, rawY);

                    if (velocityTracker != null) {
                        velocityTracker.recycle();
                        velocityTracker = null;
                    }
                    velocityTracker = VelocityTracker.obtain();
                    velocityTracker.addMovement(event);

                    // Prevent parents from intercepting once we start.
                    if (touchOverlayView.getParent() instanceof ViewGroup) {
                        ((ViewGroup) touchOverlayView.getParent()).requestDisallowInterceptTouchEvent(true);
                    }

                    // Buffer the DOWN rather than forwarding it now; it's replayed later only if
                    // this turns out to be a tap or a scroll (see class-level note, issue #22380).
                    if (bufferedDown != null) {
                        bufferedDown.recycle();
                        bufferedDown = null;
                    }
                    if (passthroughTarget != null) {
                        bufferedDown = MotionEvent.obtain(event);
                        // Arm the stationary-hold fallback so a long-press that never swipes still
                        // reaches the content (issue #22490).
                        if (holdCommitRunnable != null)
                            touchOverlayView.postDelayed(holdCommitRunnable, holdCommitDelayMs);
                    }
                    return true;
                }

                if (!active) {
                    return false;
                }

                // Keep tracking even if the finger moves out of the original edge bounds.
                if (velocityTracker != null) {
                    velocityTracker.addMovement(event);
                    velocityTracker.computeCurrentVelocity(1000);
                }

                final int idx = activePointerId >= 0 ? event.findPointerIndex(activePointerId) : 0;
                final float rawX = idx >= 0 ? event.getRawX(idx) : event.getRawX();
                final float rawY = idx >= 0 ? event.getRawY(idx) : event.getRawY();
                final long t = event.getEventTime();
                final long dt = Math.max(1, t - lastEventTimeMs);
                final float vx = ((rawX - lastRawX) / (float) dt) * 1000.0f;
                lastRawX = rawX;
                lastEventTimeMs = t;

                if (action == MotionEvent.ACTION_MOVE) {
                    final float dx = rawX - startRawX;
                    final float dy = rawY - startRawY;
                    lastVx = vx;
                    if (!swiping && !passthroughStarted) {
                        if (Math.abs(dx) >= touchSlopPx) {
                            // Horizontal drag -> drawer swipe. The buffered DOWN is discarded
                            // (never forwarded), so no long-press can fire on the content.
                            swiping = true;
                            cancelHoldTimer();
                            if (bufferedDown != null) {
                                bufferedDown.recycle();
                                bufferedDown = null;
                            }
                            nativeOnSwipeBegan(nativePtr, vx);
                        } else if (Math.abs(dy) >= touchSlopPx && passthroughTarget != null) {
                            // Vertical drag starting in the edge strip -> let the content scroll:
                            // replay the buffered DOWN, then forward this move below.
                            startPassthrough();
                        }
                    }
                    if (swiping) {
                        nativeOnSwipeChanged(nativePtr, dx, vx);
                    } else if (passthroughStarted && passthroughTarget != null) {
                        dispatchToTarget(passthroughTarget, event, MotionEvent.ACTION_MOVE);
                    }
                    return true;
                }

                if (action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_CANCEL) {
                    final float dx = rawX - startRawX;
                    final float dy = rawY - startRawY;
                    // Slightly looser than touchSlop so small jitter still counts as a tap.
                    final int tapSlop = Math.max(touchSlopPx * 2, touchSlopPx + 16);
                    final boolean tapLike = (dx * dx + dy * dy) <= (float) tapSlop * tapSlop;
                    final boolean tapToDismiss = dismissTapMode
                            && action == MotionEvent.ACTION_UP
                            && tapLike;

                    // Use the last MOVE velocity; UP often has vx≈0 because there's no delta.
                    if (swiping) {
                        nativeOnSwipeEnded(nativePtr, dx, lastVx, action == MotionEvent.ACTION_CANCEL);
                    } else if (passthroughStarted) {
                        // Finish the scroll/drag we already forwarded (UP or CANCEL).
                        if (passthroughTarget != null)
                            dispatchToTarget(passthroughTarget, event, action);
                    } else if (tapToDismiss) {
                        nativeOnTapToDismiss(nativePtr);
                    } else if (action == MotionEvent.ACTION_UP && tapLike && passthroughTarget != null) {
                        // Quick tap on the edge strip: replay the buffered DOWN and the UP so the
                        // content still gets a tap (no long-press was ever armed).
                        if (bufferedDown != null)
                            dispatchToTarget(passthroughTarget, bufferedDown, MotionEvent.ACTION_DOWN);
                        dispatchToTarget(passthroughTarget, event, MotionEvent.ACTION_UP);
                    }

                    resetGestureState();
                    return true;
                }

                return true;
            });

            contentView.addView(touchOverlayView);
            updateGestureExclusion();
        });
    }

    /** Applies dismiss mode and overlay geometry on the UI thread (posted from Qt/JNI). */
    public void applyTouchOverlayState(boolean dismissMode, float xPx, float yPx, float widthPx, float heightPx) {
        if (activity == null)
            return;

        activity.runOnUiThread(() -> {
            dismissTapMode = dismissMode;
            handlerX = xPx;
            handlerY = yPx;
            handlerWidth = widthPx;
            handlerHeight = heightPx;

            if (touchOverlayView == null)
                return;

            ViewGroup contentView = (ViewGroup) activity.getWindow().getDecorView().findViewById(android.R.id.content);
            if (touchOverlayView.getParent() == null && contentView != null) {
                contentView.addView(touchOverlayView);
            }

            ViewGroup.LayoutParams lp = touchOverlayView.getLayoutParams();
            if (lp != null) {
                lp.width = (int) Math.max(1, handlerWidth);
                lp.height = (int) Math.max(1, handlerHeight);
                touchOverlayView.setLayoutParams(lp);
            }
            touchOverlayView.setX(handlerX);
            touchOverlayView.setY(handlerY);
            touchOverlayView.setElevation(dismissMode ? 48f : 1f);
            touchOverlayView.setVisibility(View.VISIBLE);

            ViewGroup parent = (ViewGroup) touchOverlayView.getParent();
            if (parent != null && dismissMode) {
                parent.bringChildToFront(touchOverlayView);
            }
            updateGestureExclusion();
        });
    }

    /** Hide overlay when QML handler is disabled (e.g. popup opens). Reversible via applyTouchOverlayState. */
    public void hideTouchOverlay() {
        if (activity == null) return;
        activity.runOnUiThread(() -> {
            if (touchOverlayView != null
                    && touchOverlayView.getVisibility() == View.GONE
                    && !active) {
                return;
            }
            cancelActiveGesture();
            resetGestureState();
            dismissTapMode = false;
            if (touchOverlayView != null) touchOverlayView.setVisibility(View.GONE);
        });
    }

    /** Sends ACTION_CANCEL to in-flight passthrough target and ends any active swipe. UI-thread only. */
    private void cancelActiveGesture() {
        // Only cancel the content if we actually forwarded a DOWN to it; a buffered-but-never-sent
        // DOWN needs no cancellation.
        if (active && passthroughStarted && passthroughTarget != null) {
            long t = SystemClock.uptimeMillis();
            MotionEvent cancel = MotionEvent.obtain(t, t, MotionEvent.ACTION_CANCEL, 0f, 0f, 0);
            dispatchToTarget(passthroughTarget, cancel, MotionEvent.ACTION_CANCEL);
            cancel.recycle();
        }
        if (swiping) nativeOnSwipeEnded(nativePtr, 0f, 0f, true);
    }

    /** Cancels a pending stationary-hold commit. UI-thread only. */
    private void cancelHoldTimer() {
        if (touchOverlayView != null && holdCommitRunnable != null)
            touchOverlayView.removeCallbacks(holdCommitRunnable);
    }

    /** Replays the buffered DOWN to the content view, committing to passthrough. UI-thread only. */
    private void startPassthrough() {
        cancelHoldTimer();
        if (passthroughStarted || passthroughTarget == null)
            return;
        if (bufferedDown != null) {
            dispatchToTarget(passthroughTarget, bufferedDown, MotionEvent.ACTION_DOWN);
            bufferedDown.recycle();
            bufferedDown = null;
        }
        passthroughStarted = true;
    }

    /** Releases per-gesture resources and resets flags. UI-thread only. */
    private void resetGestureState() {
        cancelHoldTimer();
        if (velocityTracker != null) {
            velocityTracker.recycle();
            velocityTracker = null;
        }
        if (bufferedDown != null) {
            bufferedDown.recycle();
            bufferedDown = null;
        }
        active = false;
        swiping = false;
        passthroughStarted = false;
        activePointerId = -1;
        passthroughTarget = null;
    }

    private void updateGestureExclusion() {
        if (touchOverlayView == null || Build.VERSION.SDK_INT < Build.VERSION_CODES.Q)
            return;

        int w = (int) Math.max(1, handlerWidth);
        int h = (int) Math.max(1, handlerHeight);
        Rect exclusion = new Rect(0, 0, w, h);
        touchOverlayView.setSystemGestureExclusionRects(Collections.singletonList(exclusion));
    }

    private View findPassthroughTarget(float rawX, float rawY) {
        if (activity == null) return null;
        ViewGroup contentView = (ViewGroup) activity.getWindow().getDecorView().findViewById(android.R.id.content);
        if (contentView == null) return null;
        // A native view over Qt, such as a web view, takes the touch when it is under the finger.
        for (int i = contentView.getChildCount() - 1; i >= 0; i--) {
            View child = contentView.getChildAt(i);
            if (child == null || child == touchOverlayView || child.getVisibility() != View.VISIBLE)
                continue;
            if (findQtView(child) != null)
                break;
            if ((child.isClickable() || child.isFocusable()) && isUnder(child, rawX, rawY))
                return child;
        }
        View qtView = findQtView(contentView);
        if (qtView != null) return qtView;
        for (int i = contentView.getChildCount() - 1; i >= 0; i--) {
            View child = contentView.getChildAt(i);
            if (child != null && child != touchOverlayView && child.getVisibility() == View.VISIBLE) {
                return child;
            }
        }
        return null;
    }

    private static boolean isUnder(View view, float rawX, float rawY) {
        int[] loc = new int[2];
        view.getLocationOnScreen(loc);
        return rawX >= loc[0] && rawX < loc[0] + view.getWidth()
                && rawY >= loc[1] && rawY < loc[1] + view.getHeight();
    }

    private View findQtView(View root) {
        if (root == null || root == touchOverlayView) return null;
        String name = root.getClass().getName();
        if (name.startsWith("org.qtproject.qt.android")) {
            return root;
        }
        if (root instanceof ViewGroup) {
            ViewGroup vg = (ViewGroup) root;
            for (int i = vg.getChildCount() - 1; i >= 0; i--) {
                View match = findQtView(vg.getChildAt(i));
                if (match != null) return match;
            }
        }
        return null;
    }

    private void dispatchToTarget(View target, MotionEvent src, int action) {
        if (target == null) return;
        int[] loc = new int[2];
        target.getLocationOnScreen(loc);
        float localX = src.getRawX() - loc[0];
        float localY = src.getRawY() - loc[1];
        MotionEvent ev = MotionEvent.obtain(src);
        ev.setLocation(localX, localY);
        ev.setAction(action);
        ev.setSource(src.getSource());
        target.dispatchTouchEvent(ev);
        ev.recycle();
    }

    public void cleanup() {
        if (activity == null) return;
        activity.runOnUiThread(() -> {
            if (touchOverlayView != null) {
                ViewGroup parent = (ViewGroup) touchOverlayView.getParent();
                if (parent != null) parent.removeView(touchOverlayView);
                touchOverlayView = null;
            }
            resetGestureState();
        });
    }
}

