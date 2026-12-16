import AVFoundation
import Foundation
import Vision

struct ProbeCamera: Codable {
    let displayName: String
    let modelID: String
    let uniqueID: String
    let deviceType: String
    let isContinuityiPhone: Bool
    let depthFormatSummary: String
}

struct ProbeReport: Codable {
    let macOSVersion: String
    let swiftVersion: String
    let sdkPath: String
    let cameras: [ProbeCamera]
    let vision3DAvailable: Bool
    let supported3DJointCount: Int?
    let supported3DJointNames: [String]?
    let notes: [String]
}

func continuityLikely(_ device: AVCaptureDevice) -> Bool {
    let name = device.localizedName.lowercased()
    let model = device.modelID.lowercased()
    return name.contains("iphone") || model.contains("iphone") || device.deviceType == .external
}

let version = ProcessInfo.processInfo.operatingSystemVersion
let macOSVersion = "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
let sdk = ProcessInfo.processInfo.environment["SDKROOT"] ?? "unknown"

var notes: [String] = []
if sdk == "unknown" {
    notes.append("SDKROOT not set; compile-time Vision availability still confirmed by successful build.")
}

let types: [AVCaptureDevice.DeviceType] = [.builtInWideAngleCamera, .external]
let discovery = AVCaptureDevice.DiscoverySession(deviceTypes: types, mediaType: .video, position: .unspecified)
let cameras = discovery.devices.map { device in
    ProbeCamera(
        displayName: device.localizedName,
        modelID: device.modelID,
        uniqueID: device.uniqueID,
        deviceType: device.deviceType.rawValue,
        isContinuityiPhone: continuityLikely(device),
        depthFormatSummary: "macOS: supportedDepthDataFormats API unavailable on capture formats"
    )
}

var jointCount: Int?
var jointNames: [String]?
let request = VNDetectHumanBodyPose3DRequest()
do {
    let names = try request.supportedJointNames
    jointCount = names.count
    jointNames = names.map { ($0 as NSString) as String }
} catch {
    notes.append("supportedJointNames error: \(error.localizedDescription)")
}

let report = ProbeReport(
    macOSVersion: macOSVersion,
    swiftVersion: "swift \(ProcessInfo.processInfo.processName)",
    sdkPath: sdk,
    cameras: cameras,
    vision3DAvailable: true,
    supported3DJointCount: jointCount,
    supported3DJointNames: jointNames,
    notes: notes
)

let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
let data = try encoder.encode(report)
FileHandle.standardOutput.write(data)
print()