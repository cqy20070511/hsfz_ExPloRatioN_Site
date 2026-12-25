import * as T from 'three'
import {broadleaf,avenueTree,plantBed,crown} from './planting.js'
import {faces} from './avenuePanels.js'
import {ink} from './schoolPrint.js'

const half=Math.PI/2,side=[-1,1],steel='#383e45',silver='#bbc1c0',chalk='#ecece7',white='#ffffff'
const sheet=new T.PlaneGeometry(),flat=new T.PlaneGeometry().rotateX(-half)
const uv={x:0,y:0,w:1,h:1}
const ring=new T.TorusGeometry(1,.145,7,24).rotateX(-half)
const nugget=new T.IcosahedronGeometry(1,0)
function surface(w,name,width,height,paint,opts={}){
  const canvas=document.createElement('canvas')
  canvas.width=width;canvas.height=height
  paint(canvas.getContext('2d'))
  const map=new T.CanvasTexture(canvas)
  map.wrapS=map.wrapT=T.RepeatWrapping
  map.colorSpace=T.SRGBColorSpace;map.anisotropy=8
  w.materials[name]=new T.MeshPhongMaterial({map,name,vertexColors:true,specular:0x151615,...opts})
}

// A single row of cut granite has a 2.5:1 bond, with staggered joints.
// UV scale is in world metres, including under the covered crossing.
function paving(w){
  const r=w.rand
  surface(w,'校道花岗岩',1024,1024,c=>{
    c.fillStyle='#555755';c.fillRect(0,0,1024,1024)
    for(let i=0;i<16;i++)for(let j=0;j<7;j++){
      const u=(j-(i%2)*.5)*1024/6,v=i*64,k=163+Math.floor(18*r())
      c.fillStyle='#deddd5';c.fillRect(u+1.04,v+1.04,168.45,61.85)
      c.fillStyle='rgb('+k+','+(k+1)+','+(k-2)+')';c.fillRect(u+2.1,v+2,167.4,60.85)
    }
    const img=c.getImageData(0,0,1024,1024)
    for(let k=0;k<img.data.length;k+=4){
      const v=(r()+r()+r()-1.5)*19
      for(let j=0;j<3;j++)img.data[k+j]+=v
    }
    c.putImageData(img,0,0)
  })
  const road=w.materials['校道花岗岩']
  road.name='granite-west';road.bumpMap=road.map;road.bumpScale=.007
  const slab=(x,z,a,d,y=.064)=>w.add(flat,x,y,z,a,1,d,white,0,'校道花岗岩',null,{x:x/5.4,y:-z/5.4,w:a/5.4,h:d/5.4})
  slab(-56,25.5,10.05,132)
  slab(-64.27,33.3,6.46,10.54,.065)
  slab(-46.98,33.3,8.05,10.54,.066)
  slab(-64.27,-.35,6.46,4.16,.066)
  surface(w,'西侧线性排水',64,256,c=>{
    c.fillStyle='#414346';c.fillRect(0,0,64,256)
    c.fillStyle='#a6a7a4'
    for(const i of [2,31,58])c.fillRect(i,0,4,256)
    for(let i=0;i<16;i++)c.fillRect(2,i*16,60,4)
  })
  w.add(flat,-59.98,.068,22,.172,1,122,white,0,'西侧线性排水',null,{...uv,h:178})
  surface(w,'雨水井',256,256,c=>{
    c.translate(128,128)
    c.fillStyle='#5f5750';c.beginPath();c.arc(0,0,127,0,7);c.fill()
    c.strokeStyle='#93897b';c.lineWidth=3
    for(let a of [121,112,100,30,23]){c.beginPath();c.arc(0,0,a,0,7);c.stroke()}
    c.rotate(.55);c.fillStyle='#948877'
    for(let i=-9;i<=9;i++)for(let j=-9;j<=9;j++)if(i*i+j*j<87&&i*i+j*j>10)c.fillRect(i*10-3,j*10-3,7,6)
    c.rotate(-.55);c.textAlign='center';c.font='bold 17px sans-serif';c.fillText('雨水',0,6)
  },{alphaTest:.48})
  for(const [x,z] of [[-55.1,-5],[-54.23,3.5],[-54.23,5.18],[-57.51,23.44],[-55.3,54],[-57.1,74.1]]){
    w.add(flat,x,.069,z,.77,1,.77,white,0,'雨水井',null,uv)
  }
}

