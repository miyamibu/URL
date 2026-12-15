# りんばむ 正準仕様

## Goal
りんばむの Android / iPhone / 共有拡張 / backend / DB のデザインと機能を一本化し、過去実装の復元や別ブランチ作業で UI や機能が巻き戻らない状態にする。

## Context
- この仕様は、ユーザーと確認した採用/不採用判断を正準化する。
- `docs/mobile-ui-regression-contract.md` は巻き戻り防止の静的ガードとして残す。
- 本書は画面仕様、機能仕様、検証条件、運用ルールをまとめる。
- 実装前に本書と `docs/mobile-ui-regression-contract.md` を確認し、実装後に契約チェックと対象ビルドを実行する。
- MCP/Store/Supabase live は未検証の外部ゲートであり、本書のローカル実装/検証とは分離する。

## Source Of Truth
1. 現在のユーザー明示指示
2. 本書の Adopted / Rejected / Current And Compatibility-Only Features
3. `docs/mobile-ui-regression-contract.md` と `scripts/verify_mobile_ui_contract.py`
4. 現在の Android/iOS/backend/DB の domain・schema・migration・実行経路
5. `DESIGN.md` と承認済みのデザインデータ
6. 同一snapshotの実機・ブラウザ・backend・DBの実行証拠
7. 歴史的prompt、draft、古いscreenshot、自然言語の曖昧な選好

`AGENTS.md` は作業の安全・運用契約であり、製品scopeの優先順位を別定義しない。上記で解消できない矛盾は勝手に一方を採用せず `SOURCE_CONFLICT` とし、ユーザー判断または同一snapshotの追加証拠で解消する。

## Current And Compatibility-Only Features

### Current user-facing features
- 自作タグは端末内の現行整理機能。手動追加・共有保存の「保存先タグ」は、保存時に付ける自作タグを指す。
- 共有タグとグループは、認証・クラウド設定・ロール条件付きの現行機能。
- 検索、アーカイブ、通常エクスポート、ChatGPT手動受け渡しは各契約に従う現行機能。

### Compatibility-only and retired
- Collection / 保存先 / Android UserLabel の既存テーブル、列、過去migration、旧exportの `collection` フィールドは、既存データを開けるための互換殻として保持する。
- Collection / UserLabel の作成、改名、並べ替え、削除、割当、フィルタ、保存先選択をactive UI・業務経路へ戻さない。
- 互換フィールドがredaction・migration・import/export testに現れることは、現行ユーザー機能であることを意味しない。
- 将来復活させる場合は、現在のユーザー明示指示、新しい正準仕様、data compatibility plan、Android/iOS parity、回帰test、実機証拠を先に用意する。

## Canonical IDs And Runtime Targets
- Android applicationId: `jp.miyamibu.urlalbum`
- iPhone bundle ID: `com.mibu.codebridge.ios`
- iPhone share extension: `com.mibu.codebridge.ios.share`
- 正準ブランチ: `main`
- Render backend はデプロイ前に、実際に監視している branch と commit を確認する。
- 検証報告には Android / iPhone / Render の package、bundle、branch、commit、検証範囲を分けて書く。

## Implementation Rules
- `main` を正準ブランチにする。
- 古い branch や commit は正準にしない。必要な hunk だけ移植する。
- 古い実装の復元で file 全体コピーはしない。
- UI 変更前に `docs/mobile-ui-regression-contract.md` を確認する。
- UI 変更後に `python3 scripts/verify_mobile_ui_contract.py` を実行する。
- Android 変更時は最低 `./gradlew assembleDebug` を実行する。
- Android のロジック/DB/Repository 変更時は `./gradlew testDebugUnitTest` も実行する。
- iOS 変更時は `xcodebuild -project ios/URLSaveriOS.xcodeproj -scheme URLSaveriOS -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build` を実行する。
- DB schema 変更時は実機DBを消さず、migration で開けることを優先する。
- Android 実機では `pm clear`、uninstall、データ削除を勝手に行わない。
- iPhone 実機確認は可能なら Appium/WebDriverAgent で UI 操作証跡を取る。
- `devicectl install/launch` だけでは iPhone UI 確認済みと言わない。
- 実装ソースと実機 screenshot / XML / DB / artifact は別扱いにする。
- 実機証跡 artifact は原則 commit しない。必要な場合は別途相談する。
- まとまった機能ごとに小さく commit する。
- commit 前に `git diff --cached --check` と staged file list を確認する。
- 未コミット差分がある状態で別作業に入る時は、commit / 保留 / ゴミ箱移動を相談する。

