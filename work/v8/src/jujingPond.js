import * as T from 'three'
import {plantBed} from './planting.js'
import {tree,bench} from './grounds.js'
const {sin,cos,PI}=Math
const tau=2*PI, stone='#d4cbbb', steel='#d0d4cf'
const loop=new T.TorusGeometry(1,.056,6,28).rotateX(-PI/2)

// A rectangular ribbon follows the helix. Its broad face is tangent to the
// cylinder, so the visible width changes continuously as the viewer circles it.
function helix(w){
  function fork(left){
    const trunk=left==null, side=trunk?0:left?-1:1
    function point(t,sign,dr=0,dh=0){
      const a=trunk?.57+t*tau*1.18:.57+tau*1.18+t*tau*.88
      const h=trunk?.09+2.58*t:2.67+t*(left?2.74:2.17)
      const r=(trunk?.625-.093*t:.532-.094*t+.065*sin(t*PI))+dr
      return [side*.875*(1-(1-t)**2)+sign*cos(a)*r,h+dh,sign*sin(a)*r+side*t*.12]
    }
    for(const s of [-1,1]){
      const vertices=[],faces=[]
      for(let i=0;i<=80;i++){
        const t=i/80,h=(trunk?.148:.115)*(i===0&&trunk?.57:1)
        for(const [r,d] of [[-.034,-h],[.034,-h],[.034,h],[-.034,h]]){
          const p=point(t,s,r,d)
          vertices.push(p[0],Math.max(.078,p[1]),p[2])
        }
        for(let j=0;j<4&&i;j++){
          const a=4*i-4+j,b=4*i-4+(j+1)%4
          faces.push(a,b,b+4,a,b+4,a+4)
        }
      }
      faces.push(0,2,1,0,3,2,320,321,322,320,322,323)
      const geo=new T.BufferGeometry()
      geo.setAttribute('position',new T.Float32BufferAttribute(vertices,3))
      geo.setIndex(faces)
      const solid=geo.toNonIndexed()
      solid.computeVertexNormals()
      w.add(solid,0,0,0,1,1,1,s>0?'#37a4eb':'#e42942',0,'paint')
    }
    const num=trunk?14:11
    for(let i=0;i<num;i++){
      const t=(i+.51)/num
      w.beam(...point(t,1),...point(t,-1),.019,steel,10,'steel')
    }
  }
  fork(null);fork(true);fork(false)
  w.hit(0,1.46,0,1.21,2.78,1.19)
}

export function jujingPond(w){
  const slab=(x,y,z,W,h,d,c=stone)=>w.box(x,y,z,W,h,d,c,0,'granite')
  // Leave a real opening in both plinth layers. The path from the café
  // continues onto a square island and has three steps down on either side.
  w.at(-94,50,0,()=>{
    w.box(0,-.55,0,8.83,.12,6.54,'#3c554c',0,'stone')
    w.materials.pool=w.materials.water.clone()
    Object.assign(w.materials.pool,{transparent:true,opacity:.43,depthWrite:false})
    w.add(new T.PlaneGeometry(8.8,6.5).rotateX(-PI/2),0,-.206,0,1,1,1,'#9db8a4',0,'pool')
    slab(0,-.024,0,3.26,.184,3.26,'#e1dbcc')
    slab(0,-.287,0,2.58,.353,2.58,'#68665a')
    slab(-3.02,-.038,0,2.78,.209,1.74)
    for(const s of [-1,1]){
      for(let j=0;j<3;j++)slab(-4.23+j*.338,-.24-.062*j,s*1.99,.34,.6-.12*j,2.24)
      slab(0,.032,s*3.335,9.05,.076,.208)
      w.hit(0,.33,s*2.445,8.8,.66,1.63,0,false)
      w.hit(-3.015,.36,s*1.25,2.77,.72,.76,0,false)
      for(let j=0;j<9;j++){
        const a=(j-4)*.99
        slab(a,.023,s*3.73,.982,.092,.616,'#cec6b3')
      }
    }
    w.hit(3.015,.36,0,2.77,.72,3.26,0,false)
    slab(4.49,.025,0,.194,.09,6.52)
    w.at(0,0,-.18,()=>helix(w))
    // Mesh planting baskets sit at the waterline, clear of the island.
    const pots=[[-2.9,2.67],[-1.77,2.17],[-.63,2.53],[.16,2.86],[2.06,2.43],
      [2.71,1.53],[3.43,1.32],[3.08,-1.1],[2.55,-1.84],[1.36,-2.56],[-2.49,-2.45]]
    for(const [i,[x,z]] of pots.entries()){
      const r=.216+i%3*.034
      w.cyl(x,-.29,z,r,r*.87,.136,'#3b5b47',20)
      for(const y of [-.208,-.143])w.add(loop,x,y,z,r,r,r,'#398268')
      for(let j=0;j<24;j++){
        const a=j*tau/24
        w.cyl(x+r*cos(a),-.177,z+r*sin(a),.006,.006,.064,'#488770',4)
      }
      for(let j=0;j<i%4;j++){
        const a=j*2.4+i
        w.ball(x+.083*cos(a),-.174+j*.019,z+.09*sin(a),.079,.009,.055,j%2?'#79a755':'#669452')
      }
    }
    // Low retaining walls and garden lighting framing the bank.
    for(const s of [-1,1])for(const t of [-1,1]){
      const x=s*5.64,z=t*6.77
      slab(x,.177,z,6.52,.27,3.85)
      w.box(x,.314,z,6.31,.055,3.69,'#77924c',0,'grass')
      tree(w,x+s*1.02,z+t*.35,3.65,false,true)
      tree(w,x-s*2.073,z-t*.29,2.849,false,true)
      plantBed(w,x,.38,z-t*1.085,2.97,.514,39,9)
      for(let j=-1;j<=1;j++){
        const px=x+j*2.636,pz=z-t*1.82
        w.cyl(px,.621,pz,.214,.163,.172,'#666e53',13,'granite')
        w.cyl(px,.708,pz,.225,.224,.044,'#85896f',13)
        w.bush(px,.87,pz,.256,.27,.245,'#557247')
      }
      for(let j=0;j<20;j++){
        const a=j*2.395
        w.bush(x+cos(a)*2.48,.48+.15*sin(j),z+sin(a)*1.283,.668,.42,.58,
          ['#48633a','#708538','#536f43','#799854'][j%4])
      }
      const edge=t*4.95
      w.wall(x,.297,edge,6.51,.479,.22,stone,0,'granite')
      for(const i of [-2,0,2]){
        slab(x+i,.282,edge-t*.114,.3,.111,.027,'#414743')
        w.box(x+i,.279,edge-t*.133,.208,.07,.018,'#fff0be',0,'light')
      }
      const bx=s*7.81,bz=t*3.51
      w.cyl(bx,.399,bz,.066,.079,.663,'#414e47',8)
      w.cyl(bx,.706,bz,.062,.062,.143,'#fff6d7',8,'light')
      w.cyl(bx,.799,bz,.089,.092,.062,'#36443d',8)
      bench(w,s*7.83,t*2.08,-s*PI/2)
    }
  })
}

