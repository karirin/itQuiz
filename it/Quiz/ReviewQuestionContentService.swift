import Foundation
import FirebaseDatabase

/// Read through to live data immediately; persist the patch without overwriting
/// newer progress or recreating a record deleted while the request was in flight.
enum ReviewQuestionContentService {
    static func refreshStoredContent(matching question: QuizQuestion, reference: DatabaseReference,
                                     completion: @escaping (Bool) -> Void) {
        reference.runTransactionBlock({ data in
            // The SDK may first invoke the block before server data is cached.
            // Return the unchanged null with its compare-and-set hash so Firebase
            // can retry with server data; this cannot create a deleted record.
            if data.value == nil || data.value is NSNull { return .success(withValue: data) }
            guard let values = ReviewQuestionContentPayload.revisingStoredContent(data.value, matching: question) else {
                return .abort()
            }
            data.value = values
            return .success(withValue: data)
        }, andCompletionBlock: { error, _, _ in
            // An absent/deleted record is a successful no-op, never a recreation.
            completion(error == nil)
        }, withLocalEvents: false)
    }

    static func question(from value: [String: Any], id: String, exam: String? = nil,
                         reference: DatabaseReference? = nil) -> QuizQuestion? {
        guard let saved = ReviewQuestionContentPayload.question(from: value, id: id) else { return nil }
        let current = ReviewQuestionContent.updated(saved, exam: exam)
        let patch = ReviewQuestionContentPayload.patch(from: saved, to: current)
        if !patch.isEmpty, let reference {
            reference.runTransactionBlock({ data in
                if data.value == nil || data.value is NSNull { return .success(withValue: data) }
                guard let updated = ReviewQuestionContentPayload.applying(patch, to: data.value, expected: saved) else {
                    return .abort()
                }
                data.value = updated
                return .success(withValue: data)
            }, andCompletionBlock: nil, withLocalEvents: false)
        }
        return current
    }
}
