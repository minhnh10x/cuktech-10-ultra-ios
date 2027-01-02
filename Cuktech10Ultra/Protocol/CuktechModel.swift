import Foundation

// MARK: - Hardware Identifiers & GATT UUIDs

public enum CuktechConstants {
    /// Domestic CN model (`njcuk.fitting.ad1204`) and compatible variant (`njcuk.fitting.1204e`).
    public static let targetModels: Set<String> = ["njcuk.fitting.ad1204", "njcuk.fitting.1204e"]
    /// MiBeacon Product ID for CUKTECH 10 Ultra (`0x660E`).
    public static let targetPDID: UInt16 = 26126

    public static let serviceFE95 = "0000FE95-0000-1000-8000-00805F9B34FB"
    public static let charFirmware = "00000004-0000-1000-8000-00805F9B34FB"
    public static let charAuthCtrl = "00000010-0000-1000-8000-00805F9B34FB"
    public static let charAuthData = "00000019-0000-1000-8000-00805F9B34FB"
    public static let charSpecCmd = "0000001A-0000-1000-8000-00805F9B34FB"
    public static let charSpecNotify = "0000001B-0000-1000-8000-00805F9B34FB"

    // Standard Auth control bytes on 0010
    public static let authCmdGetInfo = Data([0xA2, 0x00, 0x00, 0x00])
    public static let authCmdRegStart = Data([0x15, 0x00, 0x00, 0x00])
    public static let authCmdRegVerify = Data([0x13, 0x00, 0x00, 0x00])
    public static let authRspRegOKPrefix: UInt8 = 0x11
    public static let authRspRegFailPrefix: UInt8 = 0x12
    public static let authRspRegConfirmPrefix: UInt8 = 0x14
    public static let authCmdLoginStart = Data([0x24, 0x00, 0x00, 0x00])
    public static let authRspLoginOKPrefix: UInt8 = 0x21
    public static let authRspLoginFailPrefix: UInt8 = 0x23

    // Parcel types
    public static let parcelTypeSpec: UInt8 = 0x00
    public static let parcelTypeRegInfo: UInt8 = 0x00
    public static let parcelTypeRegDID: UInt8 = 0x00
    public static let parcelTypeRegPubKey: UInt8 = 0x03
    public static let parcelTypeAppConfirm: UInt8 = 0x0A
    public static let parcelTypeAppRand: UInt8 = 0x0B
    public static let parcelTypeDevConfirm: UInt8 = 0x0C
    public static let parcelTypeDevRand: UInt8 = 0x0D

    // MIoT Service IDs
    public static let siidDeviceInfo: UInt8 = 1
    public static let siidCharger: UInt8 = 2

    // Service 1 PIIDs
    public static let piidManufacturer: UInt16 = 1
    public static let piidModel: UInt16 = 2
    public static let piidSerialNumber: UInt16 = 3
    public static let piidFirmwareRevision: UInt16 = 4

    // Service 2 PIIDs
    public static let piidPortInfoC1: UInt16 = 1
    public static let piidPortInfoC2: UInt16 = 2
    public static let piidPortInfoC3: UInt16 = 3
    public static let piidPortInfoA: UInt16 = 4
    public static let piidSceneMode: UInt16 = 5
    public static let piidScreenSaveTime: UInt16 = 6
    public static let piidProtocolCtrl: UInt16 = 7
    public static let piidDelayDownSetting: UInt16 = 8
    public static let piidDelayTimeC1: UInt16 = 9
    public static let piidDelayTimeC2: UInt16 = 10
    public static let piidDelayTimeC3: UInt16 = 11
    public static let piidDelayTimeA: UInt16 = 12
    public static let piidScreenLanguage: UInt16 = 13
    public static let piidEnter: UInt16 = 14
    public static let piidUsbAAlwaysOn: UInt16 = 15
    public static let piidPortCtrl: UInt16 = 16
    public static let piidC1C2Protocol: UInt16 = 17
    public static let piidC3AProtocol: UInt16 = 18
    public static let piidScreenOffWhileIdle: UInt16 = 19
    public static let piidScreenDirectionLock: UInt16 = 20
    public static let piidProtocolCtlExtend: UInt16 = 21

    // Service 2 Action IDs
    public static let aiidResetSetting: UInt8 = 1
}

// MARK: - Enums

public enum ChargerPort: String, CaseIterable, Identifiable, Sendable {
    case c1
    case c2
    case c3
    case a

    public var id: String { rawValue }

