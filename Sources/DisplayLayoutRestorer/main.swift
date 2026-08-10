@preconcurrency import AppKit
@preconcurrency import CoreGraphics
import Foundation

private struct Options {
    let restoreScript: String
    let requiredSerials: Set<UInt32>
    let debounceSeconds: TimeInterval
    let startupDelaySeconds: TimeInterval
    let retryCount: Int
    let retryDelaySeconds: TimeInterval
    let checkOnly: Bool

    static func parse(_ arguments: [String]) throws -> Options {
        var restoreScript: String?
        var requiredSerials = Set<UInt32>()
        var debounceSeconds: TimeInterval = 3
        var startupDelaySeconds: TimeInterval = 5
        var retryCount = 8
        var retryDelaySeconds: TimeInterval = 3
        var checkOnly = false

        var index = 1
        while index < arguments.count {
            let argument = arguments[index]

            if argument == "--check" {
                checkOnly = true
                index += 1
                continue
            }

            guard index + 1 < arguments.count else {
                throw OptionError("Missing value for \(argument)")
            }

            let value = arguments[index + 1]
            switch argument {
            case "--restore-script":
                restoreScript = value
            case "--serial":
                let normalized = value.hasPrefix("s") ? String(value.dropFirst()) : value
                guard let serial = UInt32(normalized), serial != 0 else {
                    throw OptionError("Invalid display serial: \(value)")
                }
                requiredSerials.insert(serial)
            case "--debounce":
                guard let parsed = TimeInterval(value), parsed >= 0 else {
                    throw OptionError("Invalid debounce duration: \(value)")
                }
                debounceSeconds = parsed
            case "--startup-delay":
                guard let parsed = TimeInterval(value), parsed >= 0 else {
                    throw OptionError("Invalid startup delay: \(value)")
                }
                startupDelaySeconds = parsed
            case "--retry-count":
                guard let parsed = Int(value), parsed >= 0 else {
                    throw OptionError("Invalid retry count: \(value)")
                }
                retryCount = parsed
            case "--retry-delay":
                guard let parsed = TimeInterval(value), parsed > 0 else {
                    throw OptionError("Invalid retry delay: \(value)")
                }
                retryDelaySeconds = parsed
            default:
                throw OptionError("Unknown option: \(argument)")
            }
            index += 2
        }

        guard !requiredSerials.isEmpty else {
            throw OptionError("At least one --serial is required")
        }

        if !checkOnly {
            guard let restoreScript else {
                throw OptionError("--restore-script is required")
            }
            guard FileManager.default.isExecutableFile(atPath: restoreScript) else {
                throw OptionError("Restore script is missing or not executable: \(restoreScript)")
            }
        }

        return Options(
            restoreScript: restoreScript ?? "",
            requiredSerials: requiredSerials,
            debounceSeconds: debounceSeconds,
            startupDelaySeconds: startupDelaySeconds,
            retryCount: retryCount,
            retryDelaySeconds: retryDelaySeconds,
            checkOnly: checkOnly
        )
    }
}

private struct OptionError: LocalizedError {
    let message: String

    init(_ message: String) {
        self.message = message
    }

    var errorDescription: String? { message }
}

private final class DisplayLayoutRestorer: @unchecked Sendable {
    private let options: Options
    private var scheduledAttempt: DispatchWorkItem?
    private var wakeObserver: NSObjectProtocol?
    private var isRestoring = false
    private var ignoreEventsUntil = Date.distantPast

    init(options: Options) {
        self.options = options
    }

    func start() throws {
        let callbackResult = CGDisplayRegisterReconfigurationCallback(
            displayReconfigurationCallback,
            Unmanaged.passUnretained(self).toOpaque()
        )
        guard callbackResult == .success else {
            throw OptionError("Could not register the display callback (CGError \(callbackResult.rawValue))")
        }

        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.scheduleRestore(
                reason: "system wake",
                after: self?.options.startupDelaySeconds ?? 5,
                retriesRemaining: self?.options.retryCount ?? 0
            )
        }

