//
//  OnboardingWizardView.swift
//  AC
//
//  First-run onboarding wizard. Guides the user through mode selection (Offline /
//  BYOK / Managed-waitlist), tier selection, permissions, and — for BYOK — API key
//  entry. Redesigned to match the v2 panel aesthetic.
//

import AppKit
import Combine
import SwiftUI

// MARK: - Wizard step

private enum WizardStep: Int, CaseIterable {
    case welcome = 0
    case promo = 1  // optional free-trial code entry
    case modeSelection = 2
    case tierSelection = 3
    case permissions = 4
    case apiKey = 5  // BYOK path only
    case completion = 6
}

// MARK: - Onboarding mode (wizard-local — maps to MonitoringInferenceBackend)

enum OnboardingMode: Equatable {
    case offline, byok, managed
}

// MARK: - OnboardingWizardView

struct OnboardingWizardView: View {
    @EnvironmentObject private var controller: AppController
    @Environment(\.acAccent) private var accent

    @State private var step: WizardStep = .welcome
    @State private var selectedMode: OnboardingMode = .byok

    /// Set when the user successfully redeems a free-trial code — collapses the wizard to
    /// the short path (welcome → promo → permissions → completion).
    @State private var isPromoFlow = false
    @State private var promoCode = ""
    @State private var isRedeemingPromo = false
    @State private var promoError: String?
    @State private var promoLimitUSD: Double?

    /// Set once the user taps "Grant Screen Recording". macOS only applies a fresh
    /// Screen Recording grant after the process relaunches, so we surface a restart
    /// affordance instead of leaving the user stuck on a refresh button that can't help.
    @State private var attemptedScreenRecording = false

    /// Polls permission state while the permissions step is visible so a grant made
    /// in System Settings is reflected automatically — no manual refresh needed.
    private let permissionPollTimer = Timer.publish(every: 1.5, on: .main, in: .common)
        .autoconnect()

    private static let savedStepKey = "acOnboardingResumeStep2"
    private static let savedModeKey = "acOnboardingResumeMode"
    private static let promoActivatedKey = "acPromoTrialActivated"

    /// Whether the wizard was ever completed before (e.g. after a dev reset).
    private var hasBeenCompletedBefore: Bool {
        UserDefaults.standard.bool(forKey: "acOnboardingWizardEverCompleted")
    }

    /// Starting step on appear. We persist the current step as the user advances
    /// so an app relaunch — e.g. macOS forcing a restart after Screen Recording is
    /// granted — resumes exactly where they were instead of the welcome screen.
    private var resumeStep: WizardStep {
        if let raw = UserDefaults.standard.object(forKey: Self.savedStepKey) as? Int,
            let saved = WizardStep(rawValue: raw)
        {
            return saved
        }

        // No saved progress. If the wizard was completed before (dev reset / re-entry),
        // skip to the first still-missing step; otherwise start clean at welcome.
        guard hasBeenCompletedBefore else { return .welcome }
        let perms = LLMPolicyCatalog.permissionRequirements(
            for: controller.state.monitoringConfiguration)
        if !controller.state.permissions.satisfies(perms) { return .permissions }
        if controller.usingOnlineMonitoring && !controller.hasOnlineAPIKeyConfigured {
            return .apiKey
        }
        if !controller.usingOnlineMonitoring && !controller.setupDiagnostics.isReady {
            return .completion
        }
        return .welcome
    }

    /// Resumed mode: a persisted choice wins, then the already-selected backend,
    /// else BYOK (best first-time experience).
    private var resumeMode: OnboardingMode {
        if let raw = UserDefaults.standard.string(forKey: Self.savedModeKey) {
            switch raw {
            case "offline": return .offline
            case "managed": return .managed
            case "byok": return .byok
            default: break
            }
        }
        guard hasBeenCompletedBefore else { return .byok }
        switch controller.state.monitoringConfiguration.inferenceBackend {
        case .openRouter: return .byok
        default: return .offline
        }
    }

