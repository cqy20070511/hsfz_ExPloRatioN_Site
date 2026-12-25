import * as T from 'three'
import {jindeHeight} from './plan.js'
import {printSheet} from './schoolPrint.js'
import {fabricMaps,fabricShader} from './fabric.js'
import {student,joints} from './students.js'
import {bakeClips} from './studentMotion.js'
import {schoolDay} from './studentWorld.js'

export function studentGeometry(m){
 const g=new T.BufferGeometry()
 g.setAttribute('position',new T.Float32BufferAttribute(m.p,3))
 g.setAttribute('normal',new T.Float32BufferAttribute(m.n,3))
 g.setAttribute('jointIndex',new T.Uint8BufferAttribute(m.joint,1))
 g.setAttribute('tint',new T.Uint8BufferAttribute(m.col,3,true))
 g.setAttribute('influence',new T.Uint8BufferAttribute(m.blend,2))
 g.setAttribute('surface',new T.Uint8BufferAttribute(m.surface,1))
 g.setAttribute('flow',new T.Uint8BufferAttribute(m.flow,3))
 // Four signed shorts are sufficient for millimetre-scale pattern pieces.
 const cut=new Int16Array(m.joint.length*4)
 for(let i=0;i<m.joint.length;i++){
   const uv=m.pattern?.[i],a=3*i,b=4*i
   cut[b]=Math.round(32767*(uv?uv[0]:m.p[a]+m.p[a+2]*.65))
   cut[b+1]=Math.round(32767*(uv?uv[1]:m.p[a+1]))
   cut[b+2]=Math.round(32767*(uv?uv[2]:.23))
   cut[b+3]=Math.round(32767*(uv?uv[3]:1))
 }
 g.setAttribute('cut',new T.Int16BufferAttribute(cut,4,true))
 g.setIndex(m.ix)
 return g
}
// All draw calls read one lighting rig. The standalone uniform preview has
// no scene lights or volume, so retain neutral daylight in that case.
function crowdLighting(lightField){
  let volume=lightField?.volume
  if(!volume){
    const neutral=new T.Data3DTexture(new Uint8Array([255,0]),1,1,1)
    neutral.format=T.RGFormat;neutral.needsUpdate=true;volume={value:neutral}
  }
  const printMap=typeof document==='undefined'?null:new T.CanvasTexture(printSheet())
  if(printMap){printMap.colorSpace=T.SRGBColorSpace;printMap.anisotropy=8}
  return {
    ...fabricMaps(),inkMap:{value:printMap},dayVolume:volume,
    sunDepth:{value:null},sunMatrix:{value:new T.Matrix4()},depthSize:{value:new T.Vector2()},
    sunTone:{value:new T.Vector3(.91,.84,.78)},skyTone:{value:new T.Vector3(.68,.77,.86)},
    sunDir:{value:new T.Vector3(.54,.74,.52).normalize()},
    haze:{value:new T.Vector4(0,0,0,0)}
  }
}
export function studentMaterial(lighting=crowdLighting()){
 return new T.ShaderMaterial({vertexShader,fragmentShader,side:T.DoubleSide,uniforms:{
   ...lighting,bones:{value:new Float32Array(joints*12)},brightness:{value:1},gesture:{value:new T.Vector4()}
 }})
}
const vertexShader=`
uniform vec4 bones[66],gesture;
attribute float jointIndex;
attribute vec3 tint,flow;
attribute vec2 influence;
attribute float surface;
attribute vec4 cut;
varying vec4 pattern;
varying vec3 paint,wPos,norm,dir;
varying float style;
vec3 posed(int id,vec4 p){
 int i=3*id;
 return vec3(dot(bones[i],p),dot(bones[i+1],p),dot(bones[i+2],p));
}
void main(){
 int j=int(jointIndex+.5);
 int other=int(influence.x+.5);
 float weight=influence.y/255.;
 vec3 q=position;
 if(j==20){
  float spread=abs(bones[23].y-bones[26].y);
  q.z*=1.+smoothstep(.025,.40,-q.y)*max(0.,(spread-.45)*1.26);
 }
 if(surface>11.5&&surface<12.5)q.xz+=gesture.xy*(1.-smoothstep(-.088,.064,q.y));
 if(j==2&&surface<2.5)q.y-=gesture.z*(1.-smoothstep(.021,.054,q.y))*smoothstep(.015,.08,q.z);
 vec3 pos=posed(j,vec4(q,1.)),n=posed(j,vec4(normal,0.));
 vec4 fibre=vec4((flow-128.)/127.,0.);
 vec3 axis=posed(j,fibre);
 if(weight>0.){
  float side=(j==4||j==8)?1.:-1.;
  vec3 d=other==1?vec3(.181*side,.427,0.):other==0?((j==1||j==20)?vec3(0.):vec3(side*.091,0.,0.)):vec3(0.,j<5?.303:.436,0.);
  pos=mix(pos,posed(other,vec4(q+d,1.)),weight);
  n=mix(n,posed(other,vec4(normal,0.)),weight);
  axis=mix(axis,posed(other,fibre),weight);
 }
 norm=mat3(modelMatrix)*n;
 dir=mat3(modelMatrix)*axis;
 wPos=(modelMatrix*vec4(pos,1.)).xyz;
 pattern=cut;style=surface;
 paint=tint*(tint*(tint*.305306011+.682171111)+.012522878);
 gl_Position=projectionMatrix*modelViewMatrix*vec4(pos,1.);
}`
const fragmentShader=`
#include <packing>
${fabricShader}
uniform float brightness;
uniform sampler2D inkMap;
uniform highp sampler3D dayVolume;
uniform vec3 sunDir,sunTone,skyTone;
uniform mat4 sunMatrix;
uniform sampler2D sunDepth;
uniform vec2 depthSize;
uniform vec4 haze;
varying vec3 paint,wPos,norm,dir;
varying vec4 pattern;
varying float style;
float sat(float t){return clamp(t,0.,1.);}
float sunlight(){
 if(depthSize.x==0.)return 1.;
 vec3 p=(sunMatrix*vec4(wPos,1.)).xyz;
 if(any(lessThan(p,vec3(0.)))||any(greaterThan(p,vec3(1.))))return 1.;
 vec2 texel=p.xy*depthSize-.5;
 vec2 f=fract(texel),uv=(floor(texel)+.5)/depthSize,d=1./depthSize;
 vec4 depth=vec4(
   unpackRGBAToDepth(texture2D(sunDepth,uv)),
   unpackRGBAToDepth(texture2D(sunDepth,uv+vec2(d.x,0.))),
   unpackRGBAToDepth(texture2D(sunDepth,uv+vec2(0.,d.y))),
   unpackRGBAToDepth(texture2D(sunDepth,uv+d)));
 vec4 pass=step(vec4(p.z-.00016),depth);
 return mix(mix(pass.x,pass.y,f.x),mix(pass.z,pass.w,f.x),f.y);
}
void main(){
 vec3 n=norm*inversesqrt(max(1.e-8,dot(norm,norm))),v=normalize(cameraPosition-wPos);
 float dist=length(wPos-cameraPosition);
 float proximity=1.-smoothstep(2.8,7.,dist);
 vec3 base=paint;
 if(style>12.5&&style<13.5){
   vec4 mark=texture2D(inkMap,pattern.xy);
   if(mark.a<.37)discard;
   base=mark.rgb;
 }
 bool cloth=(style>6.5&&style<11.5)||style>13.5;
 if(style>13.5){
   vec2 grid=pattern.xy*vec2(49.,53.);
   vec2 line=abs(fract(grid+.5)-.5)/max(fwidth(grid),vec2(.018));
   base*=1.-.49*(1.-smoothstep(.04,.82,min(line.x,line.y)))*proximity;
 }
 bool skin=style>.5&&style<2.5;
 float rough=0.;
 if(proximity>0.){
   if(cloth){
     Garment g=fabric(pattern,style);
     n=fabricNormal(n,dir,proximity*g.slope);
     base*=1.+proximity*(g.tint-1.);
     rough=g.tooth*proximity;
   }else if(skin){
     // Low-frequency colour variation is distinct from fine pores.
     float tone=texture2D(tailoring,pattern.xy*1.65).a-.5;
     float pore=texture2D(tailoring,pattern.xy*6.8).a-.5;
     base*=1.+proximity*(tone*vec3(.041,.086,.079)+pore*.083);
     rough=(pore*.35+tone*.1)*proximity;
   }
 }
 vec3 probe=(wPos*vec3(1.,1.,-1.)+vec3(128.,0.,114.))/vec3(319.2,26.,326.4);
 vec2 field=texture(dayVolume,probe).rg;
 float open=field.x;
 float up=sat(.5+.5*n.y);
 vec3 ceiling=field.y*vec3(.93,.885,.81)*(.51+.56*up);
 vec3 ambient=skyTone*mix(vec3(.62,.47,.399),vec3(1.),up)*(.43+.65*open);
 ambient+=vec3(.12,.11,.104)*(1.-open)*(.6+.8*up)+ceiling;
 vec3 light=sunTone*sunlight();
 vec3 l=sunDir,h=normalize(l+v);
 float NoV=sat(abs(dot(n,v))),NoL=dot(n,l),facing=sat(dot(n,h));
 float rim=pow(1.-NoV,3.);
 vec3 c=base*(ambient+light*max(NoL,0.));
 if(skin){
   vec3 wrap=vec3(.38,.23,.18);
   vec3 diffuse=clamp((NoL+wrap)/(1.+wrap),0.,1.);
   float gloss=style>1.5?.055:.025;
   c=base*(ambient+light*diffuse*.94+ambient*vec3(.104,.034,.018));
   c+=light*gloss*pow(facing,27.-rough*16.)+ambient*(.022*rim+.012*up*up);
 }else if(style>2.5&&style<4.5){
   c+=light*.39*pow(facing,142.)+ambient*.049*pow(up,8.);
 }else if((style>4.5&&style<5.5)||(style>11.5&&style<12.5)){
   // Two shifted highlights along the comb direction. The slightly warm
   // secondary reflection breaks up the uniform plastic shine of dark hair.
   vec3 strand=normalize(dir+.0001);
   float strandNoise=proximity*(texture2D(stitches,pattern.xy).a-.5);
   float k=dot(strand,h)+strandNoise*.12;
   float gloss=pow(sat(1.-(k+.105)*(k+.105)),32.);
   float scatter=pow(sat(1.-(k-.19)*(k-.19)),12.);
   c*=.84+.51*strandNoise;
   c+=(.085*gloss+vec3(.047,.034,.027)*scatter)*light*(.04+.96*facing*facing)*(.98+strandNoise);
   c+=ambient*(.047*rim*up+.022*up*up)*(.91+strandNoise);
 }else if(style>5.5&&style<6.5){
   c+=.19*light*pow(facing,85.)+.046*ambient*rim;
 }else if(cloth){
   float nylon=step(10.5,style);
   float smoothFabric=nylon+step(8.5,style)*(1.-step(9.5,style));
   float shine=mix(.017,.048,smoothFabric);
   c+=(light+.22*ceiling)*shine*pow(facing,15.+smoothFabric*19.-rough*18.);
   c+=ambient*(.03+.055*up)*rim*(1.+rough);
 }
 c*=brightness*brightness;
 vec3 excess=max(vec3(0.),c-.61);
 c=min(c,vec3(.61))+excess/(1.+2.37*excess);
 gl_FragColor=vec4(mix(haze.rgb,c,exp(-haze.w*haze.w*dist*dist)),1.);
 #include <colorspace_fragment>
}`

