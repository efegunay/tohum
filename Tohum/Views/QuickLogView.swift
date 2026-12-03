import SwiftUI
import SwiftData

/// Su ve kafein hızlı ekleme: tek dokunuşla bardak, şişe, kahve ya da çay.
struct QuickLogView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @AppStorage(QuickLog.healthKey) private var writesToHealth = false
    @State private var day = QuickLog.today()
    @State private var showingDenied = false

    private var waterText: String {
        day.waterLiters.formatted(.number.precision(.fractionLength(0...2)))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Bugün \(waterText) L")
                        .font(.title3.weight(.semibold))
                        .accessibilityIdentifier("waterTotal")
                    drinkButtons(QuickDrink.water, tint: .blue)
                } header: {
                    Text("Su")
                }
                Section {
                    Text("Bugün \(Int(day.total(.caffeine))) mg")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(day.total(.caffeine) > QuickLog.caffeineGuide ? Color.orange : Color.primary)
                        .accessibilityIdentifier("caffeineTotal")
                    drinkButtons(QuickDrink.caffeine, tint: .brown)
                } header: {
                    Text("Kafein")
                } footer: {
                    Text("Miktarlar yaklaşık porsiyon değerleridir. Yetişkinler için sık anılan üst sınır günde 400 mg'dır.")
                }
                if !day.entries.isEmpty {
                    Section {
                        Button("Son eklemeyi geri al", systemImage: "arrow.uturn.backward") {
                            Task {
                                day = await QuickLog.undoLast()
                                await HealthSync.syncToday(in: context)
                            }
                        }
                        .accessibilityIdentifier("intakeUndo")
                    }
                }
                if HealthWriter.showsSettings {
                    Section {
                        Toggle("Su ve kafeini Sağlık'a yaz", isOn: $writesToHealth)
                            .accessibilityIdentifier("intakeHealthToggle")
                    } footer: {
                        Text("Açarsan her ekleme Sağlık uygulamasına da yazılır. Su alışkanlığın her iki durumda da ilerler; başka uygulamadan Sağlık'a giren su da sayılır, aynı su iki kez sayılmaz.")
                    }
                }
            }
            .navigationTitle("Su ve kafein")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Bitti") { dismiss() }
                }
            }
            .onChange(of: writesToHealth) { _, on in
                guard on else { return }
                Task {
                    if !(await HealthWriter.requestIntakeAccess()), HealthWriter.isAvailable {
                        writesToHealth = false
                        showingDenied = true
                    }
                }
            }
            .alert("Sağlık izni kapalı", isPresented: $showingDenied) {
                Button("Tamam") {}
            } message: {
                Text("Yazma izni verilmedi. Sağlık uygulamasında Paylaşım bölümünden Tohum için izinleri açabilirsin.")
            }
        }
    }

    private func drinkButtons(_ drinks: [QuickDrink], tint: Color) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(drinks) { drink in
                    Button {
                        Task {
                            day = await QuickLog.add(drink)
                            // Su alışkanlığı varsa ilerlesin, hedef dolduysa hemen işaretlensin.
                            if drink.kind == .water { await HealthSync.syncToday(in: context) }
                        }
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: drink.symbol).font(.title3)
                            Text(verbatim: drink.title).font(.caption)
                            Text(verbatim: drink.amountText).font(.caption2).foregroundStyle(.secondary)
                        }
                        .frame(minWidth: 72, minHeight: 64)
                    }
                    .buttonStyle(.bordered)
                    .tint(tint)
                    .accessibilityIdentifier(drink.id)
                }
            }
        }
    }
}

#Preview {
    QuickLogView()
        .modelContainer(try! SharedStore.inMemoryContainer())
}
