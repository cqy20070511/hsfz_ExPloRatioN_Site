import * as T from 'three'
import {arcName,ink} from './schoolPrint.js'

// All characters are authored in metres, facing +Z. The placement matrix turns
// that towards stage -Z and compensates for the hall's horizontal scale.
const white=0xf9faf5,navy=0x172c56,blue=0x20488e,green=0x138059,metal=0x263049
const pi=Math.PI, V=(...a)=>new T.Vector3(...a)

// Shared face, school print and viewfinder sheet. The small details are painted
// once, rather than adding dozens of meshes to every face and jacket.
function audienceSheet(){
  const canvas=document.createElement('canvas')
  canvas.width=canvas.height=1024
  const c=canvas.getContext('2d')
  const rect=(x,y,w,h,color)=>{c.fillStyle=color;c.fillRect(x,y,w,h)}
  function oval(x,y,w,h,col){
    c.fillStyle=col;c.beginPath();c.ellipse(x,y,w,h,0,0,2*pi);c.fill()
  }
  function line(d,width,color){
    c.beginPath();c.moveTo(d[0],d[1]);c.quadraticCurveTo(...d.slice(2))
    c.strokeStyle=color;c.lineWidth=width;c.stroke()
  }
  c.lineCap='round'
  rect(0,0,1024,1024,'white')
  for(let i=0;i<8;i++){
    c.save();c.translate(128+i%4*256,128+Math.floor(i/4)*256)
    const y=(i%3-1)*3,smile=i%2===1
    for(const s of [-1,1]){
      c.save();c.scale(s,1)
      line([24,-28+y,44,-39,68,-30],5,'#3b2723')
      oval(43,y,18,7.6,'#fff8ec')
      oval(42,y,8,8,'#321b19')
      oval(42,y,5.5,6,'#140f18')
      oval(39,y-3,2.6,2.3,'white')
      line([24,y,44,y-14,63,y-3],3.7,'#26161b')
      if(i===0||i===3||i===5){
        c.strokeStyle='#262839';c.lineWidth=3.6
        c.beginPath();c.ellipse(44,y+3,32,24,.02,0,2*pi);c.stroke()
        line([0,y,8,y-2,13,y+2],3.8,'#282a39')
        line([76,y-1,90,y-6,110,y-7],4.2,'#282a39')
      }
      line([3,38,8,40,11,37],2.6,'#b46c50')
      c.restore()
    }
    if(smile){oval(0,63,24,8,'#892f31');oval(0,61,19,4,'#fff2df')}
    line([-27,58,0,69+(smile?3:0),27,58],4,'#9d433d')
    c.restore()
  }
  rect(0,512,1024,180,'#020307')
  arcName(c,6,517,1012,160)
  ink(c,8,706,172,190,'#0a7550',true)
  c.fillStyle='#0a7550';c.font='bold 53px KaiTi,serif';c.fillText('华 附',27,954)
  // Portrait-mode camera preview, including a lit stage, focus marks and shutter.
  rect(256,704,160,304,'#080d1d')
  const sky=c.createLinearGradient(0,755,0,936)
  sky.addColorStop(0,'#310813');sky.addColorStop(.42,'#bf172c')
  sky.addColorStop(.68,'#f59751');sky.addColorStop(1,'#151743')
  rect(256,748,160,187,sky)
  for(let j=0;j<6;j++){
    const x=271+j*26
    line([x,758,335,832,400-26*j,883],6,'#9bd4ff91')
    oval(x,758,5,5,'white')
    oval(x,856,5,6,'#131529');rect(x-5,862,10,21,'#131529')
  }
  c.lineWidth=1.6;c.strokeStyle='white';c.strokeRect(315,833,42,42)
  oval(335,973,17,17,'white');oval(276,726,5,5,'#ff2749')
  rect(294,724,45,3,'white')
  const map=new T.CanvasTexture(canvas)
  map.colorSpace=T.SRGBColorSpace;map.anisotropy=4
  return map
}

