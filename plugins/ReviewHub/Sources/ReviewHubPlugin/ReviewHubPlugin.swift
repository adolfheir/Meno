import MenoPluginKit
import SwiftUI

@MainActor
public final class ReviewHubPlugin: MenoPlugin, PluginRuntime, ObservableObject {
    @Published private(set) var busy = false
    @Published private(set) var status: String?
    @Published private(set) var monitoring: ReviewHubLauncher.Monitoring?
    private var revision = 0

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

    func observeMonitoring() async {
        while !Task.isCancelled {
            let before = revision
            if !busy {
                do {
                    let current = try await ReviewHubLauncher.monitoring()
                    guard !Task.isCancelled else { return }
                    if before == revision { monitoring = current; readError = nil }
                } catch {
                    guard !Task.isCancelled else { return }
                    if before == revision { monitoring = nil; readError = error.localizedDescription }
                }
            }
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
        }
    }

    @Published private(set) var readError: String?

    private func perform(_ action: () async throws -> Void) async {
        guard !busy else { return }
        revision += 1
        busy = true
        status = nil
        defer { busy = false }
        do { try await action() }
        catch { status = error.localizedDescription }
    }

    func openBoard() async {
        await perform { try await ReviewHubLauncher.launch(openBoard: true) }
    }

    func setMonitoring(_ enabled: Bool) async {
        await perform { monitoring = try await ReviewHubLauncher.setMonitoring(enabled) }
    }
}

private struct ReviewHubMenuEntry: View {
    @ObservedObject var plugin: ReviewHubPlugin

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                Button { Task { await plugin.openBoard() } } label: {
                    HStack(spacing: 13) {
                        Image(systemName: "checklist").font(.system(size: 21, weight: .light))
                            .frame(width: 37, height: 40)
                            .background(.tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
                        Text("PR 审查").font(.system(size: 14, weight: .medium))
                        Spacer(minLength: 0)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier("tray.open.reviewHub")
                Toggle("Review Hub 监听", isOn: Binding(
                    get: { plugin.monitoring == .online(true) },
                    set: { enabled in Task { await plugin.setMonitoring(enabled) } }
                ))
                .labelsHidden().toggleStyle(.switch).controlSize(.small)
                .disabled(plugin.monitoring == nil)
                .help("开启或暂停 PR 监听，后台离线时会自动启动")
                .accessibilityIdentifier("tray.toggle.reviewHub")
            }.disabled(plugin.busy)
            if let status = plugin.status ?? plugin.readError {
                Text(status).font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }.task { await plugin.observeMonitoring() }
    }
}
