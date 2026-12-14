import SwiftUI

private let dateFormatter: DateFormatter = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "pt_BR")
    f.dateFormat = "dd/MM/yyyy"
    return f
}()

private let dateTimeFormatter: DateFormatter = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "pt_BR")
    f.dateFormat = "dd/MM 'às' HH:mm"
    return f
}()

private func date(_ ms: Int64) -> Date { Date(timeIntervalSince1970: Double(ms) / 1000) }

/// Barra do topo de todas as telas internas: ← Início, título e (opcional) busca.
struct TopBar<Trailing: View>: View {
    @Environment(AppModel.self) private var vm
    let title: String
    var subtitle: String? = nil
    var showBack = true
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 20, weight: .semibold)).foregroundStyle(C.heading).lineLimit(1)
                if let subtitle { Text(subtitle).font(.tSubtitle).foregroundStyle(C.body).lineLimit(1) }
            }
            Spacer(minLength: 12)
            trailing()
        }
        .padding(.leading, 48)
        .padding(.trailing, 48)
        .padding(.top, 110)
        .padding(.bottom, 14)
    }
}

extension TopBar where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil, showBack: Bool = true) {
        self.init(title: title, subtitle: subtitle, showBack: showBack) { EmptyView() }
    }
}

// MARK: - Configurações (listas)

struct SettingsView: View {
    @Environment(AppModel.self) private var vm

    var body: some View {
        VStack(spacing: 0) {
            TopBar(title: "Configurações", subtitle: "Suas listas IPTV") {
                Pill(active: true, action: vm.newPlaylist) {
                    Image(systemName: "plus")
                    Text("Adicionar lista")
                }
                .keyboardShortcut("n", modifiers: .command)
            }
            if vm.playlists.isEmpty {
                EmptyHome()
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(vm.playlists) { PlaylistRow(playlist: $0) }
                        TmdbSection().padding(.top, 28)
                        ProfilesSection().padding(.top, 20)
                    }
                    .padding(.horizontal, 40)
                    .padding(.vertical, 20)
                }
            }
        }
    }
}

/// Chave do TMDB (opcional) para o "Top 10 da semana".
private struct TmdbSection: View {
    @Environment(AppModel.self) private var vm
    @State private var key = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("CHAVE TMDB (OPCIONAL)").font(.tLabel).tracking(0.8).foregroundStyle(C.muted)
            Text("Com a chave da API do TMDB (themoviedb.org), o Início mostra o Top 10 de filmes e séries da semana que existem na sua lista. Sem ela, o top usa a nota dos adicionados recentemente.")
                .font(.tSubtitle).foregroundStyle(C.body).frame(maxWidth: 640, alignment: .leading)
            HStack(spacing: 10) {
                SearchField(placeholder: "Cole a chave (API Key v3)", text: $key, icon: false) { vm.saveTmdbKey(key) }
                    .frame(width: 420)
                Pill("Salvar", active: true) { vm.saveTmdbKey(key) }
                if !vm.tmdbKey.isEmpty {
                    Pill("Remover") { key = ""; vm.saveTmdbKey("") }
                }
            }
        }
        .onAppear { key = vm.tmdbKey }
    }
}

private struct ProfilesSection: View {
    @Environment(AppModel.self) private var vm

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("PERFIS").font(.tLabel).tracking(0.8).foregroundStyle(C.muted)
            HStack(spacing: 10) {
                ForEach(vm.profiles) { p in
                    HStack(spacing: 6) { AvatarView(profile: p, size: 24); Text(p.name).font(.system(size: 13)).foregroundStyle(C.heading) }
                }
                Pill("Gerenciar perfis") { vm.showProfiles = true }
            }
        }
    }
}

private struct EmptyHome: View {
    @Environment(AppModel.self) private var vm

