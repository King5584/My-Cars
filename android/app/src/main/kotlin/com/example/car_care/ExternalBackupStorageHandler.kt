package com.example.car_care

import android.app.Activity
import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.OpenableColumns
import androidx.documentfile.provider.DocumentFile
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.IOException
import java.util.concurrent.Executors

/**
 * معالج التخزين الخارجي عبر Android Storage Access Framework (SAF).
 * يعمل عبر MethodChannel باسم com.mycars.backup/storage دون أي صلاحيات تخزين عامة.
 */
class ExternalBackupStorageHandler(
    private val activity: Activity,
) : MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL_NAME = "com.mycars.backup/storage"
        private const val REQUEST_PICK_DIRECTORY = 41001
        private const val REQUEST_PICK_BACKUP_FILE = 41002
        private const val REQUEST_CREATE_ONE_TIME_BACKUP = 41003
        private const val PUBLIC_BACKUP_SUBFOLDER = "MyCars_Backups"
        private const val MAX_IMPORT_FILE_BYTES = 500L * 1024L * 1024L // 500 MB
        private const val STREAM_BUFFER_SIZE = 64 * 1024 // 64 KB
    }

    private val ioExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    private var pendingPickerResult: MethodChannel.Result? = null
    private var pendingRequestCode: Int? = null
    private var pendingOneTimeSourcePath: String? = null
    private var pendingOneTimeFileName: String? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pickBackupDirectory" -> handlePickBackupDirectory(result)
            "checkBackupDirectoryPermission" -> {
                val treeUri = call.argument<String>("treeUri")
                handleCheckBackupDirectoryPermission(treeUri, result)
            }
            "releaseBackupDirectoryPermission" -> {
                val treeUri = call.argument<String>("treeUri")
                handleReleaseBackupDirectoryPermission(treeUri, result)
            }
            "saveBackupFile" -> {
                val treeUri = call.argument<String>("treeUri")
                val sourcePath = call.argument<String>("sourcePath")
                val fileName = call.argument<String>("fileName")
                val mimeType = call.argument<String>("mimeType") ?: "application/zip"
                handleSaveBackupFile(treeUri, sourcePath, fileName, mimeType, result)
            }
            "saveBackupToPublicDocuments" -> {
                val sourcePath = call.argument<String>("sourcePath")
                val fileName = call.argument<String>("fileName")
                val mimeType = call.argument<String>("mimeType") ?: "application/zip"
                handleSaveBackupToPublicDocuments(sourcePath, fileName, mimeType, result)
            }
            "saveBackupOneTimeWithPicker" -> {
                val sourcePath = call.argument<String>("sourcePath")
                val fileName = call.argument<String>("fileName")
                val mimeType = call.argument<String>("mimeType") ?: "application/zip"
                handleSaveBackupOneTimeWithPicker(sourcePath, fileName, mimeType, result)
            }
            "pickBackupFile" -> handlePickBackupFile(result)
            "listBackupFiles" -> {
                val treeUri = call.argument<String>("treeUri")
                handleListBackupFiles(treeUri, result)
            }
            "deleteBackupFile" -> {
                val fileUri = call.argument<String>("fileUri")
                val expectedName = call.argument<String>("expectedName")
                handleDeleteBackupFile(fileUri, expectedName, result)
            }
            else -> result.notImplemented()
        }
    }

    private fun handlePickBackupDirectory(result: MethodChannel.Result) {
        if (pendingPickerResult != null) {
            result.success(
                mapOf(
                    "status" to "error",
                    "code" to "picker_busy",
                    "message" to "توجد نافذة اختيار مفتوحة حالياً",
                ),
            )
            return
        }

        try {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
                addFlags(
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or
                        Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                        Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or
                        Intent.FLAG_GRANT_PREFIX_URI_PERMISSION,
                )
            }
            pendingPickerResult = result
            pendingRequestCode = REQUEST_PICK_DIRECTORY
            activity.startActivityForResult(intent, REQUEST_PICK_DIRECTORY)
        } catch (e: Exception) {
            pendingPickerResult = null
            pendingRequestCode = null
            result.success(
                mapOf(
                    "status" to "error",
                    "code" to "picker_unavailable",
                    "message" to "تعذر فتح منتقي المجلدات في النظام",
                ),
            )
        }
    }

    private fun handlePickBackupFile(result: MethodChannel.Result) {
        if (pendingPickerResult != null) {
            result.success(
                mapOf(
                    "status" to "error",
                    "code" to "picker_busy",
                    "message" to "توجد نافذة اختيار مفتوحة حالياً",
                ),
            )
            return
        }

        try {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "*/*"
                putExtra(
                    Intent.EXTRA_MIME_TYPES,
                    arrayOf(
                        "application/zip",
                        "application/x-zip-compressed",
                        "application/octet-stream",
                    ),
                )
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            pendingPickerResult = result
            pendingRequestCode = REQUEST_PICK_BACKUP_FILE
            activity.startActivityForResult(intent, REQUEST_PICK_BACKUP_FILE)
        } catch (e: Exception) {
            pendingPickerResult = null
            pendingRequestCode = null
            result.success(
                mapOf(
                    "status" to "error",
                    "code" to "picker_unavailable",
                    "message" to "تعذر فتح منتقي الملفات في النظام",
                ),
            )
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_PICK_DIRECTORY &&
            requestCode != REQUEST_PICK_BACKUP_FILE &&
            requestCode != REQUEST_CREATE_ONE_TIME_BACKUP
        ) {
            return false
        }

        val callback = pendingPickerResult
        val oneTimeSource = pendingOneTimeSourcePath
        val oneTimeName = pendingOneTimeFileName
        pendingPickerResult = null
        pendingRequestCode = null
        pendingOneTimeSourcePath = null
        pendingOneTimeFileName = null

        if (callback == null) {
            return true
        }

        if (resultCode != Activity.RESULT_OK || data?.data == null) {
            callback.success(mapOf("status" to "cancelled"))
            return true
        }

        val selectedUri = data.data!!
        when (requestCode) {
            REQUEST_PICK_DIRECTORY -> completePickDirectory(selectedUri, data.flags, callback)
            REQUEST_PICK_BACKUP_FILE -> completePickBackupFile(selectedUri, callback)
            REQUEST_CREATE_ONE_TIME_BACKUP ->
                completeSaveOneTimeBackup(selectedUri, oneTimeSource, oneTimeName, callback)
        }
        return true
    }

    private fun completePickDirectory(
        treeUri: Uri,
        returnedFlags: Int,
        callback: MethodChannel.Result,
    ) {
        ioExecutor.execute {
            try {
                val grantedFlags = returnedFlags and (
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or
                        Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                    )
                val takeFlags = if (grantedFlags != 0) {
                    grantedFlags
                } else {
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                }

                try {
                    activity.contentResolver.takePersistableUriPermission(treeUri, takeFlags)
                } catch (_: SecurityException) {
                    // بعض المزودين يرفضون أحد الأعلام؛ نحاول بأذونات القراءة والكتابة المباشرة
                    try {
                        activity.contentResolver.takePersistableUriPermission(
                            treeUri,
                            Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
                        )
                    } catch (_: Exception) {
                    }
                }

                val treeDoc = DocumentFile.fromTreeUri(activity, treeUri)
                if (treeDoc == null || !treeDoc.exists() || !treeDoc.canWrite()) {
                    postSuccess(
                        callback,
                        mapOf(
                            "status" to "error",
                            "code" to "permission_denied",
                            "message" to "لا يملك التطبيق إذن الكتابة في المجلد المختار",
                        ),
                    )
                    return@execute
                }

                val displayName = resolveDirectoryDisplayName(treeDoc, treeUri)
                postSuccess(
                    callback,
                    mapOf(
                        "status" to "ok",
                        "treeUri" to treeUri.toString(),
                        "displayName" to displayName,
                    ),
                )
            } catch (e: Exception) {
                postSuccess(
                    callback,
                    mapOf(
                        "status" to "error",
                        "code" to "directory_error",
                        "message" to "تعذر ربط المجلد المختار",
                    ),
                )
            }
        }
    }

    private fun completePickBackupFile(
        fileUri: Uri,
        callback: MethodChannel.Result,
    ) {
        ioExecutor.execute {
            var tempFile: File? = null
            try {
                val displayName = queryDisplayName(fileUri) ?: "backup_import.zip"
                val safeBaseName = displayName.replace(Regex("[^a-zA-Z0-9._-]"), "_")
                val importDir = File(activity.cacheDir, "my_cars_imports")
                if (!importDir.exists()) {
                    importDir.mkdirs()
                }
                tempFile = File(
                    importDir,
                    "import_${System.currentTimeMillis()}_$safeBaseName",
                )

                val input = activity.contentResolver.openInputStream(fileUri)
                    ?: throw IOException("Cannot open input stream")

                var totalBytes = 0L
                input.use { inStream ->
                    FileOutputStream(tempFile).use { outStream ->
                        val buffer = ByteArray(STREAM_BUFFER_SIZE)
                        while (true) {
                            val read = inStream.read(buffer)
                            if (read <= 0) break
                            totalBytes += read
                            if (totalBytes > MAX_IMPORT_FILE_BYTES) {
                                throw IOException("FILE_TOO_LARGE")
                            }
                            outStream.write(buffer, 0, read)
                        }
                        outStream.flush()
                    }
                }

                postSuccess(
                    callback,
                    mapOf(
                        "status" to "ok",
                        "tempPath" to tempFile.absolutePath,
                        "displayName" to displayName,
                        "sizeBytes" to totalBytes,
                    ),
                )
            } catch (e: IOException) {
                tempFile?.delete()
                val code = if (e.message == "FILE_TOO_LARGE") "file_too_large" else "read_failed"
                val message = if (code == "file_too_large") {
                    "حجم ملف النسخة الاحتياطية يتجاوز الحد الآمن المسموح به"
                } else {
                    "تعذر قراءة ملف النسخة الاحتياطية المختار"
                }
                postSuccess(
                    callback,
                    mapOf(
                        "status" to "error",
                        "code" to code,
                        "message" to message,
                    ),
                )
            } catch (_: Exception) {
                tempFile?.delete()
                postSuccess(
                    callback,
                    mapOf(
                        "status" to "error",
                        "code" to "read_failed",
                        "message" to "تعذر قراءة ملف النسخة الاحتياطية المختار",
                    ),
                )
            }
        }
    }

    private fun handleCheckBackupDirectoryPermission(
        treeUriRaw: String?,
        result: MethodChannel.Result,
    ) {
        if (treeUriRaw.isNullOrBlank()) {
            result.success(
                mapOf(
                    "hasPermission" to false,
                    "exists" to false,
                    "canWrite" to false,
                    "reason" to "not_configured",
                ),
            )
            return
        }

        ioExecutor.execute {
            try {
                val uri = Uri.parse(treeUriRaw)
                val persisted = activity.contentResolver.persistedUriPermissions.firstOrNull {
                    it.uri == uri
                }
                val hasPersistedRw =
                    persisted != null && persisted.isReadPermission && persisted.isWritePermission

                if (!hasPersistedRw) {
                    postSuccess(
                        result,
                        mapOf(
                            "hasPermission" to false,
                            "exists" to false,
                            "canWrite" to false,
                            "reason" to "permission_lost",
                        ),
                    )
                    return@execute
                }

                val treeDoc = DocumentFile.fromTreeUri(activity, uri)
                val exists = treeDoc?.exists() == true
                val canWrite = exists && treeDoc?.canWrite() == true
                val displayName = if (treeDoc != null && exists) {
                    resolveDirectoryDisplayName(treeDoc, uri)
                } else {
                    null
                }

                postSuccess(
                    result,
                    mapOf(
                        "hasPermission" to (hasPersistedRw && canWrite),
                        "exists" to exists,
                        "canWrite" to canWrite,
                        "displayName" to displayName,
                        "reason" to when {
                            !exists -> "directory_unavailable"
                            !canWrite -> "permission_lost"
                            else -> "ok"
                        },
                    ),
                )
            } catch (_: Exception) {
                postSuccess(
                    result,
                    mapOf(
                        "hasPermission" to false,
                        "exists" to false,
                        "canWrite" to false,
                        "reason" to "directory_unavailable",
                    ),
                )
            }
        }
    }

    private fun handleReleaseBackupDirectoryPermission(
        treeUriRaw: String?,
        result: MethodChannel.Result,
    ) {
        if (treeUriRaw.isNullOrBlank()) {
            result.success(true)
            return
        }
        try {
            val uri = Uri.parse(treeUriRaw)
            activity.contentResolver.releasePersistableUriPermission(
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
            )
        } catch (_: Exception) {
        }
        result.success(true)
    }

    private fun handleSaveBackupFile(
        treeUriRaw: String?,
        sourcePath: String?,
        requestedFileName: String?,
        mimeType: String,
        result: MethodChannel.Result,
    ) {
        if (treeUriRaw.isNullOrBlank() || sourcePath.isNullOrBlank() || requestedFileName.isNullOrBlank()) {
            result.success(
                mapOf(
                    "status" to "error",
                    "code" to "invalid_arguments",
                    "message" to "بيانات الحفظ الخارجي غير مكتملة",
                ),
            )
            return
        }

        ioExecutor.execute {
            var tempDoc: DocumentFile? = null
            var createdFinalDoc: DocumentFile? = null
            try {
                val sourceFile = File(sourcePath)
                if (!sourceFile.exists() || sourceFile.length() <= 0L) {
                    postSuccess(
                        result,
                        mapOf(
                            "status" to "error",
                            "code" to "source_missing",
                            "message" to "ملف النسخة المؤقت غير موجود أو فارغ",
                        ),
                    )
                    return@execute
                }

                val expectedSize = sourceFile.length()
                val treeUri = Uri.parse(treeUriRaw)

                val persisted = activity.contentResolver.persistedUriPermissions.firstOrNull {
                    it.uri == treeUri
                }
                if (persisted == null || !persisted.isReadPermission || !persisted.isWritePermission) {
                    postSuccess(
                        result,
                        mapOf(
                            "status" to "permission_lost",
                            "code" to "permission_lost",
                            "message" to "لم يعد التطبيق يملك إذن الوصول إلى المجلد",
                        ),
                    )
                    return@execute
                }

                val treeDoc = DocumentFile.fromTreeUri(activity, treeUri)
                if (treeDoc == null || !treeDoc.exists()) {
                    postSuccess(
                        result,
                        mapOf(
                            "status" to "directory_unavailable",
                            "code" to "directory_unavailable",
                            "message" to "المجلد المختار غير متاح حالياً",
                        ),
                    )
                    return@execute
                }
                if (!treeDoc.canWrite()) {
                    postSuccess(
                        result,
                        mapOf(
                            "status" to "permission_lost",
                            "code" to "permission_lost",
                            "message" to "لم يعد التطبيق يملك إذن الكتابة في المجلد",
                        ),
                    )
                    return@execute
                }

                // منع استبدال ملف موجود بنفس الاسم عبر إضافة لاحقة فريدة
                val uniqueFileName = resolveUniqueFileName(treeDoc, requestedFileName)
                val tempFileName = "$uniqueFileName.tmp"

                // محاولة الكتابة عبر ملف مؤقت أولاً ثم إعادة التسمية (آلية نشر ذرية قدر الإمكان)
                var publishedDoc: DocumentFile? = null
                tempDoc = treeDoc.createFile("application/octet-stream", tempFileName)
                if (tempDoc != null) {
                    val writtenBytes = streamCopyToDocument(sourceFile, tempDoc.uri)
                    if (writtenBytes != expectedSize) {
                        throw IOException("WRITE_SIZE_MISMATCH")
                    }
                    val verifiedSize = verifyDocumentReadableAndSize(tempDoc.uri)
                    if (verifiedSize != expectedSize) {
                        throw IOException("VERIFICATION_FAILED")
                    }

                    val renamed = try {
                        tempDoc.renameTo(uniqueFileName)
                    } catch (_: Exception) {
                        false
                    }

                    if (renamed) {
                        publishedDoc = tempDoc
                        tempDoc = null
                    } else {
                        // بعض مزودي التخزين لا يدعمون renameTo على DocumentFile؛ نحذف المؤقت وننشئ النهائي مباشرة
                        try {
                            tempDoc.delete()
                        } catch (_: Exception) {
                        }
                        tempDoc = null
                    }
                }

                if (publishedDoc == null) {
                    createdFinalDoc = treeDoc.createFile(mimeType, uniqueFileName)
                        ?: throw IOException("CREATE_DOCUMENT_FAILED")
                    val writtenBytes = streamCopyToDocument(sourceFile, createdFinalDoc.uri)
                    if (writtenBytes != expectedSize) {
                        throw IOException("WRITE_SIZE_MISMATCH")
                    }
                    val verifiedSize = verifyDocumentReadableAndSize(createdFinalDoc.uri)
                    if (verifiedSize != expectedSize) {
                        throw IOException("VERIFICATION_FAILED")
                    }
                    publishedDoc = createdFinalDoc
                    createdFinalDoc = null
                }

                postSuccess(
                    result,
                    mapOf(
                        "status" to "ok",
                        "fileUri" to publishedDoc.uri.toString(),
                        "fileName" to (publishedDoc.name ?: uniqueFileName),
                        "sizeBytes" to expectedSize,
                        "verified" to true,
                    ),
                )
            } catch (e: IOException) {
                try {
                    tempDoc?.delete()
                } catch (_: Exception) {
                }
                try {
                    createdFinalDoc?.delete()
                } catch (_: Exception) {
                }

                val msgLower = (e.message ?: "").lowercase()
                val isSpaceError = msgLower.contains("enospc") ||
                    msgLower.contains("no space") ||
                    msgLower.contains("not enough space")

                val status = if (isSpaceError) "insufficient_storage" else "error"
                val code = when {
                    isSpaceError -> "insufficient_storage"
                    e.message == "VERIFICATION_FAILED" -> "verification_failed"
                    else -> "write_failed"
                }
                val arabicMessage = when (code) {
                    "insufficient_storage" -> "المساحة التخزينية غير كافية لحفظ النسخة الاحتياطية"
                    "verification_failed" -> "تعذر التحقق من سلامة الملف بعد الحفظ"
                    else -> "تعذر حفظ النسخة الاحتياطية في المجلد المختار"
                }

                postSuccess(
                    result,
                    mapOf(
                        "status" to status,
                        "code" to code,
                        "message" to arabicMessage,
                    ),
                )
            } catch (_: SecurityException) {
                try {
                    tempDoc?.delete()
                } catch (_: Exception) {
                }
                try {
                    createdFinalDoc?.delete()
                } catch (_: Exception) {
                }
                postSuccess(
                    result,
                    mapOf(
                        "status" to "permission_lost",
                        "code" to "permission_lost",
                        "message" to "لم يعد التطبيق يملك إذن الوصول إلى المجلد",
                    ),
                )
            } catch (_: Exception) {
                try {
                    tempDoc?.delete()
                } catch (_: Exception) {
                }
                try {
                    createdFinalDoc?.delete()
                } catch (_: Exception) {
                }
                postSuccess(
                    result,
                    mapOf(
                        "status" to "error",
                        "code" to "write_failed",
                        "message" to "تعذر حفظ النسخة الاحتياطية في المجلد المختار",
                    ),
                )
            }
        }
    }

    private fun handleListBackupFiles(
        treeUriRaw: String?,
        result: MethodChannel.Result,
    ) {
        if (treeUriRaw.isNullOrBlank()) {
            result.success(emptyList<Map<String, Any>>())
            return
        }

        ioExecutor.execute {
            try {
                val uri = Uri.parse(treeUriRaw)
                val treeDoc = DocumentFile.fromTreeUri(activity, uri)
                if (treeDoc == null || !treeDoc.exists()) {
                    postSuccess(result, emptyList<Map<String, Any>>())
                    return@execute
                }
                val items = treeDoc.listFiles()
                    .filter { it.isFile && isOwnedBackupFileName(it.name) }
                    .sortedByDescending { it.lastModified() }
                    .map {
                        mapOf(
                            "name" to (it.name ?: ""),
                            "uri" to it.uri.toString(),
                            "sizeBytes" to it.length(),
                            "lastModified" to it.lastModified(),
                        )
                    }
                postSuccess(result, items)
            } catch (_: Exception) {
                postSuccess(result, emptyList<Map<String, Any>>())
            }
        }
    }

    private fun handleDeleteBackupFile(
        fileUriRaw: String?,
        expectedName: String?,
        result: MethodChannel.Result,
    ) {
        if (fileUriRaw.isNullOrBlank() || !isOwnedBackupFileName(expectedName)) {
            result.success(false)
            return
        }

        ioExecutor.execute {
            try {
                val uri = Uri.parse(fileUriRaw)
                val doc = DocumentFile.fromSingleUri(activity, uri)
                if (doc == null || !doc.exists() || !isOwnedBackupFileName(doc.name)) {
                    postSuccess(result, false)
                    return@execute
                }
                postSuccess(result, doc.delete())
            } catch (_: Exception) {
                postSuccess(result, false)
            }
        }
    }

    private fun streamCopyToDocument(sourceFile: File, targetUri: Uri): Long {
        val outStream = activity.contentResolver.openOutputStream(targetUri, "w")
            ?: throw IOException("Cannot open output stream")
        var total = 0L
        FileInputStream(sourceFile).use { inStream ->
            outStream.use { out ->
                val buffer = ByteArray(STREAM_BUFFER_SIZE)
                while (true) {
                    val read = inStream.read(buffer)
                    if (read <= 0) break
                    out.write(buffer, 0, read)
                    total += read
                }
                out.flush()
            }
        }
        return total
    }

    private fun verifyDocumentReadableAndSize(targetUri: Uri): Long {
        val inStream = activity.contentResolver.openInputStream(targetUri)
            ?: throw IOException("VERIFICATION_FAILED")
        var total = 0L
        inStream.use { stream ->
            val buffer = ByteArray(STREAM_BUFFER_SIZE)
            while (true) {
                val read = stream.read(buffer)
                if (read <= 0) break
                total += read
            }
        }
        return total
    }

    private fun resolveUniqueFileName(treeDoc: DocumentFile, requestedName: String): String {
        if (treeDoc.findFile(requestedName) == null) {
            return requestedName
        }
        val dotIndex = requestedName.lastIndexOf('.')
        val base = if (dotIndex > 0) requestedName.substring(0, dotIndex) else requestedName
        val ext = if (dotIndex > 0) requestedName.substring(dotIndex) else ""

        var counter = 2
        while (counter <= 999) {
            val candidate = "${base}_$counter$ext"
            if (treeDoc.findFile(candidate) == null) {
                return candidate
            }
            counter++
        }
        return "${base}_${System.currentTimeMillis()}$ext"
    }

    private fun resolveDirectoryDisplayName(treeDoc: DocumentFile, treeUri: Uri): String {
        val direct = treeDoc.name?.trim()
        if (!direct.isNullOrEmpty()) {
            return direct
        }
        val lastSegment = treeUri.lastPathSegment ?: return "مجلد النسخ الاحتياطية"
        val colonIdx = lastSegment.lastIndexOf(':')
        val cleaned = if (colonIdx >= 0 && colonIdx + 1 < lastSegment.length) {
            lastSegment.substring(colonIdx + 1)
        } else {
            lastSegment
        }
        return cleaned.substringAfterLast('/').ifBlank { "مجلد النسخ الاحتياطية" }
    }

    private fun queryDisplayName(uri: Uri): String? {
        return try {
            activity.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                ?.use { cursor ->
                    if (cursor.moveToFirst()) {
                        val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                        if (idx >= 0) cursor.getString(idx) else null
                    } else {
                        null
                    }
                }
        } catch (_: Exception) {
            null
        }
    }

    private fun isOwnedBackupFileName(name: String?): Boolean {
        if (name.isNullOrBlank()) return false
        val lower = name.lowercase()
        if (!lower.endsWith(".zip")) return false
        return lower.startsWith("mycars_backup_") || lower.startsWith("backup_")
    }

    private fun postSuccess(result: MethodChannel.Result, payload: Any?) {
        mainHandler.post {
            result.success(payload)
        }
    }

    private fun handleSaveBackupToPublicDocuments(
        sourcePath: String?,
        requestedFileName: String?,
        mimeType: String,
        result: MethodChannel.Result,
    ) {
        if (sourcePath.isNullOrBlank() || requestedFileName.isNullOrBlank()) {
            result.success(
                mapOf(
                    "status" to "error",
                    "code" to "invalid_arguments",
                    "message" to "بيانات الحفظ الخارجي غير مكتملة",
                ),
            )
            return
        }

        ioExecutor.execute {
            var insertedUri: Uri? = null
            var tempLegacyFile: File? = null
            try {
                val sourceFile = File(sourcePath)
                if (!sourceFile.exists() || sourceFile.length() <= 0L) {
                    postSuccess(
                        result,
                        mapOf(
                            "status" to "error",
                            "code" to "source_missing",
                            "message" to "ملف النسخة المؤقت غير موجود أو فارغ",
                        ),
                    )
                    return@execute
                }

                val expectedSize = sourceFile.length()

                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    val relativePath =
                        "${Environment.DIRECTORY_DOCUMENTS}/$PUBLIC_BACKUP_SUBFOLDER"
                    val values = ContentValues().apply {
                        put(MediaStore.MediaColumns.DISPLAY_NAME, requestedFileName)
                        put(MediaStore.MediaColumns.MIME_TYPE, mimeType)
                        put(MediaStore.MediaColumns.RELATIVE_PATH, relativePath)
                        put(MediaStore.MediaColumns.IS_PENDING, 1)
                    }

                    val collection = MediaStore.Files.getContentUri("external")
                    insertedUri = activity.contentResolver.insert(collection, values)
                        ?: throw IOException("MEDIASTORE_INSERT_FAILED")

                    val writtenBytes = streamCopyToDocument(sourceFile, insertedUri)
                    if (writtenBytes != expectedSize) {
                        throw IOException("WRITE_SIZE_MISMATCH")
                    }

                    val verifiedSize = verifyDocumentReadableAndSize(insertedUri)
                    if (verifiedSize != expectedSize) {
                        throw IOException("VERIFICATION_FAILED")
                    }

                    val publishValues = ContentValues().apply {
                        put(MediaStore.MediaColumns.IS_PENDING, 0)
                    }
                    activity.contentResolver.update(insertedUri, publishValues, null, null)

                    val actualName = queryDisplayName(insertedUri) ?: requestedFileName
                    val publishedUri = insertedUri
                    insertedUri = null

                    postSuccess(
                        result,
                        mapOf(
                            "status" to "ok",
                            "fileUri" to publishedUri.toString(),
                            "fileName" to actualName,
                            "sizeBytes" to expectedSize,
                            "verified" to true,
                        ),
                    )
                } else {
                    @Suppress("DEPRECATION")
                    val docsRoot = Environment.getExternalStoragePublicDirectory(
                        Environment.DIRECTORY_DOCUMENTS,
                    )
                    val targetDir = File(docsRoot, PUBLIC_BACKUP_SUBFOLDER)
                    if (!targetDir.exists() && !targetDir.mkdirs()) {
                        throw IOException("MKDIR_FAILED")
                    }
                    val uniqueFile = resolveUniqueLegacyFile(targetDir, requestedFileName)
                    tempLegacyFile = File(targetDir, "${uniqueFile.name}.tmp")
                    FileInputStream(sourceFile).use { input ->
                        FileOutputStream(tempLegacyFile).use { output ->
                            val buffer = ByteArray(STREAM_BUFFER_SIZE)
                            while (true) {
                                val read = input.read(buffer)
                                if (read <= 0) break
                                output.write(buffer, 0, read)
                            }
                            output.flush()
                        }
                    }
                    if (tempLegacyFile.length() != expectedSize) {
                        throw IOException("VERIFICATION_FAILED")
                    }
                    if (!tempLegacyFile.renameTo(uniqueFile)) {
                        throw IOException("RENAME_FAILED")
                    }
                    tempLegacyFile = null

                    postSuccess(
                        result,
                        mapOf(
                            "status" to "ok",
                            "fileUri" to Uri.fromFile(uniqueFile).toString(),
                            "fileName" to uniqueFile.name,
                            "sizeBytes" to expectedSize,
                            "verified" to true,
                        ),
                    )
                }
            } catch (e: IOException) {
                insertedUri?.let {
                    try {
                        activity.contentResolver.delete(it, null, null)
                    } catch (_: Exception) {
                    }
                }
                tempLegacyFile?.delete()

                val msgLower = (e.message ?: "").lowercase()
                val isSpaceError = msgLower.contains("enospc") ||
                    msgLower.contains("no space") ||
                    msgLower.contains("not enough space")

                postSuccess(
                    result,
                    mapOf(
                        "status" to if (isSpaceError) "insufficient_storage" else "error",
                        "code" to if (isSpaceError) "insufficient_storage" else "write_failed",
                        "message" to if (isSpaceError) {
                            "المساحة التخزينية غير كافية لحفظ النسخة الاحتياطية"
                        } else {
                            "تعذر حفظ النسخة الاحتياطية في مجلد المستندات (Documents/MyCars_Backups)"
                        },
                    ),
                )
            } catch (_: Exception) {
                insertedUri?.let {
                    try {
                        activity.contentResolver.delete(it, null, null)
                    } catch (_: Exception) {
                    }
                }
                tempLegacyFile?.delete()
                postSuccess(
                    result,
                    mapOf(
                        "status" to "error",
                        "code" to "write_failed",
                        "message" to "تعذر حفظ النسخة الاحتياطية في مجلد المستندات (Documents/MyCars_Backups)",
                    ),
                )
            }
        }
    }

    private fun handleSaveBackupOneTimeWithPicker(
        sourcePath: String?,
        requestedFileName: String?,
        mimeType: String,
        result: MethodChannel.Result,
    ) {
        if (sourcePath.isNullOrBlank() || requestedFileName.isNullOrBlank()) {
            result.success(
                mapOf(
                    "status" to "error",
                    "code" to "invalid_arguments",
                    "message" to "بيانات الحفظ غير مكتملة",
                ),
            )
            return
        }
        if (pendingPickerResult != null) {
            result.success(
                mapOf(
                    "status" to "error",
                    "code" to "picker_busy",
                    "message" to "توجد نافذة اختيار مفتوحة حالياً",
                ),
            )
            return
        }

        try {
            val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = mimeType
                putExtra(Intent.EXTRA_TITLE, requestedFileName)
            }
            pendingPickerResult = result
            pendingRequestCode = REQUEST_CREATE_ONE_TIME_BACKUP
            pendingOneTimeSourcePath = sourcePath
            pendingOneTimeFileName = requestedFileName
            activity.startActivityForResult(intent, REQUEST_CREATE_ONE_TIME_BACKUP)
        } catch (_: Exception) {
            pendingPickerResult = null
            pendingRequestCode = null
            pendingOneTimeSourcePath = null
            pendingOneTimeFileName = null
            result.success(
                mapOf(
                    "status" to "error",
                    "code" to "picker_unavailable",
                    "message" to "تعذر فتح منتقي مكان الحفظ في النظام",
                ),
            )
        }
    }

    private fun completeSaveOneTimeBackup(
        targetUri: Uri,
        sourcePath: String?,
        fallbackFileName: String?,
        callback: MethodChannel.Result,
    ) {
        if (sourcePath.isNullOrBlank()) {
            callback.success(
                mapOf(
                    "status" to "error",
                    "code" to "source_missing",
                    "message" to "ملف النسخة المؤقت غير موجود",
                ),
            )
            return
        }

        ioExecutor.execute {
            try {
                val sourceFile = File(sourcePath)
                if (!sourceFile.exists() || sourceFile.length() <= 0L) {
                    postSuccess(
                        callback,
                        mapOf(
                            "status" to "error",
                            "code" to "source_missing",
                            "message" to "ملف النسخة المؤقت غير موجود أو فارغ",
                        ),
                    )
                    return@execute
                }

                val expectedSize = sourceFile.length()
                val writtenBytes = streamCopyToDocument(sourceFile, targetUri)
                if (writtenBytes != expectedSize) {
                    throw IOException("WRITE_SIZE_MISMATCH")
                }

                val verifiedSize = verifyDocumentReadableAndSize(targetUri)
                if (verifiedSize != expectedSize) {
                    throw IOException("VERIFICATION_FAILED")
                }

                val actualName = queryDisplayName(targetUri) ?: fallbackFileName ?: "MyCars_Backup.zip"
                postSuccess(
                    callback,
                    mapOf(
                        "status" to "ok",
                        "fileUri" to targetUri.toString(),
                        "fileName" to actualName,
                        "sizeBytes" to expectedSize,
                        "verified" to true,
                    ),
                )
            } catch (e: IOException) {
                try {
                    DocumentsContract.deleteDocument(activity.contentResolver, targetUri)
                } catch (_: Exception) {
                }
                val msgLower = (e.message ?: "").lowercase()
                val isSpaceError = msgLower.contains("enospc") ||
                    msgLower.contains("no space") ||
                    msgLower.contains("not enough space")

                postSuccess(
                    callback,
                    mapOf(
                        "status" to if (isSpaceError) "insufficient_storage" else "error",
                        "code" to if (isSpaceError) "insufficient_storage" else "write_failed",
                        "message" to if (isSpaceError) {
                            "المساحة التخزينية غير كافية لحفظ النسخة الاحتياطية"
                        } else {
                            "تعذر حفظ النسخة الاحتياطية في المكان المختار"
                        },
                    ),
                )
            } catch (_: Exception) {
                try {
                    DocumentsContract.deleteDocument(activity.contentResolver, targetUri)
                } catch (_: Exception) {
                }
                postSuccess(
                    callback,
                    mapOf(
                        "status" to "error",
                        "code" to "write_failed",
                        "message" to "تعذر حفظ النسخة الاحتياطية في المكان المختار",
                    ),
                )
            }
        }
    }

    private fun resolveUniqueLegacyFile(dir: File, requestedName: String): File {
        var candidate = File(dir, requestedName)
        if (!candidate.exists()) return candidate
        val dotIndex = requestedName.lastIndexOf('.')
        val base = if (dotIndex > 0) requestedName.substring(0, dotIndex) else requestedName
        val ext = if (dotIndex > 0) requestedName.substring(dotIndex) else ""
        var counter = 2
        while (counter <= 999) {
            candidate = File(dir, "${base}_$counter$ext")
            if (!candidate.exists()) return candidate
            counter++
        }
        return File(dir, "${base}_${System.currentTimeMillis()}$ext")
    }

    fun dispose() {
        pendingPickerResult = null
        pendingRequestCode = null
        pendingOneTimeSourcePath = null
        pendingOneTimeFileName = null
        ioExecutor.shutdown()
    }
}
