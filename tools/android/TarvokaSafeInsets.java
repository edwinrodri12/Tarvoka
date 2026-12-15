package com.godot.game;

import android.app.Activity;
import android.graphics.Insets;
import android.os.Build;
import android.os.SystemClock;
import android.util.Log;
import android.view.Surface;
import android.view.SurfaceHolder;
import android.view.SurfaceView;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowInsets;
import java.lang.ref.WeakReference;
import java.util.ArrayList;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicReference;
import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.UsedByGodot;

/**
 * API36 experimental adapter: actual render surface and system safe area in
 * physical screen coordinates. Reads on Android UI thread, never mutates
 * system bars, views, game state, or permissions. No Activity is retained.
 */
public final class TarvokaSafeInsets extends GodotPlugin {
    private static final String TAG = "TARVOKA_SAFE_INSETS";
    // Four normal 250 ms game polls. Expire cached measurements, not the
    // outstanding UI request: a blocked queue must not grow on every poll.
    private static final long MAX_SAMPLE_AGE_MS = 1000L;
    // A request belongs to a particular Activity, not to the plugin lifetime.
    // A stale Activity's UI queue may never drain after recreation.
    private static final class Request {
        final WeakReference<Activity> owner;
        Request(Activity activity) { owner = new WeakReference<>(activity); }
    }
    private final AtomicReference<Request> pending = new AtomicReference<>();
    private final Object publicationLock = new Object();
    private final AtomicBoolean failureReported = new AtomicBoolean(false);
    private static final class Snapshot {
        final WeakReference<Activity> owner;
        final String value;
        final long capturedAt;
        Snapshot(Activity activity, String value, long capturedAt) {
            this.owner = new WeakReference<>(activity);
            this.value = value;
            this.capturedAt = capturedAt;
        }
    }
    private volatile Snapshot snapshot = new Snapshot(null, "", 0L);

    private static boolean fresh(long capturedAt) {
        final long age = SystemClock.elapsedRealtime() - capturedAt;
        return age >= 0L && age < MAX_SAMPLE_AGE_MS;
    }

    private String snapshotFor(Activity activity) {
        final Snapshot current = snapshot;
        return activity != null && current.owner.get() == activity && fresh(current.capturedAt) ? current.value : "";
    }

    public TarvokaSafeInsets(Godot godot) { super(godot); }

    @Override public String getPluginName() { return "TarvokaSafeInsets"; }

    // Only the active lease may publish, invalidate or release its sample.
    // The lock serializes lease replacement and publication; never hold it
    // while scheduling work or reading Android views on the UI thread.
    private boolean owns(Request request, Activity activity) {
        return pending.get() == request && request.owner.get() == activity &&
                getActivity() == activity;
    }

    private void invalidateAfterFailure(Request request, Activity activity, RuntimeException error) {
        synchronized (publicationLock) {
            if (!owns(request, activity)) return;
            snapshot = new Snapshot(null, "", 0L);
            if (failureReported.compareAndSet(false, true)) {
                Log.w(TAG, "snapshot unavailable", error);
            }
        }
    }

