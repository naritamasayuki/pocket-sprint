import AVFoundation
import Foundation
import os

/// 音声ガイダンス（「位置について」「用意」「ゴール」）とピストル音再生を担当するサービス
@MainActor
final class AudioCoachService: NSObject, AVSpeechSynthesizerDelegate {
    private let logger = Logger(subsystem: "com.pocketsprint.app", category: "AudioCoachService")
    private let synthesizer = AVSpeechSynthesizer()
    private var pistolPlayer: AVAudioPlayer?
    private var beepPlayer: AVAudioPlayer?
    private var chimePlayer: AVAudioPlayer?
    private var speechContinuation: CheckedContinuation<Void, Never>?

    override init() {
        super.init()
        synthesizer.delegate = self
        prepareSoundPlayers()
    }

    /// バックグラウンドおよびマナーモード中でも音声が再生されるようオーディオセッションを構成する
    func activateAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            try session.setActive(true)
        } catch {
            logger.error("オーディオセッションの有効化に失敗しました: \(error.localizedDescription, privacy: .public)")
        }
    }

    func deactivateAudioSession() {
        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            logger.warning("オーディオセッションの無効化に失敗しました: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func prepareSoundPlayers() {
        do {
            pistolPlayer = try AVAudioPlayer(data: PistolSoundGenerator.generatePistolCrackWAV())
            pistolPlayer?.volume = 1.0
            pistolPlayer?.prepareToPlay()

            beepPlayer = try AVAudioPlayer(data: PistolSoundGenerator.generateBeepWAV())
            beepPlayer?.volume = 0.8
            beepPlayer?.prepareToPlay()

            chimePlayer = try AVAudioPlayer(data: PistolSoundGenerator.generateGoalChimeWAV())
            chimePlayer?.volume = 1.0
            chimePlayer?.prepareToPlay()
        } catch {
            logger.error("効果音プレイヤーの初期化に失敗しました: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// ピストル音「パーン！」を再生する
    func playPistolSound() {
        pistolPlayer?.currentTime = 0
        pistolPlayer?.play()
    }

    /// カウントダウンビープ音を再生する
    func playBeep() {
        beepPlayer?.currentTime = 0
        beepPlayer?.play()
    }

    /// ゴールチャイム音を再生する
    func playGoalChime() {
        chimePlayer?.currentTime = 0
        chimePlayer?.play()
    }

    /// 現在の端末言語に最適な音声言語コード（BCP-47）を返す
    static func preferredSpeechLanguageCode(locale: Locale = .current) -> String {
        let languageCode = locale.language.languageCode?.identifier ?? "en"
        switch languageCode {
        case "ja":
            return "ja-JP"
        case "zh":
            let script = locale.language.script?.identifier
            let region = locale.region?.identifier
            if script == "Hant" || region == "TW" || region == "HK" || region == "MO" {
                return "zh-TW"
            }
            return "zh-CN"
        default:
            return "en-US"
        }
    }

    /// 指定したローカライズキーまたはテキストを発話し、完了まで待機する
    func speakAndWait(_ text: String, rate: Float = AVSpeechUtteranceDefaultSpeechRate) async {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        speechContinuation?.resume()
        speechContinuation = nil

        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: Self.preferredSpeechLanguageCode())
        utterance.rate = rate
        utterance.volume = 1.0

        await withCheckedContinuation { continuation in
            self.speechContinuation = continuation
            self.synthesizer.speak(utterance)
        }
    }

    /// 待機なしで発話を開始する
    func speak(_ text: String, rate: Float = AVSpeechUtteranceDefaultSpeechRate) {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: Self.preferredSpeechLanguageCode())
        utterance.rate = rate
        utterance.volume = 1.0
        synthesizer.speak(utterance)
    }

    func stopAll() {
        synthesizer.stopSpeaking(at: .immediate)
        speechContinuation?.resume()
        speechContinuation = nil
        pistolPlayer?.stop()
        beepPlayer?.stop()
        chimePlayer?.stop()
    }

    // MARK: - AVSpeechSynthesizerDelegate

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.speechContinuation?.resume()
            self.speechContinuation = nil
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.speechContinuation?.resume()
            self.speechContinuation = nil
        }
    }
}
