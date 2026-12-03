import SwiftUI
import AppKit

struct InstallOptions {
    var gpt = false
    var secureBoot = true
    var label = "Ventoy"
    var reserveMB = ""

    var reserveBytes: UInt64 {
        UInt64(max(0, Int(reserveMB.trimmingCharacters(in: .whitespaces)) ?? 0)) * 1_048_576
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
                title: isReinstall ? "Reinstall Ventoy" : "Install Ventoy",
                subtitle: isReinstall
                    ? "Refresh the boot files on “\(disk.mediaName)”"
                    : "Set up “\(disk.mediaName)” as a multi-boot drive"
            )
            .padding(22)

            VStack(alignment: .leading, spacing: 16) {
                Callout(
                    icon: "exclamationmark.triangle.fill",
                    title: "This erases the drive",
                    message: "Everything on \(disk.devPath) (\(disk.sizeString)) will be permanently erased. This can’t be undone.",
                    tint: .red
                )

                Card {
                    VStack(spacing: 0) {
                        OptionRow("Partition style",
                                  help: "MBR boots the widest range of machines. GPT is required for disks larger than 2 TB.") {
                            Picker("Partition style", selection: $options.gpt) {
                                Text("MBR").tag(false)
                                Text("GPT").tag(true)
                            }
                            .labelsHidden()
                            .pickerStyle(.segmented)
                            .frame(width: 130)
                        }

                        Divider()

                        OptionRow("Secure Boot",
                                  help: "Keep the shim chain so the drive can boot with Secure Boot enabled.") {
                            Toggle("Secure Boot", isOn: $options.secureBoot)
                                .labelsHidden()
                                .toggleStyle(.switch)
                        }

                        Divider()

                        OptionRow("Volume label",
                                  help: "Name of the exFAT data partition.") {
                            TextField("Volume label", text: $options.label)
                                .labelsHidden()
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 150)
                        }

                        Divider()

                        OptionRow("Reserved space",
                                  help: "Unpartitioned space left at the end of the disk.") {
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
                    SectionLabel(text: "Resulting layout")
                    PartitionBar(regions: afterRegions(disk, options), height: 28)
                        .help("Layout written by the installer. Small regions are drawn wider than scale.")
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
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(isReinstall ? "Erase and Reinstall" : "Erase and Install") {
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
    let actionTitle: String
    let onDone: () -> Void

    private var phase: InstallPhase {
        InstallPhase.parse(runner.log, running: runner.running)
    }

    /// The installer's step log only applies to install/reinstall, not update.
    private var showsSteps: Bool { actionTitle != "Update" }

    private var title: String {
        if runner.running { return "\(actionTitle) “\(disk?.mediaName ?? "disk")”…" }
        if runner.canceled { return "\(actionTitle) canceled" }
        if runner.lastSucceeded == true { return "\(actionTitle) complete" }
        return "\(actionTitle) failed"
    }

    private var subtitle: String {
        if runner.running {
            return phase.label ?? "Waiting for authorization…"
        }
        if runner.canceled {
            return "No changes were made to the disk."
        }
        if runner.lastSucceeded == true {
            return "You can copy ISO files to the drive once macOS remounts it."
        }
        return "The installer reported an error. See details below."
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
                Button("Done") { onDone() }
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
            SectionLabel(text: "Progress")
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
                SectionLabel(text: "Installer output")
                Spacer()
                if !runner.running && !runner.log.isEmpty {
                    Button("Copy") {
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
            .help("Raw output from the ventoy2disk installer")
        }
    }
}

func afterRegions(_ d: DiskInfo, _ options: InstallOptions) -> [MapRegion] {
    var regions = [
        MapRegion(id: "boot", label: "grub", kind: .boot, size: 1_048_576, fixedWidth: 8),
        MapRegion(id: "data", label: "exFAT", kind: .data, size: max(d.size, 1)),
    ]
    if options.reserveBytes > 0 {
        regions.append(MapRegion(id: "rsv", label: "reserved", kind: .reserved,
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
                                text: "reserved \(options.reserveMB.trimmingCharacters(in: .whitespaces)) MB"))
    }
    items.append(LegendSpec(kind: .efi, text: "VTOYEFI 32 MB"))
    return items
}
