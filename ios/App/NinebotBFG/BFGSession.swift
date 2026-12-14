import SwiftUI
import BFGCore
import CoreBluetooth

/// 界面状态机。
///
/// 屏幕划分严格对齐 Android 端 `bfg-calibration-flow.html` 的 `state.screen`：
/// `home` / `vehicles` / `settings` / `pair-list` / `pair-ready` / `connect-ready` /
/// `pair-progress` / `connect-progress` / `review` / `write` / `write-progress` /
/// `post-write-check` / `scan-progress` / `scan-result`。
///
/// 所有 BLE 与协议操作都落在 `BFGClient` / `BleTransport` 上，本类只负责
/// 编排、把结果翻译成 HTML 那套字段（soc / meterVoltage / …），以及驱动 UI。
@MainActor
final class BFGSession: ObservableObject {

    // MARK: - 屏幕

    enum Screen: String {
        case home
        case vehicles
        case settings
        case pairList
        case pairReady
        case connectReady
        case pairProgress
        case connectProgress
        case review
        case write
        case writeProgress
        case postWriteCheck
        case scanProgress
        case scanResult
    }

    /// 写入位置：对应 HTML 的 `state.writeType`。
    enum WriteTarget: String {
        case dashboard
        case meter

        var label: String { self == .dashboard ? "仪表盘" : "计量模块" }
    }

    /// 写入结果横幅：对应 HTML 的 `state.result`。
    enum WriteResult { case success, failure }

    /// 弹层：对应 HTML 的 `state.modal`。
    enum Modal: Equatable, Identifiable {
        case wake
        case writeConfirm
        case dashboardRequirements
        case importApk
        case loginNinebot
        case missingVehicle
        case license
        case clearConfirm
        case error(String)

        var id: String {
            switch self {
            case .wake: return "wake"
            case .writeConfirm: return "writeConfirm"
            case .dashboardRequirements: return "dashboardRequirements"
            case .importApk: return "importApk"
            case .loginNinebot: return "loginNinebot"
            case .missingVehicle: return "missingVehicle"
            case .license: return "license"
            case .clearConfirm: return "clearConfirm"
            case .error(let m): return "error-\(m)"
            }
        }
    }

    // MARK: - 发布状态

    @Published private(set) var screen: Screen = .home
    @Published private(set) var tab: NBTab = .home
    @Published private(set) var modal: Modal?

    // 当前车辆
    @Published private(set) var vehicleSn = ""
    @Published private(set) var vehicleModel = ""
    @Published private(set) var connected = false

    // 读取结果（HTML 里全是字符串，这里保持同样的「--」占位语义）
    @Published private(set) var soc = "--"
    @Published private(set) var batteryVoltage = "--"
    @Published private(set) var remainingCapacity = "--"
    @Published private(set) var dashboardVoltage = "--"
    @Published private(set) var dashboardCapacity = "--"
    @Published private(set) var meterVoltage = "--"
    @Published private(set) var meterCapacity = "--"
    @Published private(set) var dashboardFirmware = "--"
    @Published private(set) var colorDisplayFirmware = "--"
    @Published private(set) var centreFirmware = "--"
    @Published private(set) var meterFirmware = "--"

    // 写入条件
    @Published private(set) var writeSupported = false
    @Published private(set) var dashboardWriteSupported = false
    @Published private(set) var readOnlyVehicle = false

    // 写入选择
    @Published private(set) var writeTarget: WriteTarget = .meter
    @Published private(set) var voltage = 60
    @Published private(set) var capacityMah = 26000
    @Published private(set) var result: WriteResult?

    // 进度
    @Published private(set) var busyMessage = ""
    @Published private(set) var errorMessage = ""

    // 扫描
    @Published private(set) var vehicles: [DiscoveredDevice] = []
    @Published private(set) var pairScanning = false
    @Published private(set) var pairScanSeconds = 12
    @Published private(set) var selectedVehicleIndex = 0
    @Published private(set) var selectedPairIndex: Int?

