import SwiftUI
import SceneKit

/// Charge un modèle : « scan », la vraie moto numérisée, ou « moto », la moto dessinée pièce par pièce (Outils/moto.py).
/// Les fichiers du scan sont privés : absents de ce dépôt, ils sont ajoutés à l’IPA après la compilation. Sans eux, la moto dessinée sert partout.
enum MotoModele {
    private struct Doc: Decodable {
        struct Group: Decodable { let name: String, pivot: [Float], explode: [Float], fold: [Float]? }
        struct Material: Decodable { let color: [Double], metal: Double, rough: Double, glow: Double?, texture: String?, flat: Bool? }
        struct Part: Decodable { let group: String, material: String, vertexOffset: Int, vertexCount: Int, indexOffset: Int, indexCount: Int }
        let groups: [Group], materials: [String: Material], parts: [Part]
    }
    struct Moto { let root: SCNNode; let explode: [String: SCNVector3]; let pivot: [String: SCNVector3]; let fold: [String: simd_quatf] }

    private static let scan = Task.detached(priority: .userInitiated) { build("scan") ?? build("moto") }
    private static let dessin = Task.detached(priority: .userInitiated) { build("moto") }

    /// Copie indépendante : la géométrie est partagée, pas les matériaux lumineux.
    static func load(pieces: Bool = false) async -> Moto? {
        guard let m = await (pieces ? dessin : scan).value else { return nil }
        let root = m.root.clone()
        root.enumerateHierarchy { node, _ in
            guard let g = node.geometry, let mat = g.firstMaterial, let copy = g.copy() as? SCNGeometry, let own = mat.copy() as? SCNMaterial else { return }
            copy.materials = [own]
            node.geometry = copy
        }
        return Moto(root: root, explode: m.explode, pivot: m.pivot, fold: m.fold)
    }

    private static func build(_ fichier: String) -> Moto? {
        guard let j = Bundle.main.url(forResource: fichier, withExtension: "json"), let b = Bundle.main.url(forResource: fichier, withExtension: "bin"),
              let doc = try? JSONDecoder().decode(Doc.self, from: Data(contentsOf: j)), let packed = try? Data(contentsOf: b),
              let bin = try? (packed as NSData).decompressed(using: .zlib) as Data else { return nil }
        func srgb(_ v: Double) -> CGFloat { CGFloat(v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - 0.055) }
        var mats: [String: SCNMaterial] = [:]
        for (name, m) in doc.materials {
            let s = SCNMaterial()
            s.name = name
            // Le scan est une photo : sa lumière est déjà dans l’image, en rajouter délave les couleurs.
            s.lightingModel = m.flat == true ? .constant : .physicallyBased
            let color = UIColor(red: srgb(m.color[0]), green: srgb(m.color[1]), blue: srgb(m.color[2]), alpha: 1)
            if let t = m.texture, let image = UIImage(named: t.contains(".") ? t : t + ".png") {
                s.diffuse.contents = image
                s.diffuse.wrapS = .repeat; s.diffuse.wrapT = .repeat
                s.diffuse.mipFilter = .linear; s.diffuse.maxAnisotropy = 8
            } else { s.diffuse.contents = color }
            s.metalness.contents = m.metal
            s.roughness.contents = m.rough
            if let glow = m.glow { s.emission.contents = s.diffuse.contents; s.emission.intensity = glow }
            if m.flat == true, name == "feu" { s.emission.contents = UIColor(red: 0.9, green: 0.02, blue: 0.02, alpha: 1) }
            mats[name] = s
        }
        let root = SCNNode()
        var groups: [String: SCNNode] = [:], explode: [String: SCNVector3] = [:], pivot: [String: SCNVector3] = [:], fold: [String: simd_quatf] = [:]
        for g in doc.groups {
            let n = SCNNode()
            n.name = g.name
            n.position = SCNVector3(g.pivot[0], g.pivot[1], g.pivot[2])
            pivot[g.name] = n.position
            explode[g.name] = SCNVector3(g.explode[0], g.explode[1], g.explode[2])
            if let q = g.fold, q.count == 4 { fold[g.name] = simd_quatf(ix: q[0], iy: q[1], iz: q[2], r: q[3]) }
            groups[g.name] = n
            root.addChildNode(n)
        }
        for p in doc.parts {
            let v = bin.subdata(in: p.vertexOffset..<p.vertexOffset + p.vertexCount * 32)
            func source(_ s: SCNGeometrySource.Semantic, _ n: Int, _ offset: Int) -> SCNGeometrySource {
                SCNGeometrySource(data: v, semantic: s, vectorCount: p.vertexCount, usesFloatComponents: true, componentsPerVector: n,
                                  bytesPerComponent: 4, dataOffset: offset, dataStride: 32)
            }
            let e = SCNGeometryElement(data: bin.subdata(in: p.indexOffset..<p.indexOffset + p.indexCount * 4), primitiveType: .triangles,
                                       primitiveCount: p.indexCount / 3, bytesPerIndex: 4)
            let g = SCNGeometry(sources: [source(.vertex, 3, 0), source(.normal, 3, 12), source(.texcoord, 2, 24)], elements: [e])
            if let m = mats[p.material] { g.materials = [m] }
            groups[p.group]?.addChildNode(SCNNode(geometry: g))
        }
        return Moto(root: root, explode: explode, pivot: pivot, fold: fold)
    }
}

