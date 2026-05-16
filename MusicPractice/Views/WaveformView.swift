import SwiftUI

private let minZoomLevel: CGFloat = 1.0
private let maxZoomLevel: CGFloat = 50.0

struct WaveformView: View {
    @ObservedObject var waveformData: WaveformData
    let totalFrames: Int64
    let currentFrame: Int64
    @Binding var selections: [Selection]
    let activeSelectionId: UUID?

    var onCreateSelection: ((_ startFrame: Int64, _ endFrame: Int64) -> Void)?
    var onDeleteSelection: ((_ selection: Selection) -> Void)?
    var onSeek: ((_ frame: Int64) -> Void)?

    @State private var dragStart: CGFloat?
    @State private var dragEnd: CGFloat?
    @State private var zoomLevel: CGFloat = 1.0
    @State private var scrollOffset: CGFloat = 0
    @State private var draggingHandle: HandleDragInfo?

    private let waveformHeight: CGFloat = 200
    private let handleHeight: CGFloat = 24
    private let handleHitWidth: CGFloat = 12

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { geometry in
                let baseWidth = geometry.size.width
                let width = baseWidth * zoomLevel
                let height = geometry.size.height - handleHeight
                let activeBins = waveformData.binsForZoom(zoomLevel, baseWidth: baseWidth)

                ScrollView(.horizontal, showsIndicators: true) {
                    VStack(spacing: 0) {
                        SelectionHandlesBar(
                            selections: $selections,
                            totalFrames: totalFrames,
                            activeSelectionId: activeSelectionId,
                            contentWidth: width,
                            onDeleteSelection: onDeleteSelection
                        )
                        .frame(height: handleHeight)

                        ZStack(alignment: .leading) {
                            WaveformCanvas(bins: activeBins, width: width, height: height)

                            SelectionRegionsWithHandles(
                                selections: $selections,
                                activeSelectionId: activeSelectionId,
                                totalFrames: totalFrames,
                                width: width,
                                height: height
                            )

                            DragSelectionOverlay(
                                dragStart: dragStart,
                                dragEnd: dragEnd,
                                height: height
                            )

                            PlayheadLine(
                                currentFrame: currentFrame,
                                totalFrames: totalFrames,
                                width: width,
                                height: height
                            )
                        }
                        .frame(width: width, height: height)
                        .contentShape(Rectangle())
                        .onTapGesture { location in
                            let frame = frameForX(location.x, width: width)
                            onSeek?(frame)
                        }
                        .simultaneousGesture(createSelectionGesture(width: width))
                    }
                }
                .overlay(
                    ScrollZoomView(onZoom: { delta in
                        zoomLevel = min(maxZoomLevel, max(minZoomLevel, zoomLevel * (1.0 + delta)))
                    })
                )
            }
            .frame(height: waveformHeight + handleHeight)

            ZoomControls(zoomLevel: $zoomLevel)
                .padding(.top, 4)
        }
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(8)
    }

    private func createSelectionGesture(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { value in
                if dragStart == nil && draggingHandle == nil {
                    let startFrame = frameForX(value.startLocation.x, width: width)
                    if let edgeInfo = nearestSelectionEdge(frame: startFrame, width: width) {
                        draggingHandle = edgeInfo
                        return
                    }
                    dragStart = value.startLocation.x
                }

                if draggingHandle != nil {
                    let currentFrame = frameForX(value.location.x, width: width)
                    moveSelectionEdge(handle: draggingHandle!, toFrame: currentFrame)
                } else {
                    dragEnd = value.location.x
                }
            }
            .onEnded { _ in
                if draggingHandle != nil {
                    draggingHandle = nil
                    return
                }
                guard let start = dragStart, let end = dragEnd else {
                    dragStart = nil
                    dragEnd = nil
                    return
                }
                let startFrame = frameForX(min(start, end), width: width)
                let endFrame = frameForX(max(start, end), width: width)
                if endFrame - startFrame > 100 {
                    onCreateSelection?(startFrame, endFrame)
                }
                dragStart = nil
                dragEnd = nil
            }
    }

    private func nearestSelectionEdge(frame: Int64, width: CGFloat) -> HandleDragInfo? {
        let threshold = frameForX(handleHitWidth, width: width)
        for sel in selections {
            if abs(frame - sel.startFrame) < threshold {
                return HandleDragInfo(selectionId: sel.id, edge: .start)
            }
            if abs(frame - sel.endFrame) < threshold {
                return HandleDragInfo(selectionId: sel.id, edge: .end)
            }
        }
        return nil
    }

    private func moveSelectionEdge(handle: HandleDragInfo, toFrame frame: Int64) {
        guard let index = selections.firstIndex(where: { $0.id == handle.selectionId }) else { return }
        let clamped = max(0, min(frame, Int64(totalFrames)))
        switch handle.edge {
        case .start:
            if clamped < selections[index].endFrame - 100 {
                selections[index].startFrame = clamped
            }
        case .end:
            if clamped > selections[index].startFrame + 100 {
                selections[index].endFrame = clamped
            }
        }
    }

    private func frameForX(_ x: CGFloat, width: CGFloat) -> Int64 {
        guard width > 0 else { return 0 }
        let fraction = max(0, min(1, x / width))
        return Int64(fraction * Double(totalFrames))
    }
}