// Geometry is shared by every spectator with the same haircut and arm pose.
// A small material code selects jacket, screen emission or the school decal.
function seatedStudent(style,pose){
  const pos=[],index=[],paint=[],uv=[],part=[],color=new T.Color()
  const skin=[0xf2bf9d,0xe7ad89,0xf1c3a6,0xf8c9a4,0xeaba9b,0xf4bf99,0xdca487,0xe9b496][style]
  const hair=[0x1b1b29,0x302329,0x1f1d23,0x342628][style%4]
  const jacket=style!==1&&style!==5,shirt=jacket?blue:white
  const side=Math.sign(pose),height=Math.abs(pose)
  let arm=0,lamp
  function point(v,c,mode=0,u=900,y=900){
    pos.push(...v);color.setHex(c);paint.push(color.r,color.g,color.b)
    uv.push(u/1024,1-y/1024);part.push(arm,mode)
    return pos.length/3-1
  }
  function patch(vertices,c,mode=0,[x=896,y=896,w=8,h=8]=[]){
    const i=point(vertices[0],c,mode,x,y+h)
    point(vertices[1],c,mode,x+w,y+h);point(vertices[2],c,mode,x+w,y)
    point(vertices[3],c,mode,x,y)
    index.push(i,i+1,i+2,i,i+2,i+3)
  }
  // Each ring is [height, half-width, half-depth, lateral, forward].
  function loft(rows,n,c,mode=0,transform){
    const start=pos.length/3
    for(const [r,[h,w,d,x=0,z=0]] of rows.entries())for(let k=0;k<n;k++){
      const t=2*pi*k/n
      const p=V(x+w*Math.sin(t),h,z+d*Math.cos(t))
      let args=[]
      if(transform)args=transform(p,t,r)||[]
      const i=point(p,c,mode,...args),j=k===n-1?i+1-n:i+1
      if(r)index.push(i-n,j-n,i,i,j-n,j)
      if(k>0&&k<n-1){
        if(!r)index.push(start,j,i)
        if(r===rows.length-1)index.push(start+n*r,i,j)
      }
    }
  }
  function limb(a,b,r,q,c,mode=0,n=7){
    const axis=b.clone().sub(a),len=axis.length()
    const rot=new T.Quaternion().setFromUnitVectors(V(0,1,0),axis.normalize())
    loft([[0,r,r],[len,q,q]],n,c,mode,p=>{p.applyQuaternion(rot).add(a)})
  }
  function box(x,y,z,w,h,d,c,mode=0){
    loft([[y-h/2,w*.7071,d*.7071],[y+h/2,w*.7071,d*.7071]],4,c,mode,(p,a)=>{
      p.x=x+w*.5*Math.sign(Math.sin(a+.78));p.z=z+d*.5*Math.sign(Math.cos(a+.78))
    })
  }
  function band(a,b,r,q,c,mode=0){
    limb(a,b,r,q,c,mode,8)
  }
  for(const s of [-1,1]){
    const knee=V(.106*s,.076,.394),ankle=V(s*.114,-.394,.345+.022*s)
    limb(V(.084*s,.076,-.034),knee,.092,.078,blue)
    limb(knee.clone().add(V(0,.035,0)),ankle,.078,.053,blue)
    loft([[-.467,.057,.128],[-.428,.056,.125],[-.381,.048,.069]],7,white,0,(p,t,r)=>{
      p.x+=ankle.x;p.z+=ankle.z+(r===2?.014:.054)
    })
    box(ankle.x,-.445,ankle.z+.052,.106,.017,.238,navy)
  }
  loft([[.037,.15,.096],[.175,.174,.117],[.384,.183,.118],[.508,.19,.095],[.554,.08,.06]],12,shirt,1)
  loft([[.505,.059,.059],[.647,.047,.048]],8,skin)
  loft([[.493,.091,.084],[.556,.077,.075]],10,jacket?blue:navy,jacket?1:0)
  if(jacket){
    for(const s of [-1,1]){
      patch([[0,.33,.123],[.093*s,.33,.108],[.093*s,.413,.108],[0,.413,.123]],white)
      patch([[.093*s,.33,.108],[.17*s,.33,.059],[.175*s,.413,.059],[.093*s,.413,.108]],white)
    }
    box(0,.29,.119,.01,.414,.009,navy)
    for(let i=-2;i<2;i++){
      const back=(k,h)=>[k*.075,h,-.125*Math.sqrt(1-(k*.075/.188)**2)]
      patch([back(i+1,.391),back(i,.391),back(i,.46),back(i+1,.46)],white,3,[(-i+1)*256,512,256,176])
    }
  }else{
    for(const s of [-1,1])limb(V(.078*s,.529,.062),V(0,.432,.122),.013,.01,navy)
  }
  patch([[.071,.34,.118],[.106,.34,.103],[.106,.403,.103],[.071,.403,.118]],white,0,[1,700,190,266])

  // Face texture is projected on the front half only. A swept hairline and
  // separate side locks, ponytails and buns keep the back rows recognisable.
  loft([[.603,.037,.041,0,.05],[.644,.068,.079,0,.021],[.704,.081,.099],[.777,.079,.098],[.817,.042,.05]],12,skin,0,(p,t)=>{
    if(Math.cos(t)<-.1)return [128+style%4*256,243+Math.floor(style/4)*256]
    return [128+style%4*256+p.x*1270,128+Math.floor(style/4)*256+(.704-p.y)*1090]
  })
  for(const s of [-1,1])limb(V(s*.077,.667,-.001),V(s*.077,.716,.007),.011,.017,skin,0,5)
  limb(V(0,.663,.096),V(0,.701,.096),.011,.004,skin,0,5)
  const long=style===4||style===7
  loft([[.68,.084,.106],[.761,.095,.118],[.82,.077,.091],[.846,.034,.044]],12,hair,0,(p,t,r)=>{
    const front=Math.cos(t)
    if(!r)p.y+=.077*front+.013*Math.cos(t*5+style)+(long&&front<.25?-.134:0)
    if(r===1)p.y+=.027*front
    p.x+=r*r*.0012*Math.sin(style*5);p.z-=.007
  })
  if(style===3||style===6){
    limb(V(0,.768,-.071),V(.011,.783,-.144),.039,.046,hair)
    limb(V(.011,.783,-.144),V(-.022,.52,-.15),.047,.026,hair)
    limb(V(.011,.758,-.144),V(.01,.771,-.144),.049,.046,style===3?navy:0xb1464f)
  }
  for(const s of [-1,1]){
    arm=s===side?s:0
    const shoulder=V(.18*s,.503,0)
    const elbow=arm?V(.209*s,.531+height*.069,.269-height*.026):V(.223*s,.224,.055)
    const wrist=arm?V(.17*s,.69+height*.102,.385-height*.038):V(.11*s,.192,.306)
    const upper=(t)=>shoulder.clone().lerp(elbow,t)
    if(jacket){
      band(upper(-.08),upper(.24),.054,.068,blue,1)
      band(upper(.24),upper(.38),.068,.066,white)
      band(upper(.38),upper(.54),.066,.063,green)
      band(upper(.54),upper(1.08),.063,.056,blue,1)
    }else band(upper(-.08),upper(1.08),.056,.056,white,1)
    limb(elbow.clone().lerp(wrist,-.07),wrist,.056,.036,shirt,1)
    limb(elbow.clone().lerp(wrist,.87),wrist,.042,.037,navy)
    if(!arm){
      limb(wrist,V(.048*s,.177,.351),.034,.022,skin)
      continue
    }
    const x=wrist.x,y=wrist.y+.075,z=wrist.z
    const shell=[0x151626,0xe2d6ca,0x455f79,0x563546][style%4]
    // The LED sits beside the dual camera, away from the gripping fingers.
    limb(wrist,V(x+.035*s,y-.022,z-.013),.032,.03,skin)
    box(x,y,z,.083,.164,.014,shell)
    box(x,y,z-.008,.078,.157,.004,0x070918)
    patch([[x+.036,y-.074,z-.011],[x-.036,y-.074,z-.011],[x-.036,y+.074,z-.011],[x+.036,y+.074,z-.011]],white,2,[257,705,158,302])
    box(x-.015,y+.055,z+.008,.044,.046,.005,metal)
    for(const dy of [.045,.066])limb(V(x-.025,y+dy,z+.01),V(x-.025,y+dy,z+.014),.009,.009,0x050813)
    lamp=V(x-.005,y+.063,z+.015)
    limb(V(lamp.x,lamp.y,z+.01),lamp,.006,.006,0xffffff,2)
    for(let k=0;k<4;k++){
      const h=y-.059+k*.012
      limb(V(x+.046*s,h,z-.008),V(x+.015*s,h+.004,z+.012),.007,.006,skin,0,5)
    }
    limb(V(x+.039*s,y-.068,z-.012),V(x+.008*s,y-.035,z-.016),.01,.007,skin,0,5)
  }
  const geom=new T.BufferGeometry()
  geom.setAttribute('position',new T.Float32BufferAttribute(pos,3))
  geom.setAttribute('paint',new T.Float32BufferAttribute(paint,3))
  geom.setAttribute('uv',new T.Float32BufferAttribute(uv,2))
  geom.setAttribute('part',new T.Float32BufferAttribute(part,2))
  geom.setIndex(index);geom.computeVertexNormals()
  return {geom,lamp}
}