## Home And Top Navigation
### Adopted
- `りんばむ` タイトルを押すとホームへ戻る。
- タイトル押下時は検索、タグ、サービス、選択状態、グループ画面、使い方画面を解除する。
- ホーム上部にビックリマーク/Info系アイコンを出さない。
- ホーム上部には `選択`、`使い方`、`検索`、画面切り替えボタンを置く。
- `選択` 押下時は表示中URLをすべて選択済みにする。
- 選択バーの件数表示は `2件` のように件数だけにする。
- `すべて選択` は文字だけにし、左アイコンを出さない。
- 選択バーにタグアイコンボタンを置き、選択URLを自作タグへ一括追加できる。
- 選択バー順は `件数 / すべて選択 / タグ / アーカイブ / 削除 / 閉じる`。
- 下部バーは `グループ / エクスポート / 中央+ / タグ / アーカイブ` を固定する。
- `使い方` はオンボーディング spotlight ではなく説明一覧ページを開く。

### Home Screen Widget — Adopted（2026-11-16 残項目E実装に伴い追加）
- ホーム画面ウィジェット（OS標準のみ: Android = RemoteViews AppWidgetProvider, iOS = WidgetKit）。新規依存関係は追加しない。
- 表示は最小構成: 見出し「最近の保存」+ 最近保存した最大4件のタイトル一覧（新しい順、タイトルは effectiveTitle 規則で解決し40字まで）。
- 行には保存URL・メモ等の個人データを含めない（entryId + タイトルのみ）。
- 行タップで該当エントリの詳細画面を開く（開けない・見つからない場合はアプリ起動のみにフォールバック）。
- データが空のときは「保存はまだありません」の1行を表示する（タップはアプリ起動のみ）。
- ウィジェットからのデータ供給: Android は Room クエリ（ホーム一覧と同じ対象条件: `localProvenanceCount > 0 AND ACTIVE`、共有のみエントリは除外）、iOS は本体アプリが app group の UserDefaults へ書き出した ID+タイトルのスナップショット（ウィジェットから SQLite への直接アクセスはしない）。
- ウィジェットはタップ導線として既存 deep link 機構のみを使う（Android: MainActivity extras → `NavigateToDetail` / iOS: `urlsaver://entry/<id>` → `openEntry`）。直接ブラウザや外部アプリを開かない。

### Done When（Home Screen Widget）
- ウィジェットのデータ供給ロジック（最近順・件数制限・空状態・タイトル解決）が単体テストで検証されている。
- 両OSともウィジェット追加後に本アプリのビルド・全テストが緑のままである。

### Done When
- Android/iPhone のホーム上部に不要な Info 系アイコンがない。
- `りんばむ` 押下で全フィルタと選択状態が解除される。
- 選択バーの表示と操作順が両OSで揃っている。

## Entry Cards
### Adopted
- 一覧カードは簡素化するが、タイトルは今まで通り必ず表示する。
- サービスアイコンは常に表示する。
- 自作タグがあるカードは、サービスアイコン右に自作タグチップを表示する。
- 自作タグがあるカードでは、上部に `保存 15:xx` のような保存時刻を出さない。
- 自作タグがないカードは、上段に投稿主名を表示する。
- 投稿主名が取れない場合も、サービス名/ホスト名で必ず代替表示する。
- 自作タグチップは空きスペースを埋める折り返しレイアウトにする。カードが大きくなりすぎる場合は最大行数で省略してよい。
- 表示切り替えは `通常 / コンパクト`。
- コンパクト表示でも自作タグは見えるようにする。
- カード通常タップは詳細画面を開く。
- カード内の自作タグチップを押すと、そのタグで一覧を絞り込む。
- アクティブ一覧は右スワイプでアーカイブ、左スワイプで削除予約 + Undo。
- アーカイブ一覧もスワイプ削除できる。
- 選択モード中は選択済みが見た目で分かる。
- 長押しで選択モードに入れる。
- メディア保存状態は一覧で強く出さず、主に詳細画面で扱う。

### Rejected
- カード通常タップで外部URLを直接開く。
- タイトル/サービスアイコンで詳細と外部URLを分ける。
- 自作タグがあるカードで保存時刻を上段に出す。

### Done When
- 自作タグ付きカードはタグが主表示になり、投稿主名/保存時刻に戻らない。
- タグなしカードでも上段が空にならない。
- カードタップは詳細遷移に固定されている。

