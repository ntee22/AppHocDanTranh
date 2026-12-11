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
        VStack(spacing: 10) {
            header
            if model.duration > 0 {
                progressBar
            }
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

    /// Drag or tap to any point of the beat; ±10 s buttons to hear a phrase again.
    private var progressBar: some View {
        VStack(spacing: 0) {
            LiquidProgressBar(
                value: model.position,
                total: model.duration,
                onScrub: { model.scrub(to: $0) },
                onCommit: { model.seek(to: $0) }
            )
            .accessibilityElement()
            .accessibilityLabel(isEnglish ? "Beat position" : "Vị trí nhạc beat")
            .accessibilityValue(Self.clock(model.position))
            .accessibilityAdjustableAction { direction in
                model.seek(to: model.position + (direction == .increment ? 10 : -10))
            }

            HStack {
                Text(Self.clock(model.position))
                Spacer()
                skipButton("gobackward.10", by: -10, label: isEnglish ? "Back 10 seconds" : "Lùi 10 giây")
                skipButton("goforward.10", by: 10, label: isEnglish ? "Forward 10 seconds" : "Tới 10 giây")
                Spacer()
                Text(Self.clock(model.duration))
            }
            .font(.system(size: 12, design: .monospaced))
            .foregroundColor(Color.inkMuted)
        }
    }

    private func skipButton(_ symbol: String, by seconds: Double, label: String) -> some View {
        Button {
            model.seek(to: model.position + seconds)
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 20))
                .foregroundColor(Color.woodDark)
                .frame(width: 44, height: 36)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private static func clock(_ seconds: Double) -> String {
        let s = Int(max(0, seconds))
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    private var header: some View {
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

/// A Liquid Glass track holding the played part as a warm liquid, with a glass bead to drag.
private struct LiquidProgressBar: View {
    let value: Double
    let total: Double
    let onScrub: (Double) -> Void
    let onCommit: (Double) -> Void

    @GestureState private var isHeld = false

    var body: some View {
        GeometryReader { geo in
            let bead: CGFloat = 24
            let travel = max(geo.size.width - bead, 1)
            let x = travel * CGFloat(total > 0 ? min(max(value / total, 0), 1) : 0)
            let seconds = { (location: CGFloat) in
                Double(min(max((location - bead / 2) / travel, 0), 1)) * total
            }

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.clear)
                    .glassEffect(.regular.tint(Color.premiumGold.opacity(0.18)), in: .capsule)
                    .frame(height: isHeld ? 16 : 12)
                Capsule()
                    .fill(LinearGradient(colors: [Color.premiumGold, Color.woodDark],
                                         startPoint: .leading, endPoint: .trailing))
                    .overlay(alignment: .top) {   // the light catching the liquid
                        Capsule().fill(.white.opacity(0.35)).frame(height: 3).padding(.horizontal, 5).padding(.top, 2)
                    }
                    .frame(width: x + bead / 2, height: isHeld ? 16 : 12)
                Circle()
                    .fill(.clear)
                    .glassEffect(.clear.interactive(), in: .circle)
                    .overlay(Circle().strokeBorder(.white.opacity(0.9), lineWidth: 1.5))
                    .shadow(color: .black.opacity(0.18), radius: 4, y: 2)
                    .frame(width: bead, height: bead)
                    .scaleEffect(isHeld ? 1.3 : 1)
                    .offset(x: x)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($isHeld) { _, held, _ in held = true }
                    .onChanged { onScrub(seconds($0.location.x)) }
                    .onEnded { onCommit(seconds($0.location.x)) }
            )
            .animation(.spring(duration: 0.25), value: isHeld)
        }
        .frame(height: 36)
    }
}

@MainActor
private final class BeatPlayerModel: ObservableObject {
    @Published var isLoading = false
    @Published var isPlaying = false
    @Published var errorMessage: String?
    @Published var position: Double = 0
    @Published var duration: Double = 0
    private var isScrubbing = false
    private var durationObserver: AnyCancellable?
    private var timeObserver: Any?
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
            observeTime(of: newPlayer)
            // Known as soon as the stream is read, so the bar is there before the first play.
            durationObserver = newPlayer.currentItem?.publisher(for: \.duration)
                .receive(on: DispatchQueue.main)
                .sink { [weak self] duration in
                    if duration.seconds.isFinite { self?.duration = duration.seconds }
                }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func toggle() {
        guard let player else { return }
        if player.timeControlStatus == .paused {
            // A finished beat starts again from the top.
            if duration > 0, position >= duration - 0.5 { seek(to: 0) }
            player.play()
        } else {
            player.pause()
        }
    }

    func seek(to seconds: Double) {
        guard let player else { return }
        isScrubbing = false
        position = min(max(seconds, 0), duration)
        player.seek(to: CMTime(seconds: position, preferredTimescale: 600),
                    toleranceBefore: .zero, toleranceAfter: .zero)
    }

    /// While the thumb is held the playhead must not pull it back.
    func scrub(to seconds: Double) {
        isScrubbing = true
        position = min(max(seconds, 0), duration)
    }

    private func observeTime(of player: AVPlayer) {
        if let timeObserver { self.player?.removeTimeObserver(timeObserver) }
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.25, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            Task { @MainActor in
                guard let self else { return }
                if !self.isScrubbing { self.position = time.seconds }
            }
        }
    }

    func pause() {
        player?.pause()
        isPlaying = false
    }
}
