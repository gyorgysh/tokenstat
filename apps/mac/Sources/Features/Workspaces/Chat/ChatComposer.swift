// SPDX-License-Identifier: LicenseRef-tokenstat-source-available

import SwiftUI
import UniformTypeIdentifiers

/// Repositions one set of controls instead of measuring two complete
/// composers through `ViewThatFits` on every transcript layout pass.
/// Child size changes invalidate the cache, including quota badge updates.
private struct ComposerUtilityLayout: Layout {
    let spacing: CGFloat
    let controlsGap: CGFloat

    struct Arrangement {
        let size: CGSize
        let origins: [CGPoint]
        let sizes: [CGSize]
    }

    struct Cache {
        var ideal: [CGSize] = []
        var arrangements: [CGFloat: Arrangement] = [:]
    }

    func makeCache(subviews: Subviews) -> Cache { Cache() }

    func updateCache(_ cache: inout Cache, subviews: Subviews) {
        cache = Cache()
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        arrangement(width: proposal.width, subviews: subviews, cache: &cache).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        guard subviews.count == 3 else { return }
        let plan = arrangement(width: bounds.width, subviews: subviews, cache: &cache)
        for index in subviews.indices {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + plan.origins[index].x, y: bounds.minY + plan.origins[index].y),
                anchor: .topLeading,
                proposal: ProposedViewSize(plan.sizes[index])
            )
        }
    }

    func explicitAlignment(of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
                           subviews: Subviews, cache: inout Cache) -> CGFloat? { nil }

    func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
                           subviews: Subviews, cache: inout Cache) -> CGFloat? { nil }

    private func arrangement(width offered: CGFloat?, subviews: Subviews, cache: inout Cache) -> Arrangement {
        guard subviews.count == 3 else { return Arrangement(size: .zero, origins: [], sizes: []) }
        if cache.ideal.isEmpty { cache.ideal = subviews.map { $0.sizeThatFits(.unspecified) } }
        let ideal = cache.ideal
        let oneRowWidth = ideal.reduce(0) { $0 + $1.width } + spacing + controlsGap
        let width = offered.flatMap { $0.isFinite ? max(0, $0) : nil } ?? oneRowWidth
        if let held = cache.arrangements[width] { return held }
        let plan: Arrangement
        if width >= oneRowWidth {
            let height = ideal.map(\.height).max() ?? 0
            plan = Arrangement(
                size: CGSize(width: width, height: height),
                origins: [
                    CGPoint(x: 0, y: (height - ideal[0].height) / 2),
                    CGPoint(x: ideal[0].width + spacing, y: (height - ideal[1].height) / 2),
                    CGPoint(x: width - ideal[2].width, y: (height - ideal[2].height) / 2)
                ],
                sizes: ideal
            )
        } else {
            let controls = subviews[1].sizeThatFits(ProposedViewSize(width: width, height: nil))
            let trailing = subviews[2].sizeThatFits(
                ProposedViewSize(width: max(0, width - ideal[0].width - spacing), height: nil)
            )
            let bottomHeight = max(ideal[0].height, trailing.height)
            let bottomY = controls.height + spacing
            plan = Arrangement(
                size: CGSize(width: width, height: bottomY + bottomHeight),
                origins: [
                    CGPoint(x: 0, y: bottomY + (bottomHeight - ideal[0].height) / 2),
                    .zero,
                    CGPoint(x: width - trailing.width, y: bottomY + (bottomHeight - trailing.height) / 2)
                ],
                sizes: [ideal[0], controls, trailing]
            )
        }
        if cache.arrangements.count >= 16 { cache.arrangements.removeAll(keepingCapacity: true) }
        cache.arrangements[width] = plan
        return plan
    }
}

