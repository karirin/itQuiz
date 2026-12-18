//
//  SubscriptionView.swift
//  Goal
//
//  Created by hashimo ryoya on 2023/10/22.
//

import SwiftUI
import StoreKit
import FirebaseAnalytics

@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    @Published var isBannerVisible = true
    @Published var isSubscribed: Bool = false
    @Published var hasResolvedSubscriptionState = false
    private var transactionListenerTask: Task<Void, Never>?
    private var purchasedSubscription = false
    private var hasResolvedPurchasedSubscription = false

#if DEBUG
    private static let debugSubscriptionKey = "debug.premiumPlanOverride"
    @Published private(set) var debugSubscriptionOverride: Bool?
    private let defaults: UserDefaults

    func setDebugSubscriptionOverride(_ subscribed: Bool?) {
        debugSubscriptionOverride = subscribed
        if let subscribed {
            defaults.set(subscribed, forKey: Self.debugSubscriptionKey)
        } else {
            defaults.removeObject(forKey: Self.debugSubscriptionKey)
        }
        applySubscriptionState()
    }
#endif

    var shouldShowAds: Bool {
        hasResolvedSubscriptionState && isBannerVisible
    }

    init(defaults: UserDefaults = .standard) {
#if DEBUG
        self.defaults = defaults
        debugSubscriptionOverride = defaults.object(forKey: Self.debugSubscriptionKey) as? Bool
        applySubscriptionState()
#endif
        guard !IsolatedReviewCapture.isEnabled else { return }
        transactionListenerTask = observeTransactionUpdates()
        Task {
            await refreshSubscriptionState()
        }
    }

    deinit {
        transactionListenerTask?.cancel()
    }

    func refreshSubscriptionState() async {
        guard !IsolatedReviewCapture.isEnabled else { return }
        do {
            _ = try await resolveSubscriptionState()
        } catch {
            // 確認に失敗したときに「未加入」と決めつけると、課金ユーザーに広告や課金画面が出てしまう。
            // 直前の状態を維持し、未確定のままなら広告を出さない。
            print("サブスクリプションの確認中にエラー: \(error)")
        }
    }

    /// Restoration needs an explicit failure instead of a stale cached result.
    func resolveSubscriptionState() async throws -> Bool {
        let subscribed = try await isSubscribed()
        purchasedSubscription = subscribed
        hasResolvedPurchasedSubscription = true
        applySubscriptionState()
        return subscribed
    }

    func checkCurrentSubscription() async {
        await refreshSubscriptionState()
    }
    
    // サブスクリプションの状態に基づいてAppStateを更新するメソッド
    func updateSubscriptionState(transaction: StoreKit.Transaction) {
        let isActiveSubscription = transaction.productType == .autoRenewable
            && transaction.revocationDate == nil
            && (transaction.expirationDate ?? .distantFuture) > Date()

        purchasedSubscription = isActiveSubscription
        hasResolvedPurchasedSubscription = true
        applySubscriptionState()
    }

    private func applySubscriptionState() {
#if DEBUG
        if let debugSubscriptionOverride {
            isSubscribed = debugSubscriptionOverride
            isBannerVisible = !debugSubscriptionOverride
            hasResolvedSubscriptionState = true
            return
        }
#endif
        isSubscribed = purchasedSubscription
        isBannerVisible = !purchasedSubscription
        hasResolvedSubscriptionState = hasResolvedPurchasedSubscription
    }
    
    func checkSubscription() {
        Task {
            await refreshSubscriptionState()
        }
    }

    func checkVerified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case let .unverified(_, verificationError):
            throw verificationError
        case let .verified(safe):
            return safe
        }
    }

    func getSubscriptionRenewalState(groupID: String) async throws -> [StoreKit.Product.SubscriptionInfo.RenewalState] {
      var results: [StoreKit.Product.SubscriptionInfo.RenewalState] = []
      let statuses = try await Product.SubscriptionInfo.status(for: groupID)
      for status in statuses {
        guard case .verified(let renewalInfo) = status.renewalInfo,
              case .verified(let transaction) = status.transaction
        else {
          continue
        }
        _ = renewalInfo
        _ = transaction
        results.append(status.state)
      }
      return results
    }
      
    func isSubscribed() async throws -> Bool {
        // currentEntitlements には有効期間中と猶予期間中のサブスクリプションが含まれる。
        // 端末内で検証できるため、通信エラーで判定が揺れる Product.SubscriptionInfo.status には依存しない。
        var subscriptionGroupIds: [String] = []
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  transaction.productType == .autoRenewable else { continue }

            SubscriptionLifecycleAnalytics.record(
                transaction: transaction,
                source: "entitlement_refresh"
            )

            if transaction.revocationDate == nil,
               (transaction.expirationDate ?? .distantFuture) > Date() {
                return true
            }
            if let groupId = transaction.subscriptionGroupID {
                subscriptionGroupIds.append(groupId)
            }
        }

        // 期限切れ直後の請求リトライ中（猶予期間）も加入中として扱う。
        for groupId in subscriptionGroupIds {
            let renewalStates = try await getSubscriptionRenewalState(groupID: groupId)
            for state in renewalStates {
                switch state {
                case .subscribed, .inGracePeriod:
                    return true
                default:
                    break
                }
            }
        }

        return false
    }
}

