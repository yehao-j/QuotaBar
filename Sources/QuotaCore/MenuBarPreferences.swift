import Foundation

public enum ProviderMenuBarDisplay: String, Codable, CaseIterable, Identifiable, Sendable {
    case meter
    case text
    case logo

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .meter: L10n.t("Meter", "用量图标")
        case .text: L10n.t("Percentage", "百分比")
        case .logo: L10n.t("Logo only", "仅服务商 Logo")
        }
    }
}

public struct ProviderMenuBarPreferences: Codable, Equatable, Sendable {
    public var isVisible: Bool
    public var display: ProviderMenuBarDisplay?
    public var style: MenuBarStyle?
    public var meterMode: MeterMode?
    public var showsLogo: Bool

    public init(
        isVisible: Bool = true,
        display: ProviderMenuBarDisplay? = nil,
        style: MenuBarStyle? = nil,
        meterMode: MeterMode? = nil,
        showsLogo: Bool = true)
    {
        self.isVisible = isVisible
        self.display = display
        self.style = style
        self.meterMode = meterMode
        self.showsLogo = showsLogo
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        isVisible = (try? values.decode(Bool.self, forKey: .isVisible)) ?? true
        display = try? values.decode(ProviderMenuBarDisplay.self, forKey: .display)
        style = try? values.decode(MenuBarStyle.self, forKey: .style)
        meterMode = try? values.decode(MeterMode.self, forKey: .meterMode)
        showsLogo = (try? values.decode(Bool.self, forKey: .showsLogo)) ?? true
    }
}

public struct MenuBarPreferences: Codable, Equatable, Sendable {
    public var defaultDisplay: ProviderMenuBarDisplay
    public private(set) var order: [ProviderID]
    private var providers: [String: ProviderMenuBarPreferences]

    public init(defaultDisplay: ProviderMenuBarDisplay = .meter) {
        self.defaultDisplay = defaultDisplay
        order = []
        providers = [:]
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        defaultDisplay = (try? values.decode(ProviderMenuBarDisplay.self, forKey: .defaultDisplay)) ?? .meter
        let ids = (try? values.decode([String].self, forKey: .order)) ?? []
        order = Self.unique(ids.compactMap(ProviderID.init(stored:)))
        providers = (try? values.decode([String: ProviderMenuBarPreferences].self, forKey: .providers)) ?? [:]
    }

    public subscript(_ id: ProviderID) -> ProviderMenuBarPreferences {
        get { providers[id.rawValue] ?? ProviderMenuBarPreferences() }
        set { providers[id.rawValue] = newValue }
    }

    public func orderedProviders(_ enabled: [ProviderID]) -> [ProviderID] {
        let enabledIDs = Set(enabled)
        return Self.unique(order + enabled).filter { enabledIDs.contains($0) }
    }

    public func visibleProviders(_ enabled: [ProviderID]) -> [ProviderID] {
        orderedProviders(enabled).filter { self[$0].isVisible }
    }

    public mutating func move(_ id: ProviderID, by offset: Int, among enabled: [ProviderID]) {
        var arranged = orderedProviders(enabled)
        guard let index = arranged.firstIndex(of: id) else { return }
        let target = index + offset
        guard arranged.indices.contains(target), target != index else { return }
        arranged.remove(at: index)
        arranged.insert(id, at: target)
        // Keep temporarily disabled providers in the slots they already held.
        order = ConfigStore.arranging(Self.unique(order + enabled), as: arranged)
    }

    private static func unique(_ ids: [ProviderID]) -> [ProviderID] {
        var seen = Set<ProviderID>()
        return ids.filter { seen.insert($0).inserted }
    }
}
