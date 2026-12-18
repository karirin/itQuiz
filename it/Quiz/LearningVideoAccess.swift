import Foundation
import StoreKit
import FirebaseAuth
import FirebaseCore

/// The server verifies a purchase, or an explicitly registered developer account.
@MainActor
enum LearningVideoAccess {
    static let productIDs: Set<String> = [
        "it_premium_monthly_980", "it_premium_yearly_9800", "it_premium_weekly_480"
    ]

    static func fullVideoURL(for item: LearningVideoItem) async throws -> URL {
        guard let user = Auth.auth().currentUser,
              let project = FirebaseApp.app()?.options.projectID,
              let endpoint = URL(string: "https://us-central1-\(project).cloudfunctions.net/learningVideoAccess") else {
            throw LearningVideoError.membershipUnconfirmed
        }
        let payload = try await requestPayload(for: item)
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 25
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(try await user.getIDToken())", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["data": payload])
        let (data, response) = try await URLSession.shared.data(for: request)
        try Task.checkCancellation()
        guard Auth.auth().currentUser?.uid == user.uid,
              (response as? HTTPURLResponse)?.statusCode == 200,
              let envelope = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let result = envelope["result"] as? [String: Any],
              let value = result["url"] as? String, let url = URL(string: value),
              url.scheme == "https", url.host == "storage.googleapis.com" else {
            throw LearningVideoError.membershipUnconfirmed
        }
        return url
    }

    private static func requestPayload(for item: LearningVideoItem) async throws -> [String: Any] {
#if DEBUG
        // The switch alone grants nothing: the server also checks the signed-in
        // account against its administrator-managed developer allowlist.
        if AppState.shared.debugSubscriptionOverride == true {
            return ["file": item.id, "developerMode": true]
        }
#endif
        var proof: String?
        var renewalProof: String?
        for await result in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  productIDs.contains(transaction.productID), !transaction.isUpgraded,
                  transaction.revocationDate == nil else { continue }
            if (transaction.expirationDate ?? .distantPast) <= Date() {
                guard let group = transaction.subscriptionGroupID else { continue }
                let statuses = try await Product.SubscriptionInfo.status(for: group)
                guard let status = statuses.first(where: { status in
                    guard status.state == .inGracePeriod,
                          case .verified(let current) = status.transaction,
                          case .verified = status.renewalInfo else { return false }
                    return current.originalID == transaction.originalID
                }) else { continue }
                renewalProof = status.renewalInfo.jwsRepresentation
            }
            proof = result.jwsRepresentation
            break
        }
        guard let proof else { throw LearningVideoError.membershipUnconfirmed }
        var payload: [String: Any] = ["file": item.id, "signedTransaction": proof]
        if let renewalProof { payload["signedRenewalInfo"] = renewalProof }
        return payload
    }
}
