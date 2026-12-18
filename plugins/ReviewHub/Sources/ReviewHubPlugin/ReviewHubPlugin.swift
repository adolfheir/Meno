import MenoPluginKit
import SwiftUI

@MainActor
public final class ReviewHubPlugin: MenoPlugin, PluginRuntime, ObservableObject {
    @Published private(set) var busy = false
    @Published private(set) var status: String?
    @Published private(set) var failed = false

    public static let definition: PluginDefinition = {
        let module = ReviewHubPlugin()
        return PluginDefinition(
            descriptor: PluginDescriptor(id: "review-hub", name: "PR 审查", summary: "打开本地 Review Hub", symbol: "checklist", version: "1.0"),
            menuEntry: { module.makeView() },
            makePlugin: { _ in module }
        )
    }()

    public func makeView() -> AnyView { AnyView(ReviewHubMenuEntry(plugin: self)) }
    public func makeRuntime() throws -> any PluginRuntime { self }
    public func start() async throws { try await ReviewHubLauncher.launch(openBoard: false) }
    // The same Hub also serves clients outside Meno and has its own lifecycle.
    public func stop() async {}

    func launch(openBoard: Bool) async {
        guard !busy else { return }
        busy = true
        failed = false
        status = openBoard ? "正在打开看板…" : "正在启动后台…"
        defer { busy = false }
        do {
            try await ReviewHubLauncher.launch(openBoard: openBoard)
            status = openBoard ? "已打开看板" : "后台已就绪"
        } catch {
            failed = true
            status = error.localizedDescription
        }
    }
}

private struct ReviewHubMenuEntry: View {
    @ObservedObject var plugin: ReviewHubPlugin

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                Button { Task { await plugin.launch(openBoard: true) } } label: {
                    HStack(spacing: 13) {
                        Image(systemName: "checklist").font(.system(size: 21, weight: .light))
                            .frame(width: 37, height: 40)
                            .background(.tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
                        Text("PR 审查").font(.system(size: 14, weight: .medium))
                        Spacer(minLength: 0)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier("tray.open.reviewHub")
                Button("启动后台") { Task { await plugin.launch(openBoard: false) } }
                    .controlSize(.small).accessibilityIdentifier("tray.start.reviewHub")
            }.disabled(plugin.busy)
            if let status = plugin.status {
                Text(status).font(.caption)
                    .foregroundStyle(plugin.failed ? Color.red : Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