export function studentRenderer(scene,model,touch,lightField){
 const rig=crowdLighting(lightField)
 let sun,sky
 function light(){
   // Lights are added after crowd construction. Their intensities and
   // shadow projection can subsequently change with weather and travel.
   sun??=scene.children.find(o=>o.isDirectionalLight)
   sky??=scene.children.find(o=>o.isHemisphereLight)
   if(!sun||!sky)return
   rig.sunDir.value.subVectors(sun.position,sun.target.position).normalize()
   rig.sunTone.value.set(sun.color.r,sun.color.g,sun.color.b).multiplyScalar(sun.intensity*.476)
   rig.skyTone.value.set(sky.color.r,sky.color.g,sky.color.b).multiplyScalar(sky.intensity*.427)
   rig.sunDepth.value=sun.shadow.map?.texture??null
   rig.sunMatrix.value=sun.shadow.matrix
   if(rig.sunDepth.value&&sun.castShadow)rig.depthSize.value.copy(sun.shadow.mapSize)
   else rig.depthSize.value.set(0,0)
   const fog=scene.fog
   if(fog?.isFogExp2)rig.haze.value.set(fog.color.r,fog.color.g,fog.color.b,fog.density)
 }
 const day=schoolDay(), {actors,nodes}=day
 const rooms=model.children.filter(m=>m.name.startsWith('自华园 · ')&&m.name.endsWith(' · 内饰'))
 const models=Array(24)
 function geometry(i){
   if(!models[i])models[i]=studentGeometry(student(i%12,i<12))
   return models[i]
 }
 const clips=Object.fromEntries(bakeClips().map(c=>[c.act,c]))
 const pool=[],visible=[],limit=touch?106:154
 const disc=new T.PlaneGeometry(.87,.73)
 disc.rotateX(-Math.PI/2)
 const pad=new T.InstancedMesh(disc,new T.ShaderMaterial({
   transparent:true,depthWrite:false,
   vertexShader:'varying vec2 coord; void main(){coord=2.*uv-1.;gl_Position=projectionMatrix*modelViewMatrix*instanceMatrix*vec4(position,1.);}',
   fragmentShader:'varying vec2 coord; void main(){float p=max(0.,1.-dot(coord,coord));gl_FragColor=vec4(.018,.025,.037,.34*p*p);}'
 }),limit)
 pad.frustumCulled=false;pad.name='学生 · 接触阴影';pad.count=0
 scene.add(pad)
 const stamp=new T.Matrix4()
 function slot(){
   let m=new T.Mesh(geometry(12),studentMaterial(rig))
   m.frustumCulled=false;m.name='华附 · 学生';scene.add(m);pool.push(m);return m
 }
 for(const [id,a] of actors.entries()){
   a.id=id;a.clip=clips[a.act]
   a.stage=a.act==='lead'||a.act==='sing'
   a.hall=a.stage||a.act==='watch'
   a.ball=a.act==='shoot'||a.act==='pass'||a.act==='guard'
   a.rad=a.act==='shoot'?5.3:a.act==='sleep'?1.5:1.22
   a.range=a.act==='run'?95:a.to>=0?72:a.hall||a.ball?57:a.act==='sleep'?20:25
   a.speedFactor=1;a.restPhase=a.phase;a.blinkPhase=a.phase;a.near=false
   a.face=a.a;a.side=0;a.px=a.x;a.pz=a.z
 }
 const frustum=new T.Frustum(),vp=new T.Matrix4(),bound=new T.Sphere()
 const rank=(a,b)=>a.priority-b.priority
 function tick(dt,cam,night,show){
   light()
   const p=cam.position
   for(const r of rooms)r.visible=Math.abs(p.y-r.position.y-1.5)<(touch?6.4:9)&&(p.x-r.position.x)**2+(p.z-r.position.z)**2<(touch?29**2:40**2)
   cam.updateMatrixWorld()
   frustum.setFromProjectionMatrix(vp.multiplyMatrices(cam.projectionMatrix,cam.matrixWorldInverse))
   pad.count=0

   visible.length=0
   for(const a of actors){
     if(a.hidden)continue
     const dy=p.y-a.y
     if((show?a.hall||a.atShow:a.stage)||Math.abs(dy)>(a.to>=0?23:a.hall?12:a.ball?10:2.85))continue
     const d=(p.x-a.px)**2+(p.z-a.pz)**2+dy*dy
     if(d>a.range*a.range||d-dy*dy<.092&&dy>-.2&&dy<2.1)continue
     bound.center.set(a.px,a.y+(a.to>=0||a.ball||a.act==='idle'?.89:.35),a.pz);bound.radius=a.rad
     if(!frustum.intersectsSphere(bound))continue
     a.dist=d;a.priority=(a.stage||a.ball?.19:1)*d
     visible.push(a)
   }
   visible.sort(rank)
   let near=0
   const count=Math.min(visible.length,limit)
   for(let i=0;i<count;i++){
     const a=visible[i],m=pool[i]||slot(),u=m.material.uniforms
     a.near=a.dist<(a.near?49:36)&&near<(touch?7:12)
     if(a.near)near++
     m.geometry=geometry(a.look+(a.near?0:12));m.visible=true
     // Route nodes straddle the short ramps. Sample the actual foot position
     // after a pedestrian steps sideways, without changing route distances.
     const onPorch=a.to>=0&&a.y<.25&&a.pz>37&&a.pz<40.65&&Math.abs(a.px)<30
     m.position.set(a.px,onPorch?jindeHeight(a.px,a.pz):a.y,a.pz)
     m.rotation.y=a.a;m.scale.setScalar(a.scale)
     u.brightness.value=1
     const tick=a.phase*Math.PI*2,amp=a.to>=0?(a.act==='run'?.041:.024)*a.speedFactor:.004
     const mouth=a.stage||a.act==='chat' ? .0036*Math.sin(5*tick+.61*Math.sin(3*tick))**2 : 0
     u.gesture.value.set(amp*Math.sin(tick-.34),amp*.71*Math.sin(2*tick-1.1),mouth,0)
     const clip=a.clip,at=a.phase*clip.count
     const k=Math.floor(at),f=at-k,i0=k*264,i1=((k+1)%clip.count)*264
     const arr=u.bones.value,src=clip.keys
     for(let j=0;j<264;j++)arr[j]=src[i0+j]+(src[i1+j]-src[i0+j])*f
     if(a.to>=0||a.ball||a.stage||a.act==='idle'){
       stamp.makeTranslation(m.position.x+Math.cos(a.a)*arr[3],a.y+.016,m.position.z-Math.sin(a.a)*arr[3])
       pad.setMatrixAt(pad.count++,stamp)
     }
     if(a.to>=0&&a.speedFactor<.999){
       const idle=clips.idle,base=Math.floor(a.restPhase*idle.count)*264
       for(let j=0;j<264;j++)arr[j]+=(idle.keys[base+j]-arr[j])*(1-Math.sqrt(a.speedFactor))
     }
     if(a.to>=0){
       const blink=1-.96*Math.pow(Math.max(0,Math.cos(6.283185307*a.blinkPhase)),142)
       for(let row=229;row<240;row+=4)arr[row]*=blink
     }
   }
   pad.instanceMatrix.needsUpdate=true
   for(let i=count;i<pool.length;i++)pool[i].visible=false
 }
 return {actors,nodes,rooms,pool,visible,tick}
}
