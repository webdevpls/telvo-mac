import Foundation

/// "Top 10 da semana" e populares pelo TMDB (opcional: só com a chave em Configurações).
/// Guarda os títulos em ordem de posição; o casamento com a lista é feito no AppModel.
enum Tmdb {
    struct Trending: Codable {
        let fetchedAt: Int64
        let keyHash: Int
        /// Cada item: os nomes possíveis (título e título original), na ordem do ranking.
        let movies: [[String]]
        let series: [[String]]
        /// Populares (/movie/popular e /tv/popular): os "famosos" que o slider do topo prefere.
        var popularMovies: [[String]]? = nil
        var popularSeries: [[String]]? = nil
    }

    private static let cacheKey = "tmdb_trending"
    private static let maxAge: Int64 = 12 * 60 * 60 * 1000

    static func trending(apiKey: String) async -> Trending? {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return nil }
        let defaults = UserDefaults.standard
        let cached = defaults.data(forKey: cacheKey).flatMap { try? JSONDecoder().decode(Trending.self, from: $0) }
        if let cached, cached.keyHash == key.hashValue, nowMs() - cached.fetchedAt < maxAge { return cached }
        do {
            async let m = fetch("trending/movie/week", key: key)
            async let t = fetch("trending/tv/week", key: key)
            async let pm = fetch("movie/popular", key: key)
            async let pt = fetch("tv/popular", key: key)
            let result = Trending(fetchedAt: nowMs(), keyHash: key.hashValue, movies: try await m, series: try await t,
                                  popularMovies: try? await pm, popularSeries: try? await pt)
            defaults.set(try? JSONEncoder().encode(result), forKey: cacheKey)
            return result
        } catch {
            // Sem rede: usa o último resultado, mesmo velho, se for da mesma chave.
            return cached?.keyHash == key.hashValue ? cached : nil
        }
    }

    private static func fetch(_ path: String, key: String) async throws -> [[String]] {
        let encoded = key.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? key
        let url = "https://api.themoviedb.org/3/\(path)?language=pt-BR&api_key=\(encoded)"
        let data = try await Http.data(url, userAgent: "Telvo")
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = root["results"] as? [[String: Any]] else { throw AppError("TMDB sem resultados") }
        return results.map { r in
            ["title", "original_title", "name", "original_name"].compactMap { r[$0] as? String }.filter { !$0.isEmpty }
        }
    }
}

/// Chave para casar títulos: ignora ano entre parênteses, [L], 4K, (Dub), LEG e afins.
func titleKey(_ text: String) -> String {
    var t = text.lowercased()
    t = t.replacingOccurrences(of: #"\([^)]*\)|\[[^\]]*\]|\{[^}]*\}"#, with: " ", options: .regularExpression)
    t = t.replacingOccurrences(of: #"\b(4k|uhd|fhd|hd|sd|dub|dublado|leg|legendado|nacional|dual|audio|áudio)\b"#,
                               with: " ", options: .regularExpression)
    t = t.replacingOccurrences(of: #"[\s\-–|]+(19|20)\d{2}\s*$"#, with: " ", options: .regularExpression)
    return normalize(t)
}
