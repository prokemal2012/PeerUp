import XCTest
import UIKit
import SwiftMath
@testable import PeerUp

final class OnboardingProfileTests:XCTestCase {
    func testHandlesMatchServerRulesAndNormalizeBeforeReservation(){
        XCTAssertEqual(OnboardingProfilePolicy.username("  Student_16  "),"student_16")
        for value in ["abc","a_1",String(repeating:"a",count:24)]{XCTAssertTrue(OnboardingProfilePolicy.validUsername(value),value)}
        for value in ["ab","1abc","a b","çağrı",String(repeating:"a",count:25),"name/path"]{XCTAssertFalse(OnboardingProfilePolicy.validUsername(value),value)}
    }
    func testLegalNamesPreserveAccentsAndMultipleGivenNames(){
        XCTAssertEqual(OnboardingProfilePolicy.fullName("  Ayşe  Deniz\nYılmaz  "),"Ayşe Deniz Yılmaz")
        for name in ["Ayşe Deniz Yılmaz","Anne-Marie O’Neill","李 小龍"]{XCTAssertTrue(OnboardingProfilePolicy.validFullName(name),name)}
        for name in ["","Zeynep","Name 123","First "+String(repeating:"x",count:80)]{XCTAssertFalse(OnboardingProfilePolicy.validFullName(name),name)}
    }
    func testAgeBoundaryAndMissingAge(){
        for age in [13,16,99]{XCTAssertTrue(OnboardingProfilePolicy.validAge(age))}
        for age:Int? in [nil,0,12,100]{XCTAssertFalse(OnboardingProfilePolicy.validAge(age))}
    }
}

@MainActor final class APIContractTests:XCTestCase {
    private var client:APIClient{APIClient(baseURL:URL(string:"http://localhost:8788")!)}
    override func setUp() async throws {TokenVault.remove()}
    override func tearDown() async throws {TokenVault.remove()}
    func testRealAccountKeychainProfilePlanAndDeletion() async throws {
        let store=AppStore(api:client)
        var profile=StudentProfile();profile.name="Native contract test"
        let email="native-\(UUID().uuidString.lowercased())@test.peerup.local"
        let registered=await store.register(email:email,password:"native-test-fixture-only",profile:profile)
        XCTAssertTrue(registered,store.actionError ?? "Registration failed")
        XCTAssertTrue(store.data.onboarded)
        XCTAssertEqual(store.data.email,email)
        XCTAssertNotNil(TokenVault.read(),"Session token must be stored in Keychain")
        profile.topic="Denklemler"
        let updated=await store.updateProfile(profile);XCTAssertTrue(updated,store.actionError ?? "Profile failed")
        XCTAssertEqual(store.data.profile.topic,"Denklemler")
        let generated=await store.createPlan(subject:"Matematik",topic:"Denklemler",minutes:45,goal:"Temelleri anlamak")
        XCTAssertTrue(generated,store.actionError ?? "Plan failed")
        XCTAssertEqual(store.data.plan?.duration,45)
        let step=try XCTUnwrap(store.data.plan?.steps.first)
        await store.toggleStep(step);XCTAssertEqual(store.data.plan?.steps.first?.done,true)
        let goal=await store.setGoal(3);XCTAssertTrue(goal);XCTAssertEqual(store.data.weeklyGoal,3)
        let deleted=await store.deleteAccount();XCTAssertTrue(deleted,store.actionError ?? "Delete failed")
        XCTAssertFalse(store.data.onboarded);XCTAssertNil(TokenVault.read())
    }
    func testLoginDecoderAndInvalidCredentials() async throws {
        var profile=StudentProfile();profile.name="Login contract"
        let email="login-\(UUID().uuidString.lowercased())@test.peerup.local"
        let registered:AuthResponse=try await client.request("POST","/auth/register",body:APIClient.encoder.encode(RegisterRequest(email:email,password:"native-fixture-password",profile:profile,acceptedTerms:true)))
        let logged:AuthResponse=try await client.request("POST","/auth/login",body:APIClient.encoder.encode(LoginRequest(email:email,password:"native-fixture-password")))
        XCTAssertEqual(logged.data.userID,registered.data.userID)
        do {
            let _:AuthResponse=try await client.request("POST","/auth/login",body:APIClient.encoder.encode(LoginRequest(email:email,password:"incorrect-password")))
            XCTFail("Invalid login must not succeed")
        }catch{XCTAssertTrue(error.localizedDescription.contains("hatalı"))}
        let _:EmptyResponse=try await client.request("DELETE","/me",token:logged.token)
    }
}

private actor CacheLoadCounter {
    private(set) var count=0
    func load()->Data {count+=1;return Data(repeating:7,count:32)}
}

