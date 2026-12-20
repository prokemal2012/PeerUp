import SwiftUI
import ClerkKit
import AuthenticationServices

@MainActor enum ClerkBridge {
    static var key:String { (Bundle.main.object(forInfoDictionaryKey:"ClerkPublishableKey") as? String ?? "").trimmingCharacters(in:.whitespacesAndNewlines) }
    static var issuer:String? {
        guard key.hasPrefix("pk_test_") || key.hasPrefix("pk_live_") else{return nil}
        var encoded=String(key.dropFirst(8)).replacingOccurrences(of:"-",with:"+").replacingOccurrences(of:"_",with:"/")
        encoded += String(repeating:"=",count:(4-encoded.count%4)%4)
        guard let bytes=Data(base64Encoded:encoded),let decoded=String(data:bytes,encoding:.utf8),decoded.hasSuffix("$") else{return nil}
        let host=String(decoded.dropLast());guard host.range(of:"^[A-Za-z0-9][A-Za-z0-9.-]*[A-Za-z0-9]$",options:.regularExpression) != nil,host.contains(".") else{return nil}
        return "https://"+host.lowercased()
    }
    static var configured:Bool {issuer != nil}
    static var preview:Bool {ProcessInfo.processInfo.arguments.contains("--ai-privacy-smoke-test") || ProcessInfo.processInfo.arguments.contains("--messaging-smoke-test") || ProcessInfo.processInfo.arguments.contains("--api-smoke-test") || ProcessInfo.processInfo.arguments.contains("--screenshot-page")}
    static let instance:Clerk? = configured && !preview ? Clerk.configure(publishableKey:key):nil
    static var userID:String? {instance?.user?.id}
    static var identity:String {"\(userID ?? "signed-out"):\(instance?.isLoaded ?? false)"}
    static func token() async throws ->String {guard let instance,let token=try await instance.auth.getToken() else{throw APIError(message:"Clerk ile tekrar giriş yap.",statusCode:401)};return token}
}
struct ClerkEnvironment:ViewModifier {
    func body(content:Content)->some View {if let clerk=ClerkBridge.instance{content.environment(clerk)}else{content}}
}
enum AuthPasswordPolicy {
    static let minimumLength=8
    static func accepts(_ password:String)->Bool{password.count>=minimumLength}
}

