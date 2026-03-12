import SwiftUI

struct SettingsView: View {
    @ObservedObject var engine: PomodoroEngine

    @AppStorage(PomodoroEngine.targetFocusTimeKey)
    private var targetFocusTime: Double = PomodoroEngine.defaultTargetFocusTime

    @AppStorage(PomodoroEngine.pauseToleranceKey)
    private var pauseTolerance: Double = PomodoroEngine.defaultPauseTolerance

    @AppStorage(PomodoroEngine.resetThresholdKey)
    private var resetThreshold: Double = PomodoroEngine.defaultResetThreshold

    @AppStorage(PomodoroEngine.minimumRecordDurationKey)
    private var minimumRecordDuration: Double = PomodoroEngine.defaultMinimumRecordDuration

    @State private var launchAtLoginEnabled = LaunchAtLoginManager.isEnabled
    @State private var showLaunchAtLoginError = false
    @State private var launchAtLoginErrorMessage = ""

    var body: some View {
        Form {
            Section("专注与休息阈值") {
                MenuDurationPickerRow(
                    title: "专注提醒时长",
                    hint: "达到该时长后触发提醒弹窗",
                    minutes: targetMinutesBinding,
                    presets: [15, 25, 45, 60, 90, 120],
                    validRange: 5...240
                )

                MenuDurationPickerRow(
                    title: "短暂停顿阈值",
                    hint: "超过该闲置时长后进入“暂停”状态",
                    minutes: pauseMinutesBinding,
                    presets: [1, 2, 3, 5, 8, 10, 15],
                    validRange: 1...120
                )

                MenuDurationPickerRow(
                    title: "休息重置阈值",
                    hint: "超过该闲置时长后重置为“已休息”",
                    minutes: resetMinutesBinding,
                    presets: [5, 10, 15, 20, 30, 45, 60],
                    validRange: 2...240
                )
            }

            Section("记录策略") {
                MenuDurationPickerRow(
                    title: "最短记录时长",
                    hint: "低于该时长的专注不会写入历史",
                    minutes: minimumRecordMinutesBinding,
                    presets: [1, 3, 5, 10, 15, 20, 30],
                    validRange: 1...120
                )
            }

            Section("当前生效值") {
                Text("提醒: \(Int(engine.targetFocusTime / 60)) 分钟")
                Text("暂停: \(Int(engine.pauseTolerance / 60)) 分钟")
                Text("重置: \(Int(engine.resetThreshold / 60)) 分钟")
                Text("记录: \(Int(engine.minimumRecordDuration / 60)) 分钟")
            }

            Section("系统行为") {
                Toggle("开机自启动", isOn: $launchAtLoginEnabled)
                    .onChange(of: launchAtLoginEnabled) { newValue in
                        updateLaunchAtLogin(to: newValue)
                    }
                Text("进入系统睡眠时会自动停止当前专注；唤醒后继续监听。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding(14)
        .frame(width: 460)
        .onAppear {
            launchAtLoginEnabled = LaunchAtLoginManager.isEnabled
            applySettings()
        }
        .onChange(of: targetFocusTime) { _ in applySettings() }
        .onChange(of: pauseTolerance) { _ in applySettings() }
        .onChange(of: resetThreshold) { _ in applySettings() }
        .onChange(of: minimumRecordDuration) { _ in applySettings() }
        .alert("无法更新开机自启动", isPresented: $showLaunchAtLoginError) {
            Button("好") {}
        } message: {
            Text(launchAtLoginErrorMessage)
        }
    }

    private var targetMinutesBinding: Binding<Int> {
        Binding(
            get: { max(5, Int(targetFocusTime / 60)) },
            set: { newValue in
                targetFocusTime = Double(max(5, newValue) * 60)
            }
        )
    }

    private var pauseMinutesBinding: Binding<Int> {
        Binding(
            get: { max(1, Int(pauseTolerance / 60)) },
            set: { newValue in
                pauseTolerance = Double(max(1, newValue) * 60)
                if resetThreshold <= pauseTolerance {
                    resetThreshold = pauseTolerance + 60
                }
            }
        )
    }

    private var resetMinutesBinding: Binding<Int> {
        Binding(
            get: { max(2, Int(resetThreshold / 60)) },
            set: { newValue in
                resetThreshold = Double(max(2, newValue) * 60)
                if resetThreshold <= pauseTolerance {
                    pauseTolerance = max(60, resetThreshold - 60)
                }
            }
        )
    }

    private var minimumRecordMinutesBinding: Binding<Int> {
        Binding(
            get: { max(1, Int(minimumRecordDuration / 60)) },
            set: { newValue in
                minimumRecordDuration = Double(max(1, newValue) * 60)
            }
        )
    }

    private func applySettings() {
        engine.updateThresholds(
            targetFocusTime: targetFocusTime,
            pauseTolerance: pauseTolerance,
            resetThreshold: resetThreshold,
            minimumRecordDuration: minimumRecordDuration
        )
    }

    private func updateLaunchAtLogin(to newValue: Bool) {
        do {
            try LaunchAtLoginManager.setEnabled(newValue)
            launchAtLoginEnabled = LaunchAtLoginManager.isEnabled
        } catch {
            launchAtLoginEnabled = LaunchAtLoginManager.isEnabled
            launchAtLoginErrorMessage = error.localizedDescription
            showLaunchAtLoginError = true
        }
    }
}

private struct MenuDurationPickerRow: View {
    let title: String
    let hint: String
    @Binding var minutes: Int
    let presets: [Int]
    let validRange: ClosedRange<Int>

    @State private var isEditingCustom = false
    @State private var customInput = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                    Text(hint)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 12)

                Menu {
                    ForEach(presets, id: \.self) { option in
                        Button {
                            minutes = option
                            isEditingCustom = false
                        } label: {
                            if option == minutes {
                                Label("\(option) 分钟", systemImage: "checkmark")
                            } else {
                                Text("\(option) 分钟")
                            }
                        }
                    }

                    Divider()

                    Button("自定义...") {
                        customInput = "\(minutes)"
                        isEditingCustom = true
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(displayText)
                            .monospacedDigit()
                        Image(systemName: "chevron.down")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.secondary.opacity(0.12))
                    )
                }
                .menuStyle(.borderlessButton)
            }

            if isEditingCustom {
                HStack(spacing: 8) {
                    TextField("分钟", text: $customInput)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 90)
                        .onSubmit { applyCustom() }

                    Button("应用") {
                        applyCustom()
                    }

                    Button("取消") {
                        isEditingCustom = false
                    }
                }
            }
        }
        .padding(.vertical, 2)
    }

    private var displayText: String {
        if presets.contains(minutes) {
            return "\(minutes) 分钟"
        }
        return "\(minutes) 分钟 (自定义)"
    }

    private func applyCustom() {
        let trimmed = customInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let raw = Int(trimmed), raw > 0 else { return }

        minutes = min(max(raw, validRange.lowerBound), validRange.upperBound)
        isEditingCustom = false
    }
}