final class LightweightCacheTests:XCTestCase {
    func testConcurrentReadsShareOneRequest() async throws {
        let cache=APIResponseCache(limit:128),counter=CacheLoadCounter()
        try await withThrowingTaskGroup(of:Data.self){group in
            for _ in 0..<16{group.addTask{try await cache.value(key:"account-A/me",ttl:30){
                try await Task.sleep(for:.milliseconds(40));return await counter.load()
            }}}
            for try await value in group{XCTAssertEqual(value.count,32)}
        }
        let count=await counter.count;XCTAssertEqual(count,1)
        let stats=await cache.stats();XCTAssertEqual(stats.requests,1);XCTAssertEqual(stats.bytes,32)
    }
    func testEvictionIsBoundedAndAccountKeysStaySeparate() async throws {
        let cache=APIResponseCache(limit:64)
        _=try await cache.value(key:"account-A/me",ttl:30){Data(repeating:1,count:48)}
        _=try await cache.value(key:"account-B/me",ttl:30){Data(repeating:2,count:48)}
        let stats=await cache.stats();XCTAssertLessThanOrEqual(stats.bytes,64)
        let a=await cache.cached(key:"account-A/me"),b=await cache.cached(key:"account-B/me")
        XCTAssertNil(a);XCTAssertEqual(b?.first,2)
        await cache.trim();let trimmed=await cache.stats();XCTAssertEqual(trimmed.bytes,0)
        XCTAssertNil(APIResponseCache.ttl("/media/photo"),"Don't retain another base64 copy of media")
        XCTAssertNil(APIResponseCache.ttl("/conversations/one"),"Messages must stay live")
    }
    func testResetRejectsAnOldInFlightResponse() async throws {
        let cache=APIResponseCache(limit:128)
        let started=expectation(description:"Load started")
        let pending=Task {try await cache.value(key:"old-account/me",ttl:30){
            started.fulfill()
            // Simulate a transport which finishes despite cancellation.
            try? await Task.sleep(for:.seconds(2))
            return Data([1,2,3])
        }}
        await fulfillment(of:[started],timeout:2)
        await cache.clear()
        do{_=try await pending.value;XCTFail("Old account response escaped reset")}
        catch{XCTAssertTrue(error is CancellationError)}
        let stats=await cache.stats();XCTAssertEqual(stats.bytes,0)
    }
    @MainActor func testThumbnailCoalescingSizingAndReset() async throws {
        let format=UIGraphicsImageRendererFormat();format.scale=1
        let renderer=UIGraphicsImageRenderer(size:CGSize(width:1800,height:1200),format:format)
        let image=renderer.image{context in UIColor.blue.setFill();context.fill(CGRect(x:0,y:0,width:1800,height:1200))}
        let bytes=try XCTUnwrap(image.jpegData(compressionQuality:0.8))
        let store=AppStore(api:APIClient(baseURL:URL(string:"http://example.invalid")!))
        store.isScreenshotPreview=true;store.social.previewMedia["fixture"]=bytes
        async let first=store.social.image("fixture",pixels:100)
        async let second=store.social.image("fixture",pixels:120)
        let (a,b)=await(first,second)
        let thumbnail=try XCTUnwrap(a)
        XCTAssertTrue(thumbnail===b,"Nearby avatar sizes must share one decoded thumbnail")
        XCTAssertLessThanOrEqual(thumbnail.cgImage!.width,128)
        XCTAssertLessThanOrEqual(thumbnail.cgImage!.height,128)
        store.social.reset();store.social.previewMedia["fixture"]=bytes
        let replacement=await store.social.image("fixture",pixels:100)
        XCTAssertNotNil(replacement);XCTAssertFalse(thumbnail===replacement)
        let corrupt=await MediaPreparation.shared.thumbnail(Data([0,1,2]),pixels:128);XCTAssertNil(corrupt)
    }
}