extension ChatComposer: Equatable {
    nonisolated static func == (lhs: ChatComposer, rhs: ChatComposer) -> Bool {
        MainActor.assumeIsolated {
            lhs.model === rhs.model
                && lhs.chat == rhs.chat
                && lhs.attachments == rhs.attachments
                && lhs.previews.count == rhs.previews.count
                && lhs.previews.keys.sorted() == rhs.previews.keys.sorted()
                && lhs.running == rhs.running
                && lhs.sendsAsNote == rhs.sendsAsNote
                && lhs.placeholder == rhs.placeholder
                && lhs.acceptsDrops == rhs.acceptsDrops
        }
    }
}

struct ChatComposer: View {
    @Bindable var model: ChatModel
    let chat: ChatConversation
    @Binding var draft: String
    @Binding var selection: NSRange
    var attachments: [ChatAttachment]
    var previews: [String: Data]
    var running: Bool
    var sendsAsNote: Bool = false
    var placeholder: String
    var onSend: () -> Void
    var onSendNow: () -> Void = {}
    var onStop: () -> Void
    var onAttach: (ChatInboxItem, WorkReference) async -> Void
    var onRemove: (ChatAttachment) -> Void
    var acceptsDrops = true
    var onDropProviders: ([NSItemProvider]) -> Bool
    var onDropTargeted: (Bool) -> Void

