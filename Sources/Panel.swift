import SwiftUI
import AppKit

struct PointSample {
    let time: Double
    let speed: Rate?
}

@MainActor
final class PanelModel: ObservableObject {
    @Published var links: [Link]? = nil
    @Published var rate: Rate?
    @Published var history: [PointSample] = []
    @Published var apps: [AppUsage] = []
    @Published var appMessage = "正在采样…"
    @Published var singleLine = UserDefaults.standard.bool(forKey: "SingleLine") {
        didSet {
            UserDefaults.standard.set(singleLine, forKey: "SingleLine")
            onLayout?()
        }
    }
    var onLayout: (() -> Void)?
    var connection: String {
        guard let links else { return "暂时无法读取网卡" }
        guard !links.isEmpty else { return "网络未连接" }
        return links.map { "\($0.title) · \($0.name)" }.joined(separator: "  +  ")
    }
    var description: String {
        guard let rate else { return connection + ((links?.isEmpty == false) ? "，正在采样" : "") }
        return "\(connection)　下载 \(RateText(rate.down).full)　上传 \(RateText(rate.up).full)"
    }
}

private let incoming = Color(nsColor: .systemBlue)
private let outgoing = Color(nsColor: .systemOrange)

struct Trend: View {
    let history: [PointSample]
    var body: some View {
        Canvas { context, size in
            guard let now = history.last?.time else { return }
            let h = size.height - 3
            let maxValue = max(1, history.reduce(0.0) { max($0, $1.speed?.down ?? 0, $1.speed?.up ?? 0) })
            let scale = h / (maxValue * 1.08)
            for level in [0.0, 0.5, 1.0] {
                var line = Path()
                line.move(to: CGPoint(x: 0, y: h * level + 1))
                line.addLine(to: CGPoint(x: size.width, y: h * level + 1))
                context.stroke(line, with: .color(.secondary.opacity(0.24)),
                               style: StrokeStyle(lineWidth: 0.6, dash: level == 1 ? [] : [3, 4]))
            }
            let plots: [(KeyPath<Rate, Double>, Color)] = [(\.down, incoming), (\.up, outgoing)]
            for (key, color) in plots {
                var path = Path()
                var start: CGFloat?
                var last = CGPoint.zero
                func finish(_ ctx: inout GraphicsContext) {
                    guard let x = start else { return }
                    var fill = path
                    fill.addLine(to: CGPoint(x: last.x, y: h + 1))
                    fill.addLine(to: CGPoint(x: x, y: h + 1))
                    fill.closeSubpath()
                    let gradient = Gradient(colors: [color.opacity(0.24), color.opacity(0.015)])
                    ctx.fill(fill, with: .linearGradient(gradient, startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
                    ctx.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 1.6, lineJoin: .round))
                    path = Path()
                    start = nil
                }
                for sample in history {
                    guard let value = sample.speed?[keyPath: key] else { finish(&context); continue }
                    let x = size.width * (1 - (now - sample.time) / 60)
                    last = CGPoint(x: x, y: h + 1 - value * scale)
                    if start != nil { path.addLine(to: last) }
                    else { start = x; path.move(to: last) }
                }
                finish(&context)
            }
        }.clipped().accessibilityHidden(true)
    }
}

private struct Readout: View {
    let isDown: Bool
    let bytes: Double?
    var body: some View {
        let text = RateText(bytes)
        let color = isDown ? incoming : outgoing
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Image(systemName: isDown ? "arrow.down.circle.fill" : "arrow.up.circle.fill")
                    .foregroundStyle(color)
                Text(isDown ? "下载" : "上传").foregroundStyle(.secondary)
            }.font(.system(size: 12, weight: .medium))
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(text.value).font(.system(size: 26, weight: .semibold, design: .rounded)).monospacedDigit()
                Text(text.unit).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
            }.lineLimit(1).minimumScaleFactor(0.8)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct Panel: View {
    @ObservedObject var model: PanelModel
    var body: some View {
        VStack(spacing: 13) {
            HStack(spacing: 6) {
                Text("实时网速").font(.system(size: 15, weight: .semibold)).foregroundStyle(.primary).fixedSize()
                Spacer()
                HStack(spacing: 5) {
                    Image(systemName: networkSymbol)
                    Text(model.connection).lineLimit(1)
                }.font(.system(size: 11)).foregroundStyle(.secondary)
            }
            .help("统计已连接的 Wi-Fi 和以太网，包含局域网流量。1 MB = 1,000,000 字节。")

            VStack(spacing: 10) {
                HStack(spacing: 18) {
                    Readout(isDown: true, bytes: model.rate?.down)
                    Divider().frame(height: 40)
                    Readout(isDown: false, bytes: model.rate?.up)
                }
                Trend(history: model.history).frame(height: 66)
                HStack {
                    Text("60 秒前")
                    Spacer()
                    if let peak = model.history.compactMap(\.speed).map({ max($0.down, $0.up) }).max() {
                        Text("峰值 \(RateText(peak).full)").monospacedDigit()
                    }
                    Spacer()
                    Text("现在")
                }.font(.system(size: 10.5)).foregroundStyle(.secondary)
            }.padding(14)
              .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 13))

            VStack(spacing: 7) {
                HStack(spacing: 6) {
                    Text("活跃应用").fontWeight(.medium)
                    Image(systemName: "info.circle").foregroundStyle(.secondary)
                    Spacer()
                    column("下载").foregroundStyle(.secondary)
                    column("上传").foregroundStyle(.secondary)
                }.font(.system(size: 11.5))
                 .help("按收发速率合计列出前三项。系统对应用单独采样，VPN 或代理流量可能显示在代理进程名下。")
                if model.apps.isEmpty {
                    Text(model.appMessage).font(.system(size: 12)).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 75, maxHeight: 75)
                } else {
                    VStack(spacing: 6) {
                        ForEach(model.apps) { row in
                            HStack(spacing: 6) {
                                if let path = row.path {
                                    Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                                        .resizable().frame(width: 18, height: 18)
                                } else {
                                    Image(systemName: "app").frame(width: 18)
                                }
                                Text(row.name).lineLimit(1).truncationMode(.tail).help(row.name)
                                Spacer(minLength: 0)
                                column(RateText(row.rate.down).full)
                                column(RateText(row.rate.up).full)
                            }.frame(height: 21).font(.system(size: 12))
                        }
                    }.frame(height: 75, alignment: .top)
                }
            }.padding(.horizontal, 2)
            Divider()
            HStack {
                Toggle("单行显示", isOn: $model.singleLine)
                    .toggleStyle(.checkbox).controlSize(.small)
                    .help("切换菜单栏的单行或双行布局")
                Spacer()
                Button { NSApp.terminate(nil) } label: {
                    Label("退出", systemImage: "power")
                }.buttonStyle(.plain).help("退出网速监控，下次登录时会自动启动")
            }.font(.system(size: 12)).foregroundStyle(.secondary)
        }.padding(.horizontal, 18).padding(.vertical, 16).frame(width: 354)
    }
    private func column(_ text: String) -> some View {
        Text(text).lineLimit(1).minimumScaleFactor(0.85).monospacedDigit()
            .frame(width: 79, alignment: .trailing)
    }
    private var networkSymbol: String {
        guard let links = model.links, !links.isEmpty else { return "wifi.slash" }
        return links.contains(where: \.wifi) ? "wifi" : "cable.connector"
    }
}
