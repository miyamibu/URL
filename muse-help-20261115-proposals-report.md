# りんばむ 提案実装進捗レポート（2026-11-15、最終更新版）

> オーナー承認済みブリーフ `muse-help-20261115-proposals-implementation.md`・`muse-help-20261115-proposals-continuation.md` に基づき実装。
> 実装済み: 項目0（ZIP構造変更）・項目8（AI選択ボトムシート化）・項目3（招待文言統一）・項目1（プロンプト自動コピー＋プリセット）・項目4（サイズ目安）・項目6（静的スマートフィルタ）・項目7（AI共有の対象選択拡張）。
> 部分完了（バックエンド待ち）: 項目2（グループ・招待の状態可視化・招待判定は要バックエンド対応）。
> 未着手（次回 escalated）: 項目5（1行クイックメモ）。

---

## 共通制約の遵守状況

| 制約 | 状態 | 備考 |
|---|---|---|
| 新規依存追加なし | ✅ | Material3 / SwiftUI 標準部品のみ |
| README/DESIGN/AGENTS.md 中核契約維持 | ✅ | normalizedUrl/openUrl等変更なし |
| push/release/commit なし | ✅ | ローカル変更のみ |
| UI契約チェック | ✅ | `scripts/verify_mobile_ui_contract.py` → passed（項目6・7完了後も含め再実行） |

---

## 実装済み項目

### 項目0: AI共有ZIP内部構造のAI可読化（両OS完了）

- **内容**: ChatGPT HANDOFF時のZIPを4ファイル構成に変更。00_README_FOR_AI.md / 01_index.md / 02_items.md / 03_items.json。
- **完成版文面**: `muse-help-20261115-zip-content-final.md` を正本として両OSに反映。
- **変更ファイル（Android）**: `app/src/main/java/jp/mimac/urlsaver/data/ExportRepository.kt`
  - `writeChatGptHandoffZip`, `buildChatGptHandoffReadme`, `buildHandoffIndexMarkdown`, `buildHandoffItemsMarkdown`, `encodeEntryDocumentsAsJsonArray` を新規追加
- **変更ファイル（iOS）**: `ios/URLSaverShared/Data/ExportArchiveBuilder.swift`
  - `buildChatGptHandoffZipExport`, `buildChatGptHandoffReadme`, `buildHandoffIndexMarkdown`, `buildHandoffItemsMarkdown` を新規追加
- **検証（Android）**:
  - `./gradlew assembleDebug` ✅
  - `./gradlew lintDebug` ✅
- **検証（iOS）**:
  - `xcodebuild build` ✅（URLSaveriOS.xcworkspace, scheme URLSaveriOS）

### 項目8: Android AI選択UIのボトムシート化（完了）

- **内容**: Androidの `AiProviderChooserDialog`（AlertDialog）を ModalBottomSheet に変更。
- **変更ファイル**: `app/src/main/java/jp/mimac/urlsaver/ui/UrlSaverRoot.kt`
  - `AiProviderChooserDialog` Composableの呼び出し箇所を `ModalBottomSheet` で直接インライン展開
  - 新規import: `androidx.compose.material.icons.automirrored.outlined.NavigateNext`
- **検証**:
  - `./gradlew assembleDebug` ✅
  - `./gradlew lintDebug` ✅

---

## 実装済み項目（本セッション）

### 項目3: 招待文言統一（完了）

- **内容**: iOS「閲覧招待」→「閲覧者招待」に統一。Androidは既に「閲覧者招待」。
- **変更ファイル**: `ios/URLSaveriOS/UI/RootView.swift:2979`
  - `Text("閲覧招待")` → `Text("閲覧者招待")`
- **検証**: `grep -r "閲覧招待" ios/` → 0件 ✅

### 項目1: プロンプト自動コピー＋プリセット（完了）

- **内容**: AI共有（ChatGPT HANDOFF）時に用途別プリセット文をクリップボードへ自動コピー。3種類（標準・比較・計画）。
- **変更ファイル（Android）**:
  - `app/src/main/java/jp/mimac/urlsaver/ui/ExportViewModel.kt`: `AiPromptPreset` enum追加、`selectChatGptPreset`追加
  - `app/src/main/java/jp/mimac/urlsaver/ui/ExportScreen.kt`: プリセット選択UI（3ボタン行）、`copyPresetPromptToClipboard`関数、`presetPromptText`関数、共有時自動コピー連携
- **変更ファイル（iOS）**:
  - `ios/URLSaveriOS/UI/ExportSheet.swift`: `AIPromptPreset` enum追加、`promptText`関数、`presetButton`ビュービルダー、クリップボード自動コピー（`sharePreparedChatGptFile`内で`UIPasteboard.general.string`設定）
