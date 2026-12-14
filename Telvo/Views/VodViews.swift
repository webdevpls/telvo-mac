import SwiftUI

// MARK: - Filmes / Séries

struct VodBrowser: View {
    @Environment(AppModel.self) private var vm

    var body: some View {
        let movies = vm.section == .movies
        let categories = vm.vodCategories(for: vm.section)
        let all = movies ? vm.movies : vm.seriesList
        let counts = vm.vodCounts()
        let category = vm.vodCategory.flatMap { id in categories.first { $0.id == id } }
        GeometryReader { g in
            ScrollView {
                ScrollTracker()
                LazyVStack(alignment: .leading, spacing: HeroMetrics.sectionSpacing) {
                    let featured = vm.featured(vm.section)
                    if featured.isEmpty {
                        HeroFrame(height: HeroMetrics.height(g.size)) { _ in Color.clear } content: {
                            KindBadge(text: movies ? "FILMES" : "SÉRIES")
                            HeroTitle(text: vm.section.rawValue)
                        }
                        .padding(.bottom, HeroMetrics.overlap)
                    } else {
                        VodHero(items: featured, height: HeroMetrics.height(g.size)).padding(.bottom, HeroMetrics.overlap)
                    }
                    ChipBar(menuTitle: category.map { shortCategory($0.name) } ?? "Todas as categorias") {
                        Button("Todas as categorias") { vm.vodCategory = nil }
                        Divider()
                        ForEach(categories) { c in
                            Button("\(shortCategory(c.name))  (\(counts[c.id] ?? 0))") { vm.vodCategory = c.id }
                        }
                    } chips: {
                        CategoryChip(title: "Destaques", icon: "sparkles", active: category == nil) { vm.vodCategory = nil }
                        ForEach(categories.filter { (counts[$0.id] ?? 0) > 0 }) { c in
                            CategoryChip(title: shortCategory(c.name), icon: categoryIcon(c.name), active: c.id == vm.vodCategory) {
                                withAnimation(.easeOut(duration: 0.2)) { vm.vodCategory = c.id }
                            }
                        }
                    }

                    if vm.profile.kids && all.isEmpty && !vm.vodLoading {
                        Text("Nenhum conteúdo infantil nesta lista").font(.system(size: 15)).foregroundStyle(C.body)
                            .padding(.horizontal, 48)
                    } else if vm.vodLoading && all.isEmpty {
                        HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Carregando \(movies ? "filmes" : "séries")…") }
                            .font(.tSubtitle).foregroundStyle(C.body).padding(.horizontal, 48)
                    } else if let category {
                        let items = vm.vodItems()
                        VStack(alignment: .leading, spacing: 16) {
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text(shortCategory(category.name)).font(.system(size: 24, weight: .bold)).foregroundStyle(.white)
                                Text(items.count == 1 ? "1 título" : "\(items.count) títulos").font(.system(size: 13)).foregroundStyle(C.body)
                            }
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 170), spacing: 22)], alignment: .leading, spacing: 26) {
                                ForEach(items) { PosterCard(item: $0) }
                            }
                        }
                        .padding(.horizontal, 48)
                    } else {
                        if movies && !vm.topMovies.isEmpty {
                            Shelf(title: vm.topMoviesWeekly ? "Top 10 filmes da semana" : "Top 10 filmes", subtitle: vm.topMoviesSource, items: vm.topMovies, spacing: 8) { item, i in
                                TopTenCard(item: item, rank: i + 1)
                            }
                        }
                        if !movies && !vm.topSeries.isEmpty {
                            Shelf(title: vm.topSeriesWeekly ? "Top 10 séries da semana" : "Top 10 séries", subtitle: vm.topSeriesSource, items: vm.topSeries, spacing: 8) { item, i in
                                TopTenCard(item: item, rank: i + 1)
                            }
                        }
                        let recent = movies ? vm.recentMovies : vm.hotSeries
                        if !recent.isEmpty {
                            Shelf(title: movies ? "Adicionados recentemente" : "Séries em alta", items: recent) { item, _ in PosterCard(item: item) }
                        }
                        let by = Dictionary(grouping: all, by: \.categoryId)
                        ForEach(categories.filter { !(by[$0.id]?.isEmpty ?? true) }) { c in
                            let items = by[c.id] ?? []
                            Shelf(title: shortCategory(c.name), subtitle: "\(items.count)", items: Array(items.prefix(30)),
                                  seeAll: { vm.openCategory(vm.section, c.id) }) { item, _ in
                                PosterCard(item: item)
                            }
                        }
                    }
                }
                .padding(.bottom, 48)
            }
            .scrollIndicators(.never)
        }
    }
}

