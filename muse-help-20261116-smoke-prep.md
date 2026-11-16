# 項目G 検証smoke 手順書（2026-11-16）

## この文書の位置づけ

- 対象: `muse-help-20261116-final-items.md` の項目G（エミュレータ／シミュレータでのsmoke確認）。
- 目的: 実装済み項目を、再現性のある手順で短時間に確認できるようにする。
- 本調査は**静的読み取りのみ**。ビルド・テスト・画面操作・Supabase起動はしていない。
- 手順は「前提条件／操作／期待結果／合格基準」の形で書く。
- 実機でしか確認できないものは第7節に分離する。
- **禁止**: 本番Supabaseへの接続・migration適用、ストア提出、ユーザー実機のデータ消去、`pm clear`、uninstall/reinstall、`connectedDebugAndroidTest`（承認なし）。

## 0. 結論サマリ

| ID | 対象 | 現状 | 実行可能性 |
|---|---|---|---|
| S1 | FULL_COPYのクリップボード反映（Android） | 実装済み | 実行可能。`cmd clipboard` が無いため、貼り付け＋UI階層で確認 |
| S2 | `rinbam.md` 共有フロー（Android） | 実装済み | 実行可能。Chooserのタイトルとファイル名を確認 |
| S3 | ローカルSupabase＋新RPCの招待状態（Android） | 実装済み | 実行可能。ローカルSupabaseとdebugビルドの設定が必要 |
| S4 | クイックメモ（Android保存後） | 実装済み | 実行可能。**共有テキスト付き**の単一新規URLが条件 |
| S5 | クイックメモ（iOS通知アクション相当） | 実装済み | 実行可能。Share Extensionからの保存が必要 |
| S6 | バックアップ往復（Android） | 項目A実装中 | 実装完了後に実行 |
| S7 | バックアップ往復（iOS） | 項目A実装中 | 実装完了後に実行 |
| S8 | ウィジェット（Android） | 未実装（項目E） | 実装後に手順を適用 |
| S9 | ウィジェット（iOS） | 未実装（項目E） | 実装後に手順を適用 |
| S10 | 多言語レイアウト（Android） | 未実装（項目F） | 実装後に実行 |
| S11 | 多言語レイアウト（iOS） | 未実装（項目F） | 実装後に実行 |
| S12 | 主要導線の回帰smoke | 既存 | 実行可能 |

**判定: S1〜S5は現時点で実行可能。** S6〜S11は項目A/E/Fの実装完了が前提。S12はいつでも実行できる。

## 1. 環境

### 1.1 確認済みの現状

| 項目 | 現状 |
|---|---|
| Androidエミュレータ | `emulator-5554`（API 36、`sdk_gphone64_arm64`）が起動中 |
| Androidアプリ | `jp.miyamibu.urlalbum` がインストール済み（`jp.miyamibu.urlalbum.test` も存在） |
| iOSシミュレータ | `TempURLSaverTest`（iOS 26.5）が起動中。`com.mibu.codebridge.ios` がインストール済み |
| Appium | `/opt/homebrew/bin/appium` が利用可能 |
| Supabase CLI | 2.116.0。`supabase/config.toml` のAPIポートは `55421` |
| ローカルSupabase | 起動状態は**未確認**（このセッションでは起動していない） |

### 1.2 使うツール

- Android: `adb`、`uiautomator`、必要ならAppium。
- iOS: `xcrun simctl`、Xcode、必要ならAppium/XCUITest。
- Supabase: `supabase` CLI、`supabase db query --local`。
- 画面確認: `adb exec-out screencap -p`、`xcrun simctl io booted screenshot`。

### 1.3 データ保護

- Androidエミュレータは使い捨て前提だが、**`pm clear` やuninstallは使わない**。既存データを消さずにテスト用URLを追加して確認する。
- ユーザーの実機では絶対にデータ消去系の操作をしない。
- テストURLは `https://example.com/rinbam-smoke-*` など、個人情報を含まないものを使う。
- ローカルSupabaseのDBはテスト用。本番プロジェクトには接続しない。

## 2. 共通セットアップ

### 2.1 ローカルSupabaseの起動と新RPCの適用

`scripts/verify_supabase_local.sh` は「開始→reset→lint→pgTAP→停止」を一括で行うため、対話的なsmokeには向かない。smokeでは以下を個別に実行し、Supabaseを起動したままにする。

