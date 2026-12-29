//
//  AppControllerSupport.swift
//  AC
//

import Foundation

enum AppControllerSetupSupport {
    static func activityStatusText(
        state: ACState,
        diagnostics: RuntimeDiagnostics,
        installingRuntime: Bool,
        installingDependencies: Bool
    ) -> String {
        let requirements = LLMPolicyCatalog.permissionRequirements(for: state.monitoringConfiguration)
        let usesOnlineInference = state.monitoringConfiguration.usesOnlineInference
        let directOpenAIEnabled = OnlineProviderRoutingStore.loadDirectOpenAIEnabled()
        let hasOnlineAPIKey = OnlineProviderRouting.hasActiveAPIKeyConfigured(
            openRouterAPIKey: OnlineProviderCredentialStore.loadOpenRouterAPIKey() ?? "",
            directOpenAIAPIKey: OnlineProviderCredentialStore.loadDirectOpenAIAPIKey() ?? "",
            directOpenAIEnabled: directOpenAIEnabled
        )
        if installingDependencies {
            return "正在安装缺少的工具。"
        } else if installingRuntime {
            if diagnostics.runtimePresent {
                return "正在下载并加载本机模型。"
            }
            return "正在编译并启动本机运行环境。"
        } else if !state.permissions.satisfies(requirements) {
            if requirements.requiresScreenRecording {
                return "等你打开录屏和辅助功能权限。"
            }
            return "等你打开辅助功能权限。"
        } else if usesOnlineInference && !hasOnlineAPIKey {
            return directOpenAIEnabled
                ? "请先在设置里填 OpenAI 的 API key。"
                : "请先在设置里填 DeepSeek 或 OpenRouter 的 API key。"
        } else if usesOnlineInference && state.isPaused {
            return "已暂停。"
        } else if usesOnlineInference {
            let providerName = OnlineProviderRouting.activeProvider(
                onlineAPIKey: OnlineProviderCredentialStore.loadOpenRouterAPIKey(),
                directOpenAIEnabled: directOpenAIEnabled
            ).displayName
            return requirements.requiresScreenRecording
                ? "正在看着你，用 \(providerName)，会上传截图。"
                : "正在看着你，用 \(providerName)，不上传截图。"
        } else if !diagnostics.missingTools.isEmpty {
            return "请先安装缺少的编译工具。"
        } else if !diagnostics.runtimePresent || !diagnostics.modelCachePresent {
            return "请先安装本机运行环境，AC 才能工作。"
        } else if !diagnostics.modelArtifactsPresent {
            return "模型正在下载或加载，好了会自动开始。"
        } else if state.isPaused {
            return "已暂停。"
        } else {
            return "正在看着你。"
        }
    }
}

enum AppControllerChatSupport {
    private static let systemMessage = "我是 AC，你的专注伙伴。我看着你在做什么，走神时轻轻提醒你。随时可以跟我聊：告诉我目标、开始一段专注，或者问我为什么提醒你。"
    static let maxChatMessageLength = 1000
    static let maxChatContextCharacters = 4000
    static let maxLocalChatContextCharacters = 1800

    static func cappedChatText(_ text: String, limit: Int) -> String {
        guard text.count > limit else { return text }
        return String(text.prefix(limit))
    }

    static func cappedMessageForContext(_ message: ChatMessage, limit: Int) -> ChatMessage {
        var trimmed = message
        trimmed.text = cappedChatText(message.text, limit: limit)
        return trimmed
    }

    static func limitMessagesByCharacterBudget(_ messages: [ChatMessage], budget: Int) -> [ChatMessage] {
        guard budget > 0 else { return [] }
        var total = 0
        var kept: [ChatMessage] = []
        for message in messages.reversed() {
            let length = message.text.count
            guard total + length <= budget else { continue }
            kept.append(message)
            total += length
        }
        return kept.reversed()
    }

    static func makeChatMessages(from persistedHistory: [ChatMessage]) -> [ChatMessage] {
        [ChatMessage(role: .system, text: systemMessage)]
            + persistedHistory
                .filter { $0.role != .system }
                .map(sanitizedPersistedChatMessage)
    }

    static func persistedChatHistory(from messages: [ChatMessage]) -> [ChatMessage] {
        messages
            .filter { $0.role != .system }
            .map(sanitizedPersistedChatMessage)
    }

    nonisolated private static func sanitizedPersistedChatMessage(_ message: ChatMessage) -> ChatMessage {
        guard message.role == .assistant else { return message }
        let trimmed = message.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let lowercased = trimmed.lowercased()
        let looksLikeLeakedRuntimeOutput = lowercased.contains("prompt_tokens=") ||
            lowercased.contains("completion_tokens=") ||
            lowercased.hasPrefix("reply:") ||
            lowercased.hasPrefix("reply\":") ||
            lowercased.hasPrefix("\"reply\":")
        guard looksLikeLeakedRuntimeOutput else { return message }

        let cleaned = LLMOutputParsing.cleanChatOutput(trimmed)
        guard !cleaned.isEmpty else { return message }
        var sanitized = message
        sanitized.text = cleaned
        return sanitized
    }

    // `immediateMemoryLine` and `appendingMemoryLine` are gone. Chat messages now emit
    // optional actions; memory writes happen only through direct or staged action handling.

