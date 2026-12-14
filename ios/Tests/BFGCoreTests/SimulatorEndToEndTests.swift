import XCTest
@testable import BFGCore
@testable import BFGSimulator

/// 模拟器端到端测试：完整跑一遍配对 → 读取 → 写入，验证加密链路和状态机。
final class SimulatorEndToEndTests: XCTestCase {
    private func makeClient(simulator: BFGVehicleSimulator) -> (BFGClient, InMemoryCredentialStore) {
        let transport = LoopbackTransport(simulator: simulator)
        let creds = InMemoryCredentialStore()
        return (BFGClient(transport: transport, credentials: creds), creds)
    }

    func testFullPairAndRead() async throws {
        let sim = BFGVehicleSimulator(name: "JB1234567890AB", serial: "JB1234567890AB")
        let (client, creds) = makeClient(simulator: sim)

        // 配对
        let sn = try await client.pair(deviceName: sim.name)
        XCTAssertEqual(sn, "JB1234567890AB")
        XCTAssertNotNil(creds.load(deviceKey: sn))

        // 只读采集
        let result = try await client.execute(operation: .readOnly, deviceKey: sn)
        XCTAssertEqual(result.serial, "JB1234567890AB")
        // 默认值自洽：profile 0x11 = index 1(10500mAh) + 电压码 1(60V)，仪表 0x52 = 60V
        XCTAssertEqual(result.profile, 0x11)
        XCTAssertEqual(result.soc, 85)
        XCTAssertEqual(result.capacity, 10500)
        XCTAssertEqual(result.nominalVoltage, 60)
        XCTAssertEqual(result.dashboardVersion, 0x0259)
        XCTAssertEqual(result.meterVersion, 0x0429)
        XCTAssertEqual(result.centreVersion, 0x05CA)
        XCTAssertEqual(result.energyWh, 720)
        // 剩余容量与 SOC 自洽：10500 × 85% = 8925
        XCTAssertEqual(result.remainingMah, 8925)
    }

    func testReadWriteProfile() async throws {
        let sim = BFGVehicleSimulator(name: "JB1234567890AB", serial: "JB1234567890AB")
        let (client, _) = makeClient(simulator: sim)

        _ = try await client.pair(deviceName: sim.name)
        let result = try await client.execute(operation: .writeProfile(0x22), deviceKey: "JB1234567890AB")

        XCTAssertTrue(result.writeCommandSent)
        XCTAssertTrue(result.writeAckSeen)
        XCTAssertEqual(sim.profile, 0x22)
        // `profile` 是写入前的值，写后重读值在 `afterProfile`
        XCTAssertEqual(result.profile, 0x11)
        XCTAssertEqual(result.afterProfile, 0x22)
        XCTAssertTrue(result.verified)
        // 0x22 = index 2 + 电压码 2(48V) → coreByIndex[2] = 18000
        XCTAssertEqual(BfgProfileCatalog.expectedCore(0x22), 18000)
    }

    func testWriteDisVoltage() async throws {
        let sim = BFGVehicleSimulator(name: "JB1234567890AB", serial: "JB1234567890AB")
        let (client, _) = makeClient(simulator: sim)

        _ = try await client.pair(deviceName: sim.name)
        // 切到 48V
        let result = try await client.execute(operation: .writeDisVoltage(48), deviceKey: "JB1234567890AB")

        XCTAssertTrue(result.writeCommandSent)
        XCTAssertTrue(result.verified)
        XCTAssertEqual(sim.disConfigRaw, 0x53)  // 48V
        XCTAssertEqual(result.disConfigRaw, 0x53)
    }

    /// 读取成功后必须自动保存原车参数备份。
    func testReadSavesBackup() async throws {
        let sim = BFGVehicleSimulator(name: "JB1234567890AB", serial: "JB1234567890AB")
        let transport = LoopbackTransport(simulator: sim)
        let creds = InMemoryCredentialStore()
        let backups = InMemoryBackupStore()
        let client = BFGClient(transport: transport, credentials: creds, backups: backups)

        _ = try await client.pair(deviceName: sim.name)
        let result = try await client.execute(operation: .readOnly, deviceKey: "JB1234567890AB")

        let saved = backups.load(serial: "JB1234567890AB")
        XCTAssertNotNil(saved)
        XCTAssertEqual(saved?.profile, 0x11)
        XCTAssertEqual(saved?.disConfigRaw, 0x52)
        XCTAssertTrue(saved?.isRestorable ?? false)
        XCTAssertEqual(saved?.profileVoltage, 60)
        XCTAssertEqual(saved?.disVoltage, 60)
        XCTAssertFalse(saved?.voltageMismatch ?? true, "默认值电压档应当自洽，不应出现不一致")
        XCTAssertEqual(saved?.profileCapacity, 10500)
        XCTAssertEqual(result.backup?.profile, 0x11)
    }

