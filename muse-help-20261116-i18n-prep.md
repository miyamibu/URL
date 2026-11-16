# 項目F 多言語（ja+en）文字列棚卸し（2026-11-16）

## この文書の位置づけ

- 対象: `muse-help-20261116-final-items.md` の項目F（多言語対応、日本語＋英語）。
- 目的: 実装時に「どの文字列を・どのリソースへ・どう訳すか」を迷わない状態にする。
- 本調査は**静的読み取りのみ**。ビルド・テスト・画面操作はしていない。
- 日本語の既存文言が正。英語は意味を変えない**ドラフト**であり、最終的な言い回しはオーナー承認事項。
- 項目3で統一済みの用語（「閲覧者招待」等）を正として扱い、英語もそれに合わせる。
- 項目A（バックアップ）は並行実装中のため、バックアップ関連の文言は変更される可能性がある。本稿では現時点の文字列を「暫定」として扱う。

## 0. 結論サマリ

| 項目 | 現状 | 実装時の方針 |
|---|---|---|
| Android 文字列リソース | `values/strings.xml` に14件。実際に使われているのは12件（`app_name` はManifest経由、未使用2件）。`values-en` は無い | 主要画面から順に `values/strings.xml` へ移し、`values-en/strings.xml` を追加 |
| Android ハードコード | UI層を中心に大量。`UrlSaverRoot.kt` だけで日本語を含む行が437行 | 画面単位でリソース化。一括置換はしない |
| iOS ローカライズ | `Localizable.strings` / `.xcstrings` は無い。`Base.lproj` のみ。`Info.plist` の `CFBundleLocalizations` は `ja` のみ | String Catalog（`.xcstrings`）または `ja.lproj`/`en.lproj` を追加 |
| iOS プロジェクト設定 | `developmentRegion = en`、`knownRegions = (en, Base)`。日本語が開発言語になっていない | `ja` を追加し、`CFBundleLocalizations` に `en` を追加 |
| 日付書式 | Androidは `Locale.JAPAN` 固定、iOSは `ja_JP` 固定 | `Locale.current` / `Locale.getDefault()` に変更 |
| 件数表現 | 両OSとも `"${n}件"` の文字列連結 | plurals（Android `<plurals>`、iOS String Catalogのplural）へ |
| 対象範囲 | 主要6画面＋共通操作をP0、管理・認証・課金をP1/P2、書き出しファイル内容は対象外 | 下記の優先順位どおり |

**判定: 実装可能。** ただし「全文字列の一括リソース化」は現実的でない。主要導線（ホーム→詳細→書き出し→バックアップ→設定→共有タグ管理）をP0として先に完成させ、残りをP1/P2に分ける。

## 1. 現状のローカライズ基盤

### 1.1 Android

- 文字列リソース: `app/src/main/res/values/strings.xml` のみ。`values-en`、`values-ja` は無い。
- 既存14件の内訳:
  - 使用中: `app_name`（Manifest）、`main_empty_title`、`main_empty_body`、`main_filtered_empty_title`、`main_add_url`、`privacy_dialog_title`、`privacy_dialog_body`、`privacy_dialog_close`、`detail_not_found_title`、`detail_not_found_body`、`detail_back_to_list`、`detail_memo_empty`
  - 未使用: `main_filtered_empty_body`、`main_privacy_info`
- `resConfigs` / `resourceConfigurations` / `localeConfig` は未設定。
- `app_name` はランチャー表示名。英語表記を `Rinbam` にする場合は `values-en/strings.xml` にも追加する（日本語は `りんばむ` のまま）。
- 日本語を含む主なファイル（行数は日本語を含む行の概算）:

| ファイル | 行数 | 主な内容 |
|---|---:|---|
| `app/src/main/java/jp/mimac/urlsaver/ui/UrlSaverRoot.kt` | 437 | ホーム、詳細、手動追加、タグ管理、グループ画面、使い方 |
| `app/src/main/java/jp/mimac/urlsaver/ui/SharedTagCloudScreens.kt` | 230 | プロフィール、認証、共有タグクラウド、招待、同期設定 |
| `app/src/main/java/jp/mimac/urlsaver/ui/ExportScreen.kt` | 141 | エクスポート、ChatGPT連携、バックアップUI |
| `app/src/main/java/jp/mimac/urlsaver/data/ExportRepository.kt` | 129 | 書き出しファイル内の文言が中心（**ファイル内容は対象外**。`ChatGptExportFormat.displayName` やUI向けエラーは対象） |
| `app/src/main/java/jp/mimac/urlsaver/ui/TagDetailScreen.kt` | 115 | タグ詳細、招待リンク、メンバー管理 |
| `app/src/main/java/jp/mimac/urlsaver/ui/MetadataUiText.kt` | 70 | メタデータ状態の表示文言 |
| `app/src/main/java/jp/mimac/urlsaver/ui/MainActivityViewModel.kt` | 46 | Snackbar・エラー文言 |
| `app/src/main/java/jp/mimac/urlsaver/ui/ExportViewModel.kt` | 39 | 書き出し・バックアップの状態文言 |
| `app/src/main/java/jp/mimac/urlsaver/data/BackupRepository.kt` | 38 | バックアップの警告・エラー（**項目A実装中**） |
| `app/src/main/java/jp/mimac/urlsaver/ShareReceiverActivity.kt` | 36 | 共有保存、クイックメモ |
| `app/src/main/java/jp/mimac/urlsaver/ShareReceiverViewModel.kt` | 24 | 共有保存結果 |

- Composeでは `stringResource(R.string.xxx)`、非Composeでは `context.getString(...)` を使う。
- 既存の `stringResource` 利用はごく一部。大部分は `Text("日本語")` の直書き。

### 1.2 iOS

- `Localizable.strings` / `Localizable.xcstrings` / `.stringsdict` は無い。
- `ios/URLSaveriOS/Base.lproj/LaunchScreen.storyboard` のみ。
- `ios/URLSaveriOS/Info.plist`:
  - `CFBundleDevelopmentRegion = $(DEVELOPMENT_LANGUAGE)`
  - `CFBundleLocalizations = [ja]`
- `ios/URLSaveriOS.xcodeproj/project.pbxproj`:
  - `developmentRegion = en`
  - `knownRegions = (en, Base)`
- Share Extensionの `Info.plist` も `CFBundleLocalizations = [ja]`、表示名「りんばむ共有」。
- 日本語を含む主なファイル（概算）:

| ファイル | 行数 | 主な内容 |
|---|---:|---|
| `ios/URLSaveriOS/UI/RootView.swift` | 287 | ホーム、詳細、グループ、使い方、オンボーディング |
| `ios/URLSaveriOS/App/URLSaverAppModel.swift` | 219 | 通知、エラー、同期、保存結果 |
| `ios/URLSaveriOS/UI/SharedTagCloudSheet.swift` | 179 | プロフィール、認証、共有タグクラウド |
| `ios/URLSaverShared/Data/ExportArchiveBuilder.swift` | 132 | 書き出しファイル内の文言（**対象外**） |
| `ios/URLSaveriOS/UI/ExportSheet.swift` | 123 | エクスポート、ChatGPT連携 |
| `ios/URLSaveriOS/UI/AppChrome.swift` | 114 | カード、フィルター、日付書式 |
| `ios/URLSaverShared/Data/SharedTagCloud.swift` | 95 | 共有タグのエラー・状態文言 |
| `ios/URLSaveriOS/UI/DetailView.swift` | 88 | 詳細、メモ、タグ編集 |
| `ios/URLSaveriOS/UI/SharedTagManagementSheets.swift` | 85 | グループ・共有タグ管理 |
| `ios/URLSaverShareExtension/ShareViewController.swift` | 56 | 共有保存、エラー |

