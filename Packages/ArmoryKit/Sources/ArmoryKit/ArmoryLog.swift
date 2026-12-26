import Foundation
import os

/// Messages for Console and `log show --predicate 'subsystem == "com.ceadd.ArmoryAtHome"'`.
/// Each step is logged before it starts and after it ends, so the last line before a crash or freeze shows what was going on.
/// Never log names, serial numbers, file names or paths as public: use record IDs, counts and error codes.
public enum ArmoryLog {
    public static let subsystem = "com.ceadd.ArmoryAtHome"
    public static let library = Logger(subsystem: subsystem, category: "library")
    public static let backup = Logger(subsystem: subsystem, category: "backup")
    public static let restore = Logger(subsystem: subsystem, category: "restore")
    public static let updates = Logger(subsystem: subsystem, category: "updates")

    /// An error's type and code, without its text (which can contain names and paths).
    public static func code(_ error: any Error) -> String {
        let e = error as NSError
        return "\(e.domain) \(e.code)"
    }
}
