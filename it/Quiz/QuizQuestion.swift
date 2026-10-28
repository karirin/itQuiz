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

    var recommendedTimeLimit: Int {
        let longestChoiceCount = choices.map(\.count).max() ?? 0
        let totalChoiceCount = choices.reduce(0) { $0 + $1.count }

        if question.count >= 80 || longestChoiceCount >= 55 || totalChoiceCount >= 140 {
            return 60
        } else if question.count >= 60 || longestChoiceCount >= 35 || totalChoiceCount >= 100 {
            return 45
        } else {
            return 30
        }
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

