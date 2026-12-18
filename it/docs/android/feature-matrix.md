# Android版の全機能対応表

初回公開の対象は、基準となるiOS通常版の導線から利用できる機能。見た目だけでなく、利用条件、報酬、保存、再開、エラー時の動作まで対応させる。基準と未決定項目は[設計資料の入口](README.md)、画面IDは[画面遷移図](navigation.md)、保存先は[保存と引き継ぎ仕様](persistence-and-transfer.md)を参照する。

状態は **必須**＝通常版の移植対象、**開発**＝開発用の公開条件を維持、**確認**＝コードは存在するが通常導線または運用条件の確定が必要、**置換**＝Androidの仕組みに対応させる対象を表す。以下は実装予定の対応表であり、Androidの実装完了表ではない。

## 起動とホーム

| ID | 機能と現状 | 状態 | Androidでの対応 | 完了条件 | 根拠 |
| --- | --- | --- | --- | --- | --- |
| A01 | スプラッシュ、匿名認証、初期読込 | 必須 | 初期化と画面状態を分離。認証待ち・タイムアウト・オフラインを表示 | 通信不能でも初期画面で無限待機せず、通常演習へ進める | [起動][root]・[認証][auth] |
| A02 | 初回案内と最初の3問 | 必須 | 開始・スキップ・中断・完了を状態として保存 | 初回の3問と通常の今日の3問が重複しない | [初回体験][initial]・[ホーム][home] |
| A03 | 名前登録と変更 | 必須 | 初回体験後の登録、後回し、保存待ち、失敗再試行 | 遅れて返った保存結果で退出済み画面が再表示されない | [名前][name]・[初回体験][initial] |
| A04 | 学習モードの操作案内 | 必須 | ホーム→資格→分野→問題→解説の案内 | 実際に操作した段階だけ進み、再表示で飛ばない | [案内][tour] |
| A05 | 初回の翌日学習・通知案内 | 必須 | 初回成績に合う案内と通知時刻の設定 | 通知拒否でも学習が続き、登録済み案内を重複しない | [初回体験][initial]・[通知][push] |
| A06 | 5タブ、プロフィール、ホーム入口 | 必須 | ホーム・学習モード・おとも一覧・分析・設定を維持 | タブ切替で報酬・進捗を再付与しない | [タブ][tabs]・[ホーム][home] |
| A07 | 今日の復習と今日の3問 | 必須 | 誤答と当日の進捗で入口を選択。開始済みセッションを優先 | 途中の問題集合を維持し、完了後は当日中再表示しない | [ホーム学習][daily-entry]・[日次演習][quick]・[日次復習][daily-review] |
| A08 | ログイン報酬・更新案内等の表示調整 | 必須 | 初回体験と重ならない提示順序を維持 | 学習中に自動モーダルが割り込まない | [ホーム][home]・[起動][root] |

## 学習と復習