    /// 没有备份就不允许写入。
    func testWriteBlockedWithoutBackup() async throws {
        let sim = BFGVehicleSimulator(name: "JB1234567890AB", serial: "JB1234567890AB")
        // 让 DIS 配置读到无法识别的值（低半字节 0xF 不是有效电压档）→ 备份不可恢复
        sim.disConfigRaw = 0x0F
        let transport = LoopbackTransport(simulator: sim)
        let creds = InMemoryCredentialStore()
        let backups = InMemoryBackupStore()
        let client = BFGClient(transport: transport, credentials: creds, backups: backups)

        _ = try await client.pair(deviceName: sim.name)
        do {
            _ = try await client.execute(operation: .writeProfile(0x22), deviceKey: "JB1234567890AB")
            XCTFail("没有可恢复备份时应该拒绝写入")
        } catch {
            XCTAssertTrue(error is BFGError)
            // 写入指令不能发出
            XCTAssertEqual(sim.profile, 0x11)
        }
    }

    /// 厂商私有 DIS 值（0x33）也能正常备份并写入。
    func testVendorDisValueAllowsWrite() async throws {
        let sim = BFGVehicleSimulator(name: "JB1234567890AB", serial: "JB1234567890AB")
        sim.disConfigRaw = 0x33  // 48V 档，不在常见集合内
        sim.profile = 0x51       // 60V / 26000mAh
        sim.capacity = UInt16(BfgProfileCatalog.expectedCore(0x51))
        let transport = LoopbackTransport(simulator: sim)
        let creds = InMemoryCredentialStore()
        let backups = InMemoryBackupStore()
        let client = BFGClient(transport: transport, credentials: creds, backups: backups)

        _ = try await client.pair(deviceName: sim.name)
        let r = try await client.execute(operation: .readOnly, deviceKey: "JB1234567890AB")
        XCTAssertTrue(r.backup?.isRestorable ?? false, "0x33 应该能建立备份")

        let saved = backups.load(serial: "JB1234567890AB")
        XCTAssertNotNil(saved)
        XCTAssertEqual(saved?.disConfigRaw, 0x33)
    }

    /// 恢复：把写坏的参数写回原值。
    func testRestoreFromBackup() async throws {
        let sim = BFGVehicleSimulator(name: "JB1234567890AB", serial: "JB1234567890AB")
        let transport = LoopbackTransport(simulator: sim)
        let creds = InMemoryCredentialStore()
        let backups = InMemoryBackupStore()
        let client = BFGClient(transport: transport, credentials: creds, backups: backups)

        _ = try await client.pair(deviceName: sim.name)

        // 1. 先读一次，建立备份（原值 0x11 / 0x52）
        _ = try await client.execute(operation: .readOnly, deviceKey: "JB1234567890AB")
        guard let backup = backups.load(serial: "JB1234567890AB") else {
            return XCTFail("应已保存备份")
        }

        // 2. 改成别的档位
        _ = try await client.execute(operation: .writeProfile(0x22), deviceKey: "JB1234567890AB")
        XCTAssertEqual(sim.profile, 0x22)

        // 3. 用备份恢复
        let restored = try await client.restore(from: backup)
        XCTAssertEqual(sim.profile, 0x11)
        XCTAssertEqual(sim.disConfigRaw, 0x52)
        XCTAssertTrue(restored.verified)
    }

    /// 恢复只写原始字节，不做电压换算（保留高半字节）。
    func testWriteDisRawPreservesHighNibble() async throws {
        let sim = BFGVehicleSimulator(name: "JB1234567890AB", serial: "JB1234567890AB")
        sim.disConfigRaw = 0xC2  // 60V，高半字节 C
        let transport = LoopbackTransport(simulator: sim)
        let creds = InMemoryCredentialStore()
        let backups = InMemoryBackupStore()
        let client = BFGClient(transport: transport, credentials: creds, backups: backups)

        _ = try await client.pair(deviceName: sim.name)
        _ = try await client.execute(operation: .readOnly, deviceKey: "JB1234567890AB")

        let r = try await client.writeDisRaw(0xC3, sn: "JB1234567890AB")
        XCTAssertTrue(r.verified)
        XCTAssertEqual(sim.disConfigRaw, 0xC3)
    }

