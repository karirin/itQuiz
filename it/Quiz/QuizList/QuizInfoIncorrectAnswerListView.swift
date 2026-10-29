//
//  QuizInfoIncorrectAnswerListView.swift
//  it
//
//  Created by Apple on 2024/03/10.
//

import SwiftUI
import Firebase

struct QuizInfoIncorrectAnswerListView: View {
    @Binding var isPresenting: Bool
    @State var shuffledQuizList: [QuizQuestion] = []
    @State var isDataLoaded = false // データロード状態の追跡

    private var authManager = AuthManager.shared
    private var audioManager = AudioManager.shared
    @StateObject var sharedInterstitial = Interstitial()
    
    init(isPresenting: Binding<Bool>) {
            self._isPresenting = isPresenting
            // 初期化処理...
        }

    var body: some View {
        VStack{
            if isDataLoaded {
                // データがロードされたらQuizViewを表示
                QuizView(quizzes: shuffledQuizList, quizLevel: .incorrectInfoAnswer, authManager: authManager, audioManager: audioManager, isPresenting: $isPresenting, interstitial: sharedInterstitial)
            } else {
                SlimeFullScreenLoadingView()
            }
        }
        .onAppear {
            // ビューが表示された時にデータをフェッチする
            guard let userId = authManager.currentUserId else { return }
            fetchInfoIncorrectAnswers(userId: userId) { quizList in
                self.shuffledQuizList = quizList.shuffled()
                print("self.shuffledQuizList")
//                print(self.shuffledQuizList)
                self.isDataLoaded = true // データロード完了
            }
//            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
//                self.isDataLoaded = true
//            }
        }
    }
    }
    
func fetchInfoIncorrectAnswers(userId: String, completion: @escaping ([QuizQuestion]) -> Void) {
    let ref = Database.database().reference().child("IncorrectInfoAnswers").child(userId)
    ref.observeSingleEvent(of: .value) { snapshot in
        let questions = snapshot.children.compactMap { child -> QuizQuestion? in
            guard let child = child as? DataSnapshot, let value = child.value as? [String: Any] else { return nil }
            return ReviewQuestionContentService.question(from: value, id: child.key, exam: "info", reference: child.ref)
        }
        completion(questions)
    } withCancel: { _ in completion([]) }
}


struct QuizInfoIncorrectAnswerListView_Previews: PreviewProvider {
    static var previews: some View {
        QuizInfoIncorrectAnswerListView(isPresenting: .constant(false))
    }
}