```bash
cd /Users/mimac/Desktop/りんばむ

# 既に起動している場合はスキップ可
supabase start \
  --exclude edge-runtime,imgproxy,logflare,mailpit,postgres-meta,realtime,storage-api,studio,supavisor,vector

# 全migrationを再適用（新RPC 20261115120000 を含む）
supabase db reset --local --yes --no-seed
```

新RPCが入ったことの確認:

```bash
supabase db query --local \
  "select proname, prosecdef from pg_proc where proname = 'list_shared_tag_group_invites';"
```

期待: `list_shared_tag_group_invites` が1行、`prosecdef = true`。

任意の健全性確認（時間があるとき）:

```bash
supabase db lint --local --schema public,private --level error --fail-on error
supabase test db --local supabase/tests
```

注意:

- `supabase db reset` は**ローカルDBだけ**を消す。`--linked` や本番URLを付けない。
- `supabase start` の出力にはローカルのanon key等が含まれる。画面共有・ログ保存時に値を晒さない。
- `scripts/verify_supabase_local.sh` をsmoke中に実行すると、終了時にSupabaseが停止する。使わない。

### 2.2 Android debugビルドをローカルSupabaseに向ける

`app/src/debug/AndroidManifest.xml` には `android:usesCleartextTraffic="true"` があるため、debugビルドならHTTPでローカルSupabaseに接続できる。releaseビルドではcleartextが無効なので、**必ずdebugビルドを使う**。

```bash
cd /Users/mimac/Desktop/りんばむ

# ローカルのanon keyを画面に出さずに環境変数へ
export URLSAVER_SUPABASE_URL="http://10.0.2.2:55421"
export URLSAVER_SUPABASE_ANON_KEY="$(supabase status -o env | sed -n 's/^ANON_KEY=//p' | tr -d '"')"
export URLSAVER_SHARED_TAG_CLOUD_ENABLED=true

./gradlew installDebug
```

補足:

- `10.0.2.2` はAndroidエミュレータからホストMacを指すアドレス。`adb reverse tcp:55421 tcp:55421` を使う場合は `http://127.0.0.1:55421` でもよい。
- `ANON_KEY` の変数名はSupabase CLIのバージョンで異なる場合がある。`supabase status -o env` の出力名を確認し、値は表示しない。
- 既にインストール済みのアプリに上書きする（`installDebug` はデータを消さない）。`pm clear` は使わない。
- releaseビルドや本番Supabaseを指すビルドではS3を実施しない。

### 2.3 iOSシミュレータをローカルSupabaseに向ける

iOSは `Info.plist` の `SupabaseURL` / `SupabaseAnonKey` がビルド設定 `URLSAVER_SUPABASE_URL` / `URLSAVER_SUPABASE_ANON_KEY` を参照する。ローカル用の値は**コミットしない**。

```bash
cd /Users/mimac/Desktop/りんばむ

export LOCAL_SUPABASE_URL="http://127.0.0.1:55421"
export LOCAL_SUPABASE_ANON_KEY="$(supabase status -o env | sed -n 's/^ANON_KEY=//p' | tr -d '"')"

xcodebuild \
  -project ios/URLSaveriOS.xcodeproj \
  -scheme URLSaveriOS \
  -configuration Debug \
  -sdk iphonesimulator \
  -destination 'platform=iOS Simulator,id=1776472A-B1CE-454D-B73C-D64B01C7A165' \
  URLSAVER_SUPABASE_URL="$LOCAL_SUPABASE_URL" \
  URLSAVER_SUPABASE_ANON_KEY="$LOCAL_SUPABASE_ANON_KEY" \
  URLSAVER_SHARED_TAG_CLOUD_ENABLED=YES \
  build
```

- ビルド先は `DerivedData` 配下。`xcrun simctl install booted <URLSaveriOS.app>` でインストールする。
- 既存アプリのデータは `simctl install` では消えない。`simctl erase` は使わない。
- `URLSaverSecrets.local-only.xcconfig` は Supabase URL / ANON_KEY が空のローカル専用設定なので、ローカル接続には使えない。コマンドライン上書きを使う。
- `NSAllowsLocalNetworking=true` が `Info.plist` にあるため、`127.0.0.1` のHTTP接続は許可される。

