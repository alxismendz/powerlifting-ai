package com.utn.powerliftingai.powerlifting_ai_movil

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest
import java.util.concurrent.Executors

/**
 * Canal "powerlifting_ai/actualizacion": versión instalada, revisión del APK
 * descargado (misma app y misma firma) y apertura del instalador de Android.
 *
 * Android exige que cada actualización esté firmada con la misma clave que la
 * app instalada; si no coincide, se avisa antes de abrir el instalador.
 */
class ActualizadorApk(private val actividad: Activity) : MethodChannel.MethodCallHandler {
    private val ejecutor = Executors.newSingleThreadExecutor()
    private val hiloPrincipal = Handler(Looper.getMainLooper())
    private val pm: PackageManager get() = actividad.packageManager

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "versionInstalada" -> {
                val info = infoInstalada(0)
                result.success(mapOf("nombre" to (info.versionName ?: "0.0.0"), "codigo" to codigo(info)))
            }
            "carpetaDescargas" -> result.success(carpeta().absolutePath)
            "sha256" -> enSegundoPlano(result) { sha256(archivo(call)) }
            "revisarApk" -> enSegundoPlano(result) { revisar(archivo(call)) }
            "instalar" -> {
                try {
                    result.success(instalar(archivo(call)))
                } catch (e: Exception) {
                    result.error("INSTALAR", e.message, null)
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun enSegundoPlano(result: MethodChannel.Result, tarea: () -> Any?) {
        ejecutor.execute {
            try {
                val r = tarea()
                hiloPrincipal.post { result.success(r) }
            } catch (e: Exception) {
                hiloPrincipal.post { result.error("ACTUALIZACION", e.message, null) }
            }
        }
    }

    /** Carpeta privada (caché) compartida con el instalador vía FileProvider. */
    private fun carpeta(): File = File(actividad.cacheDir, "actualizaciones").apply { mkdirs() }

    /** Solo se aceptan archivos dentro de la carpeta de actualizaciones. */
    private fun archivo(call: MethodCall): File {
        val f = File(call.argument<String>("ruta") ?: "").canonicalFile
        require(f.parentFile == carpeta().canonicalFile && f.isFile) { "Archivo fuera de la carpeta de actualizaciones" }
        return f
    }

    private fun sha256(f: File): String {
        val md = MessageDigest.getInstance("SHA-256")
        f.inputStream().use { entrada ->
            val buffer = ByteArray(64 * 1024)
            while (true) {
                val n = entrada.read(buffer)
                if (n < 0) break
                md.update(buffer, 0, n)
            }
        }
        return md.digest().joinToString("") { "%02x".format(it) }
    }

    private fun revisar(f: File): Map<String, Any> {
        val bandera = if (Build.VERSION.SDK_INT >= 28) PackageManager.GET_SIGNING_CERTIFICATES
        else @Suppress("DEPRECATION") PackageManager.GET_SIGNATURES
        val apk = pm.getPackageArchiveInfo(f.absolutePath, bandera)
            ?: throw IllegalStateException("El archivo no es un APK válido")
        val instalada = infoInstalada(bandera)
        return mapOf(
            "mismoPaquete" to (apk.packageName == actividad.packageName),
            "mismaFirma" to (firmas(apk).isNotEmpty() && firmas(apk) == firmas(instalada)),
            "codigoVersion" to codigo(apk),
        )
    }

    /** Certificados con los que está firmado el contenido (la clave actual, sin las rotadas). */
    private fun firmas(info: PackageInfo): Set<String> {
        val certificados = if (Build.VERSION.SDK_INT >= 28) info.signingInfo?.apkContentsSigners
        else @Suppress("DEPRECATION") info.signatures
        return certificados?.map { it.toCharsString() }?.toSet() ?: emptySet()
    }

    /** "permiso" si falta autorizar "Instalar apps desconocidas"; "abierto" si se abrió el instalador. */
    private fun instalar(f: File): String {
        if (Build.VERSION.SDK_INT >= 26 && !pm.canRequestPackageInstalls()) {
            actividad.startActivity(
                Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:${actividad.packageName}"))
            )
            return "permiso"
        }
        val uri = FileProvider.getUriForFile(actividad, "${actividad.packageName}.actualizaciones", f)
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        actividad.startActivity(intent)
        return "abierto"
    }

    private fun infoInstalada(banderas: Int): PackageInfo =
        if (Build.VERSION.SDK_INT >= 33) pm.getPackageInfo(actividad.packageName, PackageManager.PackageInfoFlags.of(banderas.toLong()))
        else @Suppress("DEPRECATION") pm.getPackageInfo(actividad.packageName, banderas)

    private fun codigo(info: PackageInfo): Long =
        if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else @Suppress("DEPRECATION") info.versionCode.toLong()
}
