import SwiftUI
import Combine

@main
struct TimeZoneWidgetApp: App {
    @StateObject private var model = Model()

    var body: some Scene {
        MenuBarExtra {
            ContentView().environmentObject(model)
        } label: {
            Text(model.menuTitle)
        }
        .menuBarExtraStyle(.window)
    }
}

// MARK: - Model

final class Model: ObservableObject {
    static let resetAfter: TimeInterval = 10 * 60
    static let allZones: [String] = TimeZone.knownTimeZoneIdentifiers.sorted()

    @Published var now = Date()
    @Published var pinned: Date?          // nil = live (current time)
    @Published var editedAt: Date?
    @Published var searchingRow: Int?     // which row's zone search is open

    static let zoneCount = 3
    @Published var zones: [String] { didSet { UserDefaults.standard.set(zones, forKey: "zones") } }

    private var timer: AnyCancellable?

    init() {
        let d = UserDefaults.standard
        var saved = d.stringArray(forKey: "zones")
            // carry over choices from the 2-zone version
            ?? [d.string(forKey: "zone1") ?? "Asia/Singapore",
                d.string(forKey: "zone2") ?? "Asia/Kolkata"]
        let defaults = ["Asia/Singapore", "Asia/Kolkata", "Europe/Paris", "Europe/London", "America/New_York"]
        for z in defaults where saved.count < Model.zoneCount && !saved.contains(z) { saved.append(z) }
        zones = Array(saved.prefix(Model.zoneCount))
        timer = Timer.publish(every: 1, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] date in self?.tick(date) }
    }

    var shown: Date { pinned ?? now }
    var isLive: Bool { pinned == nil }

    func tick(_ date: Date) {
        now = date
        if let e = editedAt, date.timeIntervalSince(e) >= Self.resetAfter { reset() }
    }

    func set(_ date: Date) {
        pinned = date
        editedAt = Date()
    }

    func reset() {
        pinned = nil
        editedAt = nil
    }

    var minutesUntilReset: Int {
        guard let e = editedAt else { return 0 }
        return max(1, Int(ceil((Self.resetAfter - now.timeIntervalSince(e)) / 60)))
    }

    /// Menu bar always shows the live time of the first zone.
    var menuTitle: String {
        "\(Model.shortName(zones[0])) \(Model.format(now, zones[0], "HH:mm"))"
    }

    // MARK: helpers

    static let knownAbbreviations: [String: String] = [
        "Asia/Singapore": "SGT", "Asia/Kolkata": "IST", "Asia/Calcutta": "IST",
        "Asia/Tokyo": "JST", "Asia/Hong_Kong": "HKT", "Asia/Dubai": "GST",
        "Asia/Shanghai": "CST", "Australia/Sydney": "AET", "Europe/London": "UK",
        "America/New_York": "ET", "America/Chicago": "CT", "America/Denver": "MT",
        "America/Los_Angeles": "PT", "UTC": "UTC", "GMT": "GMT",
    ]

    static func shortName(_ id: String) -> String {
        if let a = knownAbbreviations[id] { return a }
        if let a = TimeZone(identifier: id)?.abbreviation(), !a.hasPrefix("GMT") { return a }
        return city(id)
    }

    static func city(_ id: String) -> String {
        (id.split(separator: "/").last.map(String.init) ?? id).replacingOccurrences(of: "_", with: " ")
    }

    static func offset(_ id: String) -> String {
        let secs = TimeZone(identifier: id)?.secondsFromGMT() ?? 0
        let sign = secs >= 0 ? "+" : "-"
        let h = abs(secs) / 3600, m = (abs(secs) % 3600) / 60
        return m == 0 ? "GMT\(sign)\(h)" : String(format: "GMT\(sign)%d:%02d", h, m)
    }

    static func format(_ date: Date, _ id: String, _ pattern: String) -> String {
        let f = DateFormatter()
        f.timeZone = TimeZone(identifier: id)
        f.dateFormat = pattern
        return f.string(from: date)
    }
}

// MARK: - Zone search data

struct ZoneEntry: Identifiable {
    let id: String
    let city: String
    let country: String
    let searchText: String

    static let all: [ZoneEntry] = TimeZone.knownTimeZoneIdentifiers.map { id in
        let city = Model.city(id)
        let country = zoneCountryCodes[id]
            .flatMap { Locale.current.localizedString(forRegionCode: $0) } ?? ""
        let abbr = TimeZone(identifier: id)?.abbreviation() ?? ""
        let text = [id, city, country, abbr, Model.knownAbbreviations[id] ?? "", Model.offset(id)]
            .joined(separator: " ")
            .replacingOccurrences(of: "_", with: " ")
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        return ZoneEntry(id: id, city: city, country: country, searchText: text)
    }
    .sorted { ($0.city, $0.country) < ($1.city, $1.country) }