    public var displayName: String {
        displayName(in: .vietnamese)
    }

    public func displayName(in language: AppLanguage) -> String {
        switch self {
        case .c1: return language.text("Cổng C1", en: "Port C1")
        case .c2: return language.text("Cổng C2", en: "Port C2")
        case .c3: return language.text("Cổng C3", en: "Port C3")
        case .a: return language.text("Cổng USB-A", en: "USB-A Port")
        }
    }

    /// Compact label for dense 2-column port cards and chart legends.
    public var shortName: String {
        switch self {
        case .c1: return "C1"
        case .c2: return "C2"
        case .c3: return "C3"
        case .a: return "USB-A"
        }
    }

    public var maxRatedPowerW: Double {
        switch self {
        case .c1, .c2: return 120.0
        case .c3: return 44.0
        case .a: return 33.0
        }
    }

    public var bitIndex: Int {
        switch self {
        case .c1: return 0
        case .c2: return 1
        case .c3: return 2
        case .a: return 3
        }
    }

    public var infoPIID: UInt16 {
        switch self {
        case .c1: return CuktechConstants.piidPortInfoC1
        case .c2: return CuktechConstants.piidPortInfoC2
        case .c3: return CuktechConstants.piidPortInfoC3
        case .a: return CuktechConstants.piidPortInfoA
        }
    }

    public var delayPIID: UInt16 {
        switch self {
        case .c1: return CuktechConstants.piidDelayTimeC1
        case .c2: return CuktechConstants.piidDelayTimeC2
        case .c3: return CuktechConstants.piidDelayTimeC3
        case .a: return CuktechConstants.piidDelayTimeA
        }
    }
}

public struct ScenePortSlot: Equatable, Hashable, Sendable {
    public let portLabel: String
    public let wattage: String?
    public let deviceIcon: String
    public let port: ChargerPort

    public init(portLabel: String, wattage: String? = nil, deviceIcon: String, port: ChargerPort) {
        self.portLabel = portLabel
        self.wattage = wattage
        self.deviceIcon = deviceIcon
        self.port = port
    }
}

public enum SceneMode: UInt8, CaseIterable, Identifiable, Sendable {
    case aiSmart = 1
    case digitalEco = 2
    case turboSingle = 3
    case balanced = 4

    public var id: UInt8 { rawValue }

    public var title: String {
        title(in: .vietnamese)
    }

    public func title(in language: AppLanguage) -> String {
        switch self {
        case .aiSmart: return language.text("Chế độ AI", en: "AI Mode")
        case .digitalEco: return language.text("Đa thiết bị (Hybrid)", en: "Hybrid Mode")
        case .turboSingle: return language.text("Ưu tiên 1 Laptop", en: "Single Laptop")
        case .balanced: return language.text("Sạc 2 Laptop cân bằng", en: "Dual Laptops")
        }
    }

    public var subtitle: String {
        subtitle(in: .vietnamese)
    }

    public func subtitle(in language: AppLanguage) -> String {
        switch self {
        case .aiSmart:
            return language.text(
                "Tự động nhận diện thiết bị và điều chỉnh công suất đầu ra tối ưu theo thời gian thực.",
                en: "Automatically detects connected devices and dynamically optimizes output power."
            )
        case .digitalEco:
            return language.text(
                "Sạc nhanh đồng bộ cả bộ thiết bị làm việc hằng ngày.",
                en: "Coordinated fast charging for your full daily device suite."
            )
        case .turboSingle:
            return language.text(
                "Dồn công suất cao nhất cho 1 laptop, tự động chia nguồn cho cổng phụ.",
                en: "Prioritizes peak power for one laptop while co-charging other devices."
            )
        case .balanced:
            return language.text(
                "Chia đều công suất cho 2 laptop, đảm bảo hiệu suất và tuổi thọ pin.",
                en: "Balanced power split for dual laptops, protecting speed and battery life."
            )
        }
    }

