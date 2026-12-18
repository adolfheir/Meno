import Foundation

enum ReviewHubLauncher {
    private struct Configuration: Decodable {
        let node: String
        let root: String
        let environment: [String: String]?
    }

    private static func configuration() throws -> Configuration {
        let support = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/cmux-review-hub")
        let file = ProcessInfo.processInfo.environment["RSI_HUB_LAUNCHER"].map { URL(fileURLWithPath: $0) } ?? support.appendingPathComponent("launcher.json")
        do {
            let data = try Data(contentsOf: file)
            return try JSONDecoder().decode(Configuration.self, from: data)
        } catch {
            throw failure("找不到 Review Hub 启动配置。请在 Hub 项目中运行 node scripts/configure-launcher.mjs。")
        }

    }

    private final class LocalRequests: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }

    private static let session = URLSession(configuration: .ephemeral, delegate: LocalRequests(), delegateQueue: nil)

    private static func request<T: Decodable>(_ path: String, body: [String: Bool]? = nil) async throws -> T {
        let config = try configuration()
        let values = [ProcessInfo.processInfo.environment, config.environment ?? [:]]
        let portText = values.flatMap { [$0["RSI_HUB_PORT"], $0["REVIEW_HUB_PORT"]] }
            .compactMap { $0 }.first { !$0.isEmpty } ?? "4318"
        guard let port = UInt16(portText), port > 0,
              let url = URL(string: "http://127.0.0.1:\(port)" + path) else {
            throw failure("Review Hub 的端口配置无效。")
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 3)
        if let body {
            request.httpMethod = "POST"
            request.httpBody = try JSONEncoder().encode(body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue("1", forHTTPHeaderField: "X-RSI-Hub")
        }
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw failure("Review Hub 接口不可用。") }
        return try JSONDecoder().decode(T.self, from: data)
    }

    enum Monitoring: Equatable { case offline, online(Bool) }

    static func monitoring() async throws -> Monitoring {
        struct Sidebar: Decodable { let reviewEnabled: Bool; let monitoringEnabled: Bool? }
        do {
            let result: Sidebar = try await request("/api/sidebar")
            guard result.reviewEnabled, let enabled = result.monitoringEnabled else { throw failure("Hub 未启用 PR 审查插件。") }
            return .online(enabled)
        } catch let error as URLError where error.code == .cannotConnectToHost {
            return .offline
        }
    }

    static func setMonitoring(_ enabled: Bool) async throws -> Monitoring {
        switch try await monitoring() {
        case .offline:
            guard enabled else { return .offline }
            try await launch(openBoard: false)
        case .online(let current) where current == enabled: return .online(current)
        case .online: break
        }
        struct Result: Decodable { let enabled: Bool }
        let result: Result = try await request("/api/plugins/review/monitoring", body: ["enabled": enabled])
        guard result.enabled == enabled else { throw failure("Review Hub 未确认监听状态。") }
        return .online(result.enabled)
    }

    static func launch(openBoard: Bool) async throws {
        let config = try configuration()
        let root = URL(fileURLWithPath: config.root, isDirectory: true)
        let script = root.appendingPathComponent("scripts/launch.mjs")
        guard FileManager.default.isExecutableFile(atPath: config.node),
              FileManager.default.isReadableFile(atPath: script.path) else {
            throw failure("Review Hub 的启动路径已失效，请重新运行启动配置脚本。")
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: config.node)
        process.currentDirectoryURL = root
        process.arguments = [script.path, openBoard ? "--browser" : "--background"]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            process.terminationHandler = { child in
                if child.terminationStatus == 0 {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: failure("Review Hub 启动失败，请检查其启动配置和 hub.log。"))
                }
            }
            do { try process.run() }
            catch { continuation.resume(throwing: error) }
        }
    }

    private static func failure(_ message: String) -> NSError {
        NSError(domain: "Meno.ReviewHub", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }
}
