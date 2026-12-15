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
                .tabItem { Label(L("Install Defaults"), systemImage: "externaldrive.badge.plus") }
                .tag(Tab.install)
            DownloadSourceSettingsView()
                .tabItem { Label(L("Download Source"), systemImage: "arrow.down.circle") }
                .tag(Tab.source)
        }
        .frame(width: 640, height: 580)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

private struct SettingsPageHeader: View {
    let icon: String
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.accentColor.opacity(0.13))
                Image(systemName: icon)
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
            }
            .frame(width: 48, height: 48)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.title3.weight(.semibold))
                Text(subtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 22)
        .padding(.top, 20)
        .padding(.bottom, 10)
    }
}

struct GeneralSettingsView: View {
    @AppStorage(AppSettings.showVirtualDisksKey) private var showVirtualDisks = false
    @AppStorage(AppSettings.languageKey) private var language = AppLanguage.system.rawValue

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsPageHeader(
                icon: "gearshape",
                title: L("General"),
                subtitle: L("Preferences for the drive list and the app language.")
            )

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Card {
                        VStack(spacing: 0) {
                            OptionRow(L("Show virtual disks"),
                                      help: L("Include disk images and other virtual drives in the drive list.")) {
                                Toggle(L("Show virtual disks"), isOn: $showVirtualDisks)
                                    .labelsHidden()
                                    .toggleStyle(.switch)
                            }

                            Divider()

                            OptionRow(L("Language"),
                                      help: L("Changes take effect after reopening the app.")) {
                                Picker(L("Language"), selection: $language) {
                                    ForEach(AppLanguage.allCases) { lang in
                                        Text(lang.title).tag(lang.rawValue)
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 150)
                            }
                        }
                    }

                    if language != AppLanguage.system.rawValue {
                        Callout(icon: "info.circle",
                                message: L("Reopen the app to switch the interface language."),
                                tint: .accentColor)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 22)
            }
        }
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
        VStack(alignment: .leading, spacing: 0) {
            SettingsPageHeader(
                icon: "externaldrive.badge.plus",
                title: L("Install Defaults"),
                subtitle: L("Initial values in the Install dialog. You can still change them before installing.")
            )

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Card {
                        VStack(spacing: 0) {
                            OptionRow(L("Partition style"),
                                      help: L("MBR boots the widest range of machines. GPT is required for disks larger than 2 TB.")) {
                                Picker(L("Partition style"), selection: $gpt) {
                                    Text("MBR").tag(false)
                                    Text("GPT").tag(true)
                                }
                                .labelsHidden()
                                .pickerStyle(.segmented)
                                .frame(width: 130)
                            }

                            Divider()

                            OptionRow(L("Secure Boot"),
                                      help: L("Keep the shim chain so the drive can boot with Secure Boot enabled.")) {
                                Toggle(L("Secure Boot"), isOn: $secureBoot)
                                    .labelsHidden()
                                    .toggleStyle(.switch)
                            }

                            Divider()

                            OptionRow(L("Volume label"),
                                      help: L("Name of the exFAT data partition.")) {
                                TextField(L("Volume label"), text: $label)
                                    .labelsHidden()
                                    .textFieldStyle(.roundedBorder)
                                    .frame(width: 150)
                            }

                            Divider()

                            OptionRow(L("Reserved space"),
                                      help: L("Unpartitioned space left at the end of the disk.")) {
                                HStack(spacing: 6) {
                                    TextField("0", value: $reserveMB, format: .number)
                                        .labelsHidden()
                                        .textFieldStyle(.roundedBorder)
                                        .frame(width: 80)
                                    Text("MB")
                                        .font(.callout)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }

                    Text(L("These values are used for new installs and reinstallations."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 22)
            }
        }
    }
}

struct DownloadSourceSettingsView: View {
    @State private var source = ReleaseSource.current

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsPageHeader(
                icon: "arrow.down.circle",
                title: L("Download Source"),
                subtitle: L("Where Ventoy downloads from. Version checks always use the release API.")
            )

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(ReleasePreset.all) { preset in
                            presetCard(preset)
                        }
                    }

                    if source.isCustom {
                        Card {
                            VStack(alignment: .leading, spacing: 12) {
                                Text(L("Custom URLs"))
                                    .font(.headline)
                                field(
                                    L("Release API"),
                                    text: $source.apiURL,
                                    prompt: ReleasePreset.githubAPI,
                                    error: source.apiURLError
                                )
                                field(
                                    L("Package URL"),
                                    text: $source.downloadURL,
                                    prompt: ReleasePreset.githubDownload,
                                    error: source.downloadURLError
                                )
                                Text("{tag} → v1.1.18     {version} → 1.1.18")
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    } else {
                        Card {
                            VStack(alignment: .leading, spacing: 4) {
                                SectionLabel(text: L("Download URL"))
                                Text(source.downloadURL)
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                                    .textSelection(.enabled)
                                    .lineLimit(3)
                            }
                        }
                    }

                    Text(L("Mirror copies are provided by university mirror sites (via MirrorZ). Version lookup still uses the release API; payloads download from the selected source."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 22)
            }
        }
        .onAppear { source = ReleaseSource.current }
        .onChange(of: source) { _, newValue in
            newValue.save()
        }
    }

    private func presetCard(_ preset: ReleasePreset) -> some View {
        let selected = source.presetID == preset.id
        return Button {
            source = ReleaseSource.select(preset)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(selected
                                     ? Color.accentColor
                                     : Color(nsColor: .tertiaryLabelColor))

                VStack(alignment: .leading, spacing: 1) {
                    Text(preset.name)
                        .font(.callout.weight(selected ? .semibold : .regular))
                        .foregroundStyle(.primary)
                    Text(L(preset.detail))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                if preset.id == "custom" {
                    Image(systemName: "slider.horizontal.3")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(selected
                          ? Color.accentColor.opacity(0.10)
                          : Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(selected
                                  ? Color.accentColor.opacity(0.55)
                                  : Color.primary.opacity(0.07),
                                  lineWidth: selected ? 1.5 : 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func field(
        _ label: String,
        text: Binding<String>,
        prompt: String,
        error: String?
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            TextField(label, text: text, prompt: Text(prompt))
                .textFieldStyle(.roundedBorder)
            if let error {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
    }
}
