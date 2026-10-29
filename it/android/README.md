# ITクイズ Android

Kotlin / Jetpack ComposeによるAndroid版の最初の実装。Android Studioでは、この`android`ディレクトリを開く。iOS版、親ディレクトリの旧React Nativeサンプルとは独立したプロジェクト。

## 今回動く範囲

- 起動 → ホーム → 分野と5問／10問を選択 → 四択 → 正誤・解説 → 結果。
- 基礎156件、テクノロジ213件、ストラテジ258件、マネジメント217件の同梱問題。
- 回答数、正解数、完了した演習数、過去の結果・回答・解説の表示。
- 問題ごとの自動保存、中断してホームへ戻る、続きから再開。
- プロセス終了・再起動後の問題順、回答、解説表示、結果画面の復元。
- ネットワークなしで初回起動から利用可能。

これは全機能移植の第1段階。今回の演習は時間制限なし。5タブ、他資格、タイマー、経験値・コイン、誤答復習メニュー、冒険、おとも育成、課金、広告、Firebase認証・同期、iOSとの引き継ぎは未接続。ゲストIDはFirebase UIDとは別に扱い、オンライン報酬を仮に付与しない。

「復元」は同じインストール内での再起動後の復元を指す。アンインストール・アプリデータ消去・機種変更時の引き継ぎは未対応。Androidの自動バックアップと端末間コピーは、ゲストIDと記録だけが不整合に移ることを防ぐため、この段階では除外している。

## 開発環境

| 項目 | 固定値 |
| --- | --- |
| アプリID | `jp.itquiz.android`（開発用。公開前に確定） |
| バージョン | 0.1.0 / code 1 |
| 最低OS | Android 8.0 / API 26 |
| compile / target SDK | 35 / 35 |
| Java | 17以上。実装環境ではAndroid Studio同梱JBR 21 |
| Gradle / AGP | 8.11.1 / 8.9.2 |
| Kotlin / Compose Compiler | 2.1.20 |
| Compose BOM | 2025.04.01 |
| Room / DataStore | 2.7.1 / 1.1.7 |

