# Android ユニットテスト環境エラー診断レポート

- 日付: 2026-11-15
- 対象: `/Users/mimac/Desktop/りんばむ`
- 診断種別: 読み取り専用（プロジェクトのソース・SDK・設定は変更していない。本レポートの新規作成と、検証のためのテスト実行のみ）
- 結論: **Android SDK の不足ではなく、Gradle/テスト実行 JVM が Java 17 であることによる Robolectric の SDK 36 非対応**。JDK 21 を選択すれば環境起因の失敗はすべて解消する（JDK 21 で 568 件中 567 件成功、残り 1 件は並行作業中の未コミット差分に起因する別問題）。

---

## 0. TL;DR

| 項目 | 結果 |
|---|---|
| 最初に落ちる箇所 | `org.robolectric.plugins.DefaultSdkProvider$DefaultSdk.verifySupportedSdk(DefaultSdkProvider.java:170)` |
| 例外 | `java.lang.UnsupportedOperationException: Failed to create a Robolectric sandbox: Android SDK 36 requires Java 21 (have Java 17)` |
| 直接原因 | Gradle テスト Worker が Java 17.0.18 で動いており、Robolectric 4.16 の **Android SDK 36 サンドボックスは Java 21 以上を要求**する |
| Android SDK の状態 | 正常。`sdk.dir` 有効、Platform 36 / Build-Tools 36 あり。**SDK の再インストールや `local.properties` の修正は不要** |
| 修正 | Gradle を JDK 21 で実行する（`JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home`）。JDK 21.0.12 は既にインストール済み |
| 影響範囲 | ベースラインでは 23 クラス・**243 件のテストが実行されていなかった**（レポート上は 348 件中 23 件失敗に見えていた） |
| 修正後の実測 | JDK 21 で **568 件実行 / 567 成功 / 1 失敗**。失敗 1 件は環境ではなく、他セッションの未コミット変更 `ExportScreen.kt:1227` によるもの |

---

## 1. 症状と最初に落ちる箇所

### 1.1 実行コマンド（ベースライン）

```bash
cd "/Users/mimac/Desktop/りんばむ"
./gradlew testDebugUnitTest --stacktrace --no-daemon --console=plain
```

結果: `BUILD FAILED in 16s`、`348 tests completed, 23 failed`。

出力の先頭は次のとおり（23 クラスすべてが同じ例外で `classMethod FAILED`）:

```text
> Task :app:testDebugUnitTest

ShareReceiverActivityEntrypointTest > classMethod FAILED
    java.lang.UnsupportedOperationException at DefaultSdkProvider.java:170

AiTransparencyRepositoryTest > classMethod FAILED
    java.lang.UnsupportedOperationException at DefaultSdkProvider.java:170

ChatGptPersonalLinkSyncRepositoryTest > classMethod FAILED
    java.lang.UnsupportedOperationException at DefaultSdkProvider.java:170
...
348 tests completed, 23 failed
```

`classMethod` は JUnit のテストメソッド実行ではなく、**テストクラスの初期化（Robolectric の Sandbox 生成）時点**で失敗したことを示す。したがって `@Before` やテスト本体は一度も実行されていない。

### 1.2 スタックトレース全文（代表例: `AiTransparencyRepositoryTest`）