## Local Tags And Shared Tags
### Adopted
- ホーム上段のサービスフィルタと自作タグは、iPhone と同じ 1 本の横スクロール行に並べる。
- 自作タグ作成ボタンはその上段行の先頭に置き、`+` のみを表示する。
- 共有タグ行は自作タグ/サービスフィルタ行とは別に表示する。
- 共有タグ作成ボタンも `+` のみ。
- 共有タグ行の直下に、リンク一覧の並び替え・表示方法・目アイコンの「表示／非表示」を配置する。並び替えは項目と方向を選択し、中央の表示方法ボタンは一覧／正方形サムネイル2列を直接切り替える。表示方法の右側に下矢印を付けない。一覧の目は画像の表示切替、2列の目は閉じるとサムネイルのみ・開くと画像の下にタイトル等を表示する。2列は両状態で画像と2列配置を維持し、欠損画像でも項目を消さない。表示方法と2列情報表示はホーム専用に保存し、既存の一覧・アーカイブ・詳細の設定を守る。画像／情報は未設定時に表示し、保存済みの選択は維持する。目の切替はハンバーガーメニューに置かない。
- 新規作成した自作タグは先頭に表示する。
- 自作タグは長押しドラッグで並び替え可能にする。
- 共有タグも長押しドラッグで並び替え可能にする。
- 自作タグはダブルタップで名前と色を編集できる。共有タグもダブルタップで編集画面を開き、名前は既存のowner/editor権限に従って変更でき、表示色は自分の端末だけに反映する。viewerには名前変更を許可せず、タグ所有者だけの削除・グループへのタグ追加等の権限は広げない。
- タグ色は既定色と8色から選び、プレビュー・キャンセル・保存を提供する。端末内で保持し、共有メンバーの色や共有データを変更しない。タグ名変更と単タップ・長押し並べ替えの既存導線を維持する。
- タグ管理はタグ名、件数、ゴミ箱アイコンを中心にする。
- タグ管理でリンク、JSON、文字付き `削除` を出さない。
- タグ詳細/共有タグ詳細の上段に Info/ビックリマーク系の説明アイコンを出さない。
- 自作タグ詳細にリンク/JSON共有導線を出さない。
- ゴミ箱アイコン押下時は確認ダイアログを出す。
- タグ一覧/追加画面は空きスペースを埋める折り返しレイアウトにする。
- 長いタグ名は省略してよいが、追加/削除などの操作ボタンは必ず表示する。
- 自作タグと共有タグは別行・見出しで区別し、表示色は端末内で個別に選べる。
- 自作タグチップ内に件数を出さない。
- タグ管理画面では件数表示してよい。
- 自作タグ削除ではURL本体を削除せず、紐付けだけ消す。

### Done When
- Android/iPhone で自作タグと共有タグの行、作成ボタン、色の編集・保持、管理表示が同じ意味で動く。
- 長いタグ名でも操作ボタンが隠れない。

## Manual Add And Share Save
### Adopted
- 中央 `+` は手動URL/テキスト追加画面を開く。
- 手動追加画面で自作タグを複数選択できる。
- 手動追加画面で `+` から自作タグを作れる。
- 手動追加で作成したタグはすぐ選択状態にする。
- 手動追加のタグ一覧は折り返しレイアウトにする。
- 他アプリ共有保存でも保存先タグ画面を出す。
- 共有保存でも `+` から自作タグを作れる。
- 共有保存画面でタグが少ない時はタグの分だけの高さにする。
- タグが多い時はタグ領域だけスクロールし、保存/キャンセルボタンは常に押せる。
- タグ未選択でも保存できる。
- 複数タグを選んで保存できる。
- 保存後は `保存しました` と本体へ戻る/開く導線を出す。
- 重複URLは `すでに保存済み` と既存詳細導線を出す。
- 複数URL共有は可能な限り全部保存する。
- 共有時に選んだタグは複数URLすべてに付ける。
- URLではないテキストも保存する。

### Done When
- Android/iPhone/share extension で保存時タグ選択、タグ作成、複数選択ができる。
- 少数タグ時に共有拡張パネルが不必要に大きくならない。

## Detail Screen
### Adopted
- 既存の詳細ページのタイトル枠と見た目を保ち、詳細内容（投稿内容・本文）と `開く` の間に、左 `共有タグ`・右 `自作タグ` の2列を置く。見出しと編集ボタンは同じ行にし、文字サイズが大きい場合も読める配置にする。
- `開く` を主要操作として、コピー、メディア、アーカイブ、削除、メモ編集、タグ編集、詳細情報、全文表示、再取得の既存機能を維持する。
- 保存済みメディアがある場合は `メディアを開く`。
- 未保存で対象投稿の場合は `メディアを保存`。
- 通常ページなど対象外では `メディアを保存` を出さない。
- TikTok / Instagram / YouTube は動画、画像、複数画像を判別する。
- 複数画像投稿は複数画像として保存・表示する。
- 動画投稿は動画として保存・再生/表示する。
- YouTube 通常動画/Shorts も保存対象にする。
- Instagram は認証付き resolver または別方式を用意する。
- メディア保存先はまずアプリ内保存領域にする。
- エントリのサムネイル画像（OG画像等）がある場合は `写真に保存` 導線を出し、端末の写真ライブラリへ保存する。画像が取得できないエントリでは導線を出さない（静かに隠す）。
- `開く` は外部アプリ/ブラウザで開く。
- `コピー` は保存元URLをコピーする。
- `アーカイブ` は詳細からも実行可能にする。
- `削除` は確認ダイアログ後に削除予約する。
- `メモを編集` はメモだけ編集する。
- `タグ` は自作タグ編集を開く。
- `共有タグ` は共有タグ編集を開く。
- `詳細情報` は正規化URLと保存時刻のみ表示する。
- タイトル未取得のエントリには、取得済み本文/概要から作ったタイトル候補を `タイトル候補` として出す。ワンタップで採用し、既存のタイトル保存/Undo 導線に乗せる。候補がないときは出さない。
- 既存の自作タグから、同一ドメインで使っているタグ（`同じサイトで使っています`）とタイトル/本文の語が重なるタグ（`内容と語が重なります`）を `タグ候補` として最大3件出す。ワンタップで既存のタグ割り当て導線に乗せる。
- 候補は端末内の保存済みデータだけで作る（外部AI APIなし・オフラインで動作）。提案はユーザーが確認・採用するまで反映しない。

