import SwiftUI
import BFGCore

/// 主界面。
///
/// 结构严格对齐 Android 实际的 `bfg-calibration-flow.html`：
/// 顶部标题栏 + 可滚动内容 + 底部三 tab，流程页走 header 的返回按钮。
///
/// 每个 screen 对应 HTML 里的一个 template 函数：
/// `homeTemplate` / `vehiclesTemplate` / `settingsTemplate` / `vehicleListTemplate` /
/// `readyTemplate` / `progressTemplate` / `reviewTemplate` / `writeTemplate` /
/// `writeProgressTemplate` / `postWriteCheckTemplate` / `scanTemplate`。
struct ContentView: View {
    @StateObject private var session = BFGSession()
    @StateObject private var logger = AppLogger.shared
    @State private var showLog = false

    var body: some View {
        ZStack {
            NBTheme.bg.ignoresSafeArea()

            VStack(spacing: 0) {
                NBHeader(
                    title: headerTitle,
                    subtitle: headerSubtitle,
                    showsBack: showsBack,
                    onBack: { session.back() },
                    onSettings: showsBack ? nil : { session.showTab(.settings) }
                )

                ScrollView {
                    VStack(spacing: 0) {
                        page
                    }
                    .padding(.horizontal, NBTheme.pageH)
                    .padding(.top, NBTheme.pageTop)
                    .padding(.bottom, NBTheme.pageBottom)
                }
                .scrollDismissesKeyboard(.interactively)

                if let tab = bottomTab {
                    NBBottomNav(active: tab) { session.showTab($0) }
                }
            }

            if let modal = session.modal {
                modalView(modal)
                    .id(modal.id)
            }
        }
        .tint(NBTheme.accent)
        .sheet(isPresented: $showLog) { logSheet }
    }

    // MARK: - 标题栏

    private var headerTitle: String {
        switch session.screen {
        case .home: return "BFG 电量校准"
        case .vehicles: return "车辆管理"
        case .settings: return "设置"
        case .pairList: return "选择车辆"
        case .pairReady: return "准备配对"
        case .connectReady: return "准备连接"
        case .pairProgress: return "正在配对"
        case .connectProgress: return "正在连接"
        case .review: return "核对车辆信息"
        case .write: return "参数写入"
        case .writeProgress: return "正在写入并回读"
        case .postWriteCheck: return "正在核对写入结果"
        case .scanProgress: return "正在只读扫描"
        case .scanResult: return "扫描结果"
        }
    }

    private var headerSubtitle: String {
        switch session.screen {
        case .home: return "连接、核对，再进行参数写入"
        case .vehicles: return "核对完整序列号后再连接"
        case .settings: return "数据来源与软件说明"
        case .pairList: return "核对序列号后再继续"
        case .pairReady: return "需要在车上按键确认"
        case .connectReady: return "使用已有凭据进行认证"
        case .pairProgress, .connectProgress: return session.maskedSn
        case .review: return "确认数据无误后再写入"
        case .write: return "\(session.maskedSn) · 当前 \(session.meterVoltage) / \(session.meterCapacity)"
        case .writeProgress: return "\(session.maskedSn) · \(session.voltage)V"
        case .postWriteCheck: return session.maskedSn
        case .scanProgress, .scanResult: return session.scanModule.isEmpty ? "车辆寄存器" : session.scanModule
        }
    }

    private var showsBack: Bool {
        switch session.screen {
        case .home, .vehicles, .settings: return false
        default: return true
        }
    }

    private var bottomTab: NBTab? {
        switch session.screen {
        case .home: return .home
        case .vehicles, .pairList, .review: return .vehicles
        case .settings: return .settings
        default: return nil
        }
    }

    // MARK: - 页面

    @ViewBuilder
    private var page: some View {
        switch session.screen {
        case .home: homePage
        case .vehicles: vehiclesPage
        case .settings: settingsPage
        case .pairList: pairListPage
        case .pairReady: readyPage(pairing: true)
        case .connectReady: readyPage(pairing: false)
        case .pairProgress: progressPage(pairing: true)
        case .connectProgress: progressPage(pairing: false)
        case .review: reviewPage
        case .write: writePage
        case .writeProgress: writeProgressPage
        case .postWriteCheck: postWriteCheckPage
        case .scanProgress: scanPage(progress: true)
        case .scanResult: scanPage(progress: false)
        }
    }

    // MARK: - 首页（homeTemplate）

