//
//  StoreKitView.swift
//  it
//
//  Created by Apple on 2024/02/05.
//

import SwiftUI
import Foundation
import StoreKit

enum CoinPurchaseCatalog {
    // 商品名の表記や言語に依存せず、ショップの表示と購入後の付与に同じ枚数を使う。
    private static let amounts = [
        "it.coin1000": 1_000,
        "it.coin4000": 4_000,
        "it.coin15000": 15_000
    ]
    static let productIDs = amounts.sorted { $0.value > $1.value }.map(\.key)

    static func coinAmount(for productId: String) -> Int? {
        amounts[productId]
    }
}

func fulfillCoinPurchase(_ transaction: StoreKit.Transaction) async -> Bool {
    guard transaction.productType == .consumable,
          transaction.revocationDate == nil,
          let amount = CoinPurchaseCatalog.coinAmount(for: transaction.productID) else {
        return false
    }

    return await withCheckedContinuation { continuation in
        AuthManager.shared.grantPurchasedCoins(
            transactionId: transaction.id,
            productId: transaction.productID,
            amount: amount
        ) { success in
            continuation.resume(returning: success)
        }
    }
}

class Store: ObservableObject {
    
    private var updates: Task<Void, Never>? = nil
    @Published var productList: [Product]
    
    init() {
//        updates = newTransactionListenerTask()
        productList = []

      Task {
          await fetchProducts()
      }
    }
    
    deinit {
        updates?.cancel()
    }
    
    @MainActor
    func fetchProducts() async {
        do {
            let fetchedProducts = try await Product.products(for: CoinPurchaseCatalog.productIDs)
            productList = CoinPurchaseCatalog.productIDs.compactMap { productID in
                fetchedProducts.first { $0.id == productID }
            }
        } catch {
            print("製品の取得に失敗しました: \(error)")
        }
    }

    
    private func newTransactionListenerTask() -> Task<Void, Never> {
        Task(priority: .background) {
            for await verificationResult in Transaction.updates {
                guard
                    case .verified(let transaction) = verificationResult,
                    transaction.revocationDate == nil // 払い戻されたものは無視する
                else { continue }

                if transaction.productType == .consumable {
                    guard await fulfillCoinPurchase(transaction) else { continue }
                } else {
                    await refreshPurchasedProducts()
                }

                await transaction.finish()
            }
        }
    }
}
    
func refreshPurchasedProducts() async {
    for await verificationResult in Transaction.currentEntitlements {

        // 取り消しや払い戻された transaction は currentEntitlements には現れないので
        // transaction.revocationDate はチェックしなくて良い
        guard case .verified(let transaction) = verificationResult else { return }

            switch transaction.productType {
            case .consumable:
                // transaction が終了していなかった consumable が来る
                let amount = UserDefaults.standard.integer(forKey: transaction.productID)
                UserDefaults.standard.set(amount + 1, forKey: transaction.productID)
            default:
                break
        }
    }
}

func purchase(_ product: Product) async throws {
    let result = try await product.purchase()
    
    switch result {
    case let .success(verificationResult):
        switch verificationResult {
        case let .verified(transaction):
            guard await fulfillCoinPurchase(transaction) else {
                throw SubscribeError.otherError
            }
            await transaction.finish()

        case let .unverified(_, verificationError):
            // StoreKit の validation が通らなかった場合
            // 自分で validate することができる
            throw verificationError
        }
    case .pending:
        // ユーザーのアクションが必要
        // transaction が終わったら Transaction.updates から取れる
        break
    case .userCancelled:
        // ユーザーがキャンセルした
        break
    @unknown default:
        break
    }
}

struct StoreKitView: View {

    @StateObject var store: Store = Store()

    var body: some View {
        List {
            Section("") {
                ForEach(store.productList, id: \.self) { product in
                    HStack {
                        if let amount = CoinPurchaseCatalog.coinAmount(for: product.id) {
                            Text("\(amount.formatted())コイン")
                        }

                        Spacer()

                        Button {
                            Task {
                                   do {
                                       try await purchase(product)
                                   } catch {
                                       // エラーハンドリングをここで行う
                                       print("Purchase failed: \(error)")
                                   }
                               }
                        } label: {
                            Text("\(product.displayPrice)で購入")
                        }.buttonStyle(BorderlessButtonStyle())
                    }
                }
                .onAppear{
//                    print("store.productList:\(store.productList)")
                }
            }
            .listStyle(GroupedListStyle())
        }
    }
}

#Preview {
    StoreKitView()
}
