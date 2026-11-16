# りんばむ 残項目の完遂（2026-11-16）実施報告書 — 完了（全項目 A〜H）

> 対象ブリーフ: `muse-help-20261116-final-items.md`（A〜H: バックアップ／写真保存／ローカルAI提案／診断レポート／ウィジェット／多言語／smoke検証／リリース準備）。既存の報告書は上書きしていない。
>
> **状態: A〜H 全項目完了。ただしストア提出は実施していない（オーナー操作手前で停止・下記「提出直前の状態と必要なオーナー操作」参照）。**

## 現在の状態

| 項目 | 状態 |
|---|---|
| A. 本物のバックアップ／復元 | ✅ 実装・検証完了（両OS） |
| B. 写真アプリへの保存 | ✅ 実装・検証完了（両OS・実機権限挙動は実機のみ残） |
| C. AIタイトル／タグ候補（ローカル） | ✅ 実装・検証完了（両OS） |
| D. クラッシュ／診断レポート（ローカル） | ✅ 実装・検証完了（両OS） |
| E. ホーム画面ウィジェット | ✅ 実装・検証完了（両OS） |
| F. 多言語対応（日本語＋英語） | ✅ 実装・検証完了（両OS・P0導線。未対応範囲は後述） |
| G. エミュレータ／シミュレータ smoke | ✅ 完了（S1〜S12・P1バグは発見→修正→再検証。一部は実機のみ残） |
| H. リリース準備（提出直前まで） | ✅ 完了（README整合・Release/AAB/署名なしArchiveビルド成功。提出直前で停止） |

## セッション開始時のベースライン検証（着手前ゲート）

- `python3 scripts/verify_mobile_ui_contract.py`: **Passed**（着手前確認済み）。
- Android `testDebugUnitTest`（JDK 21）: **586件 / 0失敗 / 0スキップ**（2026-11-15T23:07Z 実行分を確認。合格ライン 586件・0失敗を満たす）。
- 並行セッションとの関係: 作業ツリーには並行セッション由来の未コミット変更が多数存在する。本セッションの変更は、その完了確認後に意味のある単位でコミットする（本セッション単独ではコミットしない）。

## 以下、各項目の実施記録（進行中につき追記していく）
### A. 本物のバックアップ／復元 — 実装・検証完了

**成果物（Android — 前セッション実施分）**
- `app/src/main/java/jp/mimac/urlsaver/data/BackupRepository.kt`（新規）: `rinbam-backup` v1 形式（`backup.json` 1件のZIP、上限: エントリ10万・アーカイブ256MiB・展開512MiB）、`prepareBackup()` / `restoreBackup(input)` マージ復元（重複主キー `normalizedUrl`、既存の userTitle/memo は空欄時のみ補完で決して上書きしない、PENDING_DELETE は ACTIVE/ARCHIVED へ格下げ、個人URL上限到達行は失敗計上）、`releasePreparedArchive()` 一時ファイル破棄（`.rinbam-export-owner-v1` マーカー検査付き）。`BACKUP_PERSONAL_DATA_WARNING` / `BACKUP_MIME_TYPE` / バックアップファイル名 `rinbam-backup-<yyyyMMdd-HHmmss>.zip` を定数提供。
- `ExportViewModel.kt`: `BackupUiState`（isPreparingBackup / isRestoring / preparedBackupArchive / backupError / backupSuccessMessage / lastRestoreResult、`isBackupBusy` 計算）、`requestBackup()` / `markBackupSaved()` / `restoreBackup(inputStream)` / `backupRestoreResultMessage()` / `clearBackupMessages()`。復元エラーは `RinbamBackupError` 系の日本語メッセージ。
- `ExportScreen.kt`: 「バックアップと復元」セクション（警告常時表示、作成/復元ボタン、復元結果件数表示）、SAF CreateDocument（`backupDocumentLauncher`）と OpenDocument（application/zip 固定、`backupRestoreLauncher`）。
- `AppContainer.kt` / `UrlSaverRoot.kt`: `BackupRepository` の DI 接続。
- テスト: `BackupRepositoryTest.kt` 21件（形式・上限・マージ契約・タグ復元・PENDING_DELETE格下げ・列挙子不明行）、`ExportScreenTest.kt` にソース契約テスト2件追加 → Android 計 **609件 / 0失敗 / 0スキップ**（本セッション後半に要再実行）。

**成果物（iOS — 本セッション実施分）**
- `ios/URLSaverShared/Data/BackupArchiveBuilder.swift`（新規）: `RinbamBackup` 定数（形式 `rinbam-backup` v1・`backup.json`・MIME `application/zip`・上限、警告/エラー文言は Android と同一）、`RinbamBackupDocument/Manifest/Entry`（JSONキーは Android と同じ camelCase、タイムスタンプはエポックms）、`BackupArchiveBuilder`（`encodeDocument` / `decodeDocument`（形式・バージョン・件数検証）/ `prepareBackupArchive`（STORED ZIP書き出し、`rinbam-backup-task-<uuid>/` 所有ディレクトリ）/ `parseBackupArchive`（STORED+DEFLATE読み取り）/ `decodeEnumValue`（raw値一致→`_`除去大小無視比較）/ `milliseconds(of:)`・`date(fromMilliseconds:)`）、`BackupZipWriter`（STORED、central directory 完備）、`BackupZipReader`（central directory 走査、EOCD 64KB探索、CRC検証なし読み取り・ method 0/8、上限検査）、`RawDeflate`（RFC1951 raw DEFLATE 自前実装 — Apple `Compression` は RFC1950 ラップで使えないため。固定/動的ハフマン両対応、Swift 6 strict concurrency 対応の不変 `HuffmanTree`）、`BackupCRC32`。
- `ios/URLSaverShared/Data/URLRepository.swift`: `restoreBackup(_:)`（Android と同一マージ契約: 重複normalizedUrlは失敗計上・userTitle/memo空欄時のみ補完・共有のみエントリの昇格と上限検査・タグは`resolveOrCreateBackupLocalTag`で小文字キー重複統合・PENDING_DELETE格下げ・ARCHIVED無archivedAtはcreatedAtフォールバック・`shouldEnqueueMetadataAfterRestore` でAndroid `maybeEnqueueMetadata` と同じ再取得キュー条件）+ `restorableEntry` / `persistBackupMerge`（local_provenance_count・pending_deletion_until・updated_at も更新）/ `backupInsertSQL`。
- `ios/URLSaverShared/Domain/Models.swift`: `ContentContext` / `RecordState` / `MetadataState` / `MetadataError` / `MetadataBodyKind` に `CaseIterable` 追加（`decodeEnumValue` が要求。既存コードへの影響なし）。
- `ios/URLSaveriOS/App/URLSaverAppModel.swift`: `prepareBackupArchive()`（Task.detached・スナップショット→encode→prepare、キャンセル対応）/ `releasePreparedBackupArchive(_:)`（`rinbam-backup-task-` プレフィックス検査付き破棄）/ `restoreBackupArchive(data:)`（parse→マージ→`reload()`）。
- `ios/URLSaveriOS/UI/ExportSheet.swift`: 標準モード末尾に「バックアップと復元」セクション（警告常時表示、作成/復元ボタンと進行中表示、復元結果件数表示「復元しました：追加X件・更新Y件・スキップZ件・失敗W件」）、`ExportDocumentPicker` による保存先選択（onDismiss で一時ファイル破棄）、新規 `BackupDocumentImporter`（`UIDocumentPickerViewController(forOpeningContentTypes:)`・application/zip・asCopy、security-scoped access 管理）、`removeOwnedExportFile` のプレフィックス検査に `rinbam-backup-task-` 追加、`onDisappear` での backup タスク後片付け。
- テスト（iOS）: `BackupArchiveBuilderTests.swift` 19件（ラウンドトリップ・所有権フィルタ・ZIP往復・Android形式DEFLATE読み取り（zlib相互検証済み）・形式検証・列挙子互換(`SHORT_URL`↔`shorturl` 等)・定数契約・エラー文言・ms↔秒変換・RawDeflate直接）+ ソース契約テスト2件（UI可視性・AppModel破棄経路）、`BackupRestoreRepositoryTests.swift` 13件（追加/スキップ/空欄補完/タグのみ/上限/PENDING_DELETE格下げ2件/列挙子不明/小文字列挙子/重複/昇格2件/タグ正規化）。

