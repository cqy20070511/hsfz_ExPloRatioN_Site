import * as T from 'three'
import {festivalAlumni} from './festivalAlumni.js'
import {festivalAudience} from './festivalAudience.js'

const F=12.15, cos=Math.cos(.34),sin=Math.sin(.34)
const shows=new WeakMap()
export function registerGym(w,state){
  shows.set(w.model,state)
  state.blocks=[]
  function castBlock(x,z,width,depth){
    w.hit(x,F+2.25,z,width,2.12,depth,0,false)
    const b=w.obstacles.at(-1)
    b.noVault=true
    state.blocks.push(b)
  }
  castBlock(0,-24.88,16.44,2.84)
  castBlock(0,-26.92,12.6,1.26)
  castBlock(2.65,-22.92,.62,.68)
  castBlock(3.73,-22.97,.62,.68)
  w.festivalSeat=s=>s.hall&&state.on&&state.crowd?state.crowd.occupied(...s.hall):null
}

export function setGymShow(model,on=true,player){
  const state=shows.get(model)
  if(!state)return
  state.on=on
  if(state.dimmer)state.dimmer.value=on?1:0
  state.display.map=on?state.art:state.school
  state.stage.color.set(on?'#ffffff':'#fae6c8')
  state.screen.map=on&&state.feed?state.feed.texture:state.display.map
  state.marquee.visible=on
  if(state.fx)state.fx.visible=on
  for(const b of state.blocks)b.disabled=!on
  if(on&&player&&state.blocks.some(b=>{
    const dx=player.x-b.x,dz=player.z-b.z
    return player.y<b.hi&&player.y+1.73>b.lo&&Math.abs(dx*b.c-dz*b.s)<b.w+.28&&Math.abs(dx*b.s+dz*b.c)<b.d+.28
  })){
    // Someone walking through the empty risers when the concert starts.
    player.set(-84-1.4*cos+21.78*.79*sin,13.345,-42-1.4*sin-21.78*.79*cos)
  }
}

// One close-up feed shared by the two projection screens. Only the performers,
// backdrop and apron enter this pass. Never render the hall into its own screens.
function sideScreens(state,cast,renderer){
  const target=state.feed=new T.WebGLRenderTarget(512,288,{samples:2})
  target.texture.colorSpace=T.SRGBColorSpace
  const camera=new T.PerspectiveCamera(31,16/9,.25,26)
  const scenery=new T.Group()
  const plane=new T.PlaneGeometry()
  for(const [map,y,z,w,h,tilt] of [[state.art,5.63,-28.642,16.62,8.31,0],[state.stage.map,1.198,-27.375,35.8,12.85,-Math.PI/2]]){
    const panel=new T.Mesh(plane,new T.MeshBasicMaterial({map}))
    panel.position.set(0,y,z);panel.rotation.x=tilt;panel.scale.set(w,h,1)
    scenery.add(panel)
  }
  cast.add(scenery)
  cast.updateWorldMatrix(true,true)
  camera.position.copy(cast.localToWorld(new T.Vector3(0,3.06,-6.8)))
  camera.lookAt(cast.localToWorld(new T.Vector3(0,4.85,-26)))
  state.screen.map=target.texture
  let next=-1
  return time=>{
    if(time<next)return
    next=time+.25
    const old=renderer.getRenderTarget(),shadows=renderer.shadowMap.enabled
    scenery.visible=true
    renderer.shadowMap.enabled=false
    renderer.setRenderTarget(target)
    try { renderer.render(cast,camera) }
    finally {
      renderer.setRenderTarget(old)
      renderer.shadowMap.enabled=shadows
      scenery.visible=false
    }
  }
}

// Radial lens glows and soft shafts, all in one additive batch. Edge falloff
// leaves the wings dark and doesn't obscure faces or text on the main screen.
function footlights(root){
  const pos=[],uv=[],color=[],idx=[]
  function panel(x,y,z,w,h,dx,dz,r,g,b,kind){
    const i=pos.length/3
    for(const [a,t] of [[-1,0],[1,0],[1,1],[-1,1]]){
      pos.push(x+a*w*(kind?.06+.94*t:1)+dx*t,y-h*t,z+dz*t)
      uv.push(a,t,kind)
      color.push(r,g,b)
    }
    idx.push(i,i+1,i+2,i,i+2,i+3)
  }
  for(let i=0;i<16;i++){
    const x=(i-7.5)*1.372
    if(Math.abs(x)>9.8)continue
    panel(x,10.17,-22.11,.93,1.78,0,0,.36,.5,1,0)
    if(i%2===1)panel(x,9.31,-22.4,1.61,8.14,-x*.24,-2.34,.026,.056,.134,1)
  }
  for(const s of [-1,1]){
    panel(8.43*s,9.3,-26.81,1.66,8.11,.56*s,.01,.025,.15,.26,1)
    panel(7.86*s,2.87,-27.89,1.65,2.65,0,0,.052,.24,.44,0)
  }
  const g=new T.BufferGeometry()
  for(const [name,data] of [['position',pos],['beamUV',uv],['tint',color]])g.setAttribute(name,new T.Float32BufferAttribute(data,3))
  g.setIndex(idx)
  const m=new T.ShaderMaterial({transparent:true,side:T.DoubleSide,forceSinglePass:true,depthWrite:false,blending:T.AdditiveBlending,
    vertexShader:`attribute vec3 beamUV,tint;
      varying vec3 beam,col;
      void main(){beam=beamUV;col=tint;gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}`,
    fragmentShader:`varying vec3 beam,col;
      void main(){
        float r=length(vec2(beam.x,2.*beam.y-1.));
        float glow=(exp(-r*5.2)+.75*exp(-r*21.))*(1.-smoothstep(.7,1.,r));
        float shaft=pow(max(0.,1.-beam.x*beam.x),3.)*pow(max(0.,1.-beam.y),2.);
        gl_FragColor=vec4(col,mix(glow,shaft,beam.z));
      }`
  })
  const lights=new T.Mesh(g,m)
  lights.name='剧场 · 灯桥面光'
  root.add(lights)
}

