import XCTest
@testable import BFGCore

/// Profile 表和策略层测试（与 Android 原版逐项比对）。
final class PolicyTests: XCTestCase {
    // MARK: - BfgProfileCatalog

    func testProfileCatalogExpectedCore() {
        // Profile 编码：高 4 位 = 容量 index，低 4 位 = 电压码（0=72V, 1=60V, 2=48V）
        // coreByIndex = [20000, 10500, 18000, 36000, 10500, 26000, 14000, 38000,
        //                13000, 22000, 39000, 45000, 46000, 55000, 52000, 18000]
        XCTAssertEqual(BfgProfileCatalog.expectedCore(0x00), 20000)  // index 0, 72V
        XCTAssertEqual(BfgProfileCatalog.expectedCore(0x10), 10500)  // index 1, 72V
        XCTAssertEqual(BfgProfileCatalog.expectedCore(0x11), 10500)  // index 1, 60V
        XCTAssertEqual(BfgProfileCatalog.expectedCore(0x12), 10500)  // index 1, 48V
        XCTAssertEqual(BfgProfileCatalog.expectedCore(0x21), 18000)  // index 2, 60V
        XCTAssertEqual(BfgProfileCatalog.expectedCore(0x22), 18000)  // index 2, 48V
        XCTAssertEqual(BfgProfileCatalog.expectedCore(0x51), 26000)  // index 5, 60V
    }

    func testProfileCatalogException() {
        // index 5 + voltageCode 2 是已确认的例外
        XCTAssertEqual(BfgProfileCatalog.expectedCore(0x52), 24500)
    }

    func testProfileCatalogInvalidVoltage() {
        XCTAssertEqual(BfgProfileCatalog.expectedCore(0x03), -1)  // voltageCode 3 无效
    }

    func testProfileCatalogNominalVoltage() {
        XCTAssertEqual(BfgProfileCatalog.nominalVoltage(0x10), 72)
        XCTAssertEqual(BfgProfileCatalog.nominalVoltage(0x11), 60)
        XCTAssertEqual(BfgProfileCatalog.nominalVoltage(0x12), 48)
        XCTAssertEqual(BfgProfileCatalog.nominalVoltage(0x13), -1)
    }

    // MARK: - CapacityCompatibilityResolver

    func testCapacityResolverPlausible() {
        XCTAssertTrue(CapacityCompatibilityResolver.isPlausible(10500))
        XCTAssertTrue(CapacityCompatibilityResolver.isPlausible(26000))
        XCTAssertFalse(CapacityCompatibilityResolver.isPlausible(100))
        XCTAssertFalse(CapacityCompatibilityResolver.isPlausible(200000))
    }

    func testCapacityResolverAgreement() {
        // 0x0E 和 0x0F 稳定一致
        let readings: [[Int]] = [
            [26000, 26000, 26000],  // 0x0E
            [26000, 26000, 26000],  // 0x0F
            [-1, -1, -1],           // 0x1A
            [-1, -1, -1],           // 0x1C
            [-1, -1, -1],           // 0x1E
        ]
        let result = CapacityCompatibilityResolver.resolve(expectedCapacity: -1, readings: readings)
        XCTAssertEqual(result.selectedCapacity, 26000)
        XCTAssertEqual(result.selectedRegister, 0x0E)
        XCTAssertEqual(result.reason, "0x0E与0x0F稳定一致")
    }

    func testCapacityResolverProfileMatch() {
        let readings: [[Int]] = [
            [10500, 10500, 10500],  // 0x0E
            [-1, -1, -1],           // 0x0F
            [-1, -1, -1],           // 0x1A
            [10500, 10500, 10500],  // 0x1C
            [-1, -1, -1],           // 0x1E
        ]
        let result = CapacityCompatibilityResolver.resolve(expectedCapacity: 10500, readings: readings)
        XCTAssertEqual(result.selectedCapacity, 10500)
        XCTAssertEqual(result.selectedRegister, 0x0E)
    }