// Credentials and verification stay in Clerk. PeerUp only collects learning preferences afterwards.
struct ClerkSignInView:View {
    enum Page { case login, signup, code, forgot, newPassword }
    @Environment(AppStore.self) private var store
    @Environment(\.peerReduceMotion) private var reduceMotion
    @State private var page:Page = .login
    @State private var email=""
    @State private var password=""
    @State private var code=""
    @State private var visible=false
    @State private var accepted=false
    @State private var busy=false
    @State private var googleBusy=false
    @State private var appleBusy=false
    @State private var error:String?
    @State private var signIn:SignIn?
    @State private var signUp:SignUp?
    @State private var mfa:SignIn.MfaType?
    @State private var resendAt=Date.distantPast
    @State private var privacy=false
    @FocusState private var focus:Input?
    private enum Input {case email,password,code}
    init(preview:String?=nil,createAccount:Bool=false) {
        if createAccount && preview==nil{_page=State(initialValue:.signup)}
        if let preview {
            _page=State(initialValue:preview == "signup" ? .signup:preview == "code" ? .code:preview == "forgot" ? .forgot:preview == "reset" ? .newPassword:.login)
            if preview == "code" {_email=State(initialValue:"zeynep@example.com")}
            if preview == "error" {_error=State(initialValue:"Giriş tamamlanamadı. E-posta ve parolanı kontrol edip tekrar dene.")}
        }
    }
    private var title:String {switch page{case .login:return "Tekrar hoş geldin.";case .signup:return "Hesabını oluştur.";case .code:return "E-postanı doğrula.";case .forgot:return "Parolanı yenile.";case .newPassword:return "Yeni bir parola seç."}}
    private var subtitle:String {switch page{case .login:return "Öğrenme yolculuğuna kaldığın yerden devam et.";case .signup:return "Birlikte öğrenmek için ilk adım.";case .code:return mfa == .totp ? "Doğrulayıcı uygulamandaki güncel kodu gir.":mfa == .phoneCode ? "Telefonuna gönderilen doğrulama kodunu gir.":mfa != nil ? "Hesabını korumak için doğrulama kodunu gir.":"\(email) adresine gönderilen 6 haneli kodu gir.";case .forgot:return "Sana parola yenileme kodu göndereceğiz.";case .newPassword:return "Hesabını korumak için güçlü bir parola oluştur."}}
    private var valid:Bool {switch page{case .code:return code.count>=6;case .forgot:return email.contains("@");case .login:return email.contains("@") && !password.isEmpty;case .signup:return email.contains("@") && AuthPasswordPolicy.accepts(password) && accepted;case .newPassword:return AuthPasswordPolicy.accepts(password)}}
    private var isEntryPage:Bool {page == .login || page == .signup}
    var body:some View {
        NavigationStack {
            GeometryReader { geometry in
                let compact=geometry.size.height<680
                ScrollView {
                    VStack(alignment:.leading,spacing:compact ? 8:18) {
                        brandHeader
                        VStack(alignment:.leading,spacing:7){
                            Text(title).font(.system(.title,design:.default,weight:.bold)).tracking(-0.7).fixedSize(horizontal:false,vertical:true)
                            if !compact || !isEntryPage {Text(subtitle).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)}
                        }.layoutAuditID("auth.heading")
                        fields.layoutAuditID("auth.fields")
                        if isEntryPage && socialLoginAvailable {
                            HStack(spacing:12){Rectangle().fill(Color.primary.opacity(0.08)).frame(height:1);Text("veya").font(.caption).foregroundStyle(.secondary).fixedSize();Rectangle().fill(Color.primary.opacity(0.08)).frame(height:1)}.padding(.vertical,4).accessibilityHidden(true)
                            socialButtons
                        }
                        if page == .signup {termsRow.layoutAuditID("auth.terms")}
                        if let error {Label(error,systemImage:"exclamationmark.circle.fill").font(.subheadline).foregroundStyle(.red).padding(12).frame(maxWidth:.infinity,alignment:.leading).background(Color.red.opacity(0.05),in:RoundedRectangle(cornerRadius:15)).accessibilityLabel("Hata: "+error).accessibilityIdentifier("auth.error")}
                        Color.clear.frame(height:1).layoutAuditID("last.auth")
                    }.padding(.horizontal,24).padding(.vertical,compact ? 8:20).frame(maxWidth:520).frame(maxWidth:.infinity).frame(minHeight:geometry.size.height,alignment:.top).disabled(busy)
                }.scrollBounceBehavior(.basedOnSize).scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
            }
            .safeAreaInset(edge:.bottom,spacing:0){authFooter}
            .background(.white).toolbar(.hidden,for:.navigationBar).tint(Theme.blue)
            .toolbar{ToolbarItemGroup(placement:.keyboard){Spacer();Button("Bitti"){focus=nil}}}
            .sheet(isPresented:$privacy){NavigationStack{PrivacyText().toolbar{ToolbarItem(placement:.confirmationAction){Button("Bitti"){privacy=false}}}}}
            .environment(\.openURL,OpenURLAction { url in
                if url.scheme=="peerup",url.host=="terms"{privacy=true;return .handled}
                return .systemAction
            })
        }
    }
    private var brandHeader:some View {
        HStack(spacing:10){
            if page != .login {Button{reset(to:.login)}label:{Image(systemName:"chevron.left").font(.body.weight(.semibold)).frame(width:44,height:44).background(Theme.canvas,in:Circle())}.buttonStyle(PressButtonStyle()).accessibilityLabel("Giriş ekranına dön")}
            Text("PeerUp").font(.system(.title3,design:.default,weight:.semibold)).tracking(-0.5)
            Spacer();PipImage(size:42,pose:.hello)
        }.frame(minHeight:44).foregroundStyle(.primary).layoutAuditID("auth.brand")
    }
    private var fields:some View {
        VStack(alignment:.leading,spacing:12) {
            if page == .login || page == .signup || page == .forgot {
                entry("E-posta"){
                    TextField("E-posta adresin",text:$email).keyboardType(.emailAddress).textContentType(.username).textInputAutocapitalization(.never).autocorrectionDisabled().focused($focus,equals:.email).accessibilityIdentifier("auth.email").submitLabel(page == .forgot ? .go:.next).onSubmit{if page == .forgot{Task{await submit()}}else{focus = .password}}
                }
            }
            if page == .login || page == .signup || page == .newPassword {
                passwordEntry
                if page == .login {Button("Parolamı unuttum"){reset(to:.forgot)}.font(.caption.weight(.semibold)).frame(maxWidth:.infinity,alignment:.trailing).frame(minHeight:44)}
            }
            if page == .code {
                TextField("000000",text:$code).keyboardType(.numberPad).textContentType(.oneTimeCode).font(.system(size:28,weight:.medium,design:.monospaced)).tracking(12).multilineTextAlignment(.center).padding(18).background(Theme.canvas,in:RoundedRectangle(cornerRadius:18)).focused($focus,equals:.code).accessibilityLabel("Doğrulama kodu").onChange(of:code){_,value in code=String(value.filter(\.isNumber).prefix(8))}
                TimelineView(.periodic(from:.now,by:1)){context in let left=max(0,Int(resendAt.timeIntervalSince(context.date).rounded(.up)));Button(left>0 ? "Tekrar gönder · \(left) sn":"Kodu tekrar gönder"){Task{await resend()}}.font(.subheadline.weight(.semibold)).frame(maxWidth:.infinity,minHeight:44).disabled(left>0 || busy)}
            }
        }
    }
    private func entry<C:View>(_ title:String,passwordRule:Bool=false,@ViewBuilder content:()->C)->some View {
        VStack(alignment:.leading,spacing:6){HStack(alignment:.firstTextBaseline){Text(title).font(.subheadline.weight(.medium));Spacer();if passwordRule{Label("En az \(AuthPasswordPolicy.minimumLength) karakter",systemImage:AuthPasswordPolicy.accepts(password) ? "checkmark.circle.fill":"lock").font(.caption).foregroundStyle(AuthPasswordPolicy.accepts(password) ? Theme.blue:Color.secondary).accessibilityIdentifier("auth.password-rule")}};content().font(.body).padding(.horizontal,16).frame(minHeight:50).background(Theme.canvas,in:RoundedRectangle(cornerRadius:16)).overlay(RoundedRectangle(cornerRadius:16).strokeBorder(Color.primary.opacity(0.04)))}
    }
    private var passwordEntry:some View {
        entry("Parola",passwordRule:page != .login){
            HStack(spacing:6){Group{if visible{TextField(page == .login ? "Parolan":"En az 8 karakter",text:$password)}else{SecureField(page == .login ? "Parolan":"En az 8 karakter",text:$password)}}.textContentType(page == .login ? .password:.newPassword).textInputAutocapitalization(.never).autocorrectionDisabled().focused($focus,equals:.password).accessibilityIdentifier("auth.password").submitLabel(.go).onSubmit{Task{await submit()}}
                Button{visible.toggle()}label:{Image(systemName:visible ? "eye.slash":"eye").font(.body).foregroundStyle(.secondary).frame(width:44,height:44)}.buttonStyle(.plain).accessibilityLabel(visible ? "Parolayı gizle":"Parolayı göster")
            }
        }
    }
    private var termsRow:some View {
        HStack(alignment:.center,spacing:8){
            Button{accepted.toggle()}label:{Image(systemName:accepted ? "checkmark.square.fill":"square").font(.system(size:22,weight:.medium)).foregroundStyle(accepted ? Theme.blue:Color.secondary).frame(width:44,height:44)}.buttonStyle(PressButtonStyle()).accessibilityLabel("Kullanım koşullarını ve gizliliği kabul ediyorum").accessibilityValue(accepted ? "Kabul edildi":"Kabul edilmedi").accessibilityAddTraits(accepted ? .isSelected:[]).accessibilityIdentifier("auth.accept-terms")
            Text("[Koşulları ve gizliliği](peerup://terms) kabul ediyorum.").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
    private var authFooter:some View {
        BottomActionBar{
            VStack(spacing:2){
                PrimaryButton(title:busy && !googleBusy && !appleBusy ? "Bir saniye…":page == .forgot ? "Kodu gönder":page == .signup ? "Hesabımı oluştur":"Devam et",isLoading:busy && !googleBusy && !appleBusy){Task{await submit()}}.disabled(!valid || busy).accessibilityIdentifier("auth.submit").layoutAuditID("action.auth")
                if isEntryPage {
                    Button{reset(to:page == .login ? .signup:.login)}label:{ViewThatFits(in:.horizontal){HStack(spacing:5){Text(page == .login ? "Henüz hesabın yok mu?":"Zaten bir hesabın var mı?").foregroundStyle(.secondary);Text(page == .login ? "Kayıt ol":"Giriş yap").fontWeight(.semibold)};Text(page == .login ? "Kayıt ol":"Giriş yap").fontWeight(.semibold)}.font(.subheadline).frame(maxWidth:.infinity,minHeight:44)}.buttonStyle(PressButtonStyle()).disabled(busy).accessibilityIdentifier("auth.switch").layoutAuditID("auth.switch")
                }
            }.frame(maxWidth:520).frame(maxWidth:.infinity)
        }
    }
    private var socialButtons:some View {
        VStack(spacing:10){
            Button{Task{await googleSignIn()}}label:{HStack(spacing:12){BundledArtworkImage(name:"GoogleMark",fallback:"g.circle").frame(width:21,height:21);Spacer(minLength:0);Text(googleBusy ? "Google’a bağlanılıyor…":"Google ile devam et").font(.subheadline.weight(.semibold));Spacer(minLength:0);if googleBusy{AppProgress()}else{Color.clear.frame(width:21,height:21)}}.padding(.horizontal,17).frame(maxWidth:.infinity,minHeight:50).foregroundStyle(.primary).background(.white,in:RoundedRectangle(cornerRadius:16)).overlay(RoundedRectangle(cornerRadius:16).strokeBorder(Color.primary.opacity(0.13),lineWidth:1))}.buttonStyle(PressButtonStyle()).disabled(busy).accessibilityIdentifier("auth.google").layoutAuditID("auth.google")
            if appleConfigured {
                Button{Task{await appleSignIn()}}label:{HStack(spacing:12){Image(systemName:"apple.logo").font(.system(size:23));Spacer(minLength:0);Text(appleBusy ? "Apple’a bağlanılıyor…":"Apple ile devam et").font(.subheadline.weight(.semibold));Spacer(minLength:0);if appleBusy{AppProgress().tint(.white)}else{Color.clear.frame(width:23,height:23)}}.padding(.horizontal,17).frame(maxWidth:.infinity,minHeight:50).foregroundStyle(.white).background(Color(red:0.08,green:0.08,blue:0.09),in:RoundedRectangle(cornerRadius:16))}.buttonStyle(PressButtonStyle()).disabled(busy).accessibilityIdentifier("auth.apple")
            }
        }
    }
    private var appleConfigured:Bool {Bundle.main.object(forInfoDictionaryKey:"PeerUpAppleSignInEnabled") as? Bool == true}
    private var socialLoginAvailable:Bool {
        #if DEBUG
        return true
        #else
        // Do not ship Google as the only social login, or display a dead Apple button.
        return appleConfigured && ClerkBridge.key.hasPrefix("pk_live_")
        #endif
    }
    @MainActor private func appleSignIn() async {
        guard !busy,appleConfigured else{return};busy=true;appleBusy=true;error=nil;focus=nil
        defer{busy=false;appleBusy=false}
        do{guard let clerk=ClerkBridge.instance else{throw APIError(message:"Giriş hizmetine şu an ulaşılamıyor.")}
            let result=try await clerk.auth.signInWithApple()
            switch result{case .signIn(let attempt):try await continueSignIn(attempt);case .signUp(let attempt):try await continueSignUp(attempt)}
        }catch is CancellationError{}catch{let ns=error as NSError;if ns.domain != ASAuthorizationError.errorDomain || ns.code != ASAuthorizationError.canceled.rawValue{self.error=error.localizedDescription}}
    }
    @MainActor private func googleSignIn() async {
        guard !busy else{return};busy=true;googleBusy=true;error=nil;focus=nil
        defer{busy=false;googleBusy=false}
        do{
            guard let clerk=ClerkBridge.instance else{throw APIError(message:"Clerk bağlantısı hazır değil. Birazdan tekrar dene.")}
            guard let google=clerk.environment?.userSettings.social["oauth_google"],google.enabled,google.authenticatable else{throw APIError(message:"Google ile giriş şu anda kullanılamıyor. E-posta ve parolanla devam edebilirsin.")}
            let result=try await clerk.auth.signInWithOAuth(provider:.google)
            switch result{case .signIn(let attempt):try await continueSignIn(attempt);case .signUp(let attempt):try await continueSignUp(attempt)}
        }catch is CancellationError{}catch{
            let ns=error as NSError
            if ns.domain != ASWebAuthenticationSessionErrorDomain || ns.code != ASWebAuthenticationSessionError.canceledLogin.rawValue{self.error=error.localizedDescription}
        }
    }
    private func reset(to next:Page){guard !busy else{return};error=nil;signIn=nil;signUp=nil;mfa=nil;code="";password="";focus=nil;withAnimation(reduceMotion ? nil:.easeInOut(duration:0.2)){page=next}}
    private func activate(_ session:String?) async throws {guard let clerk=ClerkBridge.instance,let session else{throw APIError(message:"Clerk oturumu tamamlanamadı. Tekrar dene.",statusCode:401)};try await clerk.auth.setActive(sessionId:session);password="";code="";await store.syncClerkUser()}
    private func continueSignUp(_ result:SignUp) async throws {
        signUp=result
        if result.status == .complete {try await activate(result.createdSessionId);return}
        guard result.missingFields.isEmpty else{throw APIError(message:"Clerk hesap ayarlarında yalnızca e-posta ve parola gerekli olmalı. Kullanıcı adı zorunluluğunu kapat.",statusCode:422)}
        signUp=try await result.sendEmailCode();page = .code;resendAt=Date().addingTimeInterval(30);focus = .code
    }
    private func continueSignIn(_ result:SignIn) async throws {
        signIn=result
        switch result.status {
        case .complete:try await activate(result.createdSessionId)
        case .needsNewPassword:password="";page = .newPassword;focus = .password
        case .needsSecondFactor,.needsClientTrust:
            let factors=result.supportedSecondFactors ?? []
            if factors.contains(where:{$0.strategy == .totp}) {mfa = .totp}
            else if factors.contains(where:{$0.strategy == .emailCode}) {mfa = .emailCode;signIn=try await result.sendMfaEmailCode()}
            else if factors.contains(where:{$0.strategy == .phoneCode}) {mfa = .phoneCode;signIn=try await result.sendMfaPhoneCode()}
            else {throw APIError(message:"Bu hesabın doğrulama yöntemi desteklenmiyor. Clerk hesap ayarlarını kontrol et.",statusCode:422)}
            code="";page = .code;resendAt=Date().addingTimeInterval(30);focus = .code
        case .needsFirstFactor:
            signIn=try await result.sendEmailCode();page = .code;resendAt=Date().addingTimeInterval(30);focus = .code
        default:throw APIError(message:"Giriş tamamlanamadı. Tekrar dene.",statusCode:401)
        }
    }
    private func submit() async {
        guard valid,!busy else{return};busy=true;error=nil;focus=nil;defer{busy=false}
        do {
            guard let clerk=ClerkBridge.instance else{throw APIError(message:"Clerk yapılandırması hazır değil. Projedeki Clerk-Setup.md dosyasını kontrol et.",statusCode:503)}
            email=email.trimmingCharacters(in:.whitespacesAndNewlines)
            switch page {
            case .login:try await continueSignIn(clerk.auth.signInWithPassword(identifier:email,password:password))
            case .signup:try await continueSignUp(clerk.auth.signUp(emailAddress:email,password:password,legalAccepted:accepted))
            case .forgot:let attempt=try await clerk.auth.signIn(email);signIn=try await attempt.sendResetPasswordEmailCode();page = .code;resendAt=Date().addingTimeInterval(30);focus = .code
            case .code:
                if let attempt=signUp{try await continueSignUp(attempt.verifyEmailCode(code))}
                else if let attempt=signIn{if let mfa{try await continueSignIn(attempt.verifyMfaCode(code,type:mfa))}else{try await continueSignIn(attempt.verifyCode(code))}}
                else{throw APIError(message:"Önce bir doğrulama kodu iste.",statusCode:422)}
            case .newPassword:guard let attempt=signIn else{return};try await continueSignIn(attempt.resetPassword(newPassword:password,signOutOfOtherSessions:true))
            }
        }catch{self.error=error.localizedDescription}
    }
    private func resend() async {
        guard !busy,Date()>=resendAt else{return};busy=true;error=nil;defer{busy=false}
        do{if let attempt=signUp{signUp=try await attempt.sendEmailCode()}else if let attempt=signIn{if mfa == .emailCode{signIn=try await attempt.sendMfaEmailCode()}else if mfa == .phoneCode{signIn=try await attempt.sendMfaPhoneCode()}else if mfa == .totp{throw APIError(message:"Güncel kodu doğrulayıcı uygulamandan al.",statusCode:422)}else if attempt.firstFactorVerification?.strategy == .resetPasswordEmailCode{signIn=try await attempt.sendResetPasswordEmailCode()}else{signIn=try await attempt.sendEmailCode()}}else{throw APIError(message:"Önce giriş ekranından kod iste.",statusCode:422)};resendAt=Date().addingTimeInterval(30)}catch{self.error=error.localizedDescription}
    }
}

struct ClerkDeletionView:View {
    @Environment(AppStore.self)private var store
    var body:some View{VStack(spacing:24){PipIllustration(size:100,pose:.thinking);Text("Son bir adım kaldı.").font(.largeTitle.weight(.semibold));Text("PeerUp kayıtların silindi. Clerk giriş hesabını silmek için bağlantıyı yeniden dene.").font(.body).foregroundStyle(.secondary).multilineTextAlignment(.center);Button(store.isBusy ? "Tamamlanıyor…":"Hesap silmeyi tamamla"){Task{_=await store.deleteAccount()}}.font(.headline).padding(18).frame(maxWidth:.infinity).foregroundStyle(.white).background(Theme.black,in:Capsule()).disabled(store.isBusy)}.padding(28)}
}

struct ClerkRecoveryView:View {
    @Environment(AppStore.self)private var store
    var body:some View {VStack(spacing:22){PipIllustration(size:110,pose:.surprised);Text("Bağlantıyı yenileyelim.").font(.largeTitle.weight(.bold)).multilineTextAlignment(.center);Text(store.authStartupError ?? "Giriş hizmetine ulaşılamıyor.").foregroundStyle(.secondary).multilineTextAlignment(.center);Button("Yeniden dene"){Task{await store.retryClerk()}}.font(.headline).padding(18).frame(maxWidth:.infinity).foregroundStyle(.white).background(Theme.black,in:Capsule()).disabled(store.isBusy)}.padding(28)}
}
