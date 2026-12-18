package `in`.truerp.truerp_shop

import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.content.pm.Signature
import android.os.Build
import androidx.core.content.FileProvider
import androidx.core.content.pm.PackageInfoCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "truerp_shop/update")
            .setMethodCallHandler { call, result ->
                val path = call.argument<String>("path") ?: ""
                when (call.method) {
                    "info" -> inBackground(result) { info() }
                    // Parsing a large APK takes a moment, so keep it off the UI thread.
                    "verify" -> inBackground(result) { verify(File(path)) }
                    "install" -> try {
                        install(File(path))
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun inBackground(result: MethodChannel.Result, work: () -> Any?) {
        thread {
            val value = try { work() } catch (e: Throwable) { null }
            runOnUiThread { result.success(value) }
        }
    }

    private fun updatesDir() = File(cacheDir, "updates").apply { mkdirs() }

    private fun info(): Map<String, Any> {
        val me = packageManager.getPackageInfo(packageName, 0)
        val build = PackageInfoCompat.getLongVersionCode(me)
        return mapOf("version" to "${me.versionName}+$build", "dir" to updatesDir().absolutePath)
    }

    /**
     * "ok" when Android would accept [apk] as an update of this app, "wrong"
     * when it's an APK that can't be one, "unreadable" when it isn't a whole
     * APK (an error page, a cut-off download).
     */
    private fun verify(apk: File): String {
        val next = packageManager.getPackageArchiveInfo(apk.path, signingFlag) ?: return "unreadable"
        val me = packageManager.getPackageInfo(packageName, signingFlag)
        if (next.packageName != packageName) return "wrong"
        if (PackageInfoCompat.getLongVersionCode(next) <= PackageInfoCompat.getLongVersionCode(me)) return "wrong"
        val minSdk = next.applicationInfo?.minSdkVersion ?: 0
        if (minSdk > Build.VERSION.SDK_INT) return "wrong"
        val mine = signers(me)
        val theirs = signers(next)
        // Some Android versions don't report an archive's signers; the
        // installer checks them anyway.
        val trusted = mine.isEmpty() || theirs.isEmpty() || mine.any { it in theirs }
        return if (trusted) "ok" else "wrong"
    }

    @Suppress("DEPRECATION")
    private val signingFlag =
        if (Build.VERSION.SDK_INT >= 28) PackageManager.GET_SIGNING_CERTIFICATES
        else PackageManager.GET_SIGNATURES

    @Suppress("DEPRECATION")
    private fun signers(p: PackageInfo): Set<Signature> {
        val list: Array<Signature>? = if (Build.VERSION.SDK_INT >= 28) {
            p.signingInfo?.let {
                if (it.hasMultipleSigners()) it.apkContentsSigners else it.signingCertificateHistory
            }
        } else {
            p.signatures
        }
        return list?.toSet() ?: emptySet()
    }

    /** Opens Android's installer, which asks the buyer to confirm. */
    private fun install(apk: File) {
        val uri = FileProvider.getUriForFile(this, "$packageName.updates", apk)
        startActivity(
            Intent(Intent.ACTION_VIEW)
                .setDataAndType(uri, "application/vnd.android.package-archive")
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        )
    }
}