### 2.4 テストデータの準備

S1〜S5用に、以下を用意する。

- 新規URL 3〜5件（`https://example.com/rinbam-smoke-1` など）。うち1件はメモ付き、1件はアーカイブ。
- 自作タグ1つ（例: `smoke`）。
- 共有タグクラウド用のテストアカウント（ローカルSupabase）。
- グループ1つ（S3用）。グループには共有タグを1つ以上紐づける。

ローカルSupabaseの認証:

- メール＋パスワードで新規登録する。ローカル環境では確認メール不要で登録できるのが通常だが、**確認メールが必要になった場合は未確認**。その場合はローカルSupabaseの管理APIで確認済みユーザーを作るか、`supabase/config.toml` のローカル設定で確認を無効にする（**コミットしない**）。
- 本番のアカウントは使わない。

## 3. smokeケース一覧

| ID | 前提 | 操作の要約 | 期待結果 | 合格基準 |
|---|---|---|---|---|
| S1 | Android debug、対象≤20件 | AI画面で「全文コピー」→「ChatGPTに送る」→手動入力に貼り付け | 成功メッセージ、プロンプト＋`---`＋`rinbam.md`本文 | 内容が一致し、共有タグ等が混入しない |
| S2 | Android debug | AI画面で「単一Markdown」→送る | Chooser「ChatGPT用Markdownを共有」 | Chooserが開き、`rinbam.md` が共有される |
| S3 | ローカルSupabase、ownerでサインイン | グループ作成→招待作成→「招待の状態」 | 有効/期限切れ等の一覧 | セクション表示、状態が正しい、token非表示 |
| S4 | Android debug | テキスト付きURLを共有→保存→クイックメモ | 「保存しました」＋メモ欄 | メモが保存され、詳細に反映 |
| S5 | iOSシミュレータ | Share Extensionで保存→バナー「メモを書く」 | 詳細のメモ編集が開く | メモが保存される |
| S6 | 項目A完了、Android | バックアップ→削除→復元 | 件数・内容が一致 | 追加/更新/スキップ/失敗が正しい |
| S7 | 項目A完了、iOS | 同上 | 同上 | 同上 |
| S8 | 項目E完了、Android | ウィジェット追加 | 最近のタイトル、空状態、タップ遷移 | クラッシュせず、データが更新される |
| S9 | 項目E完了、iOS | 同上 | 同上 | 同上 |
| S10 | 項目F完了、Android | 英語ロケールでP0画面 | 英語表示、文字切れなし | P0が英語、日付/件数がロケール追従 |
| S11 | 項目F完了、iOS | 同上 | 同上 | 同上 |
| S12 | 既存 | ホーム→詳細→共有→エクスポート | 主要導線が動作 | クラッシュ・データ消失なし |

## 4. 詳細手順（S1〜S5）

### S1. FULL_COPYのクリップボード反映（Android）

#### 前提

- Android debugビルドがインストール済み。
- 対象件数が**20件以下**で、推定文字数が**30,000字以下**。超える場合は「全文コピー」が無効になる。
- 対象に共有タグのURLや削除待ちURLが混ざっていないこと（混ざっても除外されるのが正）。

#### 操作

1. ホーム右上の「AI」ボタンをタップする。
2. 「AIを選ぶ」シートで「ChatGPT」を選ぶ。
3. 対象を「今日」または自作タグ `smoke` に絞る（20件以下にする）。
4. 書き出し形式で「全文コピー」を選ぶ。
5. 「ChatGPTに送る」をタップする。
6. 成功メッセージ `N件の全文をクリップボードにコピーしました` を確認する。共有シートが開かないこと。
7. ホームに戻り、「＋」で手動追加シートを開く。
8. URL入力欄を長押しして「貼り付け」を選ぶ。ADBで行う場合は、入力欄をタップしてから:
   ```bash
   adb -s emulator-5554 shell input keyevent 279
   ```
9. UI階層を取得する:
   ```bash
   adb -s emulator-5554 shell uiautomator dump /sdcard/rinbam-smoke.xml
   adb -s emulator-5554 shell cat /sdcard/rinbam-smoke.xml
   ```
   `text="..."` に貼り付けた内容が入る。長い場合は先頭・末尾・既知URLの有無で確認する。