    @UsedByGodot
    public String requestSnapshot() {
        final Activity activity = getActivity();
        final Request request;
        final String before;
        synchronized (publicationLock) {
            if (getActivity() != activity) return "";
            if (Build.VERSION.SDK_INT < 36 || activity == null || activity.isFinishing() || activity.isDestroyed()) {
                pending.set(null);
                snapshot = new Snapshot(null, "", 0L);
                return "";
            }
            // Consume expiration before posting. Even if Android executes the
            // new capture inline, this call must expose the invalidation.
            before = snapshotFor(activity);
            if (before.isEmpty()) snapshot = new Snapshot(null, "", 0L);
            final Request current = pending.get();
            if (current != null && current.owner.get() == activity) {
                return before;
            }
            request = new Request(activity);
            pending.set(request);
        }
        try {
            activity.runOnUiThread(() -> {
                try {
                    if (!owns(request, activity)) return;
                    final long started = SystemClock.elapsedRealtime();
                    final String measured = capture(activity);
                    synchronized (publicationLock) {
                        if (!owns(request, activity) || activity.isFinishing() || activity.isDestroyed()) return;
                        // A slow read is not fresh just because it completed now.
                        final Snapshot previous = snapshot;
                        // If the UI recovered before Godot observed expiration,
                        // retire this read. The next poll must see an empty lease
                        // before a replacement can be delivered.
                        final boolean missedExpiry = previous.owner.get() == activity &&
                                !previous.value.isEmpty() && !fresh(previous.capturedAt);
                        final String next = !missedExpiry && fresh(started) && activity.hasWindowFocus() ? measured : "";
                        final boolean changed = !next.equals(snapshotFor(activity));
                        // Even identical geometry refreshes the lease. Re-log after
                        // expiration so the host can pair a new Godot receipt.
                        snapshot = new Snapshot(activity, next, started);
                        if (changed && !next.isEmpty()) Log.i(TAG, next);
                        if (!next.isEmpty()) failureReported.set(false);
                    }
                } catch (RuntimeException error) {
                    invalidateAfterFailure(request, activity, error);
                } finally {
                    pending.compareAndSet(request, null);
                }
            });
        } catch (RuntimeException error) {
            try {
                invalidateAfterFailure(request, activity, error);
            } finally {
                pending.compareAndSet(request, null);
            }
        }
        // Never substitute a changed/renewed sample for the one observed
        // at the start of this call; the following poll acquires it.
        return getActivity() == activity && before.equals(snapshotFor(activity)) ? before : "";
    }

    private static void surfaces(View view, ArrayList<SurfaceView> found) {
        if (!view.isShown() || !view.isAttachedToWindow()) return;
        if (view instanceof SurfaceView && view.getWidth() > 0 && view.getHeight() > 0) {
            found.add((SurfaceView) view);
        }
        if (view instanceof ViewGroup) {
            ViewGroup group = (ViewGroup) view;
            for (int i=0; i<group.getChildCount(); i++) surfaces(group.getChildAt(i),found);
        }
    }

    private static String capture(Activity activity) {
        if (activity.isFinishing() || activity.isDestroyed() || !activity.hasWindowFocus()) return "";
        View decor = activity.getWindow().getDecorView();
        if (decor == null || !decor.isShown() || !decor.isAttachedToWindow() || decor.getWidth() <= 0 || decor.getHeight() <= 0) return "";
        WindowInsets insets = decor.getRootWindowInsets();
        if (insets == null || !insets.isVisible(WindowInsets.Type.navigationBars())) return "";
        Insets excluded = insets.getInsets(WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout());
        int[] location = new int[2];
        decor.getLocationOnScreen(location);
        final int sl = location[0]+excluded.left;
        final int st = location[1]+excluded.top;
        final int sr = location[0]+decor.getWidth()-excluded.right;
        final int sb = location[1]+decor.getHeight()-excluded.bottom;
        if (sr <= sl || sb <= st) return "";
        ArrayList<SurfaceView> found = new ArrayList<>();
        surfaces(decor,found);
        if (found.size() != 1) return ""; // Ambiguous or not initialized.
        SurfaceView surface = found.get(0);
        final SurfaceHolder holder = surface.getHolder();
        final Surface renderSurface = holder == null ? null : holder.getSurface();
        if (renderSurface == null || !renderSurface.isValid()) return "";
        surface.getLocationOnScreen(location);
        final int l=location[0], t=location[1], r=l+surface.getWidth(), b=t+surface.getHeight();
        // The View can survive destruction/recreation of its native surface.
        if (!surface.isAttachedToWindow() || !surface.isShown() || holder.getSurface() != renderSurface || !renderSurface.isValid()) return "";
        if (r <= l || b <= t || Math.max(l,sl) >= Math.min(r,sr) || Math.max(t,st) >= Math.min(b,sb)) return "";
        return "1,"+l+","+t+","+r+","+b+","+sl+","+st+","+sr+","+sb;
    }
}