| ID | 機能と現状 | 状態 | Androidでの対応 | 完了条件 | 根拠 |
| --- | --- | --- | --- | --- | --- |
| L01 | ITパスポートの基礎理解・ストラテジ・テクノロジ・マネジメント | 必須 | 4問題集を共通データへ変換 | 844エントリの文面・選択肢順・正解・解説・固定IDを保持。重複除外後841問との違いを維持 | [IT問題集][bank]・[既存仕様][review-readme] |
| L02 | 基本情報の4分野 | 必須 | 各一覧と問題集を移植 | 問題集合、出題条件、分野別記録が一致 | [基本情報][info] |
| L03 | 応用情報の4分野 | 必須 | 各一覧と問題集を移植 | 問題集合、出題条件、分野別記録が一致 | [応用情報][applied] |
| L04 | ITストラテジストの企画・設計・開発・運用保守 | 必須 | 4分野の導線と問題集を移植 | 保存用の既存分野キーを変更しない | [ストラテジスト][strategist] |
| L05 | エンベデッドのコンピュータ・ソフトハード・通信・セキュリティ | 必須 | 4分野の導線と問題集を移植 | 既存キー `netwarkTusin` 等の綴りも互換用に維持 | [エンベデッド][embedded] |
| L06 | 問題・選択肢・タイマー・正誤・解説 | 必須 | 共通の問題演習画面と状態管理を実装 | 回答の二重受付なし。未回答・時間切れ・解説の設定を区別 | [演習][quiz]・[問題モデル][question] |
| L07 | 学習設定と途中退出 | 必須 | 問題中の設定、音、解説表示、終了操作を移植 | Androidの戻る操作でも意図せず回答や報酬を確定しない | [演習][quiz]・[設定モーダル][quiz-settings] |
| L08 | 成績・経験値・コイン・レベルアップ・結果共有 | 必須 | 結果画面とAndroid共有画面を実装 | 結果の再表示・共有からの復帰で記録が増えない | [結果][quiz-result]・[成績保存][rates] |
| L09 | 資格別の保存済み誤答復習 | 必須 | 無料・プレミアムの対象問題と保存条件を維持 | 無料は1日5問の共通枠、プレミアムは制限解除。誤答が端末に残る | [誤答保存][incorrect]・[利用制限][review-access] |
| L10 | 復習予定・克服した問題・復習日数 | 開発 | 記録ロジックを移植し、共通の苦手克服画面の入口は現行の開発条件を維持 | 翌日→正解から3日→正解から7日、誤答時の戻り、旧形式取込が一致 | [復習予定][review-schedule]・[入口][learning-menu] |
| L11 | IT苦手克服10テーマ・類題・翌日と3日後の確認 | 開発 | RAM/ROM、暗号、署名、DNS、IP、バックアップ、フィッシング、多要素認証、損益分岐点、PDCAを移植 | 無料1テーマ・全10テーマの区分、途中再開、既存問題の対応を維持 | [コース仕様][review-readme]・[コース][course] |
| L12 | 基本学習分析 | 必須 | IT・基本情報・応用情報の記録を表示 | 0件、読込失敗、期間集計を区別。5資格すべてに対応すると誤記しない | [分析][analysis]・[分析モデル][analysis-model] |
| L13 | プレミアム分析・苦手分野の集中特訓 | 必須 | 詳細分析→分野選択→演習→結果を接続 | 加入状態に応じた表示と加入終了時の動作が一致 | [分析][analysis]・[集中特訓][focused] |
| L14 | オフラインの通常問題演習 | 必須 | 同梱問題と端末保存で継続 | 初回通信失敗・一時切断でも解答できる。オンライン報酬と端末記録を混同しない | [起動][root]・[演習][quiz] |
| L15 | 問題ID・旧問題・保存された解説の互換 | 必須 | 固定ID、内容一致による旧データ解決、問題の版を保持 | 問題順の変更で履歴が別問題へ移らず、古い解説を勝手に置換しない | [問題索引][bank]・[コース同期][course-codec] |

## ダンジョンとストーリー

