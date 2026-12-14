import SwiftUI

// O player ao vivo só existe nesta tela: ao sair ele é liberado,
// o que importa em contas com 1 conexão simultânea.
struct LiveView: View {
    @Environment(AppModel.self) private var vm
    @State private var player: VideoPlayer?

    var body: some View {
        Group {
            if vm.fullscreen {
                if let player { PlayerArea(player: player) } else { Color.black }
            } else {
                LiveBrowser(player: player)
            }
        }
        .background(vm.fullscreen ? Color.black : .clear)
        .task(id: vm.current?.id) {
            player?.release()
            player = VideoPlayer(userAgent: vm.current?.userAgent ?? defaultUserAgent)
            sync()
        }
        // O stream só abre em tela cheia ou depois do ▶ da prévia; nunca ao abrir a aba ou trocar de canal.
        .onChange(of: vm.playing?.url) { _, _ in sync() }
        .onChange(of: vm.fullscreen) { _, _ in sync() }
        .onChange(of: vm.previewActive) { _, _ in sync() }
        .onDisappear {
            vm.previewActive = false
            player?.release()
            player = nil
        }
    }
}

extension LiveView {
    private func sync() {
        guard let player else { return }
        if let c = vm.playing, vm.fullscreen || vm.previewActive {
            player.play(c.url)
        } else {
            player.stop()
        }
    }
}

// MARK: - Página do Ao vivo: destaque, chips, jogos, guia e grade

private struct LiveBrowser: View {
    @Environment(AppModel.self) private var vm
    let player: VideoPlayer?

    var body: some View {
        @Bindable var vm = vm
        let list = vm.visibleChannels()
        GeometryReader { g in
            ScrollViewReader { proxy in
                ScrollView {
                    ScrollTracker()
                    LazyVStack(alignment: .leading, spacing: HeroMetrics.sectionSpacing) {
                        LiveHero(player: player, height: HeroMetrics.height(g.size)) {
                            vm.liveTab = .guide
                            withAnimation(.easeInOut(duration: 0.5)) { proxy.scrollTo("guia", anchor: UnitPoint(x: 0, y: 0.1)) }
                        }
                        .padding(.bottom, HeroMetrics.overlap)
                        ChipBar(menuTitle: vm.filterTitle == "Todos os canais" ? "Todas as categorias" : vm.filterTitle) {
                            Button("Todos os canais") { vm.filter = .all }
                            Button("Favoritos") { vm.filter = .favorites }
                            Divider()
                            ForEach(vm.groups, id: \.self) { g in Button("\(g)  (\(vm.groupSize(g)))") { vm.filter = .group(g) } }
                        } chips: {
                            CategoryChip(title: "Todos", icon: "square.grid.2x2", count: "\(vm.channels.count) canais",
                                         active: vm.filter == .all) { vm.filter = .all }
                            CategoryChip(title: "Favoritos", icon: "star.fill", count: "\(vm.favoritesCount)",
                                         active: vm.filter == .favorites) { vm.filter = .favorites }
                            ForEach(vm.groups, id: \.self) { g in
                                CategoryChip(title: g, icon: categoryIcon(g), count: "\(vm.groupSize(g)) canais",
                                             active: vm.filter == .group(g)) { vm.filter = .group(g) }
                            }
                        }
                        if !vm.games.isEmpty && vm.filter == .all {
                            Shelf(title: "Jogos de hoje", subtitle: "\(vm.games.count) no guia", items: vm.games) { g, _ in GameCard(game: g) }
                        }
                        HStack(spacing: 18) {
                            tab("Guia", .guide)
                            tab("Grade de canais", .grid)
                            Spacer()
                            SearchField(placeholder: "Buscar canal", text: $vm.query).frame(width: 260)
                        }
                        .padding(.horizontal, 48)
                        .id("guia")

                        content(list)
                    }
                    .padding(.bottom, 40)
                }
                .scrollIndicators(.never)
            }
        }
    }

