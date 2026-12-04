package com.xiaodianshi.tv.yst;

import android.app.Service;
import android.content.Intent;
import android.os.IBinder;
import android.view.KeyEvent;
import android.view.View;
import android.view.Gravity;
import android.view.ViewGroup;
import android.view.WindowManager;
import android.widget.LinearLayout;
import android.widget.Button;
import android.widget.FrameLayout;
import android.graphics.PixelFormat;
import android.graphics.Color;
import android.view.LayoutInflater;

public class VirtualRemoteService extends Service {
    private WindowManager windowManager;
    private FrameLayout container;
    private static final int KEY_UP = 19;
    private static final int KEY_DOWN = 20;
    private static final int KEY_LEFT = 21;
    private static final int KEY_RIGHT = 22;
    private static final int KEY_ENTER = 66;
    private static final int KEY_BACK = 4;

    @Override
    public IBinder onBind(Intent intent) {
        return null;
    }

    @Override
    public void onCreate() {
        super.onCreate();
        windowManager = (WindowManager) getSystemService(WINDOW_SERVICE);
        container = new FrameLayout(this);

        WindowManager.LayoutParams params = new WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.TYPE_PHONE,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS
                | WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL,
            PixelFormat.TRANSLUCENT
        );
        params.gravity = Gravity.TOP | Gravity.START;
        params.width = 300;
        params.height = 400;

        container.setBackgroundColor(Color.argb(200, 0, 0, 0));
        addButtons();
        windowManager.addView(container, params);
    }

    private void addButtons() {
        LinearLayout layout = new LinearLayout(this);
        layout.setOrientation(LinearLayout.VERTICAL);
        layout.setPadding(20, 20, 20, 20);
        layout.setGravity(Gravity.CENTER);

        LinearLayout row = new LinearLayout(this);
        row.setOrientation(LinearLayout.HORIZONTAL);

        Button btnL = new Button(this);
        btnL.setText("◀");
        btnL.setOnClickListener(v -> sendKey(KEY_LEFT));
        row.addView(btnL);

        Button btnU = new Button(this);
        btnU.setText("▲");
        btnU.setOnClickListener(v -> sendKey(KEY_UP));
        row.addView(btnU);

        Button btnR = new Button(this);
        btnR.setText("▶");
        btnR.setOnClickListener(v -> sendKey(KEY_RIGHT));
        row.addView(btnR);

        LinearLayout row2 = new LinearLayout(this);
        row2.setOrientation(LinearLayout.HORIZONTAL);

        Button btnD = new Button(this);
        btnD.setText("▼");
        btnD.setOnClickListener(v -> sendKey(KEY_DOWN));
        row2.addView(btnD);

        Button btnOK = new Button(this);
        btnOK.setText("OK");
        btnOK.setOnClickListener(v -> sendKey(KEY_ENTER));
        row2.addView(btnOK);

        Button btnBack = new Button(this);
        btnBack.setText("Back");
        btnBack.setOnClickListener(v -> sendKey(KEY_BACK));
        row2.addView(btnBack);

        layout.addView(row);
        layout.addView(row2);
        container.addView(layout);
    }

    private void sendKey(int keyCode) {
        try {
            Runtime.getRuntime().exec(new String[]{
                "input", "keyevent", String.valueOf(keyCode)
            });
        } catch (Exception e) {
            e.printStackTrace();
        }
    }

    @Override
    public void onDestroy() {
        super.onDestroy();
        if (container != null && windowManager != null) {
            windowManager.removeView(container);
        }
    }
}