/// La scène et son mouvement. Tout est intégré image par image dans `updateAtTime`.
final class MotoScene: NSObject, ObservableObject, SCNSceneRendererDelegate {
    let scene = SCNScene()
    let camera = SCNNode()
    weak var view: SCNView?
    @Published private(set) var ready = false
    @Published private(set) var exploded = false
    @Published private(set) var lights = false
    @Published private(set) var rolling = false

    // Consignes, lues par la boucle de rendu.
    var kmh: Float = 0
    var lean: Float = 0
    var idleSpin = true
    var calm = false
    var yaw: Float = -0.42, pitch: Float = 0.14, distance: Float = 4.3
    var target = SCNVector3(0, 0.56, 0)

    private var now: (kmh: Float, lean: Float, yaw: Float, pitch: Float, distance: Float) = (0, 0, -2.2, 0.55, 8)
    private let bike = SCNNode(), road = SCNNode(), beam = SCNNode()
    private var moto: MotoModele.Moto?
    private var pieces: MotoModele.Moto?  // moto dessinée, montrée seulement en vue éclatée
    private var wheels: [(SCNNode, Float)] = []
    private var stand: (node: SCNNode, folded: simd_quatf)?
    private var fold: Float = 0  // 0 : béquille sortie, 1 : repliée
    private var last: TimeInterval = 0
    private var touched = Date.distantPast
    private let small: Bool

