import {Shape,ShapeGeometry} from 'three'
import {courtEdge} from './plan.js'

// Image references: school albums 5050/04,07, 4131/04 (north bridge and
// outer bays), 5037/00, 5144/01 (stairs and low rails). All sizes inferred.
// Work in absolute wing coordinates so that lettering stays right-reading.
const pi=Math.PI, cream='#f4ecdb', biscuit='#dfcba8', lintel='#f0efe6',
      jade='#14504e', trim='#789e9e', nickel='#bfc8c5', edge='#7e7669'
function finish(w,s,outline,y,col,mat='terrazzo'){
  const shape=new Shape()
  for(const [i,[x,z]] of outline.entries())shape[i?'lineTo':'moveTo'](s*x,-z)
  shape.closePath()
  w.add(new ShapeGeometry(shape).rotateX(-pi/2),0,y,0,1,1,1,col,0,mat)
}
function strip(w,s,x,z,X,Z,y,h,b,col,mat='plain'){
  w.box(s*(x+X)/2,y,(z+Z)/2,Math.hypot(X-x,Z-z),h,b,col,-s*Math.atan2(Z-z,X-x),mat)
}
function pier(w,x,z,h,r=.314){
  w.cyl(x,(h+.068)/2,z,r,r,h-.068,'#e4cda7',24,'reeds')
  w.cyl(x,.157,z,r+.008,r+.018,.18,'#918271',24,'granite')
  w.cyl(x,.251,z,r+.012,r+.015,.021,'#c8bca6',24)
  w.cyl(x,h-.147,z,r+.024,r,.211,biscuit,24,'reeds')
  w.hit(x,h/2,z,r*1.92,h,r*1.92)
}
function tube(w,x,z,y,a=0){
  w.at(x,z,a,()=>{
    w.box(0,y+.054,0,1.27,.088,.234,'#b5b9ae',0,'metal')
    for(const v of [-.058,.058]){
      w.box(0,y-.008,v,1.18,.04,.052,'#fffae6',0,'light')
      for(const i of [-1,1])w.box(i*.6,y,v,.039,.046,.073,'#7d837c')
    }
  })
}
// Small, two-sided signs. Arrows are set for an observer facing each side.
function marker(w,x,z,y,a,front,back){
  w.at(x,z,a,()=>{
    for(const u of [-.706,.706])w.cyl(u,y+.41,0,.012,.012,.555,nickel,7,'metal')
    w.box(0,y,0,2.057,.354,.076,'#a6a99e',0,'brushed')
    for(const t of [1,-1])w.at(0,0,t<0?pi:0,()=>{
      w.box(0,y,.04,2.012,.322,.015,jade)
      w.box(-.739,y,.051,.394,.27,.009,'#eddfbc')
      w.sign('1F',-.738,y,.058,.296,.22,jade,'#eddfbc')
      w.sign(t>0?front:back,.204,y,.054,1.455,.24,'#fffce8',jade)
    })
  })
}
// Long bed on the edge of the teaching block, with a short steel handrail
// above a polished lip. No enclosing rails across the mouths of passages.
function bed(w,x,z,span,a){
  w.at(x,z,a,()=>{
    w.wall(0,.247,0,span,.372,.82,'#94a09c',0,'granite')
    w.box(0,.447,0,span+.058,.073,.881,'#d0d1bc',0,'stone')
    w.box(0,.481,0,span-.192,.03,.674,'#50663b',0,'grass')
    const len=span/2-.049
    for(const i of [-1,1]){
      w.beam(-len,.752,i*.381,len,.752,i*.381,.024,nickel,8,'steel')
      w.beam(i*len,.752,-.381,i*len,.752,.381,.024,nickel,8,'steel')
      const n=Math.ceil(span/1.36)
      for(let k=0;k<=n;k++)w.cyl(len*(2*k/n-1),.614,i*.381,.018,.018,.273,nickel,7,'steel')
    }
    const n=Math.ceil(span*4.68)
    for(let k=0;k<n;k++){
      w.bush((k/(n-1)-.5)*(span-.48),.56+w.rand()*.052,(k%2-.5)*.28,.242,.152,.226,w.pick(['#88a348','#6c8a39','#62873b','#537539']))
    }
  })
}
function northCorner(w,s,title){
  const x=26.92*s
  // Walk around the recessed service bay or through the original stair passage.
  // Keep the triangular infill beneath the projecting classroom flush with
  // the same world-projected five metre terrazzo repeats as the main hall.
  finish(w,s,[[25.49,-31.01],[28.08,-31.01],[28.08,-22],[25.49,-22]],.074,'#fffdf8')
  finish(w,s,[[25.49,-22],[32.5,-22],[32.5,-13.97]],.069,'#fffdf8')
  w.box(25.72*s,3.65,-26.52,.434,.536,9.2,biscuit,0,'ceramic')
  w.box(25.47*s,3.394,-26.52,.058,.084,9.21,trim)
  for(const z of [-30.57,-26.43,-22.29]){
    pier(w,25.83*s,z,3.548)
    w.box(x,3.683,z,2.49,.409,.264,lintel)
  }
  for(const z of [-28.5,-24.35])tube(w,x,z,3.625,pi/2)
  w.box(28.057*s,.177,-26.5,.059,.205,8.948,edge,0,'granite')
  w.box(25.582*s,.075,-26.49,.131,.007,8.98,edge,0,'granite')
  // The outer face has two recessed dark louvres with glazed tile surrounds.
  for(const z of [-28.584,-24.353])w.at(28.053*s,z,-s*pi/2,()=>{
    w.box(0,2.437,0,3.481,1.069,.057,'#42413d')
    for(let k=0;k<9;k++)w.tilt(0,2.03+k*.102,.064,3.376,.099,.046,'#967261',-.46,0,'metal')
    for(let i of [-1,0,1])w.box(i*1.691,2.433,.088,.043,1.038,.068,'#705a4e')
    w.box(0,1.893,.052,3.555,.066,.18,'#bdb7aa',0,'granite')
  })
  bed(w,s*24.307,-26.415,6.282,pi/2)
  // Concrete return beam and the service runs below the angled corner.
  w.box(s*29.06,3.516,-21.962,6.731,.341,.316,lintel)
  for(const q of [0,.169]){
    w.beam(26.24*s,3.162,-21.511+q,36.17*s,3.162,-21.511+q,q?.051:.069,nickel,10,'metal')
    for(const u of [26.52,29.92,33.38,35.98])w.box(u*s,3.262,-21.51+q,.041,.368,.168,'#858a83',0,'metal')
  }
  tube(w,30.3*s,-20.33,3.251)
  // Visually close the base of the tower across its north face. The passage
  // at z=-32.48 is open to the sky beyond the drip edge.
  w.box(30.19*s,3.593,-30.923,4.67,.577,.386,biscuit,0,'ceramic')
  w.box(30.26*s,.176,-31.013,4.385,.218,.061,edge,0,'granite')
  w.box(30.21*s,2.62,-31.025,3.515,.794,.069,'#595e5a')
  for(let k=0;k<7;k++)w.tilt(30.21*s,2.33+.096*k,-31.091,3.473,.049,.107,'#9eaa9f',.48,0,'metal')
  for(let d of [-1,1])w.box((30.21+.581*d)*s,2.628,-31.113,.032,.791,.088,nickel)
  marker(w,34.48*s,-33.64,2.888,0,'↑  格物楼   ·   阶梯教室','↑  '+title+'   ·   进德楼')
  bridgeFoot(w,s)
}