// MARK: - Detalhes (modal sobre o conteúdo)

struct DetailView: View {
    @Environment(AppModel.self) private var vm
    let item: VodItem

    var body: some View {
        GeometryReader { g in
            ZStack {
                Color.black.opacity(0.7).ignoresSafeArea().onTapGesture { vm.closeDetail() }
                DetailCard(item: item, width: min(1100, g.size.width - 120))
                    .frame(width: min(1100, g.size.width - 120), height: g.size.height - 70)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Color.white.opacity(0.1)))
                    .shadow(color: .black.opacity(0.6), radius: 40, y: 20)
                    .padding(.top, 30)
            }
        }
    }
}

private struct DetailCard: View {
    @Environment(AppModel.self) private var vm
    let item: VodItem
    let width: CGFloat

    var body: some View {
        let info = vm.info(item)
        let saved = vm.continueFor(item)
        let headerHeight: CGFloat = 400
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // Backdrop no topo.
                ZStack(alignment: .topTrailing) {
                    ZStack {
                        C.panel
                        if let b = info.backdrop {
                            RemoteImage(url: b, fill: true)
                        } else {
                            RemoteImage(url: item.poster, fill: true).blur(radius: 30).opacity(0.6)
                        }
                    }
                    .frame(width: width, height: headerHeight)
                    .clipped()
                    .overlay(LinearGradient(stops: [.init(color: .clear, location: 0.35), .init(color: C.panel, location: 1)],
                                            startPoint: .top, endPoint: .bottom))
                    .overlay(LinearGradient(colors: [C.panel.opacity(0.85), .clear], startPoint: .leading, endPoint: .center))
                    CircleButton(icon: "xmark", size: 38, help: "Fechar (Esc)") { vm.closeDetail() }.padding(18)
                }

                HStack(alignment: .top, spacing: 36) {
                    VStack(alignment: .leading, spacing: 14) {
                        if let rank = vm.weeklyRank(item) { TopBadge(rank: rank, series: item.isSeries) }
                        KindBadge(text: item.isSeries ? "SÉRIE" : "FILME")
                        Text(item.title).font(.system(size: 40, weight: .heavy)).foregroundStyle(.white).lineLimit(3)
                        MetaLine(info: info, isSeries: item.isSeries, size: 15)
                        HStack(spacing: 12) {
                            PrimaryButton(title: saved.map { "Continuar de \(formatDuration($0.position))" } ?? "Assistir") { vm.play(item) }
                            GlassButton(title: vm.inMyList(item) ? "Na Minha lista" : "Minha lista",
                                        icon: vm.inMyList(item) ? "checkmark" : "plus") { vm.toggleMyList(item) }
                        }
                        .padding(.top, 4)
                        if let saved, item.isSeries {
                            Text("Você parou em \(saved.item.title)").font(.system(size: 13)).foregroundStyle(C.body)
                        }
                        if let plot = info.plot {
                            Text(plot).font(.system(size: 15)).foregroundStyle(.white.opacity(0.8)).lineSpacing(4)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.top, 4)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    ZStack {
                        RoundedRectangle(cornerRadius: 12).fill(C.widget)
                        RemoteImage(url: item.poster, fill: true)
                    }
                    .frame(width: 200, height: 300)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.white.opacity(0.14)))
                    .shadow(color: .black.opacity(0.6), radius: 24, y: 10)
                }
                .padding(.horizontal, 44)
                .padding(.top, -150)

                if item.isSeries && item.url == nil {
                    EpisodesSection(item: item).padding(.horizontal, 44).padding(.top, 34)
                }

                let similar = vm.moreLike(item)
                if !similar.isEmpty {
                    Shelf(title: "Mais como este", items: similar) { s, _ in PosterCard(item: s, width: 140) }
                        .padding(.top, 36)
                        .padding(.horizontal, -4)
                }
                Spacer(minLength: 40)
            }
        }
        .scrollIndicators(.never)
        .background(C.panel)
        .id(item.key)
    }
}

private struct EpisodesSection: View {
    @Environment(AppModel.self) private var vm
    let item: VodItem

