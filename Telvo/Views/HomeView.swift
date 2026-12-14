import SwiftUI

// MARK: - Início

struct HubView: View {
    @Environment(AppModel.self) private var vm
    @State private var active = "topo"

    var body: some View {
        GeometryReader { g in
            let featured = vm.featured(nil)
            ScrollViewReader { proxy in
                ScrollView {
                    ScrollTracker().id("topo")
                    LazyVStack(alignment: .leading, spacing: HeroMetrics.sectionSpacing) {
                        if featured.isEmpty {
                            HeroFrame(height: HeroMetrics.height(g.size)) { _ in Color.clear } content: { Greeting() }
                                .padding(.bottom, HeroMetrics.overlap)
                        } else {
                            VodHero(items: featured, height: HeroMetrics.height(g.size)).padding(.bottom, HeroMetrics.overlap)
                        }
                        let sections = homeSections
                        ChipBar(menuTitle: "Todas as seções") {
                            ForEach(sections, id: \.id) { sec in Button(sec.title) { go(sec.id, proxy) } }
                        } chips: {
                            ForEach(sections, id: \.id) { sec in
                                CategoryChip(title: sec.title, icon: sec.icon, active: active == sec.id) { go(sec.id, proxy) }
                            }
                        }
                        HomeRows()
                    }
                    .padding(.bottom, 48)
                }
                .scrollIndicators(.never)
            }
        }
    }

    private func go(_ id: String, _ proxy: ScrollViewProxy) {
        active = id
        withAnimation(.easeInOut(duration: 0.5)) { proxy.scrollTo(id, anchor: id == "topo" ? .top : UnitPoint(x: 0, y: 0.1)) }
    }

    /// Chips das seções do Início (só as que têm conteúdo).
    private var homeSections: [(id: String, title: String, icon: String)] {
        var out: [(id: String, title: String, icon: String)] = [("topo", "Destaques", "sparkles")]
        if !vm.games.isEmpty { out.append(("jogos", "Jogos de hoje", "soccerball")) }
        if !vm.recents.isEmpty { out.append(("continuar", "Continuar assistindo", "play.circle")) }
        if !vm.channels.isEmpty { out.append(("aovivo", "Ao vivo", "dot.radiowaves.left.and.right")) }
        if !vm.topMovies.isEmpty { out.append(("topfilmes", "Top filmes", "film")) }
        if !vm.topSeries.isEmpty && vm.topSeriesWeekly { out.append(("topseries", "Top séries", "rectangle.stack")) }
        if !vm.recentMovies.isEmpty { out.append(("recentes", "Adicionados recentemente", "clock")) }
        if !vm.hotSeries.isEmpty { out.append(("emalta", "Séries em alta", "flame")) }
        return out
    }
}

/// Sem filmes/séries (M3U só com canais): um cabeçalho simples no lugar do hero.
private struct Greeting: View {
    @Environment(AppModel.self) private var vm

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            KindBadge(text: "INÍCIO")
            HeroTitle(text: "Olá, \(vm.profile.name)")
            Text(vm.kidsEmpty ? "Nenhum conteúdo infantil nesta lista"
                 : vm.current.map { "\($0.name) · \(vm.channels.count) canais ao vivo" } ?? "")
                .font(.system(size: 15)).foregroundStyle(C.body)
        }
    }
}

private struct HomeRows: View {
    @Environment(AppModel.self) private var vm

    var body: some View {
        if !vm.games.isEmpty {
            Shelf(title: "Jogos de hoje", subtitle: "\(vm.games.count) no guia", items: vm.games) { g, _ in GameCard(game: g) }.id("jogos")
        }
        if !vm.recents.isEmpty {
            Shelf(title: "Continuar assistindo", items: Array(vm.recents.prefix(20))) { p, _ in ContinueCard(progress: p) }.id("continuar")
        }
        if !vm.channels.isEmpty {
            Shelf(title: "Ao vivo agora", items: vm.liveNow(), seeAll: { vm.openSection(.live) },
                  seeAllSize: CGSize(width: 280, height: 158)) { c, _ in LiveCard(channel: c) }.id("aovivo")
        }
        if !vm.topMovies.isEmpty {
            Shelf(title: vm.topMoviesWeekly ? "Top 10 filmes da semana" : "Top 10 filmes", subtitle: vm.topMoviesSource, items: vm.topMovies, spacing: 8) { item, i in
                TopTenCard(item: item, rank: i + 1)
            }
            .id("topfilmes")
        }
        if !vm.topSeries.isEmpty && vm.topSeriesWeekly {
            Shelf(title: "Top 10 séries da semana", subtitle: vm.topSeriesSource, items: vm.topSeries, spacing: 8) { item, i in TopTenCard(item: item, rank: i + 1) }.id("topseries")
        }
        if !vm.recentMovies.isEmpty {
            Shelf(title: "Adicionados recentemente", items: vm.recentMovies) { item, _ in PosterCard(item: item) }.id("recentes")
        }
        if !vm.hotSeries.isEmpty {
            Shelf(title: "Séries em alta", items: vm.hotSeries) { item, _ in PosterCard(item: item) }.id("emalta")
        }
        ForEach(categoryRows, id: \.cat.id) { row in
            Shelf(title: shortCategory(row.cat.name), subtitle: "\(row.count)", items: row.items,
                  seeAll: { vm.openCategory(row.section, row.cat.id) }) { item, _ in PosterCard(item: item) }
        }
        if vm.vodLoading && vm.movies.isEmpty {
            HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Carregando filmes e séries…") }
                .font(.tSubtitle).foregroundStyle(C.body).padding(.horizontal, 48)
        }
    }