### Done When
- 対象投稿だけにメディア保存導線が出る。
- 詳細情報に余計な技術情報を出さない。

## Media Viewer
### Adopted
- `メディアを開く` はアプリ内ビューアを開く。
- 画像はフル画面に近く、余白少なめに表示する。
- 複数画像は左右スワイプで切り替える。
- 複数画像では `1枚目 / 5枚` のような枚数表示を出す。
- 複数画像ではドットインジケータを出す。
- 動画は黒背景で中央表示する。
- 動画は再生/一時停止、シーク、音量/ミュート操作ができる。
- 右上に閉じるボタンを出す。
- ビューア内に共有ボタンを出す。
- 画像ページのとき `この画像を写真に保存` 導線を出し、端末の写真ライブラリへ保存する。動画ページでは出さない。
- 動画と画像が混在しても同じビューアで見られるようにする。
- メディアが壊れている/見つからない場合は再保存ボタンを出す。
- 見た目は各OSのネイティブらしさを優先し、機能は同じにする。

## Archive, Delete, Undo
### Adopted
- アーカイブは削除ではなく、アーカイブ一覧へ移動する。
- アクティブ一覧の右スワイプでアーカイブする。
- アーカイブ直後は Undo を出す。
- 詳細画面からもアーカイブできる。
- アーカイブ一覧から元に戻せる。
- アーカイブ一覧では右スワイプで元に戻す。
- アクティブ一覧の左スワイプ削除は削除予約 + Undo にする。
- Undo は一定時間だけ出す。
- 詳細画面の削除は確認後、削除予約にする。
- アーカイブ一覧のスワイプ削除も削除予約 + Undo にする。
- 削除予約中のカードは一覧からすぐ消す。
- アプリ再起動後も猶予時間内なら Undo 可能にする。
- 猶予時間後に完全削除する。
- 完全削除時は自作タグ/共有タグ紐付け、メディア保存情報、メモ、保存済みメディアファイル本体も削除する。
- 重複URLがアーカイブ済みなら復元する。
- 重複URLが削除予約中なら復元する。
- 重複URLが通常保存済みなら既存詳細へ誘導する。
- 選択モードで複数件アーカイブ/削除できる。
- 複数件操作後も Undo を出す。
- 削除確認にはURL/JSONなど技術情報を出さず、タイトルや件数だけ表示する。

## Text Cards
### Adopted
- URLなしテキストも `テキストカード` として保存する。
- テキストカードはURLカードと同じ一覧に並べる。
- 自作タグ/共有タグ、メモ、アーカイブ、削除、タグ編集、共有タグ編集、詳細情報に対応する。
- タイトルはテキスト先頭から自動生成する。
- 初期実装では本文からタイトルだけ自動生成する。
- 日時/場所/金額/名前の専用抽出UIや専用DB列は作らない。
- 本文全文は検索対象にする。
- 明らかなURLは抽出してURLカード化する。
- URL + 文章の共有は、URLを主カード、文章をメモへ入れる。
- 複数URL + 文章は、各URLを別カードにし、文章を各カードのメモへ入れる。
- URLなし共有は1枚のテキストカードにする。
- テキストカードは専用テキストアイコンを使う。
- テキストカードに `開く` ボタンは出さない。
- テキストカードの `コピー` は本文全体をコピーする。
- テキストカードの詳細情報は保存時刻のみ表示する。
- テキストカードも検索、エクスポート対象にする。
- 重複判定は本文完全一致にする。
- テキストカードにメディア保存ボタンは出さない。
- 将来AIで要約/タグ候補/日付候補を作る余地を残す。タイトルとタグのローカル候補（詳細画面）は実装済みのため、将来のAI分業は外部API不要になった領域に限定する。

### Deferred
- 日時/場所/金額/名前の専用抽出UI。
- 日時/場所/金額/名前の専用DB列。

