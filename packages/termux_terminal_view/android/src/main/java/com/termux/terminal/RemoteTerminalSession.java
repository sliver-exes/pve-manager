package com.termux.terminal;

import java.io.ByteArrayOutputStream;
import java.util.ArrayDeque;

/**
 * A {@link TerminalSession} with no pty and no subprocess (added by termux_terminal_view; not part of
 * Termux). The emulator is fed bytes by {@link #appendOutput(byte[], int, int)} (remote output) and
 * everything the emulator or the view wants to send (keystrokes, pastes, replies to queries like
 * "device attributes") comes out through {@link Listener#onInput(byte[])}.
 * <p>
 * Threading: like the rest of Termux's terminal code, call everything on the main thread.
 */
public final class RemoteTerminalSession extends TerminalSession {

    /** Receives what would have been written to the pty master. */
    public interface Listener {
        /** Bytes to send to the remote side (already UTF-8 encoded). */
        void onInput(byte[] data);

        /** The terminal size in cells changed (also called once when the emulator is created). */
        void onResize(int columns, int rows);
    }

    private Listener mListener;
    /** Colours and bold-as-bright of this session's view; nothing is shared between sessions. */
    private final TerminalColorScheme mColorScheme = new TerminalColorScheme();
    private boolean mAlive = true;
    /** Output that arrived before the view measured itself (the emulator needs a size first). */
    private ArrayDeque<byte[]> mPending = new ArrayDeque<>();
    private int mPendingBytes;
    private boolean mPendingDropLogged;

    /** Most output kept while there is no emulator yet; older output is dropped. */
    public static final int MAX_PENDING_BYTES = 1024 * 1024;

    /** Hands the session to a new owner, e.g. a view created after a remount. */
    public void setListener(Listener listener) {
        mListener = listener;
    }

    public RemoteTerminalSession(Integer transcriptRows, TerminalSessionClient client, Listener listener) {
        super(null, null, new String[0], new String[0], transcriptRows, client);
        mListener = listener;
    }

    public TerminalColorScheme getColorScheme() {
        return mColorScheme;
    }

    /** Remote output into the emulator; buffered until the emulator exists. */
    public void appendOutput(byte[] data, int offset, int count) {
        if (count <= 0) return;
        if (mEmulator == null) {
            appendPending(data, offset, count);
            return;
        }
        feed(data, offset, count);
    }

    /** Keeps at most {@link #MAX_PENDING_BYTES}: the oldest bytes go first (and one log line says so). */
    private void appendPending(byte[] data, int offset, int count) {
        if (count > MAX_PENDING_BYTES) {
            offset += count - MAX_PENDING_BYTES;
            count = MAX_PENDING_BYTES;
        }
        byte[] chunk = new byte[count];
        System.arraycopy(data, offset, chunk, 0, count);
        mPending.addLast(chunk);
        mPendingBytes += count;
        boolean dropped = false;
        while (mPendingBytes > MAX_PENDING_BYTES) {
            byte[] first = mPending.peekFirst();
            int excess = mPendingBytes - MAX_PENDING_BYTES;
            if (first.length <= excess) {
                mPending.removeFirst();
                mPendingBytes -= first.length;
            } else {
                mPending.removeFirst();
                mPending.addFirst(java.util.Arrays.copyOfRange(first, excess, first.length));
                mPendingBytes -= excess;
            }
            dropped = true;
        }
        if (dropped && !mPendingDropLogged) {
            mPendingDropLogged = true;
            Logger.logWarn(mClient, "RemoteTerminalSession",
                "Output before the view was measured is over " + MAX_PENDING_BYTES + " bytes; dropping the oldest");
        }
    }

    /** Bytes held while there is no emulator yet. */
    public int getPendingBytes() {
        return mPendingBytes;
    }

    private void feed(byte[] data, int offset, int count) {
        // TerminalEmulator.append reads from the start of the array.
        byte[] chunk = data;
        if (offset != 0) {
            chunk = new byte[count];
            System.arraycopy(data, offset, chunk, 0, count);
        }
        mEmulator.append(chunk, count);
        notifyScreenUpdate();
    }

    @Override
    public void initializeEmulator(int columns, int rows, int cellWidthPixels, int cellHeightPixels) {
        mEmulator = new TerminalEmulator(this, columns, rows, cellWidthPixels, cellHeightPixels, mTranscriptRows, mClient, mColorScheme);
        mListener.onResize(columns, rows);
        if (mPending != null) {
            ArrayDeque<byte[]> pending = mPending;
            int total = mPendingBytes;
            mPending = null;
            mPendingBytes = 0;
            if (total > 0) {
                byte[] all = new byte[total];
                int at = 0;
                for (byte[] chunk : pending) {
                    System.arraycopy(chunk, 0, all, at, chunk.length);
                    at += chunk.length;
                }
                feed(all, 0, total);
            }
        }
    }

    @Override
    public void updateSize(int columns, int rows, int cellWidthPixels, int cellHeightPixels) {
        if (mEmulator == null) {
            initializeEmulator(columns, rows, cellWidthPixels, cellHeightPixels);
        } else {
            mEmulator.resize(columns, rows, cellWidthPixels, cellHeightPixels);
            mListener.onResize(columns, rows);
        }
    }

    /** What the emulator and the view write: goes to the remote side. */
    @Override
    public void write(byte[] data, int offset, int count) {
        if (!mAlive || count <= 0) return;
        byte[] copy = new byte[count];
        System.arraycopy(data, offset, copy, 0, count);
        mListener.onInput(copy);
    }

    /** Marks the session ended (remote closed); input is dropped afterwards. */
    public void markFinished() {
        mAlive = false;
    }

    @Override
    public boolean isRunning() {
        return mAlive;
    }

    @Override
    public void finishIfRunning() {
        mAlive = false;
    }

    @Override
    public int getPid() {
        return -1;
    }

    @Override
    public String getCwd() {
        return null;
    }
}
