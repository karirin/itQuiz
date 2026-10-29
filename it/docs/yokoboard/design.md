# ヨコボード 初回版のアプリ設計

設計日：2026年10月15日。対象は、友人2〜8人が招待で集まり、文字・写真・スタンプを一枚に残す独立したiOSアプリ。仮称を「ヨコボード」、開発時の名前を `YokoBoard` とする。

SwiftUI、Firebase匿名認証、Realtime Database、Cloud Storageを中心に、既存のPetaLog・KazokuBoard・Hitokomaと同じ技術系統で作る。初回版の完了条件は「3人で入室し、写真と文字を貼り、写真にスタンプを付け、一枚の画像として保存できること」。本書の上限値・保存期間・性能値は初期設計値であり、負荷試験と利用テストで調整する。

この資料は現在のワークスペースの開発資料として保存する。実装時は独立したXcodeプロジェクトとFirebaseプロジェクトを用意する。既存アプリのBundle ID、認証ユーザー、本番データ、広告IDは流用しない。

## 1. 既存アプリに合わせる部分

| 確認したアプリ | 実コードで確認できた構成 | 今回に取り入れる部分 |
| --- | --- | --- |
| PetaLog / ShareDiary | SwiftUI、iOS 17、Firebase Auth・Realtime Database・Storage、GroupStore、SafetyStore | 招待制グループ、参加者一覧、写真共有、通報・ブロックの画面導線 |
| familyPalette / KazokuBoard | SwiftUI、iOS 17、同じFirebase構成、SyncBackend、FirebaseBackend、Node.js 22のFunctions | Firebaseとローカル実装の切り替え、認証処理の一本化、監視の開始と解除 |
| Hitokoma | SwiftUI、iOS 17、Swift 6、SwiftData、@Observable、AppServices、写真アップロード処理 | 新規コードの状態管理、依存注入、下書き保存、写真の再送管理 |
| ITクエスト | Node.js 22、firebase-admin、firebase-functions、node --test | Functionsの運用とテストの方法 |

参考コード：

- [PetaLogのグループ管理](/Users/apple/Desktop/ShareDiary/ShareDiary/GroupStore.swift)
- [PetaLogの安全機能](/Users/apple/Desktop/ShareDiary/ShareDiary/SafetyStore.swift)
- [KazokuBoardのFirebase接続](/Users/apple/Desktop/KazokuBoard/KazokuBoard/Core/FirebaseBackend.swift)
- [Hitokomaのサービス構成](/Users/apple/Desktop/Hitokoma/Hitokoma/App/AppServices.swift)
- [KazokuBoardのFunctions依存関係](/Users/apple/Desktop/KazokuBoard/functions/package.json)

既存の大きなStoreを丸ごと複製せず、画面の操作方法と運用を揃え、ボード固有の処理を分離する。

## 2. 採用する技術

| 領域 | 採用案 | 用途 |
| --- | --- | --- |
| 対応OS | iOS 17以上、iPhone優先。iPadでも可変幅に対応 | 縦横の切り替えと複数サイズの表示 |
| 言語・UI | Swift 6、SwiftUI、Observation | 新規Storeは `@MainActor @Observable`。NavigationStackとenumによる画面遷移 |
| パッケージ | Swift Package Manager | Firebase SDKを互換性確認後に固定し、Package.resolvedを保存 |
| 認証 | Firebase Authentication | 初回は匿名認証。設定からSign in with Appleへの連携・アカウント削除 |
| 共有データ | Firebase Realtime Database | ルーム情報、参加者、投稿単位の変更監視、接続状況 |
| 写真 | Cloud Storage、PhotosPicker、ImageIO | 選択、縮小、再エンコード、非公開保存 |
| サーバー処理 | Cloud Functions、Node.js 22、JavaScript | 既存Functionsと揃える。入室、投稿確定、権限、画像処理、削除 |
| ローカル保存 | SwiftData＋Application Support内の写真ファイル | 下書き、未送信操作、送信結果、最近のルーム情報。共有の正本はRTDB |
| 招待 | Universal Links、Firebase Hosting、QRコード | アプリ起動、未インストール向け案内、コード入力 |
| 書き出し | SwiftUI ImageRenderer、必要に応じUIGraphicsImageRenderer、Photos / ShareLink | ボードだけを固定解像度で描画して保存・共有 |
| 運用 | App Check、Crashlytics、最小限のAnalytics、Firebase Emulator Suite | 不正リクエスト抑制、障害調査、同期・権限テスト |
| 写真の事前判定 | Google Cloud Vision SafeSearch | 写真を共有状態にする前の判定。通報・人による確認と併用 |
| 将来の課金 | StoreKit 2 | 背景・フレーム・スタンプセットの買い切りを第一候補にする |

