import {roundWall} from './stairwell.js'
import * as T from 'three'
const pi=Math.PI,F=4.05,C='#f8f6ef',B='#ebe7dd',A='#d8bf9f',metal='#99a2a0'
const drum=new T.CylinderGeometry(1,1,1,36)
const oval=(w,x,y,z,rx,h,rz,col,mat='ceramic')=>w.add(drum,x,y,z,rx,h,rz,col,0,mat)
export function windowsill(w,Y,id,mode){
  // Framed corridor windows and the double row of blue steel lockers.
  const col=['#8ed6b9','#8cc9dd','#edce9b','#98d9bc','#87c8d9','#a1c5ee'][id%6]
  for(let s of [-1,1]){
    w.box(s*2.802,Y+1.94,2.353,.12,1.94,.097,'#382f2b',0,'paint')
    w.box(s*4.8,Y+1.97,2.40,.33,3.8,.07,col)
    let prev=[2.79*s,Y+2.34]
    for(let i=1;i<=7;i++){
      let t=i*pi/14,xx=s*(2.29+Math.cos(t)*.5),yy=Y+2.34+Math.sin(t)*.5
      w.beam(...prev,2.4,xx,yy,2.4,.041,'#392c27')
      let h=Y+2.88-yy
      w.box((xx+prev[0])/2,Y+2.88-h/2,2.355,Math.abs(xx-prev[0])+.007,h,.075,col)
      prev=[xx,yy]
    }
  }
  w.box(0,Y+3.294,2.361,9.93,.874,.055,col,0,'plaster')
}
// The cabinet backs are the guard walls. Fronts always face the public gallery.
export function lockers(w,Y,mode){
  w.box(0,Y+.548,2.564,5.47,1.075,.411,'#e4e7e4')
  w.hit(0,Y+.54,2.568,5.47,1.08,.42)
  w.box(0,Y+.548,2.777,5.41,.977,.032,'#25363e')
  w.box(0,Y+1.087,2.561,5.49,.036,.442,metal,0,'brushed')
  w.box(0,Y+1.05,2.793,5.486,.025,.04,'#253338',0,'paint')
  w.box(0,Y+.041,2.781,5.461,.068,.035,'#34404a',0,'paint')
  w.beam(-2.74,Y+1.26,2.64,2.74,Y+1.26,2.64,.027,metal,10,'metal')
  for(let x of [-2.68,-1.34,0,1.34,2.68]){
    w.beam(x,Y+1.07,2.64,x,Y+1.26,2.64,.021,metal,10,'steel')
    w.cyl(x,Y+1.116,2.64,.048,.061,.022,'#c2c3bb',16,'steel')
    w.cyl(x,Y+1.13,2.64,.028,.039,.014,'#7d8984',12,'steel')
  }
  for(let k=0;k<13;k++)for(let t=0;t<2;t++){
    let x=(k-6)*.414,y=Y+.785-t*.48
    const blue=['#76a9cf','#7cafd0','#76a3c8','#7daace'][(k+t)%4]
    w.box(x,y,2.802,.405,.47,.032,blue,0,'paint')
    // Folded lip, two rolled knuckles, recessed pull and stainless key slot.
    w.box(x,y+.23,2.82,.396,.006,.005,'#a0c4de',0,'paint')
    for(const dy of [-.16,.16])w.box(x-.198,y+dy,2.822,.009,.048,.011,'#183a65',0,'metal')
    w.box(x+.144,y,2.821,.047,.125,.009,'#111b25',0,'rubber')
    w.box(x+.144,y,2.832,.034,.109,.022,'#273238',0,'paint')
    w.box(x+.144,y+.036,2.845,.035,.034,.013,'#c9d3d1',0,'steel')
    w.box(x+.144,y+.036,2.852,.004,.018,.003,'#242322')
    w.box(x+.144,y-.009,2.844,.024,.056,.003,'#151e22')
    w.sign(''+(2*(12-k)+1+t),x-.137,y+.19,2.826,.119,.069,'#1c3343','#f8f7ee')
  }
  if(mode===1){
    w.box(0,Y+1.105,2.565,5.49,.025,.469,'#f6f4ed',0,'paint')
    w.box(0,Y+1.08,2.799,5.49,.045,.023,'#1a2732')
    const loop=(x,h,z,a,b,c,r)=>{for(let i=0;i<18;i++){
      const t=i*pi/9,u=t+pi/9
      w.beam(x+a*Math.sin(t),Y+h,z+b*Math.cos(t),x+a*Math.sin(u),Y+h,z+b*Math.cos(u),r,c,5)
    }}
    for(let i=0;i<7;i++)loop(1.835+i*.027,1.121+i*.004,2.529,.212-i*.012,.091+(i%2)*.011,'#cc2825',.005)
    for(let i of [-1,1]){
      loop(.29,1.126,2.549+i*.033,.037,.027,'#1b3da8',.009)
      w.beam(.321,Y+1.125,2.55+i*.026,.495,Y+1.128,2.55-i*.022,.008,metal,6,'metal')
    }
    w.cyl(.886,Y+1.174,2.509,.023,.061,.106,'#b8dfec',12,'glazing')
    loop(.886,1.223,2.509,.026,.026,'#de2820',.009)
    w.box(-.203,Y+1.118,2.509,.437,.007,.124,'#252332',.27)
    w.box(.012,Y+1.125,2.533,.213,.008,.083,'#2a2839',-.33)
  }
}
// Capsule-shaped beds along the roadside between the cross passages.
function arcadeBeds(w,s){
  const seed=w.seed
  for(const x of [-12.05,2.71]){
    const length=x<0?8.72:7.9,r=.864,c=length/2-r
    w.at(x*s,-6.612,0,()=>{
      w.wall(0,.262,0,c*2,.403,2*r,'#9caeaa',0,'granite')
      w.box(0,.47,0,2*c,.079,r*2+.107,'#bfc9bc',0,'stone')
      w.box(0,.516,0,2*c,.038,1.39,'#495935',0,'grass')
      for(const u of [-1,1]){
        oval(w,u*c,.263,0,r,.412,r,'#9caeaa','granite')
        oval(w,u*c,.47,0,r+.052,.076,r+.052,'#bfc9bc','stone')
        oval(w,u*c,.517,0,r-.168,.036,r-.168,'#495935','grass')
        w.hit(c*u,.267,0,1.371,.42,1.37)
        for(let k=0;k<=12;k++){
          const a=k*pi/12,U=u*(c+.768*Math.sin(a)),V=.768*Math.cos(a)
          if(!(k%6))w.cyl(U,.649,V,.017,.019,.286,metal,7,'steel')
          if(k){
            const q=(k-1)*pi/12
            w.beam(U,.793,V,u*(c+.768*Math.sin(q)),.793,.768*Math.cos(q),.026,'#ced3cd',7,'steel')
          }
        }
        w.beam(-c,.793,u*.768,c,.793,u*.768,.026,'#ced3cd',8,'steel')
        for(let j=-2;j<=2;j++)w.cyl(j*c/3,.649,u*.768,.017,.019,.286,metal,7,'steel')
      }
      for(let i=0;i<55;i++){
        w.bush((i/54-.5)*(length-.84),.567+.042*Math.cos(i),.378*Math.sin(4*i),.299,.162,.305,
          ['#7d9b4a','#5d7d37','#89a557','#446533'][i%4])
      }
    })
  }
  w.seed=seed
}
export function arcade(w,s){
  arcadeBeds(w,s)
  w.box(0,.042,-.25,50,.032,11.5,'#fffdf8',0,'terrazzo')
  for(let x=-25;x<=25;x+=5){
    if(x!==-s*25) {
      if([-15,-5,10,20].includes(x*s))w.box(x,3.60,3.85,.26,.3,3.18,'#e2ece3')
      else w.box(x,3.60,-.25,.26,.3,11.47,'#e2ece3')
    }
    for(let z of [-4.8,1,4.84]){
      if(x===-s*25&&z<4)continue
      if(z===1&&[-15,-5,10,20].includes(x*s))continue
      w.cyl(x,1.965,z,.35,.35,3.85,'#e4cda7',24,'reeds')
      w.cyl(x,.091,z,.359,.362,.061,'#bbaa90',24,'granite')
      w.cyl(x,3.69,z,.363,.35,.15,'#e9d5ae',24,'reeds')
      w.hit(x,1.92,z,.655,3.84,.655)
      if(x!==25&&z<4){
        let t=z<0?-1.98:3.02
        w.box(x+2.51,3.62,t,.72,.196,.71,'#b6bdb5')
        w.box(x+2.51,3.486,t,.61,.078,.61,'#fffcef',0,'light')
      }
    }
  }
  for(let z of [-4.8,4.84])w.box(0,3.60,z,50,.36,.38,'#daebe2')
  w.box(0,3.63,-5.815,50,.338,.274,'#90b8c8')
  for(let i=-4;i<=4;i++){
    w.box(5*i,3.47,-3.02,.187,.195,3.49,'#f3f4ee')
    w.box(5*i,3.62,1,.22,.27,2.44,'#f6f6ef')
  }
  // Coloured triangular ceiling bays on the ground floor, June 2025.
  const panel=new T.BufferGeometry()
  panel.setAttribute('position',new T.Float32BufferAttribute([-.5,0,-.5,.5,0,-.5,0,0,0],3))
  panel.setAttribute('uv',new T.Float32BufferAttribute([0,0,1,0,.5,.5],2))
  panel.setIndex([0,1,2]);panel.computeVertexNormals()
  for(let j=0;j<10;j++)for(let row=0;row<2;row++){
    if(!row&&j>=2&&j<=7)continue
    const dep=row?3.84:5.8,z=row?2.92:-1.9,x=-22.5+5*j
    const col=['#55b98c','#8ab5cd','#e1bf76','#86b6b8'][(j+row)%4]
    const a=Math.atan2(dep,5)
    w.add(panel,x,3.697,z,4.85,1,dep-.14,row?col:'#f3f0de',(row+j)%2?pi:0)
    for(let k of [-1,1])w.box(x,3.596,z,Math.hypot(dep,5)-.12,.249,.14,'#faf5e6',k*a)
  }
}
function greenery(w,x,y,z,qty,span){
  for(let j=0;j<qty;j++){
    let dx=x+span*((j+.5)/qty-.5),dz=z+.045*w.rand(),r=.11+w.rand()*.123
    let col=w.pick(['#406433','#779353','#589054','#568051','#99ab52'])
    w.bush(dx,y,dz,r,r*.86,.16,col)
    if(j%2===1){
      let drop=.28+w.rand()*.48
      for(let k=1;k<5;k++)w.bush(dx+.049*Math.sin(k*1.65),y-drop*k*.24,dz+.105,.128-.011*k,.088,.073,col)
    }
  }
}
// Hollow parapet with ceramic outer and inner faces, a coping and a projecting slab.
function curvedWall(){
  const p=[],uv=[],ids=[]
  let distance=0
  for(let i=0;i<=24;i++){
    const t=i/24*Math.PI-Math.PI/2,x=2.151*Math.sin(t),z=.856*Math.cos(t)
    if(i)distance+=Math.hypot(.57*(x-p[p.length-12]),z-p[p.length-10])
    for(let [dx,dz,y] of [[x,z,0],[x,z,1],[x*.919,z*.82,1],[x*.919,z*.82,0]]){
      p.push(dx,y,dz);uv.push(distance/(.57*2*pi),y)
    }
    if(i){
      let j=i*4-4
      for(let a=0;a<4;a++){let u=j+a,v=j+(a+1)%4;ids.push(u,u+4,v,v,u+4,v+4)}
    }
  }
  let g=new T.BufferGeometry()
  g.setAttribute('position',new T.Float32BufferAttribute(p,3));g.setAttribute('uv',new T.Float32BufferAttribute(uv,2));g.setIndex(ids)
  g=g.toNonIndexed();g.computeVertexNormals();return g
}
const curve=curvedWall()
curve.userData.arcLength=true
export function balcony(w,Y,j,side){
  let tan=j===1?'#e2c8aa':'#f2efe7'
  const start=-17.39,end=4.4,mid=side*(start+end)/2,span=end-start,step=4.7,ratio=.57
  w.hit(mid-side*3.806,Y+.528,5.42,span+7.612,1.061,.186)
  function straight(x,len){
    w.box(x,Y+.528,5.42,len,1.061,.186,C,0,'ceramic')
    w.box(x,Y+1.067,5.42,len,.045,.223,'#bfc3b8')
  }
  straight(-side*21.195,7.61)
  for(let s of [-1,1]){const width=span/2-2*step-2.07*ratio;straight(mid+s*(span/2-width/2),width)}
  for(let k=-1.5;k<2;k++)straight(mid+k*step,step-4.14*ratio)
  w.box(mid,Y-.183,5.463,span,.445,.229,tan,0,'ceramic')
  for(let k=-2;k<=2;k++){
    const x=mid+k*step
    w.cyl(x,Y+2.11,4.996,.256,.256,3.86,'#efe1ca',20,'reeds')
    w.hit(x,Y+2.11,4.996,.514,3.86,.514)
    w.add(curve,x,Y-.167,5.417,ratio,1.269,1,'#e6efeb',0,'ceramic')
    w.add(curve,x,Y+1.101,5.417,ratio*1.006,.057,1.018,'#cbd4ce',0,'ceramic')
    oval(w,x,Y-.263,5.31,ratio*1.971,.279,.86,'#c9d1d0')
    oval(w,x,Y-.121,5.457,ratio*2.072,.241,.765,'#a0bfbe')
    if(j===1){
      oval(w,x,Y-.478,5.61,ratio*2.53,.62,1.32,'#dfc9ac')
      greenery(w,x,Y-.099,6.871,19,2.12)
    }
    if(j===5){
      oval(w,x,24.29,5.34,ratio*2.132,.964,.934,'#e0ebe7')
      oval(w,x,23.71,5.345,ratio*1.83,.199,.826,'#c4ccca')
      oval(w,x,24.786,5.34,ratio*2.147,.061,.978,'#cdc9ba','plain')
    }
    if(k!==2){
      w.box(x+step/2,Y+.897,5.61,.95,.29,.38,'#c0b29a',0,'ceramic')
      w.box(x+step/2,Y+.768,5.677,1.009,.047,.329,metal,0,'metal')
      greenery(w,x+step/2,Y+1.05,5.847,8,.893)
    }
  }
  if(j===5)w.box(mid,24.786,5.31,span,1.328,.58,'#ebd6ba',0,'ceramic')
  if(j===1)w.box(mid,3.603,5.446,span,.824,.58,'#ebd6ba',0,'ceramic')
}

