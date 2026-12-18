import Foundation

struct QuizQuestion: Codable, Equatable, Sendable {
    var id: String?
    var question: String
    var choices: [String]
    var correctAnswerIndex: Int
    var explanation: String
    var sourceQuizLevel: String? = nil

    var hasValidAnswer: Bool { choices.indices.contains(correctAnswerIndex) }
    
    var isFourChoices: Bool { choices.count == 4 }

    private enum ReadingLength { case short, medium, long }

    private var readingLength: ReadingLength {
        let longestChoiceCount = choices.map(\.count).max() ?? 0
        let totalChoiceCount = choices.reduce(0) { $0 + $1.count }

        if question.count >= 80 || longestChoiceCount >= 55 || totalChoiceCount >= 140 {
            return .long
        } else if question.count >= 60 || longestChoiceCount >= 35 || totalChoiceCount >= 100 {
            return .medium
        }
        return .short
    }

    var recommendedTimeLimit: Int {
        switch readingLength {
        case .long: return 60
        case .medium: return 45
        case .short: return 30
        }
    }

    /// Hide only the longest distractor. Grading and saved reviews use the original indices.
    var practiceChoiceIndices: [Int] {
        guard isFourChoices, hasValidAnswer, readingLength == .long,
              let omitted = choices.indices.filter({ $0 != correctAnswerIndex })
                .max(by: { choices[$0].count < choices[$1].count })
        else { return Array(choices.indices) }
        return choices.indices.filter { $0 != omitted }
    }
}

/// A single Firebase record key, never a question-bank ID or a multi-part path.
enum ReviewStorageKey {
    static func isValid(_ key: String) -> Bool {
        !key.isEmpty && key.utf8.count <= 768 && !key.unicodeScalars.contains {
            $0.value < 32 || $0.value == 127 || ".#$[]/".unicodeScalars.contains($0)
        }
    }
}