- SwiftUIの `Text("日本語")` は、String Catalogに同じキーがあればローカライズされる。補間を含む文字列は `String(localized:)` または `String(format:)` に置き換える必要がある。

## 2. 対象範囲と優先順位

### P0（主要導線。項目Fの合格ライン）

1. ホーム（一覧、検索、空状態、並び替え、表示切替、下部バー、複数選択）
2. 詳細（タイトル編集、メモ、タグ、アーカイブ、削除、コピー、メタデータ）
3. 書き出し／AI共有（通常エクスポート、ChatGPT連携、全文コピー、単一Markdown、ZIP）
4. バックアップ／復元（項目AのUI。文言は項目A完了後に確定）
5. 設定／プロフィール（表示設定、アカウント・共有、サポート、通知、プラン）
6. 共有タグ管理（グループ一覧、グループ詳細、招待、メンバー、共有タグ詳細）

### P1（主要導線に付随）

- アーカイブ画面
- タグ管理（自作タグの作成・改名・削除・色）
- 手動URL追加シート
- 使い方ガイド、オンボーディング
- 共有保存（Share Extension / ShareReceiverActivity）の結果・クイックメモ
- 通知文言（保存結果、招待、同期）
- 空状態・エラー・再試行の全般

### P2（後回し可）

- 認証（ログイン、新規登録、確認メール再送、パスワード再設定）
- アカウント削除の詳細説明
- 課金（契約管理、購入復元、優待コード、有料コース）
- 問い合わせフォーム
- 共有タグクラウドの同期設定の詳細
- メタデータ取得状態の細かい文言

### 対象外（ローカライズしない）

- 書き出しZIP / Markdown / JSON の**ファイル内容**（`ExportRepository.kt` のファイル生成部分、`ExportArchiveBuilder.swift`）。AIが読む形式を安定させるため。`ChatGptExportFormat.displayName` やUIに表示するエラー文字列は対象。
- バックアップファイルの形式・内部キー・エラーの技術的詳細（UIに出す警告文は対象）。
- Webから取得したタイトル・説明・OG画像のaltなど。
- サービス名（YouTube、X、Instagram等）とブランド名（日本語「りんばむ」/英語「Rinbam」）。
- ファイル名（`rinbam.md`、`rinbam.zip`、`rinbam-backup-*.zip`）。
- デバッグ専用のAI動作確認画面（`AI_TRANSPARENCY_ENABLED=false` のリリースでは非表示）。
- ログ、クラッシュレポートの内部文言。
- ストア掲載文（アプリ内UIではない。`store-listing-draft.md` で別管理）。

## 3. 用語集（日英）

| 日本語 | 英語 | 備考 |
|---|---|---|
| りんばむ | Rinbam | ブランド名。日本語表記は「りんばむ」、英語表記は「Rinbam」。意味翻訳はしない |
| 保存 | Save | 動詞は "Save"、状態は "Saved" |
| 保存済み | Saved | |
| 保存したURL | Saved URL | |
| アーカイブ | Archive | 動詞・名詞とも |
| アーカイブ解除 | Unarchive | |
| 削除待ち | Pending deletion | 「削除待ちに移動」= "move to pending deletion" |
| 復元 | Restore | バックアップ復元も同じ |
| バックアップ | Backup | |
| 書き出し | Export | ファイル出力全般 |
| エクスポート | Export | UI見出しは "Export" に統一 |
| 全文コピー | Copy full text | 項目4の機能名 |
| 単一Markdown | Single Markdown | 形式名 |
| 自作タグ | Local tag | 端末内だけのタグ。既存コードの `localTag` と一致 |
| 共有タグ | Shared tag | |
| 共有タグクラウド | Shared tag cloud | |
| グループ | Group | |
| 招待 | Invite | 名詞。動詞は "Invite" |
| 閲覧者招待 | Viewer invite | 項目3で統一済みの用語。**「Invite viewer」にしない**（ラベルは名詞句） |
| 編集者招待 | Editor invite | 同上 |
| 招待の状態 | Invite status | |
| 保留中の招待 | Pending invite | |
| オーナー | Owner | |
| 編集者 | Editor | |
| 閲覧者 | Viewer | |
| 権限 | Role / Permission | 役割は "Role"、許可は "Permission" |
| オーナー移譲 | Transfer ownership | |
| メンバー | Member | |
| 同期 | Sync | |
| 最終同期 | Last synced | |
| 正規化URL | Normalized URL | 技術用語。詳細情報でのみ表示 |
| メタデータ | Metadata | |
| メモ | Memo | "Note" ではなく "Memo" に統一（既存コードの `memo` と一致） |
| タイトル | Title | |
| 本文 | Body | 詳細の投稿本文 |
| 問い合わせ | Contact support | 画面見出しは "Contact" でも可。本文は "contact support" |
| 表示設定 | Display settings | |
| 表示名 | Display name | |
| 端末内 | On this device | 「端末内に保存」= "saved on this device" |
| プラン | Plan | |
| 契約を管理 | Manage subscription | |
| 購入を復元 | Restore purchases | |
| 優待コード | Promo code | |
| 優待Pro | Promo Pro | |
| 有料コース | Paid course | |

トーン:

- ボタン・メニューは命令形の文頭大文字（"Save"、"Cancel"、"Retry"）。
- 説明文は文頭大文字の平文（"Save URLs from the share sheet..."）。
- 見出しは文頭大文字（"Backup and restore"）。Title Caseは使わない。
- 日本語の「〜してください」は英語では "Please ..." を基本にし、エラーでは "Could not ..." を使う。
- 感嘆符は使わない。絵文字は既存UIに合わせる。

## 4. 画面別文字列インベントリ＋英訳ドラフト

キー名は**提案**。実装時に既存の命名規則へ合わせてよい。日本語は現行文言をそのまま転記する。

### 4.1 共通（common_*）

| キー案 | 日本語（現行） | 英語ドラフト | 備考 |
|---|---|---|---|
| `common_save` | 保存 | Save | |
| `common_cancel` | キャンセル | Cancel | |
| `common_delete` | 削除 | Delete | |
| `common_delete_action` | 削除する | Delete | 確認ダイアログの実行ボタン |
| `common_add` | 追加 | Add | |
| `common_change` | 変更 | Change | |
| `common_done` | 完了 | Done | |
| `common_close` | 閉じる | Close | |
| `common_back` | 戻る | Back | |
| `common_retry` | 再試行 | Retry | |
| `common_copy` | コピー | Copy | |
| `common_open` | 開く | Open | |
| `common_selected` | 選択中 | Selected | |
| `common_not_selected` | 未選択 | Not selected | |
| `common_all` | すべて | All | |
| `common_none` | なし | None | |
| `common_remove` | 外す | Remove | |
| `common_saving` | 保存中… | Saving… | 三点リーダーは "…" に統一 |
| `common_preparing` | 準備しています | Preparing | |
| `common_loading` | 読み込み中 | Loading | |
| `common_updating` | 更新中 | Updating | |
| `common_could_not_save` | 保存に失敗しました。もう一度お試しください。 | Could not save. Please try again. | |
| `common_char_limit_120` | 120文字以内で入力してください | Enter 120 characters or fewer. | |
| `common_char_limit_2000` | 2000文字以内で入力してください | Enter 2,000 characters or fewer. | 桁区切りはロケール依存 |
| `common_char_limit_50` | 50文字以内で入力してください | Enter 50 characters or fewer. | |

