import CoreMedia
import Foundation
import QuartzCore
import Vision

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
        showDebugLabels: Bool,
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
                self.run3D(
                    pixelBuffer: pixelBuffer,
                    captureHostTime: captureHostTime,
                    start: start,
                    showDebugLabels: showDebugLabels,
                    completion: completion
                )
            case .vision2DComparison:
                self.run2D(
                    pixelBuffer: pixelBuffer,
                    captureHostTime: captureHostTime,
                    start: start,
                    showDebugLabels: showDebugLabels,
                    completion: completion
                )
            }
        }
    }

    private func run3D(
        pixelBuffer: CVPixelBuffer,
        captureHostTime: TimeInterval,
        start: TimeInterval,
        showDebugLabels: Bool,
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
            var samples3D: [Pose3DJointSample] = []
            var connections: [(String, String)] = []
            var detectedKeys = Set<String>()

            for jointName in observation.availableJointNames {
                let key = jointName.stableKey
                guard let point3D = try? observation.recognizedPoint(jointName) else { continue }
                guard let pointImage = try? observation.pointInImage(jointName) else { continue }

                let translation = point3D.position.translationVector
                detectedKeys.insert(key)
                samples3D.append(
                    Pose3DJointSample(
                        id: key,
                        rootRelativeTranslation: translation,
                        imageNormalizedX: CGFloat(pointImage.x),
                        imageNormalizedY: CGFloat(1.0 - pointImage.y),
                        isDetected: true
                    )
                )
                overlays.append(
                    PoseJointOverlay(
                        id: key,
                        normalizedX: CGFloat(pointImage.x),
                        normalizedY: CGFloat(1.0 - pointImage.y),
                        isValid: true,
                        label: key,
                        showDebugLabel: showDebugLabels
                    )
                )
                if let parent = observation.parentJointName(jointName) {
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

            let missing = PoseRequiredJoints.stableKeys(for: PoseRequiredJoints.trackingMinimum)
                .filter { !detectedKeys.contains($0) }
            let quality: TrackingQuality
            let detail: String
            if missing.isEmpty {
                quality = .tracking
                detail = "All required landmarks detected"
            } else if missing.count >= 3 {
                quality = .degraded
                detail = "Missing multiple required landmarks"
            } else {
                quality = .degraded
                detail = "Partial — missing: \(missing.joined(separator: ", "))"
            }

            let result = PoseProcessingResult(
                mode: .vision3D,
                joints: overlays,
                samples3D: samples3D,
                boneConnections: connections,
                jointCount: overlays.count,
                supportedJointNames: last3DJointNames,
                processingSeconds: end - start,
                captureHostTime: captureHostTime,
                pipelineLatencySeconds: end - captureHostTime,
                observationAvailable: true,
                trackingQuality: quality,
                trackingDetail: detail,
                missingRequiredJoints: missing,
                coordinateNotes:
                    "3D: recognizedPoint positions are root-relative transforms (meters). "
                    + "Overlay uses pointInImage. See docs/POSE_COORDINATES.md.",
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
        showDebugLabels: Bool,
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
                let key = (name as NSString) as String
                overlays.append(
                    PoseJointOverlay(
                        id: key,
                        normalizedX: CGFloat(point.location.x),
                        normalizedY: CGFloat(1.0 - point.location.y),
                        isValid: true,
                        label: "2D:\(key)",
                        showDebugLabel: showDebugLabels
                    )
                )
            }

            let result = PoseProcessingResult(
                mode: .vision2DComparison,
                joints: overlays,
                samples3D: [],
                boneConnections: [],
                jointCount: overlays.count,
                supportedJointNames: observation.availableJointNames.map { ($0 as NSString) as String },
                processingSeconds: end - start,
                captureHostTime: captureHostTime,
                pipelineLatencySeconds: end - captureHostTime,
                observationAvailable: true,
                trackingQuality: .tracking,
                trackingDetail: "2D diagnostic mode",
                missingRequiredJoints: [],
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
            samples3D: [],
            boneConnections: [],
            jointCount: 0,
            supportedJointNames: last3DJointNames,
            processingSeconds: end - start,
            captureHostTime: captureHostTime,
            pipelineLatencySeconds: end - captureHostTime,
            observationAvailable: false,
            trackingQuality: .lost,
            trackingDetail: mode == .vision3D ? "No 3D observation" : "No 2D observation",
            missingRequiredJoints: PoseRequiredJoints.stableKeys(for: PoseRequiredJoints.trackingMinimum),
            coordinateNotes: mode == .vision3D ? "No 3D observation" : "No 2D observation",
            heightEstimationNote: "N/A"
        )
        DispatchQueue.main.async { completion(result) }
    }
}