// Keep just the printed inserts from the site photographs. Steelwork and
// glazing have separate thickness, so the pages never appear on the back.
function gallery(w){
  const name='西校道实景展页'
  const canvas=document.createElement('canvas');canvas.width=2048;canvas.height=2048
  const ctx=canvas.getContext('2d'),map=new T.CanvasTexture(canvas)
  map.colorSpace=T.SRGBColorSpace;map.anisotropy=8
  w.materials[name]=new T.MeshPhongMaterial({name,map,vertexColors:true,shininess:25,specular:0x141617})
  const image=new Image()
  image.onload=()=>{
    ctx.scale(2048/2560,2048/2816);ctx.drawImage(image,0,0,2560,2816)
    // The two-line heading and school motto can be read in photo 7.
    for(let i=5;i<=7;i++){
      ctx.save();ctx.translate(i%2*1280,(i>>1)*704)
      const g=ctx.createLinearGradient(0,0,0,123)
      g.addColorStop(0,'#c8dbe6');g.addColorStop(.8,'#e7edf1');g.addColorStop(1,'#dce6ee')
      ctx.fillStyle=g;ctx.fillRect(0,0,1280,122)
      ink(ctx,26,25,35,38,'#254a53',true);ink(ctx,70,29,147,21,'#254a53')
      ctx.textAlign='center';ctx.fillStyle='#243e52';ctx.font='bold 37px SimSun,serif'
      ctx.fillText('破界自华：指向科技拔尖创新人才早期培养的',685,53,895)
      ctx.fillText('“自华”课程体系构建与实践',659,102)
      ctx.fillStyle='#bdd5e3';ctx.fillRect(0,647,1280,57)
      ctx.fillStyle='#527494';ctx.font='33px KaiTi,serif';ctx.fillText('进德修业　格物致知',232,686)
      ctx.restore()
    }
    map.needsUpdate=true
  }
  image.src=faces
  const b=(...args)=>w.box(...args)
  // An opening at the existing east passage preserves the route from Xiūyè.
  function row(west,start,end,pages){
    const x=west?-60.96:-51.14,step=(end-start)/pages.length
    const angle=west?half:-half
    for(const [i,page] of pages.entries()){
      w.at(x,end-(i+.5)*step,angle,()=>{
        const a=step-.188,h=1.38,y=1.58
        b(0,y,0,a,h,.104,'#9d9e99')
        b(0,y,-.055,a-.092,h-.063,.012,'#b5babc')
        w.add(sheet,0,y,.055,a-.063,h-.072,1,white,0,name,null,
          {x:(page%2)*.5+.002,y:.75-(page>>1)*.25+.001,w:.496,h:.248})
        for(const s of side){
          const u=s*(a/2+.034)
          b(0,y+s*h*.5,.012,a+.025,.067,.143,'#a2a69e')
          b(0,y+s*(h*.5+.021),.086,a,.018,.011,'#e4e5dc')
          b(s*(a/2-.014),y,.008,.053,h,.137,silver)
          for(const dy of [-.38,.38])b(u,y+dy,.012,.09,.095,.103,steel)
          w.add(post,u,1.23,0,.047,2.32,.047,white,0,'展架钢管',null,uv)
          w.cyl(u,2.384,0,.065,.062,.043,steel)
          w.add(cap,u,2.481,0,.093,.093,.093,white,0,'展架钢管',null,uv)
        }
      })
    }
    w.hit(x,1.32,(start+end)*.5,.162,2.43,end-start)
  }
  const post=new T.CylinderGeometry(1,1,1,12),cap=new T.SphereGeometry(1,14,10)
  surface(w,'展架钢管',128,128,c=>{
    const g=c.createLinearGradient(0,0,0,128)
    ;['#647079','#fafdfb','#abb9c6','#596869','#303d31','#849477','#f5eedf','#56534b','#c6cdd2'].forEach((v,i)=>g.addColorStop([0,.12,.29,.36,.48,.51,.55,.72,1][i],v))
    c.fillStyle=g;c.fillRect(0,0,128,128)
  },{specular:0xbbc2cc,shininess:63})
  row(true,2,26.6,[0,0,1,1,2,3,3,3,4])
  row(false,14,26.6,[5,6,5,7,6])
  row(false,1.37,10.94,[5,6,7,5])
}

