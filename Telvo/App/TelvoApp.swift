import AppKit
import SwiftUI

@main
struct TelvoApp: App {
    @State private var vm = AppModel()

    var body: some Scene {
        WindowGroup("Telvo") {
            RootView()
                .environment(vm)
                .frame(minWidth: 1100, minHeight: 680)
                .preferredColorScheme(.dark)
                .onAppear { KeyMonitor.shared.install(vm) }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1440, height: 860)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Adicionar lista…") { vm.newPlaylist() }.keyboardShortcut("n")
            }
            CommandMenu("Assistir") {
                Button("Início") { vm.goHome() }.keyboardShortcut("0")
                Button("Ao vivo") { vm.openSection(.live) }.keyboardShortcut("1").disabled(vm.current == nil)
                Button("Filmes") { vm.openSection(.movies) }.keyboardShortcut("2").disabled(!vm.hasVod)
                Button("Séries") { vm.openSection(.series) }.keyboardShortcut("3").disabled(!vm.hasVod)
                Button("Minha lista") { vm.go(.myList) }.keyboardShortcut("4").disabled(vm.current == nil)
                Button("Buscar") { vm.openSearch() }.keyboardShortcut("f").disabled(vm.current == nil)
                Divider()
                Button("Trocar de perfil…") { vm.showProfiles = true }.keyboardShortcut("p", modifiers: [.command, .shift])
                if let p = vm.current {
                    Button("Atualizar lista") { vm.refresh(p) }.keyboardShortcut("r").disabled(vm.loading)
                }
                Button("Configurações") { vm.openSettings() }.keyboardShortcut(",")
            }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var vm

