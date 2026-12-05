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

    // Слои сцены
    private let groundLayer = SKNode()
    private let decalsLayer = SKNode()
    private let actorsLayer = SKNode()
    private let fxLayer = SKNode()
    private let controlsLayer = SKNode()
    private let hudLayer = SKNode()

    // Кэшированные текстуры для 60 FPS
    private var asphaltTexture: SKTexture?
    private var sidewalkTexture: SKTexture?
    private var puddleTexture: SKTexture?

    // Фигурка оперативника и анимация движения
    private let playerNode = SKNode()
    private let playerBodyGroup = SKNode()
    private let playerLeftArm = SKNode()
    private let playerRightArm = SKNode()
    private var weaponBarrelNode: SKShapeNode?
    private var godAuraNode: SKShapeNode?
    private var walkPhase: CGFloat = 0
    private var lastFootstepTime: TimeInterval = 0

    // Состояние матча и периодичность атак зомби
    private var hp: Int = 100
    private var maxHp: Int = 100
    private var ammoInMag: Int = 30
    private var reserveAmmo: Int = 120
    private var score: Int = 0
    private var zombiesKilled: Int = 0
    private var wave: Int = 1
    private var zombiesRemainingInWave: Int = 12
    private var zombiesSpawnedInWave: Int = 0
    private var zombiesTotalInWave: Int = 12

    private var lastShotTime: TimeInterval = 0
    private var lastZombieSpawnTime: TimeInterval = 0
    private var lastZombieAssaultTime: TimeInterval = 0
    private var isReloading: Bool = false
    private var reloadEndTime: TimeInterval = 0
    private var isSprinting: Bool = false
    private var isFireHeld: Bool = false
    private var aimAngle: CGFloat = .pi / 2
    private var hasManualAim: Bool = false
    private var cameraShakeOffset: CGPoint = .zero

    // Управление в стиле COD Mobile
    private var moveTouch: UITouch?
    private var aimTouch: UITouch?
    private var moveStickCenter: CGPoint = .zero
    private var moveVector: CGVector = .zero
    private var aimStickCenter: CGPoint = .zero
    private var aimVector: CGVector = .zero

    private let moveBaseRing = SKShapeNode(circleOfRadius: 56)
    private let moveKnob = SKShapeNode(circleOfRadius: 24)
    private let aimBaseRing = SKShapeNode(circleOfRadius: 52)
    private let aimKnob = SKShapeNode(circleOfRadius: 21)

    private let fireButton = SKShapeNode(circleOfRadius: 38)
    private let fireLabel = SKLabelNode(fontNamed: "HelveticaNeue-Bold")
    private let reloadButton = SKShapeNode(circleOfRadius: 26)
    private let reloadLabel = SKLabelNode(fontNamed: "HelveticaNeue-Bold")
    private let sprintButton = SKShapeNode(circleOfRadius: 26)
    private let sprintLabel = SKLabelNode(fontNamed: "HelveticaNeue-Bold")

    // HUD
    private let topHudPanel = SKShapeNode()
    private let hudPrimaryLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private let hudSecondaryLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private let ammoHudLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private var currentTopInset: CGFloat = 54

    override func didMove(to view: SKView) {
        view.preferredFramesPerSecond = 60
        view.ignoresSiblingOrder = true
        view.isMultipleTouchEnabled = true

        backgroundColor = SKColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1.0)
        physicsWorld.gravity = .zero
        physicsWorld.contactDelegate = self

        removeAllChildren()
        [groundLayer, decalsLayer, actorsLayer, fxLayer, controlsLayer, hudLayer].forEach {
            $0.removeAllChildren()
            addChild($0)
        }

        groundLayer.zPosition = -30
        decalsLayer.zPosition = -15
        actorsLayer.zPosition = 5
        fxLayer.zPosition = 20
        controlsLayer.zPosition = 60
        hudLayer.zPosition = 80

        ammoInMag = weapon.magazineSize
        reserveAmmo = weapon.magazineSize * 4

        buildProceduralTextures(view: view)
        buildStreetEnvironment()
        buildPlayerHuman()
        buildCodControls()
        buildTopHUD()
        applyScreenMetrics(size: size, topInset: currentTopInset)
        configureWaveForMode()
        spawnZombieBatch(count: min(4, zombiesRemainingInWave))
        lastZombieSpawnTime = CACurrentMediaTime()
        lastZombieAssaultTime = CACurrentMediaTime()
    }

    private func buildProceduralTextures(view: SKView) {
        let asphaltCanvas = SKNode()
        let baseRoad = SKShapeNode(rectOf: CGSize(width: 256, height: 256))
        baseRoad.fillColor = SKColor(red: 0.15, green: 0.16, blue: 0.18, alpha: 1.0)
        baseRoad.strokeColor = .clear
        asphaltCanvas.addChild(baseRoad)

        for _ in 0..<240 {
            let dot = SKShapeNode(rectOf: CGSize(width: 2, height: 2))
            let dx = CGFloat.random(in: -126...126)
            let dy = CGFloat.random(in: -126...126)
            dot.position = CGPoint(x: dx, y: dy)
            let shade = CGFloat.random(in: 0.10...0.23)
            dot.fillColor = SKColor(red: shade, green: shade, blue: shade * 1.05, alpha: 0.75)
            dot.strokeColor = .clear
            asphaltCanvas.addChild(dot)
        }

        for _ in 0..<5 {
            let path = CGMutablePath()
            var x = CGFloat.random(in: -90...90)
            var y = CGFloat.random(in: -90...90)
            path.move(to: CGPoint(x: x, y: y))
            for _ in 0..<4 {
                x += CGFloat.random(in: -18...18)
                y += CGFloat.random(in: -18...18)
                path.addLine(to: CGPoint(x: x, y: y))
            }
            let crack = SKShapeNode(path: path)
            crack.strokeColor = SKColor.black.withAlphaComponent(0.35)
            crack.lineWidth = 1.2
            asphaltCanvas.addChild(crack)
        }
        asphaltTexture = view.texture(from: asphaltCanvas)

        let tileCanvas = SKNode()
        let tileBg = SKShapeNode(rectOf: CGSize(width: 128, height: 128))
        tileBg.fillColor = SKColor(red: 0.25, green: 0.26, blue: 0.28, alpha: 1.0)
        tileBg.strokeColor = .clear
        tileCanvas.addChild(tileBg)

        for gx in stride(from: -64, through: 64, by: 32) {
            let vLine = SKShapeNode(rectOf: CGSize(width: 1.2, height: 128))
            vLine.position = CGPoint(x: CGFloat(gx), y: 0)
            vLine.fillColor = SKColor.black.withAlphaComponent(0.28)
            vLine.strokeColor = .clear
            tileCanvas.addChild(vLine)
        }
        for gy in stride(from: -64, through: 64, by: 32) {
            let hLine = SKShapeNode(rectOf: CGSize(width: 128, height: 1.2))
            hLine.position = CGPoint(x: 0, y: CGFloat(gy))
            hLine.fillColor = SKColor.black.withAlphaComponent(0.28)
            hLine.strokeColor = .clear
            tileCanvas.addChild(hLine)
        }
        sidewalkTexture = view.texture(from: tileCanvas)

        let puddleCanvas = SKNode()
        let pOuter = SKShapeNode(ellipseOf: CGSize(width: 96, height: 54))
        pOuter.fillColor = SKColor(red: 0.10, green: 0.14, blue: 0.19, alpha: 0.75)
        pOuter.strokeColor = SKColor(red: 0.35, green: 0.45, blue: 0.56, alpha: 0.25)
        pOuter.lineWidth = 1.5
        puddleCanvas.addChild(pOuter)

        let pSheen = SKShapeNode(ellipseOf: CGSize(width: 58, height: 22))
        pSheen.position = CGPoint(x: -8, y: 4)
        pSheen.fillColor = SKColor(red: 0.55, green: 0.72, blue: 0.88, alpha: 0.16)
        pSheen.strokeColor = .clear
        puddleCanvas.addChild(pSheen)
        puddleTexture = view.texture(from: puddleCanvas)
    }

    private func buildStreetEnvironment() {
        let roadWidth = size.width * 0.76
        let sidewalkWidth = max((size.width - roadWidth) * 0.5, 22)

        if let tex = asphaltTexture {
            let cols = Int(ceil(roadWidth / 256)) + 1
            let rows = Int(ceil((size.height + 120) / 256)) + 1
            let startX = size.width * 0.5 - roadWidth * 0.5 + 128
            let startY: CGFloat = 68
            for r in 0..<rows {
                let tileY = startY + CGFloat(r) * 256
                for c in 0..<cols {
                    let tileX = startX + CGFloat(c) * 256
                    let tile = SKSpriteNode(texture: tex, size: CGSize(width: 256, height: 256))
                    tile.position = CGPoint(x: tileX, y: tileY)
                    tile.zPosition = -25
                    groundLayer.addChild(tile)
                }
            }
        }

        for side in [-1.0, 1.0] as [CGFloat] {
            let swX = size.width * 0.5 + side * (roadWidth * 0.5 + sidewalkWidth * 0.5)
            if let swTex = sidewalkTexture {
                let swSprite = SKSpriteNode(texture: swTex, size: CGSize(width: sidewalkWidth, height: size.height + 120))
                swSprite.position = CGPoint(x: swX, y: size.height * 0.5)
                swSprite.zPosition = -22
                groundLayer.addChild(swSprite)
            }

            let curb = SKShapeNode(rectOf: CGSize(width: 7, height: size.height + 120))
            curb.position = CGPoint(x: size.width * 0.5 + side * (roadWidth * 0.5), y: size.height * 0.5)
            curb.fillColor = SKColor(red: 0.64, green: 0.64, blue: 0.60, alpha: 1.0)
            curb.strokeColor = SKColor.black.withAlphaComponent(0.5)
            curb.lineWidth = 1
            curb.zPosition = -20
            groundLayer.addChild(curb)

            for frac in [0.28, 0.74] as [CGFloat] {
                let lampPos = CGPoint(x: size.width * 0.5 + side * (roadWidth * 0.5 + 10), y: size.height * frac)
                let cone = SKShapeNode(circleOfRadius: 68)
                cone.position = lampPos
                cone.fillColor = SKColor(red: 1.0, green: 0.84, blue: 0.45, alpha: 0.08)
                cone.strokeColor = .clear
                cone.zPosition = -18
                groundLayer.addChild(cone)

                let post = SKShapeNode(circleOfRadius: 5)
                post.position = lampPos
                post.fillColor = SKColor(red: 0.85, green: 0.88, blue: 0.92, alpha: 1.0)
                post.strokeColor = .black
                post.lineWidth = 1.5
                post.zPosition = 12
                groundLayer.addChild(post)
            }
        }

        let dashCount = 14
        let dashStep = size.height / CGFloat(dashCount)
        for i in 0..<dashCount {
            let dash = SKShapeNode(rectOf: CGSize(width: 4.5, height: dashStep * 0.52), cornerRadius: 2)
            let dashY = CGFloat(i) * dashStep + dashStep * 0.5
            dash.position = CGPoint(x: size.width * 0.5, y: dashY)
            dash.fillColor = SKColor(red: 0.94, green: 0.76, blue: 0.24, alpha: 0.72)
            dash.strokeColor = .clear
            dash.zPosition = -19
            groundLayer.addChild(dash)
        }

        if let pTex = puddleTexture {
            let puddles: [(CGPoint, CGFloat)] = [
                (CGPoint(x: size.width * 0.36, y: size.height * 0.35), 0.25),
                (CGPoint(x: size.width * 0.65, y: size.height * 0.55), -0.35)
            ]
            for (pos, rot) in puddles {
                let pSprite = SKSpriteNode(texture: pTex, size: CGSize(width: 105, height: 58))
                pSprite.position = pos
                pSprite.zRotation = rot
                pSprite.zPosition = -17
                groundLayer.addChild(pSprite)
            }
        }

        let redCarColor = SKColor(red: 0.58, green: 0.19, blue: 0.16, alpha: 1.0)
        let redRoofColor = SKColor(red: 0.72, green: 0.34, blue: 0.30, alpha: 1.0)
        let blueCarColor = SKColor(red: 0.17, green: 0.36, blue: 0.54, alpha: 1.0)
        let blueRoofColor = SKColor(red: 0.32, green: 0.52, blue: 0.70, alpha: 1.0)

        let cars: [(pos: CGPoint, angle: CGFloat, hullColor: SKColor, roofColor: SKColor)] = [
            (CGPoint(x: size.width * 0.27, y: size.height * 0.44), 0.12, redCarColor, redRoofColor),
            (CGPoint(x: size.width * 0.73, y: size.height * 0.62), -0.18, blueCarColor, blueRoofColor)
        ]
        for cfg in cars {
            let car = makeDetailedCar(hullColor: cfg.hullColor, roofColor: cfg.roofColor)
            car.position = cfg.pos
            car.zRotation = cfg.angle
            car.zPosition = 3

            let body = SKPhysicsBody(rectangleOf: CGSize(width: 64, height: 32))
            body.mass = 24.0
            body.linearDamping = 4.2
            body.angularDamping = 4.8
            body.friction = 0.65
            body.restitution = 0.12
            body.categoryBitMask = Category.obstacle
            body.collisionBitMask = Category.player | Category.enemy | Category.obstacle | Category.debris
            car.physicsBody = body
            actorsLayer.addChild(car)
        }
    }

    private func makeDetailedCar(hullColor: SKColor, roofColor: SKColor) -> SKNode {
        let root = SKNode()

        let beamPath = CGMutablePath()
        beamPath.move(to: CGPoint(x: 32, y: -12))
        beamPath.addLine(to: CGPoint(x: 108, y: -38))
        beamPath.addLine(to: CGPoint(x: 108, y: 38))
        beamPath.addLine(to: CGPoint(x: 32, y: 12))
        beamPath.closeSubpath()

        let lightBeam = SKShapeNode(path: beamPath)
        lightBeam.fillColor = SKColor(red: 1.0, green: 0.90, blue: 0.55, alpha: 0.09)
        lightBeam.strokeColor = .clear
        lightBeam.zPosition = -2
        root.addChild(lightBeam)

        let shadow = SKShapeNode(rectOf: CGSize(width: 68, height: 36), cornerRadius: 9)
        shadow.position = CGPoint(x: 2, y: -4)
        shadow.fillColor = SKColor.black.withAlphaComponent(0.5)
        shadow.strokeColor = .clear
        shadow.zPosition = -1
        root.addChild(shadow)

        for wx in [-19.0, 19.0] as [CGFloat] {
            for wy in [-16.5, 16.5] as [CGFloat] {
                let wheel = SKShapeNode(rectOf: CGSize(width: 13, height: 4.5), cornerRadius: 1.5)
                wheel.position = CGPoint(x: wx, y: wy)
                wheel.fillColor = SKColor(red: 0.08, green: 0.08, blue: 0.09, alpha: 1.0)
                wheel.strokeColor = .clear
                wheel.zPosition = -1
                root.addChild(wheel)
            }
        }

        let hull = SKShapeNode(rectOf: CGSize(width: 64, height: 32), cornerRadius: 8)
        hull.fillColor = hullColor
        hull.strokeColor = SKColor.black.withAlphaComponent(0.8)
        hull.lineWidth = 1.6
        root.addChild(hull)

        let roof = SKShapeNode(rectOf: CGSize(width: 28, height: 22), cornerRadius: 5)
        roof.position = CGPoint(x: -3, y: 0)
        roof.fillColor = roofColor
        roof.strokeColor = SKColor.black.withAlphaComponent(0.5)
        roof.lineWidth = 1
        root.addChild(roof)

        let frontGlass = SKShapeNode(rectOf: CGSize(width: 7, height: 20), cornerRadius: 2)
        frontGlass.position = CGPoint(x: 14, y: 0)
        frontGlass.fillColor = SKColor(red: 0.11, green: 0.16, blue: 0.22, alpha: 0.92)
        frontGlass.strokeColor = .clear
        root.addChild(frontGlass)

        for hy in [-10.0, 10.0] as [CGFloat] {
            let lamp = SKShapeNode(rectOf: CGSize(width: 4, height: 6.5), cornerRadius: 1)
            lamp.position = CGPoint(x: 31, y: hy)
            lamp.fillColor = SKColor(red: 1.0, green: 0.94, blue: 0.68, alpha: 0.95)
            lamp.strokeColor = .clear
            root.addChild(lamp)
        }

        return root
    }

    // MARK: - Фигурка оперативника-человечка

    private func buildPlayerHuman() {
        playerNode.removeAllChildren()
        playerBodyGroup.removeAllChildren()
        playerLeftArm.removeAllChildren()
        playerRightArm.removeAllChildren()

        playerNode.position = CGPoint(x: size.width * 0.5, y: size.height * 0.28)
        playerNode.zPosition = 10

        let shadow = SKShapeNode(ellipseOf: CGSize(width: 34, height: 26))
        shadow.position = CGPoint(x: 2, y: -4)
        shadow.fillColor = SKColor.black.withAlphaComponent(0.48)
        shadow.strokeColor = .clear
        shadow.zPosition = -3
        playerNode.addChild(shadow)

        playerBodyGroup.zPosition = 0
        playerNode.addChild(playerBodyGroup)

        let skinColor = SKColor(red: 0.92, green: 0.74, blue: 0.59, alpha: 1.0)
        let uniformColor = SKColor(red: 0.18, green: 0.29, blue: 0.22, alpha: 1.0)
        let vestColor = SKColor(red: 0.12, green: 0.15, blue: 0.14, alpha: 1.0)

        // Левая рука с кистью
        playerLeftArm.position = CGPoint(x: 4, y: -13)
        playerLeftArm.zPosition = 1
        let lSleeve = SKShapeNode(rectOf: CGSize(width: 12, height: 6), cornerRadius: 3)
        lSleeve.position = CGPoint(x: 4, y: 0)
        lSleeve.fillColor = uniformColor
        lSleeve.strokeColor = .black
        lSleeve.lineWidth = 1
        playerLeftArm.addChild(lSleeve)
        let lHand = SKShapeNode(circleOfRadius: 3.3)
        lHand.position = CGPoint(x: 11, y: 0)
        lHand.fillColor = skinColor
        lHand.strokeColor = .black
        lHand.lineWidth = 0.8
        playerLeftArm.addChild(lHand)
        playerBodyGroup.addChild(playerLeftArm)

        // Правая рука с кистью на рукояти
        playerRightArm.position = CGPoint(x: 2, y: 13)
        playerRightArm.zPosition = 1
        let rSleeve = SKShapeNode(rectOf: CGSize(width: 12, height: 6), cornerRadius: 3)
        rSleeve.position = CGPoint(x: 4, y: 0)
        rSleeve.fillColor = uniformColor
        rSleeve.strokeColor = .black
        rSleeve.lineWidth = 1
        playerRightArm.addChild(rSleeve)
        let rHand = SKShapeNode(circleOfRadius: 3.3)
        rHand.position = CGPoint(x: 11, y: 0)
        rHand.fillColor = skinColor
        rHand.strokeColor = .black
        rHand.lineWidth = 0.8
        playerRightArm.addChild(rHand)
        playerBodyGroup.addChild(playerRightArm)

        // Торс и тактический жилет
        let torso = SKShapeNode(rectOf: CGSize(width: 16, height: 28), cornerRadius: 7)
        torso.fillColor = uniformColor
        torso.strokeColor = .black
        torso.lineWidth = 1.4
        torso.zPosition = 0
        playerBodyGroup.addChild(torso)

        let rig = SKShapeNode(rectOf: CGSize(width: 11, height: 20), cornerRadius: 4)
        rig.position = CGPoint(x: 2, y: 0)
        rig.fillColor = vestColor
        rig.strokeColor = SKColor.black.withAlphaComponent(0.7)
        rig.lineWidth = 1
        rig.zPosition = 1
        playerBodyGroup.addChild(rig)

        // Штурмовая винтовка / оружие + прицел + ствол
        let receiver = SKShapeNode(rectOf: CGSize(width: 16, height: 5), cornerRadius: 1.5)
        receiver.position = CGPoint(x: 12, y: 5)
        receiver.fillColor = SKColor(red: 0.16, green: 0.17, blue: 0.19, alpha: 1.0)
        receiver.strokeColor = .black
        receiver.lineWidth = 1
        receiver.zPosition = 2
        playerBodyGroup.addChild(receiver)

        let scope = SKShapeNode(rectOf: CGSize(width: 6, height: 3), cornerRadius: 1)
        scope.position = CGPoint(x: 9, y: 5)
        scope.fillColor = SKColor(red: 0.35, green: 0.38, blue: 0.42, alpha: 1.0)
        scope.strokeColor = .black
        scope.lineWidth = 0.7
        scope.zPosition = 3
        playerBodyGroup.addChild(scope)

        let barrel = SKShapeNode(rectOf: CGSize(width: 12, height: 2.8), cornerRadius: 1)
        barrel.position = CGPoint(x: 23, y: 5)
        barrel.fillColor = SKColor(red: 0.76, green: 0.79, blue: 0.84, alpha: 1.0)
        barrel.strokeColor = .black
        barrel.lineWidth = 0.8
        barrel.zPosition = 2
        playerBodyGroup.addChild(barrel)
        weaponBarrelNode = barrel

        // Тонкий лазер целеуказателя
        let laser = SKShapeNode(rectOf: CGSize(width: 140, height: 1.1))
        laser.position = CGPoint(x: 98, y: 5)
        laser.fillColor = SKColor(red: 1.0, green: 0.24, blue: 0.20, alpha: 0.32)
        laser.strokeColor = .clear
        laser.zPosition = -1
        playerBodyGroup.addChild(laser)

        // Шея, голова и тактический шлем с козырьком
        let neck = SKShapeNode(circleOfRadius: 5.5)
        neck.position = CGPoint(x: 1, y: 0)
        neck.fillColor = skinColor
        neck.strokeColor = .black
        neck.lineWidth = 1
        neck.zPosition = 2
        playerBodyGroup.addChild(neck)

        let helmet = SKShapeNode(circleOfRadius: 9.2)
        helmet.position = CGPoint(x: 1, y: 0)
        helmet.fillColor = SKColor(red: 0.22, green: 0.46, blue: 0.31, alpha: 1.0)
        helmet.strokeColor = SKColor.white.withAlphaComponent(0.85)
        helmet.lineWidth = 1.4
        helmet.zPosition = 3
        playerBodyGroup.addChild(helmet)

        let visor = SKShapeNode(rectOf: CGSize(width: 4, height: 11), cornerRadius: 1.5)
        visor.position = CGPoint(x: 9.5, y: 0)
        visor.fillColor = SKColor(red: 0.14, green: 0.28, blue: 0.20, alpha: 1.0)
        visor.strokeColor = .black
        visor.lineWidth = 0.9
        visor.zPosition = 4
        playerBodyGroup.addChild(visor)

        let body = SKPhysicsBody(circleOfRadius: 16)
        body.mass = 2.0
        body.linearDamping = 7.5
        body.angularDamping = 6.0
        body.friction = 0.3
        body.restitution = 0.12
        body.allowsRotation = false
        body.categoryBitMask = Category.player
        body.collisionBitMask = Category.enemy | Category.obstacle
        body.contactTestBitMask = Category.enemy
        playerNode.physicsBody = body

        if playerNode.parent == nil {
            actorsLayer.addChild(playerNode)
        }

        updateGodVisuals()
    }

    private func updateGodVisuals() {
        godAuraNode?.removeFromParent()
        if godMode {
            hp = 9999
            maxHp = 9999
            let aura = SKShapeNode(circleOfRadius: 26)
            aura.strokeColor = SKColor(red: 1.0, green: 0.84, blue: 0.22, alpha: 0.85)
            aura.lineWidth = 2
            aura.fillColor = SKColor(red: 1.0, green: 0.84, blue: 0.22, alpha: 0.07)
            aura.zPosition = -2
            playerNode.addChild(aura)
            godAuraNode = aura
        } else if hp > 100 {
            hp = 100
            maxHp = 100
        }
    }

    private func buildCodControls() {
        moveBaseRing.fillColor = SKColor.white.withAlphaComponent(0.08)
        moveBaseRing.strokeColor = SKColor.white.withAlphaComponent(0.35)
        moveBaseRing.lineWidth = 2
        moveBaseRing.zPosition = 61
        controlsLayer.addChild(moveBaseRing)

        moveKnob.fillColor = SKColor.white.withAlphaComponent(0.32)
        moveKnob.strokeColor = SKColor.white.withAlphaComponent(0.75)
        moveKnob.lineWidth = 1.5
        moveKnob.zPosition = 62
        controlsLayer.addChild(moveKnob)

        aimBaseRing.fillColor = SKColor(red: 1.0, green: 0.55, blue: 0.15, alpha: 0.08)
        aimBaseRing.strokeColor = SKColor(red: 1.0, green: 0.55, blue: 0.15, alpha: 0.42)
        aimBaseRing.lineWidth = 2
        aimBaseRing.zPosition = 61
        controlsLayer.addChild(aimBaseRing)

        aimKnob.fillColor = SKColor(red: 1.0, green: 0.58, blue: 0.18, alpha: 0.36)
        aimKnob.strokeColor = SKColor(red: 1.0, green: 0.72, blue: 0.35, alpha: 0.85)
        aimKnob.lineWidth = 1.5
        aimKnob.zPosition = 62
        controlsLayer.addChild(aimKnob)

        fireButton.fillColor = SKColor(red: 0.90, green: 0.24, blue: 0.18, alpha: 0.48)
        fireButton.strokeColor = SKColor(red: 1.0, green: 0.45, blue: 0.38, alpha: 0.9)
        fireButton.lineWidth = 2
        fireButton.zPosition = 62
        controlsLayer.addChild(fireButton)

        fireLabel.text = "FIRE"
        fireLabel.fontSize = 13
        fireLabel.fontColor = .white
        fireLabel.verticalAlignmentMode = .center
        fireLabel.horizontalAlignmentMode = .center
        fireLabel.zPosition = 63
        fireButton.addChild(fireLabel)

        reloadButton.fillColor = SKColor.black.withAlphaComponent(0.55)
        reloadButton.strokeColor = SKColor.white.withAlphaComponent(0.45)
        reloadButton.lineWidth = 1.5
        reloadButton.zPosition = 62
        controlsLayer.addChild(reloadButton)

        reloadLabel.text = "R"
        reloadLabel.fontSize = 13
        reloadLabel.fontColor = .white
        reloadLabel.verticalAlignmentMode = .center
        reloadLabel.horizontalAlignmentMode = .center
        reloadLabel.zPosition = 63
        reloadButton.addChild(reloadLabel)

        sprintButton.fillColor = SKColor.black.withAlphaComponent(0.55)
        sprintButton.strokeColor = SKColor.cyan.withAlphaComponent(0.55)
        sprintButton.lineWidth = 1.5
        sprintButton.zPosition = 62
        controlsLayer.addChild(sprintButton)

        sprintLabel.text = "RUN"
        sprintLabel.fontSize = 11
        sprintLabel.fontColor = .cyan
        sprintLabel.verticalAlignmentMode = .center
        sprintLabel.horizontalAlignmentMode = .center
        sprintLabel.zPosition = 63
        sprintButton.addChild(sprintLabel)
    }

    private func buildTopHUD() {
        topHudPanel.fillColor = SKColor.black.withAlphaComponent(0.62)
        topHudPanel.strokeColor = SKColor.white.withAlphaComponent(0.14)
        topHudPanel.lineWidth = 1
        topHudPanel.zPosition = 79
        hudLayer.addChild(topHudPanel)

        hudPrimaryLabel.fontSize = 11.5
        hudPrimaryLabel.fontColor = .white
        hudPrimaryLabel.horizontalAlignmentMode = .left
        hudPrimaryLabel.zPosition = 81
        hudLayer.addChild(hudPrimaryLabel)

        hudSecondaryLabel.fontSize = 10.5
        hudSecondaryLabel.fontColor = SKColor(red: 1.0, green: 0.84, blue: 0.22, alpha: 1.0)
        hudSecondaryLabel.horizontalAlignmentMode = .left
        hudSecondaryLabel.zPosition = 81
        hudLayer.addChild(hudSecondaryLabel)

        ammoHudLabel.fontSize = 12
        ammoHudLabel.fontColor = SKColor(red: 1.0, green: 0.72, blue: 0.25, alpha: 1.0)
        ammoHudLabel.horizontalAlignmentMode = .left
        ammoHudLabel.zPosition = 81
        hudLayer.addChild(ammoHudLabel)

        updateHUD()
    }

    func applyScreenMetrics(size: CGSize, topInset: CGFloat) {
        currentTopInset = max(topInset, 54)
        let topBarY = size.height - currentTopInset - 26

        let panelWidth = min(size.width - 130, 275)
        let panelHeight: CGFloat = 54
        topHudPanel.path = CGPath(
            roundedRect: CGRect(x: 14, y: topBarY - 12, width: max(panelWidth, 180), height: panelHeight),
            cornerWidth: 12,
            cornerHeight: 12,
            transform: nil
        )

        hudPrimaryLabel.position = CGPoint(x: 24, y: topBarY + 24)
        ammoHudLabel.position = CGPoint(x: 24, y: topBarY + 8)
        hudSecondaryLabel.position = CGPoint(x: 24, y: topBarY - 6)

        moveStickCenter = CGPoint(x: 92, y: 128)
        aimStickCenter = CGPoint(x: size.width - 92, y: 128)

        resetMoveStickVisuals()
        resetAimStickVisuals()

        fireButton.position = CGPoint(x: size.width - 78, y: 224)
        reloadButton.position = CGPoint(x: size.width - 142, y: 205)
        sprintButton.position = CGPoint(x: 156, y: 196)

        let playRect = CGRect(
            x: 18,
            y: 26,
            width: max(size.width - 36, 100),
            height: max(size.height - currentTopInset - 54, 100)
        )
        let borderBody = SKPhysicsBody(edgeLoopFrom: playRect)
        borderBody.friction = 0.45
        physicsBody = borderBody
    }

    private func resetMoveStickVisuals() {
        moveBaseRing.position = moveStickCenter
        moveKnob.position = moveStickCenter
        moveVector = .zero
    }

    private func resetAimStickVisuals() {
        aimBaseRing.position = aimStickCenter
        aimKnob.position = aimStickCenter
        aimVector = .zero
        hasManualAim = false
    }

    private func configureWaveForMode() {
        switch mode {
        case .survival:
            zombiesTotalInWave = 10 + wave * 6
        case .classic:
            let classicWaves = [8, 12, 16, 24]
            zombiesTotalInWave = classicWaves[min(wave - 1, classicWaves.count - 1)]
        }
        zombiesSpawnedInWave = 0
        zombiesRemainingInWave = zombiesTotalInWave
    }

    private func zombieSpawnInterval() -> TimeInterval {
        let base: TimeInterval = (mode == .survival) ? 1.45 : 1.65
        return max(0.55, base - TimeInterval(wave - 1) * 0.12)
    }

    private func spawnZombieBatch(count: Int) {
        let activeZombies = actorsLayer.children.filter { $0.name == "zombie" }.count
        let allowedByWave = zombiesTotalInWave - zombiesSpawnedInWave
        let allowedByScreen = max(0, 10 - activeZombies)
        let actualCount = min(count, allowedByWave, allowedByScreen)
        guard actualCount > 0 else { return }

        for i in 0..<actualCount {
            zombiesSpawnedInWave += 1
            let variant = (wave + i) % 4
            let isRunner = (variant == 1)
            let isBrute = (variant == 3 && wave >= 2)

            let zombie = makeDetailedZombieHuman(isRunner: isRunner, isBrute: isBrute)
            zombie.name = "zombie"
            zombie.zPosition = 8

            let baseHp = isBrute ? (130 + wave * 20) : (isRunner ? (45 + wave * 8) : (65 + wave * 11))
            zombie.userData = [
                "hp": baseHp,
                "maxHp": baseHp,
                "runner": isRunner,
                "brute": isBrute,
                "walkSeed": CGFloat.random(in: 0...6.28),
                "lastLunged": TimeInterval(0)
            ]

            let edgeChoice = Int.random(in: 0...2)
            let spawnPoint: CGPoint
            if edgeChoice == 0 {
                let sx = CGFloat.random(in: size.width * 0.2 ... size.width * 0.8)
                let sy = size.height - currentTopInset - 65
                spawnPoint = CGPoint(x: sx, y: sy)
            } else if edgeChoice == 1 {
                let sy = CGFloat.random(in: size.height * 0.42 ... size.height - currentTopInset - 70)
                spawnPoint = CGPoint(x: 34, y: sy)
            } else {
                let sy = CGFloat.random(in: size.height * 0.42 ... size.height - currentTopInset - 70)
                spawnPoint = CGPoint(x: size.width - 34, y: sy)
            }
            zombie.position = spawnPoint

            let radius: CGFloat = isBrute ? 16 : (isRunner ? 12 : 13.5)
            let body = SKPhysicsBody(circleOfRadius: radius)
            body.mass = isBrute ? 2.4 : (isRunner ? 1.15 : 1.45)
            body.linearDamping = 3.8
            body.angularDamping = 4.2
            body.friction = 0.4
            body.restitution = 0.2
            body.categoryBitMask = Category.enemy
            body.collisionBitMask = Category.player | Category.enemy | Category.obstacle
            body.contactTestBitMask = Category.bullet | Category.player
            zombie.physicsBody = body
            actorsLayer.addChild(zombie)
        }
    }

    // MARK: - Фигурка зомби-человечка

    private func makeDetailedZombieHuman(isRunner: Bool, isBrute: Bool) -> SKNode {
        let root = SKNode()
        let scaleFactor: CGFloat = isBrute ? 1.22 : (isRunner ? 0.92 : 1.0)
        root.setScale(scaleFactor)

        let shadow = SKShapeNode(ellipseOf: CGSize(width: 32, height: 24))
        shadow.position = CGPoint(x: 2, y: -3.5)
        shadow.fillColor = SKColor.black.withAlphaComponent(0.45)
        shadow.strokeColor = .clear
        shadow.zPosition = -3
        root.addChild(shadow)

        let skinColor = isBrute
            ? SKColor(red: 0.34, green: 0.47, blue: 0.31, alpha: 1.0)
            : SKColor(red: 0.44, green: 0.58, blue: 0.37, alpha: 1.0)

        let shirtColor = isBrute
            ? SKColor(red: 0.30, green: 0.16, blue: 0.16, alpha: 1.0)
            : (isRunner
                ? SKColor(red: 0.60, green: 0.23, blue: 0.18, alpha: 1.0)
                : SKColor(red: 0.24, green: 0.29, blue: 0.35, alpha: 1.0))

        // Левая и правая руки + кисти, вытянутые вперёд
        for side in [-1.0, 1.0] as [CGFloat] {
            let arm = SKShapeNode(rectOf: CGSize(width: 14, height: 5.5), cornerRadius: 2.5)
            arm.position = CGPoint(x: 11, y: side * 11)
            arm.fillColor = skinColor
            arm.strokeColor = .black
            arm.lineWidth = 1
            arm.zPosition = 0
            root.addChild(arm)

            let hand = SKShapeNode(circleOfRadius: 3.1)
            hand.position = CGPoint(x: 18.5, y: side * 11)
            hand.fillColor = skinColor
            hand.strokeColor = .black
            hand.lineWidth = 0.8
            hand.zPosition = 1
            root.addChild(hand)
        }

        // Плечи / торс человечка
        let torso = SKShapeNode(rectOf: CGSize(width: 15, height: 26), cornerRadius: 7)
        torso.fillColor = shirtColor
        torso.strokeColor = .black
        torso.lineWidth = 1.4
        torso.zPosition = 1
        root.addChild(torso)

        // Шея и голова с лицом/глазами
        let neck = SKShapeNode(circleOfRadius: 5)
        neck.position = CGPoint(x: 1, y: 0)
        neck.fillColor = skinColor
        neck.strokeColor = .black
        neck.lineWidth = 1
        neck.zPosition = 2
        root.addChild(neck)

        let head = SKShapeNode(circleOfRadius: 8.6)
        head.position = CGPoint(x: 1.5, y: 0)
        head.fillColor = skinColor
        head.strokeColor = .black
        head.lineWidth = 1.3
        head.zPosition = 3
        root.addChild(head)

        for eyeY in [-3.0, 3.0] as [CGFloat] {
            let eye = SKShapeNode(circleOfRadius: 1.6)
            eye.position = CGPoint(x: 8.5, y: eyeY)
            eye.fillColor = isRunner ? .yellow : SKColor(red: 1.0, green: 0.25, blue: 0.20, alpha: 1.0)
            eye.strokeColor = .clear
            eye.zPosition = 4
            root.addChild(eye)
        }

        return root
    }

    // MARK: - Touch handling (COD Mobile style)

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let loc = touch.location(in: self)

            if hypot(loc.x - fireButton.position.x, loc.y - fireButton.position.y) <= 46 {
                isFireHeld = true
                fireButton.fillColor = SKColor(red: 1.0, green: 0.32, blue: 0.22, alpha: 0.85)
                continue
            }

            if hypot(loc.x - reloadButton.position.x, loc.y - reloadButton.position.y) <= 34 {
                triggerReload()
                continue
            }

            if hypot(loc.x - sprintButton.position.x, loc.y - sprintButton.position.y) <= 34 {
                isSprinting.toggle()
                sprintButton.fillColor = isSprinting
                    ? SKColor.cyan.withAlphaComponent(0.35)
                    : SKColor.black.withAlphaComponent(0.55)
                updateHUD()
                continue
            }

            if loc.x < size.width * 0.5 && moveTouch == nil {
                moveTouch = touch
                let mx = max(72, min(loc.x, size.width * 0.42))
                let my = max(90, min(loc.y, size.height * 0.45))
                moveStickCenter = CGPoint(x: mx, y: my)
                moveBaseRing.position = moveStickCenter
                updateMoveStick(with: loc)
            } else if aimTouch == nil {
                aimTouch = touch
                let ax = max(size.width * 0.58, min(loc.x, size.width - 72))
                let ay = max(90, min(loc.y, size.height * 0.45))
                aimStickCenter = CGPoint(x: ax, y: ay)
                aimBaseRing.position = aimStickCenter
                hasManualAim = true
                updateAimStick(with: loc)
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let loc = touch.location(in: self)
            if touch == moveTouch {
                updateMoveStick(with: loc)
            } else if touch == aimTouch {
                hasManualAim = true
                updateAimStick(with: loc)
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let loc = touch.location(in: self)
            if hypot(loc.x - fireButton.position.x, loc.y - fireButton.position.y) <= 52 {
                isFireHeld = false
                fireButton.fillColor = SKColor(red: 0.90, green: 0.24, blue: 0.18, alpha: 0.48)
            }
            if touch == moveTouch {
                moveTouch = nil
                resetMoveStickVisuals()
            } else if touch == aimTouch {
                aimTouch = nil
                resetAimStickVisuals()
            }
        }
        if touches.count == event?.allTouches?.count {
            isFireHeld = false
            fireButton.fillColor = SKColor(red: 0.90, green: 0.24, blue: 0.18, alpha: 0.48)
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchesEnded(touches, with: event)
    }

    private func updateMoveStick(with loc: CGPoint) {
        let maxRadius: CGFloat = 46
        let dx = loc.x - moveStickCenter.x
        let dy = loc.y - moveStickCenter.y
        let dist = hypot(dx, dy)
        let clamped = min(dist, maxRadius)
        let angle = atan2(dy, dx)

        let knobX = moveStickCenter.x + cos(angle) * clamped
        let knobY = moveStickCenter.y + sin(angle) * clamped
        moveKnob.position = CGPoint(x: knobX, y: knobY)

        let norm = clamped / maxRadius
        moveVector = CGVector(dx: cos(angle) * norm, dy: sin(angle) * norm)
    }

    private func updateAimStick(with loc: CGPoint) {
        let maxRadius: CGFloat = 42
        let dx = loc.x - aimStickCenter.x
        let dy = loc.y - aimStickCenter.y
        let dist = hypot(dx, dy)
        let clamped = min(dist, maxRadius)
        let angle = atan2(dy, dx)

        let knobX = aimStickCenter.x + cos(angle) * clamped
        let knobY = aimStickCenter.y + sin(angle) * clamped
        aimKnob.position = CGPoint(x: knobX, y: knobY)

        let norm = clamped / maxRadius
        aimVector = CGVector(dx: cos(angle) * norm, dy: sin(angle) * norm)
        if norm > 0.15 {
            aimAngle = angle
        }
    }

    private func triggerReload() {
        guard !godMode, !isReloading, ammoInMag < weapon.magazineSize, reserveAmmo > 0 else { return }
        isReloading = true
        reloadEndTime = CACurrentMediaTime() + 1.05
        updateHUD()
    }

    // MARK: - Main 60 FPS loop

    override func update(_ currentTime: TimeInterval) {
        if isReloading && currentTime >= reloadEndTime {
            let needed = weapon.magazineSize - ammoInMag
            let taken = min(needed, reserveAmmo)
            ammoInMag += taken
            reserveAmmo -= taken
            isReloading = false
            updateHUD()
        }

        if currentTime - lastZombieSpawnTime >= zombieSpawnInterval() {
            spawnZombieBatch(count: 1 + (wave >= 3 ? 1 : 0))
            lastZombieSpawnTime = currentTime
        }

        let shouldTriggerAssault = (currentTime - lastZombieAssaultTime >= 4.2)
        if shouldTriggerAssault {
            lastZombieAssaultTime = currentTime
        }

        let moveMag = hypot(moveVector.dx, moveVector.dy)
        if let pBody = playerNode.physicsBody {
            let speedForce: CGFloat = isSprinting ? 1560 : 1060
            pBody.applyForce(CGVector(dx: moveVector.dx * speedForce, dy: moveVector.dy * speedForce))
        }

        if moveMag > 0.12 {
            let stepRate: CGFloat = isSprinting ? 0.28 : 0.18
            walkPhase += stepRate * (0.5 + moveMag * 0.7)
            let bobY = sin(walkPhase * 2) * 1.6
            let scaleVal = 1.0 + cos(walkPhase * 2) * 0.025
            playerBodyGroup.position = CGPoint(x: 0, y: bobY)
            playerBodyGroup.setScale(scaleVal)
            playerLeftArm.position = CGPoint(x: 4 + sin(walkPhase) * 2.2, y: -13)
            playerRightArm.position = CGPoint(x: 2 - sin(walkPhase) * 2.2, y: 13)

            let stepInterval: TimeInterval = isSprinting ? 0.22 : 0.34
            if currentTime - lastFootstepTime >= stepInterval {
                spawnFootstepMark(at: playerNode.position, angle: atan2(moveVector.dy, moveVector.dx))
                lastFootstepTime = currentTime
            }
        } else {
            playerBodyGroup.position = .zero
            playerBodyGroup.setScale(1.0)
            playerLeftArm.position = CGPoint(x: 4, y: -13)
            playerRightArm.position = CGPoint(x: 2, y: 13)
        }

        let nearest = nearestZombie()
        if hasManualAim && hypot(aimVector.dx, aimVector.dy) > 0.15 {
            aimAngle = atan2(aimVector.dy, aimVector.dx)
        } else if let target = nearest {
            let dx = target.position.x - playerNode.position.x
            let dy = target.position.y - playerNode.position.y
            aimAngle = atan2(dy, dx)
        } else if moveMag > 0.15 {
            aimAngle = atan2(moveVector.dy, moveVector.dx)
        }
        playerNode.zRotation = aimAngle

        let wantsToFire = isFireHeld || (hasManualAim && hypot(aimVector.dx, aimVector.dy) > 0.75)
        if wantsToFire && !isReloading && currentTime - lastShotTime >= weapon.fireRate {
            fireWeapon()
            lastShotTime = currentTime
        }

        let baseZombieSpeed: CGFloat = (mode == .survival ? 92 + CGFloat(wave) * 7.5 : 85)
        for node in actorsLayer.children where node.name == "zombie" {
            guard let zBody = node.physicsBody else { continue }
            let dx = playerNode.position.x - node.position.x
            let dy = playerNode.position.y - node.position.y
            let dist = max(hypot(dx, dy), 1)
            let dirX = dx / dist
            let dirY = dy / dist
            node.zRotation = atan2(dirY, dirX)

            let walkSeed = node.userData?["walkSeed"] as? CGFloat ?? 0
            let wobble = sin(CGFloat(currentTime) * 8.0 + walkSeed) * 0.14
            node.zRotation += wobble

            let isRunner = node.userData?["runner"] as? Bool ?? false
            let isBrute = node.userData?["brute"] as? Bool ?? false
            let speedMult: CGFloat = isRunner ? 1.35 : (isBrute ? 0.74 : 1.0)

            let vx = dirX * baseZombieSpeed * speedMult
            let vy = dirY * baseZombieSpeed * speedMult
            zBody.applyForce(CGVector(dx: (vx - zBody.velocity.dx) * 3.6, dy: (vy - zBody.velocity.dy) * 3.6))

            if shouldTriggerAssault && dist < 240 {
                let lastLunged = node.userData?["lastLunged"] as? TimeInterval ?? 0
                if currentTime - lastLunged >= 3.5 {
                    node.userData?["lastLunged"] = currentTime
                    zBody.applyImpulse(CGVector(dx: dirX * 135, dy: dirY * 135))
                    node.run(.sequence([
                        .colorize(with: .red, colorBlendFactor: 0.55, duration: 0.08),
                        .colorize(withColorBlendFactor: 0.0, duration: 0.14)
                    ]))
                }
            }
        }

        if hypot(cameraShakeOffset.x, cameraShakeOffset.y) > 0.2 {
            cameraShakeOffset.x *= 0.65
            cameraShakeOffset.y *= 0.65
            actorsLayer.position = cameraShakeOffset
            fxLayer.position = cameraShakeOffset
        } else {
            cameraShakeOffset = .zero
            actorsLayer.position = .zero
            fxLayer.position = .zero
        }

        if zombiesRemainingInWave <= 0 {
            wave += 1
            if mode == .classic && wave > 4 {
                onGameOver?(score + 500, wave - 1)
                return
            }
            if mode == .classic && !godMode {
                hp = min(maxHp, hp + 25)
            }
            configureWaveForMode()
            spawnZombieBatch(count: min(4, zombiesRemainingInWave))
            updateHUD()
        }
    }

    private func spawnFootstepMark(at pos: CGPoint, angle: CGFloat) {
        let mark = SKShapeNode(rectOf: CGSize(width: 6, height: 3), cornerRadius: 1)
        mark.position = pos
        mark.zRotation = angle
        mark.fillColor = SKColor.black.withAlphaComponent(0.22)
        mark.strokeColor = .clear
        mark.zPosition = -14
        decalsLayer.addChild(mark)
        mark.run(.sequence([.wait(forDuration: 2.2), .fadeOut(withDuration: 0.5), .removeFromParent()]))
        if decalsLayer.children.count > 45 {
            decalsLayer.children.first?.removeFromParent()
        }
    }

    private func nearestZombie() -> SKNode? {
        actorsLayer.children
            .filter { $0.name == "zombie" }
            .min {
                hypot($0.position.x - playerNode.position.x, $0.position.y - playerNode.position.y) <
                hypot($1.position.x - playerNode.position.x, $1.position.y - playerNode.position.y)
            }
    }

    private func fireWeapon() {
        if !godMode {
            if ammoInMag <= 0 {
                triggerReload()
                return
            }
            ammoInMag -= 1
            if ammoInMag == 0 && reserveAmmo > 0 {
                triggerReload()
            }
        }

        let spread: CGFloat = isSprinting ? 0.095 : 0.03
        let shotAngle = aimAngle + CGFloat.random(in: -spread...spread)
        let dirX = cos(shotAngle)
        let dirY = sin(shotAngle)

        playerNode.physicsBody?.applyImpulse(CGVector(dx: -dirX * weapon.recoilImpulse * 0.75, dy: -dirY * weapon.recoilImpulse * 0.75))

        weaponBarrelNode?.run(.sequence([
            .moveBy(x: -3.5, y: 0, duration: 0.03),
            .moveBy(x: 3.5, y: 0, duration: 0.05)
        ]))
        cameraShakeOffset = CGPoint(x: -dirX * 2.5, y: -dirY * 2.5)

        let muzzlePos = CGPoint(
            x: playerNode.position.x + dirX * 28,
            y: playerNode.position.y + dirY * 28
        )
        spawnMuzzleFlash(at: muzzlePos, angle: shotAngle)
        spawnShellCasing(dirX: dirX, dirY: dirY)

        let tracer = SKShapeNode(rectOf: CGSize(width: 18, height: 3.5), cornerRadius: 1.5)
        tracer.fillColor = godMode
            ? SKColor(red: 0.35, green: 0.94, blue: 1.0, alpha: 1.0)
            : SKColor(red: 1.0, green: 0.80, blue: 0.22, alpha: 1.0)
        tracer.strokeColor = .clear
        tracer.position = muzzlePos
        tracer.zRotation = shotAngle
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
        actorsLayer.addChild(tracer)

        tracer.run(.sequence([.wait(forDuration: 1.15), .removeFromParent()]))
        updateHUD()
    }

    private func spawnMuzzleFlash(at point: CGPoint, angle: CGFloat) {
        let flash = SKShapeNode(ellipseOf: CGSize(width: 16, height: 9))
        flash.position = point
        flash.fillColor = SKColor(red: 1.0, green: 0.86, blue: 0.35, alpha: 0.95)
        flash.strokeColor = .clear
        flash.zRotation = angle
        fxLayer.addChild(flash)
        flash.run(.sequence([.fadeOut(withDuration: 0.055), .removeFromParent()]))
    }

    private func spawnHitMarker(at point: CGPoint, kill: Bool) {
        let color: SKColor = kill ? SKColor(red: 1.0, green: 0.22, blue: 0.20, alpha: 1.0) : .white
        let marker = SKNode()
        marker.position = point
        marker.zPosition = 30

        for rot in [.pi / 4, -.pi / 4] as [CGFloat] {
            let bar = SKShapeNode(rectOf: CGSize(width: 12, height: 2), cornerRadius: 1)
            bar.fillColor = color
            bar.strokeColor = .clear
            bar.zRotation = rot
            marker.addChild(bar)
        }
        fxLayer.addChild(marker)
        marker.run(.sequence([
            .scale(to: kill ? 1.35 : 1.1, duration: 0.06),
            .fadeOut(withDuration: 0.09),
            .removeFromParent()
        ]))
    }

    private func spawnShellCasing(dirX: CGFloat, dirY: CGFloat) {
        let casing = SKShapeNode(rectOf: CGSize(width: 5.5, height: 2.5))
        casing.fillColor = SKColor(red: 0.96, green: 0.78, blue: 0.22, alpha: 1.0)
        casing.strokeColor = .clear
        casing.position = playerNode.position
        casing.zPosition = 4

        let perpX = -dirY
        let perpY = dirX
        let cBody = SKPhysicsBody(rectangleOf: CGSize(width: 5.5, height: 2.5))
        cBody.mass = 0.02
        cBody.linearDamping = 6.5
        cBody.angularDamping = 6.5
        cBody.categoryBitMask = Category.debris
        cBody.collisionBitMask = Category.obstacle
        cBody.applyImpulse(CGVector(dx: perpX * 9 + CGFloat.random(in: -2...2), dy: perpY * 9 + CGFloat.random(in: -2...2)))
        cBody.applyAngularImpulse(CGFloat.random(in: -0.06...0.06))
        casing.physicsBody = cBody
        fxLayer.addChild(casing)

        casing.run(.sequence([.wait(forDuration: 1.6), .fadeOut(withDuration: 0.25), .removeFromParent()]))
    }

    func didBegin(_ contact: SKPhysicsContact) {
        let a = contact.bodyA
        let b = contact.bodyB

        if (a.categoryBitMask == Category.bullet && b.categoryBitMask == Category.enemy) ||
           (b.categoryBitMask == Category.bullet && a.categoryBitMask == Category.enemy) {
            let bulletNode = a.categoryBitMask == Category.bullet ? a.node : b.node
            let zombieNode = a.categoryBitMask == Category.enemy ? a.node : b.node

            let dirX = bulletNode?.userData?["dirX"] as? CGFloat ?? 0
            let dirY = bulletNode?.userData?["dirY"] as? CGFloat ?? 0
            let hitPos = bulletNode?.position ?? zombieNode?.position ?? .zero
            bulletNode?.removeFromParent()

            guard let zombie = zombieNode else { return }
            let mult: CGFloat = godMode ? 1.85 : 1.0
            zombie.physicsBody?.applyImpulse(CGVector(dx: dirX * weapon.knockbackImpulse * mult, dy: dirY * weapon.knockbackImpulse * mult))

            var zHp = zombie.userData?["hp"] as? Int ?? 50
            let dmg = weapon.damage * (godMode ? 2 : 1)
            zHp -= dmg
            zombie.userData?["hp"] = zHp

            zombie.run(.sequence([
                .colorize(with: .white, colorBlendFactor: 0.65, duration: 0.04),
                .colorize(withColorBlendFactor: 0.0, duration: 0.06)
            ]))

            if zHp <= 0 {
                spawnHitMarker(at: zombie.position, kill: true)
                zombie.removeFromParent()
                zombiesRemainingInWave = max(0, zombiesRemainingInWave - 1)
                zombiesKilled += 1
                score += dmg * 2
                updateHUD()
            } else {
                spawnHitMarker(at: hitPos, kill: false)
            }
        }

        if (a.categoryBitMask == Category.player && b.categoryBitMask == Category.enemy) ||
           (b.categoryBitMask == Category.player && a.categoryBitMask == Category.enemy) {
            let zombieNode = a.categoryBitMask == Category.enemy ? a.node : b.node
            zombieNode?.removeFromParent()
            zombiesRemainingInWave = max(0, zombiesRemainingInWave - 1)

            if !godMode {
                let isBrute = zombieNode?.userData?["brute"] as? Bool ?? false
                let baseDmg = isBrute ? 20 : 12
                hp -= (mode == .survival ? baseDmg : max(8, baseDmg - 4))
                cameraShakeOffset = CGPoint(x: CGFloat.random(in: -8...8), y: CGFloat.random(in: -8...8))
                if hp <= 0 {
                    onGameOver?(score, wave)
                }
            }
            updateHUD()
        }
    }

    private func updateHUD() {
        let hpText = godMode ? "HP: ∞" : "HP: \(max(hp, 0))"
        let ammoText: String
        if godMode {
            ammoText = "БК: ∞"
        } else if isReloading {
            ammoText = "ПЕРЕЗАРЯДКА..."
        } else {
            ammoText = "БК: \(ammoInMag)/\(reserveAmmo)"
        }

        hudPrimaryLabel.text = "\(mode.rawValue.uppercased()) | \(hpText) | ЗОМБИ: \(zombiesRemainingInWave)"
        ammoHudLabel.text = "\(weapon.name.uppercased()) | \(ammoText) | ВОЛНА \(wave)"
        hudSecondaryLabel.text = godMode
            ? "GOD MODE • УБИТО: \(zombiesKilled) • ОЧКИ: \(score)"
            : "УБИТО: \(zombiesKilled) • ОЧКИ: \(score) • \(isSprinting ? "СПРИНТ" : "ТАКТИКА")"
    }
}