// MARK: - Sub-views

struct WaveformCanvas: View {
    let bins: [WaveformBin]
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        Canvas { context, size in
            guard !bins.isEmpty else { return }

            let midY = size.height / 2
            let binWidth = size.width / CGFloat(bins.count)

            // Determine visible bin range from the clip rect
            let clip = context.clipBoundingRect
            let startBin = max(0, Int(floor(clip.minX / binWidth)) - 1)
            let endBin = min(bins.count, Int(ceil(clip.maxX / binWidth)) + 1)

            for index in startBin..<endBin {
                let bin = bins[index]
                let x = CGFloat(index) * binWidth
                let topY = midY - midY * CGFloat(bin.maxAmplitude)
                let bottomY = midY - midY * CGFloat(bin.minAmplitude)

                let rect = CGRect(
                    x: x,
                    y: topY,
                    width: max(1, binWidth - 0.5),
                    height: max(1, bottomY - topY)
                )

                context.fill(
                    Path(rect),
                    with: .color(.accentColor.opacity(0.7))
                )
            }

            let centerLine = Path { path in
                path.move(to: CGPoint(x: 0, y: midY))
                path.addLine(to: CGPoint(x: size.width, y: midY))
            }
            context.stroke(centerLine, with: .color(.secondary.opacity(0.3)), lineWidth: 0.5)
        }
        .frame(width: width, height: height)
    }
}

struct HandleDragInfo {
    let selectionId: UUID
    let edge: SelectionEdge
}

enum SelectionEdge {
    case start, end
}

struct SelectionRegionsWithHandles: View {
    @Binding var selections: [Selection]
    let activeSelectionId: UUID?
    let totalFrames: Int64
    let width: CGFloat
    let height: CGFloat

    private let edgeHitWidth: CGFloat = 10

    var body: some View {
        ForEach($selections) { $selection in
            let isActive = selection.id == activeSelectionId
            let startX = xForFrame(selection.startFrame)
            let endX = xForFrame(selection.endFrame)
            let regionWidth = max(1, endX - startX)

            // Selection fill region
            Rectangle()
                .fill(isActive
                    ? Color.blue.opacity(0.2)
                    : Color.clear
                )
                .overlay(
                    Rectangle()
                        .stroke(isActive ? Color.blue : Color.orange, lineWidth: isActive ? 2 : 1)
                )
                .frame(width: regionWidth, height: height)
                .offset(x: startX)
                .allowsHitTesting(false)

            // Left edge drag handle
            EdgeHandle(
                isActive: isActive,
                height: height,
                onDrag: { delta in
                    let newFrame = clampFrame(selection.startFrame + framesDelta(delta))
                    if newFrame < selection.endFrame - 100 {
                        selection.startFrame = newFrame
                    }
                }
            )
            .offset(x: startX - edgeHitWidth / 2)

            // Right edge drag handle
            EdgeHandle(
                isActive: isActive,
                height: height,
                onDrag: { delta in
                    let newFrame = clampFrame(selection.endFrame + framesDelta(delta))
                    if newFrame > selection.startFrame + 100 {
                        selection.endFrame = newFrame
                    }
                }
            )
            .offset(x: endX - edgeHitWidth / 2)
        }
    }