function crossing(w){
  // Tall glazed square over the avenue. Lower covered walks branch east and west.
  const b=(...args)=>w.box(...args)
  surface(w,'丝印采光顶',128,128,c=>{
    c.fillStyle='#87aab7';c.fillRect(0,0,128,128)
    c.fillStyle='#f4f7fa'
    for(let j=0;j<8;j++)c.fillRect(j*16,0,7,128)
  },{side:T.DoubleSide,transparent:true,opacity:.53,depthWrite:false,shininess:42})
  function cover(x0,x1,z0,z1,y,n,m,fascia){
    const x=(x0+x1)/2,z=(z0+z1)/2,a=x1-x0,d=z1-z0
    w.add(flat,x,y+.144,z,a,1,d,white,0,'丝印采光顶',null,{...uv,w:n*3,h:m})
    for(let i=0;i<=n;i++){
      const u=x0+a*i/n,edge=i===0||i===n
      b(u,y,z,edge?.24:.107,edge?.393:.206,d+.124,steel)
      if(!edge&&i%2===1)for(let k=1;k<m;k+=4){
        const v=z0+k*d/m
        w.cyl(u,y-.205,v,.063,.066,.216,'#25282c')
        w.cyl(u,y-.315,v,.047,.047,.012,'#fffbe4',10,'light')
        if(n===10&&k===5&&(i===3||i===7))w.lamps.push([u,v,y-.33])
      }
    }
    for(let j=0;j<=m;j++)b(x,y+.051,z0+j*d/m,a,.125,.073,steel)
    for(const v of [z0,z1]){
      b(x,y-.025,v,a+.21,.32,.167,steel)
      b(x,y+.036,v+(v<z?-.09:.09),a+.241,fascia,.056,'#a7aaa7')
      for(let i=1;i<5;i++)b(x0+i*a/5,y+.036,v+(v<z?-.12:.12),.017,fascia,.014,'#626669')
    }
  }
  cover(-61.52,-51.09,28.76,37.84,4.89,10,10,.47)
  cover(-51.09,-42.49,28.77,37.83,4.06,8,9,.385)
  for(let z of [28.76,37.84]){
    for(let x of [-61.52,-51.09,-46.73,-42.49]){
      const h=x<-50?4.9:4.1
      if(x===-61.52)b(x,4.66,z,.247,.49,.247,steel)
      else w.wall(x,h*.5,z,.218,h,.218,steel)
      b(x+.107,2.07,z,.029,4.05,.181,'#616867')
      b(x,.186,z,.321,.29,.322,'#656868',0,'granite')
    }
  }
  // Suspended downlights are recessed below the joists, never in the traffic lane.
  for(const x of [-61.52,-51.09])b(x,4.612,33.3,.24,.471,9.22,steel)
  w.add(flat,-64.28,4.674,33.3,5.49,1,9.04,white,0,'丝印采光顶',null,{...uv,w:13})
}

