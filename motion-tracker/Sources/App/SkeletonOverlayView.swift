import SwiftUI

struct SkeletonOverlayView: View {
    let joints: [PoseJointOverlay]
    let mode: PoseStreamMode
    let connections: [(String, String)]

    private var jointMap: [String: PoseJointOverlay] {
        Dictionary(uniqueKeysWithValues: joints.map { ($0.id, $0) })
    }

    var body: some View {
        GeometryReader { geo in
            Canvas { context, size in
                let strokeColor: Color = mode == .vision3D ? .green : .orange
                for (a, b) in connections {
                    guard let ja = jointMap[a], let jb = jointMap[b], ja.isValid, jb.isValid else { continue }
                    var path = Path()
                    path.move(to: CGPoint(x: ja.normalizedX * size.width, y: ja.normalizedY * size.height))
                    path.addLine(to: CGPoint(x: jb.normalizedX * size.width, y: jb.normalizedY * size.height))
                    context.stroke(path, with: .color(strokeColor.opacity(0.9)), lineWidth: 2)
                }
                for joint in joints where joint.isValid {
                    let center = CGPoint(
                        x: joint.normalizedX * geo.size.width,
                        y: joint.normalizedY * geo.size.height
                    )
                    let rect = CGRect(x: center.x - 4, y: center.y - 4, width: 8, height: 8)
                    context.fill(Path(ellipseIn: rect), with: .color(strokeColor))
                }
            }
        }
        .allowsHitTesting(false)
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