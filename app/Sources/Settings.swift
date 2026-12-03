import Foundation
import SwiftUI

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
            id: "bfsu",
            name: "BFSU",
            detail: "北京外国语大学",
            apiURL: githubAPI,
            downloadURL: mirror("mirrors.bfsu.edu.cn")
        ),
        ReleasePreset(
            id: "hernet",
            name: "HERNET",
            detail: "河南教育和科研计算机网",
            apiURL: githubAPI,
            downloadURL: mirror("mirrors.ha.edu.cn")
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
            return "Include {tag} or {version} so each release resolves to its own file."
        }
        return nil
    }

    var isValid: Bool { apiURLError == nil && downloadURLError == nil }

    var cliArguments: [String] {
        ["--api-url", apiURL, "--download-url", downloadURL]
    }

    private static func urlError(_ string: String) -> String? {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "URL is required." }
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              url.host != nil
        else {
            return "Enter a valid http(s) URL."
        }
        return nil
    }
}

struct SettingsView: View {
    @State private var source = ReleaseSource.current

    var body: some View {
        Form {
            Section {
                ForEach(ReleasePreset.all) { preset in
                    presetRow(preset)
                }
            } header: {
                Text("Download Source")
            } footer: {
                Text("Mirror copies are provided by university mirror sites (via MirrorZ). Version lookup still uses the release API; payloads download from the selected source.")
            }

            if source.isCustom {
                Section {
                    field(
                        "Release API",
                        text: $source.apiURL,
                        prompt: ReleasePreset.githubAPI,
                        error: source.apiURLError
                    )
                    field(
                        "Package URL",
                        text: $source.downloadURL,
                        prompt: ReleasePreset.githubDownload,
                        error: source.downloadURLError
                    )
                    Text("{tag} → v1.1.18   {version} → 1.1.18")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("Custom URLs")
                }
            } else {
                Section("Using") {
                    LabeledContent {
                        Text(source.downloadURL)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                            .lineLimit(2)
                    } label: {
                        Text("Download URL")
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 560, height: 480)
        .onAppear { source = ReleaseSource.current }
        .onChange(of: source) { _, newValue in
            newValue.save()
        }
    }

    private func presetRow(_ preset: ReleasePreset) -> some View {
        let selected = source.presetID == preset.id
        return Button {
            source = ReleaseSource.select(preset)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? Color.accentColor : .secondary)
                    .imageScale(.large)

                VStack(alignment: .leading, spacing: 2) {
                    Text(preset.name)
                        .font(.body.weight(selected ? .semibold : .regular))
                        .foregroundStyle(.primary)
                    Text(preset.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if preset.id == "custom" {
                    Image(systemName: "slider.horizontal.3")
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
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
                .font(.caption)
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