    var body: some View {
        VStack(spacing: 14) {
            TelvoWordmark(height: 72)
            Text("Bem-vindo ao Telvo").font(.system(size: 22, weight: .semibold)).foregroundStyle(C.heading)
            Text("Cole a URL M3U ou Xtream (get.php) do seu provedor para começar.")
                .font(.tSubtitle).foregroundStyle(C.body)
            Pill(active: true, action: vm.newPlaylist) {
                Image(systemName: "plus")
                Text("Adicionar lista")
            }
            .padding(.top, 6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct PlaylistRow: View {
    @Environment(AppModel.self) private var vm
    let playlist: Playlist
    @State private var confirmDelete = false

    var body: some View {
        HStack(spacing: 8) {
            RowButton(selected: playlist.id == vm.current?.id, action: { vm.open(playlist) }) {
                HStack(spacing: 14) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 6).fill(C.widget)
                        Text(xtreamAccount(playlist.url) != nil ? "XC" : "M3U").font(.tTag).foregroundStyle(C.providerM3u)
                    }
                    .frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(playlist.name).font(.tChannel).foregroundStyle(C.heading).lineLimit(1)
                        Text(meta).font(.system(size: 12)).foregroundStyle(C.body).lineLimit(1)
                    }
                    Spacer()
                    if playlist.id == vm.current?.id {
                        Text("EM USO").font(.tTag).foregroundStyle(C.selection)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            Menu {
                Button("Atualizar agora") { vm.refresh(playlist) }.disabled(vm.loading)
                Button("Editar…") { vm.edit(playlist) }
                Divider()
                Button("Excluir…", role: .destructive) { confirmDelete = true }
            } label: {
                Image(systemName: "ellipsis").foregroundStyle(C.body).frame(width: 34, height: 34)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .frame(width: 40)
        }
        .confirmationDialog("Excluir \"\(playlist.name)\"?", isPresented: $confirmDelete) {
            Button("Excluir", role: .destructive) { vm.delete(playlist) }
        } message: {
            Text("Os canais baixados, o guia e os recentes desta lista também serão apagados.")
        }
    }

    private var meta: String {
        let updated = playlist.updatedAt > 0 ? " · Atualizada \(dateTimeFormatter.string(from: date(playlist.updatedAt)))" : ""
        return "\(playlist.channelCount) canais · Adicionada em \(dateFormatter.string(from: date(playlist.addedAt)))\(updated)"
    }
}

struct FormView: View {
    @Environment(AppModel.self) private var vm
    let editing: Playlist?
    @State private var form = PlaylistForm()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(editing == nil ? "Adicionar lista por URL" : "Configurações da lista")
                        .font(.system(size: 22, weight: .semibold)).foregroundStyle(C.heading)
                    Text("Listas M3U/M3U8 ou Xtream (get.php). O guia (EPG) aceita XMLTV, inclusive .xml.gz.")
                        .font(.tSubtitle).foregroundStyle(C.body)
                }
                field("URL da lista", "http://servidor/get.php?username=…&password=…", $form.url)
                field("Nome", "Se vazio, usa o nome do arquivo", $form.name)
                field("URL do guia EPG · opcional", "Se vazio, usa o url-tvg da própria lista", $form.epgUrl)
                field("User-Agent · opcional", defaultUserAgent, $form.userAgent)
                Toggle(isOn: $form.autoUpdate) {
                    Text("Atualizar a lista sempre que abrir").font(.tRow).foregroundStyle(C.body)
                }
                .toggleStyle(.switch)
                .tint(C.selection)
                .frame(width: 640, alignment: .leading)
                HStack(spacing: 12) {
                    Pill(active: true, enabled: !vm.loading, action: save) {
                        if vm.loading { ProgressView().controlSize(.mini) }
                        Text(vm.loading ? (vm.progress ?? "Baixando lista…") : "Salvar")
                    }
                    .keyboardShortcut(.defaultAction)
                    Pill("Cancelar", action: vm.back)
                }
                if let e = vm.error { Text(e).font(.tSubtitle).foregroundStyle(C.live) }
            }
            .padding(.horizontal, 80)
            .padding(.top, 118)
            .padding(.bottom, 36)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onAppear {
            if let p = editing {
                form = PlaylistForm(name: p.name, url: p.url, epgUrl: p.epgUrl ?? "", userAgent: p.userAgent ?? "", autoUpdate: p.autoUpdate)
            }
        }
    }

    private func save() { vm.save(editing, form) }

    private func field(_ label: String, _ placeholder: String, _ text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label.uppercased()).font(.tLabel).tracking(0.8).foregroundStyle(C.muted)
            SearchField(placeholder: placeholder, text: text, icon: false, onSubmit: save)
                .frame(width: 640)
        }
    }
}

/// Marca do app: o mesmo "play" do ícone da TV.
/// Logo do Telvo (wordmark "telvo" com fundo transparente).
struct TelvoWordmark: View {
    var height: CGFloat = 30
    var body: some View {
        Image("TelvoLogo")
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(height: height)
            .accessibilityLabel("Telvo")
    }
}