## Search, Filter, Display Modes
### Adopted
- 検索対象はタイトル、URL、本文、投稿内容、メモ、自作タグ名、共有タグ名、サービス名、投稿主名。
- 検索中も自作タグ/共有タグ/サービスフィルタを併用できる。
- 自作タグチップ、共有タグチップで絞り込みできる。
- サービスフィルタは残す。
- サービスフィルタは長押しで並び替え可能にする。
- 自作タグ + サービスフィルタを同時指定できる。
- 検索を閉じたら検索文字だけ解除し、タグ/サービスフィルタは残す。
- `りんばむ` タイトル押下時だけ全解除してホームへ戻る。
- 表示切り替えは `通常 / コンパクト`。
- 表示切り替え状態はアプリ再起動後も保持する。
- 並び順は新しい保存が上。
- 新規作成タグは先頭表示する。
- ユーザーがタグ並び替えした後は手動順を優先する。
- アーカイブ一覧にも検索、タグ、サービスフィルタを置く。
- アーカイブ一覧に `右スワイプで戻す` の軽い案内を出す。
- 検索結果0件時は `見つかりませんでした` と表示する。
- 大文字小文字、全角半角の違いをできるだけ吸収する。

## Shared Tags, Groups, Cloud Sync
### Adopted
- 共有タグは自作タグとは別行/別色で表示する。
- 共有タグはサインイン後に使える。
- 共有タグ入口は表示し、サインインしていなければ押下時にサインイン案内を出す。
- 共有タグの `+` は共有タグ作成を開く。
- 共有タグチップ通常タップは一覧を絞り込む。
- 共有タグ長押しは並び替えに使う。
- 権限があれば共有タグ名を変更できる。
- 権限に応じて削除/退出できる。
- 参加者/権限を表示する共有タグ詳細画面を持つ。
- グループ機能は残す。
- 下部バー左は `グループ`。
- グループ画面でグループ、共有タグ、メンバーを管理できる。
- 招待リンクで共有タグ/グループに参加できる。
- サインイン前の招待は保留し、サインイン後に参加できる。
- 同期失敗時は失敗表示と再同期ボタンを出す。
- 同期中は小さく状態表示する。
- ChatGPT個人リンク同期カードは外部接続の操作ゲートが開いている場合だけ共有タグプロフィール画面に表示する。外部接続未設定時は行・カードを非表示とし、同期操作は無効のまま維持する。
- `公開ページも同期` など未完成/未運用欄も非表示。
- 将来のAI/ChatGPT向けエクスポートや同期の余地は残す。

## Export And Backup Boundary
### Adopted
- 下部バーの `エクスポート` は残す。
- エクスポートはバックアップではなく、外部利用向け出力にする。
- 対象は保存中URL、アーカイブURL、テキストカード、自作タグ、共有タグ、メモ、投稿内容。
- メディアファイル本体は含めない。
- 現在の local 実装契約は Markdown entries、`schema.json`、`README_FOR_AI.md`、`redaction_report.json` を含む ZIP と JSON。CSV、メディア保存済み状態の明示出力、UI統合済みAI receipt/draft/diff、production MCP/OpenAI提出は未実装の P1 follow-up とし、実装/検証するまで提供済みと扱わない。
- AI向けエクスポートではタイトル、URL、投稿内容、メモ、タグ、共有タグ、保存時刻を整理して出す。
- テキストカードもAI向けエクスポートに含める。
- 範囲選択を用意する。全件、保存中のみ、アーカイブのみ、現在の検索・タグ絞り込み結果のみ。
- 共有タグだけのエクスポートモードを残す。
- 共有タグの参加者情報は含めない。
- 削除予約中のURLは含めない。
- エクスポート後は共有シート/保存先選択で外部へ渡せる。
- ホーム右下の `タグ` / `アーカイブ` より上に独立した `AI` を置き、`ChatGPT` / `Gemini` / `Claude` / `DeepSeek` / `Muse` を選択できるようにする。選択後は自作タグ選択、対象確認、AI-safe ZIP生成からOS共有までを同じ契約で行い、エクスポート画面内のモード切替には戻さない。
- AI一覧の各行は左先頭に公式アイコンを表示し、名称を併記する。タグ選択後の対象/除外件数と送信を1画面にまとめ、送信押下からZIP生成とOS共有まで続けて行う。
- ChatGPT用ZIPは、選択した自作タグのいずれかに該当する ACTIVE/local provenance のURLのうち、削除待ちでなく共有参照を持たないものだけを含める。
- 専用ページは自作タグ選択、対象件数、除外件数、`ChatGPTに送る` を中心に簡潔にする。全URL一覧、長い説明、別のZIP作成ボタン、確認チェックは常設せず、対象0件の場合は生成しない。
- 既知のemail/phone/token-like/Supabase/JWT/local-pathパターンは検出して伏せ字にする。`ChatGPTに送る` の押下を表示対象件数に対する明示確認とし、生成直前にsnapshotを再検証して、選択や対象が変わった場合は共有しない。
- AndroidはChatGPTへの直接共有を試し、利用できなければ共有先選択を開く。iPhoneは共有シートを開く。
- Google Doc第13章の34項目は添付後のChatGPT側の活用例であって、りんばむ内の34機能ではない。ChatGPT用ZIPのREADMEには1〜34を個別列挙し、契約テストで全項目を照合する。りんばむは自作タグ選択、対象/出力内容確認、ZIP生成、OS共有だけを担当する。
- りんばむに質問入力欄を追加せず、質問文の自動入力/送信、OpenAI API/OAuth/login、MCP/provider接続も行わない。ChatGPTでの共有先選択、質問入力、送信はユーザーが行う。ChatGPT個人リンク同期/read-only MCPとは別機能として扱う。
- バックアップ/復元は別機能として扱う。
- 将来のバックアップ/復元追加余地は残す。
- ChatGPT個人リンク同期カードは外部接続の操作ゲートが開いている場合だけ共有タグプロフィール画面に表示する。外部接続未設定時は行・カードを非表示とし、同期操作は無効のまま維持する。
- `AIに渡しやすい形式` のような表現は残す。
- エクスポート画面は形式、範囲、実行ボタン中心でシンプルにする。