    @State private var importOwner: WorkReference?
    @State private var importing = false
    @State private var importTypes: [UTType] = [.item]
    @State private var choosingAttachment = false
    @State private var dropTargeted = false
    @State private var nativeDropTargeted = false
    @State private var dictation = ChatDictation()
    private var anyDropTargeted: Bool { dropTargeted || nativeDropTargeted }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        #if DEBUG && os(macOS)
        let _ = DebugUIHooks.printsChanges ? Self._printChanges() : ()
        #endif
        Group {
            if model.landingDraft != nil { well }
            else {
                well
                    .frame(maxWidth: ReadingRoom.laneWidth)
                    .padding(.horizontal, Theme.Space.l)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Theme.Space.s)
                    .background(Theme.background)
                    .overlay(alignment: .top) {
                        Rectangle().fill(Theme.border).frame(height: 1)
                    }
            }
        }
        .onChange(of: model.currentReference) { _, _ in importing = false; importOwner = nil; dictation.stop() }
        .fileImporter(
            isPresented: $importing,
            allowedContentTypes: importTypes,
            allowsMultipleSelection: true
        ) { result in
            if case let .success(urls) = result, let owner = importOwner {
                ingest(items: urls.compactMap(ChatInbox.item(from:)), owner: owner)
            }
        }
    }

    private var well: some View {
        VStack(alignment: .leading, spacing: model.landingDraft == nil ? Theme.Space.xs : Theme.Space.m) {
            ChatFileProgressNotice(model: model)
            if model.savedCopy != nil && !model.isSharedSource {
                Button(L10n.text("apple.chatcomposer.send_when_connected.c2aae57a"), .scheduled) { model.queueDraftWhenConnected() }
                    .buttonStyle(SecondaryButtonStyle(small: true))
                    .disabled(model.stagingAttachments > 0 || model.unconfirmedSend != nil || (model.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && model.attachments.isEmpty))
            }
            if model.selectedBackendMissing {
                ChatAgentAvailabilityNotice(model: model, chat: chat)
            }
            if model.draftSaveFailed {
                ChatDraftNotice(retrySave: { model.retryDraftSave() })
            } else if let unconfirmed = model.unconfirmedSend {
                ChatDraftNotice(unconfirmed: unconfirmed,
                                checkAgain: { Task { await model.checkUnconfirmedSend() } },
                                startNewMessage: { model.startNewMessage() })
            }
            if !attachments.isEmpty {
                strip
            }
            if !model.isSharedSource { ChatSlashMenu(model: model) }
            field
            if dictation.isActive {
                ChatDictationBar(dictation: dictation, control: 28)
                    .transition(.scale(scale: 0.92, anchor: .trailing).combined(with: .opacity))
            } else {
                ComposerUtilityLayout(spacing: Theme.Space.s, controlsGap: Theme.Space.m) {
                    HStack(spacing: Theme.Space.s) {
                        attachControl
                        ChatFastModeButton(model: model, chat: chat, locked: setupLocked)
                    }
                    ChatComposerControls(model: model, chat: chat, locked: setupLocked, compact: true, condensed: true)
                    HStack(spacing: Theme.Space.s) {
                        turnStatus
                        if LocalChatModel.parse(chat.model) == nil {
                            ComposerLimitsBadge(backend: chat.backend, peer: model.peer, profileID: model.limitsProfileID(for: chat), compact: true, showUsage: {
                                model.showingUsageStats = true
                                model.showingCommandStats = true
                            })
                        }
                        if !model.isSharedSource {
                            ChatDictationButton(dictation: dictation, draft: $draft, size: 28, disabled: dictationBlocked)
                        }
                        turnActions
                    }
                }
            }
        }
        .modifier(ChatDictationLifetime(dictation: dictation, blocked: dictationBlocked))
        .animation(Motion.unless(reduceMotion, Motion.morph), value: dictation.isActive)
        #if os(macOS)
        .onExitCommand {
            if running { onStop() }
        }
        #endif
        .padding(model.landingDraft == nil ? 8 : 0)
        .background(model.landingDraft == nil ? Theme.panel : Color.clear, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(wellStroke, lineWidth: 1)
        }
        .chatDropSurface(enabled: acceptsDrops, isTargeted: $dropTargeted, receive: onDropProviders)
        #if os(macOS)
        .onPasteCommand(of: [.image, .fileURL, .png, .jpeg, .pdf]) { providers in
            guard let owner = model.currentReference else { return }
            Task { await ingest(providers: providers, owner: owner) }
        }
        #endif
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: attachments.count)
        .onChange(of: acceptsDrops) { _, accepts in if !accepts { nativeDropTargeted = false } }
        .onChange(of: anyDropTargeted) { _, targeted in
            #if os(macOS)
            if targeted { ChatDragSession.shared.begin() }
            #endif
            onDropTargeted(targeted)
        }
        .onDisappear { onDropTargeted(false) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L10n.text("apple.chatcomposer.message.2f77668a"))
    }

    private var strip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Theme.Space.s) {
                ForEach(attachments) { attachment in
                    ChatAttachmentTile(
                        attachment: attachment,
                        preview: previews[attachment.id],
                        unavailable: model.missingDraftAttachments.contains(attachment.id),
                        onRemove: { onRemove(attachment) }
                    )
                }
            }
        }
        .padding(.bottom, 2)
    }

    #if os(macOS)
    private var attachControl: some View {
        Button { choosingAttachment.toggle() } label: {
            ActionIcon.attach.label(L10n.text("apple.chatcomposer.attach.d406ade2"))
                .environment(\.compactActions, true)
                .foregroundStyle(Theme.accent)
                .frame(width: 28, height: 28)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .hoverSeat()
        .popover(isPresented: $choosingAttachment, arrowEdge: .bottom) {
            ChatAttachChooser(canPaste: ChatInbox.pasteboardHasAttachment()) { choice in
                choosingAttachment = false
                switch choice {
                case .images: chooseFiles([.image, .movie])
                case .files: chooseFiles([.item])
                case .paste: ingest(items: ChatInbox.pasteboardItems())
                }
            }
        }
        .disabled(model.landingDraft != nil && model.currentReference == nil)
        .help(L10n.text("apple.chatcomposer.attach_files_or_images.b548dd44"))
        .accessibilityLabel(L10n.text("apple.chatcomposer.attach.d406ade2"))
    }
    #else
    private var attachControl: some View {
        Menu {
            Button(L10n.text("apple.chatcomposer.choose_files.1157defa"), .attach) { chooseFiles([.item]) }
            if ChatInbox.pasteboardHasAttachment() {
                Button(L10n.text("apple.chatcomposer.paste_from_clipboard.dc2d6f20"), .attach) {
                    ingest(items: ChatInbox.pasteboardItems())
                }
            }
        } label: {
            ActionIcon.attach.label(L10n.text("apple.chatcomposer.attach.d406ade2"))
                .environment(\.compactActions, true)
                .foregroundStyle(Theme.accent)
                .frame(width: 28, height: 28)
                .contentShape(.rect)
        }
        .disabled(model.landingDraft != nil && model.currentReference == nil)
        .accessibilityLabel(L10n.text("apple.chatcomposer.attach.d406ade2"))
    }
    #endif

    private func chooseFiles(_ types: [UTType]) {
        importTypes = types
        importOwner = model.currentReference
        #if os(macOS)
        Task { @MainActor in
            await Task.yield()
            try? await Task.sleep(for: .milliseconds(150))
            importing = true
        }
        #else
        importing = true
        #endif
    }

    private var turnStatus: some View {
        ZStack(alignment: .trailing) {
            HStack(spacing: Theme.Space.s) {
                ProgressView().controlSize(.mini)
                Text(L10n.text("apple.chatcomposer.working_00h_00m.df5f29d2"))
            }
            .hidden()
            .accessibilityHidden(true)
            if running {
                HStack(spacing: Theme.Space.s) {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(Theme.accent)
                        .accessibilityHidden(true)
                    if let since = model.turnStartedAt(for: chat.id) {
                        TurnElapsedText(since: since)
                    } else {
                        Text(L10n.text("common.working"))
                            .accessibilityLabel(L10n.text("common.working"))
                    }
                }
            }
        }
        .font(Theme.font(11, weight: .medium))
        .monospacedDigit()
        .foregroundStyle(Theme.accent)
        .lineLimit(1)
        .fixedSize()
    }

    private var wellStroke: Color {
        if model.landingDraft != nil { return .clear }
        return running ? Theme.accent.opacity(0.45) : Theme.border
    }

    private var turnActions: some View {
        ZStack(alignment: .trailing) {
            HStack(spacing: Theme.Space.s) {
                if running {
                    Button(L10n.text("common.stop"), .stop) {}
                        .buttonStyle(DestructiveButtonStyle(small: true))
                }
                if showsSend {
                    Button(sendTitle, .send) {}
                        .buttonStyle(AccentButtonStyle(small: true))
                }
            }
            .environment(\.compactActions, true)
            .hidden()
            .accessibilityHidden(true)
            .allowsHitTesting(false)
            HStack(spacing: Theme.Space.s) {
                if running {
                    Button(L10n.text("common.stop"), .stop) { onStop() }
                        .buttonStyle(DestructiveButtonStyle(small: true))
                        .environment(\.compactActions, true)
                        .keyboardShortcut(.cancelAction)
                        .transition(.controlMorph)
                }
                if showsSend {
                    Button(sendTitle, .send) { dictation.stop(); onSend() }
                        .buttonStyle(AccentButtonStyle(small: true))
                        .environment(\.compactActions, true)
                        .disabled(cannotSend)
                        .help(sendHelp)
                        .transition(.controlMorph)
                        .contextMenu {
                            if running {
                                Button(L10n.text("apple.chatcomposer.stop_and_send_now.8ad0a50d"), .send) { dictation.stop(); onSendNow() }
                            }
                        }
                }
            }
            .animation(Motion.unless(reduceMotion, Motion.morph), value: running)
            .animation(Motion.unless(reduceMotion, Motion.morph), value: showsSend)
        }
        .frame(minWidth: 44, alignment: .trailing)
    }

    private var field: some View {
        #if os(macOS)
        ChatDraftView(
            text: $draft,
            selection: $selection,
            owner: model.currentReference,
            placeholder: placeholder,
            enabled: !model.sending && model.landingDraft?.isSubmitting != true,
            acceptsAttachmentDrops: acceptsDrops,
            onSend: {
                if model.selected?.id == chat.id, !cannotSend { dictation.stop(); onSend() }
            },
            onCommandKey: { model.handleChatCommandKey($0) },
            onStop: {
                if running { onStop() }
            },
            onPasteAttachments: {
                ingest(items: ChatInbox.pasteboardItems())
            },
            onAttachmentDrop: onDropProviders,
            onAttachmentDropTargeted: { nativeDropTargeted = $0 }
        )
        .frame(maxWidth: .infinity, minHeight: model.landingDraft == nil ? 28 : 42, maxHeight: 160, alignment: .topLeading)
        .layoutPriority(1)
        .fixedSize(horizontal: false, vertical: true)
        #else
        TextField(placeholder, text: $draft, axis: .vertical)
            .textFieldStyle(.plain)
            .font(Theme.body)
            .lineLimit(1...8)
            .padding(.vertical, 6)
            .submitLabel(model.isSharedSource ? .return : .send)
            .onSubmit { if !cannotSend { onSend() } }
        #endif
    }

    private var sendTitle: String {
        if let landing = model.landingDraft {
            return landing.isSubmitting ? L10n.text("common.new_chat.preparing")
                : (draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && attachments.isEmpty
                   ? L10n.text("common.new_chat.open_chat") : L10n.text("common.new_chat.send"))
        }
        if sendsAsNote && model.selected?.nativeSteer == true { return L10n.text("common.chat.steer") }
        if sendsAsNote { return L10n.text("apple.chatcomposer.next_step.298a9207") }
        return running ? L10n.text("apple.chatcomposer.send_after_this_turn.012fc8c3") : L10n.text("apple.chatcomposer.send.f6f4688f")
    }

    private var dictationBlocked: Bool { model.sending || model.landingDraft?.isSubmitting == true }

    private var setupLocked: Bool { model.isSharedSource || running || (model.landingDraft != nil && !model.landingCanSubmit) }

    private var landingBlocked: Bool { model.landingDraft != nil && model.landingBlockReason != nil }

    private var showsSend: Bool { !cannotSend || landingBlocked }

    private var sendHelp: String {
        if model.landingDraft != nil, cannotSend, let reason = model.landingBlockReason { return reason }
        if sendsAsNote {
            return model.selected?.nativeSteer == true
                ? L10n.text("common.chat.steer_help")
                : L10n.text("apple.chatcomposer.the_agent_reads_this_on_its_next_step.aab7b1c7")
        }
        return running
            ? L10n.text("apple.chatcomposer.waits_until_this_turn_finishes_stop_and_se.2df81427")
            : L10n.text("apple.chatcomposer.send.f6f4688f")
    }

    private var cannotSend: Bool {
        if model.isSharedSource { return true }
        if let landing = model.landingDraft { return !model.landingCanSubmit || landing.isSubmitting || landing.stagingAttachments > 0 }
        if model.canHandleChatCommandLocally && !model.sending && model.stagingAttachments == 0 && model.unconfirmedSend == nil { return false }
        return model.selectedBackendMissing || model.savedCopy != nil
            || model.stagingAttachments > 0
            || model.sending
            || (draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && attachments.isEmpty)
    }

    private func ingest(providers: [NSItemProvider], owner: WorkReference) async {
        ingest(items: await ChatInbox.items(from: providers), owner: owner)
    }

    private func ingest(items: [ChatInboxItem]) {
        guard let owner = model.currentReference else { return }
        ingest(items: items, owner: owner)
    }

    private func ingest(items: [ChatInboxItem], owner: WorkReference) {
        guard !items.isEmpty else { return }
        Task {
            for item in items {
                await onAttach(item, owner)
            }
        }
    }
}

