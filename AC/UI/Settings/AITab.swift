//
//  AITab.swift
//  AC
//
//  Mode pills + intensity slider + tier picker + OR key + local models.
//

import SwiftUI
import UniformTypeIdentifiers

struct AITab: View {
    @EnvironmentObject private var controller: AppController
    @Environment(\.acAccent) private var accent

    @State private var showVisionInfo = false
    @State private var showEconomyInfo = false
    @State private var showZDRInfo = false
    @State private var showZDRDisableConfirm = false
    @State private var zdrEnabled = OnlineProviderRouting.isZDREnforced()
    @State private var showDeleteModelConfirm = false
    @State private var modelToDeleteIdentifier: String?
    @State private var modelToDeleteName: String?
    @State private var modelToDeleteIsCustom = false
    @State private var modelToRenameIdentifier: String?
    @State private var renameDraft = ""
    /// The rename popover is shared by local and online custom cards; this routes the
    /// commit to the right backend (online keys cards by UUID, local by identifier).
    @State private var renamingOnline = false

    // Add-form drafts (name, source, model ids, expanded flag) live on the controller
    // so they survive navigating away from Settings — see `AppController` drafts.

    private var config: MonitoringConfiguration { controller.state.monitoringConfiguration }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Vision + cadence card
            VStack(alignment: .leading, spacing: 0) {
                // Vision row
                HStack(spacing: 8) {
                    Toggle("", isOn: Binding(
                        get: { controller.visionEnabled },
                        set: { controller.updateVisionEnabled($0) }
                    ))
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .tint(accent)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("看截图")
                            .font(.ac(12, weight: .medium))
                            .foregroundStyle(Color.acTextPrimary)
                        Text("截图发给你选的 AI 判断")
                            .font(.ac(10))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        withAnimation(.acSnap) { showVisionInfo.toggle() }
                    } label: {
                        Image(systemName: "info.circle")
                            .font(.system(size: 12))
                            .foregroundStyle(accent)
                    }
                    .buttonStyle(.plain)
                }
                .padding(10)

                if showVisionInfo {
                    Text("AC 会定时截屏，判断你在做什么。截图用完就丢，只保留判断结果。在线模式下，截图会发给你设置的 AI；本机模式下不外传。关掉后更省 token，但只能看软件名和窗口标题，可能判断不准。")
                        .font(.acCaption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 10)
                        .padding(.bottom, 8)
                }

                Divider().opacity(0.3)