// The phone, fingers and optical centre all use this exact shoulder rotation.
// Sway is a second, smaller motion shared by the whole upper body.
const motion=`
  uniform float clock;
  attribute vec4 rhythm;
  vec3 dance(vec3 p,float side){
    float phase=clock*rhythm.y+rhythm.x;
    if(side!=0.){
      float a=rhythm.z*(.82*sin(phase)+.18*sin(1.47*phase+.7));
      vec2 pivot=vec2(.18*side,.503);
      p.xy=pivot+mat2(cos(a),sin(a),-sin(a),cos(a))*(p.xy-pivot);
    }
    float sway=sin(.68*phase+rhythm.x);
    p.x+=.019*sway*max(p.y,0.);
    p.y+=.006*sin(1.62*phase)*smoothstep(.12,.54,p.y);
    return p;
  }
`

function houseMaterial(clock){
  return new T.ShaderMaterial({
    uniforms:{clock,sheet:{value:audienceSheet()}},toneMapped:false,side:T.DoubleSide,
    vertexShader:motion+`
      attribute vec3 paint;
      attribute vec2 part;
      varying vec2 tex;
      varying vec3 tint;
      varying float surface;
      void main(){
        vec3 p=dance(position,part.x);
        // Different riser and folding-chair heights, feet planted on both.
        if(p.y<0.)p.y*=(instanceMatrix[3].y>.6?.364:.5215)/(.467*instanceMatrix[1].y);
        vec3 n=normalize(mat3(instanceMatrix)*normal+vec3(.00001));
        float front=max(0.,dot(n,vec3(.23,.45,-.86)));
        float edge=max(0.,dot(n,vec3(-.57,.68,.46)));
        vec3 light=vec3(.23,.27,.44)+front*vec3(.63,.53,.52)+edge*vec3(.42,.29,.33);
        float occlusion=.63+.37*smoothstep(.02,.5,p.y);
        vec3 base=part.y==1.?instanceColor:paint;
        tint=part.y==2.?paint:(light*base+.032*edge*edge*vec3(.61,.8,1.))*occlusion*rhythm.w;
        if(part.y!=2.){
          float spill=.51+.17*sin(instanceMatrix[3].z*.54+instanceMatrix[3].x*.38)+.12*front;
          tint*=mix(vec3(.12,.165,.28),vec3(.94,.93,1.),front*.66)*spill;
        }
        if(part.x!=0.&&part.y!=2.)tint+=base*vec3(.09,.15,.26)*smoothstep(.5,.94,p.y);
        tex=uv;surface=part.y;
        gl_Position=projectionMatrix*modelViewMatrix*instanceMatrix*vec4(p,1.);
      }
    `,
    fragmentShader:`
      uniform sampler2D sheet;
      varying vec2 tex;
      varying vec3 tint;
      varying float surface;
      void main(){
        vec3 col=texture2D(sheet,tex).rgb;
        if(surface>2.5&&col.r<.25)discard;
        gl_FragColor=vec4(tint*col,1.);
        #include <colorspace_fragment>
      }
    `
  })
}