enum SubscribeError: LocalizedError {
    case userCancelled // ユーザーによって購入がキャンセルされた
    case pending // クレジットカードが未設定などの理由で購入が保留された
    case productUnavailable // 指定した商品が無効
    case purchaseNotAllowed // OSの支払い機能が無効化されている
    case failedVerification // トランザクションデータの署名が不正
    case otherError // その他のエラー

    var errorDescription: String? {
        switch self {
        case .userCancelled:
            return "購入をキャンセルしました"
        case .pending:
            return "購入は保留中です。お支払い方法や承認状況をご確認ください"
        case .productUnavailable:
            return "現在このプランを購入できません。時間をおいてもう一度お試しください"
        case .purchaseNotAllowed:
            return "この端末では購入が許可されていません"
        case .failedVerification:
            return "購入情報を確認できませんでした。時間をおいてもう一度お試しください"
        case .otherError:
            return "購入処理中にエラーが発生しました。もう一度お試しください"
        }
    }
}

enum StoreProductLoadState: Equatable {
    case idle
    case loading
    case loaded
    case empty
    case failed
}

@MainActor
class SubscriptionViewModel: ObservableObject {
    @Published var products: [Product] = []
    @Published var introEligibleProductIds: Set<String> = []
    @Published private(set) var productLoadState: StoreProductLoadState = .idle
    @Published private(set) var productLoadErrorMessage: String?
    @Published private(set) var productLoadAttemptCount = 0
    @Published var isPrivilegeEnabled: Bool = false
    @ObservedObject var authManager = AuthManager.shared

    let productIdList = [
        "it_premium_monthly_980",
        "it_premium_yearly_9800",
        "it_premium_weekly_480",
    ]

    var missingProductCount: Int {
        max(0, productIdList.count - products.count)
    }