    /// Algumas fileiras por categoria (as primeiras de filmes e de séries com conteúdo).
    private var categoryRows: [(section: Section, cat: VodCategory, items: [VodItem], count: Int)] {
        func rows(_ s: Section, _ cats: [VodCategory], _ items: [VodItem], _ n: Int) -> [(section: Section, cat: VodCategory, items: [VodItem], count: Int)] {
            let by = Dictionary(grouping: items, by: \.categoryId)
            return cats.compactMap { c in
                by[c.id].flatMap { $0.count >= 4 ? (section: s, cat: c, items: Array($0.prefix(30)), count: $0.count) : nil }
            }.prefix(n).map { $0 }
        }
        return rows(.movies, vm.movieCategories, vm.movies, 4) + rows(.series, vm.seriesCategories, vm.seriesList, 3)
    }
}

// MARK: - Categoria ("Ver todos")

struct CategoryView: View {
    @Environment(AppModel.self) private var vm
    let section: Section
    let id: String

    var body: some View {
        @Bindable var vm = vm
        let live = section == .live
        let channels = live ? vm.categoryChannels(id) : []
        let items = live ? [] : vm.categoryItems(section, id)
        let count = live ? channels.count : items.count
        ScrollView {
            ScrollTracker()
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .center, spacing: 16) {
                    CircleButton(icon: "chevron.left", size: 40, help: "Voltar (Esc)") { vm.closeCategory() }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(vm.categoryTitle(section, id)).font(.system(size: 32, weight: .heavy)).foregroundStyle(.white).lineLimit(1)
                        Text("\(count) \(live ? (count == 1 ? "canal" : "canais") : (count == 1 ? "título" : "títulos")) · \(section == .live ? "Ao vivo" : section.rawValue)")
                            .font(.system(size: 13.5)).foregroundStyle(C.body)
                    }
                    Spacer()
                    Menu {
                        ForEach(live ? [CategorySort.recent, .alpha] : CategorySort.allCases, id: \.self) { s in
                            Button { vm.categorySort = s } label: {
                                if vm.categorySort == s { Label(label(s, live), systemImage: "checkmark") } else { Text(label(s, live)) }
                            }
                        }
                    } label: {
                        Label("Organizar: \(label(vm.categorySort, live))", systemImage: "arrow.up.arrow.down")
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .padding(.horizontal, 14)
                    .frame(height: 36)
                    .background(Capsule().fill(Color.white.opacity(0.1)))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.14)))
                }
                // Grade preguiçosa: monta os cards conforme a rolagem (categorias com centenas de itens).
                if live {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 250, maximum: 300), spacing: 18)], alignment: .leading, spacing: 20) {
                        ForEach(channels, id: \.url) { LiveCard(channel: $0, width: 260) }
                    }
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 170), spacing: 22)], alignment: .leading, spacing: 26) {
                        ForEach(items, id: \.key) { PosterCard(item: $0) }
                    }
                }
            }
            .padding(.horizontal, 48)
            .padding(.top, 112)
            .padding(.bottom, 40)
            .id(vm.categorySort)
        }
        .scrollIndicators(.never)
    }

    private func label(_ s: CategorySort, _ live: Bool) -> String { live && s == .recent ? "Ordem da lista" : s.rawValue }
}

// MARK: - Minha lista

struct MyListView: View {
    @Environment(AppModel.self) private var vm

