import SwiftUI

struct SkeletonOverlayView: View {
    let joints: [PoseJointOverlay]
    let mode: PoseStreamMode
    let connections: [(String, String)]
    let trackingQuality: TrackingQuality

    private var jointMap: [String: PoseJointOverlay] {
        Dictionary(uniqueKeysWithValues: joints.map { ($0.id, $0) })
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Canvas { context, size in
                    let strokeColor = skeletonColor
                    for (a, b) in connections {
                        guard let ja = jointMap[a], let jb = jointMap[b], ja.isValid, jb.isValid else { continue }
                        var path = Path()
                        path.move(to: CGPoint(x: ja.normalizedX * size.width, y: ja.normalizedY * size.height))
                        path.addLine(to: CGPoint(x: jb.normalizedX * size.width, y: jb.normalizedY * size.height))
                        context.stroke(path, with: .color(strokeColor.opacity(0.9)), lineWidth: 2.5)
                    }
                    for joint in joints where joint.isValid {
                        let center = CGPoint(
                            x: joint.normalizedX * size.width,
                            y: joint.normalizedY * size.height
                        )
                        let rect = CGRect(x: center.x - 5, y: center.y - 5, width: 10, height: 10)
                        context.fill(Path(ellipseIn: rect), with: .color(strokeColor))
                    }
                }
                ForEach(joints.filter { $0.showDebugLabel && $0.isValid }) { joint in
                    Text(shortLabel(joint.label))
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .padding(2)
                        .background(.black.opacity(0.55))
                        .foregroundStyle(skeletonColor)
                        .position(
                            x: joint.normalizedX * geo.size.width,
                            y: joint.normalizedY * geo.size.height - 12
                        )
                }
            }
        }
        .allowsHitTesting(false)
    }

    private var skeletonColor: Color {
        if mode != .vision3D { return .orange }
        switch trackingQuality {
        case .tracking: return .green
        case .degraded: return .yellow
        case .lost: return .red
        }
    }

    private func shortLabel(_ key: String) -> String {
        key
            .replacingOccurrences(of: "human_", with: "")
            .replacingOccurrences(of: "_3D", with: "")
    }
}

extension PoseStreamMode {
    var bannerTitle: String {
        switch self {
        case .vision3D: return "Pose mode: Vision 3D (primary)"
        case .vision2DComparison: return "Pose mode: Vision 2D (comparison only — not 3D)"
        }
    }
}