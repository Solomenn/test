//
//  DebugSheet.swift
//  AC
//
//  Developer tools sheet — only available in DEBUG builds.  Triggered by
//  Option-clicking the cat icon in the chat popover header (or the gear
//  icon).  Contains the stats dashboard, log console, and developer
//  controls that previously lived in separate tabs.
//

import SwiftUI

struct DebugSheet: View {
    @EnvironmentObject private var controller: AppController
    @Environment(\.dismiss) private var dismiss

    enum Tab: String, CaseIterable {
        case stats = "统计"
        case logs = "Logs"
        case controls = "Controls"
    }

    @State private var selectedTab: Tab = .stats

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header

            Picker("", selection: $selectedTab) {
                ForEach(Tab.allCases, id: \.self) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.bottom, 12)

            Divider().opacity(0.5)

            ScrollView {
                switch selectedTab {
                case .stats: StatsView()
                case .logs: logsContent
                case .controls: developerControls
                }
            }
        }
        .frame(width: ACD.popoverWidth, height: 560)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "hammer.fill")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color.orange.opacity(0.85))
            Text("开发者工具")
                .font(.acTitle)
                .foregroundStyle(Color.acTextPrimary)
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color.secondary.opacity(0.8))
                    .padding(6)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    // MARK: - Logs

    private var logsContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Button("导出调试包") { controller.exportAgentDebugBundle() }
                    .buttonStyle(ACPrimaryButton())
                Button("记录文件夹") { controller.openTelemetryRoot() }
                    .buttonStyle(ACSecondaryButton())
                Button("当前会话") { controller.openCurrentTelemetrySession() }
                    .buttonStyle(ACSecondaryButton())
                Button("可靠性") { controller.openOpenRouterHealthStats() }
                    .buttonStyle(ACSecondaryButton())
                Button("文字日志") { controller.openActivityLog() }
                    .buttonStyle(ACSecondaryButton())
                Button("刷新") { controller.refreshActivityLog() }
                    .buttonStyle(ACSecondaryButton())
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("记录会话")
                    .font(.acCaptionStrong)
                    .foregroundStyle(.secondary)
                Text(controller.telemetrySessionID ?? "没有进行中的会话")
                    .font(.acMono)
                    .foregroundStyle(Color.acTextPrimary)
                if let status = controller.agentDebugBundleStatus, !status.isEmpty {
                    Text(status)
                        .font(.acCaption)
                        .foregroundStyle(.secondary)
                }
            }

            logConsole(title: "最近的文字日志", text: controller.activityLog.isEmpty ? "还没有日志。" : controller.activityLog, height: 210)
            logConsole(title: "安装程序", text: controller.setupLog.isEmpty ? "还没有安装记录。" : controller.setupLog, height: 130)
        }
        .padding(20)
    }

    private func logConsole(title: String, text: String, height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.acCaptionStrong)
                .foregroundStyle(.secondary)

            ScrollView {
                Text(text)
                    .font(.acMono)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(10)
            }
            .frame(height: height)
            .background(
                RoundedRectangle(cornerRadius: ACRadius.md, style: .continuous)
                    .fill(Color.black.opacity(0.86))
            )
            .foregroundStyle(Color.green.opacity(0.90))
        }
    }

    // MARK: - Developer controls

    private var developerControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Button("测试提醒") { controller.sendTestNudge() }
                    .buttonStyle(ACPrimaryButton())
                Button("测试全屏提醒") { controller.showTestOverlay() }
                    .buttonStyle(ACPrimaryButton())
                Button("重新走一遍引导") { controller.resetOnboardingWizard() }
                    .buttonStyle(ACSecondaryButton())
            }

            developerPicker(
                title: "流程配置",
                selection: Binding(
                    get: { controller.state.monitoringConfiguration.pipelineProfileID },
                    set: { controller.updateMonitoringPipelineProfile($0) }
                ),
                options: controller.availablePipelineProfiles.map { ($0.id, $0.displayName, $0.summary) }
            )

            developerPicker(
                title: "运行配置",
                selection: Binding(
                    get: { controller.state.monitoringConfiguration.runtimeProfileID },
                    set: { controller.updateMonitoringRuntimeProfile($0) }
                ),
                options: controller.availableRuntimeProfiles.map { ($0.id, $0.displayName, $0.summary) }
            )

            VStack(alignment: .leading, spacing: 6) {
                Text("自定义 llama.cpp 路径")
                    .font(.acCaptionStrong)
                    .foregroundStyle(.secondary)
                TextField("自定义路径（可不填）", text: Binding(
                    get: { controller.state.runtimePathOverride ?? "" },
                    set: { controller.updateRuntimeOverride($0) }
                ))
                .textFieldStyle(.roundedBorder)
                .font(.acMono)
            }

            Toggle(isOn: Binding(
                get: { controller.state.monitoringConfiguration.thinkingEnabled },
                set: { controller.updateThinkingEnabled($0) }
            )) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("思考 / 推理")
                        .font(.acCaptionStrong)
                    Text("打开模型的思考输出（Qwen3）。默认关闭。")
                        .font(.acCaption)
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("日志级别")
                    .font(.acCaptionStrong)
                    .foregroundStyle(.secondary)
                Picker("日志级别", selection: Binding(
                    get: { controller.state.minimumLogLevel },
                    set: { controller.setMinimumLogLevel($0) }
                )) {
                    ForEach([LogLevel.error, .standard, .more, .verbose], id: \.self) { level in
                        Text(level.displayName).tag(level)
                    }
                }
                .pickerStyle(.menu)
                .frame(maxWidth: 200)
            }
        }
        .padding(20)
    }

    private func developerPicker(
        title: String,
        selection: Binding<String>,
        options: [(id: String, name: String, summary: String)]
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.acCaptionStrong)
                .foregroundStyle(.secondary)
            Picker(title, selection: selection) {
                ForEach(options, id: \.id) { opt in
                    Text(opt.name).tag(opt.id)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            if let summary = options.first(where: { $0.id == selection.wrappedValue })?.summary {
                Text(summary)
                    .font(.acCaption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
