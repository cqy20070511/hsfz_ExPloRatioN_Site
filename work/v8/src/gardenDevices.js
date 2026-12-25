import * as T from 'three'
import {ink} from './schoolPrint.js'
import {stamp} from './campusTime.js'

const H=Math.PI/2,face=new T.PlaneGeometry(),white='#ffffff',sides=[-1,1]
const metal='#cdd0cc',bezel='#20262a',full={x:0,y:0,w:1,h:1}
function canvas(width,height){
  const node=document.createElement('canvas')
  node.width=width;node.height=height
  return node.getContext('2d')
}
function screen(w,name,c){
  const map=new T.CanvasTexture(c.canvas);map.colorSpace=T.SRGBColorSpace;map.anisotropy=4
  w.materials[name]=new T.MeshBasicMaterial({map,name,vertexColors:true,toneMapped:false})
  return map
}
function text(c,value,x,y,size,col){
  c.fillStyle=col
  c.font='bold '+size+'px "Microsoft YaHei",sans-serif'
  c.textBaseline='middle';c.textAlign='center';c.fillText(value,x,y)
}
function readerArt(c,pass){
  let base=c.createLinearGradient(0,0,0,400)
  base.addColorStop(0,'#101e2d');base.addColorStop(1,pass?'#076454':'#123751')
  c.fillStyle=base;c.fillRect(0,0,256,416)
  const fg=pass?'#6cffbf':'#71ecff'
  ink(c,15,13,33,36,'#ffffff',true)
  text(c,'自 华 园',118,34,23,white)
  c.fillStyle='#ffffff30';c.fillRect(16,61,224,2)
  c.lineWidth=5;c.strokeStyle=fg
  for(const s of sides)for(const j of sides){
    c.beginPath();c.moveTo(128+90*s,191+77*j)
    c.lineTo(128+90*s,191+100*j);c.lineTo(128+66*s,191+100*j);c.stroke()
  }
  if(pass){
    c.beginPath();c.arc(128,190,66,0,Math.PI*2);c.stroke()
    c.beginPath();c.lineWidth=10;c.moveTo(91,190);c.lineTo(119,218);c.lineTo(167,161);c.stroke()
  }else{
    c.fillStyle='#6397ae';c.beginPath();c.ellipse(128,168,38,47,0,0,Math.PI*2);c.fill()
    c.beginPath();c.ellipse(128,260,65,39,0,Math.PI,Math.PI*2);c.fill()
    c.shadowBlur=12;c.shadowColor=fg;c.fillStyle=fg;c.fillRect(46,184,165,3);c.shadowBlur=0
  }
  text(c,pass?'请通行':'请面向屏幕',128,343,30,fg)
  text(c,pass?'PASS':'FACE RECOGNITION',128,382,14,'#c6dce6')
}
function rounded(x,y,r){
  const a=x/2,b=y/2,s=new T.Shape()
  s.moveTo(-a+r,-b);s.lineTo(a-r,-b);s.quadraticCurveTo(a,-b,a,-b+r)
  s.lineTo(a,b-r);s.quadraticCurveTo(a,b,a-r,b);s.lineTo(-a+r,b);s.quadraticCurveTo(-a,b,-a,b-r)
  s.lineTo(-a,-b+r);s.quadraticCurveTo(-a,-b,-a+r,-b)
  return new T.ExtrudeGeometry(s,{bevelEnabled:false,curveSegments:4,depth:1})
}
// A run of steel bars, with a continuous collision surface between its jambs.
function grille(w,x,z,length,angle=0){
  w.at(x,z,angle,()=>{
    w.hit(0,1.54,0,.122,2.95,length)
    for(const y of [.21,2.963])w.box(0,y,0,.101,.105,length,'#77848a',0,'metal')
    const bays=Math.ceil(length/.15)
    for(let i=1;i<bays;i++){
      const v=length*(i/bays-.5),post=i%7===0
      w.box(0,1.58,v,post?.083:.043,2.794,post?.075:.034,post?'#6a797e':'#7d898e',0,'metal')
    }
  })
}

