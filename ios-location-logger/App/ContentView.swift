import SwiftUI
import UIKit

struct ContentView: View {
    @StateObject private var model = LocationSessionModel()
    @State private var showShare = false

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("只读取系统定位，用来看经纬度、精度和软件模拟标记。不会设置、覆盖或清除系统定位。")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    authorizationCard
                    controlButtons
                    if let message = model.lastError {
                        Text(message)
                            .font(.footnote)
                            .foregroundColor(.red)
                    }
                    Text(model.activityLine)
                        .font(.footnote)
                        .foregroundColor(.secondary)
                    if let latest = model.latest {
                        liveCard(latest)
                    }
                    transitionCard
                    rawCard
                }
                .padding(16)
            }
            .navigationTitle("定位记录")
            .navigationBarTitleDisplayMode(.inline)
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .sheet(isPresented: $showShare) {
            ShareSheet(items: model.exportURLs)
        }
    }

    private var authorizationCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("授权 \(model.authorization.statusLabel)")
                .font(.headline)
            Text("精度授权 \(model.authorization.accuracyLabel)")
            Text(model.authorization.explanation)
                .font(.subheadline)
                .foregroundColor(.secondary)
            if model.authorization.blocksRecording {
                Button("打开系统设置", action: model.openSettings)
                    .buttonStyle(.bordered)
            }
            if model.canRequestPrecise {
                Button("请求精确位置", action: model.requestPrecise)
                    .buttonStyle(.bordered)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color(UIColor.secondarySystemBackground))
        .cornerRadius(12)
    }

    private var controlButtons: some View {
        VStack(spacing: 8) {
            Button("开始记录", action: model.startRecording)
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity)
                .disabled(model.recording || model.authorization.blocksRecording)
            Button("停止记录", action: model.stopRecording)
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)
                .disabled(!model.recording)
            Button("清空", action: model.clearLog)
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)
            Button("导出") {
                model.prepareExport()
                if !model.exportURLs.isEmpty {
                    showShare = true
                }
            }
            .buttonStyle(.bordered)
            .frame(maxWidth: .infinity)
            .disabled(!model.hasFile)
            Text("「停止」只停止本程序接收回调。清空只删当前这份日志。更早的会话文件还在文稿目录里。")
                .font(.footnote)
                .foregroundColor(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity)
        .controlSize(.large)
    }

    private func liveCard(_ sample: LocationSample) -> some View {
        TimelineView(.periodic(from: Date(), by: 1)) { context in
            let formatted = formatFix(sample, now: context.date)
            VStack(alignment: .leading, spacing: 8) {
                Text(formatted.sourceSummary)
                    .font(.headline)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(bannerColor(sample.source).opacity(0.25))
                    .cornerRadius(8)
                if let note = formatted.coordinateNote {
                    Text(note)
                        .font(.footnote)
                        .foregroundColor(.orange)
                }
                ForEach(formatted.fields, id: \.key) { field in
                    HStack(alignment: .firstTextBaseline) {
                        Text(field.label)
                            .foregroundColor(.secondary)
                            .frame(width: 88, alignment: .leading)
                        Text(field.text)
                            .font(.system(.body, design: .monospaced))
                    }
                }
                Text("已记录 \(model.fixCount) 条")
                    .font(.footnote)
                    .foregroundColor(.secondary)
                DisclosureGroup("本条原始值") {
                    Text(rawLogLine(sample))
                        .font(.system(.footnote, design: .monospaced))
                        .textSelection(.enabled)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Color(UIColor.secondarySystemBackground))
            .cornerRadius(12)
        }
    }

    private var transitionCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("来源变化")
                .font(.headline)
            if model.transitions.isEmpty {
                Text("还没有定位回调。开始记录后，第一条会记成初始状态，之后的翻转各自带时间。")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            } else {
                ForEach(Array(model.transitions.enumerated().reversed()), id: \.offset) { _, event in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(LogDate.string(from: event.locationTimestamp))
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Text(event.text)
                            .font(.subheadline)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(event.changes == [.initial] ? Color.clear : Color.yellow.opacity(0.25))
                    .cornerRadius(8)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var rawCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("最近原始值")
                .font(.headline)
            if model.rawLines.isEmpty {
                Text("日志里的负值会保持数字。界面上的精度、速度、方向若为负，显示为「无效」。")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            } else {
                ForEach(Array(model.rawLines.enumerated().reversed()), id: \.offset) { _, line in
                    Text(line)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func bannerColor(_ source: SourceInformationState) -> Color {
        switch source {
        case .present(true, _), .present(_, true):
            return .orange
        case .present(false, false):
            return .green
        case .absent:
            return .gray
        }
    }
}
