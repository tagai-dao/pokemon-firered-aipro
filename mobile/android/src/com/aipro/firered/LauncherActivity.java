package com.aipro.firered;

import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.ComponentName;
import android.content.Intent;
import android.net.Uri;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.widget.Toast;
import androidx.browser.customtabs.CustomTabsClient;
import androidx.browser.customtabs.CustomTabsServiceConnection;
import androidx.browser.customtabs.CustomTabsSession;
import androidx.browser.trusted.TrustedWebActivityIntentBuilder;

public final class LauncherActivity extends Activity {
    private static final Uri GAME = Uri.parse("https://pokemon.tagai.fun/");
    private final Handler handler = new Handler(Looper.getMainLooper());
    private boolean bound;
    private boolean finishedLaunching;

    private final CustomTabsServiceConnection connection = new CustomTabsServiceConnection() {
        @Override
        public void onCustomTabsServiceConnected(ComponentName name, CustomTabsClient client) {
            client.warmup(0);
            launch(client.newSession(null));
        }

        @Override
        public void onServiceDisconnected(ComponentName name) {
            launch(null);
        }
    };

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        String browser = CustomTabsClient.getPackageName(this, null);
        if (browser != null) {
            bound = CustomTabsClient.bindCustomTabsService(this, browser, connection);
        }
        if (bound) {
            handler.postDelayed(() -> launch(null), 2500);
        } else {
            launch(null);
        }
    }

    private void launch(CustomTabsSession session) {
        if (finishedLaunching || isFinishing()) return;
        finishedLaunching = true;
        handler.removeCallbacksAndMessages(null);
        try {
            if (session == null) {
                startActivity(new Intent(Intent.ACTION_VIEW, GAME));
            } else {
                new TrustedWebActivityIntentBuilder(GAME).build(session).launchTrustedWebActivity(this);
            }
        } catch (ActivityNotFoundException error) {
            Toast.makeText(this, "需要浏览器才能打开 Pokémon FireRed AIPRO", Toast.LENGTH_LONG).show();
        }
        finish();
    }

    @Override
    protected void onDestroy() {
        handler.removeCallbacksAndMessages(null);
        if (bound) unbindService(connection);
        super.onDestroy();
    }
}
