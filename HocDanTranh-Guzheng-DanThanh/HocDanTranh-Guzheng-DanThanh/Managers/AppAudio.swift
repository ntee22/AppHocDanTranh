//
//  AppAudio.swift
//  Dan Thanh Guzheng
//
//  The app's resting audio session: lesson video and beats must be heard even when the
//  phone's silent switch is on. The tuner switches to recording and hands it back here.
//

import AVFoundation

enum AppAudio {
    static func usePlayback() {
        do {
            // Setting the category does not interrupt other apps' music; playing does.
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        } catch {
            print("AppAudio: audio session setup failed: \(error)")
        }
    }
}
