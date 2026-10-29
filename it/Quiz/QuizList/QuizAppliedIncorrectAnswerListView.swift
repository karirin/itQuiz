//
//  QuizIncorrectAnswerListView.swift
//  it
//
//  Created by hashimo ryoya on 2023/12/28.
//

import SwiftUI
import Firebase

struct QuizAppliedIncorrectAnswerListView: View {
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
                QuizView(quizzes: shuffledQuizList, quizLevel: .incorrectAppliedAnswer, authManager: authManager, audioManager: audioManager, isPresenting: $isPresenting, interstitial: sharedInterstitial)
            } else {
                SlimeFullScreenLoadingView()
            }
        }
        .onAppear {
            // ビューが表示された時にデータをフェッチする
            guard let userId = authManager.currentUserId else { return }
            fetchAppliedIncorrectAnswers(userId: userId) { quizList in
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
    
func fetchAppliedIncorrectAnswers(userId: String, completion: @escaping ([QuizQuestion]) -> Void) {
    let ref = Database.database().reference().child("IncorrectAppliedAnswers").child(userId)
    ref.observeSingleEvent(of: .value) { snapshot in
        let questions = snapshot.children.compactMap { child -> QuizQuestion? in
            guard let child = child as? DataSnapshot, let value = child.value as? [String: Any] else { return nil }
            return ReviewQuestionContentService.question(from: value, id: child.key, exam: "applied", reference: child.ref)
        }
        completion(questions)
    } withCancel: { _ in completion([]) }
}


struct QuizAppliedIncorrectAnswerListView_Previews: PreviewProvider {
    static var previews: some View {
        QuizAppliedIncorrectAnswerListView(isPresenting: .constant(false))
    }
}
