# りんばむ 項目2バックエンド実装報告書 — 2026-11-15

## ステータス: 本番適用済み（2026-11-16、オーナー承認済み）

提示実装「項目2: グループ招待の状態の見える化」のバックエンドRPC・検証SQL・Android/iOSクライアント表示を実装し、オーナーの明示的承認（2026-11-16）を受けて本番Supabaseへマイグレーション `20261115120000` を適用した。適用手順と証跡は下記「本番適用」参照。

---

## 1. 調査結果

### 1.1 既存RPCとテーブル
- `shared_tag_group_invites` の列: `token_hash`(PK) / `group_id` / `role` / `created_by` / `created_at` / `expires_at` / `claimed_by` / `claimed_at` / `revoked_at`（`20260616090000_shared_tag_groups.sql`）。**id列は存在しない**。
- 既存の招待系RPC:
  - 作成: `public.create_shared_tag_group_invite`（オーナー限定は `20260731090000` の `private.require_group_role(p_group_id, caller, array['owner'])` で担保）
  - 受理: `public.accept_shared_tag_group_invite` / `public.accept_shared_invite`
  - プレビュー: `public.preview_shared_tag_group_invite`（anonに開放）
  - **取消RPCは存在しない**（`revoked_at` はグループ削除時の一括取消でのみセットされる）
- 慣例: `security definer` + `set search_path = public, private, pg_temp`、`auth.uid()` NULLチェック → `private.require_unrestricted_app_user(caller)` → `private.require_group_role(...)`、末尾に `revoke all ... from public, anon` + `grant execute ... to authenticated`（`20260731090000` の流儀）。
- RLS `shared_tag_group_invites_select_creator`（作成者本人のみSELECT可）も同じ方向性。

### 1.2 誰に見せるか（判断と根拠）
**グループオーナーのみ**。理由:
- 招待の発行者はオーナーだけ（既存作成RPCがowner-only）であり、「招待した相手が入れたか/リンクが生きているか」を知りたいのは発行者である。
- 読み取りは既存の作成・管理系と同じ `private.require_group_role(..., array['owner'])` を使うのが「判断が割れる場合は既存パターンに最も近い方を採る」というブリーフ指示に合致する。
- RLSも作成者本人（＝通常オーナー）のみSELECTを許可しており、これ以上広げる根拠がない。

### 1.3 本番適用手順
- 環境: Supabase CLI v2.116.0、本番プロジェクト `xocumgxbylmpoobfqows` とlink済み（`supabase migration list` で20261013090000まで69本完全一致を確認）。
- `docs/release/store-backend-production-runbook.md` は本番操作を**明示的オーナー承認要件**としており、2026-10-14の先行事例（`docs/release/production-sharing-auth-2026-10-14.md`）は `supabase db push --linked` での適用手順を取っている。
- ブリーフの指示（手順が確立されていても本件はオーナー実施）に従い、今回は**適用を行わずオーナー手順のみを報告書に記載**した。

## 2. RPC設計と根拠

**RPC名**: `public.list_shared_tag_group_invites(p_group_id uuid)` → jsonb配列（新規グループは空配列）。

**返却項目**: `group_id` / `role` / `created_at` / `expires_at` / `revoked_at` / `claimed_at` / 派生 `status`。

**トークン非返却（最重要制約）**: `token` / `token_hash` / `invite_token` キーは応答に一切含めない。検証SQLで明示的に非含有を検証している。

status派生（優先順位。claim済みは期限切れより優先——元の課題が「相手が入れたか」であり、参加済みは最重要情報のため）:
1. `revoked_at` 非NULL → `revoked`
2. `claimed_at` 非NULL → `used`
3. `expires_at <= now()` → `expired`
4. それ以外 → `valid`

**招待IDを返さない判断**: このテーブルの唯一の一意キーは `token_hash`（秘密情報）で、id列の追加はスキーマ変更になるため返さない。行識別は `created_at` の降順順序で行い、UIでは「N件目 + 種別」で表示する。同一ミリ秒の作成は実運用上発生しない（手動発行）ため識別として十分。

