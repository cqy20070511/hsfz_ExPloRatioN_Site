// t increases southward from z=3. V increases inward from |x|=38.
// The four outer rooms keep clearance for their neighbour’s little balcony.
// its corridor facade runs in reverse, so both rows face south for lessons.
export const angle=34*Math.PI/180,scale=.95,pitch=11.57,edge=2.28
export const rise=.14, stepZ=30.52
export const outerAngle=30*Math.PI/180
export const bays=Array.from({length:5},(_,i)=>{
  const q=i===4?-1:1, start=i===4?10.49:-20.24+pitch*i, base=i===4?7.78:0
  const a=i===4?angle:outerAngle,C=Math.cos(a),S=Math.sin(a)
  return {q,start,base,C,S,a,length:10*scale*C,depth:10*scale*S,end:i===4?10.04:i===3?24.22-start:pitch}
})
export const aperture=[[2.85,2.26],[2.85,-.311],[5.95,-2.11],[8.48,2.26]]
export const along=({start,end,q},t)=>start+(q>0?t:end-t)
export const bayT=({start,end,q},t)=>q>0?t-start:end+start-t
export function coords(s,i,u,v){
  const b=bays[i],{C,S}=b,L=(5+s*u)*scale,H=(v-2.27)*scale
  return [along(b,C*L+S*H),b.base+b.q*(1.04-S*L+C*H)]
}
export function roomPoint(s,i,u,v){
  const [t,V]=coords(s,i,u,v)
  return [s*(38-V),t+3]
}
export const frontSign=(s,i)=>s*bays[i].q
export const yawDelta=(s,i)=>-s*bays[i].a-(i===4?Math.PI:0)
export const lessonYaw=(s,i=0)=>s*(Math.PI-bays[i].a)
export function withRoom(w,s,i,fn){
  const [t,V]=coords(s,i,0,0)
  w.at(s*t,V,-yawDelta(s,i),()=>w.planScale(scale,fn))
}
export function roomAt(x,z,inset=0){
  const V=38-Math.abs(x),t=z-3
  for(let i=0;i<5;i++){
    const b=bays[i],{C,S}=b,dt=bayT(b,t),dv=(V-b.base)*b.q-1.04
    const u=(C*dt-S*dv)/scale-5,v=(S*dt+C*dv)/scale+2.27
    if(Math.abs(u)<5.02-inset && v>=-6.04+inset && v<=2.3-inset)return i
  }
  return -1
}
// end=+1 is always the front, approached from the south.
export function approach(s,i,end){
  const b=bays[i],u=frontSign(s,i)*end*3.655
  const A=roomPoint(s,i,u,3.25), B=roomPoint(s,i,u,.45)
  const t=along(b,end*b.q===1?(i===3?9.12:9.45):1.74)
  return [[s*34.42,t+3],[s*(38-(b.q===1?2.74:5.05)),t+3],A,B]
}
export function inWell(x,z){
  const v=38-Math.abs(x),t=z-3
  for(const b of bays){
    const U=bayT(b,t),V=b.q*(v-b.base)
    if(U<2.85||U>8.48||V>2.26)continue
    if(V>-.311-(U-2.85)*1.799/3.10&&V> -2.11+(U-5.95)*4.37/2.53)return true
  }
  return false
}

// Both openings share the width measured BETWEEN the inside edges of the rear jambs.
// The chamfer connects two cuts of equal length, one on each neighbouring wall.
export const jamb=.112,jambIn=2.81,jambOut=4.50
export const doorWidth=jambOut-jambIn-jamb,halfDoor=doorWidth/2,cut=1.24
export const cornerOrigin=front=>[-front*(5-cut/2),-6+cut/2]
export function terrace(s,i){
  const front=frontSign(s,i),[x,z]=roomPoint(s,i,...cornerOrigin(front))
  const a=-s*Math.PI/2-yawDelta(s,i)+front*Math.PI/4,c=Math.cos(a),sn=Math.sin(a)
  return {s,i,x,z,a,c,sn,
    pt:(u,v)=>[x+scale*(u*c+v*sn),z+scale*(v*c-u*sn)],
    local:(X,Z)=>[((X-x)*c-(Z-z)*sn)/scale,((Z-z)*c+(X-x)*sn)/scale]}
}
export const terraces=[-1,1].flatMap(s=>bays.map((b,i)=>terrace(s,i)))
export function balconyAt(x,z){
  for(let t of terraces){
    const dx=x-t.x,dz=z-t.z
    if(dx*dx+dz*dz<(halfDoor*scale)**2&&dx*t.sn+dz*t.c<-.012)return t
  }
}

