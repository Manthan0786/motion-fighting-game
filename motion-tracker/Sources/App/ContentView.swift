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
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Motion Tracker — Milestone 1")
                        .font(.title2.bold())

                    trainingGuidanceSection
                    cameraSection
                    calibrationSection
                    posePipelineSection
                    udpSection
                    controlButtons
                    trackingPanel
                    metricsPanel
                    posePanel

                    if let error = model.errorMessage {
                        Text(error).foregroundStyle(.red).font(.caption)
                    }
                }
                .padding()
            }
            .frame(minWidth: 380, maxWidth: 440)

            ZStack {
                CameraPreviewRepresentable(session: model.captureService.session)
                    .background(Color.black)
                if let pose = model.lastPose {
                    SkeletonOverlayView(
                        joints: pose.joints,
                        mode: pose.mode,
                        connections: pose.boneConnections,
                        trackingQuality: model.trackingQuality
                    )
                }
                overlayBanners
                previewGuidanceBanner
            }
        }
        .frame(minWidth: 960, minHeight: 600)
        .onAppear { model.refreshCameras() }
    }

    private var trainingGuidanceSection: some View {
        Group {
            if model.trainingGuidance.severity != .none {
                GroupBox("Training / game pose") {
                    VStack(alignment: .leading, spacing: 6) {
                        Label(model.trainingGuidance.headline, systemImage: "figure.stand")
                            .font(.subheadline.bold())
                            .foregroundStyle(guidanceAccent)
                        ForEach(model.trainingGuidance.tips, id: \.self) { tip in
                            Text("• \(tip)")
                                .font(.caption)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Text("Streaming to Godot continues — fix pose when you can.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private var guidanceAccent: Color {
        switch model.trainingGuidance.severity {
        case .none: return .primary
        case .caution: return .orange
        case .important: return .orange
        }
    }

    private var previewGuidanceBanner: some View {
        Group {
            if model.trainingGuidance.severity != .none, model.captureService.isRunning {
                VStack {
                    Spacer()
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: model.trainingGuidance.likelySeated ? "figure.stand" : "exclamationmark.triangle.fill")
                        VStack(alignment: .leading, spacing: 2) {
                            Text(model.trainingGuidance.headline).font(.caption.bold())
                            Text(model.trainingGuidance.tips.first ?? "")
                                .font(.caption2)
                        }
                        Spacer()
                    }
                    .padding(10)
                    .frame(maxWidth: 420, alignment: .leading)
                    .background(.orange.opacity(0.92))
                    .foregroundStyle(.black)
                    .cornerRadius(8)
                    .padding(.bottom, 16)
                }
                .padding(.horizontal)
                .allowsHitTesting(false)
            }
        }
    }

    private var overlayBanners: some View {
        VStack(alignment: .leading) {
            HStack {
                Text(model.poseMode.bannerTitle)
                    .font(.caption.bold())
                Spacer()
                trackingBadge
            }
            .padding(6)
            .background(.black.opacity(0.65))
            .cornerRadius(6)
            Spacer()
        }
        .padding()
    }

    private var trackingBadge: some View {
        Text(model.trackingQuality.displayName)
            .font(.caption.bold())
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(trackingColor.opacity(0.25))
            .foregroundStyle(trackingColor)
            .cornerRadius(4)
    }

    private var trackingColor: Color {
        switch model.trackingQuality {
        case .tracking: return .green
        case .degraded: return .yellow
        case .lost: return .red
        }
    }

    private var cameraSection: some View {
        GroupBox("Camera source") {
            VStack(alignment: .leading, spacing: 8) {
                Picker("Active source", selection: $model.activeCameraSource) {
                    ForEach(TrackingViewModel.CameraSourceChoice.allCases) { choice in
                        Text(choice.rawValue).tag(choice)
                    }
                }
                .pickerStyle(.radioGroup)
                .onChange(of: model.activeCameraSource) { _, _ in
                    model.switchCameraSourceAndRestart()
                }

                if model.activeCameraSource == .macBuiltIn {
                    if model.macCameras.isEmpty {
                        Text("No Mac built-in camera detected.").font(.caption).foregroundStyle(.secondary)
                    } else {
                        Picker("Mac device", selection: $model.selectedMacCameraID) {
                            ForEach(model.macCameras) { cam in
                                Text(cam.displayName).tag(Optional(cam.id))
                            }
                        }
                        .onChange(of: model.selectedMacCameraID) { _, _ in model.applyHotCameraSwitch() }
                    }
                } else {
                    if model.iPhoneCameras.isEmpty {
                        Text("No Continuity iPhone detected. Use USB or wireless Continuity Camera, then Refresh.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Picker("iPhone device", selection: $model.selectediPhoneCameraID) {
                            ForEach(model.iPhoneCameras) { cam in
                                Text(cam.displayName).tag(Optional(cam.id))
                            }
                        }
                        .onChange(of: model.selectediPhoneCameraID) { _, _ in model.applyHotCameraSwitch() }
                    }
                }

                if let selected = model.resolvedSelectedDevice {
                    deviceMetadata(selected)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func deviceMetadata(_ selected: CameraDeviceInfo) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Name: \(selected.displayName)")
            Text("Model: \(selected.modelID)")
            Text("Unique ID: \(selected.uniqueID)")
            Text("AVFoundation type: \(selected.deviceType.rawValue)")
            Text("Continuity iPhone: \(selected.isContinuityiPhone ? "yes" : "no")")
            Text("Depth: \(model.captureService.depthAvailabilityNote)")
        }
        .font(.caption)
    }

    private var calibrationSection: some View {
        GroupBox("Calibration") {
            VStack(alignment: .leading, spacing: 6) {
                Text(model.calibration.statusMessage).font(.caption)
                if model.calibration.phase == .capturing {
                    ProgressView(value: model.calibration.progress)
                }
                HStack {
                    Button("Calibrate neutral pose") { model.startCalibration() }
                        .disabled(model.calibration.phase == .capturing || !model.captureService.isRunning)
                    Button("Reset calibration") { model.calibration.reset() }
                }
                Text("For fighting/training: stand, full body (including feet) in frame, then calibrate.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                if let profile = model.calibration.profile {
                    let coverageNote = profile.coverage == .upperBodyOnly ? "upper-body only ⚠️" : "full body"
                    Text("Scale: \(String(format: "%.2f", profile.bodyScaleMeters)) m · \(coverageNote) · joints: \(profile.jointNeutral.count)")
                        .font(.caption2)
                        .foregroundStyle(profile.coverage == .upperBodyOnly ? .orange : .secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var posePipelineSection: some View {
        GroupBox("Pose pipeline") {
            VStack(alignment: .leading, spacing: 6) {
                Picker("Mode", selection: $model.poseMode) {
                    Text("3D — VNDetectHumanBodyPose3DRequest").tag(PoseStreamMode.vision3D)
                    Text("2D comparison — VNDetectHumanBodyPoseRequest").tag(PoseStreamMode.vision2DComparison)
                }
                .pickerStyle(.radioGroup)
                Toggle("Debug skeleton joint labels", isOn: $model.showDebugSkeletonLabels)
            }
        }
    }

    private var udpSection: some View {
        GroupBox("UDP (Milestone 2)") {
            VStack(alignment: .leading, spacing: 6) {
                Toggle("Stream pose to Godot (127.0.0.1:47777)", isOn: $model.udpStreamingEnabled)
                Toggle("Apply calibration normalization to packets", isOn: $model.applyCalibrationToUDP)
                Text("Schema: docs/UDP_PROTOCOL.md").font(.caption2).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var controlButtons: some View {
        HStack {
            Button("Refresh cameras") { model.refreshCameras() }
            Button(model.captureService.isRunning ? "Stop preview" : "Start preview") {
                if model.captureService.isRunning {
                    model.stopCamera()
                } else {
                    model.startSelectedCamera()
                }
            }
            .keyboardShortcut(.defaultAction)
        }
    }

    private var trackingPanel: some View {
        GroupBox("Tracking status") {
            VStack(alignment: .leading, spacing: 4) {
                Text("Quality: \(model.trackingQuality.displayName)")
                Text(model.trackingDetail).font(.caption)
                if let pose = model.lastPose, !pose.missingRequiredJoints.isEmpty, pose.mode == .vision3D {
                    Text("Missing required: \(pose.missingRequiredJoints.joined(separator: ", "))")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                }
            }
            .font(.caption)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var metricsPanel: some View {
        GroupBox("Performance (internal pipeline)") {
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                GridRow {
                    Text("Camera FPS")
                    Text(String(format: "%.1f", model.metrics.cameraFPS))
                }
                GridRow {
                    Text("Pose updates / sec")
                    Text(String(format: "%.1f", model.metrics.poseUpdatesPerSecond))
                }
                GridRow {
                    Text("Vision (last / median / p95 ms)")
                    Text(String(
                        format: "%.1f / %.1f / %.1f",
                        model.metrics.lastProcessingMs,
                        model.metrics.medianProcessingMs,
                        model.metrics.p95ProcessingMs
                    ))
                }
                GridRow {
                    Text("Callback → pose (median / p95 ms)")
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
        GroupBox("Latest 3D landmarks") {
            VStack(alignment: .leading, spacing: 4) {
                if let pose = model.lastPose {
                    Text("Observation: \(pose.observationAvailable ? "yes" : "no") · joints: \(pose.jointCount)/\(pose.supportedJointNames.count)")
                    Text(pose.heightEstimationNote)
                    if !pose.samples3D.isEmpty, pose.mode == .vision3D {
                        ForEach(pose.samples3D.prefix(8)) { sample in
                            Text(String(
                                format: "%@ (%.2f, %.2f, %.2f) m",
                                sample.id,
                                sample.rootRelativeTranslation.x,
                                sample.rootRelativeTranslation.y,
                                sample.rootRelativeTranslation.z
                            ))
                            .font(.caption2)
                        }
                        if pose.samples3D.count > 8 {
                            Text("… \(pose.samples3D.count - 8) more joints").font(.caption2)
                        }
                    }
                    Text(pose.coordinateNotes).font(.caption2).fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("Start preview with a person in frame.")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}