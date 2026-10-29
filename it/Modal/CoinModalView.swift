//
//  CoinModalView.swift
//  it
//
//  ガチャ画面と共通の黒紫・金のコインショップ。
//

import SwiftUI
import StoreKit

struct CoinModalView: View {
    @ObservedObject var audioManager: AudioManager
    @Binding var isPresented: Bool
    @StateObject private var store = Store()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var scale: CGFloat = 0.92
    @State private var opacity: Double = 0
    @State private var purchasingProductID: String?
    @State private var showPurchaseError = false

    var body: some View {
        CoinShopPanel(onClose: dismissWithAnimation, scale: scale) {
            if store.productList.isEmpty {
                loadingView
            } else {
                ForEach(store.productList.sorted {
                    packageInfo(for: $0).sortOrder < packageInfo(for: $1).sortOrder
                }, id: \.id) { product in
                    CoinPackageCard(
                        packageInfo: packageInfo(for: product),
                        isSelected: purchasingProductID == product.id
                    ) {
                        generateHapticFeedback()
                        audioManager.playSound()
                        purchaseProduct(product)
                    }
                    .disabled(purchasingProductID != nil)
                }
            }
        }
        .opacity(opacity)
        .onAppear {
            withAnimation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.85)) {
                scale = 1
                opacity = 1
            }
        }
        .alert("購入を完了できませんでした", isPresented: $showPurchaseError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("通信状況を確認して、もう一度お試しください。")
        }
    }

    private var loadingView: some View {
        VStack(spacing: 14) {
            ProgressView()
                .tint(GachaTheme.goldLight)
            Text("商品を読み込んでいます")
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(GachaTheme.text)
            Button("再読み込み") {
                Task { await store.fetchProducts() }
            }
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(GachaTheme.goldLight)
            .frame(minHeight: 44)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
    }

    private func packageInfo(for product: Product) -> CoinPackageInfo {
        let amount = CoinPurchaseCatalog.coinAmount(for: product.id)
            ?? Int(product.displayName.filter("0123456789".contains)) ?? 0
        return CoinPackageInfo(coins: amount, price: product.displayPrice)
    }

    private func dismissWithAnimation() {
        generateHapticFeedback()
        audioManager.playCancelSound()

        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
            scale = reduceMotion ? 1 : 0.92
            opacity = 0
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + (reduceMotion ? 0 : 0.2)) {
            isPresented = false
        }
    }

    private func purchaseProduct(_ product: Product) {
        guard purchasingProductID == nil else { return }
        purchasingProductID = product.id
        Task { @MainActor in
            defer { purchasingProductID = nil }
            do {
                try await purchase(product)
            } catch {
                showPurchaseError = true
            }
        }
    }
}

// MARK: - Shared shop layout

/// 商品情報や購入処理に依存せず、実画面とプレビューで同じレイアウトを使う。
struct CoinShopPanel<Packages: View>: View {
    let onClose: () -> Void
    var scale: CGFloat = 1
    @ViewBuilder let packages: () -> Packages

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color.black.opacity(0.78)
                    .ignoresSafeArea()
                    .onTapGesture(perform: onClose)

                VStack(spacing: 0) {
                    headerView

                    Rectangle()
                        .fill(GachaTheme.line)
                        .frame(height: 1)

                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 12) {
                            packages()

                            Text("価格をタップすると購入確認に進みます")
                                .font(.system(size: 12))
                                .foregroundColor(GachaTheme.textMuted)
                                .multilineTextAlignment(.center)
                                .padding(.top, 6)
                        }
                        .padding(16)
                    }
                }
                .frame(width: min(max(proxy.size.width - 32, 0), 420))
                .frame(maxHeight: min(max(proxy.size.height - 32, 0), 620))
                .background {
                    ZStack {
                        GachaTheme.background
                        GachaDiagonalPattern()
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: GachaTheme.cornerRadius))
                .overlay {
                    RoundedRectangle(cornerRadius: GachaTheme.cornerRadius)
                        .stroke(GachaTheme.line, lineWidth: 1)
                }
                .overlay {
                    GachaCornerBrackets(length: 18)
                        .stroke(GachaTheme.goldLight.opacity(0.8), lineWidth: 1.5)
                        .padding(5)
                        .allowsHitTesting(false)
                }
                .shadow(color: .black.opacity(0.5), radius: 28, y: 12)
                .scaleEffect(scale)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .preferredColorScheme(.dark)
    }

    private var headerView: some View {
        VStack(spacing: 10) {
            HStack {
                HStack(spacing: 8) {
                    GachaGoldRule(width: 16)
                    Text("COIN SHOP")
                        .font(GachaFont.label(12))
                        .tracking(2)
                        .foregroundColor(GachaTheme.gold)
                }

                Spacer()

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(GachaTheme.text)
                        .frame(width: 44, height: 44)
                        .background {
                            Circle()
                                .fill(Color.white.opacity(0.06))
                                .overlay(Circle().stroke(GachaTheme.line, lineWidth: 1))
                        }
                }
                .buttonStyle(ScaleButtonStyle())
                .accessibilityLabel("コイン購入画面を閉じる")
            }

            HStack(spacing: 14) {
                GachaCoinIcon(size: 56)
                    .shadow(color: GachaTheme.glow, radius: 14)

                VStack(alignment: .leading, spacing: 6) {
                    Text("コインを購入")
                        .font(GachaFont.display(22, relativeTo: .title2))
                        .tracking(GachaFont.tracking(22))
                        .foregroundColor(GachaTheme.goldLight)
                        .accessibilityAddTraits(.isHeader)
                    Text("新たなおともを召喚しよう")
                        .font(.system(size: 13))
                        .foregroundColor(GachaTheme.textMuted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.bottom, 6)
        }
        .padding(16)
        .background(GachaTheme.heroGradient)
    }
}

