import Foundation

// The English text is the key. Translations live in Resources/<language>.lproj/Localizable.strings
// and are copied into the app bundle by build.sh. A string with no translation (or the bare binary
// run without its bundle) simply shows the English key.

/// Localized text for an English key.
func L(_ key: String) -> String {
    NSLocalizedString(key, comment: "")
}

/// Localized format string with arguments, for example `L("Saved: %@", windowCount(3))`.
func L(_ key: String, _ arguments: CVarArg...) -> String {
    String(format: NSLocalizedString(key, comment: ""), locale: .current, arguments: arguments)
}

/// "1 window", "3 windows". The plural rules per language are in Localizable.stringsdict.
func windowCount(_ count: Int) -> String {
    let format = NSLocalizedString("%d windows", comment: "plural, see Localizable.stringsdict")
    // Without the bundle there is no stringsdict, so pick the English form by hand.
    if format == "%d windows", count == 1 { return "1 window" }
    return String.localizedStringWithFormat(format, count)
}

/// The language the interface is shown in, for formatters ("5 minutes ago").
var interfaceLocale: Locale {
    Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en")
}