    private func persistProgress() {
        UserDefaults.standard.set(step.rawValue, forKey: Self.savedStepKey)
        let modeRaw: String
        switch selectedMode {
        case .offline: modeRaw = "offline"
        case .byok: modeRaw = "byok"
        case .managed: modeRaw = "managed"
        }
        UserDefaults.standard.set(modeRaw, forKey: Self.savedModeKey)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            stepDots

            Group {
                switch step {
                case .welcome: welcomeScreen
                case .promo: promoScreen
                case .modeSelection: modeScreen
                case .tierSelection: tierScreen
                case .permissions: permissionsScreen
                case .apiKey: apiKeyScreen
                case .completion: completionScreen
                }
            }
            .transition(
                .asymmetric(
                    insertion: .move(edge: .trailing).combined(with: .opacity),
                    removal: .move(edge: .leading).combined(with: .opacity)
                )
            )
            .animation(.acSpring, value: step)
        }
        .padding(20)
        .onAppear {
            selectedMode = resumeMode
            step = resumeStep
            isPromoFlow =
                UserDefaults.standard.bool(forKey: Self.promoActivatedKey)
                && controller.hasOnlineAPIKeyConfigured
        }
        .onChange(of: step) { persistProgress() }
        .onChange(of: selectedMode) { persistProgress() }
    }

    // MARK: - Step indicator

    private var stepDots: some View {
        let steps = relevantSteps
        return HStack(spacing: 6) {
            ForEach(steps, id: \.rawValue) { s in
                Circle()
                    .fill(s.rawValue <= step.rawValue ? accent : Color.acHairline.opacity(0.6))
                    .frame(width: s == step ? 8 : 6, height: s == step ? 8 : 6)
                    .animation(.acSnap, value: step)
            }
            Spacer()
            Text("以后可以在设置里改。")
                .font(.ac(10))
                .foregroundStyle(Color.acTextPrimary.opacity(0.38))
            Button {
                controller.dismissPopover?()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color.secondary.opacity(0.45))
                    .padding(4)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("关闭")
        }
    }

    private var relevantSteps: [WizardStep] {
        if isPromoFlow { return [.welcome, .promo, .permissions, .completion] }
        var steps: [WizardStep] = [.welcome, .promo, .modeSelection, .tierSelection, .permissions]
        if selectedMode == .byok { steps.append(.apiKey) }
        steps.append(.completion)
        return steps
    }

    // MARK: - Screen 1: Welcome

    private var welcomeScreen: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.acSurfaceElevated)
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(Color.acBubbleStroke, lineWidth: 0.5)
                        )
                        .frame(width: 58, height: 58)
                    CatView(
                        character: controller.state.character,
                        expression: .happy,
                        size: 48,
                        animating: false
                    )
                }

                Text("认识一下你的专注伙伴。")
                    .font(.ac(22, weight: .semibold))
                    .foregroundStyle(Color.acTextPrimary)

                Text(
                    "AccountyCat 在旁边看着，你走神时提醒你。它不封任何网站，只是菜单栏里的一只猫轻轻说一句。"
                )
                .font(.ac(13))
                .foregroundStyle(Color.acTextPrimary.opacity(0.75))
                .fixedSize(horizontal: false, vertical: true)
            }

            Button("开始 →") {
                withAnimation(.acSpring) { step = .promo }
            }
            .buttonStyle(ACPrimaryButton())
        }
    }

    // MARK: - Promo code (optional free trial)

    private var promoScreen: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("有免费试用码吗？")
                .font(.ac(17, weight: .semibold))
                .foregroundStyle(Color.acTextPrimary)

            Text(
                "粘贴试用码就能免费用，不用注册、不用绑卡。没有就跳过，自己选 AC 用哪种 AI。"
            )
            .font(.ac(12))
            .foregroundStyle(Color.acTextPrimary.opacity(0.75))
            .fixedSize(horizontal: false, vertical: true)

            Text(
                "试用码会生成一个上限 $0.50 的 OpenRouter key。这一步会联系 AccountyCat 的服务器，之后的 AI 请求直接发给 OpenRouter。"
            )
            .font(.ac(10))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                TextField("例如 ACFIRST", text: $promoCode)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12, design: .monospaced))
                    .autocorrectionDisabled(true)
                    .onSubmit { redeemPromo() }
                Button {
                    redeemPromo()
                } label: {
                    if isRedeemingPromo {
                        ProgressView().controlSize(.small)
                    } else {
                        Text("启用")
                    }
                }
                .buttonStyle(ACPrimaryButton())
                .disabled(
                    isRedeemingPromo || promoCode.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            if let promoError {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(.orange)
                        .padding(.top, 1)
                    Text(promoError)
                        .font(.ac(11))
                        .foregroundStyle(.orange.opacity(0.9))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: 6) {
                Image(systemName: "info.circle")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                Text("试用码数量有限。")
                    .font(.ac(10))
                    .foregroundStyle(.secondary)
                Button("领取 →") {
                    NSWorkspace.shared.open(URL(string: "https://accountycat.com/trial")!)
                }
                .buttonStyle(.plain)
                .foregroundStyle(accent)
                .font(.ac(10, weight: .medium))
            }

            HStack {
                Button("← 返回") { withAnimation(.acSpring) { step = .welcome } }
                    .buttonStyle(ACSecondaryButton())
                Spacer()
                Button("我没有试用码 →") {
                    isPromoFlow = false
                    withAnimation(.acSpring) { step = .modeSelection }
                }
                .buttonStyle(ACSecondaryButton())
            }
        }
    }

    private func redeemPromo() {
        let code = promoCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !code.isEmpty, !isRedeemingPromo else { return }
        promoError = nil
        isRedeemingPromo = true
        Task { @MainActor in
            let result = await PromoRedemptionService.redeem(code: code)
            isRedeemingPromo = false
            switch result {
            case .success(let redemption):
                controller.updateMonitoringInferenceBackend(.openRouter)
                controller.updateOnlineAPIKey(redemption.apiKey)
                controller.updateAITier(.balanced)
                isPromoFlow = true
                selectedMode = .byok
                promoLimitUSD = redemption.limitUSD
                UserDefaults.standard.set(true, forKey: Self.promoActivatedKey)
                withAnimation(.acSpring) { step = .permissions }
            case .failure(let error):
                promoError = error.userMessage
            }
        }
    }

    // MARK: - Screen 2: Mode selection

    private var modeScreen: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("AccountyCat 用哪种 AI？")
                .font(.ac(17, weight: .semibold))
                .foregroundStyle(Color.acTextPrimary)

            VStack(spacing: 8) {
                WizardModeCard(
                    icon: "key.fill",
                    title: "用自己的 key",
                    badge: AITier.byokRecommendedOverLocal ? "推荐" : nil,
                    description:
                        "用你的 DeepSeek 或 OpenRouter key，用多少付多少。模型更聪明，更懂你在做什么，误提醒更少。",
                    isSelected: selectedMode == .byok,
                    isDisabled: false,
                    onSelect: { selectedMode = .byok }
                )

                WizardModeCard(
                    icon: "lock.fill",
                    title: "完全私密",
                    description:
                        "全部在你的 Mac 上运行，不联网、不用账号，数据不外传。用 llama.cpp 跑本机模型。",
                    isSelected: selectedMode == .offline,
                    isDisabled: false,
                    onSelect: { selectedMode = .offline }
                )

                WizardModeCard(
                    icon: "sparkles",
                    title: "省心版",
                    badge: "还没上线",
                    description:
                        "每月固定付费，原作者全部包办，不用 key、不用配置。",
                    isSelected: selectedMode == .managed,
                    isDisabled: true,
                    onSelect: { selectedMode = .managed }
                )
            }

            if selectedMode == .managed {
                HStack(spacing: 8) {
                    Image(systemName: "envelope")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Text("已经在等候名单里？上线后会收到邮件。")
                        .font(.ac(11))
                        .foregroundStyle(.secondary)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                        .fill(Color.acSurface)
                        .overlay(
                            RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous).stroke(
                                Color.acHairline, lineWidth: 1))
                )
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            HStack {
                Button("← 返回") { withAnimation(.acSpring) { step = .promo } }
                    .buttonStyle(ACSecondaryButton())
                Spacer()
                if selectedMode == .managed {
                    Button("加入等候名单 →") {
                        NSWorkspace.shared.open(URL(string: "https://accountycat.com/waitlist")!)
                    }
                    .buttonStyle(ACPrimaryButton())
                } else {
                    Button("继续 →") {
                        applyModeSelection()
                        withAnimation(.acSpring) { step = .tierSelection }
                    }
                    .buttonStyle(ACPrimaryButton())
                }
            }
        }
        .animation(.acSnap, value: selectedMode)
    }

    private func applyModeSelection() {
        switch selectedMode {
        case .offline: controller.updateMonitoringInferenceBackend(.local)
        case .byok: controller.updateMonitoringInferenceBackend(.openRouter)
        case .managed: break
        }
    }

    // MARK: - Screen 3: Tier selection

    private var tierScreen: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("要多聪明？")
                .font(.ac(17, weight: .semibold))
                .foregroundStyle(Color.acTextPrimary)

            WizardTierPicker(
                selectedTier: Binding(
                    get: { controller.currentAITier },
                    set: { controller.updateAITier($0) }
                ),
                mode: selectedMode
            )

            HStack {
                Button("← 返回") { withAnimation(.acSpring) { step = .modeSelection } }
                    .buttonStyle(ACSecondaryButton())
                Spacer()
                Button("继续 →") { withAnimation(.acSpring) { step = .permissions } }
                    .buttonStyle(ACPrimaryButton())
            }
        }
    }

    // MARK: - Screen 4: Permissions

    private var permissionsScreen: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("打开两个权限")
                .font(.ac(17, weight: .semibold))
                .foregroundStyle(Color.acTextPrimary)

            VStack(spacing: 10) {
                WizardPermissionRow(
                    icon: "camera.viewfinder",
                    title: "录屏",
                    description:
                        "每隔几分钟截一次屏，判断你在做什么。分析完马上丢弃，只发给你设置的 AI。",
                    state: controller.state.permissions.screenRecording,
                    onRequest: {
                        attemptedScreenRecording = true
                        controller.requestScreenRecordingPermission()
                    }
                )

                WizardPermissionRow(
                    icon: "accessibility",
                    title: "辅助功能",
                    description:
                        "只用来读当前软件和窗口的名字，不记录按键和输入。",
                    state: controller.state.permissions.accessibility,
                    onRequest: { controller.requestAccessibilityPermission() }
                )
            }

            HStack(spacing: 8) {
                Image(systemName: "shield")
                    .foregroundStyle(accent)
                    .font(.system(size: 12))
                Text(
                    "只想让 AC 看某些软件？随时到“设置 → 你”里限定或排除。"
                )
                .font(.ac(11))
                .foregroundStyle(Color.acTextPrimary.opacity(0.82))
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                    .fill(accent.opacity(0.06))
                    .overlay(
                        RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous).stroke(
                            accent.opacity(0.22), lineWidth: 1))
            )
            .transition(.opacity)

            if controller.state.permissions.accessibility == .denied {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .font(.system(size: 12))
                    Text(
                        "需要“辅助功能”权限，AccountyCat 才能读到当前软件名。请到“系统设置 → 隐私与安全性”里打开。"
                    )
                    .font(.ac(11))
                    .foregroundStyle(Color.acTextPrimary.opacity(0.82))
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button("打开") {
                        NSWorkspace.shared.open(
                            URL(
                                string:
                                    "x-apple.systempreferences:com.apple.preference.security?Privacy"
                            )!)
                    }
                    .buttonStyle(ACSecondaryButton())
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                        .fill(Color.orange.opacity(0.08))
                        .overlay(
                            RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous).stroke(
                                Color.orange.opacity(0.25), lineWidth: 1))
                )
                .transition(.opacity)
            }

            if controller.state.permissions.screenRecording != .granted
                && controller.state.permissions.accessibility == .granted
            {
                HStack(spacing: 8) {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(accent)
                        .font(.system(size: 12))
                    Text(
                        "录屏没有打开。AC 只看软件名也能运行，但没有截图会不准很多。"
                    )
                    .font(.ac(11))
                    .foregroundStyle(Color.acTextPrimary.opacity(0.82))
                    .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                        .fill(accent.opacity(0.06))
                        .overlay(
                            RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous).stroke(
                                accent.opacity(0.22), lineWidth: 1))
                )
                .transition(.opacity)
            }

            if attemptedScreenRecording
                && controller.state.permissions.screenRecording != .granted
            {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.clockwise.circle.fill")
                        .foregroundStyle(accent)
                        .font(.system(size: 12))
                    Text(
                        "已经在系统设置里打开了录屏？重启 AccountyCat 才会生效。"
                    )
                    .font(.ac(11))
                    .foregroundStyle(Color.acTextPrimary.opacity(0.82))
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Button("重启") { AppRelocationService.relaunch() }
                        .buttonStyle(ACSecondaryButton())
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                        .fill(accent.opacity(0.06))
                        .overlay(
                            RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous).stroke(
                                accent.opacity(0.22), lineWidth: 1))
                )
                .transition(.opacity)
            }

            HStack {
                Button("← 返回") {
                    withAnimation(.acSpring) { step = isPromoFlow ? .promo : .tierSelection }
                }
                .buttonStyle(ACSecondaryButton())
                Spacer()
                Button {
                    controller.refreshSystemState(persist: false)
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(ACIconButton())
                .help("刷新权限状态")
                Button("继续 →") {
                    withAnimation(.acSpring) {
                        step =
                            (selectedMode == .byok && !controller.hasOnlineAPIKeyConfigured)
                            ? .apiKey : .completion
                    }
                }
                .buttonStyle(ACPrimaryButton())
                .disabled(controller.state.permissions.accessibility != .granted)
            }
        }
        .animation(.acSnap, value: controller.state.permissions.accessibility)
        .animation(.acSnap, value: controller.state.permissions.screenRecording)
        .animation(.acSnap, value: attemptedScreenRecording)
        .onAppear { controller.refreshSystemState(persist: false) }
        .onReceive(permissionPollTimer) { _ in
            controller.refreshSystemState(persist: false)
        }
    }

    // MARK: - Screen 5: API key (BYOK only)

    private var apiKeyScreen: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("你的 API key")
                .font(.ac(17, weight: .semibold))
                .foregroundStyle(Color.acTextPrimary)

            VStack(alignment: .leading, spacing: 6) {
                Text(
                    "粘贴 DeepSeek 的 key（sk-…），AC 会直接用 deepseek-flash。OpenRouter 的 key（sk-or-…）也可以。"
                )
                .font(.ac(12))
                .foregroundStyle(Color.acTextPrimary.opacity(0.75))
                .fixedSize(horizontal: false, vertical: true)

                Button("到 platform.deepseek.com 创建 key →") {
                    NSWorkspace.shared.open(URL(string: "https://platform.deepseek.com/api_keys")!)
                }
                .buttonStyle(.plain)
                .foregroundStyle(accent)
                .font(.ac(11, weight: .medium))
            }

            OpenRouterKeyField()
                .environmentObject(controller)

            HStack {
                Button("← 返回") { withAnimation(.acSpring) { step = .permissions } }
                    .buttonStyle(ACSecondaryButton())
                Spacer()
                Button("继续 →") { withAnimation(.acSpring) { step = .completion } }
                    .buttonStyle(ACPrimaryButton())
                    .disabled(!controller.hasOnlineAPIKeyConfigured)
            }
        }
    }

    // MARK: - Screen 6: Completion

    private var completionScreen: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 14) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundStyle(.green)

                Text("都设置好了。")
                    .font(.ac(22, weight: .semibold))
                    .foregroundStyle(Color.acTextPrimary)

                VStack(alignment: .leading, spacing: 8) {
                    completionSummaryRow(
                        icon: selectedMode == .offline ? "lock.fill" : "key.fill",
                        label: isPromoFlow
                            ? "免费试用：OpenRouter"
                            : (selectedMode == .offline
                                ? "完全私密：本机 AI" : "用自己的 key：\(controller.activeOnlineProvider.displayName)")
                    )
                    completionSummaryRow(
                        icon: "brain",
                        label: selectedMode != .offline && controller.usesDeepSeek
                            ? controller.activeModelShortName
                            : "\(controller.currentAITier.displayName)档 · \(tierDetailLabel)"
                    )
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: ACRadius.md, style: .continuous)
                        .fill(Color.acSurface)
                        .overlay(
                            RoundedRectangle(cornerRadius: ACRadius.md, style: .continuous).stroke(
                                Color.acHairline, lineWidth: 1))
                )

                Text("这些都可以在“设置 → AI”里改。")
                    .font(.ac(11))
                    .foregroundStyle(.secondary)
            }

            if isPromoFlow {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "gift")
                        .font(.system(size: 12))
                        .foregroundStyle(accent)
                        .padding(.top, 1)
                    Text(
                        "试用包含 \(promoLimitLabel) 的模型用量。用完后，到“设置 → AI”填自己的 key，或者改成本机模式。"
                    )
                    .font(.ac(11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                        .fill(Color.acSurface)
                        .overlay(
                            RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous).stroke(
                                Color.acHairline, lineWidth: 1))
                )
            }

            if selectedMode == .offline {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "arrow.down.circle")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .padding(.top, 1)
                    Text(
                        "本机模式要一次性下载约 2–5 GB（看档位）。下载在后台进行，主页能看到进度。"
                    )
                    .font(.ac(11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                        .fill(Color.acSurface)
                        .overlay(
                            RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous).stroke(
                                Color.acHairline, lineWidth: 1))
                )
            }

            Button("开始专注 →") {
                controller.completeOnboardingWizard()
                if selectedMode == .offline && !controller.setupDiagnostics.isReady {
                    controller.installRuntime()
                }
            }
            .buttonStyle(ACPrimaryButton())
        }
    }

    private func completionSummaryRow(icon: String, label: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(accent)
                .frame(width: 18)
            Text(label)
                .font(.ac(12, weight: .medium))
                .foregroundStyle(Color.acTextPrimary)
        }
    }

    private var tierDetailLabel: String {
        let tier = controller.currentAITier
        switch selectedMode {
        case .offline: return tier.localModelDisplayName
        case .byok: return AppController.shortModelName(for: tier.byokModelIdentifier)
        case .managed: return ""
        }
    }

    private var promoLimitLabel: String {
        String(format: "$%.2f", promoLimitUSD ?? 0.50)
    }
}