                // Cadence row
                VStack(alignment: .leading, spacing: 6) {
                    Text("提醒得多勤？")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .tracking(0.06)
                        .foregroundStyle(Color.acTextPrimary.opacity(0.38))
                    cadencePills
                    Text(cadenceDescription)
                        .font(.acCaption)
                        .foregroundStyle(.secondary)
                }
                .padding(10)
            }
            .background(
                RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                    .fill(Color.acSurface)
                    .overlay(
                        RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                            .stroke(Color.acHairline, lineWidth: 1)
                    )
            )

            Divider().opacity(0.3)

            // Mode
            sectionLabel("AC 用哪种 AI")
            modePills

            ramBanner

            // Tier
            // Tiers and custom models pick OpenRouter or local models. With a DeepSeek
            // key AC always calls deepseek-flash, so the picker would do nothing.
            if config.inferenceBackend == .local || !controller.usesDeepSeek {
                sectionLabel("聪明程度")
                tierPicker
            }

            if let notice = controller.modelMismatchNotice {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .foregroundStyle(accent)
                    Text(notice)
                        .font(.acCaption)
                        .foregroundStyle(Color.acTextPrimary.opacity(0.85))
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                        .fill(accent.opacity(0.08))
                        .overlay(
                            RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                                .stroke(accent.opacity(0.25), lineWidth: 1)
                        )
                )
            }

            // Backend-specific sections
            if config.inferenceBackend == .openRouter {
                orKeySection
            } else {
                runtimeUpdateBanner
                localModelSection
            }

            // Privacy (OpenRouter only). Custom online models are now added inline
            // under the tier list (mirroring local custom models), so the old raw
            // "Advanced mode" override is gone — ZDR is all that lives here.
            if config.inferenceBackend == .openRouter && !controller.usesDeepSeek {
                Divider().opacity(0.3)
                onlinePrivacySection
            }
        }
        .alert(modelToDeleteIsCustom ? "移除模型？" : "删除模型？", isPresented: $showDeleteModelConfirm) {
            Button(modelToDeleteIsCustom ? "移除" : "删除", role: .destructive) {
                if let modelToDeleteIdentifier {
                    if modelToDeleteIsCustom {
                        controller.removeCustomLocalModel(identifier: modelToDeleteIdentifier)
                    } else {
                        deleteModel(identifier: modelToDeleteIdentifier)
                    }
                }
                modelToDeleteIsCustom = false
            }
            Button("取消", role: .cancel) { modelToDeleteIsCustom = false }
        } message: {
            let isLinkedFile = modelToDeleteIdentifier.map(RuntimeSetupService.isLocalFileModelIdentifier) ?? false
            if let modelToDeleteIdentifier,
               modelToDeleteIdentifier == controller.activeLocalModelIdentifier() {
                Text("这是正在用的模型。\(modelToDeleteIsCustom ? "移除" : "删除")后，AC 会换到下一个可用的模型。")
            } else if let modelToDeleteName {
                if isLinkedFile {
                    Text("只移除 \(modelToDeleteName) 的链接，文件还在硬盘上。")
                } else {
                    Text(modelToDeleteIsCustom
                         ? "移除 \(modelToDeleteName)，并删除下载的文件。"
                         : "从硬盘上删除 \(modelToDeleteName)。")
                }
            } else {
                Text("会腾出硬盘空间。")
            }
        }
    }

    // MARK: - Cadence pills

    private var cadencePills: some View {
        HStack(spacing: 4) {
            ForEach([MonitoringCadenceMode.gentle, .balanced, .sharp], id: \.self) { mode in
                let isSelected = config.cadenceMode == mode
                Button {
                    controller.updateMonitoringCadenceMode(mode)
                    controller.updateTitleLengthForTextOnly(mode.recommendedTitleLengthForTextOnly)
                } label: {
                    Text(cadenceModeLabel(mode))
                        .font(.ac(11, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? Color.white : Color.acTextPrimary.opacity(0.7))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(isSelected ? accent : Color.acSurfaceInset)
                                .overlay(
                                    Capsule(style: .continuous)
                                        .stroke(isSelected ? accent.opacity(0.5) : Color.acHairline, lineWidth: 0.5)
                                )
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func cadenceModeLabel(_ mode: MonitoringCadenceMode) -> String {
        switch mode {
        case .gentle:   return "平和"
        case .balanced: return "适中"
        case .sharp:    return "直接"
        }
    }

    private var cadenceDescription: String {
        switch config.cadenceMode {
        case .gentle:   return "很少提醒，给你留余地，走神后反应慢一些"
        case .balanced: return "明显走神时提醒，适合大多数人"
        case .sharp:    return "很快发现走神，提醒更勤；调用模型更多，费用略高"
        }
    }

    // MARK: - Mode pills

    private var modePills: some View {
        HStack(spacing: 8) {
            modePill(
                id: .openRouter,
                label: "在线",
                sub: "用自己的 key",
                badge: AITier.byokRecommendedOverLocal ? "★ 推荐" : nil,
                disabled: false
            )
            modePill(
                id: .local,
                label: "本机",
                sub: "私密 · 离线",
                disabled: false
            )
            managedPill
        }
    }

    private var managedPill: some View {
        Button { } label: {
            VStack(spacing: 2) {
                HStack(spacing: 4) {
                    Text("包办版")
                        .font(.ac(12, weight: .medium))
                        .foregroundStyle(Color.secondary.opacity(0.5))
                    Image(systemName: "info.circle")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.secondary.opacity(0.4))
                }
                Text("还没上线")
                    .font(.ac(10))
                    .foregroundStyle(Color.secondary.opacity(0.35))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: ACRadius.md, style: .continuous)
                    .fill(Color.acSurface)
                    .overlay(
                        RoundedRectangle(cornerRadius: ACRadius.md, style: .continuous)
                            .stroke(Color.acHairline, lineWidth: 1)
                    )
            )
            .opacity(0.6)
        }
        .buttonStyle(.plain)
        .disabled(true)
        .help("包办版还没上线，可以到 accountycat.com/managed-waitlist 登记")
        .contextMenu {
            Button("加入等候名单…") {
                NSWorkspace.shared.open(URL(string: "https://accountycat.com/managed-waitlist")!)
            }
        }
    }

    private func modePill(id: MonitoringInferenceBackend, label: String, sub: String, badge: String? = nil, disabled: Bool) -> some View {
        let isSelected = config.inferenceBackend == id
        return Button {
            guard !disabled else { return }
            controller.updateMonitoringInferenceBackend(id)
        } label: {
            VStack(spacing: 2) {
                Text(label)
                    .font(.ac(12, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(disabled ? Color.secondary.opacity(0.5) : (isSelected ? accent : Color.acTextPrimary))
                if let badge, !isSelected {
                    Text(badge)
                        .font(.ac(9, weight: .semibold))
                        .foregroundStyle(accent)
                }
                Text(sub)
                    .font(.ac(10))
                    .foregroundStyle(disabled ? Color.secondary.opacity(0.35) : .secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: ACRadius.md, style: .continuous)
                    .fill(isSelected && !disabled ? accent.opacity(0.10) : Color.acSurface)
                    .overlay(
                        RoundedRectangle(cornerRadius: ACRadius.md, style: .continuous)
                            .stroke(isSelected && !disabled ? accent.opacity(0.4) : Color.acHairline, lineWidth: 1)
                    )
            )
            .opacity(disabled ? 0.6 : 1.0)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }

    // MARK: - Hardware recommendation

    @ViewBuilder
    private var ramBanner: some View {
        if config.inferenceBackend == .local, AITier.byokRecommendedOverLocal {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.system(size: 10))
                    .foregroundStyle(accent)
                Text("这台 Mac 建议用在线模式：模型更聪明，更省内存。")
                    .font(.ac(10))
                    .foregroundStyle(Color.acTextPrimary.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                    .fill(accent.opacity(0.06))
                    .overlay(
                        RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                            .stroke(accent.opacity(0.15), lineWidth: 1)
                    )
            )
        }
    }

    // MARK: - Tier picker

    @ViewBuilder
    private var tierPicker: some View {
        if config.inferenceBackend == .local {
            localModelCards
        } else {
            onlineModelCards
        }
    }

    /// Built-in tier cards + user-added custom online model cards + the inline adder.
    /// Mirrors `localModelCards` so both backends manage custom models the same way.
    private var onlineModelCards: some View {
        VStack(spacing: 6) {
            onlineTierPicker
            ForEach(controller.onlineCustomModelsForDisplay()) { model in
                onlineCustomModelCard(model)
            }
            onlineCustomModelAdder
                .padding(.top, 2)
        }
    }

    private var onlineTierPicker: some View {
        VStack(spacing: 6) {
            ForEach(AITier.allCases, id: \.self) { tier in
                // A tier is active only when no custom model is selected; selecting a
                // custom card points the identifiers away from every tier's defaults.
                let isSelected = controller.activeOnlineCustomModel() == nil
                    && controller.currentAITier == tier
                let isRecommended = tier == .balanced
                Button {
                    controller.updateAITier(tier)
                } label: {
                    HStack(spacing: 10) {
                        ZStack {
                            Circle()
                                .stroke(isSelected ? accent : Color.acHairline, lineWidth: 1.5)
                                .frame(width: 16, height: 16)
                            if isSelected {
                                Circle()
                                    .fill(accent)
                                    .frame(width: 8, height: 8)
                            }
                        }
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 4) {
                                Text(tier.displayName)
                                    .font(.ac(12, weight: isSelected ? .semibold : .medium))
                                    .foregroundStyle(Color.acTextPrimary)
                                if tier == .economy {
                                    Image(systemName: "info.circle")
                                        .font(.system(size: 9))
                                        .foregroundStyle(Color.secondary.opacity(0.5))
                                        .onTapGesture { showEconomyInfo = true }
                                        .popover(isPresented: $showEconomyInfo, arrowEdge: .top) {
                                            Text(AITier.economyTierQualityNote)
                                                .font(.ac(11))
                                                .foregroundStyle(Color.acTextPrimary)
                                                .padding(12)
                                                .frame(width: 220)
                                        }
                                }
                                if isRecommended {
                                    Text("推荐")
                                        .font(.ac(8, weight: .semibold))
                                        .foregroundStyle(accent.opacity(0.7))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(
                                            Capsule(style: .continuous)
                                                .fill(accent.opacity(0.10))
                                                .overlay(
                                                    Capsule(style: .continuous)
                                                        .stroke(accent.opacity(0.2), lineWidth: 0.5)
                                                )
                                        )
                                }
                            }
                            Text(tier.description)
                                .font(.ac(10))
                                .foregroundStyle(.secondary)
                            if config.inferenceBackend == .openRouter {
                                Text(tierModelSummary(for: tier))
                                    .font(.ac(10, weight: .medium))
                                    .foregroundStyle(Color.acTextPrimary.opacity(0.65))
                                    .padding(.top, 1)
                            }
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                            .fill(isSelected ? accent.opacity(0.08) : Color.clear)
                            .overlay(
                                RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                                    .stroke(isSelected ? accent.opacity(0.3) : Color.clear, lineWidth: 1)
                            )
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var localModelCards: some View {
        VStack(spacing: 6) {
            ForEach(localModelCardDescriptors) { card in
                localModelCard(card)
            }
            localCustomModelAdder
                .padding(.top, 2)
        }
    }

    // MARK: - Inline custom local model adder

    /// A collapsed "+ Add a custom model" affordance that expands inline, right
    /// under the model list it feeds. Drafts persist on the controller, so opening
    /// chat to grab a repo id and coming back keeps what was typed.
    private var localCustomModelAdder: some View {
        CustomModelAddCard(
            isExpanded: $controller.addLocalModelExpanded,
            name: $controller.localModelDraftName,
            namePlaceholder: "名字（例如 Gemma 12B）",
            hasDraft: localDraftHasContent,
            error: nil,
            isWorking: false,
            canAdd: !controller.localModelDraftIdentifier.isEmpty,
            addTitle: controller.localModelDraftSource == .file ? "添加" : "添加",
            accent: accent,
            onAdd: { controller.addCustomLocalModelFromDraft() },
            onClear: { withAnimation(.acSnap) { controller.resetLocalModelDraft() } }
        ) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    addSourcePill("Hugging Face", source: .huggingFace)
                    addSourcePill("本机文件", source: .file)
                }

                if controller.localModelDraftSource == .huggingFace {
                    customModelFieldLabel("模型（Hugging Face GGUF）")
                    TextField("unsloth/gemma-4-12b-it-GGUF:Q4_K_M", text: $controller.localModelDraftRepo)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 11, design: .monospaced))
                        .onSubmit { controller.addCustomLocalModelFromDraft() }
                    Text("粘贴 Hugging Face 的 GGUF 仓库名，后面可以加 :QUANT。添加后就能下载。")
                        .font(.ac(10))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Button {
                        chooseLocalModelFile()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "folder")
                                .font(.system(size: 11, weight: .semibold))
                            Text(controller.localModelDraftFilePath.isEmpty ? "选择 .gguf 文件…" : "换一个文件…")
                                .font(.ac(11, weight: .medium))
                        }
                        .foregroundStyle(accent)
                    }
                    .buttonStyle(.plain)
                    if !controller.localModelDraftFilePath.isEmpty {
                        Text(controller.localModelDraftFilePath)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(Color.acTextPrimary.opacity(0.6))
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    Text("链接你已有的 .gguf 文件。AC 直接用它，不复制、不重新下载。")
                        .font(.ac(10))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    /// True when the local add form has anything worth preserving.
    private var localDraftHasContent: Bool {
        !controller.localModelDraftName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !controller.localModelDraftRepo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !controller.localModelDraftFilePath.isEmpty
    }

    private func addSourcePill(_ label: String, source: CustomModelSource) -> some View {
        let isSelected = controller.localModelDraftSource == source
        return Button {
            withAnimation(.acSnap) { controller.localModelDraftSource = source }
        } label: {
            Text(label)
                .font(.ac(10, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(isSelected ? Color.white : Color.acTextPrimary.opacity(0.7))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(
                    Capsule(style: .continuous)
                        .fill(isSelected ? accent : Color.acSurface)
                        .overlay(
                            Capsule(style: .continuous)
                                .stroke(isSelected ? accent.opacity(0.5) : Color.acHairline, lineWidth: 0.5)
                        )
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Rename popover

    /// A small, styled inline editor anchored to the card's pencil — nicer than the
    /// stock rename alert and keeps the edit visually attached to the model it renames.
    private func renamePopover(for identifier: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("重命名模型")
                .font(.ac(11, weight: .semibold))
                .foregroundStyle(Color.acTextPrimary)
            TextField("名字", text: $renameDraft)
                .textFieldStyle(.roundedBorder)
                .font(.ac(12))
                .frame(width: 200)
                .onSubmit { commitRename(identifier: identifier) }
            HStack(spacing: 8) {
                Spacer()
                Button("取消") { modelToRenameIdentifier = nil }
                    .buttonStyle(.plain)
                    .font(.ac(11, weight: .medium))
                    .foregroundStyle(.secondary)
                Button("保存") { commitRename(identifier: identifier) }
                    .buttonStyle(ACPrimaryButton())
            }
        }
        .padding(14)
    }

    private func commitRename(identifier: String) {
        if renamingOnline {
            controller.renameCustomOnlineModel(id: identifier, displayName: renameDraft)
        } else {
            controller.renameCustomLocalModel(identifier: identifier, displayName: renameDraft)
        }
        modelToRenameIdentifier = nil
        renamingOnline = false
    }

    private func chooseLocalModelFile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.prompt = "链接"
        panel.message = "选择硬盘上已有的 .gguf 模型文件。"
        if let ggufType = UTType(filenameExtension: "gguf") {
            panel.allowedContentTypes = [ggufType]
        }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        controller.localModelDraftFilePath = url.path
        // Pre-fill the name from the filename so the user usually just hits Add.
        if controller.localModelDraftName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            controller.localModelDraftName = url.deletingPathExtension().lastPathComponent
        }
    }

    private var localModelCardDescriptors: [LocalModelCardDescriptor] {
        let defaults = AITier.allCases.map { tier in
            LocalModelCardDescriptor(
                title: tier.displayName,
                // Built-in tiers show only the friendly model name + RAM; the raw
                // Hugging Face id (e.g. unsloth/Qwen3.5-9B-GGUF:UD-Q4_K_XL) is noise.
                subtitle: "",
                detail: "\(tier.localModelDisplayName) · \(tier.localRAMEstimate)",
                modelIdentifier: tier.localModelIdentifierText,
                tier: tier,
                isRecommended: tier == AITier.recommendedLocalTier()
            )
        }
        let defaultIDs = Set(defaults.map(\.modelIdentifier))
        let custom = controller.localCustomModelsForDisplay()
            .filter { !defaultIDs.contains($0.modelIdentifier) }
            .map { model in
                LocalModelCardDescriptor(
                    title: model.displayName,
                    subtitle: model.modelIdentifier,
                    // No "custom local model" filler — the name plus the technical id
                    // (HF repo or linked file path) below it is all the context needed.
                    detail: "",
                    modelIdentifier: model.modelIdentifier,
                    tier: nil,
                    isRecommended: false
                )
            }
        return defaults + custom
    }

    private func localModelCard(_ card: LocalModelCardDescriptor) -> some View {
        let activeIdentifier = controller.activeLocalModelIdentifier()
        let isSelected = activeIdentifier == card.modelIdentifier
        let isInstalled = controller.localModelInstalled(card.modelIdentifier)
        let isPending = controller.pendingLocalModelChange?.modelIdentifier == card.modelIdentifier
        let isDownloading = isPending && controller.installingRuntime

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                ZStack {
                    Circle()
                        .stroke(isSelected ? accent : Color.acHairline, lineWidth: 1.5)
                        .frame(width: 16, height: 16)
                    if isSelected {
                        Circle()
                            .fill(accent)
                            .frame(width: 8, height: 8)
                    }
                }
                .padding(.top, 2)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(card.title)
                            .font(.ac(12, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(Color.acTextPrimary)
                            .lineLimit(1)
                        if card.tier == nil {
                            Button {
                                renameDraft = card.title
                                modelToRenameIdentifier = card.modelIdentifier
                            } label: {
                                Image(systemName: "pencil")
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(Color.secondary.opacity(0.6))
                            }
                            .buttonStyle(.plain)
                            .help("重命名这个模型")
                            .popover(
                                isPresented: Binding(
                                    get: { modelToRenameIdentifier == card.modelIdentifier },
                                    set: { if !$0 { modelToRenameIdentifier = nil } }
                                ),
                                arrowEdge: .bottom
                            ) {
                                renamePopover(for: card.modelIdentifier)
                            }
                        }
                        if card.isRecommended {
                            localStatusBadge("推荐", tint: accent)
                        }
                        if isSelected {
                            localStatusBadge("使用中", tint: accent)
                        }
                    }
                    if !card.detail.isEmpty {
                        Text(card.detail)
                            .font(.ac(10))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    if !card.subtitle.isEmpty {
                        Text(card.subtitle)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(Color.acTextPrimary.opacity(0.5))
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }

                Spacer(minLength: 8)

                localModelCardControls(
                    card,
                    isInstalled: isInstalled,
                    isPending: isPending,
                    isDownloading: isDownloading
                )
            }

            if isPending {
                localModelDownloadProgress(card.modelIdentifier, isDownloading: isDownloading)
            } else if !isInstalled {
                let partialBytes = controller.localModelDownloadedBytes(card.modelIdentifier)
                if partialBytes > 0 {
                    Text("已下载 \(formatBytes(partialBytes))")
                        .font(.ac(10))
                        .foregroundStyle(Color.acTextPrimary.opacity(0.58))
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .contentShape(RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous))
        .onTapGesture {
            guard isInstalled else { return }
            controller.selectInstalledLocalModel(identifier: card.modelIdentifier, tier: card.tier)
        }
        .background(
            RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                .fill(isSelected ? accent.opacity(0.08) : Color.clear)
                .overlay(
                    RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                        .stroke(isSelected ? accent.opacity(0.3) : Color.acHairline.opacity(0.6), lineWidth: 1)
                )
        )
    }

    private func localStatusBadge(_ text: String, tint: Color) -> some View {
        Text(text)
            .font(.ac(8, weight: .semibold))
            .foregroundStyle(tint.opacity(0.75))
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(
                Capsule(style: .continuous)
                    .fill(tint.opacity(0.10))
                    .overlay(
                        Capsule(style: .continuous)
                            .stroke(tint.opacity(0.2), lineWidth: 0.5)
                    )
            )
    }

    @ViewBuilder
    private func localModelCardControls(
        _ card: LocalModelCardDescriptor,
        isInstalled: Bool,
        isPending: Bool,
        isDownloading: Bool
    ) -> some View {
        let isCustom = card.tier == nil
        HStack(spacing: 6) {
            if isPending {
                iconButton(
                    systemName: isDownloading ? "pause.fill" : "play.fill",
                    tint: accent,
                    help: isDownloading ? "暂停下载" : "继续下载"
                ) {
                    if isDownloading {
                        controller.pauseLocalModelDownload(identifier: card.modelIdentifier)
                    } else {
                        controller.resumeLocalModelDownload(identifier: card.modelIdentifier)
                    }
                }
                if isCustom {
                    // For a custom card, "stop" is the same as removing it — the
                    // user added it, so there's no built-in card to fall back to.
                    iconButton(systemName: "trash", tint: .red, help: "移除自定义模型") {
                        controller.removeCustomLocalModel(identifier: card.modelIdentifier)
                    }
                } else {
                    iconButton(systemName: "xmark", tint: .red, help: "停止并删除没下完的文件") {
                        controller.stopLocalModelDownload(identifier: card.modelIdentifier)
                    }
                }
            } else if isInstalled {
                iconButton(systemName: "trash", tint: .red, help: isCustom ? "移除自定义模型" : "删除已下载的模型") {
                    modelToDeleteIdentifier = card.modelIdentifier
                    modelToDeleteName = card.title
                    modelToDeleteIsCustom = isCustom
                    showDeleteModelConfirm = true
                }
            } else {
                iconButton(systemName: "arrow.down", tint: accent, help: "下载模型") {
                    controller.startLocalModelDownload(identifier: card.modelIdentifier)
                }
                if isCustom {
                    // A custom card that never installed (e.g. the id didn't resolve
                    // on Hugging Face) can be removed outright — no confirm needed.
                    iconButton(systemName: "trash", tint: .red, help: "移除自定义模型") {
                        controller.removeCustomLocalModel(identifier: card.modelIdentifier)
                    }
                }
            }
        }
    }

    private func iconButton(
        systemName: String,
        tint: Color,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(tint.opacity(0.82))
                .frame(width: 26, height: 26)
                .background(
                    Circle()
                        .fill(tint.opacity(0.08))
                        .overlay(Circle().stroke(tint.opacity(0.18), lineWidth: 1))
                )
        }
        .buttonStyle(.plain)
        .help(help)
    }

    @ViewBuilder
    private func localModelDownloadProgress(_ identifier: String, isDownloading: Bool) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            if isDownloading, let progress = controller.setupProgressValue {
                ProgressView(value: progress)
                    .progressViewStyle(.linear)
            } else if isDownloading {
                ProgressView()
                    .progressViewStyle(.linear)
            } else {
                ProgressView(value: 0)
                    .progressViewStyle(.linear)
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(isDownloading ? downloadStatusText : pausedDownloadStatusText(for: identifier))
                    .lineLimit(2)
                Spacer(minLength: 6)
                if isDownloading, let progress = controller.setupProgressValue {
                    Text("\(max(0, min(100, Int((progress * 100).rounded()))))%")
                } else if !isDownloading {
                    Text("已暂停")
                }
            }
            .font(.ac(10))
            .foregroundStyle(Color.acTextPrimary.opacity(0.72))
        }
    }

    // MARK: - OpenRouter key

    private var orKeySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider().opacity(0.3)
            sectionLabel("API key")
            Text("粘贴 DeepSeek 的 key（sk-…）或 OpenRouter 的 key（sk-or-…）。")
                .font(.acCaption)
                .foregroundStyle(.secondary)
                .padding(.top, -10)

            OpenRouterKeyField(compact: true)
                .environmentObject(controller)
        }
    }

    // MARK: - Local runtime update

    @ViewBuilder
    private var runtimeUpdateBanner: some View {
        if controller.updatingRuntime {
            // Update in progress — inline, the app stays usable on the old runtime.
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(controller.runtimeUpdateMessage ?? "正在更新本机运行环境…")
                        .font(.ac(11))
                        .foregroundStyle(Color.acTextPrimary.opacity(0.8))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Text("更新完之前 AC 继续用现在的版本，不用重启。")
                    .font(.acCaption)
                    .foregroundStyle(Color.acTextPrimary.opacity(0.6))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .background(runtimeBannerBackground)
        } else if controller.runtimeUpdateAvailable, !controller.installingRuntime {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(accent)
                    Text(
                        "本机运行环境有新版本，更新后能支持更多模型。"
                    )
                    .font(.ac(11))
                    .foregroundStyle(Color.acTextPrimary.opacity(0.8))
                    .fixedSize(horizontal: false, vertical: true)
                }
                HStack {
                    Spacer()
                    Button("更新运行环境") {
                        controller.updateRuntime()
                    }
                    .buttonStyle(ACPrimaryButton())
                }
            }
            .padding(10)
            .background(runtimeBannerBackground)
        }
    }

    private var runtimeBannerBackground: some View {
        RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
            .fill(accent.opacity(0.08))
            .overlay(
                RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                    .stroke(accent.opacity(0.25), lineWidth: 1)
            )
    }

    // MARK: - Local model storage

    @ViewBuilder
    private var localModelSection: some View {
        if controller.setupErrorMessage != nil
            || controller.localModelStorageMessage != nil
            || controller.localModelStorageError != nil {
            VStack(alignment: .leading, spacing: 10) {
                Divider().opacity(0.3)
                sectionLabel("本机模型状态")

                if let err = controller.setupErrorMessage {
                    localSetupErrorBanner(err)
                }

                if let message = controller.localModelStorageMessage {
                    Text(message)
                        .font(.acCaption)
                        .foregroundStyle(Color.acTextPrimary.opacity(0.72))
                }

                if let message = controller.localModelStorageError {
                    Text(message)
                        .font(.acCaption)
                        .foregroundStyle(.red.opacity(0.9))
                }
            }
        }
    }

    /// "1.3 GB of 5.2 GB" when a total is known, otherwise downloaded-so-far or a
    /// generic message. Mirrors the live byte tracking driven during install.
    private var downloadStatusText: String {
        if let downloaded = controller.setupDownloadedBytes,
           let total = controller.setupTotalBytes, total > 0 {
            return "\(formatBytes(downloaded)) / \(formatBytes(total))"
        }
        if let downloaded = controller.setupDownloadedBytes, downloaded > 0 {
            return "已下载 \(formatBytes(downloaded))…"
        }
        return controller.setupProgressMessage ?? "正在下载模型…"
    }

    private func pausedDownloadStatusText(for identifier: String) -> String {
        let downloaded = controller.localModelDownloadedBytes(identifier)
        if downloaded > 0 {
            return "已下载 \(formatBytes(downloaded))"
        }
        return "下载已暂停"
    }

    private func formatBytes(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    @ViewBuilder
    private func localSetupErrorBanner(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.red.opacity(0.85))
                Text(message)
                    .font(.ac(11))
                    .foregroundStyle(.red.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("重试") {
                    controller.setupErrorMessage = nil
                    controller.installRuntime(
                        modelIdentifier: controller.pendingLocalModelChange?.modelIdentifier
                    )
                }
                .buttonStyle(ACPrimaryButton())
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                .fill(Color.red.opacity(0.08))
                .overlay(
                    RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                        .stroke(Color.red.opacity(0.2), lineWidth: 1)
                )
        )
    }

    private func deleteModel(identifier: String) {
        controller.deleteLocalModel(identifier: identifier)
        modelToDeleteIdentifier = nil
        modelToDeleteName = nil
    }

    // MARK: - Custom online models

    /// One custom OpenRouter model card: a named text+image pair the user added and
    /// AC validated. Selectable, renamable, deletable — the online analogue of a
    /// custom local model card, minus the download/install controls.
    private func onlineCustomModelCard(_ model: OnlineCustomModel) -> some View {
        let isSelected = controller.activeOnlineCustomModel()?.id == model.id
        return HStack(alignment: .top, spacing: 10) {
            ZStack {
                Circle()
                    .stroke(isSelected ? accent : Color.acHairline, lineWidth: 1.5)
                    .frame(width: 16, height: 16)
                if isSelected {
                    Circle().fill(accent).frame(width: 8, height: 8)
                }
            }
            .padding(.top, 2)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(model.displayName)
                        .font(.ac(12, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(Color.acTextPrimary)
                        .lineLimit(1)
                    Button {
                        renameDraft = model.displayName
                        renamingOnline = true
                        modelToRenameIdentifier = model.id
                    } label: {
                        Image(systemName: "pencil")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(Color.secondary.opacity(0.6))
                    }
                    .buttonStyle(.plain)
                    .help("重命名这个模型")
                    .popover(
                        isPresented: Binding(
                            get: { modelToRenameIdentifier == model.id },
                            set: { if !$0 { modelToRenameIdentifier = nil; renamingOnline = false } }
                        ),
                        arrowEdge: .bottom
                    ) {
                        renamePopover(for: model.id)
                    }
                    if isSelected {
                        localStatusBadge("使用中", tint: accent)
                    }
                }
                Text(onlineCustomModelSummary(model))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Color.acTextPrimary.opacity(0.55))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 8)

            iconButton(systemName: "trash", tint: .red, help: "移除自定义模型") {
                controller.removeCustomOnlineModel(id: model.id)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .contentShape(RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous))
        .onTapGesture {
            controller.selectOnlineCustomModel(model)
        }
        .background(
            RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                .fill(isSelected ? accent.opacity(0.08) : Color.clear)
                .overlay(
                    RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                        .stroke(isSelected ? accent.opacity(0.3) : Color.acHairline.opacity(0.6), lineWidth: 1)
                )
        )
    }

    /// Compact "text · image" line under a custom card, reusing the friendly names.
    private func onlineCustomModelSummary(_ model: OnlineCustomModel) -> String {
        let text = AppController.shortModelName(for: model.textModelIdentifier)
        let image = AppController.shortModelName(for: model.imageModelIdentifier)
        return text == image ? text : "\(text) · \(image)"
    }

    /// A collapsed "+ Add a custom model" affordance that expands into a form for an
    /// OpenRouter text+image pair, validated against the live catalog before it's
    /// added. Shares chrome with `localCustomModelAdder` via `CustomModelAddCard`.
    private var onlineCustomModelAdder: some View {
        CustomModelAddCard(
            isExpanded: $controller.addOnlineModelExpanded,
            name: $controller.onlineModelDraftName,
            namePlaceholder: "名字（例如 快速组合）",
            hasDraft: onlineDraftHasContent,
            error: controller.addOnlineModelError,
            isWorking: controller.validatingOnlineModel,
            canAdd: !controller.onlineModelDraftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && !controller.onlineModelDraftImage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            addTitle: "添加",
            accent: accent,
            onAdd: { saveOnlineCustomModel() },
            onClear: { withAnimation(.acSnap) { controller.resetOnlineModelDraft() } }
        ) {
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 5) {
                    customModelFieldLabel("文字模型")
                    TextField("例如 openai/gpt-5.4-nano", text: $controller.onlineModelDraftText)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 11, design: .monospaced))
                        .onSubmit { saveOnlineCustomModel() }
                }
                VStack(alignment: .leading, spacing: 5) {
                    customModelFieldLabel("看图模型")
                    TextField("例如 google/gemma-4-31b-it", text: $controller.onlineModelDraftImage)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 11, design: .monospaced))
                        .onSubmit { saveOnlineCustomModel() }
                }
                Text("按“服务商/模型名”的格式粘贴 OpenRouter 模型 ID。AC 会先检查模型存在、看图模型能收图片，再添加。")
                    .font(.ac(10))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// True when the online add form has anything worth preserving.
    private var onlineDraftHasContent: Bool {
        !controller.onlineModelDraftName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !controller.onlineModelDraftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !controller.onlineModelDraftImage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func saveOnlineCustomModel() {
        guard !controller.validatingOnlineModel,
              !controller.onlineModelDraftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !controller.onlineModelDraftImage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return }
        Task { await controller.addCustomOnlineModelFromDraft() }
    }

    /// OpenRouter privacy controls (ZDR). Lives below the model cards now that the
    /// raw "advanced" model override is gone.
    private var onlinePrivacySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            zdrToggleRow
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                .fill(Color.acSurfaceInset)
        )
    }

    private var zdrToggleRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text("不保留数据")
                            .font(.ac(12, weight: .medium))
                            .foregroundStyle(Color.acTextPrimary)
                        Text("（推荐）")
                            .font(.acCaption)
                            .foregroundStyle(.secondary)
                    }
                    Text(zdrEnabled
                         ? "只用不记录、不保留你内容的服务商。"
                         : "已关闭，服务商可能会记录内容。只有你要的模型不支持时才关。")
                        .font(.acCaption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("", isOn: Binding(
                    get: { zdrEnabled },
                    set: { newValue in
                        if newValue {
                            zdrEnabled = true
                            OnlineProviderRouting.setZDREnforced(true)
                        } else {
                            showZDRDisableConfirm = true
                        }
                    }
                ))
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(accent)
                Button {
                    withAnimation(.acSnap) { showZDRInfo.toggle() }
                } label: {
                    Image(systemName: "info.circle")
                        .font(.system(size: 12))
                        .foregroundStyle(accent)
                }
                .buttonStyle(.plain)
            }
            if showZDRInfo {
                Text("打开后，OpenRouter 只把请求发给签约承诺不记录、不保留内容的服务商。默认打开。少数模型没有这类服务商，要用它们时才关。")
                    .font(.acCaption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .alert("关闭“不保留数据”？", isPresented: $showZDRDisableConfirm) {
            Button("关闭", role: .destructive) {
                zdrEnabled = false
                OnlineProviderRouting.setZDREnforced(false)
            }
            Button("保持打开", role: .cancel) { }
        } message: {
            Text("关闭后，OpenRouter 选的服务商可能会记录你的内容和截图。只有你选的模型不支持时才需要关。")
        }
    }

    /// Compact "text · image" model summary shown under each tier in the BYOK picker.
    /// Keeps users honest about exactly which OpenRouter models a tier maps to.
    private func tierModelSummary(for tier: AITier) -> String {
        let text = AppController.shortModelName(for: tier.byokModelIdentifierText)
        let image = AppController.shortModelName(for: tier.byokModelIdentifierImage)
        return text == image ? "模型：\(text)" : "模型：\(text) · \(image)"
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .bold, design: .rounded))
            .tracking(0.06)
            .foregroundStyle(Color.acTextPrimary.opacity(0.45))
            .textCase(.uppercase)
    }
}

private struct LocalModelCardDescriptor: Identifiable {
    let title: String
    let subtitle: String
    let detail: String
    let modelIdentifier: String
    let tier: AITier?
    let isRecommended: Bool

    var id: String { modelIdentifier }
}
