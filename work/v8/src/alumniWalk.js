// 校友廊, the covered spiral in the student union's 2020 campus photo.
// Angles grow from east towards south. The approach runs under the last
// bay of the walk, so a given point may have two different floor levels.
import * as T from 'three'
import {trackWalk} from './trackWalk.js'
import {rearStair} from './rearStair.js'
import {fieldAngle,stand,rear as rearSteps} from './fieldPlan.js'
import {broadleaf} from './planting.js'
const X=45.4,Z=-76.28,ground=.069,turn=2*Math.PI
const start=.88,sweep=turn+.24,end=start+sweep
const inner=4.16,outer=6.5,mid=(inner+outer)/2
const bays=48,delta=sweep/bays,height=t=>ground+3.53*(t-start)/sweep
const step=.136,terrace=ground+4*step
const courtStart=-.42,courtEnd=.57,topRadius=5.1
const silver='#a6adad',dark='#485051',stone='#726e65',ivory='#f6f3e8'
const {sin,cos,hypot,atan2}=Math

export function alumniHeight(x,z,prev=ground){
  const a=x-X,b=z-Z
  if(Math.abs(a)>7||Math.abs(b)>7)return
  const r=hypot(a,b),phi=atan2(b,a)
  if(r>=inner&&r<=outer){
    let t=phi<start?phi+turn:phi
    if(t<=end-turn&&prev>2)t+=turn
    const h=height(t)
    if(Math.abs(h-prev)<.36)return h
  }
  if(r<inner)return terrace
  if(phi>=courtStart&&phi<=courtEnd&&r<topRadius+1.2)
    return terrace-Math.max(0,Math.ceil((r-topRadius)/.4))*step
}