    static func label(_ id: String) -> String {
        let country = zoneCountryCodes[id]
            .flatMap { Locale.current.localizedString(forRegionCode: $0) }
        return [Model.city(id), country].compactMap { $0 }.joined(separator: ", ")
    }

    static func search(_ query: String) -> [ZoneEntry] {
        let tokens = query
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .split(separator: " ")
        guard !tokens.isEmpty else { return all }
        let q = tokens.joined(separator: " ")
        let fold = { (x: String) in
            x.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        }
        // Rank: exact code (IST, SGT) or name starting with the query first.
        func rank(_ e: ZoneEntry) -> Int {
            let codes = [Model.knownAbbreviations[e.id], TimeZone(identifier: e.id)?.abbreviation()]
                .compactMap { $0.map(fold) }
            if codes.contains(q) { return 0 }
            if fold(e.city).hasPrefix(q) || fold(e.country).hasPrefix(q) { return 1 }
            return 2
        }
        return all
            .filter { e in tokens.allSatisfy { e.searchText.contains($0) } }
            .map { ($0, rank($0)) }
            .sorted { $0.1 < $1.1 }   // stable: keeps alphabetical order within a rank
            .map { $0.0 }
    }
}

// MARK: - Views

struct ContentView: View {
    @EnvironmentObject var model: Model

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(0..<Model.zoneCount, id: \.self) { i in
                ZoneRow(index: i, zoneID: $model.zones[i], searchingRow: $model.searchingRow)
                if i < Model.zoneCount - 1 { Divider() }
            }
            Divider()
            HStack {
                Text(model.isLive ? "Showing current time"
                                  : "Edited · auto-resets in \(model.minutesUntilReset) min")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Reset") { model.reset() }
                    .disabled(model.isLive)
                    .keyboardShortcut("r")
            }
            HStack {
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
                    .buttonStyle(.borderless)
                    .font(.caption)
                    .keyboardShortcut("q")
            }
        }
        .padding(16)
        .frame(width: 320)
    }
}

struct ZoneRow: View {
    @EnvironmentObject var model: Model
    let index: Int
    @Binding var zoneID: String
    @Binding var searchingRow: Int?

    var body: some View {
        let tz = TimeZone(identifier: zoneID) ?? .current
        VStack(alignment: .leading, spacing: 8) {
            Button {
                searchingRow = (searchingRow == index) ? nil : index
            } label: {
                HStack(spacing: 4) {
                    Text(ZoneEntry.label(zoneID)).fontWeight(.medium)
                    Text("· \(Model.offset(zoneID))").foregroundStyle(.secondary)
                    Image(systemName: searchingRow == index ? "chevron.up" : "chevron.down")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Change time zone")

            if searchingRow == index {
                ZoneSearch { picked in
                    zoneID = picked
                    searchingRow = nil
                } onCancel: {
                    searchingRow = nil
                }
            }

            HStack(alignment: .firstTextBaseline) {
                Text(Model.format(model.shown, zoneID, "HH:mm"))
                    .font(.system(size: 30, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Text(Model.format(model.shown, zoneID, "EEE, d MMM"))
                    .foregroundStyle(.secondary)
                Spacer()
            }

            DatePicker(
                "Edit",
                selection: Binding(get: { model.shown }, set: { model.set($0) }),
                displayedComponents: [.date, .hourAndMinute]
            )
            .datePickerStyle(.field)
            .environment(\.timeZone, tz)
        }
    }
}

struct ZoneSearch: View {
    var onPick: (String) -> Void
    var onCancel: () -> Void
    @StateObject private var search = SearchState()
    @FocusState private var focused: Bool

    var body: some View {
        let results = ZoneEntry.search(search.query)
        VStack(alignment: .leading, spacing: 6) {
            TextField("Search city, country or code (e.g. France, IST)", text: $search.query)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .onSubmit { if let first = results.first { onPick(first.id) } }
                .onExitCommand { onCancel() }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(results) { e in
                        Button { onPick(e.id) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(e.city)
                                    if !e.country.isEmpty {
                                        Text(e.country).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Text(Model.offset(e.id)).font(.caption).foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 4)
                            .padding(.horizontal, 6)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Divider()
                    }
                    if results.isEmpty {
                        Text("No matches").foregroundStyle(.secondary).padding(6)
                    }
                }
            }
            .frame(height: 200)
            .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 6))
        }
        .onAppear { focused = true }
    }
}

final class SearchState: ObservableObject {
    @Published var query = ""
}