企画案のFirestoreはRealtime Databaseに変更する。既存アプリとの共通性が高く、最大8人・1枚・少数投稿という形なら、投稿ごとの監視とプレゼンスを素直に実装できる。Firestore・独自WebSocket・CRDTを同時導入する必要はない。

Functions、RTDB、Storageは利用可能リージョンを確認し、可能な限り近い場所に配置する。開発環境と本番環境は分離する。依存バージョンは既存のロックファイルを出発点にし、iOS 17・Swift 6・Callableの互換性を実ビルドで確かめて決める。

## 3. 初回版の仕様

| 項目 | 初期設計値・動作 |
| --- | --- |
| ルーム | 1ルーム＝1枚。作成者だけでも利用でき、参加はホスト込み最大8人 |
| ボード | 1600×900の論理座標。画面の向きが変わっても16:9の内容を維持 |
| 投稿 | 合計100個まで。写真は20枚まで。写真に付くスタンプも合計に含む |
| 文字 | 1投稿120文字、付箋・吹き出し、6色、文字サイズ3段階 |
| 写真 | 1枚ずつ選択、長辺1600px以下、変換後2MiB以下。長辺480pxの一覧用画像も作成 |
| スタンプ | 同梱の12種類。単独配置、または写真へのひも付け。素材IDで同期 |
| 配置 | 移動、縦横比を保ったサイズ変更、削除。回転・前後の並べ替えは初回版では省く |
| テンプレート | まっさら、今日の一枚、寄せ書きの3種類。背景と案内文の違いで表現 |
| 招待 | リンク、同じリンクのQR、8桁の英数字コード。有効24時間。ホストは再発行・受付終了できる |
| 保存期間 | 作成から30日。残日数を表示し、閲覧・編集しても自動延長しない |
| 保存 | 3200×1800のJPEG。タイトル・日付の表示を選択できる |
| アカウント | 登録なしで開始。Apple連携で同じUIDを引き継げるようにする |

部屋には最初から「保存期限」と「参加者が画像を保存できること」を表示する。匿名アカウントのまま認証情報を失うと、以前の投稿の所有者として戻れない。初回入室は止めず、設定と初回保存後にApple連携を案内する。連携済み認証情報との衝突は勝手にデータを統合せず、復旧フローで扱う。

公開検索、自動マッチング、手書き、動画・音声、チャット欄、無限キャンバス、共同カーソル、ドラッグ途中の配信、タイムラプス、ストア、広告は後続とする。

## 4. 画面と操作

### 画面遷移

```text
起動 → ニックネーム設定 → ホーム
                          ├ ルームを作る → 名前・背景 → ボード → 招待シート
                          ├ ルームに入る → コード・QR → 入室確認 → ボード
                          ├ 最近のボード → ボード
                          └ 設定 → プロフィール・Apple連携・問い合わせ・削除

招待リンク → 未認証なら初回設定 → 招待確認 → ボード

ボード ├ 文字入力 → 配置プレビュー → 貼る
       ├ 写真選択 → 枠・キャプション → 配置プレビュー → 貼る
       ├ スタンプ選択 → 配置プレビュー → 貼る
       ├ 投稿を選択 → 移動・サイズ・削除・通報・投稿者
       ├ 参加者 → ブロック・ホストの退出処理
       └ その他 → 保存・招待受付・退室・ルーム削除
```

### ホーム

