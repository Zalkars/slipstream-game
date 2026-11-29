package com.godot.game;

import android.app.Activity;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RectF;
import android.graphics.Shader;
import android.graphics.Typeface;
import android.os.Build;
import android.os.SystemClock;
import android.view.View;
import android.view.ViewGroup;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;

/** Shows the opening logo and moving lights while the Godot surface is starting. */
public final class SlipstreamStartup extends View {
    private static final String TAG = "slipstream-startup";
    private static final int DARK = 0xff0a0c10;
    private static volatile long openingTime;
    private static final float SOURCE = 1254f;

    private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.FILTER_BITMAP_FLAG);
    private final Path strip = new Path();
    private final RectF markBounds = new RectF();
    private final Bitmap body;
    private final Bitmap trail;
    private final Bitmap car;
    private final Typeface titleFont;
    private final LinearGradient metal = new LinearGradient(0, 0, 0, 1560,
            0xff141b29, DARK, Shader.TileMode.CLAMP);
    private boolean dismissing;

    private SlipstreamStartup(Activity activity) {
        super(activity);
        setTag(TAG);
        setClickable(true);
        setElevation(24 * getResources().getDisplayMetrics().density);
        setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO);
        openingTime = 0;
        body = BitmapFactory.decodeResource(getResources(), R.drawable.slipstream_startup_body);
        trail = BitmapFactory.decodeResource(getResources(), R.drawable.slipstream_startup_trail);
        car = BitmapFactory.decodeResource(getResources(), R.drawable.slipstream_startup_car);
        titleFont = loadTitleFont(activity);
    }

    private static Typeface loadTitleFont(Activity activity) {
        // Raw resources are available before Godot. The cache copy also works
        // on Android 7, which predates Resources.getFont().
        File cached = new File(activity.getCacheDir(), "slipstream-wordmark.ttf");
        try (InputStream source = activity.getResources().openRawResource(R.raw.slipstream_wordmark);
             FileOutputStream target = new FileOutputStream(cached)) {
            byte[] buffer = new byte[4096];
            int length;
            while ((length = source.read(buffer)) != -1) target.write(buffer, 0, length);
        } catch (IOException unavailableCache) {
            return Typeface.create("sans-serif", Typeface.BOLD);
        }
        return Typeface.createFromFile(cached);
    }

    /** A shared clock keeps the car on its route when the Godot surface appears. */
    public static float elapsedSeconds() {
        return openingTime == 0 ? 0f : (SystemClock.uptimeMillis() - openingTime) / 1000f;
    }

    /** Start when the Android system splash is removed, so the drive is visible. */
    public static void begin(Activity activity) {
        openingTime = SystemClock.uptimeMillis();
        SlipstreamStartup view = activity.getWindow().getDecorView().findViewWithTag(TAG);
        if (view != null) view.postInvalidateOnAnimation();
    }

    static void install(Activity activity) {
        if (activity.getWindow().getDecorView().findViewWithTag(TAG) == null) {
            activity.addContentView(new SlipstreamStartup(activity), new ViewGroup.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));
        }
    }

    /** Called from Godot after its first animated frame has been submitted. */
    public static void dismiss(Activity activity) {
        activity.runOnUiThread(() -> {
            SlipstreamStartup view = activity.getWindow().getDecorView().findViewWithTag(TAG);
            if (view == null || view.dismissing) return;
            view.dismissing = true;
            // The matching Godot frame is already drawn and the car is parked.
            // Crossfading two renderers doubles the sprite's edges for 220 ms.
            if (view.getParent() instanceof ViewGroup) {
                ((ViewGroup) view.getParent()).removeView(view);
            }
        });
    }

    @Override
    protected void onDraw(Canvas canvas) {
        super.onDraw(canvas);
        float seconds = elapsedSeconds();
        float scale = Math.min(getWidth() / 720f, getHeight() / 1560f);
        canvas.drawColor(DARK);
        canvas.save();
        canvas.translate((getWidth() - 720 * scale) * 0.5f, (getHeight() - 1560 * scale) * 0.5f);
        canvas.scale(scale, scale);
        canvas.clipRect(0, 0, 720, 1560);
        paint.setAlpha(255);
        paint.setShader(metal);
        canvas.drawRect(0, 0, 720, 1560, paint);
        paint.setShader(null);

        for (int i = 0; i < 6; i++) {
            float x = i * 172f - 260f;
            int alpha = 7 + Math.round(4f * (float) Math.sin(seconds * 0.9f + i * 1.13f));
            stripe(canvas, x, 107f, Color.argb(alpha, 107, 130, 168));
            stripe(canvas, x + 108f, 1.8f, Color.argb(alpha * 2, 136, 163, 204));
        }
        float sweep = (seconds * 770f + 270f) % 1720f - 570f;
        for (int i = 0; i < 9; i++) {
            float width = 16f + i * 12f;
            stripe(canvas, sweep - width * 0.5f, width, 0x06cc2619);
        }
        stripe(canvas, sweep, 2f, 0x60ff6147);

        drawLogo(canvas, seconds);
        drawTitle(canvas, seconds);
        canvas.restore();
        postInvalidateOnAnimation();
    }

    private void drawLogo(Canvas canvas, float seconds) {
        float t = Math.max(0f, Math.min(1f, (seconds - 0.48f) / 1.30f));
        t = 1f - (float) Math.pow(1f - t, 2.3f);
        float u = 1f - t;
        float x = u * u * u * -360f + 3f * u * u * t * 120f
                + 3f * u * t * t * 570f + t * t * t * 962.5f;
        float y = u * u * u * 620f + 3f * u * u * t * 230f
                + 3f * u * t * t * 195f + t * t * t * 212.5f;
        float visible = smooth(0.48f, 0.61f, seconds);
        canvas.save();
        canvas.translate(60f, 368f);
        canvas.scale(600f / SOURCE, 600f / SOURCE);
        paint.setColor(Color.WHITE);
        paint.setAlpha(Math.round(255f * visible));
        if (trail != null) {
            canvas.save();
            canvas.clipRect(0, 0, seconds >= 1.78f ? SOURCE : Math.max(0f, x - 90f), SOURCE);
            markBounds.set(0, 0, SOURCE, SOURCE);
            canvas.drawBitmap(trail, null, markBounds, paint);
            canvas.restore();
        }
        if (car != null && visible > 0f) {
            float dx = 3f * u * u * 480f + 6f * u * t * 450f + 3f * t * t * 392.5f;
            float dy = 3f * u * u * -390f + 6f * u * t * -35f + 3f * t * t * 17.5f;
            float angle = (float) Math.toDegrees(Math.atan2(dy, dx)) * (1f - smooth(1.35f, 1.78f, seconds));
            canvas.save();
            canvas.translate(x, y);
            canvas.rotate(angle);
            markBounds.set(-112.5f, -52.5f, 112.5f, 52.5f);
            canvas.drawBitmap(car, null, markBounds, paint);
            canvas.restore();
        }
        if (body != null) {
            paint.setAlpha(Math.round(255f * smooth(0.05f, 0.65f, seconds)));
            markBounds.set(0, 0, SOURCE, SOURCE);
            canvas.drawBitmap(body, null, markBounds, paint);
        }
        canvas.restore();
    }

    private void drawTitle(Canvas canvas, float seconds) {
        paint.setTypeface(titleFont);
        paint.setTextSize(63f);
        if (Build.VERSION.SDK_INT >= 26) paint.setFontVariationSettings("'wght' 850");
        String title = "SLIPSTREAM";
        float width = paint.measureText(title) + (title.length() - 1) * 2f;
        float x = (720f - width) * 0.5f;
        for (int i = 0; i < title.length(); i++) {
            float fade = smooth(0.85f + i * 0.035f, 1.23f + i * 0.035f, seconds);
            paint.setColor(0xfff1f3f6);
            paint.setAlpha(Math.round(255f * fade));
            String glyph = title.substring(i, i + 1);
            canvas.drawText(glyph, x, 997f + (1f - fade) * 18f, paint);
            x += paint.measureText(glyph) + 2f;
        }
        paint.setAlpha(255);
    }

    private static float smooth(float from, float to, float value) {
        float t = Math.max(0f, Math.min(1f, (value - from) / (to - from)));
        return t * t * (3f - 2f * t);
    }

    private void stripe(Canvas canvas, float x, float width, int color) {
        strip.rewind();
        strip.moveTo(x + 570f, 0);
        strip.lineTo(x + 570f + width, 0);
        strip.lineTo(x + width, 1560);
        strip.lineTo(x, 1560);
        strip.close();
        paint.setColor(color);
        canvas.drawPath(strip, paint);
    }
}
