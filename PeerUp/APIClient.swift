import Foundation
import Security
import CryptoKit

struct APIError: LocalizedError {
    var message: String
    var statusCode:Int?=nil
    var errorDescription: String? { message }
}
struct EmptyResponse: Decodable { var ok: Bool }
struct ServerError: Decodable { var error: String }
struct AuthResponse: Decodable { var token: String; var data: AppData }
struct ReviewDecision: Encodable { var status: String; var reviewNote: String }
struct GoalRequest: Encodable { var target: Int }
struct TextRequest: Encodable { var text: String }
struct NotesRequest: Encodable { var notes: String }
struct ReflectionRequest: Encodable { var reflection: String; var feedback: String }
struct DoneRequest: Encodable { var done: Bool }
struct ReportRequest: Encodable { var peerID: String; var reason: String; var detail: String }
struct RegisterRequest: Encodable { var email: String; var password: String; var profile: StudentProfile; var acceptedTerms: Bool }
struct LoginRequest: Encodable { var email: String; var password: String }
struct PlanRequest: Encodable { var subject: String; var topic: String; var duration: Int; var goal: String }
struct BookingRequest: Encodable { var tutorID: String; var subject: String; var topic: String; var date: Date; var duration: Int; var format: String }

enum ReadCachePolicy {@TaskLocal static var forceFresh=false}

// Keep caches useful on older iPhones without competing with visible content.
enum AppResourceBudget {
    static var constrained:Bool {ProcessInfo.processInfo.physicalMemory<=3_221_225_472 || ProcessInfo.processInfo.isLowPowerModeEnabled}
    static var responseBytes:Int {constrained ? 1_000_000:3_000_000}
    static var mediaBytes:Int {constrained ? 2_000_000:4_000_000}
    static var imageBytes:Int {constrained ? 6_000_000:12_000_000}
}

actor APIResponseCache {
    private struct Entry {let bytes:Data;let expiry:Date;var used:Date}
    private struct Flight {let id:UUID;let epoch:Int;let task:Task<Data,Error>}
    private var entries:[String:Entry]=[:]
    private var flights:[String:Flight]=[:]
    private var epoch=0
    private var hits=0
    private var requests=0
    private let limit:Int
    private var byteCount=0
    init(limit:Int=AppResourceBudget.responseBytes){self.limit=max(0,limit)}
    func value(key:String,ttl:TimeInterval,fresh:Bool=false,load:@escaping @Sendable () async throws ->Data) async throws ->Data {
        if !fresh,var entry=entries[key],entry.expiry>Date(){entry.used=Date();entries[key]=entry;hits+=1;return entry.bytes}
        if let flight=flights[key]{let bytes=try await flight.task.value;guard epoch==flight.epoch else{throw CancellationError()};return bytes}
        let id=UUID(),version=epoch
        requests+=1
        let task=Task{try await load()}
        flights[key]=Flight(id:id,epoch:version,task:task)
        do {
            let bytes=try await task.value
            guard epoch==version else{throw CancellationError()}
            if flights[key]?.id==id{flights[key]=nil}
            if bytes.count<=limit{
                byteCount-=entries[key]?.bytes.count ?? 0
                entries[key]=Entry(bytes:bytes,expiry:Date().addingTimeInterval(ttl),used:Date())
                byteCount+=bytes.count
                while byteCount>limit || entries.count>100{
                    guard let oldest=entries.min(by:{$0.value.used<$1.value.used})?.key else{break}
                    byteCount-=entries.removeValue(forKey:oldest)?.bytes.count ?? 0
                }
            }
            return bytes
        }catch{if flights[key]?.id==id{flights[key]=nil};throw error}
    }
    func cached(key:String)->Data?{guard var entry=entries[key],entry.expiry.addingTimeInterval(300)>Date() else{return nil};entry.used=Date();entries[key]=entry;return entry.bytes}
    func trim(){entries=[:];byteCount=0}
    func clear(){epoch+=1;for flight in flights.values{flight.task.cancel()};flights=[:];trim()}
    func stats()->(bytes:Int,hits:Int,requests:Int){(byteCount,hits,requests)}
    static func ttl(_ path:String)->TimeInterval? {
        if path.hasPrefix("/conversations") || path.hasPrefix("/calls") || path.hasPrefix("/ai/") || path.contains("/export"){return nil}
        // SocialStore owns the bounded binary media cache; don't also retain base64 JSON.
        if path.hasPrefix("/media/"){return nil}
        if path=="/me"{return 10}
        if path.hasPrefix("/bookings/") && path.hasSuffix("/recap"){return 15}
        if path=="/tutors" || path=="/people" || path=="/leaderboard" || path=="/me/social" || path.hasPrefix("/profiles/") || path=="/learning" || path=="/learning/library" || path.hasPrefix("/learning/items/") || path=="/courses" || path.hasPrefix("/courses/"){return 30}
        return nil
    }
}

