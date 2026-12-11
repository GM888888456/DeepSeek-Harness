import Foundation
import Network

/// Result of probing a connection before opening it.
struct ConnectionTestResult {
    enum PortStatus { case ok, failed, unknown }
    enum WebStatus { case ok, failed, unknown }

    let portStatus: PortStatus
    let webStatus: WebStatus
    let httpStatusCode: Int?
    let errorMessage: String?

    var isReachable: Bool { portStatus == .ok && webStatus == .ok }
}

/// Tests a Harness connection the same way the app does before connecting:
/// first a raw TCP port probe, then an HTTP(S) request against the web UI.
enum ConnectionTester {
    static func test(_ connection: HarnessConnection) async -> ConnectionTestResult {
        guard let (host, port) = connection.hostPort else {
            return ConnectionTestResult(portStatus: .unknown, webStatus: .unknown,
                                        httpStatusCode: nil,
                                        errorMessage: String(localized: "connection.test.invalid"))
        }

        // 1. Raw TCP port probe.
        let portStatus = await probePort(host: host, port: port, timeout: 5)

        // 2. HTTP(S) probe against the web UI.
        var webStatus: ConnectionTestResult.WebStatus = .unknown
        var statusCode: Int?
        var errorMessage: String?

        if portStatus == .ok, let url = URL(string: connection.normalizedURL) {
            do {
                var request = URLRequest(url: url)
                request.timeoutInterval = 8
                request.cachePolicy = .reloadIgnoringLocalCacheData
                let (_, response) = try await URLSession.shared.data(for: request)
                if let http = response as? HTTPURLResponse {
                    statusCode = http.statusCode
                    webStatus = (200..<400).contains(http.statusCode) ? .ok : .failed
                } else {
                    webStatus = .ok
                }
            } catch {
                webStatus = .failed
                errorMessage = error.localizedDescription
            }
        }

        return ConnectionTestResult(portStatus: portStatus, webStatus: webStatus,
                                    httpStatusCode: statusCode, errorMessage: errorMessage)
    }

    /// TCP connect probe using the Network framework.
    private static func probePort(host: String, port: Int,
                                  timeout: TimeInterval) async -> ConnectionTestResult.PortStatus {
        await withCheckedContinuation { continuation in
            guard let portValue = UInt16(exactly: port),
                  let nwPort = NWEndpoint.Port(rawValue: portValue) else {
                continuation.resume(returning: .failed)
                return
            }

            let queue = DispatchQueue(label: "online.xkit.harness.portprobe")
            let connection = NWConnection(host: NWEndpoint.Host(host),
                                          port: nwPort,
                                          using: .tcp)
            let stateBox = CheckedState()

            let finish: (ConnectionTestResult.PortStatus) -> Void = { status in
                if stateBox.swapTrue() {
                    connection.cancel()
                    continuation.resume(returning: status)
                }
            }

            let timeoutWork = DispatchWorkItem { finish(.failed) }
            queue.asyncAfter(deadline: .now() + timeout, execute: timeoutWork)

            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    timeoutWork.cancel()
                    finish(.ok)
                case .failed, .cancelled:
                    timeoutWork.cancel()
                    finish(.failed)
                default:
                    break
                }
            }
            connection.start(queue: queue)
        }
    }
}

/// Small thread-safe one-shot flag.
private final class CheckedState: @unchecked Sendable {
    private var value = false
    private let lock = NSLock()

    func swapTrue() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let old = value
        value = true
        return old
    }
}