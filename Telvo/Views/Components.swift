import AppKit
import CoreText
import SwiftUI

// MARK: - Botões

/// Botão principal (gradiente da cor de destaque).
struct PrimaryButton: View {
    let title: String
    var icon: String? = "play.fill"
    var height: CGFloat = 44
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon { Image(systemName: icon).font(.system(size: 14, weight: .bold)) }
                Text(title).font(.system(size: 15, weight: .bold)).lineLimit(1)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 22)
            .frame(height: height)
            .background(RoundedRectangle(cornerRadius: 10).fill(C.accentGradient))
            .overlay(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(hover ? 0.12 : 0)))
            .shadow(color: C.accent.opacity(hover ? 0.7 : 0.35), radius: hover ? 18 : 10, y: 4)
            .scaleEffect(hover ? 1.03 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.18), value: hover)
    }
}

/// Botão de vidro (Mais informações).
struct GlassButton: View {
    let title: String
    var icon: String? = nil
    var height: CGFloat = 44
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon { Image(systemName: icon).font(.system(size: 14, weight: .semibold)) }
                Text(title).font(.system(size: 15, weight: .semibold)).lineLimit(1)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .frame(height: height)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(hover ? 0.18 : 0.08)))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.white.opacity(hover ? 0.35 : 0.16)))
            .contentShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.18), value: hover)
    }
}

/// Botão redondo de vidro (+ Minha lista, favorito).
struct CircleButton: View {
    let icon: String
    var size: CGFloat = 44
    var tint: Color = .white
    var help = ""
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size * 0.38, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: size, height: size)
                .background(.ultraThinMaterial, in: Circle())
                .background(Circle().fill(Color.white.opacity(hover ? 0.18 : 0.08)))
                .overlay(Circle().strokeBorder(Color.white.opacity(hover ? 0.6 : 0.3), lineWidth: 1.5))
                .scaleEffect(hover ? 1.06 : 1)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.18), value: hover)
    }
}

// MARK: - Selos

struct LiveBadge: View {
    var small = false
    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(.white).frame(width: small ? 5 : 6, height: small ? 5 : 6)
            Text("AO VIVO").font(.system(size: small ? 9 : 10.5, weight: .heavy)).tracking(0.5)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, small ? 6 : 8)
        .frame(height: small ? 18 : 22)
        .background(RoundedRectangle(cornerRadius: 5).fill(C.liveRed))
    }
}

/// "FILME" / "SÉRIE".
struct KindBadge: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .heavy)).tracking(1.6)
            .foregroundStyle(C.selection)
    }
}

/// Selo "TOP 10 · Top 3 em filmes da semana".
struct TopBadge: View {
    let rank: Int
    let series: Bool
    var body: some View {
        HStack(spacing: 10) {
            VStack(spacing: -2) {
                Text("TOP").font(.system(size: 8, weight: .heavy)).tracking(0.8)
                Text("10").font(.system(size: 15, weight: .black))
            }
            .foregroundStyle(.white)
            .frame(width: 30, height: 30)
            .background(RoundedRectangle(cornerRadius: 5).fill(C.accentGradient))
            Text("Top \(rank) em \(series ? "séries" : "filmes") da semana")
                .font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
        }
    }
}

/// "Nota 7,8 · 2024 · 1h 52min" (nota em verde, campos vazios somem).
struct MetaLine: View {
    let info: VodDetails
    var isSeries = false
    var size: CGFloat = 14

    var body: some View {
        let rest = [info.year, isSeries ? info.seasons.flatMap { $0 > 0 ? ($0 == 1 ? "1 temporada" : "\($0) temporadas") : nil } : info.duration,
                    info.genre.map { $0.components(separatedBy: ",").prefix(2).joined(separator: ",") }].compactMap { $0 }
        HStack(spacing: 8) {
            if let r = info.rating {
                Text("Nota \(r.replacingOccurrences(of: ".", with: ","))").foregroundStyle(C.rating).fontWeight(.bold)
            }
            ForEach(Array(rest.enumerated()), id: \.offset) { i, t in
                if i > 0 || info.rating != nil { Text("·").foregroundStyle(.white.opacity(0.4)) }
                Text(t).foregroundStyle(.white.opacity(0.82))
            }
        }
        .font(.system(size: size, weight: .medium))
        .lineLimit(1)
    }
}

