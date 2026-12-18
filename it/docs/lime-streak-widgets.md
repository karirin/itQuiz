# ライムの連続記録ウィジェット

既存のログインボーナスの `loginCount` / `lastLoginDate` を表示する。ウィジェットから日数を増やさない。上限は既存仕様の500日。端末の時間帯で日付を判定し、前日までの記録がある場合だけ未達成の継続を促す。

| 状態 | 条件 | ライム |
| --- | --- | --- |
| お誘い | 前日にログイン済み・当日22時前 | 手を振る |
| 心配 | 当日22時から23時45分前 | 手を合わせる |
| 大慌て | 日付変更まで15分以内 | 汗をかいて走る |
| 達成 | 当日のログイン処理が確定済み | 喜んで飛び跳ねる |
| 記録切れ | 前日も未ログイン | 日数を0にして再開を促す |

衣装は20種類。各4表情、計80枚の透過PNGをアプリと拡張で共有する。ウィジェットはiOS 16.1以降で利用できる。ホーム画面は小・中、ロック画面は円形・横長・インラインに対応。iOS 17以降はウィジェットごとに衣装を選べる。iOS 16.1〜16.7ではアプリの設定を使う。設定画面の状態切り替えは表示例であり、実際の記録を変更しない。

Live ActivityはiOS 16.1以降。設定が未保存の場合は初期値をオンとし、オフにした場合はその選択を維持する。未達成の日の18時以降に開始し、22時と23時45分に表情が変わる。閉じたアプリへの自動開始にはiOS 17.2以降と有効な端末トークンが必要。達成後は30分のお祝い表示で終了する。アカウント切り替えでは別アカウントの表示を終了する。手動で消した日は再表示を控える。

## サーバー

Firebase `itquiz-9b027` に次の3関数を追加する。

- `registerLimeStreakActivity`: 認証された利用者の表示設定・FCM / ActivityKitトークン登録
- `refreshLimeStreakActivities`: 15分ごとに状態を確認して開始・更新・終了
- `syncLimeStreakLogin`: `lastLoginDate` 更新時に達成を反映

トークンはクライアントアクセスを許可していないFirestoreコレクション `limeStreakActivityDevices` に保存する。公開プロフィールのRTDBには保存しない。通知本文に端末トークンは含めない。サーバーはクライアント送信の日数を受け付けず、RTDBの確定済みログイン記録を参照する。登録は端末のインストール単位で1件とし、別アカウントへの切り替え時に旧トークンを引き継がない。登録の世代番号・配送リース・配送キーで古い設定の復活と重複配送を抑制する。

APNsの配信時刻はOS・端末の状態により前後しうる。WidgetKitには今後の状態境界を含むタイムラインを渡す。Live Activityの古い表示はiOS 16.2以降のstale-dateでも検知し、締切間近の表情へ切り替える。

システムから型名で復元される `LimeWidgetConfiguration` はprivateにしない。衣装のパラメーターは安定した文字列ID (`String?`) と `DynamicOptionsProvider` で公開する。独自の列挙型の選択値が既定値に戻る動作をiOS 26.5で確認したためで、[同様の開発者検証](https://github.com/memrynote/memry/issues/4918)もある。未設定・未知のIDはアプリの設定を使う。設定値がネイティブ編集画面に保存されることに加え、タイムラインへ実際に渡ることを確認する。

アプリと拡張それぞれの `PrivacyInfo.xcprivacy` に、App GroupでUserDefaultsを共有する理由 `1C8F.1` を記載する。アプリには通常のアプリ設定用 `CA92.1` も記載する。[Appleの必要理由APIの説明](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitypereasons)

## ビルドと検証

`Scripts/configure-lime-streak-project.py` で既存プロジェクトに拡張を追加。App Groupは `group.Swift-Beginners-app.it.streak`。アプリと拡張の両方の署名プロファイルにこのグループが必要。

`sh Scripts/test-lime-streak.sh` でSwiftの記録・日付境界とNodeの配信・登録・再試行を検証する。すべて共有のheavy-taskラッパーを通す。画像を再作成する場合は `python3 Scripts/prepare-lime-streak-assets.py --force` を使う。

検証・反映結果は `output/lime-streak-implementation` に保存する。公開済みとはアーカイブやアップロードのみでは判断せず、App Store Connectの状態を確認する。
## 2026年12月6日の反映結果

Firebase本番 `itquiz-9b027` / `us-central1` に関係する3関数を反映済み。認証済み登録200、未認証401、クライアントからの専用保存領域の読み取り403、アカウントをまたいだ無効化と古い更新の無視を確認した。スケジューラーの手動実行も成功。既存の他の関数は変更していない。

Swiftの日付・記録テストとNodeの10テストを通過。専用シミュレーターで4表情、設定の衣装切り替え、実際のホーム画面ウィジェットでの忍者衣装、ロック画面のLive Activityを確認した。実機へのAPNs配送は未検証。

iOS **10.29（14）** のReleaseアーカイブ・署名・両ターゲットのApp Groupとプライバシーマニフェストを確認し、App Store Connectへのアップロードを完了。2026年12月6日23:22（日本時間）に提出し、[提出物の詳細](https://appstoreconnect.apple.com/apps/6469339499/distribution/reviewsubmissions/details/7b12f114-04fe-42c4-a237-a1c9b2a302ab)でビルド14の「審査待ち」を確認した。現在の公開版は10.28で、この変更はまだ公開されていない。既存の審査通過後の自動公開設定を維持している。
