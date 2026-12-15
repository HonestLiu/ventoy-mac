import Foundation

/// Looks up a string in the app's Localizable.strings tables. The English
/// text is also the key, so a missing translation falls back to English.
/// Extra arguments are applied as a printf-style format, which keeps
/// interpolated text translatable without relying on generated format keys.
func L(_ key: String, _ args: CVarArg...) -> String {
    let format = Bundle.main.localizedString(forKey: key, value: key, table: nil)
    guard !args.isEmpty else { return format }
    return String(format: format, locale: .current, arguments: args)
}
