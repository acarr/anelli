import Foundation

public enum NameChange: Equatable, Sendable {
    case keep
    case set(String)
    case remove

    public init(typed: String, for account: Account) {
        let name = typed.trimmingCharacters(in: .whitespaces)
        if name.isEmpty || name.caseInsensitiveCompare(account.email) == .orderedSame {
            self = account.alias == nil ? .keep : .remove
        } else if name == account.name {
            self = .keep
        } else {
            self = .set(name)
        }
    }
}
