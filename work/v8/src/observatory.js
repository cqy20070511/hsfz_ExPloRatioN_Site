import * as T from 'three'

const {sin,cos,PI:pi}=Math
const steel='#b1bbbd', iron='#4b6570', white='#f4f1e8', dark='#243744', brass='#cd9550'
const base=2.94, R=3.26

// Separate hemishells with an actual north-facing opening. Rotate the sphere's
// polar axis onto X so the shutter rails stay parallel from the rim to zenith.
function dome(w){
  const half=Math.asin(.612/R),turn=new T.Quaternion().setFromAxisAngle(new T.Vector3(0,0,1),pi/2)
  function skin(theta,length,sweep){
    const g=new T.SphereGeometry(1,40,15,pi/2,sweep,theta,length)
    w.add(g,0,base,0,R,R,R,'#c0d0d9',0,'metal',turn)
    const idx=g.index.array,n=g.attributes.normal.array
    for(let i=0;i<idx.length;i+=3)[idx[i],idx[i+1]]=[idx[i+1],idx[i]]
    for(let i=0;i<n.length;i++)n[i]*=-1
    w.add(g,0,base,0,R-.05,R-.05,R-.05,'#526372',0,'plain',turn)
    g.dispose()
  }
  skin(0,pi/2-half,pi);skin(pi/2+half,pi/2-half,pi);skin(pi/2-half,half*2,pi/2)
  for(const s of [-1,1]){
    const r=Math.sqrt(R*R-.612*.612)
    for(let k=0;k<32;k++){
      let a=k*pi/32,b=(k+1)*pi/32
      w.beam(s*.612,base+r*sin(a),r*cos(a),s*.612,base+r*sin(b),r*cos(b),.069,steel,8,'metal')
    }
    // Raised meridians end where they reach the shutter.
    for(let j=1;j<22;j++){
      const a=j*pi/22,m=Math.min(1,.612/(R*sin(a)))
      if(m===1)continue
      const at=b=>[s*R*sin(a)*cos(b),base+R*sin(b),R*cos(a)*cos(b)]
      for(let i=0;i<13;i++){
        const t=Math.acos(m)/13
        w.beam(...at(t*i),...at(t*(i+1)),.022,'#98a9b2',6,'metal')
      }
    }
  }
  for(let i=0;i<48;i++)w.at(0,0,(i+.5)*pi/24,()=>{
    w.box(0,base-.185,3.235,.433,.389,.104,iron)
  })
  w.box(0,base+R-.036,0,1.293,.121,.127,iron)
  for(const [h,r,c] of [[-.34,3.31,iron],[-.17,3.36,steel],[-.071,3.295,'#85959d']]){
    w.add(new T.CylinderGeometry(1,1,1,56,1,true),0,base+h,0,r,.19,r,c,0,'metal')
  }
}
function telescope(w){
  // Pier, polar axis, declination bearing and counterweight.
  const ring=(y,r,h,c)=>w.cyl(0,y,0,r,r,h,c,24,'metal')
  ring(.054,.71,.109,iron);ring(.136,.53,.095,steel)
  w.cyl(0,.682,0,.203,.437,1.041,'#d8e1e5',24,'paint')
  for(let i=0;i<8;i++)w.cyl(.596*sin(i*pi/4),.116,.596*cos(i*pi/4),.035,.035,.057,steel,6,'metal')
  ring(1.151,.268,.122,iron);ring(1.242,.236,.079,brass)
  w.beam(0,1.229,.207,0,1.751,-.186,.174,dark,24,'metal')
  w.beam(.301,1.59,-.068,-.753,1.59,-.068,.056,steel,12,'metal')
  w.beam(-.681,1.59,-.068,-.476,1.59,-.068,.198,iron,18,'metal')
  w.beam(-.609,1.59,-.068,-.569,1.59,-.068,.201,brass,18,'metal')
  w.beam(0,1.58,-.068,0,1.95,0,.137,iron,16)
  w.hit(0,1.055,0,1.25,2.11,1.24)
  w.hit(0,1.35,.783,.609,.922,.689)
  const angle=.884,h=2.05
  function tube(a,b,r,c,x=0,lift=0){
    w.beam(x,h+a*sin(angle)+lift, -a*cos(angle),x,h+b*sin(angle)+lift,-b*cos(angle),r,c,28,'metal')
  }
  tube(-.873,1.397,.226,'#f6f4df')
  for(const t of [-.819,-.27,.309,1.18])tube(t,t+.083,.249,iron)
  tube(1.24,1.688,.267,'#e2e5df');tube(1.623,1.717,.279,dark)
  tube(1.716,1.719,.227,'#355a87');tube(-1.049,-.872,.157,iron)
  tube(-1.316,-1.041,.078,steel);tube(-1.366,-1.284,.091,brass)
  tube(-1.488,-1.368,.069,dark)
  for(let t of [-.66,-.331])w.beam(0,h+t*sin(angle),-t*cos(angle),.254,h+t*sin(angle)+.171,-t*cos(angle),.034,iron,8)
  tube(-.769,-.103,.061,'#f8eddb',.255,.171);tube(-.879,-.731,.047,dark,.255,.171)
  w.beam(-.24,1.016,.032,-.275,1.223,.31,.016,dark)
  w.box(-.275,1.223,.337,.151,.268,.074,iron)
  w.box(-.275,1.277,.376,.132,.091,.01,'#85c3ca',0,'light')
  for(let x of [-.31,-.24])for(let y of [1.14,1.18])w.box(x,y,.379,.022,.021,.01,white)
  // North mark and graduations around the instrument.
  for(let i=0;i<48;i++)w.at(0,0,i*pi/24,()=>{
    w.box(0,.012,1.39,.033,.012,i%4?.074:.192,i%12?steel:brass)
    w.box(0,.009,1.499,.204,.009,.026,brass)
  })
}