### 4.2 ホーム（home_*）

| キー案 | 日本語（現行） | 英語ドラフト | 備考 |
|---|---|---|---|
| `home_title` | りんばむ | Rinbam | ブランド名 |
| `home_search` | 検索 | Search | |
| `home_menu` | メニュー | Menu | |
| `home_clear` | クリア | Clear | |
| `home_profile` | プロフィール | Profile | |
| `home_usage_guide` | 使い方 | How to use | |
| `home_groups` | グループ | Groups | 下部バー |
| `home_export` | エクスポート | Export | 下部バー |
| `home_tags` | タグ | Tags | 下部バー |
| `home_archive` | アーカイブ | Archive | 下部バー |
| `home_add_url` | URLを追加 | Add URL | |
| `home_empty_title` | 保存したURLはまだありません | No saved URLs yet | |
| `home_empty_body` | 共有または手動追加であとから開くURLを保存できます | Save URLs from the share sheet or add them manually to open them later. | |
| `home_filtered_empty_title` | この条件に一致するURLはありません | No URLs match these filters | |
| `home_filtered_empty_body` | フィルターを切り替えるか、URLを新しく追加してください | Change the filters or add a new URL. | 既存リソースは未使用 |
| `home_load_error` | 保存したURLを読み込めませんでした。 | Could not load your saved URLs. | |
| `home_load_error_body` | 保存済みのURLを表示しています。確認してから再試行してください。 | Showing your saved URLs. Check them, then try again. | |
| `home_preparing_title` | 読み込みを準備しています | Preparing to load | |
| `home_preparing_body` | 保存したURLを確認しています。 | Checking your saved URLs. | |
| `home_loading_body` | 保存したURLを読み込んでいます。 | Loading your saved URLs. | |
| `home_showing_body` | 保存済みのURLを表示しています。 | Showing your saved URLs. | |
| `home_sort_added_date` | 追加日 | Date added | |
| `home_sort_title` | タイトル | Title | |
| `home_sort_newest` | 新しい順 | Newest first | |
| `home_sort_oldest` | 古い順 | Oldest first | |
| `home_sort_ascending` | 昇順 | Ascending | |
| `home_sort_descending` | 降順 | Descending | |
| `home_sort_order` | 表示順: %s | Sort order: %s | |
| `home_hide_titles` | タイトルなどを非表示にする | Hide titles and details | |
| `home_show_titles` | タイトルなどを表示する | Show titles and details | |
| `home_hide_images` | 画像を非表示にする | Hide images | |
| `home_show_images` | 画像を表示する | Show images | |
| `home_shown` | 表示 | Shown | |
| `home_hidden` | 非表示 | Hidden | |
| `home_by_domain` | ドメイン別 | By domain | |
| `home_domain_filter` | ドメイン: %s | Domain: %s | |
| `home_list_view` | 一覧表示 | List view | |
| `home_grid_view` | 2列サムネイル表示 | Two-column thumbnails | |
| `home_toggle_to_grid` | 表示方法:2列サムネイル、一覧へ切り替える | Display: two-column thumbnails; switch to list | アクセシビリティ文言 |
| `home_toggle_to_list` | 表示方法:一覧、2列サムネイルへ切り替える | Display: list; switch to two-column thumbnails | アクセシビリティ文言 |
| `home_manage_groups` | グループ管理 | Manage groups | |
| `home_selection_archive` | %d件をアーカイブしました。%d件は未処理のため選択を残しました | Archived %1$d items. %2$d items were not processed and remain selected. | plurals必須 |
| `home_selection_delete` | %d件を削除しました。%d件は未処理のため選択を残しました | Deleted %1$d items. %2$d items were not processed and remain selected. | plurals必須 |
| `home_quick_select` | クイック選択 | Quick select | 書き出し画面の項目だがホーム由来 |
| `home_shared_tags_only` | 共有タグだけ | Shared tags only | |
| `home_today` | 今日 | Today | |

### 4.3 詳細（detail_*）

| キー案 | 日本語（現行） | 英語ドラフト | 備考 |
|---|---|---|---|
| `detail_title` | 詳細 | Details | |
| `detail_back` | 戻る | Back | |
| `detail_copy` | コピー | Copy | |
| `detail_open_original` | 元の投稿を開く ↗ | Open original post ↗ | |
| `detail_open_link` | リンク先を開く ↗ | Open link ↗ | |
| `detail_archive` | アーカイブ | Archive | |
| `detail_unarchive` | アーカイブ解除 | Unarchive | |
| `detail_memo` | メモ | Memo | |
| `detail_memo_empty` | メモなし | No memo | |
| `detail_memo_edit` | メモを編集 | Edit memo | |
| `detail_memo_body` | このURLについて、あとで見返したいことを残せます。 | Keep a note about this URL for later. | |
| `detail_memo_placeholder` | ここにメモを入力してください | Enter a memo here | |
| `detail_memo_hint` | 入力内容はこのURLにだけ保存されます | Your memo is saved only for this URL. | |
| `detail_memo_save_failed` | 保存に失敗しました。入力を残したまま再試行できます。 | Could not save. Your text is kept so you can try again. | |
| `detail_delete_title` | 削除しますか？ | Delete this URL? | |
| `detail_delete_body` | このURLは削除待ちに移動します。5秒以内なら元に戻せます。 | This URL will be moved to pending deletion. You can undo within 5 seconds. | |
| `detail_tags_shared` | 共有タグ | Shared tags | |
| `detail_tags_local` | 自作タグ | Local tags | |
| `detail_tags_shared_empty` | まだ共有タグは付いていません | No shared tags yet | |
| `detail_tags_local_empty` | まだ自作タグは付いていません | No local tags yet | |
| `detail_tags_edit` | タグを編集 | Edit tags | |
| `detail_tags_choose_shared` | 共有タグを選ぶ / 作る | Choose or create a shared tag | |
| `detail_tags_add_existing` | 既存の共有タグに追加 | Add to an existing shared tag | |
| `detail_tags_no_unassigned` | 未割り当ての共有タグはありません。新しく作成できます。 | No unassigned shared tags. You can create a new one. | |
| `detail_tags_new_shared` | 新しい共有タグ | New shared tag | |
| `detail_tags_new_shared_placeholder` | あとで共有 / 旅行 / 調査 など | Share later / Travel / Research | |
| `detail_tags_create_and_add` | 作成して追加 | Create and add | |
| `detail_tags_new_local` | 新しいタグ | New tag | |
| `detail_tags_current` | 現在のタグ | Current tags | |
| `detail_tags_available` | 追加できるタグ | Tags you can add | |
| `detail_tags_none_available` | 追加できるタグはありません | No tags available to add | |
| `detail_tags_add` | 追加 | Add | |
| `detail_tags_remove` | 外す | Remove | |
| `detail_title_edit` | タイトルを編集 | Edit title | |
| `detail_title_cancel_edit` | 編集をキャンセル | Cancel editing | |
| `detail_title_placeholder` | タイトル | Title | |
| `detail_title_save_failed` | 保存に失敗しました。もう一度お試しください。 | Could not save. Please try again. | |
| `detail_author_icon_title` | 投稿者アイコンを更新できます | You can update the author icon | |
| `detail_author_icon_body` | 再取得すると、取得できる場合は投稿者のプロフィール画像を表示します。 | Fetching again will show the author's profile image when available. | |
| `detail_media_open` | メディアを開く | Open media | |
| `detail_media_saving` | 保存中... %d%% | Saving… %d%% | |
| `detail_media_queued` | 保存待ち | Waiting to save | |
| `detail_media_unavailable` | 取得できませんでした | Could not retrieve | |
| `detail_media_save` | メディアを保存 | Save media | |
| `detail_info` | 詳細情報 | Details | |
| `detail_normalized_url` | 正規化URL | Normalized URL | |
| `detail_saved_at` | 保存時刻 | Saved at | |
| `detail_delete` | 削除 | Delete | |
| `detail_not_found_title` | このURLは見つかりませんでした | This URL could not be found | 既存リソース |
| `detail_not_found_body` | すでに削除された可能性があります。一覧から確認してください。 | It may have already been deleted. Check the list. | 既存リソース |
| `detail_back_to_list` | 一覧に戻る | Back to list | 既存リソース |

