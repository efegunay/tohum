import UIKit
import CloudKit

/// iCloud paylaşım davetine dokunulduğunda sistem uygulamayı bu yoldan haberdar eder.
/// SwiftUI uygulama yaşam döngüsünde bunun için ayrı bir sahne temsilcisi gerekir.
final class TohumAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        configuration.delegateClass = TohumSceneDelegate.self
        return configuration
    }
}

final class TohumSceneDelegate: NSObject, UIWindowSceneDelegate {
    /// Uygulama kapalıyken davete dokunulduysa.
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        if let metadata = connectionOptions.cloudKitShareMetadata {
            Self.accept(metadata)
        }
    }

    /// Uygulama açıkken davete dokunulduysa.
    func windowScene(_ windowScene: UIWindowScene, userDidAcceptCloudKitShareWith cloudKitShareMetadata: CKShare.Metadata) {
        Self.accept(cloudKitShareMetadata)
    }

    private static func accept(_ metadata: CKShare.Metadata) {
        Task { @MainActor in
            let store = SharedHabitsStore.shared
            guard let cloud = store.backend as? CloudSharedBackend else { return }
            do {
                try await cloud.accept(metadata)
                await store.refresh()
                NotificationCenter.default.post(name: .sharedHabitsInviteAccepted, object: nil)
            } catch {
                store.errorMessage = error.localizedDescription
            }
        }
    }
}

extension Notification.Name {
    /// Davet kabul edildi: ortak alışkanlıklar ekranı açılsın.
    static let sharedHabitsInviteAccepted = Notification.Name("sharedHabitsInviteAccepted")
}