// Solid annular sector. Use the same continuous slope for both faces,
// including the underside visible when approaching from the dining hall.
function band(w,r0,r1,a,b,y,Y,depth,color,material='plain',n=48){
  const pos=[],idx=[]
  function face(p,q,r,s){
    const i=pos.length/3
    pos.push(...p,...q,...r,...s)
    idx.push(i,i+1,i+2,i,i+2,i+3)
  }
  let last
  for(let i=0;i<=n;i++){
    const t=a+(b-a)*i/n,h=y+(Y-y)*i/n
    const p=(r,u)=>[r*cos(t),u,r*sin(t)]
    const slice=[p(r0,h),p(r1,h),p(r1,h-depth),p(r0,h-depth)]
    if(last)for(let j=0;j<4;j++){
      const k=(j+1)%4
      face(last[j],slice[j],slice[k],last[k])
    }
    if(Math.abs(b-a-turn)>.001){
      if(!i)face(...slice)
      if(i===n)face(...slice.slice().reverse())
    }
    last=slice
  }
  const g=new T.BufferGeometry()
  g.setAttribute('position',new T.Float32BufferAttribute(pos,3))
  g.setIndex(idx);g.computeVertexNormals()
  w.add(g,0,0,0,1,1,1,color,0,material)
}
function spiral(w){
  const deck='#716258',lines='#423830',canopy=2.61
  band(w,inner,outer,start,end,ground, height(end),.148,deck,'wood',bays*3)
  band(w,inner-.33,outer+.33,start,end,ground+canopy,height(end)+canopy,.185,ivory,'plain',bays*2)
  const p=(a,r,y)=>[r*cos(a),y,r*sin(a)]
  const pipe=(a,b,r,c=silver,n=8)=>w.beam(...a,...b,r,c,n,'metal')
  const block=(y,thickness,width,depth,cam=true)=>{
    w.hit(0,y,0,width,thickness,depth,0,cam)
    w.obstacles.at(-1).noVault=true
  }
  for(let j=0;j<=bays;j++){
    const a=start+j*delta,h=height(a)
    // Slim red-brown mullions on the outer perimeter, satin steel inside.
    for(const R of [inner,outer]){
      const x=R*cos(a),z=R*sin(a)
      if(R===outer||j%2===0)
        w.box(x,h+1.22,z,.105,2.46,.097,R===outer?'#763e2e':'#676d68',-a,'wood')
      else w.cyl(x,h+.548,z,.025,.025,1.1,silver,7,'metal')
    }
    if(j===bays)break
    const t=a+delta/2,H=height(t),b=a+delta,B=height(b)
    // Segment tangents are local +z. Slab hits allow passage both above
    // and below the high end of the ramp without jumping up from below.
    w.at(mid*cos(t),mid*sin(t),-t,()=>{
      block(H-.112,.226,outer-inner,2*outer*sin(delta/2)+.008)
      block(H+canopy-.09,.18,outer-inner+.66,2*(outer+.33)*sin(delta/2))
      w.box(0,H-.182,0,outer-inner-.05,.131,.088,dark,0,'metal')
      if(j%4===1){
        w.box(0,H+2.391,0,1.07,.075,.201,dark)
        w.box(0,H+2.349,0,1,.018,.145,'#fff9de',0,'light')
      }
    })
    for(let l=0;l<5;l++){
      const u=a+delta*l/5
      w.box(mid*cos(u),height(u)+.002,mid*sin(u),outer-inner,.007,.012,lines,-u)
    }
    for(const R of [inner,outer]){
      const out=R===outer,s=out?1:-1
      const roofR=R+s*.33,L=2*R*sin(delta/2)
      pipe(p(a-.002,roofR,h+2.518),p(b+.002,roofR,B+2.518),.108,ivory,10)
      pipe(p(a,R,h-.105),p(b,R,B-.105),.088,silver)
      pipe(p(a,R,h+1.09),p(b,R,B+1.09),.035)
      pipe(p(a,R,h+.094),p(b,R,B+.094),.025)
      pipe(p(a,R-s*.33,h-.23),p(b,R-s*.33,B-.23),.082,dark)
      w.at(R*cos(t),R*sin(t),-t,()=>{
        block(H+1.18,2.48,.105,L+.02,false)
        const slope=-atan2(B-h,L)
        // The photo resolves the pale row of suspended panels and its
        // narrow cords, but not the individual inscriptions.
        if(out){
          w.tilt(.003,H+.588,0,.024,.475,L-.07,'#ede7cc',slope)
          w.tilt(.017,H+.597,0,.006,.023,L-.089,'#bbc3c1',slope)
          w.tilt(-.017,H+.597,0,.006,.023,L-.089,'#bbc3c1',slope)
        }
        for(let k=1;k<8;k++){
          const v=k/8-.5
          w.box(-.016*s,H+.586+v*(B-h),v*L,.009,.982,.009,'#8a8c83')
        }
      })
    }
    if((j%6===3&&j<39||j===36)&&H>.5){
      // A splayed pair supports each transverse bearer. Keep the four
      // steps on the open side clear between the bearings.
      for(const s of [-1,1]){
        const r=mid+s*.65,q=mid+s*.84,lo=ground
        pipe(p(t,r,lo-.07),p(t,q,H-.183),.132,'#747b79',10)
        w.cyl(r*cos(t),lo+.029,r*sin(t),.172,.182,.076,'#626560',12,'metal')
        w.hit(r*cos(t),H/2,r*sin(t),.38,H-.21,.38)
      }
    }
  }
  for(const r of [inner,outer]){
    for(const t of [start,start+delta]){
      pipe(p(t,r,height(t)+2.596),p(t,r,height(t+turn)-.128),.09,'#757872')
    }
  }
  // The photograph shows a free end above the first bay. Close just
  // the upper landing, leaving a full-width entrance at ground level.
  const h=height(end)
  w.at(mid*cos(end),mid*sin(end),-end,()=>{
    for(const y of [.1,1.09])w.box(0,h+y,0,outer-inner,.059,.06,silver,0,'metal')
    for(let j=-11;j<=11;j++)w.box(j*.097,h+.58,0,.014,.981,.014,silver)
    block(h+.54,1.15,outer-inner,.09)
  })
  for(const t of [start,end])pipe(p(t,inner-.33,height(t)+2.518),p(t,outer+.33,height(t)+2.518),.108,ivory,10)
}

