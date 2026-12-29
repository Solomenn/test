//
//  OnboardingDialogView.swift
//  AC
//
//  Post-wizard setup dialog. Shown when the wizard is complete but setup
//  steps (permissions, runtime, API key) are still in progress.
//  Redesigned to match the v2 panel aesthetic.
//

import AppKit
import SwiftUI

struct OnboardingDialogView: View {
    @EnvironmentObject private var controller: AppController
    @Environment(\.acAccent) private var accent

    /// When `false` the mode chooser cards are hidden — used after the wizard has
    /// already captured the user's backend choice and only setup steps remain.
    var showModeChooser: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            if controller.showingOnboardingCompletion && controller.state.setupStatus == .ready {
                completionBanner
            } else if controller.installingRuntime {
                downloadExpectationBanner
            }

            // Mode chooser: hidden after wizard completion since the user's choice
            // is already locked in and changeable via Settings → AI.
            if showModeChooser && controller.state.setupStatus != .ready {
                modeChooser
            }

            // Step rows
            VStack(spacing: 4) {
                SetupStepRow(
                    title: "录屏",
                    state: permissionRequirements.requiresScreenRecording == false
                        ? .done
                        : (controller.state.permissions.screenRecording == .granted ? .done : .needed)
                )
                SetupStepRow(
                    title: "辅助功能",
                    state: permissionRequirements.requiresAccessibility == false
                        ? .done
                        : (controller.state.permissions.accessibility == .granted ? .done : .needed)
                )
                if controller.usingOnlineMonitoring {
                    SetupStepRow(
                        title: "DeepSeek 或 OpenRouter 的 API key",
                        state: controller.hasOnlineAPIKeyConfigured ? .done : .needed
                    )
                } else {
                    SetupStepRow(
                        title: "编译工具",
                        state: controller.setupDiagnostics.missingTools.isEmpty ? .done : .needed
                    )
                    SetupStepRow(
                        title: "本机模型",
                        state: runtimeState
                    )
                }
            }
            .padding(.vertical, 2)

            if controller.usingOnlineMonitoring,
               controller.state.setupStatus != .ready {
                openRouterKeyPanel
            }