// MARK: - Mode card

private struct WizardModeCard: View {
    let icon: String
    let title: String
    var badge: String? = nil
    let description: String
    let isSelected: Bool
    let isDisabled: Bool
    let onSelect: () -> Void
    @Environment(\.acAccent) private var accent

    var body: some View {
        Button(action: { if !isDisabled { onSelect() } }) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(
                        isDisabled
                            ? Color.secondary.opacity(0.35)
                            : isSelected
                                ? accent
                                : Color.secondary.opacity(0.65)
                    )
                    .frame(width: 22, height: 22)
                    .background(
                        Circle().fill(
                            (isDisabled
                                ? Color.secondary
                                : isSelected
                                    ? accent
                                    : Color.secondary).opacity(0.10))
                    )
                    .padding(.top, 1)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(title)
                            .font(.ac(13, weight: .semibold))
                            .foregroundStyle(
                                isDisabled ? Color.secondary.opacity(0.5) : Color.acTextPrimary)
                        if let badge {
                            Text(badge)
                                .font(.ac(9, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(Color.acSurface)
                                        .overlay(
                                            Capsule(style: .continuous).stroke(
                                                Color.acHairline, lineWidth: 1))
                                )
                        }
                    }
                    Text(description)
                        .font(.ac(11))
                        .foregroundStyle(
                            isDisabled
                                ? Color.secondary.opacity(0.42)
                                : Color.acTextPrimary.opacity(0.72)
                        )
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                if !isDisabled {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(isSelected ? accent : Color.secondary.opacity(0.38))
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: ACRadius.md, style: .continuous)
                    .fill(isSelected && !isDisabled ? accent.opacity(0.08) : Color.acSurface)
                    .overlay(
                        RoundedRectangle(cornerRadius: ACRadius.md, style: .continuous)
                            .stroke(
                                isSelected && !isDisabled ? accent.opacity(0.45) : Color.acHairline,
                                lineWidth: isSelected && !isDisabled ? 1.5 : 1)
                    )
            )
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .animation(.acSnap, value: isSelected)
    }
}