function lightMaterial(clock){
  return new T.ShaderMaterial({
    uniforms:{clock},toneMapped:false,transparent:true,depthWrite:false,blending:T.AdditiveBlending,
    vertexShader:motion+`
      attribute vec4 emitter;
      varying vec2 coord;
      varying vec3 hue;
      varying float front,brightness,roll;
      void main(){
        mat4 modelView=modelViewMatrix*instanceMatrix;
        vec3 lamp=dance(emitter.xyz,emitter.w);
        vec3 screen=dance(emitter.xyz+vec3(.005,-.063,-.026),emitter.w);
        vec3 v=(modelView*vec4(lamp,1.)).xyz;
        float facing=dot(normalize(modelView[2].xyz),normalize(-v));
        front=smoothstep(-.18,.48,facing);
        v=mix((modelView*vec4(screen,1.)).xyz,v,front);
        float t=clock*rhythm.y+rhythm.x;
        roll=.62*sin(rhythm.x+.21)+.135*sin(t);
        brightness=(1.04+.33*sin(t*1.55)+.23*sin(t*.72+rhythm.x))*rhythm.w;
        hue=mix(vec3(.28,.48,1.),instanceColor,front);
        float radius=(.163+.0081*min(length(v),53.))*(.62+.38*front);
        coord=2.*uv-1.;
        radius*=.79+.27*brightness;
        v.xy+=coord*radius;
        v.z+=.015;
        gl_Position=projectionMatrix*vec4(v,1.);
      }
    `,
    fragmentShader:`
      varying vec2 coord;
      varying vec3 hue;
      varying float front,brightness,roll;
      void main(){
        float r=length(coord);
        if(r>1.)discard;
        vec2 p=abs(mat2(cos(roll),sin(roll),-sin(roll),cos(roll))*coord);
        float rays=exp(-32.*min(p.x,p.y))*exp(-3.7*r);
        float bloom=.88*exp(-6.3*r)+.22*exp(-6.9*r*r);
        float core=1.-smoothstep(.035,.127,r);
        vec3 flash=hue*(bloom+1.4*rays*front)+vec3(1.7*core*front);
        gl_FragColor=vec4(flash,brightness*(.24+.76*front)*(1.-smoothstep(.28,.996,r)));
      }
    `
  })
}