// One draw call. A tapered ring profile flexes from the body to the tail.
export function gardenFish(scene){
  const pos=[],colors=[],indices=[],templates=[]
  for(let i=0;i<16;i++){
    const base=pos.length/3,body=[],palette=['#ffbc26','#eff1d6','#f57730','#f1c64c']
    const vertex=(l,h,r,col)=>{
      body.push([l,h,r]);pos.push(0,0,0)
      colors.push(...new T.Color(col).multiplyScalar(.72+.28*Math.min(1,Math.max(0,h/.047))).toArray())
    }
    for(const [j,[l,r]] of [[.265,.012],[.225,.055],[.143,.071],[.075,.075],[-.035,.064],[-.14,.031],[-.192,.012],[-.263,.049]].entries()){
      for(let k=0;k<8;k++){
        const a=k*PI/4
        vertex(l,sin(a)*r*.8,cos(a)*r*(j===7?.54:1),j===7?'#eee3bb':
          i%3&&((k+3*i+2*j)%7<2||j===2&&k<4)?'#d94a29':palette[i%4])
        if(!j)continue
        const u=base+8*(j-1)+k,v=base+8*(j-1)+(k+1)%8
        indices.push(u,u+8,v,v,u+8,v+8)
      }
    }
    for(const s of [-1,1]){
      const k=pos.length/3
      vertex(.107,0,.05*s,'#efbc79');vertex(.018,-.015,.123*s,'#fff0bd');vertex(-.034,0,.041*s,'#ffe8ab')
      indices.push(k,k+1,k+2)
      const eye='#352c28'
      vertex(.22,.042,.03*s,eye);vertex(.198,.047,.032*s,eye);vertex(.209,.034,.05*s,eye)
      indices.push(k+3,k+4,k+5)
    }
    templates.push(body)
  }
  const geo=new T.BufferGeometry(),v=new T.Float32BufferAttribute(pos,3)
  geo.setAttribute('position',v.setUsage(T.DynamicDrawUsage))
  geo.setAttribute('color',new T.Float32BufferAttribute(colors,3));geo.setIndex(indices)
  const group=new T.Mesh(geo,new T.MeshBasicMaterial({vertexColors:true,side:T.DoubleSide}))
  group.name='聚菁园 · 锦鲤';group.position.set(-94,1.843,50)
  geo.boundingSphere=new T.Sphere(new T.Vector3(),5.8)
  scene.add(group)
  return (t,cam,night)=>{
    group.visible=cam.position.distanceToSquared(group.position)<42**2
    if(!group.visible)return
    group.material.color.setScalar(night?.24:.9)
    let n=0
    for(let i=0;i<templates.length;i++){
      const d=i%3?1:-1,a=i*2.41+d*t*(.095+.035*sin(i*2)),rx=3.33+.55*sin(i*3),rz=2.53+.35*cos(i*4)
      const x=rx*cos(a),z=rz*sin(a),yaw=Math.atan2(d*rz*cos(a),-d*rx*sin(a)),scale=.74+(i%4)*.1
      for(const [u,h,r] of templates[i]){
        const sway=r+Math.max(0,.1-u)**2*.52*sin(6.4*t+i+u*12)
        v.setXYZ(n++,x+scale*(u*cos(yaw)-sway*sin(yaw)),h+.023*sin(a*4),z+scale*(u*sin(yaw)+sway*cos(yaw)))
      }
    }
    v.needsUpdate=true
  }
}
