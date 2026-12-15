import SwiftUI
import AppKit

struct InstallOptions {
    var gpt: Bool
    var secureBoot: Bool
    var label: String
    var reserveMB: String

    init() {
        let defaults = UserDefaults.standard
        gpt = defaults.bool(forKey: AppSettings.defaultGPTKey)
        secureBoot = defaults.object(forKey: AppSettings.defaultSecureBootKey) as? Bool ?? true
        let savedLabel = (defaults.string(forKey: AppSettings.defaultVolumeLabelKey) ?? "")
            .trimmingCharacters(in: .whitespaces)
        label = savedLabel.isEmpty ? "Ventoy" : savedLabel
        let reserve = defaults.integer(forKey: AppSettings.defaultReserveMBKey)
        reserveMB = reserve > 0 ? String(reserve) : ""
    }

    var reserveBytes: UInt64 {
        UInt64(max(0, Int(reserveMB.trimmingCharacters(in: .whitespaces)) ?? 0)) * 1_048_576
    }
}

enum InstallAction: Equatable {
    case install, reinstall, update

    var title: String {
        switch self {
        case .install: return L("Install")
        case .reinstall: return L("Reinstall")
        case .update: return L("Update")
        }
    }
}

struct InstallSheet: View {
    let disk: DiskInfo
    let onConfirm: (InstallOptions) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var options = InstallOptions()

    private var isReinstall: Bool { disk.ventoyInstalled }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SheetHeader(
                icon: isReinstall ? "arrow.triangle.2.circlepath" : "externaldrive.badge.plus",
                title: isReinstall ? L("Reinstall Ventoy") : L("Install Ventoy"),
                subtitle: isReinstall
                    ? L("Refresh the boot files on “%@”", disk.mediaName)
                    : L("Set up “%@” as a multi-boot drive", disk.mediaName)
            )
            .padding(22)