function transitional(w,s,north){
  // Fan out towards the corners. The return is deeper on the north side.
  const d=north?6.99:7.783,dx=north?7.95:6.167,len=Math.hypot(d,dx),a=-s*Math.atan2(d,dx)
  w.at(s*(north?21.045:7.4835),5.47+d*.5,a,()=>{
    if(north)w.box(0,14.14,0,len+.18,20.32,.24,C,0,'ceramic')
    else{
      w.hit(0,14.14,0,len+.095,20.62,.22)
      const open=3.0
      w.box(s*open/2,14.045,0,len-open+.03,20.50,.205,C,0,'ceramic')
      for(let z of [-1,1])w.box(s*2.30,14.02,.078*z,.14,20.5,.1,'#e2d7c9',0,'reeds')
    }
    w.box(0,24.814,0,len+.24,1.303,.59,'#ebd6ba',0,'ceramic')
    w.box(0,3.704,0,len+.3,.811,.63,A,0,'ceramic')
    for(let j=1;j<=5;j++){
      const y=F*j
      if(!north){
        let x=-s*(len/2-1.5),b=-s*.612
        roundWall(w,x,0,y-.29,y+3.76,3.03,y+2.11,.82,-1)
        w.box(b,y+1.55,.134,1.28,1.93,.054,'#372f30')
        w.beam(b,y+2.506,.125,b,y+2.506,.15,.645,'#362d2a',20)
        w.box(b,y+1.55,.175,1.139,1.946,.048,'#283438',0,'glass')
        w.beam(b,y+2.505,.161,b,y+2.505,.19,.577,'#253237',20)
        w.add(curve,b,y-.077,.112,.669,1.087,1.038,'#eff2ee',0,'ceramic')
        w.add(curve,b,y+.996,.112,.676,.045,1.052,'#cecfc6',0,'granite')
        oval(w,b,y+.043,.106,1.43,.169,.89,'#c4d0cb')
        oval(w,b,y-.208,.128,1.301,.257,.796,'#cccecc')
        for(let i=-6;i<6;i++){
          const x1=b+1.34*Math.sin(i*.25),x2=b+1.34*Math.sin((i+1)*.25)
          const z1=.19+.75*Math.cos(i*.25),z2=.19+.75*Math.cos((i+1)*.25)
          w.beam(x1,y+1.24,z1,x2,y+1.24,z2,.032,'#777572',7,'metal')
          if(!(i%3))w.cyl(x1,y+1.09,z1,.024,.024,.29,metal,7,'metal')
        }
        if(j===1)greenery(w,b,y-.02,1.17,19,2.29)
      }else{
        for(let k of [-1,0,1]){
          const x=s*k*len/3
          w.box(x,y+2.37,.133,len/3-.075,1.69,.054,'#513d39')
          if(k===-1){
            w.box(x,y+2.37,.171,len/3-.251,1.55,.036,'#597887',0,'glass')
            for(let t of [-1,0,1])w.box(x+t*.85,y+2.37,.192,.051,1.55,.069,'#302d2c')
          }else for(let i=-5;i<=5;i++)w.tilt(x,y+2.371+i*.144,.201,len/3-.069,.085,.145,'#8a4940',-.41)
          w.box(x+s*len/6,y+2.019,.262,.258,4.068,.19,A,0,'reeds')
        }
      }
    }
    if(!north){
      for(let k of [-1,1]){
        let phrase=k===1?'尊师爱校文明守纪':'好学进取立志成才'
        ;[...phrase].forEach((ch,i)=>{
          let x=s*2.744+k*.841,y=22.51-2.071*i-(i>3?.732:0)
          w.sign(ch,x-.041,y-.054,.136,1.374,1.549,'#755445')
          w.sign(ch,x,y,.17,1.375,1.55,'#e9b454')
        })
      }
    }
  })
  if(!north)return
  const cx=s*22.12,cz=7.989
  w.cyl(cx,1.819,cz,.367,.357,3.556,'#dfc79e',24,'reeds')
  w.cyl(cx,.242,cz,.382,.395,.376,'#98866b',24,'reeds')
  w.hit(cx,1.8,cz,.68,3.6,.68)
  // Close the taper at soffit and roof with two triangulated planes.
  const tri=new T.BufferGeometry()
  tri.setAttribute('position',new T.Float32BufferAttribute([17.05*s,0,5.4,25.14*s,0,5.4,25.14*s,0,5.54+d],3))
  tri.setIndex(s>0?[0,2,1]:[0,1,2]);tri.computeVertexNormals()
  w.add(tri,0,25.466,0,1,1,1,B)
  tri.setIndex(s>0?[0,1,2]:[0,2,1]);tri.computeVertexNormals()
  w.add(tri,0,3.41,0,1,1,1,B)
  w.box(s*25.09,24.84,5.46+d/2,.38,1.264,d,'#e9d6c1',0,'ceramic')
}
function banners(w){
  w.group('毕业季 · 长联')
  for(let s of [-1,1]){
    let x=6.495+s*4.70,txt=s<0?'破题阵问星芒蓝袍六月震八荒':'铸文魂修理魄聚清三载听回响'
    w.box(x,13.285,6.412,1.39,16.132,.045,'#eb302c')
    for(let i of [-1,1]){
      w.box(x+i*.687,13.285,6.435,.032,16.131,.045,'#f36d40')
      w.box(x+i*.619,13.285,6.443,.01,16.079,.012,'#ffcc75')
      w.beam(x-.711,13.285+i*8.062,6.43,x+.711,13.285+i*8.062,6.43,.047,'#ac2520')
    }
    ;[...txt].forEach((ch,i)=>w.sign(ch,x,20.531-i*1.122-(i>=3?.392:0)-(i>=6?.412:0),6.457,1.192,1.292,'#ffce67'))
  }
}
export function corners(w,side){
  transitional(w,side,false)
  transitional(w,-side,true)
  if(side<0)banners(w)
}
// Three views of the same corner (A317, A351, A358). Keep the existing
// library footprint and the sightline from the high east gallery.
export function bell(w){
  w.group('红砖钟亭')
  w.at(-92.5,5,0,()=>{
    const brick='#a34c37',cap='#e5dfcd',steel='#6e7975',ink='#303134'
    const box=(...args)=>w.box(...args)
    box(0,22.89,0,6.63,21.89,6.63,brick,0,'tiles')
    for(const [y,d,h,c] of [[33.78,6.99,.23,cap],[34,6.89,.19,steel],[34.18,7.16,.24,cap]]){
      box(0,y,0,d,h,d,c,0,'ceramic')
    }
    for(let i=0;i<4;i++)w.at(0,0,i*pi/2,()=>{
      for(const s of [-1,1]){
        box(s*2.48,22.93,3.347,1.68,21.69,.19,brick,0,'tiles')
        box(s*2.48,34,3.35,1.83,.58,.45,cap,0,'ceramic')
      }
      // Two narrow lights per storey, inset between the projecting brick piers.
      for(let j=0;j<4;j++){
        const y=14.68+j*4.39
        box(0,y+2.07,3.35,3.33,.54,.16,cap,0,'tiles')
        for(const s of [-1,1]){
          const x=s*1.016
          box(x,y,3.359,1.081,3.78,.12,ink)
          box(x,y,3.431,.96,3.59,.036,(i+j)%2?'#46606a':'#355361',0,'glass')
          for(const dx of [-.503,0,.503])box(x+dx,y,3.475,.059,3.74,.073,'#b7c7bd',0,'brushed')
          for(const dy of [-1.837,.194,1.837])box(x,y+dy,3.476,1.088,.074,.077,cap,0,'ceramic')
          box(x,y-1.897,3.469,1.17,.095,.237,cap)
        }
      }
      w.tilt(0,32.012,3.38,1.181,1.181,.187,'#633931',0,pi/4)
      w.tilt(0,32.102,3.476,1.121,1.121,.145,cap,0,pi/4,'ceramic')
      for(const s of [-1,1]){
        box(s*2.471,35.047,2.51,1.733,1.52,1.76,brick,0,'tiles')
        box(s*2.471,35.81,2.51,1.897,.158,1.928,cap)
        box(s*2.678,37.011,2.678,.218,2.287,.218,steel,0,'metal')
        w.beam(s*2.68,37.175,2.68,s*1.73,38.04,2.68,.061,steel,5)
      }
      for(let j=0;j<3;j++)box(0,34.58+j*.35,3.131,3.32,.083,.093,'#b1b6a8',0,'steel')
      box(0,34.884,3.131,.068,1.21,.07,steel)
      box(0,37.986,2.732,5.73,.162,.29,steel,0,'metal')
      for(let j=-8;j<=8;j++)box(j*.391,38.124,3.265,.133,.218,1.285,'#564d45')
      box(0,38.311,3.823,7.83,.187,.191,ink,0,'metal')
    })
    // Open pavilion, visible bell lip, timber soffit and shallow four-slope cap.
    w.cyl(0,36.75,0,.463,.831,1.664,'#504338',24,'metal')
    w.cyl(0,35.981,0,.829,.966,.194,'#786044',24,'metal')
    w.cyl(0,37.897,0,.114,.114,.819,ink,8)
    box(0,38.311,0,7.665,.194,7.665,'#443631')
    w.at(0,0,pi/4,()=>w.cyl(0,38.932,0,.733,5.588,1.198,'#495159',4,'metal'))
    for(const i of [-1,1])for(const j of [-1,1])w.beam(i*3.96,38.398,j*3.96,i*.516,39.559,j*.516,.068,steel,6,'metal')
    w.cyl(0,39.94,0,.017,.066,.923,steel,8)
  })
}