// MARK: - Avatar de perfil

enum AvatarPalette {
    static let colors: [(UInt32, UInt32)] = [
        (0x78ADFF, 0x3D5AFE), (0xFF8A65, 0xE53935), (0x4ADE80, 0x0E9F6E),
        (0xFBBF24, 0xF97316), (0xC084FC, 0x7C3AED), (0x5EEAD4, 0x0891B2),
    ]
    static func gradient(_ i: Int) -> LinearGradient {
        let c = colors[((i % colors.count) + colors.count) % colors.count]
        return LinearGradient(colors: [Color(hex: c.0), Color(hex: c.1)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    /// Avatares prontos (emoji + gradiente) da edição de perfil.
    static let presets: [(emoji: String, color: Int)] = [
        ("🍿", 0), ("🎬", 1), ("⚽️", 2), ("🦊", 3), ("🐼", 4), ("🚀", 5),
        ("🧸", 3), ("🦄", 4), ("🐸", 2), ("🎮", 0), ("🐯", 1), ("🌈", 5),
    ]
    static let emojis = ["🍿", "🎬", "📺", "⚽️", "🦊", "🐼", "🐯", "🦁", "🐸", "🐙", "🦄", "🚀", "🎮", "🎧", "👾", "🌵", "🍕", "🌈", "👑", "🧸"]
}

struct AvatarView: View {
    let profile: Profile
    var size: CGFloat = 32

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.24).fill(AvatarPalette.gradient(profile.color))
            Text(profile.emoji).font(.system(size: size * 0.52))
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Efeito de hover dos cards

extension View {
    /// Escala leve, borda clara e brilho suave da cor de destaque.
    func cardHover(_ hover: Bool, radius: CGFloat = 10) -> some View {
        self
            .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(Color.white.opacity(hover ? 0.85 : 0.08), lineWidth: hover ? 2 : 1))
            // Halo suave: só sombras (seguem o contorno arredondado), nenhum fundo retangular.
            .shadow(color: C.accent.opacity(hover ? 0.4 : 0), radius: hover ? 24 : 0)
            .shadow(color: .black.opacity(hover ? 0.45 : 0), radius: hover ? 16 : 0, y: hover ? 10 : 0)
            .scaleEffect(hover ? 1.05 : 1)
            .zIndex(hover ? 1 : 0)
            .animation(.spring(response: 0.3, dampingFraction: 0.8), value: hover)
    }
}

// MARK: - Fileira horizontal com setas ‹ ›

struct Shelf<Item: Identifiable, Card: View>: View {
    let title: String
    var subtitle: String? = nil
    let items: [Item]
    var spacing: CGFloat = 16
    /// "Ver todos ›" no título e como último card (do tamanho de seeAllSize).
    var seeAll: (() -> Void)? = nil
    var seeAllSize = CGSize(width: 150, height: 225)
    @ViewBuilder let card: (Item, Int) -> Card
    @State private var hover = false
    @State private var scroll = HScrollState()

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(title).font(.system(size: 20, weight: .bold)).foregroundStyle(.white)
                if let subtitle { Text(subtitle).font(.system(size: 13)).foregroundStyle(C.body) }
                Spacer()
                if let seeAll { SeeAllLink(action: seeAll) }
            }
            .padding(.horizontal, 48)
            ZStack {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: spacing) {
                        ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                            card(item, i)
                        }
                        if let seeAll { SeeAllCard(size: seeAllSize, action: seeAll) }
                    }
                    .padding(.horizontal, 48)
                    .padding(.vertical, 24) // espaço para a escala e o halo do hover
                    .dragToScroll(scroll)
                }
                // Sem corte vertical: o halo do card em hover passa da fileira e continua redondo.
                .scrollClipDisabled()
                // Os cards se dissolvem no fundo real (máscara de alfa) só do lado onde dá para rolar.
                .edgeFade(scroll, vertical: 60)
                HStack(spacing: 0) {
                    ShelfArrow(left: true) { scroll.page(-1) }
                        .opacity(hover && scroll.canLeft ? 1 : 0).allowsHitTesting(hover && scroll.canLeft)
                    Spacer()
                    ShelfArrow(left: false) { scroll.page(1) }
                        .opacity(hover && scroll.canRight ? 1 : 0).allowsHitTesting(hover && scroll.canRight)
                }
                .animation(.easeOut(duration: 0.15), value: hover)
                .animation(.easeOut(duration: 0.15), value: scroll.canLeft)
                .animation(.easeOut(duration: 0.15), value: scroll.canRight)
            }
        }
        .onHover { hover = $0; if $0 { scroll.update() } }
    }
}

