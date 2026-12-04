// State changes and gesture actions only. It never records finger positions.
// Read the log with: log show --last 10m --predicate 'subsystem == "<bundle id>"'
import Foundation
import os

private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName, category: "native touch")

func log(_ message: String) { logger.notice("\(message, privacy: .public)") }