**検証（iOS）**
- `xcodebuild build`: 成功（app + share extension 両target）。
- `xcodebuild test-without-building`: **320件 / 0失敗 / 3スキップ**（既存318 + 新規2のソース契約テスト。スキップ3は従来からのdevice依存スキップ）。シミュレータ `1776472A-B1CE-454D-B73C-D64B01C7A165`。
- `python3 scripts/verify_mobile_ui_contract.py`: **Passed**（本セッションのUI変更前後で実施）。
- 相互運用検証: iOS STORED書き出しZIPの往復、Android形式（DEFLATE method 8）ZIPのiOS読み取り、JSON形式・列挙子の双方向互換をテストで保証。
- 一時診断ファイル（`ios/test_android_style_backup.zip` / `test_payload.json` / `test_raw_deflate.bin`）は検証後削除済み。

**検証（Android、項目A完了に伴う真の再実行）**
- `./gradlew testDebugUnitTest --rerun-tasks`: **609件 / 0失敗 / 0スキップ**。
- `./gradlew assembleDebug lintDebug`: **BUILD SUCCESSFUL**。
- `python3 scripts/verify_mobile_ui_contract.py`: **Passed**。

**ドキュメント更新**
- `docs/rinbam-canonical-spec.md`: `Export And Backup Boundary` の Deferred「本当のバックアップ/復元」を解消し、新セクション `Backup And Restore`（Adopted）を追加。`Deferred List` からも当該項目を削除。
- `README.md`: `Backup And Restore` セクションを新規追加（両OSSでの使い方・形式・マージ契約・警告）。

**既知の benign 非対称**
- タグ名上限: iOS 40字（`normalizeLocalTagName`）vs Android 50字（`MAX_SHARED_TAG_NAME_LENGTH`）。復元側は常に受け入れ先OSの検査に従うため、実用上の破壊なし。
- iOSのZIP書き出しは STORED、Androidは DEFLATE。両OSの読み取りは両形式をサポートするため相互復元可。

### B. 写真アプリへの保存 — 実装・検証完了

**意図・契約**
- エントリ詳細／メディアビューアから、そのエントリに紐づく画像（サムネイルOG画像、または保存済み内部メディア画像）を端末の写真ライブラリへ保存する導線。画像が取得できないエントリでは導線を出さない（静かに隠す）。権限は各OSの作法に沿って要求し、拒否時には「なぜ必要か」の説明文言を出す。既存のバックエンドresolver経由メディア保存（Instagram動画等）には依存しない別導線。

**成果物（iOS）**
- `ios/URLSaveriOS/Info.plist`: `NSPhotoLibraryAddUsageDescription` 追加（「保存したURLの画像（OG画像等）を端末の写真ライブラリへ保存するために使います。」）。
- `ios/URLSaveriOS/App/URLSaverAppModel.swift`: `AppMediaPhotoStore`（PhotoKitラッパー。`PHPhotoLibrary.requestAuthorization(for: .addOnly)` 追加専用権限のみ要求、`PHAssetCreationRequest` で保存、保存済み内部画像ファイル保存用 `save(item:)`）、`saveEntryThumbnailToPhotoLibrary(entryID:)`（追加専用権限→サムネイル直接ダウンロード（User-Agent/Acceptヘッダ付き・HTTP 2xx検証）→`UIImage` 再エンコード→保存。権限拒否時は「写真への保存には写真ライブラリへの追加許可が必要です。端末の設定から許可できます。」を通知）。
- `ios/URLSaveriOS/UI/DetailView.swift`: 詳細画面アクション列に「写真に保存」ボタン（`canOfferPhotoAction` = `thumbnailURL` が有効なURLのときのみ表示・それ以外は静かに隠す、保存中は「保存中...」）。`AppMediaViewerSheet` にページ選択（`selectedIndex`）と画像ページのときだけ出る「この画像を写真に保存」ボタン、結果文言表示を追加。
- `ios/generate_xcodeproj.rb`: Photos.framework をapp targetにリンク。

**成果物（Android）**
- `app/src/main/AndroidManifest.xml`: `WRITE_EXTERNAL_STORAGE` を `maxSdkVersion="28"` 付きで追加（API 29+では権限不要のため影響なし）。
- `app/src/main/java/jp/mimac/urlsaver/video/PhotoLibraryWriter.kt`（新規）: `MediaStore.Images` への挿入（API 29+ は `RELATIVE_PATH=Pictures/りんばむ` + IS_PENDINGフロー、API 26-28 は `Environment.DIRECTORY_PICTURES/りんばむ` の DATAパス）、`requiresRuntimePermission()`（API 26-28のみtrue）/ `hasWritePermission(context)`、サムネイル直接ダウンロードは既存 `MediaNetworkPolicy`（URL検証・リダイレクト・8MiB画像上限・キャンセル時disconnect）を通す、`Bitmap` 再エンコード→JPEG保存、結果は `PhotoSaveResult`（Success/PermissionDenied/NoImage/DownloadFailed/InvalidImage/SaveFailed）。
- `app/src/main/java/jp/mimac/urlsaver/ui/UrlSaverRoot.kt`（DetailScreen）: 「写真に保存」導線（`hasPhotoSaveSource` = サムネイルURLまたは保存済み画像メディアがあるときのみ表示・それ以外は静かに隠す。`ALLOW_LOCAL_MEDIA_DOWNLOADS`/`canOfferMediaAction` には非依存）、API 26-28 で権限が無いときは説明文言「写真への保存には写真ライブラリへの書き込み許可が必要です。端末の写真に保存するために使います。」+「許可して保存」ボタン（`ActivityResultContracts.RequestPermission` で実行時要求、許可後に保存を再開）、権限拒否時は設定からの許可を案内、`AppMediaViewerDialog` に画像ページのときだけ出る「この画像を写真に保存」ボタンと結果文言表示を追加。

**テスト**
- Android: `app/src/test/java/jp/mimac/urlsaver/PhotoLibrarySaveContractTest.kt`（新規、6件）: 導線の静かな非表示契約、MediaStore/RELATIVE_PATH使用、manifest maxSdkVersion=28、権限説明文言と実行時リクエスト、ネットワークポリシー再利用、バックエンドresolver非依存。
- iOS: `ios/URLSaveriOSTests/ServiceFilterTests.swift` にソース契約テスト1件追加（`testPhotoLibrarySaveUsesAddOnlyAuthorizationAndHidesWithoutImage`）: `.addOnly` 認証・`PHAssetCreationRequest`・詳細/ビューア導線の文言・Info.plist の用途説明を検証。readWrite権限を要求していないことの否定検査込み。

**検証（両OS）**
- 契約スクリプト: `python3 scripts/verify_mobile_ui_contract.py` — 着手前 **Passed**、完了後 **Passed**。
- Android: `./gradlew assembleDebug` **BUILD SUCCESSFUL**、`./gradlew testDebugUnitTest` **615件 / 0失敗 / 0スキップ**（609 + 新規6）、`./gradlew lintDebug` **0 errors**（66 warnings はすべて既存分、新規ファイル由来なし）。JDK 21。
- iOS: `ruby ios/generate_xcodeproj.rb` 再生成 → `xcodebuild build` 成功 → `test-without-building` **321件 / 0失敗 / 3スキップ**（既存320 + 新規1。スキップ3は従来のdevice依存）。シミュレータ `1776472A-B1CE-454D-B73C-D64B01C7A165`。

**実機のみ残**
- 写真ライブラリ権限の実挙動（iOSの `.addOnly` システムプロンプト表示、Android API 26-28 実機での `WRITE_EXTERNAL_STORAGE` 実行時ダイアログ、API 29+ 実機での `Pictures/りんばむ` への実際の書き込み、拒否→設定からの再許可の復帰）はシミュレータ/エミュレータでは完全に確認できないため、**実機のみ残**。項目Gの smoke 検証で可能な範囲（シミュレータの写真への保存成否）を確認する。

**ドキュメント更新**
- `docs/rinbam-canonical-spec.md`: `Detail Screen` Adopted に「写真に保存」導線契約を追加（「将来的に写真アプリ保存も追加できる余地を残す」を解消）、`Media Viewer` Adopted に画像ページ限定の「この画像を写真に保存」を追加（「将来の `写真に保存` ボタン用の場所を残す」を解消）、`Deferred List` から「写真アプリへ直接保存。」を削除。
- `README.md`: `Photo Library Save` セクションを新規追加（両OSの導線・権限・保存形式・ネットワークポリシー）。

