import Foundation
import Network

/// Fire-and-forget UDP sender to loopback (Milestone 2).
final class PoseUDPSender {
    private let queue = DispatchQueue(label: "pose.udp", qos: .userInitiated)
    private var connection: NWConnection?
    private let host: NWEndpoint.Host
    private let port: NWEndpoint.Port

    init(host: String = "127.0.0.1", port: UInt16 = PosePacket.defaultPort) {
        self.host = NWEndpoint.Host(host)
        self.port = NWEndpoint.Port(rawValue: port)!
    }

    func start() {
        queue.async {
            let conn = NWConnection(host: self.host, port: self.port, using: .udp)
            conn.stateUpdateHandler = { state in
                if case .failed(let error) = state {
                    NSLog("Pose UDP failed: \(error)")
                }
            }
            conn.start(queue: self.queue)
            self.connection = conn
        }
    }

    func stop() {
        queue.async {
            self.connection?.cancel()
            self.connection = nil
        }
    }

    func stopSynchronously() {
        queue.sync {
            self.connection?.cancel()
            self.connection = nil
        }
    }

    func send(_ packet: PosePacket) {
        guard let data = try? JSONEncoder().encode(packet) else { return }
        queue.async {
            guard let connection = self.connection else { return }
            connection.send(content: data, completion: .contentProcessed { _ in })
        }
    }
}