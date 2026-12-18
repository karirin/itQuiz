# リーグ防衛レポート

アプリの起動・復帰時とリーグロビーの更新時に、既存の `rankedLeagueQuiz` の `quizHistory` を読み、未確認の防衛戦だけを集計する。ホームでは既存のログインボーナス・復旧案内などの提示順に従い、演習・対戦中には表示しない。リーグ画面ではロビーで表示する。

- `Modal/LeagueDefenseReport.swift`: 取得・ページ送り・LP集計・端末内のUID別既読チェックポイント。新しい対戦が同時刻に追加された場合も、ID集合で読み残しを検出する。通信失敗・キャンセル時にはチェックポイントを変更しない。
- `Modal/LeagueDefenseNotice.swift`: 集計・明細とネイティブRive表示。あとで確認すると未読を保持し、明細の「確認して閉じる」で取得済みスナップショットだけを既読にする。
- `Modal/LeagueDefenseLime.riv`: 書き出したRive素材。RiveRuntime 6.30.1をSwift Package Managerで導入。元の形・アニメーションは `lime.rml`、設定は `rive.yaml`。
- 新しい通知UIを初めて使う端末では、既存履歴の防衛結果も未確認として扱う。既読状態は端末・UIDごとで、他端末とは同期しない。
- 防衛戦以外のLP変動が間にあるため、合計の前後LPとして足し合わせた値を出さず、防衛戦による差分のみを表示する。
- アニメーションは30fpsで、非アクティブ・非表示時と「視差効果を減らす」有効時には停止する。読み込み失敗時も静止画と結果・ボタンを利用できる。

現在のRiveワークスペースの書き出しにはRiveの開始ロゴが含まれる。書き出しファイルを加工して取り除いていない。

下側の影の外周は本体下端と同じベジェ曲線を使う。これにより、伸縮・回転中も右下に小さな突起が出ない。

防衛レポートのライムは、耳とほっぺの絆創膏、額・ほっぺ・下側の擦り傷と土汚れを付けた姿。傷のグループは本体の動きの子に置き、目のまばたきとは分けて、ジャンプ・伸縮・回転に追従させる。本体の外周は変更しない。

## 検証

```sh
/Users/apple/.codex/bin/codex-heavy-task -- xcrun swiftc -parse-as-library Modal/LeagueDefenseReport.swift Tests/LeagueDefenseReportTests.swift -o output/league-defense-20261124/defense-report-tests
/Users/apple/.codex/bin/codex-heavy-task -- /Users/apple/Desktop/itQuiz/it/output/league-defense-20261124/defense-report-tests
```

実機表示用のDebug起動引数: `-LeagueDefensePreview`。確認用のサンプルで、実際のLP・対戦履歴・既読状態は変更しない。Firebaseはオフラインのデモ環境、広告・通知は既存の隔離プレビュー設定を使う。通常起動時は実際のアカウントの履歴を使う。Releaseビルドにこの画面分岐は含まれない。

今回の変更はアプリ側のみで、Cloud Functionsのソース・共有設定・ルール・インデックスは変更しない。実機確認の反映先は「橋元涼矢のiPhone」（iPhone 12 / UDID `00008101-000819E13432001E`）。