10. 確認後は保存せずに閉じる（データを増やさない）。

#### 期待結果

- クリップボードの内容は次の順:
  1. プリセットプロンプト（例: `このあと貼り付ける rinbam.md（単一Markdown）を読み...`）
  2. `\n\n---\n\n`
  3. `rinbam.md` の本文（冒頭に `このファイル（\`rinbam.md\`）は...` のような説明）
- 対象URL・タイトル・メモの抜粋が含まれる。
- 共有タグのURL、削除待ちURL、共有中のURLが含まれない。
- 件数が20件以下。

#### 合格基準

- 成功メッセージが出る。
- 貼り付けた内容がプロンプト＋本文になっている。
- `---` セパレータが1つ以上ある。
- 既知のテストURLが含まれる。
- 共有タグ専用URLが含まれない。
- アプリがクラッシュしない。

#### 代替確認（Appium）

`adb shell cmd clipboard` はこのエミュレータで `No shell command implementation.` を返す（確認済み）。正確な全文が必要な場合はAppiumのクリップボード取得APIを使う。利用可能なAPI名はドライバのバージョンで異なるため、**未確認**。UI貼り付けで先頭・末尾・既知URLを確認する方法を主とする。

#### 失敗時の切り分け

- 「全文コピー」が選べない → 件数/文字数が上限超過。対象を絞る。
- 貼り付けが空 → クリップボード権限、入力欄のフォーカス、`keyevent 279` の順で確認。
- 共有シートが開く → 形式が「単一Markdown」または「ZIP」になっている。`FULL_COPY` はクリップボードのみ。

### S2. `rinbam.md` 共有フロー（Android）

#### 前提

- Android debugビルド。
- ChatGPTアプリがインストールされていない、または直接共有が失敗する環境。インストール済みの場合は直接ChatGPTが開くことがある。

#### 操作

1. S1と同じく、ホーム右上の「AI」→「ChatGPT」を開く。
2. 書き出し形式で「単一Markdown」を選ぶ。
3. 「ChatGPTに送る」をタップする。
4. Chooserが開いたら、タイトルが `ChatGPT用Markdownを共有` であることを確認する。
5. 可能なら「ファイルに保存」を選び、`rinbam.md` という名前で保存する。
6. 保存したファイルを確認する:
   ```bash
   adb -s emulator-5554 shell ls -l /sdcard/Download/rinbam.md
   ```
   端末によっては `/sdcard/Downloads/`。ファイル名は `rinbam.md`。
7. クリップボードにプロンプトが入っていることを確認する（S1の貼り付け手順を再利用）。

#### 期待結果

- Chooserが開く、またはChatGPTへ直接共有される。
- 共有ファイル名が `rinbam.md`、MIMEが `text/markdown`。
- クリップボードにはプロンプトのみ（本文全体ではない）。
- アプリがクラッシュしない。

#### 合格基準

- 共有フローが最後まで開く。
- ファイル名が `rinbam.md`。
- 共有シートのタイトルが `ChatGPT用Markdownを共有`（Chooser経由の場合）。

#### 失敗時の切り分け

- Chooserが出ない → ChatGPTがインストールされている可能性。直接共有の挙動を確認する。
- ファイル名が違う → `ExportRepository.SINGLE_MARKDOWN.archiveFileName` を確認。
- MIMEが違う → `mimeType = "text/markdown"` を確認。

### S3. ローカルSupabase＋新RPCの招待状態（Android）

#### 前提

- 2.1のローカルSupabaseが起動し、`20261115120000_list_shared_tag_group_invites.sql` が適用済み。
- 2.2のdebugビルドがローカルSupabaseを向いている。
- グループのオーナーでサインイン済み。
- グループに共有タグが1つ以上ある。

#### 操作

1. アプリでプロフィール／共有タグクラウドを開き、ローカルアカウントでサインインする。
2. グループを作成する（例: `smoke-group`）。
3. グループに共有タグを追加する。
4. グループ詳細を開き、「編集者招待」または「閲覧者招待」をタップして招待を作成する。
5. 「招待の状態」タブ／セクションを開く。
6. 一覧に以下が表示されることを確認する:
   - 役割（編集者招待／閲覧者招待）
   - 状態（有効／参加済み／期限切れ／取消済み／不明）
   - 作成日時・有効期限