function courtyard(w){
  w.cyl(0,.017,0,7.715,7.715,.085,'#d5c8b1',84,'stone')
  band(w,7.48,7.55,0,turn,.062,.062,.012,'#92887c','granite',84)
  // Short arcs of dressed stone levelling the inner garden. Each tread
  // is 40 cm deep, with the same boundaries as the height function.
  w.cyl(0,terrace/2,0,inner+.01,inner+.01,terrace,'#918b81',84,'granite')
  for(let i=0;i<4;i++){
    const r=topRadius+i*.4,y=terrace-i*step
    band(w,i?r-.4:inner-.05,r,courtStart,courtEnd,y,y,y,stone,'granite',23)
    band(w,r-.045,r+.006,courtStart,courtEnd,y+.003,y+.003,.031,'#aba79e','stone',23)
  }
  const bed=2.52
  w.cyl(0,.8,0,bed,bed,.434,'#574538',56,'wood')
  w.cyl(0,1.014,0,bed+.042,bed+.042,.061,'#826450',56,'wood')
  w.cyl(0,1.042,0,bed-.073,bed-.073,.036,'#4a543b',56)
  for(let i=0;i<28;i++){
    const t=turn*i/28
    w.hit(2.36*cos(t),.701,2.36*sin(t),.34,1.3,.593,-t)
    for(let j=-2;j<=2;j++){
      const a=t+turn*j/140
      w.box(bed*cos(a),.812,bed*sin(a),.053,.36,.088,'#684d3d',-a,'wood')
    }
    const x=2.09*cos(t),z=2.09*sin(t)
    w.bush(x,1.18,z,.39,.24+w.rand()*.14,.354,i%3?'#698344':'#7b9545')
    w.bush(x*.64,1.21,z*.64,.49,.27,.48,i%2?'#506f38':'#567645')
  }
  // The mature canopy clears the roof of the upper bay.
  w.elevate(1.03,()=>broadleaf(w,-.43,-.26,9.16,5.34,false,true))
  for(let i=0;i<6;i++){
    const a=turn*i/6
    w.cyl(7.24*cos(a),.064,7.24*sin(a),.15,.15,.017,'#505555',18,'metal')
    for(let k=-2;k<=2;k++)w.box(7.24*cos(a)+k*.042,.073,7.24*sin(a),.019,.005,.183,'#1c2e30')
  }
}

