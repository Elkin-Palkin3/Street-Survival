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

    private let worldLayer = SKNode()
    private let fxLayer = SKNode()
    private let hudLayer = SKNode()

    private let playerContainer = SKNode()
    private var godAura: SKShapeNode?

    private var hp: Int = 100
    private var ammoInMag: Int = 30
    private var reserveAmmo: Int = 120
    private var score: Int = 0
    private var wave: Int = 1
    private var enemiesRemainingInWave: Int = 8
    private var lastShotTime: TimeInterval = 0
    private var targetPosition: CGPoint?
    private var aimAngle: CGFloat = .pi / 2

    private let hudLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private let godBadge = SKLabelNode(fontNamed: "Menlo-Bold")

    override func didMove(to view: SKView) {
        view.preferredFramesPerSecond = 60
        view.ignoresSiblingOrder = true

        backgroundColor = SKColor(red: 0.11, green: 0.12, blue: 0.13, alpha: 1.0)
        physicsWorld.gravity = .zero
        physicsWorld.contactDelegate = self

        removeAllChildren()
        worldLayer.removeAllChildren()
        fxLayer.removeAllChildren()
        hudLayer.removeAllChildren()

        worldLayer.zPosition = 0
        fxLayer.zPosition = 15
        hudLayer.zPosition = 50

        addChild(worldLayer)
        addChild(fxLayer)
        addChild(hudLayer)

        ammoInMag = weapon.magazineSize
        setupEnvironment()
        setupPlayer()
        setupHUD()
        applyScreenMetrics(size: size, topInset: 54)
        configureWaveForMode()
        spawnWaveEnemies()
    }

    func applyScreenMetrics(size: CGSize, topInset: CGFloat) {
        let topSafeY = size.height - max(topInset, 54) - 18
        hudLabel.position = CGPoint(x: size.width / 2, y: topSafeY)
        godBadge.position = CGPoint(x: size.width / 2, y: topSafeY - 20)

        let playRect = CGRect(
            x: 18,
            y: 28,
            width: max(size.width - 36, 100),
            height: max(size.height - max(topInset, 54) - 48, 100)
        )
        let borderBody = SKPhysicsBody(edgeLoopFrom: playRect)
        borderBody.friction = 0.45
        physicsBody = borderBody
    }

    private func setupEnvironment() {
        let roadWidth = size.width * 0.72
        let road = SKShapeNode(rectOf: CGSize(width: roadWidth, height: size.height + 80))
        road.position = CGPoint(x: size.width / 2, y: size.height / 2)
        road.fillColor = SKColor(red: 0.17, green: 0.18, blue: 0.20, alpha: 1.0)
        road.strokeColor = .clear
        road.zPosition = -20
        worldLayer.addChild(road)

        let sidewalkWidth = max((size.width - roadWidth) / 2, 16)
        for side in [-1.0, 1.0] as [CGFloat] {
            let sidewalk = SKShapeNode(rectOf: CGSize(width: sidewalkWidth, height: size.height + 80))
            sidewalk.position = CGPoint(
                x: size.width / 2 + side * (roadWidth / 2 + sidewalkWidth / 2),
                y: size.height / 2
            )
            sidewalk.fillColor = SKColor(red: 0.27, green: 0.28, blue: 0.30, alpha: 1.0)
            sidewalk.strokeColor = .clear
            sidewalk.zPosition = -19
            worldLayer.addChild(sidewalk)

            let curb = SKShapeNode(rectOf: CGSize(width: 5, height: size.height + 80))
            curb.position = CGPoint(
                x: size.width / 2 + side * (roadWidth / 2),
                y: size.height / 2
            )
            curb.fillColor = SKColor(red: 0.58, green: 0.58, blue: 0.55, alpha: 1.0)
            curb.strokeColor = .clear
            curb.zPosition = -18
            worldLayer.addChild(curb)
        }

        let dashCount = 12
        let spacing = size.height / CGFloat(dashCount)
        for i in 0..<dashCount {
            let dash = SKShapeNode(rectOf: CGSize(width: 4, height: spacing * 0.48), cornerRadius: 2)
            dash.position = CGPoint(x: size.width / 2, y: CGFloat(i) * spacing + spacing * 0.5)
            dash.fillColor = SKColor(red: 0.88, green: 0.72, blue: 0.22, alpha: 0.65)
            dash.strokeColor = .clear
            dash.zPosition = -17
            worldLayer.addChild(dash)
        }

        let carConfigs: [(pos: CGPoint, angle: CGFloat, bodyColor: SKColor)] = [
            (CGPoint(x: size.width * 0.30, y: size.height * 0.44), 0.14, SKColor(red: 0.52, green: 0.20, blue: 0.17, alpha: 1.0)),
            (CGPoint(x: size.width * 0.70, y: size.height * 0.63), -0.22, SKColor(red: 0.18, green: 0.34, blue: 0.48, alpha: 1.0))
        ]

        for cfg in carConfigs {
            let car = makeCarNode(bodyColor: cfg.bodyColor)
            car.position = cfg.pos
            car.zRotation = cfg.angle
            car.zPosition = 3

            let body = SKPhysicsBody(rectangleOf: CGSize(width: 58, height: 30))
            body.mass = 20.0
            body.linearDamping = 4.0
            body.angularDamping = 4.5
            body.friction = 0.65
            body.restitution = 0.15
            body.categoryBitMask = Category.obstacle
            body.collisionBitMask = Category.player | Category.enemy | Category.obstacle | Category.debris
            car.physicsBody = body
            worldLayer.addChild(car)
        }
    }

    private func makeCarNode(bodyColor: SKColor) -> SKNode {
        let root = SKNode()

        let shadow = SKShapeNode(rectOf: CGSize(width: 62, height: 34), cornerRadius: 8)
        shadow.position = CGPoint(x: 2, y: -3)
        shadow.fillColor = SKColor.black.withAlphaComponent(0.45)
        shadow.strokeColor = .clear
        shadow.zPosition = -1
        root.addChild(shadow)

        let hull = SKShapeNode(rectOf: CGSize(width: 58, height: 30), cornerRadius: 7)
        hull.fillColor = bodyColor
        hull.strokeColor = SKColor.black.withAlphaComponent(0.75)
        hull.lineWidth = 1.5
        root.addChild(hull)

        let cabin = SKShapeNode(rectOf: CGSize(width: 30, height: 22), cornerRadius: 5)
        cabin.position = CGPoint(x: -2, y: 0)
        cabin.fillColor = SKColor(red: 0.12, green: 0.16, blue: 0.20, alpha: 0.92)
        cabin.strokeColor = SKColor.white.withAlphaComponent(0.15)
        cabin.lineWidth = 1
        root.addChild(cabin)

        for yOff in [-9.0, 9.0] as [CGFloat] {
            let light = SKShapeNode(rectOf: CGSize(width: 5, height: 6), cornerRadius: 1.5)
            light.position = CGPoint(x: 27, y: yOff)
            light.fillColor = SKColor(red: 1.0, green: 0.92, blue: 0.62, alpha: 0.9)
            light.strokeColor = .clear
            root.addChild(light)
        }

        return root
    }

    private func setupPlayer() {
        playerContainer.removeAllChildren()
        playerContainer.position = CGPoint(x: size.width / 2, y: size.height * 0.22)
        playerContainer.zPosition = 10
        targetPosition = playerContainer.position

        let shadow = SKShapeNode(circleOfRadius: 18)
        shadow.position = CGPoint(x: 1, y: -3)
        shadow.fillColor = SKColor.black.withAlphaComponent(0.45)
        shadow.strokeColor = .clear
        shadow.zPosition = -2
        playerContainer.addChild(shadow)

        let shoulders = SKShapeNode(rectOf: CGSize(width: 24, height: 34), cornerRadius: 11)
        shoulders.fillColor = SKColor(red: 0.16, green: 0.56, blue: 0.34, alpha: 1.0)
        shoulders.strokeColor = SKColor.black.withAlphaComponent(0.7)
        shoulders.lineWidth = 1.5
        shoulders.zPosition = 0
        playerContainer.addChild(shoulders)

        let gun = SKShapeNode(rectOf: CGSize(width: 18, height: 5), cornerRadius: 2)
        gun.position = CGPoint(x: 14, y: 0)
        gun.fillColor = SKColor(red: 0.78, green: 0.80, blue: 0.84, alpha: 1.0)
        gun.strokeColor = .black
        gun.lineWidth = 1
        gun.zPosition = 1
        playerContainer.addChild(gun)

        let head = SKShapeNode(circleOfRadius: 10)
        head.fillColor = SKColor(red: 0.93, green: 0.76, blue: 0.62, alpha: 1.0)
        head.strokeColor = .white
        head.lineWidth = 1.5
        head.zPosition = 2
        playerContainer.addChild(head)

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
        playerContainer.physicsBody = body

        if playerContainer.parent == nil {
            worldLayer.addChild(playerContainer)
        }

        updateGodVisuals()
    }

    private func updateGodVisuals() {
        godAura?.removeFromParent()
        if godMode {
            hp = 9999
            let aura = SKShapeNode(circleOfRadius: 25)
            aura.strokeColor = SKColor(red: 1.0, green: 0.84, blue: 0.20, alpha: 0.85)
            aura.lineWidth = 2
            aura.fillColor = SKColor(red: 1.0, green: 0.84, blue: 0.20, alpha: 0.08)
            aura.zPosition = -1
            playerContainer.addChild(aura)
            godAura = aura
        }
    }

    private func setupHUD() {
        hudLabel.fontSize = 12
        hudLabel.fontColor = .white
        hudLabel.zPosition = 100
        if hudLabel.parent == nil {
            hudLayer.addChild(hudLabel)
        }

        godBadge.fontSize = 11
        godBadge.fontColor = SKColor(red: 1.0, green: 0.84, blue: 0.20, alpha: 1.0)
        godBadge.zPosition = 100
        if godBadge.parent == nil {
            hudLayer.addChild(godBadge)
        }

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
            let enemy = makeEnemyNode()
            enemy.name = "enemy"
            enemy.zPosition = 8
            enemy.userData = ["hp": 60 + wave * 10]

            let xPos = CGFloat.random(in: size.width * 0.24 ... size.width * 0.76)
            let yPos = min(size.height - 90, size.height * 0.72 + CGFloat(i) * 24)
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
            worldLayer.addChild(enemy)
        }
    }

    private func makeEnemyNode() -> SKNode {
        let root = SKNode()

        let shadow = SKShapeNode(circleOfRadius: 15)
        shadow.position = CGPoint(x: 1, y: -2)
        shadow.fillColor = SKColor.black.withAlphaComponent(0.4)
        shadow.strokeColor = .clear
        shadow.zPosition = -1
        root.addChild(shadow)

        let torso = SKShapeNode(circleOfRadius: 13)
        torso.fillColor = SKColor(red: 0.78, green: 0.18, blue: 0.18, alpha: 1.0)
        torso.strokeColor = SKColor(red: 0.35, green: 0.05, blue: 0.05, alpha: 1.0)
        torso.lineWidth = 1.8
        root.addChild(torso)

        let core = SKShapeNode(circleOfRadius: 5)
        core.fillColor = SKColor(red: 1.0, green: 0.55, blue: 0.45, alpha: 0.85)
        core.strokeColor = .clear
        core.zPosition = 1
        root.addChild(core)

        return root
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
        if let target = targetPosition, let pBody = playerContainer.physicsBody {
            let dx = target.x - playerContainer.position.x
            let dy = target.y - playerContainer.position.y
            let dist = hypot(dx, dy)
            if dist > 4 {
                let dirX = dx / dist
                let dirY = dy / dist
                pBody.applyForce(CGVector(dx: dirX * 980, dy: dirY * 980))
                aimAngle = atan2(dirY, dirX)
            }
        }

        let targetEnemy = nearestEnemy()
        if let enemy = targetEnemy {
            let dx = enemy.position.x - playerContainer.position.x
            let dy = enemy.position.y - playerContainer.position.y
            aimAngle = atan2(dy, dx)
        }
        playerContainer.zRotation = aimAngle

        if currentTime - lastShotTime >= weapon.fireRate, let enemy = targetEnemy {
            fireAt(enemy)
            lastShotTime = currentTime
        }

        let desiredEnemySpeed: CGFloat = (mode == .survival ? 96 + CGFloat(wave) * 8 : 88)
        for node in worldLayer.children where node.name == "enemy" {
            guard let eBody = node.physicsBody else { continue }
            let dx = playerContainer.position.x - node.position.x
            let dy = playerContainer.position.y - node.position.y
            let dist = max(hypot(dx, dy), 1)
            let dirX = dx / dist
            let dirY = dy / dist
            node.zRotation = atan2(dirY, dirX)

            let vx = dirX * desiredEnemySpeed
            let vy = dirY * desiredEnemySpeed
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
        worldLayer.children
            .filter { $0.name == "enemy" }
            .min {
                hypot($0.position.x - playerContainer.position.x, $0.position.y - playerContainer.position.y) <
                hypot($1.position.x - playerContainer.position.x, $1.position.y - playerContainer.position.y)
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

        let dx = enemy.position.x - playerContainer.position.x
        let dy = enemy.position.y - playerContainer.position.y
        let dist = max(hypot(dx, dy), 1)
        let dirX = dx / dist
        let dirY = dy / dist

        playerContainer.physicsBody?.applyImpulse(CGVector(dx: -dirX * weapon.recoilImpulse, dy: -dirY * weapon.recoilImpulse))
        spawnMuzzleFlash(at: CGPoint(x: playerContainer.position.x + dirX * 24, y: playerContainer.position.y + dirY * 24), angle: atan2(dirY, dirX))
        spawnShellCasing(dirX: dirX, dirY: dirY)

        let tracer = SKShapeNode(rectOf: CGSize(width: 14, height: 3.5), cornerRadius: 1.5)
        tracer.fillColor = godMode ? SKColor(red: 0.35, green: 0.92, blue: 1.0, alpha: 1.0) : SKColor(red: 1.0, green: 0.82, blue: 0.25, alpha: 1.0)
        tracer.strokeColor = .clear
        tracer.position = CGPoint(x: playerContainer.position.x + dirX * 22, y: playerContainer.position.y + dirY * 22)
        tracer.zRotation = atan2(dirY, dirX)
        tracer.name = "bullet"
        tracer.zPosition = 12
        tracer.userData = ["dirX": dirX, "dirY": dirY]

        let bBody = SKPhysicsBody(circleOfRadius: 4)
        bBody.mass = 0.08
        bBody.linearDamping = 0
        bBody.isDynamic = true
        bBody.velocity = CGVector(dx: dirX * weapon.projectileSpeed, dy: dirY * weapon.projectileSpeed)
        bBody.categoryBitMask = Category.bullet
        bBody.contactTestBitMask = Category.enemy | Category.obstacle
        bBody.collisionBitMask = Category.none
        tracer.physicsBody = bBody
        worldLayer.addChild(tracer)

        tracer.run(.sequence([.wait(forDuration: 1.2), .removeFromParent()]))
        updateHUD()
    }

    private func spawnMuzzleFlash(at point: CGPoint, angle: CGFloat) {
        let flash = SKShapeNode(circleOfRadius: 7)
        flash.position = point
        flash.fillColor = SKColor(red: 1.0, green: 0.85, blue: 0.35, alpha: 0.95)
        flash.strokeColor = .clear
        flash.zRotation = angle
        fxLayer.addChild(flash)
        flash.run(.sequence([.fadeOut(withDuration: 0.06), .removeFromParent()]))
    }

    private func spawnHitSpark(at point: CGPoint, color: SKColor) {
        let spark = SKShapeNode(circleOfRadius: 6)
        spark.position = point
        spark.fillColor = color
        spark.strokeColor = .clear
        fxLayer.addChild(spark)
        spark.run(.sequence([
            .scale(to: 1.7, duration: 0.08),
            .fadeOut(withDuration: 0.08),
            .removeFromParent()
        ]))
    }

    private func spawnShellCasing(dirX: CGFloat, dirY: CGFloat) {
        let casing = SKShapeNode(rectOf: CGSize(width: 5, height: 2.5))
        casing.fillColor = SKColor(red: 0.95, green: 0.78, blue: 0.22, alpha: 1.0)
        casing.strokeColor = .clear
        casing.position = playerContainer.position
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
        fxLayer.addChild(casing)

        casing.run(.sequence([.wait(forDuration: 1.8), .fadeOut(withDuration: 0.3), .removeFromParent()]))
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
            let hitPos = bulletNode?.position ?? enemyNode?.position ?? .zero
            bulletNode?.removeFromParent()

            spawnHitSpark(at: hitPos, color: godMode ? .cyan : .yellow)

            guard let enemy = enemyNode else { return }
            let mult: CGFloat = godMode ? 1.8 : 1.0
            enemy.physicsBody?.applyImpulse(CGVector(dx: dirX * weapon.knockbackImpulse * mult, dy: dirY * weapon.knockbackImpulse * mult))

            var eHp = enemy.userData?["hp"] as? Int ?? 50
            eHp -= weapon.damage
            enemy.userData?["hp"] = eHp

            if eHp <= 0 {
                spawnHitSpark(at: enemy.position, color: SKColor(red: 1.0, green: 0.32, blue: 0.24, alpha: 0.95))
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
