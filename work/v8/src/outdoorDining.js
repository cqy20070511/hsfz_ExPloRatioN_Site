// Outdoor dining. Tables, seats and students share the centres in diningPlan.
// Slats, curved armrests and the red parasols are visible in the opening of
// the 2023 Yangcheng Evening News canteen visit and in the 7046 photo set.
import * as T from 'three'
import {annexTables,inSmallRoom,parasolAt} from './diningPlan.js'
const H=Math.PI/2,rail='#c0b6a5',trim='#9c9385',dark='#68645b'
const planks=['#d5ae79','#dfbc8a','#d8b37c','#e0bd92','#cda476']
const pick=n=>planks[n%planks.length]
function armchair(w,n){
  const tube=(x,y,z,X,Y,Z,r=.014,c=rail)=>w.beam(x,y,z,X,Y,Z,r,c,6,'metal')
  // Feed the existing seat interaction and snack actions with the actual seat centre.
  w.seat(0,.5222,0,0,'餐凳')
  for(let j=0;j<6;j++)w.box(0,.511,(j-2.5)*.074,.449,.022,.069,pick(n+j),0,'oak')
  for(const s of [-1,1]){
    const x=s*.235
    w.box(x,.492,0,.024,.047,.465,rail,0,'metal')
    tube(x,.087,-.255,x,.496,-.206,.018)
    tube(x,.087,.244,x,.6,.187,.018)
    for(const z of [-.254,.243])w.cyl(x,.081,z,.019,.019,.026,dark,7)
    tube(x,.48,-.208,x,1.003,-.276,.016)
    const arc=[[.187,.584],[.172,.644],[.147,.677],[.103,.691],[-.23,.691]]
    for(let j=1;j<arc.length;j++) {
      const [z,y]=arc[j-1],[Z,Y]=arc[j]
      tube(x,y,z,x,Y,Z,.017)
    }
    w.box(x,.695,-.067,.038,.014,.316,rail,0,'brushed')
  }
  for(let i=0;i<4;i++){
    const y=.708+i*.076,z=-.237-i*.0097
    w.tilt(0,y,z,.447,.066,.024,pick(n+i+2),-.13,0,'oak')
    if(i===0||i===3)for(const s of [-1,1])w.box(.204*s,y,z+.012,.008,.008,.006,trim,0,'metal')
  }
  for(let i=-2;i<2;i++){
    const y=t=>1.031-t*t*.007
    tube(i*.118,y(i),-.276,(i+1)*.118,y(i+1),-.276,.013)
  }
}
// Slightly bowed octagonal canopy. Each panel has a turned-down hem and
// a separately lit underside. Ribs, runner and pull cord are below the fabric.
function umbrella(w,n){
  const radius=1.328,lip=2.248,top=2.678
  const fabric=['#af1932','#bd1c32','#a01b31'],metal='#d8cbb3'
  w.cyl(0,.101,0,.256,.28,.065,'#918d85',22,'granite')
  w.cyl(0,.174,0,.061,.083,.116,trim,14,'metal')
  w.cyl(0,1.435,0,.023,.027,2.49,metal,12,'metal')
  w.cyl(0,.856,0,.045,.045,.015,dark,12)
  w.cyl(0,2.018,0,.047,.039,.105,metal,12)
  w.cyl(0,top+.019,0,.048,.064,.054,'#90162e',10)
  for(let i=0;i<8;i++){
    const a=(i+.5)*H/2,angle=a+H/2
    const point=(t,r,y)=>[Math.sin(t)*r,y,Math.cos(t)*r]
    const v=[point(a,.041,top),point(angle,.041,top),point(a,radius*.62,2.454),point(angle,radius*.62,2.454),
             point(a,radius,lip),point(angle,radius,lip),point(a,radius,lip-.044),point(angle,radius,lip-.044)]
    const indices=[0,2,1,2,3,1,2,4,3,4,5,3,4,6,5,6,7,5]
    for(const rev of [false,true]){
      const geo=new T.BufferGeometry()
      geo.setAttribute('position',new T.Float32BufferAttribute(v.flat(),3))
      geo.setIndex(rev?[...indices].reverse():indices);geo.computeVertexNormals()
      w.add(geo,0,0,0,1,1,1,rev?'#9f1a2b':fabric[(n+i)%3])
    }
    for(let j of [0,2]){
      const [x,y,z]=v[j],[X,Y,Z]=v[j+2]
      w.beam(x,y-.024,z,X,Y-.024,Z,.013,metal,6,'metal')
    }
    const [x,,z]=v[2]
    w.beam(0,2.023,0,x*.83,2.457,z*.83,.01,metal,6,'metal')
  }
  w.beam(.024,2.43,0,.078,1.758,.029,.004,'#d9c4af',5)
  w.beam(.078,1.758,.029,.025,2.058,.014,.004,'#d9c4af',5)
}
function diningSet(w,u,v,i,kit){
  if(inSmallRoom(u)){
    kit.station(w,u,v)
    if(i%4===1)kit.tray(w,u+.192,v+.367,H,true)
    return
  }
  w.at(u,v,0,()=>{
    // Keep a continuous passage between chair backs, including the shop shortcut.
    w.hit(0,.503,0,1.81,.883,1.718,0,false)
    w.hit(0,.493,0,.858,.74,1.753)
    w.box(0,.808,0,.874,.076,1.766,rail,0,'metal')
    w.box(0,.846,0,.791,.008,1.688,dark)
    for(let k=0;k<7;k++)w.box((k-3)*.112,.841,0,.108,.023,1.679,pick(i+k),0,'oak')
    for(let s of [-1,1]){
      w.box(s*.416,.846,0,.042,.014,1.762,rail,0,'brushed')
      w.box(0,.846,s*.864,.815,.014,.038,rail,0,'brushed')
      for(let t of [-1,1]){
        const x=s*.384,z=t*.824
        w.box(x,.431,z,.055,.689,.055,rail,0,'metal')
        w.box(x,.086,z,.056,.035,.056,dark)
        w.at(s*.634,t*.359,-s*H,()=>armchair(w,i+(s===t?0:1)))
      }
    }
    if(i%4===1||i===4)kit.tray(w,.182,.358,H,true)
    if(i%3===0){
      w.cyl(-.199,.932,-.43,.038,.032,.156,'#f5dec0',12)
      w.cyl(-.199,1.014,-.43,.04,.041,.012,'#f7f4e5',12)
      w.beam(-.199,1.011,-.43,-.187,1.083,-.446,.004,'#eee9d9',6)
    }
    if(parasolAt(i))umbrella(w,i)
  })
}
function pavement(w,u,v,width,depth){
  w.box(u,.035,v,width,.059,depth,'#b4afa5',0,'granite')
  const nx=Math.round(width/.599),nz=Math.round(depth/.599)
  const dx=width/nx,dz=depth/nz
  for(let i=0;i<nx;i++)for(let j=0;j<nz;j++){
    const tone=['#bdb8b0','#c7c3b8','#c2beb7','#bbb7ad','#c7c1b6'][(i*11+j*17+i*j)%5]
    w.box(u+dx*(i+.5-nx*.5),.062,v+dz*(j+.5-nz*.5),dx-.007,.014,dz-.007,tone,0,'granite')
  }
  for(let s of [-1,1])w.box(u,.068,v+s*(depth*.5-.047),width,.008,.094,'#8d8982',0,'stone')
}
export function outdoorDining(w,kit){
  pavement(w,-12.7,38.86,20.48,13.71)
  pavement(w,26,-.042,9.97,27.002)
  for(const [i,[u,v]] of annexTables.entries())diningSet(w,u,v,i,kit)
}