### C. AIタイトル／タグ候補（ローカル提案） — 実装・検証完了

**意図・契約（ブリーフ項目C）**
- タイトル未取得やタグ付けの手間を減らす。外部AI APIは zero-cost 制約・キー管理の問題から不使用と確定し、**端末内で完結する提案に限定**。取得済みメタデータ（ページタイトル、description、本文、URL）からタイトル候補を、同一ドメイン・キーワードの重なりから既存タグ候補を出す。**提案は必ずユーザーが確認・採用するまで反映しない**（ワンタップ採用のみ）。オフラインで動作する（DB保存済みデータのみ使用）。

**共通契約（両OSで同一）**
- `LocalSuggestion` 純関数モジュール（Android: `domain/LocalSuggestion.kt` / iOS: `URLSaverShared/Domain/LocalSuggestion.swift`）。
- タイトル候補: `userTitle` と `fetchedTitle` が両方空のときだけ、`shortContentTitle(fetchedBody, bodySummary, description)`（既存の文抽出: URL除去→文境界で先頭文→100字超は `…` 付き切詰め）で候補を1件生成。`UrlRules.normalizeUserTitle`（120字以内）を通るものだけ。
- タグ候補: 既存自作タグから最大3件。**SAME_DOMAIN**（同一 `normalizedHost` のエントリに付いているタグ= 「同じサイトで使っています」）を **KEYWORD_MATCH**（タイトル/本文とタグ名の語重なり=「内容と語が重なります」）より優先。同一理由内はタグ名昇順。割り当て済みタグは常に除外。
- キーワード一致: ラテン文字名は語境界一致（部分語不可）、日本語等は部分文字列一致（分かち書きなしでも機能）、最小2文字。

**成果物（Android）**
- `app/src/main/java/jp/mimac/urlsaver/domain/LocalSuggestion.kt`（新規）: 上記共通契約の純関数。
- `app/src/main/java/jp/mimac/urlsaver/data/TagDao.kt`: `getLocalOnlyTagsForHost(normalizedHost)` 追加（`tags` ⋈ `tag_url_cross_refs` ⋈ `url_entries` で `normalizedHost` 一致・削除済み除外・LOCAL_ONLY限定）。SAME_DOMAIN判定は名前一致ではなくこのRoomクエリが唯一の情報源。
- `TagRepository` / `DefaultTagRepository`: `getLocalTagIdsForHost(normalizedHost): Set<Long>` を追加（他実装は空集合デフォルト）。
- `DetailViewModel`: `sameDomainTagIds: StateFlow<Set<Long>>`（entryの`normalizedHost`確定後に1回取得）。
- `UrlSaverRoot.kt`（DetailScreen）: タイトルパネル直下に「タイトル候補」パネル（候補文+「このタイトルにする」→ 既存の `saveTitle` 導線に乗せUNDO付きで保存）と「タグ候補」パネル（理由文言+タグ名+「追加」→ 既存の `assignTag` 導線）。候補がないときは静かに隠す。採用はタップ操作のみで自動反映なし。

**成果物（iOS）**
- `ios/URLSaverShared/Domain/LocalSuggestion.swift`（新規）: 共通契約と同じAPI・定数・文言。
- `ios/URLSaverShared/Data/URLRepository.swift`: `loadLocalTagIDsForHost(_:)` 追加（`local_tags` ⋈ `local_tag_entries` ⋈ `url_entries` で `normalized_host` 一致）。
- `ios/URLSaveriOS/App/URLSaverAppModel.swift`: `loadLocalTagIDsForHost(_:)` ラッパー。
- `ios/URLSaveriOS/UI/DetailView.swift`: タイトルパネル直下に「タイトル候補」（「このタイトルにする」→ 既存 `model.saveTitle` 導線=UNDO付き）と「タグ候補」（理由文言+タグ名+「追加」→ 既存 `model.addEntry(_:toLocalTag:)` 導線）+ `onAppear` でのsame-domain読み込み。候補がないときは静かに隠す。
- `ios/generate_xcodeproj.rb` 再実行で新規Swiftファイルを3 target（app/extension/tests）に追加。

**テスト（14件追加×2プラットフォーム）**
- Android: `app/src/test/java/jp/mimac/urlsaver/LocalSuggestionTest.kt`（14件）: タイトル候補の生成/本文優先/存在時/不在時、タグ候補のsame-domain優先・割り当て済み除外、ラテン語境界一致、日本語部分一致、最小長、無一致、空候補、上限3件+安定順、複合順序、理由文言。
- iOS: `ios/URLSaveriOSTests/LocalSuggestionTests.swift`（14件）: 同一ケース群。iOS版の語境界判定バグ（`upperBound` の扱い）をこのテストが検出し修正済み。

**検証（両OS）**
- 契約スクリプト: `python3 scripts/verify_mobile_ui_contract.py` — 着手前 **Passed**、完了後 **Passed**。
- Android: `./gradlew assembleDebug` **BUILD SUCCESSFUL**、`./gradlew testDebugUnitTest` **629件 / 0失敗 / 0スキップ**（615 + 新規14）、`./gradlew lintDebug` **0 errors**（66 warnings は既存分と同数）。JDK 21。
- iOS: `xcodebuild build` 成功（app + share extension）→ `build-for-testing` → `test-without-building` **335件 / 0失敗 / 3スキップ**（既存321 + 新規14。スキップ3は従来のdevice依存）。シミュレータ `1776472A-B1CE-454D-B73C-D64B01C7A165`。

**実装メモ**
- iOSの `String.range(of:range:)` の戻り `upperBound` は一致末尾の「次の」位置を指すため、境界判定は `text[found.upperBound]` を直接見る（さらに `index(after:)` を挟むと1文字余計に進む。テストが検出）。
- Android版は `MetadataTitleRules.shortContentTitle` をそのまま再利用。iOSには同関数が無かったため `LocalSuggestion` 内に同一契約の実装を追加（URL除去→文境界→100字制限）。
- same-domain タグIDはエントリの `normalizedHost` が不変である前提で1回だけ取得する（候補出現のたびにクエリしない）。

**ドキュメント更新**
- `docs/rinbam-canonical-spec.md`: `Detail Screen` Adopted に「タイトル候補」「タグ候補」の契約を追加（端末内完結・外部AI不使用・採用まで反映しない）。`Deferred List` の「AIによる要約、タグ候補、日付候補。」を「AIによる要約、日付候補（タイトル／タグ候補は端末内ローカル提案として実装済み…）」に解決。
- `README.md`: `Local Suggestions (Title / Tag)` セクションを新規追加（両OS共通契約・候補生成条件・採用導線・静かな非表示）。

### D. クラッシュ／診断レポート（ローカル方式） — 実装・検証完了

**意図・契約（ブリーフ項目D）**
- 不具合報告の際の状況伝達手段として、クラッシュ／異常終了の記録を**端末内**に残し、サポート連絡導線から診断情報（アプリ版、OS、端末種別、直近エラーログ要約）を**ユーザーが確認した上で**共有できるようにする。外部送信サービスは zero-cost かつアカウント不要の適格なものが無いため、端末内記録＋ユーザー操作による共有に限定。**自動送信はしない**。**個人データ（保存URL・メモ等）を診断情報に含めない**。

**共通契約（両OSで同一）**
- `DiagnosticsReportRules` 純関数モジュール（Android: `domain/DiagnosticsReportRules.kt` / iOS: `URLSaverShared/Domain/DiagnosticsReportRules.swift`）。
- `crashLogLine(classifier, message, stackFrames, atEpochMillis)`: 例外クラス名（60字上限）+メッセージ冒頭（120字上限・空白正規化）+スタック冒頭3フレーム（`クラス.メソッド(ファイル:行)` 抽出）+ISOタイムスタンプ。行全体300字上限。
- 個人データマーカー（`url=`, `url:`, `memo`, `title=`, `user@`, `@gmail`, `@icloud`, `password`, `accesstoken`, `authtoken`, `cookie`、大小無視）を含む入力は**マーカー以降を打ち切り**（サニタイズ）。マーカーが行頭なら行全体を破棄。
- `appendCrashLog(existing, newLine)`: 最大20件、超過分は古い方から破棄。
- `diagnosticReportBody(...)`: 「■ アプリ」「■ 端末環境」（OS、端末30字上限・空は「不明」、地域設定は空でないときのみ）「■ 直近のエラーログ（クラッシュ・異常終了の記録、新しい順）」（空なら「記録はありません」、各行はサニタイズ）「作成日時」。
- 診断情報の共有は**「コピー」のみ**（Android: ClipboardManager / iOS: UIPasteboard）。貼り付けはユーザー操作。問い合わせ送信（`ContactSupportRequest`）への自動添付はしない。