// MARK: - Tier picker

struct WizardTierPicker: View {
    @Binding var selectedTier: AITier
    let mode: OnboardingMode
    @Environment(\.acAccent) private var accent

    private var recommendedTier: AITier {
        mode == .offline ? AITier.recommendedLocalTier() : .balanced
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // 3-way segmented control
            HStack(spacing: 0) {
                ForEach(AITier.allCases, id: \.self) { tier in
                    TierSegment(
                        tier: tier,
                        isSelected: selectedTier == tier,
                        isRecommended: tier == recommendedTier,
                        accent: accent
                    ) {
                        withAnimation(.acSnap) { selectedTier = tier }
                    }
                    if tier != .smartest {
                        Divider()
                            .frame(height: 36)
                            .opacity(0.2)
                    }
                }
            }
            .background(
                RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                    .fill(Color.acSurface)
                    .overlay(
                        RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                            .stroke(Color.acHairline, lineWidth: 1)
                    )
            )
            .clipShape(RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous))

            // Dynamic description card
            VStack(alignment: .leading, spacing: 8) {
                Text(selectedTier.description)
                    .font(.ac(12))
                    .foregroundStyle(Color.acTextPrimary.opacity(0.80))
                    .fixedSize(horizontal: false, vertical: true)

                Divider().opacity(0.3)

                tierDetailLine
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                    .fill(Color.acSurface)
                    .overlay(
                        RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                            .stroke(Color.acHairline, lineWidth: 1)
                    )
            )
            .animation(.acFade, value: selectedTier)

