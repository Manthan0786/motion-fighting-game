import AVFoundation
import AppKit
import Foundation

/// Camera privacy helpers (Terminal-launched SPM binary vs app bundle).
enum CameraAuthorization {
    static func videoStatus() -> AVAuthorizationStatus {
        AVCaptureDevice.authorizationStatus(for: .video)
    }

    /// Name shown in System Settings → Privacy & Security → Camera.
    static func privacySettingsAppLabel() -> String {
        if let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String,
           !name.isEmpty,
           Bundle.main.bundlePath.hasSuffix(".app")
        {
            return name
        }
        if let term = ProcessInfo.processInfo.environment["TERM_PROGRAM"], term == "Apple_Terminal" {
            return "Terminal"
        }
        if let term = ProcessInfo.processInfo.environment["TERM_PROGRAM"] {
            return term
        }
        let process = ProcessInfo.processInfo.processName
        if process == "MotionTracker" { return "MotionTracker" }
        return "Terminal or \(process)"
    }

    static func deniedMessage() -> String {
        let app = privacySettingsAppLabel()
        return """
        Camera access is denied. Open System Settings → Privacy & Security → Camera, turn on **\(app)** (or **MotionTracker** if you run the built app), then **quit and restart** this program.
        """
    }

    static func noFramesMessage(fps: Double) -> String {
        let app = privacySettingsAppLabel()
        return """
        Camera FPS is \(String(format: "%.1f", fps)) — no video frames. Enable **\(app)** under Privacy & Security → Camera, close other apps using the camera, click **Refresh cameras**, choose **MacBook camera**, then **Start preview**.
        """
    }

    static func emptyDeviceListMessage() -> String {
        "No cameras found. Click Refresh cameras. On macOS Sequoia, grant Camera access first; Continuity iPhone needs USB/wireless Continuity Camera enabled."
    }

    @MainActor
    static func openCameraPrivacySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") else { return }
        NSWorkspace.shared.open(url)
    }

    static func requestVideoAccess() async -> Bool {
        await withCheckedContinuation { continuation in
            AVCaptureDevice.requestAccess(for: .video) { granted in
                continuation.resume(returning: granted)
            }
        }
    }
}