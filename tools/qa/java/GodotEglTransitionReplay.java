/*
 * Copyright (C) 2008 The Android Open Source Project
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *      http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */
/* TARVOKA host QA: deterministic replay of selected state transitions from
 * Godot 4.3 GLSurfaceView.java, revision 77dcf97d82cbfe4e4615475fa52ca03da645dbd8,
 * source Git blob 6a4e9da699e3769e3a903fd35620b7065b82cf97.
 * Adapted to a standalone JVM; EGL destruction and Android logging are stubs.
 * This does not execute the render loop, Android, concurrent threads or a GPU.
 */
public final class GodotEglTransitionReplay {
    private static final boolean LOG_SURFACE = false, LOG_THREADS = false;
    private static final int RENDERMODE_CONTINUOUSLY = 1;
    private static final class Log {
        static void i(String tag, String value) { }
    }
    private static final class EglHelper {
        int destroyed;
        void destroySurface() { destroyed++; }
    }
    private static class Stock {
        final Object sGLThreadManager = new Object();
        final EglHelper mEglHelper = new EglHelper();
        boolean mHasSurface, mWaitingForSurface, mSurfaceIsBad, mHaveEglSurface;
        boolean mPaused, mSizeChanged, mRequestRender, mFinishedCreatingEglSurface;
        int mWidth = 2280, mHeight = 1080, mRenderMode = RENDERMODE_CONTINUOUSLY;
        long getId() { return 1; }

