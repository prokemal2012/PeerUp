import XCTest

final class LayoutTests:XCTestCase {
    private var app:XCUIApplication!
    override func setUpWithError() throws {continueAfterFailure=false}
    override func tearDownWithError() throws {app?.terminate()}
    private func launch(_ page:String,largeText:Bool=false) {
        app?.terminate();app=XCUIApplication()
        app.launchArguments=["--screenshot-page",page,"--layout-audit"]
        if largeText{app.launchArguments += ["-UIPreferredContentSizeCategoryName","UICTContentSizeCategoryAccessibilityXXXL"]}
        app.launch()
        XCTAssertTrue(app.buttons["tab.0"].waitForExistence(timeout:15),page)
    }
    private func scrollTo(_ element:XCUIElement) {
        for _ in 0..<14 {
            if element.exists && element.isHittable{return}
            let scroll=app.scrollViews.firstMatch.exists ? app.scrollViews.firstMatch:app.collectionViews.firstMatch
            if scroll.exists{scroll.swipeUp()}else{app.swipeUp()}
        }
        XCTAssertTrue(element.exists && element.isHittable,"Bottom content is unreachable: \(element)")
    }
    private func visibleAction(_ id:String) {
        let action=app.buttons[id];XCTAssertTrue(action.waitForExistence(timeout:10),id)
        XCTAssertTrue(action.isHittable || !action.isEnabled,"Action is hidden: \(id)")
        let dock=app.buttons["tab.0"]
        if dock.exists && dock.isHittable{XCTAssertLessThanOrEqual(action.frame.maxY,dock.frame.minY,"Action overlaps bottom navigation: \(id)")}
    }
    func testLessonUnitToolRecalculatesWithoutNetwork() {
        app=XCUIApplication();app.launchArguments=["--screenshot-page","lesson-tools-units","--layout-audit"]
        app.launch()
        let field=app.textFields["lesson.unit-value"]
        XCTAssertTrue(field.waitForExistence(timeout:10))
        XCTAssertEqual(app.staticTexts["lesson.unit-result"].label,"1 m")
        field.tap()
        field.typeText(String(repeating:XCUIKeyboardKey.delete.rawValue,count:3)+"200")
        XCTAssertEqual(app.staticTexts["lesson.unit-result"].label,"2 m")
        let dismiss=app.buttons["Klavyeyi kapat"]
        XCTAssertTrue(dismiss.waitForExistence(timeout:5));dismiss.tap()
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        let swap=app.buttons["lesson.unit-swap"],done=app.buttons["lesson.tool-done"]
        for _ in 0..<8{if swap.exists && swap.isHittable && swap.frame.maxY<done.frame.minY-8{break};app.scrollViews.firstMatch.swipeUp()}
        XCTAssertTrue(swap.isHittable);swap.tap()
        expectation(for:NSPredicate{_,_ in self.app.staticTexts["lesson.unit-result"].label.filter(\.isNumber)=="200" && self.app.staticTexts["lesson.unit-result"].label.hasSuffix("cm")},evaluatedWith:nil)
        waitForExpectations(timeout:5)
        app.buttons["lesson.tool-done"].tap()
        XCTAssertTrue(app.buttons["tab.0"].waitForExistence(timeout:5))
    }
    func testLessonGraphOpensRealDesmosCalculator() {
        app=XCUIApplication();app.launchArguments=["--screenshot-page","lesson-tools-graph","--layout-audit"]
        app.launch()
        let preset=app.buttons["lesson.graph-preset.İki kök"]
        XCTAssertTrue(preset.waitForExistence(timeout:10));preset.tap();XCTAssertTrue(preset.isSelected)
        XCTAssertTrue(app.staticTexts["lesson.graph-insight"].label.contains("İki gerçek kök"))
        let desmos=app.buttons["lesson.desmos"]
        XCTAssertTrue(desmos.waitForExistence(timeout:10));scrollTo(desmos);desmos.tap()
        XCTAssertTrue(app.webViews.firstMatch.waitForExistence(timeout:25),"Desmos must open in the in-app browser")
        let calculator=app.webViews.firstMatch.buttons.matching(NSPredicate(format:"label CONTAINS[c] 'graph' OR label CONTAINS[c] 'expression' OR label CONTAINS[c] 'grafik' OR label CONTAINS[c] 'ifade'")).firstMatch
        XCTAssertTrue(calculator.waitForExistence(timeout:30),"The real Desmos calculator must finish loading")
        let shot=XCTAttachment(screenshot:app.screenshot());shot.name="Real Desmos calculator";shot.lifetime = .keepAlways;add(shot)
    }
    func testRecallNotesAndDraftProtectionWorkTogether() {
        app=XCUIApplication();app.launchArguments=["--screenshot-page","lesson-tools-cards","--layout-audit"];app.launch()
        let reveal=app.buttons["lesson.card-reveal"]
        XCTAssertTrue(reveal.waitForExistence(timeout:10));scrollTo(reveal);reveal.tap()
        XCTAssertEqual(reveal.label,"Sonraki kart");reveal.tap();XCTAssertEqual(reveal.label,"Açıklamayı gör")
        app.swipeDown();app.swipeDown()
        let notes=app.buttons["lesson.tool-tab.notes"];scrollTo(notes);notes.tap()
        let editor=app.textViews["lesson.note-text"];scrollTo(editor);editor.tap();editor.typeText("Bugun bir fonksiyonun grafigini inceledim.")
        app.buttons["Klavyeyi kapat"].tap()
        app.buttons["lesson.tool-done"].tap()
        XCTAssertTrue(app.staticTexts["Notun henüz kaydedilmedi"].waitForExistence(timeout:5))
        app.buttons["Notuma dön"].tap()
        let save=app.buttons["lesson.note-save"];scrollTo(save);save.tap()
        XCTAssertTrue(app.staticTexts["Notunu kitaplığında tekrar açabilirsin."].waitForExistence(timeout:5))
        app.buttons["lesson.tool-done"].tap();XCTAssertTrue(app.buttons["tab.0"].waitForExistence(timeout:5))
    }
    func testElementSearchAndSelection() {
        app=XCUIApplication();app.launchArguments=["--screenshot-page","lesson-tools-elements","--layout-audit"];app.launch()
        let search=app.textFields["Element ara"];XCTAssertTrue(search.waitForExistence(timeout:10));search.tap();search.typeText("Oksijen")
        app.buttons["Klavyeyi kapat"].tap()
        let oxygen=app.buttons["lesson.element.O"];XCTAssertTrue(oxygen.waitForExistence(timeout:5));oxygen.tap()
        XCTAssertTrue(app.staticTexts["Nötr atom: 8 proton, 8 elektron"].waitForExistence(timeout:5))
        app.buttons["Aramayı temizle"].tap();XCTAssertTrue(app.buttons["lesson.element.H"].exists)
    }
    func testRetappingCurrentTabReturnsToItsRoot() {
        launch("home");app.buttons["home.continue-course"].tap()
        XCTAssertTrue(app.navigationBars["Öğrenme yolun"].waitForExistence(timeout:5))
        app.buttons["tab.0"].tap()
        XCTAssertTrue(app.buttons["home.continue-course"].waitForExistence(timeout:5))
    }
    func testGuidedOnboardingKeepsSelectionsAndCanGoBack() {
        app=XCUIApplication()
        app.launchArguments=["--screenshot-page","onboarding-intro"]
        app.launch()
        let next=app.buttons["onboarding.continue"]
        XCTAssertTrue(next.waitForExistence(timeout:10));next.tap()
        XCTAssertTrue(app.staticTexts["Ne öğrenmek istersin?"].waitForExistence(timeout:5))
        let math=app.buttons["Matematik"],physics=app.buttons["Fizik"]
        XCTAssertTrue(math.isSelected);XCTAssertTrue(physics.isSelected)
        math.tap();physics.tap();XCTAssertFalse(next.isEnabled)
        math.tap();XCTAssertTrue(next.isEnabled);next.tap()
        XCTAssertTrue(app.staticTexts["Sana uygun bir hedef"].waitForExistence(timeout:5))
        app.buttons["Önceki adım"].tap()
        XCTAssertTrue(math.waitForExistence(timeout:5));XCTAssertTrue(math.isSelected);XCTAssertFalse(physics.isSelected)
        next.tap();next.tap()
        XCTAssertTrue(app.textFields["onboarding.username"].waitForExistence(timeout:5))
        next.tap()
        XCTAssertTrue(app.textFields["onboarding.legal-name"].waitForExistence(timeout:5))
        XCTAssertTrue(app.textFields["onboarding.age"].exists)
        next.tap()
        XCTAssertTrue(app.staticTexts["Ne zaman uygunsun?"].waitForExistence(timeout:5))
        next.tap()
        XCTAssertTrue(app.staticTexts["Hazırsan başlayalım"].waitForExistence(timeout:5))
        XCTAssertFalse(next.isEnabled,"Consent is required before profile creation")
    }
    func testFamiliarTabsKeepIndependentNavigation() {
        launch("home")
        for (index,title) in ["Öğren","Eğitmenler","Takvim","İlerleme","Profil"].enumerated(){
            XCTAssertEqual(app.buttons["tab.\(index)"].label,title)
        }
        let resume=app.buttons["home.continue-course"]
        XCTAssertTrue(resume.waitForExistence(timeout:10));resume.tap()
        XCTAssertTrue(app.navigationBars["Öğrenme yolun"].waitForExistence(timeout:5))
        app.buttons["tab.4"].tap()
        XCTAssertTrue(app.buttons["profile.banner"].waitForExistence(timeout:5))
        app.buttons["tab.0"].tap()
        XCTAssertTrue(app.navigationBars["Öğrenme yolun"].waitForExistence(timeout:5))
    }
    func testRoadStartsWithLessonAndFinalFlagIsActualLesson() {
        launch("course-start")
        let first=app.buttons["road.lesson.sample-lesson-0"]
        XCTAssertTrue(first.waitForExistence(timeout:10));XCTAssertTrue(first.isHittable)
        XCTAssertEqual(first.value as? String,"Ders")
        XCTAssertFalse(app.buttons["road.checkpoint.finish"].exists)
        first.tap()
        XCTAssertTrue(app.buttons["Derse başla"].waitForExistence(timeout:5))
        app.coordinate(withNormalizedOffset:CGVector(dx:0.05,dy:0.15)).tap()
        XCTAssertFalse(app.buttons["Derse başla"].isHittable)
        launch("course-final")
        let final=app.buttons["road.lesson.sample-lesson-5"]
        XCTAssertTrue(final.waitForExistence(timeout:10));XCTAssertTrue(final.isHittable)
        XCTAssertEqual(final.value as? String,"Final dersi")
        final.tap();XCTAssertTrue(app.buttons["Derse başla"].waitForExistence(timeout:5))
        XCTAssertTrue(app.staticTexts["Bölümün son dersi"].exists)
    }
    func testPassedLessonsLeaveRoadButStayAvailableToReview() {
        launch("course-after")
        XCTAssertTrue(app.buttons["road.lesson.sample-lesson-3"].waitForExistence(timeout:10))
        for index in 0...2{XCTAssertFalse(app.buttons["road.lesson.sample-lesson-\(index)"].exists)}
        let extras=app.buttons["road.extras"];scrollTo(extras);extras.tap()
        XCTAssertTrue(app.buttons["road.checkpoint.review"].waitForExistence(timeout:5))
        let history=app.buttons["road.history"];scrollTo(history);history.tap()
        let review=app.buttons["road.review.sample-lesson-2"];scrollTo(review)
        XCTAssertTrue(review.isHittable)
    }
    func testSignupShowsGoogleAndOnlyOnePasswordField() {
        app=XCUIApplication();app.launchArguments=["--screenshot-page","signup"];app.launch()
        let google=app.buttons["auth.google"]
        XCTAssertTrue(google.waitForExistence(timeout:10) && google.isHittable)
        XCTAssertTrue(app.textFields["auth.email"].isHittable)
        XCTAssertTrue(app.secureTextFields["auth.password"].isHittable)
        XCTAssertFalse(app.secureTextFields["auth.confirm"].exists)
        XCTAssertEqual(app.secureTextFields.count,1)
        XCTAssertTrue(app.buttons["auth.submit"].exists)
        XCTAssertGreaterThan(google.frame.minY,app.secureTextFields["auth.password"].frame.maxY)
    }
    func testRecapHomeworkCanBeCompleted() {
        launch("recap")
        let item=app.buttons["recap.task.7E4D6678-B8C8-4F6F-900A-70708FBFFAB2"]
        scrollTo(item)
        XCTAssertEqual(item.value as? String,"Yapılacak")
        item.tap()
        let completed=NSPredicate(format:"value == %@","Tamamlandı")
        expectation(for:completed,evaluatedWith:item)
        waitForExpectations(timeout:5)
        scrollTo(app.buttons["recap.share-note"])
    }
    func testRecapTutorCanSaveDraftAndPublish() {
        launch("recap-tutor")
        visibleAction("recap.edit");app.buttons["recap.edit"].tap()
        let remove=app.buttons["Kazanımı kaldır"].firstMatch
        scrollTo(remove);remove.tap()
        let save=app.buttons["recap.save-draft"]
        XCTAssertTrue(save.isHittable && save.isEnabled);save.tap()
        XCTAssertTrue(app.staticTexts["Taslağın kaydedildi."].waitForExistence(timeout:5))
        let publish=app.buttons["recap.publish"]
        XCTAssertTrue(publish.isHittable && publish.isEnabled);publish.tap()
        XCTAssertTrue(app.buttons["recap.edit"].waitForExistence(timeout:8))
        XCTAssertTrue(app.staticTexts["Ders özeti öğrencinle paylaşıldı."].exists)
    }
    func testBannerCanReachLastItemAndSave() {
        launch("profile-banners");visibleAction("banner.save")
        scrollTo(app.buttons["banner.space"]);app.buttons["banner.space"].tap()
        scrollTo(app.staticTexts["banner.end"]);visibleAction("banner.save")
        app.buttons["banner.save"].tap()
        XCTAssertTrue(app.buttons["profile.banner"].waitForExistence(timeout:8))
    }
    func testLongProfileCanReachLastFieldAndSave() {
        launch("profile-studio");visibleAction("profile.save")
        scrollTo(app.switches["profile.last-field"])
        visibleAction("profile.save");app.buttons["profile.save"].tap()
        XCTAssertTrue(app.buttons["profile.banner"].waitForExistence(timeout:8))
    }
    func testCourseCreationIsVisibleAndWorks() {
        launch("course-builder");visibleAction("course.create")
        XCTAssertTrue(app.buttons["course.create"].isEnabled)
        app.buttons["course.create"].tap()
        XCTAssertTrue(app.navigationBars["Öğrenme yolun"].waitForExistence(timeout:10))
    }
    func testEducatorSubmissionIsVisibleAndWorks() {
        launch("educator-demo");visibleAction("application.continue")
        let demo=app.textViews["application.demo"].exists ? app.textViews["application.demo"]:app.textFields["application.demo"]
        scrollTo(demo);visibleAction("application.continue")
        app.buttons["application.continue"].tap()
        XCTAssertTrue(app.staticTexts["Başvurun kaydedildi."].waitForExistence(timeout:10))
    }
    func testReviewsFilterComposeKeyboardAndSuccess() {
        launch("ratings");visibleAction("ratings.write")
        app.buttons["3 yıldız"].tap()
        XCTAssertTrue(app.staticTexts["Biraz daha fazla pratik yapmak isterdim."].waitForExistence(timeout:5))
        app.buttons["ratings.write"].tap()
        XCTAssertTrue(app.buttons["rating.star.5"].waitForExistence(timeout:5));app.buttons["rating.star.5"].tap()
        let text=app.textViews["rating.comment"].exists ? app.textViews["rating.comment"]:app.textFields["rating.comment"]
        text.tap();text.typeText("Adim adim anlatim yardimci oldu.")
        let submit=app.buttons["rating.submit"];XCTAssertTrue(submit.isHittable)
        if app.keyboards.firstMatch.exists{XCTAssertLessThanOrEqual(submit.frame.maxY,app.keyboards.firstMatch.frame.minY)}
        submit.tap();XCTAssertTrue(app.staticTexts["rating.success"].waitForExistence(timeout:8) || app.staticTexts["Deneyimin kaydedildi."].exists)
    }
    func testActionsWithAccessibilityText() {
        for (page,id) in [("profile-banners","banner.save"),("profile-studio","profile.save"),("course-builder","course.create"),("educator-demo","application.continue")]{
            launch(page,largeText:true);visibleAction(id)
        }
    }
    func testNavigationAndPageScrollAudit() {
        for page in ["home","tutors","sessions","activity","profile","courses","course-path","course-lesson","achievements","privacy","account-settings","library","workshop","history","community","leaderboard","inbox","plan","offer","focus","certificates","session","session-completed","messages","public-profile","ratings-empty","ratings-error","application"] {
            launch(page)
            let scroll=app.scrollViews.firstMatch.exists ? app.scrollViews.firstMatch:app.collectionViews.firstMatch
            if scroll.exists{scroll.swipeUp();scroll.swipeUp()}
            XCTAssertTrue(app.buttons["tab.4"].isHittable,"Dock blocked on \(page)")
            app.buttons["tab.4"].tap();XCTAssertTrue(app.buttons["profile.banner"].waitForExistence(timeout:8),page)
        }
    }
}