        log("Watching for wake and display reconnect events; required serials: \(serialList(options.requiredSerials))")
        scheduleRestore(
            reason: "agent startup",
            after: options.startupDelaySeconds,
            retriesRemaining: options.retryCount
        )
    }

    func handleDisplayReconfiguration(display: CGDirectDisplayID, flags: CGDisplayChangeSummaryFlags) {
        guard !flags.contains(.beginConfigurationFlag) else { return }

        let reconnectFlags: CGDisplayChangeSummaryFlags = [.addFlag, .enabledFlag]
        guard !flags.intersection(reconnectFlags).isEmpty else { return }

        scheduleRestore(
            reason: "display \(display) reconnected or enabled",
            after: options.debounceSeconds,
            retriesRemaining: options.retryCount
        )
    }

    private func scheduleRestore(reason: String, after delay: TimeInterval, retriesRemaining: Int) {
        dispatchPrecondition(condition: .onQueue(.main))

        guard !isRestoring, Date() >= ignoreEventsUntil else { return }

        scheduledAttempt?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.attemptRestore(reason: reason, retriesRemaining: retriesRemaining)
        }
        scheduledAttempt = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
        log("Scheduled restore after \(String(format: "%.1f", delay))s (\(reason))")
    }

    private func attemptRestore(reason: String, retriesRemaining: Int) {
        dispatchPrecondition(condition: .onQueue(.main))
        scheduledAttempt = nil

        guard !isRestoring, Date() >= ignoreEventsUntil else { return }

        let online = onlineDisplaySerials()
        let missing = options.requiredSerials.subtracting(online)
        guard missing.isEmpty else {
            if retriesRemaining > 0 {
                log("Waiting for displays: \(serialList(missing)); \(retriesRemaining) retries remain")
                scheduleRestore(
                    reason: reason,
                    after: options.retryDelaySeconds,
                    retriesRemaining: retriesRemaining - 1
                )
            } else {
                log("Restore skipped; displays still unavailable: \(serialList(missing))")
            }
            return
        }

        runRestoreScript(reason: reason)
    }

    private func runRestoreScript(reason: String) {
        isRestoring = true
        scheduledAttempt?.cancel()
        scheduledAttempt = nil

        let process = Process()
        process.executableURL = URL(fileURLWithPath: options.restoreScript)
        process.standardOutput = FileHandle.standardOutput
        process.standardError = FileHandle.standardError
        process.terminationHandler = { [weak self] completedProcess in
            DispatchQueue.main.async {
                guard let self else { return }
                self.isRestoring = false
                self.ignoreEventsUntil = Date().addingTimeInterval(10)

                if completedProcess.terminationStatus == 0 {
                    log("Display layout restored successfully (\(reason))")
                } else {
                    log("Restore script failed with status \(completedProcess.terminationStatus) (\(reason))")
                }
            }
        }

        do {
            log("Running restore script (\(reason))")
            try process.run()
        } catch {
            isRestoring = false
            ignoreEventsUntil = Date().addingTimeInterval(10)
            log("Could not launch restore script: \(error.localizedDescription)")
        }
    }
}

private func displayReconfigurationCallback(
    display: CGDirectDisplayID,
    flags: CGDisplayChangeSummaryFlags,
    userInfo: UnsafeMutableRawPointer?
) {
    guard let userInfo else { return }
    let restorer = Unmanaged<DisplayLayoutRestorer>.fromOpaque(userInfo).takeUnretainedValue()
    DispatchQueue.main.async {
        restorer.handleDisplayReconfiguration(display: display, flags: flags)
    }
}

private func onlineDisplaySerials() -> Set<UInt32> {
    var count: UInt32 = 0
    guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 0 else {
        return []
    }

    var displays = [CGDirectDisplayID](repeating: 0, count: Int(count))
    guard CGGetOnlineDisplayList(count, &displays, &count) == .success else {
        return []
    }

    return Set(displays.prefix(Int(count)).compactMap { display in
        let serial = CGDisplaySerialNumber(display)
        return serial == 0 ? nil : serial
    })
}

private func serialList(_ serials: Set<UInt32>) -> String {
    serials.sorted().map { "s\($0)" }.joined(separator: ", ")
}

private func log(_ message: String) {
    let timestamp = ISO8601DateFormatter().string(from: Date())
    FileHandle.standardOutput.write(Data("[\(timestamp)] \(message)\n".utf8))
}

private func printUsage() {
    let executable = URL(fileURLWithPath: CommandLine.arguments[0]).lastPathComponent
    FileHandle.standardError.write(
        Data(
            """
            Usage:
              \(executable) --restore-script PATH --serial SERIAL [--serial SERIAL ...]
              \(executable) --check --serial SERIAL [--serial SERIAL ...]

            Options:
              --debounce SECONDS       Delay after a reconnect event (default: 3)
              --startup-delay SECONDS  Delay after launch or wake (default: 5)
              --retry-count COUNT      Retries while displays wake up (default: 8)
              --retry-delay SECONDS    Delay between retries (default: 3)
            """.utf8
        )
    )
}

do {
    let options = try Options.parse(CommandLine.arguments)
    if options.checkOnly {
        let online = onlineDisplaySerials()
        let missing = options.requiredSerials.subtracting(online)
        print("Online display serials: \(serialList(online))")
        if missing.isEmpty {
            print("All required displays are online.")
            exit(EXIT_SUCCESS)
        }
        print("Missing required displays: \(serialList(missing))")
        exit(EXIT_FAILURE)
    }

    let restorer = DisplayLayoutRestorer(options: options)
    try restorer.start()
    RunLoop.main.run()
} catch {
    FileHandle.standardError.write(Data("Error: \(error.localizedDescription)\n".utf8))
    printUsage()
    exit(EXIT_FAILURE)
}