**成果物（Android）**
- `app/src/main/java/jp/mimac/urlsaver/domain/DiagnosticsReportRules.kt`（新規）: 上記共通契約の純関数 + `DeviceDiagnosticsInfo`（osName/osVersion/deviceModel/localeTag）。
- `app/src/main/java/jp/mimac/urlsaver/data/CrashLogStore.kt`（新規）: DataStore preferences `crash_log_preferences` に JSON 文字列（`List<String>`、kotlinx.serialization — 既存依存）として保存。読み出しは `observeCrashLogLines(): Flow<List<String>>`（decode失敗・IOエラー時は空扱い）。
- `app/src/main/java/jp/mimac/urlsaver/app/CrashLogInstaller.kt`（新規）: `Thread.setDefaultUncaughtExceptionHandler` の前段に記録を挟み、既定ハンドラへ委譲（システムのクラッシュ処理を置き換えない）。クラッシュ時のみ `runBlocking(Dispatchers.IO)` を許容（記録中の再クラッシュは `runCatching` で黙殺）。`AppContainerAccess` internal オブジェクトで AppContainer への到達点を隔離（テスト差し替え可能）。
- `UrlSaverApp.kt`: `CrashLogInstaller.install(this)` を onCreate に追加。
- `SharedTagAuthViewModel.kt`: `crashLogProvider: Flow<List<String>>` / `deviceInfoProvider: () -> DeviceDiagnosticsInfo` をコンストラクタ追加（既定値付きで既存テスト互換）+ `diagnosticReport: StateFlow<String>`（`combine` でレポート本文を生成、`stateIn`）。
- `UrlSaverRoot.kt`: SharedTagAuthViewModel factory（クラウド認証画面・プロフィールシートの2箇所）に `androidDeviceDiagnosticsProviders(context)`（crashLogStore の Flow + `Build.VERSION.RELEASE`/`Build.MANUFACTURER+" "+Build.MODEL`/locales）を実値接続。
- `SharedTagCloudScreens.kt`（ContactSupportPage）: 診断情報パネル（説明文「保存されたURLやメモは含まれません」「自動的に送信されることはありません」+スクロール可能なレポート本文+「診断情報をコピー」ボタン+コピー結果メッセージ）。

**成果物（iOS）**
- `ios/URLSaverShared/Domain/DiagnosticsReportRules.swift`（新規）: 共通契約と同じAPI・定数・文言。`DeviceDiagnosticsInfo` struct。
- `ios/URLSaverShared/Data/CrashLogStore.swift`（新規）: UserDefaults `rinbam_crash_log_lines` に保存（extension target でもビルドできるよう UIKit 非依存: `ProcessInfo` + `uname`）。`NSSetUncaughtExceptionHandler` の前段に記録を挟み、既存ハンドラへ委譲（C関数ポインタから呼べるよう previousHandler を `nonisolated(unsafe)` 静的保持）。`deviceDiagnosticsInfo()`（iOS名・OS版・machine識別子・locale）。
- `ios/URLSaveriOS/App/URLSaveriOSApp.swift`: `CrashLogStore.installUncaughtExceptionHandler()` を init に追加。
- `ios/URLSaveriOS/App/URLSaverAppModel.swift`: `buildDiagnosticReport()`（端末情報+クラッシュログから本文生成）。
- `ios/URLSaveriOS/UI/SharedTagCloudSheet.swift`（ContactSupportSheet）: 診断情報パネル（送信パネル直後に配置。説明文+スクロール可能なレポート本文+「診断情報をコピー」+コピー結果メッセージ）。`diagnosticReport` を sheet 表示時に生成して渡す。
- `ios/generate_xcodeproj.rb` 再実行で新規Swiftファイルを3 target（app/extension/tests）に追加。

**テスト（14件追加×2プラットフォーム）**
- Android: `app/src/test/java/jp/mimac/urlsaver/DiagnosticsReportRulesTest.kt`（14件）: crashLogLine整形（分類子+メッセージ+最初の3フレーム）、メッセージ120字切詰め・行300字上限、個人データマーカー打ち切り（memo/url）、空メッセージ省略、appendCrashLog上限20件・古い破棄、diagnosticReportBody構成・空ログ「記録はありません」・新しい順・端末名30字・空白「不明」、**個人データ非含有の総合検証**（クラッシュログにURL/メモ/メール/パスワードが紛れ込んだ場合でも診断情報に出ない）、分類子内メールアドレス除去。
- iOS: `ios/URLSaveriOSTests/DiagnosticsReportRulesTests.swift`（14件）: 同一ケース群。

**検証（両OS）**
- 契約スクリプト: `python3 scripts/verify_mobile_ui_contract.py` — 着手前 **Passed**、完了後 **Passed**。
- Android: `./gradlew assembleDebug` **BUILD SUCCESSFUL**（項目D改変分の初ビルド）、`./gradlew testDebugUnitTest --rerun-tasks` **643件 / 0失敗 / 0スキップ**（629 + 新規14）、`./gradlew lintDebug` **0 errors / 66 warnings / 3 hints**（warningsは既存分と同数）。JDK 21。
- iOS: `xcodebuild build` 成功（app + share extension）→ `build-for-testing` → `test-without-building` **349件 / 0失敗 / 3スキップ**（既存335 + 新規14。スキップ3は従来のdevice依存）。シミュレータ `1776472A-B1CE-454D-B73C-D64B01C7A165`。

**実装メモ**
- Androidのクラッシュログ保持は DataStore stringSet（順序が崩れる）+連番prefix案を検討したが、**JSON文字列（List<String>）1キー保存**に確定（削除・上限管理が単純で順序が保存される）。kotlinx.serialization は既存依存。
- iOSの例外ハンドラは C 関数ポインタ要件からクロージャキャプチャができないため、previousHandler を静的領域に保持（`nonisolated(unsafe)`、登録は起動時1回のみ）。「クラッシュ時のみ同期的に書く」制約から UserDefaults（同期書き込み）を採用。
- Android `SharedTagAuthViewModel.diagnosticReport` は StateFlow として購読（`combine` + `stateIn`）。UIは問い合わせ画面を開いたとき（`LaunchedEffect(showContactPage)`）に最初の非空値を1回読んで表示用に確定する。
- iOSの拡張ターゲットは `APPLICATION_EXTENSION_API_ONLY=YES` のため、共有ソースは UIKit 非依存構成にした。UI層でのみ UIKit を使う（UIPasteboard 等）。

**ドキュメント更新**
- `docs/rinbam-canonical-spec.md`: `Settings, Profile, Sign-In` に `Crash / Diagnostic Report (Local)` Adopted セクションを追加（端末内記録・個人データ非含有・自動送信なし・ハンドラ前段委譲）。
- `README.md`: `Crash / Diagnostic Report (Local)` セクションを新規追加。
- `docs/release/privacy-data-safety-draft.md`: `Data Stored Locally` に端末内クラッシュ／診断記録の説明を追記（個人データ非含有・自動送信なし・collected-data回答は不変）。

### E. ホーム画面ウィジェット — 実装・検証完了

**意図・契約（ブリーフ項目E）**
- アプリを開かずに最近の保存へアクセスできる入口を作る（オーナー承認済みの新スコープ）。両OSとも最小構成: **最近保存した数件（最大4件）のタイトル一覧**＋行タップで該当エントリの詳細を開く（開けなければアプリ起動）。データが空のときは「保存はまだありません」の1行を表示。Android は RemoteViews の AppWidgetProvider（**Glance等の新規依存は不使用**）、iOS は WidgetKit。**ウィジェット行には保存URL・メモ等の個人データを含めない**（タイトルのみ）。

