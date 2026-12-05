import SpriteKit
import SwiftUI

final class GameScene: SKScene, SKPhysicsContactDelegate {
    var mode: GameMode = .survival
    var weapon: Weapon = WeaponCatalog.all[1]
    var godMode: Bool = true
    var onGameOver: ((Int, Int) -> Void)?

    private enum Category {
        static let none: UInt32 = 0
        static let player: UInt32 = 1 << 0
        static let enemy: UInt32 = 1 << 1
        static let bullet: UInt32 = 1 << 2
        static let obstacle: UInt32 = 1 << 3
        static let debris: UInt32 = 1 << 4
    }

    private var player = SKShapeNode(circleOfRadius: 16)
    private var godAura: SKShapeNode?
    private var hp: Int = 100
    private var ammoInMag: Int = 30
    private var reserveAmmo: Int = 120
    private var score: Int = 0
    private var wave: Int = 1
    private var enemiesRemainingInWave: Int = 8
    private var lastShotTime: TimeInterval = 0
    private var targetPosition: CGPoint?

    private let hudLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private let godBadge = SKLabelNode(fontNamed: "Menlo-Bold")

    override func didMove(to view: SKView) {
        backgroundColor = SKColor(red: 0.14, green: 0.15, blue: 0.14, alpha: 1.0)

        physicsWorld.gravity = .zero
        physicsWorld.contactDelegate = self

        let borderBody = SKPhysicsBody(edgeLoopFrom: frame.insetBy(dx: 16, dy: 40))
        borderBody.friction = 0.4
        physicsBody = borderBody

        ammoInMag = weapon.magazineSize
        setupStreetAndObstacles()
        setupPlayer()
        setupHUD()
        configureWaveForMode()
        spawnWaveEnemies()
    }

    func applyScreenMetrics(size: CGSize, topInset: CGFloat) {
        let topSafeY = size.height - max(topInset, 54) - 18
        hudLabel.position = CGPoint(x: size.width / 2, y: topSafeY)
        godBadge.position = CGPoint(x: size.width / 2, y: topSafeY - 22)

        let playRect = CGRect(
            x: 16,
            y: 36,
            width: max(size.width - 32, 100),
            height: max(size.height - max(topInset, 54) - 56, 100)
        )
        let borderBody = SKPhysicsBody(edgeLoopFrom: playRect)
        borderBody.friction = 0.4
        physicsBody = borderBody
    }

    private func setupStreetAndObstacles() {
        let road = SKShapeNode(rectOf: CGSize(width: size.width * 0.62, height: size.height))
        road.position = CGPoint(x: size.width / 2, y: size.height / 2)
        road.fillColor = SKColor(red: 0.21, green: 0.21, blue: 0.22, alpha: 1.0)
        road.strokeColor = .clear
        road.zPosition = -10
        addChild(road)

        let carPositions = [
            CGPoint(x: size.width * 0.28, y: size.height * 0.45),
            CGPoint(x: size.width * 0.72, y: size.height * 0.62)
        ]
        for pos in carPositions {
            let car = SKShapeNode(rectOf: CGSize(width: 44, height: 24), cornerRadius: 5)
            car.position = pos
            car.fillColor = SKColor(red: 0.42, green: 0.24, blue: 0.18, alpha: 1.0)
            car.strokeColor = .darkGray
            car.lineWidth = 1.5
            car.zPosition = 2

            let body = SKPhysicsBody(rectangleOf: CGSize(width: 44, height: 24))
            body.mass = 18.0
            body.linearDamping = 3.5
            body.angularDamping = 4.0
            body.friction = 0.6
            body.restitution = 0.2
            body.categoryBitMask = Category.obstacle
            body.collisionBitMask = Category.player | Category.enemy | Category.obstacle | Category.debris
            car.physicsBody = body
            addChild(car)
        }
    }

    private func setupPlayer() {
        player.fillColor = .systemGreen
        player.strokeColor = .white
        player.lineWidth = 2
        player.position = CGPoint(x: size.width / 2, y: size.height * 0.22)
        player.zPosition = 10
        targetPosition = player.position

        let body = SKPhysicsBody(circleOfRadius: 16)
        body.mass = 2.0
        body.linearDamping = 6.5
        body.angularDamping = 6.0
        body.friction = 0.3
        body.restitution = 0.15
        body.allowsRotation = false
        body.categoryBitMask = Category.player
        body.collisionBitMask = Category.enemy | Category.obstacle
        body.contactTestBitMask = Category.enemy
        player.physicsBody = body
        addChild(player)

        updateGodVisuals()
    }

    private func updateGodVisuals() {
        godAura?.removeFromParent()
        if godMode {
            hp = 9999
            let aura = SKShapeNode(circleOfRadius: 24)
            aura.strokeColor = .systemYellow
            aura.lineWidth = 2.5
            aura.alpha = 0.85
            aura.zPosition = 9
            player.addChild(aura)
            godAura = aura
        }
    }

