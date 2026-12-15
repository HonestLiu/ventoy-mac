import SwiftUI
import Sparkle

@main
struct VentoyApp: App {
    private let updaterController = SPUStandardUpdaterController(startingUpdater: true,
                                                                 updaterDelegate: nil,
                                                                 userDriverDelegate: nil)

    var body: some Scene {
        WindowGroup("Ventoy2Disk") {
            ContentView()
        }
        .defaultSize(width: 900, height: 600)
        .commands {
            CommandGroup(after: .appInfo) {
                CheckForUpdatesView(updater: updaterController.updater)
            }
            CommandGroup(after: .toolbar) {
                RescanCommand()
            }
        }

        Settings {
            SettingsView()
        }
    }
}

struct RescanCommand: View {
    @FocusedValue(\.refreshDisks) private var refresh
    var body: some View {
        Button(L("Rescan Disks")) { refresh?() }
            .keyboardShortcut("r")
            .disabled(refresh == nil)
    }
}

struct RefreshDisksKey: FocusedValueKey {
    typealias Value = () -> Void
}

extension FocusedValues {
    var refreshDisks: (() -> Void)? {
        get { self[RefreshDisksKey.self] }
        set { self[RefreshDisksKey.self] = newValue }
    }
}

struct ContentView: View {
    @StateObject private var runner = Runner()
    @State private var disks: [DiskInfo] = []
    @State private var selectedID: String?
    @State private var latest: String?
    @State private var showInstallSheet = false
    @State private var bootMenuDisk: DiskInfo?
    @State private var showProgress = false
    @State private var action = InstallAction.install

    private var selected: DiskInfo? { disks.first { $0.id == selectedID } }