7. 任意: ローカルDBで期限を過去にして、再読み込み後に「期限切れ」になることを確認する:
   ```bash
   supabase db query --local \
     "update public.shared_tag_group_invites set expires_at = now() - interval '1 day' where group_id = '<group_id>';"
   ```
   `<group_id>` はUIまたはDBから取得する。**ローカルDB限定**。
8. 任意: 別アカウントで招待を承諾し、「参加済み」になることを確認する。
9. 任意: 非オーナーでグループ詳細を開き、招待状態が表示されない／エラーになることを確認する。

#### 期待結果

- 「招待の状態」セクションが表示される。
- 発行済み招待ごとに状態と有効期限が出る。
- token / token_hash は画面に出ない。
- 非オーナーには管理UIが出ない、またはRPCエラーが穏当に表示される。

#### 合格基準

- セクションが表示され、少なくとも「有効」の1件が確認できる。
- 期限切れにした招待が「期限切れ」と表示される。
- クラッシュしない。
- 画面に招待tokenが表示されない。

#### 失敗時の切り分け

- セクションが出ない → RPC未適用、Supabase URL/anon key、サインイン状態、owner roleを確認。
- `招待の状態は現在表示できません。` → RPCの例外（auth_required / owner-only / group not found）。`adb logcat` とSupabaseログを確認。
- 401/403 → anon key、JWT、RLS、`private.require_group_role` を確認。

### S4. クイックメモ導線（Android保存後）

#### 前提

- Android debugビルド。
- **単一の新規URL**で、**共有テキストが空でない**こと。これが最重要。
- 共有テキストにURLが含まれていること。

#### 操作

1. ADBで共有Intentを送る。URLは未保存のものにする:
   ```bash
   adb -s emulator-5554 shell am start \
     -a android.intent.action.SEND \
     -t text/plain \
     --es android.intent.extra.TEXT "https://example.com/rinbam-smoke-quickmemo-20261116 これは共有テキストの確認用メモです" \
     -n jp.miyamibu.urlalbum/jp.mimac.urlsaver.ShareReceiverActivity
   ```
2. 保存結果画面で `保存しました` を確認する。
3. メモ欄（`メモ（任意）`）が表示され、共有テキストが初期値になっていることを確認する。
4. メモを1行編集し、「メモを保存」をタップする。
5. `メモを保存しました` を確認し、「完了」をタップする。
6. ホームから該当URLの詳細を開き、メモが反映されていることを確認する。

#### 期待結果

- 単一・新規・テキスト付きのときだけメモ欄が出る。
- メモ保存後に `メモを保存しました` が出る。
- 詳細にメモが表示される。

#### 合格基準

- メモ欄が表示され、保存できる。
- 詳細でメモが確認できる。
- アプリがクラッシュしない。

#### 陰性条件（導線が出ないこと）

- URLだけ（テキストなし）を共有 → メモ欄が出ない。
- 既存URL（重複）を共有 → メモ欄が出ない。
- 複数URLを共有 → メモ欄が出ない。
- 保存失敗 → メモ欄が出ない、または保存ボタンが無効。

#### 失敗時の切り分け

- メモ欄が出ない → 共有テキストが空でないか、単一URLか、新規保存（CREATED）かを確認。
- 保存できない → 2000文字上限、DB、`saveMemo` の結果を確認。

### S5. クイックメモ導線（iOS通知アクション相当）

#### 前提

- iOSシミュレータにdebugビルドがインストール済み。
- Share Extensionが有効。
- 共有元アプリ（Safari等）からURL＋テキストを共有できる。

#### 操作

1. Safariでテストページ（例: `https://example.com/rinbam-smoke-ios-20261116`）を開く。
2. 共有ボタン → 「りんばむ」→ 保存する。Share Extensionが保存後に本体アプリへ遷移する。
3. 本体アプリで `保存しました` のバナーと `メモを書く` アクションを確認する。
4. `メモを書く` をタップする。
5. 詳細画面が開き、メモ編集がフォーカスされた状態になることを確認する。
6. メモを入力して保存する。
7. 詳細にメモが反映されることを確認する。

#### 期待結果

- 保存直後に `保存しました` バナーが出る。
- `メモを書く` で該当エントリの詳細＋メモ編集が開く。
- メモが保存される。