| ID | 機能と現状 | 状態 | Androidでの対応 | 完了条件 | 根拠 |
| --- | --- | --- | --- | --- | --- |
| G01 | 1〜300階のマップ・移動・進行 | 必須 | 現在階、足場、解放条件、敵配置を再現 | 150→151階、200・250・300階の境界が一致 | [ダンジョン][dungeon]・[拡張仕様][dungeon-readme] |
| G02 | 通常敵・ボスとのクイズ戦闘 | 必須 | HP・攻撃・出題・勝敗・解説・戦闘結果を再現 | 同条件で同ダメージと報酬。表示値と戦闘値が一致 | [戦闘][story-quiz]・[配置][dungeon-data] |
| G03 | スタミナ消費・時間回復・回復薬 | 必須 | 通常版の消費10、最大100、1分1回復を基準に移植 | 休止復帰時に二重回復しない。Debugの消費0を公開版へ持ち込まない | [ダンジョン][dungeon]・[アイテム][auth] |
| G04 | 宝箱・チケット・戦闘ブースト・ボス報酬 | 必須 | 階・宝箱IDと報酬内容を維持 | 再入場と通信再試行で二重受取しない | [拡張仕様][dungeon-readme]・[報酬][auth] |
| G05 | マップ上の他ユーザーと遭遇戦 | 必須 | 相手表示、戦闘、結果への導線を維持 | 他ユーザー不在・情報欠損時に進行を止めない | [ダンジョン][dungeon]・[遭遇戦][rival-quiz] |
| G06 | 戦闘ブーストと直近戦闘情報の保存 | 必須 | UID単位へ分離して保存。通常戦闘の完全再開と区別 | 別アカウントのブーストを適用しない | [ダンジョン][dungeon]・[保存仕様](persistence-and-transfer.md) |
| G07 | 第1章の38地点・分岐・鍵・宝箱・ボス・章クリア | 必須 | 地点ID、到達条件、取得済み報酬を維持 | 同じセーブで移動可能な地点と報酬が一致 | [冒険仕様][adventure-readme]・[進行][adventure-progress] |
| G08 | 絵本マップ・ピンチ・ドラッグ・現在地復帰 | 必須 | Composeの描画・ジェスチャーで再実装 | 最小最大倍率、画面外への移動制限、地点タップが両立 | [冒険画面][adventure]・[地図座標][map-geometry] |
| G09 | 会話・スキップ・読了履歴・物語の読み返し | 必須 | 既読状態と途中ページを保存 | 読み返しで移動・戦闘・報酬が再実行されない | [物語][dialogue]・[冒険仕様][adventure-readme] |
| G10 | 第2章の会話12場面と戦闘3回 | 必須 | 第1章クリア後の入口、会話と戦闘の保存を移植 | 別章のセーブを上書きせず、戦闘の問題順・回答・HPを復元 | [第2章][chapter2]・[第2章保存][chapter2-save] |
| G11 | 冒険メニュー・世界地図・持ち物・回復・中断 | 必須 | 画面内メニューと補助画面を再現 | 戦闘中の戻る・終了で保存位置が一致。未実装の章は開始不可 | [冒険イベント][adventure-event]・[冒険進行][adventure-progress] |
| G12 | 冒険の終了広告と報酬保留・再受取 | 必須 | 最終解説→広告判定→結果の順序を保存 | 広告失敗でも先へ進み、保留報酬は同じキーで再受取可能 | [冒険接続][adventure-store]・[冒険仕様][adventure-readme] |

## おともと報酬

| ID | 機能と現状 | 状態 | Androidでの対応 | 完了条件 | 根拠 |
| --- | --- | --- | --- | --- | --- |
| C01 | 所持おとも一覧・詳細・代表おとも選択 | 必須 | 能力値と選択状態を共通ユーザーデータから表示 | 選択後にホーム・戦闘・フレンド表示へ反映 | [おとも][companions]・[認証と所持品][auth] |
| C02 | 重複獲得による所持数と能力の扱い | 必須 | 所持数、能力値、レアリティの既存計算を維持 | 同じ獲得履歴でiOSとAndroidの能力が一致 | [ガチャ][gacha]・[認証と所持品][auth] |
| C03 | レギュラーガチャ | 必須 | 支払い、抽選、演出、結果を移植 | コイン消費と付与が一度に確定 | [ガチャ][gacha] |
| C04 | 幸福ガチャ | 必須 | 対象おとも・確率・チケット条件を移植 | 抽選表と既存チケットを維持 | [幸福ガチャ][rare-gacha] |
| C05 | メカガチャ | 必須 | 対象おとも・確率・チケット条件を移植 | 同上 | [メカガチャ][meka-gacha] |
| C06 | 神ガチャ | 必須 | 対象おとも・確率・チケット条件を移植 | 同上 | [神ガチャ][god-gacha] |
| C07 | 四聖獣ガチャ | 必須 | 対象おとも・確率・チケット条件を移植 | 同上 | [四聖獣][guardian-gacha] |
| C08 | 深海ガチャ | 必須 | 対象おとも・確率・コストを移植 | 存在しない深海チケットを新設しない | [深海][deep-gacha]・[アイテム定義][auth] |
| C09 | おとも図鑑 | 必須 | 図鑑と収集状態を移植 | 所持状態・表示順・画像が一致 | [図鑑][dex] |
| C10 | 持ち物とアイテム使用 | 必須 | おともタブ内と設定から同じ在庫へアクセス | チケット→対応ガチャ、回復薬・ブースト薬の消費が一致 | [持ち物][settings]・[アイテム定義][auth] |
| C11 | 称号の獲得と選択 | 必須 | 条件、獲得履歴、表示を移植 | 重複獲得しない。既存称号が引き継がれる | [称号][titles]・[認証][auth] |
| C12 | 日次・週次・通常ミッションと一括受取 | 必須 | 進捗、リセット、達成・受取状態を移植 | 未達成・達成・受取済みを区別。再試行でも報酬は一度 | [ミッション画面][mission-view]・[管理][missions] |
| C13 | ログイン日数・連続ボーナス・アイテム | 必須 | 現行報酬表とトランザクションを共有 | 両OSを同日に起動しても二重付与しない | [報酬表][login]・[認証][auth] |
| C14 | 期間付き経験値・コインブースト | 必須 | 有効期限と対象報酬を維持し、UID単位で保存 | ダンジョンの回数式ブーストと混同しない | [アイテム定義][auth]・[ダンジョン][dungeon] |