**共通契約（両OSで同一）**
- `RecentEntriesWidgetRules` 純関数モジュール（Android: `domain/RecentEntriesWidgetRules.kt` / iOS: `URLSaverShared/Domain/RecentEntriesWidgetRules.swift`）。
- `MAX_ROWS = 4`、`TITLE_MAX_LENGTH = 40`（タイトルは40字で切詰め）、空状態メッセージ「保存はまだありません」。
- 行は `entryId + title` のみ。タイトルは本体アプリの effectiveTitle 規則（`userTitle > fetchedTitle > サービス名のリンク > normalizedHost`）で解決したもの。
- `buildRows`: 最近順（新しい createdAt が先頭）に並べ、最大行数で制限。入力が空のときは空状態の1行（entryId = 0）。
- `isEmptyState(rows)`: 空状態の1行のみかどうか。

**成果物（Android）**
- `app/src/main/java/jp/mimac/urlsaver/domain/RecentEntriesWidgetRules.kt`（新規）: 共通契約の純関数 + `WidgetEntryInput`（entryId/userTitle/fetchedTitle/serviceType/normalizedHost/createdAt のみ。個人データ不含）。
- `app/src/main/java/jp/mimac/urlsaver/data/UrlEntryDao.kt`: `loadRecentActiveEntriesForWidget(limit)` 追加（`localProvenanceCount > 0 AND recordState = 'ACTIVE' ORDER BY createdAt DESC LIMIT :limit` — ホーム一覧と同じ対象条件・共有のみエントリは除外）。
- `app/src/main/java/jp/mimac/urlsaver/data/RoomModels.kt`: `RecentEntryWidgetProjection`（lightweight行）+ `asWidgetInput()` 拡張。
- `app/src/main/java/jp/mimac/urlsaver/data/UrlRepository.kt` / `DefaultUrlRepository.kt`: `loadRecentEntriesForWidget(limit)`（既定空・実装はDAO委譲）。
- `app/src/main/java/jp/mimac/urlsaver/data/ShareExtras.kt`: `EXTRA_DEEP_LINK_ENTRY_ID` 追加。
- `app/src/main/java/jp/mimac/urlsaver/ui/MainActivitySecondaryIntentHandler.kt`: `consumeDeepLinkIntent` に entryId 導線を追加（`NavigateToDetail(entryId)`）。シグネチャ（重複排除用deeplink署名）にも entryId を含め、`EXTRA_MAIN_INTENT_EVENT_TOKEN` 優先は既存のまま。
- `app/src/main/java/jp/mimac/urlsaver/widget/RecentEntriesWidgetProvider.kt`（新規）: RemoteViews ベースの AppWidgetProvider。`onUpdate`/`onAppWidgetOptionsChanged` で行を構築（クラッシュ防止に `runCatching`、読み込み失敗時は空状態にフォールバック）。行タップ→MainActivity へ `EXTRA_DEEP_LINK_ENTRY_ID` + `EXTRA_MAIN_INTENT_EVENT_TOKEN`（UUID）付き PendingIntent（requestCode はエントリごとに一意）→既存 `consumeDeepLinkIntent` 導線で詳細遷移。空状態/未割り当て行/rootタップはアプリ起動のみ。widget情報: `updatePeriodMillis=1800000`。
- `app/src/main/java/jp/mimac/urlsaver/widget/WidgetRowLoader.kt`（新規）: ウィジェットプロセスからのリポジトリ到達点を隔離する internal インターフェース（`UrlSaverApp` 経由、差し替え可能）。
- `app/src/main/res/layout/recent_entries_widget.xml`（新規）: 見出し（「最近の保存」）+4行テキストの最小構成。`res/drawable/widget_background.xml`、`res/values/strings.xml`（`widget_title_label`「最近の保存」・`widget_empty_message`「保存はまだありません」）、`res/xml/recent_entries_widget_info.xml`（minWidth 180dp・targetCell 3x2・home_screen）。
- `app/src/main/AndroidManifest.xml`: receiver 登録（`APPWIDGET_UPDATE` intent-filter + meta-data）。

**成果物（iOS）**
- `ios/URLSaverShared/Domain/RecentEntriesWidgetRules.swift`（新規）: 共通契約と同じAPI・定数・文言 + `RecentWidgetEntry`（entryID/title/createdAt のみの Codable・Sendable struct）+ `snapshotTitle(...)`（本体アプリがスナップショット書き出し時に使う effectiveTitle 解決）。
- `ios/URLSaverShared/Data/RecentWidgetSnapshotStore.swift`（新規）: app group UserDefaults（`group.jp.mimac.urlsaver`、key `recent_widget_snapshot_v1`）へのスナップショット保存/読み出し。**ウィジェットはSQLiteに直接アクセスしない**（最小構成・読み取り失敗時は空状態にフォールバック）。
- `ios/URLSaveriOS/App/URLSaverAppModel.swift`: `saveRecentWidgetSnapshot(from:)`（reload 成功パスで呼ぶ。active エントリから最大4件の ID+タイトル（effectiveTitle解決済み）+createdAt を app group へ書き出し）+ `IncomingURLRoute` に `case entry(String)` 追加（`urlsaver://entry/<id>`）+ `handleIncomingURL` の `.entry` ハンドラ（Int64変換→`loadEntry` 存在確認→`openEntry(entryID)`。開けないときは「項目を開けませんでした」通知）。
- `ios/URLSaverWidget/RecentEntriesWidgetBundle.swift`（新規）: WidgetKit extension 本体。`@main` WidgetBundle + TimelineProvider（スナップショット読み出し→`buildRows`→30分後に再生成）+ SwiftUI View（見出し+行ごとに `widgetURL(urlsaver://entry/<id>)`。空状態は1行の説明表示・タップはアプリ起動のみ）。systemSmall/Medium対応、iOS 17 `containerBackground` 対応。
- `ios/URLSaverWidget/Info.plist`（新規）: `NSExtensionPointIdentifier = com.apple.widgetkit-extension`。`URLSaverWidget.entitlements`: app group `group.jp.mimac.urlsaver`。
- `ios/generate_xcodeproj.rb`: `URLSaverWidget` target（app_extension型, bundle `com.mibu.codebridge.ios.widget`, `APPLICATION_EXTENSION_API_ONLY=YES`）を追加。shared Swift を app/extension/**widget**/tests の4 target へ、widget Swift を widget target へ、app target の Embed App Extensions phase に widget も追加。

**テスト**
- Android: `app/src/test/java/jp/mimac/urlsaver/RecentEntriesWidgetRulesTest.kt`（13件）: 空状態1行・`isEmptyState` true、新しい順、MAX_ROWS=4制限（最新4件）、明示的maxRows、40字切詰め、effectiveTitle userTitle優先、fetchedTitleフォールバック、YouTube「YouTubeのリンク」、WEBはhost、同一createdAt安定順序、`isEmptyState` false、個人データ非含有。
- iOS: `ios/URLSaveriOSTests/RecentEntriesWidgetRulesTests.swift`（14件）: 上記と同一ケース群 + `snapshotTitle` のタイトル解決4ケース（userTitle優先・fetchedTitleフォールバック・YouTube・WEB host）+ 定数契約。

**検証（両OS）**
- 契約スクリプト: `python3 scripts/verify_mobile_ui_contract.py` — 着手前 **Passed**、完了後 **Passed**。
- Android: `./gradlew assembleDebug` **BUILD SUCCESSFUL**（ウィジェット分含む初ビルド）→ `testDebugUnitTest --rerun-tasks` **656件 / 0失敗 / 0スキップ**（643 + 新規13）→ `lintDebug` **0 errors / 70 warnings / 3 hints**（0 errors）。JDK 21。
- iOS: `ruby ios/generate_xcodeproj.rb` 再実行（4ターゲット構成）→ `xcodebuild build` 成功（app + share extension + widget）→ `build-for-testing` → `test-without-building` **363件 / 0失敗 / 3スキップ**（349 + 新規14。スキップ3は従来のdevice依存）。シミュレータ `1776472A-B1CE-454D-B73C-D64B01C7A165`。

**実装メモ**
- iOSは「本体アプリがapp groupにタイトルのみのスナップショットを書き出し、ウィジェットが読む」方式（ウィジェットからのSQLite直接アクセスはしない）。ウィジェット行の表示はスナップショット由来のため、本体アプリの保存/削除直後の反映は次のウィジェット更新タイミング（システム再読み込み）になる。エントリが削除済みの場合、`.entry` ハンドラが `loadEntry` 存在確認で失敗しアプリ起動のみにフォールバック（「項目を開けませんでした」通知）。
- Androidウィジェットの `onUpdate` は Broadcast 受信コンテキストのため `runBlocking(Dispatchers.IO)` を許容（クラッシュ防止に `runCatching` で空状態フォールバック）。`EXTRA_MAIN_INTENT_EVENT_TOKEN`（UUID）を行ごとに付与することで、deeplinkシグネチャ重複排除機構にウィジェットタップが吸収されないようにしている。
- Androidのホーム画面ウィジェットはユーザーが手動で追加（ランチャーのウィジェット一覧から）。アプリ起動時に自動配置はしない。