    /// Visual port allocation rows matching Mi Home's Scenarios diagrams.
    public var allocationRows: [[ScenePortSlot]] {
        switch self {
        case .aiSmart:
            return []
        case .digitalEco:
            return [
                [
                    ScenePortSlot(portLabel: "C1", wattage: "70W", deviceIcon: "laptopcomputer", port: .c1),
                    ScenePortSlot(portLabel: "C2", deviceIcon: "iphone", port: .c2),
                ],
                [
                    ScenePortSlot(portLabel: "C1", wattage: "70W", deviceIcon: "laptopcomputer", port: .c1),
                    ScenePortSlot(portLabel: "C2", deviceIcon: "ipad", port: .c2),
                    ScenePortSlot(portLabel: "C3", deviceIcon: "iphone", port: .c3),
                ],
                [
                    ScenePortSlot(portLabel: "C1", wattage: "70W", deviceIcon: "laptopcomputer", port: .c1),
                    ScenePortSlot(portLabel: "C2", deviceIcon: "iphone", port: .c2),
                    ScenePortSlot(portLabel: "C3", deviceIcon: "applewatch", port: .c3),
                    ScenePortSlot(portLabel: "A", deviceIcon: "headphones", port: .a),
                ],
            ]
        case .turboSingle:
            return [
                [
                    ScenePortSlot(portLabel: "C1", wattage: "100W", deviceIcon: "laptopcomputer", port: .c1),
                    ScenePortSlot(portLabel: "C2", deviceIcon: "iphone", port: .c2),
                ],
                [
                    ScenePortSlot(portLabel: "C1/C2", wattage: "100W", deviceIcon: "laptopcomputer", port: .c1),
                    ScenePortSlot(portLabel: "C3/A", deviceIcon: "iphone", port: .c3),
                ],
                [
                    ScenePortSlot(portLabel: "C1", wattage: "70W", deviceIcon: "laptopcomputer", port: .c1),
                    ScenePortSlot(portLabel: "C2", deviceIcon: "ipad", port: .c2),
                    ScenePortSlot(portLabel: "C3/A", deviceIcon: "applewatch", port: .c3),
                ],
            ]
        case .balanced:
            return [
                [
                    ScenePortSlot(portLabel: "C1", wattage: "60W", deviceIcon: "laptopcomputer", port: .c1),
                    ScenePortSlot(portLabel: "C2", wattage: "60W", deviceIcon: "laptopcomputer", port: .c2),
                ],
                [
                    ScenePortSlot(portLabel: "C1", wattage: "45W", deviceIcon: "laptopcomputer", port: .c1),
                    ScenePortSlot(portLabel: "C2", wattage: "45W", deviceIcon: "laptopcomputer", port: .c2),
                    ScenePortSlot(portLabel: "C3", deviceIcon: "iphone", port: .c3),
                ],
                [
                    ScenePortSlot(portLabel: "C1", wattage: "45W", deviceIcon: "laptopcomputer", port: .c1),
                    ScenePortSlot(portLabel: "C2", wattage: "45W", deviceIcon: "laptopcomputer", port: .c2),
                    ScenePortSlot(portLabel: "C3", deviceIcon: "applewatch", port: .c3),
                    ScenePortSlot(portLabel: "A", deviceIcon: "headphones", port: .a),
                ],
            ]
        }
    }

    public var symbolName: String {
        switch self {
        case .aiSmart: return "sparkles"
        case .digitalEco: return "square.grid.2x2.fill"
        case .turboSingle: return "laptopcomputer"
        case .balanced: return "rectangle.split.2x1.fill"
        }
    }
}

public enum ScreenTimeout: UInt8, CaseIterable, Identifiable, Sendable {
    case min1 = 5
    case min5 = 1
    case min10 = 2
    case min30 = 3
    case alwaysOn = 4

    public var id: UInt8 { rawValue }

    public var title: String {
        title(in: .vietnamese)
    }

    public func title(in language: AppLanguage) -> String {
        switch self {
        case .min1: return language.text("1 phút", en: "1 min")
        case .min5: return language.text("5 phút", en: "5 mins")
        case .min10: return language.text("10 phút", en: "10 mins")
        case .min30: return language.text("30 phút", en: "30 mins")
        case .alwaysOn: return language.text("Luôn sáng", en: "Always on")
        }
    }
}

public enum ScreenLanguage: UInt8, CaseIterable, Identifiable, Sendable {
    case english = 0
    case chinese = 1

    public var id: UInt8 { rawValue }

    public var title: String {
        title(in: .vietnamese)
    }

    public func title(in language: AppLanguage) -> String {
        switch self {
        case .english: return language.text("Tiếng Anh", en: "English")
        case .chinese: return language.text("Tiếng Trung (中文)", en: "Chinese (中文)")
        }
    }
}

// MARK: - Telemetry & Settings Models