// House dimmer for this hall only. Keep the campus shader and maps, including
// the day/night cycle outside, and put the stage apron under the key lights.
function houseLights(group,state){
  const dimmer=state.dimmer={value:1}
  for(const mesh of group.children){
    const base=mesh.material
    if(!base||['舞台映像','舞台转播','艺术节会标','舞台木纹','酒红帷幕','墨绿侧幕'].includes(base.name))continue
    const mat=mesh.material=base.clone()
    mat.customProgramCacheKey=()=>base.customProgramCacheKey()+'-house'
    mat.onBeforeCompile=(shader,renderer)=>{
      base.onBeforeCompile.call(mat,shader,renderer)
      shader.uniforms.houseDim=dimmer
      shader.vertexShader='varying vec3 housePos;\n'+shader.vertexShader.replace('#include <begin_vertex>',`
        #include <begin_vertex>
        vec2 room=position.xz+vec2(84.,42.);
        housePos=vec3((dot(room,vec2(.942755,.333487))+1.4)/.79,position.y-12.15,dot(room,vec2(-.333487,.942755))/.79);
      `)
      shader.fragmentShader='uniform float houseDim; varying vec3 housePos;\n'+shader.fragmentShader.replace('#include <opaque_fragment>',`
        vec3 h=vec3(abs(housePos.x),housePos.yz);
        float apron=(1.-smoothstep(-22.,-14.,h.z))*(1.-smoothstep(8.,13.,h.x))*(1.-smoothstep(1.4,3.8,h.y));
        float high=smoothstep(1.2,6.,h.y)*(1.-smoothstep(9.6,13.,h.y));
        float wash=smoothstep(-19.,-6.,h.z)*high*(.62+.33*cos((h.z-3.12)*1.0134));
        float wall=smoothstep(15.,17.5,h.x);
        vec3 level=vec3(.092,.125,.23)+wash*vec3(.78,.51,.28)*wall;
        level+=vec3(.45,.35,.3)*high*smoothstep(21.,32.,h.z);
        level+=vec3(.19,.14,.105)*smoothstep(10.,13.,h.x)*(1.-smoothstep(-21.,-17.,h.z));
        float flood=exp(-.05*pow(abs(h.z+17.2),2.));
        level+=vec3(.18,.205,.27)*flood;
        level+=vec3(.21,.105,.14)*exp(-.34*abs(h.y-11.3))*(1.-smoothstep(-22.,-19.,h.z));
        level=mix(level,vec3(1.18,.89,.77),apron);
        level+=vec3(.055,.073,.11)*(1.-high);
        vec3 houseBase=max(outgoingLight,diffuseColor.rgb*vec3(.31,.28,.28));
        outgoingLight=mix(outgoingLight,houseBase*level,houseDim);
        #include <opaque_fragment>
      `)
    }
  }
}

export function tickGymShow(model,cam,time,renderer){
  const state=shows.get(model)
  if(!state?.on)return
  const {x,y,z}=cam.position
  const u=cos*(x+84)+sin*(z+42)+1.4,v=cos*(z+42)-sin*(x+84)
  const near=Math.abs(u)<20&&Math.abs(v)<32&&y>10.5&&y<28
  if(state.fx)state.fx.visible=near
  if(!near)return
  if(!state.fx){
    const fx=state.fx=new T.Group()
    fx.name='青春旋律艺术节'
    const group=model.getObjectByName('体育馆 · 四楼礼堂')
    houseLights(group,state)
    group.add(fx)
    fx.position.set(-84-1.4*cos,F,-42-1.4*sin)
    fx.rotation.y=-.34;fx.scale.set(.79,1,.79)
    const cast=new T.Group()
    fx.add(cast)
    state.returnees=festivalAlumni(cast)
    state.crowd=festivalAudience(fx)
    footlights(fx)
    state.project=sideScreens(state,cast,renderer)
  }
  state.crowd(time)
  state.returnees(time)
  state.project(time)
}