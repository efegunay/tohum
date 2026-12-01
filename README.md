# Tohum

Ücretsiz ve açık kaynak iOS alışkanlık takibi ve günlük uygulaması. Hesap yok, reklam yok, paywall yok. Veriler telefonda ve kullanıcının kendi iCloud hesabında durur.

## Durum

Faz 0: uygulama iskeleti ve veri modeli. Şu an alışkanlık ekleyebilir, bugünü işaretleyebilir, seriyi ve son 7 günü görebilirsin.

## Çalıştırma

1. [XcodeGen](https://github.com/yonaskolb/XcodeGen) kur: `brew install xcodegen`
2. Depo klasöründe `xcodegen generate` çalıştır.
3. `Tohum.xcodeproj` dosyasını Xcode'da aç, bir simülatör ya da kendi iPhone'unu seç ve çalıştır (⌘R).

Gereken: Xcode 16 ya da üstü, iOS 18 ya da üstü.

## Yapı

- `Tohum/Models`: SwiftData modelleri (Habit, HabitLog, JournalEntry). iCloud senkronuna uygun yazıldı.
- `Tohum/Logic`: seri hesabı. Seri saklanmaz, kayıtlardan hesaplanır.
- `Tohum/Views`: SwiftUI ekranları.
- `TohumTests`: birim testleri.

## Lisans

MIT
