# 版上げフォローアップ指示（2026-11-16）

## 概要
りんばむの最終残項目 A〜H とリリースマニフェスト更新（commit 27e29a83、main へ push 済み）に続くフォローアップ作業です。今回はアプリの版上げだけを行います。他の変更は加えないでください。

## 目的と背景
Play への再提出には、提出済みと重複しない新しい versionCode / ビルド番号が必要です。現行は Android versionCode 43 / iOS ビルド 42 で、このままでは再提出できません。オーナーが 2026-11-16 に版上げの実施を決定し、きなこ側へ委任しました。スクリーンショット差し替え・署名済み AAB の作成・ストア提出はオーナー自身の作業であり、今回の範囲には含みません。意図は「再提出に必要な番号だけを正しく上げ、文書と検証を通したうえで main に反映する」ことです。

## 具体的な作業
1. Android: `app/build.gradle.kts` の versionCode を 43 → 44 に変更する。versionName は "1.0.27" のまま据え置く（変更しない）。
2. iOS: ビルド番号を 42 → 43 に変更する。まず権威のある定義場所を確認すること（候補: `ios/URLSaveriOS/Info.plist`、`ios/URLSaverShareExtension/Info.plist`、`ios/URLSaveriOS.xcodeproj/project.pbxproj` の CURRENT_PROJECT_VERSION）。アプリ本体と Share Extension の両方が 1.0.27 / ビルド 43 で一致するようにする。片方だけ変えて食い違いを残さないこと。
3. リリース文書の版番号参照を新しい値に揃える：`docs/release/release-manifest.json`（android.versionCode → 44、ios.build → 43）と、manifest の currentDocumentation に挙がっている5文書（repo-go-evidence.md、final-submission-checklist.md、android-internal-testing-checklist.md、store-listing-draft.md、privacy-data-safety-draft.md）内の版番号スナップショットを現行値へ更新する。そのうえで `python3 scripts/verify_release_manifest.py` を実行し、OK が出ることを確認する。
4. 最終ゲート：Android テスト（JDK 21 で実行）と iOS テストを実行し、両方とも 0 失敗であること。直近の合格実績は Android 656件 / iOS 363件（3 skipped）。今回の変更は版番号のみのため件数は変わらない想定だが、0 失敗が必須条件。
5. 変更をコミットして main へ push する（オーナー承認済みの通常手順。force push は禁止）。

## 範囲外（やらないこと）
- スクリーンショットの差し替え、署名済み AAB の作成、ストアへの提出、TestFlight
- 本番 Supabase への追加適用
- versionName / iOS shortVersion の変更（1.0.27 据え置き）
- 秘密情報の値を出力・報告書に含めること
- 範囲外の判断が必要になったら、作業を止めて報告すること

## 報告
完了したら、このセッションで次を報告してください：変更したファイル一覧、verify スクリプトの出力、Android / iOS テストの件数と失敗数、コミットハッシュ、push の結果。