// Four-lane sheltered track, based on the view down the tiled colonnade
// (65_9.webp). In field coordinates u increases towards the back wall.
export function standGallery(w){
  const p=stand,level=p.deck,top=level+p.rows*p.rise,rear=p.first+p.rows*p.tread
  const tile='#eeeae1',concrete='#ded9d0',green='#214535',sill='#b4aea3',black='#283332'
  const box=(x,y,z,d,h,l,c=tile,m='mosaic')=>w.box(x,y,z,d,h,l,c,0,m)
  const bar=(...args)=>box(...args,'metal')
  const slope=atan2(top-level,rear-p.first),len=hypot(top-level,rear-p.first)
  const mx=(p.first+rear)/2,my=(level+top)/2
  for(const [a,b,y] of [[p.front,p.first,level],[rear,p.back,top]]){
    w.wall((a+b)/2,y-.225,0,b-a,.45,80,concrete)
  }
  // A sloping soffit replaces the old solid block. Thin step caps lie
  // on it. Each hit stops short of the next tread for the aisle stairs.
  w.tilt(mx,my-.234,0,len+.22,.416,80,tile,0,slope)
  for(let i=0;i<p.rows;i++)
    w.hit(p.first+(i+.5)*p.tread,level+i*p.rise-.222,0,p.tread,.44,80)
  for(let j=-2;j<=2;j++)box(56.95+j*1.22,.063,0,.045,.006,79.94,'#f9ebd7','plain')
  for(let i=0;i<16;i++){
    const z=5*i-37.5
    for(const [x,h] of [[52.42,2.76],[62.13,5.88]]){
      w.cyl(x,h/2,z,.349,.349,h,tile,24,'mosaic')
      w.cyl(x,.112,z,.359,.359,.112,'#c5bca8',18)
      w.hit(x,h/2,z,.675,h,.675)
      box(x,h-.118,z,.89,.224,.81,concrete,'plain')
    }
    box(52.725,level-.587,z,2.17,.34,.479,tile,'plain')
    w.tilt(mx,my-.642,z,len+.25,.46,.48,tile,0,slope)
    box(62.13,top-.606,z,2.15,.36,.48,tile,'plain')
    if(i%2===0){
      box(62.01,5.45,z-.3,.19,.19,.142,black,'plain')
      w.tilt(61.911,5.382,z-.412,.112,.139,.277,silver,-.42,0,'metal')
      w.ball(61.91,5.32,z-.534,.06,.059,.034,black)
    }
  }
  // The enclosed section directly under the commentary room has two
  // floors of narrow windows. Doors are recessed between the piers.
  w.wall(63.105,2.924,0,.28,5.84,30,tile,0,'tiles')
  box(62.952,.218,0,.075,.35,30,sill,'tiles')
  for(const z of [-13.6,-10,-5,0,5,10,13.6]){
    for(const y of [1.94,4.731]){
      if(y<3&&Math.abs(z)===10){
        bar(62.93,1.246,z,.121,2.38,1.39,black)
        bar(62.85,1.199,z,.054,2.26,1.24,'#5b6660')
        bar(62.8,1.1,z+.417,.049,.243,.037,silver)
        continue
      }
      const h=y<3?.795:1.3
      bar(62.929,y,z,.116,h,1.848,black)
      for(let k=-1.5;k<2;k++)box(62.86,y,z+k*.443,.038,h-.113,.39,'#35464a','glass')
      box(62.844,y-h/2,z,.28,.063,1.95,sill,'stone')
    }
  }
  const sheet=new T.PlaneGeometry()
  for(const side of [-1,1]){
    // Same wire gauge as the courts on the west avenue. Open above
    // the mesh to preserve the tall gap below the raked grandstand.
    const start=rearSteps.tip+.04
    const length=40-start,mid=(start+length/2)*side
    w.add(sheet,62.928,1.527,mid,length,2.82,1,'#ffffff',Math.PI/2,'球场菱形网',
      null,{x:0,y:0,w:length*7.52,h:19})
    for(const y of [.117,1.54,2.94])bar(62.925,y,mid,.06,.063,length,green)
    const poles=Math.ceil(length/2.5)
    for(let i=0;i<=poles;i++)bar(62.925,1.534,(start+i*length/poles)*side,.061,2.88,.064,green)
    w.hit(62.923,1.5,mid,.091,3,length)
    w.obstacles.at(-1).noVault=true
    bar(62.78,.76,mid,.128,.14,length,'#a2a29a')
    for(const t of [20,25,30,35]){
      const z=t*side
      if(t===20)continue
      if(t===30){
        // A small stainless drinking station, its splash guard and lean-to.
        w.wall(62.263,.502,z,.704,.883,2.62,'#afb8b4',0,'metal')
        bar(62.514,1.058,z,.124,.308,2.61,silver)
        bar(62.203,.948,z,.428,.018,2.48,'#596763')
        for(let j=-1.5;j<2;j++){
          const v=z+j*.594
          bar(61.905,.51,v,.016,.77,.568,'#c1c7c4')
          bar(62.307,1.146,v,.331,.035,.038,'#d6d5ce')
          bar(62.148,1.102,v,.039,.092,.04,silver)
        }
        for(let s of [-1,1])bar(62.758,1.36,z+1.32*s,.047,2.64,.047,green)
        w.tilt(62.14,2.671,z,1.57,.069,2.9,'#668377',0,.11,'metal')
      }else{
        for(let d of [-1.79,0,1.79])box(62.23,.273,z+d,.454,.46,.134)
        w.wall(62.23,.521,z,.56,.084,4.19,tile,0,'mosaic')
        for(let d=-1;d<=1;d++)w.seat(62.12,.563,z+d,-Math.PI/2,'长椅')
      }
    }
  }
}