    /// 钥匙串里已配对过的车辆 SN（冷启动后也能用来直接连接）。
    @Published private(set) var pairedSerial: String = ""

    // 扫描（寄存器只读）
    @Published private(set) var scanModule = ""
    @Published private(set) var scanReplies = 0
    @Published private(set) var scanTimeouts = 0
    /// 扫描进度 0…1，用于进度页显示。
    @Published private(set) var scanProgress: Double = 0
    /// 取消标志。扫描循环在后台任务里反复读它，不能用 @MainActor 属性，
    /// 否则每次读都要切 actor，既慢又容易和主线程互相等待。
    let scanCancelledFlag = CancellationFlag()
    /// 寄存器扫描任务（与设备扫描的 scanTask 区分）。
    private var registerScanTask: Task<Void, Never>?

    // 备份
    @Published private(set) var firstBackup = "尚未建立"
    @Published private(set) var recentBackup = "尚未写入"
    @Published private(set) var lastConfirmedTarget = "尚无已确认的写入"
    @Published private(set) var firstBackupValid = false
    @Published private(set) var recentBackupValid = false
    @Published private(set) var backupAlternativesDiffer = false

    /// 平台说明：iOS 无 APK 导入 / Root 读取能力，界面保留位置但如实标注。
    let platformNote = "iOS 版无「导入九号出行 APK」与 Root 读取能力，请使用临时密钥配对获取车辆凭据。"

    // MARK: - 内部

    private let logger = AppLogger.shared
    private let diag = DiagnosticRecorder()
    private let backupStore = BackupStore()
    private let credentials = KeychainCredentialStore()

    private var transport: BleTransport?
    private var client: BFGClient?
    private var rawDeviceName = ""
    private var lastRead: BFGClient.Result?
    private var scanTask: Task<Void, Never>?

    /// 统一的错误文案：`BFGError` 自带中文说明，其它错误退回 `localizedDescription`。
    static func describe(_ error: Error) -> String {
        if let e = error as? BFGError { return e.message }
        return Self.describe(error)
    }

    /// 当前读取结果对应的可用容量档（mAh），跟随电压变化。
    var capacityOptions: [(capacity: Int, text: String)] {
        BfgProfileCatalog.capacities(forVoltage: voltage).map {
            (capacity: $0, text: Self.ahText($0))
        }
    }

    /// 当前选中的目标 profile 字节（找不到为 nil，禁止写入）。
    var targetProfile: Int? {
        BfgProfileCatalog.profileChoices(forVoltage: voltage)
            .first { $0.capacity == capacityMah }?.profile
    }

    /// 仪表盘四项固件是否满足写入条件。
    var dashboardRequirementRows: [(name: String, expected: String, actual: String, matched: Bool)] {
        let rows: [(String, Int)] = [
            ("仪表控制器", DashboardWritePolicy.dashboardVersion),
            ("彩屏仪表", DashboardWritePolicy.colorDisplayVersion),
            ("中控", DashboardWritePolicy.centreVersion),
            ("计量模块", DashboardWritePolicy.meterVersion),
        ]
        let actuals = [dashboardFirmware, colorDisplayFirmware, centreFirmware, meterFirmware]
        return zip(rows, actuals).map { row, actual in
            let expected = Self.formatVersion(row.1)
            return (row.0, expected, actual, actual == expected)
        }
    }

    /// 写入被禁用的原因（nil 表示可以写）。
    var writeBlockedReason: String? {
        if readOnlyVehicle { return "此车仅支持读取，不会发送写入指令。" }
        if writeTarget == .dashboard {
            guard dashboardWriteSupported else {
                return "仪表盘写入暂不可用。四项固件须全部匹配且仪表电压读取成功。"
            }
            return nil
        }
        guard writeSupported else {
            return "计量模块写入条件未确认，请重新读取车辆信息。"
        }
        guard targetProfile != nil else {
            return "\(voltage)V 下没有 \(BfgProfileCatalog.capacityText(capacityMah)) 这个档位。"
        }
        return nil
    }