    @ViewBuilder
    private func content(_ list: [Channel]) -> some View {
        if list.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(vm.profile.kids && vm.channels.isEmpty ? "Nenhum conteúdo infantil nesta lista"
                     : vm.filter == .favorites && vm.query.isEmpty ? "Nenhum favorito ainda" : "Nenhum canal encontrado")
                    .font(.system(size: 16, weight: .semibold)).foregroundStyle(C.heading)
                if vm.filter == .favorites && vm.query.isEmpty {
                    Text("Use a ★ no destaque ou o botão direito num canal.").font(.tSubtitle).foregroundStyle(C.body)
                }
            }
            .padding(.horizontal, 48)
        } else if vm.liveTab == .guide {
            LazyVStack(spacing: 4) {
                ForEach(Array(list.enumerated()), id: \.element.url) { i, c in
                    GuideRow(channel: c, selected: c.url == vm.playing?.url) { vm.select(list, i) }
                }
            }
            .padding(.horizontal, 48)
        } else if vm.filter == .all && vm.query.isEmpty {
            // Grade por grupo: uma fileira por categoria, com "Ver todos ›".
            ForEach(vm.groups, id: \.self) { g in
                let items = vm.categoryChannels(g)
                Shelf(title: g, subtitle: "\(items.count) canais", items: Array(items.prefix(20)),
                      seeAll: { vm.openCategory(.live, g) }, seeAllSize: CGSize(width: 260, height: 146)) { c, _ in
                    LiveCard(channel: c, width: 260)
                }
            }
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 250, maximum: 300), spacing: 18)], alignment: .leading, spacing: 20) {
                ForEach(Array(list.enumerated()), id: \.element.url) { i, c in
                    LiveCard(channel: c, width: 260) { vm.select(list, i) }
                }
            }
            .padding(.horizontal, 48)
        }
    }

    private func tab(_ title: String, _ t: LiveTab) -> some View {
        Button { withAnimation(.easeOut(duration: 0.2)) { vm.liveTab = t } } label: {
            VStack(spacing: 6) {
                Text(title).font(.system(size: 20, weight: .bold)).foregroundStyle(vm.liveTab == t ? .white : .white.opacity(0.5))
                Capsule().fill(vm.liveTab == t ? AnyShapeStyle(C.accentGradient) : AnyShapeStyle(Color.clear)).frame(height: 3)
            }
            .fixedSize()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Hero do Ao vivo (mesmo layout das outras abas): os jogos em destaque, em carrossel;
/// sem jogos, o canal em destaque. À direita, a prévia do canal tocando ou o logo grande.
private struct LiveHero: View {
    @Environment(AppModel.self) private var vm
    let player: VideoPlayer?
    let height: CGFloat
    let showGuide: () -> Void
    @State private var index = 0
    @State private var hover = false

    var body: some View {
        let games = Array(vm.games.prefix(5))
        let game = games.isEmpty ? nil : games[min(index, games.count - 1)]
        let channel = game?.channel ?? vm.playing ?? vm.liveNow(limit: 1).first
        ZStack(alignment: .bottomLeading) {
            HeroFrame(height: height) { _ in
                ZStack {
                    RadialGradient(colors: [(game?.isLive(vm.now) == true ? C.liveRed : C.accent).opacity(0.4), .clear],
                                   center: UnitPoint(x: 0.62, y: 0.42), startRadius: 0, endRadius: 520)
                    if let channel, channel.logo != nil {
                        RemoteImage(url: channel.logo).frame(width: 520, height: 300).blur(radius: 50).opacity(0.35)
                    }
                    if game != nil {
                        Image(systemName: "soccerball").font(.system(size: 380)).foregroundStyle(.white.opacity(0.04))
                            .offset(x: 160, y: 40)
                    }
                }
            } content: {
                if let game {
                    gameInfo(game)
                } else if let channel {
                    channelInfo(channel)
                } else {
                    KindBadge(text: "AO VIVO")
                    HeroTitle(text: "Ao vivo")
                }
            }
            .id(game?.id ?? channel?.url ?? "")
            .transition(.opacity)

            if let channel {
                preview(channel)
                    .frame(width: min(560, height * 0.95))
                    .padding(.trailing, 48)
                    .padding(.bottom, HeroMetrics.contentBottom + 40)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
            HeroDots(count: games.count, index: $index)
        }
        .frame(height: height)
        .onHover { hover = $0 }
        .task(id: games.map(\.id)) {
            index = 0
            while !Task.isCancelled && games.count > 1 {
                try? await Task.sleep(nanoseconds: 8_000_000_000)
                if Task.isCancelled { return }
                if !hover { withAnimation(.easeInOut(duration: 0.9)) { index = (index + 1) % games.count } }
            }
        }
    }

    /// Prévia: o vídeo se o canal já está tocando; senão o logo grande (clique começa a prévia).
    @ViewBuilder
    private func preview(_ channel: Channel) -> some View {
        let playingThis = vm.playing?.url == channel.url
        ZStack {
            if let player, playingThis, vm.previewActive {
                PlayerArea(player: player)
            } else {
                Button { vm.startPreview(channel) } label: {
                    ZStack {
                        LinearGradient(colors: [Color(hex: 0x1C2233), Color(hex: 0x0E1120)], startPoint: .topLeading, endPoint: .bottomTrailing)
                        // Logo grande sobre fundo desfocado e o ▶ no centro; nada toca até o clique.
                        if channel.logo != nil {
                            RemoteImage(url: channel.logo).padding(40).blur(radius: 40).opacity(0.5)
                            RemoteImage(url: channel.logo).padding(70).opacity(0.35)
                        } else {
                            Text(initials(channel.name)).font(.system(size: 90, weight: .black)).foregroundStyle(.white.opacity(0.3))
                        }
                        Image(systemName: "play.fill")
                            .font(.system(size: 26, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 68, height: 68)
                            .background(Circle().fill(.ultraThinMaterial).overlay(Circle().fill(Color.black.opacity(0.35))))
                            .overlay(Circle().strokeBorder(Color.white.opacity(0.25)))
                            .shadow(color: .black.opacity(0.4), radius: 12)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .aspectRatio(16 / 9, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.white.opacity(0.12)))
        .overlay(alignment: .topLeading) { LiveBadge().padding(12) }
        .shadow(color: .black.opacity(0.5), radius: 30, y: 12)
    }

    @ViewBuilder
    private func gameInfo(_ game: Game) -> some View {
        let live = game.isLive(vm.now)
        HStack(spacing: 10) {
            if live { LiveBadge() } else {
                Text("HOJE · \(formatTime(game.start))").font(.system(size: 11, weight: .heavy)).tracking(0.8)
                    .foregroundStyle(.white).padding(.horizontal, 8).frame(height: 22)
                    .background(RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(0.14)))
            }
            KindBadge(text: (game.league ?? "Futebol").uppercased())
        }
        HeroTitle(text: "\(game.home) x \(game.away)")
        HStack(spacing: 8) {
            ChannelLogo(channel: game.channel, number: 0, size: 26)
            Text(game.channel.name).fontWeight(.semibold).foregroundStyle(.white.opacity(0.9))
            Text("·").foregroundStyle(.white.opacity(0.4))
            Text("\(formatTime(game.start)) – \(formatTime(game.stop))").foregroundStyle(.white.opacity(0.8))
        }
        .font(.system(size: 15))
        if live { ProgressLine(value: game.progress(vm.now)).frame(maxWidth: 380) }
        if !game.others.isEmpty {
            Text("Também em: \(game.others.prefix(3).map(\.name).joined(separator: ", "))").font(.system(size: 14)).foregroundStyle(C.body).lineLimit(1)
        }
        HStack(spacing: 12) {
            PrimaryButton(title: "Assistir no \(game.channel.name)") { vm.watch(game.channel) }
            GlassButton(title: "Guia", icon: "list.bullet.rectangle", action: showGuide)
        }
        .padding(.top, 6)
    }

    @ViewBuilder
    private func channelInfo(_ channel: Channel) -> some View {
        let now = vm.nowFor(channel)
        let next = vm.nextFor(channel)
        let fav = vm.favorites.contains(channel.url)
        HStack(spacing: 10) {
            LiveBadge()
            KindBadge(text: channel.group.uppercased())
        }
        HeroTitle(text: channel.name)
        if let now {
            HStack(spacing: 8) {
                Text("Agora").fontWeight(.bold).foregroundStyle(C.rating)
                Text(now.title).foregroundStyle(.white.opacity(0.9)).lineLimit(1)
                Text("· \(formatTime(now.start)) – \(formatTime(now.stop))").foregroundStyle(.white.opacity(0.6))
            }
            .font(.system(size: 15))
            ProgressLine(value: now.progress(at: vm.now)).frame(maxWidth: 380)
        } else {
            Text("Canal \(String(format: "%03d", vm.number(of: channel))) · \(channel.group)").font(.system(size: 15)).foregroundStyle(.white.opacity(0.8))
        }
        if let next {
            Text("A seguir · \(formatTime(next.start)) · \(next.title)").font(.system(size: 14)).foregroundStyle(C.body).lineLimit(1)
        }
        HStack(spacing: 12) {
            PrimaryButton(title: "Assistir ao vivo") { vm.watch(channel) }
            GlassButton(title: "Guia", icon: "list.bullet.rectangle", action: showGuide)
            CircleButton(icon: fav ? "star.fill" : "star", tint: fav ? C.star : .white,
                         help: fav ? "Remover dos favoritos" : "Favoritar") { vm.toggleFavorite(channel) }
        }
        .padding(.top, 6)
    }
}

/// Linha do guia: canal, programa de agora com progresso e o próximo.
private struct GuideRow: View {
    @Environment(AppModel.self) private var vm
    let channel: Channel
    let selected: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        let now = vm.nowFor(channel)
        let next = vm.nextFor(channel)
        Button(action: action) {
            HStack(spacing: 16) {
                Text(String(format: "%03d", vm.number(of: channel))).font(.system(size: 12, weight: .bold).monospacedDigit())
                    .foregroundStyle(C.muted).frame(width: 34)
                ChannelLogo(channel: channel, number: vm.number(of: channel), size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(channel.name).font(.system(size: 14.5, weight: .bold)).foregroundStyle(selected ? C.selection : .white).lineLimit(1)
                        if vm.favorites.contains(channel.url) { Image(systemName: "star.fill").font(.system(size: 9)).foregroundStyle(C.star) }
                    }
                    Text(channel.group).font(.system(size: 11.5)).foregroundStyle(C.muted).lineLimit(1)
                }
                .frame(width: 240, alignment: .leading)
                VStack(alignment: .leading, spacing: 5) {
                    if let now {
                        HStack(spacing: 8) {
                            Text(now.title).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(C.heading).lineLimit(1)
                            Text("\(formatTime(now.start)) – \(formatTime(now.stop))").font(.system(size: 11.5)).foregroundStyle(C.muted)
                        }
                        ProgressLine(value: now.progress(at: vm.now)).frame(maxWidth: 320)
                    } else {
                        Text("Sem informação do guia").font(.system(size: 13)).foregroundStyle(C.muted)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let next {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("A SEGUIR · \(formatTime(next.start))").font(.tLabel).tracking(0.6).foregroundStyle(C.muted)
                        Text(next.title).font(.system(size: 12.5)).foregroundStyle(C.body).lineLimit(1)
                    }
                    .frame(width: 220, alignment: .leading)
                }
                if selected {
                    Image(systemName: "speaker.wave.2.fill").font(.system(size: 12)).foregroundStyle(C.selection)
                } else {
                    Image(systemName: "play.fill").font(.system(size: 12)).foregroundStyle(.white).opacity(hover ? 1 : 0)
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 68)
            .background(RoundedRectangle(cornerRadius: 10).fill(selected ? C.accent.opacity(0.16) : Color.white.opacity(hover ? 0.07 : 0.025)))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(selected ? C.selection.opacity(0.5) : Color.white.opacity(hover ? 0.16 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .contextMenu {
            Button(vm.favorites.contains(channel.url) ? "Remover dos favoritos" : "Adicionar aos favoritos") { vm.toggleFavorite(channel) }
            Button("Assistir em tela cheia") { vm.watch(channel) }
        }
    }
}

// MARK: - Vídeo + Agora/A seguir

private struct PlayerArea: View {
    @Environment(AppModel.self) private var vm
    let player: VideoPlayer
    @State private var showControls = true
    @State private var hideTask: Task<Void, Never>?

    var body: some View {
        let channel = vm.playing
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                VideoSurface(player: player)
                    .onTapGesture(count: 2) { vm.fullscreen.toggle() }
                    .onTapGesture { poke() }
                centerMessage(channel)
                if channel != nil && (showControls || player.paused || player.error != nil) {
                    ControlsBar(player: player, channel: channel!, poke: poke)
                        .transition(.opacity)
                }
                // Botão "Canais" no canto superior esquerdo (só em tela cheia).
                if vm.fullscreen && channel != nil && showControls && !vm.channelSidebar {
                    GlassButton(title: "Canais", icon: "list.bullet", height: 38) { openSidebar() }
                        .help("Lista de canais (L)")
                        .padding(.leading, 20).padding(.top, 40)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .transition(.opacity)
                }
                if vm.fullscreen && vm.channelSidebar {
                    // Clique fora fecha.
                    Color.black.opacity(0.001)
                        .onTapGesture { closeSidebar() }
                    ChannelSidebar(close: closeSidebar)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        .transition(.move(edge: .leading).combined(with: .opacity))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black)
            .clipShape(RoundedRectangle(cornerRadius: vm.fullscreen ? 0 : 14))
            .onContinuousHover { phase in if case .active = phase { poke() } }
            .animation(.easeOut(duration: 0.2), value: showControls)
            .animation(.spring(response: 0.35, dampingFraction: 0.9), value: vm.channelSidebar)

        }
        .onChange(of: channel?.url) { _, _ in poke() }
        .onAppear { vm.keyHandler = handle }
        .onDisappear { vm.keyHandler = nil; vm.channelSidebar = false }
        .onChange(of: vm.fullscreen) { _, full in if !full { vm.channelSidebar = false } }
    }

    private func openSidebar() { vm.channelSidebar = true }
    private func closeSidebar() { vm.channelSidebar = false; poke() }

    @ViewBuilder
    private func centerMessage(_ channel: Channel?) -> some View {
        if channel == nil {
            VStack(spacing: 10) {
                Image(systemName: "tv").font(.system(size: 40, weight: .light)).foregroundStyle(C.muted)
                Text("Escolha um canal na lista").font(.tSubtitle).foregroundStyle(C.body)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let e = player.error {
            VStack(spacing: 12) {
                Text(e).font(.system(size: 15, weight: .semibold)).foregroundStyle(C.live)
                Pill("Tentar de novo", active: true) { player.retry() }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if player.paused {
            Button { player.resume() } label: {
                // Só o ▶ central (sem texto por cima da marca d'água do canal).
                Image(systemName: "play.circle.fill").font(.system(size: 64)).foregroundStyle(.white.opacity(0.9))
                    .shadow(color: .black.opacity(0.4), radius: 12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.black.opacity(0.35))
                    .help("Pausado: clique para voltar ao vivo")
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } else if player.buffering {
            ProgressView().controlSize(.large).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func handle(_ key: AppKey) -> Bool {
        if vm.channelSidebar {
            switch key {
            case .escape, .channels: closeSidebar(); return true
            case .up, .previous: vm.zap(-1); return true
            case .down, .next: vm.zap(1); return true
            default: return false
            }
        }
        if vm.fullscreen && (key == .channels || (key == .left && showControls)) {
            openSidebar()
            return true
        }
        switch key {
        case .up, .previous: vm.zap(-1)
        case .down, .next: vm.zap(1)
        case .fullscreen, .enter: vm.fullscreen.toggle()
        case .space: if player.error != nil { player.retry() } else { player.togglePause() }
        case .volumeUp, .right: player.changeVolume(by: 5)
        case .volumeDown, .left: player.changeVolume(by: -5)
        case .mute: player.toggleMute()
        default: return false
        }
        poke()
        return true
    }

    private func poke() {
        showControls = true
        hideTask?.cancel()
        hideTask = Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if !Task.isCancelled { showControls = false }
        }
    }
}

// MARK: - Sidebar de canais no player (zapear sem sair)

private enum SidebarCategory: Hashable {
    case favorites, games, all
    case group(String)
}

/// Sidebar à esquerda sobre o vídeo: categorias -> canais, com busca. Não pausa o vídeo.
private struct ChannelSidebar: View {
    @Environment(AppModel.self) private var vm
    let close: () -> Void
    @State private var category: SidebarCategory?
    @State private var query = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                if category != nil && query.isEmpty {
                    Button { withAnimation(.easeOut(duration: 0.2)) { category = nil } } label: {
                        Image(systemName: "chevron.left").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 30, height: 30).background(Circle().fill(Color.white.opacity(0.1)))
                    }
                    .buttonStyle(.plain)
                }
                Text(query.isEmpty ? (category.map(title) ?? "Canais") : "Busca")
                    .font(.system(size: 20, weight: .heavy)).foregroundStyle(.white).lineLimit(1)
                Spacer()
                Button(action: close) {
                    Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundStyle(.white.opacity(0.8))
                        .frame(width: 30, height: 30).background(Circle().fill(Color.white.opacity(0.1)))
                }
                .buttonStyle(.plain)
                .help("Fechar (Esc ou L)")
            }
            SearchField(placeholder: "Buscar canal", text: $query)
            if !query.isEmpty {
                let q = normalize(query)
                channelList(vm.channels.filter { normalize($0.name).contains(q) })
            } else if let category {
                channelList(channels(category))
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        row(.favorites, icon: "star.fill", count: vm.favoritesCount)
                        if !vm.games.isEmpty { row(.games, icon: "soccerball", count: vm.games.count) }
                        row(.all, icon: "square.grid.2x2", count: vm.channels.count)
                        Divider().overlay(Color.white.opacity(0.1)).padding(.vertical, 6)
                        ForEach(vm.groups, id: \.self) { g in row(.group(g), icon: categoryIcon(g), count: vm.groupSize(g)) }
                    }
                }
                .scrollIndicators(.never)
            }
        }
        .padding(16)
        .padding(.top, 24)
        .frame(width: 380)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(.ultraThinMaterial)
        .background(Color.black.opacity(0.55))
        .overlay(alignment: .trailing) { Rectangle().fill(Color.white.opacity(0.08)).frame(width: 1) }
        .environment(\.colorScheme, .dark)
        .onAppear {
            // Abre já na categoria do canal atual.
            if let g = vm.playing?.group, vm.groupSize(g) > 0 { category = .group(g) } else { category = .all }
        }
    }

    private func title(_ c: SidebarCategory) -> String {
        switch c {
        case .favorites: return "Favoritos"
        case .games: return "Jogos de hoje"
        case .all: return "Todos os canais"
        case .group(let g): return g
        }
    }

    private func channels(_ c: SidebarCategory) -> [Channel] {
        switch c {
        case .favorites: return vm.channels.filter { vm.favorites.contains($0.url) }
        case .games:
            var seen = Set<String>()
            return vm.games.map(\.channel).filter { seen.insert($0.url).inserted }
        case .all: return vm.channels
        case .group(let g): return vm.categoryChannels(g)
        }
    }

    private func row(_ c: SidebarCategory, icon: String, count: Int) -> some View {
        RowButton(radius: 8, action: { withAnimation(.easeOut(duration: 0.2)) { category = c } }) {
            HStack(spacing: 10) {
                Image(systemName: icon).frame(width: 18)
                Text(title(c)).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                Spacer()
                Text("\(count)").font(.system(size: 12)).foregroundStyle(C.muted)
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(C.muted)
            }
            .padding(.horizontal, 10)
            .frame(height: 40)
        }
    }

    @ViewBuilder
    private func channelList(_ list: [Channel]) -> some View {
        if list.isEmpty {
            Text("Nenhum canal aqui.").font(.tSubtitle).foregroundStyle(C.body).padding(.top, 8)
            Spacer()
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(Array(list.enumerated()), id: \.element.url) { i, c in
                            SidebarChannelRow(channel: c, selected: c.url == vm.playing?.url) {
                                if c.url != vm.playing?.url { vm.select(list, i) }
                            }
                            .id(c.url)
                        }
                    }
                }
                .scrollIndicators(.never)
                .onAppear { if let url = vm.playing?.url { proxy.scrollTo(url, anchor: .center) } }
            }
        }
    }
}

private struct SidebarChannelRow: View {
    @Environment(AppModel.self) private var vm
    let channel: Channel
    let selected: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        let now = vm.nowFor(channel)
        let fav = vm.favorites.contains(channel.url)
        HStack(spacing: 10) {
            Button(action: action) {
                HStack(spacing: 10) {
                    Text(String(format: "%03d", vm.number(of: channel))).font(.system(size: 11, weight: .bold).monospacedDigit())
                        .foregroundStyle(C.muted).frame(width: 28)
                    ChannelLogo(channel: channel, number: vm.number(of: channel), size: 38)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(channel.name).font(.system(size: 13.5, weight: .bold))
                            .foregroundStyle(selected ? C.selection : .white).lineLimit(1)
                        Text(now?.title ?? channel.group).font(.system(size: 11.5)).foregroundStyle(C.body).lineLimit(1)
                        if let now { ProgressLine(value: now.progress(at: vm.now)) }
                    }
                    Spacer(minLength: 0)
                    if selected { Image(systemName: "speaker.wave.2.fill").font(.system(size: 11)).foregroundStyle(C.selection) }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button { vm.toggleFavorite(channel) } label: {
                Image(systemName: fav ? "star.fill" : "star").font(.system(size: 13))
                    .foregroundStyle(fav ? C.star : .white.opacity(hover ? 0.7 : 0.25))
                    .frame(width: 26, height: 26).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(fav ? "Remover dos favoritos" : "Favoritar")
        }
        .padding(.horizontal, 8)
        .frame(height: 58)
        .background(RoundedRectangle(cornerRadius: 8).fill(selected ? C.accent.opacity(0.22) : Color.white.opacity(hover ? 0.07 : 0)))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(selected ? C.selection.opacity(0.5) : .clear))
        .onHover { hover = $0 }
    }
}

/// Controles sobre o vídeo: pausa, volume, favorito e tela cheia.
private struct ControlsBar: View {
    @Environment(AppModel.self) private var vm
    let player: VideoPlayer
    let channel: Channel
    let poke: () -> Void

    var body: some View {
        let fav = vm.favorites.contains(channel.url)
        VStack(alignment: .leading, spacing: 10) {
            if vm.fullscreen {
                HStack(spacing: 12) {
                    ChannelLogo(channel: channel, number: vm.playingNumber, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(channel.name).font(.system(size: 18, weight: .semibold)).foregroundStyle(C.heading)
                        if let now = vm.nowFor(channel) {
                            HStack(spacing: 6) { LiveTag(); Text(now.title).font(.system(size: 13)).foregroundStyle(C.body).lineLimit(1) }
                        }
                    }
                }
            }
            HStack(spacing: 16) {
                PlayPauseButton(player: player, size: 18, onAction: poke)
                VolumeControl(player: player, width: 120, onAction: poke)
                Spacer()
                iconButton(fav ? "star.fill" : "star", tint: fav ? C.star : C.heading, help: fav ? "Remover dos favoritos" : "Favoritar") {
                    vm.toggleFavorite(channel)
                }
                iconButton(vm.fullscreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                           tint: C.heading, help: "Tela cheia (F)") { vm.fullscreen.toggle() }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 40)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .top, endPoint: .bottom))
    }

    private func iconButton(_ name: String, tint: Color, help: String, action: @escaping () -> Void) -> some View {
        Button { action(); poke() } label: {
            Image(systemName: name).font(.system(size: 16)).foregroundStyle(tint).frame(width: 28, height: 28).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

