import Foundation
import AVFoundation
import Speech
import Observation

/// Konuşmadan yazıya çevrilen metni günlüğe ekleme kuralları.
enum SpeechText {
    /// Eklenen metni yazının sonuna koyar: yazı boşsa doğrudan, değilse yeni satırda.
    static func append(_ addition: String, to text: String) -> String {
        let cleaned = addition.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return text }
        let base = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return base.isEmpty ? cleaned : base + "\n" + cleaned
    }

    /// Tanıma dili: uygulama Türkçe kullanılıyorsa Türkçe, değilse İngilizce.
    static func localeIdentifier(preferredLanguages: [String] = Bundle.main.preferredLocalizations) -> String {
        (preferredLanguages.first ?? "tr").hasPrefix("tr") ? "tr-TR" : "en-US"
    }
}

enum SpeechError: LocalizedError, Equatable {
    case denied
    case unavailable
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .denied:
            String(localized: "Konuşma tanıma izni kapalı. Ayarlar'dan Tohum'a izin verebilirsin.")
        case .unavailable:
            String(localized: "Konuşma tanıma şu anda bu dilde kullanılamıyor.")
        case .failed(let message):
            message
        }
    }
}

/// Konuşma tanıma için ortak işler: izin ve tanıyıcı.
enum SpeechEngine {
    /// Cihazda tanıma yoksa ses Apple'a gider; kullanıcı buna bir kez açıkça izin verir.
    static let serverAllowedKey = "speechServerAllowed"

    static var isStubbed: Bool { ProcessInfo.processInfo.arguments.contains("-uiTesting") }

    static func recognizer() -> SFSpeechRecognizer? {
        SFSpeechRecognizer(locale: Locale(identifier: SpeechText.localeIdentifier()))
    }

    /// Tanıma telefonda mı yapılacak? Hayırsa ses Apple'ın sunucularına gönderilir.
    static var isOnDevice: Bool {
        isStubbed || (recognizer()?.supportsOnDeviceRecognition ?? false)
    }

    /// Kullanıcıya "ses Apple'a gönderilecek" onayı sorulmalı mı?
    static var needsServerConsent: Bool {
        !isOnDevice && !UserDefaults.standard.bool(forKey: serverAllowedKey)
    }

    static func requestAuthorization() async -> Bool {
        if isStubbed { return true }
        return await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }
    }

    /// Kayıtlı bir ses notunu yazıya döker.
    static func transcribe(_ data: Data) async throws -> String {
        if isStubbed { return "Ses notu dökümü" }
        guard await requestAuthorization() else { throw SpeechError.denied }
        guard let recognizer = recognizer(), recognizer.isAvailable else { throw SpeechError.unavailable }
        let url = FileManager.default.temporaryDirectory.appending(path: "tohum-transcribe-\(UUID().uuidString).m4a")
        try data.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let request = SFSpeechURLRecognitionRequest(url: url)
        request.shouldReportPartialResults = false
        request.addsPunctuation = true
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        return try await withCheckedThrowingContinuation { continuation in
            var finished = false
            recognizer.recognitionTask(with: request) { result, error in
                guard !finished else { return }
                if let result, result.isFinal {
                    finished = true
                    continuation.resume(returning: result.bestTranscription.formattedString)
                } else if let error {
                    finished = true
                    continuation.resume(throwing: SpeechError.failed(error.localizedDescription))
                }
            }
        }
    }
}

/// Günlüğe canlı dikte: konuşurken yazıya çevirir.
@MainActor
@Observable
final class Dictation {
    private(set) var isListening = false
    /// O ana kadar anlaşılan metin.
    private(set) var partial = ""

    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?

    /// Dinlemeyi başlatır. İzin yoksa ya da tanıma kullanılamıyorsa hata fırlatır.
    func start() async throws {
        guard !isListening else { return }
        partial = ""
        if SpeechEngine.isStubbed {
            isListening = true
            partial = "Dikte denemesi"
            return
        }
        guard await SpeechEngine.requestAuthorization(),
              await AVAudioApplication.requestRecordPermission() else { throw SpeechError.denied }
        guard let recognizer = SpeechEngine.recognizer(), recognizer.isAvailable else { throw SpeechError.unavailable }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)
            let input = engine.inputNode
            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 1024, format: input.outputFormat(forBus: 0)) { buffer, _ in
                request.append(buffer)
            }
            engine.prepare()
            try engine.start()
        } catch {
            throw SpeechError.failed(error.localizedDescription)
        }
        self.request = request
        task = recognizer.recognitionTask(with: request) { [weak self] result, _ in
            guard let text = result?.bestTranscription.formattedString else { return }
            Task { @MainActor in
                guard let self, self.isListening else { return }
                self.partial = text
            }
        }
        isListening = true
    }

    /// Dinlemeyi bitirir ve anlaşılan metni döner.
    @discardableResult
    func stop() -> String {
        guard isListening else { return "" }
        isListening = false
        let text = partial
        partial = ""
        if !SpeechEngine.isStubbed {
            engine.stop()
            engine.inputNode.removeTap(onBus: 0)
            request?.endAudio()
            task?.finish()
            request = nil
            task = nil
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
        return text
    }
}

