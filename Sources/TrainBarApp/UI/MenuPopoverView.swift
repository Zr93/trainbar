import Foundation
import AppKit
import SwiftUI
import TrainBarCore
import UniformTypeIdentifiers

/// The menu-bar popover. It deliberately receives snapshots and callbacks so
/// it can be hosted by any menu-bar coordinator without knowing about storage.
public struct MenuPopoverView: View {
    /// `runs` is retained for hosts that have not split their snapshots yet.
    /// New hosts can pass `primaryRuns` and `observedRuns` independently.
    public let runs: [TrainingRunSnapshot]
    public let primaryRuns: [TrainingRunSnapshot]?
    public let observedRuns: [TrainingRunSnapshot]?
    public let archivedRuns: [TrainingRunSnapshot]
    /// Whole-machine resources are sampled independently from training runs.
    /// This keeps the fixed strip at a true 0...100 host-level scale.
    public let systemResources: SystemResourceSnapshot?
    public let theme: TrainBarTheme
    public let appearance: AppearanceConfig
    public let onOpenDetails: (TrainingRunSnapshot) -> Void
    public let onOpenSettings: () -> Void
    public let onInterrupt: (TrainingRunSnapshot) -> Void
    public let onRevealScript: (TrainingRunSnapshot) -> Void
    public let onClearArchive: () -> Void
    public let onRemoveArchivedRun: (TrainingRunSnapshot) -> Void
    public let onQuit: () -> Void
    public let onSwapPrimary: (String, String) -> Void
    public let onPinToPrimary: (TrainingRunSnapshot) -> Void
    public let onUnpinFromPrimary: (TrainingRunSnapshot) -> Void

    @State private var isObservedExpanded: Bool
    @State private var isArchiveExpanded: Bool
    @State private var isClearArchiveConfirmationPresented = false
    @State private var scrollContentHeight: CGFloat = 0
    @State private var manualPopoverHeight: CGFloat?
    @State private var resizeGestureStartHeight: CGFloat?

    private let defaultMaximumPopoverHeight: CGFloat = 720
    private let minimumPopoverHeight: CGFloat = 160
    private let resizeHandleHeight: CGFloat = 13

    public init(
        runs: [TrainingRunSnapshot] = [],
        primaryRuns: [TrainingRunSnapshot]? = nil,
        observedRuns: [TrainingRunSnapshot]? = nil,
        archivedRuns: [TrainingRunSnapshot] = [],
        systemResources: SystemResourceSnapshot? = nil,
        theme: TrainBarTheme,
        appearance: AppearanceConfig = .default,
        initialObservedExpanded: Bool = false,
        initialArchiveExpanded: Bool = false,
        onOpenDetails: @escaping (TrainingRunSnapshot) -> Void = { _ in },
        onOpenSettings: @escaping () -> Void = {},
        onInterrupt: @escaping (TrainingRunSnapshot) -> Void = { _ in },
        onRevealScript: @escaping (TrainingRunSnapshot) -> Void = { _ in },
        onClearArchive: @escaping () -> Void = {},
        onRemoveArchivedRun: @escaping (TrainingRunSnapshot) -> Void = { _ in },
        onQuit: @escaping () -> Void = {},
        onSwapPrimary: @escaping (String, String) -> Void = { _, _ in },
        onPinToPrimary: @escaping (TrainingRunSnapshot) -> Void = { _ in },
        onUnpinFromPrimary: @escaping (TrainingRunSnapshot) -> Void = { _ in }
    ) {
        self.runs = runs
        self.primaryRuns = primaryRuns
        self.observedRuns = observedRuns
        self.archivedRuns = archivedRuns
        self.systemResources = systemResources
        self.theme = theme
        self.appearance = appearance
        self.onOpenDetails = onOpenDetails
        self.onOpenSettings = onOpenSettings
        self.onInterrupt = onInterrupt
        self.onRevealScript = onRevealScript
        self.onClearArchive = onClearArchive
        self.onRemoveArchivedRun = onRemoveArchivedRun
        self.onQuit = onQuit
        self.onSwapPrimary = onSwapPrimary
        self.onPinToPrimary = onPinToPrimary
        self.onUnpinFromPrimary = onUnpinFromPrimary
        _isObservedExpanded = State(initialValue: initialObservedExpanded)
        _isArchiveExpanded = State(initialValue: initialArchiveExpanded)
    }

