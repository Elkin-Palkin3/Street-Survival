import Foundation
import CoreGraphics

enum GameMode: String, CaseIterable, Identifiable {
    case survival = "Выживание"
    case classic = "Классический"

    var id: String { rawValue }

    var subtitle: String {
        switch self {
        case .survival:
            return "Бесконечные волны, растущий темп и бонусы"
        case .classic:
            return "Классические раунды по улицам с балансом ресурсов"
        }
    }
}

struct Weapon: Identifiable, Hashable {
    let id: String
    let name: String
    let damage: Int
    let fireRate: TimeInterval
    let magazineSize: Int
    let projectileSpeed: CGFloat
    let knockbackImpulse: CGFloat
    let recoilImpulse: CGFloat
    let isFree: Bool = true
    let isUnlocked: Bool = true
}

enum WeaponCatalog {
    static let all: [Weapon] = [
        Weapon(
            id: "pistol",
            name: "Пистолет (Бесплатно)",
            damage: 25,
            fireRate: 0.26,
            magazineSize: 15,
            projectileSpeed: 760,
            knockbackImpulse: 18,
            recoilImpulse: 4
        ),
        Weapon(
            id: "rifle",
            name: "Штурмовая винтовка (Бесплатно)",
            damage: 35,
            fireRate: 0.13,
            magazineSize: 30,
            projectileSpeed: 980,
            knockbackImpulse: 22,
            recoilImpulse: 6
        ),
        Weapon(
            id: "shotgun",
            name: "Дробовик (Бесплатно)",
            damage: 65,
            fireRate: 0.62,
            magazineSize: 8,
            projectileSpeed: 680,
            knockbackImpulse: 52,
            recoilImpulse: 16
        ),
        Weapon(
            id: "blade",
            name: "Клинок выжившего (Бесплатно)",
            damage: 60,
            fireRate: 0.22,
            magazineSize: 999,
            projectileSpeed: 540,
            knockbackImpulse: 38,
            recoilImpulse: 2
        )
    ]
}
