package com.example.car_care

import android.content.Intent
import android.provider.Settings
import java.util.TimeZone
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var externalBackupStorageHandler: ExternalBackupStorageHandler? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "my_cars/notifications")
            .setMethodCallHandler { call, result ->
                if (call.method == "openNotificationSettings") {
                    val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                        putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                    }
                    startActivity(intent)
                    result.success(null)
                } else if (call.method == "getLocalTimeZone") {
                    result.success(TimeZone.getDefault().id)
                } else {
                    result.notImplemented()
                }
            }

        externalBackupStorageHandler?.dispose()
        val storageHandler = ExternalBackupStorageHandler(this)
        externalBackupStorageHandler = storageHandler
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            ExternalBackupStorageHandler.CHANNEL_NAME,
        ).setMethodCallHandler(storageHandler)
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (externalBackupStorageHandler?.onActivityResult(requestCode, resultCode, data) == true) {
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onDestroy() {
        externalBackupStorageHandler?.dispose()
        externalBackupStorageHandler = null
        super.onDestroy()
    }
}
