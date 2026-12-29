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
                Text(controller.hasOnlineAPIKeyConfigured ? "\(controller.activeOnlineProvider.displayName) API key" : "DeepSeek or OpenRouter API key")
                    .font(.ac(compact ? 11 : 12, weight: .semibold))
                    .foregroundStyle(compact ? .secondary : Color.acTextPrimary)
                Spacer(minLength: 0)
                Button {
                    NSWorkspace.shared.open(URL(string: "https://platform.deepseek.com/api_keys")!)
                } label: {
                    HStack(spacing: 3) {
                        Text("Get a key")
                        Image(systemName: "arrow.up.right.square")
                    }
                    .font(.ac(10, weight: .medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(accent)
            }

            // Key field
            SecureField(
                "Paste your DeepSeek (sk-…) or OpenRouter (sk-or-…) key",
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
                            ? "Key saved to macOS Keychain · Model: \(controller.activeModelShortName)"
                            : "Key saved to macOS Keychain · Models: \(AppController.shortModelName(for: controller.state.monitoringConfiguration.onlineModelIdentifierText ?? controller.state.monitoringConfiguration.onlineModelIdentifier)) · \(AppController.shortModelName(for: controller.state.monitoringConfiguration.onlineModelIdentifierImage ?? controller.state.monitoringConfiguration.onlineModelIdentifier))"
                        )
                        .font(.ac(10))
                        .foregroundStyle(.secondary)
                    }
                    if let balance = controller.deepSeekBalance {
                        HStack(spacing: 5) {
                            Image(systemName: "creditcard.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                            Text("Balance: \(balance.displayText)")
                                .font(.ac(10))
                                .foregroundStyle(balance.isAvailable ? .secondary : Color.orange)
                        }
                    } else if let info = controller.openRouterKeyInfo {
                        HStack(spacing: 5) {
                            Image(systemName: "creditcard.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                            Text(
                                "Used \(String(format: "%.2f", info.data.usage)) / remaining \(info.data.limitRemaining.map { String(format: "%.2f", $0) } ?? "unlimited") USD"
                            )
                            .font(.ac(10))
                            .foregroundStyle(.secondary)
                        }
                    } else if let error = controller.openRouterKeyInfoError {
                        HStack(spacing: 5) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(.orange)
                            Text("Usage info unavailable: \(error)")
                                .font(.ac(10))
                                .foregroundStyle(.orange.opacity(0.85))
                        }
                    }
                }
            } else {
                // Inline quick-start guide shown until a key is entered
                VStack(alignment: .leading, spacing: 4) {
                    Text("No account yet? It takes 2 minutes:")
                        .font(.ac(10, weight: .semibold))
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 3) {
                        guidanceStep("1", "Go to platform.deepseek.com, sign up and top up")
                        guidanceStep("2", "Open API keys → create a new key")
                        guidanceStep("3", "Paste the key above")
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
