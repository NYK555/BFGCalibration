import SwiftUI

/// 九号工具界面主题。
///
/// 色值、圆角、间距全部来自 Android 端实际显示的
/// `app/src/main/assets/bfg-calibration-flow.html`（`#bfg-ui-prototype` 的 CSS 变量）。
/// Android 首页/操作页走的是这个 HTML 原型，而不是 `page_ninebot_*.xml`，
/// 所以 iOS 要复刻的是这一套，而不是那套原生布局。
enum NBTheme {

    // MARK: - 颜色（对齐 CSS 变量 --nb-*）

    /// --nb-bg: #f4f7fb
    static let bg = Color(hex: 0xF4F7FB)
    /// --nb-surface: #ffffff
    static let surface = Color(hex: 0xFFFFFF)
    /// --nb-surface-2: #eef4fd
    static let surface2 = Color(hex: 0xEEF4FD)
    /// --nb-surface-3: #f8fafc
    static let surface3 = Color(hex: 0xF8FAFC)
    /// --nb-text: #12213c
    static let text = Color(hex: 0x12213C)
    /// --nb-muted: #64748b
    static let muted = Color(hex: 0x64748B)
    /// --nb-line: #dce5f0
    static let line = Color(hex: 0xDCE5F0)
    /// --nb-accent: #2f7cf6
    static let accent = Color(hex: 0x2F7CF6)

    /// --nb-success: #149a62 / --nb-success-bg: #e9f8f1
    static let success = Color(hex: 0x149A62)
    static let successBg = Color(hex: 0xE9F8F1)
    /// --nb-warning: #bd6b0b / --nb-warning-bg: #fff5e6
    static let warning = Color(hex: 0xBD6B0B)
    static let warningBg = Color(hex: 0xFFF5E6)
    /// --nb-danger: #d44747 / --nb-danger-bg: #fff0f0
    static let danger = Color(hex: 0xD44747)
    static let dangerBg = Color(hex: 0xFFF0F0)

    /// 主色按钮的禁用底色（CSS `.nb-primary:disabled { background: #aeb9ca }`）。
    static let disabledFill = Color(hex: 0xAEB9CA)

    // MARK: - 尺寸

    /// --nb-radius: 22px
    static let radius: CGFloat = 22
    static let radiusLarge: CGFloat = 25
    static let radiusMedium: CGFloat = 18
    static let radiusSmall: CGFloat = 15

    /// .nb-content { padding: 8px 18px 20px }
    static let pageH: CGFloat = 18
    static let pageTop: CGFloat = 8
    static let pageBottom: CGFloat = 20

    /// .nb-card { padding: 16px }
    static let cardPadding: CGFloat = 16
    /// .nb-section { margin-top: 18px }
    static let sectionGap: CGFloat = 18

    /// 主按钮最小高度
    static let controlHeight: CGFloat = 52
}

// MARK: - 十六进制颜色

extension Color {
    /// 由 0xRRGGBB 构造，避免散落 `Color(red:green:blue:)` 的浮点噪音。
    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }
}

// MARK: - 卡片

/// `.nb-card`：白底、1px 描边、22px 圆角、无阴影。
struct NBCard<Content: View>: View {
    var padding: CGFloat = NBTheme.cardPadding
    var background: Color = NBTheme.surface
    var border: Color = NBTheme.line
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: NBTheme.radius, style: .continuous)
                    .fill(background)
            )
            .overlay(
                RoundedRectangle(cornerRadius: NBTheme.radius, style: .continuous)
                    .stroke(border, lineWidth: 1)
            )
    }
}

// MARK: - 文本

/// `.nb-section-head`：标题 + 右侧说明。
struct NBSectionHead: View {
    let title: String
    var note: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(NBTheme.text)
            Spacer(minLength: 0)
            if let note {
                Text(note)
                    .font(.system(size: 12))
                    .foregroundColor(NBTheme.muted)
            }
        }
        .padding(.horizontal, 2)
        .padding(.bottom, 10)
    }
}

/// `.nb-label` / `.nb-value` 组合。
struct NBLabeled: View {
    let label: String
    let value: String
    var valueSize: CGFloat = 17

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 12))
                .foregroundColor(NBTheme.muted)
            Text(value)
                .font(.system(size: valueSize, weight: .medium))
                .foregroundColor(NBTheme.text)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// `.nb-info-list` 的一行：左说明、右值，底部细分隔线。