    private func xForFrame(_ frame: Int64) -> CGFloat {
        guard totalFrames > 0 else { return 0 }
        return CGFloat(Double(frame) / Double(totalFrames)) * width
    }

    private func framesDelta(_ pixelDelta: CGFloat) -> Int64 {
        guard width > 0 else { return 0 }
        return Int64(Double(pixelDelta) / Double(width) * Double(totalFrames))
    }

    private func clampFrame(_ frame: Int64) -> Int64 {
        max(0, min(frame, totalFrames))
    }
}

struct EdgeHandle: View {
    let isActive: Bool
    let height: CGFloat
    let onDrag: (_ pixelDelta: CGFloat) -> Void

    private let hitWidth: CGFloat = 10

    var body: some View {
        Rectangle()
            .fill(Color.clear)
            .frame(width: hitWidth, height: height)
            .contentShape(Rectangle())
            .cursor(.resizeLeftRight)
            .gesture(
                DragGesture()
                    .onChanged { value in
                        onDrag(value.translation.width)
                    }
            )
            .overlay(
                Rectangle()
                    .fill(isActive ? Color.blue : Color.orange)
                    .frame(width: 3, height: height)
            )
    }
}

// NSCursor helper for resize cursor
extension View {
    func cursor(_ cursor: NSCursor) -> some View {
        onHover { hovering in
            if hovering {
                cursor.push()
            } else {
                NSCursor.pop()
            }
        }
    }
}

struct DragSelectionOverlay: View {
    let dragStart: CGFloat?
    let dragEnd: CGFloat?
    let height: CGFloat

    var body: some View {
        if let start = dragStart, let end = dragEnd {
            let minX = min(start, end)
            let maxX = max(start, end)
            Rectangle()
                .fill(Color.green.opacity(0.2))
                .stroke(Color.green, lineWidth: 2)
                .frame(width: maxX - minX, height: height)
                .offset(x: minX)
        }
    }
}

struct PlayheadLine: View {
    let currentFrame: Int64
    let totalFrames: Int64
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        let x = xForFrame(currentFrame)
        Rectangle()
            .fill(Color.red)
            .frame(width: 2, height: height)
            .offset(x: x)
    }

    private func xForFrame(_ frame: Int64) -> CGFloat {
        guard totalFrames > 0 else { return 0 }
        return CGFloat(Double(frame) / Double(totalFrames)) * width
    }
}

struct SelectionHandlesBar: View {
    @Binding var selections: [Selection]
    let totalFrames: Int64
    let activeSelectionId: UUID?
    let contentWidth: CGFloat
    var onDeleteSelection: ((_ selection: Selection) -> Void)?

    @State private var hoveredSelectionId: UUID?