```text
java.lang.UnsupportedOperationException: Failed to create a Robolectric sandbox: Android SDK 36 requires Java 21 (have Java 17)
	at org.robolectric.plugins.DefaultSdkProvider$DefaultSdk.verifySupportedSdk(DefaultSdkProvider.java:170)
	at org.robolectric.RobolectricTestRunner.getSandbox(RobolectricTestRunner.java:262)
	at org.robolectric.RobolectricTestRunner.getSandbox(RobolectricTestRunner.java:64)
	at org.robolectric.internal.SandboxTestRunner.sandboxGroupingClassBlock(SandboxTestRunner.java:140)
	at org.robolectric.internal.SandboxTestRunner.classBlock(SandboxTestRunner.java:119)
	at org.junit.runners.ParentRunner.run(ParentRunner.java:412)
	at org.robolectric.RobolectricTestRunner.run(RobolectricTestRunner.java:142)
	at org.gradle.api.internal.tasks.testing.junit.JUnitTestClassExecutor.runTestClass(JUnitTestClassExecutor.java:112)
	at org.gradle.api.internal.tasks.testing.junit.JUnitTestClassExecutor.execute(JUnitTestClassExecutor.java:58)
	at org.gradle.api.internal.tasks.testing.junit.JUnitTestClassExecutor.execute(JUnitTestClassExecutor.java:40)
	at org.gradle.api.internal.tasks.testing.junit.AbstractJUnitTestClassProcessor.processTestClass(AbstractJUnitTestClassProcessor.java:54)
	at org.gradle.api.internal.tasks.testing.SuiteTestClassProcessor.processTestClass(SuiteTestClassProcessor.java:53)
	at java.base/jdk.internal.reflect.NativeMethodAccessorImpl.invoke0(Native Method)
	at java.base/jdk.internal.reflect.NativeMethodAccessorImpl.invoke(NativeMethodAccessorImpl.java:77)
	at java.base/jdk.internal.reflect.DelegatingMethodAccessorImpl.invoke(DelegatingMethodAccessorImpl.java:43)
	at java.base/java.lang.reflect.Method.invoke(Method.java:569)
	at org.gradle.internal.dispatch.ReflectionDispatch.dispatch(ReflectionDispatch.java:36)
	at org.gradle.internal.dispatch.ReflectionDispatch.dispatch(ReflectionDispatch.java:24)
	at org.gradle.internal.dispatch.ContextClassLoaderDispatch.dispatch(ContextClassLoaderDispatch.java:33)
	at org.gradle.internal.dispatch.ProxyDispatchAdapter$DispatchingInvocationHandler.invoke(ProxyDispatchAdapter.java:92)
	at jdk.proxy1/jdk.proxy1.$Proxy4.processTestClass(Unknown Source)
	at org.gradle.api.internal.tasks.testing.worker.TestWorker$2.run(TestWorker.java:183)
	at org.gradle.api.internal.tasks.testing.worker.TestWorker.executeAndMaintainThreadName(TestWorker.java:132)
	at org.gradle.api.internal.tasks.testing.worker.TestWorker.execute(TestWorker.java:103)
	at org.gradle.api.internal.tasks.testing.worker.TestWorker.execute(TestWorker.java:63)
	at org.gradle.process.internal.worker.child.ActionExecutionWorker.execute(ActionExecutionWorker.java:56)
	at org.gradle.process.internal.worker.child.SystemApplicationClassLoaderWorker.call(SystemApplicationClassLoaderWorker.java:121)
	at org.gradle.process.internal.worker.child.SystemApplicationClassLoaderWorker.call(SystemApplicationClassLoaderWorker.java:71)
	at worker.org.gradle.process.internal.worker.GradleWorkerMain.run(GradleWorkerMain.java:69)
	at worker.org.gradle.process.internal.worker.GradleWorkerMain.main(GradleWorkerMain.java:74)
```

Gradle 側の `What went wrong`:

```text
* What went wrong:
Execution failed for task ':app:testDebugUnitTest'.
> There were failing tests. See the report at:
  file:///Users/mimac/Desktop/%E3%82%8A%E3%82%93%E3%81%B0%E3%82%80/app/build/reports/tests/testDebugUnitTest/index.html
```

### 1.3 重要な観察

- 失敗は **Robolectric を使うテストだけ**。プレーンな JUnit テストは同時に 325 件成功している。
- 失敗した 23 クラスは、Robolectric を使う 25 クラスのうち `@Config(sdk = [35])` を付けていないものと完全に一致する。
  - `TagRepositoryTest`（50 件）と `SharedTagAuthSessionCodecTest`（4 件）は `@Config(sdk = [35])` を明示しており、**ベースラインでも成功**していた。
- つまり「全件失敗」ではなく、**Robolectric の SDK 36 サンドボックスを作る全クラスが、テスト本体に入る前に落ちている**。

---

## 2. 原因の機序: `DefaultSdkProvider.java:170` は何を読んでいるか

### 2.1 「SDK」はローカル Android SDK ではない