### Deferred
- 本当のバックアップ/復元機能。

## Backup And Restore
### Adopted（2026-11-16 項目A実装に伴い昇格）
- エクスポート（`rinbam.zip` / `rinbam.md`）とは別の、復元用バックアップ機能。形式は `rinbam-backup` バージョン1: ZIP内に `backup.json` 1件、MIME `application/zip`、ファイル名 `rinbam-backup-<yyyyMMdd-HHmmss>.zip`。
- バックアップ対象はローカル由来エントリ（local provenance）全件（アーカイブ済み含む）と自作タグ。メモ・本文は全文を含む。共有タグ・参加者情報・削除猶予状態は含めない。
- 上限: エントリ10万件、アーカイブ256MiB、展開512MiB。
- 復元は既存データへのマージ。重複主キーは `normalizedUrl`。既存の userTitle / memo が空でない限り決して上書きしない（ユーザー編集優先）。空欄はバックアップ側の値で補完する。
- 復元結果は 追加／更新／スキップ／失敗 の件数で表示する。形式不正・未対応バージョン・上限到達・列挙子不明行は失敗として計上し、全体は中断しない。
- PENDING_DELETE は一時状態のため ACTIVE/ARCHIVED へ格下げして復元する。ARCHIVED で archivedAt がない行は createdAt にフォールバックする。
- 書き出し時に個人データ警告「バックアップには、保存したURL・タイトル・メモ・タグなどの個人データがすべて含まれます。大切に保管し、共有の範囲には十分注意してください。」を常に表示する。
- Android は `allowBackup=false` のまま（OS自動バックアップには含めない）。Android ZIPは DEFLATE、iOS ZIP は STORED で書き、両OSの復元は両方の圧縮形式を読める。
- Android の保存先選択は SAF (CreateDocument)、iOS は document picker (forExporting)。復元のファイル選択は Android SAF (OpenDocument, application/zip)、iOS は document picker (forOpeningContentTypes, application/zip)。
- メタデータ再取得キュー: READY/UNAVAILABLE は再取得しない。FAILED は再取得する。PENDING は requestedAt も fetchedAt も無い場合のみ再取得する（Android `maybeEnqueueMetadata`・iOS `shouldEnqueueMetadataAfterRestore` 同一条件）。
- 既知の benign 非対称: タグ名上限 iOS 40字 / Android 50字。復元側は受け入れ先OSの検査に従う。
### Adopted
- URL保存後、自動でタイトル、投稿主名、投稿内容、サムネイルを取得する。
- TikTok / Instagram / YouTube / X は通常ページより優先して専用 resolver で取得する。
- 投稿主名はカード上段や検索に使う。
- 投稿内容/キャプションは詳細画面に表示する。
- 投稿内容/キャプションは検索、エクスポート対象にする。
- サムネイルはカードに表示する。
- 通常の一覧カードでサムネイルがない時はサービスアイコンだけ表示する。ホームの2列表示では正方形の写真placeholderを残し、画像欠損の項目も表示する。
- メタデータ取得中はカード上で大きく目立たせない。
- メタデータ取得失敗時もカードは保存済みとして表示する。
- 取得失敗時は詳細画面で再取得ボタンを出す。
- メタデータは後から更新できる。
- メタデータ更新だけでは保存時刻を変えない。
- 投稿内容は短くても詳細画面では折りたたみ表示にする。
- 詳細画面では投稿内容をコピーできる。
- 投稿主名が取れない場合はサービス名/ホスト名で代替表示する。
- 認証が必要な場合は、認証付き resolver / 別方式を検討する。
- 投稿内容取得に失敗しても、メディア保存できるならメディア保存は試す。
- メタデータ取得状態とメディア保存状態は別管理にする。
- 投稿内容取得はバックグラウンド worker でも行う。

