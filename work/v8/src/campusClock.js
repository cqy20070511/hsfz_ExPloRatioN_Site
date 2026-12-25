import {wallClocks} from './wallClocks.js'
import * as T from 'three'
import {secondsPerMinute,stamp,wrap,day,describe} from './campusTime.js'
const mix=(a,b,f)=>a+(b-a)*f
const smooth=(a,b,m)=>T.MathUtils.smoothstep(m,a,b)
const symbols=[
 '<circle cx="12" cy="12" r="4"/><path d="M12 2v2m0 16v2M2 12h2m16 0h2M5 5l1.5 1.5m11 11L19 19M5 19l1.5-1.5m11-11L19 5"/>',
 '<path d="M2 18h20M5 21h14M6 15a6 6 0 0112 0M12 3v4M3 8l2 2m16-2l-2 2"/>',
 '<path d="M20 15A9 9 0 019 3a9.2 9.2 0 1011 12Z"/>',
 '<path d="M4 14a4 4 0 010-8A6 6 0 0116 6a4 4 0 010 8H4Zm2 3-1 3m6-3-1 3m6-3-1 3"/>'
]
function streetLights(scene,w){
  const tex=document.createElement('canvas');tex.width=tex.height=96
  const c=tex.getContext('2d'),g=c.createRadialGradient(48,48,0,48,48,48)
  for(const [p,alpha] of [[0,1],[.18,.64],[.52,.21],[1,0]])g.addColorStop(p,'rgba(255,222,146,'+alpha+')')
  c.fillStyle=g;c.fillRect(0,0,96,96)
  const map=new T.CanvasTexture(tex);map.colorSpace=T.SRGBColorSpace
  const props={map,transparent:true,depthWrite:false,blending:T.AdditiveBlending}
  const glow=new T.SpriteMaterial(props),floor=new T.MeshBasicMaterial(props)
  const group=new T.Group(),plane=new T.PlaneGeometry(11,11).rotateX(-Math.PI/2)
  group.name='校园路灯 · 夜间照明'
  for(const [x,z,h=5.56] of w.lamps||[]){
    const orb=new T.Sprite(glow);orb.position.set(x,h,z);orb.scale.setScalar(h*.536)
    const spot=new T.Mesh(plane,floor);spot.position.set(x,.085,z)
    group.add(orb,spot)
  }
  scene.add(group)
  // Keep the ground-floor passage lights on after the teaching floors close.
  const dim={value:0},sleep={value:0},pitchLights={value:0}
  w.materials.light.onBeforeCompile=s=>{
    s.uniforms.pitchLights=pitchLights;s.uniforms.closed=dim;s.uniforms.sleep=sleep
    s.vertexShader='varying vec3 lampPos;\n'+s.vertexShader.replace('#include <project_vertex>',
      '#include <project_vertex>\nlampPos=(modelMatrix * vec4(transformed,1.)).xyz;')
    s.fragmentShader='varying vec3 lampPos; uniform float closed,sleep,pitchLights;\n'+s.fragmentShader.replace('#include <opaque_fragment>',`
      if(lampPos.y>17. && lampPos.y<21. && lampPos.z< -67.){
        vec2 field=mat2(.771246,-.636537,.636537,.771246)*(lampPos.xz-vec2(4.,-140.));
        if(abs(abs(field.y)-40.)<4. && (abs(field.x+47.)<2. || abs(field.x-55.)<2.))outgoingLight*=pitchLights;
      }
      if(abs(lampPos.x)<49. && lampPos.z> -33. && lampPos.z<48. && lampPos.y>5.8)outgoingLight*=1.-.94*closed;
      if(lampPos.x>98. && lampPos.x<183. && (abs(lampPos.z+33.)<4.6 || abs(lampPos.z+2.)<4.6))outgoingLight*=1.-.94*sleep;
      #include <opaque_fragment>`)
  }
  return (n,m)=>{
    const ceiling=w.materials['花叶吊顶']
    if(ceiling)ceiling.emissiveIntensity=n*2.1
    group.visible=n>.01;glow.opacity=.51*n;floor.opacity=.36*n
    pitchLights.value=m>=1320||m<390?.048:.65+.91*n
    dim.value=(m>=1320||m<390)?1:m>=790&&m<850?.57:0
    sleep.value=(m>=1350||m<390||m>=790&&m<850)?1:0
  }
}
export function campusClock({scene,w,sun,sky,ambient,localLight,renderer,button,air,onSeek}){
  let minute=420,mode=0,last=null,dirty=true,night=0,dusk=0,rain=0,skyStep=-1,hud=''
  const hands=wallClocks(scene,w),street=streetLights(scene,w),temp=new T.Color(),dir=new T.Vector3()
  // Generate a stable forecast for this campus day. Scrubbing over the same
  // minute never rolls the weather again. Regenerate after midnight.
  function forecast(){
    const out=[]
    for(let i=0;i<5;i++)if(i===2||Math.random()<.47){
      const start=40+i*275+Math.random()*162
      out.push([start,start+28+Math.random()*59])
    }
    return out
  }
  let showers=forecast()
  function rainAt(m,override=mode){
    if(override)return override===2?1:0
    for(const [start,end] of showers)if(m>start&&m<end)return smooth(start,start+6,m)*(1-smooth(end-8,end,m))
    return 0
  }
  function paint(force){
    const m=minute,step=Math.floor(m*4)
    hands(m)
    if(!dirty&&!force&&step===skyStep)return
    rain=rainAt(m)
    w.gardenDisplay?.(Math.floor(m))
    night=1-smooth(323,395,m)*(1-smooth(1089,1166,m))
    const noon=smooth(375,504,m)*(1-smooth(979,1102,m))
    dusk=(1-noon)*(1-night)
    const u=sky.material.uniforms,theta=(m-372)/730*Math.PI
    dir.set(Math.cos(theta),Math.max(.044,Math.sin(theta))+.41*night,.14+.239*noon).normalize()
    u.light.value.copy(dir);u.day.value=noon;u.rain.value=rain;u.night.value=night
    localLight.intensity=1.28+night*1.82
    sun.color.set(0xffb374).lerp(temp.set(0xfff2df),noon).lerp(temp.set(0xd5eaff),rain).lerp(temp.set(0xc8d9ff),night)
    sun.intensity=mix((1.69+.58*noon)*(1-.74*rain),.188-.11*rain,night)
    ambient.color.set(0xffe2d6).lerp(temp.set(0xe2f1ff),noon).lerp(temp.set(0xd9e4eb),rain).lerp(temp.set(0x98baf3),night)
    ambient.intensity=mix(1.46+.31*noon+.15*rain,.46-.079*rain,night)
    scene.fog.color.set(0xf9bd9b).lerp(temp.set(0xcce7f6),noon).lerp(temp.set(0xacbdcc),rain).lerp(temp.set(0x1c2b45),night)
    scene.fog.density=air()?.00235:.00465+rain*.0046
    street(night,m)
    if(dirty||force||Math.floor(skyStep/8)!==Math.floor(step/8)){
      sun.position.copy(sun.target.position).addScaledVector(dir,233)
      renderer.shadowMap.needsUpdate=true
    }
    const overcast=rain>.2
    const label=overcast?(night>.68?'雨夜':'阵雨'):night>.68?'晴夜':'晴朗'
    const next=label+stamp(m)
    if(hud!==next){
      const symbol=overcast?3:night>.68?2:noon<.59?1:0
      button.innerHTML='<svg viewBox="0 0 24 24">'+symbols[symbol]+'</svg><span>'+label+'</span><b>'+stamp(m)+'</b><small>'+describe(m)+'</small>'
      button.setAttribute('aria-label',stamp(m)+' '+describe(m)+' '+label+'，调整校园时间')
      hud=next
    }
    dirty=false;skyStep=step
  }
  function seek(m,weather=mode){
    if(!Number.isFinite(m))return
    minute=wrap(m);mode=weather;last=performance.now();paint(true);onSeek(minute)
  }
  function tick(now,paused){
    const elapsed=last==null||paused?0:Math.max(0,now-last)
    last=now
    minute+=elapsed/(secondsPerMinute*1000)
    if(minute>=day){minute=wrap(minute);showers=forecast();dirty=true}
    paint(false)
  }
  paint(true)
  return {tick,seek,rainAt,get minute(){return minute},get mode(){return mode},get night(){return night},
    get dusk(){return dusk},get rain(){return rain}}
}