    var body: some View {
        GeometryReader { g in
            ScrollView {
                ScrollTracker()
                LazyVStack(alignment: .leading, spacing: HeroMetrics.sectionSpacing) {
                    if vm.myList.isEmpty {
                        HeroFrame(height: HeroMetrics.height(g.size)) { _ in
                            ZStack {
                                RadialGradient(colors: [C.accent.opacity(0.35), .clear], center: .center, startRadius: 0, endRadius: 420)
                                Image(systemName: "plus.rectangle.on.rectangle").font(.system(size: 160, weight: .ultraLight))
                                    .foregroundStyle(.white.opacity(0.12))
                            }
                        } content: {
                            KindBadge(text: "MINHA LISTA")
                            HeroTitle(text: "Sua lista está vazia")
                            Text("Use o + no destaque ou nos detalhes de um filme ou série para guardar aqui. Cada perfil tem a própria lista.")
                                .font(.system(size: 15)).foregroundStyle(.white.opacity(0.78)).lineSpacing(3)
                            HStack(spacing: 12) {
                                PrimaryButton(title: "Explorar filmes", icon: "film") { vm.openSection(.movies) }
                                GlassButton(title: "Séries", icon: "rectangle.stack") { vm.openSection(.series) }
                            }
                            .padding(.top, 6)
                        }
                    } else {
                        VodHero(items: Array(vm.myList.prefix(5)), height: HeroMetrics.height(g.size)).padding(.bottom, HeroMetrics.overlap)
                        VStack(alignment: .leading, spacing: 20) {
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                Text("Minha lista").font(.system(size: 22, weight: .bold)).foregroundStyle(.white)
                                Text(vm.myList.count == 1 ? "1 título" : "\(vm.myList.count) títulos").font(.system(size: 13)).foregroundStyle(C.body)
                                Spacer()
                                HStack(spacing: 6) { AvatarView(profile: vm.profile, size: 22); Text(vm.profile.name) }
                                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(C.body)
                            }
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 170), spacing: 22)], alignment: .leading, spacing: 26) {
                                ForEach(vm.myList, id: \.key) { PosterCard(item: $0) }
                            }
                        }
                        .padding(.horizontal, 48)
                    }
                }
                .padding(.bottom, 40)
            }
            .scrollIndicators(.never)
        }
    }
}

// MARK: - Busca

struct SearchView: View {
    @Environment(AppModel.self) private var vm

    var body: some View {
        @Bindable var vm = vm
        let q = normalize(vm.searchText)
        let channels = q.isEmpty ? [] : Array(vm.channels.filter { normalize($0.name).contains(q) }.prefix(40))
        let movies = q.isEmpty ? [] : Array(vm.movies.filter { normalize($0.name).contains(q) }.prefix(60))
        let series = q.isEmpty ? [] : Array(vm.seriesList.filter { normalize($0.name).contains(q) }.prefix(60))
        ScrollView {
            ScrollTracker()
            VStack(alignment: .leading, spacing: 28) {
                BigSearchField(text: $vm.searchText, focusTrigger: vm.searchRequest)
                    .padding(.horizontal, 48)
                if q.isEmpty {
                    Text("Busque canais, filmes e séries pelo nome.").font(.system(size: 15)).foregroundStyle(C.body).padding(.horizontal, 48)
                } else if channels.isEmpty && movies.isEmpty && series.isEmpty {
                    Text("Nada encontrado para \"\(vm.searchText)\".").font(.system(size: 15)).foregroundStyle(C.body).padding(.horizontal, 48)
                } else {
                    if !channels.isEmpty {
                        Shelf(title: "Canais", subtitle: "\(channels.count)", items: channels) { c, _ in LiveCard(channel: c, width: 250) }
                    }
                    if !movies.isEmpty {
                        Shelf(title: "Filmes", subtitle: "\(movies.count)", items: movies) { m, _ in PosterCard(item: m) }
                    }
                    if !series.isEmpty {
                        Shelf(title: "Séries", subtitle: "\(series.count)", items: series) { s, _ in PosterCard(item: s) }
                    }
                }
                if vm.vodLoading {
                    HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Ainda carregando filmes e séries…") }
                        .font(.tSubtitle).foregroundStyle(C.body).padding(.horizontal, 48)
                }
            }
            .padding(.top, 112)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.never)
    }
}

private struct BigSearchField: View {
    @Binding var text: String
    var focusTrigger = 0
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass").font(.system(size: 20, weight: .semibold)).foregroundStyle(C.body)
            TextField("", text: $text, prompt: Text("Buscar canais, filmes e séries").foregroundStyle(C.muted))
                .textFieldStyle(.plain)
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(.white)
                .focused($focused)
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 18)).foregroundStyle(C.muted) }
                    .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 20)
        .frame(height: 60)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.07)))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(focused ? C.selection.opacity(0.8) : Color.white.opacity(0.1), lineWidth: focused ? 2 : 1))
        .onChange(of: focusTrigger) { _, _ in focused = true }
        .onAppear { focused = true }
    }
}
