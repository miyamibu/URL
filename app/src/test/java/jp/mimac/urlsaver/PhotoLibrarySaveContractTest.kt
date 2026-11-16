package jp.mimac.urlsaver

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * 項目B: 写真アプリへの保存のソース契約テスト。
 *
 * - 詳細画面／メディアビューアから、そのエントリに紐づく画像を端末の写真ライブラリへ
 *   保存する導線を持つ。
 * - API 29+ は MediaStore 経由で権限不要、API 26-28 は WRITE_EXTERNAL_STORAGE の
 *   実行時許可と、権限が無い場合の説明文言を持つ。
 * - 画像が取得できないエントリでは導線を出さない（静かに隠す）。
 */
class PhotoLibrarySaveContractTest {
    @Test
    fun detailScreenShowsPhotoSaveOnlyWhenImageSourceExistsAndCallsPhotoLibraryWriter() {
        val source = File("src/main/java/jp/mimac/urlsaver/ui/UrlSaverRoot.kt").readText()
        val resources = File("src/main/res/values/strings.xml").readText()

        // 導線はサムネイル画像または保存済み画像メディアがあるときだけ出る（静かに隠す）
        assertTrue(source.contains("val hasPhotoSaveSource = !current.thumbnailUrl.isNullOrBlank() ||"))
        assertTrue(source.contains("savedMediaItems.any { it.mediaType == \"IMAGE\" }"))
        // 項目F: 写真保存ボタンの文言はリソース化された（多言語対応）。実体は strings.xml に存在する
        assertTrue(source.contains("OrbitActionText(if (isSavingPhoto) {"))
        assertTrue(source.contains("stringResource(R.string.detail_save_to_photos)"))
        assertTrue(resources.contains("<string name=\"detail_save_to_photos\">写真に保存</string>"))
        // メディアビューアの導線は画像ページのときだけ出る
        assertTrue(source.contains("OrbitActionText(\"この画像を写真に保存\")"))
        assertTrue(source.contains("takeIf { it.mediaType == \"IMAGE\" }"))
        // 保存は PhotoLibraryWriter 経由
        assertTrue(source.contains("PhotoLibraryWriter.saveImageToPhotoLibrary("))
    }

    @Test
    fun photoLibraryWriterUsesMediaStoreAndHandlesLegacyRuntimePermission() {
        val source = File("src/main/java/jp/mimac/urlsaver/video/PhotoLibraryWriter.kt").readText()

        // OS標準の MediaStore.Images に保存する
        assertTrue(source.contains("MediaStore.Images.Media.EXTERNAL_CONTENT_URI"))
        assertTrue(source.contains("put(MediaStore.Images.Media.RELATIVE_PATH, RELATIVE_PATH_API29)"))
        // API 26-28 だけ実行時許可が必要
        assertTrue(source.contains("Build.VERSION.SDK_INT < Build.VERSION_CODES.Q"))
        assertTrue(source.contains("android.Manifest.permission.WRITE_EXTERNAL_STORAGE"))
        // 権限が無い場合は PermissionDenied を返し、UI が説明を担う
        assertTrue(source.contains("object PermissionDenied : PhotoSaveResult()"))
    }

    @Test
    fun manifestDeclaresMaxSdk28WriteExternalStorageForLegacyPhotoSave() {
        val manifest = File("src/main/AndroidManifest.xml").readText()

        assertTrue(manifest.contains("android:name=\"android.permission.WRITE_EXTERNAL_STORAGE\""))
        assertTrue(manifest.contains("android:maxSdkVersion=\"28\""))
    }

    @Test
    fun permissionRationaleExplainsWhyPhotoLibraryAccessIsNeeded() {
        val source = File("src/main/java/jp/mimac/urlsaver/ui/UrlSaverRoot.kt").readText()
        val resources = File("src/main/res/values/strings.xml").readText()

        // 権限が無い場合の説明文言（なぜ必要か）が導線と一緒に存在する
        // 項目F: 文言は strings.xml の detail_photo_permission_rationale / detail_photo_permission_grant_save に移された
        assertTrue(source.contains("stringResource(R.string.detail_photo_permission_rationale)"))
        assertTrue(
            resources.contains(
                "写真への保存には写真ライブラリへの書き込み許可が必要です。端末の写真に保存するために使います。",
            ),
        )
        assertTrue(source.contains("stringResource(R.string.detail_photo_permission_grant_save)"))
        assertTrue(resources.contains("<string name=\"detail_photo_permission_grant_save\">許可して保存</string>"))
        // 権限要求は実行時リクエスト経由
        assertTrue(source.contains("ActivityResultContracts.RequestPermission()"))
    }

    @Test
    fun photoSaveDownloadReusesMediaNetworkPolicyLimits() {
        val source = File("src/main/java/jp/mimac/urlsaver/video/PhotoLibraryWriter.kt").readText()

        // サムネイル直接ダウンロードも既存のネットワークポリシー（上限・URL検証）を通す
        assertTrue(source.contains("MediaNetworkPolicy.isAllowedUrl("))
        assertTrue(source.contains("MediaNetworkPolicy.openGetResponse("))
        assertTrue(source.contains("MediaNetworkPolicy.MAX_IMAGE_BYTES"))
    }

    @Test
    fun photoSaveLeadDoesNotDependOnBackendMediaResolver() {
        val source = File("src/main/java/jp/mimac/urlsaver/ui/UrlSaverRoot.kt").readText()

        // 写真保存の導線はバックエンドresolverやALLOW_LOCAL_MEDIA_DOWNLOADSに依存しない
        val hasPhotoSaveSourceLine = source
            .substringAfter("val hasPhotoSaveSource = ")
            .substringBefore("\n")
        assertFalse(hasPhotoSaveSourceLine.contains("ALLOW_LOCAL_MEDIA_DOWNLOADS"))
        assertFalse(hasPhotoSaveSourceLine.contains("canOfferMediaAction"))
        val showPhotoSaveLine = source
            .substringAfter("val showPhotoSaveAction = ")
            .substringBefore("\n")
        assertFalse(showPhotoSaveLine.contains("ALLOW_LOCAL_MEDIA_DOWNLOADS"))
        assertFalse(showPhotoSaveLine.contains("canOfferMediaAction"))
    }
}