// One plan for the rendered slabs, the floor selector and the walked surface.
// Wing-local [t,V] maps to world [side*(38-V),3+t]. The north return
// meets the stair tower at |x|=43, then the chamfer of classroom 01.
export const northLanding=[
  [-25,edge],[bays[0].start,edge],coords(1,0,-5,2.27),coords(1,0,-5,-6+cut),[-25,-5]
]
export function approachSlab(i){
  const {length,end,depth}=bays[i]
  return [[0,edge],[0,1.04],[length,1.04-depth],[end,i>=3?1.04-depth:1.04],[end,edge]]
}
export const classroomSlab=r=>[[5*r,-6+cut],[(5-cut)*r,-6],[-r*5.05,-6],[-r*5.05,2.27],[5*r,2.27]]

// Fill the former blind bay beside the lift all the way to the *actual*
// south gable of room 05. This footprint is shared with the floor selector.
export function courtEdge(s){
  const A=roomPoint(s,4,-s*5,-6), B=roomPoint(s,4,-s*5,2.27)
  return [A,B,[s*32.5,B[1]],[s*32.5,28],[s*35.72,28],[s*35.72,27.22],
    [s*36.6,27.22],[s*36.6,stepZ],[s*28.16,stepZ]]
}
// The fifth classroom faces the other way. All three infill pieces use
// the very same footprints for rendering and for the player's feet.
export function innerCorner(s){
  const [ta,va]=coords(s,4,5*s,2.27),[tb,vb]=coords(s,4,5*s,-6+cut)
  const back=bays[4].start
  return [[s*4.4,5.5],[s*10.567,13.253],[s*tb,vb],[s*ta,va],[s*back,va],[s*back,5.5]]
}
export function galleryOutline(s,i){
  const b=bays[i]
  return approachSlab(i).map(([u,v])=>[s*along(b,u),b.base+b.q*v])
}
export const hall={start:-25,end:25,inner:5.5,outer:edge}
const innerDecks=[innerCorner(1),galleryOutline(1,4),
  classroomSlab(1).map(([u,v])=>coords(1,4,u,v)),
  courtEdge(1).map(([x,z])=>[z-3,38-x])]

// The bounding rectangle of the sawtooth facade includes several open-air
// wedges. Only accept actual slab footprints and the separate round balconies.
export const outerDecks=[northLanding]
for(let i=0;i<4;i++){
  outerDecks.push(galleryOutline(1,i),classroomSlab(-1).map(([u,v])=>coords(1,i,u,v)))
}
function onSlab(poly,t,V){
  let inside=false
  for(let j=0,k=poly.length-1;j<poly.length;k=j++){
    const a=poly[k],b=poly[j]
    if(t>=Math.min(a[0],b[0])-1e-7&&t<=Math.max(a[0],b[0])+1e-7&&
       V>=Math.min(a[1],b[1])-1e-7&&V<=Math.max(a[1],b[1])+1e-7&&
       Math.abs((t-a[0])*(b[1]-a[1])-(V-a[1])*(b[0]-a[0]))<1e-7)return true
    if((a[1]>V)!==(b[1]>V)&&t<a[0]+(V-a[1])*(b[0]-a[0])/(b[1]-a[1]))inside=!inside
  }
  return inside
}
export function outerFloor(x,z){
  const t=z-3,V=38-Math.abs(x)
  if(t>=hall.start&&t<=hall.end&&V>=hall.outer&&V<=hall.inner)return true
  // Check the court on both sides of the hall; it wraps around the water dispensers.
  if(V>=1.39&&t>4.39)for(const poly of innerDecks)if(onSlab(poly,t,V))return true
  if(V<=edge+.001)for(const poly of outerDecks)if(onSlab(poly,t,V))return true
  // Include the threshold itself. balconyAt deliberately excludes this
  // narrow strip to keep the location label stable while crossing the door.
  for(const t of terraces){
    const dx=x-t.x,dz=z-t.z
    if(dx*dx+dz*dz<=(halfDoor*scale)**2&&dx*t.sn+dz*t.c<=.015)return true
  }
  return false
}

// North edge of Jinde's open porch. Grade eases into both lift lobbies.
export function jindeHeight(x,z){
  const a=Math.abs(x)
  if(z<37.146||z>40.64||a<6.78||a>25.76)return .069
  const blend=Math.min(1,(a-6.78)/2,(25.76-a)/2)
  return .069+(z<37.486?.07:.14)*blend
}