    private func setupHUD() {
        hudLabel.fontSize = 13
        hudLabel.fontColor = .white
        hudLabel.position = CGPoint(x: size.width / 2, y: size.height - 66)
        hudLabel.zPosition = 100
        addChild(hudLabel)

        godBadge.fontSize = 14
        godBadge.fontColor = .systemYellow
        godBadge.position = CGPoint(x: size.width / 2, y: size.height - 90)
        godBadge.zPosition = 100
        addChild(godBadge)

        updateHUD()
    }

    private func configureWaveForMode() {
        switch mode {
        case .survival:
            enemiesRemainingInWave = 8 + wave * 5
        case .classic:
            let classicWaves = [6, 10, 14, 20]
            enemiesRemainingInWave = classicWaves[min(wave - 1, classicWaves.count - 1)]
        }
    }

    private func spawnWaveEnemies() {
        let count = min(enemiesRemainingInWave, 8)
        for i in 0..<count {
            let enemy = SKShapeNode(circleOfRadius: 13)
            enemy.fillColor = .systemRed
            enemy.strokeColor = .black
            enemy.lineWidth = 1.5
            enemy.name = "enemy"
            enemy.zPosition = 8
            enemy.userData = ["hp": 60 + wave * 10]

            let xPos = CGFloat.random(in: size.width * 0.25 ... size.width * 0.75)
            let yPos = size.height * 0.75 + CGFloat(i) * 28
            enemy.position = CGPoint(x: xPos, y: yPos)

            let body = SKPhysicsBody(circleOfRadius: 13)
            body.mass = 1.4
            body.linearDamping = 4.0
            body.angularDamping = 4.0
            body.friction = 0.4
            body.restitution = 0.25
            body.categoryBitMask = Category.enemy
            body.collisionBitMask = Category.player | Category.enemy | Category.obstacle
            body.contactTestBitMask = Category.bullet | Category.player
            enemy.physicsBody = body
            addChild(enemy)
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        targetPosition = touch.location(in: self)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        targetPosition = touch.location(in: self)
    }

    override func update(_ currentTime: TimeInterval) {
        if let target = targetPosition, let pBody = player.physicsBody {
            let dx = target.x - player.position.x
            let dy = target.y - player.position.y
            let dist = hypot(dx, dy)
            if dist > 4 {
                let dirX = dx / dist
                let dirY = dy / dist
                pBody.applyForce(CGVector(dx: dirX * 950, dy: dirY * 950))
            }
        }

        if currentTime - lastShotTime >= weapon.fireRate {
            if let nearest = nearestEnemy() {
                fireAt(nearest)
                lastShotTime = currentTime
            }
        }

        let desiredEnemySpeed: CGFloat = (mode == .survival ? 95 + CGFloat(wave) * 8 : 88)
        for node in children where node.name == "enemy" {
            guard let eBody = node.physicsBody else { continue }
            let dx = player.position.x - node.position.x
            let dy = player.position.y - node.position.y
            let dist = max(hypot(dx, dy), 1)
            let vx = (dx / dist) * desiredEnemySpeed
            let vy = (dy / dist) * desiredEnemySpeed
            eBody.applyForce(CGVector(dx: (vx - eBody.velocity.dx) * 3.5, dy: (vy - eBody.velocity.dy) * 3.5))
        }

        if enemiesRemainingInWave <= 0 {
            wave += 1
            if mode == .classic && wave > 4 {
                onGameOver?(score + 500, wave - 1)
                return
            }
            if mode == .classic && !godMode {
                hp = min(100, hp + 25)
            }
            configureWaveForMode()
            spawnWaveEnemies()
            updateHUD()
        }
    }

    private func nearestEnemy() -> SKNode? {
        children
            .filter { $0.name == "enemy" }
            .min {
                hypot($0.position.x - player.position.x, $0.position.y - player.position.y) <
                hypot($1.position.x - player.position.x, $1.position.y - player.position.y)
            }
    }

    private func fireAt(_ enemy: SKNode) {
        if !godMode {
            if ammoInMag <= 0 {
                if reserveAmmo > 0 {
                    let take = min(weapon.magazineSize, reserveAmmo)
                    ammoInMag = take
                    reserveAmmo -= take
                } else {
                    return
                }
            }
            ammoInMag -= 1
        }

        let dx = enemy.position.x - player.position.x
        let dy = enemy.position.y - player.position.y
        let dist = max(hypot(dx, dy), 1)
        let dirX = dx / dist
        let dirY = dy / dist

        player.physicsBody?.applyImpulse(CGVector(dx: -dirX * weapon.recoilImpulse, dy: -dirY * weapon.recoilImpulse))
        spawnShellCasing(dirX: dirX, dirY: dirY)

        let bullet = SKShapeNode(circleOfRadius: 4)
        bullet.fillColor = godMode ? .cyan : .yellow
        bullet.strokeColor = .clear
        bullet.position = CGPoint(x: player.position.x + dirX * 20, y: player.position.y + dirY * 20)
        bullet.name = "bullet"
        bullet.zPosition = 9
        bullet.userData = ["dirX": dirX, "dirY": dirY]

        let bBody = SKPhysicsBody(circleOfRadius: 4)
        bBody.mass = 0.08
        bBody.linearDamping = 0
        bBody.isDynamic = true
        bBody.velocity = CGVector(dx: dirX * weapon.projectileSpeed, dy: dirY * weapon.projectileSpeed)
        bBody.categoryBitMask = Category.bullet
        bBody.contactTestBitMask = Category.enemy | Category.obstacle
        bBody.collisionBitMask = Category.none
        bullet.physicsBody = bBody
        addChild(bullet)

        bullet.run(.sequence([.wait(forDuration: 1.4), .removeFromParent()]))
        updateHUD()
    }

    private func spawnShellCasing(dirX: CGFloat, dirY: CGFloat) {
        let casing = SKShapeNode(rectOf: CGSize(width: 5, height: 2.5))
        casing.fillColor = .systemYellow
        casing.strokeColor = .clear
        casing.position = player.position
        casing.zPosition = 4

        let perpX = -dirY
        let perpY = dirX
        let cBody = SKPhysicsBody(rectangleOf: CGSize(width: 5, height: 2.5))
        cBody.mass = 0.02
        cBody.linearDamping = 6.0
        cBody.angularDamping = 6.0
        cBody.categoryBitMask = Category.debris
        cBody.collisionBitMask = Category.obstacle
        cBody.applyImpulse(CGVector(dx: perpX * 8 + CGFloat.random(in: -2...2), dy: perpY * 8 + CGFloat.random(in: -2...2)))
        cBody.applyAngularImpulse(CGFloat.random(in: -0.05...0.05))
        casing.physicsBody = cBody
        addChild(casing)

        casing.run(.sequence([.wait(forDuration: 2.5), .fadeOut(withDuration: 0.4), .removeFromParent()]))
    }

    func didBegin(_ contact: SKPhysicsContact) {
        let a = contact.bodyA
        let b = contact.bodyB

        if (a.categoryBitMask == Category.bullet && b.categoryBitMask == Category.enemy) ||
           (b.categoryBitMask == Category.bullet && a.categoryBitMask == Category.enemy) {
            let bulletNode = a.categoryBitMask == Category.bullet ? a.node : b.node
            let enemyNode = a.categoryBitMask == Category.enemy ? a.node : b.node

            let dirX = bulletNode?.userData?["dirX"] as? CGFloat ?? 0
            let dirY = bulletNode?.userData?["dirY"] as? CGFloat ?? 0
            bulletNode?.removeFromParent()

            guard let enemy = enemyNode else { return }
            let mult: CGFloat = godMode ? 1.8 : 1.0
            enemy.physicsBody?.applyImpulse(CGVector(dx: dirX * weapon.knockbackImpulse * mult, dy: dirY * weapon.knockbackImpulse * mult))

            var eHp = enemy.userData?["hp"] as? Int ?? 50
            eHp -= weapon.damage
            enemy.userData?["hp"] = eHp

            if eHp <= 0 {
                enemy.removeFromParent()
                enemiesRemainingInWave = max(0, enemiesRemainingInWave - 1)
                score += weapon.damage * (godMode ? 2 : 1)
                updateHUD()
            }
        }

        if (a.categoryBitMask == Category.player && b.categoryBitMask == Category.enemy) ||
           (b.categoryBitMask == Category.player && a.categoryBitMask == Category.enemy) {
            let enemyNode = a.categoryBitMask == Category.enemy ? a.node : b.node
            enemyNode?.removeFromParent()
            enemiesRemainingInWave = max(0, enemiesRemainingInWave - 1)

            if !godMode {
                hp -= (mode == .survival ? 12 : 8)
                if hp <= 0 {
                    onGameOver?(score, wave)
                }
            }
            updateHUD()
        }
    }

    private func updateHUD() {
        let hpText = godMode ? "HP: ∞" : "HP: \(max(hp, 0))"
        let ammoText = godMode ? "ПАТРОНЫ: ∞" : "БК: \(ammoInMag)/\(reserveAmmo)"
        hudLabel.text = "\(mode.rawValue.uppercased()) | \(hpText) | \(ammoText) | ВОЛНА: \(wave)"
        godBadge.text = godMode ? "GOD MODE: АКТИВЕН (БЕССМЕРТИЕ + ∞ БК)" : ""
    }
}