// Models in this file are local to z=-17.5. The walk-through centre lane
// accepts two student streams. The side gates are parked parallel to travel.
export function turnstiles(w){
  const displays=[],frame=rounded(.232,.389,.029),glass=rounded(.216,.372,.022)
  const col='#9da7a7',gate=104.62
  w.materials['玻璃翼']=new T.MeshStandardMaterial({vertexColors:true,transparent:true,opacity:.29,depthWrite:false,roughness:.13})
  for(const s of sides){
    // Tiled piers, globe finials and tall grey vertical-return grille.
    for(const d of [2.691,8.303]){
      w.wall(gate,1.664,d*s,.512,3.205,.539,'#e4d8c5',0,'granite')
      for(let j=0;j<9;j++)w.box(gate,.207+.356*j,d*s,.524,.015,.549,'#887466')
      for(const y of [.144,3.186])w.box(gate,y,d*s,.574,.139,.593,'#d2c2ae',0,'stone')
      w.cyl(gate,3.323,d*s,.102,.151,.125,'#4d5050')
      w.ball(gate,3.504,d*s,.153,.166,.153,'#fffbe4','light')
    }
    grille(w,gate,s*5.497,5.1)
    // Turn back along the porch to the west end wall. This keeps the
    // gallery and the first door on the dorm side of the security line.
    const end=98.431,column=100.79
    w.wall(end,1.559,s*8.55,.32,3,.59,'#e4d8c5',0,'granite')
    for(const y of [.144,3.034])w.box(end,y,s*8.55,.365,.132,.618,'#d2c2ae',0,'stone')
    for(const [a,b] of [[end+.15,column-.22],[column+.22,gate-.245]])
      grille(w,(a+b)/2,s*8.303,b-a,H)
    for(let j=0;j<2;j++){
      const z=(j?.956:2.206)*s
      w.wall(gate,.592,z,1.513,1.026,.229,metal,0,'metal')
      w.obstacles.at(-1).noVault=true
      w.box(gate,.116,z,1.529,.093,.237,'#8a8e8d',0,'metal')
      w.box(gate,1.108,z,1.534,.058,.238,'#d3d4ce',0,'metal')
      for(const t of sides){
        const x=gate+t*.738
        w.cyl(x,.617,z,.121,.121,1.036,'#edf1f2',24,'steel')
        w.cyl(x,1.139,z,.106,.118,.014,'#293738',20)
        for(const s of sides)w.box(x,1.15,z+.022*s,.069,.008,.017,'#54e29e',t*s*.68,'light')
        w.box(gate+t*.431,1.144,z,.189,.018,.161,'#283439')
        w.box(gate+t*.431,1.155,z,.102,.006,.098,'#4d5e64')
        w.box(gate,.627,z+t*.12,1.131,.812,.014,'#788480',0,'metal')
        w.box(gate,.628,z+t*.129,1.096,.784,.009,'#d9dddb',0,'metal')
        for(const q of sides)w.ball(gate+.519*q,.869,z+t*.137,.015,.015,.008,'#616363')
        if(!j&&s===t)continue
        const u=gate+.18*t*s
        w.box(u,.655,z+t*.162,.56,.804,.021,'#8bd8d6',0,'玻璃翼')
        w.box(u,1.054,z+t*.164,.566,.014,.024,'#a8c9c4')
        for(const y of [.311,.959])w.box(gate-.012*t*s,y,z+t*.143,.126,.071,.063,'#848b8b',0,'metal')
      }
    }
  }
  // The far end of the courtyard also connects to the campus perimeter.
  // Tie the two closed utility cores together without cutting through either.
  const rear=181.569,span=17.56/6
  for(let i=-3;i<3;i++)grille(w,rear,(i+.5)*span,span)
  for(let i=-2;i<=2;i++){
    w.box(rear,1.563,i*span,.138,3.01,.138,'#647379',0,'metal')
    for(const y of [.152,3.061])w.box(rear,y,i*span,.18,.096,.18,'#879496',0,'metal')
  }
  // A tablet facing each direction per opening. Only virtual position is
  // observed. No camera, image input, account or external service is used.
  for(let j=-1;j<=1;j++){
    const c=canvas(256,416),name='读卡器'+j
    readerArt(c,false)
    const map=screen(w,name,c)
    displays.push({c,map,pass:false})
    for(const t of sides){
      const z=t<0?[ -.956,.956,2.206][j+1]:[-2.206,-.956,.956][j+1]
      w.at(gate+t*.197,z,t*H,()=>{
        w.cyl(0,1.166,0,.061,.072,.06,col,16,'brushed')
        w.cyl(0,1.312,0,.033,.033,.276,metal,14,'brushed')
        w.box(0,1.466,0,.094,.113,.097,col,0,'metal')
        w.add(frame,0,1.516,.018,1,1,.068,'#e2e1db',0,'metal')
        w.add(glass,0,1.516,.084,1,1,.008,bezel)
        w.add(face,0,1.492,.094,.185,.297,1,white,0,name,null,full)
        for(let k=-1;k<=1;k++){
          w.ball(.043*k,1.67,.094,.013,.013,.004,'#0c1519')
          w.ball(.043*k,1.67,.098,.007,.007,.002,k?'#426281':'#33526b')
        }
        for(const k of sides)w.box(k*.084,1.672,.094,.017,.019,.004,'#fff8e7',0,'light')
        w.box(0,1.332,.094,.059,.006,.003,'#63ecbd',0,'light')
      })
    }
  }
  w.gardenReaders=p=>{
    const z=p.z+17.5,lane=z<-.94?0:z>.94?2:1
    for(let i=0;i<3;i++){
      const state=displays[i]
      const pass=i===lane&&p.y<1.3&&Math.abs(z)<2.437&&Math.abs(p.x-gate)<(state.pass?2.11:1.91)
      if(pass===state.pass)continue
      readerArt(state.c,pass);state.map.needsUpdate=true;state.pass=pass
    }
  }
}

