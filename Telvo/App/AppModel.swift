import Foundation
import Observation

enum Section: String, CaseIterable, Identifiable {
    case live = "TV"
    case series = "Séries"
    case movies = "Filmes"
    var id: Self { self }
}

/// Filtro único da lista de canais: substitui as abas Todos/Grupos/Favoritos.
enum LiveFilter: Hashable {
    case all, favorites
    case group(String)
}

enum Screen: Equatable {
    case hub              // Início: hero e fileiras
    case section          // Ao vivo, Filmes ou Séries
    case myList           // Minha lista do perfil
    case search           // busca geral
    case category(Section, String) // "Ver todos" de uma fileira (id da categoria ou nome do grupo)
    case settings         // listas
    case form(editing: Playlist?)
}

enum LiveTab: Hashable { case guide, grid }

enum CategorySort: String, CaseIterable { case recent = "Recentes", rating = "Nota", alpha = "A–Z" }

/// Teclas que o app trata em qualquer tela (monitor global em TelvoApp).
enum AppKey {
    case up, down, left, right, space, enter, escape, fullscreen, next, previous, volumeUp, volumeDown, mute, channels
}

struct PlaylistForm {
    var name = ""
    var url = ""
    var epgUrl = ""
    var userAgent = ""
    var autoUpdate = false
}

@MainActor
@Observable
final class AppModel {
    @ObservationIgnored private let store = Store()
    @ObservationIgnored private var xtream: Xtream?
    @ObservationIgnored private var byGroup: [String: [Channel]] = [:]
    @ObservationIgnored private var m3uEpgUrl: String?
    @ObservationIgnored private var playingList: [Channel] = []
    @ObservationIgnored private var sportsChannels: [Channel] = []
    // Dados completos da lista; channels/movies/seriesList são a visão do perfil (infantil filtra).
    @ObservationIgnored private var allChannels: [Channel] = []
    @ObservationIgnored private var allMovies: [VodItem] = []
    @ObservationIgnored private var allSeries: [VodItem] = []
    @ObservationIgnored private var allMovieCategories: [VodCategory] = []
    @ObservationIgnored private var allSeriesCategories: [VodCategory] = []
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var epgTask: Task<Void, Never>?
    @ObservationIgnored private var shortEpgTask: Task<Void, Never>?
    @ObservationIgnored private var sportsTask: Task<Void, Never>?
    @ObservationIgnored private var vodTask: Task<Void, Never>?
    @ObservationIgnored private var detailTask: Task<Void, Never>?
    @ObservationIgnored private var detailsInFlight = Set<String>()
    @ObservationIgnored private var seriesCache: [String: SeriesInfo] = [:]
    @ObservationIgnored private var trending: Tmdb.Trending?
    @ObservationIgnored private var moviesLoaded = false
    @ObservationIgnored private var seriesLoaded = false
    @ObservationIgnored private var clock: Timer?
    /// A tela do player ativo registra aqui o que fazer com cada tecla.
    @ObservationIgnored var keyHandler: ((AppKey) -> Bool)?

    var playlists: [Playlist] = []
    private(set) var screen: Screen = .hub
    private(set) var current: Playlist?
    private(set) var channels: [Channel] = []
    private(set) var groups: [String] = []
    private(set) var favorites: Set<String> = []
    private(set) var epg = Epg.empty
    private(set) var shortEpg: [String: [Programme]] = [:]
    private(set) var epgLoading = false
    private(set) var loading = false
    private(set) var progress: String?
    var error: String?
    private(set) var notice: String?

    // Perfis
    private(set) var profiles: [Profile] = []
    private(set) var profile: Profile
    /// Tela "Quem está assistindo?" por cima de tudo.
    var showProfiles = false
    /// Abrir a tela de perfis já no modo "Gerenciar perfis".
    var profilesManaging = false

    // Ao vivo
    private(set) var section: Section = .live
    var filter: LiveFilter = .all
    var liveTab: LiveTab = .guide
    var query = ""
    private(set) var playing: Channel?
    private(set) var playingNumber = 0
    var fullscreen = false {
        // Saiu da tela cheia: a prévia do hero volta parada (nunca toca sozinha).
        didSet { if oldValue && !fullscreen { previewActive = false } }
    }
    /// Prévia do hero do Ao vivo tocando. Só liga quando o usuário clica no ▶ da prévia;
    /// trocar de canal na página, sair da aba ou abrir um filme desliga (contas com 1 conexão).
    var previewActive = false
    /// Sidebar de canais aberta por cima do player ao vivo (tecla L).
    var channelSidebar = false
    var showEpg = true
    private(set) var now = nowMs()
    /// Jogos do dia achados no EPG dos canais de esporte.
    private(set) var games: [Game] = []

    // Filmes e séries
    private(set) var movieCategories: [VodCategory] = []
    private(set) var movies: [VodItem] = []
    private(set) var seriesCategories: [VodCategory] = []
    private(set) var seriesList: [VodItem] = []
    private(set) var vodLoading = false
    var vodCategory: String?
    private(set) var topMovies: [VodItem] = []
    private(set) var topSeries: [VodItem] = []
    /// true quando o top veio do TMDB ("da semana"); false = fallback pela nota.
    private(set) var topMoviesWeekly = false
    private(set) var topSeriesWeekly = false
    /// De onde veio o top: "da sua lista" (categoria TOP/semanal do fornecedor), "TMDB" ou nil (fallback).
    private(set) var topMoviesSource: String?
    private(set) var topSeriesSource: String?
    private(set) var recentMovies: [VodItem] = []
    private(set) var hotSeries: [VodItem] = []
    private(set) var details: [String: VodDetails] = [:]
    private(set) var myList: [VodItem] = []

