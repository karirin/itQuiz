# 初回案内のライム

`Modal/LimeOnboardingView.swift` は、文字量に合わせた吹き出し、35msの文字送り、Riveの会話アニメーションを表示する共通部品。完成時の文字配置を透明な未表示文字で確保するため、中央揃えでも左から順に文字が増える。

`Modal/OnboardingLime.riv` は、このチャットで確認した `output/welcome-rive-20261126/after-practice-motion/lime.rml` の33アニメーションに、採用した `Knock without wink` だけを追加したファイル。元の図形と既存アニメーションは維持し、通信なしで再生する。書き出しファイルのRiveロゴは加工していない。採用元は `output/welcome-rive-20261127/ending-companion-variants`、配布用の結合元は `output/lime-knock-testflight/rive`。

最後のホーム案内は、プレビューと同じ6秒の「こつんとノック・ウィンクなし」を1回再生する。`LimeKnockRipples` は実際のアニメーション開始から1.5秒後に波紋を出し、150ms差でもう1つ広げる。30fpsで描画し、3秒で更新を止める。画面を閉じる・背景へ移る・「視差効果を減らす」を有効にすると停止する。ホームへ進む操作とセリフ、既存のスキップ・条件分岐は変更しない。

会話のキーワードに合わせて動きをキューへ追加し、ひとつの動きを最後まで再生して次へ進む。30fpsで表示し、背景移行・非表示時には停止する。「視差効果を減らす」が有効な場合は全文と静止姿勢を表示し、紙吹雪も停止する。読み込みに失敗しても静止画と操作を利用できる。SDK 6.30.1のconcurrency APIには名前付きLinearAnimationの再生APIがないため、このプレイヤー内だけlegacy APIを使用する。

歓迎シーンのRive表示枠は画面幅いっぱいに取り、ひょっこり登場するライムの切れ目をiPhoneの画面端に合わせる。他の会話では従来の大きさを保つ。名前入力はFocusStateで管理し、入力欄の外・キーボードの完了・登録／スキップでキーボードを閉じる。初回案内の次へ・スキップ・問題の補助操作・通知・名前・ホームのボタンは既存の振動フィードバックを使い、回答選択の既存の振動は追加で重ねない。

## 維持する条件

- 最初の「あとで試す・ホームを見る」、結果の「案内をスキップ」、名前の「あとで登録する」、通知を使わず進む操作を残す。
- 最初の固定3問・解説・中断・誤答保存は変更しない。
- 全問正解と誤答ありの結果会話を切り替える。全問正解だけ紙吹雪を2回表示する。下から斜め上に広がった後、ゆっくりヒラヒラ落ちる。
- 翌日は、誤答があれば保存した問題の復習、全問正解なら新しい3問を案内する。
- DNSの誤答があり、無料ユーザーの場合だけ、既存のDNS無料類題を案内する。
- 通知の拒否状態、6〜23時の時刻選択、OSの許可、実際の予約、エラーと再試行は既存の処理を使う。
- 名前が必要な場合だけ既存の登録を表示する。最大10文字・保存確認・8秒のタイムアウト・遅い応答へのガードを維持する。
- 完了後の名前登録・操作案内・ホームの順序を保ち、最後のライムの会話中にホームの他の案内を割り込ませない。中断時や最初のスキップでは、この完了会話を強制しない。
- 結果のA/B割り当てと計測は継続する。どちらもライム表示とし、翌日の学習の見出しは従来のvariantに合わせる。

## 検証

`Tests/InitialLearningFlowTests.swift` は、終了の会話を挟んだ名前登録・操作案内・通知の組み合わせも検証する。`Tests/LimeOnboardingTests.swift` は、DNSの資格条件と会話の進行、全問正解だけの紙吹雪、セリフとキーワードの整合を検証する。`Scripts/test-onboarding-connectivity.py` は既存の通信・保存処理を検証する。

```sh
/Users/apple/.codex/bin/codex-heavy-task -- xcrun swiftc Modal/LimeOnboardingScene.swift Tests/LimeOnboardingTests.swift -o output/lime-onboarding-integration/lime-onboarding-tests
/Users/apple/.codex/bin/codex-heavy-task -- /Users/apple/Desktop/itQuiz/it/output/lime-onboarding-integration/lime-onboarding-tests
```