    var isBusy: Bool {
        switch screen {
        case .pairProgress, .connectProgress, .writeProgress, .postWriteCheck, .scanProgress:
            return true
        default:
            return false
        }
    }

    // MARK: - 导航

    func go(_ screen: Screen, tab: NBTab? = nil) {
        self.screen = screen
        if let tab { self.tab = tab }
        modal = nil
        if !isBusy { busyMessage = "" }
    }

    func showTab(_ tab: NBTab) {
        self.tab = tab
        errorMessage = ""
        switch tab {
        case .home: go(.home)
        case .vehicles: go(.vehicles)
        case .settings: go(.settings)
        }
    }

    func back() {
        switch screen {
        case .scanResult, .scanProgress: go(.settings)
        case .write: go(.review)
        case .pairList, .vehicles: go(.home)
        default: go(.home)
        }
    }

    func dismissModal() { modal = nil }

    func present(_ modal: Modal) { self.modal = modal }

    /// 目标容量显示文本（`26Ah`）。
    var capacityText: String {
        Self.ahText(capacityMah)
    }

    /// `26000` → `26Ah`（不加空格，与 HTML 的 `${v}Ah` 一致）。
    static func ahText(_ mAh: Int) -> String {
        let ah = Double(mAh) / 1000.0
        return ah == ah.rounded() ? "\(Int(ah))Ah" : String(format: "%.1fAh", ah)
    }

    // MARK: - 选择

    func setWriteTarget(_ t: WriteTarget) {
        writeTarget = t
        if t == .dashboard {
            // 仪表盘只写电压，容量跟随当前读取值。
            dashboardCapacity = lastRead.map { BfgProfileCatalog.capacityText($0.capacity) } ?? "--"
        }
    }

    func setVoltage(_ v: Int) {
        voltage = v
        let options = BfgProfileCatalog.capacities(forVoltage: v)
        guard !options.isEmpty else { return }
        if !options.contains(capacityMah) {
            capacityMah = options.first { $0 >= capacityMah } ?? options.last!
        }
        logger.info("切换目标电压为 \(v)V，可选容量：\(options.map { BfgProfileCatalog.capacityText($0) }.joined(separator: "、"))")
    }

    func setCapacity(_ mAh: Int) {
        capacityMah = mAh
    }

    func selectVehicle(at index: Int) {
        guard vehicles.indices.contains(index) else { return }
        selectedVehicleIndex = index
        vehicleSn = vehicles[index].name
        go(.home)
    }

    // MARK: - 扫描设备

    /// 对应 HTML 的 `pair-scan`：扫描附近车辆并进入「选择车辆」页。
    func scanForVehicles() {
        guard !pairScanning else { return }
        errorMessage = ""
        vehicles = []
        pairScanning = true
        pairScanSeconds = 12
        go(.pairList)
        logger.action("开始扫描，只收录名字含 14 位序列号的车辆")

        scanTask?.cancel()
        scanTask = Task { [weak self] in
            guard let self else { return }
            // 已有连接时复用同一条 transport：新建会把加密会话和已取到的
            // peripheral 引用一起丢掉，之后就得重新配对。
            let t: BleTransport
            if let existing = self.transport, existing.isConnected {
                t = existing
            } else {
                t = BleTransport()
                t.onLog = { line in AppLogger.shared.core(line) }
                self.transport = t
            }

            // 倒计时（HTML 显示「约 N 秒后结束」）
            let tick = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                    guard let self, self.pairScanning else { return }
                    if self.pairScanSeconds > 0 { self.pairScanSeconds -= 1 }
                }
            }