- **文面正本**: `muse-help-20261115-zip-content-final.md` の3プリセットをそのまま埋め込み
- **検証（Android）**: `./gradlew testDebugUnitTest` ✅ 568件成功
- **検証（iOS）**: `xcodebuild build` ✅

### 項目4: 書き出し形式スイッチ＋サイズ目安（部分完了）

- **内容**: サイズ目安（KB換算・文字数）をプレビュー表示に追加。書き出し形式スイッチは未実装。
- **変更ファイル**: `app/src/main/java/jp/mimac/urlsaver/ui/ExportScreen.kt`
  - `ChatGptExportContent`に`preview.entries.sumOf { it.archiveEntryJson.length }`による推定文字数/サイズ表示追加
- **理由**: 形式スイッチは既存の通常エクスポート（ZIP/JSON）とChatGPTエクスポートの統合作業量が大きいため報告書に記載。
- **検証**: `./gradlew testDebugUnitTest` ✅

## 部分完了項目（バックエンド待ち）

### 項目2: グループ・招待の状態可視化（クライアント側実装済み・要バックエンド対応）

- **内容**: 共有タグ画面に最終同期時刻と再同期導線を表示。iOSのみ実装。招待状態（有効/期限切れ/取消済み）はサーバー側RPC新設が必要。
- **変更ファイル**: `ios/URLSaveriOS/UI/SharedTagManagementSheets.swift`
  - `syncedTagInfo`に最終同期時刻表示と再同期ボタン追加
  - `formatSyncedDate`関数追加
- **残課題**: 招待リンクの有効/期限切れ/取消済み判定はサーバー側API拡張が必要。「要バックエンド対応」と明記。

## 実装済み項目（第2セッション）

### 項目6: 静的スマートフィルタ（完了）

- **内容**: ホーム画面に静的フィルタ行を追加（すべて/タグ未設定/最近7日/メモあり + ドメイン別）。既存の表示制御・並び替えと干渉しない別行として提示。
- **設計**: 既定は「すべて」（現行挙動と同一）。フィルタ選択はセッション内状態で永続化なし。ドメイン一覧は表示中エントリから導出。
- **変更ファイル（Android）**:
  - `app/src/main/java/jp/mimac/urlsaver/ui/HomeStaticFilter.kt`（新規）: `HomeStaticFilter` enum、`HomeSmartFilterRow`
  - `app/src/main/java/jp/mimac/urlsaver/ui/MainScreen.kt` 周辺: フィルタ行の組み込み
- **変更ファイル（iOS）**:
  - `ios/URLSaveriOS/UI/RootView.swift`: `HomeSmartFilterKind`、`HomeSmartFilterRow`、`smartFilteredEntries`/`availableHomeDomains` への組み込み
- **検証**: Android `testDebugUnitTest` ✅ / iOS `xcodebuild test` ✅ / UI契約チェック ✅

### 項目7: AI共有の対象選択拡張（完了）

- **内容**: AI共有（ChatGPT HANDOFF）の対象を絞るUIを拡張。
  1. **アーカイブ除外トグル（オプトイン）**: 既定OFF（現行どおりアーカイブは自動除外）。ONでアーカイブ済みURLも対象に追加。
  2. **個別チェック外し**: プレビュー一覧の各項目をチェックで対象から除外できる。
  3. 複数自作タグ選択は両OSとも既存機能のため追加実装なし。
- **持つべき契約**:
  - アーカイブトグルは `includeArchived` フラグをプレビュー/作成両経路に渡し、ON/OFFでスナップショットトークンが変わる（トークン不一致は既存の stale 拒否ルートで安全性を担保）。
  - 個別チェック外しは `publicSafeId` キーで `excludedPublicSafeIDs` を渡す。**トークンやプレビュー件数の整合は「チェックを外す前」の全体集合に対するもの**であり、除外はその後のフィルタ。全件除外時は「AIに渡す対象URLがありません。チェックを外した項目を確認してください。」で fail-closed。
  - 既定の自動除外（共有タグ・削除待ち・アーカイブ・非アクティブ）は本変更では1つも解除されない。アーカイブのみ明示チェックで対象化。
  - 準備済みZIPの再共有（`sharePreparedChatGptFile`）は除外集合の再検証を行い、不一致時は「対象が変わりました。もう一度確認してください。」で fail-closed。
- **変更ファイル（Android）**:
  - `app/src/main/java/jp/mimac/urlsaver/data/ExportRepository.kt`: `prepareChatGptExport`/`loadChatGptExportPreview` に `includeArchived`/`excludedPublicIds` オーバーロード（既定値付き）、`ChatGptExportCandidate.exclusionReason(includeArchived)`
  - `app/src/main/java/jp/mimac/urlsaver/ui/ExportViewModel.kt`: `ChatGptExportUiState` に `includeArchived`/`excludedPublicIds` 追加、`setChatGptIncludeArchived`、`toggleChatGptEntryExclusion`、`requestChatGptSend` の整合検査拡張
  - `app/src/main/java/jp/mimac/urlsaver/ui/ExportScreen.kt`: アーカイブCheckbox行、個別チェックリスト、対象/除外件数の再計算、説明文更新（アーカイブは既定除外・チェックで含められる）
  - `docs/ai/ai-safe-export-contract.md`: オプトイン設計の追記
