//
//  AITier.swift
//  ACShared
//
//  Moved from AC/Models/ACModels.swift so both AC and ACInspector can reference it.
//

import Foundation

/// User-facing intelligence tier. Stored in ACState and mapped to concrete model
/// identifiers in AppController.updateAITier(_:). Economy/Default/Smartest are shown
/// in onboarding and Settings → AI; the underlying model IDs are an implementation detail.
nonisolated enum AITier: String, Codable, CaseIterable, Sendable {
    case economy
    case balanced  // displayed as "Default"
    case smartest

    var displayName: String {
        switch self {
        case .economy: return "省钱"
        case .balanced: return "默认"
        case .smartest: return "最聪明"
        }
    }

    var description: String {
        switch self {
        case .economy:
            return "轻便省资源，但没有高档位准。"
        case .balanced:
            return
                "均衡，推荐大多数人用，可以全天开着。"
        case .smartest:
            return
                "判断最准，误提醒更少。"
        }
    }

    var offlineDescription: String {
        switch self {
        case .economy:
            return "Qwen 3.5 4B，约 2–3 GB 内存。8 GB 的 Mac 也能用，准确度低一些。"
        case .balanced:
            return "Qwen 3.5 9B，约 6–8 GB 内存。更准，推荐。"
        case .smartest:
            return "Qwen 3.6 27B，约 15–18 GB 内存。本机里最准。"
        }
    }

    var onlineDescription: String {
        switch self {
        case .economy:
            return "DeepSeek V4 Flash（文字），Qwen 3.5 9B（图片）。约 $0.80–$1.50/月。"
        case .balanced:
            return "DeepSeek V4 Flash（文字），Qwen 3.6 35B（图片）。约 $1.50–$3.00/月。"
        case .smartest:
            return "Kimi K2.6（文字 + 图片）。约 $3.00–$5.00/月。"
        }
    }

    // MARK: BYOK (OpenRouter) model identifiers per tier

    var byokModelIdentifier: String {
        switch self {
        case .economy: return "qwen/qwen3.5-9b"
        case .balanced: return "qwen/qwen3.6-35b-a3b"
        case .smartest: return "moonshotai/kimi-k2.6"
        }
    }

    /// Text-only optimized model for OpenRouter
    var byokModelIdentifierText: String {
        switch self {
        case .economy: return "deepseek/deepseek-v4-flash"
        case .balanced: return "deepseek/deepseek-v4-flash"
        case .smartest: return "moonshotai/kimi-k2.6"
        }
    }

    /// Image/vision optimized model for OpenRouter
    var byokModelIdentifierImage: String {
        switch self {
        case .economy: return "qwen/qwen3.5-9b"
        case .balanced: return "qwen/qwen3.6-35b-a3b"
        case .smartest: return "moonshotai/kimi-k2.6"
        }
    }

    var byokCostEstimate: String {
        switch self {
        case .economy: return "约 $0.80–1.50/月"
        case .balanced: return "约 $1.50–3.00/月"
        case .smartest: return "约 $3.00–5.00/月"
        }
    }

    // MARK: Local (offline) model identifiers per tier

    var localModelOverride: String {
        switch self {
        case .economy: return "unsloth/Qwen3.5-4B-GGUF:UD-Q4_K_XL"
        case .balanced: return "unsloth/Qwen3.5-9B-GGUF:UD-Q4_K_XL"
        case .smartest: return "unsloth/Qwen3.6-27B-GGUF:UD-Q4_K_XL"
        }
    }

    /// Text-only optimized model for local (same as default for now, but can be customized)
    var localModelIdentifierText: String {
        switch self {
        case .economy: return "unsloth/Qwen3.5-4B-GGUF:UD-Q4_K_XL"
        case .balanced: return "unsloth/Qwen3.5-9B-GGUF:UD-Q4_K_XL"
        case .smartest: return "unsloth/Qwen3.6-27B-GGUF:UD-Q4_K_XL"
        }
    }

    /// Image/vision optimized model for local (same as default for now, but can be customized)
    var localModelIdentifierImage: String {
        switch self {
        case .economy: return "unsloth/Qwen3.5-4B-GGUF:UD-Q4_K_XL"
        case .balanced: return "unsloth/Qwen3.5-9B-GGUF:UD-Q4_K_XL"
        case .smartest: return "unsloth/Qwen3.6-27B-GGUF:UD-Q4_K_XL"
        }
    }

    var localModelDisplayName: String {
        switch self {
        case .economy: return "Qwen 3.5 4B"
        case .balanced: return "Qwen 3.5 9B"
        case .smartest: return "Qwen 3.6 27B"
        }
    }

    var localRAMEstimate: String {
        switch self {
        case .economy: return "约 2-3 GB 内存"
        case .balanced: return "约 6-8 GB 内存"
        case .smartest: return "约 15-18 GB 内存"
        }
    }

    // MARK: - Hardware-aware recommendations

    /// Total physical memory in GB, rounded down.
    static var totalPhysicalMemoryGB: Int {
        Int(ProcessInfo.processInfo.physicalMemory / 1_073_741_824)
    }

    /// Recommends a local tier based on total physical memory.
    /// ≤16 GB → Economy (4B), ≤64 GB → Default (9B), >64 GB → Smartest (27B).
    ///
    /// The 9B "Default" is intentionally the recommendation for typical Apple-Silicon
    /// Macs (incl. base M-series at 32 GB): a head-to-head local eval showed 4B
    /// materially regresses focus judgment vs 9B — including over-nudging legitimate
    /// work — so latency on these machines is solved by warming the runtime (see the
    /// prewarm + pinned cache-slot work in `LocalModelRuntime`), not by defaulting to 4B.
    static func recommendedLocalTier() -> AITier {
        let gb = totalPhysicalMemoryGB
        if gb <= 16 { return .economy }
        if gb <= 64 { return .balanced }
        return .smartest
    }

    /// Whether BYOK is strongly recommended over local for this hardware
    /// (8–16 GB machines benefit more from cloud models).
    static var byokRecommendedOverLocal: Bool {
        totalPhysicalMemoryGB <= 16
    }

    /// A short quality note for the Economy tier, used in tooltips.
    static var economyTierQualityNote: String {
        "能用，但没那么聪明。建议用“默认”或更高。"
    }
}