function skyChart(w){
  // Small, schematic finder chart on the inside north wall.
  const navy='#18334b',line='#8caaba',gold='#ffe2a3'
  w.box(0,1.573,-2.81,1.786,1.044,.094,'#926838',0,'oak')
  w.box(0,1.573,-2.757,1.724,.979,.018,navy)
  w.sign('北 天 寻 星 图',0,1.951,-2.739,1.043,.163,gold,navy)
  for(let i=0;i<121;i++){
    let x=.817*sin(i*12.3)*sin(2.54*i),y=1.488+.334*cos(5.841*i)
    w.box(x,y,-2.745,.005+i%4*.001,.007,.003,line)
  }
  for(const path of [
    [[-.745,1.551],[-.656,1.64],[-.551,1.646],[-.459,1.569],[-.462,1.444],[-.321,1.394],[-.273,1.541],[-.459,1.569]],
    [[.28,1.49],[.425,1.433],[.47,1.544],[.595,1.522],[.674,1.676]]
  ]){
    for(const [i,[x,y]] of path.entries()){
      if(i)w.beam(...path[i-1],-2.737,x,y,-2.737,.004,line,5,'light')
      w.beam(x,y,-2.735,x,y,-2.732,.012+i%2*.003,'#f3faff',9,'light')
    }
  }
  w.beam(0,1.586,-2.74,0,1.586,-2.72,.025,gold,12,'light')
  w.sign('北极星',0,1.482,-2.731,.244,.089,gold,navy)
  w.sign('北斗七星',-.488,1.249,-2.731,.361,.098,'#ddefff',navy)
  w.sign('仙后座',.462,1.249,-2.731,.307,.098,'#ddefff',navy)
}
function drum(w){
  const n=48,d=2*pi/n,r=3.07,L=2*r*Math.tan(d/2)
  for(let i=0;i<n;i++)w.at(0,0,(i+.5)*d,()=>{
    const gap=i<2||i>=n-2
    if(!gap){
      const window=[7,8,15,16,31,32,39,40].includes(i)
      if(window){
        w.box(0,1.59,r,L+.007,1.013,.061,'#63869a',0,'glazing')
        w.box(0,.55,r,L+.012,1.1,.192,white,0,'ceramic')
        w.box(0,1.09,r,L+.027,.072,.361,'#83868a',0,'granite')
        w.box(-L/2,1.596,r,.035,1.04,.1,dark)
      }else w.box(0,1.034,r,L+.019,2.068,.19,white,0,'ceramic')
      w.box(0,.148,r,L+.024,.27,.244,'#988b79',0,'granite')
      w.hit(0,1.312,r,L+.012,2.624,.195)
    }
    w.box(0,2.31,r,L+.02,.505,.198,white,0,'ceramic')
    w.box(0,2.555,3.296,L+.085,.144,.827,'#cbbca9',0,'stone')
    w.box(0,2.627,3.66,L+.088,.126,.105,white)
    for(const y of [2.903,3.324])w.box(0,y,3.641,L+.082,.044,.038,iron,0,'metal')
    if(i%2===0)w.cyl(0,2.993,3.642,.026,.026,.685,iron,7,'metal')
  })
  for(const s of [-1,1]){
    w.wall(s*.808,1.032,3.028,.085,2.065,.261,'#245168')
    w.wall(s*.896,1.023,2.598,.077,2.046,.829,'#3776a1')
    for(let i=0;i<7;i++)w.box(s*.849,.278+i*.073,2.594,.027,.033,.595,'#184369')
    w.box(s*.833,.992,2.311,.065,.096,.048,brass,0,'metal')
  }
  w.box(0,2.295,3.209,1.731,.409,.126,'#705e3c')
  w.sign('天  文  台',0,2.293,3.281,1.652,.355,'#ffebad','#15435b')
  skyChart(w)
  dome(w)
  telescope(w)
}

