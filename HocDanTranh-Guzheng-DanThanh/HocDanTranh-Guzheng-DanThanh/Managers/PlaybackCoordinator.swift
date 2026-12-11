//
//  PlaybackCoordinator.swift
//  Dan Thanh Guzheng
//
//  Keeps the premium video and the backing beat from playing at the same time:
//  whichever starts last wins, the other one is paused.
//
import Foundation

@MainActor
final class PlaybackCoordinator {
    static let shared = PlaybackCoordinator()
    private var pausers: [String: () -> Void] = [:]

    func register(_ id: String, pause: @escaping () -> Void) {
        pausers[id] = pause
    }

    /// Call when `id` starts playing: every other registered source is paused.
    func didStartPlaying(_ id: String) {
        for (other, pause) in pausers where other != id { pause() }
    }
}