**ドキュメント更新**
- `docs/rinbam-canonical-spec.md`（`Home / Main List` 付近に Home Screen Widget Adopted セクション追加、下記実施分）。
- `README.md`（Home Screen Widget セクション追加、下記実施分）。

### F. 多言語対応（日本語＋英語） — 実装・検証完了（P0導線、未対応範囲あり）

**意図・契約（ブリーフ項目F）**
- 正準仕様に記載のなかった新スコープ（オーナー承認済み）。主要導線（ホーム・詳細・エクスポート／AI共有・タグ管理）の静的ラベルを日英対応にする。既存の日本語文言は意味を変えずそのまま正とする（日本語 RezEnglish はドラフトで、最終承認はメイン側）。日付・数値書式はロケール追従。全文字列の網羅は現実的でないため P0 を優先し、未対応範囲を本節に正直に明記する。

**成果物（Android）**
- `app/src/main/res/values/strings.xml` / `values-en/strings.xml`: **132 string/pluralsキー**（キー一致検証済み 132/132）。日本語が既定、英語は `values-en` ドラフト。アプリ名は日本語「りんばむ」のまま（BrandLabel契約どおり）。
- `UrlSaverRoot.kt`（P0リソース化）: ホーム下部バー4項目（`MainBottomNavItem` に `exportStyle: Boolean` パラメータ追加で文字列比較廃止）、トップバー検索・メニュー、並び替え全項目（追加日/タイトル/新しい順/古い順/昇順/降順/選択中）、スマートフィルタ（ドメイン: %1$s / ドメイン別）、表示・非表示ピル4種・一覧/グリッド切替contentDescription・すべて選択・選択モードボタン4種、サインイン/プロフィール、詳細画面一式（メモ編集ダイアログ・タイトル編集・削除確認・コピー・アーカイブ解除・写真に保存（権限説明文・許可して保存）・再取得・リンク先/元の投稿を開く・メモセクション見出し・メディアビューア閉じる/空状態・NotFound詳細タイトル）、タグ管理シート（タイトル・空状態・削除iconDescription）・タグ削除ダイアログ、詳細タグシート（自作タグ/共有タグ見出し・空状態・シートタイトル・新規作成・追加/外す）、グループ操作キャンセル、AI選ぶダイアログ。
- `UrlSaverRoot.kt` Snackbar件数: `HomeSelectionMessages` internal object（`context.resources.getQuantityString`）でアーカイブ/削除の複数選択メッセージを plurals 化（`scope.launch` 内の非Composableコンテキスト対応）。
- `ExportScreen.kt`（P0リソース化）: タイトル「エクスポート」、選択中/クイック選択/タグを選択/保存先、プリセット3種（すべて/共有タグだけ/今日）、書き出すボタン、「%1$sに送る」・準備しています、AI系（渡したい自作タグ/確認中/もう一度確認/対象/除外/含める/送る項目/AIへのお願い/全文コピー制限/説明文show・hide）、chip除去contentDescription・選択中Check。
- `UiFormatters.kt`: `Locale.JAPAN` 固定の top-level formatter val を廃止し、呼び出し毎に `Locale.getDefault()` で生成する関数化（lint ConstantLocale 対応・ロケール変更正確性）。`UiFormattersTest` は `@BeforeClass` で `Locale.setDefault(Locale.JAPAN)` を固定し期待値を維持。
- 未使用キー（`common_open`/`common_done`/`home_bottom_add`）は lint UnusedResources 対応として values/values-en 両方から削除済み。

**成果物（iOS）**
- `ios/URLSaveriOS/ja.lproj/Localizable.strings` / `en.lproj/Localizable.strings`（新規）: **137キー**（一致検証済み 137/137、plutil lint OK）。**キーは日本語リテラルそのもの**（SwiftUI `Text("…")`/`Button("…")` の自動ルックアップ方式。SwiftUI の補間 `\(...)` は `%lld`/`%@` キーで対応）。**Swiftコードは無変更**（UI契約スクリプトのSwiftリテラル検査を維持）。
- `ios/generate_xcodeproj.rb`: `development_region = "ja"`、`known_regions = ["ja", "en", "Base"]`、`new_variant_group("Localizable")` に ja/en の strings を束ね、app target の resources build phase に追加（project.pbxproj 直接編集は不使用）。
- `Info.plist` 3枚（本体・ShareExtension・Widget）: `CFBundleLocalizations` に `en` を追加。
- `AppChrome.swift` `DateFormatters.detailTimestamp`: `Locale(identifier: "ja_JP")` → `Locale.current`（dateStyle/.long はロケール整形に追従）。未使用だった `listTimestamp` は削除。
- ビルド成果物に `ja.lproj`/`en.lproj` がバンドルされ、`Info.plist` の `CFBundleLocalizations` が `["ja","en"]` になることを成果物で検証。

**テスト**
- 既存契約テストの日本語リテラル依存は維持（意味を変えない）: `ExportScreenTest`（書き出し形式/バックアップと復元/推定サイズ/追加・更新・スキップ件数等）、`BatchMutationContractTest`（りんばむ グループ招待）、`FirstRunOnboardingContractTest`、`BrandLabelContractTest`（app_name 日本語）。
- `PhotoLibrarySaveContractTest` 2件のみ、写真保存文言の検査を「コードのリソース参照 + strings.xml 実体」方式に更新（文言自体は不変）。
- `UiFormattersTest` にロケール固定 `@BeforeClass` を追加。

**検証（両OS）**
- 契約スクリプト: `python3 scripts/verify_mobile_ui_contract.py` — 着手前 **Passed**。UI変更後に一度 **FAILED 4件**（メニューアイコン/プロフィール/自作タグ・共有タグ見出しのリテラル検査がリソース化で非一致）→ スクリプト側を「コードのリソース参照 + strings.xml 規定リソース実体」の二段構えに更新し **Passed**（契約の意図は不変）。
- Android: `./gradlew assembleDebug` **BUILD SUCCESSFUL** → `testDebugUnitTest --rerun-tasks` **656件 / 0失敗 / 0スキップ**（基準ライン維持）→ `lintDebug` **0 errors / 70 warnings / 3 hints**（基準ラインと同水準: ConstantLocale×4解消・未使用キー削除で項目F着手前の70に一致）。JDK 21。
- iOS: `ruby ios/generate_xcodeproj.rb` 再生成 → `xcodebuild build` 成功（app + share extension + widget）→ `build-for-testing` → `test-without-building` **363件 / 0失敗 / 3スキップ**（基準ライン維持。スキップ3は従来のdevice依存）。シミュレータ `1776472A-B1CE-454D-B73C-D64B01C7A165`。
- 辞書検証: ja/en 両 `Localizable.strings` の plutil lint OK・キー一致検証・CJK対象外文字の文字化け検査クリア。

**未対応として残す範囲（正直な明記）**
- **Android**: ViewModel/Snackbar由来の操作フィードバック文言（アーカイブしました/コピーしました等の単数メッセージ。`stringResource` 不可差し替えの非Composable境界にあるもの）、`ServiceType.displayName`（サービス名は言語非依存扱い）、`HomeStaticFilter.label`（静的フィルタの名称は設計上ドメイン語）、ホーム背景スタイル名 `homeBackgroundLabel`、`MetadataUiText`（メタデータ状態文言）、`SharedTagCloudScreens`/`TagDetailScreen`（認証・課金・共有タグ管理系は P2）、FirstRunOnboarding、使い方ガイド内部（装飾的モック文言）、デバッグUI、ログ・AIプロンプト定数（`CHATGPT_*_PROMPT`）、書き出しファイル内部（ZIP/MD/JSON内容）、バックアップ内部形式、Webメタデータ。
- **iOS**: `SharedTagCloudSheet.swift`・`SharedTagManagementSheets.swift` の大部分（グループ管理・オーナー移譲・招待・同期状態等の文言。認証系 P2）、`ActivityShareSheet.swift`（共有シート内部）、SwiftUI補間の複雑な文言の一部（`・\(reason.displayName)：\(count)件` 等の複合補間はキー指定の方式確立後に P2 で対応）、`DetailView.swift` の権限系文言の一部（基本導線は対応済み）、Alertの詳細文言の一部（認証失敗・グループ系）。ウィジェット・ShareExtension の UI 文言は最小構成のため日本語のまま（widgetタイトル「最近の保存」は標準ローカライズ未実施）。
- **共通**: ストア文言（title/description/what's new）は本項目の対象外。英語訳はドラフト段階で、最終承認は保留（メイン側の承認後に確定）。
- 写真権限の実挙動・実際のenロケール表示の目視確認は項目Gの smoke で行う（本項目ではビルド成果物のリソースバンドル検証まで）。