    // Detalhes (modal) e player
    private(set) var detail: VodItem?
    private(set) var seriesInfo: SeriesInfo?
    private(set) var detailLoading = false
    var season = 1
    private(set) var vodPlayback: VodPlayback?
    private(set) var recents: [WatchProgress] = []
    private(set) var resumePrompt: ResumePrompt?

    // Busca e barra do topo
    var categorySort: CategorySort = .recent
    @ObservationIgnored private var categoryReturn: Screen = .hub
    var searchText = ""
    var searchRequest = 0
    /// A página rolou: a barra do topo ganha fundo.
    var navScrolled = false
    var tmdbKey: String

    var epgUrl: String? { current?.epgUrl ?? m3uEpgUrl ?? xtream?.xmltvUrl }
    var hasEpg: Bool { epgUrl != nil || xtream != nil }
    var hasVod: Bool { xtream != nil || !movies.isEmpty || !seriesList.isEmpty }
    var immersive: Bool { vodPlayback != nil || resumePrompt != nil || (screen == .section && section == .live && fullscreen) }

    init() {
        let store = self.store
        let list = store.profiles()
        let lastId = store.lastProfileId
        profiles = list
        profile = list.first { $0.id == lastId } ?? list[0]
        tmdbKey = store.tmdbKey
        playlists = store.playlists()
        favorites = store.favorites(profile.id)
        showProfiles = true // "Quem está assistindo?" sempre ao abrir
        clock = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.now = nowMs()
                self?.refreshGames()
            }
        }
        if let id = store.lastPlaylistId, let p = playlists.first(where: { $0.id == id }) { open(p) } else { screen = .settings }
    }

    // MARK: - Perfis

    func selectProfile(_ p: Profile) {
        profile = p
        store.lastProfileId = p.id
        favorites = store.favorites(p.id)
        reloadProfileData()
        applyProfileFilter()
        showProfiles = false
    }

    static let maxProfiles = 4

    @discardableResult
    func addProfile(name: String, emoji: String, color: Int, kids: Bool) -> Profile? {
        guard profiles.count < Self.maxProfiles else { return nil }
        let p = Profile(id: UUID().uuidString, name: name.isEmpty ? "Perfil \(profiles.count + 1)" : name, emoji: emoji, color: color, kids: kids)
        profiles.append(p)
        store.saveProfiles(profiles)
        return p
    }

    func updateProfile(_ p: Profile) {
        guard let i = profiles.firstIndex(where: { $0.id == p.id }) else { return }
        profiles[i] = p
        store.saveProfiles(profiles)
        if profile.id == p.id {
            let kidsChanged = profile.kids != p.kids
            profile = p
            if kidsChanged { applyProfileFilter() }
        }
    }

    func deleteProfile(_ p: Profile) {
        guard profiles.count > 1 else { return }
        profiles.removeAll { $0.id == p.id }
        store.saveProfiles(profiles)
        store.deleteProfileData(p.id)
        if profile.id == p.id {
            profile = profiles[0]
            store.lastProfileId = profile.id
            favorites = store.favorites(profile.id)
            reloadProfileData()
            applyProfileFilter()
        }
    }

    // MARK: - Perfil infantil

    private static let kidsRegex = try! NSRegularExpression(
        pattern: "infantil|kids|desenho|anima|crian|disney|cartoon|nick|discovery kids|gloob", options: .caseInsensitive)

    static func isKids(_ name: String) -> Bool { matches(kidsRegex, name) }

    /// Perfil infantil ligado e nada na lista bate com as categorias infantis.
    var kidsEmpty: Bool {
        profile.kids && channels.isEmpty && movies.isEmpty && seriesList.isEmpty
            && !(allChannels.isEmpty && allMovies.isEmpty && allSeries.isEmpty)
    }

    /// Aplica o filtro do perfil (infantil = só categorias infantis) sobre os dados completos.
    private func applyProfileFilter() {
        let kids = profile.kids
        let live = kids ? allChannels.filter { Self.isKids($0.group) } : allChannels
        channels = live
        byGroup = Dictionary(grouping: live, by: \.group)
        var seen = Set<String>()
        groups = live.compactMap { seen.insert($0.group).inserted ? $0.group : nil }
        sportsChannels = kids ? [] : live.filter(Self.isSport)
        if !playingList.isEmpty { playingList = channels }
        if kids, let p = playing, !live.contains(where: { $0.url == p.url }) { playing = nil; playingList = [] }
        if case .group(let g) = filter, byGroup[g] == nil { filter = .all }
        func vod(_ cats: [VodCategory], _ items: [VodItem]) -> ([VodCategory], [VodItem]) {
            guard kids else { return (cats, items) }
            let ok = Set(cats.filter { Self.isKids($0.name) }.map(\.id))
            return (cats.filter { ok.contains($0.id) }, items.filter { ok.contains($0.categoryId) })
        }
        (movieCategories, movies) = vod(allMovieCategories, allMovies)
        (seriesCategories, seriesList) = vod(allSeriesCategories, allSeries)
        if let c = vodCategory, !(movieCategories + seriesCategories).contains(where: { $0.id == c }) { vodCategory = nil }
        computeTops()
        refreshGames()
    }

    private func reloadProfileData() {
        if let id = current?.id {
            recents = store.recents(profile.id, id)
            myList = store.myList(profile.id, id)
        } else {
            recents = []; myList = []
        }
        refreshGames()
    }

    // MARK: - Navegação

    func go(_ s: Screen) {
        clearMessages()
        detail = nil
        fullscreen = false
        navScrolled = false
        screen = s
    }

    func openSection(_ s: Section) {
        detail = nil
        navScrolled = false
        if screen != .section || section != s { vodCategory = nil }
        screen = .section
        section = s
        if s != .live { ensureVod() }
    }

    /// "Ver todos ›": tela da categoria com grade completa e "Organizar".
    func openCategory(_ s: Section, _ id: String) {
        if case .category = screen {} else { categoryReturn = screen }
        categorySort = .recent
        go(.category(s, id))
        if s != .live { ensureVod() }
    }

    func closeCategory() { go(categoryReturn) }

    func categoryTitle(_ s: Section, _ id: String) -> String {
        s == .live ? id : shortCategory(vodCategories(for: s).first { $0.id == id }?.name ?? "")
    }

    func categoryChannels(_ group: String) -> [Channel] {
        let list = byGroup[group] ?? []
        return categorySort == .alpha ? list.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending } : list
    }

    func categoryItems(_ s: Section, _ id: String) -> [VodItem] {
        let list = (s == .movies ? movies : seriesList).filter { $0.categoryId == id }
        switch categorySort {
        case .recent: return list.contains { $0.added != nil } ? list.sorted { ($0.added ?? 0) > ($1.added ?? 0) } : list
        case .rating: return list.sorted { $0.ratingValue > $1.ratingValue }
        case .alpha: return list.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        }
    }

    func openSearch() {
        go(.search)
        ensureVod()
        searchRequest += 1
    }

    // MARK: - Ao vivo

    func visibleChannels() -> [Channel] {
        let q = normalize(query)
        // Buscando, procura em todos os canais.
        let base: [Channel]
        if !q.isEmpty { base = channels } else {
            switch filter {
            case .all: base = channels
            case .favorites: base = channels.filter { favorites.contains($0.url) }
            case .group(let g): base = byGroup[g] ?? []
            }
        }
        return q.isEmpty ? base : base.filter { normalize($0.name).contains(q) }
    }

    func groupSize(_ name: String) -> Int { byGroup[name]?.count ?? 0 }
    var favoritesCount: Int { channels.filter { favorites.contains($0.url) }.count }
    func number(of channel: Channel) -> Int { (channels.firstIndex { $0.url == channel.url } ?? -1) + 1 }

    var filterTitle: String {
        switch filter {
        case .all: return "Todos os canais"
        case .favorites: return "Favoritos"
        case .group(let g): return g
        }
    }

    /// "Ao vivo agora" do Início: favoritos primeiro, depois os primeiros canais.
    func liveNow(limit: Int = 20) -> [Channel] {
        let favs = channels.filter { favorites.contains($0.url) }
        var seen = Set(favs.map(\.url))
        let rest = channels.prefix(limit * 2).filter { seen.insert($0.url).inserted }
        return Array((favs + rest).prefix(limit))
    }

    func programmes(_ channel: Channel) -> [Programme] {
        let list = epg.programmes(channel)
        return list.isEmpty ? shortEpg[channel.url] ?? [] : list
    }

    func nowFor(_ channel: Channel) -> Programme? { programmes(channel).first { now >= $0.start && now < $0.stop } }
    func nextFor(_ channel: Channel) -> Programme? { programmes(channel).first { $0.start >= now } }

    // Clique num canal novo toca na prévia; no que já está tocando abre a tela cheia.
    /// ▶ da prévia do hero: toca o canal ali mesmo, sem tela cheia.
    func startPreview(_ channel: Channel) {
        if channel.url != playing?.url {
            let list = channels.contains { $0.url == channel.url } ? channels : [channel]
            if let i = list.firstIndex(where: { $0.url == channel.url }) { setPlaying(list, i) }
        }
        previewActive = true
    }

    func select(_ list: [Channel], _ index: Int) {
        if list[index].url == playing?.url { fullscreen = true } else { setPlaying(list, index) }
    }

    /// Abre o canal direto, tocando em tela cheia (cards do Início, jogos, busca).
    func watch(_ channel: Channel) {
        detail = nil
        screen = .section
        section = .live
        let list = channels.contains { $0.url == channel.url } ? channels : [channel]
        if let i = list.firstIndex(where: { $0.url == channel.url }) { setPlaying(list, i) }
        fullscreen = true
    }

    func zap(_ delta: Int) {
        guard let index = playingList.firstIndex(where: { $0.url == playing?.url }) else { return }
        setPlaying(playingList, index + delta)
    }

    func toggleFavorite(_ channel: Channel) {
        if favorites.contains(channel.url) { favorites.remove(channel.url) } else { favorites.insert(channel.url) }
        store.saveFavorites(profile.id, favorites)
        refreshGames()
    }

    // MARK: - Jogos do dia (EPG dos canais de esporte)

    private static let sportRegex = try! NSRegularExpression(
        pattern: "esporte|sport|premiere|espn|combate|futebol|band ?sports|tnt sports|dazn|cazé|caze|paramount|prime video|globo",
        options: .caseInsensitive)
    private static let topCategoryRegex = try! NSRegularExpression(
        pattern: #"top\s*\d+|semanal|em alta|mais vistos|trending"#, options: .caseInsensitive)
    private static let matchRegex = try! NSRegularExpression(pattern: #"\S.+\s(x|vs\.?|×)\s.+\S"#, options: .caseInsensitive)
    private static let versusRegex = try! NSRegularExpression(pattern: #"\s(?:x|vs\.?|×)\s"#, options: .caseInsensitive)

    private static func matches(_ re: NSRegularExpression, _ text: String) -> Bool {
        re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    private static func isSport(_ c: Channel) -> Bool { matches(sportRegex, c.group) || matches(sportRegex, c.name) }

    /// "Brasileirão: Flamengo x Palmeiras" -> ("Brasileirão", "Flamengo", "Palmeiras").
    static func parseGame(_ title: String) -> (league: String?, home: String, away: String)? {
        guard matches(matchRegex, title) else { return nil }
        var league: String?
        var matchup = title
        for sep in [":", " - ", " – ", " | "] {
            let parts = matchup.components(separatedBy: sep)
            guard parts.count >= 2 else { continue }
            if let i = parts.firstIndex(where: { matches(matchRegex, $0) }) {
                let others = parts.enumerated().filter { $0.offset != i }.map { $0.element.trimmingCharacters(in: .whitespaces) }
                if i > 0, league == nil { league = others.first }
                matchup = parts[i]
                break
            }
        }
        guard let r = versusRegex.firstMatch(in: matchup, range: NSRange(matchup.startIndex..., in: matchup)),
              let range = Range(r.range, in: matchup) else { return nil }
        func clean(_ s: Substring) -> String {
            s.replacingOccurrences(of: #"\((ao vivo|vivo|ve|hd|fhd|4k|reprise|vt)\)|\[[^\]]*\]"#, with: "", options: [.regularExpression, .caseInsensitive])
                .trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        }
        let home = clean(matchup[..<range.lowerBound]), away = clean(matchup[range.upperBound...])
        guard !home.isEmpty, !away.isEmpty, home.count < 40, away.count < 40 else { return nil }
        return (league?.isEmpty == false ? league : nil, home, away)
    }

    func refreshGames() {
        let endOfDay = Int64(Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: Date()))!
            .timeIntervalSince1970 * 1000)
        var found: [String: (Programme, (league: String?, home: String, away: String), [Channel])] = [:]
        var order: [String] = []
        for c in sportsChannels {
            for p in programmes(c) where p.stop > now && p.start < endOfDay {
                guard let g = Self.parseGame(p.title) else { continue }
                let key = "\(normalize(g.home))|\(normalize(g.away))|\(p.start / 3_600_000)"
                if found[key] == nil { found[key] = (p, g, []); order.append(key) }
                found[key]?.2.append(c)
            }
        }
        games = order.compactMap { k -> Game? in
            guard let (p, g, list) = found[k] else { return nil }
            let main = list.first { favorites.contains($0.url) } ?? list[0]
            return Game(id: k, home: g.home, away: g.away, league: g.league, start: p.start, stop: p.stop,
                        channel: main, others: list.filter { $0.url != main.url })
        }
        .sorted { a, b in
            let la = a.isLive(now), lb = b.isLive(now)
            return la != lb ? la : a.start < b.start
        }
        .prefix(30).map { $0 }
        #if DEBUG
        NSLog("[Telvo] esportes: %d canais, %d jogos", sportsChannels.count, games.count)
        #endif
    }

    /// Xtream: o EPG completo pode não ter vindo; busca o curto só dos canais de esporte (até 40).
    private func loadSportsEpg() {
        guard let xt = xtream else { refreshGames(); return }
        let wanted = sportsChannels.filter { c in
            c.streamId != nil && epg.programmes(c).isEmpty && !(shortEpg[c.url]?.contains { $0.stop > now } ?? false)
        }.prefix(40)
        guard !wanted.isEmpty else { refreshGames(); return }
        sportsTask?.cancel()
        sportsTask = Task {
            for chunk in stride(from: 0, to: wanted.count, by: 8).map({ Array(wanted.dropFirst($0).prefix(8)) }) {
                let results = await withTaskGroup(of: (String, [Programme]?).self) { group in
                    for c in chunk { group.addTask { (c.url, try? await xt.shortEpg(c.streamId!)) } }
                    var out: [(String, [Programme]?)] = []
                    for await r in group { out.append(r) }
                    return out
                }
                if Task.isCancelled { return }
                for (url, list) in results { if let list, !list.isEmpty { shortEpg[url] = list } }
                refreshGames()
            }
        }
    }

    // MARK: - Filmes e séries

    func vodCategories(for s: Section) -> [VodCategory] { s == .movies ? movieCategories : seriesCategories }

    func vodItems() -> [VodItem] {
        let base = section == .movies ? movies : seriesList
        return vodCategory.map { id in base.filter { $0.categoryId == id } } ?? base
    }

    func vodCounts() -> [String: Int] {
        Dictionary(grouping: section == .movies ? movies : seriesList, by: \.categoryId).mapValues(\.count)
    }

    /// Destaques do hero: o Início alterna entre os tops; Filmes e Séries mostram o próprio top.
    /// Slider do topo: sugestões famosas sorteadas (não é o Top 10). O sorteio é feito uma vez por
    /// abertura do app / troca de perfil (pickHeroes) e fica estável enquanto o app está aberto.
    /// Quem já carregou os detalhes e não tem imagem boa (backdrop) sai do slider.
    func featured(_ kind: Section?) -> [VodItem] {
        let picks: [VodItem]
        switch kind {
        case .movies: picks = heroMovies
        case .series: picks = heroSeries
        default: picks = heroMixed
        }
        let good = picks.filter { item in
            guard item.backdrop == nil, let d = details[item.key] else { return true }
            return d.backdrop != nil
        }
        return Array((good.count >= 3 ? good : picks).prefix(6))
    }

    @ObservationIgnored private var heroMovies: [VodItem] = []
    @ObservationIgnored private var heroSeries: [VodItem] = []
    @ObservationIgnored private var heroMixed: [VodItem] = []
    @ObservationIgnored private var heroPoolKey = ""
    /// Já mostrados nesta sessão: um novo sorteio (troca de perfil) evita repetir.
    @ObservationIgnored private var heroShown = Set<String>()

    private func pickHeroes() {
        let key = "\(profile.id)|\(current?.id ?? "")|\(movies.count)|\(seriesList.count)|\(trending != nil)"
        guard key != heroPoolKey else { return }
        heroPoolKey = key
        let thisYear = Calendar.current.component(.year, from: Date())
        func popularKeys(_ ranking: [[String]]?) -> Set<String> {
            Set((ranking ?? []).flatMap { $0.map(titleKey) }.filter { !$0.isEmpty })
        }
        func candidates(_ list: [VodItem], popular: Set<String>, count: Int) -> [VodItem] {
            func pool(_ minRating: Double) -> [VodItem] {
                list.filter { i in
                    guard i.poster != nil, i.ratingValue >= minRating, i.ratingValue < 10 else { return false }
                    if let y = i.year.flatMap({ Int($0.prefix(4)) }), y < thisYear - 5 { return false }
                    return true
                }
            }
            var base = pool(7)
            if base.count < count * 2 { base = pool(6.5) }
            if base.isEmpty { base = list.filter { $0.poster != nil } }
            // Sorteio: famosos do TMDB primeiro, depois quem tem backdrop; sem repetir o que já saiu.
            let fresh = base.filter { !heroShown.contains($0.key) }
            let shuffled = (fresh.count >= count ? fresh : base).shuffled()
            func rank(_ i: VodItem) -> Int {
                (popular.contains(titleKey(i.name)) ? 0 : 2) + (i.backdrop != nil ? 0 : 1)
            }
            let ordered = shuffled.enumerated().sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }.map(\.element)
            return Array(ordered.prefix(count))
        }
        heroMovies = candidates(movies, popular: popularKeys(trending?.popularMovies), count: 8)
        heroSeries = candidates(seriesList, popular: popularKeys(trending?.popularSeries), count: 8)
        var mixed: [VodItem] = []
        for i in 0..<4 {
            if i < heroMovies.count { mixed.append(heroMovies[(i + 4) % heroMovies.count]) }
            if i < heroSeries.count { mixed.append(heroSeries[(i + 4) % heroSeries.count]) }
        }
        heroMixed = mixed
        for item in heroMovies + heroSeries + heroMixed { heroShown.insert(item.key) }
        // Detalhes (backdrop, sinopse, duração/temporadas) só para os sorteados.
        (heroMovies + heroSeries).forEach(loadDetails)
    }

    /// Posição no top da semana (só quando veio do TMDB).
    func weeklyRank(_ item: VodItem) -> Int? {
        if item.isSeries { return topSeriesWeekly ? topSeries.firstIndex { $0.id == item.id }.map { $0 + 1 } : nil }
        return topMoviesWeekly ? topMovies.firstIndex { $0.id == item.id }.map { $0 + 1 } : nil
    }

    /// Dados do item com o que veio de get_vod_info / get_series_info.
    func info(_ item: VodItem) -> VodDetails {
        let d = details[item.key] ?? VodDetails()
        return VodDetails(plot: d.plot ?? item.plot, backdrop: d.backdrop ?? item.backdrop, duration: d.duration,
                          year: item.year ?? d.year, rating: item.rating ?? d.rating, genre: item.genre ?? d.genre,
                          seasons: d.seasons)
    }

    func loadDetails(_ item: VodItem) {
        guard let xt = xtream, details[item.key] == nil, !detailsInFlight.contains(item.key) else { return }
        if item.url != nil && item.isSeries { return } // episódio solto de M3U
        detailsInFlight.insert(item.key)
        Task {
            defer { detailsInFlight.remove(item.key) }
            if item.isSeries {
                if let s = try? await xt.seriesInfo(item.id) {
                    seriesCache[item.id] = s
                    details[item.key] = s.details
                }
            } else if let d = try? await xt.vodInfo(item.id) {
                details[item.key] = d
            }
        }
    }

    func moreLike(_ item: VodItem) -> [VodItem] {
        let base = item.isSeries ? seriesList : movies
        return Array(base.filter { $0.categoryId == item.categoryId && $0.id != item.id }.prefix(24))
    }

    /// Abre o modal de detalhes (séries carregam temporadas e episódios).
    func openDetail(_ item: VodItem) {
        detail = item
        seriesInfo = nil
        loadDetails(item)
        guard item.isSeries, item.url == nil, let xt = xtream else { return }
        if let cached = seriesCache[item.id] { applySeries(cached, item); return }
        detailTask?.cancel()
        detailTask = Task {
            detailLoading = true
            defer { detailLoading = false }
            do {
                let info = try await xt.seriesInfo(item.id)
                guard !Task.isCancelled else { return }
                seriesCache[item.id] = info
                details[item.key] = info.details
                applySeries(info, item)
            } catch {
                if !Task.isCancelled { self.error = "Não consegui abrir a série: \(describe(error))" }
            }
        }
    }

    private func applySeries(_ info: SeriesInfo, _ item: VodItem) {
        seriesInfo = info
        if let r = continueFor(item), let ep = info.episodes.values.joined().first(where: { $0.url == r.item.url }) {
            season = ep.season
        } else {
            season = info.seasons.first { $0 > 0 } ?? info.seasons.first ?? 1
        }
    }

    func closeDetail() { detail = nil; detailTask?.cancel() }

    /// Progresso salvo: do filme, ou do último episódio visto da série.
    func continueFor(_ item: VodItem) -> WatchProgress? {
        if let url = item.url { return recents.first { $0.item.url == url } }
        return recents.first { $0.item.seriesId == item.id }
    }

    /// Botão Assistir: filmes tocam (continuando se houver progresso); séries tocam o episódio
    /// salvo ou o primeiro, e sem episódios carregados abrem os detalhes.
    func play(_ item: VodItem) {
        if let url = item.url {
            let saved = recents.first { $0.item.url == url }
            startPlayback([Playable(title: item.title, subtitle: item.year ?? item.genre, url: url, poster: item.poster)], 0,
                          startMs: saved?.position ?? 0)
            return
        }
        guard let info = seriesInfo, detail?.id == item.id else { openDetail(item); return }
        if let r = continueFor(item) {
            for s in info.seasons {
                let eps = info.episodes[s] ?? []
                if let i = eps.firstIndex(where: { $0.url == r.item.url }) {
                    season = s
                    playEpisode(eps, i, startMs: r.position)
                    return
                }
            }
        }
        let first = info.seasons.first { $0 > 0 } ?? info.seasons.first ?? 1
        if let eps = info.episodes[first], !eps.isEmpty { playEpisode(eps, 0) }
    }

    func playEpisode(_ episodes: [Episode], _ index: Int, startMs: Int64? = nil) {
        let series = detail
        let queue = episodes.map { e in
            let title = e.title.components(separatedBy: " - ").last ?? e.title
            return Playable(title: "T\(e.season) E\(e.number) · \(title)", subtitle: series?.title, url: e.url,
                            poster: series?.poster, seriesId: series?.id)
        }
        startPlayback(queue, index, startMs: startMs)
    }

    // MARK: - Minha lista

    func inMyList(_ item: VodItem) -> Bool { myList.contains { $0.key == item.key } }

    func toggleMyList(_ item: VodItem) {
        if inMyList(item) { myList.removeAll { $0.key == item.key } } else { myList.insert(item, at: 0) }
        if let id = current?.id { store.saveMyList(profile.id, id, myList) }
    }

    // MARK: - Recentes / continuar assistindo

    func openRecent(_ progress: WatchProgress) { startPlayback([progress.item], 0, startMs: progress.position) }

    func removeRecent(_ progress: WatchProgress) { updateRecents(recents.filter { $0.item.url != progress.item.url }) }

    func resume(fromStart: Bool) {
        guard let prompt = resumePrompt else { return }
        resumePrompt = nil
        vodPlayback = VodPlayback(queue: prompt.queue, index: prompt.index, startMs: fromStart ? 0 : prompt.progress.position)
    }

    func cancelResume() { resumePrompt = nil }

    // Chamado pelo player a cada 15 s e ao sair. Abaixo de 15 s não vale guardar;
    // depois de 95% o filme conta como assistido e sai dos recentes.
    func saveProgress(_ item: Playable, position: Int64, duration: Int64) {
        guard duration > 0, position >= 15_000 else { return }
        let rest = recents.filter { $0.item.url != item.url }
        updateRecents(Double(position) >= Double(duration) * 0.95
            ? rest
            : [WatchProgress(item: item, position: position, duration: duration, updatedAt: nowMs())] + rest)
    }

    /// startMs definido = o usuário já escolheu (botão "Continuar de"); nil = pergunta se houver progresso.
    private func startPlayback(_ queue: [Playable], _ index: Int, startMs: Int64? = nil) {
        // Filme/episódio: nenhuma prévia ou canal ao vivo pode continuar ocupando a conexão.
        previewActive = false
        VideoPlayer.stopOthers(than: nil)
        if let startMs {
            vodPlayback = VodPlayback(queue: queue, index: index, startMs: startMs)
        } else if let saved = recents.first(where: { $0.item.url == queue[index].url }) {
            resumePrompt = ResumePrompt(queue: queue, index: index, progress: saved)
        } else {
            vodPlayback = VodPlayback(queue: queue, index: index)
        }
    }

    private func updateRecents(_ list: [WatchProgress]) {
        guard let id = current?.id else { return }
        recents = Array(list.prefix(50))
        store.saveRecents(profile.id, id, recents)
    }

    func nextVod(_ delta: Int) {
        guard var p = vodPlayback else { return }
        let i = p.index + delta
        guard p.queue.indices.contains(i) else { return }
        p.index = i
        p.startMs = 0
        vodPlayback = p
    }

    func closePlayer() { vodPlayback = nil }

    // MARK: - Listas e configurações

    func newPlaylist() { go(.form(editing: nil)) }
    func edit(_ p: Playlist) { go(.form(editing: p)) }
    func openSettings() { go(.settings) }

    func saveTmdbKey(_ key: String) {
        tmdbKey = key.trimmingCharacters(in: .whitespacesAndNewlines)
        store.tmdbKey = tmdbKey
        trending = nil
        loadTrending()
        notice = tmdbKey.isEmpty ? "Chave TMDB removida" : "Chave TMDB salva"
    }

    /// Volta para o Início. Sem lista aberta, o Início é a tela de listas.
    func goHome() {
        fullscreen = false
        vodPlayback = nil
        resumePrompt = nil
        go(current == nil ? .settings : .hub)
    }

    func save(_ editing: Playlist?, _ form: PlaylistForm) {
        let url = form.url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !url.isEmpty else {
            error = "Informe a URL da lista"
            return
        }
        var p = editing ?? Playlist(id: UUID().uuidString, name: "", url: url, epgUrl: nil, userAgent: nil,
                                    autoUpdate: false, addedAt: nowMs(), updatedAt: 0, channelCount: 0)
        let name = form.name.trimmingCharacters(in: .whitespaces)
        p.name = name.isEmpty ? nameFromUrl(url) : name
        p.url = url
        p.epgUrl = form.epgUrl.trimmingCharacters(in: .whitespaces).nilIfEmpty
        p.userAgent = form.userAgent.trimmingCharacters(in: .whitespaces).nilIfEmpty
        p.autoUpdate = form.autoUpdate
        let target = p
        loadTask?.cancel()
        loadTask = Task {
            loading = true
            clearMessages()
            defer { loading = false; progress = nil }
            do {
                var saved = target
                let download = editing == nil || editing?.url != target.url || editing?.userAgent != target.userAgent
                if download {
                    if let xt = store.xtream(target) {
                        progress = "Conferindo a conta…"
                        try await xt.checkAccount()
                        xt.clearCache()
                    }
                    let count = try await loadLive(target, force: true, apply: false)
                    saved.channelCount = count
                    saved.updatedAt = nowMs()
                }
                upsert(saved)
                if editing == nil {
                    current = nil
                    open(saved)
                } else {
                    // Força recarregar na próxima vez que abrir.
                    if current?.id == saved.id { current = nil }
                    screen = .settings
                }
            } catch {
                if !Task.isCancelled { self.error = "Não consegui carregar a lista: \(describe(error))" }
            }
        }
    }

    func refresh(_ p: Playlist, quiet: Bool = false) {
        Task {
            if !quiet { loading = true; clearMessages() }
            defer { if !quiet { loading = false; progress = nil } }
            do {
                let isCurrent = current?.id == p.id
                store.xtream(p)?.clearCache()
                let count = try await loadLive(p, force: true, apply: isCurrent)
                var updated = p
                updated.channelCount = count
                updated.updatedAt = nowMs()
                upsert(updated)
                if isCurrent {
                    current = updated
                    loadEpg(updated, force: !quiet)
                    ensureVod()
                }
                if !quiet { notice = "\"\(p.name)\" atualizada: \(count) canais ao vivo" }
            } catch {
                if !quiet { self.error = "Não consegui atualizar: \(describe(error))" }
            }
        }
    }

    func delete(_ p: Playlist) {
        store.delete(p)
        playlists.removeAll { $0.id == p.id }
        store.savePlaylists(playlists)
        if store.lastPlaylistId == p.id { store.lastPlaylistId = nil }
        if current?.id == p.id {
            current = nil
            allChannels = []
            channels = []
            playing = nil
            resetVod()
        }
    }

    func open(_ p: Playlist) {
        if current?.id == p.id && !channels.isEmpty {
            enterHub()
            return
        }
        loadTask?.cancel()
        loadTask = Task {
            loading = true
            clearMessages()
            defer { loading = false; progress = nil }
            do {
                let count = try await loadLive(p, force: false, apply: true)
                var latest = p
                latest.channelCount = count
                if latest != p { upsert(latest) }
                current = latest
                store.lastPlaylistId = latest.id
                reloadProfileData()
                section = .live
                let last = store.lastChannel(latest.id)
                if let index = channels.firstIndex(where: { $0.url == last }) { setPlaying(channels, index) } else { playing = nil }
                enterHub()
                loadEpg(latest, force: false)
                ensureVod()
                if latest.autoUpdate && latest.updatedAt > 0 { refresh(latest, quiet: true) }
            } catch {
                if !Task.isCancelled {
                    self.error = "Não consegui abrir a lista: \(describe(error))"
                    screen = .settings
                }
            }
        }
    }

    /// Esc: volta um nível, como o botão Voltar do controle no Android.
    func back() {
        if showProfiles { showProfiles = false }
        else if resumePrompt != nil { resumePrompt = nil }
        else if vodPlayback != nil { vodPlayback = nil }
        else if channelSidebar { channelSidebar = false }
        else if fullscreen { fullscreen = false }
        else if detail != nil { closeDetail() }
        else if case .form = screen { screen = .settings }
        else if screen == .settings { if current != nil { go(.hub) } }
        else if screen == .search { if !searchText.isEmpty { searchText = "" } else { go(.hub) } }
        else if screen == .myList { go(.hub) }
        else if case .category = screen { closeCategory() }
        else if screen == .section {
            if section == .live && !query.isEmpty { query = "" }
            else if section != .live && vodCategory != nil { vodCategory = nil }
            else { go(.hub) }
        }
    }

    // MARK: - Internos

    // Carrega os canais ao vivo: pela API se for Xtream, senão pelo M3U (cache ou download).
    private func loadLive(_ p: Playlist, force: Bool, apply: Bool) async throws -> Int {
        if let xt = store.xtream(p) {
            progress = "Baixando canais…"
            let live = try await xt.live(force: force)
            if apply {
                xtream = xt
                m3uEpgUrl = nil
                resetVod()
                applyLive(live)
            }
            return live.count
        }
        let store = self.store
        var m3u = force ? nil : store.loadCached(p)
        if m3u == nil {
            m3u = try await store.download(p) { bytes in
                Task { @MainActor [weak self] in self?.progress = "Baixando lista… \(bytes / 1_000_000) MB" }
            }
        }
        guard let m3u else { throw AppError("lista vazia") }
        if apply {
            xtream = nil
            m3uEpgUrl = m3u.epgUrl
            resetVod()
            applyM3U(m3u)
        }
        return m3u.channels.filter { $0.kind == .live }.count
    }

    private func applyLive(_ list: [Channel]) {
        allChannels = list
        applyProfileFilter()
    }

    // Numa lista M3U comum, filmes e episódios soltos viram itens de VOD agrupados pelo group-title.
    private func applyM3U(_ m3u: M3U) {
        applyLive(m3u.channels.filter { $0.kind == .live })
        func vod(_ kind: Kind) -> ([VodCategory], [VodItem]) {
            let items = m3u.channels.filter { $0.kind == kind }.map {
                VodItem(id: $0.url, name: $0.name, poster: $0.logo, categoryId: $0.group, url: $0.url, isSeries: kind == .series)
            }
            var seen = Set<String>()
            let cats = items.compactMap { seen.insert($0.categoryId).inserted ? VodCategory(id: $0.categoryId, name: $0.categoryId) : nil }
            return (cats, items)
        }
        (allMovieCategories, allMovies) = vod(.movie)
        (allSeriesCategories, allSeries) = vod(.series)
        moviesLoaded = true
        seriesLoaded = true
        applyProfileFilter()
    }

    private func resetVod() {
        vodTask?.cancel()
        vodTask = nil
        allMovieCategories = []; allMovies = []
        allSeriesCategories = []; allSeries = []
        movieCategories = []; movies = []
        seriesCategories = []; seriesList = []
        moviesLoaded = false; seriesLoaded = false
        detail = nil; seriesInfo = nil
        seriesCache = [:]; details = [:]
        shortEpg = [:]
        computeTops()
    }

    /// Xtream: baixa filmes e séries em segundo plano (o Início precisa dos dois para o hero).
    private func ensureVod() {
        guard let xt = xtream, !(moviesLoaded && seriesLoaded), vodTask == nil else { return }
        vodTask = Task {
            vodLoading = true
            defer { vodLoading = false; progress = nil; vodTask = nil }
            do {
                if !moviesLoaded {
                    progress = "Baixando filmes…"
                    let (cats, items) = try await xt.movies(force: false)
                    guard !Task.isCancelled else { return }
                    allMovieCategories = cats; allMovies = items; moviesLoaded = true
                    applyProfileFilter()
                }
                if !seriesLoaded {
                    progress = "Baixando séries…"
                    let (cats, items) = try await xt.series(force: false)
                    guard !Task.isCancelled else { return }
                    allSeriesCategories = cats; allSeries = items; seriesLoaded = true
                    applyProfileFilter()
                }
                loadTrending()
            } catch {
                if !Task.isCancelled { self.error = "Não consegui carregar filmes e séries: \(describe(error))" }
            }
        }
    }

    private func loadTrending() {
        let key = tmdbKey
        guard !key.isEmpty else { trending = nil; computeTops(); return }
        Task {
            trending = await Tmdb.trending(apiKey: key)
            computeTops()
        }
    }

    /// Tops e fileiras derivadas. Com o TMDB: o "da semana" casado com a lista; sem ele, a nota
    /// dos adicionados mais recentemente.
    private func computeTops() {
        defer { pickHeroes() }
        func byAdded(_ list: [VodItem]) -> [VodItem] {
            list.contains { $0.added != nil } ? list.sorted { ($0.added ?? 0) > ($1.added ?? 0) } : list
        }
        func fallback(_ list: [VodItem]) -> [VodItem] {
            // Nota 10 cravada costuma ser lixo do painel: fica atrás das notas "de verdade".
            func score(_ i: VodItem) -> Double { i.ratingValue >= 10 ? 5 : i.ratingValue }
            return Array(byAdded(list).prefix(300).filter { $0.poster != nil }.sorted { score($0) > score($1) }.prefix(10))
        }
        func weekly(_ ranking: [[String]], _ list: [VodItem]) -> [VodItem] {
            var index: [String: VodItem] = [:]
            for item in list { let k = titleKey(item.name); if !k.isEmpty, index[k] == nil { index[k] = item } }
            var out: [VodItem] = []
            for names in ranking {
                if let hit = names.lazy.compactMap({ index[titleKey($0)] }).first, !out.contains(where: { $0.id == hit.id }) {
                    out.append(hit)
                }
                if out.count == 10 { break }
            }
            return out
        }
        // 1) Categoria do próprio fornecedor ("TOP 20 SEMANAL", "Em alta"...), na ordem do servidor.
        func fromList(_ cats: [VodCategory], _ list: [VodItem]) -> [VodItem] {
            for c in cats where Self.matches(Self.topCategoryRegex, c.name) {
                let items = list.filter { $0.categoryId == c.id }
                if !items.isEmpty { return Array(items.prefix(10)) }
            }
            return []
        }
        func pick(_ cats: [VodCategory], _ list: [VodItem], _ ranking: [[String]]?) -> ([VodItem], String?) {
            let own = fromList(cats, list)
            if !own.isEmpty { return (own, "da sua lista") }
            let tmdb = ranking.map { weekly($0, list) } ?? []
            if !tmdb.isEmpty { return (tmdb, "TMDB") }
            return (fallback(list), nil)
        }
        (topMovies, topMoviesSource) = pick(movieCategories, movies, trending?.movies)
        (topSeries, topSeriesSource) = pick(seriesCategories, seriesList, trending?.series)
        topMoviesWeekly = topMoviesSource != nil
        topSeriesWeekly = topSeriesSource != nil
        recentMovies = Array(byAdded(movies).prefix(30))
        hotSeries = Array(byAdded(seriesList).prefix(30))
    }

    private func enterHub() {
        query = ""
        fullscreen = false
        screen = .hub
    }

    private func setPlaying(_ list: [Channel], _ index: Int) {
        guard !list.isEmpty else { return }
        let i = ((index % list.count) + list.count) % list.count
        let channel = list[i]
        playingList = list
        if !fullscreen && channel.url != playing?.url { previewActive = false }
        playing = channel
        playingNumber = number(of: channel)
        if let id = current?.id { store.setLastChannel(id, url: channel.url) }
        loadShortEpg(channel)
    }

    // Servidores Xtream sem xmltv.php: busca o guia do canal na hora em que ele toca.
    private func loadShortEpg(_ channel: Channel) {
        guard let xt = xtream, let id = channel.streamId else { return }
        if !epg.isEmpty && !epg.programmes(channel).isEmpty { return }
        if let known = shortEpg[channel.url], known.contains(where: { $0.stop > now }) { return }
        shortEpgTask?.cancel()
        shortEpgTask = Task {
            if let list = try? await xt.shortEpg(id), !Task.isCancelled { shortEpg[channel.url] = list }
        }
    }

    private func loadEpg(_ p: Playlist, force: Bool) {
        epgTask?.cancel()
        guard let url = p.epgUrl ?? m3uEpgUrl ?? xtream?.xmltvUrl else {
            epg = .empty
            loadSportsEpg()
            return
        }
        let store = self.store
        let channels = self.allChannels
        epgTask = Task {
            epgLoading = true
            defer { epgLoading = false }
            do {
                epg = try await Task.detached { try await store.loadEpg(p, url: url, channels: channels, force: force) }.value
            } catch {
                if !Task.isCancelled && (p.epgUrl ?? m3uEpgUrl) != nil { self.error = "Não consegui carregar o guia: \(describe(error))" }
            }
            if !Task.isCancelled { loadSportsEpg() }
        }
    }

    private func upsert(_ p: Playlist) {
        if let i = playlists.firstIndex(where: { $0.id == p.id }) { playlists[i] = p } else { playlists.append(p) }
        store.savePlaylists(playlists)
    }

    private func clearMessages() {
        error = nil
        notice = nil
    }

    private func nameFromUrl(_ url: String) -> String {
        let u = URL(string: url)
        let segment = u?.deletingPathExtension().lastPathComponent
        if let segment, !segment.isEmpty, segment != "/", segment != "get", segment != "player_api" { return segment }
        return u?.host ?? "Lista"
    }
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
