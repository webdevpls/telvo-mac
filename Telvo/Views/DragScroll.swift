import AppKit
import SwiftUI

/// Estado de uma rolagem horizontal (fileiras e chips): acha o NSScrollView por baixo do
/// ScrollView do SwiftUI, sabe se dá para rolar para cada lado e rola por arrasto ou pelas setas.
@MainActor
@Observable
final class HScrollState {
    private(set) var canLeft = false
    private(set) var canRight = false
    private(set) var dragging = false
    @ObservationIgnored private weak var scrollView: NSScrollView?
    @ObservationIgnored private var tokens: [Any] = []

    func attach(_ sv: NSScrollView?) {
        guard let sv, sv !== scrollView else { return }
        for t in tokens { NotificationCenter.default.removeObserver(t) }
        scrollView = sv
        sv.contentView.postsBoundsChangedNotifications = true
        sv.documentView?.postsFrameChangedNotifications = true
        let onChange: @Sendable (Notification) -> Void = { [weak self] _ in MainActor.assumeIsolated { self?.update() } }
        DragScrollMonitor.shared.register(sv, state: self)
        tokens = [
            NotificationCenter.default.addObserver(forName: NSView.boundsDidChangeNotification, object: sv.contentView, queue: .main, using: onChange),
            NotificationCenter.default.addObserver(forName: NSView.frameDidChangeNotification, object: sv.documentView, queue: .main, using: onChange),
            NotificationCenter.default.addObserver(forName: NSView.frameDidChangeNotification, object: sv, queue: .main, using: onChange),
        ]
        update()
    }

    private var maxX: CGFloat {
        guard let sv = scrollView, let doc = sv.documentView else { return 0 }
        return max(doc.frame.width - sv.contentView.bounds.width, 0)
    }

    func update() {
        guard let sv = scrollView else { return }
        let x = sv.contentView.bounds.origin.x
        let l = x > 2, r = x < maxX - 2
        if l != canLeft { canLeft = l }
        if r != canRight { canRight = r }
    }

    func scroll(to x: CGFloat, animated: Bool, duration: Double = 0.45) {
        guard let sv = scrollView else { return }
        let target = NSPoint(x: min(max(x, 0), maxX), y: sv.contentView.bounds.origin.y)
        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = duration
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                sv.contentView.animator().setBoundsOrigin(target)
            } completionHandler: {
                MainActor.assumeIsolated {
                    sv.reflectScrolledClipView(sv.contentView)
                    self.update()
                }
            }
        } else {
            sv.contentView.scroll(to: target)
            sv.reflectScrolledClipView(sv.contentView)
        }
    }

    /// Setas ‹ ›: uma "página" (80% da largura visível).
    func page(_ dir: Int) {
        guard let sv = scrollView else { return }
        scroll(to: sv.contentView.bounds.origin.x + CGFloat(dir) * sv.contentView.bounds.width * 0.8, animated: true)
    }

    var offset: CGFloat { scrollView?.contentView.bounds.origin.x ?? 0 }

    fileprivate func setDragging(_ on: Bool) { if dragging != on { dragging = on } }
}

/// Segurar e arrastar com o mouse rola as fileiras e as barras de chips (como num app touch).
/// Feito no AppKit, com um monitor de eventos da janela: funciona por cima de qualquer card ou
/// botão, sem depender da ordem dos gestos do SwiftUI. Até 6 pt é clique; passou disso é arrasto
/// e o clique do card não dispara ao soltar. A roda vertical continua rolando a página.
@MainActor
final class DragScrollMonitor {
    static let shared = DragScrollMonitor()

    private struct Entry { weak var view: NSScrollView?; weak var state: HScrollState? }
    private var entries: [Entry] = []
    private var monitor: Any?
    private var target: Entry?
    private var downPoint: NSPoint = .zero
    private var startOffset: CGFloat = 0
    private var active = false
    private var samples: [(t: TimeInterval, x: CGFloat)] = []

