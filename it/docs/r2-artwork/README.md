# R2画像配信のiOS試作

## 本番ビルド（2026-11-20以降）

通常の `it.xcodeproj` は `RuntimeAssets.xcassets` を使います。
`Assets.xcassets` は高画質の原本として残し、アプリへ直接同梱しません。
高画質版の配信先は `Info.plist` の `ITQuestArtworkBaseURL` です。
画像を追加・変更したときは、新規の作業フォルダーに生成してから、既存の
`RuntimeAssets.xcassets` と `RuntimeAssets.fingerprint.json` を更新します。

```sh
/Users/apple/.codex/bin/codex-heavy-task -- swift Scripts/prepare-r2-artwork.swift \
  --production-catalog Assets.xcassets /tmp/itquest-new-artwork/RuntimeAssets.xcassets \
  /tmp/itquest-new-artwork/r2-objects
# 生成物を確認後、RuntimeAssets.xcassets と隣接する fingerprint.json を更新する。
python3 Scripts/sync-production-artwork.py /tmp/itquest-new-artwork/r2-objects --upload
/Users/apple/.codex/bin/codex-heavy-task -- python3 Scripts/test-r2-artwork.py
```

Releaseビルド末尾の `verify-production-artwork.py` は原本・生成物のSHA-256、
配信先URL、コンパイル済みmanifestと全fallback名を検証します。
原本更新後の再生成漏れ、画像データ450 MB超、アプリ本体550 MB超を検出すると
ビルドを失敗させます。アップロード前にはR2の全オブジェクトの存在も照合します。

`Tests/R2ArtworkUITests.swift` は別bundleの確認アプリを使い、キャッシュを空にして
通信不可・HTTP 429・オンラインを検証します。端末の作成・起動はテストに含めません。
テスト用の通信遮断や画面は `#if DEBUG` 内だけにあり、配布版には含まれません。

以下は以前の別プロジェクトによる試作手順です。

`it/` で次のコマンドを実行すると、指定した新規ディレクトリに試作用Xcodeプロジェクト、軽量アセットカタログ、R2に配置する元画像が生成されます。元のカタログは通常のXcodeプロジェクトで引き続き使えます。

```sh
/Users/apple/.codex/bin/codex-heavy-task -- swift Scripts/prepare-r2-artwork.swift /tmp/itquest-r2-trial
/Users/apple/.codex/bin/codex-heavy-task -- xcodebuild \
  -project /tmp/itquest-r2-trial/it.xcodeproj -scheme it -configuration Release \
  -destination 'generic/platform=iOS' -archivePath /tmp/itquest-r2-trial/ITQuestR2.xcarchive \
  CODE_SIGNING_ALLOWED=NO archive
```

R2で試す場合は、`r2/itquest-art-v1/` 配下のファイルを、試作用バケットの `itquest-art-v1/` に配置します。オブジェクトキーは元画像のSHA-256で、端末は取得した内容を照合します。下記のWorkerのHTTPS URLを生成コマンドの第2引数として指定します。URLなしで生成したビルドは同梱の画像を表示します。

## 無料枠内で止める試作用の配信設定

1. Workers Freeのアカウントで、Standardの試作用R2バケット `itquest-r2-prototype-20261111` を非公開で作成します。`r2.dev` とバケットのカスタムドメインを無効の状態にし、画像の読み出しをこのWorkerに集約します。
2. `it/` から `website/node_modules/.bin/wrangler deploy --config Scripts/r2-artwork-worker/wrangler.jsonc` で配信Workerをデプロイします。試作用の素材だけをバケットへアップロードします。
3. 通知を受け取るHTTPS Webhookを `website/node_modules/.bin/wrangler secret put R2_ALERT_WEBHOOK_URL --config Scripts/r2-artwork-worker/wrangler.jsonc` で設定します。Workerは通知本文の `text` と、イベント名、UTCの日付、読み出し件数、上限をJSONで送ります。Webhook設定前は通知イベントをWorkerのログで確認できます。
4. Workerの `workers.dev` URLから `/itquest-art-v1/<オブジェクトキー>` を取得し、元ファイルとSHA-256が一致することを確認してからiOS試作に接続します。

R2への読み出しを1日8,000件で通知し、10,000件目を許可した後は翌日09:00（日本時間）までHTTP 429を返します。読み出し枠を記録できない場合も配信を止めます。通知処理と読み出し制限は独立しており、通知に失敗した場合も上限は有効です。アプリはキャッシュ済みの画像を使い、キャッシュがなければ同梱の軽量画像を表示します。

このWorker経由の読み出しは31日で最大310,000件です。R2 Standardの無料枠はアカウントの利用量で計算されるので、他のバケットの利用、追加アップロードや保存量はCloudflareの請求画面で確認します。試作用の画像セットは約1.66 GBです。[R2公式料金](https://developers.cloudflare.com/r2/pricing/) · [Workers Freeの上限](https://developers.cloudflare.com/workers/platform/limits/)

ローカルで通知と停止を検証するには、`it/` で `/Users/apple/.codex/bin/codex-heavy-task -- node --test --test-concurrency=1 Scripts/r2-artwork-worker/worker.test.mjs` を実行します。

ホームやダンジョン・問題演習の背景、戦闘モンスター、限定ガチャのバナーでは、対応する元画像が取得できたときに差し替えます。取得中・未配信・圏外では同じ名前の同梱画像を表示します。100 MBのキャッシュ上限はR2から取得した画像ファイルに適用し、保存前に利用が古い画像から整理します。

所持オトモの軽量画像は同梱します。一度オンラインで同期すると、そのアカウントの所持一覧を端末に保存し、圏外で読み取り表示できます。試作の初回起動が圏外で、同期済みの所持情報がまだ端末にない場合は、オンラインで一度同期してください。容量はアーカイブのアプリ本体で概算し、配信時には端末別のApp Thinning Size Reportで確認します。

## 小学・中学・高校クエストの試作

元の3つのチェックアウトはそのまま使えます。`it/` から以下を実行すると、別フォルダーに各試作用Xcodeプロジェクトと、共通Worker用の画像ファイルを生成します。出力先には、まだ各アプリの試作がないディレクトリを指定します。

```sh
school_trial=/tmp/school-quest-r2-trial
mkdir -p "$school_trial"
/Users/apple/.codex/bin/codex-heavy-task -- swiftc -O Scripts/prepare-r2-artwork.swift \
  -o "$school_trial/prepare-catalog"
for school_app in drill chugaku koukou; do
  python3 Scripts/prepare-school-r2-artwork.py "$school_app" \
    --source-root /Users/apple/Desktop --output "$school_trial" \
    --worker-url https://itquest-r2-prototype.karirin419.workers.dev \
    --catalog-tool "$school_trial/prepare-catalog"
done
```

Xcodeのスキームは小学が `drill`、中学と高校が `chugaku` です。3アプリともホーム・演習・ストーリーの背景に同梱の軽量画像を使い、対応する元画像をWorkerから取得できた場合は切り替えます。小学クエストの試作では、現行画面が参照していない旧動画のデータセットも同梱から外します。所持オトモの画像は同梱し、アカウントごとに同期済みの一覧を圏外でも表示します。画像キャッシュはアプリごとに100 MBです。共通Workerの通知・停止しきい値はITを含めた4アプリの読み出しの合計に適用されます。
