import * as T from 'three'
import {eastRoof} from './eastPlan.js'
import {tree} from './grounds.js'
import {plantBed} from './planting.js'
import {ink} from './schoolPrint.js'

// Shipai, 2025 intake 5799 and residence festival 6807. The bay spacing
// between the two photographed ends is fitted to the walkable campus.
const H=Math.PI/2,side=[-1,1],ivory='#efdfcf',rose='#b8786b',seam='#794d44',steel='#667984'
const floor=new T.PlaneGeometry(1,1).rotateX(-H),ceiling=new T.PlaneGeometry(1,1).rotateX(H)
const panel=new T.PlaneGeometry(1,1)
const unit={x:0,y:0,w:1,h:1}
function print(w,name,width,height,paint,repeat=false){
  const c=document.createElement('canvas');c.width=width;c.height=height
  paint(c.getContext('2d'))
  const map=new T.CanvasTexture(c);map.colorSpace=T.SRGBColorSpace;map.anisotropy=4
  if(repeat)map.wrapS=map.wrapT=T.RepeatWrapping
  w.materials[name]=new T.MeshStandardMaterial({name,map,vertexColors:true,roughness:.76})
}
function finishes(w){
  w.materials['东廊天窗']=new T.MeshStandardMaterial({name:'东廊天窗',vertexColors:true,
    roughness:.32,metalness:.14,side:T.DoubleSide,transparent:true,opacity:.41,depthWrite:false})
  print(w,'廊砖',768,768,c=>{
    let n=5427
    const r=()=>((n=1664525*n+1013904223>>>0)/4294967296)
    c.fillStyle='#948e86';c.fillRect(0,0,768,768)
    for(let j=0;j<6;j++)for(let i=0;i<4;i++){
      const x=i*192,y=j*128,t=Math.round(10*r())
      c.fillStyle='#eae1d3';c.fillRect(x+1,y+1,191,127)
      c.fillStyle='rgb('+(210+t)+','+(202+t)+','+(190+t)+')';c.fillRect(x+2,y+2,189.8,125.8)
    }
    for(let i=0;i<64000;i++){
      c.fillStyle=r()<.5?'#6451431a':'#ffffff51'
      c.fillRect(r()*768,r()*768,1+r(),1+r())
    }
  },true)
  print(w,'排水槽',256,64,c=>{
    c.fillStyle='#594a43';c.fillRect(0,0,256,64)
    c.fillStyle='#292623'
    for(let i=0;i<16;i++)for(let z of [6,34])c.fillRect(i*16+4,z,7,23)
    c.fillStyle='#9f8e7b';for(let i=0;i<16;i++)c.fillRect(i*16+3,5,1,52)
    for(let y of [1,31,62])c.fillRect(0,y,256,1)
  },true)
  print(w,'花叶吊顶',768,512,c=>{
    c.fillStyle='#eddcc4';c.fillRect(0,0,768,512)
    for(let i=0;i<6;i++){
      c.fillStyle='#c3a690';c.fillRect(i*128,0,1.2,512)
      c.save();c.translate(i*128+61,i%2?326:114);c.rotate(i*.83)
      for(let j=0;j<5;j++){
        c.rotate(Math.PI*.4)
        c.fillStyle=j%2?'#704139':'#985947'
        c.beginPath();c.ellipse(0,30,10,24,0,0,Math.PI*2);c.fill()
      }
      c.fillStyle='#c18c43';c.beginPath();c.arc(0,0,8,0,Math.PI*2);c.fill()
      c.restore()
      for(let j=0;j<4;j++){
        c.fillStyle=j%2?'#687458':'#9b9663'
        c.beginPath();c.ellipse(i*128+45+j*14,(i%2?111:321)+j*26,8,25,(-1)**j*.86,0,Math.PI*2);c.fill()
      }
    }
    c.fillStyle='#b99980';c.fillRect(0,0,768,1.5)
  },true)
  // The petal cutouts glow, while the metal panels between them stay dark.
  const m=w.materials['花叶吊顶'],mask=document.createElement('canvas')
  mask.width=768;mask.height=512
  const g=mask.getContext('2d')
  g.drawImage(m.map.image,0,0)
  const img=g.getImageData(0,0,768,512)
  for(let i=0;i<img.data.length;i+=4){
    const on=img.data[i]<173&&img.data[i+1]<112
    img.data[i]=img.data[i+1]=img.data[i+2]=on?255:0
  }
  g.putImageData(img,0,0)
  m.emissiveMap=new T.CanvasTexture(mask);m.emissiveMap.wrapS=m.emissiveMap.wrapT=T.RepeatWrapping
  m.emissive.set('#ffdaa0');m.emissiveIntensity=0
}
function pier(w,x,z,d=.412){
  w.wall(x,1.857,z,d,3.59,d,rose,0,'metal')
  w.box(x,.177,z,d+.028,.223,d+.028,'#827f78',0,'granite')
  for(const y of [1.39,2.486,3.58])w.box(x,y,z,d+.009,.014,d+.009,seam)
  for(const s of side){
    w.box(x,1.94,z+s*d*.5,.017,3.317,.008,seam)
    w.box(x+s*d*.5,1.94,z,.008,3.317,.017,seam)
    w.box(x+s*(d*.5-.022),1.94,z,.023,3.308,d+.003,'#d5a393')
  }
}
function lamps(w,x,z){
  w.box(x,3.56,z,.751,.041,.103,'#373530')
  for(let j=-1;j<=1;j++){
    w.cyl(x+j*.247,3.467,z,.045,.045,.179,'#2b2b2b',10,'metal')
    w.cyl(x+j*.247,3.373,z,.039,.039,.011,'#fff1c6',10,'light')
  }
}
// All runs have a local longitudinal x axis. No pillars in the crossings.
function bay(w,i){
  const [x,X,z,Z]=eastRoof[i],alongZ=i===3||i===5||i===6
  const length=alongZ?Z-z:X-x,width=alongZ?X-x:Z-z
  w.at((x+X)*.5,(z+Z)*.5,alongZ?-H:0,()=>{
    const k=width/2,n=Math.ceil(length/1.56),step=length/n
    w.add(floor,0,.074,0,length,1,width,'#ffffff',0,'廊砖',null,{...unit,w:length/3.6,h:width/3.6})
    const h=i===2?3.952:3.92
    for(const s of side){
      w.box(0,3.812,s*(k-.169),length,.431,.338,ivory)
      w.box(0,4.045,s*(k-.185),length,.061,.412,'#8f8277',0,'metal')
      w.box(0,3.623,s*(k-.171),length,.034,.363,'#c3a695')
      w.box(0,.071,s*(k-.272),length,.009,.154,'#b09a86',0,'stone')
      w.box(0,.074,s*(k-.4),length,.006,.035,'#796759')
      if(i!==1)w.add(floor,0,.078,s*(k-.114),length,1,.16,'#ffffff',0,'排水槽',null,{...unit,w:length/.66})
    }
    if(i===2){
      // Grooved apron beside the tiled thresholds with a cross gully.
      for(const s of side){
        for(let j=0;j<37;j++)w.box(1.57,.078,s*(3.13+.119*j),1.4,.006,.012,'#b2a698')
        w.add(floor,1.346,.082,s*5.633,5.26,1,.212,'#ffffff',H,'排水槽',null,{...unit,w:6.7})
      }
      w.box(.896,.079,0,2.392,.006,5.035,'#a5a4a0',0,'granite')
    }
    const bar=(u,t=.079)=>w.box(u,3.838,0,t,.166,width-.577,steel,0,'metal')
    const slab=(u,v,a,b)=>{
      w.box(u,3.816,v,a,.303,b,ivory)
      w.add(ceiling,u,3.658,v,a,1,b,'#ffffff',0,'花叶吊顶',null,{...unit,w:a/4.5,h:b/3.12})
      w.box(u,3.972,v,a,.034,b,'#b7aaa0')
    }
    if(i===2){
      // The hall has a broad decorated centre and a roof light on each side.
      slab(0,0,length,5.76)
      for(const s of side){
        slab(0,s*7.31,length,1.73)
        for(const u of [2.97,6.331])w.box(0,3.789,u*s,length,.443,.252,ivory)
        w.box(0,h,s*4.66,length,.045,3.46,'#b1d9e4',0,'东廊天窗')
        for(let j=0;j<n;j++)w.box((j+.5)*step-length/2,3.839,s*4.66,.093,.21,3.42,steel,0,'metal')
        for(const u of [-4.26,.975,5.15]){
          w.box(u,3.748,s*4.67,.39,.412,7.19,ivory)
          lamps(w,u,s*1.94)
        }
      }
    }else if(i===1){
      slab(0,0,length,width-.56)
      for(const s of side)lamps(w,0,s*1.56)
    }else{
      for(let j=0;j<=n;j++)bar(j*step-length/2,j===0||j===n?.133:.083)
      for(const s of side){
        w.box(0,3.868,s*(width-.65)/6,length,.095,.046,steel,0,'metal')
        w.box(0,h,s*(width-.65)/3,length,.049,(width-.65)/3,'#aed1db',0,'东廊天窗')
      }
      w.box(0,h,0,length,.045,(width-.65)/3,'#e4e6d9',0,'东廊天窗')
      // Alternating skylights and backlit flower panels above the square.
      if(i===3)for(let j=0;j+1<n;j+=4)slab((j+1)*step-length/2,0,2*step-.08,width-.68)
      for(let j=2;j<n;j+=4){
        const u=j*step-length/2
        w.box(u,3.735,0,.132,.07,1.284,'#676969',0,'metal')
        w.box(u,3.692,0,.103,.023,1.225,'#fff5d9',0,'light')
        if((j-2)%8===0)w.lamps.push([(x+X)*.5+(alongZ?0:u),(z+Z)*.5+(alongZ?u:0),3.645])
      }
    }
  })
}
// Wall of square openings with recessed showcases, visible looking back
// through the gate. The print is illustrative, not a transcription.
function displays(w){
  print(w,'东廊展板',1536,768,c=>{
    const text=(t,x,y,size,color='#264f55')=>{
      c.fillStyle=color;c.font='bold '+size+'px "Microsoft YaHei",sans-serif';c.fillText(t,x,y)
    }
    for(let j=0;j<4;j++){
      c.save();c.translate(j*384,0)
      c.fillStyle='#f4f4ee';c.fillRect(0,0,384,768)
      const col=['#507671','#51718a','#af6d51','#457469'][j]
      ink(c,24,26,34,37,col,true);ink(c,65,32,181,25,col)
      c.fillStyle=col;c.fillRect(23,89,338,2)
      text(['光影入寝','青春留痕','学会共处','学会做人'][j],26,157,44,col)
      text('自 华 园    /    宿 舍 文 化 节',28,197,16)
      for(let t=0;t<2;t++){
        c.save();c.translate(23,230+234*t)
        c.fillStyle='#dbe6df';c.fillRect(0,0,338,208)
        c.fillStyle=col;c.fillRect(0,0,338,8)
        c.fillStyle='#b1d0d8';c.fillRect(10,18,318,111)
        for(let l=-1;l<=1;l++){
          c.fillStyle=l?'#edddcb':'#e9c6a1';c.fillRect(104*l+117,29+Math.abs(l)*10,104,96)
          for(let r=0;r<3;r++)for(let a=0;a<5;a++){
            c.fillStyle=col;c.fillRect(122+l*104+a*19,53+r*24,15,17)
          }
        }
        for(let a=0;a<12;a++){
          c.fillStyle=a%3?'#456948':'#799751';c.beginPath()
          c.arc(25+a*26,103+9*Math.sin(a*4+j+t),14+Math.sin(a*2)*5,0,7);c.fill()
        }
        for(let r=0;r<5;r++)c.fillRect(12,147+r*11,307-((r+t+j)*37)%58,3)
        c.restore()
      }
      c.fillStyle=col;c.fillRect(0,721,384,47)
      text('石 牌 校 区                                           0'+(j+1),21,750,15,'#ffffff')
      c.restore()
    }
  })
  for(const s of side)w.at(80.32,-17.5+s*2.57,s>0?Math.PI:0,()=>{
    for(let j=0;j<4;j++){
      const x=(j-1.5)*1.16
      w.wall(x,1.48,0,1.064,1.984,.104,'#97a6a4',0,'metal')
      w.add(panel,x,1.48,.055,1.014,1.93,1,'#ffffff',0,'东廊展板',null,{...unit,x:j/4,w:.25})
      for(const t of side)w.box(x+.382*t,.314,0,.048,.493,.067,steel,0,'metal')
    }
  })
  for(const s of side)w.at(88.16,-17.5+s*2.51,s>0?Math.PI:0,()=>{
    w.hit(0,1.765,0,5.06,3.414,.305)
    for(let j=-4;j<=4;j++)w.box(j*.611,1.81,0,.179,3.533,.232,'#e3dfd4')
    for(const y of [.18,.74,1.283,2.332,2.877,3.449])w.box(0,y,0,5.059,.18,.266,'#f4ede3')
    for(let j=-1;j<=1;j++){
      w.box(j*1.597,1.812,0,1.59,.949,.314,'#8d8982',0,'metal')
      w.box(j*1.597,1.812,.161,1.51,.879,.02,'#38494a',0,'glass')
      for(const t of side)w.box(j*1.597+t*.237,1.815,.179,.021,.887,.021,steel,0,'metal')
    }
  })
}
export function eastGallery(w){
  const seed=w.seed
  w.group('东楼 · 自华园连廊')
  finishes(w)
  for(let i=0;i<eastRoof.length;i++)bay(w,i)
  for(const x of [44.8,50.41,61.51,67,72.5,77.82,83.01]){
    for(const s of side)pier(w,x,-17.5+2.612*s)
    w.box(x,3.734,-17.5,.29,.302,5.19,ivory)
  }
  for(const z of [-72.09,-67.98,-62.27,-56.52,-50.77,-43.81,-40.22,-36.91,-31.41,-26.12,-20.12,-14.88,-9.15,-3.31,2.53,8.37,15.4,22.24,27.08,32.41]){
    const end=z>22.3
    if(z!==27.08)pier(w,91.776,z)
    if(z<=-26.12)for(const x of [91.776,96.224]){
      w.box(x-.206,1.895,z,.021,3.311,.033,'#ffdfa2',0,'light')
      w.box(x+.206,1.895,z,.021,3.311,.033,'#ffdfa2',0,'light')
    }
    if(!end)pier(w,96.224,z)
    else if(z>30)pier(w,95.222,z)
    if(!end&&z!==-67.98&&Math.abs(z+17.5)>3)w.box(94,3.715,z,4.48,.292,.292,ivory)
  }
  for(let x of [99.93,103.36])for(let s of side)pier(w,x,-70+2.084*s,.314)
  for(const z of [-25.69,-22.1,-12.9,-9.31]){
    for(const x of [100.79,109.57])pier(w,x,z,.461)
  }
  for(const s of side)w.lamps.push([104.25,-17.5+s*1.94,3.342])
  displays(w)
  w.group('东楼 · 廊外庭园')
  // Keep planting off the approaches, the loop round the dorms and the cross street.
  for(const s of side){
    const z=-17.5+s*4.201
    for(const x of [66.61,76.45,86.28]){
      w.box(x,.106,z,8.86,.189,1.91,'#ada592',0,'stone')
      w.box(x,.202,z,8.68,.037,1.738,'#78954d',0,'grass')
      for(let j=-5;j<=5;j++)w.bush(x+j*.759,.45,z-s*.429,.506,.312,.445,j%3?'#547738':'#7c9440')
      tree(w,x+s*1.38,z+s*.84,3.74,false,false)
    }
    plantBed(w,71.52,.078,z,.41,.66,8,9)
  }
  for(const z of [-27.48,-9.5,2.86]){
    tree(w,88.17,z,3.52,false,false)
    for(let j=-3;j<=3;j++)w.bush(89.56,.375,z+.797*j,.57,.419,.56,j%2?'#679145':'#526f40')
  }
  for(const [x,z,r] of [[134.21,-14.49,4.58],[134.51,-20.88,4.19],[137.77,-14.16,4.11],[145.83,-20.1,4.78]]){
    tree(w,x,z,r,false,false)
    w.cyl(x,.048,z,.846,.846,.022,'#978676',24,'stone')
  }
  for(const s of side){
    for(const x of [114,124]){
      const z=s<0?(x===124?-23.397:-22.9):-12.11
      w.box(x,.063,z,1.38,.034,1.38,'#807165',0,'stone')
      for(let i=-4;i<=4;i++)for(const t of side){
        w.box(x+i*.132,.087,z+.462*t,.051,.021,.306,'#443e37')
        if(Math.abs(i)<3)w.box(x+.46*t,.087,z+i*.13,.312,.021,.05,'#443e37')
      }
    }
  }
  w.seed=seed
}
