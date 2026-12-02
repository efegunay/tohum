import Foundation

/// Ortak alışkanlık: iki (ya da daha çok) kişinin birlikte takip ettiği, herkesin
/// kendi işaretini attığı alışkanlık. Kişisel alışkanlıklardan ayrı durur ve
/// yalnızca davet edilen kişilerle, iCloud paylaşımı üzerinden eşitlenir.
struct SharedHabitItem: Identifiable, Equatable {
    var id: String
    /// Hangi paylaşım alanında durduğu (kayıt silerken ve işaretlerken gerekir).
    var zone: SharedZoneRef
    var name: String
    var icon: String
    var createdAt: Date
}

struct SharedZoneRef: Hashable {
    var zoneName: String
    var ownerName: String
    /// Bu alanın sahibi ben miyim (kendi iCloud'umda mı duruyor)?
    var isMine: Bool
}

struct SharedMark: Equatable, Hashable {
    var habitID: String
    /// "2026-12-02" biçiminde gün.
    var day: String
    var userID: String
    var person: String
}

struct SharedSnapshot: Equatable {
    var habits: [SharedHabitItem] = []
    var marks: [SharedMark] = []
    /// Davet gönderilmiş ya da kabul edilmiş bir paylaşım var mı?
    var hasPartner = false
}

enum SharedMath {
    static func dayKey(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// İşaret kaydının adı: aynı kişi aynı güne iki kez işaret atamaz.
    static func markName(habitID: String, day: String, userID: String) -> String {
        "mark|\(habitID)|\(day)|\(userID)"
    }

    /// Son `days` günün anahtarları, bugünden geriye.
    static func recentDays(_ days: Int, endingAt today: Date, calendar: Calendar = .current) -> [String] {
        let start = calendar.startOfDay(for: today)
        return (0..<days).compactMap { calendar.date(byAdding: .day, value: -$0, to: start).map { dayKey($0, calendar: calendar) } }
    }

    struct PersonStatus: Equatable, Identifiable {
        var userID: String
        var person: String
        var doneToday: Bool
        /// Son yedi günde (bugün dahil) kaç gün yaptı.
        var weekCount: Int
        var isMe: Bool
        var id: String { userID }
    }

    /// Bir alışkanlık için kişilerin durumu: önce ben, sonra diğerleri ada göre.
    /// Hiç işareti olmasa da "ben" listede yer alır.
    static func statuses(
        habitID: String,
        marks: [SharedMark],
        me: (userID: String, person: String),
        today: Date,
        calendar: Calendar = .current
    ) -> [PersonStatus] {
        let week = Set(recentDays(7, endingAt: today, calendar: calendar))
        let todayKey = dayKey(today, calendar: calendar)
        let mine = marks.filter { $0.habitID == habitID }
        var byUser: [String: [SharedMark]] = [:]
        for mark in mine { byUser[mark.userID, default: []].append(mark) }
        var result: [PersonStatus] = []
        for (userID, list) in byUser {
            let isMe = userID == me.userID
            // Adı en son yazdığı işaretten alınır (adını sonradan değiştirmiş olabilir).
            let name = isMe ? me.person : (list.max { $0.day < $1.day }?.person ?? "")
            result.append(PersonStatus(
                userID: userID,
                person: name,
                doneToday: list.contains { $0.day == todayKey },
                weekCount: Set(list.map(\.day)).intersection(week).count,
                isMe: isMe
            ))
        }
        if !result.contains(where: \.isMe) {
            result.append(PersonStatus(userID: me.userID, person: me.person, doneToday: false, weekCount: 0, isMe: true))
        }
        return result.sorted { a, b in
            if a.isMe != b.isMe { return a.isMe }
            return a.person.localizedCaseInsensitiveCompare(b.person) == .orderedAscending
        }
    }

    /// Bugün herkes yaptı mı (en az iki kişi varsa anlamlıdır)?
    static func everyoneDone(_ statuses: [PersonStatus]) -> Bool {
        statuses.count >= 2 && statuses.allSatisfy(\.doneToday)
    }

    /// Birlikte seri: bugünden (bugün eksikse dünden) geriye, listedeki herkesin işaret attığı gün sayısı.
    static func togetherStreak(
        habitID: String,
        marks: [SharedMark],
        userIDs: Set<String>,
        today: Date,
        calendar: Calendar = .current
    ) -> Int {
        guard userIDs.count >= 2 else { return 0 }
        var doneBy: [String: Set<String>] = [:]
        for mark in marks where mark.habitID == habitID { doneBy[mark.day, default: []].insert(mark.userID) }
        let days = recentDays(366, endingAt: today, calendar: calendar)
        var streak = 0
        for (index, day) in days.enumerated() {
            if userIDs.isSubset(of: doneBy[day] ?? []) {
                streak += 1
            } else if index == 0 {
                continue
            } else {
                break
            }
        }
        return streak
    }
}

/// Ortak alışkanlıkların saklandığı yer: gerçek cihazda iCloud paylaşımı, testlerde bellek.
protocol SharedHabitsBackend {
    /// Bu kullanıcının paylaşım içindeki kimliği.
    func currentUserID() async throws -> String
    func load() async throws -> SharedSnapshot
    func addHabit(name: String, icon: String) async throws
    func deleteHabit(_ habit: SharedHabitItem) async throws
    func setMark(_ on: Bool, habit: SharedHabitItem, day: String, userID: String, person: String) async throws
}

/// Testler için: her şey bellekte durur, "Ebru" adında hazır bir ortak vardır.
final class MemorySharedBackend: SharedHabitsBackend {
    private var snapshot = SharedSnapshot(hasPartner: true)
    private let zone = SharedZoneRef(zoneName: "Ortak", ownerName: "ben", isMine: true)
    static let partnerID = "ortak-ebru"