    func register(_ view: NSScrollView, state: HScrollState) {
        entries.removeAll { $0.view == nil || $0.view === view }
        entries.append(Entry(view: view, state: state))
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp, .mouseMoved]) { [weak self] e in
            // O monitor local sempre roda na main thread.
            nonisolated(unsafe) let event = e
            let action = MainActor.assumeIsolated { self?.handle(event) ?? .pass }
            switch action {
            case .pass: return e
            case .swallow: return nil
            case .cancelClick:
                // Solta "fora da janela": o botão do card cancela o clique em vez de abrir.
                return NSEvent.mouseEvent(with: .leftMouseUp, location: NSPoint(x: -10_000, y: -10_000),
                                          modifierFlags: e.modifierFlags, timestamp: e.timestamp,
                                          windowNumber: e.windowNumber, context: nil, eventNumber: e.eventNumber,
                                          clickCount: e.clickCount, pressure: 0) ?? e
            }
        }
    }

    private func entry(at e: NSEvent) -> Entry? {
        guard let window = e.window else { return nil }
        // A fileira mais interna sob o mouse (as fileiras não se sobrepõem).
        return entries.last { en in
            guard let v = en.view, v.window === window, !v.isHiddenOrHasHiddenAncestor else { return false }
            let p = v.convert(e.locationInWindow, from: nil)
            guard v.bounds.contains(p), let doc = v.documentView else { return false }
            return doc.frame.width > v.contentView.bounds.width + 1
        }
    }

    private enum Action: Sendable { case pass, swallow, cancelClick }

    private func handle(_ e: NSEvent) -> Action {
        switch e.type {
        case .mouseMoved:
            if !active { if entry(at: e) != nil { NSCursor.openHand.set() } }
            return .pass
        case .leftMouseDown:
            target = entry(at: e)
            active = false
            downPoint = e.locationInWindow
            startOffset = target?.state?.offset ?? 0
            samples = [(e.timestamp, e.locationInWindow.x)]
            return .pass
        case .leftMouseDragged:
            guard let state = target?.state else { return .pass }
            let dx = e.locationInWindow.x - downPoint.x
            let dy = e.locationInWindow.y - downPoint.y
            if !active {
                guard abs(dx) > 6, abs(dx) > abs(dy) else { return .pass }
                active = true
                state.setDragging(true)
            }
            NSCursor.closedHand.set()
            samples.append((e.timestamp, e.locationInWindow.x))
            if samples.count > 6 { samples.removeFirst() }
            state.scroll(to: startOffset - dx, animated: false)
            return .swallow // arrastando: o card por baixo não recebe o movimento
        case .leftMouseUp:
            defer { target = nil; active = false }
            guard active, let state = target?.state else { return .pass }
            // Inércia curta: velocidade dos últimos eventos.
            if let first = samples.first, let last = samples.last, last.t > first.t {
                let v = (last.x - first.x) / CGFloat(last.t - first.t) // pt/s
                if abs(v) > 200 { state.scroll(to: state.offset - v * 0.25, animated: true, duration: 0.5) }
            }
            DispatchQueue.main.async { state.setDragging(false) }
            NSCursor.openHand.set()
            return .cancelClick
        default:
            return .pass
        }
    }
}

/// Acha o NSScrollView que envolve o conteúdo. Procura de novo sempre que a view entra numa
/// janela ou muda de lugar: no Início as fileiras são criadas antes de estarem na janela, e uma
/// busca só no makeNSView não achava nada (sem arrasto e sem setas).
private final class ScrollViewProbe: NSView {
    var state: HScrollState?

    private func probe() {
        guard window != nil, let state else { return }
        // A rolagem horizontal mais próxima (pula uma vertical, se houver no meio).
        var v: NSView? = superview
        while let cur = v {
            if let sv = cur as? NSScrollView, (sv.documentView?.frame.width ?? 0) > 0 {
                state.attach(sv)
                return
            }
            v = cur.superview
        }
    }

    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); DispatchQueue.main.async { [weak self] in self?.probe() } }
    override func viewDidMoveToSuperview() { super.viewDidMoveToSuperview(); DispatchQueue.main.async { [weak self] in self?.probe() } }
    override func layout() { super.layout(); probe() }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

private struct ScrollViewFinder: NSViewRepresentable {
    let state: HScrollState

    func makeNSView(context: Context) -> NSView {
        let v = ScrollViewProbe()
        v.state = state
        return v
    }

    func updateNSView(_ v: NSView, context: Context) {
        (v as? ScrollViewProbe)?.state = state
        v.needsLayout = true
    }
}

extension View {
    /// Segurar e arrastar com o mouse rola o ScrollView horizontal (com inércia), cursor de mão.
    /// Vai no conteúdo de dentro do ScrollView(.horizontal).
    func dragToScroll(_ state: HScrollState) -> some View {
        self
            .background(ScrollViewFinder(state: state))
            .onContinuousHover { phase in
                switch phase {
                case .active: (state.dragging ? NSCursor.closedHand : NSCursor.openHand).set()
                case .ended: NSCursor.arrow.set()
                }
            }
    }

    /// Fade de alfa nas bordas onde dá para rolar (sem pintar cor nenhuma).
    func edgeFade(_ state: HScrollState, width: CGFloat = 60, vertical: CGFloat = 0) -> some View {
        mask {
            HStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: state.canLeft ? width : 0)
                Rectangle()
                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: state.canRight ? width : 0)
            }
            .padding(.vertical, -vertical)
            .animation(.easeOut(duration: 0.2), value: state.canLeft)
            .animation(.easeOut(duration: 0.2), value: state.canRight)
        }
    }
}
