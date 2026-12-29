//
//  CalendarIntelligenceSection.swift
//  AC
//
//  Opt-in calendar integration toggle + permission prompt + calendar picker.
//  Extracted from the old ContentView for reuse across settings tabs.
//

import SwiftUI

struct CalendarIntelligenceSection: View {
    @EnvironmentObject private var controller: AppController
    @Environment(\.acAccent) private var accent
    @State private var hoveringInfo = false
    @State private var calendarListExpanded = false

    private var isOn: Bool { controller.state.calendarIntelligenceEnabled }
    private var calendarGranted: Bool { controller.state.permissions.calendar == .granted }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(
                isOn: Binding(
                    get: { isOn },
                    set: { controller.setCalendarIntelligence(enabled: $0) }
                )
            ) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text("读取我的日历")
                            .font(.ac(13, weight: .medium))
                            .foregroundStyle(Color.acTextPrimary)
                        Image(systemName: "info.circle")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .help(
                                """
                                让 AC 读取当前的日历事件，判断你想专注做什么，少打扰你。\
                                支持 Apple 日历里的全部日历（iCloud、Google、Exchange 等）。\
                                事件在本机读取；用在线 AI 时，当前事件的名字会随请求发送。
                                """
                            )
                            .onHover { hoveringInfo = $0 }
                            .opacity(hoveringInfo ? 1.0 : 0.75)
                    }
                    Text("只读，不会离开你的 Mac。")
                        .font(.ac(11))
                        .foregroundStyle(.secondary)
                }
            }
            .toggleStyle(.switch)
            .tint(accent)

            if isOn {
                if calendarGranted {
                    calendarPicker
                } else {
                    permissionPrompt
                }
            }
        }
        .onAppear {
            if isOn && calendarGranted {
                controller.refreshAvailableCalendars()
            }
        }
    }

    private var permissionPrompt: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(
                "需要日历权限。如果之前拒绝过，请到“系统设置 → 隐私与安全性 → 日历”里重新打开。"
            )
            .font(.ac(11))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Button("请求权限") {
                    controller.setCalendarIntelligence(enabled: false)
                    controller.setCalendarIntelligence(enabled: true)
                }
                .buttonStyle(ACSecondaryButton())

                Button("打开系统设置") {
                    if let url = URL(
                        string:
                            "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars"
                    ) {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(ACSecondaryButton())
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                .fill(Color.acSurface.opacity(0.65))
                .overlay(
                    RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                        .stroke(Color.acHairline.opacity(0.65), lineWidth: 0.5)
                )
        )
    }

    @ViewBuilder
    private var calendarPicker: some View {
        if controller.availableCalendars.isEmpty {
            HStack(spacing: 8) {
                Text("Apple 日历里没有找到日历。")
                    .font(.ac(11))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("刷新") { controller.refreshAvailableCalendars() }
                    .buttonStyle(ACSecondaryButton())
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                    .fill(Color.acSurface.opacity(0.65))
                    .overlay(
                        RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                            .stroke(Color.acHairline.opacity(0.65), lineWidth: 0.5)
                    )
            )
        } else {
            let enabledCount = controller.availableCalendars.filter {
                controller.isCalendarEnabled($0.id)
            }.count
            VStack(alignment: .leading, spacing: 0) {
                Button {
                    withAnimation(.acSnap) { calendarListExpanded.toggle() }
                } label: {
                    HStack(spacing: 8) {
                        Text("日历")
                            .font(.ac(11, weight: .semibold))
                            .foregroundStyle(Color.acTextPrimary.opacity(0.55))
                        Spacer()
                        Text("已启用 \(enabledCount) / \(controller.availableCalendars.count)")
                            .font(.ac(10))
                            .foregroundStyle(.secondary)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(Color.secondary.opacity(0.4))
                            .rotationEffect(.degrees(calendarListExpanded ? 90 : 0))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if calendarListExpanded {
                    Divider().opacity(0.25)
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(
                                Array(controller.availableCalendars.enumerated()), id: \.element.id
                            ) { index, cal in
                                Toggle(
                                    isOn: Binding(
                                        get: { controller.isCalendarEnabled(cal.id) },
                                        set: { _ in controller.toggleCalendarEnabled(cal.id) }
                                    )
                                ) {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(cal.title)
                                            .font(.ac(11, weight: .medium))
                                            .foregroundStyle(Color.acTextPrimary)
                                            .lineLimit(1)
                                        Text(cal.sourceTitle)
                                            .font(.ac(10))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }
                                .toggleStyle(.switch)
                                .controlSize(.small)
                                .tint(accent)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)

                                if index < controller.availableCalendars.count - 1 {
                                    Divider().opacity(0.2).padding(.leading, 10)
                                }
                            }
                        }
                    }
                    .frame(maxHeight: 160)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .background(
                RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                    .fill(Color.acSurface.opacity(0.65))
                    .overlay(
                        RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous)
                            .stroke(Color.acHairline.opacity(0.65), lineWidth: 0.5)
                    )
            )
            .clipShape(RoundedRectangle(cornerRadius: ACRadius.sm, style: .continuous))
        }
    }
}
