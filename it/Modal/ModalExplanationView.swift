//
//  ModalExplanationView.swift
//  moneyQuiz
//
//  Created by hashimo ryoya on 2023/12/11.
//

import SwiftUI
import Firebase

struct ModalExplanationView: View {
        @Binding var isPresented: Bool
        @Binding var selectedAnswerIndex: Int?
        @ObservedObject var authManager = AuthManager.shared
        @State private var isContentView: Bool = false
        @State private var isDaily: Bool = false
    @Binding var showAlert: Bool
    @ObservedObject var audioManager:AudioManager
        var question: String
        var userAnswer: String
        var correctAnswer: String
        var explanation: String
        @Binding var currentQuizIndex: Int
        @Binding var userFlag: Int
        var pauseTimer: () -> Void
        var startTimer: () -> Void
        var reviewQuestionCount: Int? = nil
        var allowsHidingExplanation = true
        var continueTitle = "次の問題へ"
        var onContinue: (() -> Void)? = nil
        var onHideExplanation: (() -> Void)? = nil
        /// 渡すと「正解/不正解」の横にブックマークボタンを出す。
        var bookmarkQuestion: QuizQuestion? = nil
        @ObservedObject var bookmarkStore = QuestionBookmarkStore.shared
        var isCorrect: Bool? = nil
        var onReviewVideo: (() -> Void)? = nil
        
        var usesPracticeStyle = false
        var practiceCombo = 0

        var body: some View {
            ZStack {
                if usesPracticeStyle, let bookmarkQuestion, let selectedAnswerIndex {
                    PracticeExplanationCard(question: bookmarkQuestion, selectedIndex: selectedAnswerIndex,
                                            combo: practiceCombo, onContinue: advance, onHide: hideExplanation) {
                        bookmarkButton(for: bookmarkQuestion)
                    }
                } else {
                    standardExplanation
                }
            }
            .onAppear {
                pauseTimer()
                bookmarkStore.reloadIfUserChanged()
            }
        }

        private func advance() {
            generateHapticFeedback()
            if let onContinue {
                audioManager.playCancelSound()
                onContinue()
                return
            }
            currentQuizIndex += 1
            isPresented = false
            selectedAnswerIndex = nil
            startTimer()
            audioManager.playCancelSound()
        }

        private func hideExplanation() {
            generateHapticFeedback()
            userFlag = 1
            authManager.userFlag = 1
            if let userId = authManager.currentUserId {
                authManager.updateUserFlag(userId: userId, userFlag: 1)
            }
            audioManager.playCancelSound()
            if let onHideExplanation {
                onHideExplanation()
                return
            }
            currentQuizIndex += 1
            selectedAnswerIndex = nil
            startTimer()
            showAlert = true
            isPresented = false
        }

        private var standardExplanation: some View {
                    VStack(spacing: 15) {
                        if allowsHidingExplanation {
                            HStack{
                              Spacer()
                              VStack{
                                  
                                  Button(action: hideExplanation) {
                                      HStack{
                                          Image(systemName: "eye.slash")
                                              .foregroundColor(.black)
                                          Text("解説画面を非表示にする")
                                              .foregroundColor(.black)
                                      }
                                  }
                              }
                              .padding(15)
                              .background(Color.white)
                              .cornerRadius(20)
                              .shadow(radius: 10)
                              .padding(.trailing,15)
      //                        .padding(5)
                          }
                        }
                      VStack{
                        if let reviewQuestionCount {
                            ReviewQuestionProgressView(
                                questionIndex: currentQuizIndex,
                                questionCount: reviewQuestionCount
                            )
                        }
                        HStack{
                            if isCorrect ?? (userAnswer == correctAnswer) {
                                Circle()
                                    .stroke(style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                                    .opacity(0.7)
                                    .foregroundColor(.red)
                                    .frame(width: 25)
                                Text("正解")
                                    .font(.system(size:26))
                                    .foregroundColor(Color("fontGray"))
                            } else {
                                Image(systemName: "xmark")
                                    .resizable()
                                    .opacity(0.7)
                                    .foregroundColor(.blue)
                                    .frame(width: 25,height:25)
                                Text("不正解")
                                    .font(.system(size:26))
                                    .foregroundColor(Color("fontGray"))
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .overlay(alignment: .trailing) {
                            if let bookmarkQuestion {
                                bookmarkButton(for: bookmarkQuestion)
                            }
                        }
                        ScrollView {
                          VStack(spacing: 10) {
                        HStack{
                            Text(" ")
                                .background(.gray)
                                .frame(width:10,height: 20)
                            Text("問題内容")
                                .foregroundColor(Color("fontGray"))
                            Spacer()
                        }
                        HStack {
                            Text(question)
                                .foregroundColor(Color("fontGray"))
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer()
                        }
                        Spacer()
                            .frame(height:10)
                        HStack{
                            Text(" ")
                                .background(.gray)
                                .frame(width:10,height: 20)
                            Text("あなたの回答")
                                .foregroundColor(Color("fontGray"))
                            Spacer()
                        }
                        HStack {
                            Text("\(userAnswer)")
                                .foregroundColor(Color("fontGray"))
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer()
                        }
                        HStack{
                            Text(" ")
                                .background(.gray)
                                .frame(width:10,height: 20)
                            Text("正解")
                                .foregroundColor(Color("fontGray"))
                            Spacer()
                        }
                        HStack {
                            Text("\(correctAnswer)")
                                .foregroundColor(Color("fontGray"))
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer()
                        }
                        HStack{
                            Text(" ")
                                .background(.gray)
                                .frame(width:10,height: 20)
                            Text("解説")
                                .foregroundColor(Color("fontGray"))
                            Spacer()
                        }
                        HStack {
                                Text("\(explanation)")
                                    .foregroundColor(Color("fontGray"))
                                    .fixedSize(horizontal: false, vertical: true)
                            Spacer()
                        }
                          }
                        }
                        
                        if let onReviewVideo {
                            VideoPracticeActions(continueTitle: continueTitle,
                                                 continueIdentifier: "quiz.explanation.continue",
                                                 onReviewVideo: onReviewVideo, onContinue: advance)
                        } else {
                            HStack {
                                Spacer()
                                Button(action: advance) {
                                    Text(continueTitle)
                                        .padding()
                                        .foregroundColor(.black)
                                        .background(Color.white)
                                        .cornerRadius(8)
                                        .shadow(radius: 5)
                                }
                                .accessibilityIdentifier("quiz.explanation.continue")
                            }
                        }
                    }
                    .padding(20)
                    .background(Color.white)
                    .cornerRadius(20)
                    .shadow(radius: 10)
                    .padding()
                    }
                    .padding()
        }

        private func bookmarkButton(for question: QuizQuestion) -> some View {
            QuestionBookmarkButton(question: question, store: bookmarkStore,
                                   unselectedColor: Color("fontGray"))
            .accessibilityIdentifier("quiz.explanation.bookmark")
        }
    }