struct NBInfoRow: View {
    let label: String
    let value: String
    var valueColor: Color = NBTheme.text
    var last = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 14) {
                Text(label)
                    .font(.system(size: 13))
                    .foregroundColor(NBTheme.muted)
                Spacer(minLength: 0)
                Text(value)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(valueColor)
                    .multilineTextAlignment(.trailing)
            }
            .padding(.vertical, 11)

            if !last {
                Rectangle()
                    .fill(NBTheme.line)
                    .frame(height: 1)
            }
        }
    }
}

/// 卡片里的 info 列表容器。
struct NBInfoList<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(spacing: 0) { content() }
    }
}

// MARK: - 徽章

/// `.nb-badge`：胶囊、success 配色。
struct NBBadge: View {
    let text: String
    var icon: String?
    var tint: Color = NBTheme.success
    var fill: Color = NBTheme.successBg

    var body: some View {
        HStack(spacing: 5) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
            }
            Text(text)
                .font(.system(size: 12))
        }
        .foregroundColor(tint)
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(Capsule().fill(fill))
        .fixedSize()
    }
}

// MARK: - 提示条

enum NBAlertKind {
    case success, warning, danger, info

    var color: Color {
        switch self {
        case .success: return NBTheme.success
        case .warning: return NBTheme.warning
        case .danger: return NBTheme.danger
        case .info: return NBTheme.muted
        }
    }

    var background: Color {
        switch self {
        case .success: return NBTheme.successBg
        case .warning: return NBTheme.warningBg
        case .danger: return NBTheme.dangerBg
        case .info: return NBTheme.surface2
        }
    }

    var icon: String {
        switch self {
        case .success: return "checkmark.circle"
        case .warning: return "exclamationmark.triangle"
        case .danger: return "xmark.circle"
        case .info: return "info.circle"
        }
    }
}

/// `.nb-alert` / `.nb-tip`
struct NBAlert: View {
    let kind: NBAlertKind
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            Image(systemName: kind.icon)
                .font(.system(size: 15, weight: .regular))
                .padding(.top, 1)
            Text(text)
                .font(.system(size: 13))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundColor(kind.color)
        .padding(13)
        .background(
            RoundedRectangle(cornerRadius: kind == .info ? 16 : 17, style: .continuous)
                .fill(kind.background)
        )
    }
}

// MARK: - 按钮

/// `.nb-primary`：蓝底白字、52px、17px 圆角。
struct NBPrimaryButton: View {
    let title: String
    var icon: String?
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if let icon {
                    Image(systemName: icon).font(.system(size: 15, weight: .medium))
                }
                Text(title).font(.system(size: 16, weight: .medium))
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: NBTheme.controlHeight)
            .foregroundColor(.white)
            .background(
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .fill(enabled ? NBTheme.accent : NBTheme.disabledFill)
            )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

/// `.nb-secondary`：白底描边、深色字。
struct NBSecondaryButton: View {
    let title: String
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 16, weight: .medium))
                .frame(maxWidth: .infinity)
                .frame(minHeight: NBTheme.controlHeight)
                .foregroundColor(NBTheme.text)
                .background(
                    RoundedRectangle(cornerRadius: 17, style: .continuous)
                        .fill(NBTheme.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 17, style: .continuous)
                        .stroke(NBTheme.line, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
    }
}

// MARK: - 大动作卡

