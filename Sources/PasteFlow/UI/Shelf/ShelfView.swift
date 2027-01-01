import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ShelfView: View {
    @ObservedObject var storage: StorageService
    @ObservedObject var monitor: ClipboardMonitor
    @ObservedObject var settings: PasteSettings
    @ObservedObject var state: ShelfState

    var targetAppName: () -> String = { "当前应用" }
    let onPaste: (ClipItem, Bool) -> Void
    let onCopyOnly: (ClipItem, Bool) -> Void
    let onOpenSettings: () -> Void
    var onToggleMoreMenu: () -> Void = {}
    let onDismiss: () -> Void

    private var filteredItems: [ClipItem] {
        state.cachedFilteredItems
    }

    private var activeFilterCount: Int {
        (state.kindFilter != nil ? 1 : 0) +
        (state.appFilter != nil ? 1 : 0) +
        (state.dateFilter != .all ? 1 : 0)
    }

    var body: some View {
        VStack(spacing: 0) {
            topHeaderBar
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 2)

            if state.isSelecting {
                batchActionBar
                    .padding(.horizontal, 18)
                    .padding(.bottom, 6)
            }

            if filteredItems.isEmpty {
                emptyStateView
            } else {
                cardStripView
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .coordinateSpace(name: "shelfSpace")
        .onChange(of: state.query) { _ in state.selectedIndex = 0 }
        .onChange(of: state.kindFilter) { _ in state.selectedIndex = 0 }
        .onChange(of: state.appFilter) { _ in state.selectedIndex = 0 }
        .onChange(of: state.dateFilter) { _ in state.selectedIndex = 0 }
        .onChange(of: state.selectedPinboardID) { _ in state.selectedIndex = 0 }
    }

    // MARK: - 1:1 Paste Top Bar (Centered Search + 剪贴板 + Pinboards + + ; Far-Right ⋯)
    private var topHeaderBar: some View {
        ZStack {
            // Center: Magnifying Glass + 剪贴板 + Pinboards + +
            HStack(spacing: 8) {
                if state.isSearchExpanded || !state.query.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.secondary)
                        FocusableSearchField(
                            text: $state.query,
                            focusTrigger: state.focusSearchTrigger,
                            isFocused: $state.isSearchFocused,
                            placeholder: "搜索…"
                        )
                        .frame(width: 150, height: 18)

                        Menu {
                            Menu("类型") {
                                Button("全部类型") { state.kindFilter = nil }
                                Divider()
                                ForEach(ClipItemKind.allCases) { kind in
                                    Button {
                                        state.kindFilter = (state.kindFilter == kind) ? nil : kind
                                    } label: {
                                        Label(kind.displayName, systemImage: state.kindFilter == kind ? "checkmark" : kind.systemImage)
                                    }
                                }
                            }
                            Menu("来源应用") {
                                Button("全部应用") { state.appFilter = nil }
                                Divider()
                                ForEach(storage.uniqueSourceApps(), id: \.self) { appName in
                                    Button(appName) { state.appFilter = (state.appFilter == appName) ? nil : appName }
                                }
                            }
                            Menu("日期") {
                                ForEach(DateFilter.allCases) { df in
                                    Button(df.displayName) { state.dateFilter = df }
                                }
                            }
                            if activeFilterCount > 0 {
                                Divider()
                                Button("清除筛选", role: .destructive) {
                                    state.kindFilter = nil
                                    state.appFilter = nil
                                    state.dateFilter = .all
                                }
                            }
                        } label: {
                            Image(systemName: "line.3.horizontal.decrease.circle")
                                .font(.system(size: 12))
                                .foregroundColor(activeFilterCount > 0 ? .accentColor : .secondary)
                        }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                        .fixedSize()

                        Button {
                            state.query = ""
                            state.kindFilter = nil
                            state.appFilter = nil
                            state.dateFilter = .all
                            state.isSearchExpanded = false
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.primary.opacity(0.12))
                    .clipShape(Capsule())
                } else {
                    Button {
                        withAnimation(.easeOut(duration: 0.15)) {
                            state.isSearchExpanded = true
                        }
                        state.focusSearchTrigger += 1
                    } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundColor(.secondary)
                            .frame(width: 26, height: 26)
                    }
                    .buttonStyle(.plain)
                    .help("搜索 (⌘F)")
                }

                PinboardTab(
                    name: "剪贴板",
                    colorHex: nil,
                    isSelected: state.selectedPinboardID == nil,
                    isDropTargeted: false
                ) {
                    state.selectedPinboardID = nil
                }

                ForEach(Array(storage.pinboards.enumerated()), id: \.element.id) { idx, board in
                    PinboardTab(
                        name: board.name,
                        colorHex: board.colorHex,
                        isSelected: state.selectedPinboardID == board.id,
                        isDropTargeted: state.hoveredDropPinboardID == board.id
                    ) {
                        state.selectedPinboardID = board.id
                    }
                    .onDrop(of: [.text, .utf8PlainText, .url, .fileURL, .image, .tiff, .png, .item], isTargeted: Binding(
                        get: { state.hoveredDropPinboardID == board.id },
                        set: { targeted in
                            state.hoveredDropPinboardID = targeted ? board.id : (state.hoveredDropPinboardID == board.id ? nil : state.hoveredDropPinboardID)
                        }
                    )) { _ in
                        if let draggedID = state.draggingItemID {
                            storage.pinItems([draggedID], pinboardID: board.id)
                            state.draggingItemID = nil
                            state.hoveredDropPinboardID = nil
                            return true
                        }
                        return false
                    }
                    .contextMenu {
                        Button("重命名") {
                            state.renameText = board.name
                            state.renameColorHex = board.colorHex
                            state.renamingPinboard = board
                        }
                        Menu("颜色") {
                            ForEach(Pinboard.paletteHexes, id: \.self) { hex in
                                Button {
                                    storage.renamePinboard(board.id, newName: board.name, colorHex: hex)
                                } label: {
                                    Text(hex == board.colorHex ? "● \(hex)" : hex)
                                }
                            }
                        }
                        if idx > 0 {
                            Button("向左移动") {
                                storage.reorderPinboard(draggedID: board.id, targetID: storage.pinboards[idx - 1].id)
                            }
                        }
                        if idx < storage.pinboards.count - 1 {
                            Button("向右移动") {
                                storage.reorderPinboard(draggedID: board.id, targetID: storage.pinboards[idx + 1].id)
                            }
                        }
                        Divider()
                        Button("删除", role: .destructive) {
                            if state.selectedPinboardID == board.id {
                                state.selectedPinboardID = nil
                            }
                            storage.deletePinboard(board.id)
                        }
                    }
                }

                // 1-click instant create Pinboard ("未命名") just like Paste
                Button {
                    let color = Pinboard.paletteHexes[storage.pinboards.count % Pinboard.paletteHexes.count]
                    let created = storage.createPinboard(name: "未命名", colorHex: color)
                    state.selectedPinboardID = created.id
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.secondary)
                        .frame(width: 26, height: 26)
                }
                .buttonStyle(.plain)
                .help("创建 Pinboard")
            }

            // Far Right: Single ⋯ Menu (and active mode badges if any)
            HStack(spacing: 8) {
                Spacer()

                if state.isPlainTextMode {
                    Button {
                        state.isPlainTextMode = false
                    } label: {
                        Text("纯文本")
                            .font(.caption2.bold())
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Color.accentColor)
                            .foregroundColor(.white)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }

                if monitor.isPaused {
                    Button {
                        monitor.resume()
                    } label: {
                        Label("已暂停", systemImage: "play.fill")
                            .font(.caption2.bold())
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Color.orange.opacity(0.2))
                            .foregroundColor(.orange)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    onToggleMoreMenu()
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(state.isHoveringMoreButton ? .primary : .primary.opacity(0.78))
                        .frame(width: 34, height: 28)
                        .background(state.isHoveringMoreButton ? Color.primary.opacity(0.14) : Color.clear)
                        .clipShape(Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .onHover { hovering in
                    state.isHoveringMoreButton = hovering
                }
                .help("更多")
            }
        }
        .frame(height: 30)
    }

    private var batchActionBar: some View {
        HStack(spacing: 10) {
            Text("\(state.selectedItemIDs.count) 已选")
                .font(.caption.bold())
                .foregroundColor(.accentColor)

            Button("全选") {
                state.selectedItemIDs = Set(filteredItems.map(\.id))
            }
            .font(.caption)

            Button("取消全选") {
                state.selectedItemIDs.removeAll()
            }
            .font(.caption)

            Divider().frame(height: 14)

            Menu("固定到 Pinboard") {
                ForEach(storage.pinboards) { board in
                    Button(board.name) {
                        storage.pinItems(state.selectedItemIDs, pinboardID: board.id)
                    }
                }
            }
            .font(.caption)
            .fixedSize()
            .disabled(state.selectedItemIDs.isEmpty)

            Button("删除所选", role: .destructive) {
                storage.deleteItems(state.selectedItemIDs)
                state.selectedItemIDs.removeAll()
            }
            .font(.caption)
            .disabled(state.selectedItemIDs.isEmpty)

            Spacer()

            Button("完成") {
                state.isSelecting = false
                state.selectedItemIDs.removeAll()
            }
            .font(.caption.bold())
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color.accentColor.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func makeItemProvider(for item: ClipItem) -> NSItemProvider {
        state.draggingItemID = item.id
        switch item.kind {
        case .files:
            if let first = item.filePaths?.first {
                return NSItemProvider(object: URL(fileURLWithPath: first) as NSURL)
            }
        case .image:
            if let img = storage.loadImage(for: item) {
                return NSItemProvider(object: img)
            }
        case .link:
            if let urlStr = item.urlString, let url = URL(string: urlStr) {
                return NSItemProvider(object: url as NSURL)
            }
        case .text, .color:
            break
        }
        let text = item.textContent ?? item.urlString ?? item.colorHex ?? item.title
        return NSItemProvider(object: text as NSString)
    }

    private var cardStripView: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 16) {
                    ForEach(Array(filteredItems.enumerated()), id: \.element.id) { index, item in
                        ClipCardView(
                            item: item,
                            index: index,
                            isSelected: state.isSelecting ? state.selectedItemIDs.contains(item.id) : (index == state.selectedIndex),
                            isMultiSelecting: state.isSelecting,
                            isShelfVisible: state.isShelfVisible,
                            selectionChangedAt: state.selectionChangedAt,
                            quickPastePrefix: settings.quickPasteModifier.symbolPrefix,
                            storage: storage
                        )
                        .id(item.id)
                        .background(
                            GeometryReader { geo in
                                Color.clear
                                    .onAppear {
                                        state.cardMidXByID[item.id] = geo.frame(in: .named("shelfSpace")).midX
                                    }
                                    .onChange(of: geo.frame(in: .named("shelfSpace")).midX) { newMidX in
                                        state.cardMidXByID[item.id] = newMidX
                                    }
                            }
                        )
                        .onDrag {
                            makeItemProvider(for: item)
                        }
                        .onTapGesture {
                            if state.isSelecting {
                                if state.selectedItemIDs.contains(item.id) {
                                    state.selectedItemIDs.remove(item.id)
                                } else {
                                    state.selectedItemIDs.insert(item.id)
                                }
                                return
                            }
                            let now = Date()
                            let isDoubleClick = (state.lastTapItemID == item.id) &&
                                (now.timeIntervalSince(state.lastTapTime) <= NSEvent.doubleClickInterval)
                            state.selectedIndex = index
                            if isDoubleClick {
                                state.lastTapItemID = nil
                                onPaste(item, state.isPlainTextMode)
                            } else {
                                state.lastTapItemID = item.id
                                state.lastTapTime = now
                            }
                        }
                        .contextMenu {
                            cardContextMenu(for: item)
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 15)
                .padding(.bottom, 19)
            }
            .onChange(of: state.selectedIndex) { newIdx in
                if filteredItems.indices.contains(newIdx) {
                    withAnimation(.easeOut(duration: 0.16)) {
                        proxy.scrollTo(filteredItems[newIdx].id, anchor: .center)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func cardContextMenu(for item: ClipItem) -> some View {
        Button("粘贴到 \(targetAppName())") { onPaste(item, false) }
        Button("以纯文本粘贴") { onPaste(item, true) }
        Button("复制") { onCopyOnly(item, false) }

        Divider()

        if item.kind == .text || item.kind == .link || item.kind == .color {
            Button("编辑") { state.editingItem = item }
        }
        Button("重命名") {
            state.renameItemText = item.customTitle ?? ""
            state.renamingItem = item
        }
        Button("删除", role: .destructive) {
            storage.deleteItem(item.id)
        }

        Divider()

        Menu("固定") {
            ForEach(storage.pinboards) { board in
                let isPinned = item.pinboardIDs.contains(board.id)
                Button {
                    storage.togglePin(item.id, pinboardID: board.id)
                } label: {
                    Label(board.name, systemImage: isPinned ? "checkmark.circle.fill" : "pin")
                }
            }
        }
        Button("创建副本") { storage.duplicateItem(item.id) }

        Divider()

        if item.kind == .link, let urlStr = item.urlString, let url = URL(string: urlStr) {
            Button("在浏览器中打开") { NSWorkspace.shared.open(url) }
        }
        if item.kind == .files, let paths = item.filePaths, !paths.isEmpty {
            Button("预览") {
                QuickLookController.shared.preview(urls: paths.map { URL(fileURLWithPath: $0) })
            }
            if let firstPath = paths.first {
                Button("在 Finder 中显示") {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: firstPath)])
                }
            }
        } else {
            Button("预览") { state.previewItem = item }
        }

        Button("分享") {
            shareItem(item)
        }
    }

    private func shareItem(_ item: ClipItem) {
        var shareItems: [Any] = []
        switch item.kind {
        case .image:
            if let img = storage.loadImage(for: item) { shareItems.append(img) }
        case .files:
            shareItems.append(contentsOf: (item.filePaths ?? []).map { URL(fileURLWithPath: $0) })
        case .link:
            if let u = item.urlString.flatMap(URL.init(string:)) { shareItems.append(u) }
        case .text, .color:
            if let t = item.textContent { shareItems.append(t) }
        }
        guard !shareItems.isEmpty, let win = NSApp.keyWindow, let view = win.contentView else { return }
        let picker = NSSharingServicePicker(items: shareItems)
        picker.show(relativeTo: NSRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1), of: view, preferredEdge: .minY)
    }

    private var emptyStateView: some View {
        VStack(spacing: 8) {
            Image(systemName: state.selectedPinboardID == nil ? "clipboard" : "pin.slash")
                .font(.system(size: 32))
                .foregroundColor(.secondary)
            Text(state.selectedPinboardID == nil ? "历史记录为空" : "Pinboard 为空")
                .font(.headline)
            Text(state.query.isEmpty
                 ? "在 Mac 任意位置复制文本、链接、图片、颜色或文件，这里会自动记录。"
                 : "没有与“\(state.query)”匹配的结果。")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