#### 合格基準

- バナーが出る。
- アクションで詳細のメモ編集が開く。
- メモが保存される。
- クラッシュしない。

#### 陰性条件

- 重複URL（active/archived）では `メモを書く` ではなく `見る` が出る。
- 複数URLの一括処理では、単一エントリ向けの `メモを書く` は出ない。
- 保存失敗時はメモ導線が出ない。
- **URLだけの共有でも、新規保存（`.created`）なら `メモを書く` は出る**（Androidのクイックメモ条件とは異なる）。これを不合格としない。

#### 失敗時の切り分け

- バナーが出ない → Share Extensionの保存結果、`AppNotification` のenqueue、通知権限（システム通知ではなくアプリ内バナーか）を確認。
- メモ編集が開かない → `pendingMemoEditorEntryID` と `DetailView` の `.onAppear` を確認。

## 5. 新規項目のsmoke（S6〜S11）

### S6. バックアップ往復（Android、項目A完了後）

#### 前提

- 項目AのAndroid実装が完了し、debugビルドが入っている。
- テスト用URL・タグ・メモ・アーカイブ済みエントリを用意する。

#### 操作

1. エクスポート画面 → 「バックアップと復元」→「バックアップを作成」。
2. 保存先を選び、`rinbam-backup-<yyyyMMdd-HHmmss>.zip` を保存する。
3. ファイルの存在とZIP構造を確認する（中身の個人データは表示しない）:
   ```bash
   adb -s emulator-5554 shell ls -l /sdcard/Download/rinbam-backup-*.zip
   adb -s emulator-5554 pull /sdcard/Download/<actual-file-name>.zip "$TMPDIR/"
   unzip -l "$TMPDIR/<actual-file-name>.zip"
   ```
   期待: `backup.json` が1件。`<actual-file-name>` は直前の `ls` で確認した実ファイル名に置き換える（ワイルドカードを `pull` に渡さない）。
4. テスト用URLを1件削除する、またはタイトル/メモを変更する。
5. 「バックアップを復元」→保存したZIPを選ぶ。
6. 復元結果 `復元しました：追加N件・更新N件・スキップN件・失敗N件` を確認する。
7. 一覧・詳細で件数、タイトル、メモ、タグ、アーカイブ状態を確認する。
8. 競合テスト: バックアップ後にタイトル/メモを変更し、復元する。既存のユーザー編集が優先され、スキップ件数が増えることを確認する。
9. 不正ファイルテスト: テキストファイルや無関係なZIPを選び、`このファイルはりんばむのバックアップ形式ではありません。` を確認する。

#### 合格基準

- バックアップ作成前に個人データ警告が表示される。
- 復元後の件数・内容がバックアップと一致する。
- 競合時に既存のユーザー編集が黙って上書きされない。
- 不正ファイルが拒否される。
- クラッシュしない。

### S7. バックアップ往復（iOS、項目A完了後）

- S6と同じ流れをiOSシミュレータで実施する。
- バックアップは「ファイルに保存」でFilesアプリへ保存する。
- 復元はファイルピッカーから選ぶ。
- iOSのバックアップUIが未実装の場合は「未実装」と記録し、S6のAndroid結果を流用しない。

### S8. ウィジェット（Android、項目E完了後）

#### 操作

1. ホーム画面の空き領域を長押し → 「ウィジェット」→「りんばむ」。
2. ウィジェットを追加する。
3. 最近保存した数件のタイトルが表示されることを確認する。
4. タイトルをタップし、該当エントリの詳細（またはアプリ）が開くことを確認する。
5. URLを新規保存し、ウィジェットが更新されることを確認する（更新間隔は実装依存）。
6. 全URLをアーカイブ／削除して空状態を確認する（**テスト用データのみ**）。

#### 合格基準

- ウィジェットが追加できる。
- 最近順・件数制限が意図どおり。
- 空状態が表示される。
- タップで詳細またはアプリが開く。
- クラッシュしない。

### S9. ウィジェット（iOS、項目E完了後）

- ホーム画面長押し → 「＋」→「りんばむ」→ウィジェット追加。
- S8と同じ観点で確認する。
- WidgetKitのタイムライン更新は即時ではないため、更新確認は数分待つか、アプリ再起動後の表示で確認する。