/// Seta ‹ › da fileira: botão redondo escuro com borda, sobre um degradê que separa dos pôsteres.
private struct ShelfArrow: View {
    let left: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            ZStack {
                Color.clear
                Image(systemName: left ? "chevron.left" : "chevron.right")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.6), radius: 3, y: 1)
                    .offset(x: left ? -1 : 1)
                    .frame(width: 44, height: 44)
                    .background {
                        ZStack {
                            Circle().fill(.ultraThinMaterial)
                            Circle().fill(hover ? AnyShapeStyle(C.accentGradient) : AnyShapeStyle(Color.black.opacity(0.65)))
                        }
                    }
                    .overlay(Circle().strokeBorder(Color.white.opacity(hover ? 0.4 : 0.2), lineWidth: 1))
                    .shadow(color: .black.opacity(0.45), radius: 10, y: 3)
                    .scaleEffect(hover ? 1.1 : 1)
                    .frame(maxWidth: .infinity, alignment: left ? .leading : .trailing)
                    .padding(left ? .leading : .trailing, 18)
            }
            .frame(width: 80)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.15), value: hover)
    }
}

private struct SeeAllLink: View {
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text("Ver todos")
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold))
            }
            .font(.system(size: 13.5, weight: .semibold))
            .foregroundStyle(hover ? .white : C.selection)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

/// Último card da fileira: "Ver todos" com seta.
struct SeeAllCard: View {
    let size: CGSize
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 12) {
                Image(systemName: "arrow.right")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 50, height: 50)
                    .background(Circle().fill(hover ? AnyShapeStyle(C.accentGradient) : AnyShapeStyle(Color.white.opacity(0.1))))
                Text("Ver todos").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
            }
            .frame(width: size.width, height: size.height)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(hover ? 0.09 : 0.04)))
            .cardHover(hover)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

// MARK: - Número gigante em contorno (Top 10)

/// Desenha o texto como contorno de verdade (glifos do CoreText).
struct GlyphOutline: Shape {
    let text: String
    var fontSize: CGFloat = 200

    func path(in rect: CGRect) -> Path {
        let font = NSFont.systemFont(ofSize: fontSize, weight: .black)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font]))
        let glyphs = CGMutablePath()
        for run in (CTLineGetGlyphRuns(line) as? [CTRun]) ?? [] {
            let attrs = CTRunGetAttributes(run) as NSDictionary
            let runFont = attrs[kCTFontAttributeName as String].map { $0 as! CTFont } ?? (font as CTFont)
            for i in 0..<CTRunGetGlyphCount(run) {
                var glyph = CGGlyph()
                var pos = CGPoint.zero
                CTRunGetGlyphs(run, CFRange(location: i, length: 1), &glyph)
                CTRunGetPositions(run, CFRange(location: i, length: 1), &pos)
                if let g = CTFontCreatePathForGlyph(runFont, glyph, nil) {
                    glyphs.addPath(g, transform: CGAffineTransform(translationX: pos.x, y: pos.y))
                }
            }
        }
        let b = glyphs.boundingBoxOfPath
        guard b.width > 0, b.height > 0 else { return Path() }
        // Cabe na altura do rect, alinhado embaixo à esquerda, com o eixo y invertido.
        let scale = min(rect.height / b.height, rect.width / b.width)
        var t = CGAffineTransform(a: scale, b: 0, c: 0, d: -scale,
                                  tx: rect.minX - b.minX * scale, ty: rect.maxY + b.minY * scale)
        // normalized(): junta contornos sobrepostos do glifo, senão o traço mostra linhas internas.
        let scaled = glyphs.copy(using: &t) ?? glyphs
        return Path(scaled.normalized())
    }
}

// MARK: - Ícones das categorias

