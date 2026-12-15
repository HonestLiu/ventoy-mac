import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct BootMenuValues: Equatable {
    var menuMode = "0"
    var automatic = false
    var delay = 10
    var image = ""

    /// The timeout written to disk; nil removes the control.
    var timeout: String? { automatic ? String(delay) : nil }

    init() {}

    init(configuration: BootMenuConfiguration) throws {
        menuMode = configuration.value("VTOY_DEFAULT_MENU_MODE") ?? "0"
        if let text = configuration.value("VTOY_MENU_TIMEOUT") {
            guard let seconds = Int(text) else { throw ConfigurationError.invalidDocument }
            // grub treats a negative timeout as "wait for a selection".
            if seconds >= 0 {
                automatic = true
                delay = seconds
            }
        }
        image = configuration.value("VTOY_DEFAULT_IMAGE") ?? ""
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.menuMode == rhs.menuMode && lhs.timeout == rhs.timeout && lhs.image == rhs.image
    }
}

struct BootMenuSheet: View {
    let disk: DiskInfo
    @Environment(\.dismiss) private var dismiss
    @State private var snapshot: ConfigurationSnapshot?
    @State private var mount: DataVolume?
    @State private var values = BootMenuValues()
    @State private var initial = BootMenuValues()
    @State private var loading = true
    @State private var saving = false
    @State private var errorMessage: String?

    private var busy: Bool { loading || saving }
    private var changed: Bool { values != initial }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SheetHeader(icon: "list.bullet.rectangle",
                        title: L("Boot Menu"),
                        subtitle: disk.parts.first?.name ?? disk.mediaName)
                .padding(22)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if snapshot != nil {
                        Card {
                            VStack(spacing: 0) {
                                OptionRow(L("Menu style"),
                                          help: L("A flat list, or one folder per directory.")) {
                                    Picker(L("Menu style"), selection: $values.menuMode) {
                                        Text(L("List")).tag("0")
                                        Text(L("Folders")).tag("1")
                                        if values.menuMode != "0" && values.menuMode != "1" {
                                            Text(L("Current (%@)", values.menuMode)).tag(values.menuMode)
                                        }
                                    }
                                    .labelsHidden()
                                    .pickerStyle(.segmented)
                                    .frame(width: 150)
                                }

                                Divider()

                                OptionRow(L("Boot automatically"),
                                          help: values.automatic
                                          ? L("Starts the default image after %lld seconds.", values.delay)
                                          : L("Waits for you to choose an image.")) {
                                    Toggle(L("Boot automatically"), isOn: $values.automatic)
                                        .labelsHidden()
                                        .toggleStyle(.switch)
                                }

                                if values.automatic {
                                    Divider()
                                    OptionRow(L("Delay"),
                                              help: L("Seconds before the default image starts.")) {
                                        Stepper(value: $values.delay, in: 0...3600) {
                                            Text(L("%lld s", values.delay))
                                                .font(.callout.monospacedDigit())
                                                .frame(minWidth: 44, alignment: .trailing)
                                        }
                                        .fixedSize()
                                    }
                                }

                                Divider()

                                VStack(alignment: .leading, spacing: 8) {
                                    Text(L("Default image"))
                                        .font(.callout.weight(.medium))
                                    HStack(spacing: 10) {
                                        Image(systemName: "doc")
                                            .foregroundStyle(.secondary)
                                        Text(values.image.isEmpty
                                             ? L("First image in the menu")
                                             : values.image)
                                            .font(.callout)
                                            .foregroundStyle(values.image.isEmpty ? .secondary : .primary)
                                            .lineLimit(2)
                                            .textSelection(.enabled)
                                        Spacer(minLength: 8)
                                        if !values.image.isEmpty {
                                            Button(L("Clear")) { values.image = "" }
                                        }
                                        Button(L("Choose…"), action: chooseImage)
                                    }
                                    .padding(10)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .fill(Color.primary.opacity(0.04))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .strokeBorder(Color(nsColor: .separatorColor).opacity(0.55), lineWidth: 1)
                                    )
                                }
                                .padding(.vertical, 11)
                            }
                        }
                        .disabled(busy)