### 4.4 書き出し／AI共有（export_*）

| キー案 | 日本語（現行） | 英語ドラフト | 備考 |
|---|---|---|---|
| `export_title` | エクスポート | Export | |
| `export_back` | 戻る | Back | |
| `export_selected` | 選択中 | Selected | |
| `export_quick_select` | クイック選択 | Quick select | |
| `export_all` | すべて | All | |
| `export_shared_tags_only` | 共有タグだけ | Shared tags only | |
| `export_today` | 今日 | Today | |
| `export_select_tags` | タグを選択 | Select tags | |
| `export_no_tags` | 選択できるタグがありません | No tags available | |
| `export_backup_section` | バックアップと復元 | Backup and restore | 項目A |
| `export_backup_warning` | バックアップには、保存したURL・タイトル・メモ・タグなどの個人データがすべて含まれます。大切に保管し、共有の範囲には十分注意してください。 | The backup contains all of your personal data, including saved URLs, titles, memos, and tags. Store it safely and be careful who you share it with. | 項目A・暫定 |
| `export_backup_create` | バックアップを作成 | Create backup | 項目A・暫定 |
| `export_backup_restore` | バックアップを復元 | Restore backup | 項目A・暫定 |
| `export_backup_restoring` | 復元しています | Restoring | 項目A・暫定 |
| `export_backup_preparing` | 準備しています | Preparing | 項目A・暫定 |
| `export_backup_restore_result` | 復元しました：追加%d件・更新%d件・スキップ%d件・失敗%d件 | Restore complete: %1$d added, %2$d updated, %3$d skipped, %4$d failed | 項目A・plurals必須 |
| `export_backup_invalid` | バックアップファイルを読み込めませんでした。このファイルはりんばむのバックアップ形式ではありません。 | Could not read the backup file. This is not a Rinbam backup file. | 項目A・暫定 |
| `export_backup_unsupported` | このバックアップファイルの形式バージョンは対応していません。アプリを最新版に更新してからもう一度お試しください。 | This backup file format is not supported. Update the app to the latest version and try again. | 項目A・暫定 |
| `export_backup_too_large` | バックアップファイルが大きすぎて読み込めませんでした。 | The backup file is too large to read. | 項目A・暫定 |
| `export_format` | 書き出し形式 | Export format | |
| `export_destination` | 保存先 | Destination | |
| `export_share_sheet` | 共有シート | Share sheet | |
| `export_save_to_files` | ファイルに保存 | Save to Files | |
| `export_standard` | 通常のエクスポート | Standard export | |
| `export_action` | 書き出す | Export | |
| `export_success` | %s を保存しました | Saved %s | ファイル名を含む |
| `export_file_error` | ファイルに保存できませんでした | Could not save the file. | |
| `export_share_error` | 共有画面を開けませんでした | Could not open the share sheet. | |
| `export_destination_error` | 保存先を開けませんでした | Could not open the destination. | |
| `export_generic_error` | エクスポートできませんでした | Could not export. | |
| `export_copy_error` | コピーできませんでした。もう一度お試しください。 | Could not copy. Please try again. | |
| `export_ai_choose` | AIを選ぶ | Choose AI | |
| `export_ai_send_to` | %sに送る | Send to %s | |
| `export_ai_target` | 対象 | Included | |
| `export_ai_excluded` | 除外 | Excluded | |
| `export_ai_checking` | 対象URLを確認しています | Checking target URLs | |
| `export_ai_check_again` | もう一度確認 | Check again | |
| `export_ai_no_urls` | 選択した自作タグに、%sへ渡せるURLがありません。 | The selected local tags have no URLs that can be sent to %s. | |
| `export_ai_local_tags` | 渡したい自作タグ | Local tags to send | |
| `export_ai_no_local_tags` | URLが付いた自作タグがありません | No local tags with URLs | |
| `export_ai_select_local_tag` | 自作タグを1つ以上選んでください | Select at least one local tag. | |
| `export_ai_include_archived` | アーカイブ済みのURLも含める | Include archived URLs | |
| `export_ai_items` | 送る項目（チェックを外すと対象から除外されます） | Items to send (uncheck to exclude) | |
| `export_ai_title_missing` | （タイトル未取得） | (Title not available) | |
| `export_ai_request` | AIへのお願い（共有時にクリップボードに自動コピー） | Request to the AI (copied to the clipboard when sharing) | |
| `export_ai_explanation_toggle_open` | 送る内容について | What will be sent | |
| `export_ai_explanation_toggle_close` | 送る内容を閉じる | Hide what will be sent | |
| `export_ai_explanation` | URL・タイトル・自作タグ・メモの抜粋などを渡します。共有タグ・削除待ち・共有中のURLは対象外です。アーカイブは既定で対象外ですが、チェックで含められます。個人情報の伏せ字は完全ではありません。質問の入力と最終送信は%sで行います。 | Sends URLs, titles, local tags, and memo excerpts. Shared tags, pending deletions, and shared URLs are excluded. Archived URLs are excluded by default but can be included. Redaction of personal information is not complete. You enter the question and send it in %s. | |
| `export_ai_estimated_zip` | 推定サイズ(ZIP): %dKB・文字数%d字 | Estimated size (ZIP): %1$d KB, %2$d characters | |
| `export_ai_estimated_markdown` | 推定サイズ(単一Markdown): %dKB・文字数%d字 | Estimated size (Single Markdown): %1$d KB, %2$d characters | |
| `export_full_copy` | 全文コピー | Copy full text | |
| `export_single_markdown` | 単一Markdown | Single Markdown | |
| `export_zip` | ZIP | ZIP | |
| `export_full_copy_limit` | 全文コピーは件数が少ない場合（20件以下・推定30,000字以下）のみ使えます | Copy full text is available only for small exports (20 items or fewer and about 30,000 characters or fewer). | |
| `export_full_copy_limit_long` | 全文コピーは件数が少ない場合（20件以下・推定30,000字以下）のみ使えます。ZIPまたは単一Markdownを選んでください。 | Copy full text is available only for small exports (20 items or fewer and about 30,000 characters or fewer). Choose ZIP or Single Markdown. | |
| `export_chooser_markdown` | ChatGPT用Markdownを共有 | Share Markdown for ChatGPT | |
| `export_chooser_zip` | ChatGPT用ZIPを共有 | Share ZIP for ChatGPT | |
| `export_chooser_ai` | %sへ渡す書き出しを共有 | Share export for %s | |
| `export_too_large` | ChatGPT用の書き出しが大きすぎます（上限 %d MiB）。タグを分けてお試しください。 | The export for ChatGPT is too large (limit: %d MiB). Try splitting it by tag. | |

