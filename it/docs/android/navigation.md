# Android版の画面遷移図

5タブと既存機能の入口を維持し、Androidの戻る操作とプロセス終了後の復元を追加設計する。図は画面の論理的な遷移を表し、SwiftUIのモーダルをそのままAndroidの別Activityへ置き換える指定ではない。原則として1つのActivity内で画面・ダイアログ・シートを管理する。

実線は通常の遷移、点線は条件付きの導線。図内の「開発」は通常公開しない入口を表す。機能の範囲は[対応表](feature-matrix.md)、途中状態の保存対象は[保存仕様](persistence-and-transfer.md)と組み合わせて扱う。

## 全体構成

![全体構成](diagrams/01-overview.png)

[拡大できるSVG](diagrams/01-overview.svg) · [編集用Mermaid](diagrams/01-overview.mmd)

現在のタブ定義は [TopView](../../App/TopView.swift)、ホームの入口は [ContentView](../../App/ContentView.swift)、設定の入口は [SettingView](../../Settings/SettingView.swift)を基準にする。オンラインが必要な入口は、画面を開く前に認証と接続を確認する。タブの状態は個別に保持し、戻る操作の規則は後述する。

## 初回体験と起動時の案内

![初回体験と起動時の案内](diagrams/02-onboarding.png)

[拡大できるSVG](diagrams/02-onboarding.svg) · [編集用Mermaid](diagrams/02-onboarding.mmd)

[InitialLearningFlow](../../App/InitialLearningFlow.swift)の `welcome / practice / nameRegistration / spotlight / reminder / home` を状態遷移の基準にする。名前が登録済みなら登録を省略し、練習未完了なら完了者向けの案内を出さない。スキップした場合も、表示済み・未完了・登録保留を区別する。

Android設計では初回案内が終了するまで、通知タップによる目的画面を待機させる。初回案内、学習中、報酬モーダル、広告を同時に重ねない。広告やOS許可画面から復帰しただけで案内を再実行しない。

## 学習と復習と分析

![学習と復習と分析](diagrams/03-learning.png)

[拡大できるSVG](diagrams/03-learning.svg) · [編集用Mermaid](diagrams/03-learning.mmd)

Androidの演習ルートには、`sessionId`、演習種別、資格・分野、開始元を渡す。問題全文を画面遷移パラメータへ詰め込まず、保存済みセッションから復元する。問題のIDが同じでも、通常演習・誤答復習・テーマ練習の進捗と無料枠を混ぜない。

通常版では、学習モードの共通「苦手克服」入口と結果からのテーマ入口にDebug条件がある。資格別の保存済み誤答復習、今日の学習、分析からの集中特訓まで一律に隠すという意味ではない。条件は [ManagerListView](../../ManagerList/ManagerListView.swift)、[QuizResultView](../../Quiz/QuizResultView.swift)、[GraphManagerView](../../Ranking/GraphManagerView.swift)を参照する。

## ダンジョンと冒険

![ダンジョンと冒険](diagrams/04-adventure.png)

[拡大できるSVG](diagrams/04-adventure.svg) · [編集用Mermaid](diagrams/04-adventure.mmd)

ダンジョンとストーリー第1章は別の進行である。`StoryView` の階層と `AdventureProgress` の地点IDを同じ保存項目にしない。第2章も独立したセーブを持つ。

第1章・第2章では、中断中の戦闘を新しい会話より優先して復元する。イベントシートを閉じてから戦闘や第2章を開き、シートと全画面の二重表示を防ぐ。マップは表示位置とゲーム上の現在地を分離する。現行仕様は [冒険README](../../Story/README-Adventure.md)、遷移実装は [StoryAdventureView](../../Story/StoryAdventureView.swift)を参照する。

## 収集と交流

![収集と交流](diagrams/05-collection-social.png)

[拡大できるSVG](diagrams/05-collection-social.svg) · [編集用Mermaid](diagrams/05-collection-social.mmd)

リーグ戦はホームとソーシャル機能のショートカットから開く。相手一覧で同じランク帯の防衛データを選び、対戦後にLPとランクを確認できる。ギルド管理の可否は画面表示だけでなく、サーバー上の所属と権限でも判定する。

## 課金と引き継ぎ

![課金と引き継ぎ](diagrams/06-billing-transfer.png)

[拡大できるSVG](diagrams/06-billing-transfer.svg) · [編集用Mermaid](diagrams/06-billing-transfer.mmd)

引き継ぎの保存・確認・完了はAndroid設計で追加する画面。現在のApple連携画面には、端末内の冒険セーブをクラウドへ移す処理はない。購入復元と学習データ復元は別操作として扱う。

## ルートと画面の対応

