"""Exercise production question/monster allocation at viewport and overflow boundaries."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
source = (ROOT / "Quiz/QuizBattleLayout.swift").read_text()
metrics_start = source.index("struct QuizBattleLayoutMetrics {")
metrics_end = source.index("\n/// The choices take", metrics_start)
practice_start = source.index("struct PracticeReadingAllocation {")
practice_end = source.index("\nenum QuizReadingRole", practice_start)
card_start = source.index("    static let minimumHeight", source.index("struct QuizQuestionHeightLayout"))
card_end = source.index("\n", card_start)
start = source.index("struct QuizReadingAllocation {")
end = source.index("\n/// Let the image", start)
checks = r"""
// The choices and HUD are already reserved. A long question borrows space from the stage.
let preview = PracticeReadingAllocation(availableHeight: 357, naturalQuestionHeight: 239,
                                        preferredQuestionHeight: 150, groundedStageHeight: 270)
assert(preview.stageHeight < 270 && preview.questionHeight >= 150 && preview.questionHeight < 239)
assert(preview.stageHeight + preview.questionHeight == 357)

// A short question preserves the grounded monster position if both can fit.
let grounded = PracticeReadingAllocation(availableHeight: 370, naturalQuestionHeight: 88,
                                          preferredQuestionHeight: 150, groundedStageHeight: 270)
assert(grounded.stageHeight == 270 && grounded.questionHeight == 88)

// League arenas keep the same ground line even when long answers need scrolling.
let arena = PracticeReadingAllocation(availableHeight: 125, naturalQuestionHeight: 500,
                                       preferredQuestionHeight: 150, groundedStageHeight: 233, keepsGroundedStage: true)
assert(arena.stageHeight == 233 && arena.questionHeight == 150)

// Four multiline answers on a shorter phone leave much less room above the answers.
let compact = PracticeReadingAllocation(availableHeight: 125, naturalQuestionHeight: 500,
                                         preferredQuestionHeight: 150, groundedStageHeight: 233)
assert(compact.stageHeight + compact.questionHeight == 125)
assert(compact.questionHeight >= QuizQuestionHeightLayout.minimumHeight)

// If even the minimum card cannot fit, only the minimum preview needs extra scroll space.
let constrained = PracticeReadingAllocation(availableHeight: 42, naturalQuestionHeight: 500,
                                             preferredQuestionHeight: 150, groundedStageHeight: nil)
assert(constrained.stageHeight == 0 && constrained.questionHeight == QuizQuestionHeightLayout.minimumHeight)

// A dungeon enemy stays visible even when long choices require the screen to scroll.
let dungeon = PracticeReadingAllocation(availableHeight: 125, naturalQuestionHeight: 500,
                                       preferredQuestionHeight: 150, groundedStageHeight: 233,
                                       minimumStageHeight: 88)
assert(dungeon.stageHeight == 88 && dungeon.questionHeight == QuizQuestionHeightLayout.minimumHeight)

