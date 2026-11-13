# Android版の保存と引き継ぎ仕様

同じFirebase UIDのユーザーがiOSとAndroidで既存クラウドデータを利用でき、端末内にある学習記録と冒険進行も明示的に引き継げる構成を設計する。通常の記録保存、複数端末からの共有データ操作、端末変更時の引き継ぎは、それぞれ別の処理として扱う。

「現状」は2026年10月13日の[基準コード](README.md)で確認した保存方式。「新設」は今回の設計案であり、現在のFirebaseにそのパスやAPIがあるという意味ではない。

## 保存の基本方針

1. Firebase AuthenticationのUIDをアカウント識別子とする。端末ID、表示名、メールアドレスをデータの所有者キーにしない。
2. Androidの問題、回答途中、誤答、復習予定、冒険セーブ、未送信処理はRoomへ保存する。音・初回案内・表示設定はDataStoreへ保存する。どちらもアカウント依存の項目にはUIDを含める。
3. Firebaseの既存パスと項目名は互換層で読み書きする。画面表示名やAndroidのクラス名へ置き換えない。
4. 端末への保存成功とサーバーへの反映成功を区別する。学習は端末保存後に継続できるが、残高や共有ボスHPはサーバーの確定前に成功表示しない。
5. 同じ操作を再送しても結果が増えない操作IDを使う。画面再生成や再起動で新しい操作IDを作らない。
6. データ引き継ぎで、残高・アイテム・対戦結果・報酬受取済み状態を古い端末の値へ戻さない。

## 現在のクラウド保存

パスの大小文字、`storys` 等の綴りを含めて互換性の対象とする。`{uid}`、`{id}` は実際の識別子を表す。

| データ | 現在の主な保存先 | Androidでの扱いと引き継ぎ | 根拠 |
| --- | --- | --- | --- |
| 認証 | Firebase Authの匿名・Apple連携 | 同じ連携先から同じUIDへ戻る。認証情報を独自JSONに保存しない | [認証][auth]・[連携][account] |
| 名前・レベル・経験値・コイン・能力・称号・アイテム | `users/{uid}`。`userName`、`level`、`experience`、`userMoney`、`userHp`、`userAttack`、`titles`、アイテムrawValue等 | クラウドを正とする。端末引き継ぎの上書き対象外 | [認証][auth] |
| 解説表示設定と既存案内状態 | `users/{uid}/userFlag`、`tutorialNum` 等 | `userFlag=0` は解説表示、1は非表示という現行対応を維持。Android内の設定はキャッシュとして扱う | [演習設定](../../Modal/ModalView.swift)・[認証][auth] |
| 所持おとも | `users/{uid}/avatars/{avatarKey}` | 元のキーと名前・能力・所持数・`usedFlag`を維持。再生成して重複させない | [認証][auth]・[おとも][companions] |
| ログイン日数・受取日・報酬記録 | `users/{uid}` の `loginCount`、`lastLoginDate`、`rewardGrantReceipts/{receiptKey}` 等 | 残高と同じ受取処理で確定。OS間で共通 | [認証][auth]・[報酬表][login] |
| ダンジョン | `storys/{uid}` の `position`、`stamina`、`lastActiveTime` 等 | 現在階と残量を再取得。`users/{uid}/story` と混同しない | [ダンジョン][dungeon]・[認証][auth] |
| 問題別・日別の学習実績 | `rates/{uid}/{quizType}`、`rates/{uid}/_analysisDays/{day}/{quizType}`、`answers/{uid}/{quizType}/{day}` | 既存分野名と日付形式を維持。バックアップから累計を加算し直さない | [成績保存][rates]・[分析][analysis-service] |
| 資格別のクラウド誤答 | `IncorrectITAnswers`、`IncorrectInfoAnswers`、`IncorrectAppliedAnswers`、`IncorrectESAnswers`、`IncorrectITStrategyAnswers` の各 `{uid}/{id}` | 対応資格の端末記録と照合して表示。クラウドだけでは無料ユーザーの全誤答を復元できない | [誤答][incorrect]・[IT復習][it-review] |
| 共通の復習予定・克服済み・復習活動 | `IncorrectAnswers/{uid}/{id}`、`MasteredAnswers/{uid}/{id}`、`ReviewActivity/{uid}/{day}` | 旧形式を読み込み、端末の新しい記録を古い通信結果で戻さない | [復習予定][review-schedule] |
| 苦手克服コース | `users/{uid}/weaknessCoursesV1` の `progress`、`freeClaim`、`importedSourceIDs` | 既存のテーマ単位差分同期を維持。途中セッションはこのパスにはない | [コース保存][course-store]・[コース仕様][course-readme] |
| 個人ミッション | `missions/{uid}` | 定義、進捗、達成・受取済み、リセット日時を復元 | [ミッション][missions] |
| フレンド関係・申請・コード | `friends`、`friendRequests`、`sentFriendRequests`、`friendCodes`、`users/{uid}/friendCode` | 既存UIDの関係と索引を再利用 | [フレンド][friends] |
| あいさつ・応援・助っ人・紹介 | `friendGreetings`、`friendCheers`、`friendCheerHistory`、`helperUsage`、`helperThanks`、`helperHistory`、`referralInvites` | 日別制限と受取履歴を共有。選択中助っ人のメモリ状態とは分ける | [フレンド][friends]・[サーバー][functions] |
| リーグ戦 | Firestoreの `rankedLeaguePlayers/{uid}`。クライアントは認証済みの `rankedLeague` APIを使用 | 累積LP、ランク、最後の対戦結果、直近の防衛戦での減点を取得する。未終了の対戦が残っている場合は、ロビーを開いた時点で途中離脱による敗北を確定する | [リーグ][league]・[サーバー][league-server] |
| 旧週間リーグ報酬 | `leagueResults/{uid}/{season}` と `users/{uid}/leagueRewardClaims` | 確定済み報酬を `rankedLeague` APIで1度だけ受け取る | [サーバー][league-server] |
| ギルド | `userGuild/{uid}`、`guilds/{guildId}`、`guildIndex`、`guildInviteCodes` | 所属・権限・共有HP・ミッション・成長・報酬を共用 | [ギルド][guild] |
| ゲリラボス | `activeRaid` | 現在のボスと参加状態を取得。端末バックアップで過去のボスを復元しない | [ゲリラ][raid] |
| 通知トークン | `pushTokens/{uid}/{tokenHash}` | Android端末で新しく登録。iOSトークンはコピーしない | [通知][push] |
| 通知の希望設定 | `notificationPreferences/{uid}` | 種別・通知時刻・タイムゾーンを共有。OS許可は端末別 | [通知][push] |
| 課金ライフサイクル | `subscriptionLifecycle/{originalTransactionID相当}` 等のサーバー記録 | 現状はApp Store由来の記録。Androidの会員権利と同一視しない | [課金][billing]・[サーバー][functions] |

