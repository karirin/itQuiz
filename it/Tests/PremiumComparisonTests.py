"""Check the paywall against the video catalogs, without live StoreKit."""
from pathlib import Path
import json
import re

root = Path(__file__).resolve().parents[1]
source = (root / "App/PreView.swift").read_text()
rows = source.split("let premiumComparisonRows: [PremiumComparisonRow] = [", 1)[1].split("\n]", 1)[0]
titles = re.findall(r'title: "([^"]+)"', rows)
assert titles[:3] == ["広告", "間違えた問題の復習", "解説動画"]
assert "無料で見られるのは、各テーマ" not in source
assert "PremiumComparisonTable(source: source)" in source
assert "case .monthlyCompanion: return .monthlyCompanion" in source
assert "case .result: return .analysis" in source
assert len(titles) == len(set(titles)) == 11
assert "毎月のおともと衣装" in titles and "case .monthlyCompanion:" in source
assert 'premium: "全テーマ"' in rows and "LearningVideoPracticeQuestions.questionIDs.count" not in rows
assert 'case .result:\n            return "プレミアムプラン"' in source
assert "ReviewAccessPolicy.dailyFreeLimit" in rows
assert "LearningLibraryAccessPolicy.freeBookmarkLimit" in rows

bank = (root / "Quiz/LearningVideoPracticeQuestions.swift").read_text()
ids = bank.split("static let questionIDs: [String: String] = [", 1)[1].split("]", 1)[0]
topics = set(re.findall(r'^\s*"([^"]+)"\s*:', ids, flags=re.MULTILINE))
catalog = []
for exam in ("", "-fe", "-ap"):
    fixture = root / "Tests/Fixtures" / f"learning-videos{exam}-access-manifest.json"
    catalog.extend(json.loads(fixture.read_text())["topics"])
# Videos without a matching practice question are also available to subscribers.
video_only = {
    "filepath", "shitauke", "fe_fiveforce", "ap_2pc", "ap_ansoff", "ap_contract", "ap_dnssec",
    "ap_flipflop", "ap_ft", "ap_gdpr", "ap_nfr", "ap_oauth", "ap_pm", "ap_raid6", "ap_rtos",
    "ap_tls", "ap_window",
}
catalog_ids = {t["id"] for t in catalog}
assert len(catalog_ids) == len(catalog) == 199
assert topics == catalog_ids - video_only
for topic in catalog:
    main = topic["main"]
    assert main["access"] == "premium" and 0 < main["preview"]["seconds"] < main["seconds"]
    assert [c["access"] for c in topic["shorts"]] == ["free", "premium", "premium"]
print(f"Passed: {len(titles)} benefits, {len(catalog)} video topics, {len(topics)} practice topics, free video limits")
