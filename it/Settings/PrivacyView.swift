//
//  PrivacyView.swift
//  BuildApp
//
//  Created by hashimo ryoya on 2023/04/27.
//

import SwiftUI

struct PrivacyView: View {
    @ObservedObject private var advertisingPrivacy = AdvertisingPrivacyCoordinator.shared
    @State private var privacyOptionsError: String?
    @AppStorage(ScreenPresence.preferenceKey) private var sharesScreen = true

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Group {
                    Text("プライバシーポリシー")
                        .font(.title)
                        .bold()
                        .padding(.top)
                    
                    Text("個人情報の利用目的")
                        .font(.title3)
                        .bold()
                        .padding(.top)
                    
                    Text("当サイトでは、お問い合わせや記事へのコメントの際、名前やメールアドレス等の個人情報を入力いただく場合がございます。 取得した個人情報は、お問い合わせに対する回答や必要な情報を電子メールなどでご連絡する場合に利用させていただくものであり、これらの目的以外では利用いたしません。")
                        .font(.body)
                }
                Group {

                    
                    Text("広告について")
                        .font(.title3)
                        .bold()
                        .padding(.top)
                    Text("本アプリでは、Google AdMobおよびメディエーションで連携するMeta Audience Networkを広告配信に利用します。広告の配信、効果測定、不正防止のため、端末情報、広告の表示・操作情報などを各事業者が取得・利用する場合があります。広告識別子を用いたトラッキングは、iOSの許可状況に従います。許可は端末の「設定」＞「プライバシーとセキュリティ」＞「トラッキング」から変更できます。")
                        .font(.body)
                    Link("Googleの広告に関するポリシー", destination: URL(string: "https://policies.google.com/technologies/ads")!)
                    Link("Metaのプライバシーポリシー", destination: URL(string: "https://www.facebook.com/privacy/policy/")!)

                    if advertisingPrivacy.isPrivacyOptionsRequired {
                        Button("広告のプライバシー設定を変更") {
                            advertisingPrivacy.presentPrivacyOptions { error in
                                privacyOptionsError = error == nil ? nil : "設定を開けませんでした。通信環境を確認して、もう一度お試しください。"
                            }
                        }
                        .disabled(advertisingPrivacy.isPresentingPrivacyOptions)
                        .accessibilityIdentifier("privacy.advertisingOptions")
                    }

                    if let privacyOptionsError {
                        Text(privacyOptionsError)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    
                    if QuestReplay.shared.isConfigured { ReplayConsentView() }

                    VStack(alignment: .leading, spacing: 12) {
                        Text("画面ごとの利用状況")
                            .font(.title3.bold())
                        Text("機能の改善のため、アプリの使用中に表示している画面の種類と更新時刻をFirebaseに送ります。人数が重複しないようにアカウントIDを使い、画面を移動すると情報を上書きします。アプリを閉じるか、送信をオフにすると削除します。回答や検索した内容は送りません。")
                        Toggle("画面の利用状況を送信", isOn: $sharesScreen)
                    }

                    Text("アクセス解析ツールについて")
                        .font(.title3)
                        .bold()
                        .padding(.top)
                    Text("当サイトでは、Googleによるアクセス解析ツール「Googleアナリティクス」を利用しています。 このGoogleアナリティクスはトラフィックデータの収集のためにクッキー（Cookie）を使用しております。 トラフィックデータは匿名で収集されており、個人を特定するものではありません。")
                        .font(.body)
                    
                    Text("免責事項")
                        .font(.title3)
                        .bold()
                        .padding(.top)
                    Text("当サイトからのリンクやバナーなどで移動したサイトで提供される情報、サービス等について一切の責任を負いません。 また当サイトのコンテンツ・情報について、できる限り正確な情報を提供するように努めておりますが、正確性や安全性を保証するものではありません。情報が古くなっていることもございます。 当サイトに掲載された内容によって生じた損害等の一切の責任を負いかねますのでご了承ください。")
                        .font(.body)
                    
                    Text("著作権について")
                        .font(.title3)
                        .bold()
                        .padding(.top)
                    Text("当サイトで掲載している文章や画像などにつきましては、無断転載することを禁止します。 当サイトは著作権や肖像権の侵害を目的としたものではありません。著作権や肖像権に関して問題がございましたら、お問い合わせフォームよりご連絡ください。迅速に対応いたします。")
                        .font(.body)
                    
                    Text("リンクについて")
                        .font(.title3)
                        .bold()
                        .padding(.top)
                    Text("当サイトは基本的にリンクフリーです。リンクを行う場合の許可や連絡は不要です。 ただし、インラインフレームの使用や画像の直リンクはご遠慮ください。")
                        .font(.body)
                }
            }
                .padding()
        }
        .questScreen(.privacy)
        .navigationBarTitle("プライバシーポリシー", displayMode: .inline)
        .appNavigationBackButton()
    }
}

struct PrivacyView_Previews: PreviewProvider {
    static var previews: some View {
        PrivacyView()
    }
}