function garden(w){
  // Use spherical UVs rather than the architectural box projection on clipped shrubs.
  w.materials['球形绿篱']=w.materials.hedge.clone()
  const b=(...args)=>w.box(...args),r=w.rand
  // Picket tops, slotted horizontal rails and stone caps share the same batch.
  function border(west,lo,hi,boards=false){
    const x=west?-60.71:-51.36,z=(lo+hi)*.5,len=hi-lo,s=west?1:-1
    const h=west?.363:.188,wood=west?'#9e5943':'#eeeede',width=west?1.16:1
    w.wall(x,h*.5,z,width,h,len,west?'#575d61':'#afb1ac',0,'granite')
    b(x,h,z,width+.036,.042,len+.04,west?'#929694':'#d8d6ce',0,'stone')
    const n=Math.round(len/.083),u=x+s*(width/2-.093)
    for(let i=0;i<n;i++){
      const v=lo+(i+.5)*len/n
      b(u,h+.114,v,.035,.197,.066,wood)
      b(u,h+.215,v,.033,.018,.05,wood)
    }
    for(let y of [.076,.174])b(u-s*.026,h+y,z,.023,.033,len,wood)
    for(let i=1;i<len;i+=1.21)b(x+s*width*.5,h/2,lo+i,.012,h-.018,.011,'#474c4b')
    b(x,h+.12,z,width-.36,.21,len,'#495d33',0,'hedge')
    for(let j=0;j<len;j+=.225){
      const v=lo+j,scale=west?.29:.213
      w.bush(x+s*.141,h+.248,v,.374,scale*(.81+r()*.37),.346,
        (west?['#39592c','#234c36','#304e23']:['#71833a','#868139','#728534'])[j*61%3|0])
      if(west)for(let k=0;k<3;k++){
        const tint=['#fa4059','#e73e73','#fff0d5','#e0386b','#d32758','#f28496'][(r()*6)|0]
        w.bush(x+.36*r(),h+.36+r()*.161,v+r()*.214,.104,.097,.119,tint)
      }
    }
    if(boards||!west){
      const back=west?-62.19:-49.22
      b(back,.031,z,west?2.18:3.66,.052,len,'#839c4f',0,'grass')
    }
  }
  border(true,1.69,28.19,true)
  border(true,38.47,81.29)
  for(let [a,b] of [[-14,-1.43],[1.29,10.95],[13.98,28.21],[38.45,52.47],[55.55,81.25]])border(false,a,b)
  // Mature broadleaf trees, with two slightly offset rows and a gap for the steel crossing.
  for(const s of side){
    const west=s<0
    for(let [i,z] of (west?[3.41,10.64,17.36,23.4,42.67,49.53,56.29,62.51,69.34,78.65]:
      [-10.41,-4.64,2.13,8.6,15.43,21.52,27.32,40.37,47.73,56.62,64.72,73.53,80.55]).entries()){
      const x=(west?-61.99:-50.19)+r()*.41
      const R=4.11+r()*.89
      avenueTree(w,x,z,6.66+r()*2.19,R,-s*(.783+r()*.914))
      w.hit(x,1.87,z,.414,3.73,.414)
      plantBed(w,x-s*2,.07,z,1.27,2.9,11,9)
    }
  }
  for(const z of [-12.8,4.61,17.82,26.67,41.85,51.4,60.63,70.88,79.51]){
    const x=-50.66,h=3.42
    w.cyl(x,h/2,z,.047,.066,h,'#999e9c')
    w.cyl(x,.484,z,.084,.119,.96,'#767d80')
    w.cyl(x,.97,z,.113,.121,.063,silver)
    w.cyl(x,3.311,z,.109,.055,.23,silver)
    w.add(ring,x-.239,h,z,.322,.274,.201,'#b0b9b9')
    w.cyl(x-.498,h-.026,z,.082,.077,.067,steel)
    w.cyl(x-.498,h-.066,z,.064,.064,.016,'#fff7c5',14,'light')
    w.hit(x,1.7,z,.16,3.4,.16)
    w.lamps.push([x-.498,z,h-.066])
  }
  // Return of the low hedge into the covered Xiūyè walkway.
  for(const [z,len] of [[27.79,5.86],[38.91,5.86]]){
    b(-47.43,.111,z,len,.187,.65,'#bec1b8',0,'stone')
    b(-47.43,.333,z,len,.34,.56,'#798c3e',0,'hedge')
    for(let i=0;i<72;i++)b(-50.36+.081*i,.278,z+(z<30?.31:-.31),.057,.224,.038,'#eeefdf')
    for(let dx of [-.94,1.71]){
      const x=-47.43+dx,v=z+(z<30?-1.86:1.86)
      w.cyl(x,1.04,v,.596,.623,1.86,'#648545',14,'hedge')
      topiary(w,x,1.375,v,.65)
      w.hit(x,1.085,v,1.08,2.16,1.08)
    }
  }
  for(const z of [39.3,55.6]){
    const len=z<40?13.47:25.68
    b(-45.85,.023,z+len/2,7.47,.051,len,'#91a959',0,'grass')
  }
  for(let i=0;i<9;i++){
    const x=-45.74-1.4*Math.sin(i),z=58.3+i*2.67
    if(i%3===0)w.add(rock,x,.152,z,1.12,.565,.758,'#9d8a6e',i,'granite')
    else topiary(w,x,.05,z,.61+.36*r())
  }
}

function topiary(w,x,y,z,r){
  w.add(sphere,x,y+.67*r,z,r,.76*r,r,'#7a9a56',0,'球形绿篱',null,{...uv,w:Math.ceil(4*r),h:1.6*r})
  crown(w,x,y+.77*r,z,r*.97,r*.71,'#70924d')
}
const sphere=new T.SphereGeometry(1,20,13)
const rock=new T.IcosahedronGeometry(1,2)
const rv=rock.attributes.position
for(let i=0;i<rv.count;i++){
  const x=rv.getX(i),y=rv.getY(i),z=rv.getZ(i)
  const k=1+.092*Math.sin(3*x+4*y-3*z)+.061*Math.cos(11*x-6*z)
  rv.setXYZ(i,k*x+.17*y,k*y,k*z)
}
rock.computeVertexNormals()