**認可**: `auth.uid()` チェック → `require_unrestricted_app_user` → `require_group_role(..., array['owner'])`。削除済みグループも同チェックで拒否される。**restricted（suspended/banned）はロールチェックの前に fail closed**（既存ミューテーションRPCと同じ振る舞いを検証SQLで確認）。

**権限**: `revoke all ... from public, anon` + `grant execute ... to authenticated`（`20260731090000` の慣例どおり）。

## 3. 追加ファイル

| 種別 | パス |
|---|---|
| マイグレーション（新規） | `supabase/migrations/20261115120000_list_shared_tag_group_invites.sql` |
| 検証SQL（新規） | `supabase/tests/shared_tag_group_invite_status_validation.sql` |

既存マイグレーションは**一切編集していない**。

### 検証SQLのカバー範囲（pgTAP）
- オーナーは json 配列を取得可、対象グループの行のみ返る
- 空グループは `[]`（nullではなく）
- editor / viewer / outsider / 別グループのオーナー → `forbidden`
- suspended / banned → `account_restricted`
- 匿名（jwt空文字）→ `auth_required`
- 削除済みグループのオーナー → `forbidden`
- status派生: revoked / used / expired / valid の4バケットを正しく導出
- **応答の全行に `token` / `token_hash` / `invite_token` キーが存在しないこと**

## 4. 本番適用（実施済み・2026-11-16）

オーナー（みぶ）の明示的承認のもと、前版の§4に記載した手順をそのまま実施した。

### 4.1 実施手順と証跡
1. **事前確認（`supabase migration list`）**: `20261115120000` が local のみ（`remote` 空）、直前の `20261013090000` まで69本が本番と完全一致であることを確認。
2. **dry-run（`supabase db push --linked --dry-run`）**: 差分は `20261115120000_list_shared_tag_group_invites.sql` の**1本だけ**であることを確認。
   - `Would push these migrations: • 20261115120000_list_shared_tag_group_invites.sql`
3. **本番適用（`supabase db push --linked --yes`）**: 適用に成功。
   - `Applying migration 20261115120000_list_shared_tag_group_invites.sql...` → `Finished supabase db push.`
4. **事後確認（`supabase migration list`）**: `20261115120000` が remote に反映（`"local":"20261115120000","remote":"20261115120000"`）、未適用マイグレーションは0本。
5. **本番DBでの定義確認（`supabase db query --linked`）**:
   - `public.list_shared_tag_group_invites` が存在、`security_definer = true`
   - EXECUTE権限は **`authenticated` と `postgres`（関数オーナー）のみ** に付与。`anon` / `public` への付与はなし（マイグレーションの `revoke all ... from public, anon` + `grant execute ... to authenticated` 設計どおり）。

### 4.2 適用後のクライアント挙動
クライアントはグループ詳細オープン時にRPCを呼ぶ設計のため、**追加のコード変更なしで**招待状態セクションが表示される（オーナー・取得成功時）。適用前の404→静かな非表示のフォールバックは、サーバー側の一時的な障害時の予備挙動としてそのまま残る。

### 4.3 実機確認（推奨事項）
クライアントの表示は単体テスト・ソース契約テストで担保しているが、実機での表示確認は本適用後に行うことが望ましい。表示されない場合は同セクションが404以外のエラーで隠れている可能性があるため、同期状態とネットワークを確認すること。

## 5. クライアント実装（両OS）

