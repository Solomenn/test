//
//  OpenRouterKeyField.swift
//  AC
//

import AppKit
import SwiftUI

/// Shared API key field used by the onboarding wizard and Settings → AI.
/// Accepts a DeepSeek key (sk-…) or an OpenRouter key (sk-or-…); the prefix decides
/// which provider AC calls. Provides inline guidance for users without a DeepSeek key.
struct OpenRouterKeyField: View {
    @EnvironmentObject private var controller: AppController
    @Environment(\.acAccent) private var accent

    /// `compact` trims the header label size for use inside existing SettingsSections.
    var compact: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Header row
            HStack(spacing: 6) {
                if !compact {
                    Image(systemName: "key.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(accent)
                }
                Text(controller.hasOnlineAPIKeyConfigured ? "\(controller.activeOnlineProvider.displayName) 的 API key" : "DeepSeek 或 OpenRouter 的 API key")
                    .font(.ac(compact ? 11 : 12, weight: .semibold))
                    .foregroundStyle(compact ? .secondary : Color.acTextPrimary)
                Spacer(minLength: 0)
                Button {
                    NSWorkspace.shared.open(URL(string: "https://platform.deepseek.com/api_keys")!)
                } label: {
                    HStack(spacing: 3) {
                        Text("创建 key")
                        Image(systemName: "arrow.up.right.square")
                    }
                    .font(.ac(10, weight: .medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(accent)
            }

            // Key field
            SecureField(
                "粘贴 DeepSeek（sk-…）或 OpenRouter（sk-or-…）的 key",
                text: Binding(
                    get: { controller.onlineAPIKeyDraft },
                    set: { controller.updateOnlineAPIKey($0) }
                )
            )
            .textFieldStyle(.roundedBorder)
            .font(.system(size: 11, design: .monospaced))

            // Status / guidance
            if controller.hasOnlineAPIKeyConfigured {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(.green)
                        Text(controller.usesDeepSeek
                            ? "key 已存进 macOS 钥匙串 · 模型：\(controller.activeModelShortName)"
                            : "key 已存进 macOS 钥匙串 · 模型：\(AppController.shortModelName(for: controller.state.monitoringConfiguration.onlineModelIdentifierText ?? controller.state.monitoringConfiguration.onlineModelIdentifier)) · \(AppController.shortModelName(for: controller.state.monitoringConfiguration.onlineModelIdentifierImage ?? controller.state.monitoringConfiguration.onlineModelIdentifier))"
                        )
                        .font(.ac(10))
                        .foregroundStyle(.secondary)
                    }
                    if let balance = controller.deepSeekBalance {
                        HStack(spacing: 5) {
                            Image(systemName: "creditcard.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                            Text("余额：\(balance.displayText)")
                                .font(.ac(10))
                                .foregroundStyle(balance.isAvailable ? .secondary : Color.orange)
                        }
                    } else if let info = controller.openRouterKeyInfo {
                        HStack(spacing: 5) {
                            Image(systemName: "creditcard.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                            Text(
                                "已用 \(String(format: "%.2f", info.data.usage)) / 剩余 \(info.data.limitRemaining.map { String(format: "%.2f", $0) } ?? "不限") 美元"
                            )
                            .font(.ac(10))
                            .foregroundStyle(.secondary)
                        }
                    } else if let error = controller.openRouterKeyInfoError {
                        HStack(spacing: 5) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(.orange)
                            Text("查不到余额：\(error)")
                                .font(.ac(10))
                                .foregroundStyle(.orange.opacity(0.85))
                        }
                    }
                }
            } else {
                // Inline quick-start guide shown until a key is entered
                VStack(alignment: .leading, spacing: 4) {
                    Text("还没有 key？两分钟就好：")
                        .font(.ac(10, weight: .semibold))
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 3) {
                        guidanceStep("1", "打开 platform.deepseek.com，注册并充值")
                        guidanceStep("2", "打开 API keys，新建一个 key")
                        guidanceStep("3", "粘贴到上面")
                    }
                    Button("platform.deepseek.com/api_keys →") {
                        NSWorkspace.shared.open(URL(string: "https://platform.deepseek.com/api_keys")!)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(accent)
                    .font(.ac(10, weight: .medium))
                    .padding(.top, 2)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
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
        .onAppear { controller.refreshOpenRouterKeyInfo() }
        .onChange(of: controller.onlineAPIKeyDraft) { _, _ in
            controller.refreshOpenRouterKeyInfo()
        }
    }

    private func guidanceStep(_ number: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Text(number)
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundStyle(accent)
                .frame(width: 14, height: 14)
                .background(Circle().fill(accent.opacity(0.12)))
            Text(text)
                .font(.ac(10))
                .foregroundStyle(Color.acTextPrimary.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