    /// 初回は一度だけ自動再試行し、それでも取得できない場合はUIから再試行できる状態にする。
    func loadProducts() async {
        guard !IsolatedReviewCapture.isEnabled else { return }
        guard productLoadState != .loading, productLoadState != .loaded else { return }

        productLoadState = .loading
        productLoadErrorMessage = nil
        products = []
        introEligibleProductIds = []

        for automaticAttempt in 0..<2 {
            productLoadAttemptCount += 1

            do {
                let fetchedProducts = try await Product.products(for: productIdList)

                guard !fetchedProducts.isEmpty else {
                    if automaticAttempt == 0 {
                        try? await Task.sleep(nanoseconds: 700_000_000)
                        continue
                    }

                    productLoadState = .empty
                    productLoadErrorMessage = "購入プランを取得できませんでした。通信状態を確認して再試行してください。"
                    return
                }

                // App Store Connectのオファー設定と、このユーザーの対象可否の両方を満たす商品だけ表示する。
                var eligibleIds: Set<String> = []
                for product in fetchedProducts {
                    if await product.subscription?.isEligibleForIntroOffer == true {
                        eligibleIds.insert(product.id)
                    }
                }

                products = fetchedProducts
                introEligibleProductIds = eligibleIds
                productLoadState = .loaded
                return
            } catch {
                print("Failed to load products: \(error)")
                if automaticAttempt == 0 {
                    try? await Task.sleep(nanoseconds: 700_000_000)
                    continue
                }

                productLoadState = .failed
                productLoadErrorMessage = "購入プランの読み込みに失敗しました。時間をおいて再試行してください。"
                return
            }
        }
    }

    /// プランに表示すべき無料トライアル情報。
    /// オファー未設定・対象外・未知のオファー種別ではすべて nil を返すため、
    /// 呼び出し側はトライアル導入前とまったく同じ表示になる。
    func introOffer(for product: Product) -> IntroOfferInfo? {
        guard introEligibleProductIds.contains(product.id) else { return nil }
        return IntroOfferInfo(product: product)
    }
    
    func enablePrivilege(productId: String) {
        DispatchQueue.main.async {
            self.isPrivilegeEnabled = true
            print("self.isPrivilegeEnabled")
//            print(self.isPrivilegeEnabled)
        }
    }

    func disablePrivilege() {
        DispatchQueue.main.async {
            self.isPrivilegeEnabled = false
            print("self.isPrivilegeEnabled")
//            print(self.isPrivilegeEnabled)
        }
    }
    
    func purchaseProduct(_ product: Product) async throws -> StoreKit.Transaction {
        let transaction = try await purchase(product: product)
        // refreshSubscriptionState()はcurrentEntitlementsを読み、その時点でライフサイクルイベントを
        // 消費してしまう。購入画面側が正しい流入元を記録できるよう状態だけ先に反映する。
        AppState.shared.updateSubscriptionState(transaction: transaction)
        await transaction.finish()
        print("購入が完了しました: \(transaction)")
        return transaction
    }

    func purchaseProduct(_ product: Product, showAlert: Binding<Bool>) async throws {
        _ = try await purchaseProduct(product)
        showAlert.wrappedValue = true
    }
}

private func getErrorMessage(error: Error) -> String {
    switch error {
    case SubscribeError.userCancelled:
        print("ユーザーによって購入がキャンセルされました")
        return "ユーザーによって購入がキャンセルされました"
    case SubscribeError.pending:
        print("購入が保留されています")
        return "購入が保留されています"
    case SubscribeError.productUnavailable:
        print("指定した商品が無効です")
        return "指定した商品が無効です"
    case SubscribeError.purchaseNotAllowed:
        print("OSの支払い機能が無効化されています")
        return "OSの支払い機能が無効化されています"
    case SubscribeError.failedVerification:
        print("トランザクションデータの署名が不正です")
        return "トランザクションデータの署名が不正です"
    default:
        print("不明なエラーが発生しました")
        return "不明なエラーが発生しました"
    }
}


class ProductCell: UITableViewCell {
    @IBOutlet weak var displayNameLabel: UILabel!
    @IBOutlet weak var descriptionLabel: UILabel!
    @IBOutlet weak var displayPriceLabel: UILabel!
    @IBOutlet weak var periodLabel: UILabel!

    // このプロパティに取得したProductインスタンスをセットする
    var product: Product? {
        didSet {
            print("ProductCell")
            displayNameLabel.text = product?.displayName
            descriptionLabel.text = product?.description
            displayPriceLabel.text = product?.displayPrice
            periodLabel.text = ""
            if let period = product?.subscription?.subscriptionPeriod {
                periodLabel.text = "\(period.value) \(period.unit)"
            }
        }
    }
}

