import AppKit
import SwiftUI

/// §5.2 菜单栏面板，宽 320。照 macOS 26 系统菜单（Wi-Fi / 蓝牙）的样式：
/// 两行摘要 → 待更新列表 → 操作行 → 退出。所有行共用同一套边距与悬停高亮，图标列与文字列上下对齐。
struct MenuBarPanel: View {
    @EnvironmentObject private var center: UpdateCenter
    @EnvironmentObject private var history: UpdateHistory
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var scheduler: Scheduler
    @EnvironmentObject private var ui: UIState
    @Environment(\.openWindow) private var openWindow

    private static let maxRows = 8

    private var actionable: [UpdateItem] { center.items(for: nil).filter(\.isActionable) }
    /// 待安装置顶，其后是可更新，再后是正在更新的（`items(for:)` 已按此排序）。
    private var listed: [UpdateItem] {
        center.items(for: nil).filter { $0.status.isOutdated || $0.status.isStaged || $0.status == .updating }
    }
    private var stagedCount: Int { listed.filter { $0.status.isStaged }.count }
    private var outdatedCount: Int { listed.filter { $0.status.isOutdated }.count }
    private var pendingAuto: Int { scheduler.pendingAutoIDs.count }
    private var isUpdating: Bool { !center.updatingIDs.isEmpty }
    private var isBusy: Bool { isUpdating || center.isChecking }
    private var failedCount: Int { center.items.filter(\.isFailed).count }
    /// §13.5 (4)：没有选择任何要跟踪的软件。
    private var nothingTracked: Bool {
        settings.tracked.values.allSatisfy(\.isEmpty) && settings.managedApps.isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, PanelMetrics.content)
                .padding(.top, 11)
                .padding(.bottom, 9)
            if !listed.isEmpty && !nothingTracked {
                PanelSeparator()
                itemList
            }
            PanelSeparator()
            actions
            PanelSeparator()
            PanelRow(icon: "power", title: "退出 Xup", shortcut: "⌘Q") { NSApp.terminate(nil) }
                .keyboardShortcut("q", modifiers: .command)
                .padding(.bottom, 5)
        }
        .frame(width: 320)
        .ignoresSafeArea()
        .background(WindowSnapshotHook("panel", delay: 1.5))
    }

    // MARK: 摘要

    private var header: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                subtitle.font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                if isUpdating, let p = ui.progress(center: center) {
                    ProgressView(value: Double(p.done), total: Double(max(p.total, 1)))
                        .progressViewStyle(.linear)
                        .controlSize(.small)
                        .padding(.top, 5)
                }
            }
            Spacer(minLength: 0)
            if center.isChecking || isUpdating {
                ProgressView().controlSize(.small).frame(width: 22, height: 22)
            } else if !nothingTracked {
                HeaderIconButton(symbol: "arrow.clockwise", help: "检查更新 (⌘R)") { ui.check(center: center) }
                    .keyboardShortcut("r", modifiers: .command)
            }
        }
    }

    private var title: String {
        if isUpdating, let p = ui.progress(center: center) {
            return "正在更新 \(p.current ?? "…") (\(min(p.done + 1, p.total))/\(p.total))"
        }
        if isUpdating {
            let name = center.items.first { center.updatingIDs.contains($0.id) }?.name ?? ""
            return scheduler.isAutoUpdating ? "正在自动更新 \(name)…" : "正在更新…"
        }
        if center.isChecking { return "正在检查更新…" }
        if nothingTracked { return "还没有选择要跟踪的软件" }
        if stagedCount + outdatedCount > 0 {
            // §19.4：`1 个待安装 · 4 个可更新`
            var parts: [String] = []
            if stagedCount > 0 { parts.append("\(stagedCount) 个待安装") }
            if outdatedCount > 0 { parts.append("\(outdatedCount) 个可更新") }
            return parts.joined(separator: " · ")
        }
        return center.lastChecked == nil ? "尚未检查" : "全部已是最新"
    }

    /// 第二行：一行灰字，按状态拼接；失败数红色，"上次更新"可点开历史。
    @ViewBuilder private var subtitle: some View {
        if isUpdating, let p = ui.progress(center: center) {
            HStack(spacing: 0) {
                Text("\(p.done) 已完成")
                failedSuffix
            }
        } else if isUpdating {
            Text(checkedText)
        } else if center.isChecking {
            Text(checkingSources).truncationMode(.tail)
        } else if nothingTracked {
            Text("打开 Xup 选择要检查更新的软件")
        } else if stagedCount + outdatedCount > 0 {
            HStack(spacing: 0) {
                Text(checkedText)
                if pendingAuto > 0 { Text(" · \(pendingAuto) 项空闲时自动更新") }
                failedSuffix
            }
        } else {
            HStack(spacing: 0) {
                Text(checkedText)
                failedSuffix
                lastUpdateLink
            }
        }
    }

    @ViewBuilder private var failedSuffix: some View {
        if failedCount > 0 { Text(" · \(failedCount) 个失败").foregroundStyle(.red) }
    }

    /// "16:17 已检查"；不是今天时用相对日期"昨天 16:17 已检查"。
    private var checkedText: String {
        guard let date = center.lastChecked else { return "尚未检查" }
        return Self.shortTime(date) + " 已检查"
    }

    /// §18：最近一次更新时间，点击打开主窗口的更新历史。
    @ViewBuilder private var lastUpdateLink: some View {
        if let last = history.records.last {
            Button {
                ui.sidebar = .history
                openMain()
            } label: {
                Text(" · 上次更新 " + Self.shortTime(last.time)).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("查看更新历史")
        }
    }

    private static func shortTime(_ date: Date) -> String {
        Calendar.current.isDateInToday(date) ? hhmm.string(from: date) : XupFormat.relative.string(from: date)
    }

    private static let hhmm: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    private var checkingSources: String {
        ProviderKind.sidebarOrder.filter { !center.unavailable.contains($0) && !center.untrackedKinds.contains($0) }.map(\.title).joined(separator: "、")
    }

    // MARK: 条目

    private var itemList: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(listed.prefix(Self.maxRows)) { item in
                PanelItemRow(
                    item: item,
                    isAuto: settings.policy(for: item) == .auto,
                    isUpdatingItem: center.updatingIDs.contains(item.id) || item.status == .updating,
                    busy: isBusy,
                    dimmed: center.isChecking,
                    open: {
                        ui.reveal(item)
                        openMain()
                    },
                    update: { ui.update(ids: [item.id], center: center) }
                )
            }
            if listed.count > Self.maxRows {
                PanelRow(height: 22, action: {
                    ui.sidebar = .all
                    openMain()
                }) { _ in
                    Text("还有 \(listed.count - Self.maxRows) 项…")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                        .padding(.leading, PanelMetrics.iconWidth + PanelMetrics.iconGap)
                }
            }
        }
        .padding(.vertical, 4)
    }

    // MARK: 操作

    private var actions: some View {
        VStack(spacing: 0) {
            if (!actionable.isEmpty || isUpdating) && !nothingTracked {
                PanelRow(action: { ui.updateAll(center: center, kind: nil) }) { _ in
                    PanelRowLabel(icon: "arrow.down.circle", title: isUpdating ? "正在更新…" : "全部更新",
                                  badge: isUpdating ? nil : "\(actionable.count)", shortcut: "⌘U", prominent: true)
                }
                .disabled(isBusy)
                .keyboardShortcut("u", modifiers: .command)
            }
            PanelRow(icon: "macwindow", title: "打开 Xup…", shortcut: "⌘O") { openMain() }
                .keyboardShortcut("o", modifiers: .command)
        }
        .padding(.vertical, 4)
    }

    private func openMain() {
        ui.mainWindowRequested = true
        openWindow(id: XupActions.mainWindowID)
        XupActions.activate()
    }
}

