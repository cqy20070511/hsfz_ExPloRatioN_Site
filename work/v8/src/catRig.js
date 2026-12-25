import * as T from 'three'
import {catShapes} from './campusCats.js'

const {sin,cos,PI}=Math,up=new T.Vector3(0,1,0),delta=new T.Vector3()
const tau=PI*2,mix=T.MathUtils.lerp
const coats=[
  ['#e7974d','#ad552c','#39333b','#fff2d7','#c3cd6b'],
  ['#dd8744','#723929','#282636','#fffaee','#ebb95b'],
  ['#db7932','#a34c24','#2b2a35','#fff5e4','#90c09d'],
  ['#a5a4a2','#514d50','#383640','#fcf6ea','#98c88d'],
  ['#a49c91','#3e383b','#3d3b47','#fbf9f0','#dbc751'],
  ['#f6bc72','#c07941','#7c5641','#fffae9','#97bd91'],
  ['#d99265','#704730','#625852','#fffdf6','#75c1cd'],
  ['#946243','#4c3534','#343436','#ffead4','#e1bb5c']
]
const patterns=[0,1,2,0,1,0,2,0]
let shadowTexture
function contact(){
  if(!shadowTexture){
    const canvas=document.createElement('canvas')
    canvas.width=canvas.height=96
    const c=canvas.getContext('2d'),r=c.createRadialGradient(48,48,0,48,48,48)
    r.addColorStop(0,'#110c09dc');r.addColorStop(.42,'#110c09a6');r.addColorStop(1,'#110c0900')
    c.fillStyle=r;c.fillRect(0,0,96,96)
    shadowTexture=new T.CanvasTexture(canvas)
  }
  const shadow=new T.Mesh(new T.PlaneGeometry(1,1).rotateX(-PI/2),
    new T.MeshBasicMaterial({map:shadowTexture,transparent:true,depthWrite:false}))
  shadow.position.y=.006
  return shadow
}