    private var strings: TrainBarStrings {
        TrainBarStrings(appearance: appearance)
    }

    private var resolvedPrimaryRuns: [TrainingRunSnapshot] {
        if let primaryRuns { return primaryRuns }
        return runs.filter { !isObservedCandidate($0) }
    }

    private var resolvedObservedRuns: [TrainingRunSnapshot] {
        if let observedRuns { return observedRuns }
        return runs.filter(isObservedCandidate(_:))
    }

    private var displayRuns: [TrainingRunSnapshot] {
        var seen: Set<String> = []
        return (resolvedPrimaryRuns + resolvedObservedRuns).filter { seen.insert($0.runID).inserted }
    }

    private var activeRuns: [TrainingRunSnapshot] {
        displayRuns.filter(isActive(_:))
    }

    private var activeCount: Int { activeRuns.count }

    private var resourceItems: [(label: String, value: String, tint: Color)] {
        guard appearance.showResourceBar else { return [] }

        var items: [(String, String, Color)] = []
        if appearance.showCPU {
            items.append((strings.showCPU, TrainBarFormatters.percentage(systemResources?.cpuPercent), theme.accent))
        }
        if appearance.showGPU {
            items.append((strings.showGPU, TrainBarFormatters.percentage(systemResources?.gpuPercent), theme.accentSecondary))
        }
        if appearance.showMemory {
            items.append(("MEMORY", TrainBarFormatters.percentage(systemResources?.memoryPercent), theme.warning))
        }
        if appearance.showTemperature {
            items.append((
                strings.temperatureShort,
                TrainBarFormatters.temperature(systemResources?.temperatureCelsius),
                thermalStateTint(systemResources?.thermalState)
            ))
        }
        return items
    }