    func testCapacityResolverNoStable() {
        let readings: [[Int]] = [
            [-1, -1, -1],
            [-1, -1, -1],
            [-1, -1, -1],
            [-1, -1, -1],
            [-1, -1, -1],
        ]
        let result = CapacityCompatibilityResolver.resolve(expectedCapacity: -1, readings: readings)
        XCTAssertEqual(result.selectedCapacity, -1)
    }

    // MARK: - CommunicationModeResolver

    /// 对齐 Android `CommunicationModeResolverTest.standardReadbackUsesRawBfgData`。
    ///
    /// 关键：没做兼容扫描时 scannedCapacity 必须是 -1。
    /// 兼容分支排在标准分支之前，若把「合理的常规容量」当扫描证据传进来，
    /// 正常车也会被判成兼容模式。
    func testModeResolverStandard() {
        let decision = CommunicationModeResolver.resolve(
            profile: 0x51, bfgSoc: 99, bfgCapacity: 26000,
            disSoc: 99, disVoltage: 6660, dashboardVersion: 0x0259,
            bfgVersion: 0x0429, scannedCapacity: -1
        )
        XCTAssertEqual(decision.mode, .standard)
        XCTAssertEqual(decision.resolvedSoc, 99)
        XCTAssertEqual(decision.resolvedCapacity, 26000)
        XCTAssertTrue(decision.writeSupported)
    }

    /// 对齐 Android `firmware286WithNormalCapacityUsesSameStandardWritePath`：
    /// 计量固件虽未验证，但容量正常时仍走标准写入路径。
    func testModeResolverStandardWithKnownCapacity() {
        let decision = CommunicationModeResolver.resolve(
            profile: 0x50, bfgSoc: 99, bfgCapacity: 26000,
            disSoc: 99, disVoltage: 7576, dashboardVersion: 0x0432,
            bfgVersion: 0x0286, scannedCapacity: -1
        )
        XCTAssertEqual(decision.mode, .standard)
        XCTAssertEqual(decision.resolvedCapacity, 26000)
        XCTAssertTrue(decision.writeSupported)
    }

    func testModeResolverCapacityScanCompat() {
        // 常规容量读到 0（与 Profile 表 10500 不符），但重复扫描找到稳定合理值
        let decision = CommunicationModeResolver.resolve(
            profile: 0x12, bfgSoc: 85, bfgCapacity: 0,
            disSoc: 85, disVoltage: 60, dashboardVersion: 0x0259,
            bfgVersion: 0x0429, scannedCapacity: 10500
        )
        XCTAssertEqual(decision.mode, .capacityScanCompat)
        XCTAssertTrue(decision.writeSupported)
    }

    func testModeResolverUnsupported() {
        let decision = CommunicationModeResolver.resolve(
            profile: 0x12, bfgSoc: 85, bfgCapacity: 0,
            disSoc: 85, disVoltage: 60, dashboardVersion: 0x0259,
            bfgVersion: 0x0429, scannedCapacity: -1
        )
        XCTAssertEqual(decision.mode, .unsupported)
        XCTAssertFalse(decision.writeSupported)
    }

    func testModeResolverLabels() {
        XCTAssertEqual(CommunicationModeResolver.Mode.standard.label, "标准完整回读")
        XCTAssertEqual(CommunicationModeResolver.Mode.capacityScanCompat.label, "兼容模式")
        XCTAssertEqual(CommunicationModeResolver.Mode.unsupported.label, "未验证通信组合")
    }

    // MARK: - DashboardVoltageResolver

    func testDashboardVoltageResolver() {
        // 720 Wh / 12000 mAh = 60V
        let reading = DashboardVoltageResolver.resolve(energyWh: 720, remainingCapacityMah: 12000)
        XCTAssertEqual(reading.nominalVoltage, 60)
        XCTAssertTrue(reading.isKnown)
    }

    func testDashboardVoltageResolver72V() {
        // 864 Wh / 12000 mAh = 72V
        let reading = DashboardVoltageResolver.resolve(energyWh: 864, remainingCapacityMah: 12000)
        XCTAssertEqual(reading.nominalVoltage, 72)
    }