    func testReadOnlySerialBlocksWrite() async throws {
        // N 开头序列号只读：策略层直接拦截
        XCTAssertTrue(WriteAccessPolicy.isReadOnlySerial("N1234567890123"))
        XCTAssertTrue(WriteAccessPolicy.isReadOnlySerial(" n1234567890123 "))
        XCTAssertFalse(WriteAccessPolicy.isReadOnlySerial("JB1234567890AB"))
        XCTAssertFalse(WriteAccessPolicy.isReadOnlySerial(""))

        // 模拟器本身用 N 开头 SN，写入应被拦截
        let sim = BFGVehicleSimulator(name: "N1234567890ABC", serial: "N1234567890ABC")
        let transport = LoopbackTransport(simulator: sim)
        let client = BFGClient(transport: transport,
                               credentials: InMemoryCredentialStore(),
                               backups: InMemoryBackupStore())
        let sn = try await client.pair(deviceName: sim.name)
        do {
            _ = try await client.execute(operation: .writeProfile(0x22), deviceKey: sn)
            XCTFail("N 开头序列号写入应被拦截")
        } catch BFGError.writeBlocked {
            // 预期
        }
    }

    func testPairUsesSerialFromPreComm() async throws {
        // 蓝牙名与 serial 不同时，PRE_COMM 返回的是 serial，
        // 客户端随后用该 serial 完成 AUTH，因此配对应当成功。
        let sim = BFGVehicleSimulator(name: "JB1234567890AB", serial: "XX1234567890AB")
        let transport = LoopbackTransport(simulator: sim)
        let creds = InMemoryCredentialStore()
        let client = BFGClient(transport: transport, credentials: creds)

        let sn = try await client.pair(deviceName: sim.name)
        XCTAssertEqual(sn, "XX1234567890AB", "配对后应拿到 PRE_COMM 返回的 serial")
        XCTAssertNotNil(creds.load(deviceKey: sn))
    }

    func testResumeSessionAfterPair() async throws {
        let sim = BFGVehicleSimulator(name: "JB1234567890AB", serial: "JB1234567890AB")
        let (client, creds) = makeClient(simulator: sim)

        // 第一次配对
        let sn = try await client.pair(deviceName: sim.name)
        XCTAssertEqual(sn, "JB1234567890AB")

        // 用凭据恢复会话（免按键重连）
        try await client.resumeSession(deviceKey: sn, deviceName: sim.name)
        let result = try await client.execute(operation: .readOnly, deviceKey: sn)
        XCTAssertEqual(result.soc, 85)
    }

    func testCommunicationModeStandard() async throws {
        let sim = BFGVehicleSimulator(name: "JB1234567890AB", serial: "JB1234567890AB")
        let (client, _) = makeClient(simulator: sim)

        _ = try await client.pair(deviceName: sim.name)
        let result = try await client.execute(operation: .readOnly, deviceKey: "JB1234567890AB")

        // 60V / 10500mAh 与 Profile 表一致 → 标准模式
        //
        // 这条用例同时覆盖一个关键回归：常规读取**不能**把自身容量
        // 当作「兼容扫描证据」填进 scannedCapacity，否则正常车会被
        // 误判成兼容模式。
        XCTAssertEqual(result.decision?.mode, .standard)
        XCTAssertTrue(result.decision?.writeSupported ?? false)
        XCTAssertEqual(result.scannedCapacity, -1, "未触发扫描时 scannedCapacity 必须保持 -1")
    }

    func testDiagnosticRecorderLogs() async throws {
        let sim = BFGVehicleSimulator(name: "JB1234567890AB", serial: "JB1234567890AB")
        let transport = LoopbackTransport(simulator: sim)
        let creds = InMemoryCredentialStore()
        let diag = DiagnosticRecorder()
        let client = BFGClient(transport: transport, credentials: creds, diag: diag)

        _ = try await client.pair(deviceName: sim.name)
        _ = try await client.execute(operation: .readOnly, deviceKey: "JB1234567890AB")

        XCTAssertGreaterThan(diag.count, 0)
        let snapshot = diag.snapshot()
        XCTAssertTrue(snapshot.contains("PRE_COMM"))
        XCTAssertTrue(snapshot.contains("SOC"))
    }

    func testSimulatorLog() async throws {
        let sim = BFGVehicleSimulator(name: "JB1234567890AB", serial: "JB1234567890AB")
        let (client, _) = makeClient(simulator: sim)

        _ = try await client.pair(deviceName: sim.name)
        _ = try await client.execute(operation: .readOnly, deviceKey: "JB1234567890AB")

        XCTAssertFalse(sim.log.isEmpty)
        XCTAssertTrue(sim.log.contains("车辆：收到 PRE_COMM"))
    }
}
