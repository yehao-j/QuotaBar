import SwiftUI
import QuotaCore

struct MenuBarPane: View {
    @ObservedObject var store: UsageStore
    @State private var expanded: ProviderID?

    var body: some View {
        SettingsCard {
            SettingRow(L10n.t("Shows", "菜单栏显示")) {
                GlassSegmented(
                    options: [
                        (value: MenuBarIconMode.meter, label: L10n.t("Providers", "服务商")),
                        (value: .logo, label: L10n.t("App logo", "应用 Logo")),
                        (value: .hidden, label: L10n.t("Hidden", "隐藏")),
                    ],
                    selection: store.showsProviderMenuBarItems ? .meter : store.menuBarIconMode,
                    onSelect: { store.setMenuBarIconMode($0) })
            }
            if store.menuBarIconMode == .hidden {
                SettingFootnote(L10n.t(
                    "Open QuotaBar again to return to Settings.",
                    "再次打开 QuotaBar 即可进入设置。"))
            }
            if store.showsProviderMenuBarItems {
                defaults
            }
        }

        if store.showsProviderMenuBarItems {
            providerList
        }
    }

    private var defaults: some View {
        Group {
            let display = L10n.t("Default format", "默认格式")
            SettingRow(display) {
                Picker(display, selection: Binding(
                    get: { store.menuBar.defaultDisplay },
                    set: { value in store.updateMenuBar { $0.defaultDisplay = value } }))
                {
                    ForEach(ProviderMenuBarDisplay.allCases) { value in
                        Text(value.displayName).tag(value)
                    }
                }
                .labelsHidden()
                .fixedSize()
            }
            let style = L10n.t("Default meter", "默认用量图标")
            SettingRow(style) {
                Picker(style, selection: Binding(get: { store.menuBarStyle }, set: { store.setMenuBarStyle($0) })) {
                    ForEach(MenuBarStyle.allCases) { value in
                        Text(value.displayName).tag(value)
                    }
                }
                .labelsHidden()
                .fixedSize()
            }
        }
    }

    private var providerList: some View {
        let order = store.menuBar.orderedProviders(store.menuBarProviders)
        return SettingsCard(L10n.t("Provider order", "服务商顺序")) {
            if order.isEmpty {
                SettingFootnote(L10n.t(
                    "Enable a provider in Settings → Providers to show it here.",
                    "在「设置 → 服务商」启用服务商后，即可在这里配置。"))
            } else {
                SettingFootnote(L10n.t(
                    "Top to bottom here means left to right in the menu bar. Click a provider to edit its appearance.",
                    "列表从上到下对应菜单栏从左到右。点击服务商可调整外观。"))
                VStack(spacing: Design.space2) {
                    ForEach(Array(order.enumerated()), id: \.element) { index, id in
                        if index > 0 { Divider() }
                        providerRow(id, index: index, count: order.count)
                    }
                }
            }
            if store.menuBar.visibleProviders(order).isEmpty {
                SettingFootnote(L10n.t(
                    "The QuotaBar logo stays available when no providers are shown.",
                    "没有服务商显示时，菜单栏会保留 QuotaBar 图标。"))
            }
        }
    }

