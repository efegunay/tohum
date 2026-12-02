import SwiftUI
import SwiftData

/// Süren antrenmanın ekranı: geçen süre, "Bitir ve kaydet" ve "Vazgeç".
struct WorkoutSessionView: View {
    let session: WorkoutRecorder.Active
    /// Antrenman bitince ya da vazgeçilince çağrılır.
    var onEnd: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var saving = false
    @State private var confirmingDiscard = false
    @State private var tooShort = false
    @State private var saveFailed = false

    private var kind: WorkoutKind { WorkoutKind(rawValue: session.activityType) ?? .walking }

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Spacer()
                Image(systemName: kind.symbol)
                    .font(.system(size: 72))
                    .foregroundStyle(.green)
                Text(verbatim: session.habitName)
                    .font(.title.weight(.semibold))
                    .multilineTextAlignment(.center)
                // Sistem sayacı: uygulama arkadayken de doğru süreyi gösterir.
                Text(session.startedAt, style: .timer)
                    .font(.system(size: 64, weight: .semibold, design: .rounded).monospacedDigit())
                    .accessibilityIdentifier("workoutTimer")
                heartRate
                Text("Ekranı kapatabilir ya da uygulamadan çıkabilirsin; süre işlemeye devam eder.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Spacer()
                Button {
                    Task { await finish() }
                } label: {
                    Text("Bitir ve kaydet").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(.green)
                .disabled(saving)
                .accessibilityIdentifier("workoutFinish")
                Button("Vazgeç", role: .destructive) { confirmingDiscard = true }
                    .accessibilityIdentifier("workoutDiscard")
            }
            .padding(24)
            .navigationTitle(Text(verbatim: kind.title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Küçült") { dismiss() }
                }
            }
            .confirmationDialog("Antrenman kaydedilmesin mi?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
                Button("Kaydetmeden bitir", role: .destructive) {
                    WorkoutRecorder.discard()
                    onEnd()
                    dismiss()
                }
                Button("Devam et", role: .cancel) {}
            }
            .alert("Antrenman çok kısa", isPresented: $tooShort) {
                Button("Tamam") {
                    onEnd()
                    dismiss()
                }
            } message: {
                Text("Bir dakikadan kısa antrenmanlar Sağlık'a yazılmaz.")
            }
            // İki uyarı aynı görünüme bağlanmasın diye bu ayrı bir arka plan görünümünde durur.
            .background {
                Color.clear
                    .alert("Antrenman Sağlık'a kaydedilemedi", isPresented: $saveFailed) {
                        Button("Tamam") {
                            onEnd()
                            dismiss()
                        }
                    } message: {
                        Text("Sağlık uygulamasında Paylaşım bölümünden Tohum'un antrenman yazma iznini kontrol et.")
                    }
            }
        }
    }

    @ViewBuilder
    private var heartRate: some View {
        if let bpm = HeartRateMonitor.shared.current {
            HStack(spacing: 6) {
                Image(systemName: "heart.fill").foregroundStyle(.red)
                Text("\(HeartRateMath.text(bpm)) atım/dk")
                    .font(.title3.weight(.semibold).monospacedDigit())
                if let average = HeartRateMonitor.shared.average {
                    Text("ort. \(HeartRateMath.text(average))")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("workoutHeartRate")
        } else if WorkoutRecorder.canWrite {
            Label("AirPods Pro 3 ya da Apple Watch takılıysa nabzın burada görünür.", systemImage: "heart")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private func finish() async {
        saving = true
        let result = await WorkoutRecorder.finish()
        // Yeni antrenman alışkanlığın hedefini doldurduysa hemen işaretlensin.
        await HealthSync.syncToday(in: context)
        saving = false
        switch result {
        case .saved:
            onEnd()
            dismiss()
        case .tooShort:
            tooShort = true
        case .failed:
            saveFailed = true
        }
    }
}