### S10. 多言語レイアウト（Android、項目F完了後）

#### 操作

1. エミュレータの設定 → System → Languages & input → Languages → English (United States) を先頭にする。
2. アプリを再起動する（`adb shell am force-stop jp.miyamibu.urlalbum` → ランチャーから起動）。
3. 以下の画面を順に確認する:
   - ホーム（空状態、検索、並び替え、下部バー5項目）
   - 詳細（タイトル、メモ、タグ、削除確認）
   - エクスポート（形式3択、バックアップ2ボタン、AI画面）
   - プロフィール（表示設定、アカウント・共有、サポート）
   - グループ詳細（役割、招待の状態、危険な操作）
4. 各画面で文字切れ・重なり・ボタン幅不足がないか確認する。
5. 日付が英語形式（例: `Nov 16, 2026`）で表示されることを確認する。
6. 件数が `1 item` / `2 items` のように単複一致することを確認する。
7. スクリーンショットを保存する:
   ```bash
   adb -s emulator-5554 exec-out screencap -p > artifacts/ui-review/2026-11-16/android-en-home.png
   ```

#### 合格基準

- P0画面の主要文言が英語。
- P1/P2の未対応文言が残る場合は、事前に合意した範囲として箇所を記録する（不合格にしない）。
- 文字切れ・重なりがない。
- 日付・件数がロケールに従う。
- 対象外（書き出しファイル内容、デバッグUI等）以外のP0文言に日本語が残らない。

### S11. 多言語レイアウト（iOS、項目F完了後）

#### 操作

1. シミュレータの言語を英語に変更する:
   ```bash
   xcrun simctl spawn booted defaults write -g AppleLanguages -array en
   ```
2. アプリを終了して再起動する。
3. S10と同じ画面を確認する。
4. スクリーンショットを保存する:
   ```bash
   xcrun simctl io booted screenshot artifacts/ui-review/2026-11-16/ios-en-home.png
   ```
5. 日本語に戻す:
   ```bash
   xcrun simctl spawn booted defaults write -g AppleLanguages -array ja
   ```

#### 合格基準

- S10と同じ。
- P1/P2の未対応文言は、事前に合意した範囲として箇所を記録する。
- 下部バーの5項目、グループ詳細の役割ラベル、招待状態の表が崩れない。

## 6. 回帰smoke（S12）

項目A〜Fの変更後、最低限以下を確認する。

1. 共有シートから単一URLを保存 → 一覧に表示。
2. 複数URLを共有 → 集計結果が表示。
3. 手動追加 → 保存 → 詳細。
4. 詳細でタイトル編集 → 保存 → 一覧に反映。
5. 詳細でメモ編集 → 保存 → 再起動後も保持。
6. 右スワイプでアーカイブ → アーカイブ画面に表示。
7. 左スワイプで削除 → 5秒以内にUndo → 復元。
8. タグ作成 → URLに付与 → タグ詳細で表示。
9. 通常エクスポート（ZIP / JSON）→ ファイルが生成される。
10. AI共有（ZIP / 単一Markdown / 全文コピー）→ 各形式が動作。
11. 設定の表示切替（一覧/2列、画像表示、タイトル表示）→ 再起動後も保持。
12. 共有タグのグループ作成 → 招待 → 招待状態。

合格基準: クラッシュ、データ消失、既存機能の退行がない。失敗時は再現手順とログを記録する。

## 7. 実機でしか確認できない項目（実機のみ残）

| 項目 | 理由 | 代替確認 |
|---|---|---|
| 写真ライブラリへの保存権限の実挙動（項目B） | シミュレータのフォトライブラリと実機の権限ダイアログ・限定アクセスは完全には一致しない | シミュレータで許可/拒否/限定アクセスを確認し、実機は「未確認」と明記 |
| 実際の共有先アプリ（LINE、X、ChatGPT等） | エミュレータ/シミュレータに実アプリが無い | Chooserが開くことまで確認。実アプリへの受け渡しは実機のみ |
| システム通知の表示・通知アクション | iOSの通知権限、Androidの通知チャンネルは実機差が大きい | アプリ内バナー/アクションを確認。システム通知は実機のみ |
| ホーム画面ウィジェットの実レイアウト | シミュレータと実機でサイズ・余白が異なる | シミュレータで追加・タップ・空状態を確認 |
| App Links / Universal Links | 実機のインストール元・Associated Domainsに依存 | ローカルではURLスキーム/Chooserまで |
| ストア提出・署名・2FA・本番Supabase | オーナーアカウント操作 | 項目Hの手順書を参照 |
| 大規模データ（数千件）での性能 | エミュレータの性能と実機が異なる | 数百件で傾向を確認し、実機は未確認 |
| Dynamic Type / 文字サイズ最大 | 実機の設定とシミュレータで差が出る | シミュレータで最大サイズを確認 |