// MARK: - 度量

/// 所有行共用：高亮块离面板边缘 `edge`，内容离面板边缘 `content`（= edge + 行内边距）。
private enum PanelMetrics {
    static let edge: CGFloat = 5
    static let content: CGFloat = 14
    static let iconWidth: CGFloat = 16
    static let iconGap: CGFloat = 8
    static let itemHeight: CGFloat = 28
    static let menuHeight: CGFloat = 24
}

private struct PanelSeparator: View {
    var body: some View {
        Divider().padding(.horizontal, PanelMetrics.content)
    }
}

// MARK: - 行

/// 菜单式行：整行可点，悬停时圆角浅灰高亮（与 macOS 26 的 Wi-Fi / 蓝牙菜单一致）。
/// `label` 收到当前是否悬停，用来在悬停时换出行内按钮。
private struct PanelRow<Label: View>: View {
    var height: CGFloat = PanelMetrics.menuHeight
    let action: () -> Void
    @ViewBuilder let label: (Bool) -> Label

    @State private var hovering = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            label(hovering && isEnabled)
                .frame(maxWidth: .infinity, minHeight: height, alignment: .leading)
                .padding(.horizontal, PanelMetrics.content - PanelMetrics.edge)
                .contentShape(Rectangle())
        }
        .buttonStyle(PanelRowStyle(highlighted: hovering && isEnabled))
        .padding(.horizontal, PanelMetrics.edge)
        .onHover { hovering = $0 }
    }
}