public struct PortTelemetry: Equatable, Sendable {
    public let port: ChargerPort
    public var voltageV: Double = 0.0
    public var currentA: Double = 0.0
    public var powerW: Double = 0.0
    public var protocolRaw: UInt8 = 0
    public var status: UInt8 = 0
    public var sharedC3A: Bool = false
    public var protocolName: String = "NONE"
    public var protocolPowerW: Int = 0
    public var enabled: Bool = true
    public var delayEnabled: Bool = false
    public var delayMinutes: Int = 0
    public var sessionEnergyWh: Double = 0.0

    public var isActive: Bool {
        status == 1 || status == 0x11 || powerW > 0.05
    }

    public init(port: ChargerPort) {
        self.port = port
    }
}

public struct LegacyProtocolSwitches: Equatable, Sendable {
    public var scp: Bool = true
    public var miPPS: Bool = true
    public var ufcs: Bool = true

    public init(scp: Bool = true, miPPS: Bool = true, ufcs: Bool = true) {
        self.scp = scp
        self.miPPS = miPPS
        self.ufcs = ufcs
    }
}

public struct ExtendedProtocolSwitches: Equatable, Sendable {
    public var c1PD: Bool = true
    public var c1PPS: Bool = true
    public var c1UFCS: Bool = true
    public var c2PD: Bool = true
    public var c2PPS: Bool = true
    public var c2UFCS: Bool = true
    public var c3SCP: Bool = true
    public var c3UFCS: Bool = true
    public var aSCP: Bool = true
    public var aUFCS: Bool = true

    public init(
        c1PD: Bool = true,
        c1PPS: Bool = true,
        c1UFCS: Bool = true,
        c2PD: Bool = true,
        c2PPS: Bool = true,
        c2UFCS: Bool = true,
        c3SCP: Bool = true,
        c3UFCS: Bool = true,
        aSCP: Bool = true,
        aUFCS: Bool = true
    ) {
        self.c1PD = c1PD
        self.c1PPS = c1PPS
        self.c1UFCS = c1UFCS
        self.c2PD = c2PD
        self.c2PPS = c2PPS
        self.c2UFCS = c2UFCS
        self.c3SCP = c3SCP
        self.c3UFCS = c3UFCS
        self.aSCP = aSCP
        self.aUFCS = aUFCS
    }
}

public struct ChargerState: Equatable, Sendable {
    public var manufacturer: String = "CUKTECH"
    public var model: String = "njcuk.fitting.ad1204"
    public var serialNumber: String = ""
    public var firmwareRevision: String = ""
    public var connected: Bool = false

    public var ports: [ChargerPort: PortTelemetry] = Dictionary(
        uniqueKeysWithValues: ChargerPort.allCases.map { ($0, PortTelemetry(port: $0)) }
    )
    public var sceneMode: SceneMode = .aiSmart
    public var screenSaveTime: ScreenTimeout = .min5
    public var screenLanguage: ScreenLanguage = .chinese
    public var usbAAlwaysOn: Bool = false
    public var screenOffWhileIdle: Bool = false
    public var screenDirectionLock: Bool = false
    public var protocolV1 = LegacyProtocolSwitches()
    public var protocolV2 = ExtendedProtocolSwitches()
    public var specV2Supported: Bool = true

    public init() {}

    public var totalPowerW: Double {
        let sum = ChargerPort.allCases.reduce(0.0) { $0 + (ports[$1]?.powerW ?? 0.0) }
        return (sum * 10.0).rounded() / 10.0
    }

    public var totalSessionEnergyWh: Double {
        ChargerPort.allCases.reduce(0.0) { $0 + (ports[$1]?.sessionEnergyWh ?? 0.0) }
    }

    /// True if firmware is known to be older than 2.1.2_0079 (which fixes the protocol-chip watchdog bug).
    public var needsWatchdogFirmwareUpdate: Bool {
        guard !firmwareRevision.isEmpty else { return false }
        return !CuktechCodec.isFirmwareAtLeast(firmwareRevision, major: 2, minor: 1, patch: 2, build: 79)
    }