    var body: some View {
        @Bindable var vm = vm
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Text("Episódios").font(.system(size: 22, weight: .bold)).foregroundStyle(.white)
                if let info = vm.seriesInfo, info.seasons.count > 1 {
                    Picker("", selection: $vm.season) {
                        ForEach(info.seasons, id: \.self) { s in Text(s == 0 ? "Extras" : "Temporada \(s)").tag(s) }
                    }
                    .labelsHidden()
                    .fixedSize()
                } else if let s = vm.seriesInfo?.seasons.first {
                    Text(s == 0 ? "Extras" : "Temporada \(s)").font(.system(size: 14)).foregroundStyle(C.body)
                }
            }
            if let info = vm.seriesInfo {
                let episodes = info.episodes[vm.season] ?? []
                LazyVStack(spacing: 4) {
                    ForEach(Array(episodes.enumerated()), id: \.element.id) { i, e in
                        EpisodeRow(episode: e, poster: item.poster, progress: vm.recents.first { $0.item.url == e.url }) {
                            vm.playEpisode(episodes, i)
                        }
                    }
                }
            } else {
                HStack(spacing: 8) {
                    if vm.detailLoading { ProgressView().controlSize(.small) }
                    Text(vm.detailLoading ? "Carregando episódios…" : (vm.error ?? "Sem episódios."))
                }
                .font(.tSubtitle).foregroundStyle(C.body)
            }
        }
    }
}

private struct EpisodeRow: View {
    let episode: Episode
    let poster: String?
    let progress: WatchProgress?
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 16) {
                Text("\(episode.number)").font(.system(size: 22, weight: .bold)).foregroundStyle(.white.opacity(0.55))
                    .frame(width: 34)
                ZStack {
                    C.widget
                    RemoteImage(url: poster, fill: true).blur(radius: 8).opacity(0.7)
                    Image(systemName: "play.fill").font(.system(size: 18)).foregroundStyle(.white).opacity(hover ? 1 : 0.7)
                }
                .frame(width: 150, height: 84)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(alignment: .bottom) {
                    if let progress {
                        ProgressLine(value: Double(progress.position) / Double(max(progress.duration, 1))).padding(6)
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(episode.title.components(separatedBy: " - ").last ?? episode.title)
                            .font(.system(size: 15, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                        Spacer()
                        if let d = episode.duration { Text(d).font(.system(size: 12)).foregroundStyle(C.body) }
                    }
                    if let plot = episode.plot {
                        Text(plot).font(.system(size: 12.5)).foregroundStyle(C.body).lineLimit(2)
                    }
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(hover ? 0.08 : 0.03)))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.white.opacity(hover ? 0.2 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

// MARK: - Player de filmes e episódios

struct VodPlayerView: View {
    @Environment(AppModel.self) private var vm
    let playback: VodPlayback
    @State private var player = VideoPlayer(userAgent: defaultUserAgent)
    @State private var loaded: Playable?
    @State private var showControls = true
    @State private var hideTask: Task<Void, Never>?
    @State private var scrubbing: Double?

    var body: some View {
        let item = playback.current
        ZStack(alignment: .bottom) {
            VideoSurface(player: player)
                .onTapGesture(count: 2) { NSApp.keyWindow?.toggleFullScreen(nil) }
                .onTapGesture { player.togglePause(); poke() }
            if showControls || !player.isPlaying || player.error != nil {
                controls(item)
                    .transition(.opacity)
            }
            VStack {
                HStack {
                    Pill(action: vm.closePlayer) { Image(systemName: "chevron.left"); Text("Voltar") }
                    Spacer()
                }
                Spacer()
            }
            .padding(20)
            .opacity(showControls || !player.isPlaying ? 1 : 0)
        }
        .background(Color.black)
        .onContinuousHover { phase in if case .active = phase { poke() } }
        .animation(.easeOut(duration: 0.2), value: showControls)
        .task(id: item.url) {
            // Trocou de episódio: guarda o anterior antes de carregar o próximo.
            save(loaded)
            let start = loaded == nil ? playback.startMs : 0
            player.play(item.url, startMs: start)
            loaded = item
            poke()
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 15_000_000_000)
                if player.isPlaying { save(item) }
            }
        }
        .onAppear { vm.keyHandler = handle }
        .onDisappear {
            vm.keyHandler = nil
            save(loaded)
            player.release()
        }
    }

    private func controls(_ item: Playable) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let s = item.subtitle { Text(s).font(.system(size: 14)).foregroundStyle(C.body) }
            Text(item.title).font(.system(size: 24, weight: .semibold)).foregroundStyle(C.heading).lineLimit(1)
            HStack(spacing: 14) {
                PlayPauseButton(player: player, size: 20, onAction: poke)
                Text(formatDuration(scrubbing.map { Int64($0) } ?? player.positionMs))
                    .font(.system(size: 13).monospacedDigit()).foregroundStyle(C.heading)
                Slider(
                    value: Binding(
                        get: { scrubbing ?? Double(player.positionMs) },
                        set: { scrubbing = $0 }
                    ),
                    in: 0...Double(max(player.durationMs, 1)),
                    onEditingChanged: { editing in
                        if !editing, let target = scrubbing {
                            player.seek(to: Int64(target))
                            scrubbing = nil
                        }
                        poke()
                    }
                )
                .tint(C.selection)
                .disabled(player.durationMs <= 0)
                Text(formatDuration(player.durationMs)).font(.system(size: 13).monospacedDigit()).foregroundStyle(C.heading)
                VolumeControl(player: player, width: 110, onAction: poke)
                if playback.queue.count > 1 {
                    Button { vm.nextVod(-1) } label: { Image(systemName: "backward.end.fill") }
                        .buttonStyle(.plain).foregroundStyle(playback.index > 0 ? C.heading : C.muted)
                        .disabled(playback.index == 0)
                    Button { vm.nextVod(1) } label: { Image(systemName: "forward.end.fill") }
                        .buttonStyle(.plain).foregroundStyle(playback.index < playback.queue.count - 1 ? C.heading : C.muted)
                        .disabled(playback.index >= playback.queue.count - 1)
                }
            }
            Group {
                if let e = player.error {
                    HStack { Text("\(e)").foregroundStyle(C.live); Pill("Tentar de novo") { player.retry() } }
                } else if player.buffering {
                    HStack(spacing: 6) { ProgressView().controlSize(.mini); Text("Carregando…").foregroundStyle(C.body) }
                } else {
                    Text(hint).foregroundStyle(C.body)
                }
            }
            .font(.system(size: 12))
        }
        .padding(.horizontal, 48)
        .padding(.top, 60)
        .padding(.bottom, 32)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [.clear, .black.opacity(0.9)], startPoint: .top, endPoint: .bottom))
    }

    private var hint: String {
        var s = "Espaço pausa · ← → 10 s · ↑ ↓ volume · M mudo · clique duplo: tela cheia · Esc volta"
        if playback.queue.count > 1 { s += " · N/P episódio \(playback.index + 1) de \(playback.queue.count)" }
        return s
    }

    private func handle(_ key: AppKey) -> Bool {
        switch key {
        case .space, .enter:
            if player.error != nil { player.retry() } else { player.togglePause() }
        case .left: player.seek(by: -10_000)
        case .right: player.seek(by: 10_000)
        case .next: vm.nextVod(1)
        case .previous: vm.nextVod(-1)
        case .fullscreen: NSApp.keyWindow?.toggleFullScreen(nil)
        case .up, .volumeUp: player.changeVolume(by: 5)
        case .down, .volumeDown: player.changeVolume(by: -5)
        case .mute: player.toggleMute()
        default: return false
        }
        poke()
        return true
    }

    private func save(_ target: Playable?) {
        guard let target, player.durationMs > 0 else { return }
        vm.saveProgress(target, position: player.positionMs, duration: player.durationMs)
    }

    private func poke() {
        showControls = true
        hideTask?.cancel()
        hideTask = Task {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if !Task.isCancelled && player.isPlaying && scrubbing == nil { showControls = false }
        }
    }
}

