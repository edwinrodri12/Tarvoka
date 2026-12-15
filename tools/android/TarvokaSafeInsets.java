package com.godot.game;

import android.app.Activity;
import android.graphics.Insets;
import android.os.Build;
import android.util.Log;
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
 * API35+ experimental adapter: actual render surface and system safe area in
 * physical screen coordinates. Reads on Android UI thread, never mutates
 * system bars, views, game state, or permissions. No Activity is retained.
 */
public final class TarvokaSafeInsets extends GodotPlugin {
    private static final String TAG = "TARVOKA_SAFE_INSETS";
    // Android 15 already enforces edge-to-edge for targetSdk >= 35.
    // Do not mutate system bars or change the API36 focus policy here.
    private static final int FIRST_EDGE_TO_EDGE_API = 35;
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
        Snapshot(Activity activity, String value) {
            this.owner = new WeakReference<>(activity);
            this.value = value;
        }
    }
    private volatile Snapshot snapshot = new Snapshot(null, "");

    private String snapshotFor(Activity activity) {
        final Snapshot current = snapshot;
        return activity != null && current.owner.get() == activity ? current.value : "";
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
            snapshot = new Snapshot(null, "");
            if (failureReported.compareAndSet(false, true)) {
                Log.w(TAG, "snapshot unavailable", error);
            }
        }
    }

    @UsedByGodot
    public String requestSnapshot() {
        final Activity activity = getActivity();
        final Request request;
        synchronized (publicationLock) {
            if (getActivity() != activity) return "";
            if (Build.VERSION.SDK_INT < FIRST_EDGE_TO_EDGE_API || activity == null || activity.isFinishing() || activity.isDestroyed()) {
                pending.set(null);
                snapshot = new Snapshot(null, "");
                return "";
            }
            final Request current = pending.get();
            if (current != null && current.owner.get() == activity) {
                return snapshotFor(activity);
            }
            request = new Request(activity);
            pending.set(request);
        }
        try {
            activity.runOnUiThread(() -> {
                try {
                    if (!owns(request, activity)) return;
                    final String next = capture(activity);
                    synchronized (publicationLock) {
                        if (!owns(request, activity)) return;
                        // A lifecycle transition during capture must revoke the
                        // previous sample as well as the newly measured one.
                        if (activity.isFinishing() || activity.isDestroyed() || !activity.hasWindowFocus()) {
                            snapshot = new Snapshot(null, "");
                            return;
                        }
                        if (!next.equals(snapshotFor(activity))) {
                            snapshot = new Snapshot(activity, next);
                            if (!next.isEmpty()) Log.i(TAG, next);
                        }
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
        return getActivity() == activity ? snapshotFor(activity) : "";
    }

    private static void surfaces(View view, ArrayList<SurfaceView> found) {
        if (!view.isShown()) return;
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
        if (decor == null || decor.getWidth() <= 0 || decor.getHeight() <= 0) return "";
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
        surface.getLocationOnScreen(location);
        final int l=location[0], t=location[1], r=l+surface.getWidth(), b=t+surface.getHeight();
        if (r <= l || b <= t || Math.max(l,sl) >= Math.min(r,sr) || Math.max(t,st) >= Math.min(b,sb)) return "";
        return "1,"+l+","+t+","+r+","+b+","+sl+","+st+","+sr+","+sb;
    }
}
