import Foundation

/// Exact decimal from a string literal (never from a floating-point literal).
func d(_ s: String) -> Decimal { Decimal(string: s)! }

import SwiftData
@testable import ArmoryKit

/// Containers must outlive their contexts; tests keep them here.
@MainActor private var liveContainers: [ModelContainer] = []

@MainActor func makeTestContext() throws -> ModelContext {
    let container = try ArmoryStore.makeContainer(inMemory: true)
    liveContainers.append(container)
    return container.mainContext
}

private let testFilesPrefix = "ArmoryKitTests-"

/// Everything the tests write goes in here. It's deleted when the test program quits.
/// If a run crashed, the next one deletes what it left.
let testFiles: URL = {
    let fm = FileManager.default
    let temp = fm.temporaryDirectory
    for name in (try? fm.contentsOfDirectory(atPath: temp.path)) ?? [] where name.hasPrefix(testFilesPrefix) {
        guard let pid = pid_t(name.dropFirst(testFilesPrefix.count)), pid > 0, kill(pid, 0) != 0, errno == ESRCH else { continue }
        try? fm.removeItem(at: temp.appending(path: name))
    }
    let folder = temp.appending(path: "\(testFilesPrefix)\(getpid())")
    try! fm.createDirectory(at: folder, withIntermediateDirectories: true)
    atexit { try? FileManager.default.removeItem(at: testFiles) }
    return folder
}()