    public var body: some View {
        VStack(spacing: 0) {
            topBar
            if !resourceItems.isEmpty {
                resourceBar
                Divider().overlay(theme.border.opacity(0.58))
            }

            ScrollView {
                VStack(spacing: 0) {
                    primarySection
                    observedSection
                    archiveSection
                }
                // Force the content stack to report its intrinsic vertical
                // size instead of accepting the ScrollView's current viewport
                // proposal. This is what lets the PreferenceKey observe newly
                // revealed rows before the viewport is resized.
                .fixedSize(horizontal: false, vertical: true)
                .background {
                    GeometryReader { proxy in
                        Color.clear.preference(
                            key: MenuScrollContentHeightKey.self,
                            value: proxy.size.height
                        )
                    }
                }
            }
            .frame(height: scrollViewportHeight)
            // Do not disable scrolling based on the measured height here.
            // SwiftUI can report the ScrollView's current viewport (rather
            // than its intrinsic content height) after a disclosure changes,
            // which made this condition stay true exactly when the content
            // overflowed. A short content stack has nothing to scroll, while
            // an overflowing stack now remains scrollable without a separate
            // measurement gate.
            .scrollIndicators(.automatic)
            .onPreferenceChange(MenuScrollContentHeightKey.self) { height in
                guard height.isFinite, height > 0,
                      abs(height - scrollContentHeight) > 0.5
                else { return }
                // Keep this assignment outside an explicit animation. Section
                // toggles already animate their state, while a second animation
                // here can make GeometryReader and ScrollView repeatedly relayout.
                scrollContentHeight = height
            }

            resizeHandle
        }
        .frame(width: 390)
        // `MenuBarExtra(.window)` and WindowGroup can keep the hosting window's
        // old content size after a state-driven frame change. Keep a tiny AppKit
        // bridge in the view hierarchy so the measured target height is applied
        // to the actual window as soon as the section expands or collapses.
        .background {
            PopoverWindowSizer(
                contentSize: CGSize(width: 390, height: popoverContentHeight),
                minimumContentHeight: minimumPopoverHeight,
                maximumContentHeight: maximumPopoverHeight,
                onUserResize: { height in
                    let boundedHeight = min(
                        max(height, minimumPopoverHeight),
                        maximumPopoverHeight
                    )
                    if let manualPopoverHeight,
                       abs(manualPopoverHeight - boundedHeight) <= 0.5 {
                        return
                    }
                    manualPopoverHeight = boundedHeight
                }
            )
        }
        .background {
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                Rectangle().fill(theme.menuFill.opacity(theme.menuTintOpacity))
            }
        }
        .overlay(
            Rectangle()
                .stroke(theme.glassEdge.opacity(0.84), lineWidth: 0.8)
                .allowsHitTesting(false)
        )
        .overlay(alignment: .top) {
            LinearGradient(
                colors: [theme.glassHighlight, .clear],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 26)
            .allowsHitTesting(false)
        }
        .shadow(color: theme.glassShadow, radius: 18, y: 10)
        .preferredColorScheme(theme.colorScheme)
        .overlay {
            if isClearArchiveConfirmationPresented {
                clearArchiveConfirmationOverlay
                    .transition(.opacity)
                    .zIndex(10)
            }
        }
    }

    /// The menu-bar popover must keep confirmation in the same window. A
    /// SwiftUI confirmationDialog creates a second system window; when that
    /// window takes focus, MenuBarExtra dismisses its transient popover and a
    /// click on the destructive action looks like a click on the desktop.
    private var clearArchiveConfirmationOverlay: some View {
        ZStack {
            Rectangle()
                .fill(.black.opacity(theme.isDark ? 0.34 : 0.18))
                .contentShape(Rectangle())
                // Deliberately consume background clicks so the popover stays
                // open until the user chooses Cancel or Clear.
                .onTapGesture { }

            VStack(spacing: 12) {
                Image(systemName: "trash.circle.fill")
                    .font(.system(size: 29, weight: .medium))
                    .foregroundStyle(theme.danger)

                Text(clearArchiveConfirmationTitle)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(theme.textPrimary)
                    .multilineTextAlignment(.center)

                Text(clearArchiveConfirmationMessage)
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(theme.textSecondary)
                    .multilineTextAlignment(.center)

                HStack(spacing: 8) {
                    Button(strings.cancel) {
                        isClearArchiveConfirmationPresented = false
                    }
                    .buttonStyle(.bordered)
                    .tint(theme.textSecondary)
                    .frame(maxWidth: .infinity)

                    Button(strings.clear, role: .destructive) {
                        scrollContentHeight = 0
                        onClearArchive()
                        isClearArchiveConfirmationPresented = false
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(theme.danger)
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 17)
            .frame(maxWidth: 300)
            .background {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(theme.surfaceElevated.opacity(theme.isDark ? 0.97 : 0.99))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(theme.border.opacity(0.82), lineWidth: 0.8)
            }
            .shadow(color: theme.glassShadow, radius: 16, y: 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var fixedHeaderHeight: CGFloat {
        (resourceItems.isEmpty ? 54 : 104) + resizeHandleHeight
    }

    private var maximumPopoverHeight: CGFloat {
        // A menu-bar popover may be opened on a short laptop display. Keep the
        // normal 720pt cap, but never ask AppKit for more than the display's
        // visible frame can show.
        let visibleHeight = NSScreen.main?.visibleFrame.height
            ?? defaultMaximumPopoverHeight
        return max(minimumPopoverHeight, min(defaultMaximumPopoverHeight, visibleHeight))
    }

    private var maximumScrollHeight: CGFloat {
        // Measured content occupies the remaining height and only then scrolls.
        max(1, maximumPopoverHeight - fixedHeaderHeight)
    }

    private var intrinsicScrollViewportHeight: CGFloat {
        min(max(max(scrollContentHeight, estimatedScrollContentHeight), 1), maximumScrollHeight)
    }

    private var scrollViewportHeight: CGFloat {
        guard let manualPopoverHeight else {
            return intrinsicScrollViewportHeight
        }

        // Once the user has resized the window, the ScrollView follows the
        // available viewport instead of snapping back to the measured stack.
        return min(
            max(manualPopoverHeight - fixedHeaderHeight, 1),
            maximumScrollHeight
        )
    }

    private var popoverContentHeight: CGFloat {
        guard let manualPopoverHeight else {
            return fixedHeaderHeight + intrinsicScrollViewportHeight
        }
        return min(max(manualPopoverHeight, minimumPopoverHeight), maximumPopoverHeight)
    }

    /// A ScrollView can report only its current viewport while its lazy
    /// children are being revealed. This state/count estimate gives the host
    /// an immediate target size for expansion and collapse; GeometryReader
    /// replaces it with the precise intrinsic height whenever available.
    private var estimatedScrollContentHeight: CGFloat {
        var height: CGFloat = 0

        if resolvedPrimaryRuns.isEmpty {
            height += 112 // empty-state icon, copy, and vertical padding
        } else {
            height += 20 + CGFloat(resolvedPrimaryRuns.count) * 185
        }

        height += 45 // observed divider + disclosure header
        if isObservedExpanded {
            height += resolvedObservedRuns.isEmpty
                ? 28
                : 9 + CGFloat(resolvedObservedRuns.count) * 52
        }

        height += 45 // archive divider + disclosure header
        if isArchiveExpanded {
            height += archivedRuns.isEmpty
                ? 28
                : 8 + CGFloat(archivedRuns.count) * 41
        }
        return height
    }

    private var topBar: some View {
        HStack(spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(theme.accent.opacity(theme.isDark ? 0.16 : 0.12))
                TrainBarMark(color: theme.accent, active: activeCount > 0)
                    .padding(7)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(strings.appName)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(theme.textPrimary)
                Text(summaryText)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(theme.textSecondary)
            }

            Spacer(minLength: 8)

            Button(action: onOpenSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                    .frame(width: 28, height: 28)
                    .background(theme.surfaceElevated.opacity(0.78), in: Circle())
                    .overlay(Circle().stroke(theme.border.opacity(0.72), lineWidth: 0.7))
            }
            .buttonStyle(.plain)
            .help(strings.settings)
            .accessibilityLabel(strings.openSettings)

            Button(role: .destructive, action: onQuit) {
                Image(systemName: "power")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.danger)
                    .frame(width: 28, height: 28)
                    .background(theme.danger.opacity(theme.isDark ? 0.16 : 0.10), in: Circle())
                    .overlay(Circle().stroke(theme.danger.opacity(0.44), lineWidth: 0.7))
            }
            .buttonStyle(.plain)
            .help(strings.quitTrainBar)
            .accessibilityLabel(strings.quitTrainBar)
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 12)
    }

    /// A visible in-content handle remains reachable even when the transient
    /// menu window is flush with the bottom of the display. Native AppKit edge
    /// resizing stays enabled as well; this is the forgiving target users can
    /// grab without finding a one-pixel border.
    private var resizeHandle: some View {
        ZStack {
            Rectangle()
                .fill(theme.surfaceElevated.opacity(theme.isDark ? 0.18 : 0.24))
            Capsule()
                .fill(theme.textTertiary.opacity(0.62))
                .frame(width: 34, height: 3)
        }
        .frame(height: resizeHandleHeight)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { value in
                    if resizeGestureStartHeight == nil {
                        resizeGestureStartHeight = popoverContentHeight
                    }
                    guard let startHeight = resizeGestureStartHeight else { return }
                    manualPopoverHeight = min(
                        max(startHeight + value.translation.height, minimumPopoverHeight),
                        maximumPopoverHeight
                    )
                }
                .onEnded { _ in
                    resizeGestureStartHeight = nil
                }
        )
        .onHover { isInside in
            if isInside {
                NSCursor.resizeUpDown.push()
            } else {
                NSCursor.pop()
            }
        }
        .accessibilityLabel(strings.isChinese ? "拖动调整面板高度" : "Drag to resize panel height")
    }

    private var resourceBar: some View {
        HStack(spacing: 7) {
            ForEach(Array(resourceItems.enumerated()), id: \.offset) { _, item in
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.label)
                        .font(.system(size: 8.5, weight: .semibold, design: .rounded))
                        .tracking(0.65)
                        .foregroundStyle(theme.textTertiary)
                    Text(item.value)
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(item.tint)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 9)
                .padding(.vertical, 7)
                .background(theme.surfaceElevated.opacity(theme.isDark ? 0.28 : 0.46), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(theme.border.opacity(theme.isDark ? 0.42 : 0.58), lineWidth: 0.6)
                )
            }
        }
        .padding(.horizontal, 15)
        .padding(.bottom, 9)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(resourceAccessibilityLabel)
    }

    private var primarySection: some View {
        VStack(alignment: .leading, spacing: 9) {
            if resolvedPrimaryRuns.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "waveform.path.ecg")
                        .font(.system(size: 23, weight: .light))
                        .foregroundStyle(theme.accent)
                    Text(strings.noExplicitTraining)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(theme.textPrimary)
                    Text(strings.pinHint)
                        .font(.system(size: 10.5, design: .rounded))
                        .foregroundStyle(theme.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 22)
            } else {
                // Use a regular VStack here so the enclosing GeometryReader
                // can observe the complete intrinsic height, including cards
                // that are initially below the ScrollView viewport.
                VStack(spacing: 8) {
                    ForEach(Array(resolvedPrimaryRuns.enumerated()), id: \.element.runID) { index, run in
                        primaryRunCard(run, sequenceNumber: index + 1)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 12)
                .padding(.bottom, 8)
            }
        }
    }

    private func primaryRunCard(_ run: TrainingRunSnapshot, sequenceNumber: Int) -> some View {
        HStack(alignment: .top, spacing: 4) {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(theme.textTertiary)
                .frame(width: 18, height: 28)
                .contentShape(Rectangle())
                .onDrag {
                    NSItemProvider(object: NSString(string: run.runID))
                }
                .accessibilityLabel(strings.dragToReorder)

            RunCardView(
                run: run,
                theme: theme,
                appearance: appearance,
                sequenceNumber: sequenceNumber,
                onOpenDetails: onOpenDetails,
                onInterrupt: onInterrupt,
                onRevealScript: onRevealScript,
                isPinnedObserved: isPinnedObserved(run),
                onUnpin: { onUnpinFromPrimary(run) }
            )
        }
        .onDrop(
            of: [UTType.text.identifier],
            delegate: PrimaryRunDropDelegate(targetID: run.runID, onSwap: onSwapPrimary)
        )
        .accessibilityElement(children: .contain)
    }

    private var observedSection: some View {
        VStack(spacing: 0) {
            Divider().overlay(theme.border.opacity(0.45))
            Button {
                withAnimation(.easeOut(duration: 0.16)) {
                    scrollContentHeight = 0
                    isObservedExpanded.toggle()
                }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: isObservedExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(theme.textTertiary)
                    Image(systemName: "eye")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(theme.textSecondary)
                    Text(observedTitle)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(theme.textPrimary)
                    Spacer(minLength: 6)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 15)

            if isObservedExpanded {
                if resolvedObservedRuns.isEmpty {
                    Text(strings.noObservedRuns)
                        .font(.system(size: 10, design: .rounded))
                        .foregroundStyle(theme.textTertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 40)
                        .padding(.bottom, 9)
                } else {
                    VStack(spacing: 4) {
                        ForEach(resolvedObservedRuns) { run in
                            observedRow(run)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 9)
                }
            }
        }
    }

    private func observedRow(_ run: TrainingRunSnapshot) -> some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            HStack(spacing: 7) {
                Image(systemName: "eye")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(run.name.isEmpty ? strings.unnamedRun : run.name)
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Text(strings.pid(run.pid))
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(theme.textTertiary)
                }
                Spacer(minLength: 3)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(startDurationText(run, now: context.date))
                        .font(.system(size: 8.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                    Text(strings.showCPU + " " + strings.cpuCores(run.cpuPercent))
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(theme.textTertiary)
                }
                Button { onPinToPrimary(run) } label: {
                    Image(systemName: "pin")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(theme.accent)
                        .frame(width: 25, height: 25)
                        .background(theme.surfaceElevated.opacity(0.76), in: Circle())
                        .overlay(Circle().stroke(theme.border.opacity(0.72), lineWidth: 0.7))
                }
                .buttonStyle(.plain)
                .help(strings.pinToPrimary)
                .accessibilityLabel(strings.pinToPrimary)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .background(theme.surfaceElevated.opacity(theme.isDark ? 0.40 : 0.58), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .onTapGesture { onOpenDetails(run) }
            .contextMenu {
                Button(strings.openDetails) { onOpenDetails(run) }
                if canReveal(run) {
                    Button(strings.revealInFinder) { onRevealScript(run) }
                }
                Button(strings.pinToPrimary) { onPinToPrimary(run) }
            }
        }
    }

    private var archiveSection: some View {
        VStack(spacing: 0) {
            Divider().overlay(theme.border.opacity(0.45))
            HStack(spacing: 7) {
                Button {
                    withAnimation(.easeOut(duration: 0.16)) {
                        scrollContentHeight = 0
                        isArchiveExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: isArchiveExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(theme.textTertiary)
                        Image(systemName: "checkmark.circle")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(theme.success)
                        Text(completedTitle)
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(theme.textPrimary)
                        Spacer(minLength: 6)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Button(role: .destructive) {
                    scrollContentHeight = 0
                    isClearArchiveConfirmationPresented = true
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(archivedRuns.isEmpty ? theme.textTertiary : theme.danger)
                        .frame(width: 25, height: 25)
                }
                .buttonStyle(.plain)
                .disabled(archivedRuns.isEmpty)
                .help(strings.clearAllRecords)
                .accessibilityLabel(strings.clearAllRecords)
            }
            .padding(.horizontal, 15)

            if isArchiveExpanded {
                if archivedRuns.isEmpty {
                    Text(strings.archiveEmpty)
                        .font(.system(size: 10, design: .rounded))
                        .foregroundStyle(theme.textTertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 39)
                        .padding(.bottom, 9)
                } else {
                    VStack(spacing: 2) {
                        ForEach(archivedRuns) { run in
                            archiveRow(run)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
                }
            }
        }
    }

    private func archiveRow(_ run: TrainingRunSnapshot) -> some View {
        HStack(spacing: 6) {
            Button { onOpenDetails(run) } label: {
                HStack(spacing: 8) {
                Image(systemName: run.lifecycle == .completed ? "checkmark.circle.fill" : "circle.dashed")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(run.lifecycle == .completed ? theme.success : theme.warning)
                VStack(alignment: .leading, spacing: 3) {
                    Text(run.name.isEmpty ? strings.unnamedRun : run.name)
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    HStack(spacing: 6) {
                        Text(strings.start + " " + TrainBarFormatters.shortTime(run.startedAt))
                        Text(strings.duration + " " + strings.formattedDuration(run.duration(at: run.updatedAt)))
                        Text(strings.end + " " + TrainBarFormatters.shortTime(run.endedAt))
                    }
                    .font(.system(size: 8.2, design: .monospaced))
                    .foregroundStyle(theme.textTertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                }
                Spacer(minLength: 4)
                Text(strings.status(run.lifecycle))
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .foregroundStyle(theme.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            .contentShape(Rectangle())

            Button(role: .destructive) {
                scrollContentHeight = 0
                onRemoveArchivedRun(run)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(theme.danger)
                    .frame(width: 27, height: 27)
                    .background(theme.danger.opacity(theme.isDark ? 0.12 : 0.08), in: Circle())
                    .overlay(Circle().stroke(theme.danger.opacity(0.32), lineWidth: 0.7))
            }
            .buttonStyle(.plain)
            .help(strings.clear)
            .accessibilityLabel(strings.clear)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(theme.surfaceElevated.opacity(theme.isDark ? 0.24 : 0.46), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(theme.border.opacity(theme.isDark ? 0.40 : 0.58), lineWidth: 0.6)
        )
        .contextMenu {
            Button(strings.openDetails) { onOpenDetails(run) }
            if canReveal(run) {
                Button(strings.revealInFinder) { onRevealScript(run) }
            }
        }
        .accessibilityLabel(archiveAccessibilityLabel(for: run))
    }

    private var summaryText: String {
        strings.summary(activeCount: activeCount, totalCount: displayRuns.count)
    }

    private var observedTitle: String {
        strings.observedSection + " " + String(resolvedObservedRuns.count)
    }

    private var completedTitle: String {
        strings.completedTasks + " " + String(archivedRuns.count)
    }

    private var clearArchiveConfirmationTitle: String {
        strings.isChinese ? "确定要清除所有完成记录吗？" : "Clear all completed records?"
    }

    private var clearArchiveConfirmationMessage: String {
        strings.isChinese ? "此操作无法撤销。" : "This action cannot be undone."
    }

    private var resourceAccessibilityLabel: String {
        let values = resourceItems.map { "\($0.label) \($0.value)" }.joined(separator: ", ")
        return strings.isChinese ? "资源：\(values)" : "Resources: \(values)"
    }

    private func archiveAccessibilityLabel(for run: TrainingRunSnapshot) -> String {
        let name = run.name.isEmpty ? strings.unnamedRun : run.name
        return strings.isChinese ? "打开完成任务 \(name) 的详情" : "Open details for completed run \(name)"
    }

    private func startDurationText(_ run: TrainingRunSnapshot, now: Date) -> String {
        strings.start + " " + TrainBarFormatters.shortTime(run.startedAt)
            + " · " + strings.duration + " " + strings.formattedDuration(run.duration(at: now))
    }

    private func isObservedCandidate(_ run: TrainingRunSnapshot) -> Bool {
        run.evidence == .process
    }

    private func isPinnedObserved(_ run: TrainingRunSnapshot) -> Bool {
        isObservedCandidate(run)
    }

    private func isActive(_ run: TrainingRunSnapshot) -> Bool {
        [.running, .stalled, .observed].contains(run.lifecycle)
    }

    private func canReveal(_ run: TrainingRunSnapshot) -> Bool {
        if let script = run.script, !script.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        return run.workingDirectory != nil || run.logDirectory != nil
    }

    private func thermalStateTint(_ state: SystemThermalState?) -> Color {
        switch state {
        case .nominal: theme.success
        case .fair: theme.warning
        case .serious, .critical: theme.danger
        case nil: theme.textTertiary
        }
    }
}

private struct MenuScrollContentHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

@MainActor
private struct PopoverWindowSizer: NSViewRepresentable {
    let contentSize: CGSize
    let minimumContentHeight: CGFloat
    let maximumContentHeight: CGFloat
    let onUserResize: (CGFloat) -> Void

    func makeNSView(context: Context) -> WindowSizeView {
        let view = WindowSizeView()
        view.targetContentSize = contentSize
        view.minimumContentHeight = minimumContentHeight
        view.maximumContentHeight = maximumContentHeight
        view.onUserResize = onUserResize
        return view
    }

    func updateNSView(_ nsView: WindowSizeView, context: Context) {
        nsView.targetContentSize = contentSize
        nsView.minimumContentHeight = minimumContentHeight
        nsView.maximumContentHeight = maximumContentHeight
        nsView.onUserResize = onUserResize
        nsView.configureWindowIfNeeded()
        nsView.resizeWindowIfNeeded()
    }

    @MainActor
    final class WindowSizeView: NSView {
        var targetContentSize: CGSize = .zero
        var minimumContentHeight: CGFloat = 160
        var maximumContentHeight: CGFloat = 720
        var onUserResize: ((CGFloat) -> Void)?

        private var didUserResize = false

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            if let oldWindow = window {
                NotificationCenter.default.removeObserver(
                    self,
                    name: NSWindow.didEndLiveResizeNotification,
                    object: oldWindow
                )
            }
            super.viewWillMove(toWindow: newWindow)
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            configureWindowIfNeeded()
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(windowDidEndLiveResize(_:)),
                name: NSWindow.didEndLiveResizeNotification,
                object: window
            )

            DispatchQueue.main.async { [weak self] in
                self?.resizeWindowIfNeeded()
            }
        }

        @objc private func windowDidEndLiveResize(_ notification: Notification) {
            guard let window,
                  let observedWindow = notification.object as? NSWindow,
                  observedWindow === window
            else { return }
            // `didEndLiveResize` is emitted for the user's edge drag. Do not
            // let later SwiftUI content measurements overwrite this size; the
            // callback also changes the ScrollView viewport.
            didUserResize = true
            let height = window.contentRect(forFrameRect: window.frame).height
            onUserResize?(height)
        }

        func configureWindowIfNeeded() {
            guard let window else { return }

            // MenuBarExtra's transient borderless window is normally not
            // resizable. Add the AppKit mask and constrain only its height;
            // keeping min/max content widths equal preserves the 390pt menu
            // width while exposing the standard edge resize hit targets.
            window.styleMask.insert(.resizable)
            let visibleHeight = window.screen?.visibleFrame.height
                ?? NSScreen.main?.visibleFrame.height
                ?? maximumContentHeight
            let boundedMaximum = max(
                minimumContentHeight,
                min(maximumContentHeight, visibleHeight)
            )
            window.contentMinSize = CGSize(width: targetContentSize.width, height: minimumContentHeight)
            window.contentMaxSize = CGSize(width: targetContentSize.width, height: boundedMaximum)
        }

        func resizeWindowIfNeeded() {
            guard let window, targetContentSize.width > 0, targetContentSize.height > 0 else { return }
            configureWindowIfNeeded()

            // A live resize is authoritative. The SwiftUI preference stream
            // can continue changing while rows are measured, so skip all
            // programmatic sizing after the first completed user drag.
            guard !didUserResize else { return }

            let visibleHeight = window.screen?.visibleFrame.height
                ?? NSScreen.main?.visibleFrame.height
                ?? maximumContentHeight
            let boundedHeight = min(
                max(targetContentSize.height, minimumContentHeight),
                min(maximumContentHeight, visibleHeight)
            )
            let boundedTarget = CGSize(width: targetContentSize.width, height: boundedHeight)
            let currentContentSize = window.contentRect(forFrameRect: window.frame).size
            guard abs(currentContentSize.width - boundedTarget.width) > 0.5
                    || abs(currentContentSize.height - boundedTarget.height) > 0.5
            else { return }

            // Preserve the top edge so a menu-bar popover grows downward or
            // shrinks upward without appearing to jump away from its anchor.
            let topEdge = window.frame.maxY
            window.setContentSize(boundedTarget)
            var frame = window.frame
            frame.origin.y = topEdge - frame.height
            window.setFrame(frame, display: true, animate: false)
        }

    }
}

private struct PrimaryRunDropDelegate: DropDelegate {
    let targetID: String
    let onSwap: (String, String) -> Void

    func performDrop(info: DropInfo) -> Bool {
        guard let provider = info.itemProviders(for: [UTType.text]).first else { return false }
        provider.loadDataRepresentation(forTypeIdentifier: UTType.text.identifier) { data, _ in
            guard let data,
                  let sourceID = String(data: data, encoding: .utf8),
                  !sourceID.isEmpty,
                  sourceID != targetID
            else { return }
            DispatchQueue.main.async {
                onSwap(sourceID, targetID)
            }
        }
        return true
    }
}
