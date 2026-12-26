import Foundation
import Darwin

public struct AppRelaunchRequest: Equatable {
    public let parentPID: Int32
    public let iconBundle: String?
    public init?(arguments: [String]) {
        guard let index = arguments.firstIndex(of: "--relaunch-parent"), index + 1 < arguments.count,
              let pid = Int32(arguments[index + 1]), pid > 1 else { return nil }
        parentPID = pid
        if let index = arguments.firstIndex(of: "--reopen-icon-settings") {
            guard index + 1 < arguments.count else { return nil }
            let bundle = arguments[index + 1]
            guard !bundle.isEmpty, bundle.utf8.count <= 256, bundle.contains("."),
                  bundle.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || "._-".contains($0)) }) else { return nil }
            iconBundle = bundle
        } else { iconBundle = nil }
    }

    /// Do not register a second status item while the previous copy is
    /// releasing its visibility assertion. Only ESRCH proves it has exited.
    public func waitForParent(timeout: TimeInterval = 6) -> Bool {
        guard parentPID != getpid() else { return false }
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        while kill(parentPID, 0) == 0 || errno != ESRCH {
            if ProcessInfo.processInfo.systemUptime >= deadline { return false }
            usleep(50_000)
        }
        return true
    }
}
