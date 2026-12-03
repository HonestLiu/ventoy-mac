import SwiftUI

/// Shared visual language for the app. Keeps spacing, surfaces and small
/// controls consistent across the main window and the sheets.
enum AppTheme {
    static let cardRadius: CGFloat = 14
    static let pagePadding: CGFloat = 26
    static let cardPadding: CGFloat = 16

    static var cardFill: Color { Color(nsColor: .controlBackgroundColor) }
    static var cardStroke: Color { Color.primary.opacity(0.07) }
    static var subtleFill: Color { Color.primary.opacity(0.045) }
}

/// A rounded surface used for grouped content.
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
                    .fill(AppTheme.cardFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.cardRadius, style: .continuous)
                    .strokeBorder(AppTheme.cardStroke, lineWidth: 1)
            )
    }
}

/// A small drive badge: rounded gradient tile with a drive symbol and LED.
struct DriveGlyph: View {
    var size: CGFloat = 40
    var tint: Color = .accentColor

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            .fill(
                LinearGradient(colors: [tint.opacity(0.95), tint.opacity(0.60)],
                               startPoint: .topLeading,
                               endPoint: .bottomTrailing)
            )
            .overlay {
                Image(systemName: "externaldrive.fill")
                    .font(.system(size: size * 0.46, weight: .medium))
                    .foregroundStyle(.white.opacity(0.95))
            }
            .overlay(alignment: .bottomTrailing) {
                Circle()
                    .fill(.white.opacity(0.85))
                    .frame(width: size * 0.10, height: size * 0.10)
                    .padding(size * 0.15)
            }
            .frame(width: size, height: size)
            .shadow(color: tint.opacity(0.25), radius: size * 0.12, y: size * 0.06)
    }
}

/// Compact state chip, e.g. "Ventoy 1.1.18" or "Update available".
struct StatusPill: View {
    let text: String
    let icon: String
    var tint: Color = .accentColor

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .bold))
            Text(text)
                .font(.caption.weight(.semibold))
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule(style: .continuous).fill(tint.opacity(0.13)))
        .overlay(Capsule(style: .continuous).strokeBorder(tint.opacity(0.22), lineWidth: 1))
    }
}

/// Tinted information or warning block.
struct Callout: View {
    let icon: String
    var title: String? = nil
    let message: String
    var tint: Color = .accentColor

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 3) {
                if let title {
                    Text(title)
                        .font(.callout.weight(.semibold))
                }
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(tint.opacity(0.09))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(tint.opacity(0.18), lineWidth: 1)
        )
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
                    .font(.callout.weight(.medium))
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
        .padding(.vertical, 11)
    }
}

/// Uppercase, tracked caption used above groups of fields.
struct SectionLabel: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .semibold))
            .tracking(0.8)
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
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(tint.opacity(0.13))
                Image(systemName: icon)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(tint)
            }
            .frame(width: 48, height: 48)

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