    private var homePage: some View {
        VStack(spacing: 0) {
            // 当前车辆
            NBCard {
                HStack(spacing: 13) {
                    iconTile("bicycle")
                    VStack(alignment: .leading, spacing: 3) {
                        Text("当前车辆")
                            .font(.system(size: 12))
                            .foregroundColor(NBTheme.muted)
                        Text(session.vehicleSn.isEmpty ? "尚未选择车辆" : session.vehicleSn)
                            .font(.system(size: 17, weight: .medium))
                            .foregroundColor(NBTheme.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Text(session.vehicleModel.isEmpty ? "核对序列号确认车型再连接" : session.vehicleModel)
                            .font(.system(size: 12))
                            .foregroundColor(NBTheme.muted)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    NBBadge(text: session.connected ? "已连接" : "待连接",
                            icon: session.connected ? "checkmark.shield" : "shield")
                }
            }

            // 九号出行（iOS 如实标注不支持）
            NBCard {
                VStack(spacing: 0) {
                    HStack(spacing: 13) {
                        iconTile("iphone")
                        VStack(alignment: .leading, spacing: 3) {
                            Text("九号出行")
                                .font(.system(size: 12))
                                .foregroundColor(NBTheme.muted)
                            Text("iOS 不支持")
                                .font(.system(size: 17, weight: .medium))
                                .foregroundColor(NBTheme.text)
                            Text("无法导入 APK，也无法 Root 读取")
                                .font(.system(size: 12))
                                .foregroundColor(NBTheme.muted)
                                .lineLimit(2)
                        }
                        Spacer(minLength: 0)
                        NBBadge(text: "不适用", icon: "nosign",
                                tint: NBTheme.warning, fill: NBTheme.warningBg)
                    }

                    HStack(spacing: 9) {
                        NBSecondaryButton(title: "导入 APK", enabled: false) {
                            session.present(.importApk)
                        }
                        NBPrimaryButton(title: "临时密钥配对") {
                            session.scanForVehicles()
                        }
                    }
                    .padding(.top, 13)

                    NBAlert(kind: .warning, text: session.platformNote)
                        .padding(.top, 12)
                }
            }
            .padding(.top, 18)

            // 开始使用
            NBSection {
                NBSectionHead(title: "开始使用", note: "请选择一种连接方式")
                VStack(spacing: 12) {
                    NBActionCard(
                        title: "连接车辆",
                        detail: "使用已有凭据连接，成功后核对车辆信息",
                        icon: "dot.radiowaves.right",
                        primary: true
                    ) {
                        session.startConnect()
                    }
                    NBActionCard(
                        title: "临时密钥配对",
                        detail: "在车上确认；彻底结束应用后需重新配对",
                        icon: "key"
                    ) {
                        session.scanForVehicles()
                    }
                }
                NBAlert(kind: .info,
                        text: "普通连接遇到认证无回复时，可选择临时密钥配对，不会自动覆盖原凭据。")
                    .padding(.top, 14)
            }

            // 日志入口（Android 在设置里，这里保留一个不打扰的入口）
            NBSection {
                NBSecondaryButton(title: "查看运行日志") { showLog = true }
            }
        }
    }

    private func iconTile(_ systemName: String) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(NBTheme.surface2)
                .frame(width: 48, height: 48)
            Image(systemName: systemName)
                .font(.system(size: 20))
                .foregroundColor(NBTheme.accent)
        }
    }

    // MARK: - 车辆（vehiclesTemplate）

