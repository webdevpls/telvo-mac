import AppKit
import SwiftUI

extension C {
    /// Azul forte dos destaques (ícone ativo, selos, brilho do fundo).
    static let accent = Color(hex: 0x3D5AFE)
    static let ink = Color(hex: 0x0A0B10)
    static let panel = Color(hex: 0x10121A)
    static let liveRed = Color(hex: 0xE5383B)
    static let rating = Color(hex: 0x46D369)
    static let accentGradient = LinearGradient(colors: [Color(hex: 0x78ADFF), Color(hex: 0x3D5AFE)],
                                               startPoint: .topLeading, endPoint: .bottomTrailing)
}

/// Fundo escuro com o brilho azul do lado direito.
struct GlowBackground: View {
    var body: some View {
        GeometryReader { g in
            ZStack {
                C.ink
                RadialGradient(
                    colors: [C.accent.opacity(0.32), C.accent.opacity(0.1), .clear],
                    center: UnitPoint(x: 0.92, y: 0.8),
                    startRadius: 0,
                    endRadius: max(g.size.width, g.size.height) * 0.6
                )
                RadialGradient(
                    colors: [Color(hex: 0x1B2A8F).opacity(0.2), .clear],
                    center: UnitPoint(x: 0.2, y: 0.3),
                    startRadius: 0,
                    endRadius: g.size.width * 0.35
                )
            }
        }
        .ignoresSafeArea()
    }
}

// MARK: - Rolagem: a barra do topo ganha fundo quando a página desce

/// Vai no topo do conteúdo de um ScrollView: avisa a barra do topo quando a página rola.
struct ScrollTracker: View {
    @Environment(AppModel.self) private var vm

    var body: some View {
        Color.clear
            .frame(height: 0)
            .onGeometryChange(for: Bool.self) { $0.frame(in: .global).minY < -24 } action: { scrolled in
                if vm.navScrolled != scrolled { vm.navScrolled = scrolled }
            }
    }
}

// MARK: - Barra do topo

enum NavItem: Hashable { case home, live, movies, series, myList }

/// Menu do topo: logo, Início, Ao vivo, Filmes, Séries, Minha lista, busca e o perfil.
struct TopNav: View {
    @Environment(AppModel.self) private var vm
    @State private var profileMenu = false
    @State private var fullScreen = false

    /// Altura total da barra: faixa dos semáforos da janela em cima + a linha do menu.
    static let height: CGFloat = 100

    var body: some View {
        HStack(spacing: 6) {
            Button(action: vm.goHome) {
                // Wordmark do Telvo (PNG no asset catalog), ~30pt de altura.
                TelvoWordmark(height: 28)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.trailing, 26)

            if vm.current != nil {
                link(.home, "Início")
                link(.live, "Ao vivo")
                if vm.hasVod {
                    link(.movies, "Filmes")
                    link(.series, "Séries")
                }
                link(.myList, "Minha lista")
            }
            Spacer(minLength: 16)
            StatusLine().frame(maxWidth: 320, alignment: .trailing)
            if vm.current != nil {
                NavIconButton(icon: "magnifyingglass", active: vm.screen == .search, help: "Buscar (⌘F)") { vm.openSearch() }
            }
            Button { profileMenu.toggle() } label: {
                HStack(spacing: 6) {
                    AvatarView(profile: vm.profile, size: 32)
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).foregroundStyle(.white.opacity(0.7))
                        .rotationEffect(.degrees(profileMenu ? 180 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.leading, 10)
            .help("Perfil: \(vm.profile.name)")
            .popover(isPresented: $profileMenu, arrowEdge: .bottom) { ProfileMenu { profileMenu = false } }
        }
        // Mesma margem do título do hero; a linha fica abaixo dos semáforos da janela.
        .padding(.horizontal, 48)
        // Valores fixos: titlebar (28) + 22 de respiro; o conteúdo (36) fica centrado em y ≈ 68.
        // Só a barra desce: o hero continua por trás até o topo da janela.
        .frame(height: 36)
        .padding(.top, fullScreen ? 16 : 50)
        .padding(.bottom, 14)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didEnterFullScreenNotification)) { _ in fullScreen = true }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didExitFullScreenNotification)) { _ in fullScreen = false }
        .background {
            ZStack {
                LinearGradient(colors: [.black.opacity(0.7), .clear], startPoint: .top, endPoint: .bottom)
                    .opacity(vm.navScrolled ? 0 : 1)
                Rectangle().fill(.ultraThinMaterial).overlay(C.ink.opacity(0.55))
                    .overlay(alignment: .bottom) { Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1) }
                    .opacity(vm.navScrolled ? 1 : 0)
            }
            .animation(.easeOut(duration: 0.25), value: vm.navScrolled)
        }
    }

    private var active: NavItem? {
        switch vm.screen {
        case .hub: return .home
        case .myList: return .myList
        case .category(let s, _):
            return s == .live ? .live : (s == .movies ? .movies : .series)
        case .section:
            switch vm.section {
            case .live: return .live
            case .movies: return .movies
            case .series: return .series
            }
        default: return nil
        }
    }

    private func link(_ item: NavItem, _ title: String) -> some View {
        NavLinkButton(title: title, active: active == item) {
            switch item {
            case .home: vm.goHome()
            case .live: vm.openSection(.live)
            case .movies: vm.openSection(.movies)
            case .series: vm.openSection(.series)
            case .myList: vm.go(.myList)
            }
        }
    }
}

private struct NavLinkButton: View {
    let title: String
    let active: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: active ? .bold : .medium))
                .foregroundStyle(active ? .white : .white.opacity(hover ? 0.95 : 0.66))
                .padding(.horizontal, 10)
                .frame(height: 34)
                .overlay(alignment: .bottom) {
                    Capsule().fill(C.accentGradient).frame(width: active ? 18 : 0, height: 3).offset(y: 2)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.18), value: active)
    }
}

struct NavIconButton: View {
    let icon: String
    var active = false
    var help = ""
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(active || hover ? .white : .white.opacity(0.75))
                .frame(width: 36, height: 36)
                .background(Circle().fill(Color.white.opacity(active ? 0.16 : (hover ? 0.1 : 0))))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
        .onHover { hover = $0 }
    }
}

/// Popover do avatar: trocar de perfil, gerenciar e configurações.
private struct ProfileMenu: View {
    @Environment(AppModel.self) private var vm
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 10) {
                AvatarView(profile: vm.profile, size: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text(vm.profile.name).font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                    if vm.profile.kids { Text("Perfil infantil").font(.system(size: 11)).foregroundStyle(C.body) }
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 6)
            Divider().padding(.vertical, 4)
            menuRow { vm.showProfiles = true; close() } label: {
                Image(systemName: "person.crop.circle.badge.checkmark").frame(width: 26); Text("Trocar de perfil").font(.system(size: 13))
            }
            menuRow { vm.profilesManaging = true; vm.showProfiles = true; close() } label: {
                Image(systemName: "person.2").frame(width: 26); Text("Gerenciar perfis").font(.system(size: 13))
            }
            menuRow { vm.openSettings(); close() } label: {
                Image(systemName: "gearshape").frame(width: 26); Text("Configurações").font(.system(size: 13))
            }
        }
        .padding(8)
        .frame(width: 230)
    }

    private func menuRow<L: View>(_ action: @escaping () -> Void, @ViewBuilder label: () -> L) -> some View {
        let content = label()
        return RowButton(radius: 6, action: action) {
            HStack(spacing: 10) { content }.padding(.horizontal, 8).frame(height: 36)
        }
        .foregroundStyle(C.heading)
    }
}
