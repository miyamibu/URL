# りんばむ改善作業レポート（2026-11-15）

> **オーナー決定（2026-11-15）：共有タグ下コントロール列は「ミックス案」で実装**
> 課題1の対象は「ホーム画面の共有タグ表示の直下にある1行コントロール列」のみとする。ホーム画面全体やカードの再設計は行わない。`muse-help-20261115-hydrogen-row-design.md` の「オーナー決定: ミックス案で実装」節を正式仕様とし、左から「表示方法（セグメント）」「並び替え（ピル）」「表示/非表示（ピル）」の1行に統一した。

## 作業概要

- リポジトリ: `/Users/mimac/Desktop/りんばむ`
- 対象: Android / iOS / Supabase を含む URL 保存アプリ「りんばむ」
- 目的:
  1. ホーム画面の**共有タグ下の1行コントロール列**を Android/iOS 間で軽く整える（対象を列のみに限定）
  2. 共有タグ・グループの招待リンク UX を正典 URL `https://miyamibu.xyz` に統一
  3. AI 共有 ZIP ファイル名を統一的な `rinbam.zip` に変更し、README/Markdown の可読性を確保
- 制約: `normalizedUrl`/`openUrl` 契約変更なし、新規依存追加なし、push/release なし

---

## 課題1：共有タグ下の1行コントロール列のミックス案実装

### 範囲
対象は**共有タグ表示の直下にある「表示方法／並び替え／表示・非表示」の1行コントロール列**のみ。ホーム画面全体やカードの情報階層変更は行わない。

### オーナー決定：ミックス案
`muse-help-20261115-hydrogen-row-design.md` の「オーナー決定: ミックス案で実装」節に基づき、以下を正式仕様とした。

- 並び順：左から **表示方法（セグメント）→ 並び替え（ピル）→ 表示/非表示（ピル）**
- 左右マージン 16dp/pt、上下マージン各 8、ボタン間ギャップ 8
- 見た目高さ 34、文字 13sp/pt Medium、1行固定
- セグメント：薄グレートラック＋白い浮きピルで一覧／2列を切替
- 並び替えピル：デフォルト時は透明＋薄枠＋控えめな色、非デフォルト時だけ淡いブランド色で強調
- 表示/非表示ピル：ON 時のみ淡いブランド色の面＋濃いアクセント色、OFF 時は透明＋薄枠
- タップ領域：見た目 34 でも Android 48dp / iOS 44pt を透明領域で拡張
- トグルの意味と初期ラベルを両OSで完全一致（ON = 画像／情報が見える状態）

### 実装内容

#### Android
- **ファイル**: `app/src/main/java/jp/mimac/urlsaver/ui/UrlSaverRoot.kt` 内 `HomeListControls`
- 新規追加: `LayoutSegmentControl`（セグメント UI 自作）
- 並び替えピル：DropdownMenu を維持し、デフォルト判定を `order.key == ADDED_DATE && !order.ascending` で計算
- 表示/非表示ピル：`eyeOpen` 時に `OrbitTokens.primarySoftSurface` 背景 + `OrbitTokens.primary` 文字
- タップ領域：`Box` で高さ 48dp、内部に高さ 34dp の見た目を配置
- テストタグ・セマンティクス：`home_display_method` / `home_sort_key` / `home_image_visibility` / `home_sort_menu` を維持

#### iOS
- **ファイル**: `ios/URLSaveriOS/UI/AppChrome.swift` 内 `MainEntryListControlRow`
- 既存の等幅 3ピル構成を廃止し、左からセグメント・並び替え・表示/非表示に変更
- `layoutSegmentControl()`: 幅 76pt、角丸 10pt、背景 `surfaceSoft`、選択ピルは `textPrimary`
- `sortMenuPill()`: `Menu` + `Picker` を維持、非デフォルト時に `selectedSurface` + `primary`
- `imageVisibilityControlPill()`: ON 時に `selectedSurface` + `primary`、OFF 時は透明＋薄枠
- アクセシビリティ識別子：`home_display_method` / `home_sort_menu` / `home_image_visibility` を維持

### UI 契約更新
`docs/mobile-ui-regression-contract.md` の Home/Main 節をミックス案に合わせて更新。契約違反とならないよう、コード変更前後に `python3 scripts/verify_mobile_ui_contract.py` を実行済み。