func updateSubscriptionStatus() async {
    for await verificationResult in Transaction.currentEntitlements {
        if case .verified(let transaction) = verificationResult,
           transaction.productType == .autoRenewable && !transaction.isUpgraded {
            print("updateSubscriptionStatus3: \(transaction.productID)")
        }
    }
}


func purchase(product: Product) async throws -> StoreKit.Transaction  {
    guard !IsolatedReviewCapture.isEnabled else { throw SubscribeError.purchaseNotAllowed }
    print("purchase1")
    // Product.PurchaseResultの取得
    let purchaseResult: Product.PurchaseResult
    do {
        print("purchase2")
        if let accountToken = SubscriptionLifecycleAnalytics.appAccountToken(
            for: AuthManager.shared.currentUserId
        ) {
            purchaseResult = try await product.purchase(options: [.appAccountToken(accountToken)])
        } else {
            purchaseResult = try await product.purchase()
        }
    } catch Product.PurchaseError.productUnavailable {
        print("purchase3")
        throw SubscribeError.productUnavailable
    } catch Product.PurchaseError.purchaseNotAllowed {
        print("purchase4")
        throw SubscribeError.purchaseNotAllowed
    } catch {
        print("purchase5")
        throw SubscribeError.otherError
    }

    // VerificationResultの取得
    let verificationResult: VerificationResult<StoreKit.Transaction>
    switch purchaseResult {
    case .success(let result):
        print("purchaseResult1")
        verificationResult = result
    case .userCancelled:
        print("purchaseResult2")
        throw SubscribeError.userCancelled
    case .pending:
        print("purchaseResult3")
        throw SubscribeError.pending
    @unknown default:
        print("purchaseResult4")
        throw SubscribeError.otherError
    }

    // Transactionの取得
    switch verificationResult {
    case .verified(let transaction):
        print("verificationResult1")
        return transaction
    case .unverified:
        print("verificationResult2")
        throw SubscribeError.failedVerification
    }
}

func observeTransactionUpdates() -> Task<Void, Never> {
    guard !IsolatedReviewCapture.isEnabled else { return Task {} }
    return Task(priority: .background) {
        for await verificationResult in Transaction.updates {
            guard case .verified(let transaction) = verificationResult else {
                continue
            }

            switch transaction.productType {
            case .consumable:
                guard await fulfillCoinPurchase(transaction) else { continue }
                await transaction.finish()
            case .autoRenewable:
                SubscriptionLifecycleAnalytics.record(
                    transaction: transaction,
                    source: "transaction_update"
                )
                await AppState.shared.refreshSubscriptionState()
                await transaction.finish()
            default:
                await transaction.finish()
            }
        }
    }
}

struct SubscriptionView: View {
    @StateObject private var viewModel = SubscriptionViewModel()
    @StateObject private var restoreController = SubscriptionRestoreController()
    @EnvironmentObject var appState: AppState
    @Environment(\.presentationMode) var presentationMode
    @ObservedObject var audioManager:AudioManager
    @State private var showAlert = false

