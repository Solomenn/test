//
//  StatsView.swift
//  AC
//

import Foundation
import SwiftUI

struct StatsView: View {
    @EnvironmentObject private var controller: AppController
    @State private var window: StatsWindow = .day
    @State private var snapshot: MonitoringStatsSnapshot = .empty
    @State private var isLoading = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("统计")
                        .font(.ac(16, weight: .semibold))
                    Text("用量、判断结果和费用估算。")
                        .font(.ac(11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Picker("", selection: $window) {
                    ForEach(StatsWindow.allCases, id: \.self) { option in
                        Text(option.label).tag(option)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 150)
                Button {
                    Task { await reload(forceRefresh: true) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .help("刷新统计")
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                statsCard("总 token 数", snapshot.totalTokensSummary, tokenSubtitle)
                statsCard("模型调用次数", snapshot.totalLLMRequestsSummary, "\(window.label) 内的全部种类")
                statsCard(
                    "每活跃小时检查次数",
                    snapshot.monitoringCallsPerActiveHour,
                    "不含空闲 · 活跃 \(snapshot.activeMonitoringTime)"
                )
                statsCard(
                    "每小时检查次数",
                    snapshot.callsPerWallHour,
                    "按整个 \(window.label) 平均"
                )
                statsCard("平均 token 数", snapshot.averageTokenSummary, "每次调用：输入 / 输出 / 图片")
                statsCard("看截图", snapshot.visionAttachRate, "带截图的调用")
            }

            if let cost = snapshot.totalCostUSD {
                statsCard("已报告费用", cost, "这段时间报告的美元费用之和")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            statsSection("费用估算") {
                Text("按活跃时间的用量推算（不含空闲），用来估计每天用 10 小时的花费。")
                    .font(.ac(10))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(snapshot.costProjections) { row in
                    StatsRow(label: row.label, value: row.value)
                }
            }

            statsSection("判断结果") {
                ForEach(snapshot.decisionMix) { row in
                    StatsRow(label: row.label, value: row.value)
                }
            }

            statsSection("需要留意") {
                ForEach(snapshot.watchItems) { item in
                    WatchRow(item: item)
                }
            }

            statsSection("跳过的原因") {
                if snapshot.skipCauses.isEmpty {
                    Text("这段时间没有跳过记录。")
                        .font(.ac(11))
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(snapshot.skipCauses) { row in
                        StatsRow(label: row.label, value: row.value)
                    }
                }
            }

            statsSection("各类模型调用") {
                if snapshot.llmKindBreakdown.isEmpty {
                    Text("这段时间没有模型调用记录。")
                        .font(.ac(11))
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(snapshot.llmKindBreakdown) { row in
                        StatsRow(label: row.label, value: row.value)
                    }
                }
            }

            statsSection("各步骤 token 数") {
                if snapshot.stageBreakdown.isEmpty {
                    Text("这段时间没有 token 记录。")
                        .font(.ac(11))
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(snapshot.stageBreakdown) { row in
                        StatsRow(label: row.label, value: row.value)
                    }
                }
            }

            statsSection("各模式的判断") {
                if snapshot.profileBreakdown.isEmpty {
                    Text("这段时间没有按模式记录的判断。")
                        .font(.ac(11))
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(snapshot.profileBreakdown) { row in
                        StatsRow(label: row.label, value: row.value)
                    }
                }
            }

            statsSection("重试") {
                StatsRow(label: "截图重试", value: "\(snapshot.visionRetryCount)")
            }
        }
        .padding(20)
        .task(id: window) {
            if let cached = controller.cachedStatsSnapshot(for: window) {
                snapshot = cached
            } else {
                await reload()
            }
        }
        .overlay(alignment: .topTrailing) {
            if isLoading {
                ProgressView()
                    .scaleEffect(0.7)
                    .padding(18)
            }
        }
    }

    private var tokenSubtitle: String {
        if let cost = snapshot.totalCostUSD {
            return "\(window.label) 内 · 已报告 \(cost)"
        }
        return "\(window.label) 内"
    }

    private func statsCard(_ title: String, _ value: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.ac(10, weight: .semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
            Text(value)
                .font(.ac(16, weight: .semibold))
                .foregroundStyle(Color.acTextPrimary)
            Text(subtitle)
                .font(.ac(10))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: ACRadius.md, style: .continuous)
                .fill(Color.acSurface)
                .overlay(
                    RoundedRectangle(cornerRadius: ACRadius.md, style: .continuous)
                        .stroke(Color.acHairline, lineWidth: 1)
                )
        )
    }

    private func statsSection<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.ac(11, weight: .semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
            VStack(spacing: 6) {
                content()
            }
        }
    }

    @MainActor
    private func reload(forceRefresh: Bool = false) async {
        if !forceRefresh, let cached = controller.cachedStatsSnapshot(for: window) {
            snapshot = cached
            return
        }

        isLoading = true
        let store = controller.telemetryStore
        let selectedWindow = window
        let loaded = await Task.detached {
            await MonitoringStatsSnapshot.load(from: store, window: selectedWindow)
        }.value
        snapshot = loaded
        controller.storeStatsSnapshot(loaded, for: selectedWindow)
        isLoading = false
    }
}

private struct StatsRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
                .font(.ac(11))
                .foregroundStyle(Color.acTextPrimary)
            Spacer()
            Text(value)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                .fill(Color.acSurface.opacity(0.62))
        )
    }
}

private struct WatchRow: View {
    let item: MonitoringStatsSnapshot.WatchItem

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Circle()
                .fill(statusColor)
                .frame(width: 8, height: 8)
                .padding(.top, 4)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.label)
                    .font(.ac(11, weight: .semibold))
                    .foregroundStyle(Color.acTextPrimary)
                Text(item.message)
                    .font(.ac(10))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                .fill(Color.acSurface.opacity(0.62))
        )
    }

    private var statusColor: Color {
        switch item.status {
        case .healthy:
            return .green.opacity(0.85)
        case .watch:
            return Color.acAmber
        case .alert:
            return .red.opacity(0.78)
        }
    }
}
