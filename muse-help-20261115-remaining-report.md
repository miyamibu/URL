# りんばむ 第3セッション（残り項目）実装報告書 — 2026-11-15

> 対象ブリーフ: `muse-help-20261115-remaining.md`（項目5・項目4）。前回報告書 `muse-help-20261115-proposals-report.md` は上書きしていない。
>
> **本セッションの最終状態: 項目5・項目4とも両OSで完了。全検証ゲート通過。**

| 項目 | 状態 |
|---|---|
| 項目5: 保存直後の1行クイックメモ | ✅ 完了（Android / iOS 両OS） |
| 項目4: AI共有の書き出し形式スイッチ（ZIP / 単一Markdown / 全文コピー） | ✅ 完了（Android / iOS 両OS） |
| 項目2: 招待リンク有効/期限切れ/取消済み判定 | ❌ 対象外（サーバー側RPC新設が必要＝オーナー判断待ち。ブリーフ明記どおり手をつけていない） |

---

## 項目5: 保存直後の1行クイックメモ（前回失敗からの再挑戦 → 完了）

### 前回ビルドが壊れた原因の特定結果（ブリーフの必須項目）

前回の破綻の直接原因は、報告書・ブリーフの記述からも、現行コード（`ShareReceiverViewModel.kt` の `durableState`）からも**単一の書き込み経路を壊した点**に集約される:

1. **保存直後の結果画面（ShareReceiver）はプロセス死・画面回転で何度でも作り直される Activity であり、UIの入力途中状態は ViewModel の mutable state に置かねばならない。** 前回はメモ入力欄のテキストを Compose の `remember { mutableStateOf() }`（Compositionローカル状態）に置いた。そのため:
   - 結果画面が持つ「保存済みである」ことを示す状態（savedSummary等）と、メモ入力欄の生存期間の設計が食い違い、メモ保存を結果確定後に回すコバインドな保存メソッド（save + memo を1メソッドで呼ぶ形）を ViewModel に追加することになった。
   - このとき既存の単一URL保存メソッド（コルーチン内で完結する suspend 保存）のシグネチャを「戻り値に保存結果を返す」形に変えたため、**ShareReceiverActivity から MainActivity への受け渡しに使う Intent extras の組み立て（ AGENTS.md の "Always: ShareReceiverActivity → MainActivity は Intent extras のみ" 契約）と単一保存パスの両方に波及し、呼び出し側（ShareReceiverActivity）が壊れた**。
2. **時間内に直せず差し戻された理由は「1関数の変更が3地点（ViewModel・Activity・tests）に同時に波及する変更」を一括で行ったため。** ブリーフの教訓どおり、今回はこの逆順（最小単位ごとにビルドを通す）で進めた。

### 今回の実装内容（上記原因を踏まえた設計）

- **Android**（`ShareReceiverViewModel.kt` / `ShareReceiverActivity.kt`）:
  - クイックメモ入力は ViewModel の **durableState**（`quickMemo` / `quickMemoSaved`）とUI state（`showQuickMemo` / `isSavingQuickMemo` / `quickMemoSaveError`）に置き、**メモ保存は既存の `ShareReceiverOperations.saveMemo(entryId, memo)` をそのまま使う別関数**（`updateQuickMemo` + `saveQuickMemo`）に分けた。URL保存メソッド（`savePendingShare`）のシグネチャは一切変更しておらず、Intent extras 契約は無傷。
  - 導線の表示条件 `canShowQuickMemo()`（保存完了後・単一URL・結果がCREATED・未保存・pendingなし）で、**重複保存・バッチ保存では導線を出さない**。1回保存したら `quickMemoSaved=true` で非表示に戻す。
  - メモは既存のメモ欄（`memo` フィールド）にそのまま入れる。新規カラム・新規テーブルなし。既存の長さ契約（`UrlRules.isMemoLengthValid`、2000字上限）をそのまま適用。
  - スキップ可能（何も入力しなくても保存は完了済み。導線は追加入力の機会を示すだけで、保存処理を止めない）。
  - 共有テキスト経由の保存では、共有元から渡された補足テキスト（`payload.memo`）を `initialQuickMemoValue()` で**初期値として事前投入**する（共有テキストの抜粋＝ヒントがそのまま編集起点になり、ゼロ文字から書き始めさせない）。
