import Foundation
import CloudKit

/// Ortak alışkanlıkların iCloud tarafı. Kişisel veriler (SwiftData) buraya karışmaz:
/// ortak alışkanlıklar, sahibinin özel veritabanında ayrı bir alanda ("Ortak") durur ve
/// o alan iCloud paylaşımıyla davet edilen kişilere açılır. Davetli, aynı kayıtları
/// kendi "benimle paylaşılanlar" veritabanında görür ve oraya yazar.
final class CloudSharedBackend: SharedHabitsBackend {
    static let zoneName = "Ortak"
    static let habitType = "SharedHabit"
    static let markType = "SharedMark"

    let container = CKContainer(identifier: SharedStore.cloudContainerID)
    private var privateDB: CKDatabase { container.privateCloudDatabase }
    private var sharedDB: CKDatabase { container.sharedCloudDatabase }

    private var ownZoneID: CKRecordZone.ID {
        CKRecordZone.ID(zoneName: Self.zoneName, ownerName: CKCurrentUserDefaultName)
    }

    func currentUserID() async throws -> String {
        try await container.userRecordID().recordName
    }

    private func database(for zone: SharedZoneRef) -> CKDatabase {
        zone.isMine ? privateDB : sharedDB
    }

    private func zoneID(for zone: SharedZoneRef) -> CKRecordZone.ID {
        CKRecordZone.ID(zoneName: zone.zoneName, ownerName: zone.ownerName)
    }

    // MARK: Okuma

    func load() async throws -> SharedSnapshot {
        var snapshot = SharedSnapshot()
        // Benimle paylaşılan alanlar.
        let sharedZones = (try? await sharedDB.allRecordZones()) ?? []
        for zone in sharedZones {
            let ref = SharedZoneRef(zoneName: zone.zoneID.zoneName, ownerName: zone.zoneID.ownerName, isMine: false)
            try await read(zoneID: zone.zoneID, from: sharedDB, ref: ref, into: &snapshot)
            snapshot.hasPartner = true
        }
        // Kendi alanım (varsa).
        let ownZones = try await privateDB.allRecordZones()
        if ownZones.contains(where: { $0.zoneID.zoneName == Self.zoneName }) {
            let ref = SharedZoneRef(zoneName: Self.zoneName, ownerName: CKCurrentUserDefaultName, isMine: true)
            try await read(zoneID: ownZoneID, from: privateDB, ref: ref, into: &snapshot)
            if let share = try? await existingShare(), share.participants.count > 1 {
                snapshot.hasPartner = true
            }
        }
        snapshot.habits.sort { $0.createdAt < $1.createdAt }
        return snapshot
    }

    private func read(
        zoneID: CKRecordZone.ID,
        from database: CKDatabase,
        ref: SharedZoneRef,
        into snapshot: inout SharedSnapshot
    ) async throws {
        var token: CKServerChangeToken?
        var more = true
        while more {
            let changes = try await database.recordZoneChanges(inZoneWith: zoneID, since: token)
            for (_, result) in changes.modificationResultsByID {
                guard let record = try? result.get().record else { continue }
                switch record.recordType {
                case Self.habitType:
                    snapshot.habits.append(SharedHabitItem(
                        id: record.recordID.recordName,
                        zone: ref,
                        name: record["name"] as? String ?? "",
                        icon: record["icon"] as? String ?? "leaf",
                        createdAt: record["createdAt"] as? Date ?? record.creationDate ?? Date()
                    ))
                case Self.markType:
                    guard let habitID = record["habitID"] as? String,
                          let day = record["day"] as? String,
                          let userID = record["userID"] as? String else { continue }
                    snapshot.marks.append(SharedMark(
                        habitID: habitID, day: day, userID: userID, person: record["person"] as? String ?? ""
                    ))
                default:
                    continue
                }
            }
            token = changes.changeToken
            more = changes.moreComing
        }
    }

    // MARK: Yazma

    /// Yeni alışkanlık: bir ortağın alanına davetliysem oraya, değilsem kendi alanıma eklenir.
    func addHabit(name: String, icon: String) async throws {
        let database: CKDatabase
        let zoneID: CKRecordZone.ID
        if let shared = try? await sharedDB.allRecordZones().first {
            database = sharedDB
            zoneID = shared.zoneID
        } else {
            try await ensureOwnZone()
            database = privateDB
            zoneID = ownZoneID
        }
        let record = CKRecord(recordType: Self.habitType, recordID: CKRecord.ID(recordName: UUID().uuidString, zoneID: zoneID))
        record["name"] = name
        record["icon"] = icon
        record["createdAt"] = Date()
        try await database.save(record)
    }

    func deleteHabit(_ habit: SharedHabitItem) async throws {
        let database = database(for: habit.zone)
        let zoneID = zoneID(for: habit.zone)
        // Alışkanlığın işaretleri de silinir.
        var snapshot = SharedSnapshot()
        try await read(zoneID: zoneID, from: database, ref: habit.zone, into: &snapshot)
        let markIDs = snapshot.marks.filter { $0.habitID == habit.id }.map {
            CKRecord.ID(recordName: SharedMath.markName(habitID: $0.habitID, day: $0.day, userID: $0.userID), zoneID: zoneID)
        }
        let ids = [CKRecord.ID(recordName: habit.id, zoneID: zoneID)] + markIDs
        _ = try await database.modifyRecords(saving: [], deleting: ids)
    }

    func setMark(_ on: Bool, habit: SharedHabitItem, day: String, userID: String, person: String) async throws {
        let database = database(for: habit.zone)
        let recordID = CKRecord.ID(
            recordName: SharedMath.markName(habitID: habit.id, day: day, userID: userID),
            zoneID: zoneID(for: habit.zone)
        )
        if on {
            let record = CKRecord(recordType: Self.markType, recordID: recordID)
            record["habitID"] = habit.id
            record["day"] = day
            record["userID"] = userID
            record["person"] = person
            // Aynı işaret başka cihazdan atılmışsa üstüne yazılır; hata sayılmaz.
            _ = try await database.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
        } else {
            _ = try await database.modifyRecords(saving: [], deleting: [recordID])
        }
    }

    // MARK: Paylaşım

    private func ensureOwnZone() async throws {
        _ = try await privateDB.save(CKRecordZone(zoneID: ownZoneID))
    }

    private func existingShare() async throws -> CKShare? {
        let shareID = CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: ownZoneID)
        return try await privateDB.record(for: shareID) as? CKShare
    }

    /// Davet için paylaşım kaydı: varsa o, yoksa yenisi. Yalnızca davet edilenler katılabilir.
    func shareForInvite() async throws -> CKShare {
        try await ensureOwnZone()
        if let share = try? await existingShare() { return share }
        let share = CKShare(recordZoneID: ownZoneID)
        share[CKShare.SystemFieldKey.title] = String(localized: "Tohum ortak alışkanlıklar") as CKRecordValue
        share.publicPermission = .none
        let result = try await privateDB.modifyRecords(saving: [share], deleting: [])
        if let saved = try result.saveResults[share.recordID]?.get() as? CKShare { return saved }
        return share
    }

    /// Davet bağlantısına dokunulduğunda paylaşımı kabul eder.
    func accept(_ metadata: CKShare.Metadata) async throws {
        _ = try await container.accept(metadata)
    }
}
