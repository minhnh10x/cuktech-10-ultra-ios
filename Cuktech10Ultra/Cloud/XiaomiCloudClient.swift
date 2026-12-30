import CryptoKit
import Foundation
import Security

public enum XiaomiRegion: String, CaseIterable, Identifiable, Sendable {
    case cn
    case sg
    case de
    case us
    case ru
    case i2

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .cn: return "Trung Quốc đại lục (CN - Nội địa)"
        case .sg: return "Singapore (SG)"
        case .de: return "Châu Âu (DE)"
        case .us: return "Mỹ (US)"
        case .ru: return "Nga (RU)"
        case .i2: return "Ấn Độ (I2)"
        }
    }

    public var apiBaseURL: String {
        switch self {
        case .cn: return "https://api.io.mi.com/app"
        case .sg: return "https://sg.api.io.mi.com/app"
        case .de: return "https://de.api.io.mi.com/app"
        case .us: return "https://us.api.io.mi.com/app"
        case .ru: return "https://ru.api.io.mi.com/app"
        case .i2: return "https://i2.api.io.mi.com/app"
        }
    }
}

public struct XiaomiQRSession: Sendable {
    public let loginURL: String
    public let qrImageURL: String
    public let qrImageData: Data?
    public let longPollURL: String
    public let timeoutSeconds: TimeInterval
}

public struct CloudDeviceInfo: Identifiable, Equatable, Sendable {
    public var id: String { did }
    public let did: String
    public let name: String
    public let model: String
    public let mac: String
    public let token: String
    public let beaconKey: String

    /// StandardAuth handshake requires the 12-byte (24-hex) device `token`, NOT the 16-byte `beaconkey`.
    public var bestBLEToken: String {
        token.isEmpty ? beaconKey : token
    }

    public var isCuktech10Ultra: Bool {
        CuktechConstants.targetModels.contains(model.lowercased()) || model.lowercased().contains("ad1204")
    }
}

public enum XiaomiCloudError: Error, LocalizedError {
    case invalidURL
    case httpError(Int)
    case apiError(String)
    case missingServiceToken
    case qrTimedOut
    case qrExpired
    case requires2FA(String)
    case requiresCaptcha
    case decryptionFailed

    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "URL Xiaomi Cloud không hợp lệ."
        case .httpError(let code):
            return "Lỗi HTTP từ máy chủ Xiaomi (\(code))."
        case .apiError(let msg):
            return "Lỗi Xiaomi Cloud: \(msg)"
        case .missingServiceToken:
            return "Đăng nhập thành công nhưng không nhận được serviceToken cookie."
        case .qrTimedOut:
            return "Hết thời gian chờ xác nhận QR. Hãy tạo mã mới và thử lại."
        case .qrExpired:
            return "Mã QR đã hết hạn. Hãy bấm 'Tạo mã QR mới' và mở xác nhận ngay trong app."
        case .requires2FA:
            return "Tài khoản Xiaomi yêu cầu xác minh 2 bước (2FA). Hãy chuyển sang tab 'Đăng nhập QR / Trong App' và bấm 'Mở xác nhận ngay trong app' để hoàn tất xác minh."
        case .requiresCaptcha:
            return "Xiaomi yêu cầu xác minh Captcha cho đăng nhập mật khẩu. Hãy dùng tab 'Đăng nhập QR / Trong App' để đăng nhập trực tiếp qua trình duyệt tích hợp."
        case .decryptionFailed:
            return "Không thể giải mã phản hồi RC4 từ máy chủ Xiaomi MIoT."
        }
    }
}

/// One-time Xiaomi Cloud client (defaults to Mainland China `cn` for domestic Cuktech 10 Ultra).
/// Supports both In-App QR Long-Polling and Direct Username/Password login.
/// Never persists Xiaomi credentials or cookies to disk — only fetches MAC and 12-byte BLE Token.
public final class XiaomiCloudClient {
    public static let appUserAgent = "Android-7.1.1-1.0.0-ONEPLUS A3010-136-7891234567890 APP/xiaomi.smarthome APPV/62830"
    public static let browserUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"