    static func makeChatContext(from state: ACState) -> ChatContext {
        let now = Date()
        let frontmost = SnapshotService.frontmostContext()
        let dayUsage = state.usageByDay[now.acDayKey] ?? [:]
        let perAppDurations = dayUsage
            .map { AppUsageRecord(appName: $0.key, seconds: $0.value) }
            .sorted { $0.seconds > $1.seconds }

        return ChatContext(
            frontmostAppName: frontmost?.appName ?? "Unknown App",
            frontmostWindowTitle: frontmost?.windowTitle,
            idleSeconds: SnapshotService.idleSeconds(),
            timestamp: now,
            recentSwitches: Array(state.recentSwitches.prefix(6)),
            perAppDurations: Array(perAppDurations.prefix(8))
        )
    }

    static func looksLikeNegativeChatFeedback(_ text: String) -> Bool {
        let lowered = text.cleanedSingleLine.lowercased()
        let markers = [
            "烦",
            "别提醒",
            "不要提醒",
            "别管我",
            "别吵",
            "太频繁",
            "没用",
            "判断错",
            "提醒错",
            "annoying",
            "dislike",
            "didn't like",
            "did not like",
            "stop nudging",
            "too much",
            "interrupt",
            "leave me alone",
            "not helpful",
            "wrong",
        ]
        return markers.contains { lowered.contains($0) }
    }

    static func looksLikeExplicitDistractionCorrection(_ text: String) -> Bool {
        let lowered = text.cleanedSingleLine.lowercased()
        let markers = [
            "提醒错",
            "判断错",
            "误判",
            "不是走神",
            "没走神",
            "没有走神",
            "我在做事",
            "我在工作",
            "我在学习",
            "wasn't a distraction",
            "was not a distraction",
            "wasnt a distraction",
            "not a distraction",
            "wrong nudge",
            "false positive",
            "that was work",
            "that was focused",
            "actually productive",
        ]
        return markers.contains { lowered.contains($0) }
    }

    static func looksLikeWorkJustificationCorrection(_ text: String) -> Bool {
        let lowered = text.cleanedSingleLine.lowercased()
        let markers = [
            "是项目的一部分",
            "是任务的一部分",
            "项目需要",
            "任务需要",
            "工作需要",
            "学习需要",
            "这是工作",
            "这是学习",
            "在查资料",
            "part of my project",
            "part of my task",
            "belongs to my project",
            "belongs to the project",
            "belongs to it",
            "for my project",
            "for the project",
            "needed for my project",
            "need this for my project",
            "this is work",
        ]
        return markers.contains { lowered.contains($0) }
    }

    static func looksLikeImmediateMonitoringAllowance(_ text: String) -> Bool {
        let lowered = text.cleanedSingleLine.lowercased()
        let markers = [
            "没关系",
            "别提醒",
            "不要提醒",
            "别管我",
            "先别管",
            "休息一下",
            "休息一会",
            "我在休息",
            "要做别的事",
            "做点别的",
            "已经结束了",
            "已经做完了",
            "专注结束",
            "it's fine",
            "its fine",
            "that is fine",
            "that's fine",
            "thats fine",
            "leave me alone",
            "chill",
            "stop nudging",
            "don't nudge",
            "dont nudge",
            "do not nudge",
            "pause nudges",
            "taking a break",
            "i'm taking a break",
            "im taking a break",
            "i need to do something else",
            "let me do something else",
            "session ended",
            "session expired",
            "session is over",
            "session's over",
            "that session is done",
            "finished that session",
            "i finished the session",
            "i am done with this session",
            "i'm done with this session",
            "im done with this session",
            "not active anymore",
            "back in everyday",
            "everyday mode now",
            "normal mode now",
        ]
        return markers.contains { lowered.contains($0) }
    }

    static func makeProfileContextForChatPrompt(
        activeProfile: FocusProfile,
        availableProfiles: [FocusProfile]
    ) -> String {
        let expiryLabel: String?
        if let exp = activeProfile.expiresAt {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "HH:mm"
            expiryLabel = formatter.string(from: exp)
        } else {
            expiryLabel = nil
        }
        let scheduleLabel = activeProfile.recurringSchedule?.scheduleDescription()

        let availableText = availableProfiles
            .map { profile in
                let lockMark = profile.descriptionLocked ? " (description locked by user)" : ""
                let desc = profile.description.map { " — \($0)\(lockMark)" } ?? ""
                let sched = profile.recurringSchedule.map { " [scheduled: \($0.scheduleDescription())]" } ?? ""
                return "- \(profile.name) (id: \(profile.id))\(desc)\(sched)"
            }
            .joined(separator: "\n")

        let activeDescription = activeProfile.description.map {
            activeProfile.descriptionLocked ? "\($0) (description locked by user — don't rewrite)" : $0
        }

        return ACPromptSets.chatProfileContextSection(
            activeProfileID: activeProfile.id,
            activeProfileName: activeProfile.name,
            activeProfileDescription: activeDescription,
            activeProfileIsDefault: activeProfile.isDefault,
            activeProfileExpiresAtLabel: expiryLabel,
            activeProfileScheduleLabel: scheduleLabel,
            availableProfiles: availableText
        )
    }
}
