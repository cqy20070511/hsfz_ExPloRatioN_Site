// Daytime opening photos in the school's 5235/5236 series. The stage faces
// the courts. Its forward half-ellipse and the edge underfoot use the same radii.
import * as T from 'three'
export const stageX=79.6,stageZ=-41.6,stageW=5.66,stageD=3.96
const top=.245,pi=Math.PI,stone='小广场 · 青片石',blue='小广场 · 蓝面砖',paver='小广场 · 方格'
const ivory='#fffbee',trim='#c5c6c0',steel='#929fa6'
export function plazaHeight(x,z){
  if(z<=stageZ&&z>=stageZ-stageD&&((x-stageX)/stageW)**2+((z-stageZ)/stageD)**2<=1)return top
}
function surface(w,name,span,paint){
  const c=document.createElement('canvas');c.width=c.height=768
  const g=c.getContext('2d')
  let seed=5643
  const r=()=>((seed=Math.imul(1664525,seed)+1013904223>>>0)/4294967296)
  paint(g,r)
  const d=g.getImageData(0,0,768,768),a=d.data
  for(let i=0;i<a.length;i+=4){
    const j=(r()-.5)*(name===stone?33:16)
    for(let k=0;k<3;k++)a[i+k]+=j
  }
  g.putImageData(d,0,0)
  const map=new T.CanvasTexture(c)
  map.wrapS=map.wrapT=T.RepeatWrapping;map.anisotropy=4;map.colorSpace=T.SRGBColorSpace
  w.materials[name]=new T.MeshStandardMaterial({name,map,roughness:name===blue?.42:.83,vertexColors:true})
  w.scales[name]=span
}
function textures(w){
  surface(w,stone,1.8,(g,r)=>{
    g.fillStyle='#3d5060';g.fillRect(0,0,768,768)
    for(let row=0;row<32;row++){
      let x=-r()*128
      while(x<768){
        const size=56+Math.floor(r()*105),y=row*24,k=72+r()*53
        g.fillStyle='rgb('+k+','+(k+22)+','+(k+36)+')';g.fillRect(x,y,size-1,22.8)
        for(let i=0;i<30;i++){
          g.fillStyle=r()>.48?'#deebff39':'#0a1a342e'
          g.fillRect(x+r()*size*.7,y+r()*22,size*r()*.49,.6+r()*2)
        }
        g.fillStyle='#bdced669';g.fillRect(x,y,size-1,1.6);x+=size
      }
    }
  })
  for(const [mat,size] of [[blue,3.6],[paver,5.4]])surface(w,mat,size,(g,r)=>{
    const pav=mat===paver
    g.fillStyle=pav?'#686966':'#9dbcc6';g.fillRect(0,0,768,768)
    for(let i=0;i<12;i++)for(let j=0;j<12;j++){
      const l=i%6,m=j%6,t=Math.floor(14*r())
      const val=(l===0&&m===0?219:l===0||m===0?149:177)+t
      g.fillStyle=pav?'rgb('+(val+5)+','+(val+2)+','+(val-6)+')':'rgb('+(49+t)+','+(146+t)+','+(210+t)+')'
      g.fillRect(i*64+1,j*64+1,63,63)
      g.fillStyle='#ffffff52';g.fillRect(i*64+1,j*64+1,63,.75)
    }
  })
}
function backdrop(w){
  // Full-depth perforations. The recessed rings remain inside the reveal.
  const rings=['#ff4766','#47f6a3','#464cf7','#ffefc2','#f345e2','#ffd97b','#fff1b2']
  const holes=[[[.19,.8,.137],[.49,.78,.122],[.76,.72,.142],[.28,.6,.1],[.68,.47,.142],[.15,.34,.161],[.44,.30,.144]],
    [[.17,.76,.132],[.48,.81,.132],[.82,.76,.147],[.75,.49,.163],[.29,.37,.143],[.52,.26,.118]]]
  for(let j=0;j<2;j++){
    const W=2.75,H=j?1.76:1.98,Z=j?.57:.176,X=j?-.06:-W
    const outline=new T.Shape()
    outline.moveTo(0,0);outline.lineTo(W,0);outline.lineTo(W,H);outline.lineTo(0,H);outline.closePath()
    for(const [i,[u,v,r]] of holes[j].entries()){
      const path=new T.Path()
      path.absarc(u*W,v*H,r,0,pi*2,true);outline.holes.push(path)
      const cx=X+u*W,cy=top+v*H
      for(const depth of [.052,.367])
        w.add(new T.TorusGeometry(r-.005,.006,5,24),cx,cy,Z+depth,1,1,1,steel,0,'metal')
      // Recessed arcs leave the centre open. A thin metal lip projects past the light.
      const arc=new T.TorusGeometry(r-.023,.013,6,28,pi*(i%3===1?1.05:1.29))
      arc.rotateZ(pi*(i%3===1?.52:.37))
      w.add(arc,cx,cy,Z+.323,1,1,1,rings[i],0,'light')
    }
    const geo=new T.ExtrudeGeometry(outline,{depth:.38,curveSegments:12,bevelEnabled:false})
    w.add(geo,X,top,Z,1,1,1,'#ffffff',0,stone)
    w.hit(X+W*.5,top+H/2,Z+.19,W,H,.38)
  }
}
function platform(w){
  const rim=new T.Shape()
  rim.moveTo(stageW,0);rim.absellipse(0,0,stageW,stageD,0,pi,false);rim.closePath()
  const deck=new T.ShapeGeometry(rim,60).rotateX(pi/2)
  // Face the horizontal tile normals upwards.
  deck.rotateZ(pi)
  w.add(deck,0,top,0,1,1,1,'#ffffff',0,blue)
  const point=a=>[stageW*Math.cos(a),stageD*Math.sin(a)]
  for(let i=0;i<72;i++){
    const [x,z]=point(i*pi/72),[X,Z]=point((i+1)*pi/72)
    const yaw=Math.atan2(z-Z,X-x),len=Math.hypot(X-x,Z-z)
    w.box((x+X)/2,.141,(z+Z)/2,len-.004,.175,.122,trim,yaw,'stone')
    w.box((x+X)/2,.235,(z+Z)/2,len+.006,.024,.152,ivory,yaw,'stone')
  }
  w.box(0,.15,0,stageW*2,.183,.076,ivory)
  backdrop(w)
}
// Curved corner window of the sound booth. The door faces the footpath.
function booth(w){
  const rad=1.24,z=0
  w.at(65.5,-57.66,.18,()=>{
    w.box(1.375,.092,z,2.75,.09,2.607,trim,0,'stone')
    w.cyl(0,.09,0,1.311,1.311,.091,trim,46,'stone')
    w.wall(1.35,.555,-1.175,2.74,.914,.122,ivory)
    w.wall(1.35,2.423,-1.175,2.74,.371,.122,ivory)
    w.wall(2.226,1.633,-1.175,.918,1.27,.122,ivory)
    w.box(.878,1.631,-1.176,1.751,1.259,.032,'#b7d5dd',0,'食堂 · 透明玻璃')
    for(let j=0;j<4;j++)w.box(.584*j,1.625,-1.175,.05,1.277,.112,steel,0,'metal')
    w.hit(.878,1.628,-1.175,1.751,1.262,.09)
    w.box(1.12,.789,.661,1.34,.068,.552,'#ae8d69',0,'oak')
    w.box(1.096,.862,.672,.704,.099,.414,'#293339')
    for(let j=0;j<10;j++)w.box(.828+j*.061,.922,.639,.024,.021,.114,j%3?'#a8aaa7':'#ae5a31')
    w.wall(2.68,1.37,0,.14,2.54,2.44,ivory)
    w.box(1.35,.143,0,2.76,.09,2.39,'#dad9ce')
    w.box(1.35,2.597,0,3.47,.164,3.3,ivory)
    w.cyl(0,2.597,0,1.65,1.65,.164,ivory,48)
    w.box(1.34,2.89,0,2.74,.43,2.51,ivory)
    w.cyl(0,2.89,0,1.255,1.255,.43,ivory,42)
    const pane=(width)=>{
      w.box(0,.542,0,width,.893,.126,ivory)
      w.box(0,1.746,0,width,1.525,.028,'#b7d5dd',0,'食堂 · 透明玻璃')
      w.box(-width/2,1.743,.015,.039,1.57,.058,trim,0,'metal')
      for(const y of [1,2.49])w.box(0,y,0,width,.058,.165,trim)
      w.hit(0,1.33,0,width,2.53,.121)
    }
    for(let j=0;j<10;j++){
      const a=-(j+.5)*pi/10
      w.at(rad*Math.sin(a),rad*Math.cos(a),a,()=>pane(.398))
    }
    w.at(.385,1.227,0,()=>pane(.78))
    w.wall(1,1.315,1.23,.458,2.47,.13,ivory)
    w.wall(2.52,1.315,1.23,.4,2.47,.13,ivory)
    w.box(1.776,2.378,1.23,1.11,.29,.13,ivory)
    w.wall(1.776,1.19,1.231,1.11,2.12,.045,'#a7b3b1',0,'食堂 · 透明玻璃')
    for(const x of [1.249,2.303])w.box(x,1.21,1.266,.063,2.21,.098,steel,0,'metal')
    for(const y of [.209,1.125,2.277])w.box(1.776,y,1.266,1.107,.085,.09,steel)
    w.ball(1.365,1.138,1.36,.056,.056,.062,'#695f53','metal')
    for(const x of [-.48,.66]){
      w.beam(x,2.644,1.39,x,2.862,1.46,.033,'#44494b')
      w.tilt(x,2.856,1.432,.408,.31,.11,'#323535',.46)
      w.tilt(x,2.824,1.489,.339,.256,.015,'#fff6da',.46,0,'light')
    }
  })
}
export function plazaStage(w){
  w.group('文艺小广场 · 音乐角')
  textures(w)
  w.box(79.75,.037,-52.2,23.5,.054,21.2,'#ffffff',0,paver)
  w.box(65.5,.037,-48.7,5,.054,14.2,'#ffffff',0,paver)
  w.at(stageX,stageZ,pi,()=>platform(w))
  booth(w)
}
