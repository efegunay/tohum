import SwiftUI
import CloudKit

/// Ortak alışkanlıklar: davet ettiğin kişiyle birlikte takip edilen, herkesin kendi işaretini attığı alışkanlıklar.
struct SharedHabitsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var store = SharedHabitsStore.shared
    @State private var newName = ""
    @State private var displayName = SharedHabitsStore.shared.displayName
    @State private var invite: InviteShare?
    @State private var preparingInvite = false
    @State private var deleting: SharedHabitItem?

    private struct InviteShare: Identifiable {
        let share: CKShare
        let container: CKContainer
        var id: String { share.recordID.recordName }
    }

    private var trimmedName: String { newName.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        NavigationStack {
            List {
                if store.snapshot.habits.isEmpty && !store.isLoading {
                    Section {
                        Text("Birlikte yapmak istediğiniz bir alışkanlık ekle, sonra karşı tarafı davet et. Herkes kendi işaretini atar; ikiniz de yapınca gün birlikte tamamlanmış sayılır.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("sharedEmpty")
                    }
                }
                ForEach(store.snapshot.habits) { habit in
                    Section {
                        habitRows(habit)
                    }
                }
                Section {
                    HStack {
                        TextField("Ortak alışkanlığın adı", text: $newName)
                            .accessibilityIdentifier("sharedName")
                        Button("Ekle") {
                            let name = trimmedName
                            newName = ""
                            Task { await store.add(name: name, icon: "person.2") }
                        }
                        .disabled(trimmedName.isEmpty)
                        .accessibilityIdentifier("sharedAdd")
                    }
                } header: {
                    Text("Yeni ortak alışkanlık")
                }
                Section {
                    TextField("Adın", text: $displayName)
                        .accessibilityIdentifier("sharedDisplayName")
                        .onChange(of: displayName) { _, name in store.displayName = name }
                    if store.backend is CloudSharedBackend {
                        Button {
                            Task { await prepareInvite() }
                        } label: {
                            HStack {
                                Label {
                                    store.snapshot.hasPartner ? Text("Paylaşımı yönet") : Text("Davet et")
                                } icon: {
                                    Image(systemName: "person.badge.plus")
                                }
                                if preparingInvite {
                                    Spacer()
                                    ProgressView()
                                }
                            }
                        }
                        .disabled(preparingInvite)
                        .accessibilityIdentifier("sharedInvite")
                    }
                } header: {
                    Text("Paylaşım")
                } footer: {
                    Text("Davet iCloud üzerinden gider; yalnızca davet ettiğin kişi katılabilir. Karşı taraf yalnızca ortak alışkanlıkları ve buradaki adını görür. Kişisel alışkanlıkların, günlüğün ve Sağlık verilerin paylaşılmaz.")
                }
            }
            .overlay {
                if store.isLoading && store.snapshot.habits.isEmpty { ProgressView() }
            }
            .refreshable { await store.refresh() }
            .navigationTitle("Ortak alışkanlıklar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Bitti") { dismiss() }
                }
            }
            .task { await store.refresh() }
            .sheet(item: $invite, onDismiss: { Task { await store.refresh() } }) { item in
                CloudSharingSheet(share: item.share, container: item.container)
                    .ignoresSafeArea()
            }
            .alert(
                "Ortak alışkanlıklar",
                isPresented: Binding(get: { store.errorMessage != nil }, set: { if !$0 { store.errorMessage = nil } })
            ) {
                Button("Tamam") {}
            } message: {
                Text(verbatim: store.errorMessage ?? "")
            }
            .confirmationDialog(
                "Ortak alışkanlık silinsin mi?",
                isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                titleVisibility: .visible,
                presenting: deleting
            ) { habit in
                Button("Herkes için sil", role: .destructive) {
                    Task { await store.delete(habit) }
                }
                Button("Vazgeç", role: .cancel) {}
            } message: { _ in
                Text("Alışkanlık ve bütün işaretleri, paylaştığın kişide de silinir.")
            }
        }
    }

    @ViewBuilder
    private func habitRows(_ habit: SharedHabitItem) -> some View {
        let statuses = store.statuses(for: habit)
        let mine = statuses.first { $0.isMe }
        let streak = SharedMath.togetherStreak(
            habitID: habit.id, marks: store.snapshot.marks, userIDs: Set(statuses.map(\.userID)), today: Date()
        )
        HStack(spacing: 12) {
            Button {
                Task { await store.toggleToday(habit) }
            } label: {
                Image(systemName: mine?.doneToday == true ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(mine?.doneToday == true ? Color.green : Color.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(mine?.doneToday == true ? Text("İşareti kaldır") : Text("Tamamlandı olarak işaretle"))
            .accessibilityIdentifier("sharedToggle")
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: habit.name).font(.headline)
                if SharedMath.everyoneDone(statuses) {
                    Text("Bugün birlikte tamamlandı")
                        .font(.caption)
                        .foregroundStyle(.green)
                        .accessibilityIdentifier("sharedTogether")
                }
                if streak > 1 {
                    Text("Birlikte \(streak) gün")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .swipeActions {
            Button("Sil", systemImage: "trash", role: .destructive) { deleting = habit }
        }
        ForEach(statuses) { status in
            HStack {
                Image(systemName: status.doneToday ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(status.doneToday ? Color.green : Color.secondary)
                Text(verbatim: status.person)
                Spacer()
                Text("7 günde \(status.weekCount)")
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .font(.subheadline)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(status.isMe ? "sharedMe" : "sharedPartner")
        }
    }

    private func prepareInvite() async {
        guard let cloud = store.backend as? CloudSharedBackend else { return }
        preparingInvite = true
        defer { preparingInvite = false }
        do {
            invite = InviteShare(share: try await cloud.shareForInvite(), container: cloud.container)
        } catch {
            store.errorMessage = error.localizedDescription
        }
    }
}

/// Sistemin iCloud paylaşım ekranı: kişi ekleme, bağlantı gönderme, paylaşımı durdurma.
private struct CloudSharingSheet: UIViewControllerRepresentable {
    let share: CKShare
    let container: CKContainer

    func makeUIViewController(context: Context) -> UICloudSharingController {
        let controller = UICloudSharingController(share: share, container: container)
        controller.availablePermissions = [.allowReadWrite, .allowPrivate]
        return controller
    }

    func updateUIViewController(_ controller: UICloudSharingController, context: Context) {}
}

#Preview {
    SharedHabitsView()
}
