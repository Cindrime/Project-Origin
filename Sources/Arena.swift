import UIKit
import SceneKit
import simd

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
    var legs:[SCNNode] = [], arms:[SCNNode] = [], foeLegs:[SCNNode] = []
    let hud = UILabel(), hint = UILabel()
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
    let dodgeDuration:Float = 0.38
    let dodgeDistance:Float = 2.85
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
        game.scene=scene;game.backgroundColor=UIColor(red:0.025,green:0.035,blue:0.09,alpha:1)
        game.antialiasingMode = .multisampling4X;game.preferredFramesPerSecond=60
        game.rendersContinuously=true
        scene.fogStartDistance=26;scene.fogEndDistance=65;scene.fogColor=game.backgroundColor
        buildWorld()
        legs=character(player,color:UIColor(red:0.12,green:0.21,blue:0.35,alpha:1),weapon:sword)
        foeLegs=character(enemy,color:UIColor(red:0.35,green:0.08,blue:0.12,alpha:1),weapon:foeSword)
        scene.rootNode.addChildNode(player);scene.rootNode.addChildNode(enemy)
        player.position=v(0,0,3);enemy.position=v(0,0,-3);enemy.eulerAngles.y = .pi
        camera.camera=SCNCamera();camera.camera?.fieldOfView=65;camera.camera?.zFar=100
        scene.rootNode.addChildNode(camera);game.pointOfView=camera;camera.position=v(0,5,11)
        camera.look(at:v(0,1,1))
        makeHUD()
        display=CADisplayLink(target:self,selector:#selector(tick(_:)));display?.add(to:.main,forMode:.common)
    }
    func buildWorld() {
        let root=scene.rootNode
        _=light(.ambient,v(0,0,0),UIColor(red:0.55,green:0.62,blue:0.85,alpha:1),380)
        let moon=light(.directional,v(-8,15,4),UIColor(red:0.65,green:0.78,blue:1,alpha:1),1400)
        moon.eulerAngles=v(-0.9,-0.5,0);moon.light?.castsShadow=true;moon.light?.shadowRadius=4
        _=light(.omni,v(0,6,-5),UIColor(red:1,green:0.65,blue:0.35,alpha:1),900)
        _=part(SCNCylinder(radius:12,height:0.7),root,v(0,-0.35,0),UIColor(red:0.24,green:0.27,blue:0.34,alpha:1))
        for r in [3.0,6.0,9.0,11.5] {
            _=part(SCNTorus(ringRadius:r,pipeRadius:0.025),root,v(0,0.015,0),gold,0.7)
        }
        for i in 0..<24 {
            let a=Float(i)*2 * .pi / 24
            let x=cos(a), z=sin(a)
            let slab=part(SCNBox(width:0.05,height:0.025,length:11.5,chamferRadius:0),root,v(x*5.8,0.01,z*5.8),UIColor(white:0.38,alpha:1))
            slab.eulerAngles.y = .pi/2-a
            let col=SCNNode();col.position=v(x*12,0,z*12);root.addChildNode(col)
            _=part(SCNCylinder(radius:0.48,height:4.7),col,v(0,2.35,0),UIColor(white:0.52,alpha:1))
            for y:Float in [0.2,0.55,4.55,4.9] { _=part(SCNCylinder(radius:0.68,height:0.24),col,v(0,y,0),steel,0.4) }
            if i%3==0 {
                _=part(SCNCylinder(radius:0.26,height:0.85),root,v(x*10.4,0.43,z*10.4),gold,0.65)
                _=part(SCNSphere(radius:0.23),root,v(x*10.4,1.05,z*10.4),UIColor(red:1,green:0.55,blue:0.18,alpha:1),0,true)
            }
        }
        for i in 0..<140 {
            let a=Float(i)*2.39996;let r:Float=38
            let y=Float(5+(i*17)%30)
            _=part(SCNSphere(radius:CGFloat(0.035+Double(i%3)*0.018)),root,v(cos(a)*r,y,sin(a)*r),UIColor(white:0.85,alpha:1),0,true)
        }
        _=part(SCNSphere(radius:3.3),root,v(-20,17,-34),UIColor(red:0.75,green:0.81,blue:1,alpha:1),0,true)
    }
    func character(_ p:SCNNode,color:UIColor,weapon:SCNNode)->[SCNNode] {
        let skin=UIColor(red:0.72,green:0.52,blue:0.37,alpha:1)
        _=part(SCNBox(width:0.68,height:0.76,length:0.39,chamferRadius:0.15),p,v(0,1.35,0),color,0.35)
        _=part(SCNBox(width:0.52,height:0.29,length:0.36,chamferRadius:0.08),p,v(0,0.91,0),steel,0.65)
        _=part(SCNSphere(radius:0.25),p,v(0,1.99,0),skin)
        _=part(SCNSphere(radius:0.265),p,v(0,2.10,0),UIColor(white:0.13,alpha:1),0.4)
        _=part(SCNBox(width:0.25,height:0.08,length:0.03,chamferRadius:0.01),p,v(0,2.01,-0.235),steel,0.8)
        _=part(SCNBox(width:0.15,height:0.37,length:0.035,chamferRadius:0.025),p,v(0,1.43,-0.21),gold,0.7)
        var limbs:[SCNNode]=[]
        for side:Float in [-1,1] {
            let leg=SCNNode();leg.position=v(side*0.19,0.89,0);p.addChildNode(leg)
            _=part(SCNCapsule(capRadius:0.13,height:0.62),leg,v(0,-0.27,0),color)
            _=part(SCNBox(width:0.28,height:0.25,length:0.38,chamferRadius:0.05),leg,v(0,-0.73,-0.06),steel,0.6)
            limbs.append(leg)
            let arm=SCNNode();arm.position=v(side*0.43,1.63,0);p.addChildNode(arm)
            _=part(SCNSphere(radius:0.22),arm,v(0,0,0),steel,0.7)
            _=part(SCNCapsule(capRadius:0.11,height:0.61),arm,v(0,-0.35,0),color,0.3)
            _=part(SCNSphere(radius:0.13),arm,v(0,-0.68,0),steel,0.6)
            if side==1 {
                arm.addChildNode(weapon);weapon.position=v(0,-0.67,0)
                _=part(SCNBox(width:0.12,height:1.04,length:0.045,chamferRadius:0.015),weapon,v(0,0.72,0),UIColor(white:0.83,alpha:1),0.9)
                _=part(SCNPyramid(width:0.12,height:0.19,length:0.045),weapon,v(0,1.31,0),steel,0.8)
                _=part(SCNBox(width:0.38,height:0.09,length:0.12,chamferRadius:0.03),weapon,v(0,0.21,0),gold,0.8)
                weapon.eulerAngles.x = -1.25
            }
            limbs.append(arm)
        }
        return limbs
    }
    func makeHUD() {
        hud.textColor = .white;hud.font = .monospacedSystemFont(ofSize:16,weight:.semibold);hud.numberOfLines=2
        hud.backgroundColor=UIColor.black.withAlphaComponent(0.55);hud.layer.cornerRadius=9;hud.clipsToBounds=true
        hud.translatesAutoresizingMaskIntoConstraints=false;view.addSubview(hud)
        hint.text="ORIGIN  /  ARENA";hint.textColor=gold;hint.font = .systemFont(ofSize:17,weight:.bold);hint.textAlignment = .center
        hint.translatesAutoresizingMaskIntoConstraints=false;view.addSubview(hint)
        let stick=Joystick();stick.translatesAutoresizingMaskIntoConstraints=false;view.addSubview(stick)
        stick.changed={[weak self] p in self?.joystick=p}
        let attack=CombatButton(kind:0), dodge=CombatButton(kind:1), block=CombatButton(kind:2)
        let reset=button("↻",#selector(resetPressed))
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
            hud.leadingAnchor.constraint(equalTo:safe.leadingAnchor,constant:12),hud.topAnchor.constraint(equalTo:safe.topAnchor,constant:8),hud.widthAnchor.constraint(equalToConstant:275),hud.heightAnchor.constraint(equalToConstant:54),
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
    @objc func look(_ g:UIPanGestureRecognizer) { cameraYaw -= Float(g.translation(in:game).x)*0.007;g.setTranslation(.zero,in:game) }
    @objc func attackPressed(){
        guard !ended && dodgeTime<=0 && !guardHeld else{return}
        if attackTime>0 { if attackTime<0.24 {attackBuffered=true};return }
        guard stamina>=15 else{return}
        let ex=enemy.position.x-player.position.x, ez=enemy.position.z-player.position.z
        if hypot(ex,ez)<3.7 { heading=atan2(-ex,-ez) }
        attackHeading=heading;attackTime=0.60;stamina-=15;hitDone=false;playerBlade=nil
        feedback.impactOccurred()
    }
    @objc func dodgePressed(){
        guard !ended && stamina>=22 && dodgeTime<=0 else{return}
        attackTime=0;attackBuffered=false;guardHeld=false;playerBlade=nil
        let jx=Float(joystick.x),jy=Float(joystick.y),m=hypot(jx,jy)
        dodgeBackward=m<=0.10
        if m>0.10 {
            dodgeX=(jx*cos(cameraYaw)+jy*sin(cameraYaw))/m
            dodgeZ=(-jx*sin(cameraYaw)+jy*cos(cameraYaw))/m
            heading=atan2(-dodgeX,-dodgeZ)
        } else {dodgeX=sin(heading);dodgeZ=cos(heading)}
        vx=0;vz=0;dodgeElapsed=0;dodgeTime=dodgeDuration
        invulnerable=0;stamina-=22;feedback.impactOccurred()
    }
    @objc func guardOn(){if !ended && stamina>=8 && dodgeTime<=0 && attackTime<=0 {guardHeld=true;feedback.impactOccurred()}}
    @objc func guardOff(){guardHeld=false}
    @objc func resetPressed(){hp=100;foeHP=100;stamina=100;ended=false;attackTime=0;dodgeTime=0;enemyAttack=1.5;invulnerable=0;player.position=v(0,0,3);enemy.position=v(0,0,-3);player.opacity=1;enemy.opacity=1;player.eulerAngles=v(0,0,0);enemy.eulerAngles=v(0,.pi,0);heading=0;vx=0;vz=0;stride=0;guardHeld=false;attackBuffered=false;combo=0;dodgeElapsed=0;enemySwinging=false;enemyHitDone=false;enemyHeading = .pi;playerBlade=nil;enemyBlade=nil;player.removeAllActions();enemy.removeAllActions();hint.text="ORIGIN  /  ARENA"}
    func distance()->Float { hypot(player.position.x-enemy.position.x,player.position.z-enemy.position.z) }
    func animate(_ limbs:[SCNNode],_ amount:Float,_ t:Float) {
        guard limbs.count==4 else{return}
        limbs[0].eulerAngles.x=sin(t)*amount;limbs[2].eulerAngles.x = -sin(t)*amount
        limbs[1].eulerAngles.x = -sin(t)*amount*0.55;limbs[3].eulerAngles.x=sin(t)*amount*0.55
    }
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
    func aimBlade(_ weapon:SCNNode, owner:SCNNode, angle:Float, elevation:Float=0.12) {
        guard let parent=weapon.parent else{return}
        let local=owner.convertVector(v(sin(angle),elevation,-cos(angle)),to:parent)
        let d=SIMD3<Float>(local.x,local.y,local.z)
        if simd_length_squared(d)>0.00001 {
            weapon.simdOrientation=simd_quatf(from:SIMD3<Float>(0,1,0),to:simd_normalize(d))
        }
    }
    func bladePose(_ weapon:SCNNode)->(SIMD3<Float>,SIMD3<Float>) {
        let a=weapon.convertPosition(v(0,0.25,0),to:nil)
        let b=weapon.convertPosition(v(0,1.40,0),to:nil)
        return (SIMD3<Float>(a.x,a.y,a.z),SIMD3<Float>(b.x,b.y,b.z))
    }
    func bladeHits(_ current:(SIMD3<Float>,SIMD3<Float>), previous:(SIMD3<Float>,SIMD3<Float>)?, target:SCNNode)->Bool {
        let old=previous ?? current
        let travel=max(simd_distance(old.0,current.0),simd_distance(old.1,current.1))
        let steps=min(32,max(1,Int(ceil(travel/0.055))))
        let p=target.position
        for i in 0...steps {
            let t=Float(i)/Float(steps)
            let a=old.0+(current.0-old.0)*t,b=old.1+(current.1-old.1)*t,d=b-a
            for y:Float in [0.35,0.68,1.01,1.34,1.67,1.99] {
                let c=SIMD3<Float>(p.x,p.y+y,p.z)
                let u=max(0,min(1,simd_dot(c-a,d)/max(0.000001,simd_length_squared(d))))
                let radius:Float=y>1.8 ? 0.30:0.43
                if simd_length_squared(c-(a+d*u))<=radius*radius{return true}
            }
        }
        return false
    }
    func dashCurve(_ t:Float)->Float {let p=max(0,min(1,t));return 1-pow(1-p,2.1)}
    @objc func tick(_ link:CADisplayLink) {
        let dt=Float(previous==0 ? 1.0/60 : min(0.05,link.timestamp-previous));previous=link.timestamp
        if !ended {
            let jx=Float(joystick.x), jy=Float(joystick.y)
            let mag=min(1,hypot(jx,jy))
            let input:Float=mag>0.10 ? (mag-0.10)/0.90:0
            let ux=mag>0.10 ? jx/mag*input:0, uy=mag>0.10 ? jy/mag*input:0
            let dx=ux*cos(cameraYaw)+uy*sin(cameraYaw),dz = -ux*sin(cameraYaw)+uy*cos(cameraYaw)
            if attackTime>0 {heading=attackHeading}
            else if dodgeTime<=0 && input>0 {heading=atan2(-dx,-dz)}
            var turn=heading-player.eulerAngles.y
            turn=atan2(sin(turn),cos(turn));player.eulerAngles.y += turn*(1-exp(-dt*(attackTime>0 ? 23:12)))
            let speed:Float=guardHeld ? 1.45 : (attackTime>0 ? 0.75:3.8)
            let blend:Float=1-exp(-dt*(input>0 ? 11:15))
            vx+=(dx*speed-vx)*blend;vz+=(dz*speed-vz)*blend
            let dodging=dodgeTime>0
            if dodging {
                let old=dodgeElapsed/dodgeDuration
                dodgeElapsed=min(dodgeDuration,dodgeElapsed+dt)
                let p=dodgeElapsed/dodgeDuration,arc=sin(p * .pi)
                let delta=(dashCurve(p)-dashCurve(old))*dodgeDistance
                moveBody(player,dx:dodgeX*delta,dz:dodgeZ*delta,other:enemy)
                dodgeTime=max(0,dodgeDuration-dodgeElapsed);vx=0;vz=0;stride=0
                player.position.y=0.48*arc
                player.eulerAngles.x=(dodgeBackward ? -0.28:0.34)*arc
                player.eulerAngles.z=0.10*arc
                legs[0].eulerAngles.x=0.65*arc;legs[2].eulerAngles.x = -0.85*arc
                legs[1].eulerAngles.x = -0.4*arc;legs[3].eulerAngles.x=0.65*arc
                invulnerable=(p>=0.06 && p<=0.68) ? 0.1:0
                if dodgeTime<=0 {player.position.y=0;player.eulerAngles.x=0;player.eulerAngles.z=0}
            } else {
                if attackTime>0 && attackTime<0.39 && attackTime>0.25 {
                    moveBody(player,dx:-sin(attackHeading)*dt*1.6,dz:-cos(attackHeading)*dt*1.6,other:enemy)
                }
                moveBody(player,dx:vx*dt,dz:vz*dt,other:enemy)
                let actual=min(1,hypot(vx,vz)/3.8)
                stride+=(actual-stride)*(1-exp(-dt*12))
                phase+=dt*(2+stride*9);animate(legs,stride*0.72,phase)
                player.position.y=0.045*stride*(1-cos(phase*2))
                player.eulerAngles.x *= exp(-dt*14);player.eulerAngles.z *= exp(-dt*14)
                invulnerable=max(0,invulnerable-dt)
            }
            stamina=min(100,stamina+dt*(guardHeld ? 6:19))
            let ex=player.position.x-enemy.position.x,ez=player.position.z-enemy.position.z
            let dist=max(0.01,hypot(ex,ez))
            if !enemySwinging {
                enemyHeading=atan2(-ex,-ez);enemy.eulerAngles.y=enemyHeading
                if dist>1.48 {
                    moveBody(enemy,dx:ex/dist*dt*1.65,dz:ez/dist*dt*1.65,other:player)
                    animate(foeLegs,0.65,phase*0.75)
                } else {animate(foeLegs,0,phase)}
            } else {animate(foeLegs,0,phase)}
            if attackTime>0 {
                attackTime=max(0,attackTime-dt)
                let progress=1-attackTime/0.60,side:Float=combo%2==0 ? 1:-1
                let envelope=1-smooth((progress-0.64)/0.36)
                let angle=side*(-1.16*smooth(progress/0.24)+2.32*smooth((progress-0.24)/0.38))*envelope
                legs[3].eulerAngles=v(1.05*envelope,angle*0.52,0.22*envelope)
                aimBlade(sword,owner:player,angle:angle)
                let blade=bladePose(sword)
                if progress>=0.30 && progress<=0.73 && !hitDone && bladeHits(blade,previous:playerBlade,target:enemy) {
                    hitDone=true;foeHP=max(0,foeHP-22);flash(enemy);feedback.impactOccurred()
                    let ax=enemy.position.x-player.position.x,az=enemy.position.z-player.position.z
                    let d=max(0.01,hypot(ax,az))
                    moveBody(enemy,dx:ax/d*0.28,dz:az/d*0.28,other:player)
                }
                playerBlade=blade
                if attackTime<=0 {
                    playerBlade=nil;combo=(combo+1)%2
                    if attackBuffered {attackBuffered=false;attackPressed()}
                }
            } else {
                playerBlade=nil;legs[3].eulerAngles.y=0;legs[3].eulerAngles.z=0
                if guardHeld {
                    legs[3].eulerAngles=v(1.05,0.25,-0.5)
                    aimBlade(sword,owner:player,angle:-1.25,elevation:0.75)
                } else {aimBlade(sword,owner:player,angle:0.24,elevation:dodging ? 0.40:0.17)}
            }
            if !enemySwinging {
                if dist<2.10 {enemyAttack-=dt}
                else {enemyAttack=min(1.65,enemyAttack+dt)}
                if enemyAttack<=0.58 {enemySwinging=true;enemyHitDone=false;enemyBlade=nil;enemyAttack=0.58}
            }
            if enemySwinging && foeHP>0 {
                enemyAttack=max(0,enemyAttack-dt)
                let p=1-enemyAttack/0.58
                let angle:Float = -1.20+2.40*smooth((p-0.26)/0.40)
                enemy.eulerAngles.y=enemyHeading
                foeLegs[3].eulerAngles=v(1.02*(1-smooth((p-0.72)/0.28)),angle*0.52,0.22)
                aimBlade(foeSword,owner:enemy,angle:angle)
                let blade=bladePose(foeSword)
                if p>=0.31 && p<=0.74 && !enemyHitDone && bladeHits(blade,previous:enemyBlade,target:player) {
                    enemyHitDone=true
                    if invulnerable<=0 {
                        let dx=enemy.position.x-player.position.x,dz=enemy.position.z-player.position.z
                        let facing=(-sin(player.eulerAngles.y)*dx-cos(player.eulerAngles.y)*dz)/max(0.01,hypot(dx,dz))
                        let blocked=guardHeld && stamina>=8 && facing>0.35
                        hp=max(0,hp-(blocked ? 3:14))
                        if blocked {stamina-=8};flash(player)
                    }
                }
                enemyBlade=blade
                if enemyAttack<=0 {enemySwinging=false;enemyAttack=1.65;enemyBlade=nil}
            } else {
                foeLegs[3].eulerAngles.y=0;foeLegs[3].eulerAngles.z=0
                aimBlade(foeSword,owner:enemy,angle:0.24)
            }
            if hp<=0 || foeHP<=0 {ended=true;hint.text=foeHP<=0 ? "VITTORIA — ↻ per riprovare":"SCONFITTA — ↻ per riprovare";let dead=foeHP<=0 ? enemy:player;dead.runAction(.rotateTo(x:CGFloat.pi/2,y:CGFloat(dead.eulerAngles.y),z:0,duration:0.4))}
        }
        let desired=v(player.position.x+sin(cameraYaw)*7,4.6,player.position.z+cos(cameraYaw)*7)
        let k=min(1,dt*6);camera.position.x+=(desired.x-camera.position.x)*k;camera.position.y+=(desired.y-camera.position.y)*k;camera.position.z+=(desired.z-camera.position.z)*k
        camera.look(at:v(player.position.x,1.15,player.position.z))
        attackButton?.refresh(attackTime/0.60,ready:!ended && stamina>=15 && dodgeTime<=0 && !guardHeld,active:attackTime>0)
        dodgeButton?.refresh(dodgeTime/dodgeDuration,ready:!ended && stamina>=22,active:dodgeTime>0)
        guardButton?.refresh(0,ready:!ended && stamina>=8 && dodgeTime<=0 && attackTime<=0,active:guardHeld)
        hud.text=" VITA \(Int(hp))  |  ENERGIA \(Int(stamina))\n NEMICO \(Int(foeHP))"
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