    private func providerRow(_ id: ProviderID, index: Int, count: Int) -> some View {
        let name = store.displayName(for: id)
        let preferences = store.menuBar[id]
        let display = preferences.display ?? store.menuBar.defaultDisplay
        let style = preferences.style ?? store.menuBarStyle
        let mode = preferences.meterMode ?? store.meterMode
        return VStack(alignment: .leading, spacing: Design.space2) {
            HStack(spacing: Design.space2) {
                Button {
                    expanded = expanded == id ? nil : id
                } label: {
                    HStack(spacing: Design.space2) {
                        Image(systemName: expanded == id ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 12)
                        ProviderGlyph(id: id, size: 16)
                        Text(name)
                            .font(.system(size: 13, weight: .medium))
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, minHeight: Design.fieldHeight, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(name)
                .accessibilityValue(expanded == id ? L10n.t("Expanded", "已展开") : L10n.t("Collapsed", "已折叠"))

                Image(nsImage: preview(id, display: display, style: style, mode: mode, showsLogo: preferences.showsLogo))
                    .frame(width: 66)
                    .opacity(preferences.isVisible ? 1 : 0.5)
                    .help(L10n.t("Appearance preview with sample usage", "使用示例用量预览外观"))
                    .accessibilityHidden(true)

                moveButton(id, name: name, up: true, disabled: index == 0)
                moveButton(id, name: name, up: false, disabled: index == count - 1)
                GlassSwitch(isOn: preference(id, \.isVisible))
                    .accessibilityLabel(L10n.t("Show \(name) in menu bar", "在菜单栏显示 \(name)"))
                    .help(L10n.t("Show in menu bar", "在菜单栏显示"))
            }

            if expanded == id {
                providerOptions(id, display: display)
                    .padding(.leading, Design.space6)
                    .padding(.bottom, Design.space1)
            }
        }
    }

    private func moveButton(_ id: ProviderID, name: String, up: Bool, disabled: Bool) -> some View {
        let title = up ? L10n.t("Move \(name) up", "上移 \(name)") : L10n.t("Move \(name) down", "下移 \(name)")
        return Button {
            let providers = store.menuBarProviders
            store.updateMenuBar { $0.move(id, by: up ? -1 : 1, among: providers) }
        } label: {
            Image(systemName: up ? "chevron.up" : "chevron.down")
                .frame(width: 19, height: 17)
        }
        .controlSize(.small)
        .accessibilityLabel(title)
        .help(title)
        .disabled(disabled)
    }

    private func providerOptions(_ id: ProviderID, display: ProviderMenuBarDisplay) -> some View {
        VStack(alignment: .leading, spacing: Design.space2) {
            let format = L10n.t("Format", "显示格式")
            SettingRow(format) {
                Picker(format, selection: preference(id, \.display)) {
                    Text(inherits(store.menuBar.defaultDisplay.displayName)).tag(nil as ProviderMenuBarDisplay?)
                    ForEach(ProviderMenuBarDisplay.allCases) { value in
                        Text(value.displayName).tag(Optional(value))
                    }
                }
                .labelsHidden()
                .fixedSize()
            }
            if display == .meter {
                let style = L10n.t("Meter style", "图标样式")
                SettingRow(style) {
                    Picker(style, selection: preference(id, \.style)) {
                        Text(inherits(store.menuBarStyle.displayName)).tag(nil as MenuBarStyle?)
                        ForEach(MenuBarStyle.allCases) { value in
                            Text(value.displayName).tag(Optional(value))
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
            }
            if display != .logo {
                let logo = L10n.t("Show provider logo", "显示服务商 Logo")
                SettingRow(logo) {
                    GlassSwitch(isOn: preference(id, \.showsLogo))
                        .accessibilityLabel(logo)
                }
                let mode = L10n.t("Shows", "用量口径")
                SettingRow(mode) {
                    Picker(mode, selection: preference(id, \.meterMode)) {
                        Text(inherits(store.meterMode.displayName)).tag(nil as MeterMode?)
                        ForEach(MeterMode.allCases) { value in
                            Text(value.displayName).tag(Optional(value))
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
            }
        }
    }

    private func inherits(_ label: String) -> String {
        L10n.t("Default (\(label))", "跟随默认（\(label)）")
    }

    private func preference<Value>(_ id: ProviderID, _ key: WritableKeyPath<ProviderMenuBarPreferences, Value>) -> Binding<Value> {
        Binding(
            get: { store.menuBar[id][keyPath: key] },
            set: { value in store.updateMenuBar { $0[id][keyPath: key] = value } })
    }

    private func preview(
        _ id: ProviderID, display: ProviderMenuBarDisplay, style: MenuBarStyle, mode: MeterMode, showsLogo: Bool
    ) -> NSImage {
        let mark = showsLogo ? id : nil
        return switch display {
        case .logo: MenuBarIcon.providerMark(id)
        case .text: MenuBarIcon.providerFigure(mode.shownPercent(fromUsed: 34), mark: mark)
        case .meter: MenuBarIcon.providerMeter(mark: mark, reading: MeterReading(short: 18, long: 34), style: style, mode: mode)
        }
    }
}