`DefaultSdkProvider` は Robolectric のクラスであり、ここでいう SDK は **Robolectric がテスト内に構築する擬似 Android ランタイム**（`org.robolectric:android-all-instrumented`）のバージョンを指す。`/Users/mimac/Library/Android/sdk` や `local.properties` を読む処理ではない。

### 2.2 バイトコードで確認した実際の処理

Robolectric 4.16 の `DefaultSdkProvider` を `javap` で逆アセンブルすると、SDK 36 のエントリは次のように登録されている。

```text
bipush 36
ldc    "16"          // Android 16
ldc    "13921718"    // Robolectric のビルド ID
ldc    "REL"
bipush 21            // ★ requiredJavaVersion = 21
```

`isSupported()` の実装:

```text
requiredJavaVersion <= RUNNING_JAVA_VERSION
```

`verifySupportedSdk()` の実装（行番号も一致）:

```text
line 168: isKnown() を確認
line 169: isSupported() が false なら例外生成へ
line 170: throw new UnsupportedOperationException(
            "Failed to create a Robolectric sandbox: " + getUnsupportedMessage())
line 172: return
```

`getUnsupportedMessage()` のフォーマット文字列:

```text
"Android SDK %d requires Java %d (have Java %d)"
```

したがって `DefaultSdkProvider.java:170` は「ファイルを読みに行って落ちている」のではなく、**「Robolectric が知っている SDK 36 の要求 Java バージョン（21）と、実際に動いている JVM（17）を比較し、満たさないので例外を投げている」**。ファイル I/O の失敗ではない。

### 2.3 なぜ SDK 36 が選ばれるのか

- `app/build.gradle.kts`: `compileSdk = 36`, `targetSdk = 36`, `minSdk = 26`
- マージ後 Manifest: `targetSdkVersion="36"`
- `robolectric.properties` は存在せず、クラス単位の `@Config` も 2 クラスだけ
- そのため Robolectric は targetSdk に合わせて **SDK 36 の Sandbox** を要求する

### 2.4 「Java 17 ではチェックを外しても動かない」ことの裏付け

Robolectric が使うランタイム jar の class file バージョンを確認:

| jar | 先頭バイト | class file major | 対応 Java |
|---|---|---|---|
| `android-all-instrumented-16-robolectric-13921718-i7.jar`（API 36） | `cafe babe 0000 0041` | 65 | Java 21 |
| `android-all-instrumented-15-robolectric-13954326-i7.jar`（API 35） | `cafe babe 0000 003d` | 61 | Java 17 |

API 36 の jar は **Java 21 バイトコード**である。仮に Robolectric のチェックを迂回しても、Java 17 の JVM では `UnsupportedClassVersionError` になる。よってこのチェックは正当であり、**JDK 21 が本質的な要件**。

補足: API 36 の jar は既に `~/.m2/repository/org/robolectric/android-all-instrumented/16-robolectric-13921718-i7/` にキャッシュ済み（約 213 MB）。ダウンロード不足ではない。

---

## 3. 環境の棚卸し

### 3.1 Android SDK

| 項目 | 値 | 判定 |
|---|---|---|
| `local.properties` の `sdk.dir` | `/Users/mimac/Library/Android/sdk` | 有効（ディレクトリ存在） |
| `ANDROID_HOME` | 未設定 | 問題なし（`sdk.dir` が使われる） |
| `ANDROID_SDK_ROOT` | 未設定 | 問題なし |
| `platforms/` | `android-35`, `android-36` | OK（`android-36/android.jar` あり） |
| `build-tools/` | `34.0.0`, `35.0.0`, `36.0.0`, `37.0.0` | OK |
| `platform-tools/` | あり | OK |
| `cmdline-tools/` | あり | OK |
| `licenses/` | あり | OK |
| `system-images/`, `emulator/` | あり | 今回のホストテストには無関係 |

`android-36/source.properties` の内容も正常:

```text
Pkg.Desc=Android SDK Platform 16
Platform.Version=16
AndroidVersion.ApiLevel=36
AndroidVersion.ExtensionLevel=17
```

