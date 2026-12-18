import Foundation

enum ReviewHubLauncher {
    private struct Configuration: Decodable {
        let node: String
        let root: String
    }

    static func launch(openBoard: Bool) async throws {
        let support = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/cmux-review-hub")
        let config: Configuration
        do {
            let data = try Data(contentsOf: support.appendingPathComponent("launcher.json"))
            config = try JSONDecoder().decode(Configuration.self, from: data)
        } catch {
            throw failure("找不到 Review Hub 启动配置。请在 Hub 项目中运行 node scripts/configure-launcher.mjs。")
        }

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
