import Foundation

private let epgMaxAge: TimeInterval = 12 * 60 * 60

/// Guarda listas, favoritos e recentes no UserDefaults e os arquivos baixados em
/// ~/Library/Application Support/Telvo.
final class Store: @unchecked Sendable {
    private let defaults = UserDefaults.standard
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    let dir: URL

    init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        dir = support.appendingPathComponent("Telvo/playlists", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    func playlists() -> [Playlist] {
        guard let data = defaults.data(forKey: "playlists") else { return [] }
        return (try? decoder.decode([Playlist].self, from: data)) ?? []
    }

    func savePlaylists(_ list: [Playlist]) {
        defaults.set(try? encoder.encode(list), forKey: "playlists")
    }

    // MARK: Perfis

    /// Perfis salvos. Na primeira vez cria "Padrão" (que recebe os favoritos e o "Continuar
    /// assistindo" que já existiam, antes globais/por lista) e "Infantil".
    func profiles() -> [Profile] {
        if let data = defaults.data(forKey: "profiles_v2"),
           let list = try? decoder.decode([Profile].self, from: data), !list.isEmpty { return list }
        let main = Profile(id: "principal", name: "Padrão", emoji: "🍿", color: 0)
        let kids = Profile(id: "infantil", name: "Infantil", emoji: "🧸", color: 3, kids: true)
        let all = defaults.dictionaryRepresentation()
        if all[key(main.id, "favorites")] == nil, let legacy = defaults.stringArray(forKey: "favorites"), !legacy.isEmpty {
            defaults.set(legacy, forKey: key(main.id, "favorites"))
        }
        for (k, value) in all where k.hasPrefix("recent_") && all["p_\(main.id)_\(k)"] == nil {
            defaults.set(value, forKey: "p_\(main.id)_\(k)")
        }
        defaults.removeObject(forKey: "profiles")
        saveProfiles([main, kids])
        return [main, kids]
    }

    func saveProfiles(_ list: [Profile]) {
        defaults.set(try? encoder.encode(list), forKey: "profiles_v2")
    }

    var lastProfileId: String? {
        get { defaults.string(forKey: "last_profile") }
        set { defaults.set(newValue, forKey: "last_profile") }
    }

    func deleteProfileData(_ profileId: String) {
        for k in defaults.dictionaryRepresentation().keys where k.hasPrefix("p_\(profileId)_") { defaults.removeObject(forKey: k) }
    }

    private func key(_ profileId: String, _ name: String) -> String { "p_\(profileId)_\(name)" }

    // Favoritos de canais: por perfil, valem para todas as listas.
    func favorites(_ profileId: String) -> Set<String> { Set(defaults.stringArray(forKey: key(profileId, "favorites")) ?? []) }
    func saveFavorites(_ profileId: String, _ set: Set<String>) { defaults.set(Array(set), forKey: key(profileId, "favorites")) }

    // Minha lista: por perfil e por lista (os ids são do servidor daquela lista).
    func myList(_ profileId: String, _ playlistId: String) -> [VodItem] {
        guard let data = defaults.data(forKey: key(profileId, "mylist_\(playlistId)")) else { return [] }
        return (try? decoder.decode([VodItem].self, from: data)) ?? []
    }

    func saveMyList(_ profileId: String, _ playlistId: String, _ list: [VodItem]) {
        defaults.set(try? encoder.encode(list), forKey: key(profileId, "mylist_\(playlistId)"))
    }

    /// Chave da API do TMDB (opcional), usada só para o "Top 10 da semana".
    var tmdbKey: String {
        get { defaults.string(forKey: "tmdb_key") ?? "" }
        set { defaults.set(newValue, forKey: "tmdb_key") }
    }

    var lastPlaylistId: String? {
        get { defaults.string(forKey: "last_playlist") }
        set { defaults.set(newValue, forKey: "last_playlist") }
    }

    func lastChannel(_ playlistId: String) -> String? { defaults.string(forKey: "last_channel_\(playlistId)") }
    func setLastChannel(_ playlistId: String, url: String) { defaults.set(url, forKey: "last_channel_\(playlistId)") }

    // Recentes ficam por perfil e por lista (as URLs dos filmes carregam o usuário/senha daquela conta).
    func recents(_ profileId: String, _ playlistId: String) -> [WatchProgress] {
        guard let data = defaults.data(forKey: key(profileId, "recent_\(playlistId)")) else { return [] }
        return (try? decoder.decode([WatchProgress].self, from: data)) ?? []
    }

    func saveRecents(_ profileId: String, _ playlistId: String, _ list: [WatchProgress]) {
        defaults.set(try? encoder.encode(list), forKey: key(profileId, "recent_\(playlistId)"))
    }

    func xtream(_ p: Playlist) -> Xtream? {
        xtreamAccount(p.url).map {
            Xtream(account: $0, userAgent: p.userAgent ?? defaultUserAgent, dir: dir.appendingPathComponent("\(p.id)-xtream"))
        }
    }

    func loadCached(_ p: Playlist) -> M3U? {
        guard let data = try? Data(contentsOf: m3uFile(p)) else { return nil }
        return parseM3U(String(decoding: gunzipIfNeeded(data), as: UTF8.self))
    }

    func download(_ p: Playlist, onProgress: @escaping (Int64) -> Void) async throws -> M3U {
        let tmp = dir.appendingPathComponent("\(p.id).m3u.download")
        try await Http.download(p.url, userAgent: p.userAgent ?? defaultUserAgent, to: tmp, onProgress: onProgress)
        let data = try Data(contentsOf: tmp)
        let m3u = parseM3U(String(decoding: gunzipIfNeeded(data), as: UTF8.self))
        guard !m3u.channels.isEmpty else {
            try? FileManager.default.removeItem(at: tmp)
            throw AppError("a lista não tem nenhum canal")
        }
        try? FileManager.default.removeItem(at: m3uFile(p))
        try FileManager.default.moveItem(at: tmp, to: m3uFile(p))
        return m3u
    }

    func loadEpg(_ p: Playlist, url: String, channels: [Channel], force: Bool) async throws -> Epg {
        let file = dir.appendingPathComponent("\(p.id).epg")
        let modified = (try? FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date) ?? .distantPast
        let stale = Date().timeIntervalSince(modified) > epgMaxAge || defaults.string(forKey: "epg_url_\(p.id)") != url
        if force || stale {
            try await Http.download(url, userAgent: p.userAgent ?? defaultUserAgent, to: file)
            defaults.set(url, forKey: "epg_url_\(p.id)")
        }
        let data = gunzipIfNeeded(try Data(contentsOf: file))
        return XmltvParser(channels: channels).parse(data)
    }

    func delete(_ p: Playlist) {
        let fm = FileManager.default
        try? fm.removeItem(at: m3uFile(p))
        try? fm.removeItem(at: dir.appendingPathComponent("\(p.id).epg"))
        try? fm.removeItem(at: dir.appendingPathComponent("\(p.id)-xtream"))
        ["last_channel_", "epg_url_", "recent_"].forEach { defaults.removeObject(forKey: "\($0)\(p.id)") }
        for k in defaults.dictionaryRepresentation().keys where k.hasPrefix("p_")
            && (k.hasSuffix("_recent_\(p.id)") || k.hasSuffix("_mylist_\(p.id)")) {
            defaults.removeObject(forKey: k)
        }
    }

    private func m3uFile(_ p: Playlist) -> URL { dir.appendingPathComponent("\(p.id).m3u") }
}