## Notifications And Errors
### Adopted
- 保存成功は `保存しました`。
- 複数件保存は `3件保存しました`。
- 一部失敗は `3件中2件保存しました`。
- 重複は `すでに保存済みです`。
- 重複時は `見る` / `詳細を開く` 導線を出す。
- アーカイブ復元は `アーカイブから戻しました`。
- 削除取り消しは `削除を取り消しました`。
- メタデータ取得失敗は一覧で大きく目立たせず、詳細で再取得可能にする。
- メディア保存成功は `メディアを保存しました`。
- メディア保存失敗は理由が分かる短い文言を表示する。
- オフラインでも保存はローカルで行い、後で取得する。
- オフライン時のメディア保存は後で再試行案内を出す。
- 共有タグ同期失敗は共有タグ画面内で表示する。
- 共有タグ同期失敗を毎回大きな警告ダイアログにはしない。
- 削除確認はタイトル/件数だけにする。
- エラー文は日本語で、次の行動が分かる文にする。
- 開発者向け詳細エラーはログ/詳細側に残し、通常UIには出しすぎない。
- 再試行できるものは再試行ボタンを出す。
- 取り消せる操作は必ず Undo を出す。
- Android/iPhone それぞれ自然な Toast/Snackbar/シート内表示にする。

## Settings, Profile, Sign-In
### Adopted
- プロフィール/設定画面は残す。
- プロフィールの利用状況は見出し左の装飾アイコンなしで、保存リンク・共有タグ・グループの件数を表示する。
- 利用状況は初期状態で折り畳み、見出し右の矢印で実件数3行と現在のプランを展開する。現在プランは表示専用、プラン・優待の操作は独立した項目で維持する。写真追加/変更はアバター直下に配置する。
- 表示設定は画面モード選択を廃止し、既存4色のカラー選択へ一本化する。ホームと各画面の背景に選択カラーを反映し、旧ライト/ダーク設定・OSダーク設定より選択カラーを優先する。
- 表示設定、アカウント・共有、サポートは設定行をまとめた白系パネルを用いる。端末限定の背景説明と外部接続確認待ち説明はプロフィールに置かず、同期の利用不可状態は維持する。
- サインイン状態を表示する。
- 未サインイン時は共有タグ用のサインイン案内を表示する。
- サインイン後はメールアドレスまたは表示名を表示する。
- 表示名を編集できる。
- アバター/プロフィール画像を表示する。
- アバター/プロフィール画像を編集できる。
- サインアウトできる。
- アカウント削除導線を表示する。
- アカウント削除時は共有タグクラウドデータの注意を表示する。
- 課金/プラン表示は出す。
- プラン状態の表示は出す。
- 未運用の購入ボタンや課金導線は、本番で使える状態になってから出す。
- 優待コード/プロモコード入力欄は用意する。
- 優待コードが本番で使えるなら表示する。使えない状態では通常UIに出さない。
- ChatGPT個人リンク同期カードは外部接続の操作ゲートが開いている場合だけ共有タグプロフィール画面に表示する。外部接続未設定時は行・カードを非表示とし、同期操作は無効のまま維持する。
- `公開ページも同期` 欄は出さない。
- 通常のAI向けZIP/JSON出力はエクスポート画面、AI provider手動共有はホームの独立した `AI` を正式な導線とする。
- AI透明化entryは Android の `DEBUG && AI_TRANSPARENCY_ENABLED`、iOS の `DEBUG`/Info.plist flag に限定された Debug-only UI で、通常のRelease UIには出さない。
- プライバシー/データ取り扱い説明は設定/使い方内に置く。
- 設定画面は共有タグ、アカウント、データ説明に絞る。
- 開発者向け設定やデバッグ情報は通常UIに出さない。

### Crash / Diagnostic Report (Local)（2026-11-16 項目D）
- クラッシュ・異常終了の記録を端末内に残す（Android: DataStore `crash_log_preferences` / iOS: UserDefaults）。外部送信サービス・SDKは使わない。
- 記録するのは例外シグネチャ行のみ: 例外クラス名（60字）、メッセージ冒頭（120字）、スタック冒頭3フレーム、ISOタイムスタンプ。行全体は300字上限。
- 個人データ（保存URL・メモ・タグ名・メールアドレス等）は記録経路に入らない。万一紛れ込んでも個人データマーカー（`url=`, `url:`, `memo`, `title=`, `user@`, `@gmail`, `@icloud`, `password`, `accesstoken`, `authtoken`, `cookie`）以降を打ち切る。
- 保持は最大20件、超過分は古い方から破棄。
- 診断情報（アプリ版、OS版、端末種別、地域設定、直近エラーログ要約、作成日時）は問い合わせ画面で確認できる。**自動送信しない**。共有は「コピー」→ユーザーが問い合わせ本文へ手動貼り付けのみ。
- 未捕獲例外ハンドラは既定のクラッシュ処理を置き換えない（Android: `Thread.setDefaultUncaughtExceptionHandler` 前段委譲 / iOS: `NSSetUncaughtExceptionHandler` 前段委譲）。