既存環境のAPI 35で最初の再現可能なビルドを固定した。公開用のtarget SDK、アプリID、署名は公開前の作業に含む。AGPとGradleの組み合わせは[Android公式の互換表](https://developer.android.com/build/releases/agp-8-9-0-release-notes)に合わせている。[Compose BOM](https://developer.android.com/develop/ui/compose/bom/bom-mapping)でUIライブラリをそろえ、[Room](https://developer.android.com/jetpack/androidx/releases/room)で保存を行う。

## ビルド・実行

JDKとAndroid SDKを設定し、SDK Platform 35、Build Tools 35.0.0、Platform Toolsを導入する。初回は依存ライブラリ取得のため通信が必要。アプリ実行時の通信は不要。

macOSでAndroid Studio同梱JDKを使う例：

```sh
cd /Users/apple/Desktop/itQuiz/it/android
export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
export ANDROID_HOME="$HOME/Library/Android/sdk"
./gradlew :app:assembleDebug
./gradlew :app:installDebug
"$ANDROID_HOME/platform-tools/adb" shell am start -n jp.itquiz.android/.MainActivity
```

各自のSDKパスは`local.properties`の`sdk.dir`でも指定できる。このファイルはGit対象外。Gradle Wrapperは公式配布物を使用し、ダウンロードするGradle ZIPのSHA-256を固定している。

APK: `app/build/outputs/apk/debug/app-debug.apk`

## 保存の契約

保存処理は`data/QuizRepository.kt`、スキーマは`data/QuizDatabase.kt`。Roomスキーマの履歴を`app/schemas`へ出力する。将来のスキーマ変更ではMigrationを追加し、破壊的な再作成を使わない。

| 保存対象 | 保存先・扱い |
| --- | --- |
| インストール内ゲストID | DataStore `installation`。読み込み失敗時に別IDを発行しない |
| 問題カタログ | Room `questions`。元のカテゴリ・順序・固定ID・版を保持 |
| 演習 | `sessions`。`ownerId`、セッションUUID、現在問、段階、開始・完了時刻 |
| 出題スナップショット | `session_questions`。開始時に問題、選択肢順、正解、解説、版を固定 |
| 回答 | `answers`。主キーはセッションUUID＋出題位置。選択番号、正誤、回答時刻 |
| 再表示する画面 | `launch_state`。所有者別のセッションUUID。ホームはnull |

時刻はUnix epochミリ秒。選択肢は0始まり。iOS JSONのDate形式を暗黙に流用しない。

1. 出題開始時に、重複する固定IDを除いた候補からランダムに5問／10問を選び、演習・スナップショット・表示画面を同一トランザクションで保存する。
2. 回答イベントには画面が表示したセッションIDと問題位置を付ける。古いタップや回答済みの問題への操作を無視する。
3. 回答行と「解説を表示する」状態は同一トランザクションで確定する。保存が成功してから画面を更新する。
4. 次へ進む処理も現在問を検証する。最終問では演習を完了状態へ更新する。集計は保存済みの一意な回答から算出するため、結果を開き直しても増えない。
5. 中断は表示画面をホームへ変更するだけ。進行中の演習は1件に保ち、新規開始操作で上書きしない。
6. 通常の再起動では直前の演習／解説／結果を表示する。ホームへ戻した場合はホームを表示し、進行中の演習を再開できる。
7. 保存・読込失敗はダイアログを表示し再読込を促す。自動で初期化・回答の再送・別プロフィールの生成をしない。

間違えた問題は回答イベントに残り、今回の結果の振り返りで確認できる。復習予定・無料枠・報酬のトランザクションは今後追加する。

## 問題と素材の由来

`app/src/main/assets/questions.json`はiOSの4つの`ITPassportQuestionBank*.swift`と`QuizQuestion.swift`から生成した。844件、固定IDは841種類。元データに存在する重複をカタログ上で保持し、同一演習では同じ固定IDを重ねない。

```sh
python3 scripts/export-question-bank.py
```

書き出しにはmacOSのSwiftコンパイラが必要。Androidのビルドは生成済みJSONを使うためSwiftは不要。Swiftを実行して文字列を正確に書き出し、既存の`Tests/Fixtures/it-passport-bank-digest.json`と本文・選択肢・正解・解説・順序のハッシュを照合する。固定IDの再計算も確認する。基準HEAD、各入力のSHA-256、件数は`content-manifest.json`に記録している。

ホームの画像は既存の`Assets.xcassets/StorySpriteMossSlime.imageset/moss-slime.png`を無加工で使用。アプリ内の育成や戦闘機能とはまだ接続していない。

## テスト

Androidエミュレーターかテスト端末を1台接続する。UIテストはこの開発用アプリIDの学習データを初期化するため、学習に使用中のインストールでは実行しない。

```sh
./gradlew :app:connectedDebugAndroidTest :app:lintDebug
```

- `QuizPersistenceTest`: 実ファイルのDBを閉じて開き直した復元、並行連打、古い回答イベント、所有者分離、無効回答、保存の途中失敗とロールバック、問題更新後のスナップショット、中断の維持。
- `QuizFlowTest`: Compose画面を実際に操作して、起動→回答→中断→再開→全問回答→結果→履歴からの再表示。Activity再生成も確認。

さらに実際にアプリプロセスを強制終了して復元を確認するスクリプトを用意した。Pixel 8 / 1080×2400のテスト用エミュレーターで使用する。**指定端末のこのアプリのデータを消去する**ため、引数で明示して実行する。

```sh
python3 scripts/verify-process-death.py --serial emulator-5554 --reset-test-data
```

問題、解説、結果、ホームでプロセスIDが変わったこととDB全行の一致を検証し、履歴の再表示で二重集計されないことを確認する。スクリーンショットとJSON結果は`captures/process-death`に保存する。

テスト結果は`app/build/reports/androidTests/connected/debug/index.html`、Lintは`app/build/reports/lint-results-debug.html`。

全機能移植の対応表と画面遷移・引き継ぎ設計は[設計資料](../docs/android/README.md)を参照。
