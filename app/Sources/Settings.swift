import Foundation
import SwiftUI

/// UserDefaults keys shared between the Settings window and the rest of the app.
enum AppSettings {
    static let showVirtualDisksKey = "ShowVirtualDisks"
    static let defaultGPTKey = "DefaultPartitionStyleGPT"
    static let defaultSecureBootKey = "DefaultSecureBoot"
    static let defaultVolumeLabelKey = "DefaultVolumeLabel"
    static let defaultReserveMBKey = "DefaultReserveMB"
    static let languageKey = "AppLanguage"

    static func applyLanguage(_ code: String) {
        let defaults = UserDefaults.standard
        if code == AppLanguage.system.rawValue {
            defaults.removeObject(forKey: "AppleLanguages")
        } else {
            defaults.set([code], forKey: "AppleLanguages")
        }
    }
}

enum AppLanguage: String, CaseIterable, Identifiable {
    case system
    case simplifiedChinese = "zh-Hans"
    case english = "en"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return L("Follow System")
        case .simplifiedChinese: return "简体中文"
        case .english: return "English"
        }
    }
}

extension Notification.Name {
    static let appSettingsChanged = Notification.Name("VentoyAppSettingsChanged")
}

/// A named download source for Ventoy release payloads.
struct ReleasePreset: Identifiable, Equatable {
    let id: String
    let name: String
    let detail: String
    let apiURL: String
    let downloadURL: String

    static let githubAPI = "https://api.github.com/repos/ventoy/Ventoy/releases/latest"
    static let githubDownload =
        "https://github.com/ventoy/Ventoy/releases/download/{tag}/ventoy-{version}-linux.tar.gz"
    static let ghProxyDownload =
        "https://v4.gh-proxy.org/https://github.com/ventoy/Ventoy/releases/download/{tag}/ventoy-{version}-linux.tar.gz"

    private static func mirror(_ host: String) -> String {
        "https://\(host)/github-release/ventoy/Ventoy/LatestRelease/ventoy-{version}-linux.tar.gz"
    }

    static let all: [ReleasePreset] = [
        ReleasePreset(
            id: "github",
            name: "GitHub",
            detail: "Official release",
            apiURL: githubAPI,
            downloadURL: githubDownload
        ),
        ReleasePreset(
            id: "ghproxy",
            name: "gh-proxy",
            detail: "GitHub acceleration proxy",
            apiURL: githubAPI,
            downloadURL: ghProxyDownload
        ),
        ReleasePreset(
            id: "bfsu",
            name: "BFSU",
            detail: "北京外国语大学",
            apiURL: githubAPI,
            downloadURL: mirror("mirrors.bfsu.edu.cn")
        ),
        ReleasePreset(
            id: "lzu",
            name: "LZU",
            detail: "兰州大学",
            apiURL: githubAPI,
            downloadURL: mirror("mirrors.lzu.edu.cn")
        ),
        ReleasePreset(
            id: "nju",
            name: "NJU",
            detail: "南京大学",
            apiURL: githubAPI,
            downloadURL: mirror("mirror.nju.edu.cn")
        ),
        ReleasePreset(
            id: "nyist",
            name: "NYIST",
            detail: "南阳理工学院",
            apiURL: githubAPI,
            downloadURL: mirror("mirror.nyist.edu.cn")
        ),
        ReleasePreset(
            id: "tuna",
            name: "TUNA",
            detail: "清华大学",
            apiURL: githubAPI,
            downloadURL: mirror("mirrors.tuna.tsinghua.edu.cn")
        ),
        ReleasePreset(
            id: "custom",
            name: "Custom",
            detail: "Enter your own URLs",
            apiURL: githubAPI,
            downloadURL: githubDownload
        ),
    ]

    static let `default` = all[0]

    static func preset(id: String) -> ReleasePreset {
        all.first { $0.id == id } ?? .default
    }
}

/// Where Ventoy release payloads and version info are fetched from.
struct ReleaseSource: Equatable {
    var presetID: String
    var apiURL: String
    var downloadURL: String

    private static let presetKey = "ReleaseSourcePreset"
    private static let apiURLKey = "ReleaseAPIURL"
    private static let downloadURLKey = "ReleaseDownloadURL"

    static var current: ReleaseSource {
        let defaults = UserDefaults.standard
        let id = defaults.string(forKey: presetKey) ?? ReleasePreset.default.id
        let preset = ReleasePreset.preset(id: id)
        // Custom keeps the stored URLs; named presets always follow the table
        // so upstream mirror path changes take effect without a data migration.
        if preset.id == "custom" {
            return ReleaseSource(
                presetID: "custom",
                apiURL: defaults.string(forKey: apiURLKey) ?? preset.apiURL,
                downloadURL: defaults.string(forKey: downloadURLKey) ?? preset.downloadURL
            )
        }
        return ReleaseSource(presetID: preset.id, apiURL: preset.apiURL, downloadURL: preset.downloadURL)
    }

    static func select(_ preset: ReleasePreset) -> ReleaseSource {
        ReleaseSource(presetID: preset.id, apiURL: preset.apiURL, downloadURL: preset.downloadURL)
    }

    var isCustom: Bool { presetID == "custom" }

    var preset: ReleasePreset { ReleasePreset.preset(id: presetID) }

    func save() {
        let defaults = UserDefaults.standard
        defaults.set(presetID, forKey: Self.presetKey)
        if isCustom {
            defaults.set(apiURL, forKey: Self.apiURLKey)
            defaults.set(downloadURL, forKey: Self.downloadURLKey)
        } else {
            defaults.removeObject(forKey: Self.apiURLKey)
            defaults.removeObject(forKey: Self.downloadURLKey)
        }
    }