    init(small: Bool = false) {
        self.small = small
        super.init()
        if let env = UIImage(named: "studio.png") { scene.lightingEnvironment.contents = env; scene.lightingEnvironment.intensity = 1.7 }
        let cam = SCNCamera()
        cam.projectionDirection = .horizontal
        cam.fieldOfView = 36
        cam.zNear = 0.05
        cam.wantsHDR = !small
        cam.wantsExposureAdaptation = false  // sinon le fond noir fait surexposer la moto
        cam.bloomIntensity = 0.5; cam.bloomThreshold = 0.9; cam.bloomBlurRadius = 10
        camera.camera = cam
        scene.rootNode.addChildNode(camera)
        scene.rootNode.addChildNode(bike)

        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .directional
        key.light?.intensity = 900
        key.light?.castsShadow = !small
        key.light?.shadowMapSize = CGSize(width: 2048, height: 2048)
        key.light?.shadowRadius = 5
        key.light?.shadowSampleCount = 8
        key.light?.shadowColor = UIColor(white: 0, alpha: 0.7)
        key.light?.orthographicScale = 2.2
        key.position = SCNVector3(1.5, 4, 3)
        key.look(at: SCNVector3(0, 0.3, 0))
        scene.rootNode.addChildNode(key)
        guard !small else { return }

        let fond = UIColor(named: "Fond") ?? .black
        scene.background.contents = fond
        scene.fogColor = fond
        scene.fogStartDistance = 5; scene.fogEndDistance = 13
        let floor = SCNFloor()
        floor.reflectivity = 0.16; floor.reflectionFalloffEnd = 1.2; floor.reflectionResolutionScaleFactor = 0.5
        let m = SCNMaterial()
        m.lightingModel = .lambert
        m.diffuse.contents = UIColor(white: 0.17, alpha: 1)
        // Le sol se fond dans l’arrière-plan au lieu de s’arrêter net à l’horizon.
        m.shaderModifiers = [.fragment: """
        #pragma transparent
        #pragma body
        float3 sol = (scn_frame.inverseViewTransform * float4(_surface.position, 1.0)).xyz;
        _output.color *= 1.0 - smoothstep(1.6, 6.5, length(sol.xz));
        """]
        floor.materials = [m]
        scene.rootNode.addChildNode(SCNNode(geometry: floor))

        // Marquage au sol, qui défile quand la moto roule.
        for i in 0..<14 {
            for z: Float in [-1.1, 1.1] {
                let g = SCNPlane(width: 0.7, height: 0.07)
                let line = SCNMaterial()
                line.lightingModel = .constant
                line.diffuse.contents = UIColor(red: 0.70, green: 0.88, blue: 0.12, alpha: 1)
                g.materials = [line]
                let n = SCNNode(geometry: g)
                n.eulerAngles.x = -.pi / 2
                n.position = SCNVector3(Float(i) * 1.4 - 9.8, 0.004, z)
                road.addChildNode(n)
            }
        }
        road.opacity = 0
        scene.rootNode.addChildNode(road)

        beam.light = SCNLight()
        beam.light?.type = .spot
        beam.light?.color = UIColor(red: 0.85, green: 0.92, blue: 1, alpha: 1)
        beam.light?.intensity = 0
        beam.light?.spotInnerAngle = 12; beam.light?.spotOuterAngle = 55
        beam.position = SCNVector3(0.74, 0.79, 0)
        beam.look(at: SCNVector3(3, 0, 0))
        bike.addChildNode(beam)
    }

    @MainActor func load() async {
        guard moto == nil, let m = await MotoModele.load(), moto == nil else { return }
        moto = m
        for (name, r) in [("roueAr", Float(0.315)), ("roueAv", Float(0.300))] {
            if let n = m.root.childNode(withName: name, recursively: false) { wheels.append((n, r)) }
        }
        if let q = m.fold["bequille"], let n = m.root.childNode(withName: "bequille", recursively: false) { stand = (n, q) }
        bike.addChildNode(m.root)
        applyLights(0)
        if !small { Task { await loadPieces() } }
        if small || calm { now = (kmh, lean, yaw, pitch, distance); fold = kmh > 3 ? 1 : 0 }
        ready = true
    }

    /// Le scan est d’un seul tenant : pour l’éclaté, la moto dessinée prend sa place.
    @MainActor func loadPieces() async {
        guard pieces == nil, let p = await MotoModele.load(pieces: true), pieces == nil else { return }
        p.root.opacity = 0; p.root.isHidden = true
        pieces = p
        bike.addChildNode(p.root)
        applyLights(0)
    }

    // MARK: Actions

    func toggleExploded() {
        guard let scan = moto, let moto = pieces else { return }
        exploded.toggle()
        if exploded { rolling = false; kmh = 0; distance = max(distance, 5.4) } else { distance = 4.3 }
        SCNTransaction.begin()
        SCNTransaction.animationDuration = calm ? 0 : 1.1
        SCNTransaction.animationTimingFunction = CAMediaTimingFunction(controlPoints: 0.3, 1.4, 0.5, 1)
        for n in moto.root.childNodes {
            guard let name = n.name, let p = moto.pivot[name], let e = moto.explode[name] else { continue }
            let k: Float = exploded ? 1 : 0
            n.position = SCNVector3(p.x + e.x * k, p.y + (e.y + 0.10) * k, p.z + e.z * k)
        }
        SCNTransaction.commit()
        let show = exploded ? moto.root : scan.root, hide = exploded ? scan.root : moto.root, time = calm ? 0 : 0.35
        // Au retour, les pièces se rassemblent avant de laisser la place au scan.
        let wait = calm || exploded ? 0 : 0.75
        show.removeAllActions(); hide.removeAllActions()
        show.runAction(.sequence([.wait(duration: wait), .unhide(), .fadeIn(duration: time)]))
        hide.runAction(.sequence([.wait(duration: wait), .fadeOut(duration: time), .hide()]))
    }

