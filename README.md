# Tohum

Ücretsiz ve açık kaynak iOS alışkanlık takibi ve günlük uygulaması. Hesap yok, reklam yok, paywall yok. Veriler telefonda ve kullanıcının kendi iCloud hesabında durur.

## Durum

Faz 2 sürüyor. Şu an alışkanlık ekleyip düzenleyebilir, bugünü işaretleyebilir, seriyi ve son 7 günü görebilir, alışkanlık başına günlük hatırlatıcı kurabilir, ana ekran ve kilit ekranı widget'larını kullanabilir, istatistiklerini görebilir, günün sorusu ve ruh haliyle günlük tutabilir, istersen yazına AI yorumu alabilirsin (cihaz üstü Apple AI ya da kendi Anthropic, OpenAI ya da Google API anahtarın; anahtar yalnızca Anahtar Zinciri'nde durur, istekler telefondan doğrudan sağlayıcıya gider). Veriler aynı iCloud hesabındaki cihazlar arasında eşitlenir.

## Çalıştırma

1. [XcodeGen](https://github.com/yonaskolb/XcodeGen) kur: `brew install xcodegen`
2. Depo klasöründe `xcodegen generate` çalıştır.
3. `Tohum.xcodeproj` dosyasını Xcode'da aç, bir simülatör ya da kendi iPhone'unu seç ve çalıştır (⌘R).

Gerçek bir iPhone'da çalıştırmak için `Config/Local.xcconfig.example` dosyasını `Config/Local.xcconfig` adıyla kopyala ve içine kendi Apple Team ID'ni yaz, sonra `xcodegen generate` komutunu yeniden çalıştır.
`Local.xcconfig` depoya girmez; simülatör için bu adım gerekmez.

iCloud eşitlemesi `iCloud.com.efegunay.tohum` kapsayıcısını kullanır. Depoyu kendi hesabınla derliyorsan `project.yml`, `Tohum/Tohum.entitlements` ve `Shared/SharedStore.swift` içindeki bu adı (ve paket kimliklerini) kendi adınla değiştir. iCloud açılamazsa uygulama veriyi yalnızca telefonda tutarak çalışmaya devam eder.

Gereken: Xcode 16 ya da üstü, iOS 18 ya da üstü.

## Yapı

- `Shared`: uygulama ve widget ortak kodu. SwiftData modelleri, ortak veritabanı, seri hesabı, widget düğmesinin işlemi.
- `Tohum/Logic`: hatırlatıcılar, iCloud'dan gelen değişikliklerin izlenmesi, günlük.
- `Tohum/AI`: günlük yorumu için AI sağlayıcıları, Anahtar Zinciri.
- `Tohum/Health`: Apple Sağlık verisine bağlı alışkanlıklar (yalnızca okuma).
- `TohumWidgets`: ana ekran ve kilit ekranı widget'ları.
- `Tohum/Views`: SwiftUI ekranları.
- `TohumTests`: birim testleri.
- `TohumUITests`: ekranları simülatörde dolaşan otomatik testler.

## Lisans

MIT