    var body: some View {
        ScrollView { // Listの代わりにScrollViewを使用
            VStack { // VStackで各要素を縦に並べる
                HStack{
                    Button(action: { 
                        generateHapticFeedback()
                        self.presentationMode.wrappedValue.dismiss()
                        audioManager.playCancelSound()
                    }) {
                        Image(systemName: "chevron.left")
                            .foregroundColor(Color("fontGray"))
                        Text("戻る")
                            .foregroundColor(Color("fontGray"))
                    }
                    .padding(.leading).buttonStyle(.plain)
                    Spacer()
                    Text("プレミアムプラン")
                        .font(.system(size:24))
                    Spacer()
                    Button(action: { 
                        generateHapticFeedback()
                        self.presentationMode.wrappedValue.dismiss()
                        audioManager.playCancelSound()
                    }) {
                        Image(systemName: "chevron.left")
                            .foregroundColor(Color("fontGray"))
                        Text("戻る")
                            .foregroundColor(Color("fontGray"))
                    }
                    .padding(.leading)
                    .opacity(0)
                }
                .padding(.top)
                HStack{
                    Text("プレミアムプランに加入すると\n下記特典が受けられます")
                        .font(.system(size:22))
                    Spacer()
                }.padding()
                VStack{
                    HStack{
                        Image(systemName: "rectangle.badge.xmark")
                            .resizable()
                            .frame(width:40,height:30)
                            .fontWeight(.bold)
                    Text("広告が非表示になります")
                            .font(.system(size: 24))
                            .fontWeight(.bold)
                        Spacer()
                    }
                }.padding(.leading)
                    .font(.system(size:16))
                    .padding(.bottom)
                Text("※プレミアムプランはいつでも解約できます")
                        .font(.system(size: 18))
                        .padding(.bottom)
                ForEach(viewModel.products, id: \.id) { product in
                    VStack{ // 各商品情報をVStackで囲む
//                        if product.displayName == "広告非表示" {
                                Button(action: { 
                        generateHapticFeedback()
                                    Task {
                                        do {
                                            try await viewModel.purchaseProduct(product, showAlert: $showAlert)
                                        } catch {
                                            print("購入処理中にエラーが発生しました: \(error)")
                                        }
                                    }
                                }) {
//                                    Text("サブスクリプション登録")
                                    Image("広告非表示ボタン")
                                        .resizable()
                                        .frame(width:250,height:80)
                                }.shadow(radius: 3)
                                .padding(.bottom)
                    }
                }
                
            Button(action: {
                Task { await restoreController.restore(source: "legacy") }
            }) {
                Text(restoreController.isRestoring ? "復元中…" : "購入を復元する")
                    .fontWeight(.semibold)
                    .frame(height:40)
                    .padding(3)
                    .padding(.horizontal)
                    .foregroundColor(Color.white)
                    .background(Color.gray)
                    .cornerRadius(24)
                    .shadow(radius: 3)
                    .padding(.top)
            }
            .disabled(restoreController.isRestoring)
                HStack{
                    Text("解約時は")
                    NavigationLink(destination: WebView(urlString: "https://support.apple.com/ja-jp/HT202039").appNavigationBackButton()) {
                        Text("こちら")
                            .foregroundStyle(Color.blue)
                    }
                    Text("をご参考ください")
                }.font(.system(size: 18))
                    .padding(.top)
                HStack{
                    Spacer()
                    NavigationLink(destination: TermsOfServiceView()) {
                        HStack {
                            Text("利用規約")
                        }
                    }
                    Spacer()
                    NavigationLink(destination: PrivacyView()) {
                        HStack {
                            Text("プライバシーポリシー")
                        }
                    }
                    Spacer()
                }
                .padding(.top)
                .foregroundStyle(Color.blue)
            }
            .interactiveSwipeBackEnabled(onBack: { presentationMode.wrappedValue.dismiss() })
            .onAppear {
                Task {
                    await viewModel.loadProducts()
                }
            }
        }
        .foregroundColor(Color("fontGray"))
        .frame(maxHeight:.infinity)
        .background(Color("Color2"))
        .alert(item: $restoreController.feedback) { feedback in
            Alert(title: Text(feedback.title), message: Text(feedback.message), dismissButton: .default(Text("OK")))
        }
    }
}

struct SubscriptionView_Previews: PreviewProvider {
    static var previews: some View {
        SubscriptionView(audioManager: AudioManager())
    }
}
struct SubscriptionRestoreFailure {
    enum Category: String { case cancelled, network, authentication, store, unknown }
    let category: Category
    let domain: String
    let code: Int

