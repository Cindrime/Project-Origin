import UIKit
import SceneKit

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
    var combo = 0, attackBuffered = false
    var attackButton:UIButton?, dodgeButton:UIButton?, guardButton:UIButton?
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
                weapon.eulerAngles.x = 1.25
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
        let attack=button("ATTACCO",#selector(attackPressed)), dodge=button("SCHIVA",#selector(dodgePressed)), block=button("PARA",nil), reset=button("↻",#selector(resetPressed))
        attackButton=attack;dodgeButton=dodge;guardButton=block
        styleCombat(attack, symbol:"sword", tint:UIColor(red:0.91,green:0.68,blue:0.30,alpha:1), diameter:88)
        styleCombat(dodge, symbol:"figure.run", tint:UIColor(red:0.48,green:0.77,blue:1,alpha:1), diameter:66)
        styleCombat(block, symbol:"shield.fill", tint:UIColor(red:0.73,green:0.65,blue:1,alpha:1), diameter:66)
        attack.addTarget(self,action:#selector(attackPressed),for:.touchDown)
        attack.removeTarget(self,action:#selector(attackPressed),for:.touchUpInside)
        dodge.addTarget(self,action:#selector(dodgePressed),for:.touchDown)
        dodge.removeTarget(self,action:#selector(dodgePressed),for:.touchUpInside)
        feedback.prepare()
        block.addTarget(self,action:#selector(guardOn),for:.touchDown)
        block.addTarget(self,action:#selector(guardOff),for:[.touchUpInside,.touchUpOutside,.touchCancel])
        let safe=view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            hud.leadingAnchor.constraint(equalTo:safe.leadingAnchor,constant:12),hud.topAnchor.constraint(equalTo:safe.topAnchor,constant:8),hud.widthAnchor.constraint(equalToConstant:275),hud.heightAnchor.constraint(equalToConstant:54),
            hint.centerXAnchor.constraint(equalTo:safe.centerXAnchor),hint.topAnchor.constraint(equalTo:safe.topAnchor,constant:12),
            stick.leadingAnchor.constraint(equalTo:safe.leadingAnchor,constant:20),stick.bottomAnchor.constraint(equalTo:safe.bottomAnchor,constant:-14),stick.widthAnchor.constraint(equalToConstant:130),stick.heightAnchor.constraint(equalToConstant:130),
            attack.trailingAnchor.constraint(equalTo:safe.trailingAnchor,constant:-18),attack.bottomAnchor.constraint(equalTo:safe.bottomAnchor,constant:-27),attack.widthAnchor.constraint(equalToConstant:88),attack.heightAnchor.constraint(equalToConstant:88),
            dodge.trailingAnchor.constraint(equalTo:attack.leadingAnchor,constant:-12),dodge.bottomAnchor.constraint(equalTo:attack.bottomAnchor,constant:4),dodge.widthAnchor.constraint(equalToConstant:66),dodge.heightAnchor.constraint(equalToConstant:66),
            block.centerXAnchor.constraint(equalTo:attack.centerXAnchor),block.bottomAnchor.constraint(equalTo:attack.topAnchor,constant:-11),block.widthAnchor.constraint(equalToConstant:66),block.heightAnchor.constraint(equalToConstant:66),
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
    func styleCombat(_ b:UIButton,symbol:String,tint:UIColor,diameter:CGFloat) {
        var config=UIButton.Configuration.plain()
        config.title=b.title(for:.normal)
        config.image=UIImage(systemName:symbol,withConfiguration:UIImage.SymbolConfiguration(pointSize:diameter>80 ? 27:22,weight:.semibold)) ?? UIImage(systemName:"bolt.fill")
        config.imagePlacement = .top;config.imagePadding=4
        config.baseForegroundColor=tint
        config.contentInsets=NSDirectionalEdgeInsets(top:5,leading:3,bottom:5,trailing:3)
        config.titleTextAttributesTransformer=UIConfigurationTextAttributesTransformer { incoming in
            var out=incoming;out.font = .systemFont(ofSize:diameter>80 ? 11:10,weight:.heavy);return out
        }
        b.configuration=config
        b.layer.cornerRadius=diameter/2;b.layer.borderWidth=1.6;b.layer.borderColor=tint.withAlphaComponent(0.85).cgColor
        b.backgroundColor=UIColor(red:0.045,green:0.065,blue:0.13,alpha:0.92)
        b.layer.shadowColor=tint.cgColor;b.layer.shadowOpacity=0.25;b.layer.shadowRadius=9;b.layer.shadowOffset = .zero
        b.configurationUpdateHandler={ button in
            UIView.animate(withDuration:0.10){button.transform=button.isHighlighted ? CGAffineTransform(scaleX:0.91,y:0.91):.identity
                button.backgroundColor=button.isHighlighted ? tint.withAlphaComponent(0.35):UIColor(red:0.045,green:0.065,blue:0.13,alpha:0.92)
            }
        }
    }
    @objc func look(_ g:UIPanGestureRecognizer) { cameraYaw -= Float(g.translation(in:game).x)*0.007;g.setTranslation(.zero,in:game) }
    @objc func attackPressed(){
        guard !ended && dodgeTime<=0 && !guardHeld else{return}
        if attackTime>0 { if attackTime<0.24 {attackBuffered=true};return }
        guard stamina>=15 else{return}
        let ex=enemy.position.x-player.position.x, ez=enemy.position.z-player.position.z
        if hypot(ex,ez)<3.7 { heading=atan2(-ex,-ez) }
        attackHeading=heading;attackTime=0.60;stamina-=15;hitDone=false
        feedback.impactOccurred()
    }
    @objc func dodgePressed(){
        guard !ended && stamina>=22 && dodgeTime<=0 else{return}
        attackTime=0;attackBuffered=false;guardHeld=false
        let speed=hypot(vx,vz)
        dodgeX=speed>0.15 ? vx/speed : -sin(heading)
        dodgeZ=speed>0.15 ? vz/speed : -cos(heading)
        heading=atan2(-dodgeX,-dodgeZ)
        dodgeTime=0.34;invulnerable=0.42;stamina-=22;feedback.impactOccurred()
    }
    @objc func guardOn(){if !ended && dodgeTime<=0 && attackTime<=0 {guardHeld=true;feedback.impactOccurred()}}
    @objc func guardOff(){guardHeld=false}
    @objc func resetPressed(){hp=100;foeHP=100;stamina=100;ended=false;attackTime=0;dodgeTime=0;enemyAttack=1.5;invulnerable=0;player.position=v(0,0,3);enemy.position=v(0,0,-3);player.opacity=1;enemy.opacity=1;player.eulerAngles=v(0,0,0);enemy.eulerAngles=v(0,.pi,0);heading=0;vx=0;vz=0;stride=0;guardHeld=false;attackBuffered=false;combo=0;player.removeAllActions();enemy.removeAllActions();hint.text="ORIGIN  /  ARENA"}
    func distance()->Float { hypot(player.position.x-enemy.position.x,player.position.z-enemy.position.z) }
    func animate(_ limbs:[SCNNode],_ amount:Float,_ t:Float) {
        guard limbs.count==4 else{return}
        limbs[0].eulerAngles.x=sin(t)*amount;limbs[2].eulerAngles.x = -sin(t)*amount
        limbs[1].eulerAngles.x = -sin(t)*amount*0.55;limbs[3].eulerAngles.x=sin(t)*amount*0.55
    }
    func clamp(_ n:SCNNode){let r=hypot(n.position.x,n.position.z);if r>10.9{n.position.x *= 10.9/r;n.position.z *= 10.9/r}}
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
            if dodgeTime>0 {
                let p=max(0,dodgeTime/0.34)
                let burst:Float=4+7*sin(p * .pi)
                player.position.x += dodgeX*dt*burst;player.position.z += dodgeZ*dt*burst
                dodgeTime=max(0,dodgeTime-dt);vx=0;vz=0
            } else {
                if attackTime>0 && attackTime<0.39 && attackTime>0.25 {
                    player.position.x -= sin(attackHeading)*dt*1.6
                    player.position.z -= cos(attackHeading)*dt*1.6
                }
                player.position.x += vx*dt;player.position.z += vz*dt
            }
            clamp(player)
            let actual=min(1,hypot(vx,vz)/3.8)
            stride+=(actual-stride)*(1-exp(-dt*12))
            phase+=dt*(2+stride*9)
            animate(legs,stride*0.72,phase)
            player.position.y=0.045*stride*(1-cos(phase*2))
            if dodgeTime>0 {player.eulerAngles.x = -0.22*sin(dodgeTime/0.34 * .pi)}
            else {player.eulerAngles.x *= exp(-dt*14)}
            invulnerable=max(0,invulnerable-dt)
            stamina=min(100,stamina+dt*(guardHeld ? 6:19))
            let ex=player.position.x-enemy.position.x,ez=player.position.z-enemy.position.z
            let dist=max(0.01,hypot(ex,ez))
            enemy.eulerAngles.y=atan2(-ex,-ez)
            if dist>1.65 {
                enemy.position.x += ex/dist*dt*1.65;enemy.position.z += ez/dist*dt*1.65
                animate(foeLegs,0.65,phase*0.75)
            } else {animate(foeLegs,0,phase)}
            clamp(enemy)
            if attackTime>0 {
                attackTime=max(0,attackTime-dt)
                let progress=1-attackTime/0.60
                let side:Float=combo%2==0 ? 1:-1
                // The character faces local -Z. Positive shoulder pitch lifts the hand forward;
                // the blade itself also points toward local -Z, not toward the back.
                let wind:Float=progress<0.26 ? smooth(progress/0.26):1
                let strike:Float=smooth((progress-0.26)/0.34)
                let recovery:Float=smooth((progress-0.60)/0.40)
                let envelope:Float=1-recovery
                let yaw=side*(-1.05*wind+2.10*strike)*envelope
                legs[3].eulerAngles=v(0.95*envelope,yaw,0.22*envelope)
                sword.eulerAngles=v(1.25-0.60*envelope,0,0)
                if progress>=0.46 && !hitDone {
                    hitDone=true
                    let forwardX = -sin(player.eulerAngles.y), forwardZ = -cos(player.eulerAngles.y)
                    let facing=(forwardX*(-ex)+forwardZ*(-ez))/dist
                    if dist<2.55 && facing>0.40 {
                        foeHP=max(0,foeHP-22);flash(enemy)
                        enemy.position.x -= ex/dist*0.38;enemy.position.z -= ez/dist*0.38;feedback.impactOccurred()
                    }
                }
                if attackTime<=0 {
                    combo=(combo+1)%2
                    if attackBuffered {attackBuffered=false;attackPressed()}
                }
            } else {
                legs[3].eulerAngles.y=0;legs[3].eulerAngles.z=0
                sword.eulerAngles.x=1.25
                if guardHeld {
                    legs[3].eulerAngles=v(1.05,0.25,-0.5)
                    sword.eulerAngles.x=0.45
                }
            }
            if dist<2.35 {
                enemyAttack-=dt
                if enemyAttack<0.5 {
                    let p=smooth(1-enemyAttack/0.5)
                    foeLegs[3].eulerAngles=v(0.95, -0.9+1.8*p, 0.22)
                    foeSword.eulerAngles.x=0.65
                }
                if enemyAttack<=0 {
                    enemyAttack=1.65
                    if invulnerable<=0 {let blocked=guardHeld && stamina>8;hp=max(0,hp-(blocked ? 3:14));if blocked{stamina-=8};flash(player)}
                }
            } else {enemyAttack=min(1.65,enemyAttack+dt)}
            if enemyAttack>=0.5 {foeLegs[3].eulerAngles.y=0;foeLegs[3].eulerAngles.z=0;foeSword.eulerAngles.x=1.25}
            if hp<=0 || foeHP<=0 {ended=true;hint.text=foeHP<=0 ? "VITTORIA — ↻ per riprovare":"SCONFITTA — ↻ per riprovare";let dead=foeHP<=0 ? enemy:player;dead.runAction(.rotateTo(x:CGFloat.pi/2,y:CGFloat(dead.eulerAngles.y),z:0,duration:0.4))}
        }
        let desired=v(player.position.x+sin(cameraYaw)*7,4.6,player.position.z+cos(cameraYaw)*7)
        let k=min(1,dt*6);camera.position.x+=(desired.x-camera.position.x)*k;camera.position.y+=(desired.y-camera.position.y)*k;camera.position.z+=(desired.z-camera.position.z)*k
        camera.look(at:v(player.position.x,1.15,player.position.z))
        attackButton?.alpha=ended || stamina<15 ? 0.48:1
        dodgeButton?.alpha=ended || stamina<22 ? 0.48:1
        guardButton?.alpha=ended ? 0.48:1
        guardButton?.layer.borderWidth=guardHeld ? 3:1.6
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