/// "Geçmişte bugün": aynı günün önceki aylardaki ve yıllardaki günlük kayıtları.
enum JournalMemories {
    enum Distance: Equatable {
        case months(Int)
        case years(Int)

        var title: String {
            switch self {
            case .months(1): String(localized: "Geçen ay bugün")
            case .months(let count): String(localized: "\(count) ay önce bugün")
            case .years(1): String(localized: "Geçen yıl bugün")
            case .years(let count): String(localized: "\(count) yıl önce bugün")
            }
        }
    }

    struct Memory: Equatable, Identifiable {
        var date: Date
        var distance: Distance
        var id: Date { date }
    }

    static let monthSteps = [1, 3, 6]
    static let maxYears = 10

    /// Bakılacak günler: 1, 3 ve 6 ay önce, sonra her yıl için aynı gün. En eski en sonda.
    static func candidates(today: Date, calendar: Calendar = .current) -> [Memory] {
        let start = calendar.startOfDay(for: today)
        var result: [Memory] = []
        for months in monthSteps {
            if let day = calendar.date(byAdding: .month, value: -months, to: start) {
                result.append(Memory(date: day, distance: .months(months)))
            }
        }
        for years in 1...maxYears {
            if let day = calendar.date(byAdding: .year, value: -years, to: start) {
                result.append(Memory(date: day, distance: .years(years)))
            }
        }
        return result
    }

    /// O günlerden kaydı olanlar. `writtenDays`: yazısı ya da ruh hali olan günlerin başlangıçları.
    static func find(writtenDays: Set<Date>, today: Date, calendar: Calendar = .current) -> [Memory] {
        candidates(today: today, calendar: calendar).filter { writtenDays.contains($0.date) }
    }
}

/// AI'dan alışkanlık önerisi. Yalnızca kullanıcı düğmeye basınca ve yalnızca
/// alışkanlık adları gönderilir; günlük ya da Sağlık verisi gönderilmez.
enum HabitSuggestionPrompt {
    static let instructions = """
    Bir alışkanlık takip uygulamasında kullanıcıya yeni alışkanlık öneriyorsun. Sana kullanıcının şu anki \
    alışkanlıklarının adları verilecek. Kullanıcı önerileri küçük düğmeler olarak görecek ve birine dokunup \
    alışkanlık olarak ekleyecek; bu yüzden her öneri tek başına anlaşılır, kısa bir alışkanlık adı olmalı.

    Var olanları tamamlayan, her gün yapılabilecek küçük ve somut alışkanlıklar öner. Listede zaten olan bir \
    alışkanlığı ya da çok benzerini önerme. Tıbbi tavsiye, ilaç ya da diyet önerme.

    Biçim: tam olarak beş öneri, her biri ayrı satırda, en fazla dört kelime. Numara, madde işareti, açıklama \
    ya da başka metin yazma. Alışkanlık adlarının dilinde yaz; liste boşsa Türkçe yaz.
    """

    static func message(existing: [String]) -> String {
        guard !existing.isEmpty else { return "Kullanıcının henüz alışkanlığı yok." }
        return "Kullanıcının alışkanlıkları:\n" + existing.map { "- \($0)" }.joined(separator: "\n")
    }

    /// Yanıtı satırlara ayırır: numara ve madde işaretlerini atar, var olanları ve tekrarları eler.
    static func parse(_ response: String, existing: [String] = [], limit: Int = 5) -> [String] {
        let taken = Set(existing.map { JournalSearch.normalized($0) })
        var seen: Set<String> = []
        var result: [String] = []
        for line in response.components(separatedBy: .newlines) {
            // Baştaki "1." / "2)" numarası ya da madde işareti atılır; "10 dakika yürü" gibi adlar bozulmaz.
            var item = line.replacingOccurrences(
                of: #"^\s*(?:[-•*]+|\d+[.)])\s*"#, with: "", options: .regularExpression
            )
            item = item.trimmingCharacters(in: CharacterSet(charactersIn: " .\"“”"))
            let key = JournalSearch.normalized(item)
            guard !item.isEmpty, item.count <= 40, !taken.contains(key), seen.insert(key).inserted else { continue }
            result.append(item)
            if result.count == limit { break }
        }
        return result
    }
}