function banks(w){
  // The characters are planted in the grade, reading south to north from the road.
  const canvas=document.createElement('canvas');canvas.width=canvas.height=48
  const ctx=canvas.getContext('2d',{willReadFrequently:true})
  ctx.textAlign='center';ctx.font='42px KaiTi, STKaiti, "Microsoft YaHei", sans-serif'
  const b=(...args)=>w.box(...args),r=w.rand
  for(const [lo,hi,words,top] of [[2.14,27.38,'立志成才',2.49],[39.25,60.01,'复兴中华',2.29]]){
    const mid=(hi+lo)/2,len=hi-lo,rise=top-.11
    const geo=new T.BoxGeometry(1,1,1),v=geo.attributes.position
    for(let i=0;i<v.count;i++)v.setY(i,v.getY(i)>0?.11+(.5-v.getX(i))*rise:0)
    geo.computeVertexNormals()
    w.add(geo,-69.89,0,mid,8.16,1,len,'#9baf52',0,'grass')
    w.hit(-69.89,1.13,mid,8.16,2.6,len)
    b(-63,.045,mid,5.65,.071,len,'#90a652',0,'grass')
    for(const u of [lo,hi])w.tilt(-69.89,(top+.11)/2,u,Math.hypot(8.16,rise),.122,.136,'#aaa9a2',0,-Math.atan(rise/8.16),'granite')
    const hedgeX=lo>30?-73.58:-72.91
    b(hedgeX,top+.32,mid,.819,.685,len,'#69893c',0,'hedge')
    for(let i=.31;i<len;i+=.395)w.bush(hedgeX+.15,top+.607,lo+i,.48,.181,.37,'#63813a')
    for(let j=0;j<4;j++){
      const z=hi-(j+.5)*len/4
      ctx.clearRect(0,0,48,48)
      ctx.fillText(words[j],24,39)
      const pixels=ctx.getImageData(0,0,48,48).data
      for(let t=0;t<48;t++)for(let i=0;i<48;i++)if(pixels[(t*48+i)*4+3]>64){
        const dx=(t-23)*.145,x=-69.53+dx, y=.11+(-65.81-x)*rise/8.16
        w.add(nugget,x,y+.055+r()*.045,z-(i-24)*len/252,.12,.092,.094,
          ['#842f46','#823842','#772536','#a6444b'][Math.floor(r()*4)],r()*6)
      }
    }
    if(lo>30){
      for(let i=0;i<6;i++){
        const z=41.1+i*3.38
        w.cyl(-73.36,3.355,z,.044,.081,1.99,'#5e503e')
        topiary(w,-73.36,3.11,z,.626)
        topiary(w,-73.36,3.86,z,.474)
      }
      // White tile fins and the shaded horizontal planter louvers of Dezheng.
      for(let i=0;i<=5;i++){
        const z=39+i*4.2
        b(-73.468,11.63,z,.57,18.95,.59,'#f3f3eb',0,'mosaic')
        if(i===5)break
        for(let f=0;f<5;f++){
          const h=2.16+f*3.8
          for(let k=0;k<(f?10:5);k++)b(-73.41,h+.24+k*.115,z+2.1,.138,.092,3.67,'#808782')
          if(f===1||f===3)for(let j=0;j<13;j++){
            w.bush(-73.48,h+1.39,z+.43+.272*j,.218,.203,.245,j%3?'#698649':'#8f914b')
            w.bush(-73.37,h+1.58,z+.43+.272*j,.086,.068,.078,j%3?'#ee7877':'#fee1bd')
          }
        }
      }
      b(-73.1,4.36,40.32,.094,1.52,2.48,'#273136',0,'granite')
      ;['自 我 赋 能','自 主 成 长','自 觉 兴 华'].forEach((label,i)=>w.sign(label,-73.048,4.82-i*.45,40.32,2.22,.422,'#f3dba1','transparent',half))
      for(let i=0;i<6;i++)topiary(w,-66.31-i*1.27,.19+.32*i,60.59,.572)
    }else{
      // Narrow return links the two flights, behind the trimmed hedge.
      b(-74.13,2.314,14.97,1.56,.296,26.13,'#bdbcb5',0,'stone')
      b(-73.34,2.224,14.56,1.018,.45,25.17,'#999d91',0,'granite')
      w.hit(-72.985,2.428,14.24,.716,1.78,24.57)
      b(-74.13,2.274,28.38,1.62,.132,1.13,'#cecac1',0,'stone')
      w.add(rock,-64.65,.164,4.28,1,.58,.661,'#92826a',-.48,'granite')
      for(let z of [7,13,19,24]){
        b(-63.33,.19,z,.34,.285,.39,steel)
        w.tilt(-63.36,.362,z,.479,.084,.532,steel,0,.284)
        w.tilt(-63.373,.407,z,.417,.007,.483,'#8598a1',0,.284)
      }
    }
  }
  // Secondary flight at the north end of the glass frontage, flanked by stepped planting.
  for(let j=0;j<16;j++){
    const x=-65.81-(j+.5)*.51,h=.063+(j+1)*.15
    b(x,h/2,.02,.51,h,2.22,'#bcbbb5',0,'granite')
    b(x+.23,h-.01,.02,.069,.027,2.23,'#dedbd4')
    for(const s of side){
      if(s>0&&j>=14)continue
      b(x,h/2+.034,.02+s*1.597,.51,h+.068,.987,'#736f64',0,'granite')
      if(j%3===0&&j!==15)topiary(w,x,h+.071,.02+s*1.587,.558)
    }
    for(let i=0;i<4;i++)b(x-.19+i*.127,h/2+.026,-2.096,.077,h+.066,.064,'#97644d',0,'oak')
  }
  b(-74.49,1.222,.02,1.04,2.478,4.16,'#bab9b4',0,'stone')
  b(-75.065,1.225,.02,.13,2.45,4.16,'#7e817c',0,'granite')
  w.hit(-75.065,1.744,.02,.13,3.66,4.16)
  for(let j=-2;j<=2;j++)w.cyl(-74.98,2.99,.02+j*.98,.039,.039,1.09,silver)
  for(let j=0;j<5;j++)b(-74.98,2.635+j*.219,.02,.047,.046,4.16,steel)
  for(let z of [-1.11,1.15]){
    w.tilt(-69.51,1.305,z,7.74,.144,.162,'#e0ded7',0,-.286,'granite')
    w.hit(-69.54,1.37,z,7.46,3.67,.196)
  }
  w.hit(-70.41,1.39,-1.69,9.26,3.67,.94)
  b(-74.097,2.327,1.562,1.619,.27,1.1,'#bab9b4',0,'stone')
  b(-63.17,.042,.02,5.32,.028,2.98,'#c8bdb0',0,'stone')
}

