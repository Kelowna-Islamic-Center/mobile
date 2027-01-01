package com.kelownamasjid.kelowna_islamic_center;

import android.content.Intent;
import android.os.Build;
import android.provider.Settings;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.view.WindowManager;

import androidx.annotation.NonNull;

import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

public class MainActivity extends FlutterActivity {
	// The alarm channel is registered by packages/athan_alarm. This one needs an activity, so it lives here.
	private static final String CUSTOM_AUDIO_CHANNEL = "com.kelownamasjid.kelowna_islamic_center/custom_audio";

	// Screen handling and background picture for the wall clock, also need the activity
	private static final String WALL_DISPLAY_CHANNEL = "com.kelownamasjid.kelowna_islamic_center/wall_display";

	private CustomFilePicker customFilePicker;

	@Override
	public void configureFlutterEngine(@NonNull FlutterEngine flutterEngine) {
		super.configureFlutterEngine(flutterEngine);
		customFilePicker = new CustomFilePicker(this);

		new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), CUSTOM_AUDIO_CHANNEL)
			.setMethodCallHandler((MethodCall call, MethodChannel.Result result) -> {
				if (call.method.equals("pickCustomAudio")) {
					customFilePicker.pickAudio(call.argument("slot"), result);
				} else {
					result.notImplemented();
				}
			});

		new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), WALL_DISPLAY_CHANNEL)
			.setMethodCallHandler((MethodCall call, MethodChannel.Result result) -> {
				boolean enabled = Boolean.TRUE.equals(call.argument("enabled"));
				switch (call.method) {
					case "setKeepScreenOn":
						setKeepScreenOn(enabled);
						result.success(null);
						break;
					case "setFullScreen":
						setBarsHidden(enabled);
						setDrawIntoCutout(enabled);
						result.success(null);
						break;
					case "setBrightness":
						setBrightness(call.argument("level"));
						result.success(null);
						break;
					case "pickBackground":
						customFilePicker.pickBackground(result);
						break;
					default:
						result.notImplemented();
				}
			});
	}

	private void setKeepScreenOn(boolean enabled) {
		if (enabled) {
			getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
		} else {
			getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
		}
	}

	// Of this window only, null for the brightness of the device. Dimming must not make a screen brighter that is already darker.
	private void setBrightness(Double level) {
		WindowManager.LayoutParams attributes = getWindow().getAttributes();
		if (level == null) {
			attributes.screenBrightness = WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE;
		} else {
			// The user's own, from 0 to 255. Reading it needs no permission.
			float current = Settings.System.getInt(getContentResolver(), Settings.System.SCREEN_BRIGHTNESS, 255) / 255f;
			// Never 0, some devices switch the display off then
			attributes.screenBrightness = Math.max(1 / 255f, Math.min(level.floatValue(), current));
		}
		getWindow().setAttributes(attributes);
	}

	// In addition to Flutter's own full screen mode, which is documented to not work for apps that target Android 15 or newer.
	// Both always ask for the same, so they don't get in each other's way.
	private void setBarsHidden(boolean hidden) {
		if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
			return;
		}

		WindowInsetsController controller = getWindow().getInsetsController();
		if (controller == null) {
			return;
		}

		if (hidden) {
			controller.setSystemBarsBehavior(WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE);
			controller.hide(WindowInsets.Type.systemBars());
		} else {
			controller.show(WindowInsets.Type.systemBars());
		}
	}

	// By default Android leaves a black bar beside the camera cutout of a full screen app in landscape
	private void setDrawIntoCutout(boolean enabled) {
		if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) {
			return;
		}

		WindowManager.LayoutParams attributes = getWindow().getAttributes();
		attributes.layoutInDisplayCutoutMode = enabled
			? WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
			: WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_DEFAULT;
		getWindow().setAttributes(attributes);
	}

	@Override
	protected void onActivityResult(int requestCode, int resultCode, Intent data) {
		if (requestCode == CustomFilePicker.REQUEST_CODE) {
			if (customFilePicker != null) {
				customFilePicker.onActivityResult(resultCode, data);
			}
			return;
		}

		super.onActivityResult(requestCode, resultCode, data);
	}

	@Override
	protected void onDestroy() {
		// Must run while the engine is still attached, so a waiting Dart call gets its answer.
		if (customFilePicker != null) {
			customFilePicker.dispose();
		}

		super.onDestroy();
	}
}