## フレンドと対戦とギルド

| ID | 機能と現状 | 状態 | Androidでの対応 | 完了条件 | 根拠 |
| --- | --- | --- | --- | --- | --- |
| S01 | フレンド一覧・コード検索・申請・承認・取消・削除 | 必須 | 相互の関係データと通知を共有 | iOSとAndroidの間で申請・承認できる。無料10人・プレミアム30人を維持 | [フレンド画面][friends-view]・[管理][friends] |
| S02 | コード共有と紹介報酬 | 置換 | Android対応の共有リンクへ変更し、紹介成立条件を維持 | 同じ紹介で重複付与せず、iOS専用ストアURLへ誤誘導しない | [フレンド管理][friends]・[サーバー][functions] |
| S03 | あいさつ・応援・フレンドポイント | 必須 | 日別の実行履歴と効果を維持 | 同日の連打・複数端末で上限を回避しない | [フレンド管理][friends] |
| S04 | 助っ人を借りる・消費・履歴・お礼 | 必須 | 利用先、当日制限、選択中の助っ人を再現 | ダンジョン・ギルド戦で使え、使用後の消費とお礼が一致 | [フレンド管理][friends] |
| S05 | ランキング | 必須 | レベル・回答数（月間）・連続ログイン・ダンジョンの4分類を移植 | 両OSで同じユーザー集合を比較。旧ランク値との用途を区別 | [ランキング][ranking] |
| S06 | リーグ戦・累積LP・ランク | 必須 | 同じランクとLP、直近の防衛戦での減点をサーバーから取得 | 挑戦して勝つと加点され、防衛で負けると10 LP減る（下限0 LP）。200・600・1,200・2,000 LPを境にランクが変わる | [リーグ画面][league-view]・[サービス][league]・[サーバー][league-server] |
| S07 | 同じランク帯の相手とのHP対戦 | 必須 | 防衛データ・戦力差・勝利時のLPを表示し、共通の対戦APIを使う | 相手が不在でも開始でき、HPが0になった時点で決着する | [リーグ画面][league-view]・[サーバー][league-server] |
| S08 | 途中離脱・対戦結果・旧報酬の受取 | 必須 | 途中離脱は敗北として確定し、最後の結果と確定済みの週間リーグ報酬を取得 | 途中離脱で最大10 LP減る。回答や離脱の再送でLPが二重に増減せず、旧報酬は1度だけ受け取れる | [サービス][league]・[サーバー][league-server] |
| S09 | ギルド検索・作成・加入・招待コード・脱退 | 必須 | 既存の所属・検索索引を共有 | 1ユーザーの所属が矛盾しない | [ギルド画面][guild-view]・[管理][guild] |
| S10 | ギルド管理・メンバー・リーダー移譲・除名・解散 | 必須 | 権限と確認操作を移植 | 管理者以外が管理操作できず、所属索引も整合 | [ギルド画面][guild-view]・[管理][guild] |
| S11 | ギルドボス・召喚・協力戦・貢献 | 必須 | 共有HP、参加、攻撃、報酬を移植 | 同時攻撃時もHPと貢献が整合し、終了後に追加報酬を付けない | [ギルド戦][guild-battle]・[管理][guild] |
| S12 | ギルドミッション・成長・ランク報酬・活動履歴 | 必須 | 週次・累計の条件と受取状態を維持 | 日本時間5時の日・週境界をリーグの4時と混同しない | [ギルド管理][guild] |
| S13 | 学習モードからのゲリラボス | 必須 | 出現中の入口→ロビー→戦闘→結果を移植 | `activeRaid` の期限・共有HP・参加者・報酬が一致 | [学習入口][learning-menu]・[ゲリラ][raid]・[ロビー][raid-view] |

