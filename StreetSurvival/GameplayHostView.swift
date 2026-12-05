import SwiftUI
import SpriteKit

struct GameplayHostView: View {
    let playerName: String
    let mode: GameMode
    @State var weapon: Weapon
    @State var godMode: Bool
    let onExitToMenu: () -> Void

    @State private var gameOverSummary: (score: Int, wave: Int)?
    @State private var scene: GameScene?

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topTrailing) {
                if let activeScene = scene {
                    SpriteView(scene: activeScene)
                        .ignoresSafeArea()
                        .onChange(of: proxy.size) { _, newSize in
                            activeScene.size = newSize
                            activeScene.applyScreenMetrics(
                                size: newSize,
                                topInset: proxy.safeAreaInsets.top
                            )
                        }
                }

                VStack(alignment: .trailing, spacing: 8) {
                    Button("Меню") {
                        onExitToMenu()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(.black.opacity(0.75))
                    .foregroundStyle(.white)
                    .clipShape(Capsule())

                    Button(godMode ? "God Mode: ВКЛ" : "God Mode: ВЫКЛ") {
                        godMode.toggle()
                        scene?.godMode = godMode
                    }
                    .font(.caption.bold())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(godMode ? .yellow.opacity(0.9) : .black.opacity(0.75))
                    .foregroundStyle(godMode ? .black : .white)
                    .clipShape(Capsule())
                }
                .padding(.top, max(proxy.safeAreaInsets.top, 12))
                .padding(.trailing, 16)
            }
            .onAppear {
                if scene == nil {
                    let newScene = GameScene(size: proxy.size)
                    newScene.scaleMode = .resizeFill
                    newScene.mode = mode
                    newScene.weapon = weapon
                    newScene.godMode = godMode
                    newScene.applyScreenMetrics(
                        size: proxy.size,
                        topInset: proxy.safeAreaInsets.top
                    )
                    newScene.onGameOver = { score, wave in
                        DispatchQueue.main.async {
                            gameOverSummary = (score, wave)
                        }
                    }
                    scene = newScene
                }
            }
        }
        .alert(
            "Раунд завершён (\(playerName))",
            isPresented: Binding(
                get: { gameOverSummary != nil },
                set: { if !$0 { gameOverSummary = nil } }
            )
        ) {
            Button("В меню", action: onExitToMenu)
        } message: {
            Text("Очки: \(gameOverSummary?.score ?? 0) • Достигнута волна: \(gameOverSummary?.wave ?? 1)")
        }
    }
}