    private var vehiclesPage: some View {
        VStack(spacing: 0) {
            NBSectionHead(title: "我的车辆", note: "\(session.vehicles.count) 台")

            if session.vehicles.isEmpty {
                NBCard {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("尚未找到车辆")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundColor(NBTheme.text)
                        Text("iOS 版通过临时密钥配对获取车辆，配对后车辆会出现在这里。")
                            .font(.system(size: 12))
                            .foregroundColor(NBTheme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            } else {
                VStack(spacing: 10) {
                    ForEach(Array(session.vehicles.enumerated()), id: \.element.id) { index, device in
                        NBListItem(
                            title: device.name,
                            detail: device.systemConnected ? "系统蓝牙已连接" : "广播中 · RSSI \(device.rssi)",
                            leadingIcon: "bicycle",
                            trailing: index == session.selectedVehicleIndex ? "当前" : nil
                        ) {
                            session.selectVehicle(at: index)
                        }
                    }
                }
            }

            NBSecondaryButton(title: "重新读取车辆") {
                session.scanForVehicles()
            }
            .padding(.top, 18)
        }
    }

    // MARK: - 设置（settingsTemplate）

    private var settingsPage: some View {
        VStack(spacing: 0) {
            // 数据读取方式
            VStack(spacing: 0) {
                NBSectionHead(title: "数据读取方式")
                VStack(spacing: 11) {
                    NBModeOption(
                        title: "导入九号出行 APK",
                        detail: "Android 版在独立环境登录后读取车辆数据。iOS 沙箱不允许，不可用。",
                        selected: false,
                        enabled: false
                    ) { }
                    NBModeOption(
                        title: "Root 读取本机",
                        detail: "Android 版直接读取原机数据。iOS 无此能力，不可用。",
                        selected: false,
                        enabled: false
                    ) { }
                    NBModeOption(
                        title: "临时密钥配对",
                        detail: "在车上按键确认建立配对，凭据保存到钥匙串。iOS 唯一可用的取凭据方式。",
                        selected: true
                    ) {
                        session.scanForVehicles()
                    }
                }
            }

            // 备份与恢复
            NBCard {
                VStack(alignment: .leading, spacing: 0) {
                    NBSectionHead(title: "参数备份与恢复", note: nil)

                    NBLabeled(label: "当前车辆", value: session.maskedSn)
                    NBLabeled(label: "首次原参数", value: session.firstBackup)
                        .padding(.top, 12)
                    NBLabeled(label: "最近一次写入前参数", value: session.recentBackup)
                        .padding(.top, 12)
                    NBLabeled(label: "最近已确认的写入目标", value: session.lastConfirmedTarget)
                        .padding(.top, 12)

                    Text("写入前快照保存的是写入前的旧参数，不是这次选择的目标。恢复前会重新连接、读取并核对；备份不保证硬件异常后一定可以恢复。")
                        .font(.system(size: 12))
                        .foregroundColor(NBTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 12)

                    NBSecondaryButton(title: "恢复首次原参数",
                                      enabled: session.recentBackupValid) {
                        session.restoreBackup()
                    }
                    .padding(.top, 12)
                }
            }
            .padding(.top, 18)

            // 维护与说明
            NBSection {
                NBSectionHead(title: "维护与说明")
                VStack(spacing: 10) {
                    NBListItem(title: "导出最近一次诊断",
                               detail: "仅在需要排查连接问题时使用",
                               leadingIcon: "square.and.arrow.up") {
                        session.exportDiagnostic()
                    }
                    NBListItem(title: "关于与使用声明",
                               detail: "版本 \(appVersion)",
                               leadingIcon: "info.circle") {
                        session.present(.license)
                    }
                    NBListItem(title: "清空已导入九号出行数据",
                               detail: "iOS 不涉及，无可清空数据",
                               leadingIcon: "trash",
                               enabled: false) { }
                }
            }

            // 寄存器只读扫描
            NBCard {
                VStack(alignment: .leading, spacing: 0) {
                    NBSectionHead(title: "寄存器只读扫描", note: nil)
                    Text("逐地址读取 0x00–0xFF 并记录响应，只发送读取命令，不发送任何写入。整片扫描可能耗时数分钟，请保持车辆开机并靠近手机，随时可以取消。")
                        .font(.system(size: 12))
                        .foregroundColor(NBTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)

                    NBSecondaryButton(title: "扫描仪表盘寄存器",
                                      enabled: session.connected) {
                        session.scanRegisters("仪表盘")
                    }
                    .padding(.top, 12)
                    NBSecondaryButton(title: "扫描计量模块寄存器",
                                      enabled: session.connected) {
                        session.scanRegisters("计量模块")
                    }
                    .padding(.top, 10)

                    if !session.connected {
                        Text("请先连接车辆，连接后才能开始扫描。")
                            .font(.system(size: 12))
                            .foregroundColor(NBTheme.warning)
                            .padding(.top, 10)
                    }
                }
            }
            .padding(.top, 18)
        }
    }

    private var appVersion: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        return b.isEmpty ? v : "\(v) (\(b))"
    }

    // MARK: - 选择车辆（vehicleListTemplate）

    private var pairListPage: some View {
        VStack(spacing: 0) {
            NBAlert(kind: .warning, text: "仅配对本人拥有或已获授权的车辆。")

            if session.pairScanning {
                NBCard {
                    HStack(spacing: 14) {
                        NBProgressRing(size: 28)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("正在搜索附近车辆")
                                .font(.system(size: 17, weight: .medium))
                                .foregroundColor(NBTheme.text)
                            Text("约 \(session.pairScanSeconds) 秒后结束 · 已找到 \(session.vehicles.count) 台")
                                .font(.system(size: 12))
                                .foregroundColor(NBTheme.muted)
                        }
                        Spacer(minLength: 0)
                    }
                }
                .padding(.top, 18)
            }

            if !session.errorMessage.isEmpty, !session.pairScanning {
                NBAlert(kind: .danger, text: session.errorMessage)
                    .padding(.top, 18)
            }

            NBSection {
                NBSectionHead(title: "附近车辆", note: "已找到 \(session.vehicles.count) 台")

                if session.vehicles.isEmpty && !session.pairScanning {
                    NBCard {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("没有发现车辆")
                                .font(.system(size: 17, weight: .medium))
                                .foregroundColor(NBTheme.text)
                            Text("1. 打开车辆电源，靠近 1 米内\n2. 关闭「九号出行」，它可能占着车辆\n3. 到系统蓝牙里断开车辆\n4. 回来重新扫描")
                                .font(.system(size: 12))
                                .foregroundColor(NBTheme.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                } else {
                    VStack(spacing: 10) {
                        ForEach(Array(session.vehicles.enumerated()), id: \.element.id) { index, device in
                            NBListItem(
                                title: device.name,
                                detail: device.systemConnected ? "系统蓝牙已连接" : "RSSI \(device.rssi)",
                                leadingIcon: "bicycle"
                            ) {
                                session.selectForPairing(at: index)
                            }
                        }
                    }
                }
            }

            NBSecondaryButton(title: "重新扫描") {
                session.scanForVehicles()
            }
            .padding(.top, 18)
        }
    }

    // MARK: - 准备连接 / 准备配对（readyTemplate）

    private func readyPage(pairing: Bool) -> some View {
        VStack(spacing: 0) {
            if !session.errorMessage.isEmpty {
                NBAlert(kind: .danger, text: session.errorMessage)
            }

            ZStack {
                Circle()
                    .fill(NBTheme.successBg)
                    .frame(width: 70, height: 70)
                Image(systemName: pairing ? "key" : "dot.radiowaves.left")
                    .font(.system(size: 26))
                    .foregroundColor(NBTheme.success)
            }
            .padding(.top, 12)
            .padding(.bottom, 18)

            VStack(spacing: 7) {
                Text("车辆已准备好")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundColor(NBTheme.text)
                Text("请最后核对车辆信息，再发起\(pairing ? "配对" : "连接")。")
                    .font(.system(size: 13))
                    .foregroundColor(NBTheme.muted)
                    .multilineTextAlignment(.center)
            }

            NBCard {
                NBInfoList {
                    NBInfoRow(label: "车辆序列号", value: session.vehicleSn)
                    NBInfoRow(label: "车辆状态", value: "已开机")
                    NBInfoRow(label: "连接方式",
                              value: pairing ? "车端确认配对" : "已有凭据认证",
                              last: true)
                }
            }
            .padding(.top, 18)

            if pairing {
                NBAlert(kind: .warning,
                        text: "密钥只在本次运行期间有效；彻底结束应用后需重新配对。九号出行可能也需要再次配对。")
                    .padding(.top, 18)
            }

            NBSection {
                NBPrimaryButton(title: pairing ? "发起配对" : "发起连接") {
                    session.beginConnection()
                }
                NBSecondaryButton(title: "取消") {
                    session.go(.home)
                }
                .padding(.top, 10)
            }
        }
    }

    // MARK: - 连接进度（progressTemplate）

    private func progressPage(pairing: Bool) -> some View {
        VStack(spacing: 0) {
            NBProgressRing()
                .padding(.top, 34)
                .padding(.bottom, 20)

            VStack(spacing: 7) {
                Text(session.busyMessage.isEmpty
                     ? (pairing ? "请在车上按键确认" : "正在验证车辆凭据")
                     : session.busyMessage)
                    .font(.system(size: 22, weight: .medium))
                    .foregroundColor(NBTheme.text)
                    .multilineTextAlignment(.center)
                Text(pairing ? "保持车辆开启，确认后会自动读取车辆信息。"
                             : "请勿切换到其他蓝牙应用。")
                    .font(.system(size: 13))
                    .foregroundColor(NBTheme.muted)
                    .multilineTextAlignment(.center)
            }

            NBCard {
                NBInfoList {
                    NBInfoRow(label: "车辆", value: session.vehicleSn)
                    NBInfoRow(label: "当前步骤",
                              value: pairing ? "等待车端确认" : "安全认证",
                              last: true)
                }
            }
            .padding(.top, 18)

            NBSecondaryButton(title: "取消") {
                session.cancelOperation()
            }
            .padding(.top, 18)
        }
    }

    // MARK: - 核对（reviewTemplate）

    private var reviewPage: some View {
        VStack(spacing: 0) {
            if let result = session.result {
                NBAlert(
                    kind: result == .success ? .success : .danger,
                    text: result == .success
                        ? "写入并回读成功\n\(session.writeTarget == .dashboard ? "仪表盘电压配置已回读。断电后是否保持，请重启车辆再确认。" : "计量模块电压与容量已更新，车辆断电重启后可能恢复。")"
                        : "本次写入未确认\n\(session.errorMessage.isEmpty ? "请重新连接读取当前数据，再决定是否重试。" : session.errorMessage)"
                )
                .padding(.bottom, 18)
            }

            if !session.errorMessage.isEmpty, session.result == nil {
                NBAlert(kind: .danger, text: session.errorMessage)
            }

            NBCard {
                VStack(spacing: 0) {
                    HStack(spacing: 13) {
                        iconTile("bicycle")
                        VStack(alignment: .leading, spacing: 3) {
                            Text(session.maskedSn)
                                .font(.system(size: 17, weight: .medium))
                                .foregroundColor(NBTheme.text)
                            Text(session.connected ? "蓝牙已连接" : "未连接")
                                .font(.system(size: 12))
                                .foregroundColor(NBTheme.muted)
                        }
                        Spacer(minLength: 0)
                        NBBadge(text: "已连接", icon: "checkmark.shield")
                    }

                    HStack(spacing: 8) {
                        NBMetric(label: "当前电量", value: "\(session.soc)%")
                        NBMetric(label: "电池电压", value: session.batteryVoltage)
                        NBMetric(label: "剩余容量", value: session.remainingCapacity)
                    }
                    .padding(.top, 18)
                }
            }

            NBSection {
                NBSectionHead(title: "校准配置", note: "当前读取结果")

                HStack(spacing: 0) {
                    compareColumn(title: "仪表盘",
                                  voltage: session.dashboardVoltage,
                                  capacity: session.dashboardCapacity)
                    Rectangle().fill(NBTheme.line).frame(width: 1)
                    compareColumn(title: "计量模块",
                                  voltage: session.meterVoltage,
                                  capacity: session.meterCapacity)
                }
                .padding(.horizontal, 0)
                .background(NBTheme.surface)
                .clipShape(RoundedRectangle(cornerRadius: NBTheme.radius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: NBTheme.radius, style: .continuous)
                        .stroke(NBTheme.line, lineWidth: 1)
                )
            }

            NBCard {
                NBInfoList {
                    NBInfoRow(label: "仪表控制器", value: session.dashboardFirmware)
                    NBInfoRow(label: "彩屏仪表", value: session.colorDisplayFirmware)
                    NBInfoRow(label: "中控", value: session.centreFirmware)
                    NBInfoRow(label: "计量模块", value: session.meterFirmware, last: true)
                }
            }
            .padding(.top, 18)

            NBAlert(kind: .warning,
                    text: "本页读取结果仅供参考，请核对车辆实际配置；不能仅凭本页数据判断电池或车辆状态。")
                .padding(.top, 18)

            NBSection {
                NBPrimaryButton(title: session.result == nil ? "进入参数写入" : "再次写入") {
                    session.go(.write)
                }
                NBSecondaryButton(title: "重新读取当前数据") {
                    Task { await session.readCurrent() }
                }
                .padding(.top, 10)
            }
        }
    }

    private func compareColumn(title: String, voltage: String, capacity: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 12))
                .foregroundColor(NBTheme.muted)
            compareRow("校准电压", voltage)
            compareRow("校准容量", capacity)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(15)
    }