        // Extracted state mutation from the swap-error branch.
        void swapFailed() {
            synchronized (sGLThreadManager) {
                mSurfaceIsBad = true;
                sGLThreadManager.notifyAll();
            }
        }
        // Extracted from stopEglSurfaceLocked().
        void stopEglSurfaceLocked() {
            if (mHaveEglSurface) {
                mHaveEglSurface = false;
                mEglHelper.destroySurface();
            }
        }
        // Extracted callback state updates. The logging is a no-op here.
        public void surfaceCreated() {
            synchronized(sGLThreadManager) {
                if (LOG_THREADS) {
                    Log.i("GLThread", "surfaceCreated tid=" + getId());
                }
                mHasSurface = true;
                mFinishedCreatingEglSurface = false;
                sGLThreadManager.notifyAll();
            }
        }
        public void surfaceDestroyed() {
            synchronized(sGLThreadManager) {
                if (LOG_THREADS) {
                    Log.i("GLThread", "surfaceDestroyed tid=" + getId());
                }
                mHasSurface = false;
                sGLThreadManager.notifyAll();
            }
        }
        // This pair is the stock loss/acquisition branch in guardedRun().
        void reconcileLocked() {
            if ((! mHasSurface) && (! mWaitingForSurface)) {
                if (LOG_SURFACE) {
                    Log.i("GLThread", "noticed surfaceView surface lost tid=" + getId());
                }
                if (mHaveEglSurface) {
                    stopEglSurfaceLocked();
                }
                mWaitingForSurface = true;
                mSurfaceIsBad = false;
                sGLThreadManager.notifyAll();
            }
            if (mHasSurface && mWaitingForSurface) {
                if (LOG_SURFACE) {
                    Log.i("GLThread", "noticed surfaceView surface acquired tid=" + getId());
                }
                mWaitingForSurface = false;
                sGLThreadManager.notifyAll();
            }
        }
        void reconcile() {
            synchronized (sGLThreadManager) { reconcileLocked(); }
        }
        boolean readyToDraw() {
            return (!mPaused) && mHasSurface && (!mSurfaceIsBad)
                    && (mWidth > 0) && (mHeight > 0)
                    && (mRequestRender || (mRenderMode == RENDERMODE_CONTINUOUSLY));
        }
        // Harness assumption: a valid EGL surface can be acquired on demand.
        // This is deliberately NOT a claim about real eglCreateWindowSurface.
        void acquireStub() {
            check(readyToDraw(), "cannot acquire while not ready");
            mHaveEglSurface = true;
            mSizeChanged = false;
            mRequestRender = false;
        }
    }
    private static final class Patched extends Stock {
        long mSurfaceGeneration;
        long observedSurfaceGeneration = -1;
        @Override public void surfaceCreated() {
            synchronized(sGLThreadManager) {
                ++mSurfaceGeneration;
                super.surfaceCreated();
            }
        }
        @Override public void surfaceDestroyed() {
            synchronized(sGLThreadManager) {
                ++mSurfaceGeneration;
                super.surfaceDestroyed();
            }
        }
        @Override void reconcileLocked() {
            // Experimental generation guard, before stock loss/acquisition.
            if (observedSurfaceGeneration != mSurfaceGeneration) {
                if (mSurfaceIsBad || mHaveEglSurface) {
                    Log.i("TARVOKA_EGL_QA", "renew surface generation " + mSurfaceGeneration);
                }
                stopEglSurfaceLocked();
                observedSurfaceGeneration = mSurfaceGeneration;
                mSurfaceIsBad = false;
                mSizeChanged = true;
                mRequestRender = true;
            }
            super.reconcileLocked();
        }
    }
    static void check(boolean ok, String message) {
        if (!ok) throw new AssertionError(message);
    }
    static Stock fresh(boolean patched) {
        Stock s = patched ? new Patched() : new Stock();
        s.surfaceCreated(); s.reconcile(); s.acquireStub();
        return s;
    }
    static void caseResult(String name) { System.out.println("PASS " + name); }
    static void missedReplacement(boolean failureAfterCallbacks) {
        for (boolean patched : new boolean[]{false,true}) {
            Stock s = fresh(patched);
            if (!failureAfterCallbacks) s.swapFailed();
            s.surfaceDestroyed(); s.surfaceCreated();
            if (failureAfterCallbacks) s.swapFailed();
            s.reconcile();
            check(s.readyToDraw() == patched, "missed replacement readiness");
            check(s.mSurfaceIsBad != patched, "missed replacement bad flag");
            check(s.mHaveEglSurface != patched, "stale EGL surface retained");
            check(s.mEglHelper.destroyed == (patched ? 1 : 0), "surface destruction count");
            if (patched) {
                check(s.mSizeChanged && s.mRequestRender, "replacement did not request drawing");
                s.acquireStub(); s.reconcile();
                check(s.readyToDraw() && s.mHaveEglSurface && s.mEglHelper.destroyed == 1,
                      "same generation caused another destruction");
            }
        }
        caseResult(failureAfterCallbacks ? "stale swap after replacement callbacks" : "swap failure before replacement callbacks");
    }
    static void observedLoss() {
        for (boolean patched : new boolean[]{false,true}) {
            Stock s = fresh(patched); s.swapFailed(); s.surfaceDestroyed(); s.reconcile();
            check(s.mWaitingForSurface && !s.readyToDraw() && !s.mSurfaceIsBad, "observed loss");
            s.surfaceCreated(); s.reconcile();
            check(!s.mWaitingForSurface && s.readyToDraw() && s.mEglHelper.destroyed == 1, "observed replacement");
        }
        caseResult("observed destroy then create recovers in both variants");
    }
    static void persistentError() {
        for (boolean patched : new boolean[]{false,true}) {
            Stock s = fresh(patched); s.swapFailed(); s.reconcile(); s.reconcile();
            check(s.mSurfaceIsBad && !s.readyToDraw() && s.mEglHelper.destroyed == 0, "same-generation error falsely cleared");
        }
        caseResult("same-generation failure remains blocked in both variants");
    }
    static void drawingGates() {
        Stock s = fresh(true); s.swapFailed(); s.surfaceDestroyed(); s.surfaceCreated();
        s.mPaused = true; s.reconcile(); check(!s.readyToDraw(), "pause bypass");
        s.mPaused = false; s.mWidth = 0; check(!s.readyToDraw(), "zero width bypass");
        s.mWidth = 2280; s.mHeight = 0; check(!s.readyToDraw(), "zero height bypass");
        s.mHeight = 1080; check(s.readyToDraw(), "valid draw still blocked");
        s.surfaceDestroyed(); s.reconcile(); check(!s.readyToDraw(), "missing surface bypass");
        caseResult("pause dimensions and missing-surface gates preserved");
    }
    static void multipleGenerations() {
        Patched s = (Patched) fresh(true); s.swapFailed();
        for (int i=0; i<4; i++) { s.surfaceDestroyed(); s.surfaceCreated(); }
        s.reconcile(); check(s.observedSurfaceGeneration == 9 && s.readyToDraw() && s.mEglHelper.destroyed == 1, "multiple replacements");
        s.acquireStub(); s.reconcile(); check(s.mEglHelper.destroyed == 1, "duplicate renewal");
        caseResult("coalesced generations renew only once when observed");
    }
    static void initialAbsentSurface() {
        Patched s = new Patched(); s.reconcile();
        check(!s.readyToDraw() && s.mWaitingForSurface && s.mEglHelper.destroyed == 0, "initial absent surface");
        s.surfaceCreated(); s.reconcile(); check(s.readyToDraw(), "first surface not drawable");
        caseResult("initial no-surface state does not draw");
    }
    static void onDemand() {
        Patched s = (Patched) fresh(true); s.mRenderMode=0;
        check(!s.readyToDraw(), "on-demand no-request gate");
        s.swapFailed(); s.surfaceDestroyed(); s.surfaceCreated(); s.reconcile();
        check(s.mRequestRender && s.readyToDraw(), "replacement did not request on-demand render");
        s.acquireStub(); s.reconcile(); check(!s.readyToDraw(), "on-demand became continuous");
        caseResult("on-demand renderer requests one replacement draw");
    }
    public static void main(String[] args) {
        missedReplacement(false); missedReplacement(true); observedLoss(); persistentError();
        drawingGates(); multipleGenerations(); initialAbsentSurface(); onDemand();
        System.out.println("PASS 8 deterministic host state-transition cases; no actual Android/EGL execution");
    }
}