// MARK: - Continuar ou começar do início

struct ResumeView: View {
    @Environment(AppModel.self) private var vm
    let prompt: ResumePrompt

    var body: some View {
        let progress = prompt.progress
        let item = prompt.queue[prompt.index]
        ZStack {
            C.shell
            RemoteImage(url: item.poster, fill: true).opacity(0.18).blur(radius: 20).clipped()
            HStack(spacing: 40) {
                PosterView(title: item.title, poster: item.poster).frame(width: 220)
                VStack(alignment: .leading, spacing: 8) {
                    if let s = item.subtitle { Text(s).font(.system(size: 15)).foregroundStyle(C.body) }
                    Text(item.title).font(.system(size: 28, weight: .semibold)).foregroundStyle(C.heading).lineLimit(2)
                    Text("Você parou em \(formatDuration(progress.position)) de \(formatDuration(progress.duration))")
                        .font(.system(size: 15)).foregroundStyle(C.body)
                    ProgressLine(value: Double(progress.position) / Double(max(progress.duration, 1))).frame(width: 420)
                    HStack(spacing: 12) {
                        Pill(active: true, action: { vm.resume(fromStart: false) }) {
                            Image(systemName: "play.fill")
                            Text("Continuar de \(formatDuration(progress.position))")
                        }
                        .keyboardShortcut(.defaultAction)
                        Pill(action: { vm.resume(fromStart: true) }) {
                            Image(systemName: "arrow.counterclockwise")
                            Text("Começar do início")
                        }
                        Pill("Cancelar", action: vm.cancelResume)
                    }
                    .padding(.top, 16)
                }
            }
            .padding(.horizontal, 96)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