@MainActor final class RoadJourneyTests:XCTestCase {
    private func course(done:Int)->LearningCourse {
        var course=CourseFixtures.course
        course.completedLessons=done
        for i in course.lessons.indices{course.lessons[i].completed=i<done;course.lessons[i].locked=i>done}
        return course
    }
    private func unit(_ course:LearningCourse)->CourseUnit{CourseUnit(id:"test-unit",title:course.title,startIndex:0,lessonCount:course.lessons.count,completed:course.completedLessons==course.lessons.count)}
    func testStartIsLessonAndFlagBelongsToActualFinalLesson(){
        let c=course(done:0),stops=RoadJourney.stops(course:c,unit:unit(c))
        XCTAssertEqual(stops.first?.artwork,"active-book")
        XCTAssertEqual(stops.filter(\.final).map(\.id),[c.lessons.last!.id])
        XCTAssertEqual(stops.last?.artwork,"finish")
        XCTAssertEqual(stops.map(\.id),c.lessons.map(\.id),"No synthetic finish or special stop can become the first lesson")
    }
    func testCompletionCompactsAndEnlargesNextLessonWithoutLosingHistory(){
        let before=course(done:2),after=course(done:3)
        XCTAssertNotEqual(before,after,"A course update with the same ID must invalidate SwiftUI progress views")
        let old=RoadJourney.stops(course:before,unit:unit(before)),new=RoadJourney.stops(course:after,unit:unit(after))
        XCTAssertFalse(new.contains{$0.id==before.lessons[2].id})
        XCTAssertEqual(new.first?.id,before.lessons[3].id)
        XCTAssertEqual(new.first?.distance,0)
        XCTAssertGreaterThan(new.first!.size,old[1].size)
        XCTAssertEqual(new.first!.size,old.first!.size)
        XCTAssertEqual(new.map(\.distance),[0,1,2])
        XCTAssertEqual(after.lessons.count,6);XCTAssertTrue(after.lessons[2].completed)
        XCTAssertTrue(RoadJourney.stops(course:course(done:6),unit:unit(course(done:6))).isEmpty)
    }
    func testPerspectiveShrinksWithDistanceAndKeepsAccessibleTargets(){
        let sizes=(0..<24).map{RoadJourney.size(distance:$0)}
        XCTAssertEqual(sizes.first,90)
        for i in 1..<sizes.count{XCTAssertLessThanOrEqual(sizes[i],sizes[i-1]);XCTAssertGreaterThanOrEqual(sizes[i],48)}
        XCTAssertEqual(RoadJourney.progress(slot:0,start:0.28),0.88,accuracy:0.001)
        XCTAssertLessThan(RoadJourney.progress(slot:4,start:0.28),RoadJourney.progress(slot:1,start:0.28))
        let final=course(done:5),stop=RoadJourney.stops(course:final,unit:unit(final)).first!
        XCTAssertEqual(stop.artwork,"finish");XCTAssertFalse(stop.node.locked);XCTAssertEqual(stop.size,90)
    }
    func testFullArtworkBoundsRetainDecorationAroundButtonBody(){
        for frame in VisualAssetCache.frames.values where frame.category=="checkpoint" {
            let anchor=frame.anchor!;XCTAssertGreaterThan(anchor[0],0,frame.id);XCTAssertGreaterThan(anchor[1],0,frame.id)
            XCTAssertGreaterThan(frame.rect[2],anchor[0]+anchor[2],frame.id)
            XCTAssertGreaterThan(frame.rect[3],anchor[1]+anchor[3],frame.id)
            XCTAssertNotNil(VisualAssetCache.image(frame.id))
        }
    }
    func testExteriorMaskKeepsWhiteInsideArtwork(){
        let size=9;var pixels=[UInt8](repeating:255,count:size*size*4)
        for y in 2...6{for x in 2...6 where x==2 || x==6 || y==2 || y==6{let i=(y*size+x)*4;pixels[i]=20;pixels[i+1]=50;pixels[i+2]=150}}
        let provider=CGDataProvider(data:Data(pixels) as CFData)!
        let input=CGImage(width:size,height:size,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:size*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue),provider:provider,decode:nil,shouldInterpolate:false,intent:.defaultIntent)!
        let output=CheckpointCompositing.image(input),data=Array(output.dataProvider!.data! as Data)
        XCTAssertEqual(data[3],0,"Exterior is transparent on scenery")
        XCTAssertEqual(data[(4*size+4)*4+3],255,"White book pages/checks stay opaque")
        XCTAssertEqual(data[(2*size+2)*4+3],255,"Colored outline stays intact")
        XCTAssertEqual(Array(input.dataProvider!.data! as Data)[3],255,"Source artwork is unchanged")
    }
}

