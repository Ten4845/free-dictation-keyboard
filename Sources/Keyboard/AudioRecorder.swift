import AVFoundation
import Foundation

/// 録音。AVAudioRecorder で 16kHz モノラル WAV を録音する（Groq Whisper 送信用）。
/// 録音時間の上限は 9分（540秒、Typeless と同じ上限）。
/// ファイルはキーボード拡張の一時フォルダに保存し、送信後に削除する。
public final class AudioRecorder: NSObject {

    public static let maxRecordSeconds: TimeInterval = 540 // 9分
    public static let sampleRate: Double = 16000

    private var recorder: AVAudioRecorder?
    private var stopTimer: Timer?
    public private(set) var recordingURL: URL?

    public var isRecording: Bool { recorder?.isRecording ?? false }

    public override init() {
        super.init()
    }

    /// 録音開始。録音ファイルの URL を返す。失敗時は nil。
    public func start() -> URL? {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("freedictation-\(UUID().uuidString).wav")
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatLinearPCM),
            AVSampleRateKey: Self.sampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsFloatKey: false,
        ]
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
            try session.setActive(true)
            recorder = try AVAudioRecorder(url: url, settings: settings)
            recorder?.delegate = self
            recorder?.isMeteringEnabled = true
            recorder?.prepareToRecord()
            guard recorder?.record() == true else { return nil }
            recordingURL = url
            // 上限で自動停止する
            stopTimer?.invalidate()
            stopTimer = Timer.scheduledTimer(withTimeInterval: Self.maxRecordSeconds, repeats: false) { [weak self] _ in
                _ = self?.stop()
            }
            return url
        } catch {
            return nil
        }
    }

    /// 録音停止。録音ファイルの URL を返す（失敗時は nil）。
    /// 1秒未満の録音は短すぎるため nil を返す。
    public func stop() -> URL? {
        stopTimer?.invalidate()
        stopTimer = nil
        guard let recorder = recorder else { return nil }
        recorder.stop()
        self.recorder = nil
        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            // セッションの復帰に失敗しても録音ファイルは返す
        }
        guard let url = recordingURL else { return nil }
        // ファイルサイズの確認（空ファイルは使わない）
        if let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
           let size = attributes[.size] as? NSNumber, size.intValue > 1000 {
            return url
        }
        return nil
    }

    public func cancel() {
        stopTimer?.invalidate()
        stopTimer = nil
        recorder?.stop()
        recorder?.deleteRecording()
        recorder = nil
        if let url = recordingURL {
            try? FileManager.default.removeItem(at: url)
        }
        recordingURL = nil
    }

    /// 録音ファイルの後片付け（送信後に呼ぶ）。
    public static func deleteFile(at url: URL) {
        try? FileManager.default.removeItem(at: url)
    }
}

extension AudioRecorder: AVAudioRecorderDelegate {
    public func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        // 完了は stop() の戻り値で扱う。ここでは何もしない。
    }
}