### 4.5 設定／プロフィール（profile_*）

| キー案 | 日本語（現行） | 英語ドラフト | 備考 |
|---|---|---|---|
| `profile_title` | プロフィール | Profile | |
| `profile_back` | 戻る | Back | |
| `profile_display_settings` | 表示設定 | Display settings | |
| `profile_color` | カラー | Color | |
| `profile_display_color` | 表示カラー | Display color | |
| `profile_account_sharing` | アカウント・共有 | Account and sharing | |
| `profile_support` | サポート | Support | |
| `profile_contact` | 問い合わせ | Contact support | |
| `profile_display_name` | 表示名 | Display name | |
| `profile_display_name_placeholder` | 表示名を入力 | Enter a display name | |
| `profile_email` | メールアドレス | Email address | |
| `profile_name` | 氏名 | Name | |
| `profile_message` | 問い合わせ内容 | Message | |
| `profile_password` | パスワード | Password | |
| `profile_password_hint` | 8文字以上 | At least 8 characters | |
| `profile_sign_in` | ログイン | Sign in | |
| `profile_sign_up` | 新規登録 | Create account | |
| `profile_resend_confirmation` | 確認メール再送 | Resend confirmation email | |
| `profile_reset_password` | パスワード再設定 | Reset password | |
| `profile_sign_out` | サインアウト | Sign out | |
| `profile_delete_account` | アカウント削除 | Delete account | |
| `profile_manage_subscription` | 契約を管理 | Manage subscription | |
| `profile_restore_purchases` | 購入を復元 | Restore purchases | |
| `profile_notifications_enable` | 共有タグの新着通知を有効にする | Enable notifications for new shared-tag activity | |
| `profile_notifications_device` | 通知は端末の設定からいつでも有効にできます | You can enable notifications at any time in device settings. | |
| `profile_current_plan` | 現在のプラン | Current plan | |
| `profile_usage` | 利用状況 | Usage | |
| `profile_promo_code` | 優待コード | Promo code | |
| `profile_redeem_promo` | 優待Proを受け取る | Redeem promo Pro | |
| `profile_paid_course` | 有料コース | Paid course | |
| `profile_remove_photo` | 写真を削除 | Remove photo | |
| `profile_undo_photo` | 写真変更を取り消す | Undo photo change | |
| `profile_save` | プロフィールを保存 | Save profile | |
| `profile_delete_account_body` | 共有タグのクラウドアカウントを削除します。他のメンバーがいる共有タグのオーナー権限は、共有タグ詳細の参加者から先に移譲してください。 | Delete your shared-tag cloud account. If you own a shared tag with other members, transfer ownership from the member list first. | |
| `profile_delete_account_confirm` | 削除する | Delete | |
| `profile_account_deleted` | アカウントは削除済みです | Account deleted | |
| `profile_account_deleted_pending` | アカウントは削除済みです。%sの消去が完了していません。 | Your account has been deleted. %s has not been fully cleared. | |
| `profile_retry_local_delete` | 端末内データ消去を再試行 | Retry on-device data deletion | |
| `profile_retry_local_delete_body` | 再試行では端末内の消去だけを行い、クラウドのアカウント削除は行いません。 | Retrying only clears data on this device; it does not delete the cloud account. | |
| `profile_pending_invites` | 保留中の招待 | Pending invites | |
| `profile_pending_invite_body` | 参加リンクを受信済みです。サインイン後に参加できます。 | You have received a join link. Sign in to join. | |
| `profile_join` | 参加する | Join | |
| `profile_not_now` | 参加しない | Not now | |
| `profile_cancel_pending` | 取り消す | Cancel | |
| `profile_clear_pending` | 保留を解除 | Clear pending invite | |
| `profile_cloud_not_configured` | このビルドでは共有タグのクラウド同期が設定されていません。 | Shared-tag cloud sync is not configured in this build. | |
| `profile_account_linking_preparing` | アカウント連携は現在準備中です。設定の準備が整うまでサインイン操作は利用できません。 | Account linking is being prepared. Sign-in is unavailable until setup is complete. | |
| `profile_link_add` | ログイン方法を追加 | Add sign-in method | |
| `profile_link_add_cancel` | ログイン方法の追加をキャンセル | Cancel adding sign-in method | |
| `profile_linked` | 連携済み | Linked | |
| `profile_link` | 連携する | Link | |
| `profile_link_check_failed` | ログイン方法を確認できませんでした。 | Could not check sign-in methods. | |
| `profile_google_start_failed` | Googleサインインを開始できませんでした。クラウド設定を確認してください。 | Could not start Google sign-in. Check the cloud configuration. | |
| `profile_apple_start_failed` | Appleサインインを開始できませんでした | Could not start Apple sign-in. | |

### 4.6 共有タグ管理（group_* / shared_tag_*）

