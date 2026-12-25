import {tree} from './grounds.js'

// The court-facing bay, seen from under the skylight in the 2023 graduation film.
// Coordinates are relative to the shutter. Keep two parallel pedestrian lanes open.
const frame='#795744',edge='#483c34',copper='#a56043',cream='#fff2d6',feet='#aaa295'
function fan(w,x,z,phase){
  const ivory='#eee9da'
  w.cyl(x,3.86,z,.085,.048,.108,ivory,12)
  w.cyl(x,3.541,z,.016,.016,.675,ivory,8)
  w.cyl(x,3.219,z,.079,.135,.074,ivory,16)
  w.cyl(x,3.135,z,.134,.11,.099,'#cac6b9',16,'metal')
  w.cyl(x,3.076,z,.113,.059,.053,ivory,16)
  for(let i=0;i<3;i++)w.at(x,z,phase+i*Math.PI*2/3,()=>{
    w.box(0,3.13,.139,.052,.027,.127,ivory)
    w.tilt(0,3.127,.411,.139,.018,.494,ivory,0,.145)
  })
}
function column(w,x,z){
  w.wall(x,2,z,.354,3.84,.354,frame,0,'metal')
  for(let a=0;a<4;a++)w.at(x,z,a*Math.PI/2,()=>{
    for(let k=-2;k<=2;k++)w.box(k*.071,2.019,.181,.054,3.605,.024,k%2?copper:'#bb7958',0,'metal')
    w.box(0,.212,.19,.381,.042,.025,'#746359',0,'brushed')
  })
  w.box(x,.139,z,.407,.142,.407,feet,0,'granite')
  w.box(x,3.828,z,.51,.176,.509,frame,0,'metal')
}
function notice(w){
  // Small free-standing board just inside the right pier. The copy is illustrative.
  const metal='#bbbdb6'
  w.at(3.592,1.294,-.24,()=>{
    w.hit(0,.72,0,.689,1.29,.517)
    for(const s of [-1,1]){
      for(const d of [-1,1]){
        w.beam(s*.29,.076,.241*d,s*.29,1.42,0,.018,metal,8,'brushed')
        w.cyl(s*.29,.09,.24*d,.023,.027,.046,edge,8)
      }
      w.beam(s*.29,.574,-.144,s*.29,.574,.144,.008,edge,6)
    }
    w.tilt(0,.937,.09,.686,1.008,.048,metal,-.177,0,'brushed')
    w.tilt(0,.937,.118,.649,.964,.019,'#fffdf5',-.177)
    const face=y=>.14-(y-.937)*.179
    w.box(0,1.329,face(1.329),.559,.012,.017,'#ae4338')
    w.sign('温馨提示',0,1.223,face(1.223)+.016,.438,.098,'#a44134','transparent')
    for(const [s,y] of [['请有序排队',1.082],['结账后请带好随身物品',.984]])w.sign(s,0,y,face(y)+.01,.498,.055,'#454a46','transparent')
    for(let j=-1;j<=1;j++){
      const x=.116*j,y=.749-j*.024
      w.tilt(x,y,face(y),.084,.176,.011,['#8ebbb4','#e3bc72','#db7b65'][j+1],-.177)
      w.tilt(x,y+.092,face(y+.092),.095,.019,.018,'#716b5b',-.177)
      w.beam(x,y+.092,face(y+.092),x+.022,y+.144,face(y+.144),.006,edge,6)
    }
    w.box(0,.549,face(.549),.562,.026,.018,'#938368')
  })
}
export function shopFront(w){
  const seed=w.seed
  const b=(x,y,z,W,Y,Z,c,m='metal')=>w.box(x,y,z,W,Y,Z,c,0,m)
  b(0,3.825,-4.484,9.639,.19,9.982,'#d79a8c','tiles')
  b(0,3.94,-4.483,9.726,.065,10.048,'#977467','granite')
  for(let s of [-1,1]){
    b(4.665*s,3.568,-4.639,.135,.356,9.548,'#dda795','tiles')
    b(4.685*s,3.319,-4.658,.149,.074,9.447,edge)
    for(let i=-5;i<=5;i++)b(4.113*s+i*.057,1.845,.21,.039,2.679,.018,'#994830')
  }
  b(0,3.407,.218,9.44,.875,.56,'#873c2f','wood')
  for(let k=-15;k<=15;k++)b(k*.303,3.404,.502,.295,.769,.019,k%3?'#904435':'#8e4030','wood')
  for(let y of [3.012,3.81])b(0,y,.487,9.48,.056,.116,'#5a3028')
  for(const [i,c] of [...'小卖部'].entries()){
    const x=(i-1)*.609
    w.sign(c,x+.017,3.39,.531,.464,.442,'#53261b','transparent')
    w.sign(c,x,3.407,.541,.464,.442,cream,'transparent')
  }
  // Roof: tall main beams below a finer metal grid. Polycarbonate panes admit daylight.
  const start=-11.42,span=16.24,cx=start+span/2
  for(const z of [.048,3.37]){
    b(cx,3.985,z,span,.278,.235,frame)
    b(cx,3.89,z,span,.041,.248,'#b09172')
  }
  for(let x of [-10.86,-4.174,4.174]){
    column(w,x,3.37)
    b(x,3.979,1.91,.237,.271,3.91,frame)
  }
  column(w,-10.86,.048)
  for(let i=0;i<=14;i++)b(start+span*i/14,4.101,1.881,.072,.136,3.899,edge)
  for(let j=0;j<=5;j++)b(cx,4.125,-.02+j*.76,span+.077,.079,.055,edge)
  b(cx,4.181,1.88,span,.029,3.81,'#b1c6c9','东廊天窗')
  b(cx,4.1,3.813,span+.124,.224,.095,frame)
  for(let i=0;i<7;i++){
    const x=start+span*(i+.5)/7
    b(x,4.097,3.863,span/7-.015,.183,.014,'#b89b77')
    b(x,3.813,3.316,1.024,.062,.106,edge)
    b(x,3.778,3.316,.953,.015,.069,'#fff3d3','light')
  }
  for(let x of [-7.46,-1.783,2.063]){
    b(x,3.986,1.595,.092,.146,3.02,frame)
    fan(w,x,1.535,.433*x)
  }
  notice(w)
  // Low stone curb between the shop and the drinking area.
  w.wall(5.826,.239,.325,2.342,.336,2.056,'#b1a798',0,'granite')
  b(5.826,.413,.325,2.397,.064,2.101,'#cec8b6','stone')
  b(5.826,.443,.325,2.146,.035,1.857,'#493d2b','stone')
  for(let j=0;j<8;j++)for(let k=0;k<6;k++){
    if(j>1&&j<6&&k>1&&k<4)continue
    w.bush(4.896+j*.262,.59,.315+(k-2.5)*.291,.229,.17+w.rand()*.083,.21,w.pick(['#759236','#607a27','#879638','#526c2c']))
  }
  tree(w,6.294,.089,3.293,false,true)
  w.seed=seed
}
