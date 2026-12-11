//
//  BeatPlayerCard.swift
//  Dan Thanh Guzheng
//
//  Backing-beat player shown under the full video once a premium song is unlocked.
//  Audio only: the beat is an MP4 with a still image, so no video layer is shown.
//
import SwiftUI
import AVKit
import Combine

struct BeatPlayerCard: View {
    let song: PremiumSong
    @AppStorage("appLanguage") private var appLanguage: String = "vi"
    private var isEnglish: Bool { appLanguage == "en" }

    @StateObject private var model = BeatPlayerModel()

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "waveform")
                .font(.system(size: 20))
                .foregroundColor(Color.woodDark)
                .frame(width: 40, height: 40)
                .background(Color.premiumGold.opacity(0.2))
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(isEnglish ? "Backing beat" : "Nhạc beat")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(Color.inkDark)
                Text(model.errorMessage
                     ?? (isEnglish ? "Play along like a real performance" : "Đánh theo như biểu diễn thật"))
                    .font(.system(size: 12))
                    .foregroundColor(Color.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            control
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(Color.paper)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(Color.premiumGold.opacity(0.4), lineWidth: 1)
        )
        .task { await model.load(songId: song.id) }
        .onDisappear { model.pause() }
    }

    @ViewBuilder
    private var control: some View {
        if model.isLoading {
            ProgressView()
        } else if model.errorMessage != nil {
            Button(isEnglish ? "Retry" : "Thử lại") {
                Task { await model.load(songId: song.id) }
            }
            .font(.system(size: 13, weight: .semibold))
        } else {
            Button {
                model.toggle()
            } label: {
                Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 18))
                    .foregroundColor(Color.paper)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Color.woodDark))
            }
            .buttonStyle(.plain)
        }
    }
}

@MainActor
private final class BeatPlayerModel: ObservableObject {
    @Published var isLoading = false
    @Published var isPlaying = false
    @Published var errorMessage: String?
    private var player: AVPlayer?
    private var statusObserver: AnyCancellable?

    func load(songId: String) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let grant = try await PlaybackServiceProvider.current.grant(songId: songId, kind: .beat)
            let newPlayer = VideoManager.shared.createSecurePlayer(with: grant.url)
            PlaybackCoordinator.shared.register("beat") { [weak self] in self?.pause() }
            // Follow the real player state, so the button also flips when the video takes over.
            statusObserver = newPlayer.publisher(for: \.timeControlStatus)
                .receive(on: DispatchQueue.main)
                .sink { [weak self] status in
                    self?.isPlaying = status == .playing
                    if status == .playing { PlaybackCoordinator.shared.didStartPlaying("beat") }
                }
            player = newPlayer
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func toggle() {
        guard let player else { return }
        if player.timeControlStatus == .paused { player.play() } else { player.pause() }
    }

    func pause() {
        player?.pause()
        isPlaying = false
    }
}
