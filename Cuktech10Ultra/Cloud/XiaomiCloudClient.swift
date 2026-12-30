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
            return "Đăng nhập QR thành công nhưng không nhận được serviceToken cookie."
        case .qrTimedOut:
            return "Hết thời gian chờ quét mã QR. Hãy tạo mã mới và thử lại."
        case .decryptionFailed:
            return "Không thể giải mã phản hồi RC4 từ máy chủ Xiaomi MIoT."
        }
    }
}

/// One-time Xiaomi Cloud QR-code login client (defaults to Mainland China `cn` for domestic Cuktech 10 Ultra).
/// Does NOT store Xiaomi credentials or cookies to disk — only fetches the device's MAC and 12-byte BLE Token.
public final class XiaomiCloudClient {
    public static let userAgent = "Android-7.1.1-1.0.0-ONEPLUS A3010-136-7891234567890 APP/xiaomi.smarthome APPV/62830"

    public let region: XiaomiRegion
    private let session: URLSession

    private var userID: String = ""
    private var serviceToken: String = ""
    private var ssecurity: String = ""

    public init(region: XiaomiRegion = .cn) {
        self.region = region
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieAcceptPolicy = .always
        config.httpShouldSetCookies = true
        config.timeoutIntervalForRequest = 35
        config.httpAdditionalHeaders = ["User-Agent": Self.userAgent]
        self.session = URLSession(configuration: config)
    }

    deinit {
        session.invalidateAndCancel()
    }

    // MARK: - Step 1: Request QR Session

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
        req.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")

        let (data, response) = try await session.data(for: req)
        try validateHTTP(response)
        let json = try parseXiaomiJSON(data)

        guard (json["code"] as? Int) == 0,
              let loginURL = json["loginUrl"] as? String,
              let lpURL = json["lp"] as? String else {
            throw XiaomiCloudError.apiError("Không thể khởi tạo phiên đăng nhập QR: \(json)")
        }
        let qrURL = (json["qr"] as? String) ?? ""
        let timeout = TimeInterval((json["timeout"] as? Int) ?? 180)
        return XiaomiQRSession(
            loginURL: loginURL,
            qrImageURL: qrURL,
            longPollURL: lpURL,
            timeoutSeconds: min(timeout, 240)
        )
    }

    // MARK: - Step 2: Poll for Approval

    public func waitForQRConfirmation(longPollURL: String, timeout: TimeInterval = 180) async throws {
        guard let lpURL = URL(string: longPollURL) else { throw XiaomiCloudError.invalidURL }
        let deadline = Date().addingTimeInterval(timeout)

        while Date() < deadline {
            try Task.checkCancellation()
            var req = URLRequest(url: lpURL)
            req.timeoutInterval = 30
            req.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")

            let data: Data
            let response: URLResponse
            do {
                (data, response) = try await session.data(for: req)
            } catch let err as URLError where err.code == .timedOut {
                continue
            }
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                try await Task.sleep(nanoseconds: 500_000_000)
                continue
            }

            let json = try parseXiaomiJSON(data)
            if (json["code"] as? Int) == 0, let location = json["location"] as? String, !location.isEmpty {
                if let uid = json["userId"] {
                    self.userID = "\(uid)"
                }
                self.ssecurity = (json["ssecurity"] as? String) ?? ""

                guard let locURL = URL(string: location) else { throw XiaomiCloudError.invalidURL }
                var locReq = URLRequest(url: locURL)
                locReq.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
                let (_, locResp) = try await session.data(for: locReq)
                try validateHTTP(locResp)

                if let token = extractServiceToken(from: locResp) {
                    self.serviceToken = token
                    return
                }
                throw XiaomiCloudError.missingServiceToken
            }
        }
        throw XiaomiCloudError.qrTimedOut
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
               let bkResult = bkRes["result"] as? [String: Any],
               let bk = bkResult["beaconkey"] as? String {
                beaconKey = bk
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
            params: ["data": jsonString]
        )

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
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

        let formBody = encParams
            .sorted(by: { $0.key < $1.key })
            .map { "\(Self.formPercentEncode($0.key))=\(Self.formPercentEncode($0.value))" }
            .joined(separator: "&")
        req.httpBody = Data(formBody.utf8)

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

    // MARK: - Crypto & Parsing Helpers (internal for unit testing)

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
        enc["ssecurity"] = ""
        enc["_nonce"] = nonce
        return enc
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