// The arched green gallery is on 2F. The short branch below it meets the
// steps of the tiered hall, with the through lane passing BEFORE the risers.
function bridgeFoot(w,s){
  const stone='#dfd6c5', blue='#7a9fa0'
  const apron=[[33.1,-34],[35.9,-34],[35.9,-38.73],[36.37,-39.4],[35.3,-39.4],[31.7,-39.4],[31.7,-40.98],[25.29,-40.98],[25.29,-38.73],[33.1,-38.73]]
  finish(w,s,apron,.069,stone,'stone')
  finish(w,s,[[25.29,-40.98],[27.62,-40.98],[27.62,-43.34],[25.29,-43.34]],.069,stone,'stone')
  for(const x of [33.175,35.825]){
    w.box(s*x,.071,-36.389,.084,.005,4.79,edge,0,'granite')
    w.box(s*x,3.587,-36.427,.134,.22,5.021,blue,0,'ceramic')
    w.box(s*x,3.468,-36.427,.141,.036,5.027,'#46686c')
  }
  for(const u of [-38.81,-36.412,-34.16])w.box(34.5*s,3.573,u,2.585,.226,.179,cream)
  w.box(s*34.5,3.723,-36.46,2.545,.124,4.92,'#cee0d9')
  tube(w,s*34.5,-36.46,3.592,pi/2)
  w.lamps.push([34.5*s,-36.46,3.55])
  for(const x of [26.45,30.68])tube(w,s*x,-39.716,3.565)
  w.box(37.31*s,3.63,-38.959,23.985,.214,.17,blue,0,'ceramic')
  w.box(37.31*s,3.494,-38.959,23.985,.059,.177,'#567e7a')
  for(const u of [25.39,27.518])w.box(s*u,3.579,-41.435,.147,.237,1.181,blue)
  w.box(26.45*s,3.614,-41.986,2.367,.221,.21,cream)
  for(const x of [25.384,27.514])w.box(x*s,.071,-41.117,.064,.007,4.43,edge,0,'granite')
  w.box(30.267*s,.071,-38.807,5.779,.007,.073,edge,0,'granite')
  w.box(26.45*s,.073,-42.014,2.34,.008,.203,'#afa08d',0,'granite')
  // Drain slots on each side of the open crossing. Leave the turning area level.
  for(const x of [31.029,37.079]){
    w.box(s*x,.068,-36.17,.173,.01,5.932,'#6d726e')
    for(let i=0;i<57;i++)w.box(x*s,.075,-39.078+.104*i,.159,.007,.033,'#b0b5aa',0,'steel')
  }
  for(const z of [-38.73,-37.51,-36.29,-35.07,-34.12])w.box(s*34.5,.071,z,2.603,.004,.014,'#a79786')
  // Tie into the existing three treads without covering their nosings.
  for(const dir of [-1,1]){
    const x=(33.5+dir*1.826)*s
    for(let k=0;k<3;k++)w.box(x,.13+k*.06,-39.602-k*.4,.074,.15+k*.12,.401,'#92887b',0,'granite')
  }
}