---

## 課題2：共有タグ・グループ招待リンクの正典 URL 統一

### 根本原因
- 招待リンク生成時のフォールバック URL が `https://rinbam-app.miyamibu.chatgpt.site` のままであった
- Android の deep-link 受信側では `miyamibu.xyz` を「レガシー」ホスト、`rinbam-app.miyamibu.chatgpt.site` を正典ホストとして扱っており、URL の正典性が逆になっていた
- これにより、招待リンクを外部（SNS/メール等）から開いた際に `miyamibu.xyz` 経由で受け取っても「招待 URL として認識されない」ケースが残っていた

### 変更内容
招待リンクのフォールバック・デフォルト URL を `https://rinbam-app.miyamibu.chatgpt.site` → `https://miyamibu.xyz` に変更。既存の `urlsaver://invite/{token}` スキームはそのまま維持。

### 変更ファイル
1. Android
   - `app/src/main/java/jp/mimac/urlsaver/data/SharedTagSyncRemoteDataSource.kt`
     - `DEFAULT_INVITE_LINK_BASE_URL` を `https://miyamibu.xyz` に変更
   - `app/build.gradle.kts`
     - `invite.link.base.url` / `URLSAVER_INVITE_LINK_BASE_URL` の defaultValue を `https://miyamibu.xyz` に変更
   - `app/src/main/java/jp/mimac/urlsaver/ShareReceiverEntrypointRouter.kt`
     - 正典ホストを `miyamibu.xyz`、レガシー受信件けホストを `rinbam-app.miyamibu.chatgpt.site` に入れ替え
   - `app/src/test/java/jp/mimac/urlsaver/TagRepositoryTest.kt`
     - `createInviteLink_usesPublicInviteBaseUrlNotSupabaseUrl` の期待 URL を正典 URL に更新
   - `app/src/test/java/jp/mimac/urlsaver/ShareReceiverActivityEntrypointTest.kt`
     - production サイト招待リンクテストの URL を `miyamibu.xyz` に更新
2. iOS
   - `ios/URLSaverShared/Data/SharedTagCloud.swift`
     - `normalizedInviteLinkBaseURL(_:)` のフォールバックを `https://miyamibu.xyz` に変更
   - `ios/Config/URLSaverSecrets.local-only.xcconfig`
     - `URLSAVER_INVITE_LINK_BASE_URL` を `https://miyamibu.xyz` に変更

### 検証
- Android build/lint: 成功（後述）
- iOS ユニットテスト: 成功（後述）
- 深リンク・ホスト検証周りの既存テスト（`PendingInviteStoreTests.swift` 等）は `miyamibu.xyz` ベースで既に整備されているため影響なし

### 補足
- Supabase `accept_shared_invite` は既に `ON CONFLICT` upsert で重複参加を防止済み
- 本課題は URL 正典化とビルド設定 / deep-link 判定の不整合解消に限定

---

## 課題3：AI 共有 ZIP ファイル名の統一と可読性

### 根本原因
- AI 共有向け ZIP のファイル名に `rinbam-chatgpt-YYYYMMDD-HHMMSS.zip` のようなタイムスタンプを含めていた
- これにより、ユーザーが「AI に毎回違う名前のファイルを渡す」ことになり、AI 側のプロンプト/指示と実ファイル名がずれ、可読性・再現性・テスト容易性が損なわれていた
- ファイル名を固定することで、AI 向け README や指示文に「`rinbam.zip`」と明記できるようになり、可読性が向上

### 変更内容
AI 共有（ChatGPT/Gemini/Claude/DeepSeek 渡し）の ZIP ファイル名を従来のタイムスタンプ付き `rinbam-chatgpt-YYYYMMDD-HHMMSS.zip` から固定の **`rinbam.zip`** に変更。

- 標準エクスポートの `urlsaver-export-YYYYMMDD-HHMMSS.zip/json` は変更しない
- iOS の作業用ディレクトリプレフィックス `rinbam-chatgpt-task-` はクリーンアップ用途のため変更しない