| キー案 | 日本語（現行） | 英語ドラフト | 備考 |
|---|---|---|---|
| `group_title` | グループ | Groups | |
| `group_management` | グループ管理 | Manage groups | |
| `group_create` | グループを作成 | Create group | |
| `group_name` | グループ名 | Group name | |
| `group_name_placeholder` | 家族 / チーム / 旅行共有 など | Family / Team / Travel | |
| `group_create_body` | グループに招待すると、グループ内の共有タグをまとめて共有できます。 | Invite people to a group to share the group's shared tags together. | |
| `group_rename` | グループ名を変更 | Rename group | |
| `group_rename_body` | 参加者に表示されるグループ名を変更します。 | Change the group name that members see. | |
| `group_settings_body` | グループ設定、招待、メンバー管理、配下共有タグの管理ができます。 | Manage group settings, invites, members, and shared tags in the group. | |
| `group_roles` | 権限の違い | Role permissions | |
| `group_role_owner` | オーナー: | Owner: | |
| `group_role_editor` | 編集者: | Editor: | |
| `group_role_viewer` | 閲覧者: | Viewer: | |
| `group_role_owner_body` | グループ設定、招待、メンバー管理、配下共有タグの管理ができます。 | Can manage group settings, invites, members, and shared tags in the group. | |
| `group_role_editor_body` | 配下共有タグにURLを追加・削除できます。 | Can add and remove URLs in shared tags in the group. | |
| `group_role_viewer_body` | 配下共有タグとURLを見られます。編集はできません。 | Can view shared tags and URLs in the group, but cannot edit them. | |
| `group_make_editor` | 編集者にする | Make editor | |
| `group_make_viewer` | 閲覧者にする | Make viewer | |
| `group_transfer_ownership` | オーナー移譲 | Transfer ownership | |
| `group_transfer_ownership_body` | %sへオーナー権限を移します。移譲後、あなたは編集者になり、共有タグの削除や招待リンク作成はできなくなります。 | Transfer ownership to %s. You will become an editor and will no longer be able to delete shared tags or create invite links. | |
| `group_transfer_action` | 移譲する | Transfer | |
| `group_remove_member` | 削除 | Remove | メンバー一覧の削除 |
| `group_invite_editor` | 編集者招待 | Editor invite | **項目3の用語** |
| `group_invite_viewer` | 閲覧者招待 | Viewer invite | **項目3の用語** |
| `group_shared_tags` | 共有タグ | Shared tags | |
| `group_invite_status` | 招待の状態 | Invite status | |
| `group_invite_owner_only` | 招待リンクを作成できるのはグループオーナーだけです。 | Only the group owner can create invite links. | |
| `group_sync_error_note` | 同期エラーがある場合は、再同期後にこの画面へ反映されます。 | Sync errors will appear here after the next successful sync. | |
| `group_danger_zone` | 危険な操作 | Danger zone | |
| `group_delete_body` | グループを削除すると、配下タグのまとめ共有とグループ招待が無効になります。 | Deleting the group disables shared-tag sharing and group invites. | |
| `group_delete` | グループを削除 | Delete group | |
| `group_owner_only_manage` | 管理操作はグループオーナーだけができます。 | Only the group owner can manage this group. | |
| `group_add_owned_tag_note` | 自分がオーナーの共有タグは、閲覧者でもグループに追加できます。グループ設定やメンバー管理の権限は変わりません。 | You can add shared tags you own to a group even as a viewer. This does not change your group management permissions. | |
| `shared_tag_not_found` | 共有タグが見つかりませんでした | Shared tag not found | |
| `shared_tag_not_found_body` | 削除されたか、まだ読み込めていない可能性があります | It may have been deleted or not loaded yet. | |
| `shared_tag_local` | 自作タグ | Local tag | |
| `shared_tag_shared` | 共有タグ | Shared tag | |
| `shared_tag_role_checking` | 権限確認中 | Checking permissions | |
| `shared_tag_delete` | この共有タグを削除 | Delete this shared tag | |
| `shared_tag_leave` | 共有タグから抜ける | Leave shared tag | |
| `shared_tag_leave_body` | この端末の共有タグ一覧から外れます。共有タグ自体や他の参加者のURLは削除されません。 | Removes this shared tag from this device. The shared tag itself and other members' URLs are not deleted. | |
| `shared_tag_delete_body` | この共有タグを削除すると、参加中メンバーの一覧からも外れます。タグ内のURL自体は削除されません。 | Deleting this shared tag removes it from all members' lists. The URLs in the tag are not deleted. | |
| `shared_tag_invite_share` | クラウド招待リンクを共有 | Share cloud invite link | |
| `shared_tag_invite_sign_in` | 招待リンクを作るにはサインインが必要です | Sign in to create an invite link. | |
| `shared_tag_invite_owner_only` | 招待リンクを共有できるのはオーナーだけです | Only the owner can share an invite link. | |
| `shared_tag_invite_sync_first` | 同期が終わってから招待リンクを共有してください | Wait for syncing to finish before sharing an invite link. | |
| `shared_tag_sync_target` | 同期対象 %d件 | %d items to sync | plurals |
| `shared_tag_sync_excluded` | 除外 %d件 | %d excluded | plurals |
| `shared_tag_sync_on` | 同期をオンにする | Turn on sync | |
| `shared_tag_sync_off` | 同期をオフにする | Turn off sync | |
| `shared_tag_sync_now` | 今すぐ同期 | Sync now | |
| `shared_tag_last_synced` | 最終同期: %s | Last synced: %s | 日付ロケール依存 |
| `shared_tag_sync_error` | 同期失敗 | Sync failed | |
| `shared_tag_sync_done` | 更新済み | Up to date | |
| `shared_tag_sync_not_configured` | 未設定 | Not configured | |
| `shared_tag_login_required` | 要ログイン | Sign-in required | |
| `shared_tag_sync_on_body` | 同期をオンにし、対象%d件を同期します。除外%d件。送信対象概要: %s 本文やプロンプトは送信しません。 | Turn on sync and sync %1$d items. %2$d excluded. Targets: %3$s. Bodies and prompts are not sent. | |
| `shared_tag_sync_off_body` | 同期をオフにします。対象%d件。除外%d件。今回の送信なし。以後、リンクは送信されません。 | Turn off sync. %1$d items targeted. %2$d excluded. Nothing will be sent now, and links will no longer be sent. | |
| `shared_tag_nothing_to_send` | 送信対象はありません | Nothing to send. | |
| `shared_tag_more_hosts` | ほか%dホスト | and %d more hosts | plurals |
| `shared_tag_join_required` | 共有タグに参加するにはサインインが必要です | Sign in to join a shared tag. | |
| `shared_tag_invite_invalid` | 招待リンクが無効か期限切れです | This invite link is invalid or has expired. | |
| `shared_tag_invite_pending` | 招待を保留しました。サインイン後にこの画面から参加できます。 | Invite saved. You can join from this screen after signing in. | |
| `shared_tag_join_group_success` | グループ「%s」に参加しました。同期後にグループ一覧へ表示されます。 | Joined the group “%s”. It will appear in your group list after syncing. | |
| `shared_tag_join_success` | 参加しました。同期が終わるとタグを開きます。 | Joined. The tag will open when syncing finishes. | |

### 4.7 共有保存・通知・クイックメモ（share_* / notification_*）

| キー案 | 日本語（現行） | 英語ドラフト | 備考 |
|---|---|---|---|
| `share_saved` | 保存しました | Saved | |
| `share_duplicate_active` | この内容はすでに保存済みです | This item is already saved. | |
| `share_duplicate_archived` | この内容はアーカイブ済みです | This item is already archived. | |
| `share_restored` | 削除を取り消して復元しました | Restored from pending deletion. | |
| `share_limit_reached` | 現在のプランの保存上限に達しました。不要なURLを整理してから追加してください。 | You have reached your plan's saved-URL limit. Remove unnecessary URLs before adding more. | |
| `share_input_too_large` | 共有内容が長すぎるため処理できませんでした | The shared content is too long to process. | |
| `share_invalid_url` | 有効なURLではありませんでした | This is not a valid URL. | |
| `share_no_url` | 保存できる内容が見つかりませんでした | No savable URL was found. | |
| `share_failed` | 保存できませんでした | Could not save. | |
| `share_batch_result` | %d件を処理しました（新規%d / 既存%d / 復元%d / 失敗%d） | Processed %1$d items (%2$d new, %3$d existing, %4$d restored, %5$d failed). | plurals |
| `share_quick_memo_title` | メモ（任意） | Memo (optional) | |
| `share_quick_memo_placeholder` | 共有元テキストを確認しつつ、1行メモを足せます | Add a one-line memo while checking the shared text. | |
| `share_quick_memo_saved` | メモを保存しました | Memo saved | |
| `share_quick_memo_skip` | 保存しないで完了することもできます | You can finish without saving. | |
| `share_quick_memo_save` | メモを保存 | Save memo | |
| `share_done` | 完了 | Done | |
| `share_failure_retry` | %d件を保存できませんでした。入力と選択タグは保持しています。 | Could not save %d items. Your input and selected tags are kept. | plurals |
| `share_failure_tag_only` | %d件はURLを保存済みですが、タグ付けが未完了です。再試行ではURLを重複送信せず、未完了のタグだけを追加します。 | %d items have saved URLs but incomplete tags. Retrying adds only the missing tags without saving the URLs again. | plurals |
| `share_failure_completed` | 完了済みの%d件は再送しません。 | The %d completed items will not be sent again. | plurals |
| `notification_saved` | 保存しました | Saved | |
| `notification_write_memo` | メモを書く | Write memo | iOS通知アクション |
| `notification_view` | 見る | View | |
| `notification_sign_in_first` | 先に共有タグクラウドへサインインしてください | Sign in to the shared tag cloud first. | |
| `notification_no_url` | URLが見つかりませんでした | No URL found. | |
| `notification_share_tag_new` | 共有タグの新着通知を有効にしました | Notifications for new shared-tag activity are on. | |

