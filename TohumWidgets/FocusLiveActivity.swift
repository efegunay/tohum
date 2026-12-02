import ActivityKit
import AppIntents
import WidgetKit
import SwiftUI

/// Odak oturumunun kilit ekranı ve Dynamic Island görünümü.
struct FocusLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FocusActivityAttributes.self) { context in
            LockScreenView(context: context)
                .padding(16)
                .activitySystemActionForegroundColor(.green)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label {
                        Text(verbatim: context.attributes.habitName)
                            .font(.subheadline.weight(.medium))
                            .lineLimit(1)
                    } icon: {
                        Image(systemName: context.attributes.habitIcon)
                            .foregroundStyle(phaseAccent(context.state.phase))
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    timerText(context.state)
                        .font(.title3.weight(.semibold))
                        .monospacedDigit()
                        .multilineTextAlignment(.trailing)
                        .foregroundStyle(phaseAccent(context.state.phase))
                        .frame(maxWidth: 78)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 6) {
                        if context.state.pausedAt == nil && context.state.countsDown {
                            ProgressView(
                                timerInterval: context.state.timerStart...context.state.timerEnd,
                                countsDown: true
                            ) {
                                EmptyView()
                            } currentValueLabel: {
                                EmptyView()
                            }
                            .labelsHidden()
                            .tint(phaseAccent(context.state.phase))
                        }
                        Text(statusText(context))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        liveControls(context.state.phase)
                    }
                }
            } compactLeading: {
                progressIndicator(context.state)
                    .frame(width: 22, height: 22)
            } compactTrailing: {
                timerText(context.state)
                    .monospacedDigit()
                    .multilineTextAlignment(.trailing)
                    .foregroundStyle(phaseAccent(context.state.phase))
                    .frame(maxWidth: 52)
            } minimal: {
                progressIndicator(context.state)
                    .frame(width: 20, height: 20)
            }
        }
    }
}

private struct LockScreenView: View {
    let context: ActivityViewContext<FocusActivityAttributes>

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                Image(systemName: context.attributes.habitIcon)
                    .font(.title2)
                    .foregroundStyle(phaseAccent(context.state.phase))
                    .frame(width: 40)

                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: context.attributes.habitName)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text(statusText(context))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                timerText(context.state)
                    .font(.system(size: 30, weight: .light, design: .rounded))
                    .monospacedDigit()
                    .multilineTextAlignment(.trailing)
                    .frame(width: 110, alignment: .trailing)
            }
            liveControls(context.state.phase)
        }
    }
}

// MARK: Ortak parçalar

private typealias FocusState = FocusActivityAttributes.ContentState
private typealias FocusPhase = FocusActivityAttributes.Phase

private func timerText(_ state: FocusState) -> Text {
    // Duraklatma / mola: sayaç donmalı, bu yüzden değer sabit metin olarak gösterilir.
    if let paused = state.pausedAt {
        let seconds = state.countsDown
            ? max(0, Int(state.timerEnd.timeIntervalSince(paused)))
            : max(0, Int(paused.timeIntervalSince(state.timerStart)))
        return Text(verbatim: staticTime(seconds))
    }
    // Çalışıyor: sistem kendi sayar (uygulama uyurken bile).
    if state.countsDown {
        // Süre dolduysa aralık geçersiz olmasın diye sabit 00:00 gösterilir.
        guard state.timerEnd > Date() else { return Text(verbatim: staticTime(0)) }
        return Text(timerInterval: Date()...state.timerEnd, countsDown: true)
    }
    return Text(timerInterval: state.timerStart...state.timerEnd, countsDown: false)
}

private func staticTime(_ seconds: Int) -> String {
    if seconds >= 3600 {
        return String(format: "%d:%02d:%02d", seconds / 3600, (seconds % 3600) / 60, seconds % 60)
    }
    return String(format: "%02d:%02d", seconds / 60, seconds % 60)
}

private func phaseAccent(_ phase: FocusPhase) -> Color {
    switch phase {
    case .running: return .green
    case .paused: return .secondary
    case .onBreak: return .teal
    case .overrun: return .orange
    }
}

/// Geri sayım sürerken kalan süreyi gösteren halka; diğer durumlarda durum simgesi.
@ViewBuilder
private func progressIndicator(_ state: FocusState) -> some View {
    if state.pausedAt == nil && state.countsDown {
        ProgressView(timerInterval: state.timerStart...state.timerEnd, countsDown: true) {
            EmptyView()
        } currentValueLabel: {
            EmptyView()
        }
        .progressViewStyle(.circular)
        .tint(phaseAccent(state.phase))
        .labelsHidden()
    } else {
        Image(systemName: phaseIcon(state.phase))
            .foregroundStyle(phaseAccent(state.phase))
    }
}

private func liveControls(_ phase: FocusPhase) -> some View {
    HStack(spacing: 10) {
        Button(intent: ToggleFocusIntent()) {
            Label {
                Text(toggleTitle(phase))
            } icon: {
                Image(systemName: phase == .running || phase == .overrun ? "leaf.fill" : "play.fill")
            }
            .font(.caption.weight(.semibold))
            .frame(maxWidth: .infinity)
        }
        .tint(phase == .running || phase == .overrun ? .teal : .green)

        Button(intent: EndFocusIntent()) {
            Label("Bitir", systemImage: "stop.fill")
                .font(.caption.weight(.semibold))
                .frame(maxWidth: .infinity)
        }
        .tint(.red)
    }
    .buttonStyle(.bordered)
    .buttonBorderShape(.capsule)
}

private func toggleTitle(_ phase: FocusPhase) -> LocalizedStringKey {
    switch phase {
    case .running, .overrun: return "Mola"
    case .onBreak: return "Molayı bitir"
    case .paused: return "Sürdür"
    }
}

private func phaseIcon(_ phase: FocusPhase) -> String {
    switch phase {
    case .running: return "timer"
    case .paused: return "pause.circle"
    case .onBreak: return "leaf.fill"
    case .overrun: return "flame.fill"
    }
}

/// Geri sayım bitiş anında eskimiş sayılır (uygulama uyurken güncelleyemez);
/// o zaman "Süre doldu" yazar, uygulama açılınca kendi durumunu yeniden gönderir.
private func statusText(_ context: ActivityViewContext<FocusActivityAttributes>) -> LocalizedStringKey {
    let state = context.state
    if state.pausedAt == nil, state.countsDown, context.isStale || state.timerEnd <= Date() {
        return "Süre doldu"
    }
    return phaseStatus(state.phase)
}

private func phaseStatus(_ phase: FocusPhase) -> LocalizedStringKey {
    switch phase {
    case .running: return "Odaklanıyorsun"
    case .paused: return "Duraklatıldı"
    case .onBreak: return "Molada"
    case .overrun: return "Devam ediyorsun"
    }
}