function standRear(w){
  w.at(4,-140,-fieldAngle,()=>{
    const strip=(x,y,z,d,h,b,c,m='tiles')=>w.box(x,y,z,d,h,b,c,0,m)
    const pale='#e1dfd2',lintel='#d4cdc0'
    for(const z of [-15,15]){
      w.cyl(63.49,3.1,z,.054,.054,6.08,'#b9b6ad',8,'metal')
      for(let y of [.44,2.68,4.7,5.83])w.cyl(63.49,y,z,.072,.072,.046,silver,8,'metal')
    }
    // Black four-light windows and vertically paired compressors on
    // the side walls of the commentator booth, as seen from the track.
    for(const side of [-1,1]){
      // Free-standing hoop and weather hood of the PA loudspeaker.
      w.at(63.22,side*23.12,Math.PI/2,()=>{
        for(const x of [-.594,.594]){
          w.cyl(x,7.616,0,.039,.039,2.749,silver,10,'brushed')
          w.cyl(x,6.295,0,.087,.087,.087,dark,10,'metal')
        }
        for(let i=0;i<18;i++){
          const point=j=>[.594*cos(Math.PI*j/18),8.988+.594*sin(Math.PI*j/18),0]
          w.beam(...point(i),...point(i+1),.039,silver,9,'brushed')
        }
        strip(0,8.832,0,1.282,.061,.873,'#bfc6bf','brushed')
        w.tilt(0,8.473,-.109,.479,.628,.407,dark,0,0,'metal')
        strip(0,8.47,-.318,.422,.577,.019,'#172022','metal')
        for(let j=0;j<10;j++)strip(0,8.224+j*.054,-.329,.419,.008,.006,'#384243','metal')
        for(let s of [-1,1])strip(.274*s,8.668,-.034,.04,.327,.046,silver,'metal')
      })
      w.at(65.26,15.16*side,side===1?0:Math.PI,()=>{
        const u=-.55*side,l=1.244*side
        strip(u,8.41,0,2.67,1.714,.09,'#263432','metal')
        for(let j=-1.5;j<2;j++)strip(u+.649*j,8.41,.051,.595,1.549,.028,'#354348','glass')
        for(let y of [8.02,8.818]){
          strip(l,y,.12,.802,.608,.371,'#c5c4b3','metal')
          w.beam(l-.088*side,y,.308,l-.088*side,y,.333,.225,'#465150',16)
          for(let i=-4;i<=4;i++)strip(l-.088*side,y+i*.047,.342,.408,.012,.016,'#b9bbae','metal')
          strip(l,y-.335,.113,.89,.041,.46,'#737775','metal')
        }
        strip(l+.492*side,8.259,.214,.064,1.835,.062,ivory,'metal')
      })
    }
    // The short hooked roof ladder is high above the public landing.
    for(let d of [-1,1]){
      const x=63.583+d*.19
      w.beam(x,8.82,15.384,x,10.859,15.384,.025,silver,8,'metal')
      for(let y of [8.88,9.914])w.beam(x,y,15.063,x,y,15.384,.025,silver,8,'metal')
      for(let j=0;j<9;j++){
        const q=t=>[x,10.859+.231*sin(t*Math.PI/9),15.153+.231*cos(t*Math.PI/9)]
        w.beam(...q(j),...q(j+1),.024,silver,8,'metal')
      }
    }
    for(let i=0;i<9;i++)strip(63.583,8.925+.211*i,15.388,.387,.028,.04,silver,'metal')
    for(const side of [-1,1])rearStair(w,side)
    // A hedge follows the fence after the projecting stair landings.
    w.hit(63.492,.414,26.73,.481,.813,12.18)
    for(let z=20.832;z<=32.72;z+=.746)
      w.bush(63.492,.467,z,.31,.382+w.rand()*.183,.535,z%2>1?'#658445':'#466b35')
    // Narrow returns of the existing commentator booth.
    for(let y of [.35,3.19,6.22,9.74])strip(65.34,y,15.074,4.21,.202,.16,lintel)
    strip(67.314,4.92,15.06,.214,9.82,.213,pale)
  })
}

export function alumniWalk(w){
  const seed=w.seed,parent=w.name
  w.group('校友廊')
  w.seed=831983
  // A level apron joins the curved edge to the cross street and the
  // approach behind the east lecture hall. The old diagonal is removed.
  w.box(46.52,.015,-70.62,13.71,.072,7.02,'#d5c8b1',0,'stone')
  w.box(51.68,.012,-77.57,4.45,.073,8.33,'#d5c8b1',0,'stone')
  w.box(36.42,.013,-65.15,12.15,.074,5.12,'#d6c9b3',0,'stone')
  w.at(X,Z,0,()=>{
    courtyard(w)
    spiral(w)
  })
  for(let [x,z,r] of [[36.22,-70.68,3.42],[49.6,-84.97,3.66]]){
    w.cyl(x,.12,z,.964,.964,.236,'#918d80',24,'granite')
    w.cyl(x,.235,z,.875,.875,.04,'#554c3f',24)
    w.hit(x,1.62,z,.447,3.24,.447)
    broadleaf(w,x,z,r*1.54,r,false,false)
    for(let j=0;j<9;j++){
      const a=turn*j/9
      w.bush(x+.58*cos(a),.366,z+.58*sin(a),.321,.241,.311,j%2?'#6d883f':'#7a8a41')
    }
  }
  w.group('田径场看台')
  standRear(w)
  trackWalk(w)
  w.group(parent)
  w.seed=seed
}