### 4.8 使い方ガイド（guide_*、P1）

| キー案 | 日本語（現行） | 英語ドラフト | 備考 |
|---|---|---|---|
| `guide_title` | 使い方 | How to use | |
| `guide_back` | 戻る | Back | |
| `guide_basics` | まず覚える | The basics | |
| `guide_convenient` | 便利な操作 | Useful actions | |
| `guide_sharing_ai` | 共有とAI | Sharing and AI | |
| `guide_share_to_rinbam` | りんばむに共有 | Share to Rinbam | |
| `guide_tag_chips` | タグ | Tags | |
| `guide_search` | 検索 | Search | |
| `guide_rename_tag` | タグ名を変更 | Rename tag | |
| `guide_swipe` | スワイプ | Swipe | |
| `guide_shared_tags` | 共有タグ | Shared tags | |
| `guide_ai_export` | AIへの書き出し | Export for AI | |

### 4.9 バックアップ（項目A・暫定）

項目Aは並行実装中のため、**現時点の文字列を固定しない**。実装完了後に以下を確認して確定する。

- `BackupRepository.BACKUP_PERSONAL_DATA_WARNING`
- `BackupRepository.BACKUP_INVALID_FORMAT_MESSAGE`
- `BackupRepository.BACKUP_UNSUPPORTED_VERSION_MESSAGE`
- `BackupRepository.BACKUP_TOO_LARGE_MESSAGE`
- `RinbamBackup.personalDataWarning`（iOS、`BackupArchiveBuilder.swift` 内）
- 復元結果の件数文言（追加・更新・スキップ・失敗）
- バックアップ作成・復元の進行中/成功/失敗文言
- ファイル名 `rinbam-backup-<yyyyMMdd-HHmmss>.zip` は**翻訳しない**

## 5. 日付・数値・複数形のロケール依存箇所

### 5.1 日付

| プラットフォーム | 箇所 | 現状 | 対応 |
|---|---|---|---|
| Android | `app/src/main/java/jp/mimac/urlsaver/ui/UiFormatters.kt` 8-11行 | `Locale.JAPAN` + `HH:mm` / `M/d` / `yyyy/M/d` / `yyyy/M/d HH:mm` 固定 | `Locale.getDefault()` を使い、`DateTimeFormatter.ofLocalizedDate/Time` またはロケール対応パターンへ。今日/今年の分岐は維持 |
| Android | `app/src/main/java/jp/mimac/urlsaver/ui/SharedTagCloudScreens.kt` 1973行 | `DateFormat.format("yyyy/MM/dd HH:mm", syncedAt)` 固定 | `UiFormatters` と同様のロケール対応フォーマッタへ |
| iOS | `ios/URLSaveriOS/UI/AppChrome.swift` 2610-2625行 | `DateFormatters.listTimestamp` / `detailTimestamp` が `ja_JP` 固定 | `Locale.current` へ。`dateStyle`/`timeStyle` は既に使っているのでロケールを外すだけでよい |
| iOS | `ios/URLSaveriOS/UI/SharedTagManagementSheets.swift` 708-710行 | `formatSyncedDate` が `ja_JP` 固定 | `Locale.current` へ |
| iOS | `ios/URLSaveriOS/UI/ExportSheet.swift` 143-147行、1474-1476行 | `en_US_POSIX` | **書き出しファイル内の日付は対象外**。UI表示ではないので変更しない |
| iOS | `ios/URLSaverShared/Data/ExportArchiveBuilder.swift` 660-662行 | `en_US_POSIX` | 同上（対象外） |

注意:

- 「今日ならHH:mm、今年ならM/d、それ以外はyyyy/M/d」という**表示ロジック**は維持する。ロケールによって順序・区切り・12/24時間が変わるため、固定パターンをそのまま使わない。
- 詳細画面の「保存時刻」は `dateStyle = .long` / `timeStyle = .short` 相当が望ましい。日本語の「2026年11月16日 9:30」と英語の「November 16, 2026 at 9:30 AM」を自然に出す。
- 技術情報（正規化URL、最終同期のISO値など）は、UI表示用とデータ用を分ける。データ用は `ISO8601` / `en_US_POSIX` のまま。

### 5.2 数値

- 件数は `"${n}件"` の直書きが多い。英語では `1 item` / `2 items` の単複が必要。
- 文字数は `"${n}字"`。英語では `"N characters"`（1なら `1 character`）。
- サイズは `"${n}KB"` / `"${n} MiB"`。数値部分はロケールの桁区切りに従う。単位は `KB` / `MiB` のままでよい。
- パーセントは `"${progress}%"`。英語でも同じだが、数値と `%` の間にスペースを入れるロケールもあるため、`NumberFormatter.percent` を使うのが安全。
- 日付の年号・曜日は `DateFormatter` に任せる。手動で `"年"` `"月"` `"日"` を連結しない。

### 5.3 複数形（plurals）

Android:

```xml
<plurals name="home_selection_archive">
    <item quantity="one">Archived %1$d item. %2$d item was not processed and remains selected.</item>
    <item quantity="other">Archived %1$d items. %2$d items were not processed and remain selected.</item>
</plurals>
```

- Composeでは `pluralStringResource(R.plurals.home_selection_archive, count, count, failed)`。
- 日本語は `other` のみでよい（`one` を書かなくても動くが、翻訳ツールとの整合のため `other` に統一）。
- 2つの数値が絡む文は、片方だけを複数形キーにすると英語が崩れる。**文全体を1つのpluralsにし、両方の数を引数に取る**。

iOS:

- String Catalog（`.xcstrings`）の plural variation を使う。
- 例: `"%d items archived"` に `one` / `other` を設定。
- 2つ以上の数値を含む文は、`String(localized: "Archived \(archived) items. \(failed) items remain selected.")` のように補間付きで登録し、各数値のvariationを設定する。複雑なら文を2つに分ける。

### 5.4 文字列連結・埋め込み

- `"${n}件をアーカイブしました。${m}件は..."` のような連結は、英語の語順で崩れる。**必ずパラメータ付きリソース**にする。
- `"「${tag.name}」を削除します。"` のような引用符は、英語では `“%s”`（curly quotes）または `"%s"`。日本語の `「」` をそのまま出さない。
- `"最終同期: ${date}"` は `Last synced: %s`。コロンの後ろに半角スペース。
- `"対象 ${n}件"` は `%d items included`。日本語の語順を直訳しない。
- `"ほか${n}ホスト"` は `and %d more hosts`。`hosts` の単複に注意。

## 6. 実装手順（推奨）

### 6.1 Android

1. `app/src/main/res/values-en/strings.xml` を作成する（`values/strings.xml` は日本語のまま）。
2. P0画面から順に、直書き文字列を `values/strings.xml` へ移す。
   - Compose: `Text(stringResource(R.string.xxx))`
   - `contentDescription`: `stringResource(...)`
   - ViewModel / Repository: `context.getString(...)` を渡すか、UI側で解決する。ViewModelに `Context` を持ち込まない方針なら、UIイベントのメッセージをリソースIDで持つ。