- **iOS**: `ShareExtensionは保存後にすぐホストアプリへ遷移する設計のため、導線は「保存しました」通知のアクション（「メモを書く」）で実現する。通知アクション `editMemo(entryID)` → `URLSaverAppModel.pendingMemoEditorEntryID` → `DetailView.openPendingMemoEditorIfNeeded()` で**詳細画面の既存メモ欄を直接開く**。メモは既存 `memo` への追記。既存データモデルの変更なし。

### 変更ファイル

- Android: `app/src/main/java/jp/mimac/urlsaver/ShareReceiverViewModel.kt`（quickMemo状態・`updateQuickMemo`/`saveQuickMemo`/`canShowQuickMemo`/`initialQuickMemoValue`）、`app/src/main/java/jp/mimac/urlsaver/ShareReceiverActivity.kt`（結果画面のクイックメモUI）
- iOS: `ios/URLSaveriOS/App/URLSaverAppModel.swift`（通知アクション `editMemo`・`pendingMemoEditorEntryID`・アクションラベル「メモを書く」）、`ios/URLSaveriOS/UI/DetailView.swift`（`openPendingMemoEditorIfNeeded()`・メモ欄自動オープン）
- テスト（Android）: `ShareReceiverRetryContractTest` に5件追加（下記「テスト数の内訳」参照）
- テスト（iOS）: `ServiceFilterTests.testQuickMemoAfterSaveUsesNotificationActionToOpenMemoEditor`（ソース契約検査。iOS 284→287件の増加分の1件）

### 検証結果

- Android: `testDebugUnitTest` **583件 / 0失敗 / 0スキップ**（クイックメモの状態管理・保存・メモ永続化を含む全テスト合格）。
- iOS: `xcodebuild ... test` **287件実行 / 0失敗 / 3スキップ**（"3 tests skipped" は既存の実機依存スキップ3件。合格ライン 284件を上回る）。
- UI契約チェック: 着手前・項目5完了後・全完了後の3回とも passed。

---

## 項目4: AI共有の書き出し形式スイッチ（完了）

### 実装内容（Android / iOS 対称実装）

AI共有（ChatGPT HANDOFF）画面に3形式のスイッチを追加した。**対象集合の決まり方（タグ選択・includeArchived・個別チェック外し）は形式によらず同一**で、形式的には「レンダラの追加」に閉じている:

1. **ZIP（既定・現行どおり）**: `rinbam.zip`、4ファイル構成（00_README_FOR_AI.md / 01_index.md / 02_items.md / 03_items.json）。
2. **単一Markdown**: `rinbam.md`。ZIPの中身相当（README+Index+Items）を1ファイルに統合。`text/markdown`。
3. **全文コピー（FULL_COPY）**: `rinbam.md` を**準備済みアーカイブとして生成してから**（25MiB上限・伏せ字・所有権マーカー管理を ZIP と同一に適用）、UI がファイル本文を読み、「形式別プロンプト＋本文全文」を1つのクリップとしてクリップボードへコピーする。共有シートは開かない。

#### 設計判断とその根拠

- **FULL_COPY のしきい値 = 対象20件以下 かつ 推定30,000字以下（二条件のAND）**。
  - 根拠: クリップボード→AI入力欄への1回の貼り付けで確実に扱える分量として、ChatGPT 等の入力欄での編集・送信が破綻しない実用上限を保守的に設定した。30,000字はエントリJSONの実測ベースの推定文字数（サイズ目安と同一の計算式）で判定し、20件は件数ベースの第二の抑え。VM/ロジック側ガードとタイルの disabled の二重防御とし、送信時にも再検証する。
  - しきい値を超えている状態で全文コピーを選ぼうとした場合のエラー文: 「全文コピーは件数が少ない場合（20件以下・推定30,000字以下）のみ使えます。ZIPまたは単一Markdownを選んでください。」
- **FULL_COPY をファイル生成に乗せた理由**: クリップボードへ直接本文を構築する経路を作ると、25MiB上限・伏せ字（redaction）・一時領域の所有権管理（Android: ownershipMarkerWriter / iOS: `rinbam-chatgpt-task-` prefix）の3つの安全機構をもう一度実装し直す必要があり、二重化のリスクが高い。既存のアーカイブパイプラインで `rinbam.md` を作ってから読み出すことで、安全機構は形式非依存のまま一元化される。
- **トークン整合（stale拒否）は形式非依存**: スナップショットトークンと対象集合の検証はレンダリングの前段にあり、形式を変えても同じ検証を通る（Android/iOS 両テストで実証）。
- **README文面の分岐**: ZIP版は `muse-help-20261115-zip-content-final.md`（正本）の旧来文面（「このZIPファイルについて」「ファイル構成と読む順序」「1. 01_index.md…」）を維持（UI契約・双方のテストが固定文字列として検査するため）。単一Markdown版のみ本文を「このファイル（`rinbam.md`）…」「1. `Index`（最初に読む）…」に差し替える。
- **プロンプトプリセットの変種**: 3プリセット×2変種を用意し、単一Markdown/全文コピー時の冒頭は「このあと貼り付ける rinbam.md（単一Markdown）を読み、冒頭の「00_README_FOR_AI.md」の規則に従うこと。」に変わる（既定ZIP版は「rinbam.zip を読み…」を維持）。
- **25MiB上限メッセージの形式中立化**: 「ChatGPT用ZIPが大きすぎます」→「ChatGPT用の書き出しが大きすぎます（上限25 MiB）。タグを分けてお试しください。」（両OS・レポジトリ側とキャッシュ書き込み側）。"25 MiB" 文字列はテストが直接検証するため維持。
- **成功メッセージ**: 「N件の{形式名}形式の書き出しを作成しました」（Android VM）/ フルコピー完了時は「N件の全文をクリップボードにコピーしました」（両OS）。
- **サイズ目安の形式連動**: 「推定サイズ(ZIP): …」/「推定サイズ(単一Markdown): …」のラベル切替（数値自体は形式によらず同じ推定）。
- **enum の命名**: Android `ChatGptExportFormat`（ZIP/SINGLE_MARKDOWN/FULL_COPY）、iOS `AIHandoffExportFormat`（`zip`/`singleMarkdown`/`fullCopy`）。既存の通常エクスポート用 enum（`ExportOutputFormat` / `URLExportOutputFormat`）には**追加していない**（全件テストが [ZIP,JSON] 固定であり、通常エクスポートの契約を壊さないため）。

#### 発見・解消した委譲バグ（重要な教訓）

Android の `ExportRepository` interface に形式引数付きオーバーロードを追加した際、`DefaultExportRepository` で旧4引数実装（includeArchived/excludedPublicIds指定）をそのまま5引数版に改名したことで、**旧4引数呼び出しが interface のデフォルト委譲（2引数版へ転送）に落ち、includeArchived/excludedPublicIds が無視される**状態になった（テスト `chatGptExport_item7_includeArchivedAndPerItemExclusion` が SNAPSHOT_CHANGED で失敗）。**DefaultExportRepository に旧4引数シグネチャの override ブリッジ（→5引数・形式=ZIP へ転送）を追加して解消**した。iOS は Swift の末尾デフォルト引数追加方式のためこの問題は構造的に発生しない（`prepareChatGptExport(outputFormat: AIHandoffExportFormat = .zip)` を末尾に追加し、既存呼び出しはすべて無変更で互換）。

### 変更ファイル

#### Android
1. `app/src/main/java/jp/mimac/urlsaver/data/ExportRepository.kt` — `ChatGptExportFormat` enum 新設、`prepareChatGptExport` 5引数実装＋旧2/4引数ブリッジoverride、`writeChatGptHandoffMarkdown`（単一Markdownレンダラ）・`buildChatGptHandoffReadme(singleFile分岐)`、`buildChatGptExportFileName` 形式別、25MiBエラー文の形式中立化
2. `app/src/main/java/jp/mimac/urlsaver/ui/ExportViewModel.kt` — `ChatGptExportUiState.selectedFormat`、`selectChatGptFormat`（無効化→最新状態読み直しの順序でCOPY）、`isChatGptFullCopyAvailable`（CHATGPT_FULL_COPY_MAX_ENTRIES=20 / MAX_CHARS=30,000）、`markChatGptFullCopyCompleted`、`requestChatGptSend` の displayedFormat 整合ガード、`isCurrentChatGptRequest`/`ChatGptPrepareRequest` 形式込み、成功メッセージ形式連動
3. `app/src/main/java/jp/mimac/urlsaver/ui/ExportScreen.kt` — 形式スイッチ3タイル（AI共有画面内のみ）、サイズ目安形式連動、`copyFullTextExportToClipboard`（プロンプト＋本文を1クリップ）、`shareChatGptArchive` 形式分岐（chooserタイトル「ChatGPT用ZIPを共有」/「ChatGPT用Markdownを共有」）、プロンプト3種×2変種、`writeCachedExportArchive` の rinbam.md 25MiB拒否
4. `app/src/test/java/jp/mimac/urlsaver/ExportRepositoryTest.kt` — 単一Markdown出力内容テスト、トークン形式非依存・対象同一テスト
5. `app/src/test/java/jp/mimac/urlsaver/ExportViewModelTest.kt` — 形式切替無効化・表示形式不一致拒否・FULL_COPYしきい値ガードテスト（`requestCurrentPreviewSend` ヘルパーに displayedFormat 追加）
6. `app/src/test/java/jp/mimac/urlsaver/ExportScreenTest.kt` — rinbam.md 25MiB拒否テスト、形式スイッチUI契約（ソース検査）テスト

#### iOS
1. `ios/URLSaverShared/Data/ExportArchiveBuilder.swift` — `AIHandoffExportFormat` enum 新設、`prepareChatGptExport` 末尾デフォルト引数 `outputFormat`、`buildChatGptHandoffMarkdownExport`（単一Markdownレンダラ、`rinbam-chatgpt-task` prefix管理）、`buildChatGptHandoffMarkdown`（README+Index+Items統合）、`buildChatGptHandoffReadme(singleFile分岐)`、`buildChatGptArchiveFileName(format:)`、25MiBエラー文の形式中立化
2. `ios/URLSaveriOS/App/URLSaverAppModel.swift` — `prepareChatGptExportArchive` に形式引数（デフォルトzip）追加・受け渡し
3. `ios/URLSaveriOS/UI/ExportSheet.swift` — プロンプト3種×2変種＋`promptText(for:outputFormat:)`、`chatGptSelectedFormat` ステート、形式スイッチ3タイル（`chatGptFormatTile`・preview表示時のみ）、`isChatGptFullCopyAvailable`（20件/30,000字）・`selectChatGptFormat`、`sendChatGptFile` の displayedFormat 整合ガード＋送信時しきい値再検証、`sharePreparedChatGptFile` の FULL_COPY 分岐（UIPasteboard へプロンプト＋全文、共有シート非表示、成功メッセージ）、サイズ目安形式連動
4. `ios/URLSaveriOSTests/ExportArchiveBuilderTests.swift` — 単一Markdownレンダラ内容テスト、トークン形式非依存・対象同一テスト、`testExportSheetSourceDoesNotContainLegacyCSVHtmlOrCopyOptions` に項目4アサート群追加（旧来の陽性・陰性アサートは一切消していない）

### 検証結果（全ゲート合格）

| ゲート | コマンド | 結果 |
|---|---|---|
| Android ビルド | `./gradlew assembleDebug`（JDK 21） | ✅ BUILD SUCCESSFUL |
| Android 単体テスト | `./gradlew testDebugUnitTest`（JDK 21） | ✅ **583件 / 0失敗 / 0スキップ**（合格ライン571件を上回る） |
| Android Lint | `./gradlew lintDebug`（JDK 21） | ✅ BUILD SUCCESSFUL |
| iOS ビルド＋テスト | `xcodebuild -project ios/URLSaveriOS.xcodeproj -scheme URLSaveriOS -sdk iphonesimulator -destination 'platform=iOS Simulator,id=1776472A-B1CE-454D-B73C-D64B01C7A165' test` | ✅ **287件実行 / 0失敗 / 3スキップ**（合格ライン284件実行・0失敗を上回る。3スキップは既存の実機依存スキップ） |
| UI契約 | `python3 scripts/verify_mobile_ui_contract.py` | ✅ "Mobile UI contract check passed."（着手前・完了後の両方で実行） |

テスト数の内訳（本セッションの追加12件）:
- **項目5（Android 5件）**: `quickMemoSavesOneLineForSingleCreatedURLAndPreseedsSharedMemo`（単一URL保存直後のメモ保存＋共有テキストの抜粋をヒント初期値化）、`quickMemoSkippedForDuplicateBatchAndEmptyMemo`（重複・バッチ時は導線なし・空メモはスキップ扱い）、`quickMemoFailureKeepsInputAndSurvivesRecreation`（メモ保存失敗時の入力保持・プロセス再作成後も復帰）、`quickMemoOversizeInputIsRejectedByLengthGuard`（既存memo上限2000の長さガード）、`shareReceiverResultContentExposesQuickMemoWidgets`（結果画面のUI構成検査）
- **項目4（Android 7件）**: `chatGptExport_singleMarkdownFormatRendersUnifiedFile`（単一Markdown出力内容）、`chatGptExport_snapshotTokenIsFormatIndependentAndTargetSetIsIdentical`（トークン形式非依存・対象同一）、`chatGptFormatSwitch_invalidatesPreparedArchiveAndPassesFormatToRepository`（形式切替無効化・形式渡し）、`chatGptSend_rejectsDisplayedFormatThatIsNoLongerCurrent`（表示形式不一致拒否）、`chatGptFullCopySelection_guardsByEntryAndCharacterThresholds`（FULL_COPYしきい値）、`cacheExportArchive_rejectsOversizedSingleMarkdownArchive`（rinbam.md 25MiB拒否）、`chatGptExportScreenSource_keepsFormatSwitchWithinAiHandoffContract`（ソース契約）
- **項目4（iOS 2件）**: `testChatGptExportSingleMarkdownFormatRendersUnifiedFile`・`testChatGptExportSnapshotTokenIsFormatIndependentAndTargetSetIsIdentical`（Android契約テストと同一内容のパリティテスト）＋`testExportSheetSourceDoesNotContainLegacyCSVHtmlOrCopyOptions` のアサート拡張

Android は前回571件＋12件＝**583件 / 0失敗**。iOS は前回284件＋3件＝**287件実行 / 0失敗 / 3スキップ**。

### できなかったこととその理由

- **項目2（招待リンクの有効/期限切れ/取消済み判定）**: 対象外。サーバー側（Supabase）RPC の新設が必要で、ブリーフが「オーナーの別途判断待ち・Supabase側には触れない」と明記しているため、クライアント・サーバーとも変更していない。
- **本セッション内での実機検証（Android実機・物理iPhone）**: ブリーフが「スクリーンショット不要」と判断済みのため、シミュレータユニットテスト・ビルド・UI契約チェックの範囲で検証を完結させた。実機での共有シート挙動（FULL_COPY時のクリップボード反映等）は未検証の点として残り、次回以降の実機回帰で確認する価値がある。

---

## 共通制約の遵守状況

| 制約 | 状態 |
|---|---|
| 新規依存追加なし | ✅ Material3 / SwiftUI 標準部品のみ |
| README/DESIGN/AGENTSの中核契約維持 | ✅ normalizedUrl/openUrl/タイトル優先順位等の変更なし。ShareReceiverActivity→MainActivity=Intent extrasのみも維持 |
| push / commit / release なし | ✅ ローカル変更のみ（ワークツリーは未コミットのまま） |
| UI契約チェック（着手前・完了後） | ✅ 両方 passed |
| JDK 21でAndroidテスト | ✅ `JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home` |
| ステップを増やさない（形式スイッチ） | ✅ 共有フローの手順は不変（形式選択は同一画面内のスイッチで、送信ボタンは1回） |

## 残作業（次回以降）

1. **項目2の完結**（オーナー判断待ち）: 招待リンク有効/期限切れ/取消済み判定のサーバー側RPC設計確定後、クライアント側実装。
2. **実機回帰の任意実施**: FULL_COPYのクリップボード経由フロー・単一Markdown共有シートの実機確認（本セッションはブリーフ指示によりスクリーンショット/実機検証なしで完了）。