    var body: some View {
        Canvas { _, _ in }
            .frame(width: contentWidth)
            .overlay {
                ForEach($selections) { $selection in
                    let isActive = selection.id == activeSelectionId
                    let isHovered = selection.id == hoveredSelectionId
                    let startX = xForFrame(selection.startFrame)
                    let endX = xForFrame(selection.endFrame)

                    // Connection line
                    Rectangle()
                        .fill(isActive ? Color.blue : Color.orange)
                        .frame(width: max(0, endX - startX), height: 2)
                        .position(x: (startX + endX) / 2, y: 10)
                        .allowsHitTesting(false)

                    // Hover detection region
                    Rectangle()
                        .fill(Color.clear)
                        .frame(width: max(20, endX - startX + 20), height: 24)
                        .position(x: (startX + endX) / 2, y: 12)
                        .contentShape(Rectangle())
                        .onHover { hovering in
                            hoveredSelectionId = hovering ? selection.id : nil
                        }

                    // Start handle (draggable triangle)
                    DraggableHandle(color: isActive ? .blue : .orange)
                        .position(x: startX, y: 10)
                        .gesture(
                            DragGesture()
                                .onChanged { value in
                                    let newFrame = frameForX(startX + value.translation.width)
                                    let clamped = max(0, min(newFrame, selection.endFrame - 100))
                                    selection.startFrame = clamped
                                }
                        )

                    // End handle (draggable triangle)
                    DraggableHandle(color: isActive ? .blue : .orange)
                        .position(x: endX, y: 10)
                        .gesture(
                            DragGesture()
                                .onChanged { value in
                                    let newFrame = frameForX(endX + value.translation.width)
                                    let clamped = min(totalFrames, max(newFrame, selection.startFrame + 100))
                                    selection.endFrame = clamped
                                }
                        )

                    // Trash icon on hover
                    if isHovered {
                        let trashX = min(endX + 18, contentWidth - 10)
                        Button {
                            onDeleteSelection?(selection)
                        } label: {
                            Image(systemName: "trash.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(.red.opacity(0.8))
                        }
                        .buttonStyle(.plain)
                        .position(x: trashX, y: 10)
                        .transition(.opacity)
                    }
                }
            }
            .animation(.easeInOut(duration: 0.15), value: hoveredSelectionId)
    }

    private func xForFrame(_ frame: Int64) -> CGFloat {
        guard totalFrames > 0 else { return 0 }
        return CGFloat(Double(frame) / Double(totalFrames)) * contentWidth
    }

    private func frameForX(_ x: CGFloat) -> Int64 {
        guard contentWidth > 0 else { return 0 }
        let fraction = max(0, min(1, x / contentWidth))
        return Int64(fraction * Double(totalFrames))
    }
}

struct DraggableHandle: View {
    let color: Color

    var body: some View {
        TriangleDown()
            .fill(color)
            .frame(width: 14, height: 14)
            .cursor(.resizeLeftRight)
    }
}

struct TriangleDown: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}

struct SelectionHandle: View {
    let color: Color

    var body: some View {
        Rectangle()
            .fill(color)
            .frame(width: 8, height: 20)
    }
}

struct ZoomControls: View {
    @Binding var zoomLevel: CGFloat

    var body: some View {
        HStack {
            Spacer()
            Button {
                zoomLevel = max(minZoomLevel, zoomLevel / 1.5)
            } label: {
                Image(systemName: "minus.magnifyingglass")
            }
            .disabled(zoomLevel <= minZoomLevel)

            Text("\(Int(zoomLevel * 100))%")
                .font(.caption)
                .monospacedDigit()
                .frame(width: 48)

            Button {
                zoomLevel = min(maxZoomLevel, zoomLevel * 1.5)
            } label: {
                Image(systemName: "plus.magnifyingglass")
            }
            .disabled(zoomLevel >= maxZoomLevel)
        }
    }
}

// MARK: - Scroll zoom (click-transparent, captures scroll wheel events via event monitor)

struct ScrollZoomView: NSViewRepresentable {
    let onZoom: (CGFloat) -> Void

    func makeNSView(context: Context) -> ScrollZoomNSView {
        let view = ScrollZoomNSView()
        view.onZoom = onZoom
        return view
    }

    func updateNSView(_ nsView: ScrollZoomNSView, context: Context) {
        nsView.onZoom = onZoom
    }
}

final class ScrollZoomNSView: NSView {
    var onZoom: ((CGFloat) -> Void)?

    private var scrollMonitor: Any?
    private var frameObserver: NSObjectProtocol?
    private weak var parentScrollView: NSScrollView?

    // Tracks whether the current gesture started with Cmd (for momentum pass-through)
    private var currentGestureIsCmd = false