既存処理にはクライアントからの直接書込とトランザクションが混在する。たとえばログイン報酬とガチャは `users/{uid}` のトランザクションを使うが、すべての機能がサーバーAPI化されているわけではない。

## 現在の端末内保存と移行対象

| データ | 現在の保存キーまたは形式 | Androidの保存 | 端末変更時の扱い |
| --- | --- | --- | --- |
| 第1章の冒険 | UserDefaults `storyAdventure.progress.v1.{base64(accountID)}` のCodable JSON | `AdventureSave(uid, chapterId, schemaVersion, payload)` | 引き継ぎ対象。地点・HP・鍵・回復薬・既読・途中戦闘を保存 |
| 第2章 | `storyAdventure.chapter02.v1.{base64(accountID)}` | 同上、章を分離 | 引き継ぎ対象。場面・ページ・HP・途中戦闘を保存 |
| ダンジョンのブースト | `story.dungeon.boosts`。キーにUIDなし | UID別の `DungeonLocalState` | 所有UIDを確定できるものだけ対象。曖昧な旧値は自動移行しない |
| 直近のダンジョン戦闘 | `story.dungeon.battleSnapshot`。キーにUIDなし | UID別の `DungeonLocalState` | 完全な途中戦闘セーブとは扱わない。参考情報として保存し、戦闘再実行に使わない |
| 期間付きブースト | `rewardAcquiredDate`。キーにUIDなし、Date値 | UID別の有効期限 | 所有者確認後の期限だけ移行。移行時から期間を延長しない |
| 資格別誤答 | Application Supportの `ITQuizReviewCache/{safeUserId}.json` | `IncorrectQuestion` | 無料分を含め引き継ぎ対象。本文・選択肢・正解・解説・資格・履歴を維持 |
| 復習予定と克服状態 | `localReviewSchedule.v1.{uid}` | `ReviewProgress` | 引き継ぎ対象。単純に誤答一覧から作り直さない |
| 復習日数と当日活動 | `localReviewDays.v1.{uid}`、`reviewDailyActivity.v1.{uid}` | `ReviewDay`、`ReviewActivity` | 引き継ぎ対象。同じ日・同じ活動の重複を除く |
| 無料復習の使用済み枠 | `reviewAllowance.v1.{uid}` | `ReviewAllowance(uid, dayKey, questionKey)` | 引き継ぎ日に有効な分を統合。移行だけで残り回数を回復させない |
| 今日の復習・今日の3問 | `dailyReviewState.v1.{uid}`、`dailyQuickQuizState.v1.{uid}` | `DailySession` | 同じ日付なら固定した問題と回答済み集合を移す。日付が変わっていれば過去記録とする |
| テーマコース | `weaknessCourses.v1.{uid}` | `CourseProgress`、`CourseSession` | クラウド進捗を同期したうえで移行。途中セッションは同じ問題と開始時進捗が復元できる場合のみ再開 |
| 初回学習計画 | `initialLearning.plan.v1.{uid}` | UID別の計画 | 引き継ぎ対象。古い翌日通知を再予約しない |
| 初回案内のフラグ | `hasSeenTutorial`、`onboarding.*`、`growth.analytics.initialDiagnosticCompleted` 等 | DataStoreとUID別進捗へ整理 | 学習完了は移行。OS許可の案内履歴は端末別 |
| 設定・既読・表示回数 | 音・更新既読・おすすめ抑制等 | DataStore | 移せるユーザー設定だけ対象。iOSの更新既読・広告表示回数はコピーしない。解説設定はクラウドの `userFlag` を参照 |
| 選択中の助っ人、開いているモーダル等 | メモリ状態を含む | 必要な同一端末セッションのみ永続化 | 他端末へは移さない。助っ人の当日利用済み状態はクラウドを尊重 |
| Firebase認証、通知トークン、StoreKit取引、開発者設定 | SDK管理またはOS・開発専用 | SDKと端末が管理 | 引き継ぎファイルの対象外 |