    func testDashboardVoltageResolverOutOfRange() {
        let reading = DashboardVoltageResolver.resolve(energyWh: 720, remainingCapacityMah: 100)
        XCTAssertFalse(reading.isKnown)
    }

    // MARK: - DashboardWritePolicy

    func testDashboardWritePolicyAllows() {
        XCTAssertTrue(DashboardWritePolicy.allows(dashboard: 0x0259, colorDisplay: 0x0155,
                                                  centre: 0x05CA, meter: 0x0429))
    }

    func testDashboardWritePolicyBlocks() {
        XCTAssertFalse(DashboardWritePolicy.allows(dashboard: 0x0259, colorDisplay: 0x0155,
                                                   centre: 0x05CA, meter: 0x9999))
    }

    // MARK: - DisVoltageConfig

    func testDisVoltageConfigNominal() {
        XCTAssertEqual(DisVoltageConfig.nominalVoltage(0x51), 72)
        XCTAssertEqual(DisVoltageConfig.nominalVoltage(0x52), 60)
        XCTAssertEqual(DisVoltageConfig.nominalVoltage(0x53), 48)
        XCTAssertEqual(DisVoltageConfig.nominalVoltage(0x50), -1)
    }

    func testDisVoltageConfigTarget() throws {
        let target = try DisVoltageConfig.target(currentRaw: 0x52, voltage: 48)
        XCTAssertEqual(target, 0x53)
    }

    func testDisVoltageConfigTargetInvalidCurrent() {
        XCTAssertThrowsError(try DisVoltageConfig.target(currentRaw: 0x50, voltage: 48))
    }

    func testDisVoltageConfigRequiresExtraWarning() {
        XCTAssertTrue(DisVoltageConfig.requiresExtraWarning(currentRaw: 0x50, targetRaw: 0x53))
        XCTAssertFalse(DisVoltageConfig.requiresExtraWarning(currentRaw: 0x52, targetRaw: 0x53))
    }

    // MARK: - WriteAccessPolicy

    func testWriteAccessPolicyReadOnlySerial() {
        XCTAssertTrue(WriteAccessPolicy.isReadOnlySerial("N1234567890ABC"))
        XCTAssertFalse(WriteAccessPolicy.isReadOnlySerial("B1234567890ABC"))
        XCTAssertFalse(WriteAccessPolicy.isReadOnlySerial(nil))
    }

    func testWriteAccessPolicyMeterWarning() {
        XCTAssertFalse(WriteAccessPolicy.needsMeterCompatibilityWarning(0x0286))
        XCTAssertFalse(WriteAccessPolicy.needsMeterCompatibilityWarning(0x0429))
        XCTAssertTrue(WriteAccessPolicy.needsMeterCompatibilityWarning(0x9999))
    }

    // MARK: - PostWriteCheckPolicy

    func testPostWriteCheckPolicy() {
        XCTAssertTrue(PostWriteCheckPolicy.targetMatches(actualProfile: 0x22, expectedProfile: 0x22,
                                                          actualDisRaw: -1, expectedDisRaw: -1))
        XCTAssertTrue(PostWriteCheckPolicy.capacityPending(soc: 85, remainingCapacityRaw: 0))
        XCTAssertTrue(PostWriteCheckPolicy.shouldRetry(readsCompleted: 0, targetMatches: false, capacityPending: false))
        XCTAssertFalse(PostWriteCheckPolicy.shouldRetry(readsCompleted: 3, targetMatches: false, capacityPending: false))
    }

    // MARK: - TimedRiskGate

    func testTimedRiskGate() {
        XCTAssertFalse(TimedRiskGate.canProceed(elapsed: 10, readyAt: 30, checked: true))
        XCTAssertTrue(TimedRiskGate.canProceed(elapsed: 30, readyAt: 30, checked: true))
        XCTAssertFalse(TimedRiskGate.canProceed(elapsed: 60, readyAt: 30, checked: false))
    }

