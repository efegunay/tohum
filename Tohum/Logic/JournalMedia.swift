import Foundation
import UIKit
import AVFoundation
import Observation

/// Günlüğe eklenen fotoğrafı saklamadan önce küçültür: telefonda ve iCloud'da az yer tutsun.
enum JournalPhoto {
    static let maxDimension: CGFloat = 1600

    /// Uzun kenarı `maxDimension`'ı geçmeyecek boyut. Küçük fotoğraf büyütülmez.
    static func targetSize(for size: CGSize, maxDimension: CGFloat = maxDimension) -> CGSize {
        let longest = max(size.width, size.height)
        guard longest > maxDimension, longest > 0 else { return size }
        let scale = maxDimension / longest
        return CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
    }

    static func prepared(_ data: Data) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let size = targetSize(for: image.size)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        return resized.jpegData(compressionQuality: 0.8)
    }
}

enum VoiceNoteFormat {
    static func duration(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded()))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

/// Ses notu kaydı. Kayıt geçici bir dosyaya alınır, bitince veri olarak döner.
@MainActor
@Observable
final class VoiceRecorder {
    /// En uzun kayıt (saniye).
    static let maxDuration: TimeInterval = 5 * 60

    private(set) var isRecording = false
    private(set) var elapsed: TimeInterval = 0
    private var recorder: AVAudioRecorder?
    /// Kayıt başlatılırken ikinci dokunuş yeni bir kayıt açmasın.
    private var isStarting = false
    private var timer: Timer?
    private var startedAt: Date?

    /// Ekran testlerinde mikrofon izni sorulmaz; sahte bir kayıt döner.
    private var isStubbed: Bool {
        ProcessInfo.processInfo.arguments.contains("-uiTesting")
    }

    private var fileURL: URL {
        FileManager.default.temporaryDirectory.appending(path: "tohum-voice-note.m4a")
    }

    /// Kaydı başlatır. Mikrofon izni yoksa false döner.
    func start() async -> Bool {
        guard !isRecording else { return true }
        if !isStubbed {
            guard await AVAudioApplication.requestRecordPermission() else { return false }
            // Ses donanımını açmak uzun sürebilir (simülatörde hiç dönmediği görüldü);
            // ana iş parçacığında yapılırsa bütün ekran donar. Bu yüzden arka planda başlatılır.
            guard !isStarting else { return true }
            isStarting = true
            defer { isStarting = false }
            let url = fileURL
            guard let started = await Self.startRecorder(at: url) else { return false }
            self.recorder = started.recorder
        }
        startedAt = Date()
        elapsed = 0
        isRecording = true
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let startedAt = self.startedAt else { return }
                self.elapsed = min(Self.maxDuration, Date().timeIntervalSince(startedAt))
            }
        }
        return true
    }

    /// Başlatılmış kaydediciyi arka plan işinden ana aktöre taşır.
    private final class StartedRecorder: @unchecked Sendable {
        let recorder: AVAudioRecorder
        init(_ recorder: AVAudioRecorder) { self.recorder = recorder }
    }

    /// Ses oturumunu kurar ve kaydı başlatır. Başlatılamazsa nil.
    private nonisolated static func startRecorder(at url: URL) async -> StartedRecorder? {
        await Task.detached(priority: .userInitiated) { () -> StartedRecorder? in
            do {
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
                try session.setActive(true)
                let settings: [String: Any] = [
                    AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                    AVSampleRateKey: 44_100,
                    AVNumberOfChannelsKey: 1,
                    AVEncoderBitRateKey: 64_000,
                ]
                try? FileManager.default.removeItem(at: url)
                let recorder = try AVAudioRecorder(url: url, settings: settings)
                guard recorder.record(forDuration: VoiceRecorder.maxDuration) else { return nil }
                return StartedRecorder(recorder)
            } catch {
                return nil
            }
        }.value
    }

    /// Kaydı bitirir; ses verisini ve süresini döner. Çok kısa ya da bozuk kayıtta nil.
    func stop() -> (data: Data, duration: TimeInterval)? {
        guard isRecording else { return nil }
        timer?.invalidate()
        timer = nil
        isRecording = false
        let wallDuration = min(Self.maxDuration, Date().timeIntervalSince(startedAt ?? Date()))
        startedAt = nil
        elapsed = 0

        if isStubbed {
            return (Data("ses".utf8), max(1, wallDuration))
        }
        guard let recorder else { return nil }
        let duration = recorder.isRecording ? recorder.currentTime : wallDuration
        recorder.stop()
        self.recorder = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        defer { try? FileManager.default.removeItem(at: fileURL) }
        guard duration >= 0.5, let data = try? Data(contentsOf: fileURL), !data.isEmpty else { return nil }
        return (data, duration)
    }

    func cancel() {
        _ = stop()
    }
}

/// Ses notunu çalar. Aynı anda tek not çalar.
@MainActor
@Observable
final class VoicePlayer: NSObject, AVAudioPlayerDelegate {
    private(set) var playingID: UUID?
    private var player: AVAudioPlayer?

    func toggle(id: UUID, data: Data) {
        if playingID == id {
            stop()
            return
        }
        stop()
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
            let player = try AVAudioPlayer(data: data)
            player.delegate = self
            guard player.play() else { return }
            self.player = player
            playingID = id
        } catch {
            playingID = nil
        }
    }

    func stop() {
        player?.stop()
        player = nil
        playingID = nil
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.stop() }
    }
}