根拠：[第1章保存][adventure-save]、[第2章保存][chapter2-save]、[ダンジョン][dungeon]、[誤答保存][incorrect]、[利用枠][review-access]、[今日の復習][daily-review]、[今日の3問][quick]、[コース保存][course-store]、[初回体験][initial]。

## データ形式の互換契約

### 識別子とコンテンツ

- ITパスポートの `it.` で始まる固定問題IDを再発行しない。4問題集の844エントリと、内容重複を除いた841問を区別する。
- 他資格の問題は、移植時に既存の内容・選択肢順・正解から対応マニフェストを作る。表示順や翻訳後の文面だけをキーにしない。
- 既存の日次問題キーは、問題文・選択肢・正解番号をU+001Fで結合している。移行時に照合用の旧キーを残す。文字列の正規化を無断で変更しない。
- `QuizLevel.description`、資格カテゴリ、モンスターID、宝箱ID、テーマID、報酬キー、アイテムrawValueは既存値を保存する。
- 問題の版を `contentVersion` で管理する。現行版にない問題と独自の解説は、IDだけでなくスナップショットを保持する。正解番号は0始まりとし、選択肢の範囲を検証する。
- Firebaseが空の辞書・配列を削除した場合、仕様上空でよいフィールドは空として復元する。欠損してはいけないUID・バージョン・正解番号まで既定値で埋めない。

### 日時と日付境界

**既存形式を一律にUnixミリ秒だと解釈しない。** 新設するデータではUnixミリ秒の整数を採用し、旧形式は型別の変換処理を通す。

| 対象 | 現状の表現または境界 | Androidでの契約 |
| --- | --- | --- |
| 通常の復習予定、通知更新、対戦の作成日時等 | Unixミリ秒 | `Long`で扱う。文字列や浮動小数へ不要に変換しない |
| `lastLoginDate`、ダンジョンの `lastActiveTime`、一部の戦闘情報 | Unix秒 | 互換層でミリ秒と区別する |
| `JSONEncoder()` のDate既定値を使うコース・端末JSON | 2001年1月1日UTCからの秒 | 旧Date値は `(value + 978307200) × 1000` でUnixミリ秒へ。既存 `weaknessCoursesV1` へ書くときは逆変換 |
| ミッションのリセット保存値 | ISO 8601文字列 | オフセットを含めて解析し、既存書込形式を維持 |
| 今日の問題・無料復習枠・学習集計 | 端末のローカル日付を使う箇所がある | 当面は既存仕様を維持。新設セッションは `dayKey` と `timeZoneId` を保存 |
| フレンド操作 | 現行はローカルタイムゾーンの `yyyyMMdd` | iOS互換を維持。UTCの日付へ勝手に置換しない |
| 個人ミッション | 現行は端末Calendarの日次・月曜週次 | ギルド・リーグの境界とは分ける |
| リーグ戦 | LPは期間でリセットされず、防衛敗北で減る | 同じランク基準と現在のLPをサーバーから取得 |
| ギルドの日次と週次 | 日本時間5時で日付、月曜5時で週が変わる | リーグとは別の計算関数を使う |