**ドキュメント更新**
- なし（README/canonical-spec は機能契約変更がないため。言語対応は実装詳細にあたる）

### G. エミュレータ／シミュレータ smoke — 完了（P1バグ1件は発見→修正→再検証）

**環境**
- Android: エミュレータ `emulator-5554`（enロケール・正規ID `jp.miyamibu.urlalbum`・`install -r` 上書きのみでデータ保護）。
- iOS: シミュレータ `1776472A-B1CE-454D-B73C-D64B01C7A165`（TempURLSaverTest・正規ID `com.mibu.codebridge.ios`・Simulator Keychain保護のため再インストールなし）。
- ローカルSupabase: API `http://127.0.0.1:55421`（Android debugは `http://10.0.2.2:55421` を BuildConfig に注入。iOSは `SIMCTL_CHILD_*` 環境変数で子プロセス起動時に注入）。テストアカウント・グループ・招待はローカルDB限定。

**Android（S1〜S12 全成功）**
- S1 FULL_COPY: 全文コピー → フルテキスト貼り付けでクリップボード内容が想定どおり。
- S2 単一Markdown: `rinbam.md` の共有フローが開くことを確認。
- S3 backend: ローカルSupabase RPC 動作（サインイン・グループ一覧「同期済み」）。
- S4 クイックメモ: 保存直後のメモ導線。`memo-from-quickmemo-smoke` が詳細画面で保持。
- S6 バックアップ往復: バックアップ作成→SAF保存→復元→件数一致。
- S8 ウィジェット: 追加・行タップ→詳細直開・空状態。
- S12 回帰: 再起動後エントリ4件保持・グループ一覧のセッション復元（smoke-group・「同期済み」）・詳細画面（Open link/Copy/Archive/Memo）・エクスポート画面（バックアップ作成/復元・ZIP/JSON・共有シート/ファイル保存）。
- ゲート再実行: `testDebugUnitTest` **656件 / 0失敗 / 0スキップ**・lint **0 errors / 70 warnings / 3 hints**・UI契約 **Passed**（基準ライン完全維持）。

**Android P1バグ（smoke発見→修正→再検証）**
- 発見: グループ詳細の「招待の状態」ボタンが表示されるのにタップしても招待一覧が開かない。
- 原因: `UrlSaverRoot.kt` L4594-4602 の onClick に `contentMode = GroupManageContentMode.INVITE_STATUS` の設定が欠落（表示条件 `inviteStatusVisible` だけが実装され、遷移が未実装だった）。
- 修正: `onClick` に `contentMode = GroupManageContentMode.INVITE_STATUS` を追加。
- 再検証: debugビルド→`install -r`→グループ詳細→「招待の状態」タップ→**招待一覧が開き、テストデータどおり「1. 閲覧者招待 = 期限切れ（期限 11/15）」「2. 編集者招待 = 有効（期限 11/23）」を表示**（uiautomator dump の全文言一致・スクリーンショット `/tmp/android-invite-status-fixed.png`）。再検証後、S12主要導線（再起動・詳細・エクスポート）を回帰し問題なし。テスト・lint・契約スクリプトも修正後基準ライン維持。
- ライフサイクル: smokeでの発見・修正・再検証のため、smoke-prep申し送り（「smokeで見つけた不具合は切り分け、修正後にS12を再実行」）に従って処理。

**iOS（S11・S7・S3相当）**
- S11 多言語（enロケール）: ホーム全P0導線（Groups/Export/Tag management/Archive/Date added/Layout/List/Grid/Hide images/Selected等）・**エクスポート画面**（Create backup/Restore backup/ZIP/JSON/Share/No tags available to select等）・**Add URLシート**（Paste from clipboard/URL / Text/Save/Add a tag）・**詳細画面**（Details/Copy/Delete/Open）の英訳を確認。jaロケール回帰: ホームの日本語表示がLSK化後も壊れていないことを確認（グループ/エクスポート/タグ管理/アーカイブ等・P0に英語混入なし・空白キー無し）。
- **iOS S11 デッドキー問題（発見→修正→再検証）**: enロケールで日本語のまま残る文言（タグを作成/すべて/書き出し形式/バックアップと復元等）を調査したところ、SwiftUIは `Text("リテラル")` / `accessibilityLabel("リテラル")` 直書きのみ LocalizedStringKey 自動ルックアップが機能し、`String` 型変数経由（`bottomItem(label: String)`、`ScreenHeader(title: String)`、三項演算子 `Text(cond ? "A" : "B")` 等）は英訳されない「デッドキー」になることを特定。
  - 修正: `RootView.swift`（bottomItem を LSK + bool 引数化、EntryListStateCard LSK化）、`AppChrome.swift`（ScreenHeader title の LSK化、IconChromeButton の `LocalizedStringKey` 化、EntryListSortOption.label / sortDirectionTitle / visibilityActionLabel の LSK化、三項演算子の LSK 明示、`localizedPlainString` / `plainKeyString` ヘルパー追加）。strings en/ja 両方156キー一致（plutil OK）。
  - 再検証: enロケールで ホーム・エクスポート・Add URL・詳細の英訳を確認。jaロケールの回帰も日本語表示 OK。テスト **363件 / 0失敗 / 3スキップ**・契約スクリプト Passed（基準ライン維持）。
- S7 バックアップ／復元（iOS）: 「バックアップを作成」→Files保存（「rinbam-backup-20261116-182837.zip を保存しました」通知・281bytes）→「バックアップを復元」→ファイルピッカー（zip選択→Open）→復元フロー動作確認（双方向は項目Aテストで保証済み・iOS側は空バックアップ対象のため0件復元で正常）。
- S3 相当（iOSサインイン）: `SIMCTL_CHILD_*` env付きlaunch→サインインフォーム有効化→GoTrueログで**ログイン200を2回確認**（UA りんばむ/42 CFNetwork・GoTrueバックエンド直検証）→terminate→env付き再launchで「未ログイン」表示消滅＝**サインイン成功とセッション保存を確認**（iOS正実装: `RootView.swift` L3035-3037）。iOSシミュレータでの完全なRPC pull（共有タグ同期E2E）は、WDA再起動でSIMCTL_CHILD envが切れる環境制約から未実施と正直に記録する。共有タグ同期のロジック自体は Android debug 実地（S3 backend・「同期済み」表示）と項目A〜Fのテストで保証済み。

**S5/S9（iOS Share Extension・ウィジェットの実操作）— 実機のみ残**
- S5（iOS Share Extension→保存→クイックメモ）: Simulator上でのShare Extension起動には Safari→共有の実操作が必要で、XCUITest からは SystemUI の外側にあたるため完全なE2Eは困難。Android側で同等のクイックメモ導線（S4）をsmoke済み・iOSの正実装（RootView L3035-3037）はコード確認済み。**実機のみ残**として整理。
- S9（iOS ウィジェット）: Widget extension は項目A〜Fでビルド済み（`Release-iphoneos` に `URLSaverWidget.appex` 成果物あり・WidgetBundle のソース確認済み）。シミュレータのホーム画面にウィジェットを追加する SpringBoard 操作は XCUITest では到達できない。Android側 S8（ウィジェット追加・行タップ→詳細直開・空状態）をsmoke済み。**実機のみ残**として整理。

**軽微な発見（記録のみ・P2扱い）**
1. FULL_COPY 成功メッセージ「N件の全文をクリップボードにコピーしました」が `archiveSuccessMessage` に設定されるが、ExportScreen には描画箇所が無く表示されない（P2・機能損失なし）。
2. S2 送信1回目に "The coroutine scope left the composition" が shareError として一時表示され、再試行で成功する（P2・Compose ライフサイクル由来）。

