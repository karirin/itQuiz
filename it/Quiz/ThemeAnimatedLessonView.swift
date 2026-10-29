import SwiftUI

struct ThemeAnimatedLessonView: View {
    let topicID: String
    var body: some View {
        if let lesson = ThemeLessonAnimation.lesson(for: topicID) {
            ThemeLessonPlayer(lesson: lesson)
                .id(topicID)
        }
    }
}

#if DEBUG
struct ThemeAnimatedLessonView_Previews: PreviewProvider {
    static var previews: some View {
        ForEach(ThemeLessonAnimation.all) { lesson in
            ScrollView {
                ThemeLessonPlayer(lesson: lesson).padding(20)
            }
            .background(LessonPalette.mint)
            .previewDisplayName(lesson.id)
        }
    }
}
#endif