Debugでは既存の初回学習プレビューを使用する。共有チェックアウトは `-WelcomePreview`、配布用の隔離ソースは `-InitialLearningPreview`。`-InitialLearningDeparture` を追加すると最後の会話から開始する。`-InitialLearningResult` で結果から開始、`-InitialLearningPerfect` で全問正解、`-InitialLearningNotificationsDenied` で通知拒否状態を確認できる。プレビューは名前保存と通知を送信しない。

配布は10.24 (10.48)の検証済みソースを基準に、今回の変更だけを `output/lime-onboarding-integration/release-source` に反映する。共有チェックアウトにある他の未配布変更やバックエンド変更は含めない。

## 反映状況（2026年11月27日）

10.25 (10.49) の署名付きアーカイブ・厳密な署名検証・同梱素材検証を通過し、App Store Connectへアップロード済み。処理完了とビルド選択を確認し、6:27 JSTに審査へ提出した。現在は審査待ちで、承認後に自動リリースする既存の設定を維持している。公開済みではない。

[審査状況](https://appstoreconnect.apple.com/apps/6469339499/distribution/reviewsubmissions/details/d63be0bb-2f82-49bf-b3c4-f6a5521898fc)。詳細な検証・反映記録は `output/lime-onboarding-integration/verification.json`。アプリ側だけの変更のため、Cloud Functionsのデプロイは行っていない。
## TestFlight反映（2026年11月27日）

最後のホーム案内を「こつんとノック・ウィンクなし」に変更した10.25 (10.50) を、既存の「個人実機テスト」内部グループ（テスター1名）へ配布した。Apple側の処理完了、テスト内容の保存、グループ追加後の「テスト中」表示を21:07 JSTに確認した。iPhoneのTestFlightから更新できる。

配布ソースは検証済みの実機用ソースを基準に `output/lime-knock-testflight/release-source` に隔離し、342入力ファイルのハッシュをアーカイブ後・配布後に確認した。会話・分岐テスト、Releaseアーカイブ、厳密な署名検証、同梱Rive素材検証が成功した。対象iPhoneが未接続のため、このタスクでは実機の画面・振動の確認は未実施。検証・配布記録は `output/lime-knock-testflight/verification.json`。審査提出済みの10.25 (10.49) は差し替えていない。

[TestFlight配布ビルド](https://appstoreconnect.apple.com/teams/83cd74f6-3cd1-412a-9b00-47a8c231c5ca/apps/6469339499/testflight/ios/d5b4ff9a-9178-4011-a00e-19b790af675f)

## 実機確認用ビルド（2026年11月27日）

TestFlightと同じ隔離ソースからDebug 10.25 (10.50) をビルドし、「橋元涼矢のiPhone」（iPhone 12 / UDID `00008101-000819E13432001E`）へインストールした。署名・同梱Riveを検証後、22:13 JSTに `-InitialLearningPreview` で最初の歓迎会話からフォアグラウンド起動し、プロセスの継続を確認した。学習記録のリセットはしていない。確認用モードでは名前保存と通知を送信しない。詳細は `output/lime-knock-testflight/physical-device-verification.json`。実機画面の画像取得は未実施。

## App Store差し替え提出（2026年11月27日 22:23 JST）

検証済みの最新TestFlight版10.25 (10.50) をApp Store審査へ提出した。10.49の審査を取り下げ、10.50を選択して審査メモを更新し、新しい提出ID `c79b36c4-f1fd-4eb8-83f2-721bc2649024` で「審査待ち」を確認した。承認後の自動リリース設定を維持している。公開済みではない。

このタスクで342入力のハッシュ一致、厳密な署名検証、同梱RiveのSHA-256と外部リソースリンクがないことを再確認した。入力に変更がないため、既存のReleaseビルド・会話分岐・素材検証結果を再利用した。進行中のモンスター撃破演出は含まない。バックエンドの変更・デプロイは行っていない。記録は `output/appstoreconnect/2026-11-27-latest-10.50/verification.json`。

[審査状況（10.50）](https://appstoreconnect.apple.com/apps/6469339499/distribution/reviewsubmissions/details/c79b36c4-f1fd-4eb8-83f2-721bc2649024)
