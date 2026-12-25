import * as T from 'three'
import {makeCat} from './catRig.js'
import {createCats,advanceCats} from './catWalk.js'

const {sin,cos,PI}=Math
const clamp=T.MathUtils.clamp
const ease=x=>{x=clamp(x,0,1);return x*x*(3-2*x)}

// A right hand and sleeve for the crouching first-person interaction. Each
// finger tapers and bends towards the coat, the thumb rests to the left.
function strokingHand(){
  const hand=new T.Group()
  const skin=new T.MeshStandardMaterial({color:'#f4bf99',roughness:.88})
  const nail=new T.MeshStandardMaterial({color:'#f3c7b1',roughness:.61})
  const cuff=new T.MeshStandardMaterial({color:'#174953'})
  const shirt=new T.MeshStandardMaterial({color:'#f3f5ed'})
  function shape(rows,material){
    const v=[],idx=[],n=14
    for(const [x,y,z,rx,ry] of rows){
      for(let i=0;i<n;i++){
        const a=i*2*PI/n
        v.push(x+rx*cos(a),y+ry*sin(a),z)
      }
    }
    for(let j=1;j<rows.length;j++)for(let i=0;i<n;i++){
      const a=(j-1)*n+i,b=(j-1)*n+(i+1)%n
      idx.push(a,b,a+n,b,b+n,a+n)
    }
    const g=new T.BufferGeometry()
    g.setAttribute('position',new T.Float32BufferAttribute(v,3));g.setIndex(idx);g.computeVertexNormals()
    const m=new T.Mesh(g,material);m.receiveShadow=true;hand.add(m)
  }
  shape([[0,1,-43,4,3],[0,3,-36,32,12],[0,2,-16,38,16],[-2,0,7,39,16],[-4,0,30,34,17],
    [0,0,53,28,17],[0,2,81,30,20],[3,7,137,36,26],[11,18,239,44,38],[16,32,369,45,42]],skin)
  for(let j=0;j<4;j++){
    const x=(j-1.5)*17.5,L=[94,102,96,78][j],r=[9,9.3,8.6,7.5][j]
    shape([[x*1.12,-13,-L,1,1],[x*1.12,-11,-L+2,r*.72,r*.74],
      [x*1.09,-7,-L+12,r*.9,r*.89],[x*1.06,-2,-L+26,r,r*.94],
      [x*1.02,3,-47,r,r*1.1],[x,4,-27,r*1.06,12],[x,1,-15,9,10]],skin)
    shape([[x*1.11,-6.2,-L+4,2,1],[x*1.1,-1.4,-L+10,5.3,1.3],[x*1.08,1.1,-L+15,4,1]],nail)
  }
  shape([[-53,-15,-53,1,1],[-52,-12,-48,8,7],[-49,-10,-33,11,10],[-43,-8,-14,12,11],
    [-31,-6,6,16,12],[-23,-2,27,12,12]],skin)
  shape([[5,10,181,42,34],[5,10,184,49,41],[8,12,217,50,44]],cuff)
  shape([[6,12,217,50,44],[8,13,229,61,55],[21,42,460,76,68]],shirt)
  hand.scale.setScalar(.001)
  hand.visible=false;hand.name='轻抚 · 右手'
  return hand
}