struct ChatAttachmentTile: View {
    let attachment: ChatAttachment
    var preview: Data?
    var unavailable = false
    var onRemove: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            tile
            Button(action: onRemove) {
                ActionIcon.dismiss.label(L10n.text("common.remove"))
                    .font(Theme.fixed(8, weight: .bold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 18, height: 18)
                    .background(Theme.panel, in: Circle())
                    .overlay { Circle().strokeBorder(Theme.border, lineWidth: 1) }
                    #if !os(macOS)
                    .frame(width: 44, height: 44, alignment: .topTrailing)
                    .contentShape(Rectangle())
                    #endif
            }
            .buttonStyle(QuietLinkStyle())
            .environment(\.compactActions, true)
            .accessibilityLabel(L10n.text("apple.chatcomposer.remove_0.dfbfd0da", "\(attachment.name)"))
            #if os(macOS)
            .offset(x: 5, y: -5)
            #endif
        }
        .help(unavailable ? L10n.text("apple.chatcomposer.the_original_is_not_saved_on_this_device_r.b6f9a2f6") : attachment.name)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(attachment.name)
    }

    @ViewBuilder
    private var tile: some View {
        if let preview, let image = ChatInbox.image(from: preview) {
            image
                .resizable()
                .scaledToFill()
                .frame(width: 76, height: 76)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Theme.border, lineWidth: 1)
                }
        } else {
            VStack(spacing: 6) {
                Image(systemName: fileSymbol)
                    .font(Theme.font(16, weight: .medium))
                    .foregroundStyle(Theme.accent)
                Text(unavailable ? L10n.text("apple.chatcomposer.not_saved_here.791263ad") : attachment.name)
                    .font(Theme.mono(9))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .truncationMode(.middle)
            }
            .padding(8)
            .frame(width: 76, height: 76)
            .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Theme.border, lineWidth: 1)
            }
        }
    }

    private var fileSymbol: String {
        let type = (attachment.mediaType ?? "").lowercased()
        let ext = (attachment.name as NSString).pathExtension.lowercased()
        if type.contains("pdf") || ext == "pdf" { return "doc.richtext" }
        if type.contains("text") || ["txt", "md", "csv", "json"].contains(ext) {
            return "doc.text"
        }
        if ["swift", "rs", "py", "js", "ts", "go", "rb"].contains(ext) {
            return "chevron.left.forwardslash.chevron.right"
        }
        return ActionIcon.attach.symbol
    }
}

