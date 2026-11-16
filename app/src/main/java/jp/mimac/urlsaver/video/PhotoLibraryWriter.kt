package jp.mimac.urlsaver.video

import android.content.ContentValues
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import jp.mimac.urlsaver.BuildConfig
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.withContext
import kotlin.coroutines.coroutineContext

/**
 * 項目B: エントリのサムネイル画像（OG画像等）を端末の写真ライブラリへ保存する。
 *
 * - API 29+ は MediaStore.Images への挿入に権限が不要（RELATIVE_PATH を使う）。
 * - API 26-28 は WRITE_EXTERNAL_STORAGE の実行時許可が必要で、
 *   呼び出し側が [hasWritePermission] で確認してから [requestWritePermissionIfNeeded]
 *   相当の導線を出す。ここでは保存処理だけを担い、権限要求は UI 側で行う。
 */
object PhotoLibraryWriter {
    private const val RELATIVE_PATH_API29 = "Pictures/りんばむ"
    private const val DOWNLOAD_TIMEOUT_MILLIS = 20_000
    private const val READ_TIMEOUT_MILLIS = 60_000
    private const val MAX_IMAGE_BYTES = MediaNetworkPolicy.MAX_IMAGE_BYTES
    private const val BUFFER_SIZE = 64 * 1024

    sealed class PhotoSaveResult {
        data class Success(val uri: Uri) : PhotoSaveResult()
        object PermissionDenied : PhotoSaveResult()
        sealed class Failure : PhotoSaveResult()
        object NoImage : Failure()
        object DownloadFailed : Failure()
        object InvalidImage : Failure()
        object SaveFailed : Failure()
    }

    /** API 26-28 でのみ写真ライブラリ保存に実行時許可が必要。API 29+ は常に true。 */
    fun requiresRuntimePermission(): Boolean = Build.VERSION.SDK_INT < Build.VERSION_CODES.Q

    /** API 26-28 で WRITE_EXTERNAL_STORAGE が許可されているか。 */
    fun hasWritePermission(context: Context): Boolean {
        if (!requiresRuntimePermission()) return true
        return androidx.core.content.ContextCompat.checkSelfPermission(
            context,
            android.Manifest.permission.WRITE_EXTERNAL_STORAGE,
        ) == android.content.pm.PackageManager.PERMISSION_GRANTED
    }

    /**
     * サムネイル URL の画像をダウンロードして写真ライブラリへ保存する。
     * 既に保存済みの内部メディア画像ファイル [localImageFile] がある場合はダウンロードせずそれを使う。
     */
    suspend fun saveImageToPhotoLibrary(
        context: Context,
        thumbnailUrl: String?,
        localImageFile: File?,
        displayName: String,
    ): PhotoSaveResult = withContext(Dispatchers.IO) {
        if (requiresRuntimePermission() && !hasWritePermission(context)) {
            return@withContext PhotoSaveResult.PermissionDenied
        }

        val bytes: ByteArray = when {
            localImageFile != null && localImageFile.exists() && localImageFile.isFile -> {
                try {
                    localImageFile.readBytes().also {
                        if (it.size > MAX_IMAGE_BYTES) return@withContext PhotoSaveResult.InvalidImage
                    }
                } catch (_: IOException) {
                    return@withContext PhotoSaveResult.NoImage
                }
            }
            !thumbnailUrl.isNullOrBlank() -> {
                downloadImageBytes(thumbnailUrl) ?: return@withContext PhotoSaveResult.DownloadFailed
            }
            else -> return@withContext PhotoSaveResult.NoImage
        }

        val bitmap = decodeImageBitmap(bytes) ?: return@withContext PhotoSaveResult.InvalidImage
        val jpegBytes = try {
            val output = ByteArrayOutputStream()
            if (!bitmap.compress(Bitmap.CompressFormat.JPEG, 100, output)) {
                return@withContext PhotoSaveResult.SaveFailed
            }
            output.toByteArray()
        } finally {
            bitmap.recycle()
        }

        insertIntoMediaStore(context, jpegBytes, displayName)
    }

