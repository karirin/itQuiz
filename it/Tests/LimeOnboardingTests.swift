import Foundation

@main struct LimeOnboardingTests {
    static func main() {
        let topicCases: [[String]?] = [nil, [], ["SWOT分析"], ["DNS"], ["DNS", "情報セキュリティ"]]
        for subscribed in [false, true] {
            for topics in topicCases {
                let offer = InitialPracticeConversation.offersDNS(isSubscribed: subscribed, incorrectTopics: topics)
                assert(offer == (!subscribed && topics?.contains("DNS") == true))
                var flow = InitialPracticeConversation()
                assert(flow.step == .result)
                flow.advance(canOfferDNS: offer)
                assert(flow.step == .tomorrow)
                flow.advance(canOfferDNS: offer)
                assert(flow.step == (offer ? .dns : .notification))
                flow.advance(canOfferDNS: offer)
                assert(flow.step == .notification)
                flow.advance(canOfferDNS: offer)
                assert(flow.step == .notification)
            }
        }
        assert(!LimeOnboardingScene.tomorrowNew.message().contains("復習"))
        assert(LimeOnboardingScene.tomorrowReview.message().contains("復習"))
        assert(LimeOnboardingScene.home.cues.count == 1)
        assert(LimeOnboardingScene.home.cues.first?.animation == "Knock without wink")
        for scene in LimeOnboardingScene.allCases {
            for cue in scene.cues {
                if let word = cue.keyword { assert(scene.message().contains(word)) }
            }
            let celebratory = scene.cues.filter { $0.animation == "Celebration hop" }
            assert(celebratory.count == (scene == .perfect ? 2 : 0))
        }
        print("Lime onboarding branching and animation cue tests passed")
    }
}