大きな「ルームを作る」と「ルームに入る」、その下に最近のボードを並べる。各行にはタイトル、最終利用日、保存期限を出す。初回の空状態には「ひとりで試す」を置く。接続できないときは既存の下書きを開けるが、新規の共同ルーム作成・入室を成功扱いにしない。

### 横画面のボード

```text
┌─────────────────────────────────────────────────┐
│ 戻る  今日の一枚    参加者3人  接続中    招待  …   │
│                                                 │
│     付箋          写真＋スタンプ                  │
│                           吹き出し               │
│                                                 │
│                                      全体表示   │
│           文字   写真   スタンプ   元に戻す        │
└─────────────────────────────────────────────────┘
```

上部と下部はSafe Areaに収める。ボードは余白のある紙色、投稿者は小さな名前と色で示す。オンライン人数と参加済み人数を区別し、接続済みを「全投稿の保存済み」と同じ意味で使わない。右上のその他に保存と管理をまとめる。

通常時はボードの占有面積を優先する。文字入力時は入力欄・送信ボタン・投稿プレビューを優先した専用編集画面を開き、完了後に配置へ戻る。縦向きは同じボードを全体表示し、拡大・移動・投稿も可能にする。回転を強制せず、初回だけ横向きを案内する。

初期の見た目は紙色 `#F7F4EE`、文字 `#34332F`、アクセント `#E67863`。ダークモード用の配色を別に用意する。装飾色だけで選択・接続・送信失敗を表さず、ラベルと記号を併記する。操作対象は44pt以上を確保し、Dynamic Typeが大きい場合はツールを折り返す。

### ジェスチャーの役割

- 投稿をタップして選択し、選択済みの自分の投稿を1本指で動かす。初回版では未選択のカードをいきなりドラッグしない。
- 空白のドラッグは自分の表示位置を移動。ピンチは自分の拡大率を変更し、全体表示で戻す。
- 投稿のサイズは選択時のハンドルまたはスライダーで変更する。ボードのピンチと競合させない。
- VoiceOver向けに「左へ・右へ・上へ・下へ・拡大・縮小・削除」の操作と投稿一覧を用意する。
- 自動配置は投稿矩形の重なりが少ない候補点を選ぶ。空きがない場合は重なる可能性を示して本人が確定する。
- 表示倍率・スクロール位置・選択中の投稿・入力中の文章は端末内だけに持つ。

## 5. アプリ内の責務

```text
SwiftUI Views
   ↓ ユーザーの操作
RoomStore / BoardStore / ComposerState
   ├ LocalDraftRepository（SwiftDataとローカル写真）
   ├ RoomRepository（招待・入退室）
   ├ BoardRepository（変更監視・操作コマンド）
   ├ PhotoRepository（圧縮・アップロード・取得）
   ├ BoardExportService（ボード専用描画）
   └ SafetyRepository（通報・ブロック）

Firebase実装                  LocalDemo実装
   ├ Auth                     └ プレビューと端末内のお試し
   ├ Functions
   ├ Realtime Database
   └ Cloud Storage
```

`AppServices` が認証とRepositoryを組み立てる。`RoomStore` はホームの一覧、`BoardStore` は開いている1ルームを所有する。FeatureのStoreは生成元から明示的に渡す。編集対象は `SheetDestination` のenumで一つだけ開く。

`BoardStore` は確定済み投稿と、自分の未確定操作を別に保持する。RTDBのイベントを受けたら、投稿IDとrevisionで統合し、ローカルのドラッグ位置を毎回巻き戻さない。画面離脱・アカウント変更で監視を確実に解除し、遅れて届くコールバックはセッションIDを確認して捨てる。

UIViewRepresentableは、SwiftUIだけで拡大・移動の競合を解消できない場合のUIScrollView、および標準の共有・QR読み取りに限定する。描画エンジンや状態管理フレームワークは追加しない。

### 実装時のディレクトリ案