Dateの変換は基準環境で `Date(timeIntervalSince1970: 978307200)` が `JSONEncoder` により `0` と保存されることを確認した。既定のDate戦略はAppleの[JSONEncoder資料](https://developer.apple.com/documentation/foundation/jsonencoder/dateencodingstrategy-swift.property)にも記載されている。根拠：[コースCodec][codec]、[復習予定][review-schedule]、[認証][auth]、[個人ミッション][missions]、[リーグ][league]、[ギルド][guild]。

## Androidの保存層

| 保存単位 | 主キーの設計 | 保存内容と用途 |
| --- | --- | --- |
| `QuestionCatalog` | contentVersion＋questionId | 同梱問題と旧IDの対応。ユーザーデータとは分離 |
| `LearningSession` | uid＋sessionId | 種別、出題順、開始元、現在問、解説表示、タイマー条件、完了状態 |
| `AnswerEvent` | uid＋sessionId＋questionOrdinal | 選択回答・正誤・回答時刻。一度受け付けた回答を識別 |
| `IncorrectQuestion`、`ReviewProgress` | uid＋category＋questionKey | 誤答本文、予定、克服、更新元、旧ID |
| `DailySession`、`ReviewAllowance` | uid＋dayKey＋activity | 今日の問題集合・回答済み・無料枠 |
| `CourseProgress`、`CourseSession` | uid＋topicId／sessionId | テーマ進捗、無料テーマ、途中回答 |
| `AdventureSave` | uid＋chapterId | 章ごとの完全なゲーム状態と保存形式の版 |
| `DungeonLocalState` | uid | 所有者の分かるブースト等。共有の階・スタミナはサーバーから取得 |
| `PendingOperation` | uid＋operationId | 未送信・送信中・結果不明・確定・拒否・要確認と、再試行に必要な入力 |
| `AppliedTransfer` | uid＋transferId | 適用済みの引き継ぎID、チェックサム、適用日時 |
| 設定 | DataStoreの端末設定とUID別設定 | 音、解説、初回案内、同期表示、画面状態 |

回答受付時は、回答、問題の進捗、誤答・復習、使用済み無料枠、必要な未送信処理を1つのRoomトランザクションで保存する。その後に画面を進める。画面の状態復元だけに依存しない。

新規のオフライン端末では `guestInstallationId` を別領域の識別子として使用する。オンライン化で新しい匿名UIDを作れた場合は、未所属のゲスト記録だけを一度移す。既存アカウントへのログイン時は自動合算しない。現行iOSにある `local-guest` と `__local_guest__` を、実ユーザーのUIDとみなさない。

## 同期と再送

### 通常の保存

ローカル保存→未送信処理の記録→認証・接続確認→送信→サーバー結果の確認→確定の順とする。操作IDと送信内容は最初の保存時に固定する。確認応答が途切れた場合は「結果不明」とし、同じ操作IDの結果を照会する。

Firebaseの永続キャッシュだけでは、アプリ再起動をまたぐトランザクション保存を保証できない。必要な処理をRoomにも保持する。[Firebase公式](https://firebase.google.com/docs/database/android/offline-capabilities)

| データ種別 | 同期規則 |
| --- | --- |
| プロフィール設定 | 変更したフィールドだけ更新。読んだ `users/{uid}` 全体を保存し直さない |
| 所持品・コイン・ガチャ | 残高と付与物と操作受領記録を同じトランザクションで確定。オフラインで支払い済みとしない |
| 報酬 | 既存の章・地点等の冪等キーを維持。画面の表示回数を受取条件にしない |
| 学習実績 | 同じ回答・セッションの重複送信を除外して集計。新設APIから既存 `rates` と `answers` を更新する場合は受領記録と整合させる |
| 復習 | 問題単位で更新。克服による除外を古い誤答コピーで取り消さない。新たな誤答だけ再開理由にする |
| コースV1 | 現行のテーマ別更新日時・先に選んだ無料テーマ・取込済みIDの規則を維持。端末時計差への厳密な耐性は現行V1にはない |
| 対戦・レイド・リーグ | 対象IDと現在状態をサーバーで再確認。確定済み・失効済みへの遅延回答を拒否または照会結果として扱う |
| 冒険セーブ | 同一端末で即保存。初回設計では端末間の常時同期を行わず、後述の明示的引き継ぎで移す |

### 操作IDと原子性

新設する操作APIでは、認証済みUID、`operationId`、`operationType`、`schemaVersion`、`payload` を受け付ける。UIDは入力値ではなく認証から決定する。同じIDと同じ内容には同じ結果を返し、同じIDに異なる内容が来たら拒否する。

所持品操作の新設受領記録は `users/{uid}/operationReceiptsV1/{operationId}` とし、残高・アイテム・おとも変更と同じ `users/{uid}` のトランザクションに含める。既存の報酬キーがある処理はそれを利用し、別台帳に置き換えて再付与しない。

複数パスにまたがる学習集計は、受領記録だけ先に確定しない。実装案は受領状態を含むトランザクション境界を設けるか、操作ごとの不変イベントから冪等な集計を行う方式とする。方式選択は処理量を計測して確定し、途中失敗の再実行試験を必須とする。

現行iOSのすべての更新に操作IDが付いているわけではない。Androidに新方式を入れただけで旧iOSの全操作まで一度限りになるとは保証しない。共有残高・ガチャ・報酬の各経路は、既存トランザクションとの共存を確認し、必要な箇所だけiOS側も更新する。

### アカウント切替

1. 新しい操作の開始を停止し、進行中の端末状態を旧UIDで保存する。
2. listener、ViewModel、バックグラウンド送信処理を旧UIDから切り離す。
3. 送信中の処理はUIDと世代番号で照合し、遅い応答を新しい画面へ反映しない。
4. 新UIDのローカル領域とクラウドデータを読み込む。旧UIDのキューは旧UIDで再認証したときだけ送信する。
5. 旧UIDに紐づく端末の通知トークンを解除し、新UIDへ登録する。

一時的なクラウド読込失敗や空キャッシュを「ユーザーが存在しない」と解釈して初期値で上書きしない。

## アカウント連携と復元

| ケース | 操作と結果 |
| --- | --- |
| 新規ユーザー | 匿名UIDで開始。連携は後から可能 |
| 未使用のAppleアカウントを現在UIDへ連携 | `link` を使いUIDを維持。新しいUIDを作り直さない |
| 同じApple連携で別端末へログイン | 既存UIDを復元し、クラウドのプロフィール・所持品・交流等を取得 |
| Appleアカウントに別UIDが既にある | 元端末の記録と既存アカウントへ切り替える結果を表示し、ユーザーが選ぶ。合算しない |
| Apple連携せず元端末を紛失 | 匿名UIDのデータを新規端末から自動復旧できるとは案内しない |
| Googleログイン | 追加候補。追加する場合も同じUIDへの連携が原則で、メールアドレス一致だけでは統合しない |

AndroidのApple認証にはFirebaseとApple側のサービス設定が必要。iOSのApple認証と同じユーザーへ解決する構成を確認し、実機でUID一致を試験する。[Firebase公式](https://firebase.google.com/docs/auth/android/apple)

## 端末内データの引き継ぎ

### 利用者の操作

旧端末の「設定→アカウントと引き継ぎ→引き継ぎデータを保存」で、ログイン連携と同期を確認して保存する。新端末では同じ連携アカウントでログインし、保存日時・保存元・章の進行・学習記録数を確認して適用する。

対象は、冒険の章別セーブ、端末内誤答・復習・克服、日次学習、無料枠、初回学習完了、互換なコース状態と設定。クラウド管理の残高・アイテム・レベル・共有進行・報酬受領記録は、最新値を再取得する。

初回Android公開でこの引き継ぎを提供するには、旧端末となるiOS側に保存機能を追加したバージョンが必要。未対応のiOS版でも既存クラウドデータは復元できるが、その端末にしかない記録は移らない。常時の複数端末同期、別UID間の統合、進行中の対戦・レイドの転送は対象外。

### 新設する保存先と形式

| 保存先 | 役割 |
| --- | --- |
| `transferSnapshotsV1/{uid}/{transferId}` | 保存元、スキーマ、サーバー確定時刻、コンテンツ版、各セクションの値・件数・チェックサム・完成状態 |
| `transferHeadsV1/{uid}` | 検証が済んだ最新のtransferIdと世代番号。未完成の保存を指さない |
| Androidの `AppliedTransfer` | どのtransferIdを適用したかを端末に記録 |

スナップショットは作成後に書き換えない。古い端末の時計が新しい保存を上書きしないよう、完成時にサーバーが時刻と世代番号を確定する。内容は学習、冒険の章、コース、設定の単位に分割し、全セクションの検証後にheadを更新する。保持上限とサイズ上限は実データ量を計測して確定し、上限超過は明示エラーにする。

| 必須項目 | 契約 |
| --- | --- |
| `schemaVersion` | 引き継ぎ形式の版。初版は1 |
| `uid` | 認証UIDと完全一致 |
| `transferId` | 保存開始時に発行した一意ID。再送で変更しない |
| `sourcePlatform`、`sourceAppVersion` | iOSまたはAndroidとアプリ版 |
| `contentVersion` | 問題・地図・報酬定義の互換判定に利用 |
| `serverCommittedAtMs`、`revision` | サーバー確定の時刻と順序 |
| `sections` | 種別ごとのschemaVersion、payload、件数、checksum |
| `status` | 作成中・完成・無効。取得対象は完成のみ |

チェックサムは転送破損や欠落の検出用であり、ユーザーが作った進行の正当性を証明するものではない。コイン付与や購入権利の根拠にはしない。

### 保存する手順

1. 現UIDが連携済みであることと接続を確認する。未連携なら連携を案内する。
2. 端末状態を保存し、対象UIDの送信待ちを確認する。結果不明のガチャ・報酬等は結果照会を先に行う。
3. 引き継ぎ対象の一貫したスナップショットを作る。保存中の操作で内容が変わらないよう、短い読取境界を設ける。
4. 内容をアップロードし、スキーマ・件数・必須ID・値の範囲を検証する。
5. 全セクションが確定したときだけ最新headを更新し、「保存完了」と日時を表示する。失敗時は前の完成済みデータを維持する。

### 適用する手順

1. 復元したUIDの最新クラウドデータと完成済みスナップショットを取得する。
2. 対応する保存形式・問題版・章IDであることを確認する。未対応の将来版なら適用せず更新を案内する。
3. 保存元、日時、対象、端末内に残る現在の記録との差を表示する。現在の端末に進行がある場合は、置換される範囲を示して選択してもらう。
4. 現端末に未送信・結果不明の変更がある場合は解消するまで適用しない。コピー同士の比較だけでどちらが新しいと決めない。
5. 現端末の対象記録を復旧用に退避し、Roomの単一トランザクションで全対象と `AppliedTransfer` を保存する。
6. 同じtransferIdの再適用は何も増やさない。途中失敗は元の状態へ戻す。
7. サーバー管理項目を再読込し、章クリアや報酬の表示を既存受領記録と照合する。最後に完了と対象外項目を表示する。

### データ別の競合規則

| 対象 | ルール |
| --- | --- |
| 冒険の地点・HP・戦闘・会話 | 章単位の完全な状態を採用。地点は新しい端末、HPは古い端末という混合をしない |
| 冒険の受取済み報酬 | クラウドの既存受領記録を正とする。ローカルの未受取表示だけでコインを再付与しない |
| 学習記録の端末状態 | 選択した完成済みスナップショットを採用後、現UIDのクラウド記録を通常の互換規則で照合。合算で履歴を二重化しない |
| 克服と新しい誤答 | 更新の根拠と問題IDを保持。新しい誤答があれば再度復習へ、古い取込だけなら克服を戻さない |
| 当日の無料枠 | 同じ日付の回答済み問題集合を統合し、少なくとも両端末の多い方の使用数を維持。日付が異なる過去の枠は当日へ移さない |
| 今日の問題集合 | 開始済みの集合を丸ごと復元。別セッションの一部をつなぎ合わせない |
| コースの無料テーマ | 既存クラウドの確定済み選択を維持。異なるテーマの選択で無料対象を増やさない |
| コースの途中回答 | 開始時のテーマ進捗と問題版が一致する場合だけ復元。不一致なら進捗を維持し、途中セッションは再開しない |
| ダンジョンの階・スタミナ | サーバーの最新値を使用。旧スナップショットで巻き戻さない |
| 有効期限 | 元の期限を維持。引き継ぎによる延長なし |

無料復習枠は現状では端末内・UID別の制限であり、アカウント全体の厳密なサーバー制限ではない。この設計も初回はその性質を維持する。引き継ぎによる単純なリセットは防ぐが、複数端末全体の上限へ変更する場合は別の仕様変更として両OSを更新する。

旧端末を引き続き使うことは可能だが、冒険と端末内記録は分岐し得る。引き継ぎ完了画面に「この端末で続ける」旨と最終保存日時を示す。常時同期済みという表示は行わない。

## 課金の保存と復元

現行iOSの `AppState` はStoreKitの取引と権利を確認する。Cloud FunctionsのApp Storeライフサイクル記録だけで、両OS共通のプレミアム権利が完成しているわけではない。

Androidでは、Playの購入トークンとアプリのUIDの対応をサーバーで管理する。購入トークンをアプリのログ、Analytics、引き継ぎスナップショットへ含めない。

| 状態 | 表示と権利 |
| --- | --- |
| 未確認・確認失敗 | 前回確定状態を維持し、状態が未確定なら広告を出さない |
| 購入保留 | 保留を表示。プレミアムはまだ付与しない |
| 検証済みの有効な購入 | 対応する特典を有効化し、購入確認処理を完了 |
| 更新取消だが有効期限内 | 期限まで特典を維持 |
| 猶予・アカウント保留・期限切れ・返金 | Playで確認した状態と期限から判定。単純なキャンセルフラグだけで判断しない |
| 再インストール・復元 | Playとサーバーの対応を確認し、同じ購入を別UIDへ自動付替えしない |

新設するサーバー側の権利は、ストア、商品、状態、有効期限、最終検証日時を持つ。クライアントに `isPremium=true` を直接書かせない。購入の検証、購入確認、リアルタイム通知による更新を組み込む。[Googleのサーバー連携資料](https://developer.android.com/google/play/billing/backend)、[購入処理資料](https://developer.android.com/google/play/billing/integrate)

初期案はストア別の権利とし、OSをまたぐ特典共有は未決定。共有を採用する場合は、Apple取引とFirebase UIDの対応、両ストアの失効通知、iOS側の会員判定、重複購入を防ぐ案内まで追加する。アカウント削除・データ引き継ぎとストアの契約解約は別の操作として画面で区別する。

## 通知と削除とアクセス制御

AndroidのFCM登録には `platform=android`、パッケージ識別子、アプリ版、更新時刻を付ける。既存送信処理は共通通知とAPNs設定を持つため、Androidのチャネル・有効期限・タップ先を追加して確認する。OSの通知許可と広告同意は新しい端末で取得し直す。

現行の `deleteUserAccount` は主に `users/{uid}` を削除し、Apple連携時には認証削除も呼ぶ。別ルートの誤答・通知・フレンド等を網羅する削除仕様としては扱わない。Androidでは再試行可能なサーバー削除処理を設け、本人の記録、通知、引き継ぎ、交流索引を対象とする。共有対戦やギルドの履歴は、他ユーザーの整合性を維持した削除・匿名化規則を実装前に確定する。

削除開始後は新規書込と未送信処理の再送を止め、削除処理IDで完了を確認する。失敗時は処理途中と表示し、再認証または再試行へ誘導する。新端末で同じUIDの削除済みデータをバックアップから再作成しない。

新しい個人パスは本人だけが読め、検証が必要な受領記録・購入情報・引き継ぎ完成処理はサーバーだけが確定できるようにする。[コースREADME][course-readme]には2026年10月4日時点のルートread/write許可に関する記録がある。現在の本番ルールを再確認し、上位の許可が子パスの制限を無効にしない構成で、既存クライアントとの互換試験を行う。本資料は本番ルールを変更していない。

## 必要な変更と導入順序

| 対象 | 必要な作業 |
| --- | --- |
| 共通コンテンツ | 問題・敵・報酬・テーマのIDと版、Swiftからの抽出、互換fixture |
| Android | Room・DataStore・互換Codec、UID分離、処理キュー、認証、各画面、引き継ぎ保存と適用 |
| iOS | 端末内データの引き継ぎ書出しと適用、UIDのない旧値の扱い、必要箇所の処理ID、保存・完了画面 |
| サーバー | 引き継ぎの検証と確定、操作結果照会、Play購入検証と通知、削除処理、アクセス制御 |
| 運用設定 | FirebaseのAndroid登録、Appleサービス設定、Android広告枠、Play商品と署名、通知設定 |

導入は、追加の保存先・読込互換・サーバー処理→対応iOS版→Android内部テスト→両OSの互換確認→公開の順を基本とする。既存パスは一括改名しない。引き継ぎ適用機能を停止できる設定を設けても、既存ローカルセーブと通常学習が失われないようにする。

## 保存と引き継ぎの受入ケース

| ID | 操作 | 期待結果 |
| --- | --- | --- |
| P01 | 初回オフラインで3問を解き、オンライン化 | 回答を保持し、ゲスト記録を新規匿名UIDへ一度だけ帰属 |
| P02 | 匿名UIDへApple連携 | UIDと全クラウド記録を維持 |
| P03 | 既存別UIDのAppleアカウントを選ぶ | 切替確認があり、残高・誤答・冒険を自動合算しない |
| P04 | 旧iOSからAndroidへログイン | クラウド項目を復元し、未移行の端末項目を完了済みと表示しない |
| P05 | 対応iOSで保存後、Androidに適用 | 章ごとの進行、誤答、復習予定、当日枠が対応表どおり復元 |
| P06 | 同じtransferIdを2回適用 | コイン・アイテム・学習回数が増えない |
| P07 | 引き継ぎ保存または適用の途中で強制終了 | 完成済みheadまたは適用前の端末状態を維持し、半端な状態を表示しない |
| P08 | 現端末に未送信・結果不明の操作がある | 解消前に引き継ぎで上書きしない |
| P09 | ガチャ確定直後に通信を切断して再起動 | 同じ操作を照会し、二重消費も引き直しもない |
| P10 | 取得済み宝箱を古い冒険セーブから再訪 | クラウド受領記録により二重付与しない |
| P11 | 無料5問の途中で入口変更・再起動・引き継ぎ | 当日の使用済みを保持。別テーマ練習で問題復習の枠を消費しない |
| P12 | iOS Date値0、Unix秒、Unixミリ秒、ISO文字列を読む | 同じ時刻へ変換し、コースV1への書戻しも往復一致 |
| P13 | 日付変更・海外タイムゾーン・日本時間月曜4時と5時 | 学習・対戦・リーグ・ギルドそれぞれの境界で処理 |
| P14 | アカウント切替直後に旧UIDの通信応答が返る | 新UIDへ記録・報酬・画面状態を反映しない |
| P15 | 購入保留→後日成立、返金、再インストール | サーバー検証状態と一致し、未確認で誤って広告を表示しない |
| P16 | 削除途中に終了し、再起動 | 再送を停止したまま削除処理を再確認。古い保存を復活させない |
| P17 | 将来版・未知の問題・破損セーブを適用 | 無理に初期化せず、現在の記録を保持して適用不可を表示 |
| P18 | iOSとAndroidが同じ日に報酬受取・対戦・ギルド攻撃 | 共有データの原子性と既存クライアント互換を確認 |

検証には個人データを含まないfixtureとFirebase Emulatorを使い、実アカウントは内部テスト用のものに限定する。既存の [Tests](../../Tests) にある冒険・第2章・復習・初回体験・日次学習の期待値を、両OSの共通契約の出発点にする。

[auth]: ../../Managers/AuthManager.swift
[account]: ../../Modal/AccountLinkView.swift
[companions]: ../../User/AvatarList.swift
[login]: ../../App/LoginBonusConfig.swift
[dungeon]: ../../Story/StoryView.swift
[rates]: ../../Managers/RateManager.swift
[analysis-service]: ../../Quiz/LearningAnalyticsService.swift
[incorrect]: ../../Quiz/QuizList/QuizIncorrectAnswerListView.swift
[it-review]: ../../Quiz/QuizList/QuizITIncorrectAnswerListView.swift
[review-schedule]: ../../Quiz/ReviewScheduleService.swift
[course-store]: ../../Quiz/WeaknessCourseStore.swift
[course-readme]: ../../Quiz/README-WeaknessCourses.md
[missions]: ../../MissionManager.swift
[friends]: ../../Managers/FriendManager.swift
[functions]: ../../../functions/index.js
[league]: ../../Ranking/RankedLeagueService.swift
[league-server]: ../../../functions/ranked-league.js
[guild]: ../../Managers/GuildManager.swift
[raid]: ../../Guerrilla/GuerrillaManager.swift
[push]: ../../App/PushNotificationService.swift
[billing]: ../../Subscription/SubscriptionView.swift
[adventure-save]: ../../Story/AdventureProgress.swift
[chapter2-save]: ../../Story/ChapterTwoProgress.swift
[review-access]: ../../Quiz/ReviewAccessPolicy.swift
[daily-review]: ../../Quiz/DailyReviewStore.swift
[quick]: ../../Quiz/DailyQuickQuizStore.swift
[initial]: ../../App/InitialLearningFlow.swift
[codec]: ../../Quiz/CourseCloudCodec.swift