export function catLife({scene,mv,p,$,sound}){
  const actors=createCats(mv),hand=strokingHand()
  scene.add(hand)
  for(const a of actors){
    a.rig=makeCat(a.id,a.size);a.rig.root.name='校园猫 · '+a.name
    scene.add(a.rig.root)
    a.point=new T.Vector3(a.x,a.y+.41,a.z)
  }
  const dir=new T.Vector3(),eye=dir.clone(),target=dir.clone(),stamp=dir.clone()
  const savedPos=dir.clone(),savedRot=new T.Quaternion()
  const hud=$('hud'),heart=$('catHeart')
  let active=null,timer=0,focus=null,clock=0
  const distance=a=>Math.hypot(p.x-a.x,p.z-a.z)
  function clearPath(a,x=p.x,y=p.y,z=p.z){
    // Test above the sill, below the windows. Do not reach through doors,
    // storeys, planters or the walls alongside the entrance steps.
    const d=dir.set(a.x-x,a.y-y,a.z-z).length()
    return d<.005||mv.limit(x,y+.51,z,dir.normalize(),d)>=d-.035
  }
  function targets(add){
    if(p.y>1||p.x<47||active)return
    for(const a of actors)if(Math.abs(a.y-p.y)<.44&&distance(a)<1.92&&clearPath(a)){
      add('cat',a,a.point,'摸摸'+a.name,focus===a?7:3.3)
    }
  }
  function stop(){
    if(!active)return
    hand.visible=false
    hud.removeAttribute('data-petting')
    heart.hidden=true;active=null
  }
  function pet(a){
    if(active||distance(a)>1.92||Math.abs(a.y-p.y)>.44||!clearPath(a))return
    timer=0;active=a;a.curious=3.2
    hud.dataset.petting=a.name
    $('catReply').textContent=a.name+(a.lying?'眯起了眼睛':'蹭了蹭你的手')
    heart.hidden=false
    sound.purr()
  }
  function end(){
    stop();focus=null
  }
  function closestHomeCat(){
    const d=a=>Math.hypot(a.x-93.9,a.z-25.1)
    return actors.slice(0,3).reduce((a,b)=>d(a)<d(b)?a:b).id
  }
  // A photo location follows the chosen animal. Find a clear place for the
  // visitor on its current floor without resetting any patrols.
  function visit(id){
    const a=actors[id]
    let best=null
    for(const radius of [1.31,1.05,.82])for(let i=0;i<16;i++){
      const theta=a.yaw+PI/8*(i%2?-(i+1)/2:i/2)
      const x=a.x+radius*sin(theta),z=a.z+radius*cos(theta)
      const y=mv.height(x,z,0)
      if(Math.abs(y-a.y)>.36||!clearPath(a,x,y,z))continue
      if(actors.some(b=>a!==b&&Math.hypot(x-b.x,z-b.z)<.45))continue
      // A zero step uses exactly the same collision hull as the avatar.
      const prior=p.clone()
      p.set(x,y,z);mv.step(0,0)
      const valid=Math.hypot(p.x-x,p.z-z)<.02
      p.copy(prior)
      if(!valid)continue
      const score=i*.033+Math.abs(a.y-y)*3+(1.31-radius)*.49
      if(!best||score<best.score)best={x,y,z,score}
    }
    if(!best)return null
    focus=a;stamp.set(best.x,best.y,best.z)
    a.seen=true;a.curious=5.3
    return [best.x,best.y,best.z,Math.atan2(a.x-best.x,best.z-a.z),
      Math.atan2(best.y+.609-a.y-.215,Math.hypot(best.x-a.x,best.z-a.z)),innerWidth<innerHeight?1.31:1.85]
  }
  function step(dt,cam){
    clock+=dt
    if(focus&&stamp.distanceToSquared(p)>.09)focus=null
    if(active){
      timer+=dt
      if(timer>=2.92||distance(active)>2.12||Math.abs(active.y-p.y)>.44)stop()
    }
    advanceCats(actors,mv,p,dt,clock,active,clearPath)
    for(const a of actors){
      const {root,pose}=a.rig
      root.position.set(a.x,a.y,a.z);root.rotation.y=a.yaw
      a.point.set(a.x,a.y+(.41-.14*a.rest-.09*a.nibble)*a.size,a.z)
      root.visible=active===a||cam.position.distanceToSquared(root.position)<82*82
      if(root.visible)pose(clock,a.stride,a.pace,a.rest,a.pet,a.attention,a.look,a.tilt,a.nibble)
    }
  }
  function frame(cam,first){
    if(focus&&first)cam.position.y-=.964*(1-ease(stamp.distanceTo(p)/.3))
    if(!active)return
    const a=active,root=a.rig.root
    const blend=ease(timer/.43)*ease((2.92-timer)/.43)
    const reach=ease((timer-.38)/.37)*ease((2.61-timer)/.37)
    const facing=Math.atan2(p.x-a.x,p.z-a.z)
    const side=facing-.36,dist=innerWidth<innerHeight?.97:.76
    const height=(.45-.09*a.rest)*a.size
    dir.set(sin(side),0,cos(side))
    const room=mv.limit(a.x,a.y+height,a.z,dir,dist)
    if(room<dist-.07)dir.set(sin(facing),0,cos(facing))
    target.set(a.x,a.y+(.226-.078*a.rest)*a.size,a.z)
    target.addScaledVector(dir,.092)
    eye.set(a.x,a.y+height,a.z).addScaledVector(dir,dist)
    savedPos.copy(cam.position);savedRot.copy(cam.quaternion)
    cam.position.copy(eye);cam.lookAt(target)
    cam.position.lerp(savedPos,1-blend);cam.quaternion.slerp(savedRot,1-blend)
    hand.visible=reach>.001
    if(hand.visible){
      const stroke=.5-.5*cos(2*PI*(timer-.62)/.897)
      hand.position.copy(a.rig.crown).applyQuaternion(root.quaternion).add(root.position)
      const heading=facing+.86
      const u=.058+.26*(1-reach)
      hand.position.x+=sin(heading)*u-.022*stroke*sin(facing)
      hand.position.z+=cos(heading)*u-.022*stroke*cos(facing)
      hand.position.y+=.021+.122*(1-reach)+.009*sin(PI*stroke)
      hand.rotation.set(-.21+.055*stroke,heading,-.13+.09*stroke,'YXZ')
    }
    heart.style.opacity=String(reach)
    heart.style.transform='translate(-50%,'+(-timer*13)+'px) scale('+(1+.08*sin(timer*6))+')'
    return blend
  }
  return {actors,step,targets,pet,stop,end,visit,frame,closestHomeCat,get active(){return active},get focus(){return focus}}
}