```text
YokoBoard/
  App/                    YokoBoardApp, AppServices, AppRouter
  Core/Models/            Room, Member, BoardItem, BoardCommand, Draft
  Core/Repositories/      Protocols, Firebase実装, LocalDemo実装
  Core/Media/             PhotoProcessor, PhotoCache, BoardExportService
  Core/Sync/              PendingCommandStore, SyncCoordinator
  DesignSystem/           Colors, Typography, ButtonStyles, BoardTokens
  Features/Home/
  Features/RoomEntry/
  Features/Board/          BoardView, BoardViewport, BoardItemView, Toolbar
  Features/Composer/       TextComposer, PhotoComposer, StampPicker
  Features/RoomManagement/
  Features/Settings/
  Resources/              StampAssets, Templates, Localizable
  Tests/                  座標・同期・書き出し・画面テスト
functions/
  index.js                エンドポイント登録
  rooms.js                作成・招待・参加・退出
  commands.js             投稿・権限・revision・冪等性
  photos.js               アップロード予約・判定・URL発行
  safety.js               通報・ブロック・運営対応
  cleanup.js              期限切れ・関連写真・退会
  test/
firebase/                 database.rules.json, storage.rules
hosting/                  招待ページ、AASA、利用規約、問い合わせ
```

## 6. 共有データ

```text
users/{uid}/profile
users/{uid}/roomIndex/{roomId}             自分のルーム索引
users/{uid}/blocks/{blockedUid}            自分のブロック一覧

rooms/{roomId}/meta                       名前・ホスト・背景・期限・状態
rooms/{roomId}/members/{uid}              表示名・色・加入時刻・active状態
rooms/{roomId}/items/{itemId}              公開確定した投稿
rooms/{roomId}/private/bans/{uid}          再入室禁止
rooms/{roomId}/private/commands/{opId}     冪等性の結果
rooms/{roomId}/private/tombstones/{itemId} 削除・復旧確認
rooms/{roomId}/private/counters           投稿数・写真枠・制限値
rooms/{roomId}/private/invite              招待の世代・有効期限・受付状態

presence/{roomId}/{uid}/{connectionId}     接続ごとの在室状態
inviteLookup/{tokenHash}                  サーバー専用の招待索引
uploads/{uploadId}                        サーバー専用の予約・検査状態
reports/{reportId}                        サーバーと運営だけが読む通報
deletionJobs/{jobId}                      削除の進行・再試行
```

ルーム全体には読み取り許可を付けない。`meta`、`members`、`items` の各枝に、在籍と期限・ルーム状態を確認するread条件を付ける。private以下、招待索引、通報、アップロード予約はクライアントから読めない。ユーザーの索引は表示を早くするための投影であり、権限判定には使わない。

```json
{
  "id": "client-generated-uuid",
  "kind": "text",
  "ownerId": "firebase-uid",
  "position": { "x": 0.42, "y": 0.36 },
  "size": { "width": 0.20, "height": 0.15 },
  "zOrder": 12,
  "payload": {
    "text": "またここに行きたい！",
    "style": "sticky",
    "colorId": "butter",
    "fontSize": "medium"
  },
  "revision": 1,
  "createdAt": 1792020000000,
  "updatedAt": 1792020000000,
  "lastOperationId": "operation-uuid"
}
```

このJSONは形式例。日時・IDは実データではない。位置は中心点を0〜1に正規化し、サイズはボードの幅・高さに対する割合。サーバーは有限数であること、最小・最大サイズ、境界内への収まりを検証する。

写真のpayloadは `assetId / aspectRatio / frameId / caption`。永続的なダウンロードURLや画像本体を入れない。スタンプは `stampId` を保持し、写真に付ける場合のみ `parentItemId` と親に対する `anchorX / anchorY / relativeWidth` を持つ。ひも付きスタンプは独立したボード座標を使わない。

スタンプの親は同じ部屋の有効な写真だけ。スタンプを親にする・循環させる操作は禁止する。親写真の移動・拡大時は子の表示位置を再計算する。親削除と全ての子の削除は同じルーム内のトランザクションで確定する。写真の所有者が親を削除すると他の参加者のスタンプも消える旨を削除画面に出す。

## 7. 同期と編集の整合性

### 読み取りと書き込み