**Android SDK 側に不足・破損は見当たらない。** 実際、`testDebugUnitTest` は `compileDebugKotlin`、`processDebugResources`、`mergeDebugResources`、Manifest 処理などをすべて成功させたうえで、テスト実行フェーズだけ落ちている。

### 3.2 Java / JDK

| 項目 | 値 |
|---|---|
| 既定の `java` | OpenJDK 17.0.18 (Homebrew) |
| `JAVA_HOME` | 未設定 |
| `/usr/libexec/java_home -V` | 「Unable to locate a Java Runtime」（Homebrew JDK が `/Library/Java/JavaVirtualMachines` に未登録） |
| インストール済み JDK 21 | `/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home`（21.0.12） |
| Gradle Launcher JVM（ベースライン） | 17.0.18 |
| Gradle Daemon JVM（ベースライン） | `/opt/homebrew/Cellar/openjdk@17/17.0.18/...` |

`~/.zshrc` / `~/.zprofile` / `~/.zshenv` / `~/.bash_profile` / `~/.profile` に `JAVA_HOME` の設定はなく、`~/.gradle/gradle.properties` にも `org.gradle.java.home` はない。**JDK 21 は入っているが、Gradle から選択されていない**状態。

`./gradlew -q :app:javaToolchains` の検出結果も JDK 17 のみ:

```text
+ Homebrew JDK 17.0.18+0
  Location: /opt/homebrew/Cellar/openjdk@17/17.0.18/libexec/openjdk.jdk/Contents/Home
  Detected by: Current JVM
```

（JDK 21 は Gradle の自動検出にも出てこないため、toolchain で指定する場合は後述の `org.gradle.java.installations.paths` が必要。）

### 3.3 Gradle / AGP / Kotlin / Robolectric

| 項目 | 値 | 備考 |
|---|---|---|
| Gradle Wrapper | 8.11.1 | AGP 8.10.1 の要求を満たす |
| AGP | 8.10.1 | Gradle 8.11.1 と組み合わせ可能 |
| Kotlin Gradle Plugin | 1.9.24 | JDK 21 でのコンパイルも実測で成功 |
| KSP | 1.9.24-1.0.20 | 同上 |
| compileSdk / targetSdk / minSdk | 36 / 36 / 26 | Robolectric の Sandbox 36 選択理由 |
| Java / Kotlin bytecode target | 17 | README のとおり変更不要 |
| Robolectric | 4.16 | SDK 36 に Java 21 を要求 |
| Gradle 内蔵 Kotlin | 2.0.20 | ビルドスクリプト用。プロジェクトの 1.9.24 とは別 |

**バージョン不整合はない。** Gradle 8.11.1 + AGP 8.10.1 + JDK 17 はビルド自体を正常に完走させている。唯一の不整合が「Robolectric の SDK 36 ランタイム（Java 21 バイトコード） vs 実行 JVM 17」。

### 3.4 プロジェクトの前提との照合

`README.md` の Build Prerequisites には既に次の記載がある:

```text
- Java 21（`./gradlew --version` の Launcher JVM / Daemon JVM が 21 系であることを確認）
  - AndroidソースのJava/Kotlin bytecode targetは互換性のため17のままで、
    Gradle/AGPを実行するJDK 21とは別です。
```

Failure Triage にも「Launcher JVM / Daemon JVM が 21 以外: JDK 21 を選択し、`./gradlew --version` で再確認する」とある。つまり**プロジェクトの想定環境から JDK 21 の選択が外れているだけ**で、アプリコードの問題ではない。

過去の記録（`docs/release/repo-go-evidence.md`、`docs/ui-review/2026-10-15-option2-followup.md`）でも JDK 21 で 568 件成功した実績があり、今回の JDK 21 実行の 568 件と一致する。

---

## 4. 検証結果

### 4.1 ベースライン（JDK 17）

- コマンド: `./gradlew testDebugUnitTest --stacktrace --no-daemon --console=plain`
- 結果: `BUILD FAILED in 16s`、`348 tests completed, 23 failed`
- 内訳: 実際に実行されたテスト 325 件は成功。23 クラスの `classMethod` 失敗。**243 件のテストメソッドが一度も実行されていない**（JDK 21 実行時の総数 568 件 − 325 件 = 243 件）。

