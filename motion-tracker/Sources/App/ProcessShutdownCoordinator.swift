import AppKit
import Darwin
import Foundation

/// Graceful teardown when Terminal / VS Code sends SIGINT, SIGTERM, or SIGTSTP (Ctrl+Z).
enum ProcessShutdownCoordinator {
    private static var handlers: [() -> Void] = []
    private static var signalSources: [DispatchSourceSignal] = []
    private static var didInstall = false
    private static var isShuttingDown = false

    @MainActor
    static func registerShutdown(_ handler: @escaping () -> Void) {
        handlers.append(handler)
    }

    @MainActor
    static func installSignalHandlersIfNeeded() {
        guard !didInstall else { return }
        didInstall = true
        for sig: Int32 in [SIGINT, SIGTERM, SIGTSTP] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler {
                Task { @MainActor in
                    gracefulShutdown(trigger: sig)
                }
            }
            source.resume()
            signalSources.append(source)
        }
    }

    @MainActor
    static func gracefulShutdown(trigger: Int32) {
        guard !isShuttingDown else { return }
        isShuttingDown = true
        for handler in handlers.reversed() {
            handler()
        }
        if trigger == SIGTSTP {
            fputs(
                """
                MotionTracker: Ctrl+Z (suspend) leaves AVFoundation in a bad state — capture stopped and exiting.
                Prefer Cmd+Q in the app window, or stop the VS Code task with the trash icon (SIGTERM), not Ctrl+Z.

                """,
                stderr
            )
            exit(0)
        }
        NSApplication.shared.terminate(nil)
    }

    @MainActor
    static func runHandlersForAppTermination() {
        guard !isShuttingDown else { return }
        isShuttingDown = true
        for handler in handlers.reversed() {
            handler()
        }
    }
}

final class MotionTrackerAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        Task { @MainActor in
            ProcessShutdownCoordinator.installSignalHandlersIfNeeded()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if Thread.isMainThread {
            ProcessShutdownCoordinator.runHandlersForAppTermination()
        } else {
            DispatchQueue.main.sync {
                ProcessShutdownCoordinator.runHandlersForAppTermination()
            }
        }
    }
}