## 課金と広告と設定

| ID | 機能と現状 | 状態 | Androidでの対応 | 完了条件 | 根拠 |
| --- | --- | --- | --- | --- | --- |
| O01 | プレミアム案内・特典比較・プラン選択 | 置換 | Playの商品・価格・適格なオファーを表示 | 通貨・周期・総額が実商品と一致。テーマ入口等の表示文脈を保持 | [購入案内][paywall]・[課金][billing] |
| O02 | 購入・保留・取消・復元・期限切れ・返金 | 置換 | Play Billingとサーバー検証を実装 | 保留中は付与しない。再起動・復元・サーバー通知で同じ権利になる | [保存仕様](persistence-and-transfer.md)・[課金][billing] |
| O03 | 加入状態の確認中と広告抑制 | 必須 | 未確認・無料・有料を区別 | 確認失敗を無料扱いにせず、確認中は広告を表示しない | [課金状態][billing] |
| O04 | バナー・インタースティシャル | 置換 | Android用広告枠と同じ提示条件 | 初回体験を遮らず、通信・読込失敗で進行を止めない | [起動SDK][app]・[広告][interstitial]・[バナー][banner] |
| O05 | リワード広告と追加報酬 | 置換 | 視聴完了と付与を分離して管理 | スキップ・失敗では付与せず、完了コールバックの重複でも一度 | [リワード][reward-ad]・[結果][quiz-result] |
| O06 | 復習・交流・ギルドの通知 | 置換 | FCM、Androidの通知許可・チャネル・タップ遷移 | 許可拒否で学習可能。対象UID・期限・画面状態を確認して遷移 | [通知][push]・[サーバー][functions] |
| O07 | 通知設定 | 必須 | アカウント別の通知種別設定と端末のOS許可を区別 | 別端末のOS許可をコピーしない | [通知][push] |
| O08 | アカウント連携・復元・引き継ぎ | 置換 | 匿名開始、Apple認証、UID確認、端末記録の引き継ぎ画面 | 元のUIDでクラウドデータを表示。既存別アカウントを黙って合算しない | [Apple連携][account]・[保存仕様](persistence-and-transfer.md) |
| O09 | アカウント削除 | 必須 | 認証・個人データ・関連索引を対象とする削除処理へ整理 | 部分削除を完了扱いせず、削除後に保留書込を再送しない | [現行削除][settings]・[認証][auth]・[保存仕様](persistence-and-transfer.md) |
| O10 | 音・効果音・振動・ローディング・エラー表示 | 置換 | 素材を再利用し、Androidの音声・触覚・読み上げへ対応 | 他アプリ音声、サイレント設定、文字拡大、TalkBackを確認 | [音声][audio]・[起動][app]・[設定][settings] |
| O11 | アップデート情報・既読・履歴 | 必須 | Androidに適用される更新情報を表示 | iOS固有の変更をAndroidの更新として表示しない | [更新情報][updates] |
| O12 | 規約・プライバシー・問い合わせ・ヘルプ | 置換 | Androidの商品・SDK・導線に合う内容と外部画面を用意 | リンク到達、戻る、入力途中の復帰を確認 | [設定][settings]・[ヘルプ][help] |
| O13 | ストア評価・結果共有・おすすめアプリ・フィードバック | 置換 | Playの評価導線と対応リンク、Androidの共有機能へ置換 | 頻度制御・抑制設定を維持。提供先未確定のリンクは出さない | [ホーム][home]・[起動][root]・[設定][settings] |
| O14 | 学習・課金・通知等の計測 | 必須 | 現行イベント名・意味を保ち、OSを識別可能にする | Debugデータを本番計測に混ぜず、試用開始と有料更新を区別 | [計測][analytics]・[課金計測][billing-analytics]・[サーバー][functions] |