/// `.nb-action`：首页的两个入口按钮（「连接车辆」实心蓝 / 「临时密钥配对」白底）。
struct NBActionCard: View {
    let title: String
    let detail: String
    let icon: String
    var primary = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: NBTheme.radiusSmall, style: .continuous)
                        .fill(primary ? Color.white.opacity(0.16) : NBTheme.accent.opacity(0.12))
                        .frame(width: 46, height: 46)
                    Image(systemName: icon)
                        .font(.system(size: 19, weight: .regular))
                        .foregroundColor(primary ? .white : NBTheme.accent)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(size: 17, weight: .medium))
                        .foregroundColor(primary ? .white : NBTheme.text)
                    Text(detail)
                        .font(.system(size: 12))
                        .foregroundColor(primary ? Color.white.opacity(0.76) : NBTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(primary ? .white : NBTheme.muted)
            }
            .padding(16)
            .frame(minHeight: 94)
            .background(
                RoundedRectangle(cornerRadius: NBTheme.radius, style: .continuous)
                    .fill(primary ? NBTheme.accent : NBTheme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: NBTheme.radius, style: .continuous)
                    .stroke(primary ? Color.clear : NBTheme.line, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 列表项

/// `.nb-list-item`：用于附近车辆、维护说明等。
struct NBListItem: View {
    let title: String
    let detail: String?
    var leadingIcon: String?
    var trailing: String?
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                if let leadingIcon {
                    ZStack {
                        RoundedRectangle(cornerRadius: NBTheme.radiusSmall, style: .continuous)
                            .fill(NBTheme.surface2)
                            .frame(width: 44, height: 44)
                        Image(systemName: leadingIcon)
                            .font(.system(size: 17))
                            .foregroundColor(NBTheme.accent)
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(NBTheme.text)
                    if let detail {
                        Text(detail)
                            .font(.system(size: 12))
                            .foregroundColor(NBTheme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Spacer(minLength: 0)

                if let trailing {
                    Text(trailing)
                        .font(.system(size: 12))
                        .foregroundColor(NBTheme.muted)
                } else {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(NBTheme.muted)
                }
            }
            .padding(15)
            .background(
                RoundedRectangle(cornerRadius: NBTheme.radiusMedium, style: .continuous)
                    .fill(NBTheme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: NBTheme.radiusMedium, style: .continuous)
                    .stroke(NBTheme.line, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
    }
}

// MARK: - 单选卡

/// `.nb-mode`：带圆点单选的大块选项（写入位置、数据读取方式）。
struct NBModeOption: View {
    let title: String
    let detail: String
    var tag: String?
    var tagForeground: Color = NBTheme.success
    var tagBackground: Color = NBTheme.successBg
    let selected: Bool
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 13) {
                Circle()
                    .strokeBorder(selected ? NBTheme.accent : NBTheme.line,
                                  lineWidth: selected ? 7 : 2)
                    .frame(width: 22, height: 22)
                    .padding(.top, 1)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text(title)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(NBTheme.text)
                        if let tag {
                            NBBadge(text: tag,
                                    tint: tagForeground,
                                    fill: tagBackground)
                        }
                        Spacer(minLength: 0)
                    }
                    Text(detail)
                        .font(.system(size: 12))
                        .foregroundColor(NBTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(15)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 19, style: .continuous)
                    .fill(selected ? NBTheme.surface2 : NBTheme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 19, style: .continuous)
                    .stroke(selected ? NBTheme.accent : NBTheme.line, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
    }
}

// MARK: - 指标格

/// `.nb-metric`：核对页的三宫格（电量 / 电池电压 / 剩余容量）。
struct NBMetric: View {
    let label: String
    let value: String

    var body: some View {
        VStack(spacing: 4) {
            Text(label)
                .font(.system(size: 12))
                .foregroundColor(NBTheme.muted)
                .frame(minHeight: 34)
                .multilineTextAlignment(.center)
            Text(value)
                .font(.system(size: 19, weight: .medium))
                .foregroundColor(NBTheme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 10)
        .padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: NBTheme.radiusMedium, style: .continuous)
                .fill(NBTheme.surface3)
        )
    }
}

// MARK: - 分段选择（电压 / 容量）

/// `.nb-voltages`：3 列电压按钮。
struct NBVoltagePicker: View {
    let voltages: [Int]
    let selected: Int
    let onSelect: (Int) -> Void

    var body: some View {
        HStack(spacing: 8) {
            ForEach(voltages, id: \.self) { v in
                Button(action: { onSelect(v) }) {
                    Text("\(v)V")
                        .font(.system(size: 16, weight: .medium))
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 52)
                        .foregroundColor(selected == v ? .white : NBTheme.text)
                        .background(
                            RoundedRectangle(cornerRadius: NBTheme.radiusSmall, style: .continuous)
                                .fill(selected == v ? NBTheme.accent : NBTheme.surface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: NBTheme.radiusSmall, style: .continuous)
                                .stroke(selected == v ? NBTheme.accent : NBTheme.line, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// `.nb-capacities`：4 列容量按钮（从小到大）。
struct NBCapacityPicker: View {
    /// (容量 mAh, 显示文本)
    let options: [(capacity: Int, text: String)]
    let selected: Int
    var enabled = true
    let onSelect: (Int) -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 8) {
            ForEach(options, id: \.capacity) { opt in
                Button(action: { onSelect(opt.capacity) }) {
                    Text(opt.text)
                        .font(.system(size: 14, weight: .medium))
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 46)
                        .foregroundColor(selected == opt.capacity ? .white : NBTheme.text)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(selected == opt.capacity ? NBTheme.accent : NBTheme.surface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(selected == opt.capacity ? NBTheme.accent : NBTheme.line, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .disabled(!enabled)
                .opacity(enabled ? 1 : 0.45)
            }
        }
    }
}

// MARK: - 进度圈

/// `.nb-progress-ring`：蓝灰相间的旋转环。
struct NBProgressRing: View {
    var size: CGFloat = 70
    @State private var spinning = false

    var body: some View {
        Circle()
            .trim(from: 0, to: 0.75)
            .stroke(NBTheme.accent, style: StrokeStyle(lineWidth: size / 12, lineCap: .round))
            .frame(width: size, height: size)
            .background(
                Circle()
                    .stroke(NBTheme.line, lineWidth: size / 12)
            )
            .rotationEffect(.degrees(spinning ? 360 : 0))
            .animation(.linear(duration: 0.9).repeatForever(autoreverses: false), value: spinning)
            .onAppear { spinning = true }
    }
}

// MARK: - 顶部标题栏

/// `.nb-header`：左侧返回（可选）+ 标题/副标题 + 右侧设置按钮（无返回时）。
struct NBHeader: View {
    let title: String
    let subtitle: String
    var showsBack = false
    var onBack: (() -> Void)?
    var onSettings: (() -> Void)?

    var body: some View {
        HStack(spacing: 12) {
            if showsBack {
                Button(action: { onBack?() }) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundColor(NBTheme.text)
                        .frame(width: 42, height: 42)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(NBTheme.surface2)
                        )
                }
                .buttonStyle(.plain)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 22, weight: .medium))
                    .foregroundColor(NBTheme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundColor(NBTheme.muted)
                    .lineLimit(2)
            }

            Spacer(minLength: 0)

            if !showsBack, let onSettings {
                Button(action: onSettings) {
                    HStack(spacing: 4) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 15, weight: .medium))
                        Text("设置")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundColor(NBTheme.text)
                    .padding(.horizontal, 8)
                    .frame(minWidth: 70, minHeight: 42)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(NBTheme.surface2)
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, NBTheme.pageH)
        .padding(.vertical, 12)
        .frame(minHeight: 66)
    }
}

// MARK: - 底部导航

enum NBTab: String, CaseIterable {
    case home, vehicles, settings

    var title: String {
        switch self {
        case .home: return "首页"
        case .vehicles: return "车辆"
        case .settings: return "设置"
        }
    }

    var icon: String {
        switch self {
        case .home: return "house"
        case .vehicles: return "bicycle"
        case .settings: return "slider.horizontal.3"
        }
    }
}

/// `.nb-bottom-nav`：首页 / 车辆 / 设置。
struct NBBottomNav: View {
    let active: NBTab
    let onSelect: (NBTab) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(NBTab.allCases, id: \.self) { tab in
                Button(action: { onSelect(tab) }) {
                    VStack(spacing: 3) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 18, weight: active == tab ? .medium : .regular))
                        Text(tab.title)
                            .font(.system(size: 11))
                    }
                    .foregroundColor(active == tab ? NBTheme.accent : NBTheme.muted)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 49)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 7)
        .padding(.bottom, 10)
        .background(NBTheme.surface)
        .overlay(alignment: .top) {
            Rectangle().fill(NBTheme.line).frame(height: 1)
        }
    }
}

// MARK: - 弹层

/// `.nb-modal-layer` + `.nb-modal`：底部弹出的确认层。
struct NBModal<Content: View>: View {
    let onDismiss: () -> Void
    @ViewBuilder var content: () -> Content

    var body: some View {
        ZStack(alignment: .bottom) {
            Color(hex: 0x040A14).opacity(0.55)
                .ignoresSafeArea()
                .onTapGesture(perform: onDismiss)

            ScrollView {
                content()
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: NBTheme.radiusLarge, style: .continuous)
                            .fill(NBTheme.surface)
                    )
                    .padding(16)
            }
            .frame(maxHeight: 560)
        }
    }
}

/// 弹层标题区：图标方块 + 标题 + 说明。
struct NBModalHeader: View {
    let icon: String
    let title: String
    let detail: String
    var kind: NBAlertKind = .warning

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: NBTheme.radiusSmall, style: .continuous)
                    .fill(kind.background)
                    .frame(width: 46, height: 46)
                Image(systemName: icon)
                    .font(.system(size: 19))
                    .foregroundColor(kind.color)
            }
            Text(title)
                .font(.system(size: 20, weight: .medium))
                .foregroundColor(NBTheme.text)
                .padding(.top, 15)
            Text(detail)
                .font(.system(size: 13))
                .foregroundColor(NBTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 7)
        }
    }
}

// MARK: - 布局辅助

/// `.nb-section`：统一的上间距。
struct NBSection<Content: View>: View {
    var gap: CGFloat = NBTheme.sectionGap
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 0) { content() }
            .padding(.top, gap)
    }
}
