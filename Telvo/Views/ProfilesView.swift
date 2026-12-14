import SwiftUI

/// "Quem está assistindo?": escolher, criar, renomear, trocar avatar e excluir perfis.
struct ProfilesView: View {
    @Environment(AppModel.self) private var vm
    @State private var managing = false
    @State private var editing: Profile?
    @State private var creating = false

    var body: some View {
        ZStack {
            GlowBackground()
            Rectangle().fill(.ultraThinMaterial).opacity(0.3).ignoresSafeArea()
            VStack(spacing: 44) {
                TelvoWordmark(height: 44)
                Text(managing ? "Gerenciar perfis" : "Quem está assistindo?")
                    .font(.system(size: 44, weight: .heavy)).foregroundStyle(.white)
                HStack(alignment: .top, spacing: 34) {
                    ForEach(vm.profiles) { p in
                        ProfileTile(profile: p, managing: managing, current: p.id == vm.profile.id) {
                            if managing { editing = p } else { vm.selectProfile(p) }
                        }
                    }
                    if vm.profiles.count < AppModel.maxProfiles { AddProfileTile { creating = true } }
                }
                HStack(spacing: 12) {
                    GlassButton(title: managing ? "Concluído" : "Gerenciar perfis", icon: managing ? "checkmark" : "pencil") {
                        withAnimation(.easeOut(duration: 0.2)) { managing.toggle() }
                    }
                }
            }
            .padding(40)
        }
        .sheet(item: $editing) { p in ProfileEditor(profile: p, isNew: false) }
        .sheet(isPresented: $creating) {
            let preset = AvatarPalette.presets[(vm.profiles.count * 5) % AvatarPalette.presets.count]
            ProfileEditor(profile: Profile(id: "", name: "", emoji: preset.emoji, color: preset.color), isNew: true)
        }
        .onAppear {
            managing = vm.profilesManaging
            vm.profilesManaging = false
        }
    }
}

private struct ProfileTile: View {
    let profile: Profile
    let managing: Bool
    let current: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 14) {
                AvatarView(profile: profile, size: 150)
                    .overlay {
                        if managing {
                            ZStack {
                                RoundedRectangle(cornerRadius: 36).fill(Color.black.opacity(0.45))
                                Image(systemName: "pencil").font(.system(size: 34, weight: .semibold)).foregroundStyle(.white)
                            }
                        }
                    }
                    .overlay(RoundedRectangle(cornerRadius: 36).strokeBorder(Color.white.opacity(hover ? 0.95 : 0), lineWidth: 3))
                    .shadow(color: C.accent.opacity(hover ? 0.6 : 0), radius: 26, y: 10)
                    .scaleEffect(hover ? 1.06 : 1)
                Text(profile.name).font(.system(size: 17, weight: current ? .bold : .medium))
                    .foregroundStyle(hover || current ? .white : C.body).lineLimit(1)
            }
            .frame(width: 160)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: hover)
    }
}

private struct AddProfileTile: View {
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 36).fill(Color.white.opacity(hover ? 0.12 : 0.05))
                    RoundedRectangle(cornerRadius: 36).strokeBorder(Color.white.opacity(hover ? 0.6 : 0.2), style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                    Image(systemName: "plus").font(.system(size: 44, weight: .light)).foregroundStyle(.white.opacity(hover ? 1 : 0.6))
                }
                .frame(width: 150, height: 150)
                .scaleEffect(hover ? 1.06 : 1)
                Text("Adicionar perfil").font(.system(size: 17, weight: .medium)).foregroundStyle(hover ? .white : C.body)
            }
            .frame(width: 160)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: hover)
    }
}

/// Criar ou editar um perfil: nome, emoji e cor.
private struct ProfileEditor: View {
    @Environment(AppModel.self) private var vm
    @Environment(\.dismiss) private var dismiss
    @State var profile: Profile
    let isNew: Bool
    @State private var confirmDelete = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 18) {
                AvatarView(profile: profile, size: 84)
                VStack(alignment: .leading, spacing: 6) {
                    Text(isNew ? "Novo perfil" : "Editar perfil").font(.system(size: 22, weight: .bold)).foregroundStyle(.white)
                    SearchField(placeholder: "Nome", text: $profile.name, icon: false, onSubmit: save).frame(width: 300)
                }
            }
            Text("AVATAR").font(.tLabel).tracking(0.8).foregroundStyle(C.muted)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(64), spacing: 12), count: 6), spacing: 12) {
                ForEach(AvatarPalette.presets.indices, id: \.self) { i in
                    let preset = AvatarPalette.presets[i]
                    let selected = profile.emoji == preset.emoji && profile.color == preset.color
                    Button { profile.emoji = preset.emoji; profile.color = preset.color } label: {
                        AvatarView(profile: Profile(id: "", name: "", emoji: preset.emoji, color: preset.color), size: 64)
                            .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(.white, lineWidth: selected ? 3 : 0))
                            .opacity(selected ? 1 : 0.75)
                    }
                    .buttonStyle(.plain)
                }
            }
            Toggle(isOn: $profile.kids) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Perfil infantil").font(.system(size: 14, weight: .semibold)).foregroundStyle(C.heading)
                    Text("Mostra só categorias infantis (canais, filmes e séries) e esconde os jogos.")
                        .font(.system(size: 12)).foregroundStyle(C.body)
                }
            }
            .toggleStyle(.switch)
            .tint(C.selection)
            HStack(spacing: 10) {
                if !isNew && vm.profiles.count > 1 {
                    Pill("Excluir perfil") { confirmDelete = true }
                }
                Spacer()
                Pill("Cancelar") { dismiss() }
                Pill("Salvar", active: true, action: save).keyboardShortcut(.defaultAction)
            }
            .padding(.top, 6)
        }
        .padding(28)
        .frame(width: 560)
        .background(C.panel)
        .confirmationDialog("Excluir o perfil \"\(profile.name)\"?", isPresented: $confirmDelete) {
            Button("Excluir", role: .destructive) { vm.deleteProfile(profile); dismiss() }
        } message: {
            Text("A Minha lista, os favoritos e o Continuar assistindo deste perfil serão apagados.")
        }
    }

    private func save() {
        let name = profile.name.trimmingCharacters(in: .whitespaces)
        if isNew {
            vm.addProfile(name: name, emoji: profile.emoji, color: profile.color, kids: profile.kids)
        } else {
            var p = profile
            p.name = name.isEmpty ? "Perfil" : name
            vm.updateProfile(p)
        }
        dismiss()
    }
}