export function festivalAudience(root){
  let seed=19319
  const rand=()=>((seed=Math.imul(seed,1664525)+1013904223>>>0)/4294967296)
  const clock={value:0},material=houseMaterial(clock)
  const rows=new Map(),batches=new Map(),flashes=[]
  function seat(x,y,z){
    const style=Math.floor(rand()*8)
    const holding=rand()<(y>4?.81:z< -7?.56:.72)
    const pose=holding?(rand()<.5?-1:1)*(1+Math.floor(3*rand())):0
    const id=style*7+pose
    if(!batches.has(id))batches.set(id,{...seatedStudent(style,pose),actors:[]})
    const {actors,lamp}=batches.get(id)
    const shirt=style===1||style===5?white:rand()<.87?blue:[0x1a2745,0x5d3243,0x22687c,0x92354d][Math.floor(rand()*4)]
    const factor=.955+.106*rand()
    const turn=Math.atan2(x,24+z)*.73+(rand()-.5)*.28
    const matrix=new T.Matrix4().makeRotationY(pi+turn)
    matrix.scale(V(factor/.79,factor,y>.6?1:factor/.79))
    matrix.setPosition(x+.054*(rand()-.5),y,z+.078*(rand()-.5))
    const rhythm=[rand()*pi*2,1.12+rand()*1.03,.21+rand()*.235,.69+.45*rand()]
    actors.push({matrix,rhythm,tint:shirt})
    if(!rows.has(z))rows.set(z,[])
    rows.get(z).push(x)
    if(holding){
      const tint=[0x9bc8ff,0xc4deff,0xb6e7ff,0xffe6a5,0xded3ff][Math.floor(rand()*5)]
      flashes.push({matrix,rhythm,tint,emitter:[...lamp,Math.sign(pose)]})
    }
  }
  // Match the folding chairs and stepped galleries in auditorium.js exactly.
  // Leave aisle seats available to the player in each of the four blocks.
  for(const s of [-1,1])for(const bank of [4.77,12.86])for(let j=0;j<16;j++){
    for(let k=0;k<8;k++){
      if((j%4===0&&k===0)||(j%4===3&&k===7)||rand()<.023)continue
      seat(bank*s+(k-3.5)*.806,.5215,-12.7+j*1.77+(j>=8?2.73:0))
    }
  }
  for(let j=0;j<8;j++)for(let bank=0;bank<4;bank++)for(let k=0;k<10;k++)
    seat((bank-1.5)*8.45+(k-4.5)*.724,4.734+j*.394,26.28+j*.92)
  for(const s of [-1,1])for(let j=0;j<2;j++)for(let k=0;k<7;k++)
    seat(s*(12.43+k*.765),4.734,24.44+j*.92)

  for(const s of [-1,1])for(const bank of [4.77,12.86])for(let i=0;i<5;i++)
    for(let k=-4;k<=4;k++)seat(s*bank+k*.724,.644+.443*i,20.08+.92*i)

  function batch(geom,mat,actors,name){
    const mesh=new T.InstancedMesh(geom,mat,actors.length)
    mesh.name=name
    geom.setAttribute('rhythm',new T.InstancedBufferAttribute(new Float32Array(actors.flatMap(a=>a.rhythm)),4))
    actors.forEach(({matrix,tint},i)=>{
      mesh.setMatrixAt(i,matrix);mesh.setColorAt(i,new T.Color(tint))
    })
    root.add(mesh)
    return mesh
  }
  for(const {geom,actors} of batches.values())batch(geom,material,actors,'艺术节 · 观众')
  const quad=new T.PlaneGeometry()
  quad.setAttribute('emitter',new T.InstancedBufferAttribute(new Float32Array(flashes.flatMap(a=>a.emitter)),4))
  batch(quad,lightMaterial(clock),flashes,'艺术节 · 手机灯海').renderOrder=3
  function update(timeSeconds){clock.value=timeSeconds}
  const occupiedRows=Array.from(rows)
  update.occupied=(x,z)=>occupiedRows.some(([row,xs])=>Math.abs(row-z)<.42&&xs.some(a=>Math.abs(a-x)<.35))
  return update
}
