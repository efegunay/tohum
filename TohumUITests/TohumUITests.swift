import XCTest

/// Ekranları gerçek bir kullanıcı gibi dolaşan testler. Her test boş, geçici bir
/// veritabanıyla ve Türkçe arayüzle başlar.
final class TohumUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        // Akşam özeti ve AI sağlayıcısı simülatörde açık kalmış olsa bile testler kapalı durumdan başlar
        // (AI açıksa alışkanlık formunda öneri bölümü çıkar ve alanların yeri değişir).
        app.launchArguments = ["-uiTesting", "-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR",
                               "-eveningNudge", "NO", "-ai.provider", "off"]
        app.launch()
    }

    // MARK: Yardımcılar

    /// Klavyenin üstündeki çubuk formun alt kısmını örtüyor; sonraki alana dokunmadan önce klavye kapatılır.
    private func hideKeyboard() {
        let button = app.buttons["dismissKeyboard"]
        if button.exists {
            button.tap()
            _ = app.keyboards.firstMatch.waitForNonExistence(timeout: 3)
        }
    }

    /// iPhone'da alttaki sekme çubuğu, iPad'de üstteki sekme çubuğu ya da kenar çubuğu.
    private func openTab(_ name: String) {
        let barButton = app.tabBars.buttons[name]
        if barButton.exists {
            barButton.tap()
            return
        }
        let button = app.buttons[name].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5), "\(name) sekmesi yok")
        button.tap()
    }

    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    // MARK: Testler

    func testEmptyStateOnFirstLaunch() {
        XCTAssertTrue(app.staticTexts["Henüz alışkanlık yok"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["Bugün"].exists)
        attachScreenshot("bos-ekran")
    }

    func testAddButtonDisabledWhileNameIsEmpty() {
        app.buttons["Alışkanlık ekle"].tap()
        XCTAssertTrue(app.buttons["Ekle"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Ekle"].isEnabled)
        app.buttons["Vazgeç"].tap()
        XCTAssertTrue(app.staticTexts["Henüz alışkanlık yok"].waitForExistence(timeout: 5))
    }

    func testAddThenToggleToday() {
        addHabit("Kitap oku")

        let mark = app.buttons["Tamamlandı olarak işaretle"]
        XCTAssertTrue(mark.exists)
        mark.tap()

        let unmark = app.buttons["İşareti kaldır"]
        XCTAssertTrue(unmark.waitForExistence(timeout: 5))
        attachScreenshot("isaretli")

        unmark.tap()
        XCTAssertTrue(app.buttons["Tamamlandı olarak işaretle"].waitForExistence(timeout: 5))
    }

    func testEditRenamesHabit() {
        addHabit("Yuruyus")

        // Kaydırma hücrenin üzerinde yapılır; yalnızca yazının üzerinde yapılınca çok kısa kalıyor.
        app.cells.containing(.staticText, identifier: "Yuruyus").firstMatch.swipeRight()
        app.buttons["Düzenle"].tap()

        let field = app.textFields["Alışkanlığın adı"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, "Yuruyus", "Form var olan adla açılmalı")
        // Test dokunuşu imleci her zaman sona koymuyor (bazen var olan yazıyı seçiyor);
        // bu yüzden alan önce temizlenir, sonra yeni ad baştan yazılır.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 12))
        field.typeText("Yuruyus 30 dk")
        app.buttons["Kaydet"].tap()

        XCTAssertTrue(app.staticTexts["Yuruyus 30 dk"].waitForExistence(timeout: 5))
    }

    func testReminderToggleRevealsTimePicker() {
        app.buttons["Alışkanlık ekle"].tap()
        let toggle = app.switches["Hatırlatıcı"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertFalse(app.datePickers.firstMatch.exists)
        toggle.switches.firstMatch.exists ? toggle.switches.firstMatch.tap() : toggle.tap()
        XCTAssertTrue(app.datePickers.firstMatch.waitForExistence(timeout: 5))
        attachScreenshot("hatirlatici-formu")
    }

    func testNumberKeyboardCanBeDismissed() throws {
        app.buttons["Alışkanlık ekle"].tap()
        let name = app.textFields["Alışkanlığın adı"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Su")
        app.segmentedControls["kindPicker"].buttons["Say"].tap()
        let target = app.textFields["countTarget"]
        XCTAssertTrue(target.waitForExistence(timeout: 5))
        target.tap()
        let keyboardShown = app.keyboards.firstMatch.waitForExistence(timeout: 5)
        // iPad simülatörü donanım klavyesi bağlıyken ekran klavyesini açmaz.
        if !keyboardShown, UIDevice.current.userInterfaceIdiom == .pad {
            throw XCTSkip("iPad simülatöründe ekran klavyesi açılmadı")
        }
        XCTAssertTrue(keyboardShown)
        app.buttons["dismissKeyboard"].tap()
        let gone = NSPredicate(format: "exists == false")
        expectation(for: gone, evaluatedWith: app.keyboards.firstMatch)
        waitForExpectations(timeout: 5)
    }

    func testDeleteReturnsToEmptyState() {
        addHabit("Su ic")

        app.cells.containing(.staticText, identifier: "Su ic").firstMatch.swipeLeft()
        app.buttons["Sil"].firstMatch.tap()
        // Silme onay ister; kayıtlar onaysız gitmez.
        XCTAssertTrue(app.staticTexts["Alışkanlık silinsin mi?"].waitForExistence(timeout: 5))
        app.buttons["Sil"].firstMatch.tap()

        XCTAssertTrue(app.staticTexts["Henüz alışkanlık yok"].waitForExistence(timeout: 5))
    }

    func testStatsReflectTodaysCheck() {
        addHabit("Kitap oku")
        app.buttons["Tamamlandı olarak işaretle"].tap()

        openTab("İstatistik")

        XCTAssertTrue(app.staticTexts["1/1"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Son 30 gün"].exists)
        let fullRate = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '100'")).firstMatch
        XCTAssertTrue(fullRate.exists, "Bugün eklenip işaretlenen alışkanlığın oranı %100 olmalı")
        attachScreenshot("istatistik")
    }

    func testFocusSessionMarksHabitAndShowsInStats() {
        addHabit("Kitap oku")

        app.cells.containing(.staticText, identifier: "Kitap oku").firstMatch.swipeRight()
        app.buttons["Odaklan"].tap()

        XCTAssertTrue(app.staticTexts["Ne kadar odaklanacaksın?"].waitForExistence(timeout: 5))
        attachScreenshot("odak-sure-secimi")
        app.buttons["focusPreset25"].tap()

        XCTAssertTrue(app.staticTexts["focusTime"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Odaklanıyorsun"].exists)
        attachScreenshot("odak-sayac")

        app.buttons["Mola ver"].tap()
        XCTAssertTrue(app.staticTexts["Mola zamanı"].waitForExistence(timeout: 5))
        attachScreenshot("odak-mola")
        app.buttons["Devam etmeye hazırım"].tap()
        XCTAssertTrue(app.staticTexts["focusTime"].waitForExistence(timeout: 5))

        app.buttons["Duraklat"].tap()
        XCTAssertTrue(app.staticTexts["Duraklatıldı"].waitForExistence(timeout: 5))
        app.buttons["Sürdür"].tap()

        // Hızlı not: sayaç durmadan yazılır.
        app.buttons["Not ekle"].tap()
        let noteField = app.textViews["focusNoteField"]
        XCTAssertTrue(noteField.waitForExistence(timeout: 5))
        noteField.tap()
        noteField.typeText("Sayfa 42")
        attachScreenshot("odak-not")
        app.buttons["Bitti"].tap()

        // Sayaç en az bir saniye ilerlesin ki kayıt 0 dakika olmasın.
        sleep(2)
        app.buttons["Tamamladım"].tap()

        // Küçük kutlama: özet, not ve günlüğe ekleme.
        XCTAssertTrue(app.staticTexts["focusSummaryTitle"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Sayfa 42"].exists)
        app.buttons["focusNoteToJournal"].tap()
        XCTAssertTrue(app.staticTexts["Günlüğe eklendi"].waitForExistence(timeout: 5))
        attachScreenshot("odak-ozet")
        app.buttons["focusSummaryClose"].tap()

        XCTAssertTrue(app.buttons["İşareti kaldır"].waitForExistence(timeout: 5), "Oturum tamamlanınca alışkanlık işaretlenmeli")

        openTab("İstatistik")
        XCTAssertTrue(app.descendants(matching: .any)["focusTotal"].waitForExistence(timeout: 5))
        attachScreenshot("odak-istatistik")
    }

    func testEndingFocusEarlyDoesNotMarkHabit() {
        addHabit("Ders")

        app.cells.containing(.staticText, identifier: "Ders").firstMatch.swipeRight()
        app.buttons["Odaklan"].tap()
        XCTAssertTrue(app.buttons["Süre tutmadan başla"].waitForExistence(timeout: 5))
        app.buttons["Süre tutmadan başla"].tap()

        XCTAssertTrue(app.staticTexts["focusTime"].waitForExistence(timeout: 5))
        app.buttons["Oturumu kapat"].tap()
        XCTAssertTrue(app.alerts["Oturumu bitir?"].waitForExistence(timeout: 5))
        app.alerts.buttons["Bitir"].tap()

        XCTAssertTrue(app.buttons["Tamamlandı olarak işaretle"].waitForExistence(timeout: 5))
    }

    func testBreakSuggestionAppearsAndCanBePostponed() {
        app.terminate()
        app.launchArguments += ["-focusBreakStretchSeconds", "2"]
        app.launch()
        addHabit("Ders")

        app.cells.containing(.staticText, identifier: "Ders").firstMatch.swipeRight()
        app.buttons["Odaklan"].tap()
        XCTAssertTrue(app.switches["focusBreakSuggestions"].waitForExistence(timeout: 5))
        app.buttons["focusPreset25"].tap()

        let later = app.buttons["breakSuggestionLater"]
        XCTAssertTrue(later.waitForExistence(timeout: 10), "Aralıksız çalışınca mola önerilmeli")
        attachScreenshot("odak-mola-onerisi")
        later.tap()
        XCTAssertTrue(later.waitForNonExistence(timeout: 2), "\"Sonra\" denince öneri kapanmalı")

        // Süre yeniden dolunca tekrar önerir; mola verince kaybolur ve önerilen süre görünür.
        XCTAssertTrue(later.waitForExistence(timeout: 10))
        app.buttons["Mola ver"].tap()
        XCTAssertTrue(app.staticTexts["Önerilen mola: 5 dakika"].waitForExistence(timeout: 5))
        XCTAssertFalse(later.exists)

        app.buttons["Tamamladım"].tap()
        XCTAssertTrue(app.buttons["focusSummaryClose"].waitForExistence(timeout: 5))
        app.buttons["focusSummaryClose"].tap()
        XCTAssertTrue(app.buttons["İşareti kaldır"].waitForExistence(timeout: 5))
    }

    func testIntroCanBeSkippedOrWalkedThrough() {
        app.terminate()
        app.launchArguments.append("-uiTestingIntro")
        app.launch()

        XCTAssertTrue(app.staticTexts["Tohum'a hoş geldin"].waitForExistence(timeout: 5))
        attachScreenshot("tanitim")
        app.buttons["introNext"].tap()
        XCTAssertTrue(app.staticTexts["Günlük ve odak"].waitForExistence(timeout: 5))
        app.buttons["introNext"].tap()
        XCTAssertTrue(app.staticTexts["Verin sende kalır"].waitForExistence(timeout: 5))
        app.buttons["introNext"].tap()

        // Son sayfada ilk alışkanlıklar seçilir; seçilenler listeye eklenir.
        XCTAssertTrue(app.staticTexts["Nereden başlamak istersin?"].waitForExistence(timeout: 5))
        app.buttons["introTemplate-read"].tap()
        app.buttons["introTemplate-water"].tap()
        XCTAssertTrue(app.buttons["introTemplate-read"].isSelected)
        attachScreenshot("tanitim-secim")
        app.buttons["introNext"].tap()
        XCTAssertTrue(app.staticTexts["Kitap oku"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Su iç"].exists)
    }

    func testIntroWithoutPickingStartsEmpty() {
        app.terminate()
        app.launchArguments.append("-uiTestingIntro")
        app.launch()
        XCTAssertTrue(app.staticTexts["Tohum'a hoş geldin"].waitForExistence(timeout: 5))
        for _ in 0..<3 { app.buttons["introNext"].tap() }
        XCTAssertTrue(app.staticTexts["Nereden başlamak istersin?"].waitForExistence(timeout: 5))
        app.buttons["introNext"].tap()
        XCTAssertTrue(app.staticTexts["Henüz alışkanlık yok"].waitForExistence(timeout: 5))
    }

    func testDictationAndVoiceNoteTranscript() {
        openTab("Günlük")
        app.buttons["Bugünü yaz"].tap()
        let editor = app.textViews["journalText"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))

        // Dikte (testte mikrofon yerine sahte metin).
        app.buttons["dictate"].tap()
        XCTAssertTrue(app.staticTexts["dictationPartial"].waitForExistence(timeout: 5))
        attachScreenshot("dikte")
        app.buttons["dictateStop"].tap()
        XCTAssertEqual(editor.value as? String, "Dikte denemesi")

        // Ses notu kaydedip yazıya dök: metin yazının sonuna yeni satırda eklenir.
        app.swipeUp()
        app.buttons["voiceRecord"].tap()
        XCTAssertTrue(app.buttons["voiceStop"].waitForExistence(timeout: 5))
        sleep(1)
        app.buttons["voiceStop"].tap()
        let transcribe = app.buttons["voiceTranscribe"]
        XCTAssertTrue(transcribe.waitForExistence(timeout: 5))
        transcribe.tap()
        let expected = NSPredicate(format: "value == %@", "Dikte denemesi\nSes notu dökümü")
        expectation(for: expected, evaluatedWith: editor)
        waitForExpectations(timeout: 5)
        attachScreenshot("ses-notu-dokumu")
        app.buttons["Kaydet"].tap()
        XCTAssertTrue(app.navigationBars["Günlük"].waitForExistence(timeout: 5))
    }

    func testMemoryFromLastMonth() {
        openTab("Günlük")
        // Bir ay önceki güne ruh hali takviminden kayıt yaz.
        let calendar = Calendar.current
        let lastMonth = calendar.date(byAdding: .month, value: -1, to: calendar.startOfDay(for: Date()))!
        let dayNumber = calendar.component(.day, from: lastMonth)
        app.buttons["Ruh hali takvimi"].tap()
        XCTAssertTrue(app.staticTexts["moodCalendarMonth"].waitForExistence(timeout: 5))
        app.buttons["Önceki ay"].tap()
        app.buttons["moodDay\(dayNumber)"].tap()
        let editor = app.textViews["journalText"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.tap()
        editor.typeText("Gecen ayin notu.")
        app.buttons["Kaydet"].tap()
        app.buttons["Bitti"].tap()

        XCTAssertTrue(app.staticTexts["Geçmişte bugün"].waitForExistence(timeout: 5)
                      || app.staticTexts["GEÇMİŞTE BUGÜN"].exists)
        XCTAssertTrue(app.staticTexts["Geçen ay bugün"].exists)
        attachScreenshot("gecmiste-bugun")
    }

    func testAIHabitSuggestionsWithStub() {
        app.terminate()
        app.launchArguments.append("-uiTestingAI")
        app.launch()
        addHabit("Kitap oku")

        app.buttons["Alışkanlık ekle"].tap()
        let ask = app.buttons["aiSuggest"]
        if !ask.waitForExistence(timeout: 5) { app.swipeUp() }
        XCTAssertTrue(ask.waitForExistence(timeout: 5))
        ask.tap()
        // Sahte yanıt: "Esneme yap", "Kitap oku" (zaten var, elenir), "Erken kalk".
        let first = app.buttons["aiSuggestion-0"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["aiSuggestion-1"].exists)
        XCTAssertFalse(app.buttons["aiSuggestion-2"].exists)
        attachScreenshot("ai-aliskanlik-onerisi")
        first.tap()
        app.swipeDown()
        XCTAssertEqual(app.textFields["Alışkanlığın adı"].value as? String, "Esneme yap")
        app.buttons["Ekle"].tap()
        XCTAssertTrue(app.staticTexts["Esneme yap"].waitForExistence(timeout: 5))
    }

    func testJournalLockHidesJournalAfterBackground() {
        openTab("Günlük")
        let toggle = app.buttons["journalLockToggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.label, "Günlüğü kilitle")
        toggle.tap()
        // Testte kimlik doğrulama hep başarılıdır.
        let enabled = NSPredicate(format: "label == %@", "Günlük kilidini kapat")
        expectation(for: enabled, evaluatedWith: toggle)
        waitForExpectations(timeout: 5)
        XCTAssertTrue(app.buttons["Bugünü yaz"].exists)

        // Arka plana geçip dönünce günlük kilitli gelir.
        XCUIDevice.shared.press(.home)
        app.activate()
        let unlock = app.buttons["journalUnlock"]
        XCTAssertTrue(unlock.waitForExistence(timeout: 5))
        // Kilit ekranı açık sayfaları kapatmadan üstünü örter: altındaki günlüğe dokunulamaz.
        XCTAssertFalse(app.buttons["Bugünü yaz"].exists && app.buttons["Bugünü yaz"].isHittable)
        attachScreenshot("gunluk-kilitli")
        unlock.tap()
        XCTAssertTrue(app.buttons["Bugünü yaz"].waitForExistence(timeout: 5))
    }

    func testAutoBackupAndPDFExportButtons() {
        openTab("İstatistik")
        app.buttons["Veriler"].tap()
        XCTAssertTrue(app.buttons["exportPDF"].waitForExistence(timeout: 5))
        app.swipeUp()
        XCTAssertTrue(app.switches["autoBackupToggle"].exists)
        app.buttons["autoBackupNow"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["autoBackupLast"].waitForExistence(timeout: 5))
        attachScreenshot("otomatik-yedek")
        app.buttons["Bitti"].tap()
    }

    func testSharedHabitWithPartner() {
        app.buttons["Ortak alışkanlıklar"].tap()
        XCTAssertTrue(app.staticTexts["sharedEmpty"].waitForExistence(timeout: 5))
        let field = app.textFields["sharedName"]
        field.tap()
        field.typeText("Aksam yuruyusu")
        app.buttons["sharedAdd"].tap()

        // Testteki sahte ortak (Ebru) bugün yapmış görünür; ben işaretleyince gün birlikte tamamlanır.
        XCTAssertTrue(app.staticTexts["Aksam yuruyusu"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["sharedPartner"].exists)
        XCTAssertFalse(app.staticTexts["sharedTogether"].exists)
        app.buttons["sharedToggle"].tap()
        XCTAssertTrue(app.staticTexts["sharedTogether"].waitForExistence(timeout: 5))
        attachScreenshot("ortak-aliskanlik")
        app.buttons["sharedToggle"].tap()
        let gone = NSPredicate(format: "exists == false")
        expectation(for: gone, evaluatedWith: app.staticTexts["sharedTogether"])
        waitForExpectations(timeout: 5)
        app.buttons["Bitti"].tap()
        XCTAssertTrue(app.navigationBars["Bugün"].waitForExistence(timeout: 5))
    }

    func testModulesStartOffAndCanBeTurnedOn() {
        app.terminate()
        app.launchArguments.append("-uiTestingModulesDefault")
        app.launch()

        XCTAssertTrue(app.navigationBars["Bugün"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Ortak alışkanlıklar"].exists)
        addHabit("Kitap oku")
        app.cells.containing(.staticText, identifier: "Kitap oku").firstMatch.press(forDuration: 1.0)
        XCTAssertTrue(app.buttons["Düzenle"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Odaklan"].exists)
        app.buttons["Düzenle"].tap()
        app.buttons["Vazgeç"].tap()

        app.buttons["openModules"].tap()
        let shared = app.switches["module-shared"]
        XCTAssertTrue(shared.waitForExistence(timeout: 5))
        XCTAssertEqual(shared.value as? String, "0")
        attachScreenshot("moduller")
        shared.switches.firstMatch.tap()
        XCTAssertEqual(shared.value as? String, "1")
        app.buttons["Bitti"].tap()
        XCTAssertTrue(app.buttons["Ortak alışkanlıklar"].waitForExistence(timeout: 5))
    }

    func testTemplateFillsTheForm() {
        // Su alışkanlığı Sağlık izni ister; sahte Sağlık izin ekranını atlar.
        app.terminate()
        app.launchArguments.append("-uiTestingHealth")
        app.launch()
        app.buttons["Alışkanlık ekle"].tap()
        XCTAssertTrue(app.staticTexts["Şablondan başla"].waitForExistence(timeout: 5))
        attachScreenshot("sablonlar")
        app.buttons["template-water"].tap()

        XCTAssertEqual(app.textFields["Alışkanlığın adı"].value as? String, "Su iç")
        XCTAssertEqual(app.textFields["waterTarget"].value as? String, "2")
        app.buttons["Ekle"].tap()
        XCTAssertTrue(app.staticTexts["Su iç"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["0 / 2 L"].waitForExistence(timeout: 5))

        // Damla düğmesiyle eklenen su alışkanlığı ilerletir; hedefe ulaşınca işaretlenir.
        app.buttons["Su ve kafein"].tap()
        XCTAssertTrue(app.buttons["water-500"].waitForExistence(timeout: 5))
        for _ in 0..<4 { app.buttons["water-500"].tap() }
        XCTAssertTrue(app.staticTexts["Bugün 2 L"].waitForExistence(timeout: 5))
        app.buttons["Bitti"].tap()
        XCTAssertTrue(app.staticTexts["2 / 2 L"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["İşareti kaldır"].exists)
        attachScreenshot("su-aliskanligi")
    }

    func testYearReviewAndDataScreens() {
        addHabit("Kitap oku")
        app.buttons["Tamamlandı olarak işaretle"].tap()

        openTab("İstatistik")
        XCTAssertTrue(app.buttons["shareStreak"].waitForExistence(timeout: 5))
        app.buttons["Yıl özeti"].tap()
        XCTAssertTrue(app.staticTexts["toplam işaret"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["yearShare"].exists)
        attachScreenshot("yil-ozeti")
        app.buttons["Bitti"].tap()

        app.buttons["Veriler"].tap()
        XCTAssertTrue(app.buttons["exportJSON"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["exportCSV"].exists)
        XCTAssertTrue(app.buttons["importBackup"].exists)
        attachScreenshot("veriler")
        app.buttons["Bitti"].tap()
    }

    func testNotificationSettingsScreen() {
        app.buttons["Bildirim ayarları"].tap()
        XCTAssertTrue(app.switches["eveningNudge"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.switches["eveningNudge"].value as? String, "0")
        XCTAssertTrue(app.staticTexts["Bildirimden işaretle"].exists)
        attachScreenshot("bildirim-ayarlari")
        app.buttons["Bitti"].tap()
        XCTAssertTrue(app.navigationBars["Bugün"].waitForExistence(timeout: 5))
    }

    func testArchiveAndRestoreHabit() {
        addHabit("Kitap oku")
        app.buttons["organize"].tap()
        XCTAssertTrue(app.navigationBars["Sırala ve arşivle"].waitForExistence(timeout: 5))
        attachScreenshot("sirala-arsivle")

        let row = app.staticTexts["Kitap oku"].firstMatch
        row.swipeLeft()
        app.buttons["Arşivle"].tap()
        XCTAssertTrue(app.staticTexts["Arşiv"].waitForExistence(timeout: 5))
        app.buttons["Bitti"].tap()

        // Tek alışkanlık arşive gidince boş ekran arşivi açma düğmesi gösterir.
        XCTAssertTrue(app.staticTexts["Henüz alışkanlık yok"].waitForExistence(timeout: 5))
        app.buttons["openArchive"].tap()
        app.staticTexts["Kitap oku"].firstMatch.swipeLeft()
        app.buttons["Geri getir"].tap()
        app.buttons["Bitti"].tap()
        XCTAssertTrue(app.buttons["Tamamlandı olarak işaretle"].waitForExistence(timeout: 5))
    }

    func testGoalColorAndIconInForm() {
        app.buttons["Alışkanlık ekle"].tap()
        let field = app.textFields["Alışkanlığın adı"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Koşu")
        hideKeyboard()
        app.buttons["icon-figure.run"].tap()
        app.buttons["color-orange"].tap()
        attachScreenshot("form-simge-renk")

        let goal = app.switches["goalToggle"]
        var swipes = 0
        while !goal.isHittable && swipes < 5 {
            app.swipeUp()
            swipes += 1
        }
        goal.switches.firstMatch.exists ? goal.switches.firstMatch.tap() : goal.tap()
        let goalCount = app.staticTexts["20 kez"]
        if !goalCount.waitForExistence(timeout: 3) { app.swipeUp() }
        XCTAssertTrue(goalCount.waitForExistence(timeout: 5))
        attachScreenshot("form-hedef")
        app.buttons["Ekle"].tap()

        XCTAssertTrue(app.descendants(matching: .any)["goalBar"].waitForExistence(timeout: 5))
        app.buttons["Tamamlandı olarak işaretle"].tap()
        let note = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Hedef 1/20'")).firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        attachScreenshot("bugun-hedef")
    }

    func testStatsEmptyState() {
        openTab("İstatistik")
        XCTAssertTrue(app.staticTexts["Henüz istatistik yok"].waitForExistence(timeout: 5))
    }

    func testWriteAndEditJournalEntry() {
        openTab("Günlük")
        XCTAssertTrue(app.navigationBars["Günlük"].waitForExistence(timeout: 5))
        attachScreenshot("gunluk-bos")

        app.buttons["Bugünü yaz"].tap()
        XCTAssertTrue(app.buttons["Kaydet"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Kaydet"].isEnabled)

        app.buttons["İyi"].tap()
        let editor = app.textViews["journalText"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.tap()
        editor.typeText("Bugün yürüyüşe çıktım.")
        attachScreenshot("gunluk-yazarken")
        app.buttons["Kaydet"].tap()

        let saved = app.staticTexts["Bugün yürüyüşe çıktım."]
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Bugünü yaz"].exists)
        attachScreenshot("gunluk-kayitli")

        // Kayda dokununca aynı yazı düzenleme için açılır.
        saved.tap()
        XCTAssertTrue(app.buttons["Kaydet"].waitForExistence(timeout: 5))
        let reopened = app.textViews["journalText"]
        XCTAssertEqual(reopened.value as? String, "Bugün yürüyüşe çıktım.")
        app.buttons["Vazgeç"].tap()
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
    }

    func testJournalSearchMoodCalendarAndVoiceNote() {
        openTab("Günlük")
        app.buttons["Bugünü yaz"].tap()
        app.buttons["İyi"].tap()
        let editor = app.textViews["journalText"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.tap()
        editor.typeText("Sahilde yürüyüş yaptım.")
        app.buttons["Bitti"].tap()

        // Ses notu (testte mikrofon yerine sahte kayıt).
        app.swipeUp()
        app.buttons["voiceRecord"].tap()
        XCTAssertTrue(app.buttons["voiceStop"].waitForExistence(timeout: 5))
        sleep(1)
        app.buttons["voiceStop"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["voiceNote"].waitForExistence(timeout: 5))
        attachScreenshot("gunluk-ses-notu")
        app.buttons["Kaydet"].tap()

        XCTAssertTrue(app.staticTexts["Sahilde yürüyüş yaptım."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["journalAttachments"].exists)

        // Arama: aksansız yazınca da bulur, olmayan kelimede boş sonuç.
        let search = app.searchFields["Günlükte ara"]
        if !search.exists {
            // iPad'de arama gezinme çubuğunda "Ara" düğmesi olarak durur.
            let searchButton = app.navigationBars.buttons["Ara"]
            if searchButton.exists { searchButton.tap() } else { app.swipeDown() }
        }
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("yuruyus")
        XCTAssertTrue(app.staticTexts["1 sonuç"].waitForExistence(timeout: 5))
        attachScreenshot("gunluk-arama")
        // Temizle düğmesi iPad'de aramayı kapatıyor; metin silinerek değiştirilir.
        search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 7) + "kayak")
        XCTAssertFalse(app.staticTexts["Sahilde yürüyüş yaptım."].waitForExistence(timeout: 2))
        // Aramayı kapatan düğmenin adı iOS sürümüne göre "Kapat" ya da "Vazgeç".
        // iPad'de ikisi de yok: metin silinip Esc ile arama kapatılır.
        let closeSearch = app.buttons["Kapat"].firstMatch
        let cancelSearch = app.buttons["Vazgeç"].firstMatch
        if closeSearch.exists {
            closeSearch.tap()
        } else if cancelSearch.exists {
            cancelSearch.tap()
        } else {
            search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 5))
            app.typeKey(XCUIKeyboardKey.escape, modifierFlags: [])
        }

        // Ruh hali takvimi: bugünün ruh hali ve ay özeti görünür.
        app.buttons["Ruh hali takvimi"].tap()
        XCTAssertTrue(app.staticTexts["moodCalendarMonth"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["moodCalendarSummary"].exists)
        XCTAssertFalse(app.buttons["Sonraki ay"].isEnabled)
        attachScreenshot("ruh-hali-takvimi")
        app.buttons["Önceki ay"].tap()
        XCTAssertTrue(app.buttons["Sonraki ay"].isEnabled)
        app.buttons["Sonraki ay"].tap()

        // Aylık grafik: ruh hali çizgisi ve karşılaştırma seçici.
        app.buttons["moodTrends"].tap()
        XCTAssertTrue(app.staticTexts["moodTrendsMonth"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["moodTrendsChart"].exists)
        app.segmentedControls["moodCompanionPicker"].buttons["Odak"].tap()
        XCTAssertTrue(app.staticTexts["moodCompanionEmpty"].waitForExistence(timeout: 5))
        attachScreenshot("aylik-grafik")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Bitti"].tap()
    }

    func testQuickLogWaterAndCaffeine() {
        app.buttons["Su ve kafein"].tap()
        let water = app.staticTexts["waterTotal"]
        XCTAssertTrue(water.waitForExistence(timeout: 5))
        XCTAssertEqual(water.label, "Bugün 0 L")
        XCTAssertFalse(app.buttons["intakeUndo"].exists)

        app.buttons["water-200"].tap()
        app.buttons["water-500"].tap()
        XCTAssertTrue(app.staticTexts["Bugün 0,7 L"].waitForExistence(timeout: 5))
        app.buttons["caffeine-filter"].tap()
        XCTAssertTrue(app.staticTexts["Bugün 95 mg"].waitForExistence(timeout: 5))
        attachScreenshot("su-ve-kafein")

        // Geri al yalnızca son eklemeyi (kahveyi) siler.
        app.swipeUp()
        app.buttons["intakeUndo"].tap()
        XCTAssertTrue(app.staticTexts["Bugün 0 mg"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Bugün 0,7 L"].exists)
        app.buttons["Bitti"].tap()
        XCTAssertTrue(app.navigationBars["Bugün"].waitForExistence(timeout: 5))
    }

    func testWeeklySummaryWithStub() {
        app.terminate()
        app.launchArguments.append("-uiTestingAI")
        app.launch()
        addHabit("Kitap oku")

        openTab("Günlük")
        let button = app.buttons["weeklySummaryButton"]
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        button.tap()
        let summary = app.staticTexts["weeklySummary"]
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertTrue(summary.label.hasPrefix("Test özeti"))
        attachScreenshot("haftalik-ozet")
    }

    func testAICommentWithStub() {
        // Ağa çıkmayan sahte yorumcu ile yeniden başlat.
        app.terminate()
        app.launchArguments.append("-uiTestingAI")
        app.launch()

        openTab("Günlük")
        app.buttons["Bugünü yaz"].tap()
        let editor = app.textViews["journalText"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.tap()
        editor.typeText("Erken kalktım.")
        app.buttons["Bitti"].tap()

        let ask = app.buttons["AI yorumu al"]
        XCTAssertTrue(ask.waitForExistence(timeout: 5))
        ask.tap()
        XCTAssertTrue(app.staticTexts["Test yorumu: Erken kalktım."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Yorumu yenile"].exists)
        attachScreenshot("gunluk-ai-yorumu")
        app.buttons["Kaydet"].tap()
        XCTAssertTrue(app.staticTexts["Test yorumu: Erken kalktım."].waitForExistence(timeout: 5))
    }

    func testAISettingsScreen() {
        // Sağlayıcı seçimi kaydedilebilsin diye "kapalı" başlatma argümanı olmadan açılır.
        app.terminate()
        if let index = app.launchArguments.firstIndex(of: "-ai.provider") {
            app.launchArguments.removeSubrange(index...index + 1)
        }
        app.launch()
        openTab("Günlük")
        app.buttons["AI ayarları"].tap()
        XCTAssertTrue(app.navigationBars["AI ayarları"].waitForExistence(timeout: 5))
        attachScreenshot("ai-ayarlari-kapali")
        app.buttons["Claude (kendi anahtarın)"].tap()
        XCTAssertTrue(app.secureTextFields["apiKeyField"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Anahtarı kaydet"].isEnabled)
        XCTAssertTrue(app.descendants(matching: .any)["getKeyLink"].exists)
        attachScreenshot("ai-ayarlari-claude")
        app.buttons["Gemini (kendi anahtarın)"].tap()
        XCTAssertTrue(app.secureTextFields["apiKeyField"].waitForExistence(timeout: 5))
        attachScreenshot("ai-ayarlari-gemini")
        app.buttons["Kapalı"].tap()
        app.buttons["Bitti"].tap()
    }

    func testHealthLinkedHabitMarksItself() {
        // Sahte Sağlık verisi: bugün 9.000 adım.
        app.terminate()
        app.launchArguments.append("-uiTestingHealth")
        app.launch()

        app.buttons["Alışkanlık ekle"].tap()
        let field = app.textFields["Alışkanlığın adı"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Yürüyüş")
        // Menü düğmesinin etiketi seçili değeri de içerir ("Sağlık verisi, Yok").
        openHealthPicker()
        app.buttons["Adım"].tap()
        revealInForm(app.switches["healthGoalNotifications"])
        XCTAssertTrue(app.textFields["healthTarget"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.switches["healthGoalNotifications"].exists)
        attachScreenshot("saglik-formu")
        app.buttons["Ekle"].tap()

        // Hedef (8.000) aşıldığı için dokunmadan işaretlenir.
        XCTAssertTrue(app.buttons["İşareti kaldır"].waitForExistence(timeout: 5))
        let progress = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "adım")).firstMatch
        XCTAssertTrue(progress.waitForExistence(timeout: 5))
        attachScreenshot("saglik-isaretli")
    }

    func testSleepAndBedtimeHabitsMarkThemselves() {
        // Sahte Sağlık verisi: dün gece 23:30'da yatılmış, 7,5 saat uyunmuş.
        app.terminate()
        app.launchArguments.append("-uiTestingHealth")
        app.launch()

        addHealthHabit(named: "Uyku", metric: "Uyku")
        let sleep = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "7,5 / 7 saat")).firstMatch
        XCTAssertTrue(sleep.waitForExistence(timeout: 5), "Uyku süresi ilerlemesi görünmeli")

        addHealthHabit(named: "Erken yat", metric: "Uyku", variant: "Yatış saati", expecting: "healthBedtimeTarget")
        let bedtime = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "23:30 / 00:00")).firstMatch
        XCTAssertTrue(bedtime.waitForExistence(timeout: 5), "Yatış saati ilerlemesi görünmeli")

        // İkisi de hedefi tuttuğu için dokunmadan işaretlenir.
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label == %@", "İşareti kaldır")).count, 2)
        XCTAssertFalse(app.buttons["Tamamlandı olarak işaretle"].exists)
        attachScreenshot("saglik-uyku")
    }

    func testHealthSettingsOpenFromToday() {
        app.terminate()
        app.launchArguments.append("-uiTestingHealth")
        app.launch()

        let button = app.buttons["Sağlık ayarları"]
        XCTAssertTrue(button.waitForExistence(timeout: 5), "Bugün ekranında Sağlık ayarları düğmesi görünmeli")
        button.tap()

        XCTAssertTrue(app.navigationBars["Sağlık"].waitForExistence(timeout: 5))
        // Sağlık'a yazma varsayılan olarak kapalıdır.
        let focus = app.switches["healthWriteFocus"]
        let mood = app.switches["healthWriteMood"]
        XCTAssertTrue(focus.exists)
        XCTAssertTrue(mood.exists)
        XCTAssertEqual(focus.value as? String, "0")
        XCTAssertEqual(mood.value as? String, "0")
        attachScreenshot("saglik-ayarlari")

        app.buttons["Bitti"].tap()
        XCTAssertTrue(app.navigationBars["Bugün"].waitForExistence(timeout: 5))
    }

    func testWeeklySummaryAndHealthInsights() {
        app.terminate()
        app.launchArguments.append("-uiTestingHealth")
        app.launch()

        addHabit("Kitap oku")
        app.buttons["Tamamlandı olarak işaretle"].tap()

        // İçgörüler kapalıyken yalnızca haftalık özet görünür.
        openTab("İstatistik")
        XCTAssertTrue(app.staticTexts["Bu hafta"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Tamamlama"].exists)
        XCTAssertTrue(app.staticTexts["En iyi günün: \(Date().formatted(.dateTime.weekday(.wide).locale(Locale(identifier: "tr_TR"))))"].exists)
        XCTAssertFalse(app.staticTexts["İçgörüler"].exists, "İçgörüler varsayılan olarak kapalı olmalı")
        XCTAssertFalse(app.staticTexts["Ortalama uyku: 7,5 saat"].exists)
        attachScreenshot("haftalik-ozet")

        setHealthInsights(on: true)
        // Ayar kalıcıdır; diğer testleri etkilemesin diye sonunda kapatılır.
        addTeardownBlock { [self] in setHealthInsights(on: false) }

        openTab("İstatistik")
        XCTAssertTrue(app.staticTexts["İçgörüler"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["insightsEmpty"].exists, "Bir günlük veriyle içgörü cümlesi kurulmamalı")
        XCTAssertTrue(app.staticTexts["Ortalama uyku: 7,5 saat"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Günlük ortalama: 9.000 adım"].exists)
        attachScreenshot("icgoruler")
    }

    /// Bugün ekranındaki Sağlık ayarlarından "Sağlık içgörüleri" anahtarını istenen duruma getirir.
    private func setHealthInsights(on: Bool) {
        openTab("Bugün")
        app.buttons["Sağlık ayarları"].tap()
        let toggle = app.switches["healthInsights"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        let wanted = on ? "1" : "0"
        if toggle.value as? String != wanted {
            toggle.tap()
            if toggle.value as? String != wanted {
                // Satırın ortasına dokunmak anahtarı çevirmediyse doğrudan anahtara dokun.
                toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
            }
        }
        XCTAssertEqual(toggle.value as? String, wanted)
        app.buttons["Bitti"].tap()
        XCTAssertTrue(app.navigationBars["Bugün"].waitForExistence(timeout: 5))
    }

    func testWeeklyGoalHabitCountsThisWeek() {
        app.buttons["Alışkanlık ekle"].tap()
        let field = app.textFields["Alışkanlığın adı"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Spor")

        app.segmentedControls["frequencyPicker"].buttons["Haftalık hedef"].tap()
        let stepper = app.steppers["timesPerWeek"]
        XCTAssertTrue(stepper.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Haftada 3 kez"].exists)
        stepper.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.staticTexts["Haftada 2 kez"].waitForExistence(timeout: 5))
        attachScreenshot("siklik-haftalik")
        app.buttons["Ekle"].tap()

        let note = app.staticTexts["scheduleNote"]
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        XCTAssertEqual(note.label, "Bu hafta 0/2")
        app.buttons["Tamamlandı olarak işaretle"].tap()
        XCTAssertEqual(note.label, "Bu hafta 1/2")
        attachScreenshot("haftalik-hedef-satiri")
    }

    func testSpecificDaysHabitShowsNotScheduledToday() {
        app.buttons["Alışkanlık ekle"].tap()
        let field = app.textFields["Alışkanlığın adı"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Yüzme")

        app.segmentedControls["frequencyPicker"].buttons["Belirli günler"].tap()
        // Bugün dışındaki bir günü seç: bugün planlı olmamalı.
        let today = Calendar.current.component(.weekday, from: Date())
        let other = app.buttons["weekday\(today % 7 + 1)"]
        revealInForm(other)
        XCTAssertTrue(other.waitForExistence(timeout: 5))
        other.tap()
        XCTAssertTrue(other.isSelected)
        attachScreenshot("siklik-belirli-gunler")
        app.buttons["Ekle"].tap()

        let note = app.staticTexts["scheduleNote"]
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        XCTAssertEqual(note.label, "Bugün planlı değil")
    }

    func testSkipTodayKeepsHabitUnmarkedAndCanBeUndone() {
        addHabit("Kitap oku")
        let cell = app.cells.containing(.staticText, identifier: "Kitap oku").firstMatch

        cell.swipeRight()
        app.buttons["Bugünü atla"].tap()
        let note = app.staticTexts["scheduleNote"]
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        XCTAssertEqual(note.label, "Bugün atlandı, serin korunuyor")
        // Atlanan gün yapılmış sayılmaz.
        XCTAssertTrue(app.buttons["Tamamlandı olarak işaretle"].exists)
        attachScreenshot("bugun-atlandi")

        cell.swipeRight()
        app.buttons["Atlamayı geri al"].tap()
        XCTAssertTrue(note.waitForNonExistence(timeout: 5))
    }

    func testCountedHabitCountsUpToTargetAndDown() {
        addHabit("Su", kind: "Say") {
            let target = self.app.textFields["countTarget"]
            XCTAssertTrue(target.waitForExistence(timeout: 5))
            target.tap()
            target.typeText("2")
            self.hideKeyboard()
            let unit = self.app.textFields["countUnit"]
            unit.tap()
            unit.typeText("bardak")
            self.attachScreenshot("tur-say")
        }

        let note = app.staticTexts["scheduleNote"]
        let button = app.buttons["habitButton"]
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        XCTAssertEqual(note.label, "0 / 2 bardak")
        XCTAssertEqual(button.label, "Bir artır")
        button.tap()
        XCTAssertEqual(note.label, "1 / 2 bardak")
        button.tap()
        XCTAssertEqual(note.label, "2 / 2 bardak")
        XCTAssertEqual(button.label, "İşareti kaldır", "Hedefe ulaşınca gün tamamlanmış olmalı")
        attachScreenshot("sayilan-tamam")

        app.cells.containing(.staticText, identifier: "Su").firstMatch.press(forDuration: 1.0)
        app.buttons["Bir azalt"].tap()
        XCTAssertEqual(note.label, "1 / 2 bardak")
        XCTAssertEqual(button.label, "Bir artır")
    }

    func testQuitHabitAsksBeforeRecordingSlip() {
        addHabit("Sigara", kind: "Bırak") {
            // Bırakma alışkanlığında sıklık seçilmez.
            XCTAssertFalse(self.app.segmentedControls["frequencyPicker"].exists)
            self.attachScreenshot("tur-birak")
        }

        let note = app.staticTexts["scheduleNote"]
        let button = app.buttons["habitButton"]
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        XCTAssertEqual(note.label, "1 gündür tutuyor")

        button.tap()
        XCTAssertTrue(app.staticTexts["Bugün kaçamak oldu mu?"].waitForExistence(timeout: 5))
        attachScreenshot("kacamak-onayi")
        app.buttons["Evet, sayacı sıfırla"].tap()
        XCTAssertEqual(note.label, "Bugün kaçamak oldu. Yarın yeniden başlar.")
        attachScreenshot("kacamak-sonrasi")

        // Kaçamak onay sorulmadan geri alınır.
        button.tap()
        XCTAssertEqual(note.label, "1 gündür tutuyor")
    }

    func testMorningRoutineWalksThroughHabits() {
        addHabit("Esneme", dayPart: "Sabah")
        addHabit("Kahvalti", dayPart: "Sabah")
        addHabit("Kitap", dayPart: "Akşam")

        XCTAssertTrue(app.staticTexts["Sabah"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Akşam"].exists)
        // Tek alışkanlıklı bölümde rutin düğmesi çıkmaz.
        XCTAssertFalse(app.buttons["startRoutine-evening"].exists)
        attachScreenshot("gunun-bolumleri")

        app.buttons["startRoutine-morning"].tap()
        let name = app.staticTexts["routineHabitName"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertEqual(name.label, "Esneme")
        attachScreenshot("rutin-adim")
        app.buttons["routineDone"].tap()
        XCTAssertEqual(name.label, "Kahvalti")
        app.buttons["routineSkip"].tap()

        let summary = app.staticTexts["routineSummary"]
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertEqual(summary.label, "1/2 alışkanlık tamamlandı")
        attachScreenshot("rutin-ozet")
        app.buttons.matching(NSPredicate(format: "label == %@", "Kapat")).firstMatch.tap()

        XCTAssertTrue(app.navigationBars["Bugün"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label == %@", "İşareti kaldır")).count, 1)
    }

    /// Türü ve günün bölümü seçilebilen alışkanlık ekler. `configure`, tür seçildikten sonra formda çalışır.
    private func addHabit(_ name: String, kind: String? = nil, dayPart: String? = nil, configure: (() -> Void)? = nil) {
        app.buttons["Alışkanlık ekle"].tap()
        let field = app.textFields["Alışkanlığın adı"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(name)
        hideKeyboard()
        if let kind {
            app.segmentedControls["kindPicker"].buttons[kind].tap()
        }
        if let dayPart {
            app.buttons["dayPartPicker"].tap()
            app.buttons[dayPart].tap()
        }
        configure?()
        app.buttons["Ekle"].tap()
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 5))
    }

    /// Seçimden sonra beliren alanlar ekranın altında kalırsa formu yukarı kaydırır.
    private func revealInForm(_ element: XCUIElement) {
        for _ in 0..<3 where !element.waitForExistence(timeout: 2) {
            app.swipeUp()
        }
    }

    /// Formdaki "Sağlık verisi" menüsünü açar. Hedef bölümü eklendikten sonra menü
    /// ekranın altında kalabiliyor; görünene kadar kaydırılır.
    private func openHealthPicker() {
        // Menü düğmesinin etiketi seçili değeri de içerir ("Sağlık verisi, Yok").
        // Klavye açıksa formun alt kısmını örter; satır sonu onu kapatır.
        // Klavye yeni kapanıyorsa (satır sonu zaten yazıldıysa) odak kalmamış olur; önce kapanmasını bekle.
        let keyboard = app.keyboards.firstMatch
        if keyboard.exists, !keyboard.waitForNonExistence(timeout: 1) { app.typeText("\n") }
        let picker = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Sağlık verisi")).firstMatch
        for _ in 0..<4 where !(picker.exists && picker.isHittable) {
            app.swipeUp()
        }
        picker.tap()
    }

    /// Sağlık verisine bağlı bir alışkanlık ekler. `expecting`: seçimden sonra formda görünmesi gereken alanın kimliği.
    func testWorkoutHabitFormAndSession() {
        app.terminate()
        app.launchArguments.append("-uiTestingHealth")
        app.launch()

        // Form: antrenman türü ve saat aralığı yalnızca antrenman verisinde görünür.
        app.buttons["Alışkanlık ekle"].tap()
        let field = app.textFields["Alışkanlığın adı"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        // Satır sonu klavyeyi kapatır; yoksa formun alt kısmı klavyenin altında kalıyor.
        field.typeText("Sabah yuruyusu\n")
        XCTAssertFalse(app.buttons["workoutTypePicker"].exists)
        openHealthPicker()
        app.buttons["Antrenman"].tap()
        let typePicker = app.buttons["workoutTypePicker"]
        XCTAssertTrue(typePicker.waitForExistence(timeout: 5))
        typePicker.tap()
        app.buttons["Yürüyüş"].tap()
        let window = app.switches["workoutWindowToggle"]
        revealInForm(window)
        XCTAssertTrue(window.waitForExistence(timeout: 5))
        let earliest = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "En erken")).firstMatch
        let latest = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "En geç")).firstMatch
        XCTAssertFalse(earliest.exists)
        // Anahtar formun en altında; dokunmadan önce görünür yere kaydır.
        app.swipeUp()
        window.tap()
        if window.value as? String != "1" {
            // Satırın ortasına dokunmak anahtarı çevirmediyse doğrudan anahtara dokun.
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        }
        XCTAssertEqual(window.value as? String, "1")
        XCTAssertTrue(earliest.waitForExistence(timeout: 5))
        XCTAssertTrue(latest.exists)
        attachScreenshot("antrenman-formu")
        app.buttons["Ekle"].tap()
        XCTAssertTrue(app.staticTexts["Sabah yuruyusu"].waitForExistence(timeout: 5))

        // Antrenman ekranı: uzun basıp başlat, küçült, süren antrenman satırından geri dön.
        app.cells.containing(.staticText, identifier: "Sabah yuruyusu").firstMatch.press(forDuration: 1.0)
        app.buttons["Antrenmanı başlat"].tap()
        XCTAssertTrue(app.staticTexts["workoutTimer"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["Yürüyüş"].exists)
        // Sahte nabız: gerçek cihazda AirPods Pro 3 ya da saatten gelir.
        XCTAssertTrue(app.descendants(matching: .any)["workoutHeartRate"].waitForExistence(timeout: 5))
        // Sahte mesafe, adım ve kalori: gerçekte telefonun Sağlık'a yazdıklarından okunur.
        XCTAssertTrue(app.descendants(matching: .any)["workoutStats"].waitForExistence(timeout: 5))
        attachScreenshot("antrenman-ekrani")
        app.buttons["Küçült"].tap()
        let banner = app.buttons["activeWorkoutBanner"]
        XCTAssertTrue(banner.waitForExistence(timeout: 5))
        attachScreenshot("antrenman-suruyor")
        banner.tap()

        // Bir dakikadan kısa antrenman yazılmaz; uyarıdan sonra satır kalkar.
        app.buttons["workoutFinish"].tap()
        XCTAssertTrue(app.alerts["Antrenman çok kısa"].waitForExistence(timeout: 5))
        app.alerts.buttons["Tamam"].tap()
        XCTAssertTrue(app.navigationBars["Bugün"].waitForExistence(timeout: 5))
        XCTAssertFalse(banner.exists)
    }

    private func addHealthHabit(named name: String, metric: String, variant: String? = nil, expecting identifier: String = "healthTarget") {
        app.buttons["Alışkanlık ekle"].tap()
        let field = app.textFields["Alışkanlığın adı"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(name)
        openHealthPicker()
        app.buttons[metric].tap()
        if let variant {
            let segment = app.segmentedControls["healthVariant"].buttons[variant]
            revealInForm(segment)
            segment.tap()
        }
        revealInForm(app.descendants(matching: .any)[identifier])
        XCTAssertTrue(app.descendants(matching: .any)[identifier].waitForExistence(timeout: 5))
        app.buttons["Ekle"].tap()
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 5))
    }
}