export function ledWall(w){
  const c=canvas(960,576),map=screen(w,'自华园屏幕',c)
  // A brushed, segmented surround on twin rectangular supports, behind
  // the planter. The dark title card follows the 2026-06-12 photographs.
  w.at(128.616,0,-H,()=>{
    for(const s of sides){
      w.wall(s*1.914,1.472,0,.504,2.855,.51,'#d8dce0',0,'metal')
      w.box(s*1.914,.158,0,.69,.235,.664,'#abb0b1',0,'granite')
      w.box(s*1.914,1.478,.26,.445,2.52,.028,'#e1e2e1')
      w.box(s*3.077,4.667,0,.184,3.994,.43,'#d2d6d9',0,'metal')
      w.box(0,4.667+s*1.903,0,6.019,.189,.43,'#e0e2e5',0,'metal')
      for(let j=-2;j<=2;j++)w.box(j*1.093,4.667+s*1.903,.216,.009,.18,.006,'#8c9192')
      for(const y of [3.858,5.47])w.box(s*3.077,y,.216,.181,.011,.004,'#727775')
    }
    w.wall(0,4.667,0,6.034,3.635,.383,'#4f5458',0,'metal')
    w.add(face,0,4.667,.198,5.983,3.628,1,white,0,'自华园屏幕',null,full)
    for(let j=0;j<13;j++)w.box(0,3.118+j*.066,-.209,5.633,.038,.058,'#394248')
  })
  let last=-1
  w.gardenDisplay=m=>{
    if(last===m)return
    last=m
    c.fillStyle='#37343a';c.fillRect(0,0,960,576)
    const red='#ff4743'
    const phase=Math.floor(m/3)%3
    c.shadowColor='#ff282b';c.shadowBlur=10
    if(phase<2){
      text(c,'光影入寝，青春留痕',480,230,53,red)
      text(c,'石牌校区宿舍文化节短视频比赛',480,315,50,red)
    }else{
      text(c,'自  华  园',480,226,79,red)
      text(c,'学 会 做 人      学 会 共 处',480,333,42,red)
    }
    c.shadowBlur=0
    text(c,stamp(m),864,522,31,red)
    c.fillStyle='#150f162d'
    for(let i=0;i<960;i+=4)c.fillRect(i,0,1,576)
    for(let i=0;i<576;i+=4)c.fillRect(0,i,960,1)
    map.needsUpdate=true
  }
  w.gardenDisplay(420)
}