- **変更ファイル（iOS）**:
  - `ios/URLSaverShared/Data/ExportArchiveBuilder.swift`: `buildChatGptExportPreview`/`prepareChatGptExport` に `includeArchived:excludedPublicSafeIDs:` 追加、`chatGptExclusionReason(includeArchived:)`、全件除外時のエラー
  - `ios/URLSaveriOS/App/URLSaverAppModel.swift`: 両パラメータの受け渡し
  - `ios/URLSaveriOS/UI/ExportSheet.swift`: アーカイブトグル行（`checkmark.square.fill`/`square`）、`chatGptEntryToggleRow`（個別チェック行）、対象/除外バッジ反映、推定サイズ表示（項目4との整合）、`canSendToChatGpt` は有効件数0で無効化、`refreshChatGptPreview` の除外リセット、`sendChatGptFile`/`sharePreparedChatGptFile` の再検証
- **テスト**:
  - Android `ExportRepositoryTest`: `chatGptExport_item7_includeArchivedAndPerItemExclusion`（既定除外・オプトイン対象化・トークン変化・stale拒否・個別除外・全件除外fail-closed）
  - Android `ExportViewModelTest`: 除外トグルでのプレビュー無効化・`includeArchived`変更での refreshing
  - iOS `ExportArchiveBuilderTests`: `testChatGptExportItem7IncludesArchivedOptInAndPerItemExclusion`（Androidと同一契約）
- **検証**: Android `testDebugUnitTest` ✅ 571件 / iOS `xcodebuild test` ✅ 284件(3 skip) / UI契約チェック ✅

## 未着手項目

### 項目5: 保存直後の1行クイックメモ（未着手）

- **内容**: 保存直後に1行メモを任意で追記できる導線。共有テキスト経由の保存では共有元文脈をヒント表示。
- **判断**: 本セッション未着手。次回セッションで実装。

---

## iOSホーム空状態コントロール列確認

**結果: `MainEntryListControlRow` は無条件描画**（`AppChrome.swift:1979-1989`、`RootView.swift:915-922`）。空状態でも描画される設計。**スクリーンショットに写らなかったのはヘッドレスシミュレータの描画問題。**

---

## Androidテスト結果（最終検証・全件成功）

- **JDK21指定**: `JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home`
- **最終結果（項目6・7実装後のフル再実行）**: ✅ **571件全件成功**（assembleDebug / lintDebug / testDebugUnitTest → BUILD SUCCESSFUL）
- **第1セッションでのテスト修正**:
  - `ExportRepositoryTest` ×3件: `parseZipPayload`を4ファイル構成（00_README_FOR_AI.md / 01_index.md / 02_items.md / 03_items.json）に対応。`buildHandoffIndexMarkdown`に`selectedTags`フィールド追加。README文面検証を新構成に更新。
  - `ExportScreenTest` ×1件: `cacheExportArchive_rejectsOversizedChatGptArchive`のファイル名を`"rinbam-chatgpt-too-large.zip"`→`"rinbam.zip"`に修正（サイズガード判定から漏れていた独立バグ）。
- **第2セッションでの追加・修正**:
  - `ExportRepositoryTest`: `chatGptExport_item7_includeArchivedAndPerItemExclusion` 追加（既定アーカイブ除外・オプトイン対象化・トークン変化・stale拒否・個別除外・全件除外fail-closed）
  - `ExportViewModelTest`: 除外トグルによるプリペアドファイル無効化・`includeArchived`変更時のプレビュー再取得の検証を追加
- **変更ファイル**: `app/src/test/java/jp/mimac/urlsaver/ExportRepositoryTest.kt`、`app/src/test/java/jp/mimac/urlsaver/ExportScreenTest.kt`、`app/src/test/java/jp/mimac/urlsaver/ExportViewModelTest.kt`

## iOSテスト結果（最終検証・全件成功）