## 8. 証拠の残し方

- 保存先が無い場合は先に `mkdir -p artifacts/ui-review/2026-11-16` を実行する。
- スクリーンショット: `artifacts/ui-review/2026-11-16/` 配下。
- Androidログ:
  ```bash
  adb -s emulator-5554 logcat -d | rg 'jp.miyamibu.urlalbum|AndroidRuntime' > artifacts/ui-review/2026-11-16/android-logcat.txt
  ```
- iOSログ:
  ```bash
  xcrun simctl spawn booted log show --last 10m --predicate 'process == "URLSaveriOS"' > artifacts/ui-review/2026-11-16/ios-log.txt
  ```
- Supabaseログ: `supabase status` と `supabase db query --local` の結果。**anon keyやtokenは保存しない**。
- 証拠にはテストURLのみを使い、実在の個人URL・メール・招待tokenを含めない。
- 失敗時は「再現手順／期待／実際／ログ／スクリーンショット」をセットで残す。

## 9. 未確認・オーナー判断事項

### 未確認

- ローカルSupabaseが現在起動しているか（`supabase status` 未実行）。
- ローカルSupabaseのメール確認設定（確認メールが必要か）。
- `supabase status -o env` のanon key変数名（CLIバージョン依存）。
- iOSのコマンドラインBuild Settings上書きが、現在のXcodeプロジェクトで期待どおり効くか。
- Appiumのクリップボード取得APIの正確な名前と対応状況。
- Androidエミュレータの言語切替が `adb` だけで完結するか（設定アプリ操作が確実）。
- 項目A/E/Fの実装完了時期と最終UI。
- iOSのバックアップUIが項目Aで実装されるか（Android側の `BackupArchiveBuilder` はあるが、iOSのExportSheetにバックアップUIが見当たらない）。

### オーナー判断事項

1. smoke用のローカルSupabaseアカウントを新規作成してよいか（テスト用メールアドレス）。あわせて、テスト用ローカルDBを `supabase db reset` で作り直してよいか（ローカル限定・本番不可）。
2. エミュレータ/シミュレータの言語を一時的に英語へ変更してよいか（元に戻す手順は記載済み）。
3. テスト用に既存データを変更してよいか（削除・アーカイブを含む）。**実機では不可**。エミュレータでも既存データを触る場合は事前承認。
4. スクリーンショットを `artifacts/ui-review/2026-11-16/` に保存してよいか。
5. iOSのShare Extensionテストで、実アカウントを使うかローカルアカウントを使うか。
6. ウィジェットの更新頻度・表示件数の最終仕様（項目Eの実装後）。

## 10. 実装セッションへの申し送り

- S1〜S5は**今すぐ**実行できる。まずこれを通し、既存機能の退行がないことを確認する。
- S3はローカルSupabaseの起動とdebugビルドの向き先が肝。`scripts/verify_supabase_local.sh` は終了時にSupabaseを止めるため、smoke中は使わない。
- S4は「テキスト付き・単一・新規」が条件。URLだけ共有してもメモ欄は出ない。テストIntentの`--es`に必ずテキストを入れる。
- S1は `adb shell cmd clipboard` が使えない。貼り付け＋`uiautomator dump` を主手段にする。正確な全文が必要ならAppium。
- S6〜S11は項目A/E/Fの完了後に実行する。未実装のまま「合格」と書かない。
- 実機のみ残は第7節のとおり。シミュレータの結果を実機の証明として扱わない。
- smokeで見つけた不具合は、項目A〜Fのどの変更に起因するかを切り分け、修正後にS12を再実行する。
- 本番Supabase・ストア・署名には触れない。項目Hの領分。