                        if snapshot?.configuration.hasModeOverrides == true {
                            Callout(icon: "info.circle",
                                    message: L("This drive has firmware-specific settings that can override these global options."),
                                    tint: .accentColor)
                        }

                        if let errorMessage {
                            Callout(icon: "exclamationmark.triangle.fill",
                                    message: errorMessage,
                                    tint: .red)
                        }
                    } else if loading {
                        HStack(spacing: 10) {
                            ProgressView()
                                .controlSize(.small)
                            Text(L("Reading configuration…"))
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 40)
                    } else if let errorMessage {
                        Callout(icon: "exclamationmark.triangle.fill",
                                message: errorMessage,
                                tint: .red)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 18)
            }
            .frame(height: 400)

            Divider()

            HStack(spacing: 10) {
                if busy {
                    ProgressView()
                        .controlSize(.small)
                }
                Spacer()
                Button(L("Cancel"), role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .disabled(saving)
                Button(L("Save Changes"), action: save)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(busy || snapshot == nil || !changed)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 14)
            .background(.bar)
        }
        .frame(width: 540)
        .background(Color(nsColor: .windowBackgroundColor))
        .interactiveDismissDisabled(changed || saving)
        .task { await load() }
    }

    private func load() async {
        do {
            let (volume, loaded) = try await Task.detached {
                let volume = try DiskLister.dataVolume(for: disk)
                return (volume, try ConfigurationSnapshot.load(root: volume.root))
            }.value
            guard !Task.isCancelled else { return }
            let parsed = try BootMenuValues(configuration: loaded.configuration)
            mount = volume
            snapshot = loaded
            values = parsed
            initial = parsed
        } catch {
            snapshot = nil
            errorMessage = error.localizedDescription
        }
        loading = false
    }

    private func chooseImage() {
        guard let mount else { return }
        let panel = NSOpenPanel()
        panel.directoryURL = mount.root
        panel.canChooseDirectories = false
        panel.allowedContentTypes = ["iso", "wim", "img", "vhd", "vhdx", "efi", "vtoy"].compactMap { UTType(filenameExtension: $0) }
        let handle: (NSApplication.ModalResponse) -> Void = { result in
            guard result == .OK, let url = panel.url else { return }
            let root = mount.root.resolvingSymlinksInPath().path + "/"
            let path = url.resolvingSymlinksInPath().path
            guard path.hasPrefix(root) else {
                errorMessage = L("Choose an image already stored on this drive.")
                return
            }
            let chosen = "/" + path.dropFirst(root.count)
            if let searchRoot = snapshot?.configuration.value("VTOY_DEFAULT_SEARCH_ROOT") {
                let folder = searchRoot.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                // Ventoy data partitions and grub path lookups are case-insensitive.
                if !folder.isEmpty,
                   chosen.range(of: "/" + folder + "/", options: [.anchored, .caseInsensitive]) == nil {
                    errorMessage = L("Choose an image within this drive’s configured search folder (%@).", searchRoot)
                    return
                }
            }
            values.image = chosen
            errorMessage = nil
        }
        if let window = NSApp.keyWindow {
            panel.beginSheetModal(for: window, completionHandler: handle)
        } else {
            panel.begin(completionHandler: handle)
        }
    }

    private func save() {
        guard let snapshot, let mount else { return }
        var configuration = snapshot.configuration
        if values.menuMode != initial.menuMode { configuration.set("VTOY_DEFAULT_MENU_MODE", to: values.menuMode) }
        if values.timeout != initial.timeout { configuration.set("VTOY_MENU_TIMEOUT", to: values.timeout) }
        if values.image != initial.image { configuration.set("VTOY_DEFAULT_IMAGE", to: values.image.isEmpty ? nil : values.image) }
        saving = true
        errorMessage = nil
        Task {
            do {
                try await Task.detached {
                    guard try DiskLister.dataVolume(for: disk) == mount else { throw ConfigurationError.disconnected }
                    try snapshot.save(configuration)
                }.value
                dismiss()
            } catch { errorMessage = error.localizedDescription }
            saving = false
        }
    }
}