    var body: some View {
        NavigationSplitView(columnVisibility: .constant(.all)) {
            sidebar
        } detail: {
            detail
        }
        .navigationTitle(selected?.mediaName ?? "Ventoy2Disk")
        .hideToolbarTitle()
        .toolbar { toolbarContent }
        .focusedSceneValue(\.refreshDisks, refresh)
        .frame(minWidth: 880, minHeight: 560)
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            refresh()
            Task { latest = await DiskLister.latestReleaseTag() }
        }
        .onChange(of: runner.running) { _, running in
            if !running { refresh() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .appSettingsChanged)) { _ in
            refresh()
        }
        .sheet(isPresented: $showInstallSheet) {
            if let d = selected {
                InstallSheet(disk: d) { options in
                    action = d.ventoyInstalled ? .reinstall : .install
                    runInstall(d, options)
                    showProgress = true
                }
            }
        }
        .sheet(item: $bootMenuDisk) { disk in
            BootMenuSheet(disk: disk)
        }
        .sheet(isPresented: $showProgress) {
            ProgressSheet(runner: runner, disk: selected, action: action) {
                showProgress = false
            }
        }
    }

    @ViewBuilder
    private var detail: some View {
        if let d = selected {
            DiskDetailView(disk: d,
                           latest: latest,
                           busy: runner.running,
                           onInstall: { showInstallSheet = true },
                           onUpdate: {
                               action = .update
                               runUpdate(d)
                               showProgress = true
                           },
                           onBootMenu: { bootMenuDisk = d })
        } else {
            emptyState
        }
    }

    private var sidebar: some View {
        List(selection: $selectedID) {
            Section {
                if disks.isEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "externaldrive")
                        Text(L("No drives found"))
                    }
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 6)
                } else {
                    ForEach(disks) { d in
                        SidebarDiskRow(disk: d)
                            .tag(d.id)
                    }
                }
            } header: {
                Text(L("External Drives"))
            }
        }
        .listStyle(.sidebar)
        .navigationSplitViewColumnWidth(min: 200, ideal: 224, max: 280)
        .safeAreaInset(edge: .bottom, spacing: 0) { sidebarFooter }
        .toolbar(removing: .sidebarToggle)
    }

    private var sidebarFooter: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 6) {
                Circle()
                    .fill(disks.isEmpty ? Color(nsColor: .tertiaryLabelColor) : Color.green)
                    .frame(width: 6, height: 6)
                Text(disks.isEmpty
                     ? L("No drives connected")
                     : L(disks.count == 1 ? "%lld drive connected" : "%lld drives connected", disks.count))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
        .background(.bar)
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button {
                refresh()
            } label: {
                Label(L("Rescan"), systemImage: "arrow.clockwise")
            }
            .disabled(runner.running)
            .help(L("Rescan external disks (⌘R)"))
        }
    }

    private var emptyState: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(colors: [Color.accentColor.opacity(0.18),
                                                Color.accentColor.opacity(0.04)],
                                       startPoint: .topLeading,
                                       endPoint: .bottomTrailing)
                    )
                    .frame(width: 124, height: 124)
                Image(systemName: "externaldrive.badge.plus")
                    .font(.system(size: 48, weight: .regular))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(Color.accentColor)
            }

            VStack(spacing: 5) {
                Text(L("No external drives"))
                    .font(.title2.weight(.semibold))
                Text(L("Connect a USB drive to turn it into a multi-boot installer."))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            Button {
                refresh()
            } label: {
                Label(L("Rescan"), systemImage: "arrow.clockwise")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(runner.running)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(30)
    }

    private func refresh() {
        Task {
            let list = await Task.detached { DiskLister.externalDisks() }.value
            disks = list
            if selectedID == nil || !list.contains(where: { $0.id == selectedID }) {
                selectedID = list.first?.id
            }
        }
    }

    private func runInstall(_ d: DiskInfo, _ options: InstallOptions) {
        var args = [d.ventoyInstalled ? "-I" : "-i", "-y"]
        if options.gpt { args.append("-g") }
        if !options.secureBoot { args.append("-S") }
        let trimmed = options.label.trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty {
            args += ["-L", trimmed]
        }
        if let mb = Int(options.reserveMB.trimmingCharacters(in: .whitespaces)), mb > 0 {
            args += ["-r", String(mb)]
        }
        args += ReleaseSource.current.cliArguments
        args.append(d.devPath)
        runner.run(arguments: args)
    }

    private func runUpdate(_ d: DiskInfo) {
        var args = ["-u", "-y"]
        args += ReleaseSource.current.cliArguments
        args.append(d.devPath)
        runner.run(arguments: args)
    }
}

func schemeName(_ scheme: String?) -> String {
    switch scheme {
    case "MBR": return L("Master Boot Record")
    case "GPT": return L("GUID Partition Map")
    default: return L("No partition table")
    }
}

private struct SidebarDiskRow: View {
    let disk: DiskInfo

    var body: some View {
        HStack(spacing: 10) {
            DriveGlyph(size: 30,
                       tint: disk.ventoyInstalled
                       ? Color.accentColor
                       : Color(nsColor: .secondaryLabelColor))

            VStack(alignment: .leading, spacing: 1) {
                Text(disk.mediaName)
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                Text(disk.sizeString)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 4)

            if disk.ventoyInstalled {
                Image(systemName: "checkmark.seal.fill")
                    .font(.caption)
                    .foregroundStyle(.green)
                    .help(L("Ventoy installed"))
            }
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
    }
}

struct DiskDetailView: View {
    let disk: DiskInfo
    let latest: String?
    let busy: Bool
    let onInstall: () -> Void
    let onUpdate: () -> Void
    let onBootMenu: () -> Void