extension PanelRow where Label == PanelRowLabel {
    init(icon: String, title: String, shortcut: String, action: @escaping () -> Void) {
        self.action = action
        self.label = { _ in PanelRowLabel(icon: icon, title: title, shortcut: shortcut) }
    }
}

private struct PanelRowStyle: ButtonStyle {
    let highlighted: Bool
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(configuration.isPressed ? 0.16 : (highlighted ? 0.08 : 0)))
            )
            .opacity(isEnabled ? 1 : 0.4)
    }
}

/// 操作行内容：图标列 · 标题 · 可选计数 · 右侧快捷键。
private struct PanelRowLabel: View {
    let icon: String
    let title: String
    var badge: String? = nil
    let shortcut: String
    var prominent = false

    var body: some View {
        HStack(spacing: PanelMetrics.iconGap) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: prominent ? .semibold : .regular))
                .foregroundStyle(prominent ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                .frame(width: PanelMetrics.iconWidth)
            Text(title).font(.system(size: 13, weight: prominent ? .medium : .regular))
            if let badge {
                Text(badge)
                    .font(.system(size: 11, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6).frame(height: 16)
                    .background(Capsule().fill(.tint))
            }
            Spacer(minLength: 8)
            Text(shortcut).font(.system(size: 12)).foregroundStyle(.tertiary)
        }
    }
}

/// 待更新条目行：图标 · 名称 ·（空闲自动标记）· 版本；悬停时版本换成"更新"按钮，
/// 待安装始终显示"安装 / 安装并重启"（§19.4），更新中显示转圈。
private struct PanelItemRow: View {
    let item: UpdateItem
    let isAuto: Bool
    let isUpdatingItem: Bool
    let busy: Bool
    let dimmed: Bool
    let open: () -> Void
    let update: () -> Void

    var body: some View {
        PanelRow(height: PanelMetrics.itemHeight, action: open) { hovering in
            HStack(spacing: PanelMetrics.iconGap) {
                icon.frame(width: PanelMetrics.iconWidth, height: PanelMetrics.iconWidth)
                Text(item.name).font(.system(size: 13)).lineLimit(1).truncationMode(.tail)
                    .layoutPriority(1)
                if isAuto && !item.status.isStaged {
                    Image(systemName: "clock")
                        .font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
                        .help("空闲时自动更新")
                }
                Spacer(minLength: 8)
                trailing(hovering: hovering)
            }
            .foregroundStyle(dimmed ? .secondary : .primary)
        }
        .help(item.name)
    }

    @ViewBuilder private var icon: some View {
        if let path = item.appPath, FileManager.default.fileExists(atPath: path) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable().interpolation(.high)
        } else {
            Image(systemName: item.kind.symbol).font(.system(size: 12)).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private func trailing(hovering: Bool) -> some View {
        if isUpdatingItem {
            HStack(spacing: 5) {
                ProgressView().controlSize(.mini)
                Text("更新中").font(.system(size: 11)).foregroundStyle(.secondary)
            }
        } else if item.status.isStaged {
            let running = item.appPath.map { AppRunningPolicy.isRunning(appPath: $0) } ?? false
            Button(running ? "安装并重启" : "安装", action: update)
                .buttonStyle(.borderedProminent).controlSize(.small)
                .disabled(busy)
        } else if hovering && item.isActionable && !busy {
            Button("更新", action: update)
                .buttonStyle(.borderedProminent).controlSize(.small)
        } else {
            versions
        }
    }

    private var versions: some View {
        let installed = XupFormat.compactInstalled(item.installed)
        return HStack(spacing: 4) {
            Text(installed.version).foregroundStyle(.secondary)
            if installed.extra > 0 {
                Text("+\(installed.extra)").foregroundStyle(.tertiary)
                    .help("另装有 \(installed.extra) 个旧版本：\(item.installed)")
            }
            Image(systemName: "arrow.right").font(.system(size: 8, weight: .semibold)).foregroundStyle(.tertiary)
            Text(item.latestText).fontWeight(.medium)
        }
        .font(.system(size: 11)).monospacedDigit().lineLimit(1)
        .fixedSize()
    }
}

/// 摘要区右上角的圆形图标按钮，悬停时浅灰圆底。
private struct HeaderIconButton: View {
    let symbol: String
    let help: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 22, height: 22)
                .background(Circle().fill(Color.primary.opacity(hovering ? 0.08 : 0)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
        .onHover { hovering = $0 }
    }
}
