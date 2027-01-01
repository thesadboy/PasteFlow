import AppKit
import SwiftUI

extension SettingsView {
    // MARK: - 通用 (1:1 Paste Layout)
    var generalContent: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Card 1: App Toggles
            PasteSettingsCard {
                PasteToggleRow(title: "登录时打开", isOn: $settings.openAtLogin)
                PasteCardDivider()
                PasteToggleRow(title: "后台运行", isOn: $settings.runInBackground)
                PasteCardDivider()
                PasteToggleRow(title: "音效", isOn: $settings.soundEffects)
            }

            // Section 2: 粘贴项目 (Title outside card, above 保留历史)
            VStack(alignment: .leading, spacing: 8) {
                Text("粘贴项目")
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.leading, 4)

                PasteSettingsCard {
                    VStack(alignment: .leading, spacing: 12) {
                        PasteRadioOptionRow(
                            title: "到当前活动应用",
                            subtitle: "将选定的项目直接粘贴到您当前正在使用的应用程序中。",
                            isSelected: settings.directPaste
                        ) {
                            settings.directPaste = true
                        }

                        PasteRadioOptionRow(
                            title: "到剪贴板",
                            subtitle: "将选定的项目复制到系统剪贴板，以便稍后手动粘贴。",
                            isSelected: !settings.directPaste
                        ) {
                            settings.directPaste = false
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 13)

                    if settings.directPaste && !local.isAccessibilityTrusted {
                        PasteCardDivider()
                        HStack {
                            Label("直接粘贴需要启用无障碍访问权限", systemImage: "exclamationmark.triangle.fill")
                                .foregroundColor(.orange)
                                .font(.caption)
                            Spacer()
                            Button("启用无障碍访问") {
                                ClipboardMonitor.requestAccessibilityPrompt()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                                    local.isAccessibilityTrusted = ClipboardMonitor.isAccessibilityTrusted()
                                }
                            }
                            .controlSize(.small)
                            Button("刷新") {
                                local.isAccessibilityTrusted = ClipboardMonitor.isAccessibilityTrusted()
                            }
                            .controlSize(.small)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                    }

                    PasteCardDivider()

                    HStack {
                        Toggle("始终以纯文本粘贴", isOn: $settings.alwaysPlainText)
                            .toggleStyle(.checkbox)
                            .font(.system(size: 13))
                        Spacer()
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                }
            }

            // Section 3: 保留历史 (1:1 Continuous Slider + Live Drag Label + Unlimited Warning)
            VStack(alignment: .leading, spacing: 8) {
                Text("保留历史")
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.leading, 4)

                PasteSettingsCard {
                    let settingsRef = settings
                    let localRef = local
                    VStack(alignment: .leading, spacing: 6) {
                        Slider(
                            value: retentionSliderBinding,
                            in: 0...1,
                            onEditingChanged: { editing in
                                DispatchQueue.main.async {
                                    withAnimation(.easeInOut(duration: 0.14)) {
                                        localRef.isDraggingRetention = editing
                                    }
                                    if !editing {
                                        localRef.retentionSliderValue = settingsRef.retention.sliderPosition
                                    }
                                }
                            }
                        )

                        // 5 major tick marks ALWAYS visible at 0%, 25%, 50%, 75%, 100%
                        HStack {
                            ForEach(0..<5, id: \.self) { i in
                                Rectangle()
                                    .fill(Color.secondary.opacity(0.45))
                                    .frame(width: 1, height: 4)
                                if i < 4 { Spacer() }
                            }
                        }
                        .padding(.horizontal, 7)

                        // Fixed-height label slot so dragging NEVER causes vertical height jitter
                        ZStack {
                            HStack {
                                ForEach(Array(HistoryRetention.majorTickLabels.enumerated()), id: \.offset) { idx, label in
                                    Text(label)
                                        .font(.system(size: 12))
                                        .foregroundColor(.secondary)
                                    if idx < HistoryRetention.majorTickLabels.count - 1 {
                                        Spacer()
                                    }
                                }
                            }
                            .opacity(local.isDraggingRetention ? 0 : 1)

                            Text(settings.retention.displayName)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.primary)
                                .opacity(local.isDraggingRetention ? 1 : 0)
                        }
                        .frame(height: 18)

                        if local.isDraggingRetention && settings.retention == .forever {
                            HStack(spacing: 4) {
                                Image(systemName: "exclamationmark.triangle")
                                    .font(.system(size: 11))
                                Text("无限历史可能会增加您的磁盘空间使用量")
                                    .font(.system(size: 11))
                            }
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 2)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 14)
                    .padding(.bottom, 10)

                    PasteCardDivider()

                    HStack {
                        Spacer()
                        Button("删除历史…") {
                            local.showEraseConfirm = true
                        }
                        .controlSize(.regular)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                }
            }
        }
    }

    // MARK: - 隐私 (1:1 Paste Layout)
    var privacyContent: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Card 1: Screen Sharing & Link Preview
            PasteSettingsCard {
                PasteToggleRow(
                    title: "在屏幕共享期间显示",
                    subtitle: "允许在共享屏幕时向其他人显示 PasteFlow。",
                    isOn: $settings.showInScreenSharing
                )
                PasteCardDivider()
                PasteToggleRow(
                    title: "生成链接预览",
                    subtitle: "可能会影响一次性和分析敏感链接。",
                    isOn: $settings.generateLinkPreviews
                )
            }

            // Card 2: Confidential & Transient
            PasteSettingsCard {
                PasteToggleRow(
                    title: "忽略机密内容",
                    subtitle: "在检测到时不保存密码和敏感数据。",
                    isOn: $settings.ignoreConfidential
                )
                PasteCardDivider()
                PasteToggleRow(
                    title: "忽略瞬时内容",
                    subtitle: "不要保存其他应用程序生成的临时数据。",
                    isOn: $settings.ignoreTransient
                )
            }

            // Section 3: 忽略应用程序 (Title & subtitle outside above card, + / - footer inside card)
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("忽略应用程序")
                        .font(.system(size: 13, weight: .semibold))
                    Text("不要保存从以下应用程序复制的内容。")
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)
                }
                .padding(.leading, 4)

                PasteSettingsCard {
                    if settings.ignoredBundleIDs.isEmpty {
                        Text("没有项目")
                            .font(.system(size: 12.5))
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, 22)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(settings.ignoredBundleIDs.enumerated()), id: \.element) { idx, bundleID in
                                let isRowSelected = (local.selectedIgnoredBundleID == bundleID)
                                Button {
                                    local.selectedIgnoredBundleID = bundleID
                                } label: {
                                    HStack(spacing: 10) {
                                        if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
                                            Image(nsImage: NSWorkspace.shared.icon(forFile: appURL.path))
                                                .resizable()
                                                .frame(width: 28, height: 28)
                                            Text(localizedAppName(for: appURL))
                                                .font(.system(size: 13))
                                                .foregroundColor(isRowSelected ? .white : .primary)
                                        } else {
                                            Image(systemName: "app.dashed")
                                                .font(.system(size: 18))
                                                .frame(width: 28, height: 28)
                                                .foregroundColor(isRowSelected ? .white : .secondary)
                                            Text(bundleID)
                                                .font(.system(size: 13))
                                                .foregroundColor(isRowSelected ? .white : .primary)
                                        }
                                        Spacer()
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(isRowSelected ? Color.accentColor : Color.clear)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                if idx < settings.ignoredBundleIDs.count - 1 {
                                    Divider().opacity(0.4)
                                }
                            }
                        }
                    }

                    Divider().opacity(0.45)

                    // Bottom + | - toolbar (1:1 macOS list footer)
                    HStack(spacing: 0) {
                        Button {
                            chooseIgnoredApp()
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 12, weight: .medium))
                                .frame(width: 28, height: 24)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("添加应用程序")

                        Divider()
                            .frame(height: 14)
                            .opacity(0.45)

                        Button {
                            if let selected = local.selectedIgnoredBundleID {
                                settings.ignoredBundleIDs.removeAll { $0 == selected }
                                local.selectedIgnoredBundleID = nil
                            }
                        } label: {
                            Image(systemName: "minus")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(local.selectedIgnoredBundleID == nil ? .secondary.opacity(0.45) : .primary)
                                .frame(width: 28, height: 24)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(local.selectedIgnoredBundleID == nil)
                        .help("移除所选应用程序")

                        Spacer()
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                }
            }
        }
    }

    func localizedAppName(for appURL: URL) -> String {
        let name = FileManager.default.displayName(atPath: appURL.path)
        return name.hasSuffix(".app") ? name : "\(name).app"
    }

    // MARK: - 键盘快捷键 (1:1 Paste Layout)
    var shortcutsContent: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Group 1: Global Activations
            PasteSettingsCard {
                PasteShortcutRow(title: "启动 PasteFlow", binding: $settings.activatePasteShortcut)
                PasteCardDivider()
                PasteShortcutRow(title: "启动 Paste Stack", binding: $settings.activatePasteStackShortcut)
            }

            // Group 2: Pinboard Navigation
            PasteSettingsCard {
                PasteShortcutRow(title: "显示下一个 Pinboard", binding: $settings.nextPinboardShortcut)
                PasteCardDivider()
                PasteShortcutRow(title: "显示上一个 Pinboard", binding: $settings.previousPinboardShortcut)
            }

            // Group 3: Quick Paste & Plain Text Mode
            PasteSettingsCard {
                HStack {
                    Text("快速粘贴")
                        .font(.system(size: 13))
                    Spacer()
                    HStack(spacing: 6) {
                        Picker("", selection: $settings.quickPasteModifier) {
                            ForEach(QuickPasteModifier.allCases) { mod in
                                Text(mod.displayName).tag(mod)
                            }
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                        .fixedSize()

                        if settings.quickPasteModifier != .none {
                            Text("+ 1…9")
                                .font(.system(size: 13))
                                .foregroundColor(.primary)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)

                PasteCardDivider()

                HStack {
                    Text("纯文本模式")
                        .font(.system(size: 13))
                    Spacer()
                    Picker("", selection: $settings.plainTextModifier) {
                        ForEach(PlainTextModifier.allCases) { mod in
                            Text(mod.displayName).tag(mod)
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .fixedSize()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            }

            HStack {
                Spacer()
                Button("将快捷方式重置为默认…") {
                    local.showResetShortcutsConfirm = true
                }
                .controlSize(.regular)
            }
            .padding(.top, 2)
        }
    }

    // MARK: - 关于
    var aboutContent: some View {
        let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.0.0"
        let buildNumber = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "9"

        return VStack(alignment: .leading, spacing: 18) {
            PasteSettingsCard {
                HStack(spacing: 16) {
                    Group {
                        if let appIcon = NSApp.applicationIconImage {
                            Image(nsImage: appIcon)
                                .resizable()
                                .frame(width: 64, height: 64)
                        } else {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(Color.accentColor)
                                .frame(width: 60, height: 60)
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("PasteFlow")
                            .font(.system(size: 16, weight: .semibold))
                        Text("版本 \(appVersion) (\(buildNumber))")
                            .font(.system(size: 12.5))
                            .foregroundColor(.secondary)
                        Text("纯本地原生 macOS 剪贴板历史管理工具")
                            .font(.system(size: 11.5))
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("软件更新")
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.leading, 4)

                PasteSettingsCard {
                    PasteToggleRow(
                        title: "自动检查更新",
                        subtitle: "有新版本发布时提醒您更新。",
                        isOn: $local.autoCheckUpdates
                    )

                    PasteCardDivider()

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            if updater.isChecking {
                                ProgressView()
                                    .controlSize(.small)
                                Text(updater.updateStatus ?? "正在检查更新…")
                                    .font(.system(size: 12.5))
                                    .foregroundColor(.secondary)
                            } else if updater.isDownloading {
                                Text(updater.updateStatus ?? "正在下载更新包…")
                                    .font(.system(size: 12.5))
                                    .foregroundColor(.secondary)
                            } else {
                                Text(updater.updateStatus ?? "当前版本：v\(appVersion)")
                                    .font(.system(size: 12.5))
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            if let _ = updater.downloadURL, !updater.isDownloading {
                                Button("下载并安装") {
                                    updater.downloadAndInstall()
                                }
                                .buttonStyle(.borderedProminent)
                            } else if let releaseURL = updater.newVersionURL, updater.downloadURL == nil {
                                Button("前往下载") {
                                    NSWorkspace.shared.open(releaseURL)
                                }
                                .buttonStyle(.borderedProminent)
                            }
                            Button("检查更新…") {
                                updater.checkForUpdates()
                            }
                            .disabled(updater.isChecking || updater.isDownloading)
                        }

                        if updater.isDownloading {
                            ProgressView(value: updater.downloadProgress)
                                .progressViewStyle(.linear)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("本地数据")
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.leading, 4)

                PasteSettingsCard {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("数据存储位置")
                                .font(.system(size: 13))
                            Text(storage.baseDirectory.path)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        Spacer()
                        Button("在 Finder 中显示") {
                            NSWorkspace.shared.activateFileViewerSelecting([storage.baseDirectory])
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                }
            }
        }
    }

    func chooseIgnoredApp() {
        let panel = NSOpenPanel()
        panel.title = "选择要忽略的应用程序"
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.applicationBundle]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        if panel.runModal() == .OK {
            for url in panel.urls {
                if let bundleID = Bundle(url: url)?.bundleIdentifier,
                   !settings.ignoredBundleIDs.contains(bundleID) {
                    settings.ignoredBundleIDs.append(bundleID)
                }
            }
        }
    }
}