    private var updateAvailable: Bool {
        guard disk.ventoyInstalled,
              let installed = disk.ventoyVersion,
              let latest = self.latest,
              !installed.isEmpty else { return false }
        return installed != latest
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                hero
                layoutCard
                detailsCard
                nextStepCard
                Spacer(minLength: 0)
            }
            .padding(AppTheme.pagePadding)
            .frame(maxWidth: 920, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 18) {
                DriveGlyph(size: 64)

                VStack(alignment: .leading, spacing: 6) {
                    Text(disk.mediaName)
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .lineLimit(1)

                    HStack(spacing: 8) {
                        statusPill
                        if updateAvailable {
                            StatusPill(text: L("Update available"),
                                       icon: "arrow.down.circle.fill",
                                       tint: .orange)
                        }
                    }

                    Text(L("%@ · %@", disk.sizeString, schemeName(disk.scheme)))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }

            HStack(spacing: 12) {
                Text(disk.ventoyInstalled
                     ? L("Ready for ISO files.")
                     : L("Not set up for Ventoy yet."))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                heroActions
            }
        }
        .padding(22)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(
                    LinearGradient(colors: [Color.accentColor.opacity(0.20),
                                            Color.accentColor.opacity(0.04)],
                                   startPoint: .topLeading,
                                   endPoint: .bottomTrailing)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.accentColor.opacity(0.18), lineWidth: 1)
        )
    }

    @ViewBuilder
    private var statusPill: some View {
        if disk.ventoyInstalled {
            let version = disk.ventoyVersion ?? ""
            StatusPill(text: version.isEmpty ? L("Ventoy installed") : L("Ventoy %@", version),
                       icon: "checkmark.seal.fill",
                       tint: .green)
        } else {
            StatusPill(text: L("Not installed"),
                       icon: "circle.dashed",
                       tint: Color(nsColor: .secondaryLabelColor))
        }
    }

    @ViewBuilder
    private var heroActions: some View {
        if disk.ventoyInstalled {
            HStack(spacing: 8) {
                Button(action: onBootMenu) {
                    Label(L("Boot Menu…"), systemImage: "list.bullet.rectangle")
                }
                .disabled(busy)
                .help(L("Configure the boot menu on this drive"))

                Button(action: onUpdate) {
                    Label(L("Update"), systemImage: "arrow.triangle.2.circlepath")
                }
                .buttonStyle(.borderedProminent)
                .disabled(busy)
                .help(L("Update the boot files in place. Files on the data partition are untouched."))

                Menu {
                    Button(L("Reinstall Ventoy…"), role: .destructive, action: onInstall)
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .imageScale(.large)
                }
                .menuStyle(.button)
                .buttonStyle(.borderless)
                .fixedSize()
                .disabled(busy)
                .help(L("More actions"))

            }
        } else {
            Button(action: onInstall) {
                Label(L("Install Ventoy…"), systemImage: "externaldrive.badge.plus")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(busy)
            .help(L("Erase the selected disk and install Ventoy"))
        }
    }

    private var layoutCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label(L("Partition layout"), systemImage: "square.split.2x1")
                        .font(.headline)
                    Spacer()
                    Text(L("%@ sectors", disk.sectorCount.formatted()))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                PartitionBar(regions: nowRegions, height: 30)
                    .help(disk.ventoyInstalled
                          ? L("Current layout: this disk carries Ventoy. Small regions are drawn wider than scale.")
                          : L("Current layout — installing Ventoy erases everything here."))

                HStack(spacing: 8) {
                    ForEach(nowLegend, id: \.text) { item in
                        LegendChip(kind: item.kind, text: item.text)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private var detailsCard: some View {
        Card {
            HStack(alignment: .top, spacing: 24) {
                detailColumn(title: L("Drive"), rows: driveRows)

                Divider()
                    .frame(height: 188)

                detailColumn(title: L("Ventoy"), rows: ventoyRows)
            }
        }
    }

    private var driveRows: [DetailItem] {
        var rows = [
            DetailItem(icon: "number", label: L("Device"), value: disk.devPath, mono: true),
            DetailItem(icon: "internaldrive", label: L("Capacity"), value: disk.sizeString),
            DetailItem(icon: "square.split.2x1",
                       label: L("Partition map"),
                       value: schemeName(disk.scheme)),
        ]
        if let serial = disk.serialNumber {
            rows.append(DetailItem(icon: "barcode",
                                   label: L("Serial number"),
                                   value: serial,
                                   mono: true))
        }
        if let connection = disk.connectionString {
            rows.append(DetailItem(icon: "cable.connector",
                                   label: L("Connection"),
                                   value: connection))
        }
        return rows
    }

    private var ventoyRows: [DetailItem] {
        var rows = [
            DetailItem(icon: "checkmark.seal",
                       label: L("Version"),
                       value: disk.ventoyInstalled
                       ? (disk.ventoyVersion ?? L("Installed"))
                       : L("Not installed")),
            DetailItem(icon: "arrow.down.circle",
                       label: L("Latest release"),
                       value: latest ?? L("Checking…")),
        ]
        if disk.ventoyInstalled {
            rows.append(DetailItem(icon: "externaldrive",
                                   label: L("Data volume"),
                                   value: disk.parts.first?.name ?? "—"))
            rows.append(DetailItem(icon: "chart.pie",
                                   label: L("Storage"),
                                   value: storageText))
        } else {
            rows.append(DetailItem(icon: "square.stack",
                                   label: L("Partitions"),
                                   value: "\(disk.parts.count)"))
        }
        return rows
    }

    private var storageText: String {
        guard let space = disk.dataSpace else { return L("Not mounted") }
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        let used = formatter.string(fromByteCount: Int64(space.used))
        let free = formatter.string(fromByteCount: Int64(space.available))
        return L("%@ used · %@ free", used, free)
    }

    @ViewBuilder
    private var nextStepCard: some View {
        if disk.ventoyInstalled {
            Callout(
                icon: "doc.on.clipboard",
                title: L("Copy ISO files to get started"),
                message: L("Drag .iso, .wim or .img files onto “%@”. %@ lists them in its boot menu.",
                           disk.parts.first?.name ?? L("the data volume"),
                           disk.mediaName),
                tint: .accentColor
            )
        } else {
            Callout(
                icon: "sparkles",
                title: L("One drive, many installers"),
                message: L("Ventoy adds a small boot partition without giving up the rest of the drive. Install once, then copy image files and update in place."),
                tint: .accentColor
            )
        }
    }

    private func detailColumn(title: String, rows: [DetailItem]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(text: title)
            ForEach(rows) { item in
                HStack(alignment: .top, spacing: 9) {
                    Image(systemName: item.icon)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 16, height: 18)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.label)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(item.value)
                            .font(item.mono ? .callout.monospaced() : .callout.weight(.medium))
                            .textSelection(.enabled)
                            .lineLimit(1)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private struct DetailItem: Identifiable {
        let id = UUID()
        let icon: String
        let label: String
        let value: String
        var mono = false
    }

    private var nowRegions: [MapRegion] {
        if disk.parts.isEmpty {
            return [MapRegion(id: "raw", label: L("No partitions"), kind: .existing, size: disk.size)]
        }
        if disk.ventoyInstalled, disk.parts.count == 2 {
            let p1 = disk.parts[0]
            let p2 = disk.parts[1]
            return [
                MapRegion(id: p1.id, label: p1.name ?? "exFAT", kind: .data, size: p1.size),
                MapRegion(id: p2.id, label: "VTOYEFI", kind: .efi, size: p2.size, fixedWidth: 36),
            ]
        }
        return disk.parts.map { p in
            MapRegion(id: p.id,
                      label: p.name ?? p.content ?? L("partition"),
                      kind: .existing,
                      size: p.size)
        }
    }

    private var nowLegend: [LegendSpec] {
        if disk.ventoyInstalled, disk.parts.count == 2 {
            let dataSize = ByteCountFormatter.string(fromByteCount: Int64(disk.parts[0].size),
                                                     countStyle: .file)
            return [
                LegendSpec(kind: .data, text: "\(disk.parts[0].name ?? "exFAT") \(dataSize)"),
                LegendSpec(kind: .efi, text: "VTOYEFI 32 MB"),
            ]
        }
        return disk.parts.map { p in
            let size = ByteCountFormatter.string(fromByteCount: Int64(p.size), countStyle: .file)
            return LegendSpec(kind: .existing, text: "\(p.name ?? p.content ?? L("partition")) \(size)")
        }
    }
}