    func toggleRolling() {
        if exploded { toggleExploded() }
        rolling.toggle()
        kmh = rolling ? 70 : 0
    }

    func toggleLights() { lights.toggle(); applyLights(0.35) }

    private func applyLights(_ duration: Double) {
        SCNTransaction.begin()
        SCNTransaction.animationDuration = duration
        for root in [moto?.root, pieces?.root] { root?.enumerateHierarchy { n, _ in
            guard let m = n.geometry?.firstMaterial else { return }
            let photo = m.lightingModel == .constant
            if m.name == "phare" { m.emission.intensity = self.lights ? 3 : photo ? 0 : 0.12 }
            if m.name == "feu" { m.emission.intensity = self.lights ? 2.2 : photo ? 0 : 0.35 }
        } }
        beam.light?.intensity = lights ? 2600 : 0
        SCNTransaction.commit()
    }

    func look(yaw y: Float, pitch p: Float) {
        touched = Date()
        // Prend le chemin le plus court autour de la moto.
        yaw = y + ((now.yaw - y) / (2 * .pi)).rounded() * 2 * .pi
        pitch = p
    }

    func drag(dx: Float, dy: Float) {
        touched = Date()
        yaw -= dx * 0.009
        pitch = min(1.35, max(0.03, pitch + dy * 0.006))
    }

    func zoom(_ k: Float) { touched = Date(); distance = min(7, max(1.3, distance / k)) }

    /// Groupe touché, mis en valeur par un flash.
    func pick(_ point: CGPoint) -> String? {
        guard let view, let root = exploded ? pieces?.root : moto?.root else { return nil }
        guard let hit = view.hitTest(point, options: [.searchMode: SCNHitTestSearchMode.closest.rawValue, .rootNode: root]).first,
              let group = hit.node.parent, let name = group.name else { return nil }
        touched = Date()
        for n in group.childNodes {
            guard let m = n.geometry?.firstMaterial, !["phare", "feu", "ecran", "liseret", "led"].contains(m.name ?? "") else { continue }
            // Le scan garde sa propre lueur (sa photo) : le flash passe par la couleur qui multiplie l’image.
            m.multiply.contents = UIColor(red: 0.70, green: 0.88, blue: 0.12, alpha: 1)
            m.multiply.intensity = 1
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.9
            m.multiply.intensity = 0
            SCNTransaction.commit()
        }
        return name
    }

    // MARK: Boucle

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        let dt = Float(min(0.05, max(0, last == 0 ? 0 : time - last)))
        last = time
        guard ready else { return }
        if idleSpin, !calm, touched.timeIntervalSinceNow < -4 { yaw += dt * 0.22 }
        func ease(_ a: Float, _ b: Float, _ rate: Float) -> Float { calm ? b : a + (b - a) * (1 - exp(-dt * rate)) }
        now.kmh = ease(now.kmh, kmh, 1.6)
        now.lean = ease(now.lean, lean, 5)
        now.yaw = ease(now.yaw, yaw, 4.5)
        now.pitch = ease(now.pitch, pitch, 4.5)
        now.distance = ease(now.distance, distance, 3.5)

        let v = calm ? 0 : now.kmh / 3.6
        for (n, r) in wheels { n.eulerAngles.z = (n.eulerAngles.z - v * dt / r).truncatingRemainder(dividingBy: 2 * .pi) }
        // La béquille se replie dès le départ et ne redescend qu’à l’arrêt.
        if let stand {
            let up = kmh > 3 || now.kmh > 3
            fold = calm ? (up ? 1 : 0) : min(1, max(0, fold + (up ? dt : -dt) / 0.55))
            stand.node.simdOrientation = simd_slerp(simd_quatf(ix: 0, iy: 0, iz: 0, r: 1), stand.folded, fold * fold * (3 - 2 * fold))
        }
        if !small {
            road.opacity = CGFloat(min(1, v / 8)) * 0.8
            road.position.x = (road.position.x - v * dt).truncatingRemainder(dividingBy: 1.4)
            let shake = min(1, v / 15) * 0.0022
            bike.position.y = shake * sin(Float(time.truncatingRemainder(dividingBy: 100)) * 55)
        }
        bike.eulerAngles.x = now.lean * .pi / 180