**実機のみ残の一覧（smoke-prep §7 準拠）**
- 写真ライブラリ権限の実挙動（項目B）
- 実際の共有先アプリ（LINE、X、ChatGPT等）
- システム通知の表示・通知アクション（iOS S5 相当を含む）
- ホーム画面ウィジェットの実レイアウト（iOS S9 を含む）
- App Links / Universal Links
- Dynamic Type / 文字サイズ最大
- 大規模データ（数千件）での性能

**証拠**（/tmp 一時保存・秘密情報なし）: `/tmp/android-invite-status-fixed.png`（P1修正後の招待一覧）、`/tmp/ios-s11-en-detail3.png`（en詳細画面）、`/tmp/ios-s7-after-save.png`（S7保存通知）、その他 dump/show は作業ログ参照。

### H. リリース準備 — 完了（提出直前で停止）

**README 整合修正（オーナー判断2・5に基づく）**
- L239（Release Build Policy）: 「Phase 1a/1b は `release` の `isMinifyEnabled=false` を維持する」はコード実態（`app/build.gradle.kts` L143: `isMinifyEnabled = true`）と過去の署名済みAAB運用に反していたため、「`isMinifyEnabled=true`（R8 有効・R8 mapping 生成前提）を正とする（2026-11-16 オーナー決定）」に修正。コードは無変更。
- L166（iOS Secrets 手順）: 「CLI Archive/TestFlight」→「CLI Archive」に修正・TestFlight配信を行わない旨追記（オーナー判断5）。

**Android Release ビルド（`assembleRelease` + `bundleRelease`）**
- 環境: JDK 21・追加 env なし（`release.supabase.*` / `release.shared.tag.cloud.enabled` はリポジトリ既存の確立されたリリース構成をそのまま使用）。
- 結果: **BUILD SUCCESSFUL**（assembleRelease 2m36s・bundleRelease 追加実行成功）。
- 成果物: `app-release-unsigned.apk`（7MB）・`app-release.aab`（11MB）。R8 mapping `app/build/outputs/mapping/release/mapping.txt`（523,600行）生成済み — minify=true・release検証スクリプトの前提と整合。
- Release BuildConfig 実態: `ADS_ENABLED=false` / `AI_TRANSPARENCY_ENABLED=false` / `CHATGPT_*=false`・Supabase 接続はオーナーの確立されたリリース構成どおり（値は報告対象外）。

**iOS 署名なし Release ビルド**
- `ruby ios/generate_xcodeproj.rb` 再実行（strings追加・S11修正後のソースで最新化）。
- `xcodebuild -configuration Release -destination 'generic/platform=iOS' -xcconfig ios/Config/URLSaverSecrets.local-only.xcconfig CODE_SIGNING_ALLOWED=NO build` → **BUILD SUCCEEDED**。
- 成果物: `Release-iphoneos/URLSaveriOS.app` — 署名なし（`code object is not signed at all` で確認）・`CFBundleIdentifier=com.mibu.codebridge.ios`・`CFBundleShortVersionString=1.0.27`・`CFBundleVersion=42`。Share Extension（`com.mibu.codebridge.ios.share`）・Widget（`com.mibu.codebridge.ios.widget`・1.0.27）両 `.appex` 同梱・`en.lproj`/`ja.lproj` Localizable.strings 込み。

**ゲート最終確認（項目H完了時点）**
- Android: `testDebugUnitTest` **656件 / 0失敗 / 0スキップ**・lint **0 errors / 70 warnings / 3 hints**。
- iOS: `xcodebuild test` **363件 / 0失敗 / 3スキップ**（TEST SUCCEEDED）。
- UI契約: `python3 scripts/verify_mobile_ui_contract.py` **Passed**。

**DB実値の確認（報告対象外）**
- 開発中に接続確認を行った Supabase（プロジェクト `xocumgxbylmpoobfqows`）は運用既存の本番プロジェクトである。本報告書には URL・キー等の実値を掲載しない（ゼロコスト・秘密情報保護に基づく）。

**提出直前の状態と必要なオーナー操作（ここで停止）**

本セッションで「提出直前の状態」まで到達した。実施済み:
1. Release ビルド（Android assembleRelease + bundleRelease）成功。成果物: `app/build/outputs/apk/release/app-release-unsigned.apk`・`app/build/outputs/bundle/release/app-release.aab`（unsigned）。R8 mapping 生成済み。
2. iOS 署名なし Release ビルド成功（1.0.27/42・app + Share Extension + Widget、en/ja strings 同梱・完全署名なし）。成果物: DerivedData `Release-iphoneos/URLSaveriOS.app`。local-only xcconfig 使用（`URLSAVER_SHARED_TAG_CLOUD_ENABLED=false`）。**cloud-sharing 用署名アーカイブは未実施** — 署名にはオーナーの証明書・Team ID（8R3B5675ZJ）・provisioning が必要なため本セッションでは実施しない。
3. テスト・lint・UI契約スクリプト全Pass。
4. README の整合修正 2件（isMinifyEnabled・TestFlight記述）。

**オーナー（みぶ）による残作業 — ここからは手動実施のみ**:

| # | 作業 | 実施場所 | 本セッションで行わない理由 |
|---|---|---|---|
| 1 | Android 署名（upload key で AAB 署名） | `bundleRelease` 成果物に `/Users/mimac/.urlsaver-signing/` の既存 upload keystore で署名。正式な手順・ハッシュは `docs/release/final-submission-checklist.md` 参照 | 署名はオーナー資産（keystore・パスワード）が必要で、安全のためセッションでは扱わない |
| 2 | Google Play Console へのアップロード | Play Console（オーナーアカウント・2FA）の本番リリースに AAB を追加 | アカウント操作・2FA・審査対応はオーナー判断事項 |
| 3 | 署名済み iOS アーカイブ作成 | Xcode（オーナー操作）で cloud-sharing 向け `URLSaverSecrets.xcconfig`（実値入り）を使い、チーム署名でアーカイブ・検証 | 証明書・provisioning はオーナーの Apple Developer アカウント（Team ID 8R3B5675ZJ）配下で管理。実値入り xcconfig は gitignore されセッションでは作成しない |
| 4 | App Store Connect へのアップロード審査提出 | Xcode Organizer / Transporter | アカウント操作・2FA・審査対応はオーナー判断事項 |
| 5 | ストア文言の最終確認（What's New 等） | 各コンソールのdescription/what's-new 欄 | 英語文言はドラフト段階で、きなこ(メイン側)承認後に差し込み |
| 6 | リリースマニフェスト `docs/release/release-manifest.json` の更新 | リポジトリ | オーナー判断1: 全項目完了後にメイン側（きなこ）が行う |
| 7 | App Links SHA-256（正式値）の assetlinks.json への差し込み | `web/invite-link/.well-known/assetlinks.json` | オーナー判断4: 現在はベータ／デバッグ用プレースホルダ値で、正式値は Play Console の Play App Signing 証明書からリリース時に取得する |

**本番 Supabase / 本番環境への追加適用について**: 本ブリーフの対象はローカル検証までで、本件の新機能に伴う本番側への追加適用は不要（本リリースに新規RPC/DB変更は含まれず、本番は既存の運用中クラウド構成のまま）。万一本番への適用が必要になった場合は、適用せず手順を示して停止する（ブリーフ §検証ゲート準拠）。

**備考（実施ルールの遵守）**
- コア契約不変: 重複キー `normalizedUrl`、`openUrl = normalizedUrl`、カードタップ→詳細のみ、AIファイル名 `rinbam.zip`/`rinbam.md`、UI契約スクリプト Passed。
- ストア提出・署名・本番Supabase・force push は本セッションでは一切実施していない。
- 全変更は未コミット（HEAD `a7aeeb98`）。承認済みの「mainへの単一コミット」のみを最終ステップとする。

## 総括

A〜H 全項目が完了した。両OSでバックアップ／写真保存／ローカルAI提案／診断レポート／ウィジェット／日英双方の主要UI文言が実装され、全テスト・lint・契約ゲートが基準ライン（Android 656件・lint 0 errors、iOS 363件・UI契約Passed）を維持した。Release ビルド（Android + iOS）も成功し、ストア提出の直前状態（署名無しAAB・署名無しiOS Release・修正済README）に到達した。ここから先（本番署名・コンソール操作・審査提出・マニフェスト更新・App Links SHA-256差し替え）はオーナーによる手動実施を要するため、セッションとしては完了とする。
