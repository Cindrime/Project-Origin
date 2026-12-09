import UIKit
import SceneKit
import simd
import AVFoundation

@main
class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        window = UIWindow(frame: UIScreen.main.bounds)
        window?.rootViewController = ArenaController()
        window?.makeKeyAndVisible()
        return true
    }
}

final class ArenaController: UIViewController {
    let game = SCNView()
    let scene = SCNScene()
    let player = SCNNode(), enemy = SCNNode(), camera = SCNNode()
    let sword = SCNNode(), foeSword = SCNNode()
    var playerRig:FighterRig!, enemyRig:FighterRig!
    var enemyPhase:Float=0, enemyGait:Float=0
    var playerReaction:Float=0, enemyReaction:Float=0
    var enemyStagger:Float=0, guardAge:Float=99, staminaDelay:Float=0
    var enemyMove:EnemyTechnique = .slash
    var enemyTurn=0
    var enemyPoise:Float=100
    var poiseDelay:Float=0
    var enemyPressure:Float=0
    var enemyPhaseTwo=false
    var challenge:ArenaChallenge = .standard
    var activeChallenge:ArenaChallenge {arenaMode == .duel ? challenge:.standard}
    var enemyTempo:Float {activeChallenge.tempo*(enemyPhaseTwo ? 1.12:1)}
    var enemyDamageScale:Float {activeChallenge.damageScale}
    var enemyGuardScale:Float {activeChallenge.guardScale}
    var perfectGuardWindow:Float {activeChallenge.perfectGuardWindow}
    let poiseBar=UIProgressView(progressViewStyle:.default)
    var enemyRecover:Float=0, enemyRecoverTotal:Float=0
    var enemyOrbitSide:Float=1
    let enemyStatus=UILabel()
    var impactPause:Float=0, cameraKick:Float=0, combatNoticeTime:Float=0
    let combatNotice=UILabel()
    let enemyWarning=SCNNode()
    let playerTrail=BladeRibbon(tint:UIColor(red:1,green:0.80,blue:0.43,alpha:1))
    let enemyTrail=BladeRibbon(tint:UIColor(red:1,green:0.35,blue:0.28,alpha:1))
    var sparks:[ArenaSpark]=[]
    let arenaAudio=ArenaAudio()
    var soundButton:UIButton?
    var footDistance:Float=0, enemyFootDistance:Float=0
    var arenaMode:ArenaMode = .duel
    var menuOpen=false
    var roundIntro:Float=3
    var lastIntroNumber=0
    let introPanel=UIView()
    let introNumber=UILabel()
    let introCaption=UILabel()
    var combatReady:Bool {!ended && !menuOpen && !appSuspended && roundIntro<=0}
    var appSuspended=false
    var pendingDodge:Float=0
    var guardRequested=false
    var frameAccumulator:Double=0
    var measuredFPS:Double=60
    var frameSampleTime:Double=0
    var frameSampleCount=0
    var lowPowerGraphics=false
    var showDiagnostics=false
    var showHitboxes=false
    let trainingDebug=TrainingDebug()
    let trainingReadout=UILabel()
    var duelStats=DuelStats()
    var resultOverlay:UIView?
    var recordKey:String {challenge.recordKey}
    var journey=WayfarerJournal.load()
    var attire:WayfarerAttire = .origin
    let attireKey="origin.wayfarer.attire.v1"
    var ambientClock:Float=0
    var ambientEmbers:[SCNNode]=[]
    var brazierFlames:[SCNNode]=[]
    var playerMove:EnemyTechnique = .slash
    var comboGrace:Float=0
    var counterWindow:Float=0
    var counterStrike=false
    var playerStun:Float=0
    let counterHint=UILabel()
    let counterTint=UIColor(red:0.62,green:0.91,blue:1,alpha:1)
    var attackDuration:Float {counterStrike ? 0.58:playerMove.duration}
    var attackCost:Float {counterStrike || (attackTime<=0 && counterWindow>0) ? 10:(combo==2 ? 19:15)}
    var attackDamage:Float {counterStrike ? 38:(playerMove == .thrust ? 30:22)}
    let playerVitals=VitalPanel(title:"VIANDANTE",showStamina:true)
    let enemyVitals=VitalPanel(title:"SENTINELLA",showStamina:false)
    let hint = UILabel()
    var targetLocked=false
    var lockButton:UIButton?
    let targetMarker=TargetMarker()
    var cameraPitch:Float=0
    var playerGaitDirection=SIMD2<Float>(0,1)
    var enemyGaitDirection=SIMD2<Float>(0,1)
    var joystick = CGPoint.zero
    var hp:Float = 100, foeHP:Float = 100, stamina:Float = 100
    var attackTime:Float = 0, enemyAttack:Float = 1.5, dodgeTime:Float = 0, invulnerable:Float = 0
    var phase:Float = 0, heading:Float = 0, guardHeld = false
    var hitDone = false, ended = false
    var display:CADisplayLink?
    var previous:CFTimeInterval = 0
    var cameraYaw:Float = 0
    var vx:Float = 0, vz:Float = 0, stride:Float = 0
    var dodgeX:Float = 0, dodgeZ:Float = -1
    var attackHeading:Float = 0
    let dodgeDuration:Float = 0.52
    let dodgeDistance:Float = 2.75
    let bodyRadius:Float = 0.43
    var dodgeElapsed:Float = 0
    var dodgeBackward=false
    var enemySwinging=false, enemyHitDone=false
    var enemyHeading:Float = .pi
    var playerBlade:(SIMD3<Float>,SIMD3<Float>)?
    var enemyBlade:(SIMD3<Float>,SIMD3<Float>)?
    var combo = 0, attackBuffered = false
    var attackButton:CombatButton?, dodgeButton:CombatButton?, guardButton:CombatButton?
    let feedback = UIImpactFeedbackGenerator(style:.light)
    let gold = UIColor(red:0.87,green:0.66,blue:0.32,alpha:1)
    let steel = UIColor(red:0.45,green:0.56,blue:0.70,alpha:1)
    override var prefersStatusBarHidden:Bool { true }
    override var supportedInterfaceOrientations:UIInterfaceOrientationMask { .landscape }
    func v(_ x:Float,_ y:Float,_ z:Float)->SCNVector3 { SCNVector3(x,y,z) }
    func material(_ color:UIColor, metal:CGFloat = 0, glow:Bool = false)->SCNMaterial {
        let m=SCNMaterial(); m.lightingModel = .physicallyBased
        m.diffuse.contents=color; m.metalness.contents=metal; m.roughness.contents=0.36
        if glow { m.emission.contents=color }; return m
    }
    @discardableResult func part(_ g:SCNGeometry,_ p:SCNNode,_ pos:SCNVector3,_ color:UIColor,_ metal:CGFloat=0,_ glow:Bool=false)->SCNNode {
        g.materials=[material(color,metal:metal,glow:glow)]
        let n=SCNNode(geometry:g); n.position=pos; p.addChildNode(n); return n
    }
    func light(_ type:SCNLight.LightType,_ pos:SCNVector3,_ color:UIColor,_ intensity:CGFloat)->SCNNode {
        let n=SCNNode(); let l=SCNLight(); l.type=type;l.color=color;l.intensity=intensity;n.light=l;n.position=pos;scene.rootNode.addChildNode(n);return n
    }
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        game.frame=view.bounds;game.autoresizingMask=[.flexibleWidth,.flexibleHeight];view.addSubview(game)
        game.scene=scene;game.backgroundColor=UIColor(red:0.035,green:0.041,blue:0.075,alpha:1)
        game.antialiasingMode = .multisampling4X;game.preferredFramesPerSecond=60
        game.rendersContinuously=true
        scene.fogStartDistance=25;scene.fogEndDistance=67;scene.fogColor=game.backgroundColor ?? UIColor.black
        buildWorld()
        playerRig=FighterRig(owner:player,weapon:sword,color:UIColor(red:0.12,green:0.23,blue:0.36,alpha:1),sentinel:false)
        enemyRig=FighterRig(owner:enemy,weapon:foeSword,color:UIColor(red:0.37,green:0.10,blue:0.13,alpha:1),sentinel:true)
        scene.rootNode.addChildNode(player);scene.rootNode.addChildNode(enemy)
        player.position=v(0,0,3);enemy.position=v(0,0,-3);enemy.eulerAngles.y = .pi
        camera.camera=SCNCamera();camera.camera?.fieldOfView=65;camera.camera?.zFar=100
        scene.rootNode.addChildNode(camera);game.pointOfView=camera;camera.position=v(0,5,11)
        camera.look(at:v(0,1,1))
        makeHUD()
        configureRoundIntro()
        targetMarker.isHidden=true
        targetMarker.isUserInteractionEnabled=false
        view.addSubview(targetMarker)
        targetMarker.bounds=CGRect(x:0,y:0,width:32,height:32)
        configureCombatEffects()
        scene.rootNode.addChildNode(trainingDebug.root)
        arenaAudio.prepare()
        refreshSoundButton()
        display=CADisplayLink(target:self,selector:#selector(tick(_:)))
        display?.preferredFramesPerSecond=60
        display?.add(to:.main,forMode:.common)
        NotificationCenter.default.addObserver(self,selector:#selector(appWillSuspend),name:UIApplication.willResignActiveNotification,object:nil)
        NotificationCenter.default.addObserver(self,selector:#selector(appDidResume),name:UIApplication.didBecomeActiveNotification,object:nil)
        lowPowerGraphics=UserDefaults.standard.bool(forKey:"origin.graphics.economy")
        applyGraphicsMode()
        let saved=WayfarerAttire(rawValue:UserDefaults.standard.string(forKey:attireKey) ?? "") ?? .origin
        equipAttire(saved.isUnlocked(in:journey) ? saved:.origin)
    }
    func buildWorld() {
        // The Ashen Threshold: a ruined circular sanctuary, built entirely in code.
        let root=scene.rootNode
        let basalt=UIColor(red:0.12,green:0.14,blue:0.18,alpha:1)
        let stone=UIColor(red:0.29,green:0.31,blue:0.36,alpha:1)
        let darkStone=UIColor(red:0.17,green:0.19,blue:0.24,alpha:1)
        let bronze=UIColor(red:0.59,green:0.43,blue:0.23,alpha:1)
        let ember=UIColor(red:1,green:0.42,blue:0.12,alpha:1)
        _=light(.ambient,v(0,0,0),UIColor(red:0.62,green:0.68,blue:0.88,alpha:1),420)
        let moon=light(.directional,v(-8,15,4),UIColor(red:0.66,green:0.77,blue:1,alpha:1),1350)
        moon.eulerAngles=v(-0.88,-0.55,0);moon.light?.castsShadow=true;moon.light?.shadowRadius=4
        moon.light?.shadowMapSize=CGSize(width:1024,height:1024)
        _=light(.omni,v(0,5,-5),UIColor(red:1,green:0.58,blue:0.28,alpha:1),760)
        _=light(.omni,v(-5,4,6),UIColor(red:0.48,green:0.66,blue:1,alpha:1),470)
        _=part(SCNCylinder(radius:12.45,height:0.70),root,v(0,-0.35,0),basalt)
        _=part(SCNCylinder(radius:12.62,height:0.23),root,v(0,-0.78,0),darkStone)
        _=part(SCNCylinder(radius:12.26,height:0.20),root,v(0,-1.00,0),bronze,0.5)
        _=part(SCNCylinder(radius:11.90,height:1.55),root,v(0,-1.85,0),basalt)
        let shades:[UIColor]=[
            UIColor(red:0.25,green:0.28,blue:0.33,alpha:1),
            UIColor(red:0.29,green:0.31,blue:0.36,alpha:1),
            UIColor(red:0.22,green:0.25,blue:0.30,alpha:1),
            UIColor(red:0.32,green:0.33,blue:0.36,alpha:1)
        ]
        let meshes=(0..<4).map{_ in ArenaFloorMesh()}
        let bands:[(Float,Float,Int)]=[(1.10,3.55,16),(3.62,6.05,24),(6.12,8.48,32),(8.55,10.96,40),(11.03,12.12,48)]
        for (ring,band) in bands.enumerated() {
            let (inner,outer,count)=band
            for i in 0..<count {
                let step=2 * Float.pi/Float(count)
                let offset=ring%2==0 ? Float(0):step/2
                let a=Float(i)*step+offset
                let gap:Float=0.018/max(1,inner)
                let shade=(i*17+ring*7+(i/3)*11)%4
                meshes[shade].arc(inner:inner,outer:outer,from:a+gap,to:a+step-gap,y:0.006,segments:5)
            }
        }
        for i in meshes.indices {
            if let g=meshes[i].geometry(material:material(shades[i])) {
                root.addChildNode(SCNNode(geometry:g))
            }
        }
        _=part(SCNCylinder(radius:1.04,height:0.025),root,v(0,-0.006,0),darkStone)
        let inlays=ArenaFloorMesh()
        for radius:Float in [1.04,3.585,6.085,8.515,10.995,12.18] {
            inlays.arc(inner:radius-0.022,outer:radius+0.022,from:0,to:2 * .pi,y:0.018,segments:96)
        }
        // Eight compass points and the original seal of the sanctuary.
        for i in 0..<8 {
            let a=Float(i) * .pi / 4
            let d=SIMD2<Float>(cos(a),sin(a)),n=SIMD2<Float>(-sin(a),cos(a))
            inlays.line(d*1.10,d*2.15,width:0.037,y:0.020)
            inlays.line(d*2.15,d*1.64+n*0.19,width:0.037,y:0.020)
            inlays.line(d*2.15,d*1.64-n*0.19,width:0.037,y:0.020)
            let p=d*9.70
            inlays.line(p-d*0.40,p+n*0.20,width:0.038,y:0.020)
            inlays.line(p+n*0.20,p+d*0.40,width:0.038,y:0.020)
            inlays.line(p+d*0.40,p-n*0.20,width:0.038,y:0.020)
            inlays.line(p-n*0.20,p-d*0.40,width:0.038,y:0.020)
        }
        if let g=inlays.geometry(material:material(bronze,metal:0.65)) {root.addChildNode(SCNNode(geometry:g))}
        // A low boundary, with braziers outside the playable radius.
        let rim=SCNTorus(ringRadius:12.30,pipeRadius:0.12)
        _=part(rim,root,v(0,0.04,0),bronze,0.55)
        for i in 0..<8 {
            let a=Float(i)*2 * .pi/8
            let x=cos(a)*11.88,z=sin(a)*11.88
            let stand=SCNNode();stand.position=v(x,0,z);root.addChildNode(stand)
            _=part(SCNCylinder(radius:0.34,height:0.16),stand,v(0,0.08,0),darkStone)
            _=part(SCNCone(topRadius:0.16,bottomRadius:0.27,height:0.48),stand,v(0,0.39,0),stone)
            _=part(SCNCone(topRadius:0.34,bottomRadius:0.14,height:0.18),stand,v(0,0.67,0),bronze,0.70)
            let f=part(SCNSphere(radius:0.16),stand,v(0,0.83,0),ember,0,true)
            f.scale=v(0.82,1.42,0.82);brazierFlames.append(f)
            _=part(SCNSphere(radius:0.075),stand,v(0,0.83,0),UIColor(red:1,green:0.83,blue:0.35,alpha:1),0,true)
        }
        // Architectural ruins are placed beyond the maximum orbit of the camera.
        let columns=12, radius:Float=21.6
        let columnMaterial=material(stone)
        let trimMaterial=material(darkStone,metal:0.08)
        func masonry(_ geometry:SCNGeometry,_ parent:SCNNode,_ p:SCNVector3,_ m:SCNMaterial)->SCNNode {
            geometry.materials=[m];let n=SCNNode(geometry:geometry);n.position=p;parent.addChildNode(n);return n
        }
        for i in 0..<columns {
            let a=Float(i)*2 * .pi/Float(columns)
            let col=SCNNode();col.position=v(cos(a)*radius,-0.7,sin(a)*radius);root.addChildNode(col)
            let broken=i==2 || i==8
            let h:Float=broken ? 2.45:5.25
            _=masonry(SCNBox(width:1.42,height:0.38,length:1.42,chamferRadius:0.10),col,v(0,0.19,0),trimMaterial)
            _=masonry(SCNCylinder(radius:0.68,height:0.28),col,v(0,0.50,0),columnMaterial)
            _=masonry(SCNCone(topRadius:0.40,bottomRadius:0.55,height:CGFloat(h)),col,v(0,0.64+h/2,0),columnMaterial)
            for y:Float in [0.83,h+0.48] {
                _=masonry(SCNCylinder(radius:0.61,height:0.20),col,v(0,y,0),trimMaterial)
            }
            if !broken {
                _=masonry(SCNBox(width:1.24,height:0.34,length:1.24,chamferRadius:0.07),col,v(0,h+0.70,0),columnMaterial)
            }
            let platform=SCNCylinder(radius:1.43,height:0.8)
            _=masonry(platform,col,v(0,-0.40,0),trimMaterial)
        }
        for i in 0..<columns {
            let j=(i+1)%columns
            if [2,8].contains(i) || [2,8].contains(j) {continue}
            let a=Float(i)*2 * .pi/Float(columns),b=Float(j)*2 * .pi/Float(columns)
            let p=SIMD2<Float>(cos(a)*radius,sin(a)*radius)
            let q=SIMD2<Float>(cos(b)*radius,sin(b)*radius)
            let chord=q-p,mid=(p+q)*0.5
            let outer=CGFloat(simd_length(chord)/2+0.18),inner=outer-0.62
            let shape=UIBezierPath()
            for k in 0...24 {
                let t=CGFloat(k) * .pi / 24
                let pt=CGPoint(x:outer*cos(t),y:outer*sin(t))
                if k==0 {shape.move(to:pt)} else {shape.addLine(to:pt)}
            }
            for k in (0...24).reversed() {
                let t=CGFloat(k) * .pi / 24
                shape.addLine(to:CGPoint(x:inner*cos(t),y:inner*sin(t)))
            }
            shape.close()
            let arch=SCNShape(path:shape,extrusionDepth:0.85);arch.chamferRadius=0.05
            let n=masonry(arch,root,v(mid.x,5.25,mid.y),columnMaterial)
            n.eulerAngles.y=atan2(-chord.y,chord.x)
        }
        // Suspended rock fragments and a distant moon reinforce the arena's silhouette.
        for i in 0..<9 {
            let a=Float(i)*2.399963,rr:Float=28+Float(i%3)*3
            let y:Float=2+Float((i*7)%9)
            let n=part(SCNCone(topRadius:CGFloat(1.0+Float(i%4)*0.40),bottomRadius:0.08,height:CGFloat(3+Float(i%4))),root,v(cos(a)*rr,y,sin(a)*rr),darkStone)
            n.eulerAngles=v(Float(i%3)*0.10,Float(i)*0.30,-0.16)
        }
        let skyStars=SCNNode()
        let starGeometry=SCNSphere(radius:0.047);starGeometry.segmentCount=5
        starGeometry.materials=[material(UIColor(red:0.74,green:0.83,blue:1,alpha:1),glow:true)]
        for i in 0..<72 {
            let a=Float(i)*2.399963,r:Float=43
            let n=SCNNode(geometry:starGeometry)
            n.position=v(cos(a)*r,Float(5+(i*17)%30),sin(a)*r)
            let scale:Float=0.5+Float(i%3)*0.38;n.scale=v(scale,scale,scale);skyStars.addChildNode(n)
        }
        root.addChildNode(skyStars.flattenedClone())
        _=part(SCNSphere(radius:3.9),root,v(-23,19,-37),UIColor(red:0.76,green:0.84,blue:1,alpha:1),0,true)
        let mote=SCNSphere(radius:0.026);mote.segmentCount=6
        let glow=SCNMaterial();glow.lightingModel = .constant;glow.diffuse.contents=ember
        glow.blendMode = .add;glow.writesToDepthBuffer=false;mote.materials=[glow]
        for _ in 0..<24 {
            let n=SCNNode(geometry:mote);n.renderingOrder=3;root.addChildNode(n);ambientEmbers.append(n)
        }
        updateAtmosphere(0)
    }
    func updateAtmosphere(_ dt:Float) {
        ambientClock=(ambientClock+max(0,dt)).truncatingRemainder(dividingBy:1200)
        for (i,n) in ambientEmbers.enumerated() {
            let seed=Float(i)*2.399963
            let t=ambientClock*(0.075+Float(i%4)*0.021)+seed
            let radius:Float=10.4+Float(i%5)*0.51
            let height=0.4+((ambientClock*0.34+Float(i)*0.43).truncatingRemainder(dividingBy:3.8))
            n.position=v(cos(t)*radius+sin(t*2)*0.24,height,sin(t)*radius)
            n.opacity=CGFloat((0.42+0.28*sin(t*3+seed))*sin(min(1,height/4.2) * .pi))
        }
        for (i,n) in brazierFlames.enumerated() {
            let t=ambientClock*7+Float(i)*1.61
            n.scale=v(0.78+0.06*sin(t),1.35+0.20*sin(t*1.7),0.78+0.05*cos(t))
            n.position.y=0.83+0.025*sin(t*1.3)
            n.opacity=CGFloat(0.83+0.14*sin(t))
        }
    }
    func configureRoundIntro() {
        introPanel.translatesAutoresizingMaskIntoConstraints=false
        introPanel.isUserInteractionEnabled=false
        introPanel.backgroundColor=UIColor(red:0.035,green:0.05,blue:0.09,alpha:0.88)
        introPanel.layer.cornerRadius=14;introPanel.layer.borderWidth=1
        introPanel.layer.borderColor=gold.withAlphaComponent(0.65).cgColor
        introNumber.translatesAutoresizingMaskIntoConstraints=false
        introNumber.textAlignment = .center
        introNumber.font = .monospacedDigitSystemFont(ofSize:44,weight:.heavy)
        introNumber.textColor=gold
        introCaption.translatesAutoresizingMaskIntoConstraints=false
        introCaption.textAlignment = .center
        introCaption.font = .systemFont(ofSize:11,weight:.semibold)
        introCaption.textColor = .white
        introPanel.addSubview(introNumber);introPanel.addSubview(introCaption)
        view.addSubview(introPanel)
        NSLayoutConstraint.activate([
            introPanel.centerXAnchor.constraint(equalTo:view.safeAreaLayoutGuide.centerXAnchor),
            introPanel.centerYAnchor.constraint(equalTo:view.safeAreaLayoutGuide.centerYAnchor,constant:-8),
            introPanel.widthAnchor.constraint(equalToConstant:206),
            introPanel.heightAnchor.constraint(equalToConstant:92),
            introNumber.topAnchor.constraint(equalTo:introPanel.topAnchor,constant:6),
            introNumber.centerXAnchor.constraint(equalTo:introPanel.centerXAnchor),
            introCaption.bottomAnchor.constraint(equalTo:introPanel.bottomAnchor,constant:-11),
            introCaption.leadingAnchor.constraint(equalTo:introPanel.leadingAnchor,constant:6),
            introCaption.trailingAnchor.constraint(equalTo:introPanel.trailingAnchor,constant:-6)
        ])
        refreshRoundIntro()
    }
    func refreshRoundIntro() {
        introPanel.isHidden=roundIntro<=0 || menuOpen || ended
        if !introPanel.isHidden {
            introNumber.text=String(max(1,Int(ceil(roundIntro))))
            introCaption.text="PREPARATI  ·  "+challenge.title.uppercased()
        }
    }
    func makeHUD() {
        for panel in [playerVitals,enemyVitals] {
            panel.translatesAutoresizingMaskIntoConstraints=false
            panel.isUserInteractionEnabled=false;view.addSubview(panel)
        }
        playerVitals.accessibilityLabel="Vita e stamina del giocatore"
        enemyVitals.accessibilityLabel="Vita della Sentinella"
        hint.text="SOGLIA DELLE CENERI";hint.textColor=gold;hint.font = .systemFont(ofSize:17,weight:.bold);hint.textAlignment = .center
        hint.translatesAutoresizingMaskIntoConstraints=false;view.addSubview(hint)
        combatNotice.translatesAutoresizingMaskIntoConstraints=false
        combatNotice.textAlignment = .center
        combatNotice.font = .systemFont(ofSize:16,weight:.heavy)
        combatNotice.textColor=gold;combatNotice.alpha=0
        combatNotice.isUserInteractionEnabled=false
        view.addSubview(combatNotice)
        enemyStatus.translatesAutoresizingMaskIntoConstraints=false
        enemyStatus.font = .systemFont(ofSize:12,weight:.semibold)
        enemyStatus.textColor=UIColor(white:0.88,alpha:1)
        enemyStatus.textAlignment = .center
        enemyStatus.text="SENTINELLA  •  OSSERVA"
        enemyStatus.isUserInteractionEnabled=false
        view.addSubview(enemyStatus)
        poiseBar.translatesAutoresizingMaskIntoConstraints=false
        poiseBar.progress=1;poiseBar.progressTintColor=gold
        poiseBar.trackTintColor=UIColor.black.withAlphaComponent(0.65)
        poiseBar.isUserInteractionEnabled=false
        poiseBar.accessibilityLabel="Equilibrio della Sentinella"
        view.addSubview(poiseBar)
        NSLayoutConstraint.activate([
            poiseBar.centerXAnchor.constraint(equalTo:enemyVitals.centerXAnchor),
            poiseBar.topAnchor.constraint(equalTo:enemyVitals.bottomAnchor,constant:3),
            poiseBar.widthAnchor.constraint(equalTo:enemyVitals.widthAnchor, multiplier:0.86),
            poiseBar.heightAnchor.constraint(equalToConstant:4)
        ])
        NSLayoutConstraint.activate([
            combatNotice.centerXAnchor.constraint(equalTo:view.safeAreaLayoutGuide.centerXAnchor),
            combatNotice.topAnchor.constraint(equalTo:enemyStatus.bottomAnchor,constant:4),
            combatNotice.widthAnchor.constraint(lessThanOrEqualTo:view.safeAreaLayoutGuide.widthAnchor, multiplier:0.55)
        ])
        NSLayoutConstraint.activate([
            enemyStatus.centerXAnchor.constraint(equalTo:hint.centerXAnchor),
            enemyStatus.topAnchor.constraint(equalTo:poiseBar.bottomAnchor,constant:3),
            enemyStatus.widthAnchor.constraint(lessThanOrEqualTo:view.safeAreaLayoutGuide.widthAnchor,multiplier:0.5)
        ])
        counterHint.translatesAutoresizingMaskIntoConstraints=false
        counterHint.font = .systemFont(ofSize:12,weight:.heavy)
        counterHint.textColor=counterTint;counterHint.textAlignment = .center
        counterHint.isUserInteractionEnabled=false;counterHint.isHidden=true
        view.addSubview(counterHint)
        NSLayoutConstraint.activate([
            counterHint.centerXAnchor.constraint(equalTo:view.safeAreaLayoutGuide.centerXAnchor),
            counterHint.bottomAnchor.constraint(equalTo:view.safeAreaLayoutGuide.bottomAnchor,constant:-42)
        ])
        let stick=Joystick();stick.translatesAutoresizingMaskIntoConstraints=false;view.addSubview(stick)
        stick.changed={[weak self] p in self?.joystick=p}
        let attack=CombatButton(kind:0), dodge=CombatButton(kind:1), block=CombatButton(kind:2)
        let reset=button("",#selector(openArenaMenu))
        reset.setImage(UIImage(systemName:"line.3.horizontal",withConfiguration:UIImage.SymbolConfiguration(pointSize:20,weight:.semibold)),for:.normal)
        reset.tintColor=gold;reset.accessibilityLabel="Menu arena"
        trainingReadout.translatesAutoresizingMaskIntoConstraints=false
        trainingReadout.font = .monospacedDigitSystemFont(ofSize:11,weight:.medium)
        trainingReadout.textColor=UIColor(red:0.72,green:0.88,blue:1,alpha:1)
        trainingReadout.textAlignment = .center
        trainingReadout.numberOfLines=2
        trainingReadout.isUserInteractionEnabled=false;trainingReadout.isHidden=true
        view.addSubview(trainingReadout)
        NSLayoutConstraint.activate([
            trainingReadout.centerXAnchor.constraint(equalTo:view.safeAreaLayoutGuide.centerXAnchor),
            trainingReadout.bottomAnchor.constraint(equalTo:view.safeAreaLayoutGuide.bottomAnchor,constant:-10),
            trainingReadout.widthAnchor.constraint(lessThanOrEqualTo:view.safeAreaLayoutGuide.widthAnchor,multiplier:0.38)
        ])
        let lock=button("",#selector(toggleTarget))
        lock.setImage(UIImage(systemName:"scope",withConfiguration:UIImage.SymbolConfiguration(pointSize:23,weight:.medium)),for:.normal)
        lock.tintColor=UIColor(white:0.88,alpha:1)
        lock.accessibilityLabel="Aggancia bersaglio"
        lockButton=lock
        let sound=button("",#selector(toggleSound))
        soundButton=sound
        refreshSoundButton()
        attackButton=attack;dodgeButton=dodge;guardButton=block
        for control in [attack,dodge,block] {
            control.translatesAutoresizingMaskIntoConstraints=false
            view.addSubview(control)
        }
        attack.addTarget(self,action:#selector(attackPressed),for:.touchDown)
        dodge.addTarget(self,action:#selector(dodgePressed),for:.touchDown)
        feedback.prepare()
        block.addTarget(self,action:#selector(guardOn),for:.touchDown)
        block.addTarget(self,action:#selector(guardOff),for:[.touchUpInside,.touchUpOutside,.touchCancel])
        let safe=view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            playerVitals.leadingAnchor.constraint(equalTo:safe.leadingAnchor,constant:12),playerVitals.topAnchor.constraint(equalTo:safe.topAnchor,constant:8),playerVitals.widthAnchor.constraint(equalToConstant:172),playerVitals.heightAnchor.constraint(equalToConstant:64),
            enemyVitals.centerXAnchor.constraint(equalTo:safe.centerXAnchor),enemyVitals.topAnchor.constraint(equalTo:hint.bottomAnchor,constant:3),enemyVitals.widthAnchor.constraint(equalToConstant:164),enemyVitals.heightAnchor.constraint(equalToConstant:35),
            sound.trailingAnchor.constraint(equalTo:lock.leadingAnchor,constant:-8),sound.centerYAnchor.constraint(equalTo:reset.centerYAnchor),sound.widthAnchor.constraint(equalToConstant:44),sound.heightAnchor.constraint(equalToConstant:44),
            lock.trailingAnchor.constraint(equalTo:reset.leadingAnchor,constant:-8),lock.centerYAnchor.constraint(equalTo:reset.centerYAnchor),lock.widthAnchor.constraint(equalToConstant:44),lock.heightAnchor.constraint(equalToConstant:44),
            hint.centerXAnchor.constraint(equalTo:safe.centerXAnchor),hint.topAnchor.constraint(equalTo:safe.topAnchor,constant:12),
            stick.leadingAnchor.constraint(equalTo:safe.leadingAnchor,constant:20),stick.bottomAnchor.constraint(equalTo:safe.bottomAnchor,constant:-14),stick.widthAnchor.constraint(equalToConstant:130),stick.heightAnchor.constraint(equalToConstant:130),
            attack.trailingAnchor.constraint(equalTo:safe.trailingAnchor,constant:-18),attack.bottomAnchor.constraint(equalTo:safe.bottomAnchor,constant:-27),attack.widthAnchor.constraint(equalToConstant:88),attack.heightAnchor.constraint(equalToConstant:88),
            dodge.trailingAnchor.constraint(equalTo:attack.leadingAnchor,constant:-12),dodge.centerYAnchor.constraint(equalTo:attack.centerYAnchor,constant:-10),dodge.widthAnchor.constraint(equalToConstant:66),dodge.heightAnchor.constraint(equalToConstant:66),
            block.centerXAnchor.constraint(equalTo:attack.centerXAnchor,constant:-42),block.bottomAnchor.constraint(equalTo:attack.topAnchor,constant:-11),block.widthAnchor.constraint(equalToConstant:66),block.heightAnchor.constraint(equalToConstant:66),
            reset.trailingAnchor.constraint(equalTo:safe.trailingAnchor,constant:-12),reset.topAnchor.constraint(equalTo:safe.topAnchor,constant:8),reset.widthAnchor.constraint(equalToConstant:48),reset.heightAnchor.constraint(equalToConstant:44)
        ])
        let pan=UIPanGestureRecognizer(target:self,action:#selector(look(_:)));pan.maximumNumberOfTouches=1;game.addGestureRecognizer(pan)
    }
    func button(_ title:String,_ action:Selector?)->UIButton {
        let b=UIButton(type:.system);b.setTitle(title,for:.normal);b.setTitleColor(.white,for:.normal)
        b.titleLabel?.font = .systemFont(ofSize:13,weight:.bold);b.backgroundColor=UIColor(red:0.12,green:0.15,blue:0.27,alpha:0.85)
        b.layer.cornerRadius=22;b.layer.borderWidth=1;b.layer.borderColor=gold.cgColor;b.translatesAutoresizingMaskIntoConstraints=false
        if let action=action { b.addTarget(self,action:action,for:.touchUpInside) };view.addSubview(b);return b
    }
    @objc func appWillSuspend() {
        appSuspended=true;previous=0;frameAccumulator=0
        joystick = .zero;guardHeld=false;guardRequested=false;pendingDodge=0;attackBuffered=false
        arenaAudio.stopEffects();game.isPlaying=false;display?.isPaused=true
    }
    @objc func appDidResume() {
        previous=0;frameAccumulator=0;frameSampleTime=0;frameSampleCount=0
        appSuspended=false;game.isPlaying=true;display?.isPaused=false
    }
    func applyGraphicsMode() {
        game.antialiasingMode=lowPowerGraphics ? .multisampling2X:.multisampling4X
        game.preferredFramesPerSecond=lowPowerGraphics ? 30:60
        display?.preferredFramesPerSecond=lowPowerGraphics ? 30:60
        for (i,node) in ambientEmbers.enumerated(){node.isHidden=lowPowerGraphics && i%2==1}
        frameSampleTime=0;frameSampleCount=0
        UserDefaults.standard.set(lowPowerGraphics,forKey:"origin.graphics.economy")
    }
    @objc func openArenaMenu() {
        guard !menuOpen && resultOverlay==nil else{return}
        menuOpen=true;joystick = .zero;guardHeld=false;guardRequested=false;pendingDodge=0;guardAge=99;attackBuffered=false;frameAccumulator=0
        arenaAudio.stopEffects()
        let menu=UIAlertController(title:"Soglia delle Ceneri",message:"Scegli una modalità. Le prove non contribuiscono al record del duello.",preferredStyle:.alert)
        func add(_ title:String,keepPaused:Bool=false,_ action:@escaping ()->Void) {
            menu.addAction(UIAlertAction(title:title,style:.default){[weak self] _ in
                self?.menuOpen=keepPaused;action()
            })
        }
        add("Duello · "+challenge.title) {[weak self] in self?.selectMode(.duel)}
        add("Prove della Soglia",keepPaused:true) {[weak self] in
            DispatchQueue.main.asyncAfter(deadline:.now()+0.35){[weak self] in self?.openChallenges()}
        }
        add("Diario del Viandante",keepPaused:true) {[weak self] in
            DispatchQueue.main.asyncAfter(deadline:.now()+0.35){[weak self] in self?.openJournal()}
        }
        add("Guardaroba",keepPaused:true) {[weak self] in
            DispatchQueue.main.asyncAfter(deadline:.now()+0.35){[weak self] in self?.openAttire()}
        }
        add("Addestramento · bersaglio") {[weak self] in self?.selectMode(.dummy)}
        add("Addestramento · difesa") {[weak self] in self?.selectMode(.defense)}
        if arenaMode != .duel {
            add(showHitboxes ? "Nascondi hitbox":"Mostra hitbox") {[weak self] in
                guard let self=self else{return}
                self.showHitboxes.toggle();self.trainingDebug.root.isHidden = !self.showHitboxes
            }
        }
        add(lowPowerGraphics ? "Grafica · qualità 60 FPS":"Grafica · risparmio 30 FPS") {[weak self] in
            guard let self=self else{return}
            self.lowPowerGraphics.toggle();self.applyGraphicsMode()
        }
        add(showDiagnostics ? "Nascondi prestazioni":"Mostra prestazioni") {[weak self] in
            guard let self=self else{return}
            self.showDiagnostics.toggle()
        }
        add("Ricomincia") {[weak self] in self?.resetPressed()}
        menu.addAction(UIAlertAction(title:"Riprendi",style:.cancel){[weak self] _ in self?.menuOpen=false})
        present(menu,animated:true)
    }
    func challengeUnlocked(_ value:ArenaChallenge)->Bool {
        switch value {
        case .standard:return true
        case .veteran:return journey.wins>=3
        case .eclipse:return journey.seals.contains("master") && UserDefaults.standard.integer(forKey:ArenaChallenge.veteran.recordKey)>0
        }
    }
    func openChallenges() {
        guard resultOverlay==nil && presentedViewController==nil else{menuOpen=false;return}
        menuOpen=true;joystick = .zero;guardHeld=false;guardRequested=false;pendingDodge=0;frameAccumulator=0
        let message=ArenaChallenge.allCases.map { tier -> String in
            let best=max(0,UserDefaults.standard.integer(forKey:tier.recordKey))
            let status=challengeUnlocked(tier) ? "Record: "+String(best):tier.requirement
            return tier.title+" — "+tier.description+"\n"+status
        }.joined(separator:"\n\n")
        let alert=UIAlertController(title:"Prove della Soglia",message:message,preferredStyle:.alert)
        for tier in ArenaChallenge.allCases {
            let action=UIAlertAction(title:tier.title,style:.default){[weak self] _ in
                guard let self=self else{return}
                self.menuOpen=false
                guard self.challengeUnlocked(tier) else{return}
                self.challenge=tier
                self.selectMode(.duel)
            }
            action.isEnabled=challengeUnlocked(tier)
            alert.addAction(action)
        }
        alert.addAction(UIAlertAction(title:"Chiudi",style:.cancel){[weak self] _ in self?.menuOpen=false})
        present(alert,animated:true)
    }
    func equipAttire(_ value:WayfarerAttire) {
        guard value.isUnlocked(in:journey) else{return}
        attire=value
        UserDefaults.standard.set(value.rawValue,forKey:attireKey)
        playerRig.applyAttire(value)
        playerTrail.material.diffuse.contents=value.accent
        playerTrail.reset()
    }
    func openAttire() {
        guard resultOverlay==nil && presentedViewController==nil else{menuOpen=false;return}
        menuOpen=true;joystick = .zero;guardHeld=false;guardRequested=false;pendingDodge=0;frameAccumulator=0
        let details=WayfarerAttire.allCases.map { item -> String in
            let status=item == attire ? "Indossato":(item.isUnlocked(in:journey) ? "Disponibile":item.requirement)
            return item.title+" — "+status
        }.joined(separator:"\n")
        let alert=UIAlertController(title:"Guardaroba del Viandante",message:details+"\n\nSolo estetica: nessun bonus a danni, salute o stamina.",preferredStyle:.alert)
        for item in WayfarerAttire.allCases {
            let action=UIAlertAction(title:item.title,style:.default){[weak self] _ in
                guard let self=self else{return}
                self.equipAttire(item);self.menuOpen=false
            }
            action.isEnabled=item.isUnlocked(in:journey)
            alert.addAction(action)
        }
        alert.addAction(UIAlertAction(title:"Chiudi",style:.cancel){[weak self] _ in self?.menuOpen=false})
        present(alert,animated:true)
    }
    func openJournal() {
        guard resultOverlay==nil && presentedViewController==nil else{menuOpen=false;return}
        menuOpen=true;joystick = .zero;guardHeld=false;guardRequested=false;pendingDodge=0;frameAccumulator=0
        let j=journey
        let lines=[
            j.title+"  •  Livello "+String(j.level),
            "Esperienza: "+String(j.xpInLevel)+"/"+String(j.nextLevelXP),
            "Duelli: "+String(j.duels)+"  |  Vittorie: "+String(j.wins),
            "Parate perfette: "+String(j.parries)+"  |  Riposte: "+String(j.ripostes),
            "Sigilli: "+String(j.seals.count)+"/"+String(WayfarerJournal.allSeals.count),
            j.seals.isEmpty ? "Nessun sigillo conquistato":j.seals.map{WayfarerJournal.sealName($0)}.joined(separator:" · ")
        ]
        let alert=UIAlertController(title:"Diario del Viandante",message:lines.joined(separator:"\n\n"),preferredStyle:.alert)
        alert.addAction(UIAlertAction(title:"Chiudi",style:.cancel){[weak self] _ in self?.menuOpen=false})
        present(alert,animated:true)
    }
    func selectMode(_ mode:ArenaMode) {
        arenaMode=mode;showHitboxes=false
        resetPressed()
        notice(mode == .duel ? "DUELLO · "+challenge.title.uppercased():(mode == .dummy ? "PROVA DELLA LAMA":"PROVA DELLA DIFESA"),color:gold)
    }
    @objc func toggleSound() {
        arenaAudio.muted.toggle()
        refreshSoundButton()
        if !arenaAudio.muted {arenaAudio.play(.parry,volume:0.22)}
    }
    func refreshSoundButton() {
        let name=arenaAudio.muted ? "speaker.slash.fill":"speaker.wave.2.fill"
        soundButton?.setImage(UIImage(systemName:name,withConfiguration:UIImage.SymbolConfiguration(pointSize:18,weight:.medium)),for:.normal)
        soundButton?.tintColor=arenaAudio.muted ? UIColor(white:0.55,alpha:1):gold
        soundButton?.accessibilityLabel=arenaAudio.muted ? "Attiva audio":"Disattiva audio"
    }
    func playEnemySound(_ sound:ArenaAudio.Cue,volume:Float=1) {
        let d=distance()
        let x=enemy.position.x-player.position.x,z=enemy.position.z-player.position.z
        let pan=max(-0.75,min(0.75,(x*cos(cameraYaw)-z*sin(cameraYaw))/6))
        arenaAudio.play(sound,volume:volume/(1+0.12*d),pan:pan)
    }
    @objc func toggleTarget() {
        guard !ended else{return}
        targetLocked.toggle();refreshLockButton();feedback.impactOccurred()
    }
    func refreshLockButton() {
        lockButton?.tintColor=targetLocked ? gold:UIColor(white:0.88,alpha:1)
        lockButton?.backgroundColor=targetLocked ? UIColor(red:0.36,green:0.25,blue:0.10,alpha:0.88):UIColor(red:0.12,green:0.15,blue:0.27,alpha:0.85)
        lockButton?.accessibilityLabel=targetLocked ? "Sgancia bersaglio":"Aggancia bersaglio"
        lockButton?.accessibilityTraits=targetLocked ? [.button,.selected]:[.button]
        targetMarker.isHidden = !targetLocked || ended
    }
    @objc func look(_ g:UIPanGestureRecognizer) {
        let p=g.translation(in:game)
        if !targetLocked {cameraYaw -= Float(p.x)*0.007}
        cameraPitch=max(-0.85,min(1.25,cameraPitch+Float(p.y)*0.013))
        g.setTranslation(.zero,in:game)
    }
    @objc func attackPressed(){
        guard combatReady && dodgeTime<=0 && playerStun<=0 && (!guardHeld || counterWindow>0) else{return}
        if attackTime>0 { if attackTime<attackDuration*0.52 {attackBuffered=true};return }
        if comboGrace<=0 {combo=0}
        guard stamina>=attackCost else{return}
        let ex=enemy.position.x-player.position.x, ez=enemy.position.z-player.position.z
        let targetHeading=atan2(-ex,-ez)
        let difference=atan2(sin(targetHeading-heading),cos(targetHeading-heading))
        if targetLocked || (hypot(ex,ez)<2.7 && abs(difference)<0.62) {heading=targetHeading}
        let riposte=counterWindow>0
        let cost:Float=riposte ? 10:(combo==2 ? 19:15)
        guard stamina>=cost else{return}
        counterStrike=riposte;counterWindow=0
        if riposte {
            guardHeld=false;guardAge=99;combo=0;heading=targetHeading
            notice("RIPOSTA",color:counterTint)
        }
        playerMove=(riposte || combo==2) ? .thrust:.slash
        attackHeading=heading;attackTime=attackDuration
        stamina-=cost;staminaDelay=0.62;hitDone=false;playerBlade=nil;comboGrace=0;duelStats.swings+=1
        feedback.impactOccurred()
    }
    @objc func dodgePressed(){
        guard combatReady && stamina>=22 else{return}
        if playerStun>0 || dodgeTime>0 {
            pendingDodge=0.16;return
        }
        pendingDodge=0
        attackTime=0;attackBuffered=false;guardHeld=false;playerBlade=nil;combo=0;comboGrace=0;counterStrike=false;playerMove = .slash
        let jx=Float(joystick.x),jy=Float(joystick.y),m=hypot(jx,jy)
        dodgeBackward=m<=0.10
        if m>0.10 {
            dodgeX=(jx*cos(cameraYaw)+jy*sin(cameraYaw))/m
            dodgeZ=(-jx*sin(cameraYaw)+jy*cos(cameraYaw))/m
            heading=atan2(-dodgeX,-dodgeZ)
        } else {dodgeX=sin(heading);dodgeZ=cos(heading)}
        vx=0;vz=0;dodgeElapsed=0;dodgeTime=dodgeDuration
        invulnerable=0;stamina-=22;staminaDelay=0.72;duelStats.dodges+=1;feedback.impactOccurred();arenaAudio.play(.dash,volume:0.65)
    }
    @objc func guardOn(){
        guard combatReady else{return}
        guardRequested=true
        activateGuardIfReady()
    }
    func activateGuardIfReady() {
        if guardRequested && combatReady && playerStun<=0 && !guardHeld && stamina>=8 && dodgeTime<=0 && attackTime<=0 {
            guardHeld=true;guardAge=0;feedback.impactOccurred()
        }
    }
    @objc func guardOff(){guardRequested=false;guardHeld=false;guardAge=99}
    @objc func resetPressed(){
        resultOverlay?.removeFromSuperview();resultOverlay=nil
        duelStats=DuelStats();joystick = .zero;phase=0;footDistance=0;enemyFootDistance=0
        roundIntro=arenaMode == .duel ? 3:0;lastIntroNumber=0
        counterWindow=0;counterStrike=false;playerStun=0;counterHint.isHidden=true
        pendingDodge=0;guardRequested=false;frameAccumulator=0;previous=0
        arenaAudio.stopEffects()
        trainingDebug.root.isHidden=true
        trainingReadout.isHidden = arenaMode == .duel
        hp=100;foeHP=100;stamina=100;ended=false;attackTime=0;dodgeTime=0;enemyAttack=1.5;invulnerable=0;player.position=v(0,0,3);enemy.position=v(0,0,-3);player.opacity=1;enemy.opacity=1;player.eulerAngles=v(0,0,0);enemy.eulerAngles=v(0,.pi,0);heading=0;vx=0;vz=0;stride=0;guardHeld=false;attackBuffered=false;combo=0;comboGrace=0;playerMove = .slash;dodgeElapsed=0;playerRig.resetBlend();enemyRig.resetBlend();enemyPhase=0;enemyGait=0;playerReaction=0;enemyReaction=0;enemySwinging=false;enemyHitDone=false;enemyHeading = .pi;playerBlade=nil;enemyBlade=nil;player.removeAllActions();enemy.removeAllActions();hint.text=arenaMode == .duel ? (challenge == .standard ? "SOGLIA DELLE CENERI":challenge.title.uppercased()):"ADDESTRAMENTO";enemyStagger=0;enemyMove = .slash;enemyTurn=0;enemyPoise=100;poiseDelay=0;enemyPressure=0;enemyPhaseTwo=false;enemyRecover=0;enemyRecoverTotal=0;enemyOrbitSide=1;targetLocked=false;cameraYaw=0;cameraPitch=0;playerGaitDirection=SIMD2<Float>(0,1);enemyGaitDirection=SIMD2<Float>(0,1);refreshLockButton();enemyStatus.text="SENTINELLA  •  OSSERVA";guardAge=99;staminaDelay=0;impactPause=0;cameraKick=0;combatNoticeTime=0;combatNotice.alpha=0;enemyWarning.isHidden=true;playerTrail.reset();enemyTrail.reset();for spark in sparks {spark.node.removeFromParentNode()};sparks.removeAll()}
    func distance()->Float { hypot(player.position.x-enemy.position.x,player.position.z-enemy.position.z) }
    func clamp(_ n:SCNNode){let r=hypot(n.position.x,n.position.z);if r>10.9{n.position.x *= 10.9/r;n.position.z *= 10.9/r}}
    func moveBody(_ node:SCNNode, dx:Float, dz:Float, other:SCNNode) {
        let steps=max(1,Int(ceil(hypot(dx,dz)/0.12)))
        for _ in 0..<steps {
            let ox=node.position.x,oz=node.position.z
            node.position.x += dx/Float(steps);node.position.z += dz/Float(steps);clamp(node)
            let x=node.position.x-other.position.x,z=node.position.z-other.position.z
            let d=hypot(x,z), limit=bodyRadius*2
            if d<limit {
                if d>0.0001 {node.position.x=other.position.x+x/d*limit;node.position.z=other.position.z+z/d*limit;clamp(node)}
                if hypot(node.position.x-other.position.x,node.position.z-other.position.z)<limit-0.001 {
                    node.position.x=ox;node.position.z=oz
                }
            }
        }
    }
    func bladePose(_ weapon:SCNNode)->(SIMD3<Float>,SIMD3<Float>) {
        let a=weapon.convertPosition(v(0,0.25,0),to:nil)
        let b=weapon.convertPosition(v(0,1.40,0),to:nil)
        return (SIMD3<Float>(a.x,a.y,a.z),SIMD3<Float>(b.x,b.y,b.z))
    }
    // Sweep the blade AND the moving articulated hurt volumes over the same frame.
    // The returned point lies on the blade at the detected moment of contact.
    func contactSlice(old:Float,new:Float,start:Float,end:Float)->ClosedRange<Float>? {
        if new<start || old>end || new<=old {return nil}
        let a=max(0,min(1,(start-old)/(new-old)))
        let b=max(0,min(1,(end-old)/(new-old)))
        return a<=b ? a...b:nil
    }
    func bladeContact(_ current:(SIMD3<Float>,SIMD3<Float>), previous:(SIMD3<Float>,SIMD3<Float>)?, target:FighterRig, oldSpheres:[(SIMD3<Float>,Float)], window:ClosedRange<Float>)->SIMD3<Float>? {
        let old=previous ?? current
        let spheres=target.hurtSpheres()
        let paired=oldSpheres.count==spheres.count
        var targetTravel:Float=0
        if paired {
            for i in spheres.indices {targetTravel=max(targetTravel,simd_distance(oldSpheres[i].0,spheres[i].0))}
        }
        let travel=max(simd_distance(old.0,current.0),simd_distance(old.1,current.1))+targetTravel
        let steps=min(48,max(1,Int(ceil(travel/0.035))))
        for i in 0...steps {
            let t=window.lowerBound+(window.upperBound-window.lowerBound)*Float(i)/Float(steps)
            let a=old.0+(current.0-old.0)*t,b=old.1+(current.1-old.1)*t,d=b-a
            let length=max(0.000001,simd_length_squared(d))
            for j in spheres.indices {
                let (end,r)=spheres[j]
                let start=paired ? oldSpheres[j].0:end
                let c=start+(end-start)*t
                let u=max(0,min(1,simd_dot(c-a,d)/length))
                let point=a+d*u
                let radius=r+0.035
                if simd_length_squared(c-point)<=radius*radius{return point}
            }
        }
        return nil
    }
    func configureCombatEffects() {
        scene.rootNode.addChildNode(playerTrail.node)
        scene.rootNode.addChildNode(enemyTrail.node)
        let ring=SCNTorus(ringRadius:0.77,pipeRadius:0.021)
        let m=SCNMaterial()
        m.lightingModel = .constant;m.diffuse.contents=UIColor(red:1,green:0.38,blue:0.10,alpha:0.85)
        m.blendMode = .add;m.writesToDepthBuffer=false
        ring.materials=[m];enemyWarning.geometry=ring;enemyWarning.isHidden=true
        enemyWarning.renderingOrder=5;scene.rootNode.addChildNode(enemyWarning)
    }
    func notice(_ message:String,color:UIColor) {
        combatNotice.text=message;combatNotice.textColor=color
        combatNotice.alpha=1;combatNoticeTime=0.95
    }
    func impact(at point:SIMD3<Float>,color:UIColor,strong:Bool) {
        impactPause=max(impactPause,strong ? 0.065:0.042)
        cameraKick=max(cameraKick,strong ? 0.095:0.045)
        let count=strong ? 12:7
        for i in 0..<count {
            let a=Float(i)*2.399963,dy:Float=0.6+Float(i%4)*0.45
            let n=SCNNode(geometry:SCNSphere(radius:strong ? 0.031:0.022))
            let m=SCNMaterial();m.lightingModel = .constant;m.diffuse.contents=color
            m.blendMode = .add;m.writesToDepthBuffer=false;n.geometry?.materials=[m]
            n.simdPosition=point;scene.rootNode.addChildNode(n)
            sparks.append(ArenaSpark(node:n,velocity:SIMD3<Float>(cos(a)*2.4,dy,sin(a)*2.4),life:0.24+Float(i%3)*0.055))
        }
        while sparks.count>48 {sparks.removeFirst().node.removeFromParentNode()}
    }
    func effectTick(_ dt:Float) {
        updateAtmosphere(dt)
        combatNoticeTime=max(0,combatNoticeTime-dt)
        combatNotice.alpha=CGFloat(min(1,combatNoticeTime/0.24))
        cameraKick=max(0,cameraKick-dt*0.52)
        for i in sparks.indices.reversed() {
            sparks[i].life-=dt
            if sparks[i].life<=0 {sparks[i].node.removeFromParentNode();sparks.remove(at:i);continue}
            sparks[i].velocity.y-=dt*6
            sparks[i].node.simdPosition += sparks[i].velocity*dt
            sparks[i].node.opacity=CGFloat(min(1,sparks[i].life/0.14))
        }
    }
    func beginEnemyAttack() {
        // Training remains deterministic; the real duel reacts to the player's habits.
        let sequence:[EnemyTechnique]=[.slash,.thrust,.slash,.heavy,.thrust,.heavy]
        let previous=enemyMove
        let baseline=sequence[enemyTurn % sequence.count]
        let chosen:EnemyTechnique
        if arenaMode != .duel {chosen=baseline}
        else if enemyTurn==0 {chosen = .slash}
        else if enemyPressure>activeChallenge.pressureThreshold && previous != .heavy {chosen = .heavy}
        else if distance()>1.85 && previous != .thrust {chosen = .thrust}
        else if enemyPhaseTwo && enemyTurn%3==0 && previous != .heavy {chosen = .heavy}
        else if baseline==previous {chosen=previous == .slash ? .thrust:.slash}
        else {chosen=baseline}
        enemyMove=chosen
        enemyTurn+=1;enemySwinging=true;enemyHitDone=false;enemyBlade=nil
        enemyAttack=enemyMove.duration
        enemyTrail.reset()
        enemyStatus.text="SENTINELLA  •  "+enemyMove.telegraph
        enemyStatus.textColor=enemyMove.color
    }
    func recoverEnemy(_ interrupted:Bool=false) {
        enemySwinging=false;enemyBlade=nil;enemyWarning.isHidden=true
        enemyRecover=interrupted ? 0.95:enemyMove.recovery/enemyTempo
        enemyRecoverTotal=enemyRecover
        enemyAttack=0.28
        enemyOrbitSide = enemyTurn%2==0 ? 1:-1
    }
    func damagePoise(_ amount:Float) {
        guard arenaMode != .dummy,enemyStagger<=0,foeHP>0 else{return}
        enemyPoise=max(0,enemyPoise-amount);poiseDelay=activeChallenge.poiseDelay
        if enemyPoise<=0 {
            enemyStagger=activeChallenge.breakDuration;enemyReaction=1;recoverEnemy(true)
            enemyRecover=0.28;enemyRecoverTotal=0.28
            enemyWarning.isHidden=true;enemyTrail.reset()
            enemyPoise=100;poiseDelay=2.2
            duelStats.poiseBreaks+=1
            notice("EQUILIBRIO SPEZZATO",color:gold)
            arenaAudio.play(.block,volume:0.72)
        }
    }
    func gaitDirection(_ node:SCNNode,dx:Float,dz:Float,previous:SIMD2<Float>,dt:Float)->SIMD2<Float> {
        let local=node.simdConvertVector(SIMD3<Float>(dx,0,dz),from:nil)
        let d=SIMD2<Float>(local.x,-local.z)
        let length=simd_length(d)
        if length<0.0001 {return previous}
        let result=previous+(d/length-previous)*(1-exp(-dt*15))
        return result
    }
    func interruptPlayer(duration:Float) {
        playerStun=max(playerStun,duration)
        attackTime=0;attackBuffered=false;playerBlade=nil
        counterStrike=false;counterWindow=0;combo=0;comboGrace=0
        dodgeTime=0;dodgeElapsed=0;invulnerable=0
        player.position.y=0;guardHeld=false;guardRequested=false;guardAge=99;pendingDodge=0
        vx=0;vz=0;playerTrail.reset()
    }
    func dashCurve(_ t:Float)->Float {
        let p=max(0,min(1,(t-0.12)/0.70))
        return p*p*(3-2*p)
    }
    @objc func tick(_ link:CADisplayLink) {
        let raw=previous==0 ? 1.0/Double(lowPowerGraphics ? 30:60):max(0,link.timestamp-previous)
        previous=link.timestamp
        if appSuspended {return}
        let realDT=Float(min(0.10,raw))
        frameSampleTime+=raw;frameSampleCount+=1
        if frameSampleTime>=0.65 {
            measuredFPS=Double(frameSampleCount)/max(0.001,frameSampleTime)
            frameSampleTime=0;frameSampleCount=0
        }
        effectTick(realDT)
        if roundIntro>0 && !menuOpen && !ended {
            let number=max(1,Int(ceil(roundIntro)))
            if number != lastIntroNumber {
                lastIntroNumber=number
                arenaAudio.play(.step,volume:0.35)
            }
            roundIntro=max(0,roundIntro-realDT)
            if roundIntro<=0 {
                frameAccumulator=0
                notice("COMBATTI",color:gold)
                arenaAudio.play(.parry,volume:0.35)
            }
            refreshRoundIntro()
            renderHUD(link,realDT:realDT)
            return
        }
        refreshRoundIntro()
        if combatReady {duelStats.elapsed+=realDT}
        if menuOpen || ended {frameAccumulator=0}
        else {frameAccumulator=min(0.10,frameAccumulator+Double(realDT))}
        // A 60 Hz simulation is independent of 30/60 Hz display refresh.
        let step=1.0/60.0
        var substeps=0
        while frameAccumulator+0.0000001>=step && substeps<6 && !ended && !menuOpen {
            frameAccumulator=max(0,frameAccumulator-step);substeps+=1
            let frozen=min(Float(step),impactPause)
            impactPause=max(0,impactPause-Float(step))
            let dt=Float(step)-frozen
            if dt>0.00001 {simulateCombat(dt)}
        }
        renderHUD(link,realDT:realDT)
    }
    func simulateCombat(_ dt:Float) {
        if !ended && !menuOpen {
            guardAge=min(99,guardAge+dt)
            playerStun=max(0,playerStun-dt);counterWindow=max(0,counterWindow-dt)
            if pendingDodge>0 {
                pendingDodge=max(0,pendingDodge-dt)
                if pendingDodge>0 && playerStun<=0 && dodgeTime<=0 {dodgePressed()}
            }
            activateGuardIfReady()
            staminaDelay=max(0,staminaDelay-dt)
            enemyStagger=max(0,enemyStagger-dt)
            poiseDelay=max(0,poiseDelay-dt)
            if poiseDelay<=0 && enemyStagger<=0 {enemyPoise=min(100,enemyPoise+dt*activeChallenge.poiseRegen)}
            let pressure:Float=guardHeld ? 1:0
            enemyPressure+=(pressure-enemyPressure)*(1-exp(-dt*1.6))
            if arenaMode == .duel && !enemyPhaseTwo && foeHP<=activeChallenge.phaseThreshold && foeHP>0 {
                enemyPhaseTwo=true
                notice("LA SENTINELLA SI RISVEGLIA",color:UIColor(red:1,green:0.43,blue:0.22,alpha:1))
            }
            if attackTime<=0 {
                comboGrace=max(0,comboGrace-dt)
                if comboGrace<=0 {combo=0}
            }
            let oldPlayerHurt=playerRig.hurtSpheres(),oldEnemyHurt=enemyRig.hurtSpheres()
            let jx=Float(joystick.x),jy=Float(joystick.y),mag=min(1,hypot(jx,jy))
            let input:Float=mag>0.10 ? (mag-0.10)/0.90:0
            let ux=mag>0.10 ? jx/mag*input:0,uy=mag>0.10 ? jy/mag*input:0
            let dx=ux*cos(cameraYaw)+uy*sin(cameraYaw),dz = -ux*sin(cameraYaw)+uy*cos(cameraYaw)
            let dodging=dodgeTime>0
            if attackTime>0 {heading=attackHeading}
            else if !dodging && targetLocked {
                heading=atan2(player.position.x-enemy.position.x,player.position.z-enemy.position.z)
            }
            else if !dodging && input>0 {heading=atan2(-dx,-dz)}
            var turn=heading-player.eulerAngles.y
            turn=atan2(sin(turn),cos(turn))
            player.eulerAngles.y += turn*(1-exp(-dt*(attackTime>0 || dodging ? 20:12)))
            let oldX=player.position.x,oldZ=player.position.z
            let speed:Float=playerStun>0 ? 0:(guardHeld ? 1.35:(attackTime>0 ? 0.35:3.5))
            let blend:Float=1-exp(-dt*(input>0 ? 11:15))
            vx+=(dx*speed-vx)*blend;vz+=(dz*speed-vz)*blend
            var dashP:Float=0
            if dodging {
                let old=dodgeElapsed/dodgeDuration
                dodgeElapsed=min(dodgeDuration,dodgeElapsed+dt);dashP=dodgeElapsed/dodgeDuration
                let delta=(dashCurve(dashP)-dashCurve(old))*dodgeDistance
                moveBody(player,dx:dodgeX*delta,dz:dodgeZ*delta,other:enemy)
                dodgeTime=max(0,dodgeDuration-dodgeElapsed);vx=0;vz=0
                let flight=max(0,min(1,(dashP-0.18)/0.57))
                player.position.y=0.23*sin(flight * .pi)
                if old<0.76 && dashP>=0.76 {arenaAudio.play(.land,volume:0.65)}
                if dashP>=1 {player.position.y=0}
                invulnerable=(dashP>=0.18 && dashP<=0.72) ? 0.09:0
            } else {
                if attackTime>0 && attackTime<attackDuration*0.68 && attackTime>attackDuration*0.40 {
                    let advance:Float=counterStrike ? 3.2:1.35
                    moveBody(player,dx:-sin(attackHeading)*dt*advance,dz:-cos(attackHeading)*dt*advance,other:enemy)
                }
                moveBody(player,dx:vx*dt,dz:vz*dt,other:enemy)
                player.position.y=0;invulnerable=max(0,invulnerable-dt)
            }
            let moved=hypot(player.position.x-oldX,player.position.z-oldZ)
            let gaitTarget:Float=dodging ? 0:min(1,moved/max(dt,0.001)/3.5)
            stride+=(gaitTarget-stride)*(1-exp(-dt*13))
            if !dodging && moved>0.0001 {
                phase += moved/1.20*2 * .pi
                footDistance+=moved
                if footDistance>=0.60 && !dodging {
                    footDistance=footDistance.truncatingRemainder(dividingBy:0.60)
                    arenaAudio.play(.step,volume:0.28+0.16*stride)
                }
                playerGaitDirection=gaitDirection(player,dx:player.position.x-oldX,dz:player.position.z-oldZ,previous:playerGaitDirection,dt:dt)
            }
            if staminaDelay<=0 && !guardHeld {stamina=min(100,stamina+dt*21)}
            let ex=player.position.x-enemy.position.x,ez=player.position.z-enemy.position.z
            let dist=max(0.01,hypot(ex,ez))
            let oldEX=enemy.position.x,oldEZ=enemy.position.z
            if arenaMode == .dummy {
                enemySwinging=false;enemyBlade=nil;enemyWarning.isHidden=true
                enemyStatus.text="BERSAGLIO  •  IMMOBILE";enemyStatus.textColor=gold
            } else if !enemySwinging && enemyStagger<=0 {
                let target=atan2(-ex,-ez),turn=target-enemy.eulerAngles.y
                enemy.eulerAngles.y += atan2(sin(turn),cos(turn))*(1-exp(-dt*12))
                enemyHeading=enemy.eulerAngles.y
                if enemyRecover>0 {
                    enemyRecover=max(0,enemyRecover-dt)
                    let early=enemyRecoverTotal>0 && enemyRecover/enemyRecoverTotal>0.42
                    if early && dist<2.45 {
                        moveBody(enemy,dx:-ex/dist*dt*1.55,dz:-ez/dist*dt*1.55,other:player)
                    } else if dist<3.0 {
                        moveBody(enemy,dx:-ez/dist*enemyOrbitSide*dt*1.28,dz:ex/dist*enemyOrbitSide*dt*1.28,other:player)
                    }
                    enemyStatus.text="SENTINELLA  •  RIPRESA";enemyStatus.textColor=UIColor(white:0.75,alpha:1)
                } else {
                    if dist>1.70 {
                        let approach:Float=(dist>3.1 ? 2.45:1.75)*enemyTempo
                        moveBody(enemy,dx:ex/dist*dt*approach,dz:ez/dist*dt*approach,other:player)
                    } else if dist<1.10 {
                        moveBody(enemy,dx:-ex/dist*dt*1.1,dz:-ez/dist*dt*1.1,other:player)
                    }
                    if dist<2.05 {enemyAttack=max(0,enemyAttack-dt*enemyTempo)}
                    else {enemyAttack=min(0.35,enemyAttack+dt)}
                    enemyStatus.text="SENTINELLA  •  OSSERVA";enemyStatus.textColor=UIColor(white:0.88,alpha:1)
                    if dist<2.05 && enemyAttack<=0 {beginEnemyAttack()}
                }
            } else if enemyStagger>0 {
                enemyStatus.text="SENTINELLA  •  SBILANCIATA";enemyStatus.textColor=gold
            } else if enemySwinging {
                let progress=1-enemyAttack/enemyMove.duration
                if enemyMove == .thrust && progress>0.40 && progress<0.58 {
                    moveBody(enemy,dx:-sin(enemyHeading)*dt*2.9,dz:-cos(enemyHeading)*dt*2.9,other:player)
                } else if enemyMove == .heavy && progress>0.45 && progress<0.59 {
                    moveBody(enemy,dx:-sin(enemyHeading)*dt*1.4,dz:-cos(enemyHeading)*dt*1.4,other:player)
                }
            }
            let foeMoved=hypot(enemy.position.x-oldEX,enemy.position.z-oldEZ)
            if foeMoved>0.0001 {
                enemyPhase += foeMoved/1.20*2 * .pi
                enemyFootDistance+=foeMoved
                if enemyFootDistance>=0.60 {
                    enemyFootDistance=enemyFootDistance.truncatingRemainder(dividingBy:0.60)
                    playEnemySound(.step,volume:0.30)
                }
                enemyGaitDirection=gaitDirection(enemy,dx:enemy.position.x-oldEX,dz:enemy.position.z-oldEZ,previous:enemyGaitDirection,dt:dt)
            }
            enemyGait+=(min(1,foeMoved/max(dt,0.001)/3.5)-enemyGait)*(1-exp(-dt*13))
            let swinging=attackTime>0
            let oldAP=swinging ? 1-attackTime/attackDuration:0
            let oldEP=enemySwinging ? 1-enemyAttack/enemyMove.duration:0
            if swinging {attackTime=max(0,attackTime-dt)}
            if enemySwinging {enemyAttack=max(0,enemyAttack-dt*enemyTempo)}
            let ap=swinging ? 1-attackTime/attackDuration:0
            let ep=enemySwinging ? 1-enemyAttack/enemyMove.duration:0
            let playerSoundAt=playerMove.activeStart-0.085
            let enemySoundAt=enemyMove.activeStart-0.085
            if swinging && oldAP<playerSoundAt && ap>=playerSoundAt {
                arenaAudio.play(playerMove == .thrust ? .thrust:.slash,volume:0.78)
            }
            if enemySwinging && oldEP<enemySoundAt && ep>=enemySoundAt {
                playEnemySound(enemyMove == .heavy ? .heavy:(enemyMove == .thrust ? .thrust:.slash),volume:0.88)
            }
            playerReaction=max(0,playerReaction-dt*3.8);enemyReaction=max(0,enemyReaction-dt*3.8)
            playerRig.pose(phase:phase,gait:stride,attack:swinging ? ap:nil,side:combo%2==0 ? 1:-1,dodge:dodging ? dashP:nil,backward:dodgeBackward,guarding:guardHeld,reaction:playerReaction,technique:playerMove,direction:playerGaitDirection,dt:dt)
            enemyRig.pose(phase:enemyPhase,gait:enemyGait,attack:enemySwinging ? ep:nil,side:enemyTurn%2==0 ? -1:1,dodge:nil,backward:false,guarding:false,reaction:max(enemyReaction,min(1,enemyStagger*1.1)),technique:enemyMove,direction:enemyGaitDirection,dt:dt)
            enemyWarning.isHidden = !enemySwinging || ep>=enemyMove.activeStart
            if !enemyWarning.isHidden {
                enemyWarning.position=v(enemy.position.x,0.035,enemy.position.z)
                enemyWarning.geometry?.firstMaterial?.diffuse.contents=enemyMove.color
                let anticipation=smooth(ep/enemyMove.activeStart)
                enemyWarning.opacity=CGFloat(0.35+0.65*anticipation)
                let scale:Float=(enemyMove == .heavy ? 1.48:1.18)-0.18*anticipation
                enemyWarning.scale=v(scale,1,scale)
            }
            playerTrail.update(pose:swinging && ap>=playerMove.activeStart-0.05 && ap<=playerMove.activeEnd+0.05 ? bladePose(sword):nil,dt:dt)
            enemyTrail.update(pose:enemySwinging && ep>=enemyMove.activeStart-0.05 && ep<=enemyMove.activeEnd+0.05 ? bladePose(foeSword):nil,dt:dt)
            if swinging {
                let blade=bladePose(sword)
                if !hitDone, let window=contactSlice(old:oldAP,new:ap,start:playerMove.activeStart,end:playerMove.activeEnd),
                   let point=bladeContact(blade,previous:playerBlade,target:enemyRig,oldSpheres:oldEnemyHurt,window:window) {
                    let damage=attackDamage
                    hitDone=true
                    duelStats.hits+=1;duelStats.damageDealt+=min(foeHP,damage)
                    if counterStrike {duelStats.ripostes+=1}
                    else if playerMove == .thrust {duelStats.finishers+=1}
                    foeHP=max(arenaMode == .duel ? 0:1,foeHP-damage);enemyReaction=1;feedback.impactOccurred()
                    impact(at:point,color:gold,strong:playerMove == .thrust)
                    playEnemySound(.hit,volume:playerMove == .thrust ? 1:0.80)
                    notice((counterStrike ? "RIPOSTA":(playerMove == .thrust ? "FINALE COMBO":"COLPO"))+"  ·  \(Int(damage))",color:counterStrike ? counterTint:gold)
                    let ax=enemy.position.x-player.position.x,az=enemy.position.z-player.position.z
                    let d=max(0.01,hypot(ax,az))
                    if arenaMode != .dummy {moveBody(enemy,dx:ax/d*0.20,dz:az/d*0.20,other:player)}
                    damagePoise(counterStrike ? 38:(playerMove == .thrust ? 29:17))
                }
                playerBlade=blade
                if attackTime<=0 {
                    playerBlade=nil;combo=counterStrike ? 0:(combo+1)%3;comboGrace=counterStrike ? 0:0.84;counterStrike=false
                    if attackBuffered {attackBuffered=false;attackPressed()}
                }
            } else {playerBlade=nil}
            if enemySwinging && foeHP>0 {
                let blade=bladePose(foeSword)
                if !enemyHitDone, let window=contactSlice(old:oldEP,new:ep,start:enemyMove.activeStart,end:enemyMove.activeEnd),
                   let point=bladeContact(blade,previous:enemyBlade,target:playerRig,oldSpheres:oldPlayerHurt,window:window) {
                    enemyHitDone=true
                    if invulnerable>0 {
                        duelStats.perfectDodges+=1;counterWindow=1.15
                        arenaAudio.play(.evade,volume:0.65)
                        notice("SCHIVATA PERFETTA",color:UIColor(red:0.55,green:0.87,blue:1,alpha:1))
                    } else {
                        let ax=enemy.position.x-player.position.x,az=enemy.position.z-player.position.z
                        let facing=(-sin(player.eulerAngles.y)*ax-cos(player.eulerAngles.y)*az)/max(0.01,hypot(ax,az))
                        let blocked=guardHeld && facing>0.35
                        if blocked && stamina>=8 && guardAge<=perfectGuardWindow {
                            duelStats.perfectParries+=1;counterWindow=1.45
                            arenaAudio.play(.parry,volume:0.90)
                            stamina=min(100,stamina+10);staminaDelay=0.2
                            damagePoise(42)
                            if enemyStagger<=0 {enemyStagger=0.95;enemyReaction=1;recoverEnemy(true)}
                            enemyWarning.isHidden=true;enemyTrail.reset()
                            impact(at:point,color:UIColor(red:0.57,green:0.86,blue:1,alpha:1),strong:true)
                            notice("PARATA PERFETTA",color:UIColor(red:0.57,green:0.86,blue:1,alpha:1))
                            feedback.impactOccurred()
                        } else if blocked {
                            let cost=enemyMove.guardCost*enemyGuardScale
                            if stamina>=cost {
                                arenaAudio.play(.block,volume:0.8)
                                let chip=enemyMove.chip*enemyDamageScale
                                duelStats.blocks+=1;duelStats.damageTaken+=min(hp,chip)
                                stamina-=cost;staminaDelay=0.55;hp=max(0,hp-chip);playerReaction=0.28
                                impact(at:point,color:gold,strong:false)
                                notice("PARATA",color:gold)
                            } else {
                                stamina=0;staminaDelay=1.0;guardHeld=false;guardAge=99
                                arenaAudio.play(.heavy,volume:0.75)
                                let damage=enemyMove.damage*0.65*enemyDamageScale
                                duelStats.guardBreaks+=1;duelStats.damageTaken+=min(hp,damage)
                                hp=max(0,hp-damage);playerReaction=1
                                interruptPlayer(duration:0.65)
                                impact(at:point,color:enemyMove.color,strong:true)
                                notice("GUARDIA SPEZZATA",color:enemyMove.color)
                            }
                        } else {
                            arenaAudio.play(.hit,volume:0.9)
                            let damage=enemyMove.damage*enemyDamageScale
                            duelStats.damageTaken+=min(hp,damage);playerReaction=1
                            hp=max(0,hp-damage);playerReaction=1
                            interruptPlayer(duration:enemyMove == .heavy ? 0.48:0.24)
                            impact(at:point,color:enemyMove.color,strong:enemyMove == .heavy)
                        }
                    }
                }
                enemyBlade=enemySwinging ? blade:nil
                if enemySwinging && enemyAttack<=0 {recoverEnemy()}
            }
            if arenaMode != .duel {
                // Both fighters survive practice; stamina still follows the normal rules.
                hp=100;foeHP=100
            }
            if arenaMode == .duel && (hp<=0 || foeHP<=0) {
                ended=true;targetMarker.isHidden=true;enemyStatus.text="";enemyWarning.isHidden=true;playerTrail.reset();enemyTrail.reset();hint.text=foeHP<=0 ? "VITTORIA — ↻ per riprovare":"SCONFITTA — ↻ per riprovare"
                let dead=foeHP<=0 ? enemy:player
                dead.runAction(.rotateTo(x:CGFloat.pi/2,y:CGFloat(dead.eulerAngles.y),z:0,duration:0.45))
                arenaAudio.play(foeHP<=0 && hp>0 ? .victory:.defeat,volume:0.8)
                showDuelResult(victory:foeHP<=0 && hp>0)
            }
        }
    }
    func renderHUD(_ link:CADisplayLink,realDT:Float) {
        if arenaMode != .duel {
            let percent=Int((duelStats.accuracy*100).rounded())
            trainingReadout.text="COLPI \(duelStats.hits)/\(duelStats.swings) · \(percent)%\nPARATE \(duelStats.perfectParries) · SCHIVATE \(duelStats.perfectDodges)"
            if showHitboxes {
                trainingDebug.refresh(player:playerRig.hurtSpheres(),enemy:enemyRig.hurtSpheres(),playerBlade:bladePose(sword),enemyBlade:bladePose(foeSword))
            }
            trainingDebug.root.isHidden = !showHitboxes
        } else {
            trainingDebug.root.isHidden=true
            if showDiagnostics {
                trainingReadout.text=String(format:"%.0f Hz display · SIM 60 Hz",measuredFPS)
            }
        }
        trainingReadout.isHidden=arenaMode == .duel && !showDiagnostics
        if showDiagnostics && arenaMode != .duel {
            trainingReadout.text=(trainingReadout.text ?? "")+String(format:" · %.0f Hz",measuredFPS)
        }
        let locked=targetLocked && !ended
        if locked {
            let aim=atan2(player.position.x-enemy.position.x,player.position.z-enemy.position.z)
            let delta=aim-cameraYaw
            cameraYaw+=atan2(sin(delta),cos(delta))*(1-exp(-realDT*8))
        }
        cameraYaw=atan2(sin(cameraYaw),cos(cameraYaw))
        let shake=cameraKick*sin(Float(link.timestamp.truncatingRemainder(dividingBy:10))*72)
        let cameraDistance:Float=locked ? min(8.7,6.6+distance()*0.16):6.7
        let desired=v(player.position.x+sin(cameraYaw)*cameraDistance+shake*cos(cameraYaw),4.35+cameraPitch+shake*0.25,player.position.z+cos(cameraYaw)*cameraDistance-shake*sin(cameraYaw))
        let k:Float=1-exp(-realDT*6)
        camera.position.x+=(desired.x-camera.position.x)*k;camera.position.y+=(desired.y-camera.position.y)*k;camera.position.z+=(desired.z-camera.position.z)*k
        let focus:Float=locked ? min(0.34,2/max(1,distance())):0
        camera.look(at:v(player.position.x+(enemy.position.x-player.position.x)*focus,1.15,player.position.z+(enemy.position.z-player.position.z)*focus))
        if locked {
            let p=game.projectPoint(v(enemy.position.x,enemy.position.y+2.32,enemy.position.z))
            let visible=p.z>=0 && p.z<=1 && p.x>=0 && p.x<=Float(game.bounds.width) && p.y>=0 && p.y<=Float(game.bounds.height)
            targetMarker.isHidden = !visible
            if visible {targetMarker.center=game.convert(CGPoint(x:CGFloat(p.x),y:CGFloat(p.y)),to:view)}
        } else {targetMarker.isHidden=true}
        counterHint.isHidden = ended || counterWindow<=0
        if !counterHint.isHidden {
            counterHint.text=String(format:"RIPOSTA DISPONIBILE  %.1fs",counterWindow)
            counterHint.alpha=CGFloat(min(1,counterWindow/0.25))
        }
        attackButton?.refresh(attackTime/attackDuration,ready:combatReady && playerStun<=0 && stamina>=attackCost && dodgeTime<=0 && (!guardHeld || counterWindow>0),active:attackTime>0 || counterWindow>0)
        dodgeButton?.refresh(dodgeTime/dodgeDuration,ready:combatReady && playerStun<=0 && stamina>=22,active:dodgeTime>0)
        guardButton?.refresh(0,ready:combatReady && playerStun<=0 && stamina>=8 && dodgeTime<=0 && attackTime<=0,active:guardHeld)
        playerVitals.refresh(health:hp,stamina:stamina,dt:realDT)
        enemyVitals.refresh(health:foeHP,stamina:0,dt:realDT)
        poiseBar.isHidden=arenaMode == .dummy || ended
        poiseBar.progressTintColor=enemyStagger>0 ? counterTint:(enemyPhaseTwo ? UIColor(red:1,green:0.40,blue:0.20,alpha:1):gold)
        poiseBar.setProgress(enemyStagger>0 ? 0:enemyPoise/100,animated:false)
    }
    @objc func resultMenuPressed() {
        resetPressed()
        openArenaMenu()
    }
    func showDuelResult(victory:Bool) {
        guard arenaMode == .duel && resultOverlay==nil else{return}
        let score=duelStats.score(victory:victory,health:hp)
        let previousBest=max(0,UserDefaults.standard.integer(forKey:recordKey))
        let newRecord=victory && score>previousBest
        if newRecord {UserDefaults.standard.set(score,forKey:recordKey)}
        let reward=journey.record(stats:duelStats,victory:victory,health:hp,score:score)
        journey.save()
        let overlay=UIView()
        overlay.backgroundColor=UIColor.black.withAlphaComponent(0.58)
        overlay.translatesAutoresizingMaskIntoConstraints=false
        view.addSubview(overlay);resultOverlay=overlay
        let card=UIView()
        card.translatesAutoresizingMaskIntoConstraints=false
        card.backgroundColor=UIColor(red:0.045,green:0.06,blue:0.095,alpha:0.98)
        card.layer.cornerRadius=16;card.layer.borderWidth=1.2
        card.layer.borderColor=gold.withAlphaComponent(0.7).cgColor
        overlay.addSubview(card)
        let stack=UIStackView()
        stack.axis = .vertical;stack.spacing=5;stack.alignment = .fill
        stack.translatesAutoresizingMaskIntoConstraints=false;card.addSubview(stack)
        func line(_ value:String,_ size:CGFloat,_ color:UIColor,_ bold:Bool=false)->UILabel {
            let l=UILabel();l.text=value;l.textColor=color;l.textAlignment = .center
            l.font = .systemFont(ofSize:size,weight:bold ? .bold:.medium)
            l.adjustsFontSizeToFitWidth=true;l.minimumScaleFactor=0.68
            return l
        }
        let rank=duelStats.rank(victory:victory,health:hp)
        stack.addArrangedSubview(line((victory ? "VITTORIA":"SCONFITTA")+"  ·  "+challenge.title.uppercased(),17,gold,true))
        stack.addArrangedSubview(line(rank+"  ·  "+String(score)+" PUNTI",25,.white,true))
        let total=max(0,Int(duelStats.elapsed.rounded(.down)))
        let clock=String(format:"%02d:%02d",total/60,total%60)
        let accuracy=Int((duelStats.accuracy*100).rounded())
        stack.addArrangedSubview(line("Tempo "+clock+"   |   Precisione "+String(accuracy)+"%",13,.white))
        stack.addArrangedSubview(line("Colpi "+String(duelStats.hits)+"/"+String(duelStats.swings)+"   |   Combo finali "+String(duelStats.finishers)+"  |  Riposte "+String(duelStats.ripostes),13,.white))
        stack.addArrangedSubview(line("Equilibrio spezzato: "+String(duelStats.poiseBreaks),12,gold))
        stack.addArrangedSubview(line("Parate perfette "+String(duelStats.perfectParries)+"   |   Schivate perfette "+String(duelStats.perfectDodges),12,UIColor(red:0.65,green:0.85,blue:1,alpha:1)))
        stack.addArrangedSubview(line("Danni subiti "+String(Int(duelStats.damageTaken.rounded()))+"   |   Vita "+String(Int(hp.rounded())),12,.white))
        let rewardText="+\(reward.xp) XP  ·  Liv. \(journey.level)"+(reward.newSeals.isEmpty ? "":"  ·  +\(reward.newSeals.count) sigilli")
        stack.addArrangedSubview(line(rewardText,11,gold,true))
        stack.addArrangedSubview(line(newRecord ? "NUOVO RECORD DELLA PROVA":"Record della prova: "+String(max(previousBest,victory ? score:0)),11,gold,true))
        let retry=UIButton(type:.system)
        retry.setTitle("AFFRONTA DI NUOVO",for:.normal)
        retry.setTitleColor(.white,for:.normal)
        retry.titleLabel?.font = .systemFont(ofSize:14,weight:.heavy)
        retry.backgroundColor=UIColor(red:0.29,green:0.22,blue:0.12,alpha:1)
        retry.layer.cornerRadius=8;retry.layer.borderWidth=1;retry.layer.borderColor=gold.cgColor
        retry.addTarget(self,action:#selector(resetPressed),for:.touchUpInside)
        let menu=UIButton(type:.system)
        menu.setTitle("MENU",for:.normal)
        menu.setTitleColor(gold,for:.normal)
        menu.titleLabel?.font = .systemFont(ofSize:13,weight:.bold)
        menu.layer.cornerRadius=8;menu.layer.borderWidth=1
        menu.layer.borderColor=gold.withAlphaComponent(0.5).cgColor
        menu.addTarget(self,action:#selector(resultMenuPressed),for:.touchUpInside)
        let actions=UIStackView(arrangedSubviews:[retry,menu])
        actions.axis = .horizontal;actions.spacing=8
        actions.distribution = .fillProportionally
        stack.addArrangedSubview(actions)
        let safe=overlay.safeAreaLayoutGuide
        let preferredWidth=card.widthAnchor.constraint(equalToConstant:340)
        preferredWidth.priority = .defaultHigh
        preferredWidth.isActive=true
        NSLayoutConstraint.activate([
            overlay.leadingAnchor.constraint(equalTo:view.leadingAnchor),
            overlay.trailingAnchor.constraint(equalTo:view.trailingAnchor),
            overlay.topAnchor.constraint(equalTo:view.topAnchor),
            overlay.bottomAnchor.constraint(equalTo:view.bottomAnchor),
            card.centerXAnchor.constraint(equalTo:safe.centerXAnchor),
            card.centerYAnchor.constraint(equalTo:safe.centerYAnchor),
            card.widthAnchor.constraint(lessThanOrEqualToConstant:340),
            card.widthAnchor.constraint(lessThanOrEqualTo:safe.widthAnchor,constant:-24),
            card.topAnchor.constraint(greaterThanOrEqualTo:safe.topAnchor,constant:4),
            card.bottomAnchor.constraint(lessThanOrEqualTo:safe.bottomAnchor,constant:-4),
            stack.leadingAnchor.constraint(equalTo:card.leadingAnchor,constant:16),
            stack.trailingAnchor.constraint(equalTo:card.trailingAnchor,constant:-16),
            stack.topAnchor.constraint(equalTo:card.topAnchor,constant:14),
            stack.bottomAnchor.constraint(equalTo:card.bottomAnchor,constant:-14),
            actions.heightAnchor.constraint(equalToConstant:38),
            menu.widthAnchor.constraint(greaterThanOrEqualToConstant:70)
        ])
        overlay.alpha=0
        UIView.animate(withDuration:0.28,delay:0.35,options:[.allowUserInteraction],animations:{overlay.alpha=1},completion:nil)
        UIAccessibility.post(notification:.screenChanged,argument:stack.arrangedSubviews.first)
    }
    func smooth(_ value:Float)->Float {let t=max(0,min(1,value));return t*t*(3-2*t)}
    func flash(_ n:SCNNode){n.runAction(.sequence([.fadeOpacity(to:0.35,duration:0.07),.fadeOpacity(to:1,duration:0.12)]))}
}
final class Joystick:UIView {
    var changed:((CGPoint)->Void)?
    var value=CGPoint.zero
    override init(frame:CGRect){super.init(frame:frame);isMultipleTouchEnabled=false;backgroundColor = .clear}
    required init?(coder:NSCoder){fatalError()}
    override func draw(_ rect:CGRect){
        let c=CGPoint(x:bounds.midX,y:bounds.midY),r=min(bounds.width,bounds.height)*0.46
        UIColor.black.withAlphaComponent(0.5).setFill();UIBezierPath(arcCenter:c,radius:r,startAngle:0,endAngle:.pi*2,clockwise:true).fill()
        UIColor(red:0.87,green:0.66,blue:0.32,alpha:0.75).setStroke()
        let ring=UIBezierPath(arcCenter:c,radius:r,startAngle:0,endAngle:.pi*2,clockwise:true);ring.lineWidth=2;ring.stroke()
        UIColor(red:0.55,green:0.48,blue:0.82,alpha:0.9).setFill()
        UIBezierPath(arcCenter:CGPoint(x:c.x+value.x*r*0.65,y:c.y+value.y*r*0.65),radius:r*0.34,startAngle:0,endAngle:.pi*2,clockwise:true).fill()
    }
    func update(_ touch:UITouch){let p=touch.location(in:self),r=min(bounds.width,bounds.height)*0.33
        let x=(p.x-bounds.midX)/r,y=(p.y-bounds.midY)/r,m=max(1,hypot(x,y))
        value=CGPoint(x:x/m,y:y/m);changed?(value);setNeedsDisplay()
    }
    override func touchesBegan(_ t:Set<UITouch>,with e:UIEvent?){if let a=t.first{update(a)}}
    override func touchesMoved(_ t:Set<UITouch>,with e:UIEvent?){if let a=t.first{update(a)}}
    override func touchesEnded(_ t:Set<UITouch>,with e:UIEvent?){value = .zero;changed?(value);setNeedsDisplay()}
    override func touchesCancelled(_ t:Set<UITouch>,with e:UIEvent?){value = .zero;changed?(value);setNeedsDisplay()}
}


// Icon-only action buttons, rendered at native display scale.
final class CombatButton:UIButton {
    let kind:Int
    let accent:UIColor
    var recovery:CGFloat=0, ready=true, active=false
    init(kind:Int){
        self.kind=kind
        accent=kind==0 ? UIColor(red:0.96,green:0.76,blue:0.40,alpha:1):UIColor(red:0.70,green:0.83,blue:0.98,alpha:1)
        super.init(frame:.zero)
        isOpaque=false;backgroundColor = .clear;contentMode = .redraw
        accessibilityLabel=["Attacco","Schiva","Parata"][kind]
        accessibilityTraits=[.button]
    }
    required init?(coder:NSCoder){fatalError()}
    override var isHighlighted:Bool {didSet {if oldValue != isHighlighted {
        UIView.animate(withDuration:0.085,delay:0,options:[.allowUserInteraction,.beginFromCurrentState],animations:{self.transform=self.isHighlighted ? CGAffineTransform(scaleX:0.92,y:0.92):.identity},completion:nil)
        setNeedsDisplay()
    }}}
    func refresh(_ progress:Float,ready:Bool,active:Bool){
        let p=CGFloat(max(0,min(1,progress)))
        if abs(p-recovery)>0.008 || (p==0 && recovery != 0) || ready != self.ready || active != self.active {
            recovery=p;self.ready=ready;self.active=active;setNeedsDisplay()
        }
    }
    func stroke(_ p:UIBezierPath,_ c:UIColor,_ width:CGFloat){c.setStroke();p.lineWidth=width;p.lineCapStyle = .round;p.lineJoinStyle = .round;p.stroke()}
    func fill(_ p:UIBezierPath,_ c:UIColor){c.setFill();p.fill()}
    override func draw(_ rect:CGRect){
        guard let ctx=UIGraphicsGetCurrentContext() else{return}
        let size=min(bounds.width,bounds.height),r=size*0.45,c=CGPoint(x:bounds.midX,y:bounds.midY)
        let lit=active || isHighlighted
        let circle=UIBezierPath(arcCenter:c,radius:r,startAngle:0,endAngle:2 * .pi,clockwise:true)
        ctx.saveGState();circle.addClip()
        let upper=lit ? accent.withAlphaComponent(0.65):UIColor(red:0.23,green:0.28,blue:0.36,alpha:0.77)
        let bottom=UIColor(red:0.025,green:0.035,blue:0.065,alpha:0.93)
        if let g=CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:[upper.cgColor,bottom.cgColor] as CFArray,locations:[0,1]){
            ctx.drawRadialGradient(g,startCenter:CGPoint(x:c.x,y:c.y-r*0.5),startRadius:0,endCenter:c,endRadius:r*1.35,options:[.drawsAfterEndLocation])
        }
        ctx.restoreGState()
        stroke(circle,accent.withAlphaComponent(lit ? 1:0.70),kind==0 ? 2.3:1.6)
        stroke(UIBezierPath(arcCenter:c,radius:r-3.5,startAngle:0,endAngle:2 * .pi,clockwise:true),UIColor.white.withAlphaComponent(0.18),0.8)
        ctx.saveGState();ctx.translateBy(x:c.x,y:c.y);let k=size*0.60/48;ctx.scaleBy(x:k,y:k)
        let white=UIColor(red:0.98,green:0.95,blue:0.86,alpha:1)
        if kind==0 {
            ctx.rotate(by:.pi/4)
            let b=UIBezierPath();b.move(to:CGPoint(x:0,y:-23));b.addLine(to:CGPoint(x:6,y:-13));b.addLine(to:CGPoint(x:5,y:7));b.addLine(to:CGPoint(x:-5,y:7));b.addLine(to:CGPoint(x:-6,y:-13));b.close()
            fill(b,white);stroke(b,accent,1.2)
            let ridge=UIBezierPath();ridge.move(to:CGPoint(x:0,y:-19));ridge.addLine(to:CGPoint(x:0,y:5));stroke(ridge,UIColor(red:0.62,green:0.47,blue:0.25,alpha:1),1)
            fill(UIBezierPath(roundedRect:CGRect(x:-11,y:7,width:22,height:5),cornerRadius:2),accent)
            fill(UIBezierPath(roundedRect:CGRect(x:-3.5,y:12,width:7,height:10),cornerRadius:2),white)
        } else if kind==2 {
            let b=UIBezierPath();b.move(to:CGPoint(x:0,y:-22));b.addLine(to:CGPoint(x:17,y:-15));b.addLine(to:CGPoint(x:15,y:3));b.addQuadCurve(to:CGPoint(x:0,y:22),controlPoint:CGPoint(x:11,y:15));b.addQuadCurve(to:CGPoint(x:-15,y:3),controlPoint:CGPoint(x:-11,y:15));b.addLine(to:CGPoint(x:-17,y:-15));b.close()
            fill(b,accent.withAlphaComponent(0.35));stroke(b,white,2.6)
            let q=UIBezierPath();q.move(to:CGPoint(x:0,y:-14));q.addLine(to:CGPoint(x:0,y:13));q.move(to:CGPoint(x:-9,y:-5));q.addLine(to:CGPoint(x:9,y:-5));stroke(q,white,3)
        } else {
            fill(UIBezierPath(ovalIn:CGRect(x:4,y:-21,width:10,height:10)),white)
            let q=UIBezierPath();q.move(to:CGPoint(x:7,y:-8));q.addLine(to:CGPoint(x:0,y:3));q.addLine(to:CGPoint(x:11,y:9));q.addLine(to:CGPoint(x:17,y:19))
            q.move(to:CGPoint(x:0,y:3));q.addLine(to:CGPoint(x:-8,y:13));q.addLine(to:CGPoint(x:-18,y:15))
            q.move(to:CGPoint(x:7,y:-8));q.addLine(to:CGPoint(x:17,y:-2));q.addLine(to:CGPoint(x:23,y:-9))
            q.move(to:CGPoint(x:5,y:-8));q.addLine(to:CGPoint(x:-5,y:-10));q.addLine(to:CGPoint(x:-12,y:-3));stroke(q,white,4.2)
            let z=UIBezierPath();z.move(to:CGPoint(x:-22,y:-12));z.addLine(to:CGPoint(x:-14,y:-12));z.move(to:CGPoint(x:-24,y:3));z.addLine(to:CGPoint(x:-16,y:3));stroke(z,accent,2.4)
        }
        ctx.restoreGState()
        if recovery>0 {
            let start:CGFloat = -.pi/2
            let sector=UIBezierPath();sector.move(to:c);sector.addArc(withCenter:c,radius:r-3,startAngle:start,endAngle:start+2 * .pi * recovery,clockwise:true);sector.close()
            fill(sector,UIColor.black.withAlphaComponent(0.48))
            stroke(UIBezierPath(arcCenter:c,radius:r-1,startAngle:start,endAngle:start+2 * .pi * recovery,clockwise:true),accent,2.8)
        }
        if !ready && !active {fill(circle,UIColor.black.withAlphaComponent(0.48))}
    }
}


// Hierarchical articulated armor prototype. All geometry is original and procedural.
// Leg targets are solved with two-bone inverse kinematics; arms use a 3D elbow pole.
final class FighterRig {
    let owner:SCNNode, weapon:SCNNode
    let pelvis=SCNNode(), torso=SCNNode(), head=SCNNode()
    let hips=[SCNNode(),SCNNode()], knees=[SCNNode(),SCNNode()], ankles=[SCNNode(),SCNNode()]
    let shoulders=[SCNNode(),SCNNode()], elbows=[SCNNode(),SCNNode()], hands=[SCNNode(),SCNNode()]
    let thigh:Float=0.44, shin:Float=0.44, upper:Float=0.32, fore:Float=0.33
    private var poseMode:Int = -1
    private var blendFrom:[simd_quatf]=[]
    private var blendHeight:Float=0, blendElapsed:Float=1, idleClock:Float=0
    private var poseNodes:[SCNNode] {
        var nodes: [SCNNode] = [pelvis, torso, head]
        nodes.append(contentsOf: hips)
        nodes.append(contentsOf: knees)
        nodes.append(contentsOf: ankles)
        nodes.append(contentsOf: shoulders)
        nodes.append(contentsOf: elbows)
        nodes.append(contentsOf: hands)
        return nodes
    }
    func resetBlend(){poseMode = -1;blendFrom.removeAll();blendElapsed=1;idleClock=0}
    let cloth:UIColor
    let armor:UIColor
    let trim:UIColor
    let sentinel:Bool
    let cape:WovenCape
    private var clothMaterials:[SCNMaterial]=[]
    private var armorMaterials:[SCNMaterial]=[]
    private var trimMaterials:[SCNMaterial]=[]
    private var visorMaterial:SCNMaterial?
    func applyAttire(_ value:WayfarerAttire) {
        guard !sentinel else{return}
        for m in clothMaterials {m.diffuse.contents=value.cloth}
        for m in armorMaterials {m.diffuse.contents=value.armor}
        for m in trimMaterials {m.diffuse.contents=value.trim}
        visorMaterial?.diffuse.contents=value.accent
        visorMaterial?.emission.contents=value.accent
        cape.setColor(value.cloth)
    }
    let leather=UIColor(red:0.12,green:0.10,blue:0.09,alpha:1)
    let skin=UIColor(red:0.69,green:0.47,blue:0.32,alpha:1)
    init(owner:SCNNode,weapon:SCNNode,color:UIColor,sentinel:Bool=false) {
        self.owner=owner;self.weapon=weapon;cloth=color;self.sentinel=sentinel
        armor=sentinel ? UIColor(red:0.21,green:0.24,blue:0.28,alpha:1):UIColor(red:0.39,green:0.47,blue:0.58,alpha:1)
        trim=sentinel ? UIColor(red:0.63,green:0.38,blue:0.21,alpha:1):UIColor(red:0.83,green:0.64,blue:0.32,alpha:1)
        cape=WovenCape(color:color,sentinel:sentinel)
        owner.addChildNode(pelvis);pelvis.position=SCNVector3(0,0.96,0)
        torso.position=SCNVector3(0,0.12,0);pelvis.addChildNode(torso)
        ellipsoid(pelvis,SIMD3<Float>(0,0.02,0),SIMD3<Float>(0.245,0.16,0.18),leather)
        ellipsoid(pelvis,SIMD3<Float>(0,0.10,0),SIMD3<Float>(0.26,0.075,0.19),trim,0.75)
        ellipsoid(torso,SIMD3<Float>(0,0.23,0),SIMD3<Float>(0.225,0.30,0.155),cloth)
        ellipsoid(torso,SIMD3<Float>(0,0.39,-0.012),SIMD3<Float>(0.32,0.27,0.19),armor,0.65)
        for side:Float in [-1,1] {
            ellipsoid(torso,SIMD3<Float>(side*0.155,0.42,-0.11),SIMD3<Float>(0.16,0.18,0.12),armor,0.7)
            ellipsoid(pelvis,SIMD3<Float>(side*0.20,-0.105,0),SIMD3<Float>(0.085,0.20,0.165),cloth)
        }
        torso.addChildNode(cape.node)
        let breast=plate(torso,points:[[-0.27,0.49],[-0.18,0.60],[0,0.53],[0.18,0.60],[0.27,0.49],[0.21,0.22],[0,0.09],[-0.21,0.22]],depth:0.055,z:-0.177,color:armor)
        breast.eulerAngles.x = -0.035
        // The Wayfarer carries a narrow compass emblem; the Sentinel carries a split crest.
        let emblem=sentinel ? [[-0.09,0.44],[0,0.53],[0.09,0.44],[0,0.23]]:[[-0.055,0.37],[0,0.53],[0.055,0.37],[0,0.20]]
        _=plate(torso,points:emblem,depth:0.015,z:-0.226,color:trim)
        for i in 0..<3 {
            let y=Float(0.13)+Float(i)*0.07
            _=plate(torso,points:[[-0.18,Double(y)],[-0.15,Double(y+0.055)],[0.15,Double(y+0.055)],[0.18,Double(y)],[0,Double(y-0.025)]],depth:0.04,z:-0.151,color:armor)
        }
        ellipsoid(torso,SIMD3<Float>(0,0.61,0),SIMD3<Float>(0.10,0.12,0.10),leather)
        torso.addChildNode(head);head.position=SCNVector3(0,0.76,0)
        ellipsoid(head,SIMD3<Float>(0,0,0),SIMD3<Float>(0.145,0.19,0.14),skin)
        ellipsoid(head,SIMD3<Float>(0,0.04,0.018),SIMD3<Float>(0.158,0.19,0.15),armor,0.65)
        let face=plate(head,points:[[-0.133,0.105],[0.133,0.105],[0.125,-0.075],[0,-0.155],[-0.125,-0.075]],depth:0.055,z:-0.133,color:armor)
        face.eulerAngles.x = 0.035
        let visor=SCNBox(width:0.227,height:0.030,length:0.021,chamferRadius:0.008)
        add(visor,to:head,at:SIMD3<Float>(0,0.045,-0.171),color:leather)
        let eye=SCNBox(width:0.171,height:0.009,length:0.010,chamferRadius:0.003)
        let eyeNode=add(eye,to:head,at:SIMD3<Float>(0,0.047,-0.183),color:sentinel ? UIColor(red:1,green:0.43,blue:0.18,alpha:1):UIColor(red:0.45,green:0.80,blue:1,alpha:1))
        eyeNode.geometry?.firstMaterial?.emission.contents=eyeNode.geometry?.firstMaterial?.diffuse.contents
        visorMaterial=eyeNode.geometry?.firstMaterial
        for side:Float in [-1,1] {
            _=plate(head,points:[[Double(side*0.12),0.12],[Double(side*0.17),0.06],[Double(side*0.12),-0.12],[Double(side*0.07),-0.065]],depth:0.028,z:-0.105,color:trim)
        }
        if sentinel {
            let crest=SCNBox(width:0.075,height:0.16,length:0.28,chamferRadius:0.022)
            add(crest,to:head,at:SIMD3<Float>(0,0.19,0.025),color:trim,metal:0.6)
            for side:Float in [-1,1] {
                let fin=add(SCNCone(topRadius:0.009,bottomRadius:0.043,height:0.16),to:head,at:SIMD3<Float>(side*0.128,0.15,0.02),color:armor,metal:0.7)
                fin.eulerAngles.z = -side*0.30
            }
        } else {
            add(SCNBox(width:0.034,height:0.115,length:0.26,chamferRadius:0.012),to:head,at:SIMD3<Float>(0,0.16,0.005),color:trim,metal:0.8)
        }
        for i in 0..<2 {
            let side:Float=i==0 ? -1:1
            hips[i].position=SCNVector3(side*0.17,-0.025,0);pelvis.addChildNode(hips[i])
            limb(hips[i],length:thigh,top:0.116,bottom:0.083,color:cloth)
            knees[i].position=SCNVector3(0,-thigh,0);hips[i].addChildNode(knees[i])
            ellipsoid(knees[i],SIMD3<Float>(0,0,-0.045),SIMD3<Float>(0.108,0.105,0.078),armor,0.65)
            limb(knees[i],length:shin,top:0.088,bottom:0.066,color:armor,metal:0.55)
            _=plate(knees[i],points:[[-0.075,-0.09],[0.075,-0.09],[0.055,-0.36],[0,-0.40],[-0.055,-0.36]],depth:0.035,z:-0.07,color:armor)
            _=plate(knees[i],points:[[-0.014,-0.11],[0.014,-0.11],[0.010,-0.34],[0,-0.37],[-0.010,-0.34]],depth:0.012,z:-0.093,color:trim)
            ankles[i].position=SCNVector3(0,-shin,0);knees[i].addChildNode(ankles[i])
            ellipsoid(ankles[i],SIMD3<Float>(0,-0.04,-0.095),SIMD3<Float>(0.094,0.067,0.18),leather)
            ellipsoid(ankles[i],SIMD3<Float>(0,-0.04,-0.17),SIMD3<Float>(0.092,0.05,0.105),armor,0.45)
            shoulders[i].position=SCNVector3(side*0.32,0.48,0);torso.addChildNode(shoulders[i])
            ellipsoid(shoulders[i],SIMD3<Float>(side*0.018,-0.025,0),SIMD3<Float>(0.15,0.13,0.14),armor,0.65)
            limb(shoulders[i],length:upper,top:0.094,bottom:0.069,color:cloth)
            for k in 0..<3 {
                let y:Float = -0.045-Float(k)*0.057
                let scale:Float=1-Float(k)*0.11
                let shell=ellipsoid(shoulders[i],SIMD3<Float>(side*0.045,y,0.005),SIMD3<Float>((sentinel ? 0.185:0.151)*scale,0.062,0.155*scale),armor,0.7)
                shell.eulerAngles.z = side*0.20
            }
            if sentinel {
                let point=add(SCNCone(topRadius:0.004,bottomRadius:0.055,height:0.17),to:shoulders[i],at:SIMD3<Float>(side*0.13,0.045,0),color:trim,metal:0.7)
                point.eulerAngles.z = -side*0.76
            }
            elbows[i].position=SCNVector3(0,-upper,0);shoulders[i].addChildNode(elbows[i])
            ellipsoid(elbows[i],SIMD3<Float>(0,0,0),SIMD3<Float>(0.075,0.076,0.075),leather)
            limb(elbows[i],length:fore,top:0.078,bottom:0.06,color:armor,metal:0.55)
            for y:Float in [-0.08,-0.24] {
                add(SCNCylinder(radius:0.083,height:0.028),to:elbows[i],at:SIMD3<Float>(0,y,0),color:trim,metal:0.7)
            }
            hands[i].position=SCNVector3(0,-fore,0);elbows[i].addChildNode(hands[i])
            ellipsoid(hands[i],SIMD3<Float>(0,0,0),SIMD3<Float>(0.066,0.075,0.065),leather)
        }
        hands[1].addChildNode(weapon)
        let blade=ForgedBlade.mesh(width:sentinel ? 0.145:0.108)
        add(blade,to:weapon,at:SIMD3<Float>(0,0,0),color:UIColor(white:0.83,alpha:1),metal:0.88)
        let fuller=SCNBox(width:0.024,height:0.86,length:0.008,chamferRadius:0.003)
        add(fuller,to:weapon,at:SIMD3<Float>(0,0.72,0.021),color:trim,metal:0.75)
        add(SCNBox(width:0.024,height:0.86,length:0.008,chamferRadius:0.003),to:weapon,at:SIMD3<Float>(0,0.72,-0.021),color:trim,metal:0.75)
        add(SCNBox(width:0.31,height:0.075,length:0.085,chamferRadius:0.025),to:weapon,at:SIMD3<Float>(0,0.19,0),color:trim,metal:0.75)
        add(SCNCylinder(radius:0.033,height:0.28),to:weapon,at:SIMD3<Float>(0,0.01,0),color:leather)
        ellipsoid(weapon,SIMD3<Float>(0,-0.14,0),SIMD3<Float>(0.047,0.047,0.047),trim,0.8)
        pose(phase:0,gait:0,attack:nil,side:1,dodge:nil,backward:false,guarding:false,reaction:0)
    }
    @discardableResult func add(_ g:SCNGeometry,to p:SCNNode,at pos:SIMD3<Float>,color:UIColor,metal:CGFloat=0)->SCNNode {
        let m=SCNMaterial();m.lightingModel = .physicallyBased;m.diffuse.contents=color;m.metalness.contents=metal;m.roughness.contents=metal>0 ? 0.37:0.62
        if color.isEqual(cloth) {clothMaterials.append(m)}
        else if color.isEqual(armor) {armorMaterials.append(m)}
        else if color.isEqual(trim) {trimMaterials.append(m)}
        g.materials=[m];let n=SCNNode(geometry:g);n.simdPosition=pos;p.addChildNode(n);return n
    }
    @discardableResult func ellipsoid(_ p:SCNNode,_ pos:SIMD3<Float>,_ size:SIMD3<Float>,_ c:UIColor,_ metal:CGFloat=0)->SCNNode {
        let g=SCNSphere(radius:1);g.segmentCount=16
        let n=add(g,to:p,at:pos,color:c,metal:metal);n.simdScale=size;return n
    }
    @discardableResult func plate(_ p:SCNNode,points:[[Double]],depth:CGFloat,z:Float,color:UIColor)->SCNNode {
        let path=UIBezierPath()
        for (i,p) in points.enumerated(){
            let q=CGPoint(x:CGFloat(p[0]),y:CGFloat(p[1]))
            if i==0 {path.move(to:q)} else {path.addLine(to:q)}
        }
        path.close()
        let shape=SCNShape(path:path,extrusionDepth:depth)
        shape.chamferRadius=min(0.008,depth*0.18)
        return add(shape,to:p,at:SIMD3<Float>(0,0,z),color:color,metal:0.65)
    }
    func limb(_ p:SCNNode,length:Float,top:Float,bottom:Float,color:UIColor,metal:CGFloat=0) {
        let g=SCNCone(topRadius:CGFloat(top),bottomRadius:CGFloat(bottom),height:CGFloat(length*0.86));g.radialSegmentCount=14
        add(g,to:p,at:SIMD3<Float>(0,-length*0.48,0),color:color,metal:metal)
        ellipsoid(p,SIMD3<Float>(0,-length*0.13,0),SIMD3<Float>(top,top,top),color,metal)
    }
    func clamp(_ x:Float)->Float {max(0,min(1,x))}
    func smooth(_ x:Float)->Float {let t=clamp(x);return t*t*(3-2*t)}
    func mix(_ a:Float,_ b:Float,_ t:Float)->Float {a+(b-a)*t}
    func mixV(_ a:SIMD3<Float>,_ b:SIMD3<Float>,_ t:Float)->SIMD3<Float>{a+(b-a)*t}
    func norm(_ a:SIMD3<Float>,_ fallback:SIMD3<Float>)->SIMD3<Float> {
        simd_length_squared(a)>0.000001 ? simd_normalize(a):fallback
    }
    func leg(_ i:Int,forward:Float,lift:Float,lateral:Float=0) {
        // Solve both sagittal and lateral steps; knees point forward, feet stay level.
        let down=max(0.22,pelvis.position.y-0.025-0.105-lift)
        let raw=SIMD3<Float>(lateral,-down,-forward)
        let axis=norm(raw,SIMD3<Float>(0,-1,0))
        let d=max(0.16,min(thigh+shin-0.008,simd_length(raw)))
        let a=(thigh*thigh-shin*shin+d*d)/(2*d)
        let h=sqrt(max(0,thigh*thigh-a*a))
        let pole=SIMD3<Float>(0,0,-1)
        let bend=norm(pole-axis*simd_dot(axis,pole),SIMD3<Float>(0,0,-1))
        let knee=axis*a+bend*h
        hips[i].simdOrientation=simd_quatf(from:SIMD3<Float>(0,-1,0),to:norm(knee,SIMD3<Float>(0,-1,0)))
        let next=simd_inverse(hips[i].simdOrientation).act(norm(axis*d-knee,SIMD3<Float>(0,-1,0)))
        knees[i].simdOrientation=simd_quatf(from:SIMD3<Float>(0,-1,0),to:next)
        ankles[i].simdOrientation=simd_inverse(hips[i].simdOrientation*knees[i].simdOrientation)
    }
    func walkFoot(_ i:Int,phase:Float,gait:Float)->(Float,Float) {
        let cycles=phase/(2 * Float.pi)+(i==0 ? 0:0.5)
        let t=cycles-floor(cycles),amplitude:Float=0.37*gait
        if t<0.60 {return (amplitude*(1-2*t/0.60),0)}
        let u=(t-0.60)/0.40
        return (mix(-amplitude,amplitude,smooth(u)),0.18*gait*sin(u * .pi))
    }
    func arm(_ i:Int,target:SIMD3<Float>,pole:SIMD3<Float>) {
        let start=shoulders[i].simdPosition,raw=target-start
        let axis=norm(raw,SIMD3<Float>(0,-1,0))
        let d=max(0.065,min(upper+fore-0.008,simd_length(raw)))
        let a=(upper*upper-fore*fore+d*d)/(2*d)
        let h=sqrt(max(0,upper*upper-a*a))
        let p=norm(pole-axis*simd_dot(axis,pole),SIMD3<Float>(0,0,1))
        let elbow=start+axis*a+p*h
        shoulders[i].simdOrientation=simd_quatf(from:SIMD3<Float>(0,-1,0),to:norm(elbow-start,SIMD3<Float>(0,-1,0)))
        let next=simd_inverse(shoulders[i].simdOrientation).act(norm(start+axis*d-elbow,SIMD3<Float>(0,-1,0)))
        elbows[i].simdOrientation=simd_quatf(from:SIMD3<Float>(0,-1,0),to:next)
        hands[i].simdOrientation=simd_quatf(angle:0,axis:SIMD3<Float>(0,1,0))
    }
    func aimSword(angle:Float,elevation:Float) {
        let direction=owner.simdConvertVector(SIMD3<Float>(sin(angle),elevation,-cos(angle)),to:elbows[1])
        hands[1].simdOrientation=simd_quatf(from:SIMD3<Float>(0,1,0),to:norm(direction,SIMD3<Float>(0,1,0)))
    }
    func pose(phase:Float,gait:Float,attack:Float?,side:Float,dodge:Float?,backward:Bool,guarding:Bool,reaction:Float,technique:EnemyTechnique = .slash,direction:SIMD2<Float> = SIMD2<Float>(0,1),dt:Float=0) {
        let mode:Int
        if attack != nil {
            switch technique {
            case .slash:mode=side>0 ? 1:2
            case .thrust:mode=3
            case .heavy:mode=4
            }
        } else if dodge != nil {mode=5}
        else if guarding {mode=6}
        else {mode=0}
        let nodes=poseNodes
        if poseMode<0 {poseMode=mode;blendElapsed=1}
        else if poseMode != mode {
            blendFrom=nodes.map{$0.simdOrientation}
            blendHeight=pelvis.position.y;blendElapsed=0;poseMode=mode
        }
        idleClock=(idleClock+max(0,dt)*2.1).truncatingRemainder(dividingBy:2 * Float.pi)
        var height:Float=0.98-0.055*gait+0.018*gait*cos(phase*2)
        var hipYaw:Float=0.09*gait*sin(phase),chestYaw:Float = -hipYaw*1.7
        var lean:Float = -0.10*gait,roll:Float=0.035*gait*sin(phase)
        var lf=walkFoot(0,phase:phase,gait:gait),rf=walkFoot(1,phase:phase,gait:gait)
        var left=SIMD3<Float>(-0.35,-0.06,-0.03-0.16*gait*sin(phase))
        var right=SIMD3<Float>(0.37,-0.025,-0.21+0.09*gait*sin(phase))
        var angle:Float=0.40,elevation:Float=0.27
        if mode==0 {
            let breathing=sin(idleClock)*(1-gait)
            height+=0.008*breathing
            lean+=0.016*breathing
            right.y+=0.012*breathing;left.y+=0.008*breathing
        }
        if let p=attack {
            let wind=smooth(p/0.30),swing=smooth((p-0.30)/0.31),recover=smooth((p-0.66)/0.34),weight=1-recover
            let yaw=(1.34*wind-2.52*swing)*side
            hipYaw = -yaw*0.22*weight;chestYaw = -yaw*0.50*weight
            lean = -0.17*sin(clamp((p-0.28)/0.48) * .pi)
            height=0.96-0.075*weight
            lf=(0.23*weight,0);rf=(-0.16*weight,0)
            let windHand=SIMD3<Float>(0.48,0.42,0.04)
            let strikeHand=SIMD3<Float>(-0.08,0.26,-0.43)
            let windHand2=SIMD3<Float>(-0.06,0.30,-0.38)
            let strikeHand2=SIMD3<Float>(0.49,0.22,-0.27)
            let startHand=side>0 ? windHand:windHand2,endHand=side>0 ? strikeHand:strikeHand2
            let readyHand=SIMD3<Float>(0.37,-0.025,-0.21)
            let hand=mixV(mixV(readyHand,startHand,wind),endHand,swing)
            right=mixV(hand,readyHand,recover)
            left=mixV(SIMD3<Float>(-0.45,0.06,0.04),SIMD3<Float>(-0.30,0.12,-0.22),swing)
            left=mixV(SIMD3<Float>(-0.35,-0.06,-0.03),left,wind*weight)
            angle=mix(0.40,(1.48-2.76*swing)*side,wind*weight)
            elevation=mix(0.27,mix(0.75,0.05,swing),wind*weight)
            if technique == .thrust {
                let draw=smooth(p/0.39),drive=smooth((p-0.39)/0.17),ret=smooth((p-0.65)/0.35)
                let load=draw*(1-ret)
                let start=SIMD3<Float>(0.43,0.12,0.17),end=SIMD3<Float>(0.18,0.22,-0.60)
                right=mixV(mixV(readyHand,start,draw),end,drive)
                right=mixV(right,readyHand,ret)
                left=mixV(SIMD3<Float>(-0.35,-0.06,-0.03),SIMD3<Float>(-0.33,0.10,-0.29),load)
                hipYaw = -0.22*load;chestYaw=0.21*load
                lean = -0.23*drive*(1-ret);height=0.98-0.09*load
                lf=(0.32*drive*(1-ret),0);rf=(-0.16*load,0)
                angle=mix(0.40,0.02,load);elevation=mix(0.27,0.015,load)
            } else if technique == .heavy {
                let raise=smooth(p/0.47),chop=smooth((p-0.47)/0.19),ret=smooth((p-0.73)/0.27)
                let load=raise*(1-ret)
                let high=SIMD3<Float>(0.27,0.94,0.05),low=SIMD3<Float>(0.10,0.04,-0.51)
                right=mixV(mixV(readyHand,high,raise),low,chop)
                right=mixV(right,readyHand,ret)
                left=mixV(SIMD3<Float>(-0.35,-0.06,-0.03),SIMD3<Float>(-0.20,0.45,-0.18),load)
                hipYaw=0.08*load;chestYaw = -0.10*load
                lean=(0.13*raise-0.42*chop)*(1-ret);height=0.98-0.14*chop*(1-ret)
                lf=(0.25*load,0);rf=(-0.19*load,0)
                angle=mix(0.40,0.10,load)
                elevation=mix(0.27,mix(3.2,-0.54,chop),load)
            }
        } else if let p=dodge {
            let prep=sin(clamp(p/0.18) * .pi/2)*(1-smooth((p-0.17)/0.15))
            let air=sin(clamp((p-0.18)/0.57) * .pi)
            let land=sin(clamp((p-0.69)/0.31) * .pi)
            height=0.98-0.20*prep-0.10*air-0.19*land
            let sign:Float=backward ? -1:1
            lean = -sign*(0.30*prep+0.36*air+0.12*land)
            hipYaw=0;chestYaw=0;roll=0
            lf=(sign*(0.18*prep+0.31*air+0.20*land),0.14*air)
            rf=(-sign*(0.17*prep+0.23*air+0.12*land),0.20*air)
            left=SIMD3<Float>(-0.33,0.07+0.17*air,0.04+0.17*air)
            right=SIMD3<Float>(0.36,0.02+0.12*air,-0.15)
            angle=0.8;elevation=0.40
        } else if guarding {
            height=0.90;lean = -0.12;hipYaw = -0.16;chestYaw=0.16
            lf=(0.19,0);rf=(-0.12,0)
            right=SIMD3<Float>(0.12,0.26,-0.44);left=SIMD3<Float>(-0.25,0.17,-0.42)
            angle = -1.02;elevation=1.2
        }
        var lateralLeft:Float=0,lateralRight:Float=0
        if attack==nil && dodge==nil {
            lateralLeft=lf.0*direction.x;lateralRight=rf.0*direction.x
            lf.0 *= direction.y;rf.0 *= direction.y
            // Prevent the feet from crossing during a lateral step.
            lateralLeft=min(0.12,lateralLeft);lateralRight=max(-0.12,lateralRight)
            lean *= direction.y;roll -= 0.11*direction.x*gait
            if guarding {
                // A shorter, lower, directional defensive gait.
                let a=walkFoot(0,phase:phase,gait:gait*0.6),b=walkFoot(1,phase:phase,gait:gait*0.6)
                lf=(0.12+a.0*direction.y,a.1);rf=(-0.10+b.0*direction.y,b.1)
                lateralLeft=min(0.10,a.0*direction.x);lateralRight=max(-0.10,b.0*direction.x)
            }
        }
        // Keep the planted ankle inside the reachable leg envelope instead of hovering.
        let reach=thigh+shin-0.009
        let leftDown=sqrt(max(0.04,reach*reach-lf.0*lf.0-lateralLeft*lateralLeft))
        let rightDown=sqrt(max(0.04,reach*reach-rf.0*rf.0-lateralRight*lateralRight))
        height=min(height,min(leftDown+0.13+lf.1,rightDown+0.13+rf.1))
        pelvis.position.y=height
        pelvis.eulerAngles=SCNVector3(0,hipYaw,0)
        torso.eulerAngles=SCNVector3(lean+0.28*reaction,chestYaw,roll+0.10*reaction)
        head.eulerAngles=SCNVector3(-lean*0.45,-chestYaw*0.3,0)
        leg(0,forward:lf.0,lift:lf.1,lateral:lateralLeft);leg(1,forward:rf.0,lift:rf.1,lateral:lateralRight)
        arm(0,target:left,pole:SIMD3<Float>(-1,-0.35,0.35))
        arm(1,target:right,pole:SIMD3<Float>(1,-0.35,0.35))
        aimSword(angle:angle,elevation:elevation)
        cape.update(dt:dt,gait:gait,turn:chestYaw,dodge:dodge,reaction:reaction)
        // Crossfade only when the action changes; the actual pose remains the collision pose.
        if blendFrom.count==nodes.count && blendElapsed<0.12 {
            blendElapsed=min(0.12,blendElapsed+max(0,dt))
            let t=smooth(blendElapsed/0.12)
            pelvis.position.y=mix(blendHeight,pelvis.position.y,t)
            for i in nodes.indices {
                nodes[i].simdOrientation=simd_slerp(blendFrom[i],nodes[i].simdOrientation,t)
            }
        }
    }
    func hurtSpheres()->[(SIMD3<Float>,Float)] {
        var a:[(SIMD3<Float>,Float)]=[]
        a.append((pelvis.simdConvertPosition(SIMD3<Float>(0,0.03,0),to:nil),0.24))
        a.append((torso.simdConvertPosition(SIMD3<Float>(0,0.25,0),to:nil),0.26))
        a.append((torso.simdConvertPosition(SIMD3<Float>(0,0.45,0),to:nil),0.30))
        a.append((head.simdWorldPosition,0.17))
        for i in 0..<2 {
            a.append((hips[i].simdConvertPosition(SIMD3<Float>(0,-0.19,0),to:nil),0.15))
            a.append((knees[i].simdConvertPosition(SIMD3<Float>(0,-0.18,0),to:nil),0.12))
            a.append((shoulders[i].simdConvertPosition(SIMD3<Float>(0,-0.12,0),to:nil),0.15))
            a.append((elbows[i].simdConvertPosition(SIMD3<Float>(0,-0.15,0),to:nil),0.11))
        }
        return a
    }
}


struct ArenaSpark {
    let node:SCNNode
    var velocity:SIMD3<Float>
    var life:Float
}

// A short world-space ribbon, derived directly from the animated blade.
final class BladeRibbon {
    let node=SCNNode()
    let material=SCNMaterial()
    var samples:[(a:SIMD3<Float>,b:SIMD3<Float>,age:Float)]=[]
    init(tint:UIColor) {
        material.lightingModel = .constant
        material.diffuse.contents=tint
        material.transparency=0.44
        material.blendMode = .add
        material.isDoubleSided=true
        material.writesToDepthBuffer=false
        node.renderingOrder=6;node.isHidden=true
    }
    func reset(){samples.removeAll();node.geometry=nil;node.isHidden=true}
    func update(pose:(SIMD3<Float>,SIMD3<Float>)?,dt:Float){
        if dt<=0{return}
        for i in samples.indices {samples[i].age+=dt}
        samples.removeAll{$0.age>0.13}
        if let p=pose {
            if let last=samples.last,simd_distance(last.b,p.1)>1.3 {samples.removeAll()}
            if samples.last.map({simd_distance($0.b,p.1)>0.025}) ?? true {
                samples.append((p.0+(p.1-p.0)*0.35,p.1,0))
            }
        }
        if samples.count>9 {samples.removeFirst(samples.count-9)}
        guard samples.count>=2 else {node.geometry=nil;node.isHidden=true;return}
        var vertices:[SCNVector3]=[],indices:[UInt16]=[]
        for (i,s) in samples.enumerated() {
            let fade=max(0.08,1-s.age/0.13)
            let inner=s.b+(s.a-s.b)*fade
            vertices.append(SCNVector3(inner.x,inner.y,inner.z))
            vertices.append(SCNVector3(s.b.x,s.b.y,s.b.z))
            if i>0 {
                let k=UInt16(i*2)
                indices.append(contentsOf:[k-2,k-1,k,k-1,k+1,k])
            }
        }
        let source=SCNGeometrySource(vertices:vertices)
        let element=SCNGeometryElement(indices:indices,primitiveType:.triangles)
        let geometry=SCNGeometry(sources:[source],elements:[element])
        geometry.materials=[material]
        node.geometry=geometry;node.isHidden=false
    }
}


// Three enemy attacks with individual anticipation, contact and recovery windows.
enum EnemyTechnique {
    case slash, thrust, heavy
    var duration:Float {
        switch self {case .slash:return 0.76;case .thrust:return 0.89;case .heavy:return 1.28}
    }
    var activeStart:Float {
        switch self {case .slash:return 0.37;case .thrust:return 0.45;case .heavy:return 0.52}
    }
    var activeEnd:Float {
        switch self {case .slash:return 0.70;case .thrust:return 0.65;case .heavy:return 0.73}
    }
    var recovery:Float {
        switch self {case .slash:return 0.50;case .thrust:return 0.60;case .heavy:return 0.92}
    }
    var damage:Float {
        switch self {case .slash:return 14;case .thrust:return 17;case .heavy:return 26}
    }
    var guardCost:Float {
        switch self {case .slash:return 8;case .thrust:return 13;case .heavy:return 32}
    }
    var chip:Float {
        switch self {case .slash:return 3;case .thrust:return 4;case .heavy:return 7}
    }
    var telegraph:String {
        switch self {case .slash:return "FENDENTE";case .thrust:return "AFFONDO";case .heavy:return "COLPO PESANTE"}
    }
    var color:UIColor {
        switch self {
        case .slash:return UIColor(red:1,green:0.48,blue:0.23,alpha:1)
        case .thrust:return UIColor(red:1,green:0.82,blue:0.28,alpha:1)
        case .heavy:return UIColor(red:1,green:0.24,blue:0.29,alpha:1)
        }
    }
}


// Native vector HUD, with delayed loss bars for readable combat feedback.
final class VitalPanel:UIView {
    let title:String,showStamina:Bool
    private var health:Float=100,lagHealth:Float=100,energy:Float=100
    init(title:String,showStamina:Bool) {
        self.title=title;self.showStamina=showStamina
        super.init(frame:.zero);isOpaque=false;backgroundColor = .clear
        isAccessibilityElement=true
    }
    required init?(coder:NSCoder){fatalError()}
    func refresh(health:Float,stamina:Float,dt:Float) {
        let h=max(0,min(100,health)),e=max(0,min(100,stamina))
        let old=lagHealth
        if h>lagHealth {lagHealth=h}
        else {lagHealth+=(h-lagHealth)*(1-exp(-max(0,dt)*4))}
        if abs(h-lagHealth)<0.05 {lagHealth=h}
        if abs(h-self.health)>0.01 || abs(e-energy)>0.01 || abs(old-lagHealth)>0.01 {
            self.health=h;energy=e
            accessibilityValue=showStamina ? "Vita \(Int(h)), stamina \(Int(e))":"Vita \(Int(h))"
            setNeedsDisplay()
        }
    }
    private func bar(_ rect:CGRect,value:Float,lag:Float,color:UIColor){
        let shape=UIBezierPath(roundedRect:rect,cornerRadius:rect.height*0.34)
        UIColor.black.withAlphaComponent(0.65).setFill();shape.fill()
        UIColor(white:1,alpha:0.18).setStroke();shape.lineWidth=0.8;shape.stroke()
        guard let ctx=UIGraphicsGetCurrentContext() else{return}
        ctx.saveGState();shape.addClip()
        let loss=CGRect(x:rect.minX,y:rect.minY,width:rect.width*CGFloat(lag/100),height:rect.height)
        UIColor(red:0.95,green:0.72,blue:0.30,alpha:0.85).setFill();UIRectFill(loss)
        let live=CGRect(x:rect.minX,y:rect.minY,width:rect.width*CGFloat(value/100),height:rect.height)
        color.setFill();UIRectFill(live)
        UIColor.white.withAlphaComponent(0.20).setFill()
        UIRectFill(CGRect(x:live.minX,y:live.minY,width:live.width,height:1.5))
        ctx.restoreGState()
    }
    override func draw(_ rect:CGRect){
        let panel=UIBezierPath(roundedRect:bounds.insetBy(dx:0.5,dy:0.5),cornerRadius:7)
        UIColor(red:0.025,green:0.04,blue:0.08,alpha:0.76).setFill();panel.fill()
        UIColor(red:0.85,green:0.69,blue:0.39,alpha:0.4).setStroke();panel.lineWidth=0.8;panel.stroke()
        let attrs:[NSAttributedString.Key:Any]=[.font:UIFont.systemFont(ofSize:10,weight:.heavy),.foregroundColor:UIColor(red:0.92,green:0.79,blue:0.55,alpha:1)]
        (title as NSString).draw(at:CGPoint(x:8,y:4),withAttributes:attrs)
        let text="\(Int(health.rounded())) / 100" as NSString
        let numbers:[NSAttributedString.Key:Any]=[.font:UIFont.monospacedDigitSystemFont(ofSize:10,weight:.semibold),.foregroundColor:UIColor.white]
        text.draw(at:CGPoint(x:bounds.width-text.size(withAttributes:numbers).width-8,y:4),withAttributes:numbers)
        bar(CGRect(x:8,y:19,width:max(1,bounds.width-16),height:showStamina ? 12:9),value:health,lag:lagHealth,color:showStamina ? UIColor(red:0.69,green:0.15,blue:0.24,alpha:1):UIColor(red:0.83,green:0.27,blue:0.22,alpha:1))
        if showStamina {
            bar(CGRect(x:8,y:40,width:max(1,bounds.width-16),height:10),value:energy,lag:energy,color:UIColor(red:0.24,green:0.73,blue:0.52,alpha:1))
            let st="STAMINA  \(Int(energy.rounded()))" as NSString
            let a:[NSAttributedString.Key:Any]=[.font:UIFont.systemFont(ofSize:8,weight:.bold),.foregroundColor:UIColor(white:0.88,alpha:1)]
            st.draw(at:CGPoint(x:8,y:51),withAttributes:a)
        }
    }
}
final class TargetMarker:UIView {
    override init(frame:CGRect){super.init(frame:frame);backgroundColor = .clear;isOpaque=false}
    required init?(coder:NSCoder){fatalError()}
    override func draw(_ rect:CGRect){
        let c=CGPoint(x:bounds.midX,y:bounds.midY),r:CGFloat=11
        let p=UIBezierPath()
        p.move(to:CGPoint(x:c.x,y:c.y-r));p.addLine(to:CGPoint(x:c.x+r,y:c.y));p.addLine(to:CGPoint(x:c.x,y:c.y+r));p.addLine(to:CGPoint(x:c.x-r,y:c.y));p.close()
        UIColor.black.withAlphaComponent(0.65).setStroke();p.lineWidth=4;p.stroke()
        UIColor(red:1,green:0.83,blue:0.43,alpha:0.95).setStroke();p.lineWidth=1.8;p.stroke()
        UIColor.white.withAlphaComponent(0.9).setFill()
        UIBezierPath(ovalIn:CGRect(x:c.x-2,y:c.y-2,width:4,height:4)).fill()
    }
}


// Static planar meshes, batched by material to avoid hundreds of separate floor nodes.
final class ArenaFloorMesh {
    private var vertices:[SCNVector3]=[]
    private var normals:[SCNVector3]=[]
    private var indices:[UInt16]=[]
    private func quad(_ a:SIMD2<Float>,_ b:SIMD2<Float>,_ c:SIMD2<Float>,_ d:SIMD2<Float>,y:Float) {
        guard vertices.count<=Int(UInt16.max)-4 else{return}
        let k=UInt16(vertices.count)
        for p in [a,b,c,d] {
            vertices.append(SCNVector3(p.x,y,p.y));normals.append(SCNVector3(0,1,0))
        }
        indices.append(contentsOf:[k,k+1,k+2,k,k+2,k+3])
    }
    func arc(inner:Float,outer:Float,from:Float,to:Float,y:Float,segments:Int) {
        guard inner>=0,outer>inner,to>from,segments>0 else{return}
        for i in 0..<segments {
            let a=from+(to-from)*Float(i)/Float(segments)
            let b=from+(to-from)*Float(i+1)/Float(segments)
            let p=SIMD2<Float>(cos(a),sin(a)),q=SIMD2<Float>(cos(b),sin(b))
            quad(p*inner,q*inner,q*outer,p*outer,y:y)
        }
    }
    func line(_ a:SIMD2<Float>,_ b:SIMD2<Float>,width:Float,y:Float) {
        let d=b-a,l=simd_length(d)
        guard l>0.00001,width>0 else{return}
        let n=SIMD2<Float>(-d.y,d.x)*(width/(2*l))
        quad(a-n,a+n,b+n,b-n,y:y)
    }
    func geometry(material:SCNMaterial)->SCNGeometry? {
        guard !vertices.isEmpty else{return nil}
        let positions=SCNGeometrySource(vertices:vertices)
        let normalSource=SCNGeometrySource(normals:normals)
        let triangles=SCNGeometryElement(indices:indices,primitiveType:.triangles)
        let g=SCNGeometry(sources:[positions,normalSource],elements:[triangles]);g.materials=[material]
        return g
    }
}


// Records are local to the device; no account, network or analytics required.
struct DuelStats {
    var elapsed:Float=0,damageTaken:Float=0,damageDealt:Float=0
    var swings=0,hits=0,finishers=0,dodges=0
    var perfectDodges=0,perfectParries=0,blocks=0,guardBreaks=0,ripostes=0,poiseBreaks=0
    var accuracy:Float {swings>0 ? min(1,Float(hits)/Float(swings)):0}
    func score(victory:Bool,health:Float)->Int {
        let survival=victory ? Int(max(0,min(100,health))*3):0
        let timeBonus=victory ? Int(max(0,240-elapsed*3)):0
        let defense=min(250,perfectParries*30+perfectDodges*25)
        let precision=Int(accuracy*180)
        let offense=Int(min(100,max(0,damageDealt))*2)
        return max(0,(victory ? 300:0)+survival+timeBonus+defense+precision+offense+min(60,finishers*20)+min(80,ripostes*20)+min(60,poiseBreaks*30)-guardBreaks*25)
    }
    func rank(victory:Bool,health:Float)->String {
        guard victory else{return "RANGO D"}
        let n=score(victory:victory,health:health)
        if n>=1050 && health>=65{return "RANGO S"}
        if n>=850{return "RANGO A"}
        if n>=650{return "RANGO B"}
        return "RANGO C"
    }
}


// Original offline sound design. PCM buffers are synthesized once, not during gameplay.
final class ArenaAudio {
    enum Cue:CaseIterable {case step,land,dash,slash,thrust,heavy,hit,block,parry,evade,victory,defeat}
    private var pool:[Cue:[AVAudioPlayer]]=[:]
    private var prepared=false
    private let muteKey="origin.audio.muted.v1"
    var muted:Bool {
        get {UserDefaults.standard.bool(forKey:muteKey)}
        set {UserDefaults.standard.set(newValue,forKey:muteKey);if newValue {stopEffects()}}
    }
    func prepare(){
        guard !prepared else{return}
        prepared=true
        // Ambient category respects the silent switch and does not interrupt other audio.
        do {
            try AVAudioSession.sharedInstance().setCategory(.ambient,mode:.default)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {return}
        for cue in Cue.allCases {
            let wave=Self.synthesize(cue)
            var voices:[AVAudioPlayer]=[]
            let count=cue == .step ? 4:2
            for _ in 0..<count {
                if let p=try? AVAudioPlayer(data:wave) {
                    p.prepareToPlay();voices.append(p)
                }
            }
            pool[cue]=voices
        }
    }
    func play(_ cue:Cue,volume:Float=1,pan:Float=0) {
        guard !muted,let voices=pool[cue],!voices.isEmpty else{return}
        let p=voices.first(where:{!$0.isPlaying}) ?? voices.min(by:{$0.duration-$0.currentTime<$1.duration-$1.currentTime})!
        if p.isPlaying {p.stop()}
        p.currentTime=0;p.volume=max(0,min(1,volume));p.pan=max(-1,min(1,pan));p.play()
    }
    func stopEffects(){
        for voices in pool.values {for p in voices {p.stop();p.currentTime=0}}
    }
    static func synthesize(_ cue:Cue)->Data {
        let rate=22050
        let duration:Double
        switch cue {
        case .step:duration=0.14
        case .land:duration=0.22
        case .dash:duration=0.30
        case .slash:duration=0.25
        case .thrust:duration=0.21
        case .heavy:duration=0.42
        case .hit:duration=0.24
        case .block:duration=0.39
        case .parry:duration=0.64
        case .evade:duration=0.33
        case .victory:duration=0.95
        case .defeat:duration=0.70
        }
        let count=Int(duration*Double(rate))
        var bytes=Data();bytes.reserveCapacity(44+count*2)
        func word(_ value:UInt32,_ size:Int) {
            for i in 0..<size {bytes.append(UInt8(truncatingIfNeeded:value >> (8*i)))}
        }
        func tag(_ s:String){bytes.append(contentsOf:s.utf8)}
        tag("RIFF");word(UInt32(36+count*2),4);tag("WAVE");tag("fmt ");word(16,4)
        word(1,2);word(1,2);word(UInt32(rate),4);word(UInt32(rate*2),4);word(2,2);word(16,2)
        tag("data");word(UInt32(count*2),4)
        let tau=2*Double.pi
        var seed:UInt32=0x6E27D18B,low=0.0,mid=0.0,phase=0.0
        func tone(_ f:Double,_ t:Double)->Double {sin(tau*f*t)}
        for i in 0..<count {
            let t=Double(i)/Double(rate),u=t/duration
            seed=1664525 &* seed &+ 1013904223
            let n=Double(seed >> 8)/8388607.5-1
            low+=0.12*(n-low);mid+=0.035*(n-mid)
            let high=n-low
            let ramp=min(1,t/0.006)*min(1,(duration-t)/0.025)
            var x:Double=0
            switch cue {
            case .step,.land:
                let f=cue == .land ? 72.0:105.0
                x=(0.50*tone(f,t)*exp(-t*28)+0.40*low*exp(-t*18)+0.13*high*exp(-t*42))
            case .dash,.slash,.thrust:
                let f=(cue == .dash ? 140.0:240.0)+(cue == .thrust ? 920:620)*u
                phase+=tau*f/Double(rate)
                let wind=pow(max(0,sin(Double.pi*u)),1.5)
                x=wind*(0.54*high+0.37*low+0.10*sin(phase))
            case .heavy:
                x=0.48*tone(57,t)*exp(-t*14)+0.34*mid*exp(-t*7)+0.20*high*exp(-t*27)
            case .hit:
                x=0.46*tone(95,t)*exp(-t*26)+0.40*low*exp(-t*18)+0.26*high*exp(-t*48)
            case .block,.parry:
                let a=cue == .parry ? 1050.0:670.0
                x=0.37*tone(a,t)*exp(-t*8)+0.24*tone(a*1.72,t)*exp(-t*13)+0.16*tone(a*2.39,t)*exp(-t*21)+0.19*high*exp(-t*40)
            case .evade:
                phase+=tau*(420+730*u)/Double(rate)
                x=(0.28*sin(phase)+0.16*high)*pow(max(0,sin(Double.pi*u)),2)
            case .victory:
                let notes:[Double]=[261.63,329.63,392.0,523.25]
                for (j,f) in notes.enumerated(){
                    let a=t-Double(j)*0.12
                    if a>=0 {x+=0.16*(tone(f,a)+0.23*tone(f*2,a))*min(1,a/0.025)*exp(-a*3.0)}
                }
            case .defeat:
                x=(0.24*tone(130.81,t)+0.19*tone(155.56,t)+0.12*tone(98,t))*exp(-t*4.4)
            }
            let sample=max(-0.9,min(0.9,x*ramp*0.78))
            let pcm=Int16((sample*32767).rounded())
            word(UInt32(UInt16(bitPattern:pcm)),2)
        }
        return bytes
    }
}


enum ArenaMode { case duel, dummy, defense }

// Optional visualization of the actual volumes used by the collision solver.
// Debug geometry is visual only, reused every frame, and unavailable in scored duels.
final class TrainingDebug {
    let root=SCNNode()
    private var playerNodes:[SCNNode]=[],enemyNodes:[SCNNode]=[]
    private let bladeNodes=[SCNNode(),SCNNode()]
    init(){
        root.isHidden=true
        for (i,node) in bladeNodes.enumerated(){
            let g=SCNCylinder(radius:0.035,height:1)
            g.materials=[makeMaterial(i==0 ? .yellow:.red)]
            node.geometry=g;root.addChildNode(node)
        }
    }
    private func makeMaterial(_ color:UIColor)->SCNMaterial{
        let m=SCNMaterial()
        m.lightingModel = .constant;m.diffuse.contents=color
        m.transparency=0.52;m.isDoubleSided=true;m.writesToDepthBuffer=false
        m.fillMode = .lines
        return m
    }
    private func spheres(_ data:[(SIMD3<Float>,Float)],nodes:[SCNNode],color:UIColor)->[SCNNode]{
        var output=nodes
        while output.count<data.count {
            let g=SCNSphere(radius:1);g.segmentCount=10;g.materials=[makeMaterial(color)]
            let n=SCNNode(geometry:g);n.renderingOrder=7;root.addChildNode(n);output.append(n)
        }
        for i in output.indices {
            let n=output[i];n.isHidden=i>=data.count
            if i<data.count {
                n.simdPosition=data[i].0
                let r=data[i].1;n.simdScale=SIMD3<Float>(r,r,r)
            }
        }
        return output
    }
    private func blade(_ node:SCNNode,_ segment:(SIMD3<Float>,SIMD3<Float>)){
        let d=segment.1-segment.0,len=simd_length(d)
        node.isHidden=len<0.0001
        if len>=0.0001 {
            node.simdPosition=(segment.0+segment.1)*0.5
            node.simdScale=SIMD3<Float>(1,len,1)
            node.simdOrientation=simd_quatf(from:SIMD3<Float>(0,1,0),to:d/len)
        }
    }
    func refresh(player:[(SIMD3<Float>,Float)],enemy:[(SIMD3<Float>,Float)],playerBlade:(SIMD3<Float>,SIMD3<Float>),enemyBlade:(SIMD3<Float>,SIMD3<Float>)){
        playerNodes=spheres(player,nodes:playerNodes,color:.cyan)
        enemyNodes=spheres(enemy,nodes:enemyNodes,color:.magenta)
        blade(bladeNodes[0],playerBlade);blade(bladeNodes[1],enemyBlade)
    }
}


// Original continuous cloth surface. The shoulder edge stays attached to the rig;
// the lower edge responds to acceleration, dodging and torso motion.
final class WovenCape {
    let node=SCNNode()
    private let material=SCNMaterial()
    private let rows=10,columns=7
    private var triangles:[UInt16]=[]
    private var time:Float=0,elapsed:Float=0,flow:Float=0,twist:Float=0
    private let length:Float
    init(color:UIColor,sentinel:Bool) {
        length=sentinel ? 0.84:1.04
        material.lightingModel = .physicallyBased
        material.diffuse.contents=color
        material.roughness.contents=0.93;material.isDoubleSided=true
        for y in 0..<rows-1 {
            for x in 0..<columns-1 {
                let a=UInt16(y*columns+x),b=a+1,c=a+UInt16(columns),d=c+1
                triangles.append(contentsOf:[a,c,b,b,c,d])
            }
        }
        node.name=sentinel ? "Sentinel mantle":"Wayfarer mantle"
        rebuild()
    }
    func setColor(_ value:UIColor){material.diffuse.contents=value}
    func update(dt:Float,gait:Float,turn:Float,dodge:Float?,reaction:Float) {
        let delta=max(0,min(0.05,dt))
        time=(time+delta).truncatingRemainder(dividingBy:120)
        let burst=dodge.map{max(0,sin($0 * .pi))} ?? 0
        let target=max(0,min(1,gait*0.64+burst*0.72+reaction*0.24))
        flow+=(target-flow)*(1-exp(-delta*8))
        twist+=(max(-0.65,min(0.65,turn))-twist)*(1-exp(-delta*7))
        elapsed+=delta
        if elapsed>=1.0/30 {elapsed=0;rebuild()}
    }
    private func rebuild() {
        var positions:[SIMD3<Float>]=[]
        for y in 0..<rows {
            let v=Float(y)/Float(rows-1)
            for x in 0..<columns {
                let u=Float(x)/Float(columns-1)*2-1
                let width:Float=0.245+0.13*v
                let wave=sin(u*8.6+time*3.1-v*4.4)*0.032*v
                let flare=0.10*v+flow*0.27*v*v
                let lift=flow*0.18*v*v
                let hem=0.08*abs(u)*v*v
                positions.append(SIMD3<Float>(u*width+twist*0.23*v*v,0.43-length*v+lift+hem,0.195+flare+wave+0.025*abs(u)))
            }
        }
        var normals=Array(repeating:SIMD3<Float>(0,0,0),count:positions.count)
        for k in stride(from:0,to:triangles.count,by:3) {
            let a=Int(triangles[k]),b=Int(triangles[k+1]),c=Int(triangles[k+2])
            let n=simd_cross(positions[b]-positions[a],positions[c]-positions[a])
            normals[a]+=n;normals[b]+=n;normals[c]+=n
        }
        let v=positions.map{SCNVector3($0.x,$0.y,$0.z)}
        let n=normals.map{p -> SCNVector3 in
            let q=simd_length_squared(p)>0.000001 ? simd_normalize(p):SIMD3<Float>(0,0,1)
            return SCNVector3(q.x,q.y,q.z)
        }
        let geometry=SCNGeometry(sources:[SCNGeometrySource(vertices:v),SCNGeometrySource(normals:n)],elements:[SCNGeometryElement(indices:triangles,primitiveType:.triangles)])
        geometry.materials=[material];node.geometry=geometry
    }
}

// Faceted sword with beveled edges and a continuous taper to the same collision tip.
enum ForgedBlade {
    static func mesh(width:Float)->SCNGeometry {
        let stations:[(Float,Float,Float)]=[(0.20,width*0.50,0.020),(0.38,width*0.49,0.022),(1.05,width*0.40,0.018),(1.24,width*0.32,0.014),(1.40,0.001,0.001)]
        var v:[SCNVector3]=[],n:[SCNVector3]=[],idx:[UInt16]=[]
        func point(_ station:(Float,Float,Float),_ side:Int)->SIMD3<Float>{
            let (y,w,d)=station
            switch side {
            case 0:return SIMD3<Float>(w,y,0)
            case 1:return SIMD3<Float>(0,y,d)
            case 2:return SIMD3<Float>(-w,y,0)
            default:return SIMD3<Float>(0,y,-d)
            }
        }
        for i in 0..<stations.count-1 {
            for k in 0..<4 {
                let a=point(stations[i],k),b=point(stations[i+1],k)
                let c=point(stations[i+1],(k+1)%4),d=point(stations[i],(k+1)%4)
                let cross=simd_cross(c-a,b-a)
                let normal=simd_length_squared(cross)>0.00000001 ? simd_normalize(cross):SIMD3<Float>(0,0,1)
                let start=UInt16(v.count)
                for p in [a,b,c,d] {v.append(SCNVector3(p.x,p.y,p.z));n.append(SCNVector3(normal.x,normal.y,normal.z))}
                idx.append(contentsOf:[start,start+2,start+1,start,start+3,start+2])
            }
        }
        return SCNGeometry(sources:[SCNGeometrySource(vertices:v),SCNGeometrySource(normals:n)],elements:[SCNGeometryElement(indices:idx,primitiveType:.triangles)])
    }
}


// A strictly local mastery journal. Progress is cosmetic; no combat-stat upgrades.
struct WayfarerJournal:Codable {
    private static let key="origin.wayfarer.journal.v1"
    static let allSeals=["first","untouched","precision","parry","riposte","poise","master","ten"]
    var xp=0,duels=0,wins=0,parries=0,ripostes=0
    var seals:[String]=[]
    static func threshold(_ level:Int)->Int {100+max(0,level-1)*50}
    var level:Int {
        var n=1,left=max(0,xp)
        while n<100 && left>=Self.threshold(n) {left-=Self.threshold(n);n+=1}
        return n
    }
    var xpInLevel:Int {
        var spent=0
        if level>1 {for n in 1..<level {spent+=Self.threshold(n)}}
        return max(0,min(nextLevelXP,xp-spent))
    }
    var nextLevelXP:Int {Self.threshold(level)}
    var title:String {
        if seals.contains("master") {return "Custode delle Ceneri"}
        if wins>=10 {return "Lama della Soglia"}
        if wins>=3 {return "Iniziato della Soglia"}
        return "Viandante"
    }
    static func sealName(_ id:String)->String {
        switch id {
        case "first":return "Prima scintilla"
        case "untouched":return "Intoccabile"
        case "precision":return "Lama precisa"
        case "parry":return "Ferro e tempismo"
        case "riposte":return "Risposta delle ceneri"
        case "poise":return "Spezzaequilibrio"
        case "master":return "Custode"
        case "ten":return "Perseveranza"
        default:return id
        }
    }
    static func load()->Self {
        guard let data=UserDefaults.standard.data(forKey:key),
              let saved=try? JSONDecoder().decode(Self.self,from:data) else{return Self()}
        return saved
    }
    func save(){
        if let data=try? JSONEncoder().encode(self){UserDefaults.standard.set(data,forKey:Self.key)}
    }
    mutating func record(stats:DuelStats,victory:Bool,health:Float,score:Int)->(xp:Int,newSeals:[String]){
        duels+=1
        if victory {wins+=1}
        parries+=stats.perfectParries;ripostes+=stats.ripostes
        var earned:[String]=[]
        func qualified(_ id:String,_ condition:Bool) {
            if condition && !seals.contains(id) && !earned.contains(id){earned.append(id)}
        }
        qualified("first",victory)
        qualified("untouched",victory && stats.damageTaken<0.01)
        qualified("precision",victory && stats.swings>=3 && stats.accuracy>=0.95)
        qualified("parry",parries>=10)
        qualified("riposte",ripostes>=5)
        qualified("poise",victory && stats.poiseBreaks>0)
        qualified("master",victory && stats.rank(victory:true,health:health)=="RANGO S")
        qualified("ten",wins>=10)
        seals.append(contentsOf:earned)
        let base=victory ? 65:15
        let reward=base+min(50,max(0,score)/25)+earned.count*30
        xp=min(1_000_000,max(0,xp)+reward)
        return (reward,earned)
    }
}


// Difficulty tiers share the same combat engine but keep separate local records.
// Unlocks require demonstrated mastery; no purchased or numerical player upgrades.
enum ArenaChallenge:String,CaseIterable {
    case standard,veteran,eclipse
    var title:String {
        switch self {case .standard:return "Soglia";case .veteran:return "Custode";case .eclipse:return "Eclissi"}
    }
    var description:String {
        switch self {
        case .standard:return "Il duello originale"
        case .veteran:return "Ritmo serrato, guardia sotto pressione"
        case .eclipse:return "Tempismo rigoroso, Sentinella implacabile"
        }
    }
    var requirement:String {
        switch self {
        case .standard:return "Disponibile"
        case .veteran:return "Si sblocca con 3 vittorie"
        case .eclipse:return "Richiede il sigillo Custode e una vittoria nella prova Custode"
        }
    }
    var recordKey:String {
        let base="origin.ashenThreshold.bestScore.v1"
        return self == .standard ? base:base+"."+rawValue
    }
    var tempo:Float {switch self {case .standard:return 1;case .veteran:return 1.18;case .eclipse:return 1.32}}
    var damageScale:Float {switch self {case .standard:return 1;case .veteran:return 1.20;case .eclipse:return 1.45}}
    var guardScale:Float {switch self {case .standard:return 1;case .veteran:return 1.12;case .eclipse:return 1.26}}
    var perfectGuardWindow:Float {switch self {case .standard:return 0.19;case .veteran:return 0.16;case .eclipse:return 0.13}}
    var phaseThreshold:Float {switch self {case .standard:return 45;case .veteran:return 55;case .eclipse:return 65}}
    var pressureThreshold:Float {switch self {case .standard:return 0.67;case .veteran:return 0.58;case .eclipse:return 0.48}}
    var poiseDelay:Float {switch self {case .standard:return 1.6;case .veteran:return 1.35;case .eclipse:return 1.1}}
    var poiseRegen:Float {switch self {case .standard:return 13;case .veteran:return 16;case .eclipse:return 20}}
    var breakDuration:Float {switch self {case .standard:return 1.65;case .veteran:return 1.42;case .eclipse:return 1.20}}
}


// Appearance-only rewards. All five palettes reuse the same rig and collision volumes.
enum WayfarerAttire:String,CaseIterable {
    case origin,ember,frost,obsidian,aurora
    var title:String {
        switch self {
        case .origin:return "Viandante"
        case .ember:return "Brace"
        case .frost:return "Brina"
        case .obsidian:return "Ossidiana"
        case .aurora:return "Aurora"
        }
    }
    var requiredSeal:String? {
        switch self {
        case .origin:return nil
        case .ember:return "first"
        case .frost:return "untouched"
        case .obsidian:return "poise"
        case .aurora:return "master"
        }
    }
    var requirement:String {
        guard let id=requiredSeal else{return "Disponibile"}
        return "Sigillo: "+WayfarerJournal.sealName(id)
    }
    func isUnlocked(in journal:WayfarerJournal)->Bool {
        guard let id=requiredSeal else{return true}
        return journal.seals.contains(id)
    }
    var cloth:UIColor {
        switch self {
        case .origin:return UIColor(red:0.12,green:0.23,blue:0.36,alpha:1)
        case .ember:return UIColor(red:0.42,green:0.12,blue:0.08,alpha:1)
        case .frost:return UIColor(red:0.20,green:0.38,blue:0.49,alpha:1)
        case .obsidian:return UIColor(red:0.12,green:0.09,blue:0.17,alpha:1)
        case .aurora:return UIColor(red:0.12,green:0.35,blue:0.30,alpha:1)
        }
    }
    var armor:UIColor {
        switch self {
        case .origin:return UIColor(red:0.39,green:0.47,blue:0.58,alpha:1)
        case .ember:return UIColor(red:0.29,green:0.22,blue:0.20,alpha:1)
        case .frost:return UIColor(red:0.68,green:0.77,blue:0.84,alpha:1)
        case .obsidian:return UIColor(red:0.15,green:0.16,blue:0.21,alpha:1)
        case .aurora:return UIColor(red:0.45,green:0.57,blue:0.52,alpha:1)
        }
    }
    var trim:UIColor {
        switch self {
        case .origin:return UIColor(red:0.83,green:0.64,blue:0.32,alpha:1)
        case .ember:return UIColor(red:0.86,green:0.43,blue:0.19,alpha:1)
        case .frost:return UIColor(red:0.70,green:0.91,blue:1,alpha:1)
        case .obsidian:return UIColor(red:0.61,green:0.43,blue:0.82,alpha:1)
        case .aurora:return UIColor(red:0.91,green:0.78,blue:0.44,alpha:1)
        }
    }
    var accent:UIColor {
        switch self {
        case .origin:return UIColor(red:0.45,green:0.80,blue:1,alpha:1)
        case .ember:return UIColor(red:1,green:0.49,blue:0.19,alpha:1)
        case .frost:return UIColor(red:0.61,green:0.93,blue:1,alpha:1)
        case .obsidian:return UIColor(red:0.76,green:0.48,blue:1,alpha:1)
        case .aurora:return UIColor(red:0.42,green:1,blue:0.71,alpha:1)
        }
    }
}
