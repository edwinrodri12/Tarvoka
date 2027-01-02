package com.godot.game;

import android.os.SystemClock;
import android.util.Log;
import android.view.SurfaceHolder;
import android.view.View;
import android.view.ViewGroup;

import org.godotengine.godot.gl.GLSurfaceView;

import java.lang.ref.WeakReference;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;

/**
 * Keeps the game from coming back black.
 *
 * GLSurfaceView of Godot 4.3 does not wait for the frame being drawn when
 * Android takes the surface away. If the surface is also given back before that
 * frame ends, eglSwapBuffers fails, the surface is marked as bad and nothing
 * ever marks it as good: the game sleeps until the player leaves once more.
 *
 * Here the surface is not let go until the frame ends. A frame that takes too
 * long must not hang the phone: then the surface is made again afterwards.
 */
final class SurfaceGuard implements SurfaceHolder.Callback {
	private static final String TAG = "SurfaceGuard";
	private static final long LONGEST_WAIT_MS = 1500;
	private static final int DRAWING = 0;
	private static final int DONE = 1;
	private static final int LATE = 2;

	private static WeakReference<GLSurfaceView> watched = new WeakReference<>(null);

	private final GLSurfaceView view;

	private SurfaceGuard(GLSurfaceView view) {
		this.view = view;
	}

	/** Call it on every return: the view may be a new one. */
	static void watch(View root) {
		GLSurfaceView found = find(root);
		if (found == null || found == watched.get()) {
			return;
		}
		watched = new WeakReference<>(found);
		// After the callback of the view itself, which was added when it was made.
		found.getHolder().addCallback(new SurfaceGuard(found));
	}

	private static GLSurfaceView find(View root) {
		if (root instanceof GLSurfaceView) {
			return (GLSurfaceView)root;
		}
		if (root instanceof ViewGroup) {
			ViewGroup group = (ViewGroup)root;
			for (int i = 0; i < group.getChildCount(); i++) {
				GLSurfaceView found = find(group.getChildAt(i));
				if (found != null) {
					return found;
				}
			}
		}
		return null;
	}

	@Override
	public void surfaceCreated(SurfaceHolder holder) {}

	@Override
	public void surfaceChanged(SurfaceHolder holder, int format, int width, int height) {}

	@Override
	public void surfaceDestroyed(SurfaceHolder holder) {
		final AtomicInteger frame = new AtomicInteger(DRAWING);
		final CountDownLatch ended = new CountDownLatch(1);
		final long from = SystemClock.elapsedRealtime();
		// The drawing thread attends this as soon as its frame ends, even paused.
		view.queueEvent(() -> {
			if (!frame.compareAndSet(DRAWING, DONE)) {
				Log.w(TAG, "The frame ended after " + (SystemClock.elapsedRealtime() - from) + " ms: new surface");
				view.post(this::renew);
			}
			ended.countDown();
		});
		try {
			ended.await(LONGEST_WAIT_MS, TimeUnit.MILLISECONDS);
		} catch (InterruptedException e) {
			Thread.currentThread().interrupt();
		}
		frame.compareAndSet(DRAWING, LATE);
	}

	// Hiding the view takes the surface away with the drawing thread at rest.
	private void renew() {
		if (view.getVisibility() != View.VISIBLE || !view.getHolder().getSurface().isValid()) {
			return;
		}
		view.setVisibility(View.INVISIBLE);
		view.postDelayed(() -> view.setVisibility(View.VISIBLE), 50);
	}
}