// The south court widens diagonally towards room 05. The lift is freestanding
// on the garden side: do not bridge over its door tracks, or close the bay
// between the glass bow and Jinde's last open window.
function southCorner(w,s,title){
  const [A,B]=courtEdge(1)
  finish(w,s,[A,B,[32.51,B[1]],[32.51,28],[30.5,28],[30.5,30.515],[28.16,30.515]],.068,'#fffdf8')
  finish(w,s,[[28.16,35.09],[30.5,35.09],[30.5,37.38],[26.47,37.38]],.068,'#fffdf8')
  finish(w,s,[[36.6,28],[43.96,28],[43.96,31.45],[36.6,31.45]],.068,'#fffdf8')
  finish(w,s,[[32.1,39.96],[36.6,39.96],[36.6,40.98],[32.1,40.98]],.068,'#fffdf8')
  for(const [x,z,X,Z] of [[...A,...B],[...A,28.16,30.52],[26.47,37.4,28.16,35.09],[43.92,28,43.92,31.45],[42.14,36.63,42.14,42.5]]){
    strip(w,s,x,z,X,Z,.07,.007,.088,edge,'granite')
  }
  strip(w,s,...A,...B,3.604,.52,.278,cream,'ceramic')
  strip(w,s,...A,...B,3.329,.048,.286,trim)
  strip(w,s,...A,28.16,30.52,3.612,.49,.29,cream,'ceramic')
  strip(w,s,27.92,25.82,33.16,28,3.602,.38,.232,lintel)
  strip(w,s,30.45,30.46,33.16,28,3.597,.386,.24,lintel)
  tube(w,29.42*s,28.6,3.609)
  tube(w,29.667*s,36.011,3.521)
  // One continuous lintel from the stair flank to the lobby piers.
  for(const z of [30.54,35.056,40.773]){
    w.box(33.551*s,3.555,z,6.099,.425,.266,cream)
    w.box(33.551*s,3.346,z,6.102,.051,.27,'#d4c6af')
  }
  w.box(36.561*s,3.569,34.508,.296,.416,12.816,cream)
  w.box(31.935*s,3.581,38.028,.261,.373,5.732,cream)
  w.box(34.243*s,3.57,37.58,4.653,.421,.289,cream)
  w.box(34.242*s,3.358,37.58,4.662,.037,.295,'#bea584')
  tube(w,34.111*s,39.044,3.477)
  w.lamps.push([s*34.55,32.8,3.529],[34.11*s,39.044,3.421])
  // Foot and skirting along the return of the stair and the back of the lobby.
  w.box(34.402*s,.197,40.893,4.373,.252,.054,'#7a6b60',0,'granite')
  w.box(32.33*s,.18,40.329,.056,.217,1.215,'#7a6b60',0,'granite')
  w.box(39.477*s,.196,31.292,5.656,.252,.079,'#798079',0,'granite')
  w.box(39.477*s,.694,31.26,5.666,.759,.031,'#bedada',0,'ceramic')
  for(const dir of [-1,1]){
    const z=32.8+dir*2.205
    w.box(29.428*s,.194,z+dir*.155,2.062,.271,.064,'#716c64',0,'granite')
    w.box(29.428*s,3.342,z+dir*.148,2.08,.067,.086,trim)
  }
  // Flush mat at the transition to the marble corridor.
  w.box(32.138*s,.071,39.044,.25,.012,2.532,'#997d66',0,'granite')
  for(const x of [32.042,32.236])w.box(x*s,.08,39.044,.017,.007,2.533,nickel,0,'brushed')
  w.box(32.08*s,3.397,39.034,.322,.426,2.877,cream)
  w.box(32.08*s,3.173,39.034,.342,.044,2.878,'#866e55')
  // Upright on the open end of the passage, below the south gable.
  pier(w,s*42.801,31.439,3.766,.303)
  w.box(s*39.743,3.678,29.705,6.501,.407,3.416,'#e6e5de')
  w.box(s*39.743,3.69,31.372,6.582,.588,.319,biscuit,0,'ceramic')
  w.box(s*42.974,3.729,29.677,.297,.617,3.568,biscuit,0,'ceramic')
  for(const x of [37.02,39.94,42.804])w.box(s*x,3.39,29.695,.223,.286,3.51,lintel)
  tube(w,s*38.46,29.455,3.356)
  tube(w,s*41.322,29.455,3.356)
  liftReturn(w,s)
  roundStair(w,s)
  marker(w,34.24*s,37.58,2.998,pi,s>0?'进德楼  →':'←  进德楼','↑  '+title+'   ·   格物楼')
}
// The metal leaves at the lift turn are stored open against the jambs.
function liftReturn(w,s){
  const silver='#b6c2c4',steel='#65747a'
  for(const x of [31.117,36.223]){
    w.wall(s*x,1.703,35.239,.126,3.328,.162,silver,0,'brushed')
    w.at(s*x,35.239,pi/2,()=>{
      const panel=(u,y,b,h,c=silver,d=.048)=>w.box(u,y,0,b,h,d,c,0,'brushed')
      w.hit(-.653,1.586,0,1.324,3.052,.109)
      for(const k of [0,-1.304])panel(k,1.577,.067,3.004)
      for(const h of [.119,1.145,1.821,3.06])panel(-.652,h,1.335,.067)
      panel(-.652,1.483,1.278,.646,'#a2aba9')
      for(let j=1;j<10;j++){
        panel(-.1304*j,.612,.034,1.005)
        panel(-.1304*j,2.437,.034,1.215)
      }
      for(const t of [-1,1])w.box(-1.179,1.46,t*.049,.048,.226,.045,steel,0,'metal')
    })
  }
  w.box(33.674*s,3.161,35.239,5.192,.119,.138,silver,0,'brushed')
  w.at(33.178*s,40.884,pi,()=>{
    w.box(0,1.714,.061,1.285,3.322,.093,'#663829',0,'oak')
    w.box(0,1.347,.121,1.153,2.498,.046,'#84503e',0,'oak')
    w.box(0,1.89,.158,.454,.641,.034,'#c7b599',0,'metal')
    w.box(0,1.89,.181,.391,.58,.024,'#425b63',0,'glass')
    w.box(-.47,1.117,.187,.076,.22,.064,nickel,0,'metal')
    w.box(-.389,1.149,.246,.19,.034,.069,nickel,0,'steel')
    w.hit(0,1.367,.09,1.262,2.593,.182)
  })
  // Bright collars at the foot of each segment of the glass bow.
  for(const [a,b] of [[-90,-71],[-71,-24],[-24,24],[24,71],[71,90]]){
    const theta=pi*(a+b)/360,r=pi*(b-a)/360
    w.at(28.17*s,32.8,-s*pi/2+theta,()=>{
      const len=4.54*Math.sin(r),z=2.27*Math.cos(r)
      w.box(0,.182,z+.057,len+.076,.218,.164,'#c6ccca',0,'granite')
      w.box(0,.302,z+.069,len+.059,.035,.156,nickel,0,'metal')
      for(const h of [.458,1.957,3.887]){
        w.box(0,h,z+.054,len+.047,.08,.066,silver,0,'brushed')
        for(const i of [-1,1])w.beam(i*(len/2-.117),h,z+.086,i*(len/2-.117),h,z+.124,.044,'#d6dbd8',10,'steel')
      }
    })
  }
}