func categoryIcon(_ name: String) -> String {
    let n = normalize(name)
    let map: [(String, String)] = [
        ("acao", "flame"), ("aventura", "map"), ("comedia", "face.smiling"), ("terror", "moon.stars"),
        ("suspense", "eye"), ("drama", "theatermasks"), ("romance", "heart"), ("anima", "sparkles"),
        ("infantil", "teddybear"), ("kids", "teddybear"), ("desenho", "paintbrush"), ("ficcao", "atom"),
        ("documentario", "globe.americas"), ("doc", "globe.americas"), ("guerra", "shield"), ("crime", "magnifyingglass"),
        ("policial", "magnifyingglass"), ("musica", "music.note"), ("show", "music.mic"), ("lancamento", "sparkles.tv"),
        ("4k", "4k.tv"), ("nacional", "flag"), ("religi", "book"), ("esporte", "sportscourt"), ("futebol", "soccerball"),
        ("novela", "heart.text.square"), ("reality", "person.3"), ("anime", "wand.and.stars"), ("faroeste", "sun.dust"),
        ("familia", "figure.2.and.child.holdinghands"), ("legendad", "captions.bubble"), ("netflix", "play.tv"),
        ("noticia", "newspaper"), ("jornal", "newspaper"), ("filme", "film"), ("serie", "rectangle.stack"),
    ]
    return map.first { n.contains($0.0) }?.1 ?? "square.grid.2x2"
}

/// Chip de categoria com ícone (e contagem opcional).
struct CategoryChip: View {
    let title: String
    var icon: String? = nil
    var count: String? = nil
    var active = false
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if let icon { Image(systemName: icon).font(.system(size: 12, weight: .semibold)) }
                Text(title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                if let count { Text(count).font(.system(size: 12)).foregroundStyle(active ? .white.opacity(0.8) : C.muted) }
            }
            .foregroundStyle(active ? .white : (hover ? .white : .white.opacity(0.78)))
            .padding(.horizontal, 14)
            .frame(height: 34)
            .background(Capsule().fill(active ? AnyShapeStyle(C.accentGradient) : AnyShapeStyle(Color.white.opacity(hover ? 0.14 : 0.07))))
            .overlay(Capsule().strokeBorder(Color.white.opacity(active ? 0 : 0.1)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

// MARK: - Cards

/// Pôster 2:3 que abre os detalhes.
struct PosterCard: View {
    @Environment(AppModel.self) private var vm
    let item: VodItem
    var width: CGFloat = 150
    var showTitle = true
    @State private var hover = false

    var body: some View {
        Button { vm.openDetail(item) } label: {
            VStack(alignment: .leading, spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10).fill(C.widget)
                    Text(item.title).font(.system(size: 12, weight: .medium)).foregroundStyle(C.muted)
                        .multilineTextAlignment(.center).padding(12)
                    RemoteImage(url: item.poster, fill: true)
                }
                .frame(width: width, height: width * 1.5)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(alignment: .topTrailing) {
                    if let r = item.rating, item.ratingValue > 0 {
                        Text("★ \(r)").font(.system(size: 10.5, weight: .bold)).foregroundStyle(C.star)
                            .padding(.horizontal, 6).padding(.vertical, 3)
                            .background(Capsule().fill(Color.black.opacity(0.7))).padding(7)
                    }
                }
                .cardHover(hover)
                if showTitle {
                    Text(item.title).font(.system(size: 13, weight: .medium))
                        .foregroundStyle(hover ? .white : C.body).lineLimit(1)
                        .frame(width: width, alignment: .leading)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .contextMenu {
            Button(vm.inMyList(item) ? "Tirar da Minha lista" : "Adicionar à Minha lista") { vm.toggleMyList(item) }
        }
    }
}

/// Pôster com o número gigante em contorno atrás, à esquerda.
struct TopTenCard: View {
    let item: VodItem
    let rank: Int
    @State private var hover = false

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            GlyphOutline(text: "\(rank)")
                // Junções e pontas redondas: sem os "espinhos" de miter nos cantos agudos (4, 7, 1).
                .stroke(LinearGradient(colors: [Color.white.opacity(hover ? 0.95 : 0.6), Color.white.opacity(hover ? 0.5 : 0.18)],
                                       startPoint: .top, endPoint: .bottom),
                        style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                .frame(width: rank >= 10 ? 150 : 96, height: 150)
                .offset(y: 4)
            PosterCard(item: item, width: 138, showTitle: false)
                .padding(.leading, rank >= 10 ? 112 : 70)
        }
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.2), value: hover)
    }
}

/// "Continuar assistindo": pôster + título + barra de progresso.
struct ContinueCard: View {
    @Environment(AppModel.self) private var vm
    let progress: WatchProgress
    @State private var hover = false