function ends(w){
  const b=(...args)=>w.box(...args)
  // A line of low round planters separates the open sports forecourt.
  for(let i=0;i<7;i++){
    const z=-4.5-i*3.42,x=-60.78-.24*i
    w.cyl(x,.161,z,.835,.856,.215,'#cfcdc3',28,'granite')
    topiary(w,x,.264,z,.85)
    w.hit(x,.724,z,1.42,1.48,1.42)
  }
  // The crossing to the playing field remains open to westbound pedestrians.
  w.at(-56.39,-61.37,0,()=>{
    for(let i=0;i<=10;i++){
      const x=i*.249-1.245
      w.cyl(x,.807,0,.031,.031,1.522,'#b76055')
      w.cyl(x,1.59,0,.047,.047,.066,silver)
      if(i<10)for(const s of side){
        w.beam(x,.77-s*.49,.049,x+.249,.77+s*.49,.049,.024,'#acada0')
        w.cyl(x+.124,.76,.069,.038,.038,.06,'#90392d')
      }
    }
    w.wall(1.41,.857,0,.344,1.584,.596,'#a9473e')
    w.hit(0,.881,0,2.57,1.612,.48)
  })
  surface(w,'球场菱形网',128,128,c=>{
    c.strokeStyle='#244841';c.lineWidth=6
    c.beginPath();c.moveTo(0,0);c.lineTo(128,128);c.moveTo(128,0);c.lineTo(0,128);c.stroke()
  },{alphaTest:.17,side:T.DoubleSide})
  for(let [x,len] of [[-64,26],[-40,11]]){
    w.add(sheet,x,2.01,92.7,len,3.56,1,white,0,'球场菱形网',null,{...uv,w:len*7,h:24})
  }
  b(-65.294,.022,65.94,8.72,.059,10.95,'#859c58',0,'grass')
  b(-64.03,.019,75.22,6.06,.057,8.19,'#819f52',0,'grass')
  for(let i=0;i<19;i++)topiary(w,-61.56,.068,60.53+i*.517,.42)
  for(let [x,z] of [[-60.4,91.05],[-46.18,91.2],[-42,84.2]]){
    broadleaf(w,x,z,5.4,4.57,false,true)
    w.hit(x,2,z,.55,4,.55)
  }
}

