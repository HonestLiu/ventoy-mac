import SwiftUI

enum InstallPhase: Hashable {
    case idle, clearing, formatting, writingEFI, writingBoot, writingTable, syncing

    private static let markers: [(String, InstallPhase)] = [
        ("Clearing old partition data", .clearing),
        ("Formatting partition 1", .formatting),
        ("Writing EFI partition image", .writingEFI),
        ("Writing boot image", .writingBoot),
        ("Writing partition table", .writingTable),
        ("Syncing", .syncing),
    ]

    /// Steps in the order the installer performs them.
    static let steps: [InstallPhase] = [
        .clearing, .formatting, .writingEFI, .writingBoot, .writingTable, .syncing,
    ]

    static func parse(_ log: String, running: Bool) -> InstallPhase {
        var best: (Int, InstallPhase)? = nil
        for (marker, phase) in markers {
            if let r = log.range(of: marker, options: .backwards) {
                let pos = log.distance(from: log.startIndex, to: r.lowerBound)
                if best == nil || pos > best!.0 { best = (pos, phase) }
            }
        }
        return best?.1 ?? .idle
    }

    var label: String? {
        switch self {
        case .clearing: return L("Clearing old partition data…")
        case .formatting: return L("Formatting exFAT partition…")
        case .writingEFI: return L("Writing EFI partition image…")
        case .writingBoot: return L("Writing boot image…")
        case .writingTable: return L("Writing partition table…")
        case .syncing: return L("Syncing…")
        case .idle: return nil
        }
    }

    /// Short label used by the progress checklist.
    var title: String {
        switch self {
        case .clearing: return L("Clear disk")
        case .formatting: return L("Format exFAT")
        case .writingEFI: return L("Write EFI files")
        case .writingBoot: return L("Write boot image")
        case .writingTable: return L("Write partition table")
        case .syncing: return L("Sync")
        case .idle: return ""
        }
    }

    var activeRegion: String? {
        switch self {
        case .clearing, .writingTable, .syncing: return "all"
        case .formatting: return "data"
        case .writingEFI: return "efi"
        case .writingBoot: return "boot"
        case .idle: return nil
        }
    }
}

enum RegionKind {
    case boot, data, efi, reserved, existing

    var fill: Color {
        switch self {
        case .boot: return Color(nsColor: .systemOrange)
        case .data: return Color.accentColor
        case .efi: return Color(nsColor: .systemIndigo)
        case .reserved: return Color(nsColor: .quaternaryLabelColor)
        case .existing: return Color(nsColor: .tertiaryLabelColor)
        }
    }

    var labelColor: Color {
        self == .data ? .white : Color(nsColor: .secondaryLabelColor)
    }

    var hatched: Bool {
        self == .reserved || self == .existing
    }
}

struct MapRegion: Identifiable {
    let id: String
    let label: String
    let kind: RegionKind
    let size: UInt64
    var fixedWidth: CGFloat?
}

struct PartitionBar: View {
    let regions: [MapRegion]
    var activeID: String?
    var faded = false
    var height: CGFloat = 26

    private let spacing: CGFloat = 2
    private let inset: CGFloat = 2

    var body: some View {
        GeometryReader { geo in
            let fixed = regions.compactMap(\.fixedWidth).reduce(0, +)
            let flexTotal = regions.filter { $0.fixedWidth == nil }
                .reduce(0.0) { $0 + Double($1.size) }
            let totalSpacing = spacing * CGFloat(max(0, regions.count - 1))
            let avail = max(0, geo.size.width - inset * 2 - fixed - totalSpacing)

            HStack(spacing: spacing) {
                ForEach(regions) { r in
                    let w = r.fixedWidth
                        ?? max(8, avail * CGFloat(Double(r.size) / max(flexTotal, 1)))
                    segment(r, width: w)
                        .frame(width: w)
                }
            }
            .padding(inset)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(0.045))
            )
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(Color(nsColor: .separatorColor).opacity(0.55), lineWidth: 1)
            )
        }
        .frame(height: height)
    }

    private func segment(_ r: MapRegion, width: CGFloat) -> some View {
        let active = activeID == r.id || activeID == "all"
        return Rectangle()
            .fill(r.kind.fill)
            .overlay {
                if r.kind.hatched {
                    Hatch(color: Color(nsColor: .tertiaryLabelColor))
                }
            }
            .overlay { segmentLabel(r, width: width) }
            .overlay {
                if active {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.9), lineWidth: 2)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            .opacity(faded ? 0.6 : 1)
            .saturation(faded ? 0.6 : 1)
    }

    @ViewBuilder
    private func segmentLabel(_ r: MapRegion, width: CGFloat) -> some View {
        if width > 64 {
            Text(r.label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(r.kind.labelColor)
                .lineLimit(1)
                .padding(.horizontal, 4)
        }
    }
}

struct Hatch: View {
    let color: Color
    var body: some View {
        Canvas { ctx, size in
            var path = Path()
            for x in stride(from: -size.height, through: size.width, by: 7) {
                path.move(to: CGPoint(x: x, y: size.height))
                path.addLine(to: CGPoint(x: x + size.height, y: 0))
            }
            ctx.stroke(path, with: .color(color), lineWidth: 1)
        }
    }
}

/// Legend item used under partition bars.
struct LegendChip: View {
    let kind: RegionKind
    let text: String

    var body: some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(kind.fill)
                .overlay {
                    if kind.hatched {
                        Hatch(color: Color(nsColor: .tertiaryLabelColor))
                    }
                }
                .frame(width: 10, height: 10)
                .clipShape(RoundedRectangle(cornerRadius: 2, style: .continuous))

            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.vertical, 2)
    }
}
