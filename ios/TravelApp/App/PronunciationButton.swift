import SwiftUI
import AVFoundation

@MainActor
struct PronunciationButton: View {
    let composition: AppCompositionRoot
    let signID: String
    var autoplay = false
    var playbackEnabled = true
    @State private var url: URL?
    @State private var player: AVAudioPlayer?
    @State private var failed = false
    #if DEBUG
    @State private var automaticPlays = 0
    @State private var replays = 0
    #endif
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack {
            if url != nil {
                Button { play(automatic: false) } label: {
                    Image(systemName: "speaker.wave.2").frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("learning.pronunciation"))
                .accessibilityIdentifier("learning.pronunciation")
                .accessibilityValue(accessibilityStatus)
                .disabled(!playbackEnabled)
            }
            if failed { Text("learning.pronunciationFailed").font(.caption).accessibilityIdentifier("learning.pronunciationFailed") }
        }
        .task(id: signID) {
            stop(); failed = false
            url = try? composition.pronunciationURL(signID: signID)
            if autoplay {
                // Let the incoming card settle; cancellation prevents speech from an old card.
                do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
                guard !Task.isCancelled else { return }
                play(automatic: true)
            }
        }
        .onDisappear { stop() }
        .onChange(of: playbackEnabled) { _, enabled in if !enabled { stop() } }
        .onChange(of: scenePhase) { _, phase in if phase != .active { stop() } }
    }

    private func play(automatic: Bool) {
        guard playbackEnabled, scenePhase == .active, let url else { return }
        stop(); failed = false
        do {
            // Local files only; respect the device's silent setting.
            if AVAudioSession.sharedInstance().category != .ambient {
                try AVAudioSession.sharedInstance().setCategory(.ambient)
            }
            let next = try AVAudioPlayer(contentsOf: url)
            guard next.prepareToPlay(), next.play() else { throw CocoaError(.fileReadCorruptFile) }
            player = next
            #if DEBUG
            if UUID(uuidString: ProcessInfo.processInfo.environment["KST_UI_TEST_STORAGE_ID"] ?? "") != nil {
                if automatic { automaticPlays += 1 } else { replays += 1 }
                print("PRONUNCIATION_PLAY \(signID) \(automatic ? "automatic" : "replay")")
            }
            #endif
        } catch { player = nil; failed = true }
    }

    private var accessibilityStatus: String {
        #if DEBUG
        let env = ProcessInfo.processInfo.environment
        if UUID(uuidString: env["KST_UI_TEST_STORAGE_ID"] ?? "") != nil, env["KST_UI_TEST_AUDIO_EVENTS"] == "1" {
            return "\(signID)|automatic:\(automaticPlays)|replay:\(replays)|active:\(player != nil)"
        }
        #endif
        return signID
    }

    private func stop() { player?.stop(); player = nil }
}