### Android
- `SharedTagSyncContracts.kt`: `RemoteSharedTagGroupInviteStatus` DTOを追加。
- `SharedTagSyncRemoteDataSource.kt`: インターフェースに `listGroupInvites`（デフォルト実機装付き=空リスト、request-unawareサーバー向け）+ Supabase実装（`/rest/v1/rpc/list_shared_tag_group_invites`）。
- `TagRepository.kt` / `DefaultTagRepository.kt`: `listGroupInvites(groupId)` を追加（`withAccountOperation` fence内、owner向け）。エラー分類: `forbidden`→OwnerOnly / `auth_required`→AuthRequired / **`404`→Unavailable（本番未適用＝静かに隠す）** / その他→Failure。**新規テーブル・新規依存なし**（Roomスキーマ変更なし）。
- `TagModels.kt`: `SharedTagGroupInviteStatusKind`（VALID/USED/EXPIRED/REVOKED/UNKNOWN）/ `SharedTagGroupInviteRecord` / `SharedTagGroupInviteListingResult` を追加。
- `TagListViewModel.kt`: `listGroupInvites` を公開。
- `UrlSaverRoot.kt`: グループ詳細の `GroupManagePanel` に「招待の状態」ボタン＋ `GroupInviteStatusContent`（状態=有効/参加済み/期限切れ/取消済み／作成・有効期限表示）を追加。グループ詳細オープン時に `LaunchedEffect` で自動取得、招待作成後にも再取得。**RPC失敗・未サインイン・非オーナーはいずれもセクション非表示**（同期・他管理機能に影響しない）。
- テスト: `TagRepositoryTest.kt` に3件追加（ステータスマッピング、404/forbidden/auth_requiredの分類、未サインイン/未知のグループIDでRPCを呼ばない）。文言は項目3の用語（閲覧者招待/編集者招待）に統一。

### iOS
- `SharedTagCloudModels.swift`: `SharedTagGroupInviteStatusKind` / `SharedTagGroupInviteStatusRecord` / `SharedTagGroupInviteListingResult` を追加。
- `SharedTagCloud.swift`: RPCクライアント `listGroupInvites(session:remoteGroupID:)` + DTO `RemoteSharedTagGroupInviteStatus`（トークン系フィールドなし）+ サービス `listGroupInvites(remoteGroupID:)`（`accountOperationGate` fence内、クライアント側ownerチェック、404→`.unavailable`）。
- `URLSaverAppModel.swift`: `refreshGroupInviteStatuses(remoteGroupID:)`、`@Published groupInviteStatuses` / `isGroupInviteStatusVisible`。成功時は招待0件でもセクション表示（「まだ招待がありません」を保証するため）。
- `RootView.swift`: 管理パネルに「招待の状態」ボタン（ownerのみ・RPC成功時のみ表示）＋ `groupInviteStatus(group:)` ビュー。グループ詳細オープン時に `.task(id:)` で自動取得。
- テスト: `ServiceFilterTests.swift` にソース契約テスト1件追加（RPC呼び出し・DTOにtoken系フィールド非含有・404→unavailable・AppModel/RootView配線）。

## 6. 検証結果

| 検証 | 結果 |
|---|---|
| ローカルSupabase（`URLSAVER_ALLOW_LOCAL_SUPABASE_RESET=true scripts/verify_supabase_local.sh`） | **OK** — migration適用・db lint（public/private）・pgTAP 22ファイル130テスト全合格（新規検証SQL含む） |
| Android `assembleDebug` / `lintDebug` | **BUILD SUCCESSFUL**（JDK 21） |
| Android `testDebugUnitTest` | **586件・0失敗**（合格ライン583件超。新規3テスト含む。着手前から+3） |
| iOS `xcodebuild ... test` | **288件実行・0失敗・3skip**（合格ライン287件超。新規1ソース契約テスト含む。skipは既存の実機依存） |
| UI契約 `python3 scripts/verify_mobile_ui_contract.py` | **Passed**（着手前・完了後の両方で実施） |
| 本番適用 dry-run（`supabase db push --linked --dry-run`） | **差分1本のみ**（`20261115120000_list_shared_tag_group_invites.sql`） |
| 本番適用（`supabase db push --linked --yes`） | **適用成功**（2026-11-16） |
| 適用後 `supabase migration list` | `20261115120000` が remote に反映、未適用0本 |
| 本番DB定義確認（`supabase db query --linked`） | `list_shared_tag_group_invites` 存在・`security_definer = true`・EXECUTEは `authenticated`/`postgres` のみ（`anon`/`public` なし） |

## 7. できなかったことと理由

1. **取消（revoke）UIの新設**: ブリーフ範囲外（「取消済み状態の表示のみ」）。取消RPC自体が存在しないため、実装する場合は別途RPC設計が必要。
2. **実機での表示確認**: 未実施。ローカルpgTAP・単体テスト・ソース契約テスト・UI契約チェックで代替検証。本番適用済みのため、実機でグループ詳細を開けば招待状態セクションが表示されるはず（§4.3参照）。