            // Error
            if let err = controller.setupErrorMessage {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.red.opacity(0.85))
                    Text(err)
                        .font(.ac(11))
                        .foregroundStyle(.red.opacity(0.9))
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                        .fill(Color.red.opacity(0.08))
                )
            }

            if controller.installingRuntime,
               let progress = controller.setupProgressValue {
                VStack(alignment: .leading, spacing: 6) {
                    ProgressView(value: progress)
                        .progressViewStyle(.linear)

                    let percent = max(0, min(100, Int((progress * 100).rounded())))
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(controller.setupProgressMessage ?? "正在下载模型…")
                            .lineLimit(2)
                        Spacer(minLength: 6)
                        Text("\(percent)%")
                    }
                    .font(.ac(10))
                    .foregroundStyle(Color.acTextPrimary.opacity(0.72))
                }
                .padding(.top, 2)
            } else if controller.installingRuntime {
                VStack(alignment: .leading, spacing: 6) {
                    ProgressView()
                        .progressViewStyle(.linear)

                    Text(controller.setupProgressMessage ?? "正在下载模型…")
                        .font(.ac(10))
                        .foregroundStyle(Color.acTextPrimary.opacity(0.72))
                        .lineLimit(2)
                }
                .padding(.top, 2)
            }

            if controller.installingRuntime {
                Text(
                    "模型有几个 GB，第一次下载要几分钟，网慢会更久。只需要下载一次。"
                )
                .font(.ac(10))
                .foregroundStyle(Color.acTextPrimary.opacity(0.55))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
            }

            // Action buttons
            if controller.state.setupStatus != .ready {
                actionButtons
            }

            #if DEBUG
            HStack {
                Spacer()
                Button("[开发] 重新走一遍引导") {
                    controller.resetOnboardingWizard()
                }
                .buttonStyle(ACSecondaryButton())
            }
            #endif
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: ACRadius.lg, style: .continuous)
                .fill(Color.acSurface.opacity(0.92))
                .overlay(
                    RoundedRectangle(cornerRadius: ACRadius.lg, style: .continuous)
                        .stroke(Color.acHairline, lineWidth: 1)
                )
        )
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: controller.state.setupStatus == .ready
                  ? "checkmark.seal.fill"
                  : "wand.and.stars")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(accent)
                .frame(width: 26, height: 26)
                .background(Circle().fill(accent.opacity(0.14)))

            VStack(alignment: .leading, spacing: 2) {
                Text(controller.state.setupStatus == .ready
                     ? "AccountyCat 准备好了"
                     : "选择 AC 怎么看着你")
                    .font(.ac(15, weight: .semibold))
                    .foregroundStyle(Color.acTextPrimary)

                Text(subtitle)
                    .font(.ac(12))
                    .foregroundStyle(Color.acTextPrimary.opacity(0.72))
            }
            Spacer(minLength: 8)
            Button(action: { controller.refreshSystemState() }) {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(ACIconButton())
            .help("刷新状态")
        }
    }

    private var onlineModeTagline: String {
        AITier.byokRecommendedOverLocal
            ? "★ 推荐：更聪明、更省内存"
            : "更聪明、更省内存"
    }

    // MARK: - Mode chooser

    private var modeChooser: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("运行 AC 有两种方式。")
                .font(.ac(11, weight: .medium))
                .foregroundStyle(Color.acTextPrimary.opacity(0.7))

            HStack(alignment: .top, spacing: 8) {
                ModeCard(
                    title: "在线",
                    tagline: onlineModeTagline,
                    bullets: [
                        "模型更好，更懂你在做什么",
                        "不用下载，只要一个 API key",
                        "按用量付费"
                    ],
                    isSelected: controller.usingOnlineMonitoring,
                    accent: accent,
                    onSelect: { controller.updateMonitoringInferenceBackend(.openRouter) }
                )
                ModeCard(
                    title: "本机",
                    tagline: "完全私密",
                    bullets: [
                        "在你的 Mac 上运行，数据不外传",
                        "一次性下载约 4.5 GB",
                        "没有 API 费用，模型更小更慢"
                    ],
                    isSelected: !controller.usingOnlineMonitoring,
                    accent: accent,
                    onSelect: { controller.updateMonitoringInferenceBackend(.local) }
                )
            }

            Text("随时可以在设置里切换。")
                .font(.ac(10))
                .foregroundStyle(.secondary)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: ACRadius.md, style: .continuous)
                .fill(Color.acSurface)
                .overlay(RoundedRectangle(cornerRadius: ACRadius.md, style: .continuous).stroke(Color.acHairline, lineWidth: 1))
        )
    }

    // MARK: - OpenRouter key panel (inline during onboarding)

    private var openRouterKeyPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            OpenRouterKeyField()
                .environmentObject(controller)

            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text("AccountyCat 是开源的。关闭“看截图”时，只发送当前软件名和窗口标题；打开时，还会发送一张截图。")
                    .font(.ac(10))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: ACRadius.md, style: .continuous)
                .fill(Color.acSurface)
                .overlay(RoundedRectangle(cornerRadius: ACRadius.md, style: .continuous).stroke(Color.acHairline, lineWidth: 1))
        )
    }

    // MARK: - Banners

    private var completionBanner: some View {
        HStack(alignment: .center, spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.green)
            Text("设置完成，AC 开始看着你了。")
                .font(.ac(12, weight: .medium))
                .foregroundStyle(Color.acTextPrimary)
            Spacer(minLength: 0)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                .fill(Color.green.opacity(0.12))
        )
        .transition(.opacity)
    }

    private var downloadExpectationBanner: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "arrow.down.circle")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.acTextPrimary.opacity(0.68))
            Text("第一次设置要下载约 4.5 GB，按网速大约 5–20 分钟。你可以继续用 Mac，好了会在这里告诉你。")
                .font(.ac(11))
                .foregroundStyle(Color.acTextPrimary.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                .fill(Color.acSurface)
                .overlay(RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous).stroke(Color.acHairline, lineWidth: 1))
        )
    }

    // MARK: - Action Buttons

    private var actionButtons: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if permissionRequirements.requiresScreenRecording &&
                    controller.state.permissions.screenRecording != .granted {
                    Button("录屏") {
                        controller.requestScreenRecordingPermission()
                    }
                    .buttonStyle(ACPrimaryButton())
                }

                if permissionRequirements.requiresAccessibility &&
                    controller.state.permissions.accessibility != .granted {
                    Button("辅助功能") {
                        controller.requestAccessibilityPermission()
                    }
                    .buttonStyle(ACPrimaryButton())
                }

                if controller.usingOnlineMonitoring {
                    EmptyView()
                } else if !controller.setupDiagnostics.missingTools.isEmpty {
                    Button(controller.installingDependencies
                           ? "正在安装工具…"
                           : "安装工具") {
                        controller.installMissingDependencies()
                    }
                    .buttonStyle(ACPrimaryButton())
                    .disabled(controller.installingDependencies)
                } else if runtimeState != .done {
                    Button(primaryRuntimeActionTitle) {
                        controller.installRuntime()
                    }
                    .buttonStyle(ACPrimaryButton())
                    .disabled(controller.installingRuntime)
                }

                Button("刷新") {
                    controller.refreshSystemState()
                }
                .buttonStyle(ACSecondaryButton())
            }
        }
    }

    // MARK: - Helpers

    private var subtitle: String {
        if controller.state.setupStatus == .ready {
            if controller.usingOnlineMonitoring {
                return permissionRequirements.requiresScreenRecording
                    ? "在线模式运行中，会上传截图。"
                    : "在线模式运行中，只发送文字。"
            }
            return "在本机运行，完全私密。"
        }
        if controller.usingOnlineMonitoring {
            return "在下面填 DeepSeek 或 OpenRouter 的 key，就能开始。"
        }
        return "本机模式会下载一个小模型，数据都留在你的 Mac 上。"
    }

    private var permissionRequirements: MonitoringPermissionRequirements {
        LLMPolicyCatalog.permissionRequirements(for: controller.state.monitoringConfiguration)
    }

    private var runtimeState: SetupStepState {
        if controller.usingOnlineMonitoring {
            return controller.hasOnlineAPIKeyConfigured ? .done : .needed
        }
        if controller.setupDiagnostics.isReady { return .done }
        if controller.installingRuntime         { return .progress }
        return .needed
    }

    private var primaryRuntimeActionTitle: String {
        if controller.usingOnlineMonitoring {
            return "填写 API key"
        }
        if controller.installingRuntime {
            if controller.setupDiagnostics.runtimePresent {
                return "正在下载模型…"
            }
            return "正在编译运行环境…"
        }

        if controller.setupDiagnostics.runtimePresent {
            return "下载模型"
        }
        return "安装本机模型"
    }
}