            VStack(alignment: .leading, spacing: 16) {
                Callout(
                    icon: "exclamationmark.triangle.fill",
                    title: L("This erases the drive"),
                    message: L("Everything on %@ (%@) will be permanently erased. This can’t be undone.",
                               disk.devPath, disk.sizeString),
                    tint: .red
                )

                Card {
                    VStack(spacing: 0) {
                        OptionRow(L("Partition style"),
                                  help: L("MBR boots the widest range of machines. GPT is required for disks larger than 2 TB.")) {
                            Picker(L("Partition style"), selection: $options.gpt) {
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
                            Toggle(L("Secure Boot"), isOn: $options.secureBoot)
                                .labelsHidden()
                                .toggleStyle(.switch)
                        }

                        Divider()

                        OptionRow(L("Volume label"),
                                  help: L("Name of the exFAT data partition.")) {
                            TextField(L("Volume label"), text: $options.label)
                                .labelsHidden()
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 150)
                        }

                        Divider()

                        OptionRow(L("Reserved space"),
                                  help: L("Unpartitioned space left at the end of the disk.")) {
                            HStack(spacing: 6) {
                                TextField("0", text: $options.reserveMB)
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

                VStack(alignment: .leading, spacing: 8) {
                    SectionLabel(text: L("Resulting layout"))
                    PartitionBar(regions: afterRegions(disk, options), height: 28)
                        .help(L("Layout written by the installer. Small regions are drawn wider than scale."))
                    HStack(spacing: 8) {
                        ForEach(afterLegend(disk, options), id: \.text) { item in
                            LegendChip(kind: item.kind, text: item.text)
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 18)

            Divider()

            HStack(spacing: 10) {
                Spacer()
                Button(L("Cancel"), role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(isReinstall ? L("Erase and Reinstall") : L("Erase and Install")) {
                    dismiss()
                    onConfirm(options)
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 14)
            .background(.bar)
        }
        .frame(width: 520)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

struct ProgressSheet: View {
    @ObservedObject var runner: Runner
    let disk: DiskInfo?
    let action: InstallAction
    let onDone: () -> Void

    private var phase: InstallPhase {
        InstallPhase.parse(runner.log, running: runner.running)
    }

    /// The installer's step log only applies to install/reinstall, not update.
    private var showsSteps: Bool { action != .update }

    private var title: String {
        let name = disk?.mediaName ?? L("disk")
        if runner.running { return L("%@ “%@”…", action.title, name) }
        if runner.canceled { return L("%@ canceled", action.title) }
        if runner.lastSucceeded == true { return L("%@ complete", action.title) }
        return L("%@ failed", action.title)
    }

    private var subtitle: String {
        if runner.running {
            return phase.label ?? L("Waiting for authorization…")
        }
        if runner.canceled {
            return L("No changes were made to the disk.")
        }
        if runner.lastSucceeded == true {
            return L("You can copy ISO files to the drive once macOS remounts it.")
        }
        return L("The installer reported an error. See details below.")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 14) {
                statusIcon
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.title3.weight(.semibold))
                    Text(subtitle)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
            }
            .padding(22)

            VStack(alignment: .leading, spacing: 16) {
                if runner.running {
                    ProgressView()
                        .progressViewStyle(.linear)
                }

                if showsSteps {
                    stepsView
                }

                if let d = disk {
                    PartitionBar(regions: afterRegions(d, InstallOptions()),
                                 activeID: runner.running ? phase.activeRegion : nil,
                                 height: 26)
                }

                logView
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 18)

            Divider()

            HStack {
                Spacer()
                Button(L("Done")) { onDone() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(runner.running)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 14)
            .background(.bar)
        }
        .frame(width: 540)
        .background(Color(nsColor: .windowBackgroundColor))
        .interactiveDismissDisabled(runner.running)
    }

    @ViewBuilder
    private var statusIcon: some View {
        ZStack {
            Circle()
                .fill(statusTint.opacity(0.12))
                .frame(width: 48, height: 48)
            if runner.running {
                ProgressView()
                    .controlSize(.small)
            } else {
                Image(systemName: statusSymbol)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(statusTint)
            }
        }
        .frame(width: 48, height: 48)
    }

    private var statusSymbol: String {
        if runner.lastSucceeded == true { return "checkmark" }
        if runner.canceled { return "minus" }
        return "exclamationmark"
    }

    private var statusTint: Color {
        if runner.running { return .accentColor }
        if runner.lastSucceeded == true { return .green }
        if runner.canceled { return Color(nsColor: .secondaryLabelColor) }
        return .orange
    }

    private var stepsView: some View {
        let currentIndex = InstallPhase.steps.firstIndex(of: phase)
        return VStack(alignment: .leading, spacing: 8) {
            SectionLabel(text: L("Progress"))
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8),
                                GridItem(.flexible(), spacing: 8)],
                      alignment: .leading,
                      spacing: 8) {
                ForEach(Array(InstallPhase.steps.indices), id: \.self) { index in
                    stepCell(InstallPhase.steps[index], index: index, currentIndex: currentIndex)
                }
            }
        }
    }

    private func stepCell(_ step: InstallPhase, index: Int, currentIndex: Int?) -> some View {
        let state = stepState(index: index, currentIndex: currentIndex)
        return HStack(spacing: 8) {
            Image(systemName: state.icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(state.tint)
                .frame(width: 16)
            Text(step.title)
                .font(.caption)
                .foregroundStyle(state.done ? .secondary : .primary)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(state.background)
        )
    }

    private struct StepState {
        let icon: String
        let tint: Color
        let background: Color
        let done: Bool
    }

    private func stepState(index: Int, currentIndex: Int?) -> StepState {
        let pending = StepState(icon: "circle",
                                tint: Color(nsColor: .tertiaryLabelColor),
                                background: .clear,
                                done: false)

        if !runner.running {
            if runner.lastSucceeded == true {
                return StepState(icon: "checkmark.circle.fill",
                                 tint: .green, background: .clear, done: true)
            }
            if runner.canceled { return pending }
            guard let currentIndex else { return pending }
            if index < currentIndex {
                return StepState(icon: "checkmark.circle.fill",
                                 tint: .green, background: .clear, done: true)
            }
            if index == currentIndex {
                return StepState(icon: "exclamationmark.circle.fill",
                                 tint: .orange, background: .clear, done: false)
            }
            return pending
        }

        guard let currentIndex else { return pending }
        if index < currentIndex {
            return StepState(icon: "checkmark.circle.fill",
                             tint: .green, background: .clear, done: true)
        }
        if index == currentIndex {
            return StepState(icon: "arrow.triangle.2.circlepath",
                             tint: .accentColor,
                             background: Color.accentColor.opacity(0.12),
                             done: false)
        }
        return pending
    }

    private var logView: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                SectionLabel(text: L("Installer output"))
                Spacer()
                if !runner.running && !runner.log.isEmpty {
                    Button(L("Copy")) {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(runner.log, forType: .string)
                    }
                    .buttonStyle(.borderless)
                    .font(.caption)
                }
            }

            ScrollViewReader { proxy in
                ScrollView {
                    Text(runner.log.isEmpty ? " " : runner.log)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .id("logEnd")
                }
                .frame(height: 140)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(nsColor: .textBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )
                .onChange(of: runner.log) {
                    proxy.scrollTo("logEnd", anchor: .bottom)
                }
            }
            .help(L("Raw output from the ventoy2disk installer"))
        }
    }
}

func afterRegions(_ d: DiskInfo, _ options: InstallOptions) -> [MapRegion] {
    var regions = [
        MapRegion(id: "boot", label: "grub", kind: .boot, size: 1_048_576, fixedWidth: 8),
        MapRegion(id: "data", label: "exFAT", kind: .data, size: max(d.size, 1)),
    ]
    if options.reserveBytes > 0 {
        regions.append(MapRegion(id: "rsv", label: L("reserved"), kind: .reserved,
                                 size: options.reserveBytes, fixedWidth: 20))
    }
    regions.append(MapRegion(id: "efi", label: "VTOYEFI", kind: .efi,
                             size: 33_554_432, fixedWidth: 36))
    return regions
}

struct LegendSpec {
    let kind: RegionKind
    let text: String
}

func afterLegend(_ d: DiskInfo, _ options: InstallOptions) -> [LegendSpec] {
    let overhead = UInt64(33_554_432) + 1_048_576 + options.reserveBytes
    let dataBytes = d.size > overhead ? d.size - overhead : 0
    let dataSize = ByteCountFormatter.string(fromByteCount: Int64(dataBytes), countStyle: .file)
    var items = [
        LegendSpec(kind: .boot, text: "grub"),
        LegendSpec(kind: .data, text: "exFAT \(dataSize)"),
    ]
    if options.reserveBytes > 0 {
        items.append(LegendSpec(kind: .reserved,
                                text: L("reserved %@ MB", options.reserveMB.trimmingCharacters(in: .whitespaces))))
    }
    items.append(LegendSpec(kind: .efi, text: "VTOYEFI 32 MB"))
    return items
}