            do {
                var list = try await t.scanForDevices(timeout: 12)
                tick.cancel()
                self.vehicles = list
                self.pairScanning = false
                self.logger.action("扫描完成，发现 \(list.count) 台车辆")
                for d in list {
                    self.logger.info("  \(d.name) \(d.systemConnected ? "已连接" : "RSSI \(d.rssi)") 原名=\(d.rawName)")
                }
                if list.isEmpty {
                    self.errorMessage = "没有发现车辆。请打开车辆电源，关闭九号出行，并在系统蓝牙里断开车辆后重试。"
                }
            } catch {
                tick.cancel()
                self.pairScanning = false
                self.errorMessage = "扫描失败：\(Self.describe(error))"
                self.logger.error("扫描失败：\(error)")
            }
        }
    }

    /// HTML 的 `pair-select`：选中车辆后先弹出「请先将车辆开机」确认。
    func selectForPairing(at index: Int) {
        guard vehicles.indices.contains(index) else { return }
        selectedPairIndex = index
        vehicleSn = vehicles[index].name
        modal = .wake
    }

    /// HTML 的 `connect-start`：普通连接。iOS 没有九号数据库，未选车时给出说明。
    func startConnect() {
        if vehicleSn.isEmpty {
            // 冷启动：扫描结果为空，但钥匙串里可能已有配对过的车。
            let paired = credentials.pairedSerials()
            if paired.count == 1, let only = paired.first {
                pairedSerial = only
                vehicleSn = only
                modal = .wake
                return
            }
            modal = .missingVehicle
            return
        }
        modal = .wake
    }

    func confirmWake() {
        let pairing = selectedPairIndex != nil
        modal = nil
        go(pairing ? .pairReady : .connectReady)
    }

    /// HTML 的 `begin-pair` / `begin-connect`。
    func beginConnection() {
        selectedPairIndex != nil ? beginPairing() : beginConnecting()
    }

    private func beginPairing() {
        guard let index = selectedPairIndex, vehicles.indices.contains(index) else {
            errorMessage = "请先选择一辆车。"
            go(.pairList)
            return
        }
        let device = vehicles[index]
        go(.pairProgress)
        busyMessage = "请在车上按键确认"
        logger.action("开始临时密钥配对：\(device.name)")

        Task { [weak self] in
            guard let self else { return }
            do {
                guard let transport = self.transport else { throw BFGError.sessionNotEstablished }
                let rawName = try await transport.connectToDevice(id: device.id)
                self.rawDeviceName = rawName
                self.logger.info("已连接，蓝牙名 = \(rawName)")

                let c = BFGClient(transport: transport,
                                  credentials: self.credentials,
                                  diag: self.diag,
                                  backups: self.backupStore)
                let sn = try await c.pair(deviceName: rawName)
                self.client = c
                self.vehicleSn = sn
                self.connected = true
                self.logger.action("配对成功，SN=\(sn)")

                await self.afterConnected()
            } catch {
                self.failConnection(error)
            }
        }
    }

    private func beginConnecting() {
        // 目标车辆：优先用选中的那台；否则用钥匙串恢复出来的 SN；最后才退到列表第一台。
        let wanted = pairedSerial.isEmpty ? vehicleSn : pairedSerial
        let device: DiscoveredDevice?
        if !wanted.isEmpty, let hit = vehicles.first(where: { $0.name == wanted }) {
            device = hit
        } else if vehicles.indices.contains(selectedVehicleIndex) {
            device = vehicles[selectedVehicleIndex]
        } else if let first = vehicles.first {
            device = first
        } else if !wanted.isEmpty {
            // 还没有扫描结果：先用一个仅含 SN 的占位描述，后续会真正扫描。
            device = DiscoveredDevice(id: "", name: wanted, rawName: "", rssi: 0, systemConnected: false)
        } else {
            device = nil
        }

        guard let device else {
            errorMessage = "请先选择一辆车。"
            go(.vehicles)
            return
        }

        // 先查凭据再连：iOS 取不到九号数据库，没凭据的话连接必然失败，
        // 没必要让用户白等一次蓝牙握手。
        guard credentials.load(deviceKey: device.name) != nil else {
            errorMessage = "这台车还没有配对凭据。iOS 版无法读取九号出行数据库，请使用「临时密钥配对」在车上确认一次。"
            logger.error("\(device.name) 没有配对凭据，引导至临时密钥配对")
            go(.pairList)
            return
        }

        go(.connectProgress)
        busyMessage = "正在验证车辆凭据"
        logger.action("开始连接：\(device.name)")

        Task { [weak self] in
            guard let self else { return }
            do {
                // 冷启动时 vehicles 可能为空，需要先扫一次拿到 peripheral 引用。
                if self.transport == nil || self.vehicles.isEmpty {
                    let t = BleTransport()
                    t.onLog = { line in AppLogger.shared.core(line) }
                    self.transport = t
                    self.busyMessage = "正在搜索车辆"
                    let found = try await t.scanForDevices(timeout: 10)
                    self.vehicles = found
                    guard found.contains(where: { $0.name == device.name }) else {
                        throw BFGError.invalidFrame("没有扫描到车辆 \(device.name)，请打开车辆电源并关闭九号出行后重试")
                    }
                }

                guard let transport = self.transport,
                      let target = self.vehicles.first(where: { $0.name == device.name }) else {
                    throw BFGError.invalidFrame("没有扫描到车辆 \(device.name)，请打开车辆电源并关闭九号出行后重试")
                }

                self.busyMessage = "正在验证车辆凭据"
                let rawName = try await transport.connectToDevice(id: target.id)
                self.rawDeviceName = rawName

                let c = BFGClient(transport: transport,
                                  credentials: self.credentials,
                                  diag: self.diag,
                                  backups: self.backupStore)

                try await c.resumeSession(deviceKey: target.name, deviceName: rawName)
                self.client = c
                self.vehicleSn = target.name
                self.connected = true
                self.selectedVehicleIndex = self.vehicles.firstIndex { $0.name == target.name } ?? 0
                self.logger.action("会话恢复成功，SN=\(target.name)")

                await self.afterConnected()
            } catch {
                self.failConnection(error)
            }
        }
    }

    private func failConnection(_ error: Error) {
        connected = false
        client = nil
        errorMessage = "连接未完成：\(Self.describe(error))"
        logger.error("连接失败：\(error)")
        go(.home)
        modal = .error(errorMessage)
    }

    /// 连接成功后立刻读一次，进入「核对车辆信息」。
    private func afterConnected() async {
        refreshBackupDisplay()
        await readCurrent()
    }

    // MARK: - 读取

    /// HTML 的 `refresh-read`。
    func readCurrent() async {
        guard let c = client else {
            errorMessage = "尚未连接车辆。"
            return
        }
        if screen != .review { go(.connectProgress); busyMessage = "正在读取车辆参数" }
        errorMessage = ""
        logger.action("开始读取车辆参数")

        do {
            try await ensureSession(c)
            let r = try await c.execute(operation: .readOnly, deviceKey: vehicleSn)
            apply(r)
            result = nil
            go(.review)
            refreshBackupDisplay()
            logger.action("读取完成：SOC=\(r.soc)% 容量=\(r.capacity)mAh 电压=\(r.nominalVoltage)V")
        } catch {
            errorMessage = "读取失败：\(Self.describe(error))"
            logger.error("读取失败：\(error)")
            go(.home)
            modal = .error(errorMessage)
        }
    }

    /// 把 `BFGClient.Result` 翻译成界面字段。
    private func apply(_ r: BFGClient.Result) {
        lastRead = r

        let meterV = BfgProfileCatalog.nominalVoltage(r.profile)
        let meterCap = BfgProfileCatalog.expectedCore(r.profile)
        let dashV = DisVoltageConfig.nominalVoltage(r.disConfigRaw)

        soc = r.disSoc >= 0 ? "\(r.disSoc)" : (r.soc >= 0 ? "\(r.soc)" : "--")
        batteryVoltage = meterV > 0 ? "\(meterV)V" : "--"
        remainingCapacity = r.remainingMah > 0 ? Self.ahText(r.remainingMah) : "--"
        dashboardVoltage = dashV > 0 ? "\(dashV)V" : "--"
        dashboardCapacity = meterCap > 0 ? Self.ahText(meterCap) : "--"
        meterVoltage = meterV > 0 ? "\(meterV)V" : "--"
        meterCapacity = meterCap > 0 ? Self.ahText(meterCap) : "--"

        dashboardFirmware = Self.formatVersion(r.dashboardVersion)
        colorDisplayFirmware = Self.formatVersion(r.colorDisplayVersion)
        centreFirmware = Self.formatVersion(r.centreVersion)
        meterFirmware = Self.formatVersion(r.meterVersion)

        readOnlyVehicle = WriteAccessPolicy.isReadOnlySerial(vehicleSn)
        writeSupported = r.decision?.writeSupported ?? false
        dashboardWriteSupported = DashboardWritePolicy.allows(
            dashboard: r.dashboardVersion,
            colorDisplay: r.colorDisplayVersion,
            centre: r.centreVersion,
            meter: r.meterVersion
        ) && dashV > 0

        // 回填写入选择：电压以仪表为准（仪表是用户实际看到的值）。
        let authoritative = dashV > 0 ? dashV : meterV
        if authoritative > 0 {
            voltage = authoritative
            let options = BfgProfileCatalog.capacities(forVoltage: authoritative)
            if meterCap > 0, options.contains(meterCap) {
                capacityMah = meterCap
            } else if options.contains(capacityMah) == false, let first = options.first {
                capacityMah = first
            }
        }

        if dashV > 0, meterV > 0, dashV != meterV {
            logger.error("电压不一致：仪表=\(dashV)V，计量模块=\(meterV)V，按规则以仪表为准")
        }
    }

    /// 固件版本号显示成 `4.2.9` 这样的三段式。
    static func formatVersion(_ raw: Int) -> String {
        guard raw > 0 else { return "--" }
        return String(format: "%d.%d.%d", (raw >> 8) & 0xFF, (raw >> 4) & 0xFF, raw & 0x0F)
    }

    /// 掩码 SN：`9JK2••••10416`。
    var maskedSn: String {
        guard vehicleSn.count > 8 else {
            return vehicleSn.isEmpty ? "尚未选择车辆" : vehicleSn
        }
        return "\(vehicleSn.prefix(4))••••\(vehicleSn.suffix(5))"
    }

    // MARK: - 会话

    /// 复用已建立的加密会话；连接断了才重新握手。
    private func ensureSession(_ c: BFGClient) async throws {
        if let t = transport, t.hasActiveSession {
            logger.info("复用当前连接上的加密会话")
            return
        }
        if let t = transport, !t.isConnected {
            logger.action("连接已断开，尝试重新连接…")
            try await t.reconnect()
        }
        logger.action("会话不可用，重新建立（PRE_COMM + AUTH）")
        try await c.resumeSession(deviceKey: vehicleSn, deviceName: rawDeviceName)
    }

    // MARK: - 写入

    /// HTML 的 `confirm-write`。
    func requestWrite() {
        guard writeBlockedReason == nil else { return }
        modal = .writeConfirm
    }

    func showDashboardRequirements() {
        modal = .dashboardRequirements
    }

    /// HTML 的 `do-write`。
    func performWrite() {
        modal = nil
        result = nil
        errorMessage = ""
        go(.writeProgress)
        busyMessage = "正在核对并备份"

        let target = writeTarget
        let v = voltage
        let cap = capacityMah

        Task { [weak self] in
            guard let self, let c = self.client else { return }
            do {
                try await self.ensureSession(c)

                self.busyMessage = "正在写入并回读"
                let r: BFGClient.Result
                switch target {
                case .meter:
                    guard let profile = BfgProfileCatalog.profileChoices(forVoltage: v)
                        .first(where: { $0.capacity == cap })?.profile else {
                        throw BFGError.invalidArgument("\(v)V 下没有这个容量档位")
                    }
                    self.logger.action("写入计量模块：\(v)V / \(BfgProfileCatalog.capacityText(cap))，Profile=0x\(String(format: "%02X", profile))")
                    r = try await c.execute(operation: .writeProfile(UInt8(profile)), deviceKey: self.vehicleSn)
                case .dashboard:
                    self.logger.action("写入仪表盘电压配置：\(v)V")
                    r = try await c.execute(operation: .writeDisVoltage(v), deviceKey: self.vehicleSn)
                }

                self.busyMessage = "二次核对中"
                self.go(.postWriteCheck)
                self.apply(r)

                let ok = r.verified && (target == .meter ? r.afterProfile >= 0 : true)
                self.result = ok ? .success : .failure
                if ok {
                    self.lastConfirmedTarget = target == .meter
                        ? "\(v)V · \(BfgProfileCatalog.capacityText(cap))"
                        : "\(v)V（仪表盘）"
                    self.logger.action("写入完成，回读核验通过（\(r.verifyReads) 次读取）")
                } else {
                    self.errorMessage = r.writeBlockedReason ?? "写入已发送，但回读未确认生效。"
                    self.logger.error("写入未确认：\(self.errorMessage)")
                }
                self.refreshBackupDisplay()
                self.go(.review)
            } catch {
                self.result = .failure
                self.errorMessage = "\(Self.describe(error))"
                self.logger.error("写入失败：\(error)")
                self.go(.review)
            }
        }
    }

    // MARK: - 备份

    private func refreshBackupDisplay() {
        let b = backupStore.load(serial: vehicleSn)
        recentBackupValid = b?.isRestorable ?? false
        recentBackup = b.map { Self.backupLine($0) } ?? "尚未写入"
        firstBackupValid = recentBackupValid
        firstBackup = recentBackup
        backupAlternativesDiffer = false
    }

    private static func backupLine(_ b: VehicleBackup) -> String {
        "\(b.profileVoltage)V · \(BfgProfileCatalog.capacityText(b.profileCapacity)) · 仪表 \(b.disVoltage)V"
    }

    /// 恢复备份（设置页「恢复首次原参数」）。
    func restoreBackup() {
        guard let c = client, let b = backupStore.load(serial: vehicleSn) else {
            modal = .error("暂时无法恢复：没有可用的备份或未连接车辆。")
            return
        }
        guard b.isRestorable else {
            modal = .error(b.notRestorableReason ?? "备份不可用于恢复。")
            return
        }
        go(.writeProgress)
        busyMessage = "正在恢复原参数"
        logger.action("开始恢复原参数：\(b.summary)")

        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.ensureSession(c)
                let r = try await c.restore(from: b)
                self.apply(r)
                self.result = nil
                self.logger.action("恢复完成")
                self.go(.review)
            } catch {
                self.errorMessage = "恢复失败：\(Self.describe(error))"
                self.logger.error("恢复失败：\(error)")
                self.go(.settings)
                self.modal = .error(self.errorMessage)
            }
        }
    }

    // MARK: - 寄存器只读扫描

    /// 整片只读扫描（0x00–0xFF），只发读取命令，不发送任何写入。
    ///
    /// 与 Android `requestRegisterScan()` 同语义：单地址超时 650ms 记一次超时并继续，
    /// 每 16 个地址刷新一次进度，可随时取消。
    func scanRegisters(_ moduleName: String) {
        guard let c = client else {
            scanModule = moduleName
            scanReplies = 0
            scanTimeouts = 0
            go(.scanResult)
            errorMessage = "请先连接车辆，再开始只读扫描。"
            return
        }

        let module: UInt8 = moduleName == "仪表盘" ? RegisterReadPlan.dashboard : RegisterReadPlan.meter
        scanModule = moduleName
        scanReplies = 0
        scanTimeouts = 0
        scanProgress = 0
        errorMessage = ""
        scanCancelledFlag.reset()
        go(.scanProgress)
        registerScanTask?.cancel()

        registerScanTask = Task { [weak self] in
            guard let self else { return }
            do {
                try await self.ensureSession(c)
                let result = try await c.scanRegisters(
                    module: module,
                    onProgress: { done, total in
                        Task { @MainActor [weak self] in
                            self?.scanProgress = total > 0 ? Double(done) / Double(total) : 0
                        }
                    },
                    shouldCancel: { [weak self] in
                        self?.scanCancelledFlag.isSet ?? false
                    }
                )

                self.scanReplies = result.replies
                self.scanTimeouts = result.timeouts
                self.scanModule = result.moduleName
                self.errorMessage = ""
                if result.cancelled {
                    // 用户已经从进度页回了设置页，这里只记日志，不再抢回界面。
                    self.logger.action("只读扫描已取消：\(result.moduleName) 收到 \(result.replies) 个响应")
                } else {
                    self.logger.action("只读扫描完成：\(result.moduleName) 收到 \(result.replies) 个响应，\(result.timeouts) 个地址未回复")
                    // 把每个有响应的地址写进日志，便于用户导出后离线分析。
                    for (addr, value) in result.values.sorted(by: { $0.key < $1.key }) {
                        self.logger.info("  \(result.moduleName) 0x\(String(format: "%02X", addr)) = 0x\(String(format: "%04X", value))")
                    }
                    self.go(.scanResult)
                }
            } catch {
                if self.scanCancelledFlag.isSet {
                    // 取消会让正在等待的读取抛错，这不是故障，静默收尾。
                    self.logger.action("只读扫描已取消")
                    return
                }
                self.errorMessage = "扫描未完成：\(Self.describe(error))"
                self.logger.error("只读扫描失败：\(error)")
                self.go(.scanResult)
            }
        }
    }

    /// 取消正在进行的只读扫描。
    ///
    /// 只是置标志：扫描循环每读一个地址检查一次，最迟在下一个 650ms 超时后退出。
    /// 立即回到设置页，避免界面卡在进度页看不出响应。
    func cancelScan() {
        scanCancelledFlag.set()
        registerScanTask?.cancel()
        logger.action("用户取消只读扫描")
        errorMessage = ""
        go(.settings)
    }

    // MARK: - 其它动作

    func exportDiagnostic() {
        let text = logger.exportText()
        let name = "bfg-diagnostic-\(Int(Date().timeIntervalSince1970)).txt"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
            shareService.share(items: [url])
            logger.info("已打开诊断数据导出")
        } catch {
            modal = .error("导出失败：\(Self.describe(error))")
        }
    }

    func shareLog() {
        let text = logger.exportText()
        let name = "bfg-log-\(Int(Date().timeIntervalSince1970)).txt"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        if (try? text.write(to: url, atomically: true, encoding: .utf8)) != nil {
            shareService.share(items: [url])
        }
    }

    func cancelOperation() {
        logger.action("用户取消当前操作")
        busyMessage = ""
        go(connected ? .home : .home)
    }

    // 共享面板需要拿到 keyWindow，集中放一处。
    private let shareService = ShareService()
}