// MARK: - Mode chooser card

private struct ModeCard: View {
    let title: String
    let tagline: String
    let bullets: [String]
    let isSelected: Bool
    let accent: Color
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(isSelected ? accent : Color.secondary.opacity(0.6))
                    Text(title)
                        .font(.ac(13, weight: .semibold))
                        .foregroundStyle(Color.acTextPrimary)
                    Spacer(minLength: 0)
                }
                Text(tagline)
                    .font(.ac(10, weight: .medium))
                    .foregroundStyle(accent.opacity(0.85))
                ForEach(bullets, id: \.self) { bullet in
                    HStack(alignment: .top, spacing: 4) {
                        Text("•")
                            .font(.ac(10))
                            .foregroundStyle(.secondary)
                        Text(bullet)
                            .font(.ac(10))
                            .foregroundStyle(Color.acTextPrimary.opacity(0.78))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                    .fill(isSelected ? accent.opacity(0.10) : Color.acSurface)
                    .overlay(
                        RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                            .stroke(isSelected ? accent.opacity(0.55) : Color.acHairline, lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Step Row

private enum SetupStepState { case done, progress, needed }

private struct SetupStepRow: View {
    let title: String
    let state: SetupStepState
    @Environment(\.acAccent) private var accent

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: iconName)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(iconColor)
                .frame(width: 20)

            Text(title)
                .font(.ac(13))
                .foregroundStyle(state == .done ? Color.acTextPrimary.opacity(0.68) : Color.acTextPrimary)

            Spacer()

            if state == .done {
                Text("就绪")
                    .font(.ac(10, weight: .medium))
                    .foregroundStyle(.green.opacity(0.85))
            }
        }
        .padding(.horizontal, 2)
        .padding(.vertical, 3)
    }

    private var iconName: String {
        switch state {
        case .done:     return "checkmark.circle.fill"
        case .progress: return "clock.arrow.circlepath"
        case .needed:   return "circle"
        }
    }

    private var iconColor: Color {
        switch state {
        case .done:     return .green
        case .progress: return accent
        case .needed:   return Color.acTextPrimary.opacity(0.55)
        }
    }
}