// A display-only startup preview. It deliberately cannot represent an authenticated
// account, grant access, or contain messages, notes, email, age or application data.
struct CachedLaunchPreview:Codable,Equatable,Sendable {
    var displayName:String
    var weeklyGoal:Int
    var completedSessions:Int
    var updatedAt:Date
    var completedPractices:Int?=nil
    var accuracy:Int?=nil
}
actor LaunchPreviewCache {
    private let root:URL
    init(directory:URL?=nil){root=directory ?? FileManager.default.urls(for:.cachesDirectory,in:.userDomainMask)[0].appendingPathComponent("PeerUpLaunch",isDirectory:true)}
    private func file(_ scope:String)->URL{let hash=SHA256.hash(data:Data(scope.utf8)).map{String(format:"%02x",$0)}.joined();return root.appendingPathComponent(hash+".json")}
    func read(scope:String,now:Date=Date())->CachedLaunchPreview? {
        let url=file(scope)
        guard let bytes=try? Data(contentsOf:url),bytes.count<=4096,let value=try? APIClient.decoder.decode(CachedLaunchPreview.self,from:bytes),now.timeIntervalSince(value.updatedAt)<86400,value.updatedAt.timeIntervalSince(now)<300,(1...10).contains(value.weeklyGoal),value.completedSessions>=0,value.displayName.count<=100 else{try? FileManager.default.removeItem(at:url);return nil}
        return value
    }
    func write(_ preview:CachedLaunchPreview,scope:String) {
        guard let bytes=try? APIClient.encoder.encode(preview),bytes.count<=4096 else{return}
        do {
            try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
            var url=root;var values=URLResourceValues();values.isExcludedFromBackup=true;try? url.setResourceValues(values)
            #if os(iOS)
            try bytes.write(to:file(scope),options:[.atomic,.completeFileProtectionUntilFirstUserAuthentication])
            #else
            try bytes.write(to:file(scope),options:.atomic)
            #endif
            let files=(try? FileManager.default.contentsOfDirectory(at:root,includingPropertiesForKeys:[.contentModificationDateKey])) ?? []
            for old in files.sorted(by:{((try? $0.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate) ?? .distantPast)>((try? $1.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate) ?? .distantPast)}).dropFirst(8){try? FileManager.default.removeItem(at:old)}
        }catch{/* A cache failure must never block account loading. */}
    }
    func removeAll(){try? FileManager.default.removeItem(at:root)}
}

struct APIClient {
    let baseURL: URL
    let session: URLSession
    let cache:APIResponseCache
    init(baseURL override: URL? = nil, session overrideSession:URLSession?=nil, cache:APIResponseCache=APIResponseCache()) {
        baseURL = override ?? BackendAddress.resolve(bundled:Bundle.main.object(forInfoDictionaryKey:"PeerUpAPIBaseURL") as? String ?? "http://localhost:8787",defaults:.standard,environment:ProcessInfo.processInfo.environment["PEERUP_API_URL"])
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 90
        config.httpMaximumConnectionsPerHost=6
        config.urlCache=nil
        session = overrideSession ?? URLSession(configuration:config,delegate:APIOriginGuard(origin:baseURL),delegateQueue:nil)
        self.cache=cache
    }
    static var encoder: JSONEncoder { let e=JSONEncoder();e.dateEncodingStrategy = .iso8601;return e }
    static var decoder: JSONDecoder { let d=JSONDecoder();d.dateDecodingStrategy = .iso8601;return d }
    func request<Response: Decodable>(_ method: String, _ path: String, body: Data? = nil, token: String? = nil, key: String? = nil, fresh:Bool=false) async throws -> Response {
        let bytes = try await raw(method, path, body: body, token: token, key: key, fresh:fresh)
        do { return try Self.decoder.decode(Response.self, from: bytes) }
        catch { throw APIError(message: "Bu içerik şu an açılamıyor. Biraz sonra yeniden dene.") }
    }
    func raw(_ method: String, _ path: String, body: Data? = nil, token: String? = nil, key: String? = nil, fresh:Bool=false) async throws -> Data {
        if method=="GET",let ttl=APIResponseCache.ttl(path){
            let scope=SHA256.hash(data:Data((baseURL.absoluteString+"|"+(token ?? "anonymous")).utf8)).map{String(format:"%02x",$0)}.joined()
            return try await cache.value(key:scope+path,ttl:ttl,fresh:fresh || ReadCachePolicy.forceFresh){try await network(method,path,body:body,token:token,key:key)}
        }
        if method != "GET"{await cache.clear()}
        let bytes=try await network(method,path,body:body,token:token,key:key)
        if method != "GET"{await cache.clear()}
        return bytes
    }
    func cached<Response:Decodable & Sendable>(_ path:String,token:String?) async ->Response? {
        guard APIResponseCache.ttl(path) != nil else{return nil}
        let scope=SHA256.hash(data:Data((baseURL.absoluteString+"|"+(token ?? "anonymous")).utf8)).map{String(format:"%02x",$0)}.joined()
        guard let bytes=await cache.cached(key:scope+path) else{return nil}
        return try? Self.decoder.decode(Response.self,from:bytes)
    }
    func clearCache() async {await cache.clear()}
    private func network(_ method:String,_ path:String,body:Data?,token:String?,key:String?) async throws ->Data {
        var request = URLRequest(url: baseURL.appendingPathComponent(path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))))
        request.httpMethod=method;request.httpBody=body
        if path.hasPrefix("/ai/") || path.hasPrefix("/written-quizzes/") || path.hasPrefix("/lessons/"){request.timeoutInterval=75}
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token { let credential = token.hasPrefix("clerk:") ? try await ClerkBridge.token():token;request.setValue("Bearer \(credential)", forHTTPHeaderField: "Authorization") }
        if let key { request.setValue(key, forHTTPHeaderField: "Idempotency-Key") }
        let bytes: Data; let response: URLResponse
        do { (bytes,response)=try await session.data(for: request) }
        catch { if error is CancellationError || (error as NSError).code==NSURLErrorCancelled{throw CancellationError()};throw APIError(message: "Bağlantı kurulamadı. İnternet bağlantını kontrol edip yeniden dene.") }
        guard let http=response as? HTTPURLResponse else { throw APIError(message: "Geçersiz sunucu yanıtı.") }
        guard (200..<300).contains(http.statusCode) else {
            let message=(try? Self.decoder.decode(ServerError.self,from:bytes))?.error ?? "İşlem tamamlanamadı. Tekrar dene."
            throw APIError(message: message,statusCode:http.statusCode)
        }
        return bytes
    }
}