    // MARK: - AuthRepairOffer

    func testAuthRepairOffer() {
        XCTAssertTrue(AuthRepairOffer.isAuthTimeout("AUTH无回复"))
        XCTAssertFalse(AuthRepairOffer.isAuthTimeout("蓝牙断开"))
        XCTAssertTrue(AuthRepairOffer.hasExactVehicleIdentity(mac: "AA:BB:CC:DD:EE:FF", serial: "JB1234567890AB"))
        XCTAssertFalse(AuthRepairOffer.hasExactVehicleIdentity(mac: "invalid", serial: "JB1234567890AB"))
    }

    // MARK: - DeviceRecord

    func testDeviceRecordEffectiveSn() {
        let record = DeviceRecord(id: 1, mac: "AA:BB:CC:DD:EE:FF", sn: "JB1234567890AB",
                                  name: "", deviceType: "", password16: [UInt8](repeating: 0, count: 16),
                                  source: "test")
        XCTAssertEqual(record.effectiveSn, "JB1234567890AB")
    }

    func testDeviceRecordSnFromName() {
        let record = DeviceRecord(id: 1, mac: "", sn: "", name: "JB1234567890AB",
                                  deviceType: "", password16: [UInt8](repeating: 0, count: 16),
                                  source: "test")
        XCTAssertEqual(record.effectiveSn, "JB1234567890AB")
    }

    func testDeviceRecordWipe() {
        var record = DeviceRecord(id: 1, mac: "", sn: "JB1234567890AB", name: "",
                                  deviceType: "", password16: [UInt8](repeating: 0xAB, count: 16),
                                  source: "test")
        record.wipe()
        XCTAssertEqual(record.password16, [UInt8](repeating: 0, count: 16))
    }

    // MARK: - RegisterReadPlan

    func testRegisterReadPlanLength() {
        XCTAssertEqual(RegisterReadPlan.length(module: RegisterReadPlan.meter, index: 0x00), 1)
        XCTAssertEqual(RegisterReadPlan.length(module: RegisterReadPlan.meter, index: 0x02), 1)
        XCTAssertEqual(RegisterReadPlan.length(module: RegisterReadPlan.meter, index: 0x1C), 2)
        XCTAssertEqual(RegisterReadPlan.length(module: RegisterReadPlan.dashboard, index: 0x92), 2)
    }

    func testRegisterReadPlanRequest() {
        let req = RegisterReadPlan.request(module: RegisterReadPlan.meter, index: 0x1C)
        XCTAssertEqual(req, Hex.decode("5AA5013E10011C02"))
    }
}

/// 凭据存储测试。
final class PairingCredentialStoreTests: XCTestCase {
    func testInMemoryStoreSaveLoad() {
        let store = InMemoryCredentialStore()
        let pwd = [UInt8](repeating: 0xAB, count: 32)
        XCTAssertTrue(store.save(deviceKey: "JB1234567890AB", serial: "JB1234567890AB", password32: pwd))
        XCTAssertEqual(store.load(deviceKey: "JB1234567890AB"), pwd)
    }

    func testInMemoryStoreInvalidSerial() {
        let store = InMemoryCredentialStore()
        XCTAssertFalse(store.save(deviceKey: "test", serial: "short", password32: [UInt8](repeating: 0, count: 32)))
    }

    func testInMemoryStoreInvalidPassword() {
        let store = InMemoryCredentialStore()
        XCTAssertFalse(store.save(deviceKey: "JB1234567890AB", serial: "JB1234567890AB", password32: [UInt8](repeating: 0, count: 16)))
    }

    func testInMemoryStoreDelete() {
        let store = InMemoryCredentialStore()
        store.save(deviceKey: "JB1234567890AB", serial: "JB1234567890AB", password32: [UInt8](repeating: 0, count: 32))
        store.delete(deviceKey: "JB1234567890AB")
        XCTAssertNil(store.load(deviceKey: "JB1234567890AB"))
    }
}