## DB And Migration
### Adopted
- Android実機データはユーザーデータとして扱う。
- DB schema 変更では保存済みURL、タグ、メモ、メディア情報を消さない migration を優先する。
- schema 変更時は Room schema JSON と migration テスト/起動確認を更新する。
- テキストカードは別テーブルではなく、`https://text.rinbam.local/note/{sha256(body)}` の内部キーで既存カード基盤と共存する。
- URLカードの duplicate key は引き続き `normalizedUrl`。
- テキストカードの duplicate key は本文完全一致。
- メディア保存 tables は `video_assets` / `video_downloads` を正式採用する。
- Android DB は下げ方向 migration を正規ルートにしない。現在の 17/18/19 系実機データは次の正規 schema 20 へ保存型 migration で集約する。

### Requires Design
- なし。未実装/外部未検証は `docs/qa/rinbam_canonical_story_status.*` の `status_code` / `remaining_gate` で追跡する。

## Backend And Media Resolver
### Adopted
- TikTok / Instagram / YouTube の投稿種別を判別し、動画/画像/複数画像を保存できるようにする。
- 外部サービス制限で失敗した場合も `できませんでした` で終わらせず、認証付き resolver、別方式、再試行へつなげる。
- Render デプロイ前に対象 branch と commit を確認する。
- 本番 URL の `/health` と代表 `/resolve` を確認する。

### Known Risk
- TikTok / Instagram / YouTube はログイン要求、地域制限、非公開投稿、期限切れURL、規約変更で失敗し得る。
- `絶対保存できる` は product goal とし、実装上は検証対象URLで成功するまで改善ループする。

## Adopted Rejection List
- ホーム上部の Info/ビックリマーク系アイコン。
- タグ詳細/共有タグ詳細の上段 Info/ビックリマーク系アイコン。
- カード通常タップで外部URLを直接開く。
- タイトルとサービスアイコンで詳細/外部URLを分ける操作。
- 自作タグがあるカードで保存時刻を上段表示すること。
- タグ管理でリンク/JSON/文字付き削除を表示すること。
- 削除確認にURL/JSONなど技術情報を出すこと。
- メディアファイル本体をエクスポートに含めること。
- 未完成/未運用の `公開ページも同期` などの連携欄を通常UIに出すこと。ChatGPT個人リンク同期カードは共有タグプロフィール画面に表示する現行仕様を除く。
- 開発者向け設定やデバッグ情報を通常UIに出すこと。
- 実機データ削除で migration 問題を回避すること。
- 古い commit から file 全体コピーで復元すること。

## Deferred List
- AIによる要約、日付候補（タイトル／タグ候補は端末内ローカル提案として実装済み: 詳細画面の `タイトル候補`/`タグ候補`。外部AI APIは不使用）。
- テキストから日時/場所/金額/名前を専用UI/専用DB列として抽出する機能。
- Instagram/YouTube の認証付き resolver の具体方式。

## Verification Matrix
| Area | Required Checks |
| --- | --- |
| Mobile UI contract | `python3 scripts/verify_mobile_ui_contract.py` |
| Canonical QA tracker | CSV編集後に `python3 scripts/sync_canonical_story_tracker.py`、続けて `python3 scripts/verify_canonical_story_tracker.py`; `status_code=PASS` and `remaining_gate=none` only for fully closed rows |
| Android UI/source | `./gradlew assembleDebug` |
| Android logic/DB | `./gradlew testDebugUnitTest` |
| Android lint when broad UI changes | `./gradlew lintDebug` |
| iOS source/UI | `xcodebuild -project ios/URLSaveriOS.xcodeproj -scheme URLSaveriOS -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build` |
| Android real device | package `jp.miyamibu.urlalbum`, no data clear, screenshot/XML proof |
| iPhone real device | bundle `com.mibu.codebridge.ios`, Appium/WDA UI proof when possible |
| Render backend | watched branch/commit, `/health`, representative `/resolve` |
| Commit | staged file list, `git diff --cached --check` |

## Initial Priority Buckets
### P0
- Preserve current source stability and regression contract.
- Resolve DB schema/migration direction before adding media tables or text-card schema.
- Keep Android/iPhone home/card/tag/detail UI from regressing.
- Ensure save/share flows do not lose user data.

### P1
- Restore and harden media save end to end.
- Implement text cards.
- Complete multi-tag save and share-extension parity.
- Complete search/filter parity across main/archive.

### P2
- AI-assisted title/tag/date suggestions.
- Photo library save.
- Full backup/restore.
- Advanced provider auth UX for resolver operations.

## Commit Plan
1. Commit this specification by itself.
2. Leave existing source diffs untouched for the next audit.
3. Next audit classifies current code as `matches spec`, `needs change`, or `blocked`.
4. Implementation proceeds in small commits per feature lane.