export function observatory(w,{X0,X1,X2,Z0,Z1,Z2,edgeZ}){
  const edge=27.96
  // Parapets cover the roof perimeter and follow the L-shaped stair cut-outs.
  function guard(x,z,X,Z,outer=false){
    const len=Math.hypot(X-x,Z-z),n=Math.ceil(len/1.47),h=outer?.448:.183
    w.at((x+X)/2,(z+Z)/2,Math.atan2(z-Z,X-x),()=>{
      w.box(0,h/2,0,len+.088,h,.167,white,0,'ceramic')
      w.box(0,h,0,len+.104,.066,.224,'#bda88c',0,'stone')
      w.hit(0,.579,0,len+.09,1.158,.169)
      for(const y of [h+.165,.889,1.142])w.beam(-len/2,y,0,len/2,y,0,y>1?.042:.019,iron,8,'metal')
      for(let i=0;i<=n;i++)w.cyl((i/n-.5)*len,(h+1.142)/2,0,.026,.026,1.142-h,iron,6,'metal')
    })
  }
  const slab=(l,r,u,v)=>w.wall((l+r)/2,-.17,(u+v)/2,r-l,.34,v-u,'#dad8cf',0,'stone')
  w.box(0,-.143,Z0,56.2,.302,.255,white,0,'ceramic')
  slab(-28.1,28.1,Z2,9.01)
  slab(-X1,X1,Z1,Z2)
  slab(-X0,X0,Z0,Z1)
  for(const z of [Z0,edgeZ])guard(-edge,z,edge,z,true)
  for(const s of [-1,1]){
    slab(s<0?-28.1:X2,s<0?-X2:28.1,Z0,Z2)
    guard(s*edge,Z0,s*edge,edgeZ,true)
    guard(s*X2,Z0,s*X2,Z2)
    guard(s*X1,Z1,s*X1,Z2)
    guard(s*X0,Z1,s*X1,Z1)
    guard(s*X0,Z0,s*X0,Z1)
    w.at(7.88*s,.73,0,()=>{
      for(const d of [-1,1])w.wall(1.465*d,1.258,0,.076,2.516,.109,iron)
      w.box(0,2.478,0,3.053,.38,.131,'#f2ebda')
      w.sign('↓   五楼    /    实验室',0,2.483,.077,2.292,.313,'#fff6dd','#245761')
      w.sign(s===1?'天文台    ↗':'↖    天文台',0,2.483,-.077,2.292,.313,'#fff6dd','#245761',pi)
    })
    // Open louvred frames at either end of the terrace.
    w.at(s*23.21,-1.952,0,()=>{
      for(const x of [-3.18,0,3.18])for(const z of [-3.435,3.435]){
        w.wall(x,1.193,z,.179,2.386,.174,white,0,'ceramic')
        w.box(x,.237,z,.312,.474,.319,'#d1c2a8',0,'stone')
      }
      for(const z of [-3.435,0,3.435])w.box(0,2.428,z,7.159,.197,.122,steel)
      for(let i=-6;i<=6;i++)w.box(i*.562,2.562,0,.083,.114,7.525,white)
    })
    for(let i=1;i<=4;i++)w.box(s*(6+i*4.62),.005,.635,.028,.008,16.05,'#a6998d')
  }
  w.at(0,1.25,0,()=>drum(w))
}
