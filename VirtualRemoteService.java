package com.xiaodianshi.tv.yst;

import android.app.Service;
import android.content.Context;
import android.content.Intent;
import android.content.res.Resources;
import android.graphics.PixelFormat;
import android.os.IBinder;
import android.util.Log;
import android.view.Gravity;
import android.view.LayoutInflater;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowManager;
import android.widget.Button;

public class VirtualRemoteService extends Service {
    private static final String TAG = "VirtualRemote";
    private WindowManager windowManager;
    private View remoteView;

    @Override
    public void onCreate() {
        super.onCreate();
        Log.i(TAG, "VirtualRemoteService onCreate");
        windowManager = (WindowManager) getSystemService(Context.WINDOW_SERVICE);
        remoteView = LayoutInflater.from(this).inflate(getResources().getIdentifier("remote_control", "layout", getPackageName()), null);
        if (remoteView != null) {
            setupButtons();
            addView();
        }
    }

    private void setupButtons() {
        View btn = remoteView.findViewById(getResources().getIdentifier("btn_up", "id", getPackageName()));
        if (btn != null) btn.setOnClickListener(v -> injectKey(103));
        btn = remoteView.findViewById(getResources().getIdentifier("btn_down", "id", getPackageName()));
        if (btn != null) btn.setOnClickListener(v -> injectKey(108));
        btn = remoteView.findViewById(getResources().getIdentifier("btn_left", "id", getPackageName()));
        if (btn != null) btn.setOnClickListener(v -> injectKey(105));
        btn = remoteView.findViewById(getResources().getIdentifier("btn_right", "id", getPackageName()));
        if (btn != null) btn.setOnClickListener(v -> injectKey(106));
        btn = remoteView.findViewById(getResources().getIdentifier("btn_enter", "id", getPackageName()));
        if (btn != null) btn.setOnClickListener(v -> injectKey(28));
        btn = remoteView.findViewById(getResources().getIdentifier("btn_back", "id", getPackageName()));
        if (btn != null) btn.setOnClickListener(v -> injectKey(4));
    }

    private void addView() {
        WindowManager.LayoutParams params = new WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.TYPE_PHONE,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,
            PixelFormat.TRANSLUCENT);
        params.gravity = Gravity.BOTTOM | Gravity.CENTER_HORIZONTAL;
        params.y = 50;
        windowManager.addView(remoteView, params);
    }

    private void injectKey(int keyCode) {
        try {
            String hex = String.format("\\x00\\x00\\x00\\x00\\x00\\x00\\x00\\x01%02x\\x00\\x01\\x00\\x00\\x00\\x00\\x00\\x00\\x00\\x00\\x00\\x00\\x00\\x00\\x00\\x00\\x00", keyCode);
            String cmd = "su -c \"echo -ne '" + hex + "' > /dev/input/event2\"";
            Runtime.getRuntime().exec(cmd);
            Log.i(TAG, "Injected key: " + keyCode);
        } catch (Exception e) {
            Log.e(TAG, "injectKey error: " + e.getMessage());
        }
    }

    @Override
    public IBinder onBind(Intent intent) { return null; }

    @Override
    public void onDestroy() {
        if (remoteView != null && windowManager != null) {
            windowManager.removeView(remoteView);
        }
        super.onDestroy();
    }
}
