import Foundation

/// Looks a string up in the app's language tables. Keys are the English text.
func L(_ key: String) -> String { NSLocalizedString(key, comment: "") }

/// Same, with `%@` / `%lld` arguments.
func LF(_ key: String, _ args: CVarArg...) -> String {
    String(format: NSLocalizedString(key, comment: ""), arguments: args)
}