    public mutating func applyProperty(_ prop: PropertyValue) {
        guard prop.code == 0, let value = prop.value else { return }

        if prop.siid == CuktechConstants.siidDeviceInfo {
            switch prop.piid {
            case CuktechConstants.piidManufacturer:
                if let s = value.stringValue { manufacturer = s }
            case CuktechConstants.piidModel:
                if let s = value.stringValue { model = s }
            case CuktechConstants.piidSerialNumber:
                if let s = value.stringValue { serialNumber = s }
            case CuktechConstants.piidFirmwareRevision:
                if let s = value.stringValue {
                    firmwareRevision = s
                    specV2Supported = CuktechCodec.supportsSpecV2(s)
                }
            default:
                break
            }
            return
        }

        guard prop.siid == CuktechConstants.siidCharger else { return }

        switch prop.piid {
        case CuktechConstants.piidPortInfoC1,
             CuktechConstants.piidPortInfoC2,
             CuktechConstants.piidPortInfoC3,
             CuktechConstants.piidPortInfoA:
            guard let raw = value.uint64Value else { return }
            let port = ChargerPort.allCases[Int(prop.piid - 1)]
            let decoded = CuktechCodec.decodePortInfo(UInt32(truncatingIfNeeded: raw), port: port)
            var current = ports[port] ?? PortTelemetry(port: port)
            current.voltageV = decoded.voltageV
            current.currentA = decoded.currentA
            current.powerW = decoded.powerW
            current.protocolRaw = decoded.protocolRaw
            current.status = decoded.status
            current.sharedC3A = decoded.sharedC3A
            ports[port] = current

        case CuktechConstants.piidSceneMode:
            if let v = value.intValue, let mode = SceneMode(rawValue: UInt8(truncatingIfNeeded: v)) {
                sceneMode = mode
            }

        case CuktechConstants.piidScreenSaveTime:
            if let v = value.intValue, let timeout = ScreenTimeout(rawValue: UInt8(truncatingIfNeeded: v)) {
                screenSaveTime = timeout
            }

        case CuktechConstants.piidProtocolCtrl:
            if let v = value.intValue {
                protocolV1 = CuktechCodec.decodeProtocolCtrlV1(UInt8(truncatingIfNeeded: v))
            }

        case CuktechConstants.piidDelayDownSetting:
            if let v = value.intValue {
                let mask = CuktechCodec.decodePortMask(UInt8(truncatingIfNeeded: v))
                for port in ChargerPort.allCases {
                    if mask[port] == true {
                        ports[port]?.delayEnabled = true
                    }
                }
            }

        case CuktechConstants.piidDelayTimeC1,
             CuktechConstants.piidDelayTimeC2,
             CuktechConstants.piidDelayTimeC3,
             CuktechConstants.piidDelayTimeA:
            if let v = value.intValue {
                let port = ChargerPort.allCases[Int(prop.piid - CuktechConstants.piidDelayTimeC1)]
                ports[port]?.delayMinutes = v
                ports[port]?.delayEnabled = v > 0
            }

        case CuktechConstants.piidScreenLanguage:
            if let v = value.intValue, let lang = ScreenLanguage(rawValue: UInt8(truncatingIfNeeded: v)) {
                screenLanguage = lang
            }

        case CuktechConstants.piidUsbAAlwaysOn:
            if let b = value.boolValue {
                usbAAlwaysOn = b
            }

        case CuktechConstants.piidPortCtrl:
            if let v = value.intValue {
                let mask = CuktechCodec.decodePortMask(UInt8(truncatingIfNeeded: v))
                for port in ChargerPort.allCases {
                    ports[port]?.enabled = mask[port] ?? true
                }
            }

        case CuktechConstants.piidC1C2Protocol:
            if let raw = value.uint64Value {
                let (c1, c2) = CuktechCodec.decodeDualProtocol(UInt32(truncatingIfNeeded: raw))
                ports[.c1]?.protocolName = c1.name
                ports[.c1]?.protocolPowerW = c1.powerW
                ports[.c2]?.protocolName = c2.name
                ports[.c2]?.protocolPowerW = c2.powerW
            }

        case CuktechConstants.piidC3AProtocol:
            if let raw = value.uint64Value {
                let (c3, a) = CuktechCodec.decodeDualProtocol(UInt32(truncatingIfNeeded: raw))
                ports[.c3]?.protocolName = c3.name
                ports[.c3]?.protocolPowerW = c3.powerW
                ports[.a]?.protocolName = a.name
                ports[.a]?.protocolPowerW = a.powerW
            }

        case CuktechConstants.piidScreenOffWhileIdle:
            if let b = value.boolValue {
                screenOffWhileIdle = b
            }

        case CuktechConstants.piidScreenDirectionLock:
            if let b = value.boolValue {
                screenDirectionLock = b
            }

        case CuktechConstants.piidProtocolCtlExtend:
            if let raw = value.uint64Value {
                protocolV2 = CuktechCodec.decodeProtocolCtlExtend(UInt32(truncatingIfNeeded: raw))
            }

        default:
            break
        }
    }
}

// MARK: - MiBeacon 0xFE95 Advertisement Info

