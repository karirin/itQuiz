"""Exercise production question/monster allocation at viewport and overflow boundaries."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
source = (ROOT / "Quiz/QuizBattleLayout.swift").read_text()
start = source.index("struct QuizReadingAllocation {")
end = source.index("\n/// Let the image", start)
checks = r"""
func allocation(_ natural: CGFloat, _ space: CGFloat, monster: CGFloat = 116,
                maximum: CGFloat = 270) -> QuizReadingAllocation {
    QuizReadingAllocation(naturalQuestionHeight: natural, questionMaximumHeight: maximum,
                          monsterSize: monster, availableHeight: space)
}
// A few clipped lines become fully visible without moving the answer region.
let near = allocation(236, 336)
assert(near.questionHeight == 236 && near.monsterSize == 100)
assert(near.questionHeight + near.monsterSize == 336)
// Use spare room before shrinking; the old card cap alone can cause scrolling.
let spare = allocation(286, 450)
assert(spare.questionHeight == 286 && spare.monsterSize == 116)
// Respect the minimum image size and keep long text scrollable.
let boundary = allocation(256, 336)
assert(boundary.questionHeight == 256 && boundary.monsterSize == 80)
let long = allocation(257, 336)
assert(long.questionHeight == 220 && long.monsterSize == 116)
let review = allocation(230, 310, monster: 88)
assert(review.questionHeight == 230 && review.monsterSize == 80)
let tablet = allocation(360, 510, monster: 190, maximum: 320)
assert(tablet.questionHeight == 360 && tablet.monsterSize == 150)
// A subsequent short question restores the standard monster size.
let short = allocation(88, 336)
assert(short.questionHeight == 88 && short.monsterSize == 116)
// Cover varying screen sizes and fractional text measurements.
for image in [CGFloat(88), 116, 160, 190] {
    for space in stride(from: CGFloat(240), through: 600, by: 13) {
        for natural in stride(from: CGFloat(88.5), through: 700, by: 7.25) {
            let result = allocation(natural, space, monster: image)
            assert(result.questionHeight >= 0 && result.questionHeight <= natural)
            assert(result.monsterSize >= 80 && result.monsterSize <= image)
            assert(image - result.monsterSize <= 40)
            assert(result.questionHeight + result.monsterSize <= space + 0.001)
            if result.monsterSize < image { assert(result.questionHeight == natural) }
        }
    }
}
print("Quiz reading allocation checks passed")
"""
with tempfile.TemporaryDirectory() as folder:
    main = Path(folder) / "main.swift"
    main.write_text("import Foundation\n" + source[start:end] + checks)
    subprocess.run(["swift", str(main)], check=True)