final class LessonNotationTests:XCTestCase {
    func testGraphAnalysisHandlesTwoDoubleLinearAndMissingRoots(){
        XCTAssertEqual(LessonGraphAnalysis.roots(a:1,b:-5,c:6),[2,3])
        XCTAssertEqual(LessonGraphAnalysis.roots(a:1,b:-2,c:1),[1])
        XCTAssertEqual(LessonGraphAnalysis.roots(a:0,b:2,c:-4),[2])
        XCTAssertTrue(LessonGraphAnalysis.roots(a:1,b:0,c:1).isEmpty)
        XCTAssertTrue(LessonGraphAnalysis.roots(a:0,b:0,c:0).isEmpty)
        XCTAssertEqual(LessonGraphAnalysis.equation(a:0,b:1,c:0),"y=x")
        XCTAssertEqual(LessonGraphAnalysis.equation(a:0,b:0,c:0),"y=0")
    }
    func testElementSearchAndSubjectRecallCards(){
        XCTAssertEqual(LessonChemicalElement.matching("Oksijen").map(\.id),[8])
        XCTAssertEqual(LessonChemicalElement.matching("20").map(\.symbol),["Ca"])
        XCTAssertTrue(LessonChemicalElement.matching("not-an-element").isEmpty)
        for subject in ["Matematik","Fizik","Kimya","İngilizce","Tarih"]{XCTAssertEqual(LessonRecallCard.cards(for:subject).count,3)}
    }
    func testDisplayInlineAndCodeAreSeparatedWithoutExecutingCode(){
        let source=#"Bir oran $\frac{1}{2}$ ve \[x^{2}+y_{1}\]."#+"\n```python\nprint('$x$')\n```"
        let parts=LessonNotation.parts(source)
        XCTAssertEqual(parts.filter{$0.kind == .equation}.count,2)
        XCTAssertEqual(parts.filter{$0.kind == .code}.first?.text,"print('$x$')\n")
        XCTAssertTrue(parts.contains{$0.kind == .prose && $0.text.contains("Bir oran")})
    }
    func testLegacyFormulaAndUnicodeAreStillReadable(){
        XCTAssertEqual(LessonNotation.equations("Standart biçim (ax² + bx + c = 0) olsun."),["ax^{2} + bx + c = 0"])
        XCTAssertEqual(LessonNotation.equations("Değer x=-2.5 olsun."),["x=-2.5"])
        XCTAssertTrue(LessonNotation.equations("f(x)=2x+1 için örnek ver.").contains("f(x)=2x+1"))
        XCTAssertEqual(LessonNotation.normalize("x²+v₀"),"x^{2}+v_{0}")
        XCTAssertTrue(LessonNotation.equations("Bugün iki öğrenci birlikte çalıştı.").isEmpty)
        XCTAssertFalse(LessonNotation.isSafeEquation(String(repeating:"{",count:33)+"x"+String(repeating:"}",count:33)))
        XCTAssertFalse(LessonNotation.isSafeEquation("x^{2"))
    }
    func testUnitConversionsIncludeAffineTemperaturesAndRejectNonfinite(){
        func value(_ category:String,_ source:String,_ target:String,_ number:Double)->Double?{let units=LessonUnits.units(category);return LessonUnits.convert(number,from:units.first{$0.id==source}!,to:units.first{$0.id==target}!)}
        XCTAssertEqual(value("Uzunluk","cm","m",100)!,1,accuracy:1e-8)
        XCTAssertEqual(value("Hız","km/h","m/s",72)!,20,accuracy:1e-8)
        XCTAssertEqual(value("Sıcaklık","°C","K",0)!,273.15,accuracy:1e-6)
        XCTAssertEqual(value("Sıcaklık","°F","°C",32)!,0,accuracy:1e-6)
        XCTAssertNil(value("Uzunluk","m","cm",.infinity))
        XCTAssertEqual(LessonToolKind.forSubject("Fizik"),.units)
        XCTAssertEqual(LessonToolKind.forSubject("İngilizce"),.pronunciation)
        XCTAssertEqual(LessonToolKind.forSubject("Kimya"),.elements)
    }
}

@MainActor final class LessonEquationRenderTests:XCTestCase {
    func testLessonRecallUsesTaughtChecksInsteadOfPrivateQuizAnswers(){
        let lesson=CourseFixtures.lesson,cards=lesson.recallCards
        XCTAssertEqual(cards.count,lesson.teaching?.sections?.count)
        XCTAssertEqual(cards.first?.answer,lesson.teaching?.sections?.first?.answer)
        XCTAssertFalse(cards.contains{card in lesson.questions.contains{$0.prompt==card.question}})
    }
    func testNativeFractionsRootsAndSubscriptsHaveRealTypesetBounds(){
        for equation in [#"\frac{-b\pm\sqrt{b^{2}-4ac}}{2a}"#,#"v_{0}+at"#,#"2\mathrm{H}_{2}+\mathrm{O}_{2}\rightarrow2\mathrm{H}_{2}\mathrm{O}"#]{
            let label=MTMathUILabel();label.fontSize=24;label.latex=equation
            XCTAssertNil(label.error,equation)
            XCTAssertTrue(label.intrinsicContentSize.width.isFinite && label.intrinsicContentSize.height>20)
        }
        let flat=MTMathUILabel();flat.fontSize=24;flat.latex="x+1"
        let fraction=MTMathUILabel();fraction.fontSize=24;fraction.latex = #"\frac{x+1}{2}"#
        XCTAssertGreaterThan(fraction.intrinsicContentSize.height,flat.intrinsicContentSize.height)
    }
    func testInvalidLatexCanBeDetectedForPlainTextFallback(){let label=MTMathUILabel();label.latex = #"\notARealCommand{x}"#;XCTAssertNotNil(label.error)}
}