// One skinned draw per animal. Each bone starts in its local frame at the
// origin. Articulation is applied after binding, in millimetres.
export function makeCat(id,size){
  const palette=coats[id],kind=patterns[id], [ginger,stripe,jet,cream]=palette
  const fur=[ginger,jet,cream][kind]
  const root=new T.Group(),bones=[],pos=[],normal=[],colour=[],indices=[],skin=[],weights=[]
  const bone=parent=>{
    const b=new T.Bone()
    b.userData.id=bones.length;bones.push(b)
    if(parent)parent.add(b)
    return b
  }
  const base=bone(),chest=bone(base),head=bone(base),eyes=[],ears=[],lids=[]
  let part=chest
  function use(b,draw){const prev=part;part=b;draw();part=prev}
  const rig={
    add(g,col){
      const first=pos.length/3
      pos.push(...g.attributes.position.array)
      normal.push(...g.attributes.normal.array)
      colour.push(...col)
      for(const i of g.index.array)indices.push(i+first)
      for(let i=0;i<col.length;i+=3){
        skin.push(part.userData.id,0,0,0);weights.push(1,0,0,0)
      }
    },
    eye(s,draw){
      const b=bone(head);eyes.push(b);use(b,draw)
    },
    lid(draw){
      const b=bone(head);lids.push(b);use(b,draw)
    },
    ear(s,draw){
      const b=bone(head);ears.push(b);use(b,draw)
    }
  }
  const {profile,rings,face,paw,oval}=catShapes(null,rig,palette)
  function patch(x,y,z){
    if(y< -44||z>98&&Math.abs(x)<42&&y<15)return cream
    if(kind===1)return jet
    if(kind===2){
      if((x+42)**2+(z+119)**2<5400||x>48&&z>25)return jet
      return (x-45)**2+(z+83)**2<5600||x< -23&&z>26?ginger:cream
    }
    if(y>20-Math.abs(x)*.24&&Math.cos(z*.103+Math.abs(x)*.011)>.43)return stripe
    return ginger
  }
  const spine=[[-195,5,16,24],[-182,4,47,60],[-154,3,66,80],[-122,2,74,85],[-92,0,73,84],
    [-62,-2,67,80],[-32,-4,64,77],[0,-6,64,78],[33,-5,68,80],[67,-3,71,85],
    [96,1,68,78],[127,6,59,68],[154,12,42,46],[166,17,30,33]]
  rings(20,spine.length,(j,c,s)=>{
    const [z,y,r,h]=spine[j]
    return [c*r,y-s*h,z]
  },patch)
  const neck=bone(base)
  use(neck,()=>profile([[-10,0,43,44],[19,0,55,55],[60,0,44,47],[101,0,37,39]],
    (x,y,z)=>z>14?cream:kind===2?(x>0?jet:ginger):fur,14))
  use(head,()=>face(kind))
  const legs=[]
  for(const front of [false,true])for(const s of [-1,1]){
    const a=bone(base),b=bone(base),c=bone(base),foot=bone(base)
    legs.push({a,b,c,foot,s,front})
    const coat=kind===2?(front?cream:s===1?ginger:jet):fur
    use(a,()=>profile([[-19,0,14,16],[5,0,front?28:34,front?32:46],[43,0,front?32:40,front?41:58],
      [77,0,front?35:43,front?43:61],[102,0,23,34],[119,0,7,11]],
      (x,y,z)=>kind===0&&y===77&&z<0?stripe:coat,12))
    use(b,()=>profile([[-9,0,11,12],[1,0,17,19],[46,0,21,23],[86,0,25,29],[110,0,20,22]],
      (x,y)=>kind===0&&y===46?stripe:coat,10))
    use(c,()=>profile([[-6,0,13,14],[7,0,17,18],[58,0,16,18],[92,0,18,20],[110,0,12,13]],
      (x,y)=>y<65?cream:coat,10))
    use(foot,()=>paw(0,11))
  }
  const tail=[]
  for(let i=0;i<12;i++){
    const b=bone(base),r=19-i*.68
    tail.push(b)
    const shade=i===11?cream:kind===2?(i<6?jet:ginger):kind===0&&i%3===1?stripe:fur
    use(b,()=>profile([[-19,0,r*.78,r*.78],[5,0,r,r],[90,0,r*.97,r*.97],[117,0,r*.78,r*.78]],shade,9))
    if(i===11)use(b,()=>oval(0,102,0,r,r*3.7,r,cream,9))
  }
  const geo=new T.BufferGeometry()
  geo.setAttribute('position',new T.Float32BufferAttribute(pos,3))
  geo.setAttribute('normal',new T.Float32BufferAttribute(normal,3))
  geo.setAttribute('color',new T.Uint8BufferAttribute(colour,3,true))
  geo.setAttribute('skinIndex',new T.Uint16BufferAttribute(skin,4))
  geo.setAttribute('skinWeight',new T.Float32BufferAttribute(weights,4))
  geo.setIndex(indices)
  const mesh=new T.SkinnedMesh(geo,new T.MeshStandardMaterial({vertexColors:true,roughness:.94}))
  mesh.add(base)
  mesh.bind(new T.Skeleton(bones),new T.Matrix4())
  mesh.scale.setScalar(.001*size)
  mesh.boundingSphere=new T.Sphere(new T.Vector3(0,205,0),720)
  mesh.receiveShadow=true
  const shadow=contact()
  root.add(mesh,shadow)
  const A=new T.Vector3(),B=A.clone(),C=A.clone(),D=A.clone()
  function span(b,from,to){
    b.position.copy(from)
    delta.subVectors(to,from)
    b.scale.y=delta.length()*.01
    b.quaternion.setFromUnitVectors(up,delta.normalize())
  }
  const crown=new T.Vector3()
  function pose(time,stride,pace,rest,pet,attention,look,slope,nibble){
    const t=time+id*2.613,phase=tau*stride
    const breath=sin(t*3.44),roll=sin(phase)*pace
    const level=190-106*rest+breath*2.4+cos(phase*2)*4*pace
    chest.position.set(2*roll,level,0)
    chest.rotation.set(.022*roll+slope,.035*roll,.035*roll)
    chest.scale.set(1+.11*rest+breath*.009,1-.056*rest,1)
    const y=level+76-34*rest+pet*14+attention*8-129*nibble
    head.position.set(look*14+pet*7*sin(5*t),y-168*slope,174-17*rest+50*nibble)
    head.rotation.set(-.07-.24*attention-.21*pet+.028*sin(2.1*t)+.028*roll+slope+.91*nibble,
      look+.055*sin(t*1.57),pet*.20*sin(t*4.95)+.05*sin(t*1.67))
    A.set(0,level+5-96*slope,95)
    span(neck,A,head.position)
    const blink=Math.pow(Math.max(0,cos(t*1.62)),240)
    for(let i=0;i<2;i++){
      const s=i*2-1,b=eyes[i],e=ears[i]
      b.position.set(27*s,7,51)
      b.rotation.set(0,.4*s,.155*s,'YXZ')
      const close=Math.max(blink,rest*(1-attention),pet)
      b.scale.y=Math.max(.02,1-close*1.22)
      const lid=lids[i]
      lid.rotation.copy(b.rotation)
      lid.position.copy(b.position)
      lid.position.z+=close>.76?1:-15
      if(close>.81)b.position.z-=14
      e.position.set(s*41,32,-7)
      e.rotation.set(.04*sin(3*t+i)+pet*.12,.28*s,-s*(.24+.15*pet+.23*Math.pow(Math.max(0,sin(t*2.2+i)),20)),'YXZ')
    }
    for(const {a,b,c,s,front,foot} of legs){
      // Four-beat walk. Plant the foot for 58% of a step, then swing
      // it through on a lifted arc. Hind paws trail the front track.
      const f=(stride+(s>0?.5:0)+(front?.78:0))%1
      const swing=Math.max(0,(f-.58)/.42)
      const offset=(f<.58?1-2*f/.58:-cos(PI*swing))*pace
      const z=(front?107:-133)+offset*105+(front?100:66)*rest
      const lift=39*sin(PI*swing)*pace-slope*z
      const x=s*(front?38:47)
      A.set(x,level+(front?-3:6)-slope*(front?94:-123),front?94:-123)
      D.set(x+s*9*rest,15+lift,z)
      const knee=(front?-1:1)*(front?29:49)
      B.set(x+s*(7+11*rest),mix(A.y,D.y,.45),mix(A.z,z,.42)+knee+rest*(front?-18:25))
      C.set(D.x,mix(A.y,D.y,.77),z-(front?5:38)-rest*(front?32:51))
      span(a,B,A);span(b,C,B);span(c,D,C)
      foot.position.set(D.x,lift,z)
      foot.rotation.x=slope+.09*sin(PI*swing)*pace
    }
    A.set(0,level+21+165*slope,-161)
    for(let i=0;i<tail.length;i++){
      const f=i/(tail.length-1)
      const bend=(.23+.30*pace+.26*pet)*sin(t*2.44-2.2*f)+.13*cos(3.7*f)
      const ang=.29+1.39*sin(f*2.5)-.97*f**5+.14*pet
      const curl=PI*(.12+f*.95)
      B.set(A.x+mix(28*bend,29*sin(curl),rest),
        mix(A.y+28*sin(ang),20+85*Math.exp(-9*f)+2*sin(1.8*t+f),rest),
        A.z-mix(28*cos(ang),29*cos(curl),rest))
      span(tail[i],A,B);A.copy(B)
    }
    shadow.scale.set((.35+.1*rest)*size,1,(.66+.09*rest)*size)
    shadow.material.opacity=.54+.24*rest
    crown.set(0,47,5).applyQuaternion(head.quaternion).add(head.position).multiplyScalar(.001*size)
  }
  return {root,pose,crown}
}
