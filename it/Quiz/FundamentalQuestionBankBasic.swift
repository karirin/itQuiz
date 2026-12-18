import Foundation

extension FundamentalQuestionBank {
    static let basic: [QuizQuestion] = [
////        QuizQuestion(
////            question: "あああああああああああああああああああああああああああああああああああああああああああああああああああああああああ",
////            choices: [
////                "電源ケーブル",
////                "Eメールの添付ファイル",
////                "モニター",
////                "キーボード"
////            ],
////            correctAnswerIndex: 1,
////            explanation: " Eメールの添付ファイルは、コンピュータウイルスの感染経路として非常に一般的です。不明な送信元からのメールの添付ファイルは開かないよう注意が必要です。"
////        )
        QuizQuestion(
            id: "fe.legacy.basic.001",
            question: "実行中のプログラムや作業データを一時的に保持し、電源を切ると通常内容が失われる主記憶はどれか。",
            choices: ["HDD", "ROM", "SSD", "RAM"],
            correctAnswerIndex: 3,
            explanation: "RAMは読書き可能な揮発性の主記憶として使う。ROMもCPUのアドレス空間に対応付けて読める場合があるため、「CPUが直接参照する」という条件だけでは区別できない。SSDとHDDは通常補助記憶として使う。ここでは作業用・読書き可能・揮発性という条件が判断点となる。"
        ),
            QuizQuestion(
            id: "fe.legacy.basic.002",
                question: "OSの役割として正しくないものはどれか？",
                choices: ["電源の供給", "ファイルシステムの管理", "アプリケーションの実行", "ハードウェアの制御"],
                correctAnswerIndex: 0,
                explanation: "OSはCPU時間、メモリ、ファイル、入出力等の資源と実行環境を管理する。装置へ電力を供給するのは電源装置、画像編集や業務計算はアプリケーションの役割である。OSがアプリを実行させる基盤であることと、OS自体がその業務機能を担当することは区別する。"
            ),
            QuizQuestion(
            id: "fe.legacy.basic.003",
                question: "インターネットへ直接公開するサーバに、ネットワーク層の配送先として割り当てるものはどれか。",
                choices: ["MACアドレス", "グローバルIPアドレス", "TCPのポート番号", "URLのパス部分"],
                correctAnswerIndex: 1,
                explanation: "IPアドレスはネットワーク層の論理的な配送先を表し、インターネットへ直接公開する場面ではグローバルIPを使う。MACはリンク内、ポートはアプリケーション等、パスはWeb資源の指定に関係する。プライベートIPもあるため、全てのIPアドレスが世界中で一意という説明は適切でない。"
            ),
        QuizQuestion(
            id: "fe.legacy.basic.004",
            question: "プログラムのバグを修正する作業を何というか？",
            choices: ["デバッギング", "エンコーディング", "エクスポーティング", "コンパイリング"],
            correctAnswerIndex: 0,
            explanation: "デバッギングは不具合の原因を調べて修正する活動である。テストは期待どおりに動くかを検証し、コンパイルはソースコードを変換する。リファクタリングは外部から見た振る舞いを保った内部構造の改善である。修正後には再テストや回帰テストも必要となる。"
        ),
            QuizQuestion(
            id: "fe.legacy.basic.005",
                question: "関係データベースの論理的な表構造を決めた後、採用DBMSに合わせて索引やデータの格納方法を検討する。この段階はどれか。",
                choices: ["論理設計", "概念設計", "物理設計", "業務要件定義"],
                correctAnswerIndex: 2,
                explanation: "物理設計ではDBMSや記憶装置の特性、性能等を踏まえて索引や格納方法等を決める。概念設計は業務上の実体と関係、論理設計は関係スキーマや正規化等を扱う。単に「表や列を決める」だけでは論理設計とも重なるため、製品や格納方式への依存が判断点となる。"
            ),
            QuizQuestion(
            id: "fe.legacy.basic.006",
                question: "オブジェクト指向プログラミングにおいて、オブジェクトの特性や振る舞いを定義したものを何というか？",
                choices: ["クラス", "メソッド", "プロパティ", "インスタンス"],
                correctAnswerIndex: 0,
                explanation: "クラスはオブジェクトの状態や振る舞いを定義する。インスタンスはその定義に基づく個々の実体、メソッドは振る舞い、フィールドやプロパティは状態を表す。クラスを設計図、インスタンスを実体として対応付けると、定義と生成した対象を取り違えにくい。"
            ),
            QuizQuestion(
            id: "fe.legacy.basic.007",
                question: "Webページの見た目やレイアウトを制御する技術は何か？",
                choices: ["HTML", "CSS", "JavaScript", "PHP"],
                correctAnswerIndex: 1,
                explanation: "CSSはHTML等の文書の表示、余白、色、配置等を指定する。HTMLは文書の構造、JavaScriptはイベントや処理の制御を担う。CSSにも動きやレイアウトの機能があるため、「動的」という語だけでJavaScriptと区別せず、文書構造・表示指定・処理の違いを見る。"
            )
        ,
            QuizQuestion(
            id: "fe.legacy.basic.008",
                question: "Javaでthrowにより通常の処理経路から異常を通知し、対応するcatch節で扱う仕組みはどれか。",
                choices: ["オーバーロード", "再帰処理", "例外処理", "動的ディスパッチ"],
                correctAnswerIndex: 2,
                explanation: "例外処理はthrow等で通知された異常をcatch等で扱い、回復や呼出し元への通知、後処理を行う。バグは不具合の原因を表す語で、例外と同義ではない。例外が発生しても全体が必ず終了するわけではなく、握りつぶさず適切な層で対応することが必要となる。"
            ),
            QuizQuestion(
            id: "fe.legacy.basic.009",
                question: "インターネットの基盤となる技術を何というか？",
                choices: ["HTTP", "HTML", "FTP", "TCP/IP"],
                correctAnswerIndex: 3,
                explanation: "TCP/IPは単一のプロトコルではなく、IP、TCP、UDP等を含むインターネットのプロトコル群を指す。IPはパケット配送、TCPは信頼性のある転送、HTTPやSMTPは用途別のアプリケーション通信を扱う。これらは互いに代用品ではなく階層を組み合わせて働く。"
            ),
            QuizQuestion(
            id: "fe.legacy.basic.010",
                question: "Javaで、生成後にそのオブジェクトの文字列内容を変更できないクラスはどれか。",
                choices: ["String", "StringBuilder", "StringBuffer", "char[]"],
                correctAnswerIndex: 0,
                explanation: "Stringのオブジェクトは不変で、連結等で内容を変えたように見える操作は新しい文字列を返す。StringBuilderとStringBufferは可変の文字列を構築でき、char配列の要素も変更できる。変数へ別オブジェクトを再代入できるかと、オブジェクト自体が不変かは別の性質である。"
            ),
            QuizQuestion(
            id: "fe.legacy.basic.011",
                question: "社員表で社員番号を行の代表的な識別子に選び、重複とNULLを禁止する。指定する制約はどれか。",
                choices: ["FOREIGN KEY", "PRIMARY KEY", "CHECK", "DEFAULT"],
                correctAnswerIndex: 1,
                explanation: "PRIMARY KEYは表の主キーを定め、一意性と非NULLを要求する。FOREIGN KEYは参照整合性、CHECKは値が条件を満たすか、DEFAULTは値を省略した場合の既定値を扱う。一意性だけならUNIQUEも関係するため、主キーとして選定したこととNULL禁止を条件から読み取る。"
            ),
            QuizQuestion(
            id: "fe.legacy.basic.012",
                question: "要求の変化に対応するため、短い期間ごとに動くソフトウェアを届け、利用者のフィードバックで優先順位を見直す開発の考え方はどれか。",
                choices: ["リバースエンジニアリング", "ウォーターフォール型の一括開発", "アジャイル開発", "ビッグバン移行"],
                correctAnswerIndex: 2,
                explanation: "アジャイル開発は小さな提供とフィードバックを通じた適応を重視する。単に反復するだけならスパイラル等にも当てはまる。リバースエンジニアリングは既存製品等の分析、ビッグバン移行は一括切替え。計画や文書を不要とする意味ではなく、価値と状況に応じて扱う。"
            ),
            QuizQuestion(
            id: "fe.legacy.basic.013",
                question: "OSの役割として正しくないものはどれか？",
                choices: ["ビジネスロジックの処理", "ネットワークの設定", "ファイルの管理", "ハードウェアの制御"],
                correctAnswerIndex: 0,
                explanation: "OSはCPU時間、メモリ、ファイル、入出力等の資源と実行環境を管理する。装置へ電力を供給するのは電源装置、画像編集や業務計算はアプリケーションの役割である。OSがアプリを実行させる基盤であることと、OS自体がその業務機能を担当することは区別する。"
            ),
            QuizQuestion(
            id: "fe.legacy.basic.014",
                question: "データベースの製品と主なデータモデルの組合せとして、適切なものはどれか。",
                choices: ["Cassandra ― ドキュメント型", "MySQL ― キー・バリュー型", "Redis ― キー・バリュー型", "MongoDB ― 関係型"],
                correctAnswerIndex: 2,
                explanation: "Redisはキーに対応付けて値や各種データ構造を扱うキー・バリュー型の代表例である。Cassandraはワイドカラム型、MySQLは表を中心に扱う関係型、MongoDBはドキュメント型として分類される。NoSQLは単一の製品名やドキュメント型だけの名称ではなく、非関係型の複数のデータモデルを含む総称である。RDBMSは関係データベース管理システムを意味する。"
            ),
            QuizQuestion(
            id: "fe.legacy.basic.015",
                question: "次のうち、オープンソースのWebサーバソフトウェアはどれか？",
                choices: ["WebLogic", "IIS", "WebSphere", "Apache"],
                correctAnswerIndex: 3,
                explanation: "Apache HTTP ServerはHTTPの要求へ応答するOSSのWebサーバである。ブラウザはページを取得・表示し、DBMSはデータを管理し、プログラミング言語は処理を記述する。Webシステムではこれらが連携するが役割は異なる。OSSであっても設定、更新、アクセス制御やログ等の運用は必要となる。"
            ),
            QuizQuestion(
            id: "fe.legacy.basic.016",
                question: "Javaで、初期化済みのローカル変数へ別の値を再代入できないようにする修飾子はどれか。",
                choices: ["public", "static", "final", "private"],
                correctAnswerIndex: 2,
                explanation: "finalを付けた変数は一度代入すると再代入できない。参照型では参照先を変えられないが、参照先オブジェクトの内容まで必ず不変になるわけではない。staticはクラスに属する要素、publicとprivateはアクセス制御に関係する。言語と適用対象を確認して意味を区別する。"
            ),
            QuizQuestion(
            id: "fe.legacy.basic.017",
                question: "次のうち、動的なWebページの生成に使用されるスクリプト言語はどれか？",
                choices: ["XML", "JavaScript", "HTML", "CSS"],
                correctAnswerIndex: 1,
                explanation: "JavaScriptはブラウザでのイベント処理や画面更新等に使え、Node.js等ではサーバ側でも動作する。Javaとは別の言語である。HTMLは文書の構造、CSSは主に表示を指定する。ブラウザで動くことだけが用途の全てではなく、非同期処理や実行環境も分けて理解する。"
            ),
            QuizQuestion(
            id: "fe.legacy.basic.018",
                question: "オブジェクト指向プログラミングにおける「継承」の主な目的は何か？",
                choices: ["コードの再利用", "データの保護", "高速な実行速度", "効率的なメモリ使用"],
                correctAnswerIndex: 0,
                explanation: "継承は既存の型との関係を定義し、その状態や振る舞いを引き継いで利用する仕組みで、重複の低減に役立つ。ただしコード再利用だけが目的ではなく、型としての関係や置換可能性も重要。単に似た処理があるから継承するのではなく、委譲や合成等も比較して設計する。"
            ),
        QuizQuestion(
            id: "fe.legacy.basic.019",
            question: "次のうち、オペレーティングシステム(OS)の役割ではないものはどれか？",
            choices: ["デバイス管理", "メモリ管理", "画像編集", "プロセス管理"],
            correctAnswerIndex: 2,
            explanation: "OSはCPU時間、メモリ、ファイル、入出力等の資源と実行環境を管理する。装置へ電力を供給するのは電源装置、画像編集や業務計算はアプリケーションの役割である。OSがアプリを実行させる基盤であることと、OS自体がその業務機能を担当することは区別する。"
        ),
           QuizQuestion(
            id: "fe.legacy.basic.020",
               question: "次のうち、プログラミング言語の1つであるのはどれか？",
               choices: ["HTML", "HTTP", "FTP", "Python"],
               correctAnswerIndex: 3,
               explanation: "Pythonは汎用のプログラミング言語で、データ処理、Web、機械学習、自動化等に利用できる。HTMLのようなマークアップ言語やCSSの表示指定、DBMS等の製品名とは分類が異なる。言語だけでシステムが完成するわけではなく、実行環境、ライブラリ、データやテスト等も組み合わせる。"
           ),
           QuizQuestion(
            id: "fe.legacy.basic.021",
               question: "ソフトウェアのバグを修正するためのソフトウェアの更新を何というか？",
               choices: ["Patch", "Upgrade", "Install", "Deploy"],
               correctAnswerIndex: 0,
               explanation: "パッチは不具合や脆弱性等を修正する更新で、機能追加を含む更新とは適用の主目的が異なる場合がある。配布元と対象版を確認し、依存関係、影響、戻し方や動作確認を計画する。更新しただけで全ての不具合が消えるとは限らず、緊急度と運用への影響を評価して適用する。"
           ),
           QuizQuestion(
            id: "fe.legacy.basic.022",
               question: "関係モデルに基づくDBMSの特徴として、適切なものはどれか。",
               choices: ["表とキーや整合性制約等を用いてデータを管理する。", "全ての行を単一の親子ツリーとしてのみ管理する。", "文書を一つの単位とし、表の概念を使用しない。", "キーに対する単一の値の取得だけを許し、表の結合は定義しない。"],
               correctAnswerIndex: 0,
               explanation: "関係モデルでは表としてデータを表し、キー、制約、結合等を用いる。階層型、文書指向、キーバリュー等とは中心となる構造が異なる。実際のRDBMSでもJSON等を保存・処理できるので、「非構造化データを扱うなら必ずRDBMSではない」という分類は不適切。データモデルと製品の拡張機能を区別する。"
           ),
           QuizQuestion(
            id: "fe.legacy.basic.023",
               question: "コンピュータネットワークにおいて、IPアドレスを動的に割り当てるプロトコルは何か？",
               choices: ["FTP", "DHCP", "DNS", "HTTP"],
               correctAnswerIndex: 1,
               explanation: "DHCPはIPアドレス、サブネットマスク、デフォルトゲートウェイ等の設定を端末へ配布する。DNSは名前解決、ARPはIPv4アドレスとMACアドレスの対応の確認である。自動割当ては認証そのものではなく、同じアドレスの固定使用を保証するものでもない。"
           ),
           QuizQuestion(
            id: "fe.legacy.basic.024",
               question: "次のうち、暗号技術を使用してデータの改ざんや盗聴を防ぐプロトコルはどれか？",
               choices: ["HTTP", "FTP", "SMTP", "HTTPS"],
               correctAnswerIndex: 3,
               explanation: "HTTPSはTLSで保護されたHTTP通信で、通信内容の機密性や改ざんへの対策と接続先の検証を行う。HTTPはそれ自体では暗号化を提供しない。暗号化された正規サイトでも、内容の正しさや業務上の信頼性まで保証されるものではない。"
           ),
           QuizQuestion(
            id: "fe.legacy.basic.025",
               question: "オブジェクトのフィールドを非公開にし、妥当性を検査する公開メソッドを通じて更新する設計が主に実現するものはどれか。",
               choices: ["多重継承", "カプセル化", "オーバーロード", "動的型付け"],
               correctAnswerIndex: 1,
               explanation: "カプセル化はデータと操作をまとめ、内部状態へのアクセスを制御する。更新を一切禁止することではなく、不変条件を保つ経路へ制限することができる。多重継承は複数の基底型との継承関係、オーバーロードは同名操作の定義、動的型付けは実行時の型の扱いに関係する。"
           ),
           QuizQuestion(
            id: "fe.legacy.basic.026",
               question: "次のうち、プログラムの実行中に発生する予期しない事態を扱うための仕組みは何か？",
               choices: ["ループ", "例外処理", "ポリモーフィズム", "再帰"],
               correctAnswerIndex: 1,
               explanation: "例外処理は処理中の異常を通常の経路から分離し、呼出し元への通知や回復、必要な後処理を行う仕組みである。常に即座にプログラム全体を停止するとは限らない。ループは繰返し、コールバックは所定の機会に呼び出す処理であり、例外の伝播とは役割が異なる。"
           ),
           QuizQuestion(
            id: "fe.legacy.basic.027",
               question: "受注表の顧客番号に、顧客表の主キーに存在する値だけを登録させたい。表間の参照整合性を保つ制約はどれか。",
               choices: ["FOREIGN KEY", "UNIQUE", "NOT NULL", "CHECKによる正数の指定"],
               correctAnswerIndex: 0,
               explanation: "外部キー制約は参照先のキーとの対応を管理する。UNIQUEは重複、NOT NULLは欠損、正数のCHECKは数値の範囲を制限するが、それだけでは顧客の存在を保証できない。関係モデルのリレーションは基本的に表を表す語であり、表間の参照関係そのものの別名ではない。"
           ),
        QuizQuestion(
            id: "fe.legacy.basic.028",
            question: "ファイル転送で、制御用接続とデータ用接続を分けるアプリケーション層のプロトコルはどれか。",
            choices: ["HTTP", "FTP", "SMTP", "SSH"],
            correctAnswerIndex: 1,
            explanation: "FTPは制御用とデータ用の接続を分ける。HTTPでもファイルを取得できるため「ファイル転送に使う」だけでは一意にならない。SMTPはメール配送、SSHは安全な遠隔操作等を扱う。通常のFTPは通信内容を暗号化しないため、保護が必要な場面では適切な方式を選ぶ。"
        ),
        QuizQuestion(
            id: "fe.legacy.basic.029",
            question: "OSIモデルの第3層は何ですか？",
            choices: ["トランスポート層", "セッション層", "データリンク層", "ネットワーク層"],
            correctAnswerIndex: 3,
            explanation: "OSI参照モデルの第3層はネットワーク層で、ネットワーク間の配送等を扱う。第2層はデータリンク、第4層はトランスポート、第7層はアプリケーション。層番号を覚えるだけでなく、MACでのリンク内転送、IPでの経路選択、TCPの再送、HTTPの要求・応答を対応付ける。"
        ),
        QuizQuestion(
            id: "fe.legacy.basic.030",
            question: "どのプログラミング言語が主に統計計算とデータ分析に使用されますか？",
            choices: ["R", "Java", "C++", "PHP"],
            correctAnswerIndex: 0,
            explanation: "Rは統計計算やデータ分析、可視化に使われる言語・環境で、統計用の関数やパッケージが充実している。Python等でも同じ分野の処理は可能であり、Rだけが分析できるという意味ではない。目的、既存資産、ライブラリや保守体制を踏まえて言語を選び、計算の前提と結果を検証する。"
        ),
        QuizQuestion(
            id: "fe.legacy.basic.031",
            question: "インターネットの主なバックボーンプロトコルは何ですか？",
            choices: ["FTP", "TCP/IP", "HTTP", "UDP"],
            correctAnswerIndex: 1,
            explanation: "TCP/IPは単一のプロトコルではなく、IP、TCP、UDP等を含むインターネットのプロトコル群を指す。IPはパケット配送、TCPは信頼性のある転送、HTTPやSMTPは用途別のアプリケーション通信を扱う。これらは互いに代用品ではなく階層を組み合わせて働く。"
        ),
        QuizQuestion(
            id: "fe.legacy.basic.032",
            question: "どのツールや技術がバージョン管理に使用されますか？",
            choices: ["Git", "Jenkins", "Kubernetes", "Docker"],
            correctAnswerIndex: 0,
            explanation: "Gitは分散型のバージョン管理システムで、変更の履歴やブランチを管理する。commitはローカル履歴への記録、pushはリモートへの送信、pullはリモートの取得と統合、cloneはリポジトリの複製である。既存の作業へ取り込むことと、新たに複製することを区別する。"
        ),
        QuizQuestion(
            id: "fe.legacy.basic.033",
            question: "どのデータ構造が先入れ先出り（FIFO）の原則に従いますか？",
            choices: ["ツリー", "グラフ", "スタック", "キュー"],
            correctAnswerIndex: 3,
            explanation: "キューは先入れ先出し（FIFO）で、先に追加した要素から取り出す。スタックは後入れ先出し（LIFO）。配列や連結リストは保持の実装方法であり、キューの取出し規則とは別の分類である。操作を追跡するときは、残っている要素の先頭を確認する。"
        ),
        QuizQuestion(
            id: "fe.legacy.basic.034",
            question: "HTTPのPUTを使い、クライアントが指定したURIに、それまで存在しなかったリソースを作成した。サーバが作成成功を通知するステータスコードはどれか。",
            choices: ["200 OK", "201 Created", "204 No Content", "409 Conflict"],
            correctAnswerIndex: 1,
            explanation: "PUTで対象URIに新しいリソースを作成した場合は201 Createdを返す。既存リソースを正常に置き換えた場合は200 OK又は204 No Contentとなる。409 Conflictは対象の状態等との競合を示し、作成成功ではない。POSTだけでなくPUTでも新規作成は可能であり、メソッドの意味と操作結果のステータスを分けて理解する。"
        ),
        QuizQuestion(
            id: "fe.legacy.basic.035",
            question: "どのポート番号がHTTPに割り当てられていますか？",
            choices: ["22", "21", "80", "443"],
            correctAnswerIndex: 2,
            explanation: "HTTPはWebの要求と応答を定めるアプリケーション層のプロトコルで、通常のHTTPの既定ポートは80である。HTTPSの既定ポートは443。TCPは転送を支える別の階層であり、ポートを変えることだけで通信内容が暗号化されるわけではない。"
        ),
        QuizQuestion(
            id: "fe.legacy.basic.036",
            question: "どのLinuxコマンドがディレクトリの内容を一覧表示しますか？",
            choices: ["ls", "mv", "rm", "cd"],
            correctAnswerIndex: 0,
            explanation: "lsはディレクトリ中の名前や情報を一覧表示する。cdは作業ディレクトリの変更、pwdは現在位置の表示、mkdirは作成に使う。lsのオプションにより隠しファイルや詳細等も確認できる。名前の表示とファイル内容の表示は異なり、目的に応じてcat等の別のコマンドを使う。"
        ),
        QuizQuestion(
            id: "fe.legacy.basic.037",
            question: "ソフトウェア開発において、ユニットテストは何をテストしますか？",
            choices: ["システム全体", "ユーザーインターフェース", "個々の関数やメソッド", "統合部分"],
            correctAnswerIndex: 2,
            explanation: "テストは対象が期待どおりに動くかを確認する活動である。単体では関数やモジュール、結合ではインターフェース、システムテストでは全体を検証する。要件定義は何を実現するか、設計は実現方法、実装はコード等の作成を担う。テストは最後の工程だけでなく、開発中にも繰り返し行う。"
        ),
        QuizQuestion(
            id: "fe.legacy.basic.038",
            question: "どのHTMLタグを使用して、順序なしリストを作成しますか？",
            choices: ["<ol>", "<dl>", "<li>", "<ul>"],
            correctAnswerIndex: 3,
            explanation: "ulは順序を持たないリストを表し、各項目をliで記述する。olは順序付きリスト、dlは用語と説明等の関連を表すリストである。箇条書き記号等の見た目はCSSで変更できるため、表示される記号だけでなく、内容に順序の意味があるかに応じて要素を選ぶ。"
        ),
        QuizQuestion(
            id: "fe.legacy.basic.039",
            question: "どのプロトコルがWebサーバーとブラウザ間で安全な通信を提供しますか？",
            choices: ["HTTPS", "SMTP", "HTTP", "FTP"],
            correctAnswerIndex: 0,
            explanation: "HTTPSはTLSで保護されたHTTP通信で、通信内容の機密性や改ざんへの対策と接続先の検証を行う。HTTPはそれ自体では暗号化を提供しない。暗号化された正規サイトでも、内容の正しさや業務上の信頼性まで保証されるものではない。"
        ),
        QuizQuestion(
            id: "fe.legacy.basic.040",
            question: "どのデータベース言語がデータの操作とクエリに使用されますか？",
            choices: ["HTML", "SQL", "CSS", "XML"],
            correctAnswerIndex: 1,
            explanation: "SQLのSELECTは行や列を選んで検索する文で、WHEREで対象行、JOINで表の結合、GROUP BYと集計関数でグループごとの計算を指定する。INSERTは追加、UPDATEは変更、DELETEは削除に使う。複数表を扱う場合も単にSELECTという語だけでなく、結合条件による行数の変化を確認する。"
        ),
        QuizQuestion(
            id: "fe.legacy.basic.041",
            question: "ルータが、宛先IPアドレスから転送先を選ぶために主に参照するものはどれか。",
            choices: ["TCPの受信ウィンドウ", "ARPキャッシュだけ", "DNSのMXレコード", "ルーティングテーブル"],
            correctAnswerIndex: 3,
            explanation: "ルータは宛先ネットワーク等に対応する経路情報から次ホップや出力先を決める。ARPは同じリンク上のIPとMACの対応付け、MXはメール配送先、TCP受信ウィンドウはフロー制御に関係する。パケットを転送する機器は他にもあるため、層と判断に使う情報を区別する。"
        ),
        QuizQuestion(
            id: "fe.legacy.basic.042",
            question: "どのソフトウェア開発フレームワークがRubyで書かれていますか？",
            choices: ["Spring Boot", "Ruby on Rails", "Django", "Flask"],
            correctAnswerIndex: 1,
            explanation: "Ruby on RailsはRubyを用いたWebアプリケーションのフレームワークで、MVC等の構成や規約を利用する。言語そのものやWebサーバ製品、DBMSとは異なる。ルーティング、表示、データ操作等を支援するが、業務ルール、認可、入力検証、テストや運用は開発側で設計する必要がある。"
        ),
        QuizQuestion(
            id: "fe.legacy.basic.043",
            question: "どのプロトコルがコンピュータのホスト名をIPアドレスに変換しますか？",
            choices: ["DHCP", "HTTP", "DNS", "FTP"],
            correctAnswerIndex: 2,
            explanation: "DNSはドメイン名とIPアドレス等の対応を問い合わせる仕組みである。DHCPは端末へのIP設定の配布、NTPは時刻同期、ARPは同じリンク上でIPv4アドレスに対応するMACアドレスの解決を行う。名前解決とアドレスの割当てを混同しない。"
        ),
        QuizQuestion(
            id: "fe.legacy.basic.044",
            question: "関数を変数へ代入し、別の関数の引数として渡せる。この性質を何というか。",
            choices: ["動的スコープ", "末尾再帰", "第一級関数", "遅延評価"],
            correctAnswerIndex: 2,
            explanation: "第一級関数は関数を値として代入・受渡し・返却等に使える性質である。関数型プログラミングで重要だが、他のパラダイムを採る多くの言語も備える。末尾再帰は呼出し位置、動的スコープは名前解決、遅延評価は評価の時期に関係し、相互に同義ではない。"
        ),
        QuizQuestion(
            id: "fe.legacy.basic.045",
            question: "どのツールがコンテナオーケストレーションに使用されますか？",
            choices: ["Kubernetes", "Jenkins", "Docker", "Git"],
            correctAnswerIndex: 0,
            explanation: "Kubernetesはコンテナ化したアプリケーションの配置、再起動、スケーリング等を管理するオーケストレーション基盤である。Gitは変更履歴、Jenkinsはビルド等の自動化、コンテナランタイムはコンテナの実行を担う。関連する道具でも管理対象と責任範囲が異なる。"
        ),
        QuizQuestion(
            id: "fe.legacy.basic.046",
            question: "どのアルゴリズム分類が問題の最適な解決策を見つけることを目的としていますか？",
            choices: ["検索アルゴリズム", "暗号化アルゴリズム", "最適化アルゴリズム", "ソートアルゴリズム"],
            correctAnswerIndex: 2,
            explanation: "最適化問題は制約を満たす候補の中から目的関数が最良となる解を求める。解の有無を問う決定問題や、要素を順序付ける整列等とは問う内容が異なる。最適化のためのアルゴリズムには厳密解法や近似・発見的手法等があり、計算量と解の品質を条件に応じて比較する。"
        ),
        QuizQuestion(
            id: "fe.legacy.basic.047",
            question: "追加の処理系を組み込まない通常のWebブラウザで、DOMのイベントハンドラを記述する標準的なスクリプト言語はどれか。",
            choices: ["Ruby", "Java", "Python", "JavaScript"],
            correctAnswerIndex: 3,
            explanation: "JavaScriptは通常のブラウザに実行環境があり、DOMのイベント処理等に使う。Python等も追加の処理系や変換を使う実行方法があるため「ブラウザで実行可能」という条件だけでは広すぎる。Javaとは別の言語であり、サーバ側でJavaScriptを使うこともできる。"
        ),
        QuizQuestion(
            id: "fe.legacy.basic.048",
            question: "一般的なJavaのコンパイルと実行の流れとして、適切なものはどれか。",
            choices: ["ソース→CPU固有の機械語だけ→JVMによるバイトコード変換", "ソース→バイトコード→WebブラウザによるHTML解釈", "ソース→バイトコード→JVMによる解釈実行やJITコンパイル", "ソース→SQL文→DBMSによるクラスファイル実行"],
            correctAnswerIndex: 2,
            explanation: "一般的にはjavacでバイトコードを生成し、JVMが実行する。JVMは解釈実行や実行時のJITコンパイル等を組み合わせられる。「コンパイルする言語」と「解釈実行する言語」を排他的に分類すると実際の方式を捉えにくい。AOT等の方式もあるため、この設問では一般的なJVMの流れを問う。"
        ),
        QuizQuestion(
            id: "fe.legacy.basic.049",
            question: "事業者が提供する完成済みの業務アプリケーションをブラウザで利用し、利用者はアプリケーション自体やOSを保守せず、利用者設定等だけを行う。このサービスモデルはどれか。",
            choices: ["FaaS", "IaaS", "SaaS", "PaaS"],
            correctAnswerIndex: 2,
            explanation: "SaaSは事業者が運用するアプリケーションを利用するモデルで、利用者が行うのは利用者設定等である。PaaSでは利用者が自分のアプリケーションを配備・管理し、IaaSでは仮想マシン上のOS等も利用者が管理する。FaaSはイベント等で起動する関数を配備するモデルである。「基盤の管理が不要」だけではPaaS等も該当するため、完成済みアプリを利用するという条件が重要となる。"
        ),
        QuizQuestion(
            id: "fe.legacy.basic.050",
            question: "メールクライアントから送信サーバへのメール提出や、メールサーバ間の配送に用いるプロトコルはどれか。",
            choices: ["IMAP", "SMTP", "POP3", "DNS"],
            correctAnswerIndex: 1,
            explanation: "SMTPはメールの送信・配送を扱う。受信箱のメールを読む機能は主にIMAPやPOP3が担い、DNSは名前解決や配送先のMXレコード等に関係する。「送受信」とひとまとめにすると役割が曖昧になる。送信経路と受信箱へのアクセスを分けて理解する。"
        ),
        QuizQuestion(
            id: "fe.legacy.basic.051",
            question: "ビットとバイトの関係は何ですか？",
            choices: ["1バイト = 1024ビット", "1ビット = 8バイト", "1ビット = 1024バイト", "1バイト = 8ビット"],
            correctAnswerIndex: 3,
            explanation: "この設問で用いる1バイトは8ビットで、例えば4バイトは32ビットとなる。ビットは0又は1を表す単位で、8ビットでは2⁸＝256通りを表せる。記憶容量のBと通信速度のbを混同しないよう、単位を確認する。バイト数をビット数へ換算するときは8を掛ける。"
        ),
        QuizQuestion(
            id: "fe.legacy.basic.052",
            question: "どのOSがオープンソースソフトウェアですか？",
            choices: ["MS-DOS", "macOS", "Windows", "Linux"],
            correctAnswerIndex: 3,
            explanation: "LinuxはOSSのカーネルであり、一般にはそれを含むディストリビューションをOSとして利用する。カーネル、周辺ソフト、配布形態を区別する。OSSでもライセンス条件があり、全てが同じ条件や同じ有償サポート範囲とは限らない。利用する構成、保守期間、運用体制も確認する。"
        ),
        QuizQuestion(
            id: "fe.legacy.basic.053",
            question: "SQLのどのコマンドを使用して、データベースからデータを取得しますか？",
            choices: ["DELETE", "SELECT", "INSERT", "UPDATE"],
            correctAnswerIndex: 1,
            explanation: "SQLのSELECTは行や列を選んで検索する文で、WHEREで対象行、JOINで表の結合、GROUP BYと集計関数でグループごとの計算を指定する。INSERTは追加、UPDATEは変更、DELETEは削除に使う。複数表を扱う場合も単にSELECTという語だけでなく、結合条件による行数の変化を確認する。"
        ),
        QuizQuestion(
            id: "fe.legacy.basic.054",
            question: "どのネットワークトポロジーで、各デバイスが中央のハブに接続されていますか？",
            choices: ["リング", "メッシュ", "スター", "バス"],
            correctAnswerIndex: 2,
            explanation: "スター型は中央装置へ各端末を個別に接続する。リング型は閉路、バス型は共通の伝送路、メッシュ型は複数のノード間を網状に接続する。端末への一本の接続の障害と、中央装置の障害では影響範囲が異なるため、形状だけでなく障害点と冗長化も考える。"
        ),
        QuizQuestion(
            id: "fe.legacy.basic.055",
            question: "アジャイル開発で小さくリリースを重ねる主な狙いとして、適切なものはどれか。",
            choices: ["最初の要求を固定し、以後の変更要求を全て拒否する。", "価値や仮説を早期に確かめ、次の計画へ反映する。", "テストを最終リリースまで行わず、実装速度を優先する。", "全機能が完成するまで利用者へ成果を示さない。"],
            correctAnswerIndex: 1,
            explanation: "小さく動く成果を提供することで、価値や要求の認識を早期に検証し、優先順位を適応させる。単に工程を短く分割するだけでは効果が出ない。継続的な品質確認や利用者との協働も必要で、アジャイルはテストや計画を省くための口実ではない。"
        ),
        QuizQuestion(
            id: "fe.legacy.basic.056",
            question: "IPv4アドレスは何ビットですか？",
            choices: ["128ビット", "16ビット", "32ビット", "64ビット"],
            correctAnswerIndex: 2,
            explanation: "IPv4アドレスは32ビットで、8ビットずつ四つの値をドットで区切る表記を用いる。IPv6は128ビットである。理論上のビット列の数と、実際に端末へ割り当てられる個数は、予約範囲やネットワーク等の条件によって異なる。アドレス全体の長さとプレフィックス長も区別する。"
        ),
        QuizQuestion(
            id: "fe.legacy.basic.057",
            question: "HTMLで、画像のURLをsrc属性に、代替テキストをalt属性に指定する要素はどれか。",
            choices: ["source", "picture", "img", "figure"],
            correctAnswerIndex: 2,
            explanation: "imgはsrcで画像を指定し、altで代替テキストを記述する。pictureは複数の画像候補とimgをまとめ、sourceは候補や媒体を示し、figureは図等をひとまとまりにする。pictureも画像表示に関係するため、具体的な属性と役割で区別する。代替テキストは装飾か情報かに応じて適切に設定する。"
        ),
        QuizQuestion(
            id: "fe.legacy.basic.058",
            question: "どのプロトコルがWebブラウザとWebサーバー間の通信に使用されますか？",
            choices: ["TCP", "FTP", "SMTP", "HTTP"],
            correctAnswerIndex: 3,
            explanation: "HTTPはWebの要求と応答を定めるアプリケーション層のプロトコルで、通常のHTTPの既定ポートは80である。HTTPSの既定ポートは443。TCPは転送を支える別の階層であり、ポートを変えることだけで通信内容が暗号化されるわけではない。"
        ),
        QuizQuestion(
            id: "fe.legacy.basic.059",
            question: "同容量のディスク2台に同じデータを書き込み、1台の故障後も読み出せる構成にする。ストライピングを行わない場合、この構成のRAIDレベルはどれか。",
            choices: ["RAID 1", "RAID 5", "RAID 0", "RAID 10"],
            correctAnswerIndex: 0,
            explanation: "RAID 1は同じデータを複数のディスクへ記録するミラーリングで、2台構成なら1台故障後も残る1台から読み出せる。RAID 0はストライピングだけで冗長性がない。RAID 5は分散パリティを使い、通常3台以上が必要。RAID 10もミラーリングを含むが、ストライピングと組み合わせる構成であり、設問の「2台・ストライピングなし」とは異なる。RAIDは誤削除等に備えるバックアップの代わりにはならない。"
        ),
        QuizQuestion(
            id: "fe.legacy.basic.060",
            question: "Webページの構造、表示、イベント処理の対応として、適切なものはどれか。",
            choices: ["構造はHTML、表示はJavaScript、イベント処理はCSS", "構造はCSS、表示はHTML、イベント処理はJavaScript", "構造はJavaScript、表示はCSS、イベント処理はHTML", "構造はHTML、表示はCSS、イベント処理はJavaScript"],
            correctAnswerIndex: 3,
            explanation: "HTMLは見出しや段落等の構造と意味、CSSは色や配置等の表示、JavaScriptはクリック等のイベント処理を担う。CSSにもアニメーション等があるため、単に動くかどうかでは区別しない。複数の技術を組み合わせるWeb開発では、各役割と実行する場所を対応付けて理解する。"
        ),
        QuizQuestion(
            id: "fe.legacy.basic.061",
            question: "どのデータベース管理システムがオープンソースですか？",
            choices: ["Oracle Database", "Microsoft SQL Server", "IBM Db2", "MySQL"],
            correctAnswerIndex: 3,
            explanation: "MySQLは関係モデルで表を管理し、SQLで操作するDBMSで、OSSとして提供される版がある。ライセンスや商用提供の条件は利用する版や配布形態等を確認する。表の一意性や参照、更新の整合性を保つにはキーや制約、トランザクション等を設計し、製品を導入しただけで任せきりにしない。"
        ),
        QuizQuestion(
            id: "fe.legacy.basic.062",
            question: "配列をピボットとの大小関係で分割し、分割した領域を再帰的に整列するソートはどれか。",
            choices: ["バブルソート", "選択ソート", "クイックソート", "挿入ソート"],
            correctAnswerIndex: 2,
            explanation: "クイックソートはピボットで分割する方式で、平均計算量はO(n log n)、単純な実装の最悪はO(n²)となる。選択は最小値等の選出、バブルは隣接交換、挿入は整列済み部分への挿入を繰り返す。最適な方式はデータ量や整列状態、安定性等の条件で変わり、常に最速とはいえない。"
        ),
        // 追加 2024/3/4
        QuizQuestion(
            id: "fe.legacy.basic.063",
            question: "Web開発におけるフロントエンドとバックエンドの主な違いは何か？",
            choices: [
                "フロントエンドはセキュリティ対策に関わり、バックエンドはパフォーマンス最適化に関わる",
                "フロントエンドはクライアントサイドの開発に関わり、バックエンドはサーバーサイドの開発に関わる",
                "フロントエンドはデータベース管理に専念し、バックエンドはユーザーインターフェースの設計に専念する",
                "フロントエンドはハードウェア設計に関わり、バックエンドはソフトウェア開発に関わる"
            ],
            correctAnswerIndex: 1,
            explanation: "フロントエンド開発はウェブサイトのユーザーインターフェースとユーザーエクスペリエンスを担当し、バックエンド開発はサーバー、アプリケーション、データベースの管理といったサーバーサイドの機能を担当します。"
        ),
         QuizQuestion(
            id: "fe.legacy.basic.064",
            question: "プログラミングにおける「ポリモーフィズム」とは何か？",
            choices: [
                "プログラムが実行時にその形を変える能力",
                "異なる機能を持つ複数のオブジェクトが同じ名前のメソッドを使用すること",
                "単一のインターフェースを通じて異なるデータ型に対して同じ操作を適用できる能力",
                "ソースコードが複数のプログラミング言語で書かれていること"
            ],
            correctAnswerIndex: 2,
            explanation: "ポリモーフィズムはオブジェクト指向プログラミングの概念の一つで、異なるクラスのオブジェクトが同じインターフェースやメソッドを通じて操作されることを指します。"
        ),
         QuizQuestion(
            id: "fe.legacy.basic.065",
            question: "クラウドコンピューティングにおいて、インフラストラクチャー（サーバー、ストレージなど）をサービスとして提供するモデルは何か？",
            choices: [
                "Software as a Service (SaaS)",
                "Infrastructure as a Service (IaaS)",
                "Function as a Service (FaaS)",
                "Platform as a Service (PaaS)"
            ],
            correctAnswerIndex: 1,
            explanation: "IaaSは、仮想化されたコンピューティングリソースをインターネット経由で提供するクラウドコンピューティングのサービスモデルで、ユーザーはオンデマンドでインフラストラクチャーを利用し、管理することができます。"
        ),
         QuizQuestion(
            id: "fe.legacy.basic.066",
             question: "スクラムで、チームの作業方法や協働を振り返り、品質と効果を高める改善を計画するイベントはどれか。",
             choices: ["スプリントレトロスペクティブ", "スプリントレビュー", "デイリースクラム", "スプリントプランニング"],
             correctAnswerIndex: 0,
             explanation: "レトロスペクティブは人、相互作用、プロセス、ツール等を振り返って改善を計画する。レビューは成果と今後の適応、デイリーは日々の計画調整、プランニングはスプリントの計画を扱う。成果物を確認する場と、仕事の進め方を改善する場を混同しない。"
         ),
         QuizQuestion(
            id: "fe.legacy.basic.067",
             question: "Webアプリがサーバ側にログイン状態を保存し、推測困難な識別子をCookieでブラウザへ渡す。この説明として適切なものはどれか。",
             choices: ["Cookieとサーバ側セッションは同じ保存場所を指す別名である。", "Cookieには必ず利用者のパスワードを平文で保存する。", "Cookieは識別子の受渡しに使い、サーバ側の状態と対応付ける。", "Cookieを削除しても、認証なしで必ず同じセッションを再利用できる。"],
             correctAnswerIndex: 2,
             explanation: "Cookieはブラウザに保持して要求時に送る仕組みで、セッションIDの受渡しに使える。セッションは複数要求をまたぐ状態の管理で、ここではサーバ側に保存している。パスワードをCookieへ平文保存する必要はない。識別子漏えいへの対策、失効、期限や属性の設定も重要となる。"
         ),
         QuizQuestion(
            id: "fe.legacy.basic.068",
             question: "インターネットのドメイン名システム(DNS)において、ドメイン名をIPアドレスに変換するサーバーは何と呼ばれるか？",
             choices: ["メールサーバー", "ファイルサーバー", "Webサーバー", "DNSサーバー"],
             correctAnswerIndex: 3,
             explanation: "DNSはドメイン名とIPアドレス等の対応を問い合わせる仕組みである。DHCPは端末へのIP設定の配布、NTPは時刻同期、ARPは同じリンク上でIPv4アドレスに対応するMACアドレスの解決を行う。名前解決とアドレスの割当てを混同しない。"
         ),
         QuizQuestion(
            id: "fe.legacy.basic.069",
             question: "ネットワークセキュリティで用いられる、暗号化と復号化の鍵が異なる暗号方式は何か？",
             choices: ["非対称鍵暗号方式", "デジタル署名", "ハッシュ関数", "対称鍵暗号方式"],
             correctAnswerIndex: 0,
             explanation: "RSAは公開鍵と秘密鍵の組を使う公開鍵暗号の代表例である。暗号化では受信者の公開鍵で保護し、対応する秘密鍵で復号する。AES等の共通鍵暗号は同じ鍵を共有して使う。署名と暗号化では鍵の用途が異なり、RSAを使うことだけで相手の身元が分かるわけではない。"
         ),
         QuizQuestion(
            id: "fe.legacy.basic.070",
            question: "ウェブ開発における「レスポンシブデザイン」の主な目的は何か？",
            choices: [
                "ウェブサイトのセキュリティを強化する",
                "異なるデバイスサイズでの表示を最適化する",
                "ウェブページのローディング時間を短縮する",
                "ウェブサイトの検索エンジン最適化（SEO）を改善する"
            ],
            correctAnswerIndex: 1,
            explanation: "レスポンシブデザインは、スマートフォン、タブレット、デスクトップなど、異なるデバイスサイズに対応し、ユーザーに適切な表示を提供するウェブデザインのアプローチです。"
        ),
          QuizQuestion(
            id: "fe.legacy.basic.071",
              question: "発注者が事前に合意した受入基準に照らし、納入物を受け入れられるか判断するためのテストはどれか。",
              choices: ["受入テスト", "単体テスト", "結合テスト", "負荷テスト"],
              correctAnswerIndex: 0,
              explanation: "受入テストは発注者等が受入基準への適合を確認する。実際の利用環境で行うこともあるが、環境だけでテストの種類は決まらない。単体は小さな単位、結合は単位間、負荷は性能等を確認する。目的と誰が何を判断するかを基準に分類する。"
          ),
          QuizQuestion(
            id: "fe.legacy.basic.072",
              question: "プログラミング言語における「ポリモーフィズム」とは何を指すか？",
              choices: ["共通のインターフェースに異なる実装を割り当てる能力", "検出したエラーをプログラムが自動修正する機能", "一つの変数が異なる型の値を保持する能力", "処理の実行時間を短縮して性能を上げる技術"],
              correctAnswerIndex: 0,
              explanation: "ポリモーフィズムは共通の操作を通じて、対象の型に応じた異なる実装を利用する考え方である。継承は既存の型との関係を定義し、カプセル化は内部状態と操作の境界を設ける。単に一つの変数の型が変わることや、コードの高速化そのものとは異なる。"
          ),
          QuizQuestion(
            id: "fe.legacy.basic.073",
             question: "クラウドコンピューティングにおいて、サーバー、ストレージ、ネットワークなどのコンピューティングリソースをオンデマンドで提供するサービスモデルは何か？",
             choices: [
                 "Function as a Service (FaaS)",
                 "Platform as a Service (PaaS)",
                 "Software as a Service (SaaS)",
                 "Infrastructure as a Service (IaaS)"
             ],
             correctAnswerIndex: 3,
             explanation: "IaaSは、仮想化されたコンピューティングリソースをインターネット経由で提供するクラウドコンピューティングのサービスモデルです。ユーザーは必要に応じてリソースをスケールアップまたはダウンできます。"
         ),
          QuizQuestion(
            id: "fe.legacy.basic.074",
             question: "Webアプリケーションにおける「RESTful API」とは、どのような特徴を持つAPIのことか？",
             choices: [
                 "専用のプロトコルを必要とするAPI",
                 "XMLベースのメッセージフォーマットを使用するAPI",
                 "HTTPメソッドを用いてリソースの状態を操作するAPI",
                 "ステートフルな通信を行うAPI"
             ],
             correctAnswerIndex: 2,
             explanation: "RESTful APIは、HTTPメソッド（GET、POST、PUT、DELETEなど）を用いてリソースの状態を操作し、Webサービスのインターフェースとして機能するAPIです。これにより、シンプルで柔軟なアプリケーション構築が可能になります。"
         ),
          QuizQuestion(
            id: "fe.legacy.basic.075",
             question: "ブロックチェーン技術が最も注目されている用途は何か？",
             choices: [
                 "クラウドストレージ",
                 "オンライン広告",
                 "ソーシャルネットワーキング",
                 "仮想通貨"
             ],
             correctAnswerIndex: 3,
             explanation: "ブロックチェーン技術は、仮想通貨（特にビットコイン）の基盤技術として最も注目されています。この技術により、中央機関の介在なく取引の信頼性を保証することが可能になります。"
         ),
         QuizQuestion(
            id: "fe.legacy.basic.076",
            question: "ソフトウェアテストにおいて、システム全体が要件を満たしているかどうかを検証するテストは何か？",
            choices: [
                "インテグレーションテスト",
                "受け入れテスト",
                "ユニットテスト",
                "システムテスト"
            ],
            correctAnswerIndex: 3,
            explanation: "システムテストは、ソフトウェア開発プロセスにおいて、システム全体が設計要件やビジネス要件を満たしているかどうかを検証するテストフェーズです。この段階で、ソフトウェアの機能、セキュリティ、性能などが評価されます。"
        ),
         QuizQuestion(
            id: "fe.legacy.basic.077",
            question: "データベースにおける「トランザクション」とは、どのようなものを指すか？",
            choices: [
                "データの一時的な保存領域",
                "データベース内のテーブルやカラム",
                "一連の操作が全てまたは全く実行される一つの単位",
                "データベースへのアクセスログ"
            ],
            correctAnswerIndex: 2,
            explanation: "トランザクションは、一連のデータベース操作が全て成功するか、一つでも失敗した場合は何も実行されないようにすることを保証するプロセスの単位です。これにより、データの整合性が保たれます。"
        ),
         QuizQuestion(
            id: "fe.legacy.basic.078",
             question: "ウェブサイトのユーザーインターフェースを動的に変更するために使用される技術は何か？",
             choices: ["JavaScript", "CSS", "PHP", "HTML"],
             correctAnswerIndex: 0,
             explanation: "JavaScriptはブラウザでのイベント処理や画面更新等に使え、Node.js等ではサーバ側でも動作する。Javaとは別の言語である。HTMLは文書の構造、CSSは主に表示を指定する。ブラウザで動くことだけが用途の全てではなく、非同期処理や実行環境も分けて理解する。"
         ),
         QuizQuestion(
            id: "fe.legacy.basic.079",
             question: "ソフトウェア開発プロジェクトで使用される、製品のリリース前に発見されたバグを管理するプロセスは何というか？",
             choices: ["パフォーマンスモニタリング", "コードレビュー", "バグトラッキング", "バージョンコントロール"],
             correctAnswerIndex: 2,
             explanation: "バグトラッキングは不具合の報告、再現条件、担当、優先度、修正・確認状況等を記録して追跡する活動である。コード変更の履歴管理や、実行中の性能監視とは中心的な対象が異なる。リリース前だけに限らず、運用後の報告も管理し、修正後の確認と関連する変更を追跡できるようにする。"
         ),
         QuizQuestion(
            id: "fe.legacy.basic.080",
            question: "データを構造化する際に用いられる、キーと値のペアで構成されるデータ構造は何か？",
            choices: [
                "リスト",
                "セット",
                "配列",
                "マップ（辞書）"
            ],
            correctAnswerIndex: 3,
            explanation: "マップ（辞書）は、キーと値のペアでデータを構造化するために使用されるデータ構造です。キーを通じて値を効率的に検索できます。"
        ),
          QuizQuestion(
            id: "fe.legacy.basic.081",
              question: "複数の中継を経由し、層状の暗号を各中継で順に扱うオニオンルーティングを利用するネットワークはどれか。",
              choices: ["Tor", "一般的な単一VPNトンネル", "VLAN", "DNS"],
              correctAnswerIndex: 0,
              explanation: "Torはオニオンルーティングで通信経路の対応を追跡しにくくする。VPNも通信の保護に使うが、一般的な一つのVPN接続と多段中継の方式は異なる。VLANは論理的なLAN分割、DNSは名前解決を担う。Torの利用だけで端末侵害や利用者の行動による特定まで防げるわけではない。"
          ),
          QuizQuestion(
            id: "fe.legacy.basic.082",
             question: "オープンソースソフトウェアプロジェクトでソースコードの変更や貢献を追跡するために一般的に使用されるシステムは何か？",
             choices: ["Jira", "Bugzilla", "Trello", "GitHub"],
             correctAnswerIndex: 3,
             explanation: "GitHubは、ソフトウェア開発プロジェクトでソースコードの管理、変更追跡、貢献を容易にするために広く使用されるプラットフォームです。オープンソースプロジェクトでのコラボレーションに特に役立ちます。"
         ),
          QuizQuestion(
            id: "fe.legacy.basic.083",
             question: "ソフトウェア開発プロジェクトにおける「スプリント」とは何か？",
             choices: ["短期間で特定の目標達成を目指すアジャイル開発の作業単位", "コードの最適化とリファクタリングを行う期間", "プロジェクトの最終段階での品質チェック", "開発チームが特定の機能を完成させるために設ける長期計画"],
             correctAnswerIndex: 0,
             explanation: "スプリントはアジャイルソフトウェア開発方法論において、通常1～4週間の固定期間で設定される作業単位であり、この期間内でチームはプロダクトバックログから選択した項目を完成させることを目指します。"
         ),
          QuizQuestion(
            id: "fe.legacy.basic.084",
              question: "同じdrawメソッドを呼ぶコードが、円と四角形のオブジェクトに応じて異なる描画を実行する。この性質はどれか。",
              choices: ["ポリモーフィズム", "カプセル化", "オーバーロード", "直列化"],
              correctAnswerIndex: 0,
              explanation: "共通の操作を通じて、実際の対象の型に応じた実装を利用するのがポリモーフィズムである。カプセル化は内部状態へのアクセス制御、オーバーロードは同名で引数等の違う操作の定義、直列化は保存や転送のための形式への変換。実装の選択と単なる同名定義を区別する。"
          ),
          QuizQuestion(
            id: "fe.legacy.basic.085",
              question: "jQueryで$(\"#result\").text(\"完了\")を実行した。対応する要素が一つ存在するとき、主に行われることはどれか。",
              choices: ["全ての要素のidをresultへ変更する。", "idがresultの要素のテキストを「完了」にする。", "ページのURLを「完了」という文字列へ変更する。", "resultという名前のサーバ側ファイルを削除する。"],
              correctAnswerIndex: 1,
              explanation: "jQueryの$はセレクタ等で要素を扱い、#resultはidによる選択、textはテキスト内容の取得・設定を行う。HTMLを解釈して挿入するhtmlとは異なる。動的な表示更新は他のライブラリや標準DOMでも可能なので、その用途だけでjQueryを一意に選ぶのではなくAPIの動作を理解する。"
          ),
          QuizQuestion(
            id: "fe.legacy.basic.086",
              question: "IPアドレス、ポート番号、接続状態等に基づき、通信を許可又は遮断する仕組みはどれか。",
              choices: ["ディジタル署名", "認証", "ファイアウォール", "バックアップ"],
              correctAnswerIndex: 2,
              explanation: "ファイアウォールは通信規則に従ってアクセスを制御する。認証は相手が主張する主体かの確認、ディジタル署名は改ざんや鍵の対応の検証、バックアップは復旧に使う。通信を許可することと利用者を認証することは同義ではなく、目的に応じて組み合わせる。"
          ),
          QuizQuestion(
            id: "fe.legacy.basic.087",
              question: "複数人が開発するソフトウェアで、変更を長期間統合しなかったため結合時に不具合が集中した。継続的インテグレーションとして適切な改善はどれか。",
              choices: ["機能ごとのブランチを長期間維持し、完成後に一度だけ結合する。", "本番環境への配備を自動化し、ビルドとテストはリリース前にまとめる。", "単体テストを開発者の端末だけで行い、共有コードのビルドは省略する。", "変更を頻繁に統合し、共有コードのビルドと自動テストを行う。"],
              correctAnswerIndex: 3,
              explanation: "継続的インテグレーション（CI）は変更を頻繁に統合して自動ビルド・テストを行い、統合による不具合を早期発見する実践である。長期間の分離とリリース前だけの検証では、問題の発見が遅れる。個別の単体テストだけでは共有コードとの組合せを十分に検証できない。本番への自動配備は継続的デプロイメントであり、CIと同じものではない。"
          ),
              QuizQuestion(
            id: "fe.legacy.basic.088",
                  question: "データサイエンスにおいて、大量のデータからパターンや知識を抽出するプロセスを何というか？",
                  choices: ["データマイニング", "データアーキテクチャ", "データエントリ", "データベース管理"],
                  correctAnswerIndex: 0,
                  explanation: "データマイニングは多量のデータから規則性や関係等を発見し、予測や意思決定に役立てる。単なる保存や指定条件での抽出だけとは区別する。分類、クラスタリング、関連分析等を目的に応じて使い分け、偶然の相関や学習データへの過度な適合を検証する。"
              ),
              QuizQuestion(
            id: "fe.legacy.basic.089",
                 question: "ネットワークセキュリティにおいて、システム内での不正な活動やポリシー違反を検出するシステムは何か？",
                 choices: ["脆弱性管理システム", "インシデント対応システム", "侵入検知システム（IDS）", "リスク評価ツール"],
                 correctAnswerIndex: 2,
                 explanation: "侵入検知システム（IDS）は、システム内での不正な活動やポリシー違反を検出し、管理者に警告を発するセキュリティ技術です。"
             ),
              QuizQuestion(
            id: "fe.legacy.basic.090",
                 question: "「ビッグデータ」とは何を指す用語か？",
                 choices: ["ストレージ容量を超えるデータ量", "分析が困難なほど大規模で複雑なデータセット", "特定の業界における大量のデータ", "インターネット上で毎日生成されるデータ"],
                 correctAnswerIndex: 1,
                 explanation: "ビッグデータは、従来のデータベース管理ツールやデータ処理アプリケーションでは取り扱いが困難なほどの大規模で複雑なデータセットを指します。ビッグデータの分析は、ビジネスの意思決定、科学研究、社会インフラの最適化など幅広い分野で利用されています。"
             ),
              QuizQuestion(
            id: "fe.legacy.basic.091",
                  question: "TypeScriptの@Component等を用い、依存性注入等を備えるWebアプリケーションフレームワークはどれか。",
                  choices: ["PHP", "jQuery", "Bootstrap", "Angular"],
                  correctAnswerIndex: 3,
                  explanation: "Angularはコンポーネントを中心としたフレームワークで、依存性注入等を備える。jQueryはDOM操作等のライブラリ、Bootstrapは表示やレイアウト等の部品、PHPは主にサーバ側で使う言語。コンポーネントによる開発は他の技術にもあるので、具体的な構文や提供する機能と対応付ける。"
              ),
              QuizQuestion(
            id: "fe.legacy.basic.092",
                  question: "ソフトウェアテストにおいて、「ブラックボックステスト」の特徴は何か？",
                  choices: ["開発者のみが実行できるテスト", "内部構造を知らずにテストを行う", "コードレベルでのテストを行う", "ソースコードの変更を伴うテスト"],
                  correctAnswerIndex: 1,
                  explanation: "ブラックボックステストは外部仕様に基づく入出力等からテストを設計する。内部の分岐や文等の構造に基づくホワイトボックスとは観点が異なる。「内部を一切知ってはいけない」という意味ではなく、設計の根拠の違いである。同値分割や境界値分析等を用い、代表値と境界での振る舞いを確認する。"
              ),
              QuizQuestion(
            id: "fe.legacy.basic.093",
                  question: "マネージドデータベースサービスを利用する際の責任分担として、一般に適切なものはどれか。",
                  choices: ["基盤の保守が任されても、データの権限やスキーマを管理する。", "事業者が基盤を保守すれば、利用者はデータのアクセス権を設定しなくてよい。", "基盤が管理されるので、全てのSQLの性能は条件によらず一定になる。", "データを保存すると、利用者の指定なしで全データが一般公開される。"],
                  correctAnswerIndex: 0,
                  explanation: "マネージドサービスでも利用者の責任がなくなるわけではない。DBaaSはデータベースをサービス提供する呼び方で、PaaS等との分類が重なることもある。具体的な契約や機能によって分担が違うため、基盤の保守、アクセス権、データ設計、バックアップ設定等の担当を確認する。"
              ),
              QuizQuestion(
            id: "fe.legacy.basic.094",
                  question: "iOSとAndroid向けアプリを共通のコードで開発する技術のうち、Dartを主な開発言語とするフレームワークはどれか。",
                  choices: ["Flutter", "React Native", ".NET MAUI", "Kotlin Multiplatform"],
                  correctAnswerIndex: 0,
                  explanation: "Flutterでは主にDartでUIと処理を実装する。React Nativeは主にJavaScriptやTypeScript、.NET MAUIはC#、Kotlin MultiplatformはKotlinを使う。iOSとAndroidに対応できるという条件だけでは、これらを区別できない。言語の違いと、UIを含めてどの部分を共通化するかを分けて比較する。"
              ),
              QuizQuestion(
            id: "fe.legacy.basic.095",
                  question: "JavaScriptで、fetch()が返すPromiseの処理完了後に結果を使い、失敗時にはエラーを処理したい。Promiseに対する基本的な記述として適切なものはどれか。",
                  choices: ["thenに成功時の処理、catchに失敗時の処理を登録する。", "thenに失敗時の処理、catchに成功時の処理を登録する。", "finallyの戻り値だけで通信の成功と失敗を判定する。", "Promise生成直後に通信結果が確定したものとして読み出す。"],
                  correctAnswerIndex: 0,
                  explanation: "Promiseは将来の成功又は失敗を表し、thenで成功時の値を処理し、catchで拒否や途中の例外を処理できる。finallyは成功・失敗のどちらでも行う後処理に用い、成功結果を受け取るためのものではない。通信完了前に値が得られるとは限らない。async/awaitでも同じPromiseを扱え、失敗はtry/catchで処理する。なおfetchはHTTPの404等だけでは拒否されないので、response.ok等の確認も必要である。"
              ),
              QuizQuestion(
            id: "fe.legacy.basic.096",
                 question: "クラウドコンピューティングの「パブリッククラウド」とは何か？",
                 choices: ["インターネットを介さずに利用するクラウドサービス", "個人ユーザー向けの無料クラウドサービス", "複数のテナントが共有するクラウドサービス", "特定の組織が専用に使用するクラウドサービス"],
                 correctAnswerIndex: 2,
                 explanation: "パブリッククラウドは、サービスプロバイダーがインターネットを通じて一般に提供するクラウドサービスの形態です。このモデルでは、複数の顧客（テナント）が物理的なリソースを共有しますが、セキュリティとプライバシーは仮想化技術によって保護されます。"
             ),
              QuizQuestion(
            id: "fe.legacy.basic.097",
                 question: "クラウドコンピューティングサービスモデルのうち、最も基盤となるリソース（サーバーやストレージなど）を提供するものは何か？",
                 choices: ["ソフトウェアアズアサービス（SaaS）", "インフラストラクチャアズアサービス（IaaS）", "プラットフォームアズアサービス（PaaS）", "ファンクションアズアサービス（FaaS）"],
                 correctAnswerIndex: 1,
                 explanation: "インフラストラクチャアズアサービス（IaaS）は、クラウドコンピューティングのサービスモデルの一つで、仮想マシンやストレージ、ネットワークなどのコンピューティングインフラをインターネット経由で提供します。これにより、ユーザーは物理的なハードウェアを自身で管理する必要がなくなります。"
             ),
          QuizQuestion(
            id: "fe.legacy.basic.098",
              question: "API仕様で、サーバがURIを割り当てる新規注文を/ordersへ送信して登録する。適したHTTPメソッドはどれか。",
              choices: ["HEAD", "GET", "DELETE", "POST"],
              correctAnswerIndex: 3,
              explanation: "POSTは対象資源に固有の処理を依頼し、この設計では注文コレクションへの登録に用いる。GETとHEADは取得、DELETEは削除に使う。URIを指定して内容を作成・置換するPUTとは条件が異なる。「新規作成なら常にPOST」とは限らず、URIの決定やAPIの意味を確認する。"
          ),
          QuizQuestion(
            id: "fe.legacy.basic.099",
              question: "Pythonの式[x * 2 for x in [1, 2, 3] if x > 1]の結果はどれか。",
              choices: ["[2, 4, 6]", "[4, 6]", "[2, 3]", "[6]"],
              correctAnswerIndex: 1,
              explanation: "リスト内包表記は元の要素を順に取り、条件を満たすものに式を適用して新しいリストを作る。1はx > 1を満たさず、2と3に2倍を適用するので[4, 6]となる。元のリストの変更や並べ替えではない。条件による抽出と変換式の適用を分けて追う。"
          ),
          QuizQuestion(
            id: "fe.legacy.basic.100",
              question: "Gitにおいて、リモートリポジトリの変更をローカルリポジトリに取り込むコマンドは何か？",
              choices: ["git commit", "git pull", "git push", "git clone"],
              correctAnswerIndex: 1,
              explanation: "Gitは分散型のバージョン管理システムで、変更の履歴やブランチを管理する。commitはローカル履歴への記録、pushはリモートへの送信、pullはリモートの取得と統合、cloneはリポジトリの複製である。既存の作業へ取り込むことと、新たに複製することを区別する。"
          ),
          QuizQuestion(
            id: "fe.legacy.basic.101",
             question: "クラウドサービスモデルの一つで、インフラストラクチャ（仮想マシン、ストレージなど）を提供するサービスは何か？",
             choices: ["PaaS (Platform as a Service)", "FaaS (Function as a Service)", "SaaS (Software as a Service)", "IaaS (Infrastructure as a Service)"],
             correctAnswerIndex: 3,
             explanation: "IaaSは、クラウドコンピューティングのサービスモデルの一つで、サーバー、ストレージ、ネットワーキングなどのインフラストラクチャを提供します。"
         ),
          QuizQuestion(
            id: "fe.legacy.basic.102",
              question: "ウェブページ内でスタイルシートが使用される目的は何か？",
              choices: ["ページのコンテンツを動的に変更するため", "ページの見た目とフォーマットを制御するため", "サーバーとの通信を改善するため", "ページの構造を定義するため"],
              correctAnswerIndex: 1,
              explanation: "CSSはHTML等の文書の表示、余白、色、配置等を指定する。HTMLは文書の構造、JavaScriptはイベントや処理の制御を担う。CSSにも動きやレイアウトの機能があるため、「動的」という語だけでJavaScriptと区別せず、文書構造・表示指定・処理の違いを見る。"
          ),
         QuizQuestion(
            id: "fe.legacy.basic.103",
             question: "KubernetesのDeploymentでレプリカ数を3とした。対象Podの一つが消失した際、資源等の条件が整っていればコントローラが目指す動作はどれか。",
             choices: ["残るPodのコンテナイメージを自動で最新版タグへ変更する。", "消失したPodのIPアドレスを必ず同じ値で復元する。", "全てのノードの台数をレプリカ数と同じ3台へ変更する。", "必要なPodを作成し、指定されたレプリカ数へ近づける。"],
             correctAnswerIndex: 3,
             explanation: "Deployment等のコントローラは望ましい状態と実際の差を調整する。Podの補充と、ノード台数の変更やイメージ版の更新は別の制御である。再作成したPodのIPが同じとも限らない。指定数を達成できるかは利用可能な資源や設定等にも依存するため、宣言だけで無条件の保証にはならない。"
         ),
         QuizQuestion(
            id: "fe.legacy.basic.104",
             question: "JavaScriptで、非同期処理の将来の成功値又は失敗理由を表し、thenやcatchで処理をつなぐ標準オブジェクトはどれか。",
             choices: ["Promise", "Array", "Map", "RegExp"],
             correctAnswerIndex: 0,
             explanation: "Promiseはpendingからfulfilled又はrejectedへ移り、thenやcatchで結果の処理を接続する。一度確定した状態は変わらない。Arrayは配列、Mapはキーと値の対応、RegExpは正規表現。async/awaitはPromiseを扱いやすくする構文で、別の標準オブジェクトの名称ではない。"
         ),
         QuizQuestion(
            id: "fe.legacy.basic.105",
             question: "保存媒体が盗まれた場合でも、復号鍵を持たない者が内容を読み取りにくくしたい。直接対応する対策はどれか。",
             choices: ["境界ファイアウォールの通信規則の追加", "保存データの暗号化と鍵の分離管理", "IDSの監視対象へのサーバ追加", "ファイル名の変更"],
             correctAnswerIndex: 1,
             explanation: "暗号化は鍵なしで内容を読みにくくすることで機密性を保護する。盗まれた媒体に復号鍵も保存されていれば効果が弱まるため、鍵の管理も必要である。ファイアウォールやIDSは主に通信の制御・監視で、持ち出された媒体の内容を直接保護するものではない。"
         ),
         QuizQuestion(
            id: "fe.legacy.basic.106",
             question: "Web開発でユーザーの入力フォームデータをサーバーに送信するために使用されるHTMLタグは何か？",
             choices: ["<form>", "<submit>", "<input>", "<post>"],
             correctAnswerIndex: 0,
             explanation: "formは入力等をまとめて送信するフォームを表し、actionやmethod等で送信先・方法を指定できる。input等は各入力欄、labelは対応する説明、buttonは操作の要素。画面側で検査しても要求は変更できるので、サーバ側の入力検証や認可、CSRF対策等も必要となる。"
         ),
         QuizQuestion(
            id: "fe.legacy.basic.107",
             question: "オブジェクト指向プログラミングにおいて、異なるクラスのオブジェクトが共通のインターフェースを通じてアクセスされる概念を何というか？",
             choices: ["ポリモーフィズム", "継承", "抽象化", "エンカプセレーション"],
             correctAnswerIndex: 0,
             explanation: "ポリモーフィズムは共通の操作を通じて、対象の型に応じた異なる実装を利用する考え方である。継承は既存の型との関係を定義し、カプセル化は内部状態と操作の境界を設ける。単に一つの変数の型が変わることや、コードの高速化そのものとは異なる。"
         ),
         QuizQuestion(
            id: "fe.legacy.basic.108",
             question: "Ajaxを用いたWebページの動作について、適切なものはどれか。",
             choices: ["応答データの形式は必ずXMLで、JSONは利用できない。", "ページ全体を再読込みせず通信し、取得したデータで一部を更新できる。", "非同期通信を使えば、サーバ側での認可を省略できる。", "ブラウザとサーバの通信を必ずHTTP以外の専用プロトコルへ変更する。"],
             correctAnswerIndex: 1,
             explanation: "AjaxはJavaScript等による非同期通信で画面の一部を更新する手法である。名称にXMLを含むが、JSONやテキスト等も利用できる。通常はHTTP等を使い、認証・認可も必要。非同期とは結果を待つ間の処理の進め方であり、通信相手の安全性を保証する意味ではない。"
         ),
         QuizQuestion(
            id: "fe.legacy.basic.109",
             question: "次のうち、バージョン管理システムではないものはどれか？",
             choices: ["SVN", "Git", "Kubernetes", "Mercurial"],
             correctAnswerIndex: 2,
             explanation: "Kubernetesはコンテナ化したアプリケーションの配置、再起動、スケーリング等を管理するオーケストレーション基盤である。Gitは変更履歴、Jenkinsはビルド等の自動化、コンテナランタイムはコンテナの実行を担う。関連する道具でも管理対象と責任範囲が異なる。"
         ),
         QuizQuestion(
            id: "fe.legacy.basic.110",
             question: "データベースにおいて、2つ以上のテーブル間でデータの整合性を保つために使用される制約は何か？",
             choices: ["プライマリキー制約", "参照整合性制約", "ユニーク制約", "チェック制約"],
             correctAnswerIndex: 1,
             explanation: "外部キーは他の表等のキーを参照し、存在しない参照先を持つデータ等を防ぐ。主キーは行の代表的な識別子、UNIQUEは一意性、CHECKは指定条件を満たすかを制約する。親データの削除時に拒否するか連動削除するか等も設計上の選択となる。"
         ),
         QuizQuestion(
            id: "fe.legacy.basic.111",
             question: "CSS Flexboxで、主軸方向の余白を要素間へ配分する指定はどれか。",
             choices: ["flex-direction: column-reverse", "align-items: center", "justify-content: space-between", "flex-wrap: wrap-reverse"],
             correctAnswerIndex: 2,
             explanation: "justify-contentは主軸方向の配置を指定し、space-betweenは先頭と末尾を両端に置き、間の余白を配分する。align-itemsは交差軸方向、flex-directionは主軸の向き、flex-wrapは折返しを扱う。レスポンシブ対応という広い目的だけでなく、軸とプロパティの役割を区別する。"
         ),
         QuizQuestion(
            id: "fe.legacy.basic.112",
            question: "ウェブ開発における「レスポンシブデザイン」とは何か？",
            choices: [
                "高速なページ読み込みを実現するためのウェブサイト設計",
                "ウェブサイトがリクエストに即座に応答する設計",
                "ユーザーの操作に反応して動的にコンテンツを変更する設計",
                "異なる画面サイズに対応して適切に表示されるウェブページの設計"
            ],
            correctAnswerIndex: 3,
            explanation: "レスポンシブデザインは、ウェブページがデバイスの画面サイズに応じて内容を適切に調整し、最適なユーザーエクスペリエンスを提供するためのアプローチです。これにより、スマートフォン、タブレット、デスクトップなど、あらゆるデバイスでウェブサイトが適切に表示されます。"
        ),
         QuizQuestion(
            id: "fe.legacy.basic.113",
            question: "「データベース正規化」の主な目的は何か？",
            choices: [
                "データの重複を排除し、データモデルのシンプルさを保つ",
                "データベースのサイズを小さくする",
                "データベースのパフォーマンスを向上させる",
                "データの整合性とセキュリティを確保する"
            ],
            correctAnswerIndex: 0,
            explanation: "データベース正規化は、データの重複を排除し、データの整合性を保ちながら、データモデルのシンプルさと効率性を高めるために行われます。正規化により、更新の異常や挿入の異常、削除の異常を防ぎ、データベースの保守が容易になります。"
        ),
         QuizQuestion(
            id: "fe.legacy.basic.114",
            question: "「ブロックチェーン」とは何か？",
            choices: [
                "データ分析のためのアルゴリズム",
                "新世代の暗号化技術",
                "高性能なデータベース技術",
                "分散型デジタル台帳技術"
            ],
            correctAnswerIndex: 3,
            explanation: "ブロックチェーンは、分散型のデジタル台帳技術であり、取引履歴などのデータを複数の参加者間で共有し、改ざんが困難な方法で記録することができます。仮想通貨をはじめとする多くの応用が存在します。"
        ),
         QuizQuestion(
            id: "fe.legacy.basic.115",
            question: "「マシンラーニング」における「教師あり学習」とは何か？",
            choices: [
                "データにラベルを付けることなくモデルを学習させるプロセス",
                "モデルが自己学習を行い、パフォーマンスを向上させるプロセス",
                "予めラベル付けされたデータを使用してモデルを学習させるプロセス",
                "データセットから自動で特徴を学習するプロセス"
            ],
            correctAnswerIndex: 2,
            explanation: "教師あり学習は、入力データとそれに対応する正解（ラベル）を事前に用意し、このデータセットを使用してモデルを訓練するマシンラーニングの一種です。このプロセスを通じて、モデルは入力データから正解を予測する方法を学習します。"
        ),
         QuizQuestion(
            id: "fe.legacy.basic.116",
            question: "ソフトウェアテストにおける「回帰テスト」とは何か？",
            choices: [
                "異なる版の間で互換性があるかを確かめる。",
                "新たに追加した機能の仕様を確かめる。",
                "画面表示や入力操作の使いやすさを確かめる。",
                "変更後も既存機能が期待どおり動くかを確かめる。"
            ],
            correctAnswerIndex: 3,
            explanation: "回帰テストは、ソフトウェアやその部分が新しいコードの変更や追加によって影響を受けていないことを確認するために行われます。これにより、新たなバグが導入されていないか、また既存の機能が依然として正しく動作しているかを検証します。"
        ),
         QuizQuestion(
            id: "fe.legacy.basic.117",
            question: "「サイバーセキュリティ」において、「エンドポイントセキュリティ」とは何を指すか？",
            choices: [
                "ネットワーク全体のセキュリティを管理するシステム",
                "ユーザーのデバイスやコンピュータを保護するためのセキュリティ対策",
                "データセンター内のサーバーを保護するセキュリティ技術",
                "インターネットトラフィックを監視し、攻撃を防ぐシステム"
            ],
            correctAnswerIndex: 1,
            explanation: "エンドポイントセキュリティは、組織のネットワークに接続される各デバイス（エンドポイント）に対するセキュリティ対策を指します。これには、マルウェア対策、ファイアウォール、侵入検知システムなどが含まれ、エンドポイントを通じた攻撃からネットワークを保護します。"
        ),
        QuizQuestion(
            id: "fe.legacy.basic.118",
            question: "8ビットの符号付き整数を2の補数で表す。16進数D6が表す10進数はどれか。",
            choices: [
                "-214",
                "42",
                "-42",
                "214"
            ],
            correctAnswerIndex: 2,
            explanation: "8ビットの16進数D6は2進数11010110である。最上位ビットが1なので負数であり、符号なし値214から256を引くと214－256＝-42となる。42は符号を無視した誤り、214は符号なし解釈、-214は補数変換の扱いを取り違えている。要点は、nビット2の補数の負数は符号なし値から2のn乗を引いて求めることである。"
        ),

        QuizQuestion(
            id: "fe.legacy.basic.119",
            question: "社員120人のうち、表計算研修の受講者は68人、データベース研修の受講者は57人、両方の受講者は31人である。どちらの研修も受講していない社員は何人か。",
            choices: [
                "94人",
                "5人",
                "26人",
                "37人"
            ],
            correctAnswerIndex: 2,
            explanation: "少なくとも一方を受講した人数は、和集合の公式から68＋57－31＝94人である。したがって、どちらも受講していない人数は120－94＝26人となる。5人は両受講者を二重に引いた誤り、37人は片方との差、94人は少なくとも一方の人数である。集合の重なりは一度だけ数えることを覚える。"
        ),

        QuizQuestion(
            id: "fe.legacy.basic.120",
            question: "小数部を4ビットとする符号なし固定小数点数で、2進数101101.0110を表したときの10進数はどれか。",
            choices: [
                "22.6875",
                "45.75",
                "45.375",
                "45.1875"
            ],
            correctAnswerIndex: 2,
            explanation: "整数部101101は32＋8＋4＋1＝45、小数部.0110は1/4＋1/8＝0.375なので、合計は45.375である。22.6875はビット位置を一つずらした値、45.1875は小数部の重みを誤った値、45.75は.1100と取り違えた値である。固定小数点では小数点の左右で各桁の重みを明確にする。"
        ),

        QuizQuestion(
            id: "fe.legacy.basic.121",
            question: "ある処理は成功すれば利益900万円、失敗すれば損失300万円となる。成功確率が0.4のとき、この処理の期待損益は何万円か。",
            choices: [
                "300万円",
                "60万円",
                "180万円",
                "420万円"
            ],
            correctAnswerIndex: 2,
            explanation: "期待損益は、各結果の損益に確率を掛けて合計する。900×0.4＋(-300)×0.6＝360－180＝180万円である。60万円は確率の掛け方を誤った値、300万円は損失額そのもの、420万円は損失を正として加えた値である。期待値では利益と損失の符号を区別し、全結果を確率加重する。"
        ),

        QuizQuestion(
            id: "fe.legacy.basic.122",
            question: "記号A、B、Cの出現確率がそれぞれ1/2、1/4、1/4である。最短の2進接頭符号を割り当てたとき、1記号当たりの平均符号長は何ビットか。",
            choices: [
                "2.0ビット",
                "1.5ビット",
                "1.75ビット",
                "1.0ビット"
            ],
            correctAnswerIndex: 1,
            explanation: "確率1/2のAに1ビット、確率1/4のBとCに2ビットを割り当てれば、例えば0、10、11という接頭符号になる。平均符号長は1×1/2＋2×1/4＋2×1/4＝1.5ビットである。1.0は3記号を区別できず、2.0は固定長、1.75は確率加重の誤りである。高確率記号を短くするのが可変長符号の基本である。"
        ),

        QuizQuestion(
            id: "fe.legacy.basic.123",
            question: "7ビットのデータに1ビットの偶数パリティを付加した。受信した8ビット列に1ビットだけ誤りが生じた場合について、正しい説明はどれか。",
            choices: [
                "誤りの有無と、誤った位置が分かる。",
                "誤りを検出し、そのまま訂正できる。",
                "誤りの有無も、誤った位置も分からない。",
                "誤りは検出できるが、位置は分からない。"
            ],
            correctAnswerIndex: 3,
            explanation: "偶数パリティでは、1ビット反転すると1の個数の偶奇が変わるので、誤りの発生は検出できる。しかし、どのビットが反転したかを示す情報はないため位置特定や訂正はできない。検出できないのは偶数個の誤りなどの場合であり、位置特定や訂正にはハミング符号など追加の冗長情報が必要である。"
        ),

        QuizQuestion(
            id: "fe.legacy.basic.124",
            question: "状態Xでは入力0でX、入力1でYへ遷移し、状態Yでは入力0でX、入力1でYへ遷移する有限オートマトンがある。初期状態をXとし、入力列10110を順に与えた後の状態はどれか。",
            choices: [
                "状態Y",
                "状態X",
                "入力列によって決まらない。",
                "途中で停止する。"
            ],
            correctAnswerIndex: 1,
            explanation: "この遷移では、現在状態にかかわらず入力0ならX、入力1ならYとなる。したがって最終入力だけを見ればよく、入力列10110の末尾は0なので最終状態はXである。Yは末尾を1と見誤った場合、決まらないという選択肢は遷移規則を無視しており、停止条件も定義されていない。状態遷移は入力を左から順に適用する。"
        ),

        QuizQuestion(
            id: "fe.legacy.basic.125",
            question: "1秒間に8,000回標本化し、各標本を12ビットで量子化したモノラル音声を、圧縮せずに30秒記録する。データ量は何kバイトか。ただし、1kバイト＝1,000バイトとする。",
            choices: [
                "2,880kバイト",
                "360kバイト",
                "288kバイト",
                "45kバイト"
            ],
            correctAnswerIndex: 1,
            explanation: "データ量は8,000回/秒×12ビット×30秒＝2,880,000ビットである。8で割ると360,000バイト、指定により360kバイトとなる。45kバイトは12ビットを無視した値、288kバイトはビットからバイトへの変換ミス、2,880kバイトはビット値をそのままバイトとした誤りである。標本化周波数、量子化ビット数、時間を掛ける。"
        ),

        QuizQuestion(
            id: "fe.legacy.basic.126",
            question: "空のキューQに対して、enqueue(4)、enqueue(7)、dequeue()、enqueue(2)、dequeue()を順に実行する。最後のdequeue()で取り出される値はどれか。",
            choices: [
                "7",
                "取り出せない。",
                "2",
                "4"
            ],
            correctAnswerIndex: 0,
            explanation: "キューはFIFOである。4、7を格納した後、最初のdequeueで4を取り出す。続いて2を格納すると先頭から7、2となり、最後のdequeueでは7が取り出される。2はLIFOと混同した場合、4は最初の取出し値、取り出せないという選択肢は要素数を追跡していない。キューでは追加は末尾、取出しは先頭で行う。"
        ),

        QuizQuestion(
            id: "fe.legacy.basic.127",
            question: "二分木の各節に、根をM、Mの左の子をF、右の子をT、Fの左の子をB、右の子をHと格納した。この木を中間順で走査した結果はどれか。",
            choices: [
                "B、F、H、M、T",
                "M、T、F、H、B",
                "M、F、B、H、T",
                "B、H、F、T、M"
            ],
            correctAnswerIndex: 0,
            explanation: "中間順走査は、左部分木、根、右部分木の順である。Fの部分木はB、F、Hとなり、その後に根M、右部分木TをたどるのでB、F、H、M、Tとなる。Mから始める並びは先行順、根を最後にする並びは後行順に近く、残る並びも左右の位置関係を崩している。三つの代表的な走査順を区別する。"
        ),

        QuizQuestion(
            id: "fe.legacy.basic.128",
            question: "要素数600のデータを、バケット数1,000のハッシュ表に格納している。負荷率を「要素数÷バケット数」とすると、負荷率は幾らか。",
            choices: [
                "1.67",
                "0.6",
                "0.4",
                "600"
            ],
            correctAnswerIndex: 1,
            explanation: "定義どおり、負荷率は600÷1,000＝0.6である。0.4は空きバケットの割合、1.67は分子と分母を逆にした値、600は要素数そのものである。負荷率が高くなるほど衝突が増えやすいが、実際の性能はハッシュ関数や衝突処理法にも依存する。問題文で示された定義をそのまま式にすることが重要である。"
        ),

        QuizQuestion(
            id: "fe.legacy.basic.129",
            question: "次の処理で、命令x ← x＋1は何回実行されるか。\n整数型: i, j, x\nx ← 0\nfor (iを1から6まで1ずつ増やす)\n  for (jを1からiまで1ずつ増やす)\n    x ← x＋1\n  endfor\nendfor",
            choices: [
                "36回",
                "18回",
                "21回",
                "6回"
            ],
            correctAnswerIndex: 2,
            explanation: "内側の繰返し回数は外側のiに等しいので、総回数は1＋2＋3＋4＋5＋6＝21回である。6回は外側だけを数えた値、18回は平均を誤った値、36回は常に6回ずつ実行するとみなした値である。上限が変化する二重ループでは、各回の実行回数を列挙して総和を求める。一般に1からnまでの和はn(n＋1)/2である。"
        ),

        QuizQuestion(
            id: "fe.legacy.basic.130",
            question: "同じキーをもつ要素の相対的な順序を、整列後も維持することが保証される整列アルゴリズムはどれか。",
            choices: [
                "ヒープソート",
                "マージソート",
                "一般的なクイックソート",
                "選択ソート"
            ],
            correctAnswerIndex: 1,
            explanation: "マージソートは、併合時に同値なら元の並びを優先する実装によって安定整列にでき、一般に安定な整列法として扱われる。選択ソートは最小要素との交換で同値要素の順序が変わり得る。ヒープソートも木の再構成で順序を保たず、一般的なクイックソートも分割交換で順序が変わり得る。安定性は複合キー整列で重要である。"
        ),

        QuizQuestion(
            id: "fe.legacy.basic.131",
            question: "昇順に整列済みの要素数1,000の配列を二分探索する。探索範囲を毎回ほぼ半分にするとき、最悪の場合の比較回数の上限として最も近いものはどれか。",
            choices: [
                "5回",
                "10回",
                "100回",
                "500回"
            ],
            correctAnswerIndex: 1,
            explanation: "2の10乗＝1,024なので、1,000要素の探索範囲は約10回の比較で1要素まで絞り込める。5回では最大32区分しか扱えず、100回や500回は線形探索に近い過大な値である。二分探索の比較回数は要素数nに対しておおむねlog2 nで増える。ただし、適用には配列が探索キーで整列済みであることが必要である。"
        ),

        QuizQuestion(
            id: "fe.legacy.basic.132",
            question: "要素番号が1から始まる配列a＝{3, 8, 2, 5, 7}に対し、次の処理を行う。終了後のaはどれか。\n整数型: i, t\nfor (iを1から2まで1ずつ増やす)\n  t ← a[i]\n  a[i] ← a[6－i]\n  a[6－i] ← t\nendfor",
            choices: [
                "{3, 8, 2, 5, 7}",
                "{5, 7, 2, 3, 8}",
                "{7, 5, 2, 8, 3}",
                "{8, 3, 2, 7, 5}"
            ],
            correctAnswerIndex: 2,
            explanation: "i＝1でa[1]とa[5]を交換し、{7,8,2,5,3}となる。i＝2でa[2]とa[4]を交換し、{7,5,2,8,3}となる。中央のa[3]は変化しない。ほかの選択肢は交換相手の添字6－iを誤ったり、交換を片方向の代入として扱ったりしている。この処理は配列の両端から対応要素を交換して逆順にする。"
        ),

        QuizQuestion(
            id: "fe.legacy.basic.133",
            question: "次の関数gcd(84, 30)の戻り値はどれか。\n○整数型: gcd(整数型: x, 整数型: y)\n  整数型: r\n  while (y ≠ 0)\n    r ← x mod y\n    x ← y\n    y ← r\n  endwhile\n  return x",
            choices: [
                "6",
                "30",
                "12",
                "2"
            ],
            correctAnswerIndex: 0,
            explanation: "84 mod 30＝24、30 mod 24＝6、24 mod 6＝0となる。yが0になった時点のxは6なので戻り値は6である。これはユークリッドの互除法で最大公約数を求める処理である。2は途中の剰余を誤算した値、12は84と30の公約数ではなく、30は初期の第2引数をそのまま返した値である。剰余が0になる直前の除数が最大公約数となる。"
        ),

        QuizQuestion(
            id: "fe.legacy.basic.134",
            question: "次の再帰関数f(5)を呼び出したとき、関数fは最初の呼出しを含めて合計何回呼び出されるか。\n○整数型: f(整数型: n)\n  if (n ≦ 1)\n    return 1\n  else\n    return f(n－2)＋1\n  endif",
            choices: [
                "5回",
                "4回",
                "3回",
                "2回"
            ],
            correctAnswerIndex: 2,
            explanation: "呼出しはf(5)→f(3)→f(1)となり、f(1)で条件n≦1を満たして終了する。したがって最初の呼出しを含めて3回である。2回は終端呼出しを数えておらず、4回や5回はnが1ずつ減ると誤解した値である。再帰問題では、引数がどのように変化し、どの条件で停止するかを呼出し列として追跡する。"
        ),

        QuizQuestion(
            id: "fe.legacy.basic.135",
            question: "逆ポーランド表記「6 2 3 ＋ × 4 －」をスタックで評価した結果はどれか。",
            choices: [
                "14",
                "20",
                "26",
                "44"
            ],
            correctAnswerIndex: 2,
            explanation: "6を積み、2と3を積んで加算すると5になる。次に6×5＝30を積み、4を積んで30－4＝26となる。14は演算順序を通常の中置記法のように扱った値、20は最後の減算を誤った値、44は加減算の結合を誤っている。逆ポーランド表記では、演算子が現れたら直前の二つの値を取り出し、順序を保って計算する。"
        ),

        QuizQuestion(
            id: "fe.legacy.basic.136",
            question: "単方向リストで、節点Pの直後に新しい節点Nを挿入する。P.nextが元々指していた節点を失わない正しい代入順序はどれか。",
            choices: [
                "N.next ← P.next の後に P.next ← N",
                "P.next ← N の後に N.next ← P.next",
                "N.next ← P の後に P.next ← N",
                "P ← N の後に N.next ← P.next"
            ],
            correctAnswerIndex: 0,
            explanation: "先にN.nextへP.nextの旧値を保存し、その後P.nextをNへ変更すれば、P→N→旧後続節点という連結になる。先にP.nextをNへ変えると、続くN.next←P.nextでN自身を指す可能性がある。N.next←Pは逆向きの連結となり、P←Nは局所変数の参照を変えるだけでリストを挿入できない。参照更新では失われるリンクを先に退避する。"
        ),

        QuizQuestion(
            id: "fe.legacy.basic.137",
            question: "論理式 not (P or Q) と常に同じ真理値をとる式はどれか。",
            choices: [
                "(not P) and (not Q)",
                "(not P) or (not Q)",
                "P and Q",
                "P or Q"
            ],
            correctAnswerIndex: 0,
            explanation: "ド・モルガンの法則により、論理和全体の否定は各項を否定した論理積に変換されるので、not(P or Q)＝(not P) and (not Q)である。(not P) or (not Q)はnot(P and Q)に等しい。P and QとP or Qは否定がなく、元の式とは一致しない。否定を括弧内へ分配するときは、andとorを相互に入れ替える。"
        ),

        QuizQuestion(
            id: "fe.legacy.basic.138",
            question: "10進小数0.1を2進浮動小数点で有限桁に丸めて保持し、これを10回加算した。結果が厳密に1.0にならないことがある主な理由はどれか。",
            choices: [
                "10回の加算で表せる範囲を超えるから。",
                "浮動小数点では加算が定義されないから。",
                "加算のたびに数値の符号が反転するから。",
                "0.1の2進表現を丸めた誤差が累積するから。"
            ],
            correctAnswerIndex: 3,
            explanation: "10進数0.1は2進数で有限桁に表せず、循環する値を有限の仮数部へ丸めて格納する。その近似値を繰り返し加算すると誤差が累積し、厳密な1.0と一致しない場合がある。加算自体は定義されており、値の大きさから桁あふれも通常起こらず、符号ビットも反転しない。金額などでは誤差を考慮した表現を選ぶ。"
        ),

        QuizQuestion(
            id: "fe.legacy.basic.139",
            question: "頂点A、B、C、Dをもつ重み付き無向グラフがある。辺の重みはA-B＝4、A-C＝9、B-C＝2、B-D＝7、C-D＝3である。AからDまでの最短距離は幾らか。",
            choices: [
                "9",
                "12",
                "7",
                "10"
            ],
            correctAnswerIndex: 0,
            explanation: "候補経路を比較すると、A-B-Dは4＋7＝11、A-C-Dは9＋3＝12、A-B-C-Dは4＋2＋3＝9であり、最短距離は9である。7はB-Dの辺だけを見た値、10は経路の加算誤り、12はA-C-Dの距離である。最短経路では直結辺だけでなく、途中の小さい重みを組み合わせた経路も確認する。"
        ),

        QuizQuestion(
            id: "fe.legacy.basic.140",
            question: "伝送速度が24Mビット/秒、伝送効率が75%の回線で、実データ90Mビットを送信するのに必要な時間は何秒か。遅延は無視する。",
            choices: [
                "5秒",
                "3.75秒",
                "6.67秒",
                "4秒"
            ],
            correctAnswerIndex: 0,
            explanation: "実効伝送速度は24×0.75＝18Mビット/秒である。したがって送信時間は90÷18＝5秒となる。3.75秒は効率を時間に直接掛けた値、4秒は90÷24を丸めた値、6.67秒は効率を逆方向に扱った値である。オーバヘッドを含む回線では、まず公称速度に伝送効率を掛けて実効速度を求める。"
        ),

        QuizQuestion(
            id: "fe.legacy.basic.141",
            question: "室温を目標値に保つ制御で、実際の室温をセンサで測り、目標値との差に応じてヒータ出力を調整する方式はどれか。",
            choices: [
                "フィードバック制御",
                "シーケンス制御",
                "フィードフォワード制御",
                "オープンループ制御"
            ],
            correctAnswerIndex: 0,
            explanation: "実測した室温を目標値と比較し、その偏差を小さくするよう出力を調整するのでフィードバック制御である。フィードフォワード制御は外乱を予測して先回りして操作し、シーケンス制御は定めた順序や条件で動作を進める。オープンループ制御は出力結果を入力側へ戻さない。目標値と実測値の差を利用する点が識別の要点である。"
        ),

        QuizQuestion(
            id: "fe.legacy.basic.142",
            question: "最高周波数が3kHzの信号を、標本化定理を満たして標本化する。理論上必要な標本化周波数の下限はどれか。",
            choices: [
                "9kHz",
                "6kHz",
                "1.5kHz",
                "3kHz"
            ],
            correctAnswerIndex: 1,
            explanation: "標本化定理では、標本化周波数を信号に含まれる最高周波数の2倍以上にする必要がある。したがって下限は3×2＝6kHzである。1.5kHzは半分、3kHzは同じ周波数で不足し、9kHzは条件を満たすが下限ではない。実際の装置ではフィルタ特性などを考慮して下限より余裕をもたせる。"
        ),

        QuizQuestion(
            id: "fe.legacy.basic.143",
            question: "要素番号が1から始まる整数配列a＝{2, 3, 2, 5, 3, 2}に対し、次の処理を行う。終了後のcount[2]の値はどれか。countの全要素は0で初期化されている。\nfor (iを1から6まで1ずつ増やす)\n  count[a[i]] ← count[a[i]]＋1\nendfor",
            choices: [
                "3",
                "2",
                "6",
                "1"
            ],
            correctAnswerIndex: 0,
            explanation: "配列aの各値を添字として対応するcount要素を1ずつ増やす処理である。値2はa[1]、a[3]、a[6]の3回出現するのでcount[2]＝3となる。1は初回だけを数えた値、2は値3の出現回数、6は全要素数である。頻度表では、データ値を配列の添字として利用し、出現のたびに対応するカウンタを更新する。"
        ),

        QuizQuestion(
            id: "fe.legacy.basic.144",
            question: "次の処理を実行した後のsの値はどれか。\n整数型: n, s\nn ← 13\ns ← 0\nwhile (n ＞ 0)\n  s ← s＋(n mod 2)\n  n ← n ÷ 2  /* 小数点以下切捨て */\nendwhile",
            choices: [
                "13",
                "2",
                "4",
                "3"
            ],
            correctAnswerIndex: 3,
            explanation: "13を2で割りながら剰余を加える。13 mod 2＝1、6 mod 2＝0、3 mod 2＝1、1 mod 2＝1なので、s＝3である。これは13の2進表現1101に含まれる1の個数を数える処理である。2や4は剰余列の集計誤り、13は初期値を返したとみなす誤りである。整数除算と剰余を組み合わせると基数変換やビット数計算ができる。"
        ),

        QuizQuestion(
            id: "fe.legacy.basic.145",
            question: "関数に配列のコピーを渡し、関数内でその配列要素を変更した。呼出し元の配列を変更しない受渡し方式はどれか。",
            choices: [
                "参照渡し",
                "値渡し",
                "ポインタ渡し",
                "共有参照による受渡し"
            ],
            correctAnswerIndex: 1,
            explanation: "値渡しでは実引数の値のコピーが仮引数へ渡されるため、関数内でコピーを変更しても呼出し元の配列には影響しない。参照渡し、ポインタ渡し、共有参照による受渡しでは、同じ実体へ到達できるため変更が呼出し元へ反映され得る。実際の言語では配列の扱いが異なるので、問題文で定義された受渡し方式を確認することが重要である。"
        ),

        QuizQuestion(
            id: "fe.legacy.basic.146",
            question: "コンパイラ方式と比較したインタプリタ方式の一般的な特徴として、適切なものはどれか。",
            choices: [
                "実行前に必ず機械語の実行ファイルを生成する。",
                "ソースプログラムがなくても解釈実行できる。",
                "どのプログラムでもコンパイラ方式より実行速度が速い。",
                "命令を逐次解釈して実行するので、修正直後に実行しやすい。"
            ],
            correctAnswerIndex: 3,
            explanation: "インタプリタ方式はソースの命令を逐次解釈して実行するため、編集後すぐ試しやすい。一方、一般に実行のたびに解釈処理が入り、コンパイル済みコードより遅くなることがある。実行ファイルの事前生成はコンパイラ方式の特徴であり、解釈には通常ソース又は中間表現が必要である。方式の違いは翻訳時期と実行方法にある。"
        ),

        QuizQuestion(
            id: "fe.legacy.basic.147",
            question: "ある符号集合の最小ハミング距離が3である。この符号で保証できる能力として適切なものはどれか。",
            choices: [
                "3ビット誤りの訂正",
                "2ビット誤りの訂正",
                "1ビット誤りの訂正",
                "任意個数の誤りの訂正"
            ],
            correctAnswerIndex: 2,
            explanation: "最小ハミング距離dの符号は、床((d－1)/2)ビットまでの誤り訂正を保証できる。d＝3なので床(2/2)＝1ビットである。2ビット以上の訂正には少なくとも距離5が必要であり、3ビットや任意個数の訂正も保証できない。なお、検出だけならd－1＝2ビットまで可能である。検出能力と訂正能力を混同しない。"
        ),

        // Original practice additions — 2026-10-18
        QuizQuestion(
            id: "fe.20261018.basic.001",
            question: "8ビットの符号なし整数00110110に、下位4ビットだけが1のマスク00001111とのAND演算を行う。結果を10進数で表すと幾らか。",
            choices: ["6", "15", "48", "54"],
            correctAnswerIndex: 0,
            explanation: "ANDは両方のビットが1の位置だけを1にする。結果は00000110なので6である。15はマスクそのもの、48は上位4ビットだけを残した値、54は元の値である。下位ビットの抽出には必要な位置を1にしたマスクを使う。"
        ),

        QuizQuestion(
            id: "fe.20261018.basic.002",
            question: "正の整数13を8ビットの符号なし整数で表し、上位にはみ出すビットを捨てて左へ2ビット論理シフトする。結果は幾らか。",
            choices: ["3", "52", "26", "15"],
            correctAnswerIndex: 1,
            explanation: "13は00001101で、左へ2ビット動かすと00110100＝52となる。今回は桁あふれがないため4倍に相当する。26は1ビット左シフト、3は2ビット右シフトした値、15はシフト数を加えた誤りである。"
        ),

        QuizQuestion(
            id: "fe.20261018.basic.003",
            question: "CPUのクロック周波数が2GHz、1命令当たりの平均クロック数が4である。命令を逐次実行するとき、1秒間に実行できる命令数は何百万命令か。",
            choices: ["125", "2,000", "500", "8,000"],
            correctAnswerIndex: 2,
            explanation: "毎秒のクロック数を1命令に必要なクロック数で割り、2×10^9÷4＝5×10^8命令、すなわち500百万命令となる。2,000はクロック数を命令数とした値、8,000は掛け算した値である。クロック周波数だけで処理性能は決まらない。"
        ),

        QuizQuestion(
            id: "fe.20261018.basic.004",
            question: "キャッシュのヒット率は80%、ヒット時の読出し時間は5ns、ミス時はキャッシュ確認を含め合計55nsである。平均読出し時間は何nsか。",
            choices: ["10", "11", "49", "15"],
            correctAnswerIndex: 3,
            explanation: "平均は0.8×5＋0.2×55＝15nsである。ミス時の55nsはキャッシュ確認を含むので、さらに5nsを加えない。10や11はミス時の待ち時間やヒット側を過小評価した値、49はヒットとミスの割合を逆にした値である。"
        ),

        QuizQuestion(
            id: "fe.20261018.basic.005",
            question: "RGB各色を8ビットで表す800×600画素の画像を、圧縮せずに保存する。ヘッダを除くデータ量は何バイトか。",
            choices: ["1,440,000", "480,000", "3,840,000", "11,520,000"],
            correctAnswerIndex: 0,
            explanation: "1画素は8ビット×3色＝24ビット＝3バイト。800×600×3＝1,440,000バイトとなる。480,000は1画素を1バイトとした値、3,840,000は色数を落としたビット数、11,520,000はバイトへの換算前のビット数である。"
        ),

        QuizQuestion(
            id: "fe.20261018.basic.006",
            question: "記号A、B、Cに、それぞれ符号0、10、11を割り当てた。この符号でビット列010110を復号した結果はどれか。",
            choices: ["ACBA", "ABCA", "ABAC", "BACA"],
            correctAnswerIndex: 1,
            explanation: "先頭から有効な符号ごとに区切ると0｜10｜11｜0となり、A、B、C、Aである。どの符号も他の符号の接頭辞ではないため、区切り記号なしで復号できる。固定長2ビットで区切ったり、10と11を取り違えたりしない。"
        ),

        QuizQuestion(
            id: "fe.20261018.basic.007",
            question: "Pを真、Qを偽とする。式X＝P and Q、式Y＝(P and Q) or (not Q)の真偽の組合せはどれか。",
            choices: ["Xは真、Yは真", "Xは真、Yは偽", "Xは偽、Yは真", "Xは偽、Yは偽"],
            correctAnswerIndex: 2,
            explanation: "Xは真and偽なので偽。YはX or (not Q)＝偽or真なので真となる。否定を適用する範囲と括弧内を先に評価する。ANDとORを入れ替えたり、Qの否定を忘れたりすると別の組合せになる。"
        ),

        QuizQuestion(
            id: "fe.20261018.basic.008",
            question: "スタックSが空の状態からpush(2)、push(5)、pop()、push(8)、pop()、pop()を順に行う。取り出される値の順番はどれか。",
            choices: ["2、5、8", "8、5、2", "5、2、8", "5、8、2"],
            correctAnswerIndex: 3,
            explanation: "スタックは後入れ先出しである。最初のpopで5、その後8を積んで次のpopで8、最後に2を取り出す。2、5、8はキューの先入れ先出しに相当する。各操作後の底からの内容を追うと取り違えにくい。"
        ),

        QuizQuestion(
            id: "fe.20261018.basic.009",
            question: "要素数4の環状キューを配列で実装し、読出し位置headの次位置を(head＋1) mod 4で求める。head＝3の次の読出し位置はどれか。",
            choices: ["0", "1", "3", "4"],
            correctAnswerIndex: 0,
            explanation: "(3＋1) mod 4＝0なので先頭へ戻る。添字は0〜3であり、4は配列の範囲外である。1は先頭へ戻った後にさらに進んだ位置、3は現在位置のままである。剰余を使って配列の末尾と先頭を循環させる。"
        ),

        QuizQuestion(
            id: "fe.20261018.basic.010",
            question: "次の処理の終了後、sの値は幾らか。\n整数型: i, s\ns ← 0\nfor (iを1から5まで1ずつ増やす)\n  if (i mod 2 = 1)\n    s ← s＋i\n  endif\nendfor",
            choices: ["3", "9", "6", "15"],
            correctAnswerIndex: 1,
            explanation: "条件を満たすのは奇数の1、3、5で、s＝1＋3＋5＝9となる。3は加算した回数、6は偶数の2と4の和、15は条件を無視して全てを加算した値である。条件判定と更新処理を分けて追跡する。"
        ),

        QuizQuestion(
            id: "fe.20261018.basic.011",
            question: "次の処理で、繰返し本体は何回実行されるか。\n整数型: x\nx ← 1\nwhile (x ＜ 20)\n  x ← x×2\nendwhile",
            choices: ["4回", "10回", "5回", "20回"],
            correctAnswerIndex: 2,
            explanation: "本体実行後のxは2、4、8、16、32と変化し、32になった後の条件判定で終了するので5回である。4回ではまだx＝16で条件が真である。毎回2ずつ増える処理ではなく2倍になる処理である点に注意する。"
        ),

        QuizQuestion(
            id: "fe.20261018.basic.012",
            question: "次の関数をf(4)として呼び出した戻り値は幾らか。\n○整数型: f(整数型: n)\n  if (n = 0)\n    return 0\n  endif\n  return n＋f(n−1)",
            choices: ["4", "6", "24", "10"],
            correctAnswerIndex: 3,
            explanation: "f(4)＝4＋f(3)＝4＋3＋2＋1＋f(0)＝10である。24は積を求める階乗と混同した値、6は最初の4を加え忘れた値、4は再帰呼出しを無視した値である。終了条件と戻りがけの加算の両方を確認する。"
        ),

        QuizQuestion(
            id: "fe.20261018.basic.013",
            question: "要素番号が1から始まる配列a＝{4, 1, 7, 2}の最大値を求める。m ← a[1]の後、i＝2から4について行う更新として適切なものはどれか。",
            choices: ["a[i] ＞ mならm ← a[i]", "a[i] ＜ mならm ← a[i]", "各回でm ← a[i]", "各回でm ← m＋a[i]"],
            correctAnswerIndex: 0,
            explanation: "現在までの最大値mより大きい要素を見つけた場合だけmを置き換える。小さいときに置き換えると最小値、毎回置き換えると最後の要素、加算すると合計になる。更新後も「mは走査済み部分の最大値」という性質を保つ。"
        ),

        QuizQuestion(
            id: "fe.20261018.basic.014",
            question: "昇順配列{2, 5, 8, 12, 16, 23, 38}を二分探索する。添字は1から始まり、中央を(左端＋右端)÷2の小数点以下切捨てとする。23を探すときの比較値の順番はどれか。",
            choices: ["12、16、23", "12、23", "2、5、8、12、16、23", "8、16、23"],
            correctAnswerIndex: 1,
            explanation: "最初は添字4の12と比較し、23は大きいので範囲を5〜7にする。次の中央は添字6の23で一致する。12、16、23は更新後の中央位置の計算を誤ったもの、先頭から順に比較するのは線形探索である。"
        ),

        QuizQuestion(
            id: "fe.20261018.basic.015",
            question: "重みのない無向グラフで、頂点Sから各頂点への最小の辺数を求めたい。訪問済みの頂点を再登録しないとして、幅優先探索で次に処理する頂点を管理する構造はどれか。",
            choices: ["スタック", "最大ヒープ", "キュー", "二分探索木"],
            correctAnswerIndex: 2,
            explanation: "幅優先探索は発見した順に頂点を処理するためキューを使う。Sから近い距離の層から順に調べることで最小辺数が得られる。スタックは深さ優先探索に使う。最大ヒープや二分探索木では発見順の処理が基本動作にならない。"
        ),

        QuizQuestion(
            id: "fe.20261018.basic.016",
            question: "昇順の挿入ソートで、配列{3, 7, 2, 5}の先頭2要素が整列済みである。次の要素2を整列済み部分へ挿入した直後の配列はどれか。",
            choices: ["{3, 7, 5, 2}", "{2, 3, 5, 7}", "{3, 2, 7, 5}", "{2, 3, 7, 5}"],
            correctAnswerIndex: 3,
            explanation: "2より大きい7と3を右へずらして先頭へ2を挿入し、{2,3,7,5}となる。この段階で5はまだ処理していないため、全体の整列結果{2,3,5,7}にはならない。各段階で整列済みの範囲がどこまでかを確認する。"
        ),

        QuizQuestion(
            id: "fe.20261018.basic.017",
            question: "添字が0から始まる配列にn個の要素がある。全要素を1回ずつ処理する繰返しの条件として、i ← 0で開始し毎回iを1増やす場合に適切なものはどれか。",
            choices: ["i ＜ n", "i ≦ n", "i ＜ n−1", "i = n"],
            correctAnswerIndex: 0,
            explanation: "有効な添字は0〜n−1なので、継続条件はi＜nとなる。i≦nでは範囲外の添字nまで処理し、i＜n−1では最後の要素を処理しない。i＝nは開始時に偽で、nが正なら本体が実行されない。境界条件は最小の要素数でも確認する。"
        ),

        QuizQuestion(
            id: "fe.20261018.basic.018",
            question: "ハッシュ表の添字をキーmod 7で求める。キー10と同じ添字になるキーはどれか。",
            choices: ["14", "17", "20", "21"],
            correctAnswerIndex: 1,
            explanation: "10 mod 7＝3であり、17 mod 7も3になる。14と21の剰余は0、20の剰余は6である。異なるキーが同じ添字になる衝突は、キーが等しいことを意味しない。格納したキーそのものも確認する必要がある。"
        ),

        QuizQuestion(
            id: "fe.20261018.basic.019",
            question: "A、Bは独立に故障する装置で、稼働率はそれぞれ0.9である。両方が稼働しているときだけ処理できる直列構成の稼働率はどれか。",
            choices: ["0.99", "0.90", "0.81", "1.80"],
            correctAnswerIndex: 2,
            explanation: "独立な事象が両方起きる確率は積なので0.9×0.9＝0.81である。0.99は少なくとも一方が稼働すればよい並列構成の値、0.90は片方だけの稼働率である。構成が要求する「両方」と「少なくとも一方」を区別する。"
        ),

        QuizQuestion(
            id: "fe.20261018.basic.020",
            question: "100個の中から1個を選ぶ結果を符号化する。全ての結果を区別できる固定長の2進符号に必要な最小ビット数は幾らか。",
            choices: ["6ビット", "100ビット", "8ビット", "7ビット"],
            correctAnswerIndex: 3,
            explanation: "6ビットでは2^6＝64通りで不足し、7ビットなら2^7＝128通りで100通りを表せる。8ビットも表せるが最小ではない。必要なのは結果の個数そのものではなく、2の累乗でその個数を覆う最小の桁数である。"
        )
    ]
}