    init(_ error: Error) {
        if error is CancellationError {
            category = .cancelled; domain = "Task"; code = 0; return
        }
        if let storeError = error as? StoreKitError {
            switch storeError {
            case .userCancelled:
                category = .cancelled; domain = "StoreKitError"; code = 0; return
            case .networkError(let underlying):
                self = Self(underlying); return
            case .systemError(let underlying):
                self = Self(underlying); return
            default: break
            }
        }
        let ns = error as NSError
        code = ns.code
        if ns.domain == NSURLErrorDomain {
            domain = NSURLErrorDomain
            switch ns.code {
            case URLError.cancelled.rawValue, URLError.userCancelledAuthentication.rawValue:
                category = .cancelled
            case URLError.userAuthenticationRequired.rawValue:
                category = .authentication
            default: category = .network
            }
        } else if ns.domain == SKErrorDomain {
            domain = SKErrorDomain
            category = ns.code == SKError.paymentCancelled.rawValue ? .cancelled : .store
        } else {
            // Avoid sending arbitrary error descriptions/domains with account information.
            domain = "other"; category = .unknown
        }
    }
}

struct SubscriptionRestoreFeedback: Identifiable {
    let id = UUID()
    let title: String
    let message: String
}

@MainActor
final class SubscriptionRestoreController: ObservableObject {
    @Published private(set) var isRestoring = false
    @Published var feedback: SubscriptionRestoreFeedback?
    private static var inFlight = false
    private let synchronize: @MainActor () async throws -> Void
    private let resolve: @MainActor () async throws -> Bool
    private let log: (String, [String: Any]) -> Void

    init(
        synchronize: @escaping @MainActor () async throws -> Void = { try await AppStore.sync() },
        resolve: @escaping @MainActor () async throws -> Bool = { try await AppState.shared.resolveSubscriptionState() },
        log: @escaping (String, [String: Any]) -> Void = { Analytics.logEvent($0, parameters: $1) }
    ) {
        self.synchronize = synchronize; self.resolve = resolve; self.log = log
    }

    func restore(source: String, displayID: String = "none") async {
        guard !Self.inFlight else { return }
        Self.inFlight = true
        isRestoring = true
        feedback = nil
        defer { Self.inFlight = false; isRestoring = false }
        var parameters: [String: Any] = [
            "source": source, "entry_point": source, "paywall_display_id": displayID
        ]
        log("restore_start", parameters)
        var outcome: String
        do {
            try await synchronize()
            let restored = try await resolve()
            outcome = restored ? "restored" : "not_found"
            parameters["restored_subscription"] = restored ? 1 : 0
            log(restored ? "restore_success" : "restore_not_found", parameters)
            feedback = SubscriptionRestoreFeedback(
                title: restored ? "購入を復元しました" : "有効な購入が見つかりませんでした",
                message: restored ? "プレミアム機能を利用できます。" :
                    "購入に使ったApple IDでサインインしているか、サブスクリプションの有効期限をご確認ください。"
            )
        } catch {
            let failure = SubscriptionRestoreFailure(error)
            outcome = failure.category.rawValue
            parameters["error_category"] = outcome
            parameters["error_domain"] = failure.domain
            parameters["error_code"] = failure.code
            log(failure.category == .cancelled ? "restore_cancel" : "restore_error", parameters)
            let message: String
            switch failure.category {
            case .cancelled: message = "購入の復元をキャンセルしました。必要なときにもう一度お試しください。"
            case .network: message = "通信状態を確認して、もう一度「購入を復元」をお試しください。"
            case .authentication: message = "購入に使ったApple IDでApp Storeにサインインして、もう一度お試しください。"
            case .store, .unknown: message = "App Storeの購入情報を確認できませんでした。時間をおいてもう一度お試しください。"
            }
            feedback = SubscriptionRestoreFeedback(
                title: failure.category == .cancelled ? "復元をキャンセルしました" : "購入を復元できませんでした",
                message: message
            )
        }
        var telemetry: [String: Any] = ["outcome": outcome]
        telemetry["errorDomain"] = parameters["error_domain"]
        telemetry["errorCode"] = parameters["error_code"]
        SubscriptionActivityTelemetry.record("restore_result", parameters: telemetry)
    }
}