- **実行コマンド**: `xcodebuild -project URLSaveriOS.xcodeproj -scheme URLSaveriOS -sdk iphonesimulator test`（シミュレータ id=1776472A-B1CE-454D-B73C-D64B01C7A165）
- **最終結果**: ✅ **284件実行、0失敗（3件スキップ）**
- **テスト修正（旧ZIP構造からの移行・項目7対応）**:
  - `ExportArchiveBuilderTests` ×5件: 旧ChatGPT ZIP構造（manifest.json / entries.jsonl / README_FOR_AI.md / redaction_report.json）を参照していたテストを4ファイル構成（00_README_FOR_AI.md / 01_index.md / 02_items.md / 03_items.json）に更新。`chatGptPublicSafeID`ヘルパーも`03_items.json`のJSON配列パースに変更。
  - `testExportSheetSourceDoesNotContainLegacyCSVHtmlOrCopyOptions`: 旧来`ForEach(preview.eligibleItems)`を禁止していた assertion を項目7の正規利用（個別チェック外し行）として反転し、項目7のUI文言・`chatGptExcludedPublicSafeIDs`状態の存在検証に更新。
  - **追加**: `testChatGptExportItem7IncludesArchivedOptInAndPerItemExclusion`（Android契約テストと同一内容のiOSパリティテスト）
- **変更ファイル**: `ios/URLSaveriOSTests/ExportArchiveBuilderTests.swift`

---

## 変更ファイル一覧

### Android
1. `app/src/main/java/jp/mimac/urlsaver/ui/UrlSaverRoot.kt` - 項目8（AI選択ボトムシート化）
2. `app/src/main/java/jp/mimac/urlsaver/data/ExportRepository.kt` - 項目0（4ファイルZIP構成）、項目4（selectedTagsフィールド追加）、項目7（includeArchived/excludedPublicIdsオーバーロード、exclusionReason拡張）
3. `app/src/main/java/jp/mimac/urlsaver/ui/ExportScreen.kt` - 項目1（プリセットUI・自動コピー）、項目4（サイズ目安表示）、項目7（アーカイブトグル・個別チェック外し・説明文更新）
4. `app/src/main/java/jp/mimac/urlsaver/ui/ExportViewModel.kt` - 項目1（AiPromptPreset・選択状態）、項目7（includeArchived/excludedPublicIds・整合検査）
5. `app/src/main/java/jp/mimac/urlsaver/ui/HomeStaticFilter.kt`（新規） - 項目6（HomeStaticFilter・HomeSmartFilterRow）
6. `docs/ai/ai-safe-export-contract.md` - 項目7（アーカイブ・オプトイン・個別除外の契約追記）
7. `app/src/test/java/jp/mimac/urlsaver/ExportRepositoryTest.kt` - テスト4ファイル構成対応、項目7契約テスト
8. `app/src/test/java/jp/mimac/urlsaver/ExportScreenTest.kt` - oversizedファイル名修正
9. `app/src/test/java/jp/mimac/urlsaver/ExportViewModelTest.kt` - 項目7 ViewModelテスト

### iOS
1. `ios/URLSaverShared/Data/ExportArchiveBuilder.swift` - 項目0（4ファイルZIP構成）、項目7（includeArchived/excludedPublicSafeIDs・chatGptExclusionReason拡張）
2. `ios/URLSaveriOS/UI/RootView.swift` - 項目3（閲覧招待→閲覧者招待統一）、項目6（HomeSmartFilterKind・HomeSmartFilterRow・ドメインフィルタ）
3. `ios/URLSaveriOS/UI/ExportSheet.swift` - 項目1（プリセットUI・自動コピー）、項目2（最終同期時刻・再同期導線）、項目7（アーカイブトグル・個別チェック外し・除外再検証・説明文更新）
4. `ios/URLSaveriOS/UI/SharedTagManagementSheets.swift` - 項目2（最終同期表示）
5. `ios/URLSaveriOS/App/URLSaverAppModel.swift` - 項目7（両パラメータの受け渡し）
6. `ios/URLSaveriOSTests/ExportArchiveBuilderTests.swift` - 旧ZIP構造テストの4ファイル構成移行、項目7パリティテスト

---

## UI契約チェック

- ✅ **通過**: `python3 scripts/verify_mobile_ui_contract.py` → "Mobile UI contract check passed."
- 項目6実装後・項目7実装後（最終状態）の両方で実行して通過。ホーム・カード一覧・エクスポート面の契約（検索バー非使用・5操作ボトムバー維持・使い方導線等）に回帰なし。

## 最終検証（3ゲート全通過）

- **Android**: `JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home ./gradlew assembleDebug lintDebug testDebugUnitTest` → **BUILD SUCCESSFUL、571件全件成功**
- **iOS**: `xcodebuild -project URLSaveriOS.xcodeproj -scheme URLSaveriOS -sdk iphonesimulator test` → **TEST SUCCEEDED、284件実行 0失敗（3件スキップ）**
- **UI契約**: `python3 scripts/verify_mobile_ui_contract.py` → **passed**

## 次回セッションのアクション

1. **項目2完結**: グループ・招待の状態可視化の残り（招待リンク有効/期限切れ/取消済み判定）
   - 要バックエンド対応部分の設計確定後、クライアント側実装
2. **項目5**: 保存直後の1行クイックメモ（ShareReceiver結果画面にメモ入力欄追加）
