import UIKit

/// カスタムキーボード本体。
/// 使い方: どのアプリの入力欄でも、地球儀ボタンでこのキーボードに切り替え、
/// 大きなマイクボタンを押して話す。話し終わったらもう一度押すと、
/// 整った日本語がそのままカーソル位置に入る。
///
/// 処理の流れ:
///   録音 (AudioRecorder, 16kHz WAV)
///     → 音声認識 (Groq Whisper / なければ SpeechFallback)
///     → 整形 (Cleanup.cleanupRule + 任意で Groq LLM + ガード)
///     → textDocumentProxy.insertText で挿入
///
/// エラー時は生の認識結果をそのまま入れるフォールバック。
/// 認識も整形も失敗した場合は何も入れず、エラーを表示するだけにする。
final class KeyboardViewController: UIInputViewController {

    private let recorder = AudioRecorder()
    private var isRecording = false
    private var isProcessing = false

    private let micButton = UIButton(type: .system)
    private let statusLabel = UILabel()
    private let cancelButton = UIButton(type: .system)
    private let switchKeyboardButton = UIButton(type: .system)
    private let settingsHintLabel = UILabel()

    private var recordingURL: URL?

    // MARK: - 画面

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
    }

    private func setupUI() {
        view.backgroundColor = UIColor.systemGray6

        micButton.setTitle("🎙 マイク", for: .normal)
        micButton.titleLabel?.font = .systemFont(ofSize: 28, weight: .bold)
        micButton.backgroundColor = .systemBlue
        micButton.setTitleColor(.white, for: .normal)
        micButton.layer.cornerRadius = 16
        micButton.addTarget(self, action: #selector(micButtonTapped), for: .touchUpInside)
        micButton.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.text = "マイクを押して話してください"
        statusLabel.font = .systemFont(ofSize: 14)
        statusLabel.textColor = .secondaryLabel
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 2
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        cancelButton.setTitle("キャンセル", for: .normal)
        cancelButton.titleLabel?.font = .systemFont(ofSize: 16)
        cancelButton.addTarget(self, action: #selector(cancelButtonTapped), for: .touchUpInside)
        cancelButton.translatesAutoresizingMaskIntoConstraints = false
        cancelButton.isHidden = true

        switchKeyboardButton.setTitle("🌐 キーボード切替", for: .normal)
        switchKeyboardButton.titleLabel?.font = .systemFont(ofSize: 16)
        switchKeyboardButton.addTarget(self, action: #selector(switchKeyboardButtonTapped), for: .touchUpInside)
        switchKeyboardButton.translatesAutoresizingMaskIntoConstraints = false

        settingsHintLabel.text = "Groqキー無しでも使えます（端末のみモード）"
        settingsHintLabel.font = .systemFont(ofSize: 12)
        settingsHintLabel.textColor = .tertiaryLabel
        settingsHintLabel.textAlignment = .center
        settingsHintLabel.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(micButton)
        view.addSubview(statusLabel)
        view.addSubview(cancelButton)
        view.addSubview(switchKeyboardButton)
        view.addSubview(settingsHintLabel)

        NSLayoutConstraint.activate([
            micButton.topAnchor.constraint(equalTo: view.topAnchor, constant: 12),
            micButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            micButton.widthAnchor.constraint(equalToConstant: 220),
            micButton.heightAnchor.constraint(equalToConstant: 64),

            statusLabel.topAnchor.constraint(equalTo: micButton.bottomAnchor, constant: 8),
            statusLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            statusLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),

            cancelButton.topAnchor.constraint(equalTo: statusLabel.bottomAnchor, constant: 8),
            cancelButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),

            switchKeyboardButton.topAnchor.constraint(equalTo: cancelButton.bottomAnchor, constant: 8),
            switchKeyboardButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),

            settingsHintLabel.topAnchor.constraint(equalTo: switchKeyboardButton.bottomAnchor, constant: 4),
            settingsHintLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            settingsHintLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            settingsHintLabel.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -8),
        ])
    }

    // MARK: - ボタン

    @objc private func micButtonTapped() {
        if isProcessing { return }
        if isRecording {
            stopRecordingAndTranscribe()
        } else {
            startRecording()
        }
    }

    @objc private func cancelButtonTapped() {
        recorder.cancel()
        isRecording = false
        recordingURL = nil
        updateUIForIdle()
    }

    @objc private func switchKeyboardButtonTapped() {
        advanceToNextInputMode()
    }

    // MARK: - 録音

    private func startRecording() {
        guard let url = recorder.start() else {
            statusLabel.text = "マイクが使えませんでした。設定でマイクを許可してください"
            return
        }
        recordingURL = url
        isRecording = true
        updateUIForRecording()
    }

    private func stopRecordingAndTranscribe() {
        isRecording = false
        guard let url = recorder.stop() else {
            statusLabel.text = "録音が短すぎました。もう一度話してください"
            updateUIForIdle()
            return
        }
        recordingURL = url
        isProcessing = true
        updateUIForProcessing()
        Task { await transcribeAndInsert(audioURL: url) }
    }

    // MARK: - 認識 → 整形 → 挿入

    private func transcribeAndInsert(audioURL: URL) async {
        defer {
            AudioRecorder.deleteFile(at: audioURL)
            Task { @MainActor in
                self.isProcessing = false
                self.updateUIForIdle()
            }
        }

        let dictionary = SharedDictionary.load()
        let mode = GroqKeyStore.loadMode()
        let apiKey = GroqKeyStore.loadKey()

        // 1. 音声認識
        var rawText = ""
        do {
            if mode == "groq", let key = apiKey, !key.isEmpty {
                let client = GroqClient(apiKey: key)
                rawText = try await client.transcribe(audioFileURL: audioURL)
            } else {
                rawText = try await SpeechFallback.transcribeAudioFile(url: audioURL)
            }
        } catch {
            await MainActor.run {
                self.statusLabel.text = "認識できませんでした。もう一度お試しください"
            }
            return
        }

        guard !rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            await MainActor.run {
                self.statusLabel.text = "何も聞き取れませんでした"
            }
            return
        }

        // 2. 整形（ルール版が本体。LLMは任意の上乗せ + ガード付き）
        let ruleText = Cleanup.cleanupRule(rawText, dictionary: dictionary)
        var finalText = ruleText
        if mode == "groq", let key = apiKey, !key.isEmpty {
            let client = GroqClient(apiKey: key)
            finalText = await client.cleanup(ruleText)
        }

        // 3. 挿入。エラー時は生の認識結果を入れるフォールバック。
        let textToInsert = finalText.isEmpty ? rawText : finalText
        await MainActor.run {
            self.textDocumentProxy.insertText(textToInsert)
            self.statusLabel.text = "入力しました"
        }
    }

    // MARK: - UI状態

    private func updateUIForIdle() {
        micButton.setTitle("🎙 マイク", for: .normal)
        micButton.backgroundColor = .systemBlue
        micButton.isEnabled = true
        cancelButton.isHidden = true
        if statusLabel.text == "録音中…話し終わったらもう一度押してください"
            || statusLabel.text == "文字にしています…" {
            statusLabel.text = "マイクを押して話してください"
        }
    }

    private func updateUIForRecording() {
        micButton.setTitle("⏹ 停止", for: .normal)
        micButton.backgroundColor = .systemRed
        statusLabel.text = "録音中…話し終わったらもう一度押してください"
        cancelButton.isHidden = false
    }

    private func updateUIForProcessing() {
        micButton.setTitle("…", for: .normal)
        micButton.isEnabled = false
        cancelButton.isHidden = true
        statusLabel.text = "文字にしています…"
    }
}
