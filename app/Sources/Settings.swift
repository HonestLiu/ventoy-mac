import Foundation
import SwiftUI

/// Where Ventoy release payloads and version info are fetched from.
/// Defaults to the official GitHub endpoints; users on restricted networks
/// can point both at a mirror in Settings.
struct ReleaseSource: Equatable {
    var apiURL: String
    var downloadURL: String

    static let `default` = ReleaseSource(
        apiURL: "https://api.github.com/repos/ventoy/Ventoy/releases/latest",
        downloadURL: "https://github.com/ventoy/Ventoy/releases/download/{tag}/ventoy-{version}-linux.tar.gz"
    )

    private static let apiURLKey = "ReleaseAPIURL"
    private static let downloadURLKey = "ReleaseDownloadURL"

    static var current: ReleaseSource {
        let defaults = UserDefaults.standard
        return ReleaseSource(
            apiURL: defaults.string(forKey: apiURLKey) ?? `default`.apiURL,
            downloadURL: defaults.string(forKey: downloadURLKey) ?? `default`.downloadURL
        )
    }

    func save() {
        let defaults = UserDefaults.standard
        defaults.set(apiURL, forKey: Self.apiURLKey)
        defaults.set(downloadURL, forKey: Self.downloadURLKey)
    }

    static func reset() {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: apiURLKey)
        defaults.removeObject(forKey: downloadURLKey)
    }

    /// True when neither field differs from the GitHub defaults.
    var isDefault: Bool { self == .default }

    var apiURLError: String? { Self.urlError(apiURL) }

    var downloadURLError: String? {
        if let error = Self.urlError(downloadURL) { return error }
        if !downloadURL.contains("{tag}") && !downloadURL.contains("{version}") {
            return "Include {tag} or {version} so each release resolves to its own file."
        }
        return nil
    }

    var isValid: Bool { apiURLError == nil && downloadURLError == nil }

    /// Arguments appended to every ventoy2disk invocation so the CLI uses
    /// the same source the UI shows.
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
    @State private var showResetConfirmation = false

    private var canSave: Bool { source.isValid }

    var body: some View {
        Form {
            Section {
                LabeledContent("Release info API") {
                    TextField("API URL", text: $source.apiURL, prompt: Text(ReleaseSource.default.apiURL))
                        .textFieldStyle(.roundedBorder)
                        .frame(minWidth: 320)
                }
                if let error = source.apiURLError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                LabeledContent("Package download") {
                    TextField("URL template", text: $source.downloadURL, prompt: Text(ReleaseSource.default.downloadURL))
                        .textFieldStyle(.roundedBorder)
                        .frame(minWidth: 320)
                }
                if let error = source.downloadURLError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                } else {
                    Text("Placeholders: {tag} → v1.1.05, {version} → 1.1.05")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Ventoy Release Source")
            } footer: {
                Text("Where to look up the latest Ventoy release and download install payloads. Changes apply to the next install or update.")
            }

            Section {
                HStack {
                    Spacer()
                    Button("Reset to Defaults", role: .destructive) {
                        showResetConfirmation = true
                    }
                    .disabled(source.isDefault)

                    Button("Save") {
                        source.save()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!canSave || !hasChanges)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .onAppear { source = ReleaseSource.current }
        .confirmationDialog(
            "Reset the release source to the official GitHub endpoints?",
            isPresented: $showResetConfirmation
        ) {
            Button("Reset", role: .destructive) {
                ReleaseSource.reset()
                source = .default
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The next install or update will download payloads from GitHub again.")
        }
    }

    private var hasChanges: Bool { source != ReleaseSource.current }
}