#if os(macOS)
struct ChatAttachChooser: View {
    enum Choice { case images, files, paste }

    let canPaste: Bool
    let choose: (Choice) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            row(.images, symbol: "photo.on.rectangle.angled",
                title: L10n.text("apple.chatcomposer.attach_images"),
                detail: L10n.text("apple.chatcomposer.attach_images_detail"))
            row(.files, symbol: "doc.text",
                title: L10n.text("apple.chatcomposer.attach_files"),
                detail: L10n.text("apple.chatcomposer.attach_files_detail"))
            if canPaste {
                row(.paste, symbol: "doc.on.clipboard",
                    title: L10n.text("apple.chatcomposer.paste_from_clipboard.dc2d6f20"),
                    detail: L10n.text("apple.chatcomposer.attach_paste_detail"))
            }
            Rectangle().fill(Theme.border).frame(height: 1).padding(.vertical, 4)
            Label(L10n.text("apple.chatcomposer.attach_drop_hint"), systemImage: "arrow.down.doc")
                .font(Theme.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.bottom, 4)
        }
        .padding(6)
        .frame(width: 290)
    }

    private func row(_ choice: Choice, symbol: String, title: String, detail: String) -> some View {
        Button { choose(choice) } label: {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Theme.accent.opacity(0.14))
                    Image(systemName: symbol)
                        .font(Theme.font(15, weight: .medium))
                        .foregroundStyle(Theme.accent)
                }
                .frame(width: 34, height: 34)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(Theme.callout.weight(.medium))
                    Text(detail).font(Theme.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .contentShape(.rect)
        }
        .buttonStyle(RowFeedbackStyle(bleed: 0, radius: 8))
    }
}
#endif
