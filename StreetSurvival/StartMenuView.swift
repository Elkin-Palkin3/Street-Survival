import SwiftUI

struct StartMenuView: View {
    @State private var playerName: String = "SURVIVOR_77"
    @State private var selectedMode: GameMode = .survival
    @State private var selectedWeapon: Weapon = WeaponCatalog.all[1]
    @State private var godModeEnabled: Bool = true
    @State private var showWeaponSheet = false
    @State private var isPlaying = false

    var body: some View {
        if isPlaying {
            GameplayHostView(
                playerName: playerName.isEmpty ? "SURVIVOR" : playerName,
                mode: selectedMode,
                weapon: selectedWeapon,
                godMode: godModeEnabled,
                onExitToMenu: { isPlaying = false }
            )
        } else {
            ZStack {
                Color.black.ignoresSafeArea()

                VStack(spacing: 14) {
                    Text("ПОСЛЕДНИЙ РУБЕЖ")
                        .font(.system(size: 30, weight: .black))
                        .foregroundStyle(.orange)

                    TextField("Позывной игрока", text: $playerName)
                        .textFieldStyle(.roundedBorder)
                        .padding(.horizontal, 28)

                    Picker("Режим игры", selection: $selectedMode) {
                        ForEach(GameMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 28)

                    Text(selectedMode.subtitle)
                        .font(.footnote)
                        .foregroundStyle(.gray)

                    Toggle(isOn: $godModeEnabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Режим Бога (Бессмертие + ∞ патронов)")
                                .font(.subheadline.bold())
                            Text("Неуязвимость, бесконечный БК и усиленная физика")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .tint(.yellow)
                    .padding()
                    .background(Color.white.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 28)

                    Button {
                        showWeaponSheet = true
                    } label: {
                        HStack {
                            Image(systemName: "scope")
                            Text("Оружие: \(selectedWeapon.name)")
                            Spacer()
                            Text("БЕСПЛАТНО")
                                .font(.caption.bold())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(.green.opacity(0.25))
                                .foregroundStyle(.green)
                                .clipShape(Capsule())
                        }
                        .padding()
                        .background(Color.white.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 28)

                    Button {
                        isPlaying = true
                    } label: {
                        Text("ИГРАТЬ")
                            .font(.title3.bold())
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(.orange)
                            .foregroundStyle(.black)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .padding(.horizontal, 28)
                    .padding(.top, 6)
                }
            }
            .sheet(isPresented: $showWeaponSheet) {
                FreeWeaponsView(selectedWeapon: $selectedWeapon)
            }
        }
    }
}

struct FreeWeaponsView: View {
    @Binding var selectedWeapon: Weapon
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(WeaponCatalog.all) { weapon in
                HStack {
                    VStack(alignment: .leading) {
                        Text(weapon.name).font(.headline)
                        Text("Урон: \(weapon.damage) • Импульс: \(Int(weapon.knockbackImpulse))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("БЕСПЛАТНО")
                        .font(.caption.bold())
                        .foregroundStyle(.green)
                    if weapon == selectedWeapon {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.orange)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    selectedWeapon = weapon
                    dismiss()
                }
            }
            .navigationTitle("Бесплатное оружие")
        }
    }
}