3. 件数は `<plurals>` に置き換える。
4. 日付は `UiFormatters.kt` をロケール対応に変更する。`SharedTagCloudScreens.kt` の固定 `DateFormat` も置き換える。
5. 必要なら `res/xml/locales_config.xml` と `AndroidManifest.xml` の `android:localeConfig` を追加し、システム設定の「アプリの言語」に対応する。**必須ではない**（システムロケール追従だけなら不要）。
6. 英語表示の確認:
   - API 33+のエミュレータなら `adb shell cmd locale set-app-locales jp.miyamibu.urlalbum --locales en-US` が使える可能性がある（**未確認**。`cmd locale` の対応は端末による）。
   - 確実なのはエミュレータの設定アプリで言語をEnglish (United States)に変更し、アプリを再起動する方法。
7. レイアウト確認: 下部バーの「エクスポート」、`OutlinedButton` 3連の「全文コピー / 単一Markdown / ZIP」、グループ詳細の「閲覧者招待 / 編集者招待」など、英語で長くなる箇所を優先。

### 6.2 iOS

**プロジェクト生成に関する注意**: `ios/generate_xcodeproj.rb` は現在、リソースとして `PrivacyInfo.xcprivacy` と `Assets.xcassets` しか登録せず、`knownRegions` も明示的に設定していない。`Localizable.xcstrings` や `ja.lproj` / `en.lproj` を追加する場合は、生成スクリプト側に `resources_build_phase.add_file_reference` と `knownRegions` / `developmentRegion` の設定を追加する。`project.pbxproj` だけを直接編集すると、再生成時に失われる。

1. String Catalog（`Localizable.xcstrings`）を追加するか、`ja.lproj/Localizable.strings` と `en.lproj/Localizable.strings` を作成する。**新規依存は不要**。
2. `Info.plist` の `CFBundleLocalizations` に `en` を追加する（本体・Share Extensionの両方）。
   - ホーム画面の表示名も英語化する場合は、`en.lproj/InfoPlist.strings` に `CFBundleDisplayName = "Rinbam";` を追加する（本体・Extensionの両方）。
3. `project.pbxproj` の `knownRegions` に `ja` を追加する。`developmentRegion` は `ja` または `en` のどちらにするか**オーナー判断**（既存は `en`）。
4. P0画面から `Text("日本語")` をキーとして登録し、英語を追加する。
   - 補間がある場合: `Text(String(localized: "home_selection_archive \(archived) \(failed)"))` のようにキーを明示する。
   - `Button("保存")` は自動でローカライズされるが、キーが一致していることを確認する。
5. 日付は `DateFormatters` の `locale = Locale(identifier: "ja_JP")` を `Locale.current` に変更する。`SharedTagManagementSheets.swift` の `formatSyncedDate` も同様。
6. 件数は String Catalog の plural variation に置き換える。
7. 英語表示の確認:
   - シミュレータ: `xcrun simctl spawn booted defaults write -g AppleLanguages -array en` → アプリ再起動。またはSchemeのLaunch Argumentsに `-AppleLanguages (en)` を追加。
   - 日本語に戻す: `xcrun simctl spawn booted defaults write -g AppleLanguages -array ja`。
8. レイアウト確認: 下部バーの5項目、グループ詳細の役割ラベル、招待状態の表、設定の「アカウント・共有」など。

### 6.3 共通の確認観点

- 文字切れ・省略（`maxLines` / `lineLimit`）が英語で発生しないか。
- ボタン幅が足りるか（特に3分割のフォーマット選択、2分割のバックアップボタン）。
- アクセシビリティラベルが英語でも意味を成すか。
- 通知文言が英語でも短く収まるか。
- 右から左（RTL）は対象外。今回はja/enのみ。
- 翻訳の一貫性: 「保存」が "Save" と "Store" で混在しないか。「共有」が "Share" と "Sharing" で混在しないか。
- 日本語のまま残る箇所（対象外リスト）を報告書に明記する。

## 7. 優先順位と対象外の線引き（実装時の判断基準）

### 最初にやる（P0）

- ホームの空状態・検索・並び替え・下部バー
- 詳細のタイトル・メモ・タグ・アーカイブ・削除
- 書き出しの形式選択・実行・バックアップ
- 設定/プロフィールの見出しと主要操作
- 共有タグのグループ詳細・招待状態・役割

### 次にやる（P1）

- アーカイブ画面、タグ管理、手動追加、使い方ガイド、共有保存結果、通知

### 後回し（P2）

- 認証、アカウント削除の詳細、課金、問い合わせ、同期設定の詳細、メタデータ状態

### やらない（対象外）

- 書き出しファイルの中身（UI向けの形式名・エラー文言は除く）、バックアップの内部形式、Webメタデータ、サービス名、ファイル名、デバッグUI、ログ

**報告書には「P0は完了、P1の一部（具体的に）は未対応、P2は未対応」と正直に書く。** 全文字列の網羅を装わない。

## 8. 未確認・オーナー判断事項

### 未確認

- `adb shell cmd locale set-app-locales` が対象エミュレータで使えるか（実行していない）。
- iOSシミュレータの言語切替が現在のXcode/OSで期待どおり動くか（実行していない）。
- 項目Aのバックアップ文言の最終形（実装中）。
- 項目Eのウィジェットに表示する文言（未実装。ウィジェット側のローカライズ要否も未定）。
- ストア掲載文の英語版をアプリ内翻訳と別管理にするか（現状は別管理）。

### オーナー判断事項

1. iOSの `developmentRegion` を `ja` にするか `en` のままにするか。
2. アプリ内言語切替（システム設定に加えて、アプリ内でja/enを選ぶ）を付けるか。今回はシステムロケール追従のみを推奨。
3. P2（認証・課金・問い合わせ）を今回のリリースに含めるか、次回に回すか。
4. 英語の用語・トーン（例: 「メモ」を "Memo" にするか "Note" にするか）。本稿は "Memo" を推奨。
5. 日本語の既存文言に揺れがある箇所（例: 「保存しました」と「保存済み」）を、翻訳を機に統一するか。**意味を変えない範囲**で統一するのが望ましい。
6. ウィジェット（項目E）の表示文言をローカライズ対象に含めるか。

## 9. 実装セッションへの申し送り

- まず `values-en/strings.xml` と `Localizable.xcstrings` の**器**を作り、P0の1画面で端到端の動作を確認してから横展開する。
- 文字列リソース化と翻訳を同時にやると差分が巨大になる。**画面単位で「リソース化→英語追加→レイアウト確認」**を繰り返す。
- 日付・件数の修正は文字列リソース化とは別コミットに分けると、レビューしやすい。
- 項目Aのバックアップ文言は、項目A完了後に `BackupRepository.kt` / `BackupArchiveBuilder.swift` の最終文字列を確認してから翻訳する。本稿の該当行は暫定。
- 対象外（書き出しファイル内容、バックアップ内部形式、Webメタデータ、デバッグUI）を誤って翻訳しない。AI共有のファイル形式は外部契約なので、文言変更は互換性に影響する。
- 英語表示のスクリーンショットを `artifacts/ui-review/2026-11-16/` などに保存し、文字切れの証拠を残す。
- 最終報告には、P0/P1/P2の完了状況と、日本語のまま残った画面・文字列の一覧を書く。