## 開発用機能と旧コード

| ID | 対象 | 状態 | 扱いと完了条件 | 根拠 |
| --- | --- | --- | --- | --- |
| X01 | 開発者設定、任意階移動、プレミアム上書き、初回体験リセット | 開発 | 開発ビルドに限定し、公開ビルドで入口と権限を持たせない | [設定][settings]・[課金][billing] |
| X02 | 学習・復習・冒険・ローディング・ガチャのプレビューとサンプル投入 | 開発 | AndroidのPreview・テスト用fixtureへ置換。本番UIDや本番報酬を使わない | [起動分岐][app]・[既存テスト](../../Tests) |
| X03 | `ManagerTabView`、旧 `ManagerListTabView`、旧分析・タイムアタック等 | 確認 | ファイルやenumの存在だけで画面を追加しない。現在の利用箇所と導線を確定し、共用ロジックだけ必要に応じて移す | [旧タブ](../../Managers/ManagerTabView.swift)・[旧学習](../../Managers/ManagerListTabView.swift)・[分野定義][rates] |
| X04 | 管理・調査用ユーザー一覧、デモ投入、単独アニメーション | 確認 | `adminFlag` 等と呼出元を確認。一般ユーザー向け全機能の公開条件には含めない | [管理一覧](../../User/CheckUsersListView.swift)・[デモ](../../Managers/DemoDataSeeder.swift) |
| X05 | 第3章以降の予告 | 必須 | 予告表示を維持。未実装の章の制作は移植範囲に含めない | [冒険仕様][adventure-readme] |

## 共通の受入条件

- 各必須・置換IDについて、無料／プレミアム、利用可能／不可、成功／失敗の該当条件を記録する。
- 学習、冒険、ダンジョン、広告、購入中のバックグラウンド移行とプロセス終了を確認する。保存仕様で再開対象外とした処理を「完全復元」と表示しない。
- コイン・アイテム・ガチャ・報酬・リーグポイントは、再送や両OSからの操作で重複しないことを確認する。
- 問題と抽選表は、Swiftから抽出したデータと件数・ID・内容のダイジェストを比較する。ITパスポートの既存fixtureを出発点とし、残りの資格も個別に確認する。
- 古いiOSクライアントと共存できる読込形式を維持する。新しい保存仕様が必要な機能は、対応済みiOS版との組合せを明記する。
- 小画面・縦長画面・文字拡大・ダーク表示・TalkBack・低メモリ時の画像表示を確認する。

参考となる既存チェックは [Scripts](../../Scripts) と [Tests](../../Tests)。Swift側の検証をAndroidの実装テストへそのまま読み替えず、同じ入力と期待値を共通fixtureとして利用する。

