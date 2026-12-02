package io.github.aliaksandrkazarez.steady

import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// Health Connect's permission sheet needs a ComponentActivity.
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // `steady/glance`: publish(json) keeps the home-screen widget's
        // snapshot (GlanceSnapshot.toJson in steady_core) and redraws it.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "steady/glance")
            .setMethodCallHandler { call, result ->
                val json = call.arguments as? String
                if (call.method != "publish" || json == null) {
                    result.notImplemented()
                } else {
                    GlanceWidgetProvider.publish(applicationContext, json)
                    result.success(null)
                }
            }
    }
}