    private suspend fun downloadImageBytes(rawUrl: String): ByteArray? {
        if (!MediaNetworkPolicy.isAllowedUrl(
                rawUrl,
                allowLoopbackHttp = BuildConfig.DEBUG && BuildConfig.ALLOW_LOCAL_MEDIA_DOWNLOADS,
            )
        ) {
            return null
        }
        var activeConnection: HttpURLConnection? = null
        val cancellationHandle = coroutineContext[Job]?.invokeOnCompletion {
            activeConnection?.disconnect()
        }
        try {
            val response = MediaNetworkPolicy.openGetResponse(
                rawUrl = rawUrl,
                connectTimeoutMillis = DOWNLOAD_TIMEOUT_MILLIS,
                readTimeoutMillis = READ_TIMEOUT_MILLIS,
                allowLoopbackHttp = BuildConfig.DEBUG && BuildConfig.ALLOW_LOCAL_MEDIA_DOWNLOADS,
                headers = mapOf(
                    "User-Agent" to "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/125 Mobile Safari/537.36",
                    "Accept" to "image/avif,image/webp,image/apng,image/*,*/*;q=0.8",
                    "Accept-Language" to "ja,en-US;q=0.9,en;q=0.8",
                ),
                onConnectionOpened = { activeConnection = it },
            )
            activeConnection = response.connection
            val connection = response.connection
            try {
                currentCoroutineContext().ensureActive()
                val totalBytes = connection.contentLengthLong.takeIf { it > 0L }
                if (totalBytes != null && totalBytes > MAX_IMAGE_BYTES) return null
                val output = ByteArrayOutputStream()
                val input = connection.inputStream
                val buffer = ByteArray(BUFFER_SIZE)
                var downloaded = 0L
                while (true) {
                    currentCoroutineContext().ensureActive()
                    val read = input.read(buffer)
                    if (read < 0) break
                    if (read == 0) continue
                    if (downloaded > MAX_IMAGE_BYTES - read) return null
                    output.write(buffer, 0, read)
                    downloaded += read
                }
                return output.toByteArray()
            } finally {
                connection.disconnect()
            }
        } catch (_: Throwable) {
            return null
        } finally {
            try {
                cancellationHandle?.dispose()
            } catch (_: Throwable) {
                // noop
            }
        }
    }

    private fun decodeImageBitmap(bytes: ByteArray): Bitmap? = try {
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
    } catch (_: Throwable) {
        null
    }

    private fun insertIntoMediaStore(
        context: Context,
        jpegBytes: ByteArray,
        displayName: String,
    ): PhotoSaveResult {
        val resolver = context.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, "$displayName.jpg")
            put(MediaStore.Images.Media.MIME_TYPE, "image/jpeg")
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                put(MediaStore.Images.Media.RELATIVE_PATH, RELATIVE_PATH_API29)
                put(MediaStore.Images.Media.IS_PENDING, 1)
            } else {
                @Suppress("DEPRECATION")
                val directory = File(
                    Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES),
                    "りんばむ",
                )
                directory.mkdirs()
                @Suppress("DEPRECATION")
                put(MediaStore.Images.Media.DATA, File(directory, "$displayName.jpg").absolutePath)
            }
        }
        val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
            ?: return PhotoSaveResult.SaveFailed
        try {
            resolver.openOutputStream(uri)?.use { output ->
                output.write(jpegBytes)
            } ?: return PhotoSaveResult.SaveFailed
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val pendingValues = ContentValues().apply {
                    put(MediaStore.Images.Media.IS_PENDING, 0)
                }
                resolver.update(uri, pendingValues, null, null)
            }
            return PhotoSaveResult.Success(uri)
        } catch (_: Throwable) {
            try {
                resolver.delete(uri, null, null)
            } catch (_: Throwable) {
                // noop
            }
            return PhotoSaveResult.SaveFailed
        }
    }
}
