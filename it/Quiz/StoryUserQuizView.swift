//
//  QuizView.swift main
//  it
//
//  Created by hashimo ryoya on 2023/09/16.
//

import SwiftUI
import AVFoundation
import Firebase

struct StoryUserQuizView: View {
    let quizzes: [QuizQuestion]
    let quizLevel: QuizLevel
    let backgroundName: String
    @State private var selectedAnswerIndex: Int? = nil
    @State private var currentQuizIndex: Int = 0
    @State private var showCompletionMessage: Bool = false
    @State private var showSubFlag: Bool = false
    @State private var remainingSeconds: Int = 30
    @State private var timer: Timer? = nil
    @State private var countdownTimer: Timer? = nil
    @State private var navigateToQuizResultView: Bool = false
    @ObservedObject var authManager : AuthManager
    @ObservedObject var viewModel : PositionViewModel
    @ObservedObject var audioManager : AudioManager
    @State private var showModal: Bool = false
    @State private var showTutorial: Bool = false
    @State private var quizResults: [QuizResult] = []
    @State private var answerCount: Int = 0
    @State private var incorrectCount: Int = 0
    @State private var incorrectAnswerCount: Int = 0
    @State private var correctAnswerCount: Int = 0
    @State private var leagueSessionId = UUID().uuidString
    @State private var hasLoggedLearningSetStart = false
    @State private var hasInitializedBattle = false
    @State private var isBattleReady = false
    @State private var isBattleVisible = false
    @State private var countdownValue: Int = 3
    @State private var showCountdown: Bool = false
    @State private var playerHP: Int = 100
    @State private var playerMaxHP: Int = 100
    @State private var monsterHP: Int = 100
    @State private var monsterUnderHP: Int = 30
    @State private var monsterAttack: Int = 30
    @State var showAlert: Bool = false
    @State private var userName: String = ""
    @State private var avator: [[String: Any]] = []
    @State private var monsterBackground: String = ""
    @State private var userMoney: Int = 0
    @State private var userHp: Int = 100
    @State private var userMaxHp: Int = 100
    @State private var userFlag: Int = 0
    @EnvironmentObject var appState: AppState
    @State private var avatarHp: Int = 100
    @State private var userAttack: Int = 30
    @State private var activeHelper: ActiveHelper?
    @State private var tutorialNum: Int = 0
    @State private var monsterType: Int = 0
    @State private var playerExperience: Int = 0
    @State private var playerMoney: Int = 0
    @State private var shakeEffect: Bool = false
    @State private var showAttackImage: Bool = false
    @State private var attackImpact: QuizAttackImpact?
    @State var showExplanationModal: Bool = false
    @State private var showMonsterDownImage: Bool = false
    @State private var showIncorrectBackground: Bool = false
    @State private var hasAnswered: Bool = false
    @Binding var isPresenting: Bool
    @State var showHomeModal: Bool = false
    @State private var isSoundOn: Bool = true
    @State private var showTutorial1 = true
    @State private var showTutorial2 = false
    @State private var showTutorial3 = false
    @State private var showTutorial4 = false
    @State private var buttonRect: CGRect = .zero
    @State private var buttonRect1: CGRect = .zero
    @State private var buttonRect2: CGRect = .zero
    @State private var buttonRect3: CGRect = .zero
    @State private var bubbleHeight: CGFloat = 0.0
    @State private var startTime = Date()
    @State private var endTime: Date?
    @State private var elapsedTime: TimeInterval?
    @State private var navigateToQuizResult = false
    @State private var victoryFlag = false
    @ObservedObject var interstitial: Interstitial
    @State private var rewardFlag: Int = 0
    @Environment(\.presentationMode) var presentationMode
    var user: User
    @State private var hasHandledCompletion = false
    
    var currentQuiz: QuizQuestion {
        guard quizzes.indices.contains(currentQuizIndex) else {
            return QuizQuestion(
                question: "問題を読み込めませんでした",
                choices: ["終了する"],
                correctAnswerIndex: 0,
                explanation: "問題データの読み込みに失敗しました。"
            )
        }
        return quizzes[currentQuizIndex]
    }
    
