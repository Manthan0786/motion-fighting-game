import AVFoundation
import SwiftUI

struct CameraPreviewRepresentable: NSViewRepresentable {
    let session: AVCaptureSession

    func makeNSView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.session = session
        return view
    }

    func updateNSView(_ nsView: PreviewView, context: Context) {
        nsView.session = session
    }
}

final class PreviewView: NSView {
    let previewLayer = AVCaptureVideoPreviewLayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        previewLayer.videoGravity = .resizeAspectFill
        layer?.addSublayer(previewLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        previewLayer.frame = bounds
    }

    var session: AVCaptureSession? {
        get { previewLayer.session }
        set { previewLayer.session = newValue }
    }
}

struct ContentView: View {
    @ObservedObject var model: TrackingViewModel

    var body: some View {
        HSplitView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Motion Tracker — Milestone 0")
                    .font(.title2.bold())

                Picker("Camera", selection: $model.selectedCameraID) {
                    ForEach(model.cameras) { cam in
                        Text("\(cam.category.rawValue): \(cam.displayName)")
                            .tag(Optional(cam.id))
                    }
                }
                .onChange(of: model.selectedCameraID) { _, _ in
                    model.stopCamera()
                }

                if let selected = model.cameras.first(where: { $0.id == model.selectedCameraID }) {
                    GroupBox("Device metadata") {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Name: \(selected.displayName)")
                            Text("Model: \(selected.modelID)")
                            Text("Unique ID: \(selected.uniqueID)")
                            Text("AVFoundation type: \(selected.deviceType.rawValue)")
                            Text("Continuity iPhone: \(selected.isContinuityiPhone ? "yes" : "no")")
                            Text("Depth formats: \(model.captureService.depthAvailabilityNote)")
                        }
                        .font(.caption)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                Picker("Pose pipeline", selection: $model.poseMode) {
                    Text("3D — VNDetectHumanBodyPose3DRequest").tag(PoseStreamMode.vision3D)
                    Text("2D comparison — VNDetectHumanBodyPoseRequest").tag(PoseStreamMode.vision2DComparison)
                }
                .pickerStyle(.radioGroup)

                HStack {
                    Button("Refresh cameras") { model.refreshCameras() }
                    Button(model.captureService.isRunning ? "Stop" : "Start preview") {
                        if model.captureService.isRunning {
                            model.stopCamera()
                        } else {
                            model.startSelectedCamera()
                        }
                    }
                    .keyboardShortcut(.defaultAction)
                }

                metricsPanel
                posePanel

                if let error = model.errorMessage {
                    Text(error).foregroundStyle(.red)
                }

                Spacer()
            }
            .padding()
            .frame(minWidth: 360, maxWidth: 420)

            ZStack {
                CameraPreviewRepresentable(session: model.captureService.session)
                    .background(Color.black)
                if let pose = model.lastPose {
                    SkeletonOverlayView(
                        joints: pose.joints,
                        mode: pose.mode,
                        connections: pose.boneConnections
                    )
                }
                VStack {
                    Text(model.poseMode.bannerTitle)
                        .font(.caption.bold())
                        .padding(6)
                        .background(.black.opacity(0.6))
                        .foregroundStyle(model.poseMode == .vision3D ? .green : .orange)
                        .cornerRadius(6)
                    Spacer()
                }
                .padding()
            }
        }
        .frame(minWidth: 900, minHeight: 560)
        .onAppear { model.refreshCameras() }
    }

    private var metricsPanel: some View {
        GroupBox("Performance (internal pipeline)") {
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                GridRow {
                    Text("Camera FPS (measured)")
                    Text(String(format: "%.1f", model.metrics.cameraFPS))
                }
                GridRow {
                    Text("Pose updates / sec")
                    Text(String(format: "%.1f", model.metrics.poseUpdatesPerSecond))
                }
                GridRow {
                    Text("Vision processing (last / median / p95 ms)")
                    Text(String(
                        format: "%.1f / %.1f / %.1f",
                        model.metrics.lastProcessingMs,
                        model.metrics.medianProcessingMs,
                        model.metrics.p95ProcessingMs
                    ))
                }
                GridRow {
                    Text("Capture callback → pose result (median / p95 ms)")
                    Text(String(format: "%.1f / %.1f", model.metrics.medianPipelineMs, model.metrics.p95PipelineMs))
                }
                GridRow {
                    Text("Dropped pose frames")
                    Text("\(model.metrics.droppedPoseFrames)")
                }
                GridRow {
                    Text("Active format")
                    Text(model.captureService.activeFormatDescription)
                }
            }
            .font(.caption)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var posePanel: some View {
        GroupBox("Latest pose") {
            VStack(alignment: .leading, spacing: 4) {
                if let pose = model.lastPose {
                    Text("Observation: \(pose.observationAvailable ? "yes" : "no")")
                    Text("Joints in overlay: \(pose.jointCount)")
                    Text(pose.coordinateNotes).fixedSize(horizontal: false, vertical: true)
                    Text(pose.heightEstimationNote)
                    if !pose.supportedJointNames.isEmpty {
                        Text("Supported / available joint names (\(pose.supportedJointNames.count)): \(pose.supportedJointNames.joined(separator: ", "))")
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    Text("Start preview with a person in frame.")
                }
            }
            .font(.caption)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

}