public struct MiBeaconInfo: Equatable, Sendable {
    public let frameControl: UInt16
    public let pdid: UInt16
    public let frameCounter: UInt8
    public let mac: String?
}

// MARK: - Bitfield Codecs & Standard Request Builders

public enum CuktechCodec {
    public struct DecodedPortInfo: Equatable, Sendable {
        public let voltageV: Double
        public let currentA: Double
        public let powerW: Double
        public let protocolRaw: UInt8
        public let status: UInt8
        public let sharedC3A: Bool
    }

    public static func protocolIDToName(_ id: UInt8) -> String {
        switch id {
        case 0: return "NONE"
        case 1, 2: return "5V"
        case 3: return "QC"
        case 4: return "AFC"
        case 5: return "FCP"
        case 6: return "SCP"
        case 7: return "PD"
        case 8, 9: return "PPS"
        case 10: return "UFCS"
        default: return "ID(\(id))"
        }
    }

    public static func supportsSpecV2(_ firmwareVersion: String?) -> Bool {
        guard let fw = firmwareVersion, !fw.isEmpty else { return true }
        return isFirmwareAtLeast(fw, major: 2, minor: 1, patch: 2, build: 40)
    }

    public static func isFirmwareAtLeast(
        _ firmwareVersion: String,
        major: Int,
        minor: Int,
        patch: Int,
        build: Int
    ) -> Bool {
        let parts = firmwareVersion.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "_")
        guard let main = parts.first else { return true }
        let nums = main.split(separator: ".").compactMap { Int($0) }
        guard nums.count >= 3 else { return true }
        let fwBuild = parts.count > 1 ? (Int(parts[1]) ?? 0) : 0
        let actual = (nums[0], nums[1], nums[2], fwBuild)
        let target = (major, minor, patch, build)
        return actual >= target
    }

    public static func decodePortInfo(_ raw: UInt32, port: ChargerPort) -> DecodedPortInfo {
        let voltageV = (Double((raw >> 24) & 0xFF) / 10.0 * 10.0).rounded() / 10.0
        let currentA = (Double((raw >> 16) & 0xFF) / 10.0 * 10.0).rounded() / 10.0
        let protocolRaw = UInt8((raw >> 8) & 0xFF)
        let status = UInt8(raw & 0xFF)
        let powerW = ((voltageV * currentA) * 10.0).rounded() / 10.0
        let shared = (port == .c3 && status == 0x11)
        return DecodedPortInfo(
            voltageV: voltageV,
            currentA: currentA,
            powerW: powerW,
            protocolRaw: protocolRaw,
            status: status,
            sharedC3A: shared
        )
    }

    public static func encodePortInfo(voltageV: Double, currentA: Double, protocolRaw: UInt8, status: UInt8) -> UInt32 {
        let v = UInt32(max(0, min(255, Int((voltageV * 10.0).rounded()))))
        let i = UInt32(max(0, min(255, Int((currentA * 10.0).rounded()))))
        return (v << 24) | (i << 16) | (UInt32(protocolRaw) << 8) | UInt32(status)
    }

    public static func decodeDualProtocol(_ raw: UInt32) -> ((name: String, powerW: Int), (name: String, powerW: Int)) {
        let p1ID = UInt8((raw >> 24) & 0xFF)
        let p1Pwr = Int((raw >> 16) & 0xFF)
        let p2ID = UInt8((raw >> 8) & 0xFF)
        let p2Pwr = Int(raw & 0xFF)
        return ((protocolIDToName(p1ID), p1Pwr), (protocolIDToName(p2ID), p2Pwr))
    }

    public static func encodeDualProtocol(p1ID: UInt8, p1PowerW: UInt8, p2ID: UInt8, p2PowerW: UInt8) -> UInt32 {
        (UInt32(p1ID) << 24) | (UInt32(p1PowerW) << 16) | (UInt32(p2ID) << 8) | UInt32(p2PowerW)
    }

    public static func decodePortMask(_ raw: UInt8) -> [ChargerPort: Bool] {
        [
            .c1: (raw & 0x01) != 0,
            .c2: (raw & 0x02) != 0,
            .c3: (raw & 0x04) != 0,
            .a: (raw & 0x08) != 0,
        ]
    }

    public static func encodePortMask(c1: Bool, c2: Bool, c3: Bool, a: Bool) -> UInt8 {
        (c1 ? 0x01 : 0) | (c2 ? 0x02 : 0) | (c3 ? 0x04 : 0) | (a ? 0x08 : 0)
    }

    public static func decodeProtocolCtrlV1(_ raw: UInt8) -> LegacyProtocolSwitches {
        LegacyProtocolSwitches(
            scp: (raw & 0x01) != 0,
            miPPS: (raw & 0x02) != 0,
            ufcs: (raw & 0x04) != 0
        )
    }

    public static func encodeProtocolCtrlV1(_ switches: LegacyProtocolSwitches) -> UInt8 {
        (switches.scp ? 0x01 : 0) | (switches.miPPS ? 0x02 : 0) | (switches.ufcs ? 0x04 : 0)
    }

    public static func decodeProtocolCtlExtend(_ raw: UInt32) -> ExtendedProtocolSwitches {
        let c1 = UInt8(raw & 0xFF)
        let c2 = UInt8((raw >> 8) & 0xFF)
        let c3 = UInt8((raw >> 16) & 0xFF)
        let a = UInt8((raw >> 24) & 0xFF)
        return ExtendedProtocolSwitches(
            c1PD: (c1 & 0x01) != 0,
            c1PPS: (c1 & 0x02) != 0,
            c1UFCS: (c1 & 0x04) != 0,
            c2PD: (c2 & 0x01) != 0,
            c2PPS: (c2 & 0x02) != 0,
            c2UFCS: (c2 & 0x04) != 0,
            c3SCP: (c3 & 0x02) != 0,
            c3UFCS: (c3 & 0x01) != 0,
            aSCP: (a & 0x02) != 0,
            aUFCS: (a & 0x01) != 0
        )
    }

    public static func encodeProtocolCtlExtend(_ s: ExtendedProtocolSwitches) -> UInt32 {
        let c1: UInt32 = 0x08 | (s.c1UFCS ? 4 : 0) | (s.c1PPS ? 2 : 0) | (s.c1PD ? 1 : 0)
        let c2: UInt32 = 0x08 | (s.c2UFCS ? 4 : 0) | (s.c2PPS ? 2 : 0) | (s.c2PD ? 1 : 0)
        let c3: UInt32 = (s.c3SCP ? 2 : 0) | (s.c3UFCS ? 1 : 0)
        let a: UInt32 = (s.aSCP ? 2 : 0) | (s.aUFCS ? 1 : 0)
        return (a << 24) | (c3 << 16) | (c2 << 8) | c1
    }

    public static func parseMiBeaconFE95(_ rawServiceData: Data) -> MiBeaconInfo? {
        let serviceData = Data(rawServiceData)
        guard serviceData.count >= 5 else { return nil }
        let frameCtrl = UInt16(serviceData[0]) | (UInt16(serviceData[1]) << 8)
        let pdid = UInt16(serviceData[2]) | (UInt16(serviceData[3]) << 8)
        let counter = serviceData[4]
        let hasMAC = (frameCtrl & 0x0010) != 0
        var macStr: String? = nil
        if hasMAC && serviceData.count >= 11 {
            let reversed = serviceData[5..<11].reversed()
            macStr = reversed.map { String(format: "%02X", $0) }.joined(separator: ":")
        }
        return MiBeaconInfo(frameControl: frameCtrl, pdid: pdid, frameCounter: counter, mac: macStr)
    }

    public static func normalizeMAC(_ mac: String) -> String {
        let cleaned = mac
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
            .replacingOccurrences(of: "-", with: ":")
        if !cleaned.contains(":"), cleaned.count == 12 {
            return stride(from: 0, to: 12, by: 2).map { idx in
                let start = cleaned.index(cleaned.startIndex, offsetBy: idx)
                let end = cleaned.index(start, offsetBy: 2)
                return String(cleaned[start..<end])
            }.joined(separator: ":")
        }
        return cleaned
    }

    // MARK: - Standard Read Batches

    public static func deviceInfoReads() -> [PropertyReadReq] {
        [
            PropertyReadReq(siid: CuktechConstants.siidDeviceInfo, piid: CuktechConstants.piidManufacturer),
            PropertyReadReq(siid: CuktechConstants.siidDeviceInfo, piid: CuktechConstants.piidModel),
            PropertyReadReq(siid: CuktechConstants.siidDeviceInfo, piid: CuktechConstants.piidSerialNumber),
            PropertyReadReq(siid: CuktechConstants.siidDeviceInfo, piid: CuktechConstants.piidFirmwareRevision),
        ]
    }

    public static func telemetryReads() -> [PropertyReadReq] {
        [
            PropertyReadReq(siid: CuktechConstants.siidCharger, piid: CuktechConstants.piidPortInfoC1),
            PropertyReadReq(siid: CuktechConstants.siidCharger, piid: CuktechConstants.piidPortInfoC2),
            PropertyReadReq(siid: CuktechConstants.siidCharger, piid: CuktechConstants.piidPortInfoC3),
            PropertyReadReq(siid: CuktechConstants.siidCharger, piid: CuktechConstants.piidPortInfoA),
            PropertyReadReq(siid: CuktechConstants.siidCharger, piid: CuktechConstants.piidC1C2Protocol),
            PropertyReadReq(siid: CuktechConstants.siidCharger, piid: CuktechConstants.piidC3AProtocol),
        ]
    }

    public static func timerReads() -> [PropertyReadReq] {
        [
            PropertyReadReq(siid: CuktechConstants.siidCharger, piid: CuktechConstants.piidDelayDownSetting),
            PropertyReadReq(siid: CuktechConstants.siidCharger, piid: CuktechConstants.piidDelayTimeC1),
            PropertyReadReq(siid: CuktechConstants.siidCharger, piid: CuktechConstants.piidDelayTimeC2),
            PropertyReadReq(siid: CuktechConstants.siidCharger, piid: CuktechConstants.piidDelayTimeC3),
            PropertyReadReq(siid: CuktechConstants.siidCharger, piid: CuktechConstants.piidDelayTimeA),
        ]
    }

    public static func settingsReads(includeV2: Bool) -> [PropertyReadReq] {
        var reqs: [PropertyReadReq] = [
            PropertyReadReq(siid: CuktechConstants.siidCharger, piid: CuktechConstants.piidSceneMode),
            PropertyReadReq(siid: CuktechConstants.siidCharger, piid: CuktechConstants.piidScreenSaveTime),
            PropertyReadReq(siid: CuktechConstants.siidCharger, piid: CuktechConstants.piidScreenLanguage),
            PropertyReadReq(siid: CuktechConstants.siidCharger, piid: CuktechConstants.piidUsbAAlwaysOn),
            PropertyReadReq(siid: CuktechConstants.siidCharger, piid: CuktechConstants.piidPortCtrl),
        ]
        if includeV2 {
            reqs.append(contentsOf: [
                PropertyReadReq(siid: CuktechConstants.siidCharger, piid: CuktechConstants.piidScreenOffWhileIdle),
                PropertyReadReq(siid: CuktechConstants.siidCharger, piid: CuktechConstants.piidScreenDirectionLock),
                PropertyReadReq(siid: CuktechConstants.siidCharger, piid: CuktechConstants.piidProtocolCtlExtend),
            ])
        } else {
            reqs.append(PropertyReadReq(siid: CuktechConstants.siidCharger, piid: CuktechConstants.piidProtocolCtrl))
        }
        return reqs
    }

    public static func enterAppWrite() -> PropertyWriteReq {
        PropertyWriteReq(siid: CuktechConstants.siidCharger, piid: CuktechConstants.piidEnter, value: .uint8(2))
    }

    /// Formats power/voltage/current/energy values, showing "0" instead of "0.0" or "0.00" when zero/idle.
    public static func formatMetric(_ value: Double, decimals: Int = 1) -> String {
        let threshold = decimals >= 2 ? 0.005 : 0.05
        if abs(value) < threshold {
            return "0"
        }
        return String(format: "%.\(decimals)f", value)
    }

    public static func formatTimerBadge(_ minutes: Int, in language: AppLanguage = .vietnamese) -> String {
        guard minutes > 0 else { return language.text("Tắt", en: "Off") }
        let h = minutes / 60
        let m = minutes % 60
        if language == .english {
            if h == 0 { return "\(m)m" }
            if m == 0 { return "\(h)h" }
            return String(format: "%dh%02d", h, m)
        } else {
            if h == 0 { return "\(m)p" }
            if m == 0 { return "\(h)g" }
            return String(format: "%dg%02d", h, m)
        }
    }

    public static func formatTimerVerbose(_ minutes: Int, in language: AppLanguage = .vietnamese) -> String {
        guard minutes > 0 else { return language.text("Tắt hẹn giờ", en: "Off") }
        let h = minutes / 60
        let m = minutes % 60
        if language == .english {
            if h == 0 { return "\(m) min" }
            if m == 0 { return "\(h) h" }
            return "\(h) h \(m) min"
        } else {
            if h == 0 { return "\(m) phút" }
            if m == 0 { return "\(h) giờ" }
            return "\(h) giờ \(m) phút"
        }
    }
}
