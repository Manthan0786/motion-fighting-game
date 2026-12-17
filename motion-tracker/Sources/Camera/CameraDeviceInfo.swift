import AVFoundation
import Foundation

/// Metadata for one selectable capture device (Mac built-in or Continuity iPhone).
struct CameraDeviceInfo: Identifiable, Hashable {
    let id: String
    let device: AVCaptureDevice
    let displayName: String
    let modelID: String
    let uniqueID: String
    let deviceType: AVCaptureDevice.DeviceType
    let position: AVCaptureDevice.Position
    let isContinuityiPhone: Bool
    let category: CameraCategory

    enum CameraCategory: String {
        case macBuiltIn = "Mac built-in"
        case continuityiPhone = "Continuity iPhone"
        case external = "External"
    }
}

enum CameraDiscovery {
    /// Enumerates video devices including Continuity Camera (`externalUnknown`).
    static func discoverCameras() -> [CameraDeviceInfo] {
        var types: [AVCaptureDevice.DeviceType] = [
            .builtInWideAngleCamera,
            .external,
        ]
        if #available(macOS 14.0, *) {
            types.append(.externalUnknown)
        }
        let session = AVCaptureDevice.DiscoverySession(
            deviceTypes: types,
            mediaType: .video,
            position: .unspecified
        )
        return session.devices.map { device in
            let continuity = isLikelyContinuityiPhone(device)
            let category: CameraDeviceInfo.CameraCategory
            if continuity {
                category = .continuityiPhone
            } else if device.deviceType == .builtInWideAngleCamera {
                category = .macBuiltIn
            } else {
                category = .external
            }
            return CameraDeviceInfo(
                id: device.uniqueID,
                device: device,
                displayName: device.localizedName,
                modelID: device.modelID,
                uniqueID: device.uniqueID,
                deviceType: device.deviceType,
                position: device.position,
                isContinuityiPhone: continuity,
                category: category
            )
        }
        .sorted { lhs, rhs in
            if lhs.category == rhs.category {
                return lhs.displayName < rhs.displayName
            }
            return lhs.category.rawValue < rhs.category.rawValue
        }
    }

     private static func isLikelyContinuityiPhone(_ device: AVCaptureDevice) -> Bool {
        let name = device.localizedName.lowercased()
        let model = device.modelID.lowercased()
        if name.contains("iphone") || model.contains("iphone") {
            return true
        }
        if device.deviceType == .external,
           (name.contains("continuity") || name.contains("apple") || model.hasPrefix("iphone"))
        {
            return true
        }
        return false
    }

    /// On macOS, `supportedDepthDataFormats` is not exposed on `AVCaptureDevice.Format`; depth must be probed differently.
    static func depthFormatSummary(for device: AVCaptureDevice) -> String {
        #if os(macOS)
        _ = device
        return "AVCaptureDevice.Format.supportedDepthDataFormats is unavailable on macOS; assume no attached depth stream unless measured otherwise."
        #else
        let depthFormats = device.formats.filter { !$0.supportedDepthDataFormats.isEmpty }
        if depthFormats.isEmpty {
            return "No depth-capable formats reported"
        }
        return "\(depthFormats.count) format(s) list supported depth data formats"
        #endif
    }
}