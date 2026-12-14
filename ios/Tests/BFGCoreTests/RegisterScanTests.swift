import XCTest
@testable import BFGCore
@testable import BFGSimulator

/// 寄存器只读扫描测试。
///
/// 语义对齐 Android `BfgBleClient.requestRegisterScan()`：
/// - 遍历 0x00–0xFF 全部 256 个地址
/// - 每个地址按 `RegisterReadPlan.length` 读 1 或 2 字节
/// - 无应答算超时，不中断扫描
/// - 只发读取命令，绝不发送写入
final class RegisterScanTests: XCTestCase {
    private func makeClient(simulator: BFGVehicleSimulator) -> BFGClient {
        let transport = LoopbackTransport(simulator: simulator)
        return BFGClient(transport: transport,
                         credentials: InMemoryCredentialStore(),
                         backups: InMemoryBackupStore())
    }

    /// 扫描必须覆盖全部 256 个地址，且只读。
    func testScanCoversWholeAddressSpace() async throws {
        let sim = BFGVehicleSimulator(name: "JB1234567890AB", serial: "JB1234567890AB")
        let client = makeClient(simulator: sim)
        _ = try await client.pair(deviceName: sim.name)

        // 只有 0x1C 有应答，其余地址全部超时，进程要能跑完而不是卡住。
        var seen: [UInt8] = []
        let result = try await client.scanRegisters(
            module: RegisterReadPlan.meter,
            onProgress: { done, _ in seen.append(UInt8(clamping: done)) },
            shouldCancel: { false },
            timeoutSeconds: 0.05,
            interReadDelaySeconds: 0
        )

        XCTAssertEqual(result.replies + result.timeouts, 256, "必须遍历全部 256 个地址")
        XCTAssertTrue(result.values.keys.contains(0x1C), "0x1C 有应答，应被记录")
        XCTAssertFalse(result.cancelled)
    }

    /// 有应答的地址必须记录原始值。
    func testScanRecordsValues() async throws {
        let sim = BFGVehicleSimulator(name: "JB1234567890AB", serial: "JB1234567890AB")
        sim.capacity = 26000
        let client = makeClient(simulator: sim)
        _ = try await client.pair(deviceName: sim.name)

        let result = try await client.scanRegisters(
            module: RegisterReadPlan.meter,
            shouldCancel: { false },
            timeoutSeconds: 0.05,
            interReadDelaySeconds: 0
        )

        XCTAssertEqual(result.values[0x1C], 26000, "0x1C 应读到满容量")
        XCTAssertEqual(result.values[0x00], Int(sim.profile), "0x00 应读到 Profile")
        XCTAssertGreaterThan(result.replies, 0)
    }

    /// 取消后要尽快停下，而不是扫完 256 个地址。
    func testScanHonoursCancellation() async throws {
        let sim = BFGVehicleSimulator(name: "JB1234567890AB", serial: "JB1234567890AB")
        let client = makeClient(simulator: sim)
        _ = try await client.pair(deviceName: sim.name)

        var polls = 0
        let result = try await client.scanRegisters(
            module: RegisterReadPlan.meter,
            shouldCancel: {
                polls += 1
                return polls > 4
            },
            timeoutSeconds: 0.02,
            interReadDelaySeconds: 0
        )

        XCTAssertTrue(result.cancelled, "取消标志应被识别")
        XCTAssertLessThan(result.replies + result.timeouts, 256, "取消后不应扫完全部地址")
    }

    /// 不支持的模块必须直接报错，不能静默返回空结果。
    func testUnsupportedModuleThrows() async throws {
        let sim = BFGVehicleSimulator(name: "JB1234567890AB", serial: "JB1234567890AB")
        let client = makeClient(simulator: sim)
        _ = try await client.pair(deviceName: sim.name)

        do {
            _ = try await client.scanRegisters(module: 0x02, timeoutSeconds: 0.02)
            XCTFail("不支持的模块应当抛错")
        } catch let e as BFGError {
            if case .invalidArgument = e { return }
            XCTFail("错误类型不对：\(e)")
        }
    }

    /// 扫描不能改动车辆任何参数。
    func testScanDoesNotWrite() async throws {
        let sim = BFGVehicleSimulator(name: "JB1234567890AB", serial: "JB1234567890AB")
        let before = sim.profile
        let beforeDis = sim.disConfigRaw
        let client = makeClient(simulator: sim)
        _ = try await client.pair(deviceName: sim.name)

        _ = try await client.scanRegisters(
            module: RegisterReadPlan.meter,
            timeoutSeconds: 0.02,
            interReadDelaySeconds: 0
        )

        XCTAssertEqual(sim.profile, before, "扫描不得改动 Profile")
        XCTAssertEqual(sim.disConfigRaw, beforeDis, "扫描不得改动仪表配置")
        XCTAssertFalse(sim.log.contains { $0.contains("写入") }, "扫描期间不应出现任何写入日志")
    }
}