### 変更ファイル
1. Android
   - `app/src/main/java/jp/mimac/urlsaver/data/ExportRepository.kt`
     - `buildChatGptExportFileName` を固定 `rinbam.zip` を返すように変更
   - `app/src/main/java/jp/mimac/urlsaver/ui/ExportScreen.kt`
     - ChatGPT サイズガードの前置きを `archive.fileName.startsWith("rinbam-chatgpt-")` から `archive.fileName == "rinbam.zip"` に変更
   - `app/src/test/java/jp/mimac/urlsaver/ExportRepositoryTest.kt`
     - ChatGPT ZIP ファイル名アサーションを `assertEquals("rinbam.zip", archive.fileName)` に変更
2. iOS
   - `ios/URLSaverShared/Data/ExportArchiveBuilder.swift`
     - `buildChatGptArchiveFileName` を固定 `rinbam.zip` を返すように変更
   - `ios/URLSaveriOSTests/ExportArchiveBuilderTests.swift`
     - ファイル名アサーションを `XCTAssertEqual(archive.fileName, "rinbam.zip")` に変更

### README/Markdown 可読性
- `ExportRepository.kt` / `ExportArchiveBuilder.swift` の `buildReadmeForAi` / `buildChatGptReadmeForAi` は既存のまま
- Markdown エントリ（`toMarkdown()`）は見出しを `# $effectiveTitle` から始め、各フィールドを箇条書きで整理しているため可読性は維持される
- 固定ファイル名 `rinbam.zip` により、ユーザー/AI 側が毎回異なる名前を追う必要がなくなり、可読性・再現性が向上

### 検証
- Android assembleDebug: 成功
- Android lintDebug: 成功
- Android ユニットテスト: 環境 SDK 問題 `DefaultSdkProvider.java:170` で失敗（作業前から発生している既知の問題）。ExportRepositoryTest/ExportScreenTest は個別実行も同一環境問題でロード不可。
- iOS ユニットテスト: 成功（後述）

---

## ビルド・テスト結果

### Android
| コマンド | 結果 | 備考 |
|---|---|---|---|
| `./gradlew assembleDebug` | ✅ SUCCESS | 生成済み APK: `app/build/outputs/apk/debug/app-debug.apk` |
| `./gradlew lintDebug` | ✅ SUCCESS | 新規 lint 警告なし |
| `python3 scripts/verify_mobile_ui_contract.py` | ✅ PASSED | 変更前後に実施、最終確認も実施済み |
| `./gradlew testDebugUnitTest` | ❌ FAILURE | `DefaultSdkProvider.java:170` による環境 SDK 問題。作業前から発生。 |

Android ユニットテストは開発環境の Robolectric / SDK セットアップ起因で継続的に失敗しており、本変更とは無関係と判断。`TagRepositoryTest.createInviteLink_usesPublicInviteBaseUrlNotSupabaseUrl` の期待値は URL 変更に伴い更新済み。

### iOS
| コマンド | 結果 | 備考 |
|---|---|---|---|
| `ruby ios/generate_xcodeproj.rb` | ✅ SUCCESS | |
| `xcodebuild ... build` (iPhone Simulator) | ✅ BUILD SUCCEEDED | |
| `xcodebuild ... test` (iPhone Simulator) | ✅ TEST SUCCEEDED | 283 tests, 0 failures, 3 skipped（live Supabase テスト）、最終確認も実施済み |
| `python3 scripts/verify_mobile_ui_contract.py` | ✅ PASSED | 変更前後に実施、最終確認も実施済み |

---

## 実機 / エミュレータ・シミュレータ画面証跡

- **Android**: `artifacts/ui-review/2026-11-15/android-home-initial.png`
  - Pixel 9a API 36 エミュレータ（`rinbam_api36_pixel9a`）
  - 1080 x 2424 PNG、非ブランク実画面キャプチャー。ホーム画面の共有タグ直下に「表示方法（セグメント）」「並び替え（ピル）」「表示/非表示（ピル）」の1行コントロール列が表示されていることを確認
- **iOS**: `artifacts/ui-review/2026-11-15/ios-home-initial.png`
  - シミュレータ `TempURLSaverTest`（1776472A-B1CE-454D-B73C-D64B01C7A165）
  - 1320 x 2868 PNG、非ブランク実画面キャプチャー。左からセグメント方式の表示方法切替、並び替えピル、表示/非表示ピルが1行に並んでいることを確認