    var body: some View {
        NavigationStack{
        ZStack{
            Image("\(backgroundName)")
                 .resizable()
                 .edgesIgnoringSafeArea(.all)
            GeometryReader { geometry in
            let layout = QuizBattleLayoutMetrics(availableHeight: geometry.size.height, isPad: isIPad())
            VStack(spacing: 8) {
                HStack{
                    Button(action: { 
                        generateHapticFeedback()
                        showHomeModal.toggle()
                        audioManager.playSound()
                    }) {
                        ZStack {
                            Circle()
                                .fill(Color.white)
                                .frame(width: 52, height: 52)
                                .shadow(color: .black.opacity(0.15), radius: 8, x: 0, y: 4)

                            Image(systemName: "gearshape.fill")
                                .font(.system(size: 22, weight: .semibold))
                                .foregroundColor(Color("fontGray"))
                        }
                    }
                    .padding(.leading)
                    .foregroundColor(.gray)
                    Spacer()
                    TimerView(remainingSeconds: $remainingSeconds)
                        .background(GeometryReader { geometry in
                            Color.clear.preference(key: ViewPositionKey3.self, value: [geometry.frame(in: .global)])
                        })
                }
                .padding(.trailing)
                .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 8) {
                    Spacer(minLength: 0)
                    // 学習モード(QuizView)と同じ問題カード。○/×マークはカード内で描画される
                    QuestionCardView(
                        question: currentQuiz.question,
                        selectedAnswerIndex: selectedAnswerIndex,
                        correctAnswerIndex: currentQuiz.correctAnswerIndex,
                        maximumHeight: layout.questionMaximumHeight
                    )
                    .background(GeometryReader { geometry in
                        Color.clear.preference(key: ViewPositionKey0.self, value: [geometry.frame(in: .global)])
                    })
                    .padding(.horizontal, 16)
                    Spacer(minLength: 0)
                    ZStack{
                        VStack() {
                            ZStack{
                                ZStack{
                                    QuizMonsterImpactView(
                                        imageName: user.avatars.first?["name"] as? String ?? "",
                                        width: layout.monsterSize,
                                        impact: attackImpact
                                    )
                                    // 敵キャラを倒した
                                    if showMonsterDownImage && monsterHP <= 0 {
                                        Image("倒す")
                                            .resizable()
                                            .scaledToFit()
                                            .frame(height:80)
                                    }
                                }
                                
                            }
                        }
                    }
                    .frame(height: layout.monsterSize)
                    if quizLevel != .incorrectAnswer && quizLevel != .incorrectITAnswer && quizLevel != .incorrectInfoAnswer && quizLevel != .incorrectAppliedAnswer {
                        ZStack{
                            VStack{
                                HStack{
                                    ProgressBar3(value: Double(monsterHP), maxValue: Double(monsterUnderHP), color: Color("hpMonsterColor"))
                                        .frame(height: 20)
                                    Text("\(monsterHP)/\(monsterUnderHP)")
                                        .padding(.horizontal,10)
                                        .padding(.vertical, 3)
                                        .foregroundColor(Color(.white))
                                        .background(Color.black.opacity(0.5))
                                        .cornerRadius(30)
                                }
                                .padding(.horizontal)
                                    HStack{
                                        Image(avator.isEmpty ? "defaultIcon" : (avator.first?["name"] as? String) ?? "")
                                            .resizable()
                                            .scaledToFit()
                                            .frame(height:30)
                                        ProgressBar3(value: Double(playerHP), maxValue: Double(self.userMaxHp), color: Color("hpUserColor"))
                                            .frame(height: 20)
                                        Text("\(playerHP)/\(self.userMaxHp)")
                                            .padding(.horizontal,10)
                                            .padding(.vertical, 3)
                                            .foregroundColor(Color(.white))
                                            .background(Color.black.opacity(0.5))
                                            .cornerRadius(30)
                                    }
                                    .padding(.horizontal)
                                    if let activeHelper {
                                        HStack(spacing: 6) {
                                            Image(activeHelper.avatarName)
                                                .resizable()
                                                .scaledToFit()
                                                .frame(width: 24, height: 24)
                                            Text("\(activeHelper.ownerName)の助っ人と共闘中（攻撃+\(activeHelper.attackBonus)）")
                                                .font(.system(size: 11, weight: .medium))
                                        }
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .background(Color.pink.opacity(0.85))
                                        .cornerRadius(20)
                                        .padding(.horizontal)
                                    }
                                }

                            // 味方がダメージをくらう
                            if let selected = selectedAnswerIndex, selected != currentQuiz.correctAnswerIndex {
                                if showAttackImage{
                                    //                                    Image("\(quizLevel)MonsterAttack\(monsterType)")
                                    Image("beginnerMonsterAttack\(monsterType)")
                                        .resizable()
                                        .scaledToFit()
                                        .frame(height:90)
                                        .padding(.bottom, -30)
                                }
                            }
                        }
                        .background(GeometryReader { geometry in
                            Color.clear.preference(key: ViewPositionKey2.self, value: [geometry.frame(in: .global)])
                        })
                    } else {
                        HStack {
                            VStack{
                                Text("問題数")
                                Text("\(incorrectCount)")
                                    .font(.system(size: 24))
                            }
                            .foregroundColor(Color("fontGray"))
                            ProgressBar3(value: Double(incorrectCount), maxValue: Double(self.incorrectAnswerCount), color: Color("loading"))
                                .frame(height: 20)
                        }
                        .padding()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                QuizAnswerScrollView(questionIndex: currentQuizIndex) {
                    VStack(spacing: 0) {
                        
                        AnswerSelectionView(choices: currentQuiz.choices, correctAnswerIndex: hasAnswered ? currentQuiz.correctAnswerIndex : nil) { index in
                            answerSelectionAction(index: index)
                        }
                        .disabled(!isBattleReady || showCompletionMessage)
        .onAppear{
            
            showTutorial = true
        }
                        .frame(maxWidth: .infinity)
                        .shadow(radius: 1)
                        .background(GeometryReader { geometry in
                            Color.clear.preference(key: ViewPositionKey1.self, value: [geometry.frame(in: .global)])
                        })
                        
                        
                        if showCompletionMessage {
                            // QuizView.swift
                            if quizLevel == .timeBeginner {
                                
                                EmptyView()
                            }else{
                                EmptyView()
                            }
                            
                        }
                    }
                                        }
                    .frame(height: layout.answerHeight)
                    .padding(.bottom, 8)
                    
                    .sheet(isPresented: $showModal) {
                        ExperienceModalView(showModal: $showModal, addedExperience: 10, addedMoney: 10, authManager: authManager)
                    }
            }
            .background(showIncorrectBackground ? Color(.red).opacity(0.1) : Color(.white).opacity(0))
            .onPreferenceChange(ViewPositionKey0.self) { positions in
                self.buttonRect = positions.first ?? .zero
            }
            .onPreferenceChange(ViewPositionKey1.self) { positions in
                self.buttonRect1 = positions.first ?? .zero
            }
            .onPreferenceChange(ViewPositionKey2.self) { positions in
                self.buttonRect2 = positions.first ?? .zero
            }
            .onPreferenceChange(ViewPositionKey3.self) { positions in
                self.buttonRect3 = positions.first ?? .zero
            }
            }
            if showExplanationModal {
                ZStack {
                    Color.black.opacity(0.7).edgesIgnoringSafeArea(.all)
                    if let selectedIndex = selectedAnswerIndex, selectedIndex < currentQuiz.choices.count {
                        ModalExplanationView(
                            isPresented: $showExplanationModal,
                            selectedAnswerIndex: $selectedAnswerIndex, showAlert: $showAlert, audioManager: audioManager , question: currentQuiz.question, userAnswer: currentQuiz.choices[selectedIndex],
                            correctAnswer: currentQuiz.choices.indices.contains(currentQuiz.correctAnswerIndex) ? currentQuiz.choices[currentQuiz.correctAnswerIndex] : "",
                            explanation: currentQuiz.explanation, currentQuizIndex: $currentQuizIndex,
                            userFlag: $userFlag, pauseTimer:pauseTimer, startTimer: startTimer,
                            bookmarkQuestion: currentQuiz
                        )
                    }else{
                        ModalReturnView(
                        isPresented: $showExplanationModal, pauseTimer:pauseTimer, startTimer: startTimer)
                    }
                }
            }
            if showHomeModal {
                ZStack {
                    Color.black.opacity(0.7)
                        .edgesIgnoringSafeArea(.all)
                    ModalView(isSoundOn: $isSoundOn, isPresented: $showHomeModal, isPresenting: $isPresenting, audioManager: audioManager, showHomeModal: $showHomeModal,tutorialNum: $tutorialNum,pauseTimer:pauseTimer,resumeTimer: resumeTimer, userFlag: $userFlag)
                }
            }
            if showSubFlag {
                ZStack {
                    Color.black.opacity(0.7)
                        .edgesIgnoringSafeArea(.all)
                    SubModalView(isSoundOn: $isSoundOn, isPresented: $showSubFlag, isPresenting: $isPresenting, audioManager: audioManager, showHomeModal: $showHomeModal,pauseTimer:pauseTimer,resumeTimer: resumeTimer, userFlag: $userFlag)
                }
            }

// MARK: - Quiz Tutorial Overlays(学習モードと同じ)
            if tutorialNum == 4 && showTutorial == true {
                quizTutorialOverlay(
                    spotlightRect: buttonRect,
                    cornerRadius: 16,
                    stepNumber: 4,
                    icon: "doc.text.fill",
                    title: "問題が出題されます",
                    description: "ここに問題文が表示されます",
                    accentColors: [Color(hex: "667eea"), Color(hex: "764ba2")],
                    messagePlacement: .below
                )
            }
            if tutorialNum == 5 && showTutorial == true {
                quizTutorialOverlay(
                    spotlightRect: buttonRect1,
                    cornerRadius: 20,
                    stepNumber: 5,
                    icon: "hand.tap.fill",
                    title: "選択肢をタップ",
                    description: "正解と思うものを選んでください",
                    accentColors: [Color(hex: "11998e"), Color(hex: "38ef7d")],
                    messagePlacement: .above
                )
            }
            if tutorialNum == 6 && showTutorial == true {
                quizTutorialOverlay(
                    spotlightRect: buttonRect2,
                    cornerRadius: 16,
                    stepNumber: 6,
                    icon: "heart.fill",
                    title: "バトルのルール",
                    description: "正解で敵にダメージ、不正解で自分がダメージ\nHPが0になるとゲームオーバーです",
                    accentColors: [Color(hex: "fa709a"), Color(hex: "fee140")],
                    messagePlacement: .below
                )
            }
            if tutorialNum == 7 && showTutorial == true {
                quizTutorialOverlay(
                    spotlightRect: buttonRect3,
                    cornerRadius: 30,
                    stepNumber: 7,
                    icon: "timer",
                    title: "制限時間に注意",
                    description: "時間切れになると自分がダメージを受けます",
                    accentColors: [Color(hex: "f093fb"), Color(hex: "f5576c")],
                    messagePlacement: .below
                )
            }
           
            if showCountdown {
                   ZStack {
                       // 背景
                       Color.black.opacity(0.7)
                           .edgesIgnoringSafeArea(.all)
                       // カウントダウンの数字
                       Text("\(countdownValue)")
                           .font(.system(size: 100))
                           .foregroundColor(.white)
                           .bold()
                   }
               }
            NavigationLink(
                "",
                destination: StoryQuizResultView(
                    results: quizResults,
                    authManager: authManager,
                    isPresenting: $isPresenting,
                    navigateToQuizResultView: $navigateToQuizResultView,
                    playerExperience: playerExperience,
                    playerMoney: playerMoney,
                    itemRewards: [],
                    elapsedTime: quizLevel == .timeBeginner ? self.elapsedTime ?? 0 : 0,
                    quizLevel: quizLevel,
                    victoryFlag: $victoryFlag,
                    isUserStoryFlag: .constant(true),
                    viewModel: viewModel,
                    interstitial: interstitial
                )
                .navigationBarBackButtonHidden(true),
                isActive: $navigateToQuizResultView
            )
	    }
        .fontWeight(.bold)
        .onTapGesture {
//                audioManager.playSound()
            if showCountdown == false {
                if tutorialNum == 4 {
                    tutorialNum = 5
                    authManager.updateTutorialNum(userId: authManager.currentUserId ?? "", tutorialNum: 5) { success in
                    }
                } else if tutorialNum == 5 {
                    tutorialNum = 6
                    authManager.updateTutorialNum(userId: authManager.currentUserId ?? "", tutorialNum: 6) { success in
                    }
                } else if tutorialNum == 6 {
                    tutorialNum = 7
                    authManager.updateTutorialNum(userId: authManager.currentUserId ?? "", tutorialNum: 7) { success in
                    }
                } else if tutorialNum == 7 {
                    resumeTimer()
                    tutorialNum = 0
                    authManager.updateTutorialNum(userId: authManager.currentUserId ?? "", tutorialNum: 0) { success in
                    }
                }
            }
        }
        .onAppear {
            isBattleVisible = true
            // 全画面広告の終了などで再表示されても、終了した戦闘は再開しない。
            if showCompletionMessage {
                if isPresenting {
                    navigateToQuizResultView = true
                }
                return
            }
            if !hasLoggedLearningSetStart {
                InterstitialOpportunityCoordinator.shared.logLearningSetStart(
                    surface: "story_user_quiz",
                    quizLevel: quizLevel
                )
                hasLoggedLearningSetStart = true
            }
            if appState.shouldShowAds {
                interstitial.preloadIfNeeded()
            }
//            print("user:\(user)")
//            Image("\(user.avatars.first?["name"] as? String ?? "")")
//                print("interstitial.interstitialAdLoaded:\(interstitial.interstitialAdLoaded)")
//                if !interstitial.interstitialAdLoaded {
//                    print("onAppear interstitial.interstitialAdLoaded")
//                    interstitial.presentInterstitial()
//                }
            if hasInitializedBattle {
                if isBattleReady && !showCompletionMessage && !hasAnswered &&
                    !showExplanationModal && !showHomeModal && !showSubFlag && tutorialNum == 0 {
                    resumeTimer()
                }
                return
            }
            hasInitializedBattle = true
            startCountdown()
            self.monsterType = 1 // すぐに1に戻す
            authManager.fetchUserInfo { (name, avatar, money, hp, attack, tutorialNum) in
                self.userName = name ?? ""
                self.avator = avatar ?? [[String: Any]]()
                self.userMoney = money ?? 0
                self.userHp = hp ?? 100
                self.userAttack = attack ?? 20
                self.tutorialNum = tutorialNum ?? 0
                if let additionalAttack = self.avator.first?["attack"] as? Int {
                    self.userAttack = self.userAttack + additionalAttack
                }
                if let additionalHealth = self.avator.first?["health"] as? Int {
                    self.userMaxHp = self.userHp + additionalHealth
                }
                if let additionalHealth = self.avator.first?["health"] as? Int {
                    self.playerHP = self.userHp + additionalHealth
                } else {
                    self.playerHP = self.userHp
                }
                if let helper = FriendManager.shared.consumeActiveHelperIfNeeded() {
                    self.userAttack += helper.attackBonus
                    self.activeHelper = helper
                }
                monsterHP = (user.avatars.first?["health"] as? Int ?? 0) + self.userHp
                monsterUnderHP = monsterHP
                monsterAttack = (user.avatars.first?["attack"] as? Int ?? 0) + self.userAttack
                self.isBattleReady = true
                if self.tutorialNum == 0 {
//                        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                        startTimer() // Viewが表示されたときにタイマーを開始
//                        }
                }
                if self.tutorialNum == 2 {
                    authManager.updateTutorialNum(userId: authManager.currentUserId ?? "", tutorialNum: 0) { success in
                        // データベースのアップデートが成功したかどうかをハンドリング
                    }
                }
            }
            self.startTime = Date()
            authManager.fetchUserRewardFlag()
            
            if let userId = authManager.currentUserId {
                if quizLevel == .incorrectITAnswer {
                    fetchNumberOfIncorrectITAnswers(userId: userId) { count in
                        self.incorrectAnswerCount = count
                        incorrectCount = count
                    }
                    userAttack = 0
                } else if quizLevel == .incorrectInfoAnswer {
                    fetchNumberOfIncorrectInfoAnswers(userId: userId) { count in
                        self.incorrectAnswerCount = count
                        incorrectCount = count
                    }
                    userAttack = 0
                } else if quizLevel == .incorrectAppliedAnswer {
                    fetchNumberOfIncorrectAppliedAnswers(userId: userId) { count in
                        self.incorrectAnswerCount = count
                        incorrectCount = count
                    }
                    userAttack = 0
                } else if quizLevel == .incorrectAnswer {
                    fetchNumberOfIncorrectAnswers(userId: userId) { count in
                        self.incorrectAnswerCount = count
                        incorrectCount = count
                    }
                    userAttack = 0
                }
            }
            
//                fetchNumberOfIncorrectAnswers(userId: authManager.currentUserId!) { count in
//                self.incorrectAnswerCount = count
//                incorrectCount = count
//                }
            if quizLevel == .incorrectAnswer {
            userAttack = 0
            }
            authManager.fetchUserFlag()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                userFlag = authManager.userFlag
            }            }
        .onDisappear {
            isBattleVisible = false
            attackImpact = nil
            timer?.invalidate()
            countdownTimer?.invalidate()
        }
        .alert(isPresented: $showAlert) {
              Alert(
                  title: Text("通知"),
                  message: Text("設定画面で切り替える事ができます"),
                  dismissButton: .default(Text("OK"), action: {
//                        isPresented = false
                      startTimer()
                      selectedAnswerIndex = nil
                  })
              )
          }
        .onChange(of: userFlag) { flag in
//                          print("onchange userFlag:\(userFlag)")
      //                userFlag = authManager.userFlag
                  }
        .onChange(of: selectedAnswerIndex) { newValue in
            if let selected = newValue, selected != currentQuiz.correctAnswerIndex {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    self.showIncorrectBackground = true
                }
            } else {
                self.showIncorrectBackground = false
            }
        }
        .onChange(of: showCompletionMessage) { newValue in
            guard newValue, !hasHandledCompletion else { return }
            hasHandledCompletion = true
            timer?.invalidate()
            countdownTimer?.invalidate()

            victoryFlag = monsterHP <= 0 && playerHP > 0
            if !victoryFlag {
                playerExperience = 5
                playerMoney = 5
            }
            persistQuizStatsIfPossible()

            if !victoryFlag {
                authManager.addRankMatchPoints(for: user.id, points: 10, onSuccess: {
                    print("@@@@@@@@@@@@@@@@@@@@@@@1")
                }, onFailure: { error in
                })
                if let currentUserId = authManager.currentUserId {
                    authManager.subtractRankMatchPoints(for: currentUserId, points: 10, onSuccess: {
                        print("@@@@@@@@@@@@@@@@@@@@@@@2")
                    }, onFailure: { error in
                    })
                }
//                DispatchQueue.global(qos: .background).async {
//                    authManager.addExperience(points: 5, onSuccess: {
//                        // 成功した時の処理をここに書きます
//                    }, onFailure: { error in
//                        // 失敗した時の処理をここに書きます。`error`は失敗の原因を示す情報が含まれている可能性があります。
//                    })
//                    authManager.addMoney(amount: 5)
//                    
//                    DispatchQueue.main.async {
//                    }
//                }
            } else {
                DispatchQueue.global(qos: .background).async {
                    print("userId:\(user.id)")
                    if let currentUserId = authManager.currentUserId {
                        authManager.addRankMatchPoints(for: currentUserId, points: 10, onSuccess: {
                            print("@@@@@@@@@@@@@@@@@@@@@@@3")
                        }, onFailure: { error in
                        })
                    }
                authManager.subtractRankMatchPoints(for: user.id, points: 10, onSuccess: {
                    print("@@@@@@@@@@@@@@@@@@@@@@@4")
                    }, onFailure: { error in
                    })
//                    authManager.addExperience(points: playerExperience * authManager.rewardFlag, onSuccess: {
////                            print("addExperience \(authManager.rewardFlag)")
//                    }, onFailure: { error in
//                        // 失敗した時の処理をここに書きます。`error`は失敗の原因を示す情報が含まれている可能性があります。
//                    })
//                    authManager.addMoney(amount: playerMoney * authManager.rewardFlag)
//                    DispatchQueue.main.async {
//                        // ここでUIの更新を行います。
//                    }
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                showModal = false
                navigateToQuizResultView = true
            }
        }
    }
//            .navigationViewStyle(StackNavigationViewStyle())
        .navigationBarBackButtonHidden(true)

}
}
struct StoryUserQuizView_Previews: PreviewProvider {
    static var previews: some View {
        @State var selectedUser = User(id: "1", userName: "SampleUser", level: 1, experience: 100, avatars: [
            [
                "name": "ネッキー",
                "attack": 10,
                "health": 20,
                "usedFlag": 1,
                "count": 1
            ]
        ], userMoney: 1000, userHp: 100, userAttack: 20, userFlag: 0, adminFlag: 0, rankMatchPoint: 100, rank: 1)
        
        StoryUserQuizListView(isPresenting: .constant(false), viewModel: PositionViewModel.shared, user: selectedUser, backgroundName: "ダンジョン背景1")
    }
}