    var body: some View {
        let item = progress.item
        let left = max(progress.duration - progress.position, 0) / 60_000
        Button { vm.openRecent(progress) } label: {
            HStack(spacing: 0) {
                ZStack {
                    C.widget
                    RemoteImage(url: item.poster, fill: true)
                }
                .frame(width: 96, height: 144)
                .clipped()
                VStack(alignment: .leading, spacing: 4) {
                    if let s = item.subtitle { Text(s).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(C.selection).lineLimit(1) }
                    Text(item.title).font(.system(size: 14, weight: .bold)).foregroundStyle(.white).lineLimit(2)
                    Spacer(minLength: 0)
                    Text(left > 0 ? "Faltam \(left) min" : "Quase no fim").font(.system(size: 11.5)).foregroundStyle(C.body)
                    ProgressLine(value: Double(progress.position) / Double(max(progress.duration, 1)))
                }
                .padding(14)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .overlay(alignment: .center) {
                    Image(systemName: "play.circle.fill").font(.system(size: 34)).foregroundStyle(.white)
                        .shadow(radius: 8).opacity(hover ? 1 : 0).offset(x: -60)
                }
            }
            .frame(width: 300, height: 144)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.06)))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .cardHover(hover)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .contextMenu { Button("Tirar de Continuar assistindo", role: .destructive) { vm.removeRecent(progress) } }
    }
}

/// Iniciais do canal quando não há logo ("Globo News" -> "GN").
func initials(_ name: String) -> String {
    let words = name.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).filter { !["hd", "fhd", "sd", "4k", "uhd"].contains($0.lowercased()) }
    return String(words.prefix(2).compactMap(\.first)).uppercased()
}

/// Card largo 16:9 de canal ao vivo.
struct LiveCard: View {
    @Environment(AppModel.self) private var vm
    let channel: Channel
    var width: CGFloat = 280
    var action: (() -> Void)? = nil
    @State private var hover = false

    var body: some View {
        let now = vm.nowFor(channel)
        let number = vm.number(of: channel)
        Button { (action ?? { vm.watch(channel) })() } label: {
            VStack(alignment: .leading, spacing: 0) {
                ZStack {
                    LinearGradient(colors: [Color(hex: 0x1C2233), Color(hex: 0x11141D)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    RadialGradient(colors: [C.accent.opacity(hover ? 0.35 : 0.16), .clear], center: .center, startRadius: 0, endRadius: width * 0.5)
                    if channel.logo != nil {
                        RemoteImage(url: channel.logo).frame(width: width * 0.42, height: width * 0.2)
                    } else {
                        Text(initials(channel.name)).font(.system(size: width * 0.14, weight: .black)).foregroundStyle(.white.opacity(0.85))
                    }
                }
                .frame(width: width, height: width * 9 / 16 * 0.78)
                .overlay(alignment: .topLeading) {
                    if number > 0 {
                        Text(String(format: "%03d", number)).font(.system(size: 11, weight: .bold).monospacedDigit())
                            .foregroundStyle(.white.opacity(0.7)).padding(10)
                    }
                }
                .overlay(alignment: .topTrailing) { LiveBadge(small: true).padding(9) }
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Text(channel.name).font(.system(size: 13.5, weight: .bold)).foregroundStyle(.white).lineLimit(1)
                        if vm.favorites.contains(channel.url) { Image(systemName: "star.fill").font(.system(size: 9)).foregroundStyle(C.star) }
                    }
                    Text(now?.title ?? channel.group).font(.system(size: 11.5)).foregroundStyle(C.body).lineLimit(1)
                    if let now { ProgressLine(value: now.progress(at: vm.now)).padding(.top, 3) }
                }
                .padding(.horizontal, 12)
                .frame(width: width, height: width * 9 / 16 * 0.42, alignment: .leading)
                .background(Color.white.opacity(0.05))
            }
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .cardHover(hover)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .contextMenu {
            Button(vm.favorites.contains(channel.url) ? "Remover dos favoritos" : "Adicionar aos favoritos") { vm.toggleFavorite(channel) }
        }
    }
}

/// Card de jogo: "Time A x Time B", campeonato, horário ou AO VIVO e o canal.
struct GameCard: View {
    @Environment(AppModel.self) private var vm
    let game: Game
    var width: CGFloat = 340
    @State private var hover = false