function roundStair(w,s){
  // Quarter-round white tile corner by the first upward flight. It stops
  // short of the landing above so the second flight remains accessible.
  const white='#f1f2ef',r=1.209,rail='#9ba7a9',z=35.367,x=37.913
  const segment=(a,b,c,d)=>{
    const L=Math.hypot(c-a,d-b),angle=-s*Math.atan2(d-b,c-a)
    w.wall(s*(a+c)/2,1.648,(b+d)/2,L+.008,3.231,.135,white,angle,'ceramic')
    w.box(s*(a+c)/2,.123,(b+d)/2,L+.012,.105,.143,'#a0a9a6',angle,'granite')
  }
  segment(37.846,34.061,36.704,34.061)
  segment(36.704,34.061,36.704,z)
  for(let j=0;j<16;j++){
    const a=pi*j/32,b=a+pi/32
    segment(x-r*Math.cos(a),z+r*Math.sin(a),x-r*Math.cos(b),z+r*Math.sin(b))
  }
  w.cyl(s*36.63,1.673,31.667,.307,.311,3.27,'#e3cda6',24,'reeds')
  w.hit(s*36.63,1.673,31.667,.591,3.286,.591)
  w.beam(s*36.718,1.093,33.929,s*37.787,1.093,33.929,.039,rail,10,'steel')
  w.beam(s*36.718,1.093,33.929,s*36.718,.764,33.929,.039,rail,10,'steel')
  for(const x of [36.738,37.611])w.beam(s*x,.844,33.929,s*x,.844,34.068,.025,rail,8,'metal')
  // Suspended twin conduits across the open bay, as in the walkthrough.
  for(const z of [29.613,29.829])w.beam(36.7*s,3.117,z,42.85*s,3.117,z,.067,'#d7d9d4',10,'metal')
  for(const x of [37.045,39.817,42.672]){
    w.box(x*s,3.021,29.726,.061,.045,.541,rail,0,'metal')
    for(const z of [29.497,29.96])w.cyl(s*x,3.208,z,.013,.013,.394,nickel,7,'steel')
  }
}
export function hallJunctions(w){
  const seed=w.seed
  for(const s of [-1,1]){
    const school=s>0?'致知楼':'修业楼'
    w.group(school+' · 首层转角')
    northCorner(w,s,school)
    southCorner(w,s,school)
  }
  w.seed=seed
}
