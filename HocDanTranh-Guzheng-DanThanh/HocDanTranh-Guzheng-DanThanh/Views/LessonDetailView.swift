//
//  LessonDetailView.swift
//  Dan Thanh Guzheng
//
//  Vintage-styled lesson detail with video player
//

import SwiftUI

struct LessonDetailView: View {

    let lesson: Lesson
    @EnvironmentObject var viewModel: LessonViewModel
    @Environment(\.dismiss) private var dismiss
    @AppStorage("appLanguage") private var appLanguage: String = "vi"
    private var isEnglish: Bool { appLanguage == "en" }

    private var accentColors: [Color] {
        switch lesson.lessonNumber % 3 {
        case 0: return [Color.sageDark, Color.inkDark]
        case 1: return [Color.woodDark, Color.inkDark]
        default: return [Color.plum, Color.inkDark]
        }
    }

    var body: some View {
        ZStack {
            PaperBackground()

            GeometryReader { geo in
                if geo.size.width >= WideLayout.twoPaneMinWidth {
                    twoPane(in: geo.size)
                } else {
                    ScrollView {
                        VStack(spacing: 0) {
                            videoSection
                            detailContent(showExtras: true, showFunFact: true)
                        }
                    }
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color.paper.opacity(0.95), for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                OverlineLabel(text: lesson.duration.isEmpty
                    ? "Bài \(String(format: "%02d", lesson.lessonNumber))"
                    : "Bài \(String(format: "%02d", lesson.lessonNumber)) · \(lesson.duration)")
            }
        }
        .onAppear {
            viewModel.markOpened(lesson)
        }
    }

    // MARK: - Wide layout

    /// Open iPhone Duo / landscape / iPad: the video stays put on the left while
    /// the techniques and tips scroll beside it, so you can watch and read at once.
    private func twoPane(in size: CGSize) -> some View {
        // Left pane: the main video with the extra videos stacked under it, scrolling on
        // its own so a tall screen is filled instead of leaving a blank slab under one player.
        let leftWidth = size.width * 0.55
        let videoWidth = leftWidth - 36 - 12
        return HStack(alignment: .top, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    videoSection
                        .clipShape(RoundedRectangle(cornerRadius: access.isPlayable ? 12 : 0))
                    if access.isPlayable {
                        ForEach(lesson.extraVideos, id: \.videoID) { extra in
                            extraVideoCard(extra)
                        }
                    }
                    // Balances the two columns: the right one carries the longer text cards.
                    if let fact = lesson.funFact {
                        funFactCard(fact)
                    }
                }
                .frame(width: access.isPlayable ? videoWidth : leftWidth)
                .padding(.leading, access.isPlayable ? 18 : 0)
                .padding(.top, access.isPlayable ? 16 : 0)
                .padding(.bottom, 24)
                .frame(width: leftWidth, alignment: .topLeading)
            }

            ScrollView {
                detailContent(showExtras: false, showFunFact: false)
                    .frame(maxWidth: 560, alignment: .leading)
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Video Section

    private var access: LessonAccess { viewModel.access(for: lesson) }

    @ViewBuilder
    private var videoSection: some View {
        if access.isPlayable {
            LessonVideoPlayer(videoID: lesson.videoID)
                .aspectRatio(16 / 9, contentMode: .fit)
                .background(Color.black)
        } else if access == .locked {
            // Unreachable while FeatureFlags.iapEnabled is false — resolve() never
            // returns .locked then.
            lockedCard
        } else {
            comingSoonCard
        }
    }

    @State private var showPurchaseSheet = false

    private var lockedCard: some View {
        VStack(spacing: 14) {
            Image(systemName: "lock.circle.fill")
                .font(.system(size: 60))
                .foregroundColor(Color.sageDark)
            Text(isEnglish ? "Basic Course" : "Khóa Học Cơ Bản")
                .font(.system(size: 22, weight: .medium, design: .serif))
                .foregroundColor(Color.inkDark)
            Text(isEnglish
                 ? "Unlock lessons 8–16, watch them as often as you like."
                 : "Mở khóa toàn bộ bài 8–16, xem lại không giới hạn.")
                .font(.system(size: 14))
                .foregroundColor(Color.inkSoft)
                .multilineTextAlignment(.center)
            Button { showPurchaseSheet = true } label: {
                Text(isEnglish ? "Unlock the course" : "Mở khóa khóa học")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(Color.paper)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Color.sageDark)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .background(Color.paper)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal, 18)
        .padding(.top, 16)
        .sheet(isPresented: $showPurchaseSheet) {
            PurchaseBottomSheet(lesson: lesson, isPresented: $showPurchaseSheet)
                .environmentObject(viewModel)
        }
    }

    private var comingSoonCard: some View {
        VStack(spacing: 16) {
            Image(systemName: "lock.circle.fill")
                .font(.system(size: 64))
                .foregroundColor(Color.inkMuted)

            Text(isEnglish ? "Coming soon 🚧" : "Bài học sắp ra mắt 🚧")
                .font(.system(size: 24, weight: .medium, design: .serif))
                .foregroundColor(Color.inkDark)

            Text(isEnglish
                 ? "Finish the earlier lessons and come back!\nĐan Thanh is working hard to get this one ready for you 🎬"
                 : "Hãy hoàn thành các bài trước rồi quay lại nhé!\nĐan Thanh đang dồn sức lực để làm bài này cho bạn 🎬")
                .font(.system(size: 14))
                .foregroundColor(Color.inkSoft)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
        .background(Color.paper)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal, 18)
        .padding(.top, 16)
    }

    // MARK: - Detail Content

    private func detailContent(showExtras: Bool, showFunFact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // Status badge + duration
            HStack(spacing: 10) {
                Text(access.markedBadge(isEnglish: isEnglish))
                    .font(.system(size: 10, weight: .bold))
                    .kerning(2)
                    .foregroundColor(access.isPlayable ? Color.sageDark : Color.inkMuted)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(
                        (access.isPlayable ? Color.sageDark : Color.inkMuted).opacity(0.12)
                    )
                    .clipShape(Capsule())

                Text(lesson.duration)
                    .font(.system(size: 11))
                    .foregroundColor(Color.inkMuted)

                Spacer()
            }
            .padding(.top, 20)

            // Title
            Text(lesson.title)
                .font(.system(size: 28, weight: .medium, design: .serif))
                .foregroundColor(Color.inkDark)
                .lineSpacing(2)
                .padding(.top, 6)

            Text(lesson.subtitle)
                .font(.system(size: 16, design: .serif))
                .italic()
                .foregroundColor(Color.inkMuted)
                .padding(.top, 2)

            // Divider
            BrushDivider()
                .frame(width: 120)
                .padding(.vertical, 16)

            // Description
            Text(lessonDescription)
                .font(.system(size: 14))
                .foregroundColor(Color.inkSoft)
                .lineSpacing(6)

            // Extra videos (e.g. full song with beat)
            if showExtras && access.isPlayable {
                ForEach(lesson.extraVideos, id: \.videoID) { extra in
                    extraVideoCard(extra)
                        .padding(.top, 20)
                }
            }

            // What You'll Learn card
            if !lesson.whatYoullLearn.isEmpty {
                whatYoullLearnCard
                    .padding(.top, 20)
            }

            // Practice tips card
            practiceTipsCard
                .padding(.top, 20)

            // Fun Fact card
            if showFunFact, let fact = lesson.funFact {
                funFactCard(fact)
                    .padding(.top, 20)
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 32)
    }

    // MARK: - Extra Video

    private func extraVideoCard(_ extra: LessonExtraVideo) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("✦")
                    .foregroundColor(Color.woodDark)
                    .font(.system(size: 12))
                OverlineLabel(text: "\(extra.title) · \(extra.duration)")
            }
            LessonVideoPlayer(videoID: extra.videoID)
                .aspectRatio(16 / 9, contentMode: .fit)
                .background(Color.black)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            Text(extra.subtitle)
                .font(.system(size: 13, design: .serif))
                .italic()
                .foregroundColor(Color.inkMuted)
        }
    }

    // MARK: - What You'll Learn

    private var whatYoullLearnCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("✦")
                    .foregroundColor(Color.sageDark)
                    .font(.system(size: 12))
                OverlineLabel(text: isEnglish ? "You'll learn" : "Bạn sẽ học được")
            }

            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(lesson.whatYoullLearn.enumerated()), id: \.offset) { i, item in
                    HStack(alignment: .top, spacing: 10) {
                        Text(String(format: "%02d", i + 1))
                            .font(.system(size: 13, weight: .semibold, design: .serif))
                            .foregroundColor(Color.sageDark)
                            .frame(width: 22, alignment: .leading)
                        Text(item)
                            .font(.system(size: 14))
                            .foregroundColor(Color.inkSoft)
                            .lineSpacing(3)
                        Spacer()
                    }
                }
            }
        }
        .padding(16)
        .background(Color.paperWarm.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.inkMuted.opacity(0.15), lineWidth: 1)
        )
    }

    // MARK: - Practice Tips

    private var practiceTipsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("✦")
                    .foregroundColor(Color.sealRed)
                    .font(.system(size: 14))
                OverlineLabel(text: isEnglish ? "Practice tips" : "Practice tips · Lời khuyên")
            }

            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(practiceTips.enumerated()), id: \.offset) { i, tip in
                    HStack(alignment: .top, spacing: 10) {
                        Text("\(i + 1)")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(Color.sageDark)
                        Text(tip)
                            .font(.system(size: 13))
                            .foregroundColor(Color.inkSoft)
                            .lineSpacing(3)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.paperWarm.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.inkMuted.opacity(0.18), lineWidth: 1)
        )
    }

    // MARK: - Fun Fact

    private func funFactCard(_ fact: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("🎋")
                    .font(.system(size: 14))
                OverlineLabel(text: "Thú vị đó!")
            }
            Text(fact)
                .font(.system(size: 16, weight: .regular, design: .serif))
                .italic()
                .foregroundColor(Color.inkSoft)
                .lineSpacing(4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            LinearGradient(
                colors: [
                    Color.sageDark.opacity(0.08),
                    Color.paperWarm.opacity(0.3)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.sageDark.opacity(0.2), lineWidth: 1)
        )
    }

    // MARK: - Helpers

    private var lessonDescription: String {
        lesson.description.isEmpty
            ? (isEnglish
               ? "\(lesson.subtitle). Sit up straight, relax your shoulders and let your fingers glide over the strings — no stress, this isn't an exam! 😄"
               : "\(lesson.subtitle). Hãy ngồi đúng tư thế, thả lỏng vai và để những ngón tay chạm nhẹ vào dây — đừng căng thẳng như thi đại học nhé! 😄")
            : lesson.description
    }

    private var practiceTips: [String] {
        lesson.practiceTips.isEmpty
            ? (isEnglish
               ? ["🪑 Sit straight, relax your shoulders — imagine you're meditating.", "⏰ 10 minutes daily beats 1 hour on the weekend. Consistency is the secret!"]
               : ["🪑 Ngồi thẳng, vai buông thả tự nhiên — hãy tưởng tượng bạn đang ngồi thiền.", "⏰ Luyện 10 phút mỗi ngày còn hơn 1 giờ cuối tuần. Kiên nhẫn là bí kíp số 1!"])
            : lesson.practiceTips
    }
}

#Preview {
    NavigationStack {
        LessonDetailView(lesson: Lesson.mockLessons()[0])
            .environmentObject(LessonViewModel())
    }
}