    var body: some View {
        let live = game.isLive(vm.now)
        Button { vm.watch(game.channel) } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text((game.league ?? "Futebol").uppercased()).font(.system(size: 10.5, weight: .heavy)).tracking(0.8)
                        .foregroundStyle(C.selection).lineLimit(1)
                    Spacer()
                    if live { LiveBadge(small: true) } else {
                        Text(formatTime(game.start)).font(.system(size: 13, weight: .bold).monospacedDigit()).foregroundStyle(.white)
                            .padding(.horizontal, 8).frame(height: 20)
                            .background(RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(0.12)))
                    }
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(game.home).font(.system(size: 21, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.6)
                    Text("x").font(.system(size: 13, weight: .bold)).foregroundStyle(.white.opacity(0.5))
                    Text(game.away).font(.system(size: 21, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.6)
                }
                .foregroundStyle(.white)
                Spacer(minLength: 0)
                if live { ProgressLine(value: game.progress(vm.now)) }
                HStack(spacing: 8) {
                    ChannelLogo(channel: game.channel, number: 0, size: 24)
                    Text(game.channel.name).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.85)).lineLimit(1)
                    if !game.others.isEmpty {
                        Text("também em: \(game.others.prefix(2).map(\.name).joined(separator: ", "))")
                            .font(.system(size: 11)).foregroundStyle(C.muted).lineLimit(1)
                    }
                }
            }
            .padding(16)
            .frame(width: width, height: 190, alignment: .topLeading)
            .background {
                ZStack {
                    LinearGradient(colors: [Color(hex: 0x16204A), Color(hex: 0x0E1220)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: "soccerball").font(.system(size: 150)).foregroundStyle(.white.opacity(0.04))
                        .offset(x: width * 0.32, y: 30)
                    if live { RadialGradient(colors: [C.liveRed.opacity(0.18), .clear], center: .topTrailing, startRadius: 0, endRadius: 220) }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .cardHover(hover, radius: 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

// MARK: - Hero (o mesmo em todas as abas)

/// Medidas únicas do hero e da barra de chips: todas as abas usam estas.
enum HeroMetrics {
    static func height(_ size: CGSize) -> CGFloat { max(460, size.height * 0.64) }
    /// Quanto o conteúdo abaixo sobe por cima do degradê do hero.
    static let overlap: CGFloat = -60
    static let contentBottom: CGFloat = 84
    static let sectionSpacing: CGFloat = 30
}

/// Moldura do hero: o visual grande à direita fundindo com o fundo (máscaras de degradê)
/// e o conteúdo à esquerda.
struct HeroFrame<Visual: View, Content: View>: View {
    let height: CGFloat
    @ViewBuilder let visual: (CGSize) -> Visual
    @ViewBuilder let content: () -> Content

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .bottomLeading) {
                visual(CGSize(width: g.size.width * 0.74, height: height))
                    .frame(width: g.size.width * 0.74, height: height)
                    .clipped()
                    .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.6), location: 0.3),
                                                 .init(color: .black, location: 0.55)], startPoint: .leading, endPoint: .trailing))
                    .mask(LinearGradient(stops: [.init(color: .black, location: 0.55), .init(color: .clear, location: 1)],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                LinearGradient(colors: [.black.opacity(0.45), .clear], startPoint: .top, endPoint: .bottom).frame(height: 140)
                    .frame(maxHeight: .infinity, alignment: .top)
                VStack(alignment: .leading, spacing: 14) { content() }
                    .frame(maxWidth: min(620, g.size.width * 0.48), alignment: .leading)
                    .padding(.leading, 48)
                    .padding(.bottom, HeroMetrics.contentBottom)
            }
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .clipped()
    }
}

/// Título grande do hero (mesma tipografia em todas as abas).
struct HeroTitle: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 54, weight: .heavy))
            .foregroundStyle(.white)
            .lineLimit(2).minimumScaleFactor(0.6)
            .shadow(color: .black.opacity(0.5), radius: 12)
    }
}

/// Pontinhos do carrossel, sempre no mesmo lugar (direita, acima dos chips).
struct HeroDots: View {
    let count: Int
    @Binding var index: Int

