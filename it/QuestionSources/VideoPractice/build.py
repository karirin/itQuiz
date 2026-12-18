"""Compile video practice questions. Each family tests a single concept or calculation."""
import argparse
from hashlib import sha256
import json
from pathlib import Path
from random import Random

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
DEST = ROOT / "Quiz/LearningVideoPracticeBank.json"


def question(prompt, answer, wrong, explanation):
    # Stable order across builds. Shuffle whole question families only at runtime.
    rng = Random(sha256(prompt.encode()).digest())
    alternatives = list(dict.fromkeys(str(x) for x in wrong if str(x) != str(answer)))
    assert len(alternatives) >= 3, (prompt, answer, alternatives)
    choices = rng.sample(alternatives, 3)
    correct = rng.randrange(4)
    choices.insert(correct, str(answer))
    return dict(question=prompt, choices=choices, correctAnswerIndex=correct, explanation=explanation)


# Keep broad terms out of the alternatives for their own special cases.
OVERLAPS = [
    {"著作権", "複製権", "公衆送信権", "無方式主義"},
    {"個人情報", "要配慮個人情報", "個人データ"},
    {"認証", "真正性"}, {"機密性", "暗号化"}, {"完全性", "ハッシュ値の照合"},
    {"可用性", "冗長化"}, {"NAT", "NAPT"}, {"HTTPS", "TLS", "HTTP"},
    {"主キー", "複合キー"}, {"関数従属", "部分関数従属", "完全関数従属", "推移的関数従属"},
    {"機械学習", "生成AI", "ディープラーニング", "分類", "回帰", "教師あり学習", "教師なし学習"},
    {"多要素認証", "二段階認証", "知識要素", "所持要素", "生体要素", "ワンタイムパスワード"},
    {"内部統制", "統制活動", "統制環境"},
    {"フィンテック", "クラウドファンディング", "ロボアドバイザー"},
    {"ソーシャルエンジニアリング", "フィッシング", "なりすまし電話", "トラッシング", "ショルダーハッキング", "共連れ"},
    {"ブラックボックステスト", "同値分割", "限界値分析", "デシジョンテーブルテスト", "状態遷移テスト"},
    {"ホワイトボックステスト", "命令網羅", "判定条件網羅"},
    {"ファイアウォール", "WAF", "IPS", "許可リスト方式", "拒否リスト方式"},
    {"デジタル署名", "署名者の秘密鍵", "署名者の公開鍵"},
    {"内部環境分析", "強み", "弱み"}, {"外部環境分析", "機会", "脅威"},
    {"ハッシュ探索", "O(1)"}, {"線形探索", "O(n)"}, {"2分探索", "O(log n)"},
    {"継承", "ポリモーフィズム", "オーバーライド"},
    {"共通鍵暗号", "AES", "セッション鍵"}, {"公開鍵暗号", "RSA", "ハイブリッド暗号"},
    {"アカウントの棚卸し", "アクセス権の見直し"},
    {"サーバ証明書", "ドメイン名の照合", "有効期限の確認"},
    {"認証局", "公開鍵証明書"}, {"パリティ", "RAID 5", "RAID 6"},
    {"データリンク層", "カプセル化"}, {"統制活動", "職務分離", "IT全般統制"},
    {"許可リストによる検証", "範囲検査"},
    {"デジタライゼーション", "RPA"}, {"アクセス制御", "認可の確認"},
    {"バックアップ", "世代管理", "遠隔地保管", "オフライン保管"},
    {"リストア", "復元テスト"}, {"ARP", "ARPキャッシュ"},
    {"リスク低減", "リスク移転"}, {"顧客の視点", "KPI", "KGI"},
    {"署名者の公開鍵", "電子証明書"},
]


def concepts(rows):
    assert len(rows) == 10 and all(len(row) == 3 for row in rows), rows
    names, meanings, examples = zip(*rows)
    assert all(len(set(col)) == len(rows) for col in (names, meanings, examples))
    for name, meaning, example in rows:
        other = [row for row in rows if row[0] != name and
                 not any(name in overlap and row[0] in overlap for overlap in OVERLAPS)]
        terms, definitions, cases = zip(*other)
        note = f"{name}は、{meaning}です。"
        applied = question(f"次の説明に最もよく当てはまる例はどれか。\n{meaning}", example, cases, note)
        # Explain a real distractor alongside the answer.
        rival = next(row for row in other if row[2] in applied["choices"])
        applied["explanation"] += f"\n{rival[0]}は、{rival[1]}です。"
        yield [
            question(f"{name}の説明として適切なものはどれか。", meaning, definitions,
                     f"{note}\n例　{example}"),
            question(f"{example}。最も適切な用語はどれか。", name, terms, note),
            applied,
        ]


def read_topics():
    for file in sorted(HERE.glob("*.txt")):
        for block in file.read_text().strip().split("\n\n"):
            header, *lines = block.strip().splitlines()
            assert header.startswith("[") and header.endswith("]"), header
            rows = [line.split("|") for line in lines]
            for topic in header[1:-1].split():
                yield topic, list(concepts(rows))


# Index of the family that covers the existing on-video question (one-based).
ORIGINAL_FAMILY = dict(
    raid=3, dhcp_nat=2, backup=3, cia=2, malware=2, cloud=2, database=10, mix4p=3,
    bsc=4, rfp=2, crm_scm=2, finance=8, ipr=2, pmbok=2, abc=5, audit=7, boxtest=8,
    fintech=5, soceng=4, isms=3, firewall=3, fe_float=3, fe_sort=3, fe_paging=5,
    fe_normal=3, fe_sql=5, fe_tcpip=2, fe_devmodel=10, fe_estimate=8, fe_audit=8,
    fe_itsm=8, fe_risk=10, fe_ppm=3, fe_law=8, fe_er=8, fe_waf=5, fe_task=6, fe_attack=2,
    subnet=2, fe_cidr=2, binary=2, logic=3, availability=3, fe_pipeline=3, fe_hash=2,
    sheet=5, fe_complement=2, fe_bitmask=6, fe_coverage=3, fe_mm1=4, fe_errdetect=3,
)


def compile_bank():
    from exercises import exercises
    bank = {}
    for topic, groups in [*read_topics(), *exercises(question)]:
        assert topic not in bank and len(groups) >= 5, topic
        assert len({len(group) for group in groups}) == 1, topic
        assert sum(map(len, groups)) == 30, topic
        # The original question shown in the video occupies the first slot.
        index = ORIGINAL_FAMILY.get(topic, 1) - 1
        groups[0], groups[index] = groups[index], groups[0]
        groups[0].pop(0)
        prefix = "fe" if topic.startswith("fe_") else "it"
        prompts = set()
        for i, group in enumerate(groups):
            for j, q in enumerate(group):
                assert q["question"] not in prompts, (topic, q)
                prompts.add(q["question"])
                q["id"] = f"{prefix}.video.{topic}.practice.{i+1}.{j+1}"
        bank[topic] = groups
    topics = {row["id"] for exam in ["", "-fe"] for row in
              json.loads((ROOT / f"Tests/Fixtures/learning-videos{exam}-manifest.json").read_text())["topics"]}
    # Lessons added later without a reviewed pool use their video question alone.
    assert set(bank) <= topics, set(bank) - topics
    return json.dumps(bank, ensure_ascii=False, indent=1) + "\n"


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    output = compile_bank()
    if args.check:
        if DEST.read_text() != output:
            raise SystemExit("Regenerate LearningVideoPracticeBank.json using build.py")
    else:
        DEST.write_text(output)
    print("Verified the 29 additions per topic against both video catalogs.")