        let c = cos(now.pitch) * now.distance
        camera.position = SCNVector3(target.x + sin(now.yaw) * c, target.y + sin(now.pitch) * now.distance, target.z + cos(now.yaw) * c)
        // Sans verticale explicite, look(at:) repart de l’inclinaison précédente et la caméra bascule peu à peu.
        camera.look(at: target, up: SCNVector3(0, 1, 0), localFront: SCNNode.localFront)
    }
}

/// Vue SceneKit. `free` : tous les gestes. Sinon, seulement le glissement horizontal, pour laisser défiler la page.
struct MotoVue: UIViewRepresentable {
    let moto: MotoScene
    var active = true
    var free = false
    var interactive = true
    var onPick: ((String?) -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> SCNView {
        let v = SCNView(frame: .zero)
        v.scene = moto.scene
        v.pointOfView = moto.camera
        v.delegate = moto
        v.backgroundColor = .clear
        v.antialiasingMode = .multisampling4X
        v.preferredFramesPerSecond = interactive ? 60 : 30
        v.isUserInteractionEnabled = interactive
        moto.view = v
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pan))
        pan.delegate = context.coordinator
        v.addGestureRecognizer(pan)
        if free { v.addGestureRecognizer(UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pinch))) }
        if onPick != nil { v.addGestureRecognizer(UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tap))) }
        return v
    }

    func updateUIView(_ v: SCNView, context: Context) {
        context.coordinator.parent = self
        v.isPlaying = active
        v.rendersContinuously = active
    }

    static func dismantleUIView(_ v: SCNView, coordinator: Coordinator) { v.isPlaying = false; v.scene = nil }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: MotoVue
        init(_ p: MotoVue) { parent = p }
        @objc func pan(_ g: UIPanGestureRecognizer) {
            let t = g.translation(in: g.view)
            parent.moto.drag(dx: Float(t.x), dy: parent.free ? Float(t.y) : 0)
            g.setTranslation(.zero, in: g.view)
        }
        @objc func pinch(_ g: UIPinchGestureRecognizer) { parent.moto.zoom(Float(g.scale)); g.scale = 1 }
        @objc func tap(_ g: UITapGestureRecognizer) { parent.onPick?(parent.moto.pick(g.location(in: g.view))) }
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard !parent.free, let p = g as? UIPanGestureRecognizer else { return true }
            let v = p.velocity(in: p.view)
            return abs(v.x) > abs(v.y)
        }
    }
}

/// Moto vue de derrière, qui penche avec l'angle estimé.
struct MotoPenchee: View {
    let lean: Double, speed: Double
    @StateObject private var moto = MotoScene(small: true)
    @State private var visible = false
    @Environment(\.accessibilityReduceMotion) private var calme
    @Environment(\.scenePhase) private var phase

    var body: some View {
        GeometryReader { g in
            MotoVue(moto: moto, active: visible && phase == .active, interactive: false)
                // Le champ est horizontal : le recul est calculé pour que la moto tienne toujours dans la hauteur.
                .onChange(of: g.size, initial: true) { _, s in
                    if s.height > 0 { moto.distance = Float(s.width / s.height) * 1.5 / (2 * tan(.pi / 10)) }
                }
        }
            .opacity(moto.ready ? 1 : 0).animation(.easeOut(duration: 0.5), value: moto.ready)
            .onAppear {
                visible = true
                moto.calm = calme; moto.idleSpin = false
                moto.yaw = -.pi / 2; moto.pitch = 0.12; moto.target = SCNVector3(0, 0.55, 0)
                moto.lean = Float(lean); moto.kmh = Float(speed)
            }
            .onDisappear { visible = false }
            .task { await moto.load() }
            .onChange(of: lean) { moto.lean = Float(lean) }
            .onChange(of: speed) { moto.kmh = Float(speed) }
            .accessibilityHidden(true)
    }
}