export function westAvenue(w){
  const seed=w.seed
  w.seed=117019
  w.group('西校道 · 石道与采光廊')
  paving(w);crossing(w)
  w.group('西校道 · 展廊与花境')
  gallery(w);garden(w)
  w.group('西校道 · 立志成才与复兴中华')
  banks(w)
  w.group('西校道 · 体育馆与球场路口')
  ends(w);gymPanels(w)
  w.seed=seed
}

// Two recessed brick bays seen beyond the display stands. The bronze
// figures are simplified silhouettes, raised clear of the masonry.
function gymPanels(w){
  const b=(...args)=>w.box(...args)
  w.at(-84,-42,-.34,()=>w.at(18.75,0,half,()=>{
    for(let j=0;j<2;j++)w.at(-22.575+6.45*j,.534,0,()=>{
      b(0,4.47,0,5.52,7.52,.17,'#98583f',0,'tiles')
      b(0,8.18,.17,5.56,.26,.41,'#b46645',0,'tiles')
      b(0,.56,.084,5.5,.256,.21,'#78675e',0,'granite')
      const bronze='#b58b62'
      function cast(points,dz=.123){
        const sh=new T.Shape()
        points.forEach(([x,y],i)=>i?sh.lineTo(x,y):sh.moveTo(x,y))
        sh.closePath()
        const g=new T.ExtrudeGeometry(sh,{depth:.073,bevelSegments:1,bevelSize:.034,bevelThickness:.019})
        w.add(g,0,0,dz,1,1,1,bronze)
      }
      if(j===0){
        w.ball(.5,6.07,.206,.269,.302,.121,bronze)
        cast([[.26,5.78],[.63,5.39],[.13,4.79],[-.23,4.01],[-.82,4.32],[-.34,4.98],[-.29,5.46]])
        cast([[.26,5.53],[1.14,4.97],[1.85,5.74],[1.53,4.96],[1.24,4.66],[1.04,4.63],[.04,5.09]],.158)
        cast([[0,5.26],[-1.15,5.29],[-1.94,4.62],[-1.34,5.53],[-1.14,5.62],[.06,5.64]],.178)
        cast([[-.67,4.44],[1.01,4.15],[1.23,3.93],[.34,2.59],[.68,2.45],[.014,2.41],[.75,3.77],[-.53,3.81]],.183)
        cast([[-.24,4.24],[-1.33,3.18],[-2.12,3.5],[-2.32,3.14],[-1.22,2.83],[-.92,3.04],[-.17,3.86]])
      }else{
        w.ball(-.367,5.58,.184,.258,.309,.113,bronze)
        w.ball(1.45,7.17,.168,.332,.332,.174,bronze)
        cast([[-.52,5.19],[.2,5.4],[.28,4.75],[.52,3.8],[-.16,3.72],[-.56,4.58]])
        cast([[-.4,5.2],[.25,6.2],[1.22,6.91],[.58,6.03],[.06,4.99]],.162)
        cast([[-.45,4.89],[-1.13,5.96],[-.29,6.78],[-1.52,6.055],[-.75,4.8]],.162)
        cast([[-.09,3.94],[-.48,2.62],[-1.23,1.42],[-.71,1.53],[-.84,1.62],[.003,2.44],[.44,3.83]])
        cast([[.49,4.02],[1.05,2.87],[2.12,2.33],[2.21,1.86],[1.86,2.17],[.76,2.42],[-.053,3.68]],.157)
      }
      for(let i=0;i<3;i++){
        const y=1.27+i*.18
        w.beam(-2.2,y,.13,-.28,y+.18,.13,.026,bronze)
        w.beam(-.28,y+.18,.13,2.2,y+.89,.13,.026,bronze)
      }
    })
  }))
}