    public let region: XiaomiRegion
    private let deviceID: String
    private let session: URLSession

    private var userID: String = ""
    private var serviceToken: String = ""
    private var ssecurity: String = ""

    public init(region: XiaomiRegion = .cn) {
        self.region = region
        self.deviceID = Self.randomDeviceID()
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieAcceptPolicy = .always
        config.httpShouldSetCookies = true
        config.timeoutIntervalForRequest = 35
        config.timeoutIntervalForResource = 300
        self.session = URLSession(configuration: config)
    }

    deinit {
        session.invalidateAndCancel()
    }

    // MARK: - Mode 1: QR Code Login (with foreground long-polling)

    public func requestQRSession() async throws -> XiaomiQRSession {
        var comps = URLComponents(string: "https://account.xiaomi.com/longPolling/loginUrl")!
        comps.queryItems = [
            URLQueryItem(name: "_qrsize", value: "240"),
            URLQueryItem(name: "qs", value: "%3Fsid%3Dxiaomiio%26_json%3Dtrue"),
            URLQueryItem(name: "callback", value: "https://sts.api.io.mi.com/sts"),
            URLQueryItem(name: "_hasLogo", value: "false"),
            URLQueryItem(name: "sid", value: "xiaomiio"),
            URLQueryItem(name: "serviceParam", value: ""),
            URLQueryItem(name: "_locale", value: "zh_CN"),
            URLQueryItem(name: "_dc", value: String(Int(Date().timeIntervalSince1970 * 1000))),
        ]
        guard let url = comps.url else { throw XiaomiCloudError.invalidURL }

        var req = URLRequest(url: url)
        req.setValue(Self.browserUserAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("deviceId=\(deviceID); sdkVersion=3.8.6", forHTTPHeaderField: "Cookie")

        let (data, response) = try await session.data(for: req)
        try validateHTTP(response)
        let json = try parseXiaomiJSON(data)

        guard (json["code"] as? Int) == 0,
              let loginURL = json["loginUrl"] as? String,
              let lpURL = json["lp"] as? String else {
            throw XiaomiCloudError.apiError("Không thể khởi tạo phiên QR: \(json["desc"] ?? json)")
        }
        let qrURL = (json["qr"] as? String) ?? ""
        let timeout = TimeInterval((json["timeout"] as? Int) ?? 300)

        // Fetch the QR image URL (mirrors Xiaomi-cloud-tokens-extractor step 2 so ticket is activated on Xiaomi CDN)
        var qrImageData: Data? = nil
        if let qURL = URL(string: qrURL) {
            var qReq = URLRequest(url: qURL)
            qReq.timeoutInterval = 10
            qReq.setValue(Self.browserUserAgent, forHTTPHeaderField: "User-Agent")
            qReq.setValue("deviceId=\(deviceID); sdkVersion=3.8.6", forHTTPHeaderField: "Cookie")
            if let (imgBytes, imgResp) = try? await session.data(for: qReq),
               let http = imgResp as? HTTPURLResponse, (200...299).contains(http.statusCode), !imgBytes.isEmpty {
                qrImageData = imgBytes
            }
        }

        return XiaomiQRSession(
            loginURL: loginURL,
            qrImageURL: qrURL,
            qrImageData: qrImageData,
            longPollURL: lpURL,
            timeoutSeconds: min(max(timeout, 120), 300)
        )
    }

    public func waitForQRConfirmation(longPollURL: String, timeout: TimeInterval = 240) async throws {
        guard let lpURL = URL(string: longPollURL) else { throw XiaomiCloudError.invalidURL }
        let deadline = Date().addingTimeInterval(timeout)

        while Date() < deadline {
            try Task.checkCancellation()
            var req = URLRequest(url: lpURL)
            req.timeoutInterval = 25
            req.cachePolicy = .reloadIgnoringLocalCacheData
            req.setValue(Self.browserUserAgent, forHTTPHeaderField: "User-Agent")
            req.setValue("deviceId=\(deviceID); sdkVersion=3.8.6", forHTTPHeaderField: "Cookie")

            let data: Data
            let response: URLResponse
            do {
                (data, response) = try await session.data(for: req)
            } catch let err as URLError {
                // Retry on long-poll read timeout or transient iOS connection hiccup
                switch err.code {
                case .timedOut, .networkConnectionLost, .notConnectedToInternet, .cannotConnectToHost, .cannotFindHost:
                    try await Task.sleep(nanoseconds: 400_000_000)
                    continue
                case .cancelled:
                    throw CancellationError()
                default:
                    throw err
                }
            }

            guard let http = response as? HTTPURLResponse else {
                try await Task.sleep(nanoseconds: 500_000_000)
                continue
            }
            if http.statusCode != 200 || data.isEmpty {
                try await Task.sleep(nanoseconds: 500_000_000)
                continue
            }

            guard let json = try? parseXiaomiJSON(data) else {
                try await Task.sleep(nanoseconds: 400_000_000)
                continue
            }

            if let notif = json["notificationUrl"] as? String, !notif.isEmpty {
                throw XiaomiCloudError.requires2FA(notif)
            }

            let code = (json["code"] as? Int) ?? -1
            if code == 0, let location = json["location"] as? String, !location.isEmpty {
                if let uid = json["userId"] {
                    self.userID = "\(uid)"
                }
                self.ssecurity = (json["ssecurity"] as? String) ?? ""
                let passToken = (json["passToken"] as? String) ?? ""
                try await completeStsRedirect(location: location, passToken: passToken)
                return
            }

            // Xiaomi lp returns code != 0 (e.g. timeout/expired)
            let desc = ((json["desc"] as? String) ?? "").lowercased()
            if desc.contains("expired") || desc.contains("过期") {
                throw XiaomiCloudError.qrExpired
            }
            if desc.contains("timeout") {
                // Server-side poll window elapsed; reconnect immediately while ticket is still valid
                continue
            }
            try await Task.sleep(nanoseconds: 400_000_000)
        }
        throw XiaomiCloudError.qrTimedOut
    }

    // MARK: - Mode 2: Direct Username / Password Login

    public func loginWithPassword(username: String, password: String) async throws {
        let trimmedUser = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedUser.isEmpty, !password.isEmpty else {
            throw XiaomiCloudError.apiError("Vui lòng nhập đầy đủ tài khoản và mật khẩu Xiaomi.")
        }

        let baseCookie = "deviceId=\(deviceID); sdkVersion=accountsdk-18.8.15; userId=\(trimmedUser)"

        // Step 1: serviceLogin to obtain _sign, qs, callback
        guard let step1URL = URL(string: "https://account.xiaomi.com/pass/serviceLogin?sid=xiaomiio&_json=true&_locale=zh_CN") else {
            throw XiaomiCloudError.invalidURL
        }
        var req1 = URLRequest(url: step1URL)
        req1.setValue(Self.appUserAgent, forHTTPHeaderField: "User-Agent")
        req1.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req1.setValue(baseCookie, forHTTPHeaderField: "Cookie")

        let (data1, resp1) = try await session.data(for: req1)
        try validateHTTP(resp1)
        let json1 = try parseXiaomiJSON(data1)

        if let ssec = json1["ssecurity"] as? String, !ssec.isEmpty,
           let loc = json1["location"] as? String, !loc.isEmpty {
            if let uid = json1["userId"] { self.userID = "\(uid)" }
            self.ssecurity = ssec
            try await completeStsRedirect(location: loc, passToken: (json1["passToken"] as? String) ?? "")
            return
        }

        let sign = (json1["_sign"] as? String) ?? ""
        let qs = (json1["qs"] as? String) ?? "%3Fsid%3Dxiaomiio%26_json%3Dtrue"
        let callback = (json1["callback"] as? String) ?? "https://sts.api.io.mi.com/sts"

        // Step 2: serviceLoginAuth2 with uppercase MD5 password hash
        guard let step2URL = URL(string: "https://account.xiaomi.com/pass/serviceLoginAuth2") else {
            throw XiaomiCloudError.invalidURL
        }
        let md5Hash = Self.md5Uppercase(password)
        let fields: [String: String] = [
            "sid": "xiaomiio",
            "hash": md5Hash,
            "callback": callback,
            "qs": qs,
            "user": trimmedUser,
            "_sign": sign,
            "_json": "true",
            "cc": "",
            "_locale": "zh_CN",
        ]
        var req2 = URLRequest(url: step2URL)
        req2.httpMethod = "POST"
        req2.setValue(Self.appUserAgent, forHTTPHeaderField: "User-Agent")
        req2.setValue("application/x-www-form-urlencoded; charset=utf-8", forHTTPHeaderField: "Content-Type")
        req2.setValue(baseCookie, forHTTPHeaderField: "Cookie")
        req2.httpBody = Data(Self.encodeForm(fields).utf8)

        let (data2, resp2) = try await session.data(for: req2)
        try validateHTTP(resp2)
        let json2 = try parseXiaomiJSON(data2)

        if let captcha = json2["captchaUrl"] as? String, !captcha.isEmpty {
            throw XiaomiCloudError.requiresCaptcha
        }
        if let notif = json2["notificationUrl"] as? String, !notif.isEmpty {
            let fullNotif = notif.hasPrefix("http") ? notif : "https://account.xiaomi.com\(notif)"
            throw XiaomiCloudError.requires2FA(fullNotif)
        }

        guard let ssec = json2["ssecurity"] as? String, ssec.count > 4,
              let location = json2["location"] as? String, !location.isEmpty else {
            let desc = (json2["description"] as? String) ?? (json2["desc"] as? String) ?? "Sai tài khoản hoặc mật khẩu"
            throw XiaomiCloudError.apiError(desc)
        }

        if let uid = json2["userId"] {
            self.userID = "\(uid)"
        }
        self.ssecurity = ssec
        let passToken = (json2["passToken"] as? String) ?? ""
        try await completeStsRedirect(location: location, passToken: passToken)
    }

    private func completeStsRedirect(location: String, passToken: String) async throws {
        guard let locURL = URL(string: location) else { throw XiaomiCloudError.invalidURL }
        var locReq = URLRequest(url: locURL)
        locReq.setValue(Self.appUserAgent, forHTTPHeaderField: "User-Agent")
        var cookieParts = ["deviceId=\(deviceID)"]
        if !userID.isEmpty { cookieParts.append("userId=\(userID)") }
        if !passToken.isEmpty { cookieParts.append("passToken=\(passToken)") }
        locReq.setValue(cookieParts.joined(separator: "; "), forHTTPHeaderField: "Cookie")

        let (_, locResp) = try await session.data(for: locReq)
        try validateHTTP(locResp)

        if let token = extractServiceToken(from: locResp) {
            self.serviceToken = token
            return
        }
        throw XiaomiCloudError.missingServiceToken
    }

    // MARK: - Step 3: List Devices & Fetch Tokens

    public func listDevices(onlyCuktech: Bool = true) async throws -> [CloudDeviceInfo] {
        let res = try await miotPost(
            path: "/home/device_list",
            payload: ["getVirtualModel": false, "getHuamiDevices": 0]
        )
        let resultDict = res["result"] as? [String: Any]
        let rawList = resultDict?["list"] as? [[String: Any]] ?? []

        var devices: [CloudDeviceInfo] = []
        for item in rawList {
            let model = (item["model"] as? String) ?? ""
            let lowerModel = model.lowercased()
            if onlyCuktech && !CuktechConstants.targetModels.contains(lowerModel) && !lowerModel.contains("njcuk") && !lowerModel.contains("cuktech") {
                continue
            }
            let did = "\(item["did"] ?? "")"
            let name = (item["name"] as? String) ?? model
            let mac = ((item["mac"] as? String) ?? "").uppercased()
            let token = (item["token"] as? String) ?? ""
            var beaconKey = ""
            if let bkRes = try? await miotPost(path: "/v2/device/blt_get_beaconkey", payload: ["did": did, "pdid": 1]),
               let bkResult = bkRes["result"] as? [String: Any] {
                beaconKey = (bkResult["beaconkey"] as? String) ?? (bkResult["key"] as? String) ?? ""
            }
            devices.append(
                CloudDeviceInfo(
                    did: did,
                    name: name,
                    model: model,
                    mac: mac,
                    token: token,
                    beaconKey: beaconKey
                )
            )
        }
        return devices
    }

    // MARK: - MIoT RC4-1024-Drop Signed API

    private func miotPost(path: String, payload: [String: Any]) async throws -> [String: Any] {
        let fullURLString = region.apiBaseURL + path
        guard let url = URL(string: fullURLString) else { throw XiaomiCloudError.invalidURL }

        let jsonData = try JSONSerialization.data(withJSONObject: payload, options: [])
        let jsonString = String(decoding: jsonData, as: UTF8.self)

        let nonce = Self.generateNonce()
        let signedNonce = try Self.computeSignedNonce(ssecurity: ssecurity, nonce: nonce)
        let encParams = try Self.generateEncryptedParams(
            uri: fullURLString,
            method: "POST",
            signedNonce: signedNonce,
            nonce: nonce,
            ssecurity: ssecurity,
            params: ["data": jsonString]
        )

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue(Self.appUserAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("PROTOCAL-HTTP2", forHTTPHeaderField: "x-xiaomi-protocal-flag-cli")
        req.setValue("ENCRYPT-RC4", forHTTPHeaderField: "MIOT-ENCRYPT-ALGORITHM")
        req.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
        req.setValue("application/x-www-form-urlencoded; charset=utf-8", forHTTPHeaderField: "Content-Type")

        let cookieHeader = [
            "userId=\(userID)",
            "yetAnotherServiceToken=\(serviceToken)",
            "serviceToken=\(serviceToken)",
            "locale=zh_CN",
            "timezone=GMT+08:00",
            "is_daylight=0",
            "dst_offset=0",
            "channel=MI_APP_STORE",
        ].joined(separator: "; ")
        req.setValue(cookieHeader, forHTTPHeaderField: "Cookie")

        req.httpBody = Data(Self.encodeForm(encParams).utf8)

        let (respData, response) = try await session.data(for: req)
        try validateHTTP(response)

        let respText = String(decoding: respData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let keyData = Data(base64Encoded: signedNonce),
              let cipherData = Data(base64Encoded: respText) else {
            throw XiaomiCloudError.decryptionFailed
        }
        let plainData = Self.rc4Crypt(key: keyData, data: cipherData)
        guard let obj = try JSONSerialization.jsonObject(with: plainData) as? [String: Any] else {
            throw XiaomiCloudError.decryptionFailed
        }
        return obj
    }

    // MARK: - Crypto & Parsing Helpers

    static func randomDeviceID() -> String {
        let chars = Array("abcdefghijklmnopqrstuvwxyz0123456789")
        return String((0..<16).map { _ in chars[Int.random(in: 0..<chars.count)] })
    }

    static func md5Uppercase(_ input: String) -> String {
        let digest = Insecure.MD5.hash(data: Data(input.utf8))
        return digest.map { String(format: "%02X", $0) }.joined()
    }

    static func generateNonce() -> String {
        var rnd = [UInt8](repeating: 0, count: 8)
        _ = SecRandomCopyBytes(kSecRandomDefault, rnd.count, &rnd)
        let mins = UInt32(Int64(Date().timeIntervalSince1970 * 1000) / 60000)
        var minsBE = mins.bigEndian
        var raw = Data(rnd)
        withUnsafeBytes(of: &minsBE) { raw.append(contentsOf: $0) }
        return raw.base64EncodedString()
    }

    static func computeSignedNonce(ssecurity: String, nonce: String) throws -> String {
        guard let ssecData = Data(base64Encoded: ssecurity),
              let nonceData = Data(base64Encoded: nonce) else {
            throw XiaomiCloudError.decryptionFailed
        }
        var input = Data(capacity: ssecData.count + nonceData.count)
        input.append(ssecData)
        input.append(nonceData)
        let digest = SHA256.hash(data: input)
        return Data(digest).base64EncodedString()
    }

    /// MiOT RC4 cipher with 1024-byte initial keystream drop.
    static func rc4Crypt(key: Data, data: Data) -> Data {
        guard !key.isEmpty else { return data }
        var s = Array(0..<256).map { UInt8($0) }
        let keyBytes = [UInt8](key)
        var j = 0
        for i in 0..<256 {
            j = (j + Int(s[i]) + Int(keyBytes[i % keyBytes.count])) & 0xFF
            s.swapAt(i, j)
        }

        var i = 0
        j = 0
        for _ in 0..<1024 {
            i = (i + 1) & 0xFF
            j = (j + Int(s[i])) & 0xFF
            s.swapAt(i, j)
        }

        var out = Data(count: data.count)
        for idx in 0..<data.count {
            i = (i + 1) & 0xFF
            j = (j + Int(s[i])) & 0xFF
            s.swapAt(i, j)
            let k = s[(Int(s[i]) + Int(s[j])) & 0xFF]
            out[idx] = data[data.startIndex + idx] ^ k
        }
        return out
    }

    static func generateEncSignature(uri: String, method: String, signedNonce: String, params: [String: String]) -> String {
        let pathPart: String
        if let range = uri.range(of: "/app") {
            pathPart = String(uri[range.upperBound...])
        } else {
            pathPart = uri
        }
        var parts = [method.uppercased(), pathPart]
        for key in params.keys.sorted() {
            parts.append("\(key)=\(params[key] ?? "")")
        }
        parts.append(signedNonce)
        let raw = Data(parts.joined(separator: "&").utf8)
        let digest = Insecure.SHA1.hash(data: raw)
        return Data(digest).base64EncodedString()
    }

    static func generateEncryptedParams(
        uri: String,
        method: String,
        signedNonce: String,
        nonce: String,
        ssecurity: String = "",
        params: [String: String]
    ) throws -> [String: String] {
        guard let key = Data(base64Encoded: signedNonce) else {
            throw XiaomiCloudError.decryptionFailed
        }
        var working = params
        working["rc4_hash__"] = generateEncSignature(uri: uri, method: method, signedNonce: signedNonce, params: working)

        var enc: [String: String] = [:]
        for (k, v) in working {
            let cipher = rc4Crypt(key: key, data: Data(v.utf8))
            enc[k] = cipher.base64EncodedString()
        }
        enc["signature"] = generateEncSignature(uri: uri, method: method, signedNonce: signedNonce, params: enc)
        enc["ssecurity"] = ssecurity
        enc["_nonce"] = nonce
        return enc
    }

    private static func encodeForm(_ params: [String: String]) -> String {
        params
            .sorted(by: { $0.key < $1.key })
            .map { "\(formPercentEncode($0.key))=\(formPercentEncode($0.value))" }
            .joined(separator: "&")
    }

    private static func formPercentEncode(_ string: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._*")
        return string.addingPercentEncoding(withAllowedCharacters: allowed) ?? string
    }

    private func validateHTTP(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else {
            throw XiaomiCloudError.httpError(0)
        }
        guard (200...299).contains(http.statusCode) else {
            throw XiaomiCloudError.httpError(http.statusCode)
        }
    }

    private func parseXiaomiJSON(_ data: Data) throws -> [String: Any] {
        var text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("&&&START&&&") {
            text = String(text.dropFirst("&&&START&&&".count))
        }
        guard let cleaned = text.data(using: .utf8),
              let obj = try JSONSerialization.jsonObject(with: cleaned) as? [String: Any] else {
            throw XiaomiCloudError.apiError("Phản hồi JSON không hợp lệ")
        }
        return obj
    }

    private func extractServiceToken(from response: URLResponse) -> String? {
        if let cookies = session.configuration.httpCookieStorage?.cookies {
            if let hit = cookies.first(where: { $0.name == "serviceToken" && !$0.value.isEmpty }) {
                return hit.value
            }
        }
        if let http = response as? HTTPURLResponse,
           let url = http.url,
           let headers = http.allHeaderFields as? [String: String] {
            let parsed = HTTPCookie.cookies(withResponseHeaderFields: headers, for: url)
            if let hit = parsed.first(where: { $0.name == "serviceToken" && !$0.value.isEmpty }) {
                return hit.value
            }
        }
        return nil
    }
}