    // Pending scroll correction after zoom, applied when layout updates content width
    private var pendingAnchor: (mouseXInContent: CGFloat, oldContentWidth: CGFloat, mouseXInViewport: CGFloat)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            installMonitor()
        } else {
            removeMonitor()
            removeFrameObserver()
            parentScrollView = nil
        }
    }

    override func removeFromSuperview() {
        removeMonitor()
        removeFrameObserver()
        super.removeFromSuperview()
    }

    deinit {
        removeMonitor()
        removeFrameObserver()
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        return nil
    }

    // MARK: - Parent scroll view discovery + observation

    private func resolveParentScrollView(from event: NSEvent) {
        guard let window = self.window,
              let contentView = window.contentView else { return }
        // Hit-test at the event location; our hitTest returns nil so it
        // falls through to the scroll content underneath
        let hitView = contentView.hitTest(event.locationInWindow)
        guard let sv = hitView?.enclosingScrollView else { return }
        parentScrollView = sv
        observeDocumentFrame(sv)
    }

    private func observeDocumentFrame(_ scrollView: NSScrollView) {
        removeFrameObserver()
        guard let docView = scrollView.documentView else { return }
        docView.postsFrameChangedNotifications = true
        frameObserver = NotificationCenter.default.addObserver(
            forName: NSView.frameDidChangeNotification,
            object: docView,
            queue: .main
        ) { [weak self] _ in
            self?.applyPendingScrollAdjustment()
        }
    }

    private func removeFrameObserver() {
        if let observer = frameObserver {
            NotificationCenter.default.removeObserver(observer)
            frameObserver = nil
        }
    }

    private func applyPendingScrollAdjustment() {
        guard let anchor = pendingAnchor,
              let sv = parentScrollView,
              let docView = sv.documentView else { return }

        let newContentWidth = docView.frame.width

        // Only apply when content width actually changed from the pre-zoom width
        guard newContentWidth != anchor.oldContentWidth else { return }
        pendingAnchor = nil

        let anchorFraction = anchor.oldContentWidth > 0 ? anchor.mouseXInContent / anchor.oldContentWidth : 0
        let newOffset = anchorFraction * newContentWidth - anchor.mouseXInViewport
        let maxOffset = max(0, newContentWidth - sv.contentView.bounds.width)
        let clampedOffset = max(0, min(newOffset, maxOffset))
        sv.contentView.scroll(to: NSPoint(x: clampedOffset, y: 0))
        sv.reflectScrolledClipView(sv.contentView)
    }

    // MARK: - Event monitor

    private func installMonitor() {
        guard scrollMonitor == nil else { return }
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self = self, self.window != nil else { return event }

            let locationInWindow = event.locationInWindow
            let locationInView = self.convert(locationInWindow, from: nil)
            guard self.bounds.contains(locationInView) else { return event }

            // Only intercept precise (trackpad) scrolling
            guard event.hasPreciseScrollingDeltas else { return event }

            // Track gesture lifecycle for momentum handling
            if event.phase == .began {
                self.currentGestureIsCmd = event.modifierFlags.contains(.command)
            }

            // Momentum events: pass through only if gesture started with Cmd
            if event.momentumPhase != [] {
                return self.currentGestureIsCmd ? event : nil
            }

            // Cmd held → pass through for horizontal scroll
            if event.modifierFlags.contains(.command) {
                return event
            }

            // Vertical-dominant scroll → zoom
            let deltaY = event.scrollingDeltaY
            let deltaX = event.scrollingDeltaX
            if abs(deltaY) > abs(deltaX) * 1.5 && abs(deltaY) > 0.5 {
                self.handleZoom(delta: deltaY * 0.01, location: locationInView, event: event)
                return nil
            }

            // Horizontal scroll without Cmd → block
            return nil
        }
    }

    private func handleZoom(delta: CGFloat, location: CGPoint, event: NSEvent) {
        // Lazily resolve the scroll view on first zoom event
        if parentScrollView == nil {
            resolveParentScrollView(from: event)
        }

        // Store anchor info from current NSScrollView state before SwiftUI updates
        if let sv = parentScrollView, let docView = sv.documentView {
            let oldOffset = sv.contentView.bounds.origin.x
            let oldContentWidth = docView.frame.width
            let mouseXInViewport = location.x
            let mouseXInContent = oldOffset + mouseXInViewport
            pendingAnchor = (
                mouseXInContent: mouseXInContent,
                oldContentWidth: oldContentWidth,
                mouseXInViewport: mouseXInViewport
            )
        }

        onZoom?(delta)
    }

    private func removeMonitor() {
        if let monitor = scrollMonitor {
            NSEvent.removeMonitor(monitor)
            scrollMonitor = nil
        }
    }
}
