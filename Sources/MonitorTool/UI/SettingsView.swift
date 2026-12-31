import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var settings: SettingsStore

    private var launchAtLoginBinding: Binding<Bool> {
        Binding(
            get: { settings.launchAtLogin },
            set: { settings.setLaunchAtLogin($0) }
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section("通用") {
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle("开机自动启动", isOn: launchAtLoginBinding)

                        if let hint = settings.launchAtLoginHint {
                            HStack(spacing: 8) {
                                Text(hint)
                                    .font(.system(size: 11))
                                    .foregroundColor(
                                        settings.launchAtLoginError != nil
                                            ? .red
                                            : (settings.launchAtLoginRequiresApproval ? .orange : .secondary)
                                    )
                                    .fixedSize(horizontal: false, vertical: true)

                                if settings.launchAtLoginRequiresApproval {
                                    Spacer()
                                    Button("打开登录项") {
                                        settings.openLoginItemsSettings()
                                    }
                                    .controlSize(.small)
                                }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Toggle("在 Dock 中显示", isOn: $settings.showInDock)
                            .disabled(!settings.canDisableDock)

                        if !settings.canDisableDock {
                            Text("已隐藏菜单栏图标，需至少保留 Dock 或菜单栏之一显示")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                    }
                }

                Section("菜单栏") {
                    VStack(alignment: .leading, spacing: 4) {
                        Toggle("在菜单栏中显示", isOn: $settings.showInMenuBar)
                            .disabled(!settings.canDisableMenuBar)

                        if !settings.canDisableMenuBar {
                            Text("已隐藏 Dock 图标，需至少保留 Dock 或菜单栏之一显示")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                    }

                    if settings.showInMenuBar {
                        Toggle("在菜单栏显示 CPU 使用率", isOn: $settings.showCPUInMenuBar)
                        Toggle("在菜单栏显示内存占用", isOn: $settings.showMemoryInMenuBar)
                        Toggle("在菜单栏显示实时温度", isOn: $settings.showTemperatureInMenuBar)
                    }
                }

                Section("采样") {
                    Picker("刷新频率", selection: $settings.refreshRate) {
                        ForEach(RefreshRate.allCases) { rate in
                            Text(rate.localizedDescription).tag(rate)
                        }
                    }
                    .pickerStyle(.segmented)

                    Text("窗口关闭后: \(Int(settings.refreshRate.windowClosedInterval)) 秒 · 窗口打开后: \(String(format: "%.1f", settings.refreshRate.windowOpenInterval)) 秒")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
            }
            .formStyle(.grouped)

            Divider()

            HStack {
                Text("快捷键：⌘, 打开设置 · ⌘W 关闭窗口 · ⌘Q 退出")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.ultraThinMaterial)
        }
        .onAppear {
            settings.refreshLaunchAtLoginStatus()
        }
    }
}
