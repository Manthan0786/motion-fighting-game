import CoreMedia
import Foundation
import QuartzCore
import Vision

enum PoseStreamMode: String, CaseIterable {
    case vision3D = "vision_3d"
    case vision2DComparison = "vision_2d_comparison"
}

struct PoseJointOverlay: Identifiable {
    let id: String
    let normalizedX: CGFloat
    let normalizedY: CGFloat
    let isValid: Bool
    let label: String
}

struct PoseProcessingResult {
    let mode: PoseStreamMode
    let joints: [PoseJointOverlay]
    let boneConnections: [(String, String)]
    let jointCount: Int
    let supportedJointNames: [String]
    let processingSeconds: TimeInterval
    let captureHostTime: TimeInterval
    let pipelineLatencySeconds: TimeInterval
    let observationAvailable: Bool
    let coordinateNotes: String
    let heightEstimationNote: String
}

/// Runs Vision body pose on a background queue; 3D primary, 2D clearly labeled as comparison only.
final class BodyPoseProcessor {
    private let visionQueue = DispatchQueue(label: "vision.pose", qos: .userInitiated)
    private let request3D = VNDetectHumanBodyPose3DRequest()
    private let request2D = VNDetectHumanBodyPoseRequest()

    private(set) var last3DJointNames: [String] = []

    func process(
        sampleBuffer: CMSampleBuffer,
        captureHostTime: TimeInterval,
        mode: PoseStreamMode,
        completion: @escaping (PoseProcessingResult) -> Void
    ) {
        visionQueue.async {
            let start = CACurrentMediaTime()
            guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
                self.finishEmpty(mode: mode, captureHostTime: captureHostTime, start: start, completion: completion)
                return
            }

            switch mode {
            case .vision3D:
                self.run3D(pixelBuffer: pixelBuffer, captureHostTime: captureHostTime, start: start, completion: completion)
            case .vision2DComparison:
                self.run2D(pixelBuffer: pixelBuffer, captureHostTime: captureHostTime, start: start, completion: completion)
            }
        }
    }

    private func run3D(
        pixelBuffer: CVPixelBuffer,
        captureHostTime: TimeInterval,
        start: TimeInterval,
        completion: @escaping (PoseProcessingResult) -> Void
    ) {
        do {
            let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, options: [:])
            try handler.perform([request3D])
            let end = CACurrentMediaTime()
            guard let observation = request3D.results?.first as VNHumanBodyPose3DObservation? else {
                finishEmpty(mode: .vision3D, captureHostTime: captureHostTime, start: start, completion: completion)
                return
            }

            let names = (try? request3D.supportedJointNames) ?? observation.availableJointNames
            last3DJointNames = names.map(\.stableKey)

            var overlays: [PoseJointOverlay] = []
            var connections: [(String, String)] = []
            for jointName in observation.availableJointNames {
                guard let point = try? observation.pointInImage(jointName) else { continue }
                let key = jointName.stableKey
                overlays.append(
                    PoseJointOverlay(
                        id: key,
                        normalizedX: CGFloat(point.x),
                        normalizedY: CGFloat(1.0 - point.y),
                        isValid: true,
                        label: key
                    )
                )
                if let parent = try? observation.parentJointName(jointName) {
                    let parentKey = parent.stableKey
                    if parentKey != key {
                        connections.append((parentKey, key))
                    }
                }
            }

            let heightNote: String
            switch observation.heightEstimation {
            case .measured:
                heightNote = String(format: "bodyHeight %.2f m (measured estimate)", observation.bodyHeight)
            case .reference:
                heightNote = String(format: "bodyHeight %.2f m (reference 1.8 m scale)", observation.bodyHeight)
            @unknown default:
                heightNote = "bodyHeight unavailable"
            }

            let result = PoseProcessingResult(
                mode: .vision3D,
                joints: overlays,
                boneConnections: connections,
                jointCount: overlays.count,
                supportedJointNames: last3DJointNames,
                processingSeconds: end - start,
                captureHostTime: captureHostTime,
                pipelineLatencySeconds: end - captureHostTime,
                observationAvailable: true,
                coordinateNotes:
                    "3D: joint positions are root-relative meters (VNHumanBodyRecognizedPoint3D); "
                    + "overlay uses pointInImage (2D projection). Camera-relative via cameraRelativePosition(_:).",
                heightEstimationNote: heightNote
            )
            DispatchQueue.main.async { completion(result) }
        } catch {
            finishEmpty(mode: .vision3D, captureHostTime: captureHostTime, start: start, completion: completion)
        }
    }

    private func run2D(
        pixelBuffer: CVPixelBuffer,
        captureHostTime: TimeInterval,
        start: TimeInterval,
        completion: @escaping (PoseProcessingResult) -> Void
    ) {
        do {
            let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, options: [:])
            try handler.perform([request2D])
            let end = CACurrentMediaTime()
            guard let observation = request2D.results?.first else {
                finishEmpty(mode: .vision2DComparison, captureHostTime: captureHostTime, start: start, completion: completion)
                return
            }

            let group = try observation.recognizedPoints(.all)
            var overlays: [PoseJointOverlay] = []
            for (name, point) in group {
                guard point.confidence > 0.1 else { continue }
                overlays.append(
                    PoseJointOverlay(
                        id: (name as NSString) as String,
                        normalizedX: CGFloat(point.location.x),
                        normalizedY: CGFloat(1.0 - point.location.y),
                        isValid: true,
                        label: "2D:\(name.rawValue)"
                    )
                )
            }

            let result = PoseProcessingResult(
                mode: .vision2DComparison,
                joints: overlays,
                boneConnections: [],
                jointCount: overlays.count,
                supportedJointNames: observation.availableJointNames.map { ($0 as NSString) as String },
                processingSeconds: end - start,
                captureHostTime: captureHostTime,
                pipelineLatencySeconds: end - captureHostTime,
                observationAvailable: true,
                coordinateNotes: "2D comparison only — normalized image coordinates, not equivalent to 3D depth.",
                heightEstimationNote: "N/A (2D)"
            )
            DispatchQueue.main.async { completion(result) }
        } catch {
            finishEmpty(mode: .vision2DComparison, captureHostTime: captureHostTime, start: start, completion: completion)
        }
    }

    private func finishEmpty(
        mode: PoseStreamMode,
        captureHostTime: TimeInterval,
        start: TimeInterval,
        completion: @escaping (PoseProcessingResult) -> Void
    ) {
        let end = CACurrentMediaTime()
        let result = PoseProcessingResult(
            mode: mode,
            joints: [],
            boneConnections: [],
            jointCount: 0,
            supportedJointNames: last3DJointNames,
            processingSeconds: end - start,
            captureHostTime: captureHostTime,
            pipelineLatencySeconds: end - captureHostTime,
            observationAvailable: false,
            coordinateNotes: mode == .vision3D ? "No 3D observation" : "No 2D observation",
            heightEstimationNote: "N/A"
        )
        DispatchQueue.main.async { completion(result) }
    }
}