final class APIOriginGuard:NSObject,URLSessionTaskDelegate,@unchecked Sendable {
    let origin:URL
    init(origin:URL){self.origin=origin}
    func allows(_ url:URL)->Bool {url.scheme==origin.scheme && url.host?.lowercased()==origin.host?.lowercased() && url.port==origin.port && url.user==nil && url.password==nil}
    func urlSession(_ session:URLSession,task:URLSessionTask,willPerformHTTPRedirection response:HTTPURLResponse,newRequest request:URLRequest,completionHandler:@escaping (URLRequest?)->Void){
        guard let url=request.url,allows(url) else{completionHandler(nil);return}
        completionHandler(request)
    }
}

enum BackendAddress {
    static func isLocal(_ url:URL)->Bool {
        guard let host=url.host?.lowercased() else{return false}
        if host=="localhost" || host=="::1" || host=="[::1]" || host.hasSuffix(".local"){return true}
        let octets=host.split(separator:".",omittingEmptySubsequences:false)
        guard octets.count==4 else{return false}
        let parts=octets.compactMap{Int($0)}
        return parts.count==4 && parts.allSatisfy{0...255 ~= $0} && (parts[0]==10 || parts[0]==127 || (parts[0]==192 && parts[1]==168) || (parts[0]==172 && 16...31 ~= parts[1]))
    }
    static func origin(_ value:String)->URL? {
        guard let url=URL(string:value.trimmingCharacters(in:.whitespacesAndNewlines)),url.host != nil,url.user==nil,url.password==nil,url.query==nil,url.fragment==nil,(url.path.isEmpty || url.path=="/"),url.scheme=="https" || (url.scheme=="http" && isLocal(url)) else{return nil}
        return URL(string:url.absoluteString.trimmingCharacters(in:CharacterSet(charactersIn:"/")))
    }
    static func resolve(bundled:String,defaults:UserDefaults,environment:String?=nil)->URL {
        // Retire the old address editor and ignore all previously saved hosts.
        // Authentication tokens must only go to the origin shipped with the app.
        defaults.removeObject(forKey:"peerup.backendURL")
        defaults.removeObject(forKey:"peerup.bundleBackendURL")
        #if DEBUG
        if let environment,let explicit=origin(environment){return explicit}
        if let shipped=origin(bundled){return shipped}
        #else
        if let shipped=origin(bundled),shipped.scheme=="https"{return shipped}
        #endif
        // Fail closed: invalid release configuration never falls back to a LAN host.
        return URL(string:"https://invalid.peerup.invalid")!
    }
}

enum TokenVault {
    private static let service = "com.peerup.student.authentication"
    private static let account = "session"
    static func read() -> String? {
        let query:[String:Any] = [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:service,kSecAttrAccount as String:account,kSecReturnData as String:true,kSecMatchLimit as String:kSecMatchLimitOne]
        var result:CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary,&result)==errSecSuccess,let bytes=result as? Data else { return nil }
        return String(data:bytes,encoding:.utf8)
    }
    static func save(_ token:String) throws {
        remove()
        let query:[String:Any] = [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:service,kSecAttrAccount as String:account,kSecValueData as String:Data(token.utf8),kSecAttrAccessible as String:kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        guard SecItemAdd(query as CFDictionary,nil)==errSecSuccess else { throw APIError(message:"Güvenli oturum bilgisi kaydedilemedi.") }
    }
    static func remove() { SecItemDelete([kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:service,kSecAttrAccount as String:account] as CFDictionary) }
}