// MARK: - Package presentation

struct CoinPackageInfo {
    let coins: Int
    let price: String

    var coinAmount: String { coins.formatted() }
    var sortOrder: Int { -coins }
    var bonus: String? {
        switch coins {
        case 7_500: return "3倍お得!"
        case 2_000: return "2倍お得!"
        default: return nil
        }
    }
    var badge: String? {
        switch coins {
        case 7_500: return "人気No.1"
        case 2_000: return "おすすめ"
        default: return nil
        }
    }
}

struct CoinPackageCard: View {
    let packageInfo: CoinPackageInfo
    var isSelected = false
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            CoinPackageCardContent(
                coinAmount: packageInfo.coinAmount,
                price: packageInfo.price,
                bonus: packageInfo.bonus,
                badge: packageInfo.badge,
                isHighlighted: packageInfo.coins == 7_500,
                isSelected: isSelected
            )
        }
        .buttonStyle(ScaleButtonStyle())
        .accessibilityLabel("\(packageInfo.coinAmount)コイン、\(packageInfo.price)で購入")
        .accessibilityHint("App Storeの購入確認を開きます")
    }
}

private struct CoinPackageCardContent: View {
    let coinAmount: String
    let price: String
    let bonus: String?
    let badge: String?
    var isHighlighted = false
    var isSelected = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if badge != nil || bonus != nil {
                HStack(spacing: 8) {
                    if let badge {
                        GachaTag(text: badge, useLabelFont: false)
                    }
                    if let bonus {
                        Text(bonus)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(GachaTheme.goldLight)
                    }
                }
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    amountView
                    Spacer(minLength: 4)
                    priceView
                }
                VStack(alignment: .leading, spacing: 12) {
                    amountView
                    priceView
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if isHighlighted {
                GachaTheme.heroGradient
            } else {
                GachaTheme.surface
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: GachaTheme.cornerRadius))
        .overlay {
            RoundedRectangle(cornerRadius: GachaTheme.cornerRadius)
                .stroke(
                    isSelected || isHighlighted ? GachaTheme.gold : GachaTheme.line,
                    lineWidth: isSelected ? 2 : 1
                )
        }
    }

    private var amountView: some View {
        HStack(spacing: 10) {
            GachaCoinIcon(size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(coinAmount)
                    .font(GachaFont.display(22, relativeTo: .title2))
                    .foregroundColor(GachaTheme.text)
                    .monospacedDigit()
                    .fixedSize(horizontal: true, vertical: false)
                Text("コイン")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(GachaTheme.textMuted)
            }
        }
    }

    private var priceView: some View {
        VStack(spacing: 3) {
            if isSelected {
                ProgressView()
                    .tint(GachaTheme.goldButtonText)
            } else {
                Text(price)
                    .font(.system(size: 18, weight: .heavy))
                    .fixedSize(horizontal: true, vertical: false)
                Text("購入")
                    .font(.system(size: 10, weight: .bold))
            }
        }
        .foregroundColor(GachaTheme.goldButtonText)
        .padding(.horizontal, 16)
        .frame(minWidth: 88, minHeight: 52)
        .background(GachaGoldButtonBackground(showsShine: false))
    }
}

// 既存のパッケージ表示も同じカードの外観を利用する。
struct CoinPurchasePackageCard: View {
    let package: CoinPurchaseView.CoinPackage

    var body: some View {
        CoinPackageCardContent(
            coinAmount: package.coins.formatted(),
            price: package.price,
            bonus: package.bonus,
            badge: package.isPopular ? "人気" : nil,
            isHighlighted: package.isPopular
        )
    }
}

#if DEBUG
struct CoinShopDesignPreview: View {
    var body: some View {
        ZStack {
            GachaTheme.background.ignoresSafeArea()
            CoinShopPanel(onClose: {}) {
                ForEach([7_500, 2_000, 500], id: \.self) { coins in
                    CoinPackageCard(packageInfo: CoinPackageInfo(
                        coins: coins,
                        price: coins == 7_500 ? "¥500" : coins == 2_000 ? "¥200" : "¥100"
                    ), onTap: {})
                }
            }
        }
    }
}

#Preview("コインショップ") {
    CoinShopDesignPreview()
}

#Preview("コインショップ・文字拡大") {
    CoinShopDesignPreview()
        .environment(\.dynamicTypeSize, .accessibility1)
}
#endif