    var body: some View {
        ZStack(alignment: .top) {
            GlowBackground()
            if let prompt = vm.resumePrompt {
                ResumeView(prompt: prompt)
            } else if let playback = vm.vodPlayback {
                VodPlayerView(playback: playback)
            } else {
                Group {
                    switch vm.screen {
                    case .hub: HubView()
                    case .settings: SettingsView()
                    case .form(let editing): FormView(editing: editing)
                    case .myList: MyListView()
                    case .search: SearchView()
                    case .category(let section, let id): CategoryView(section: section, id: id)
                    case .section:
                        switch vm.section {
                        case .live: LiveView()
                        case .movies, .series: VodBrowser()
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                if !vm.immersive { TopNav() }
                if let item = vm.detail {
                    DetailView(item: item).transition(.opacity.combined(with: .scale(scale: 0.98)))
                }
            }
            if vm.showProfiles {
                ProfilesView().transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.22), value: vm.detail?.key)
        #if DEBUG
        .task { await debugNavigate() }
        #endif
        .animation(.easeOut(duration: 0.25), value: vm.showProfiles)
        .ignoresSafeArea(edges: .top)
    }
}

#if DEBUG
extension RootView {
    /// Só no Debug: `--args -debugScreen movies|series|live|detail|profiles|mylist|search` para capturas de tela.
    func debugNavigate() async {
        guard let target = UserDefaults.standard.string(forKey: "debugScreen") else { return }
        while vm.current == nil { try? await Task.sleep(nanoseconds: 300_000_000) }
        if target == "profiles" { vm.showProfiles = true; return }
        vm.selectProfile(vm.profiles.first { $0.kids == (target == "kids") } ?? vm.profiles[0])
        if target == "home" || target == "kids" { return }
        if target == "drag" || target == "draghome" {
            // Teste do arrasto: eventos de mouse sintéticos pela fila do app (passam pelo monitor).
            if target == "drag" { vm.openSection(.movies) }
            try? await Task.sleep(nanoseconds: 12_000_000_000)
            guard let w = NSApp.windows.first(where: { $0.isVisible && $0.contentView != nil }) else { return }
            let h = w.contentView!.bounds.height
            for (y, x1, x2) in [(850.0, 1300.0, 500.0), (643.0, 1300.0, 600.0)] {
                func ev(_ t: NSEvent.EventType, _ x: Double) -> NSEvent? {
                    NSEvent.mouseEvent(with: t, location: NSPoint(x: x, y: h - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                       windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
                }
                if let e = ev(.leftMouseDown, x1) { NSApp.postEvent(e, atStart: false) }
                for i in 1...20 {
                    try? await Task.sleep(nanoseconds: 15_000_000)
                    if let e = ev(.leftMouseDragged, x1 + (x2 - x1) * Double(i) / 20) { NSApp.postEvent(e, atStart: false) }
                }
                if let e = ev(.leftMouseUp, x2) { NSApp.postEvent(e, atStart: false) }
                try? await Task.sleep(nanoseconds: 1_500_000_000)
            }
            return
        }
        if target == "playmovie" {
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            if let m = vm.topMovies.first ?? vm.movies.first {
                NSLog("[Telvo] tocando filme %@ -> %@", m.title, String((m.url ?? "").suffix(14)))
                vm.play(m)
            }
            return
        }
        if target == "sidebar", let c = vm.channels.first(where: { $0.logo != nil }) {
            vm.watch(c)
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            vm.channelSidebar = true
            return
        }
        if target == "live" || target == "grid" {
            vm.openSection(.live)
            if target == "grid" { vm.liveTab = .grid }
            return
        }
        if target == "mylist" { vm.go(.myList); return }
        if target == "search" { vm.openSearch(); vm.searchText = UserDefaults.standard.string(forKey: "debugQuery") ?? "a"; return }
        let series = target.contains("series")
        vm.openSection(series ? .series : .movies)
        while (series ? vm.seriesList : vm.movies).isEmpty { try? await Task.sleep(nanoseconds: 300_000_000) }
        if target == "category", let c = vm.movieCategories.first(where: { cat in vm.movies.contains { $0.categoryId == cat.id } }) {
            vm.openCategory(.movies, c.id)
        }
        if target == "detail" || target == "seriesdetail" {
            vm.openDetail((target == "seriesdetail" ? vm.topSeries.first : vm.topMovies.first) ?? vm.movies[0])
        }
    }
}
#endif

/// Atalhos do player em qualquer tela, como nos players nativos do Mac. Enquanto um campo
/// de texto está em edição, só o Esc é interceptado (para sair do campo / voltar).
@MainActor
final class KeyMonitor {
    static let shared = KeyMonitor()
    private var monitor: Any?

    func install(_ vm: AppModel) {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak vm] event in
            guard let vm else { return event }
            // Atalhos com ⌘/⌃/⌥ ficam para o menu.
            if !event.modifierFlags.intersection([.command, .control, .option]).isEmpty { return event }
            let editing = NSApp.keyWindow?.firstResponder is NSTextView
            guard let key = Self.key(for: event) else { return event }
            if key == .escape {
                if editing {
                    NSApp.keyWindow?.makeFirstResponder(nil)
                    return nil
                }
                if vm.keyHandler?(.escape) == true { return nil }
                // Em tela cheia do macOS, o primeiro Esc só sai da tela cheia.
                if NSApp.keyWindow?.styleMask.contains(.fullScreen) == true, vm.vodPlayback != nil || vm.fullscreen {
                    NSApp.keyWindow?.toggleFullScreen(nil)
                }
                vm.back()
                return nil
            }
            if editing { return event }
            return vm.keyHandler?(key) == true ? nil : event
        }
    }

    private static func key(for event: NSEvent) -> AppKey? {
        switch event.keyCode {
        case 126: return .up
        case 125: return .down
        case 123: return .left
        case 124: return .right
        case 49: return .space
        case 36, 76: return .enter
        case 53: return .escape
        default: break
        }
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "f": return .fullscreen
        case "n": return .next
        case "p": return .previous
        case "+", "=": return .volumeUp
        case "-", "_": return .volumeDown
        case "m": return .mute
        case "l": return .channels
        default: return nil
        }
    }
}