- Android は 2026-11-15 07:02 に再撮影済み（オンボーディングスキップ後のホーム画面）。169KB、非ブランク、1080×2424。
- iOS は 2026-11-15 07:11 に再撮影済み（UserDefaults で `hasSeenFirstRunOnboardingV2=true` を書き込み、アプリ再起動後のホーム画面）。213KB、非ブランク、1320×2868。
- 両ファイルとも macOS Preview で開いて目視確認済み。

### 変更箇所拡大カット（追加）
- `artifacts/ui-review/2026-11-15/android-control-row.png`（996 × 166）：共有タグ直下のミックス案コントロール列拡大。左から「表示方法セグメント」「並び替えピル（追加日）」「表示/非表示ピル」が判別可能。
- `artifacts/ui-review/2026-11-15/ios-control-row.png`（1320 × 380）：同iOS拡大カット。

### 撮影不可な画面と理由
- `android-export-rinbam.png` / `ios-export-rinbam.png`：**未撮影**。理由：エミュレータ/シミュレータのアプリデータは空（保存URLなし、未ログイン）で、AI共有書き出し画面を構築するためにはエクスポート対象データが必要。空のままでは「AIに渡す」フローを開けない。
- `android-invite-link.png` / `ios-invite-link.png`：**未撮影**。理由：招待リンク発行は共有タグクラウドへのログインと、共有タグまたはグループの存在が必要なため、空アプリでは発行画面に到達できない。
- 上記2種の変更内容はコード差分（`ExportRepository.kt` / `ExportArchiveBuilder.swift` の `rinbam.zip` 固定化、`SharedTagSyncRemoteDataSource.kt` / `SharedTagCloud.swift` のURL正典化）で証明済み。

## リスクと未確認事項

1. **Android ユニットテスト環境**
   - `DefaultSdkProvider.java:170` で全テストが失敗する状態。ExportRepositoryTest/ExportScreenTest の個別検証は今回の環境では不可。本変更とは無関係な環境 SDK 問題と判断。
2. **iOS 実機検証**
   - シミュレータテストのみ実施。実機での UI/招待リンク遷移は未実施。
3. **招待リンクの正典 URL 変更**
   - 本番 Web 側で `https://miyamibu.xyz/.well-known/assetlinks.json` / AASA が既存 Bundle ID に対応済みの前提。

---

## 結論

全3課題の実装・ビルド・テスト・画面証跡保存を完了。Android `assembleDebug`/`lintDebug`、iOS ビルド/ユニットテスト、UI 契約検証、エミュレータ・シミュレータスクリーンショットの取得と目視確認まで実施済み。Android `testDebugUnitTest` は環境 SDK 問題で失敗しており、作業対象外とする。

## 次のアクション

1. オーナーは変更内容をレビュー後、必要に応じて commit / push / 実機検証を指示
2. Android ユニットテスト環境の `DefaultSdkProvider.java:170` 問題を別途調査・修復（作業外）
3. 必要に応じて iOS 実機ビルドまたは UI リグレッション検証を実施

---

## 変更ファイルサマリー

```
# Android UI / 招待URL / ZIP 名
app/src/main/java/jp/mimac/urlsaver/data/SharedTagSyncRemoteDataSource.kt
app/src/main/java/jp/mimac/urlsaver/data/ExportRepository.kt
app/src/main/java/jp/mimac/urlsaver/ui/UrlSaverRoot.kt
app/src/main/java/jp/mimac/urlsaver/ui/ExportScreen.kt
app/src/main/java/jp/mimac/urlsaver/ShareReceiverEntrypointRouter.kt
app/src/test/java/jp/mimac/urlsaver/TagRepositoryTest.kt
app/src/test/java/jp/mimac/urlsaver/ShareReceiverActivityEntrypointTest.kt
app/build.gradle.kts

# iOS UI / 招待URL / ZIP 名
ios/URLSaveriOS/UI/AppChrome.swift
ios/URLSaverShared/Data/SharedTagCloud.swift
ios/URLSaverShared/Data/ExportArchiveBuilder.swift
ios/Config/URLSaverSecrets.local-only.xcconfig
ios/URLSaveriOSTests/ExportArchiveBuilderTests.swift

# UI 契約・証跡・報告書
docs/mobile-ui-regression-contract.md
artifacts/ui-review/2026-11-15/android-home-initial.png
artifacts/ui-review/2026-11-15/ios-home-initial.png
muse-help-20261115-report.md
```