ルート名はAndroid用の設計名。`{...}` はIDまたは列挙値で、画面は保存済みデータから内容を読み込む。複数の入口が同じルートを開き、`origin` により元の画面へ戻る。

| ルート | 画面と引数 | 主な入口 | 機能ID |
| --- | --- | --- | --- |
| `bootstrap` | 起動・認証・初期読込 | アプリ起動 | A01 |
| `onboarding/{phase}` | 初回案内、登録、案内再開 | 起動・初回演習結果 | A02〜A05 |
| `home` | ホーム | 起動、タブ | A06〜A08 |
| `learning` | 資格選択 | ホーム、タブ | L01〜L05 |
| `learning/{exam}` | 分野と誤答復習の入口 | 資格選択 | L01〜L05、L09 |
| `quiz/{sessionId}` | 通常・初回・日次・誤答の演習 | 分野、日次入口、復習 | L06〜L09、A02、A07 |
| `quiz/{sessionId}/result` | 結果、報酬、共有 | 演習終了 | L08 |
| `quiz/{sessionId}/settings` | 演習中の設定シート | 演習 | L07 |
| `review/{exam}` | 資格別の誤答 | 資格、日次入口、分析 | L09 |
| `review/home` | 共通苦手克服ホーム、予定、克服図鑑 | 開発条件の入口 | L10 |
| `review/topic/{topicId}` | テーマ説明と対象問題 | 共通苦手克服ホーム | L11 |
| `review/course/{sessionId}` | テーマ練習・確認・結果 | テーマ説明 | L11 |
| `analysis` | 試験別の基本・詳細分析 | タブ | L12〜L13 |
| `analysis/practice/{sessionId}` | 集中特訓と結果 | 詳細分析 | L13 |
| `dungeon` | 1〜300階のマップ | ホーム | G01、G03〜G06 |
| `dungeon/event/{eventId}` | 敵、宝箱、遭遇相手の確認 | ダンジョン | G02、G04〜G05 |
| `dungeon/battle/{sessionId}` | 戦闘と結果 | ダンジョンイベント | G02、G05 |
| `adventure/chapter1` | 絵本マップ | ホーム | G07〜G08 |
| `adventure/event/{nodeId}` | 地点イベント・報酬 | マップ | G07、G12 |
| `adventure/dialogue/{sceneId}` | 初読または読み返し | 地点、旅の物語 | G09 |
| `adventure/battle/{sessionId}` | 第1章の戦闘 | 地点、中断からの再開 | G07、G12 |
| `adventure/menu/{section}` | メニュー、世界、持ち物、物語 | マップ | G11 |
| `adventure/chapter2` | 保存地点の会話または戦闘 | 港町、世界地図 | G10 |
| `companions` | 所持おともと代表選択 | タブ | C01〜C02 |
| `inventory` | アイテムと使用 | おともタブ、設定 | C10、C14 |
| `gacha` | 6種類の一覧 | ホーム | C03〜C08 |
| `gacha/{type}` | 支払い・抽選・演出・結果 | 一覧、チケット | C03〜C08 |
| `collection/{section}` | おとも図鑑、称号 | ホーム | C09、C11 |
| `missions/{category}` | 日次・週次・通常 | ホーム | C12 |
| `loginBonus` | 報酬と一覧のシート | 起動後、ホーム | C13 |
| `friends/{section}` | 一覧、申請、追加 | ホーム、設定、通知 | S01〜S04 |
| `ranking/{category}` | ランキング | ホーム | S05 |
| `league` | リーグ、結果、ルール、報酬 | ホーム、設定、通知 | S06 |
| `league/challenge/{opponentId}` | 挑戦準備シート | リーグ参加者 | S07 |
| `league/invitations` | 招待と履歴 | リーグ、通知 | S08 |
| `battle/{battleId}` | 対戦プレイ | 挑戦開始、招待承諾 | S07〜S08 |
| `battle/{battleId}/result` | 対戦結果 | 対戦後、通知 | S07〜S08 |
| `guild/entry` | 所属分岐、検索、加入、作成 | ホーム、設定 | S09 |
| `guild/{guildId}` | ギルドホームと各タブ | 所属分岐、通知 | S09、S11〜S12 |
| `guild/{guildId}/manage` | 管理とメンバー操作 | ギルド | S10 |
| `guild/{guildId}/battle` | ギルドボス戦 | ギルド | S11 |
| `raid/{raidId}` | ゲリラロビー | 学習モード | S13 |
| `raid/{raidId}/battle` | ゲリラ戦闘と結果 | ロビー | S13 |
| `premium` | 案内・商品・復元。開始元と任意topicId | 設定、分析、復習、結果 | O01〜O03 |
| `settings` | 設定 | タブ | O07〜O13 |
| `settings/notifications` | 通知種別と許可状態 | 設定、初回案内 | O06〜O07 |
| `settings/account` | 連携、復元、引き継ぎ | 設定 | O08 |
| `settings/transfer/{step}` | 保存、確認、適用、結果 | アカウント | O08 |
| `settings/deleteAccount` | 削除確認、再認証、処理状態 | 設定 | O09 |
| `updates/{updateId}` | 更新情報または履歴 | ホーム、設定 | O11 |
| `support/{page}` | 規約、プライバシー、ヘルプ、問い合わせ | 設定、機能内ヘルプ | O12 |