[root]: ../../App/RootView.swift
[app]: ../../App/itApp.swift
[auth]: ../../Managers/AuthManager.swift
[initial]: ../../App/InitialLearningFlow.swift
[home]: ../../App/ContentView.swift
[name]: ../../App/ChangeNameView.swift
[tour]: ../../Quiz/InitialLearningTour.swift
[push]: ../../App/PushNotificationService.swift
[tabs]: ../../App/TopView.swift
[daily-entry]: ../../Quiz/HomeLearningActivity.swift
[quick]: ../../Quiz/DailyQuickQuizStore.swift
[daily-review]: ../../Quiz/DailyReviewStore.swift
[bank]: ../../Quiz/ITPassportQuestionBank.swift
[review-readme]: ../../Quiz/README-WeaknessCourses.md
[info]: ../../ManagerList/InfoManagerListView.swift
[applied]: ../../ManagerList/AppliedManagerListView.swift
[strategist]: ../../ManagerList/ITStoratagyManagerListView.swift
[embedded]: ../../ManagerList/ESManagerListView.swift
[quiz]: ../../Quiz/QuizView.swift
[question]: ../../Quiz/QuizQuestion.swift
[quiz-settings]: ../../Modal/ModalView.swift
[quiz-result]: ../../Quiz/QuizResultView.swift
[rates]: ../../Managers/RateManager.swift
[incorrect]: ../../Quiz/QuizList/QuizIncorrectAnswerListView.swift
[review-access]: ../../Quiz/ReviewAccessPolicy.swift
[review-schedule]: ../../Quiz/ReviewScheduleService.swift
[learning-menu]: ../../ManagerList/ManagerListView.swift
[course]: ../../Quiz/WeaknessCourse.swift
[course-codec]: ../../Quiz/CourseCloudCodec.swift
[analysis]: ../../Quiz/LearningAnalysisView.swift
[analysis-model]: ../../Quiz/LearningAnalytics.swift
[focused]: ../../Quiz/FocusedTrainingView.swift
[dungeon]: ../../Story/StoryView.swift
[dungeon-readme]: ../../Story/README-DungeonExpansion.md
[dungeon-data]: ../../Quiz/DungeonExpansion.swift
[story-quiz]: ../../Quiz/StoryQuizView.swift
[rival-quiz]: ../../Quiz/StoryUserQuizView.swift
[adventure-readme]: ../../Story/README-Adventure.md
[adventure-progress]: ../../Story/AdventureProgress.swift
[adventure]: ../../Story/StoryAdventureView.swift
[map-geometry]: ../../Story/AdventureMapGeometry.swift
[dialogue]: ../../Story/AdventureDialogueView.swift
[chapter2]: ../../Story/ChapterTwoAdventureView.swift
[chapter2-save]: ../../Story/ChapterTwoProgress.swift
[adventure-event]: ../../Story/AdventureEventSheet.swift
[adventure-store]: ../../Story/AdventureStore.swift
[companions]: ../../User/AvatarList.swift
[gacha]: ../../Gacha/GachaView.swift
[rare-gacha]: ../../Gacha/RareGachaView.swift
[meka-gacha]: ../../Gacha/MekaGachaView.swift
[god-gacha]: ../../Gacha/GodGachaView.swift
[guardian-gacha]: ../../Gacha/GuardianGachaView.swift
[deep-gacha]: ../../Gacha/DeepSeaGachaView.swift
[dex]: ../../App/IllustratedView.swift
[settings]: ../../Settings/SettingView.swift
[titles]: ../../App/TittlesView.swift
[mission-view]: ../../MisssionView.swift
[missions]: ../../MissionManager.swift
[login]: ../../App/LoginBonusConfig.swift
[friends-view]: ../../User/FriendListView.swift
[friends]: ../../Managers/FriendManager.swift
[functions]: ../../../functions/index.js
[ranking]: ../../Ranking/RankingView.swift
[league-view]: ../../Ranking/RankedLeagueView.swift
[league]: ../../Ranking/RankedLeagueService.swift
[league-server]: ../../../functions/ranked-league.js
[guild-view]: ../../Guerrilla/GuildView.swift
[guild]: ../../Managers/GuildManager.swift
[guild-battle]: ../../Guerrilla/GuildBossBattleView.swift
[raid]: ../../Guerrilla/GuerrillaManager.swift
[raid-view]: ../../Guerrilla/GuerrillaLobbyView.swift
[paywall]: ../../App/PreView.swift
[billing]: ../../Subscription/SubscriptionView.swift
[interstitial]: ../../App/Interstitial.swift
[banner]: ../../App/Banner.swift
[reward-ad]: ../../Subscription/RewardView.swift
[account]: ../../Modal/AccountLinkView.swift
[audio]: ../../Managers/AudioManager.swift
[updates]: ../../Modal/AppUpdateView.swift
[help]: ../../Settings/HelpView1.swift
[analytics]: ../../Managers/GrowthAnalytics.swift
[billing-analytics]: ../../Subscription/SubscriptionLifecycleAnalytics.swift