            // RAM-based note for low-memory local setups
            if mode == .offline, AITier.byokRecommendedOverLocal {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                    Text("你的 Mac 有 \(AITier.totalPhysicalMemoryGB) GB 内存，本机模式最适合“\(AITier.recommendedLocalTier().displayName)”档。想更聪明，就用自己的 key。")
                        .font(.ac(10))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                        .fill(Color.acSurface)
                        .overlay(
                            RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                                .stroke(Color.acHairline, lineWidth: 1)
                        )
                )
            }
        }
    }

    @ViewBuilder
    private var tierDetailLine: some View {
        switch mode {
        case .offline:
            HStack(spacing: 5) {
                Image(systemName: "desktopcomputer")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                Text(
                    "本机：\(selectedTier.localModelDisplayName) · \(selectedTier.localRAMEstimate)"
                )
                .font(.ac(10))
                .foregroundStyle(.secondary)
            }
        case .byok:
            HStack(spacing: 5) {
                Image(systemName: "key.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                let textShort = AppController.shortModelName(
                    for: selectedTier.byokModelIdentifierText)
                let imageShort = AppController.shortModelName(
                    for: selectedTier.byokModelIdentifierImage)
                Text("OpenRouter key：\(textShort) · \(imageShort) · \(selectedTier.byokCostEstimate)\nDeepSeek key：都用 \(AppController.shortModelName(for: OnlineProviderRouting.deepSeekModelIdentifier))")
                    .font(.ac(10))
                    .foregroundStyle(.secondary)
            }
        case .managed:
            EmptyView()
        }
    }
}