### 4.2 JDK 21 で失敗クラスだけ再実行（修正の確認）

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home \
  ./gradlew :app:testDebugUnitTest \
    --tests "jp.mimac.urlsaver.AiTransparencyRepositoryTest" \
    --tests "jp.mimac.urlsaver.TagDaoTest" \
    --tests "jp.mimac.urlsaver.ShareReceiverActivityEntrypointTest" \
    --console=plain --no-daemon
```

結果: **`BUILD SUCCESSFUL in 56s`**（3 クラスとも成功。Sandbox 生成エラーは消滅）。

`./gradlew -version` も確認:

```text
Launcher JVM:  21.0.12 (Homebrew 21.0.12)
Daemon JVM:    /opt/homebrew/Cellar/openjdk@21/21.0.12/libexec/openjdk.jdk/Contents/Home
```

### 4.3 JDK 21 で全件実行

```bash
JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home \
  ./gradlew testDebugUnitTest --console=plain --no-daemon
```

結果: **568 tests completed, 1 failed**（`BUILD FAILED in 41s`）。

- 環境起因の 23 クラスはすべて解消。
- 残った 1 件は `ExportScreenTest.cacheExportArchive_rejectsOversizedChatGptArchive` で、**環境ではなく未コミットの並行変更に起因**する（次章）。

---

## 5. 追加発見: 環境修正で初めて見えた 1 件の失敗（環境問題ではない）

### 5.1 失敗内容

```text
ExportScreenTest > cacheExportArchive_rejectsOversizedChatGptArchive FAILED
java.lang.AssertionError
    at org.junit.Assert.assertTrue(Assert.java:42)
    at jp.mimac.urlsaver.ExportScreenTest$cacheExportArchive_rejectsOversizedChatGptArchive$1.invokeSuspend(ExportScreenTest.kt:232)
    ...