// Practice reserves all four choices first, then adapts the enemy and the painted floor.
// 276 is the production minimum for four phone answer buttons, including their spacing/padding.
for (height, top, bottom) in [(CGFloat(568), CGFloat(20), CGFloat(0)), (667, 20, 0),
                             (844, 47, 34), (896, 44, 34), (1194, 24, 20)] {
    let viewport = height - top - bottom
    for answers in [CGFloat(276), 312, 352] {
        let reading = viewport - 46 - 44 - answers - 40
        for question in [CGFloat(88), 150, 500] {
            for ground in [CGFloat(0.42), 0.44, 0.46, 0.48, 0.50] {
                let preferred = QuizBattleLayoutMetrics(availableHeight: viewport, isPad: false)
                    .stageHeight(groundPosition: ground, topInset: top, bottomInset: bottom)
                let result = PracticeReadingAllocation(availableHeight: reading,
                    naturalQuestionHeight: question, preferredQuestionHeight: 150,
                    groundedStageHeight: preferred, minimumStageHeight: 44)
                if reading >= 132 {
                    assert(result.stageHeight + result.questionHeight <= reading + 0.001)
                    let lastAnswerBottom = top + 46 + result.stageHeight + result.questionHeight + 44 + answers + 40
                    assert(lastAnswerBottom <= height - bottom + 0.001)
                }
                let target = top + 54 + result.stageHeight - 16
                let framing = PracticeBattleBackgroundFraming(size: CGSize(width: 390, height: height),
                    sourceGroundPosition: ground, targetGroundY: target)
                let paintedGround = framing.artwork.minY + framing.artwork.height * ground
                assert(abs(paintedGround - target) < 0.001)
                assert(framing.artwork.minX <= 0 && framing.artwork.minY <= 0)
                assert(framing.artwork.maxX >= 390 && framing.artwork.maxY >= height - 0.001)
            }
        }
    }
}

// Across supported portrait sizes, the standing point should land in the
// painted clearing instead of the landscape immediately behind it.
for (height, top, bottom) in [(CGFloat(647), CGFloat(20), CGFloat(0)), (763, 47, 34), (1104, 24, 20)] {
    let layout = QuizBattleLayoutMetrics(availableHeight: height, isPad: height > 1000)
    let stage = layout.passportStageHeight(topInset: top, bottomInset: bottom)
    let footing = (top + 54 + stage - 16) / (height + top + bottom)
    assert((0.40...0.44).contains(footing))
    for ground in [CGFloat(0.42), 0.44, 0.46] {
        let stageHeight = layout.stageHeight(groundPosition: ground, topInset: top, bottomInset: bottom)
        let footing = (top + 54 + stageHeight - 16) / (height + top + bottom)
        assert(abs(footing - ground) < 0.001)
        let short = PracticeReadingAllocation(availableHeight: height - 350, naturalQuestionHeight: 88,
                                              preferredQuestionHeight: 150, groundedStageHeight: stageHeight,
                                              keepsGroundedStage: true)
        let long = PracticeReadingAllocation(availableHeight: height - 350, naturalQuestionHeight: 500,
                                             preferredQuestionHeight: 150, groundedStageHeight: stageHeight,
                                             keepsGroundedStage: true)
        assert(short.stageHeight == stageHeight && long.stageHeight == stageHeight)
        assert(short.questionHeight == 88 && long.questionHeight >= 150)
    }
}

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
let tabletQuestion = allocation(360, 510, monster: 190, maximum: 320)
assert(tabletQuestion.questionHeight == 360 && tabletQuestion.monsterSize == 150)
// A constrained viewport preserves a readable preview while the rest of the text scrolls.
let readablePreview = allocation(300, 240, monster: 190)
assert(readablePreview.questionHeight == 112 && readablePreview.monsterSize == 128)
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
            assert(result.questionHeight + result.monsterSize <= space + 0.001)
            // The readable preview takes priority over the usual 40-point shrink budget.
            if image - result.monsterSize > 40 {
                assert(result.questionHeight == min(natural, 112))
                assert(result.questionHeight + result.monsterSize == space)
            }
            if result.monsterSize < image && result.questionHeight < natural {
                assert(result.questionHeight == 112)
            }
        }
    }
}
print("Quiz reading allocation checks passed")
"""
with tempfile.TemporaryDirectory() as folder:
    main = Path(folder) / "main.swift"
    main.write_text(
        "import Foundation\nimport CoreGraphics\n" + source[metrics_start:metrics_end]
        + "\nstruct QuizQuestionHeightLayout {\n" + source[card_start:card_end] + "\n}\n"
        + source[practice_start:practice_end] + "\n" + source[start:end] + checks
    )
    subprocess.run(["/Users/apple/.codex/bin/codex-heavy-task", "--", "swift", str(main)], check=True)