読み取りはRTDBのイベント監視を使う。開いている部屋のitemsに対して追加・変更・削除を購読し、ホームは自分の索引とメタデータだけを見る。ボードの画像を同期したり、データベースのルートを監視したりしない。[Firebaseの読み書き](https://firebase.google.com/docs/database/ios/read-and-write)

共有投稿・メンバー・招待の書き込みはCallable Functionsで確定する。クライアントの直接writeは禁止し、presenceだけを狭いRulesで許可する。FunctionsはFirebase AuthとApp Checkを検証したうえで、入力・権限・投稿数・レート・期限を確認する。Admin SDKはRulesを通らないため、同じ検証をサーバーの共通関数にまとめてテストする。[Callable Functions](https://firebase.google.com/docs/functions/callable)

| コマンド | サーバーで行うこと |
| --- | --- |
| createRoom / joinRoom | 招待・ブロック・期限・8人上限を確認し、メンバー登録 |
| applyBoardCommand | 追加・移動・サイズ変更・削除・取り消しを権限とrevision付きで確定 |
| beginPhotoUpload / finalizePhotoUpload | 写真枠の予約、画像の検証と判定、投稿の確定 |
| issuePhotoReadURLs | 参照先を任意指定させず、部屋の投稿から画像パスを解決 |
| rotateInvite / closeInvites / removeMember | ホスト権限を確認し、招待更新・受付終了・退出処理 |
| reportItem / blockUser | 対象の検証、通報作成、ブロック状態の更新 |
| deleteRoom / deleteAccount | 即座にアクセスを止め、関連データの削除をジョブ化 |

### 一回の操作

1. クライアントで `itemId / operationId / baseRevision / payload` を生成し、未送信操作として先に保存する。
2. 自分の画面にプレビューを出して「送信中」と表示する。ここでは他の人には届いていない。
3. Functionsが `/rooms/{roomId}` のトランザクション内で最新の在籍・期限・所有者・revision・上限を確認する。
4. 変更、件数、operationIdの処理結果を同じトランザクションで保存する。画像検査や外部通信はトランザクションの外で行う。
5. 正式な成功応答、または同じoperationIdを持つ確定データの照合で「送信済み」にする。ほかの端末はitemsの変更を受け取る。

初回版の小規模ルームでは部屋を整合性の境界にする。presenceは別の枝に置き、在室更新で投稿トランザクションを競合させない。privateを含むルームのサイズ・再試行回数を測定し、負荷が増えた場合に分割を検討する。

operationIdはユーザーとリクエストのハッシュにひも付ける。同じID・同じ内容の再送には同じ結果を返し、別内容への使い回しを拒否する。結果は24時間保持し、クライアントも24時間を過ぎた操作を自動再送しない。新規投稿は固定itemIdを使い、削除済みIDの墓標をルームの期限まで保持して、遅い再送による復活を防ぐ。ユーザー索引の更新は再試行可能な投影として扱う。

### 移動・競合・元に戻す

- ドラッグ中はローカルのみ。指を離したときに最終座標を1回送る。同じ投稿の未送信移動は最後の座標へまとめ、送信中の操作は差し替えない。
- 自分の投稿は自分が編集できる。ホストは全投稿の移動・サイズ変更・削除ができるが、他人の文章や写真自体を改変しない。
- `baseRevision` が違う場合は競合として拒否する。最新の配置を取り込み、「別の変更がありました」と出す。再適用は本人が選ぶ。
- 切断中にホストが削除・退室させた場合、再接続で古い投稿を復活させない。送れない下書きは本人の端末内へ残す。
- Undoはこの端末・現在のセッションの自分の操作20件まで。保存した逆操作を同じAPIで送る。対象のrevision、親子関係、権限が変わっていれば実行しない。
- 通常削除の復旧可能時間は10分。写真はすぐ読めなくし、復旧待機後に物理削除する。運営削除、ブロックによる管理削除、ルーム削除はUndo対象外。

### 切断と在室表示

状態は `draft → uploading/checking → sending → synced` と `failed` を区別する。通信失敗は再送でき、権限エラー・期限切れ・不適切判定は自動再送しない。

Callable経由の送信はFirebaseのオフラインwriteキューには入らない。SwiftDataのキューが再送を担当し、共有データへの書き込み経路を二重化しない。RTDBのディスクキャッシュは初回版では無効とし、共有ボードの長期オフライン複製を増やさない。オンライン確認できない起動時は下書きだけを復元する。

在室は `.info/connected` と接続IDごとの `onDisconnectRemoveValue` で扱う。切断時処理の登録が成功してから在室を記録し、複数端末は1人に集約する。アプリ復帰時に接続IDを作り直す。Rulesで削除が拒否されるケースに備えてホスト退出処理でも在室を消し、古い記録を清掃する。[Firebaseの接続状態とオフライン動作](https://firebase.google.com/docs/database/ios/offline-capabilities)

## 8. 招待と写真のアクセス

### 招待

リンクは `https://<専用ドメイン>/join/<十分長いランダムトークン>` とし、ホストのQRにも同じURLを入れる。ドメインは実装時に決定する。アプリのAssociated DomainsとHostingのAASAを設定する。[Apple Universal Links](https://developer.apple.com/documentation/xcode/supporting-universal-links-in-your-app)

Firebase Dynamic Linksは2025年8月25日に終了しているため使用しない。未インストールなら案内ページへ進み、インストール後はリンクをもう一度開くか参加コードを入力する。インストールをまたぐ自動引き継ぎは初回版では約束しない。[Firebaseの終了案内](https://firebase.google.com/support/dynamic-links-faq)

8桁コードは紛らわしい文字を除いた暗号学的乱数で生成する。サーバー専用のハッシュ索引で衝突を検出し、短いコードも長いトークンも同じルームの招待世代・期限へ結び付ける。参加はFunctionsだけが行い、コード索引の直接照会を許可しない。失敗はUID・端末・IPなど複数の単位で制限し、App Checkを併用する。初期値はUID当たり失敗5回/10分、投稿確定30回/分とし、再送は二重に数えない。

参加者数は「同時に接続している人数」ではなく在籍activeメンバー数。最後の1枠に2人が入る場合もトランザクション内で8人を超えない。招待の再発行・受付終了・BANを入室確定時にも再確認する。ホストの退室はホスト交代またはルーム削除が必要。

### 写真の扱い

Storage RulesからRealtime Databaseの会員情報を直接参照する設計にはしない。公式に提供される別DB参照はCloud Firestoreへの参照なので、RTDBを使う今回はFunctionsが会員確認を担当する。[Storageの条件付きアクセス](https://firebase.google.com/docs/storage/security/rules-conditions)

1. PhotosPickerで選んだ写真を端末で縮小し、向きを補正してJPEGに再エンコードする。EXIF位置情報を引き継がない。
2. `beginPhotoUpload` が会員・期限・レート・残り写真枠を確認し、アップロード予約を作る。
3. サーバーは一意のstagingパスだけに書ける短命の署名付きアップロード権限を返す。ファイルサイズ制限をかけられるポリシーを使い、任意パスへの指定・上書きを許可しない。
4. アップロード後、Functionsが実バイト数、ファイル形式、デコード可能性を確認して再エンコードする。SafeSearch判定中は本人にだけローカルプレビューを見せる。
5. 許可済み画像とサムネイルを非公開の確定パスへコピーした後、入室権限・予約期限・投稿上限を再確認し、写真投稿を確定する。失敗時は予約を解放し、孤立画像を清掃する。
6. 他の参加者は `issuePhotoReadURLs` で会員確認を受け、60秒で失効する読取URLを取得する。パスはサーバーが投稿から解決し、公開トークンURLをDBへ保存しない。

通常のクライアントからStorageへのread/writeは拒否し、署名付き権限を発行するサーバーのIAMを絞る。署名URLは有効期限内なら保持者が利用できるため、発行後の退室を瞬時に反映するものではない。短いTTLと再発行時の会員確認で範囲を限定する。保存済み画像・スクリーンショットまで失効させることはできない。[Cloud Storageの署名付きURL](https://cloud.google.com/storage/docs/access-control/signed-urls)

通常表示には480px版を使い、拡大・書き出し時だけ1600px版を取得する。端末キャッシュはUID・部屋・assetIdで分離し、退室・権限失効・削除時に破棄する。未完成のアップロードと孤立した確定画像は24時間以内の削除ジョブで回収する。アップロード完了直後や投稿確定直前のクラッシュからも同じuploadIdで再開する。

## 9. 安全機能と削除

招待制でも、投稿前のフィルタリング、通報、ブロック、運営連絡先が必要になる。AppleのUGC要件を初回公開の受け入れ条件に含める。匿名認証は登録を省くために利用し、見知らぬ人との匿名チャットを商品体験にしない。[App Review Guidelines 1.2](https://developer.apple.com/app-store/review/guidelines/#user-generated-content)

| 機能 | 初回版の動作 |
| --- | --- |
| 文字の判定 | サーバーで禁止表現・連投を検査。投稿本文、名前、ルーム名、キャプションを対象にする |
| 写真の判定 | SafeSearchを公開前に実行。判定失敗は公開せず再試行。明確な拒否と要確認を分ける |
| 通報 | 投稿・ユーザー・理由を送る。対象の最小限の証拠をサーバー側で確保し、通報者は他参加者へ知らせない |
| ブロック | 対象の投稿を表示・画像書き出しから除外し、相手から自分の投稿への新規ひも付きスタンプを拒否。新たに同じ部屋へ加入することもサーバーで拒否 |
| 同じ部屋でのブロック | ホストなら相手の退出も選べる。一般参加者には「非表示で残る」「部屋を退出する」を提示。非表示だけでは相手の部屋アクセスまで失わないことを明示 |
| ホスト管理 | 投稿削除、参加者の退出と再入室禁止、招待受付終了 |
| 運営対応 | 通報一覧・非公開化・アカウント停止の管理経路を公開前に用意。担当者と確認頻度を決める |
| 問い合わせ | 設定と公開サポートページからアクセス可能にする |

SafeSearchは画像の成人向け・暴力等の判定を補助するもので、嫌がらせ全般や権利侵害を網羅するものではない。通報への対応と組み合わせる。[SafeSearchの判定対象](https://docs.cloud.google.com/vision/docs/detecting-safe-search)

ルーム削除では `status=deleting` を先に確定し、入室・投稿・新しい写真URL発行を止める。その後、items・写真・サムネイル・招待索引・在室・参加者の索引を、途中失敗しても繰り返せるジョブで削除する。期限切れも同じ処理を使い、清掃ジョブの遅延中もRulesとFunctionsでアクセスを拒否する。

アカウント削除は、本人の投稿・写真・プロフィール・所属を削除する。ホストの部屋は事前に交代先を選ぶか、部屋ごと削除する。必要な情報を削除ジョブに記録し、アクセス停止を確定してから認証ユーザーを削除する。通報証拠は一般公開データと分け、運営限定で最大90日の初期保存期間を設ける。バックアップとStorageのsoft deleteの実際の保持期間も確認し、プライバシーポリシーの説明と一致させる。

## 10. 画像として保存する

ボード専用の `BoardRenderView` に確定済みデータを渡して描画する。ツールバー、選択枠、送信状態、在室表示は含めない。

1. 保存開始時点のitemsとrevisionを固定する。読み込み中の変更は現在のプレビューに混ぜない。
2. 未送信操作があれば「送信完了を待つ」「共有済みだけ保存」を選択できる。送れたように見せない。
3. 必要な写真を取得し、欠損がある場合は再試行を案内する。写真が欠けたまま成功としない。
4. 共有データの読み取り権限を再確認し、ブロックで非表示の投稿を除いた、自分に見えるボードを保存する。
5. 3200×1800で描画し、プレビューの後に写真ライブラリへ保存、または共有シートを出す。保存権限は操作時に要求する。

写真は同時に全原寸を展開せず、必要な表示寸法にダウンサンプリングする。書き出し時も必要な順に処理し、低メモリ端末で検証する。保存中に権限失効を検出した場合は中止するが、既に他者が保存した画像を回収できるとは案内しない。

## 11. 実装順序と完了条件

| 段階 | 作るもの | 完了の確認 |
| --- | --- | --- |
| A ローカルで一枚を作る | SwiftUIのホーム・ボード・投稿・配置・写真ひも付きスタンプ・画像保存 | 1台で一連の操作ができ、縦横回転とキーボードでも操作が欠けない |
| B 友達に届く | Auth、ルーム、招待、RTDB監視、Functionsコマンド、在室表示 | 別UIDの3台で追加・移動・削除が一致する |
| C 途中で失敗しても戻れる | 冪等性、revision、下書き、写真再送、Undo、退出、期限切れ | 切断・再起動・応答消失で二重投稿や復活がない |
| D 公開できる状態にする | フィルタリング、通報、ブロック、運営処理、削除、Apple連携、App Check | 権限・削除テストと実機テストを通し、プライバシー説明と一致する |
| E TestFlight | 3人の実利用、8人の負荷、低速通信、低メモリ、VoiceOver | 「1枚を完成させて持ち帰る」体験を全員が完了できる |

Aはローカル動作確認、B〜Cは閉じた開発テストとして扱う。一般公開はDを満たしてから行う。

### 必ず確認するケース

- 8人上限の最後の1枠に2人が同時参加する。
- 同じoperationIdが2回届く、成功応答だけ失われる、削除後に古い追加が再送される。
- ホストと投稿者が同じ投稿を同時に移動し、片方に競合が返る。
- 写真へのスタンプ追加と親写真の削除が同時に起きる。
- アップロード中に退室・BAN・ルーム削除・期限切れになり、画像が公開されない。
- 非メンバーが投稿を読む、直接DBを書き換える、他人の写真URLを要求する操作が拒否される。
- 他人の本文編集、ホスト権限の自己付与、親が別ルームのスタンプが拒否される。
- 複数端末のうち1台を閉じても、その人全体をオフライン扱いにしない。
- ブロック済み投稿がボードと画像書き出しの両方から消える。
- 100投稿・写真20枚でもスクロールと選択ができ、画像保存がメモリ不足で落ちない。
- 写真保存権限の拒否、VoiceOver、大きな文字、動きを減らす設定で完了できる。

検証はSwiftのモデル・座標・Undoの単体テスト、Nodeのコマンドテスト、EmulatorのRules・認証テスト、3台以上の実機確認を分ける。署名URL、App Check、Universal Links、写真判定は開発用の実サービスでも確認する。初期の性能目標は、自分のプレビュー100ms以内、通常通信で他端末の確定反映p95が1.5秒以内。実測前の保証値にはしない。

Analyticsは作成・参加成功・投稿種別・保存完了・エラー分類・同期時間だけを対象にする。本文・写真・招待コード・署名URLは収集しない。3人以上で複数種の投稿を置いて画像保存したルームの割合を、初回体験の指標とする。

## 12. 運用と費用の決め方

実サービスのFunctions・Storage・画像判定を使うため、課金が必要な構成を前提に予算通知とサーバー側上限を設ける。料金額は利用リージョン・通信量・写真判定回数が決まった時点で再見積もりする。予算通知を利用停止の仕組みと混同しない。

写真上限は20枚×2MiBで1ルーム最大40MiB＋サムネイル。これを8人が原寸で一度ずつ取得すると最大約320MiB相当になるため、通常閲覧はサムネイルを使う。実際には再取得、再送、書き出し、保持中の削除データも加わる。写真容量だけでなく、ダウンロード量、Functions、RTDB転送量、画像判定を計測する。

初回版は無料で体験検証する。後続の収益化は背景・フレーム・スタンプのStoreKit 2購入を優先する。購入していない参加者も、他の人が貼った素材を閲覧・保存できる設計にする。広告はボードの共同作業を中断させるため、まず導入しない。

実装開始時に必要な設定値は、新アプリのBundle ID、Firebaseの開発用・本番用プロジェクト、招待ドメイン、サポート連絡先、署名・配信設定。画面とローカルのボード実装は、これらの確定を待たずに進められる。