    var apiURLError: String? { Self.urlError(apiURL) }

    var downloadURLError: String? {
        if let error = Self.urlError(downloadURL) { return error }
        if !downloadURL.contains("{tag}") && !downloadURL.contains("{version}") {
            return L("Include {tag} or {version} so each release resolves to its own file.")
        }
        return nil
    }

    var isValid: Bool { apiURLError == nil && downloadURLError == nil }

    var cliArguments: [String] {
        ["--api-url", apiURL, "--download-url", downloadURL]
    }

    private static func urlError(_ string: String) -> String? {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return L("URL is required.") }
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              url.host != nil
        else {
            return L("Enter a valid http(s) URL.")
        }
        return nil
    }
}

struct SettingsView: View {
    private enum Tab: Hashable {
        case general, install, source
    }

    @State private var tab: Tab = .general

    var body: some View {
        TabView(selection: $tab) {
            GeneralSettingsView()
                .tabItem { Label(L("General"), systemImage: "gearshape") }
                .tag(Tab.general)
            InstallDefaultsView()
                .tabItem { Label(L("Install Defaults"), systemImage: "externaldrive") }
                .tag(Tab.install)
            DownloadSourceSettingsView()
                .tabItem { Label(L("Download Source"), systemImage: "arrow.down.circle") }
                .tag(Tab.source)
        }
        .frame(width: 560, height: 480)
    }
}

struct GeneralSettingsView: View {
    @AppStorage(AppSettings.showVirtualDisksKey) private var showVirtualDisks = false
    @AppStorage(AppSettings.languageKey) private var language = AppLanguage.system.rawValue

    var body: some View {
        Form {
            Section {
                Toggle(L("Show virtual disks"), isOn: $showVirtualDisks)
            } footer: {
                Text(L("Include disk images and other virtual drives in the drive list."))
            }

            Section {
                Picker(L("Language"), selection: $language) {
                    ForEach(AppLanguage.allCases) { lang in
                        Text(lang.title).tag(lang.rawValue)
                    }
                }
            } footer: {
                if language != AppLanguage.system.rawValue {
                    Text(L("Reopen the app to switch the interface language."))
                } else {
                    Text(L("Changes take effect after reopening the app."))
                }
            }
        }
        .formStyle(.grouped)
        .onChange(of: showVirtualDisks) { _, _ in
            NotificationCenter.default.post(name: .appSettingsChanged, object: nil)
        }
        .onChange(of: language) { _, newValue in
            AppSettings.applyLanguage(newValue)
        }
    }
}

struct InstallDefaultsView: View {
    @AppStorage(AppSettings.defaultGPTKey) private var gpt = false
    @AppStorage(AppSettings.defaultSecureBootKey) private var secureBoot = true
    @AppStorage(AppSettings.defaultVolumeLabelKey) private var label = "Ventoy"
    @AppStorage(AppSettings.defaultReserveMBKey) private var reserveMB = 0

    var body: some View {
        Form {
            Section {
                Picker(L("Partition style"), selection: $gpt) {
                    Text("MBR").tag(false)
                    Text("GPT").tag(true)
                }
                .pickerStyle(.segmented)
                Toggle(L("Secure Boot"), isOn: $secureBoot)
                LabeledContent(L("Volume label")) {
                    TextField("Ventoy", text: $label)
                        .labelsHidden()
                        .frame(width: 160)
                }
                LabeledContent(L("Reserved space")) {
                    HStack(spacing: 6) {
                        TextField("0", value: $reserveMB, format: .number)
                            .labelsHidden()
                            .frame(width: 80)
                        Text("MB")
                            .foregroundStyle(.secondary)
                    }
                }
            } footer: {
                Text(L("These values are used for new installs and reinstallations."))
            }
        }
        .formStyle(.grouped)
    }
}

struct DownloadSourceSettingsView: View {
    @State private var source = ReleaseSource.current

    var body: some View {
        Form {
            Section {
                ForEach(ReleasePreset.all) { preset in
                    Button {
                        source = ReleaseSource.select(preset)
                    } label: {
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(preset.name)
                                    .foregroundStyle(.primary)
                                Text(L(preset.detail))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 8)
                            if source.presetID == preset.id {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            } footer: {
                Text(L("Mirror copies are provided by university mirror sites (via MirrorZ). Version lookup still uses the release API; payloads download from the selected source."))
            }

            if source.isCustom {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L("Release API"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        TextField("", text: $source.apiURL, prompt: Text(ReleasePreset.githubAPI))
                            .labelsHidden()
                        if let error = source.apiURLError {
                            Text(error)
                                .font(.caption)
                                .foregroundStyle(.red)
                        }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L("Package URL"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        TextField("", text: $source.downloadURL, prompt: Text(ReleasePreset.githubDownload))
                            .labelsHidden()
                        if let error = source.downloadURLError {
                            Text(error)
                                .font(.caption)
                                .foregroundStyle(.red)
                        }
                    }
                    Text("{tag} → v1.1.18     {version} → 1.1.18")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                } header: {
                    Text(L("Custom URLs"))
                }
            } else {
                Section {
                    Text(source.downloadURL)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                } header: {
                    Text(L("Download URL"))
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { source = ReleaseSource.current }
        .onChange(of: source) { _, newValue in
            newValue.save()
        }
    }
}
