//
//  ControlsTab.swift
//  AC
//
//  Display mode, intervention toggles, sound toggles, read-only shortcuts list.
//

import SwiftUI

struct ControlsTab: View {
    @EnvironmentObject private var controller: AppController

    @State private var escalationOverlayOn = true
    @State private var nudgeChimeOn = true
    @State private var celebrationSoundOn = true

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Display mode (orb / menu bar / both) now lives in the Look tab,
            // alongside the character picker.
            sectionLabel("AC 怎么提醒")
            ToggleRow(label: "全屏提醒", hint: "约 3 分钟不理提醒，就弹出全屏提醒", isOn: $escalationOverlayOn)
            ToggleRow(
                label: "通话时安静",
                hint: "Zoom、FaceTime、Meet、Teams",
                isOn: Binding(
                    get: { controller.state.autoQuietOnCalls },
                    set: { controller.updateAutoQuietOnCalls($0) }
                )
            )

            Divider().opacity(0.3)

            sectionLabel("声音")
            ToggleRow(label: "提醒声", hint: "轻轻响一下", isOn: $nudgeChimeOn)
            ToggleRow(label: "庆祝声", hint: "连续天数达标、专注完成时", isOn: $celebrationSoundOn)
        }
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .bold, design: .rounded))
            .tracking(0.06)
            .foregroundStyle(Color.acTextPrimary.opacity(0.45))
            .textCase(.uppercase)
    }
}

// MARK: - Toggle row

struct ToggleRow: View {
    let label: String
    let hint: String
    @Binding var isOn: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.ac(12, weight: .medium))
                    .foregroundStyle(Color.acTextPrimary)
                Text(hint)
                    .font(.acCaption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("", isOn: $isOn)
                .toggleStyle(.switch)
                .controlSize(.small)
        }
    }
}