    var body: some View {
        if count > 1 {
            HStack(spacing: 6) {
                ForEach(0..<count, id: \.self) { i in
                    Capsule().fill(i == index ? Color.white : Color.white.opacity(0.3))
                        .frame(width: i == index ? 22 : 7, height: 7)
                        .onTapGesture { withAnimation(.easeInOut(duration: 0.6)) { index = i } }
                }
            }
            .padding(.trailing, 48)
            .padding(.bottom, HeroMetrics.contentBottom + 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        }
    }
}

/// Visual de reserva quando não há backdrop: pôster desfocado ao fundo e o pôster nítido.
struct PosterVisual: View {
    let url: String?
    let size: CGSize
    var body: some View {
        ZStack {
            RemoteImage(url: url, fill: true).blur(radius: 40).opacity(0.55)
            RemoteImage(url: url, fill: false)
                .frame(height: size.height * 0.62)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .shadow(color: .black.opacity(0.6), radius: 30, y: 12)
                .offset(x: size.width * 0.24, y: -size.height * 0.04)
        }
    }
}

/// Barra de chips logo abaixo do hero: menu "Todas as …" + chips roláveis.
struct ChipBar<MenuItems: View, Chips: View>: View {
    @State private var scroll = HScrollState()
    let menuTitle: String
    @ViewBuilder let menu: () -> MenuItems
    @ViewBuilder let chips: () -> Chips

    var body: some View {
        HStack(spacing: 10) {
            Menu { menu() } label: { Label(menuTitle, systemImage: "line.3.horizontal.decrease") }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .padding(.horizontal, 14)
                .frame(height: 34)
                .background(Capsule().fill(Color.white.opacity(0.1)))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.14)))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) { chips() }
                    .padding(.vertical, 4)
                    .padding(.trailing, 48)
                    .dragToScroll(scroll)
            }
            .edgeFade(scroll, width: 48)
        }
        .padding(.leading, 48)
    }
}

// MARK: - Hero de filmes e séries

struct VodHero: View {
    @Environment(AppModel.self) private var vm
    let items: [VodItem]
    var height: CGFloat = 560
    @State private var index = 0
    @State private var hover = false

    var body: some View {
        let item = items.isEmpty ? nil : items[min(index, items.count - 1)]
        ZStack(alignment: .bottomLeading) {
            if let item {
                HeroSlide(item: item, height: height)
                    .id(item.key)
                    .transition(.opacity)
            }
            HeroDots(count: items.count, index: $index)
        }
        .frame(height: height)
        .onHover { hover = $0 }
        .task(id: items.map(\.key)) {
            index = 0
            items.prefix(6).forEach(vm.loadDetails)
            while !Task.isCancelled && items.count > 1 {
                try? await Task.sleep(nanoseconds: 8_000_000_000)
                if Task.isCancelled { return }
                if !hover { withAnimation(.easeInOut(duration: 0.9)) { index = (index + 1) % items.count } }
            }
        }
    }
}

private struct HeroSlide: View {
    @Environment(AppModel.self) private var vm
    let item: VodItem
    let height: CGFloat

    var body: some View {
        let info = vm.info(item)
        HeroFrame(height: height) { size in
            if let backdrop = info.backdrop {
                RemoteImage(url: backdrop, fill: true)
            } else {
                PosterVisual(url: item.poster, size: size)
            }
        } content: {
            if let rank = vm.weeklyRank(item) { TopBadge(rank: rank, series: item.isSeries) }
            KindBadge(text: item.isSeries ? "SÉRIE" : "FILME")
            HeroTitle(text: item.title)
            MetaLine(info: info, isSeries: item.isSeries, size: 15)
            if let plot = info.plot {
                Text(plot).font(.system(size: 15)).foregroundStyle(.white.opacity(0.78)).lineSpacing(3).lineLimit(3)
            }
            HStack(spacing: 12) {
                PrimaryButton(title: vm.continueFor(item).map { "Continuar de \(formatDuration($0.position))" } ?? "Assistir") { vm.play(item) }
                GlassButton(title: "Mais informações", icon: "info.circle") { vm.openDetail(item) }
                CircleButton(icon: vm.inMyList(item) ? "checkmark" : "plus",
                             help: vm.inMyList(item) ? "Tirar da Minha lista" : "Adicionar à Minha lista") { vm.toggleMyList(item) }
            }
            .padding(.top, 6)
        }
    }
}