private struct TierSegment: View {
    let tier: AITier
    let isSelected: Bool
    let isRecommended: Bool
    let accent: Color
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            VStack(spacing: 3) {
                HStack(spacing: 3) {
                    Text(tier.displayName)
                        .font(.ac(12, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? accent : Color.acTextPrimary.opacity(0.65))
                    if isRecommended {
                        Text("★")
                            .font(.ac(10))
                            .foregroundStyle(
                                isSelected ? accent.opacity(0.9) : Color.secondary.opacity(0.5))
                    }
                }
                if isRecommended {
                    Text("推荐")
                        .font(.ac(9))
                        .foregroundStyle(
                            isSelected ? accent.opacity(0.8) : Color.secondary.opacity(0.5))
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: ACRadius.xs, style: .continuous)
                    .fill(isSelected ? accent.opacity(0.12) : Color.clear)
                    .padding(3)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Permission row

private struct WizardPermissionRow: View {
    let icon: String
    let title: String
    let description: String
    let state: PermissionState
    let onRequest: () -> Void
    @Environment(\.acAccent) private var accent

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: state == .granted ? "checkmark.circle.fill" : icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(state == .granted ? .green : accent)
                .frame(width: 22, height: 22)
                .background(
                    Circle().fill((state == .granted ? Color.green : accent).opacity(0.12))
                )
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.ac(13, weight: .semibold))
                        .foregroundStyle(Color.acTextPrimary)
                    if state == .granted {
                        Text("已打开")
                            .font(.ac(10, weight: .medium))
                            .foregroundStyle(.green.opacity(0.85))
                    }
                }
                Text(description)
                    .font(.ac(11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if state != .granted {
                    Button("打开“\(title)”") { onRequest() }
                        .buttonStyle(ACSecondaryButton())
                        .padding(.top, 2)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: ACRadius.md, style: .continuous)
                .fill(state == .granted ? Color.green.opacity(0.06) : Color.acSurface)
                .overlay(
                    RoundedRectangle(cornerRadius: ACRadius.md, style: .continuous)
                        .stroke(
                            state == .granted ? Color.green.opacity(0.22) : Color.acHairline,
                            lineWidth: 1)
                )
        )
        .animation(.acSnap, value: state)
    }
}