`review/{exam}` と `review/home` などの名前が衝突しないよう、実装では型付きのルートまたは個別の識別子を使う。表のパスをそのまま外部URLとして公開しない。

## 通知からの遷移

既存の通知種別は [AppNotificationRouter](../../App/PushNotificationService.swift) と [Cloud Functions](../../../functions/index.js)を基準にする。

| 通知のtype | 遷移先 | 不足・失効・条件不成立時 |
| --- | --- | --- |
| `initial_learning` | `home` から当日の学習を選択 | UID不一致は開かない。完了済みならホーム |
| `review_due` | `reminderKind=quick_quiz` は当日の3問。それ以外は利用可能な復習 | 通常版は現行と同じ今日の学習へ。開発版で利用可能な場合のみ予定復習へ |
| `friend_request` | `friends/requests` | 既に処理済みでも一覧を表示 |
| `battle_invite` | `league/invitations` | 失効済みは状態を表示し、参加させない |
| `battle_result` | `battle/{battleId}/result` | ID欠落・権限なし・削除済みはリーグ |
| `weekly_league_warning` | `league` | 現在シーズンを取得 |
| `weekly_league_result` | `league` の確定結果 | 対象がなければ現在リーグ |
| `guild_reward`、`guild_raid_started` | 所属中の `guild/{guildId}` | 脱退済みは `guild/entry` |
| 未知のtype | ホーム | 任意のURLや画面名として実行しない |

起動直後は認証・初回案内が終わるまで目的地を保留する。通知のデータを鵜呑みにせず、対戦・ギルド・結果へのアクセスを現在のUIDで再確認する。二重タップは同じ画面を重ねない。学習中は中断確認を出し、現在の回答を保存してから移る。

## 戻る操作と復元

| 状態 | Androidの戻る操作 | 再起動したとき |
| --- | --- | --- |
| ダイアログ・設定・詳細シート | 一番上の表示を閉じる | 確認ダイアログは自動再実行しない |
| 通常の子画面 | 開始元へ戻る | 画面IDだけでなく対象データの存在を確認 |
| ホーム以外のタブの先頭 | ホームへ戻る | 最後のタブは復元可能。通知目的地を優先 |
| ホームの先頭 | OSの通常の終了・背景化 | 起動処理を経て記録を読み直す |
| 通常演習・初回・日次・復習 | 中断確認→保存→開始元へ | 保存対象のセッションだけ続きから。古い日次セッションは翌日出題へ切替 |
| 第1章・第2章の戦闘 | 中断操作として保存 | 問題順、解説表示、HPを復元し、攻撃を再適用しない |
| ダンジョン・対戦・協力戦 | 機能に応じた退出確認 | 最新のサーバー状態を確認。終了済み対戦をローカルだけで再開しない |
| ガチャ確定待ち・報酬受取待ち | 画面を閉じても処理記録を維持 | 同じ操作IDの結果を照会し、引き直さない |
| 広告・購入・外部ブラウザ | SDKまたはOSの操作に従う | 戻り値と保存状態から一度だけ続行 |
| 引き継ぎ適用中・削除処理中 | 一括書込の途中で成功表示しない | 処理IDから状態を再取得 |

画面回転・ウィンドウ変更・バックグラウンド復帰を新しい学習開始として扱わない。タイマーは表示更新回数ではなく、保存された期限と機能ごとの停止条件から計算する。

## 遷移の受入確認

1. 初回起動から3問→名前登録→操作案内→通知案内→ホームまで、完了・スキップ・切断を確認する。
2. 5タブとホームの各入口から往復し、同じ画面を別入口から開いても保存・無料枠が共通であることを確認する。
3. 解説表示中・広告表示中・結果表示中の背景化で、次の問題へ飛ばず、報酬が二重にならないことを確認する。
4. 第1章のイベントシート→会話→戦闘→結果、および港町→第2章を確認する。
5. 通知の全typeについて、コールド起動、アプリ使用中、失効データ、別UID、初回体験中を確認する。
6. 購入取消・保留・復元、Apple認証取消・既存UID発見、引き継ぎ失敗から元の画面へ戻れることを確認する。