```

テストは `rinbam-chatgpt-too-large.zip` という 25 MiB 超のファイルを作り、`cacheExportArchive()` が `IllegalArgumentException`（メッセージに `25 MiB`）を投げることを期待している（`ExportScreenTest.kt:210-233`）。

### 5.2 原因は作業ツリーの未コミット差分

`git diff` に対象箇所が出ている:

```diff
--- a/app/src/main/java/jp/mimac/urlsaver/ui/ExportScreen.kt
+++ b/app/src/main/java/jp/mimac/urlsaver/ui/ExportScreen.kt
@@ -1224,7 +1224,7 @@ internal suspend fun writeCachedExportArchive(
     context: Context,
     archive: PreparedExportArchive,
 ): File {
-    require(!archive.fileName.startsWith("rinbam-chatgpt-") || archive.byteCount <= MAX_CHATGPT_ARCHIVE_BYTES) {
+    require(archive.fileName != "rinbam.zip" || archive.byteCount <= MAX_CHATGPT_ARCHIVE_BYTES) {
         "ChatGPT用ZIPが大きすぎます（上限 ${MAX_CHATGPT_ARCHIVE_BYTES / BYTES_PER_MIB} MiB）。タグを分けてお試しください。"
     }
```

作業ツリーの条件では、ファイル名が `rinbam.zip` でなければサイズ検査をしない。テストの `rinbam-chatgpt-too-large.zip` は条件を満たさないため `require` が発火せず、`failed` が false のまま `assertTrue` が落ちる。

HEAD の条件（`startsWith("rinbam-chatgpt-")`）ならテスト入力で `require` が発火するため、このテストは通るはず。**これは他セッションの作業中の変更によるもので、環境診断の範囲外**。当セッションでは修正していない。

### 5.3 意味するところ

- この 1 件は、ベースラインでは `ExportScreenTest` 全体が Sandbox 生成で落ちていたため**完全に隠れていた**。
- 環境を直すと即座に「本物の失敗」が見えるようになる。これは修正の価値の裏付けでもある。
- ただし、並行セッションが意図的に仕様を変えている可能性があるため、**どちらが正しいか（実装の条件 vs テストの期待）はそのセッションと調整して決めるべき**。当診断では判断しない。

---

## 6. 修正手順案（実際には未適用）

### 案 A（推奨）: Gradle を JDK 21 で実行する

プロジェクトの README が要求している構成そのもの。ソース・bytecode target 17 は変えない。

#### A-1. その場で試す（ファイル変更なし）

```bash
export JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home
export PATH="$JAVA_HOME/bin:$PATH"

cd "/Users/mimac/Desktop/りんばむ"
./gradlew --stop            # 17 で動いている Daemon を止める（任意）
./gradlew -version          # Launcher JVM / Daemon JVM が 21.0.12 か確認
./gradlew testDebugUnitTest --console=plain
```

期待結果:

- `Launcher JVM: 21.0.12` / `Daemon JVM: .../openjdk@21/...`
- `568 tests completed`、環境起因の失敗 0
- 現時点では上記の `ExportScreenTest` 1 件だけが残る（並行変更の解消後）

#### A-2. 継続的に JDK 21 を使う（推奨順）

1. **Android Studio の設定**
   - Settings → Build, Execution, Deployment → Build Tools → Gradle → **Gradle JDK** を `21 (Homebrew 21.0.12)` に変更。
   - IDE からの実行・同期に効く。リポジトリは汚さない。

2. **ユーザー単位の Gradle 設定**（全プロジェクトに影響することに注意）

   `~/.gradle/gradle.properties` に追加:

   ```properties
   org.gradle.java.home=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home
   ```

   プロジェクト直下の `gradle.properties` は **Git 管理対象**（`git ls-files gradle.properties` で確認済み）なので、マシン固有の絶対パスを書かないこと。`local.properties` は Git 管理外だが、Gradle は `local.properties` から `org.gradle.java.home` を読まない。

3. **コマンド単位で指定**

   ```bash
   ./gradlew -Dorg.gradle.java.home=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home testDebugUnitTest
   ```

4. **`/usr/libexec/java_home` で見つかるようにする**（システム変更・sudo が必要）

   ```bash
   sudo ln -sfn /opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk \
     /Library/Java/JavaVirtualMachines/openjdk-21.jdk
   export JAVA_HOME="$(/usr/libexec/java_home -v 21)"
   ```

   現在の Homebrew JDK はこのディレクトリに未登録のため、`java_home -v 21` は失敗する。シェル設定で `java_home` に依存するなら必要。

#### A-3. 確認コマンド

```bash
cd "/Users/mimac/Desktop/りんばむ"
./gradlew -version
./gradlew testDebugUnitTest --console=plain
```

`assembleDebug` / `lintDebug` も JDK 21 で一度通しておくと安心（README と過去記録では JDK 21 で実績あり）。

### 案 B（次点）: テスト JVM だけ JDK 21 にする

Gradle Daemon は 17 のまま、Test タスクの Worker だけ 21 にしたい場合。

1. Gradle が JDK 21 を検出できるようにする（`~/.gradle/gradle.properties`）:

   ```properties
   org.gradle.java.installations.paths=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home
   ```

2. `app/build.gradle.kts` に Test タスクの Launcher を設定（**今回は未適用**）:

   ```kotlin
   tasks.withType<Test>().configureEach {
       javaLauncher.set(
           javaToolchains.launcherFor {
               languageVersion.set(JavaLanguageVersion.of(21))
           }
       )
   }
   ```

利点: ビルド全体の JVM を変えずに済む。欠点: 設定が増える、`javaToolchains` の検出に依存する、README の「Gradle 全体を 21 で」という前提から外れる。現状は案 A の方が単純。

### 案 C（暫定回避）: Robolectric の Sandbox を SDK 35 に固定する

JDK 21 を入れたくない場合の回避策。ただし API 36 の検証を失う。

- `app/src/test/resources/robolectric.properties` を新規作成:

  ```properties
  sdk=35
  ```

  または各クラスに `@Config(sdk = [35])` を付ける（既に 2 クラスがこの方式で成功している）。

- 既にキャッシュ済みの API 35 用 jar（class file major 61 = Java 17）を使うため、Java 17 のまま動く。
- 欠点: targetSdk 36 のアプリに対して API 36 の挙動を検証できない。将来 SDK 36 固有の分岐を入れたときに見逃す。**恒久対策にはしない**。

### やってはいけないこと

- `compileSdk` / `targetSdk` を 35 に下げる（Play の targetSdk 要件とアプリ挙動に影響。環境エラーの解決には不要）。
- `sourceCompatibility` / `targetCompatibility` / `jvmTarget` を 21 に上げる（README のとおり 17 のまま。JDK 21 は実行環境の話）。
- Android SDK Platform 36 / Build-Tools の再インストール（既に正常。時間とリスクの無駄）。
- Robolectric のバージョン変更（API 36 の Java 21 要件は jar のバイトコード由来で、4.16 固有の問題ではない）。
- `local.properties` の `sdk.dir` 変更（原因ではない）。

---

## 7. リスクと注意点

1. **並行セッションとの競合**
   - 同じ作業ツリーでテストを実行すると `app/build/`、`app/build/test-results/`、Gradle のロックに触れる。実際に今回の実行で `build/` 配下は更新されている（Git 管理外）。
   - 設定変更（`~/.gradle/gradle.properties` や Android Studio の Gradle JDK）は他セッションのビルドにも影響する。適用は作業タイミングを調整してから行うこと。
   - 特に `ExportScreen.kt` は他セッションが編集中。当セッションは触っていない。

2. **JDK 21 へ切り替えるリスク**
   - 実測では `compileDebugKotlin`、KSP、Room schema 生成、単体テストまで成功しており、リスクは低い。
   - ただし AGP 8.10.1 / Kotlin 1.9.24 は JDK 21 での実行実績がこのリポジトリにある（README・過去記録）ものの、`assembleRelease` や `lintDebug` まで含めた再確認は未実施。切り替え後に一度通すのが望ましい。

3. **`~/.gradle/gradle.properties` の全体影響**
   - 他プロジェクトが JDK 17 を前提にしている場合、`org.gradle.java.home` のグローバル設定は副作用になる。まずは Android Studio の Gradle JDK 設定か、コマンド単位の指定が安全。

4. **絶対パスのコミット禁止**
   - `gradle.properties` は Git 管理対象。`/opt/homebrew/...` を書くと他マシン・CI で壊れる。ユーザー単位の設定に留める。

5. **`/usr/libexec/java_home` が使えない**
   - Homebrew JDK は `/Library/Java/JavaVirtualMachines` に未登録。`$(/usr/libexec/java_home -v 21)` に依存すると失敗する。明示パスを使うか、symlink を作る（sudo）。

6. **SDK 35 固定の coverage リスク**
   - 案 C は「テストが回る」ようになるが、API 36 の Sandbox を検証しなくなる。一時的な逃げとしてのみ使用し、JDK 21 に戻すこと。

7. **Robolectric ランタイム jar のサイズ**
   - API 36 の `android-all-instrumented` は約 213 MB。既に `~/.m2` にキャッシュ済みだが、キャッシュを消すと再ダウンロードが必要。今回の失敗はダウンロード失敗ではない。

8. **Gradle Daemon の混在**
   - JDK 17 と 21 で Daemon が別に立つ。切り替え時に `./gradlew --stop` を実行すると混乱が少ない。`--no-daemon` は単発検証向け。

9. **テスト結果レポートの読み方**
   - ベースラインの `348 tests` は「23 クラスを 1 件ずつ」と数えている。実際のテストメソッドは 568 件あり、243 件が未実行。CI のテスト件数だけを見て「348 件通っている」と誤認しないこと。

---

## 8. 付録

### 8.1 失敗した 23 クラスと、隠れていたテスト件数（合計 243 件）

```text
ShareReceiverActivityEntrypointTest          46
UrlRulesTest                                 30
ExportRepositoryTest                         25
RepositoryBehaviorTest                       21
ExportScreenTest                             14
MainActivityViewModelSnackbarUndoTest        14
SharedTagSyncRepositoryTest                  12
MigrationDedupTest                           11
MainActivityViewModelSecondaryIntentTest     10
FetchMetadataWorkerTest                       9
ChatGptPersonalLinkSyncRepositoryTest         9
MainActivityViewModelTest                     8
AiTransparencyRepositoryTest                  7
TagDaoTest                                    5
ShareReceiverActivityTest                     5
TagColorStoreTest                             4
ExternalActionsTest                           3
HomeBackgroundStyleStoreTest                  3
EntitlementGrantStoreTest                     2
VideoMediaOrderTest                           2
HomeEntryDisplayPreferencesTest               1
LocalAccountCleanupStoreTest                  1
UrlNormalizationVectorTest                    1
```

（件数は JDK 21 実行時の各クラスのテストメソッド数。ベースラインではこれらが 1 件の `classMethod` 失敗としてしか計上されていなかった。）

### 8.2 実行した主なコマンド

```bash
cd "/Users/mimac/Desktop/りんばむ"

# 1. ベースライン
./gradlew testDebugUnitTest --stacktrace --no-daemon --console=plain

# 2. ツールチェーン確認
./gradlew -version
java -version
/usr/libexec/java_home -V
./gradlew -q :app:javaToolchains

# 3. SDK 確認
cat local.properties
ls -la /Users/mimac/Library/Android/sdk
ls -la /Users/mimac/Library/Android/sdk/platforms
ls -la /Users/mimac/Library/Android/sdk/build-tools
cat /Users/mimac/Library/Android/sdk/platforms/android-36/source.properties

# 4. Robolectric のバイトコード確認
unzip -p ~/.gradle/caches/.../robolectric-4.16.jar ...
javap -p -c -l 'org.robolectric.plugins.DefaultSdkProvider$DefaultSdk'
xxd -l 8 android/os/Build.class   # API 36 jar = 0x41 (65) / API 35 jar = 0x3d (61)

# 5. JDK 21 で部分実行
JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home \
  ./gradlew :app:testDebugUnitTest \
    --tests "jp.mimac.urlsaver.AiTransparencyRepositoryTest" \
    --tests "jp.mimac.urlsaver.TagDaoTest" \
    --tests "jp.mimac.urlsaver.ShareReceiverActivityEntrypointTest" \
    --console=plain --no-daemon

# 6. JDK 21 で全件
JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home \
  ./gradlew testDebugUnitTest --console=plain --no-daemon
```

### 8.3 保存したログ（一時ディレクトリ）

- ベースライン: `/private/var/folders/8_/rbjtn94x21588k1h3rqw65c40000gn/T/opencode/test-debug-unit-073334.log`
- JDK 21 部分実行: `/private/var/folders/8_/rbjtn94x21588k1h3rqw65c40000gn/T/opencode/test-jdk21-073503.log`
- JDK 21 全件: `/private/var/folders/8_/rbjtn94x21588k1h3rqw65c40000gn/T/opencode/test-jdk21-full-073619.log`

### 8.4 変更していないことの確認

- プロジェクトの追跡ファイル（`app/build.gradle.kts`、`ExportScreen.kt` 等）は一切編集していない。`git diff` に出ている変更はすべて診断前から存在する他セッションのもの。
- Android SDK の追加インストール、`local.properties` の変更、Gradle 設定の変更はしていない。
- 本レポートの新規作成のみ。テスト実行に伴い `app/build/` 配下の生成物（テスト結果 XML/HTML など）は更新された。

---

## 9. 推奨アクション（まとめ）

1. **今すぐ**: `JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home` を設定して `./gradlew testDebugUnitTest` を再実行する。環境起因の 23 クラスは解消する。
2. **恒久化**: Android Studio の Gradle JDK を 21 に設定する。必要なら `~/.gradle/gradle.properties` に `org.gradle.java.home` を追加する（リポジトリの `gradle.properties` には書かない）。
3. **確認**: `./gradlew -version` で Launcher/Daemon JVM が 21.0.12 であることを確認し、`assembleDebug` / `lintDebug` も一度通す。
4. **別件**: `ExportScreenTest` の 1 件は、他セッションの `ExportScreen.kt:1227` の未コミット変更とテスト期待の不一致。環境修正とは独立に、どちらを正とするか調整する。
5. **やらないこと**: Android SDK の再インストール、`sdk.dir` の変更、`targetSdk` の 35 への downgrade、bytecode target の 21 への変更。