    func currentUserID() async throws -> String { "ben" }

    func load() async throws -> SharedSnapshot { snapshot }

    func addHabit(name: String, icon: String) async throws {
        let item = SharedHabitItem(id: UUID().uuidString, zone: zone, name: name, icon: icon, createdAt: Date())
        snapshot.habits.append(item)
        // Ortak bugün yapmış gibi: ekranda iki kişi de görünsün.
        snapshot.marks.append(SharedMark(habitID: item.id, day: SharedMath.dayKey(Date()), userID: Self.partnerID, person: "Ebru"))
    }

    func deleteHabit(_ habit: SharedHabitItem) async throws {
        snapshot.habits.removeAll { $0.id == habit.id }
        snapshot.marks.removeAll { $0.habitID == habit.id }
    }

    func setMark(_ on: Bool, habit: SharedHabitItem, day: String, userID: String, person: String) async throws {
        snapshot.marks.removeAll { $0.habitID == habit.id && $0.day == day && $0.userID == userID }
        if on { snapshot.marks.append(SharedMark(habitID: habit.id, day: day, userID: userID, person: person)) }
    }
}

/// Ekranın okuduğu durum.
@MainActor
@Observable
final class SharedHabitsStore {
    static let shared = SharedHabitsStore()
    static let nameKey = "sharedDisplayName"

    private(set) var snapshot = SharedSnapshot()
    private(set) var userID = ""
    private(set) var isLoading = false
    var errorMessage: String?

    let backend: SharedHabitsBackend

    init(backend: SharedHabitsBackend? = nil) {
        if let backend {
            self.backend = backend
        } else if SharedStore.currentMode == .memory {
            // Yalnızca ekran testlerinde: bellekte duran sahte paylaşım.
            self.backend = MemorySharedBackend()
        } else {
            self.backend = CloudSharedBackend()
        }
    }

    /// Ortakların göreceği ad. Boşsa "Ben".
    var displayName: String {
        get {
            let saved = UserDefaults.standard.string(forKey: Self.nameKey)?.trimmingCharacters(in: .whitespaces) ?? ""
            return saved.isEmpty ? String(localized: "Ben") : saved
        }
        set { UserDefaults.standard.set(newValue, forKey: Self.nameKey) }
    }

    func statuses(for habit: SharedHabitItem, today: Date = Date()) -> [SharedMath.PersonStatus] {
        SharedMath.statuses(habitID: habit.id, marks: snapshot.marks, me: (userID, displayName), today: today)
    }

    func refresh() async {
        isLoading = true
        defer { isLoading = false }
        do {
            if userID.isEmpty { userID = try await backend.currentUserID() }
            snapshot = try await backend.load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func add(name: String, icon: String) async {
        await run { try await self.backend.addHabit(name: name, icon: icon) }
    }

    func delete(_ habit: SharedHabitItem) async {
        await run { try await self.backend.deleteHabit(habit) }
    }

    func toggleToday(_ habit: SharedHabitItem, today: Date = Date()) async {
        let day = SharedMath.dayKey(today)
        let done = snapshot.marks.contains { $0.habitID == habit.id && $0.day == day && $0.userID == userID }
        let id = userID, name = displayName
        await run { try await self.backend.setMark(!done, habit: habit, day: day, userID: id, person: name) }
    }

    private func run(_ work: @escaping () async throws -> Void) async {
        do {
            if userID.isEmpty { userID = try await backend.currentUserID() }
            try await work()
            snapshot = try await backend.load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