    private func compareRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 13))
                .foregroundColor(NBTheme.muted)
            Spacer(minLength: 8)
            Text(value)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(NBTheme.text)
        }
        .padding(.top, 8)
    }

    // MARK: - 参数写入（writeTemplate）

    private var writePage: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                NBSectionHead(title: "选择写入位置", note: "作用范围不同")
                VStack(spacing: 11) {
                    NBModeOption(
                        title: "仪表盘电压写入",
                        detail: "只写入仪表盘电压配置；需要四项固件版本全部匹配。",
                        tag: "持久配置·高风险",
                        tagForeground: NBTheme.warning,
                        tagBackground: NBTheme.warningBg,
                        selected: session.writeTarget == .dashboard
                    ) {
                        session.setWriteTarget(.dashboard)
                    }
                    NBModeOption(
                        title: "计量模块参数写入",
                        detail: "写入电压与容量，断电重启后可能恢复原值。",
                        tag: "临时生效",
                        tagForeground: NBTheme.success,
                        tagBackground: NBTheme.successBg,
                        selected: session.writeTarget == .meter
                    ) {
                        session.setWriteTarget(.meter)
                    }
                }
            }

            NBSection {
                NBSectionHead(title: "选择目标电压", note: "48V / 60V / 72V")
                NBVoltagePicker(voltages: [48, 60, 72], selected: session.voltage) {
                    session.setVoltage($0)
                }
            }

            NBSection {
                NBSectionHead(title: "选择目标容量",
                              note: session.writeTarget == .dashboard ? "仪表盘容量暂不可写" : "从小到大排列")
                NBCapacityPicker(
                    options: session.capacityOptions,
                    selected: session.capacityMah,
                    enabled: session.writeTarget == .meter
                ) {
                    session.setCapacity($0)
                }
            }

            NBCard {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("即将写入")
                            .font(.system(size: 12))
                            .foregroundColor(NBTheme.muted)
                        Text(summaryFrom + " → " + summaryTo)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(NBTheme.text)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.right")
                        .foregroundColor(NBTheme.accent)
                }
            }
            .padding(.top, 18)

            NBAlert(
                kind: session.writeTarget == .dashboard ? .warning : .success,
                text: session.writeTarget == .dashboard
                    ? "仪表盘配置可能在断电后持续生效，已有计量模块损坏案例。写入前会再次显示完整风险说明。"
                    : "计量模块电压与容量写入后会回读，车辆断电重启后可能恢复原配置。"
            )
            .padding(.top, 18)

            if let why = session.writeBlockedReason {
                NBAlert(kind: .danger, text: why)
                    .padding(.top, 18)

                if session.writeTarget == .dashboard, !session.readOnlyVehicle {
                    NBSecondaryButton(title: "查看不支持原因") {
                        session.showDashboardRequirements()
                    }
                    .padding(.top, 10)
                }
            }

            NBSection {
                NBPrimaryButton(
                    title: session.writeBlockedReason == nil ? "核对并写入" : "当前不可写入",
                    enabled: session.writeBlockedReason == nil
                ) {
                    session.requestWrite()
                }
            }
        }
    }

    private var summaryFrom: String {
        session.writeTarget == .dashboard
            ? session.dashboardVoltage
            : "\(session.meterVoltage) · \(session.meterCapacity)"
    }

    private var summaryTo: String {
        session.writeTarget == .dashboard
            ? "\(session.voltage)V"
            : "\(session.voltage)V · \(session.capacityText)"
    }

    // MARK: - 写入进度（writeProgressTemplate）

    private var writeProgressPage: some View {
        VStack(spacing: 0) {
            NBProgressRing()
                .padding(.top, 34)
                .padding(.bottom, 20)

            VStack(spacing: 7) {
                Text("请保持车辆开启")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundColor(NBTheme.text)
                Text("先重新读取并备份原参数，备份成功后才会写入"
                     + (session.writeTarget == .dashboard ? "仪表盘电压配置" : "计量模块电压与容量配置") + "。")
                    .font(.system(size: 13))
                    .foregroundColor(NBTheme.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            NBCard {
                NBInfoList {
                    NBInfoRow(label: "写入位置", value: session.writeTarget.label)
                    NBInfoRow(label: "目标电压", value: "\(session.voltage)V")
                    if session.writeTarget == .meter {
                        NBInfoRow(label: "目标容量", value: session.capacityText)
                    }
                    NBInfoRow(label: "当前步骤",
                              value: session.busyMessage.isEmpty ? "等待安全回读" : session.busyMessage,
                              last: true)
                }
            }
            .padding(.top, 18)
        }
    }

    // MARK: - 写后核对（postWriteCheckTemplate）

    private var postWriteCheckPage: some View {
        VStack(spacing: 0) {
            NBProgressRing()
                .padding(.top, 34)
                .padding(.bottom, 20)

            VStack(spacing: 7) {
                Text("二次核对中，请稍等")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundColor(NBTheme.text)
                Text("车辆可能需要约 5 秒更新参数。正在等待并重新读取实际配置，请保持车辆开机。")
                    .font(.system(size: 13))
                    .foregroundColor(NBTheme.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - 扫描（scanTemplate）

    private func scanPage(progress: Bool) -> some View {
        VStack(spacing: 0) {
            if progress {
                NBProgressRing()
                    .padding(.top, 34)
                    .padding(.bottom, 20)
            } else {
                ZStack {
                    Circle()
                        .fill(session.errorMessage.isEmpty ? NBTheme.successBg : NBTheme.warningBg)
                        .frame(width: 70, height: 70)
                    Image(systemName: session.errorMessage.isEmpty
                          ? "checkmark.circle" : "exclamationmark.triangle")
                        .font(.system(size: 28))
                        .foregroundColor(session.errorMessage.isEmpty ? NBTheme.success : NBTheme.warning)
                }
                .padding(.top, 12)
                .padding(.bottom, 18)
            }

            VStack(spacing: 7) {
                Text(progress ? "正在只读扫描 \(session.scanModule)"
                              : (session.errorMessage.isEmpty ? "只读扫描完成" : "扫描未完成"))
                    .font(.system(size: 22, weight: .medium))
                    .foregroundColor(NBTheme.text)
                    .multilineTextAlignment(.center)

                if progress {
                    Text("\(Int(session.scanProgress * 100))% · 仅发送读取命令，请保持车辆开机并靠近手机。")
                        .font(.system(size: 13))
                        .foregroundColor(NBTheme.muted)
                        .multilineTextAlignment(.center)
                } else {
                    Text(session.errorMessage.isEmpty
                         ? "收到 \(session.scanReplies) 个寄存器响应，\(session.scanTimeouts) 个地址未回复。请导出本次日志留存。"
                         : session.errorMessage)
                        .font(.system(size: 13))
                        .foregroundColor(NBTheme.muted)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if progress {
                // 进度条比旋转圈更能说明「扫到哪了」。
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(NBTheme.line).frame(height: 8)
                        Capsule()
                            .fill(NBTheme.accent)
                            .frame(width: max(8, geo.size.width * session.scanProgress), height: 8)
                    }
                }
                .frame(height: 8)
                .padding(.top, 18)
            }

            NBSection {
                NBPrimaryButton(title: progress ? "取消扫描" : "导出扫描日志") {
                    if progress {
                        session.cancelScan()
                    } else {
                        session.exportDiagnostic()
                    }
                }
                if !progress {
                    NBSecondaryButton(title: "返回设置") {
                        session.go(.settings)
                    }
                    .padding(.top, 10)
                }
            }
        }
    }

    // MARK: - 弹层

    @ViewBuilder
    private func modalView(_ modal: BFGSession.Modal) -> some View {
        switch modal {
        case .wake: wakeModal
        case .writeConfirm: writeConfirmModal
        case .dashboardRequirements: dashboardRequirementsModal
        case .importApk: importApkModal
        case .loginNinebot: loginModal
        case .missingVehicle: missingVehicleModal
        case .license: licenseModal
        case .clearConfirm: missingVehicleModal
        case .error(let message): errorModal(message)
        }
    }

    private var wakeModal: some View {
        let pairing = session.screen == .pairReady || session.selectedPairIndex != nil
        return NBModal(onDismiss: { session.dismissModal() }) {
            VStack(alignment: .leading, spacing: 0) {
                NBModalHeader(icon: "power", title: "请先将车辆开机",
                              detail: "保持车辆在手机附近，并关闭其他正在连接车辆的应用或手机。",
                              kind: .info)
                NBCard {
                    NBInfoList {
                        NBInfoRow(label: "车辆", value: session.vehicleSn.isEmpty ? "尚未选择车辆" : session.vehicleSn)
                        NBInfoRow(label: "下一步", value: pairing ? "发起配对" : "发起连接", last: true)
                    }
                }
                .padding(.top, 14)

                NBSecondaryButton(title: "取消") { session.dismissModal() }
                    .padding(.top, 20)
                NBPrimaryButton(title: "车辆已开机") { session.confirmWake() }
                    .padding(.top, 10)
            }
        }
    }

    private var writeConfirmModal: some View {
        let dash = session.writeTarget == .dashboard
        return NBModal(onDismiss: { session.dismissModal() }) {
            VStack(alignment: .leading, spacing: 0) {
                NBModalHeader(
                    icon: dash ? "exclamationmark.shield" : "arrow.counterclockwise",
                    title: "确认写入 \(session.voltage)V" + (dash ? "" : " · \(session.capacityText)"),
                    detail: dash
                        ? "先重新读取并自动备份原参数，再阅读高风险说明并二次确认。备份不保证能够恢复。"
                        : "先重新读取并自动备份原参数，再阅读临时写入风险提醒。断电重启后参数可能恢复。",
                    kind: dash ? .danger : .warning
                )

                NBCard {
                    NBInfoList {
                        NBInfoRow(label: "车辆", value: session.maskedSn)
                        NBInfoRow(label: "写入位置", value: session.writeTarget.label)
                        NBInfoRow(label: "参数变化",
                                  value: summaryFrom + " → " + summaryTo,
                                  last: true)
                    }
                }
                .padding(.top, 14)
                .background(NBTheme.surface3)

                NBSecondaryButton(title: "取消") { session.dismissModal() }
                    .padding(.top, 20)
                NBPrimaryButton(title: "确认写入") { session.performWrite() }
                    .padding(.top, 10)
            }
        }
    }

    private var dashboardRequirementsModal: some View {
        NBModal(onDismiss: { session.dismissModal() }) {
            VStack(alignment: .leading, spacing: 0) {
                NBModalHeader(
                    icon: "exclamationmark.shield",
                    title: "当前不可写入仪表盘",
                    detail: "四项固件须全部匹配，且仪表电压配置须读取成功。不满足时工具不会发送仪表盘写入命令。",
                    kind: .danger
                )

                VStack(spacing: 0) {
                    ForEach(Array(session.dashboardRequirementRows.enumerated()), id: \.offset) { i, row in
                        VStack(spacing: 0) {
                            HStack(spacing: 8) {
                                Text(row.name)
                                    .font(.system(size: 12))
                                    .foregroundColor(NBTheme.muted)
                                Spacer(minLength: 0)
                                Text("需 \(row.expected)")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(NBTheme.text)
                                Text("当前 \(row.actual)")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(row.matched ? NBTheme.success : NBTheme.danger)
                            }
                            .padding(12)
                            if i < session.dashboardRequirementRows.count - 1 {
                                Rectangle().fill(NBTheme.line).frame(height: 1)
                            }
                        }
                    }
                }
                .background(NBTheme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(NBTheme.line, lineWidth: 1)
                )
                .padding(.top, 16)

                Text("仪表当前电压：\(session.dashboardVoltage)。计量模块临时写入有独立的读取与风险确认条件。")
                    .font(.system(size: 13))
                    .foregroundColor(NBTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)

                NBSecondaryButton(title: "返回") { session.dismissModal() }
                    .padding(.top, 20)
                NBPrimaryButton(title: "重新读取") {
                    session.dismissModal()
                    Task { await session.readCurrent() }
                }
                .padding(.top, 10)
            }
        }
    }

    private var importApkModal: some View {
        NBModal(onDismiss: { session.dismissModal() }) {
            VStack(alignment: .leading, spacing: 0) {
                NBModalHeader(
                    icon: "shippingbox",
                    title: "iOS 版不支持导入 APK",
                    detail: "导入九号出行 APK 依赖 Android 的安装包解析与独立运行环境，iOS 系统不允许应用读取他人安装包。",
                    kind: .warning
                )
                NBSecondaryButton(title: "取消") { session.dismissModal() }
                    .padding(.top, 20)
                NBPrimaryButton(title: "改用临时密钥配对") {
                    session.dismissModal()
                    session.scanForVehicles()
                }
                .padding(.top, 10)
            }
        }
    }

    private var loginModal: some View {
        NBModal(onDismiss: { session.dismissModal() }) {
            VStack(alignment: .leading, spacing: 0) {
                NBModalHeader(
                    icon: "person.crop.circle.badge.xmark",
                    title: "iOS 版不提供账号登录",
                    detail: "九号出行的账号登录与车辆数据库读写只在 Android 版可用。iOS 版通过临时密钥配对直接与车辆建立凭据。",
                    kind: .warning
                )
                NBSecondaryButton(title: "取消") { session.dismissModal() }
                    .padding(.top, 20)
                NBPrimaryButton(title: "临时密钥配对") {
                    session.dismissModal()
                    session.scanForVehicles()
                }
                .padding(.top, 10)
            }
        }
    }

    private var missingVehicleModal: some View {
        NBModal(onDismiss: { session.dismissModal() }) {
            VStack(alignment: .leading, spacing: 0) {
                NBModalHeader(
                    icon: "bicycle",
                    title: "还没有可连接的车辆",
                    detail: "iOS 版无法读取九号出行数据库，请先做一次临时密钥配对，之后就能用「连接车辆」直接连。",
                    kind: .info
                )
                NBSecondaryButton(title: "返回") { session.dismissModal() }
                    .padding(.top, 20)
                NBPrimaryButton(title: "临时密钥配对") {
                    session.dismissModal()
                    session.scanForVehicles()
                }
                .padding(.top, 10)
            }
        }
    }

    private var licenseModal: some View {
        NBModal(onDismiss: { session.dismissModal() }) {
            VStack(alignment: .leading, spacing: 0) {
                NBModalHeader(
                    icon: "doc.text",
                    title: "BFG电量校准使用声明",
                    detail: "本软件是第三方个人开发工具，与九号官方无关。\n\n本软件永久免费，仅供个人使用。请仅用于本人拥有或获授权的车辆。",
                    kind: .info
                )
                NBAlert(kind: .danger,
                        text: "禁止：收费出售、打包倒卖或冒充官方售后工具。如有人收费出售，请勿付款，并通过官方发布渠道获取。")
                    .padding(.top, 14)
                NBCard {
                    NBInfoList {
                        NBInfoRow(label: "用户数据", value: "仅保存在本机沙箱内")
                        NBInfoRow(label: "版本", value: appVersion)
                        NBInfoRow(label: "软件性质", value: "永久免费第三方工具", last: true)
                    }
                }
                .padding(.top, 14)

                NBSecondaryButton(title: "关闭") { session.dismissModal() }
                    .padding(.top, 20)
            }
        }
    }

    private func errorModal(_ message: String) -> some View {
        NBModal(onDismiss: { session.dismissModal() }) {
            VStack(alignment: .leading, spacing: 0) {
                NBModalHeader(icon: "xmark.circle",
                              title: "操作未完成",
                              detail: message,
                              kind: .danger)
                NBPrimaryButton(title: "我知道了") { session.dismissModal() }
                    .padding(.top, 20)
            }
        }
    }

    // MARK: - 日志

    private var logSheet: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(logger.snapshot) { line in
                        Text("[\(line.timeText)] \(line.message)")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundColor(color(for: line.level))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(12)
            }
            .navigationTitle("运行日志")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { showLog = false }
                }
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("导出") { session.shareLog() }
                }
            }
        }
    }

    private func color(for level: AppLogger.LogLine.Level) -> Color {
        switch level {
        case .info: return NBTheme.muted
        case .action: return NBTheme.text
        case .error: return NBTheme.danger
        case .core: return NBTheme.accent
        }
    }
}

// MARK: - onChange 兼容

extension View {
    /// iOS 16 兼容的 onChange：只把**新值**回调出去。
    ///
    /// 两个 SwiftUI API 版本互斥，这就是为什么要包一层：
    /// - `onChange(of:perform:)`：iOS 14+，但 iOS 17 SDK 起标记 deprecated
    /// - `onChange(of:initial:_:)`：iOS 17.0+，部署目标 16.0 时直接写会编译失败
    @ViewBuilder
    func onChangeCompat<V: Equatable>(of value: V,
                                      perform action: @escaping (V) -> Void) -> some View {
        if #available(iOS 17.0, *) {
            self.onChange(of: value) { _, newValue in
                action(newValue)
            }
        } else {
            self.onChange(of: value, perform: action)
        }
    }
}
