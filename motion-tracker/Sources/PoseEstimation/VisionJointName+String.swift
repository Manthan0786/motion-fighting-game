import Foundation
import Vision

extension VNHumanBodyPose3DObservation.JointName {
    var stableKey: String {
        (self as NSString) as String
    }
}