extension StoryUserQuizView {
    func pauseTimer() {
        timer?.invalidate()
    }

    func resumeTimer() {
        guard isBattleVisible, isBattleReady, !showCompletionMessage else { return }
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { timer in
            if remainingSeconds > 0 {
                remainingSeconds -= 1
            } else {
                timer.invalidate()
                playerHP -= monsterAttack
                moveToNextQuiz()
            }
        }
    }

    func startCountdown() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            countdownTimer?.invalidate()
            countdownTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { timer in
                if countdownValue > 1 {
                    countdownValue -= 1
                } else {
                    timer.invalidate()
                    countdownTimer = nil
                    showCountdown = false
                    if tutorialNum != 3 {
                        startTimer()
                    }
                }
            }
        }
    }

    func fetchNumberOfIncorrectAnswers(userId: String, completion: @escaping (Int) -> Void) {
        fetchIncorrectAnswerCount(path: "IncorrectAnswers", userId: userId, completion: completion)
    }

    func fetchNumberOfIncorrectITAnswers(userId: String, completion: @escaping (Int) -> Void) {
        fetchIncorrectAnswerCount(path: "IncorrectITAnswers", userId: userId, completion: completion)
    }

    func fetchNumberOfIncorrectInfoAnswers(userId: String, completion: @escaping (Int) -> Void) {
        fetchIncorrectAnswerCount(path: "IncorrectInfoAnswers", userId: userId, completion: completion)
    }

    func fetchNumberOfIncorrectAppliedAnswers(userId: String, completion: @escaping (Int) -> Void) {
        fetchIncorrectAnswerCount(path: "IncorrectAppliedAnswers", userId: userId, completion: completion)
    }

    func startTimer() {
        guard isBattleVisible, isBattleReady, !showCompletionMessage else { return }
        timer?.invalidate()
        remainingSeconds = currentQuiz.recommendedTimeLimit
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { timer in
            if remainingSeconds > 0 {
                remainingSeconds -= 1
            } else {
                timer.invalidate()
                playerHP -= monsterAttack
                moveToNextQuiz()
            }
        }
    }

    func moveToNextQuiz() {
        guard !showCompletionMessage else { return }
        guard quizzes.indices.contains(currentQuizIndex) else {
            showCompletionMessage = true
            timer?.invalidate()
            countdownTimer?.invalidate()
            return
        }

        if monsterHP <= 0 {
            showCompletionMessage = true
            timer?.invalidate()
            countdownTimer?.invalidate()
        } else if playerHP <= 0 {
            showCompletionMessage = true
            timer?.invalidate()
            countdownTimer?.invalidate()
            playerExperience = 5
            playerMoney = 5
        } else if remainingSeconds == 0 {
            if currentQuizIndex + 1 < quizzes.count {
                currentQuizIndex += 1
                selectedAnswerIndex = nil
                startTimer()
                hasAnswered = false
            } else {
                showCompletionMessage = true
                timer?.invalidate()
                countdownTimer?.invalidate()
            }
        } else if currentQuizIndex + 1 < quizzes.count {
            if userFlag == 0 {
                showExplanationModal = true
            } else {
                currentQuizIndex += 1
                selectedAnswerIndex = nil
                startTimer()
            }
            hasAnswered = false
        } else {
            showCompletionMessage = true
            timer?.invalidate()
            countdownTimer?.invalidate()
        }
    }

    // MARK: - Quiz Tutorial Overlay Builder(学習モードと同じ)
    enum TutorialMessagePlacement {
        case above, below
    }

    @ViewBuilder
    private func quizTutorialOverlay(
        spotlightRect: CGRect,
        cornerRadius: CGFloat,
        stepNumber: Int,
        icon: String,
        title: String,
        description: String,
        accentColors: [Color],
        messagePlacement: TutorialMessagePlacement
    ) -> some View {
        TutorialSpotlight(
            spotlight: spotlightRect,
            cornerRadius: cornerRadius,
            step: stepNumber,
            icon: icon,
            title: title,
            message: description,
            accent: accentColors,
            placement: messagePlacement == .below ? .below : .above,
            onSkip: {
                generateHapticFeedback()
                tutorialNum = 0
                authManager.updateTutorialNum(userId: authManager.currentUserId ?? "", tutorialNum: 0) { _ in }
            }
        )
    }

    func answerSelectionAction(index: Int) {
        guard isBattleReady, !showCompletionMessage, !hasAnswered, quizzes.indices.contains(currentQuizIndex) else { return }

        selectedAnswerIndex = index
        timer?.invalidate()

        let isAnswerCorrect = selectedAnswerIndex == currentQuiz.correctAnswerIndex
        authManager.recordAnswer(isCorrect: isAnswerCorrect)
        if isAnswerCorrect {
            let boostedAttack = max(Int((Double(userAttack) * viewModel.consumeAttackBoostMultiplier()).rounded()), userAttack)
            audioManager.playCorrectSound()
            DispatchQueue.main.asyncAfter(deadline: .now() + QuizAttackImpact.delay) {
                audioManager.playAttackSound()
                correctAnswerCount += 1
                incorrectCount -= 1
                answerCount += 1
                var displayedDamage: Int?
                if quizLevel != .incorrectAnswer && quizLevel != .incorrectITAnswer && quizLevel != .incorrectInfoAnswer && quizLevel != .incorrectAppliedAnswer {
                    monsterHP -= boostedAttack
                    displayedDamage = boostedAttack
                }
                let impact = QuizAttackImpact(
                    damage: displayedDamage,
                    isBoosted: boostedAttack > userAttack,
                    sequence: correctAnswerCount
                )
                attackImpact = impact
                impact.playHaptic()
                GuildManager.shared.attackRaidBossIfPossible(damage: boostedAttack)
                if monsterHP <= 0 {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        audioManager.playDownSound()
                        showMonsterDownImage = true
                    }
                } else if playerHP <= 0 {
                    showCompletionMessage = true
                    timer?.invalidate()
                }
            }

            if quizLevel.isLocalIncorrectReview, let userId = authManager.currentUserId {
                LocalIncorrectAnswerStore.remove(
                    userId: userId,
                    category: quizLevel.localReviewCategory,
                    matching: currentQuiz
                )
            }

            if let userId = authManager.currentUserId, let questionId = currentQuiz.id {
                switch quizLevel {
                case .incorrectITAnswer:
                    removeCorrectITAnswer(for: userId, questionId: questionId)
                case .incorrectInfoAnswer:
                    removeCorrectInfoAnswer(for: userId, questionId: questionId)
                case .incorrectAppliedAnswer:
                    removeCorrectAppliedAnswer(for: userId, questionId: questionId)
                case .incorrectAnswer:
                    removeCorrectAnswer(for: userId, questionId: questionId)
                default:
                    break
                }
            }

            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                moveToNextQuiz()
                showMonsterDownImage = false
                if monsterHP <= 0 && !showCompletionMessage {
                    monsterType += 1
                }
            }
        } else {
            if quizLevel != .incorrectAnswer,
               !quizLevel.isLocalIncorrectReview,
               let userId = authManager.currentUserId {
                let incorrectAnswer = IncorrectAnswer(
                    userId: userId,
                    quizQuestion: currentQuiz.question,
                    choices: currentQuiz.choices,
                    correctAnswerIndex: currentQuiz.correctAnswerIndex,
                    explanation: currentQuiz.explanation,
                    sourceQuizLevel: quizLevel.description
                )
                let saveResult = LocalIncorrectAnswerStore.save(incorrectAnswer, quizLevel: quizLevel)
                ReviewAnalytics.logMistakeSave(result: saveResult, quizLevel: quizLevel)

                if appState.isSubscribed {
                    saveIncorrectAnswerIfNeeded(incorrectAnswer)
                }
            }

            answerCount += 1
            audioManager.playUnCorrectSound()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                audioManager.playMonsterAttackSound()
                playerHP -= monsterAttack
                showAttackImage = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                moveToNextQuiz()
            }
        }

        let result = QuizResult(
            question: currentQuiz.question,
            userAnswer: currentQuiz.choices[index],
            correctAnswer: currentQuiz.choices[currentQuiz.correctAnswerIndex],
            explanation: currentQuiz.explanation,
            isCorrect: isAnswerCorrect
        )
        quizResults.append(result)
        showAttackImage = false
        hasAnswered = true
    }

    func saveIncorrectAnswer(_ answer: IncorrectAnswer) {
        ReviewScheduleService.saveIncorrectAnswer(answer)
    }

    func saveIncorrectITAnswer(_ answer: IncorrectAnswer) {
        saveIncorrectAnswer(answer, at: "IncorrectITAnswers")
    }

    func saveIncorrectInfoAnswer(_ answer: IncorrectAnswer) {
        saveIncorrectAnswer(answer, at: "IncorrectInfoAnswers")
    }

    func saveIncorrectAppliedAnswer(_ answer: IncorrectAnswer) {
        saveIncorrectAnswer(answer, at: "IncorrectAppliedAnswers")
    }

    func removeCorrectAnswer(for userId: String, questionId: String) {
        removeCorrectAnswer(at: "IncorrectAnswers", userId: userId, questionId: questionId)
    }

    func removeCorrectITAnswer(for userId: String, questionId: String) {
        removeCorrectAnswer(at: "IncorrectITAnswers", userId: userId, questionId: questionId)
    }

    func removeCorrectInfoAnswer(for userId: String, questionId: String) {
        removeCorrectAnswer(at: "IncorrectInfoAnswers", userId: userId, questionId: questionId)
    }

    func removeCorrectAppliedAnswer(for userId: String, questionId: String) {
        removeCorrectAnswer(at: "IncorrectAppliedAnswers", userId: userId, questionId: questionId)
    }

    private func fetchIncorrectAnswerCount(path: String, userId: String, completion: @escaping (Int) -> Void) {
        let ref = Database.database().reference().child(path).child(userId)
        ref.observeSingleEvent(of: .value) { snapshot in
            completion(Int(snapshot.childrenCount))
        }
    }

    private func persistQuizStatsIfPossible() {
        guard let userId = authManager.currentUserId else { return }
        RateManager.shared.updateQuizData(userId: userId, quizType: quizLevel, newCorrectAnswers: correctAnswerCount, newTotalAnswers: answerCount)
        RateManager.shared.updateAnswerData(userId: userId, quizType: quizLevel, newTotalAnswers: answerCount)
        WeeklyLeagueService.shared.recordQuizResult(
            userId: userId,
            context: WeeklyLeagueQuizContext(
                results: quizResults,
                quizLevel: quizLevel,
                didClear: victoryFlag
            ),
            sessionId: leagueSessionId
        )
    }

    private func saveIncorrectAnswerIfNeeded(_ answer: IncorrectAnswer) {
        guard quizLevel != .incorrectAnswer,
              quizLevel != .incorrectITAnswer,
              quizLevel != .incorrectInfoAnswer,
              quizLevel != .incorrectAppliedAnswer,
              quizLevel != .incorrectESAnswer,
              quizLevel != .incorrectITStrategyAnswer else {
            return
        }

        switch quizLevel {
        case .itBasic, .itStrategy, .itTechnology, .itManagement:
            saveIncorrectITAnswer(answer)
        case .infoBasic, .infoStrategy, .infoTechnology, .infoManagement:
            saveIncorrectInfoAnswer(answer)
        case .appliedBasic, .appliedStrategy, .appliedTechnology, .appliedManagement:
            saveIncorrectAppliedAnswer(answer)
        case .computerSystem, .softHard, .netwarkTusin, .ESsecurity:
            saveIncorrectAnswer(answer, at: "IncorrectESAnswers")
        case .kikaku, .sekkei, .kaihatu, .unyouhoshu:
            saveIncorrectAnswer(answer, at: "IncorrectITStrategyAnswers")
        default:
            saveIncorrectAnswer(answer)
        }
        if quizLevel.localReviewCategory != .general {
            ReviewScheduleService.syncLocalReview(QuizQuestion(question: answer.quizQuestion, choices: answer.choices,
                correctAnswerIndex: answer.correctAnswerIndex, explanation: answer.explanation,
                sourceQuizLevel: answer.sourceQuizLevel), userId: answer.userId, subscribed: true)
        }
    }

    private func saveIncorrectAnswer(_ answer: IncorrectAnswer, at path: String) {
        let ref = Database.database().reference().child(path).child(answer.userId).childByAutoId()
        ref.setValue([
            "quizQuestion": answer.quizQuestion,
            "choices": answer.choices,
            "correctAnswerIndex": answer.correctAnswerIndex,
            "explanation": answer.explanation,
        ])
    }

    private func removeCorrectAnswer(at path: String, userId: String, questionId: String) {
        let ref = Database.database().reference().child(path).child(userId).child(questionId)
        ref.removeValue { error, _ in
            if let error = error {
                print("Error removing correct answer: \(error.localizedDescription)")
            } else {
                print("Correct answer removed successfully.")
            }
        }
    }
}
