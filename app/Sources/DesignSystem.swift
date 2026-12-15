import SwiftUI

/// Shared surfaces and small controls. Deliberately close to stock macOS:
/// flat fills, thin separators, standard system type and no decorative chrome.
enum AppTheme {
    static let cardRadius: CGFloat = 10
    static let pagePadding: CGFloat = 24
    static let cardPadding: CGFloat = 14
}

/// A rounded surface used for grouped content, matching macOS grouped boxes.
struct Card<Content: View>: View {
    private let padding: CGFloat
    private let content: () -> Content

    init(padding: CGFloat = AppTheme.cardPadding, @ViewBuilder content: @escaping () -> Content) {
        self.padding = padding
        self.content = content
    }

    var body: some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
                    .strokeBorder(Color(nsColor: .separatorColor).opacity(0.55), lineWidth: 1)
            )
    }
}

/// Drive symbol used in rows and headers.
struct DriveGlyph: View {
    var size: CGFloat = 40
    var tint: Color = .accentColor

    var body: some View {
        Image(systemName: "externaldrive.fill")
            .font(.system(size: size * 0.62, weight: .regular))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(tint)
            .frame(width: size, height: size)
    }
}

/// Compact state marker, e.g. "Ventoy 1.1.18" or "Update available".
struct StatusPill: View {
    let text: String
    let icon: String
    var tint: Color = .accentColor

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .medium))
            Text(text)
                .font(.subheadline)
        }
        .foregroundStyle(tint)
    }
}

/// Tinted information or warning row.
struct Callout: View {
    let icon: String
    var title: String? = nil
    let message: String
    var tint: Color = .accentColor

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 16)
            VStack(alignment: .leading, spacing: 2) {
                if let title {
                    Text(title)
                        .font(.callout.weight(.semibold))
                }
                Text(message)
                    .font(.callout)
                    .foregroundStyle(tint == .red ? .primary : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }
}

/// Label + help text on the left, control on the right.
struct OptionRow<Control: View>: View {
    private let title: String
    private let help: String?
    private let control: () -> Control

    init(_ title: String, help: String? = nil, @ViewBuilder control: @escaping () -> Control) {
        self.title = title
        self.help = help
        self.control = control
    }

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body)
                if let help {
                    Text(help)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            control()
        }
        .padding(.vertical, 9)
    }
}

/// Secondary caption used above groups of fields.
struct SectionLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
    }
}

/// Header used at the top of sheets.
struct SheetHeader: View {
    let icon: String
    let title: String
    let subtitle: String
    var tint: Color = .accentColor

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .regular))
                .foregroundStyle(tint)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.title3.weight(.semibold))
                Text(subtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
    }
}

extension View {
    /// Hides the automatic window title in the toolbar where the OS supports it.
    /// The hero card already displays the drive name, so the title is redundant
    /// on macOS 15+. macOS 14 keeps the title because the API is unavailable.
    @ViewBuilder
    func hideToolbarTitle() -> some View {
        if #available(macOS 15.0, *) {
            self.toolbar(removing: .title)
        } else {
            self
        }
    }
}