// MARK: - 取消标志

/// 线程安全的布尔开关。
///
/// 只读扫描的循环跑在后台任务里，每读一个地址都要问一次「要不要停」。
/// 用 `@MainActor` 属性会让每次读都切回主线程，所以这里用锁保护一个普通 Bool。
final class CancellationFlag {
    private let lock = NSLock()
    private var value = false

    var isSet: Bool {
        lock.lock()
        defer { lock.unlock() }
        return value
    }

    func set() {
        lock.lock()
        value = true
        lock.unlock()
    }

    func reset() {
        lock.lock()
        value = false
        lock.unlock()
    }
}

// MARK: - 分享面板

/// 把 `UIActivityViewController` 从视图里解耦出来。
final class ShareService {
    func share(items: [Any]) {
        DispatchQueue.main.async {
            guard let scene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive }),
                let root = scene.keyWindow?.rootViewController else { return }
            var top = root
            while let presented = top.presentedViewController { top = presented }
            let vc = UIActivityViewController(activityItems: items, applicationActivities: nil)
            vc.popoverPresentationController?.sourceView = top.view
            vc.popoverPresentationController?.sourceRect = CGRect(
                x: top.view.bounds.midX, y: top.view.bounds.midY, width: 0, height: 0)
            top.present(vc, animated: true)
        }
    }
}
