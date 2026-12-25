import * as T from 'three'
import {campusRoofs} from './weather.js'
import {sheet} from './surfaceLibrary.js'
import {captures} from './probeSites.js'
import {reflectCampus} from './reflections.js'

// bakeWebLight.py stores visibility, lamp bounce and bent-sky X/Z in RGBA.
function lightGrid(){
 const grid=(bytes,x,y,z)=>{
   const t=new T.Data3DTexture(bytes,x,y,z)
   t.format=T.RGBAFormat;t.minFilter=t.magFilter=T.LinearFilter;t.needsUpdate=true
   return t
 }
 const volume={value:grid(new Uint8Array([195,14,128,128]),1,1,1)}
 const blob='__LIGHT_VOLUME_DATA__'
 if(blob.length>100&&window.DecompressionStream){
   const raw=atob(blob),bytes=new Uint8Array(raw.length)
   for(let i=0;i<bytes.length;i++)bytes[i]=raw.charCodeAt(i)
   const decoded=new Blob([bytes]).stream().pipeThrough(new DecompressionStream('gzip'))
   new Response(decoded).arrayBuffer().then(data=>{
     if(data.byteLength!==456*52*408*4)throw Error('Wrong campus lighting grid size')
     const old=volume.value
     volume.value=grid(new Uint8Array(data),456,52,408);old.dispose()
   }).catch(error=>console.warn('Using diffuse fallback',error))
 }
 return volume
}

const uniforms=`
 uniform highp sampler3D dayVolume;
 uniform sampler2D erosion;
 uniform sampler2D microNormals;
 uniform float vNight,uRain,uDusk,uTime,uClosed,uSleep;
 uniform vec4 finishParams;
 #if defined(CAMPUS_WATER) || defined(WASH_MIRROR)
   uniform sampler2D uPlanarMap;
   uniform mat4 uProjection;
   uniform float uPlane;
   vec3 planarColor(vec3 pos,vec2 ripple,vec3 fallback){
     vec4 p=uProjection*vec4(pos,1.);
     vec2 uv=.5+.5*p.xy/max(p.w,.0001)+ripple;
     vec2 safe=min(uv,1.-uv);
     return mix(fallback,texture2D(uPlanarMap,uv).rgb,smoothstep(.0,.018,min(safe.x,safe.y)));
   }
 #endif
 varying vec3 fieldPos;
`

// Use the geometric normal to sample the light volume. Bumps move a specular
// highlight but shouldn't move the light probes or the shelter boundary.
const surfaceField=`
 vec3 nFace=inverseTransformDirection(normalize(vNormal),viewMatrix);
 vec3 probePos=((fieldPos+nFace*.34)*vec3(1.,1.,-1.)+vec3(128.,0.,114.))/vec3(319.2,26.,326.4);
 vec4 baked=texture(dayVolume,probePos);
 vec2 sampleField=baked.rg;
 float surround=min(probePos.x,min(1.-probePos.x,min(probePos.z,1.-probePos.z)));
 sampleField=mix(vec2(.96,0.),sampleField,smoothstep(0.,.026,surround));
 float openness=sampleField.r;
 vec3 V=normalize(cameraPosition-fieldPos);
 float nearDetail=1.-smoothstep(7.,29.,length(cameraPosition-fieldPos));
 vec3 shape=abs(nFace);
 vec2 planeUV=shape.y>.67?fieldPos.xz:vec2(shape.x>.67?fieldPos.z:fieldPos.x,fieldPos.y);
 float wet=0.,stain=0.,waterFilm=0.;
 float gloss=finishParams.x;
`
// Shift the sampled patch, not the UV derivatives. Staggered road joints
// remain aligned because alternate offsets cover whole bricks and paired rows.
const breakup=`
 #include <map_fragment>
 #ifdef USE_MAP
   vec2 macroUv=fieldPos.xz*.071+fieldPos.yy*vec2(.091,.032);
   float tileMix=smoothstep(.28,.72,texture2D(erosion,macroUv).g)*.84;
   vec2 shift=vec2(.373,.582);
   #ifdef WEST_PAVERS
     shift=vec2(.5,.375);
   #endif
   vec3 colB=texture2D(map,vMapUv+shift).rgb;
   diffuseColor.rgb=mix(diffuseColor.rgb,diffuse*colB,tileMix);
 #endif
`
const weathering=`
 // Two independent scales and orientation anchor weathering in the world.
 // Only upward exposed surfaces accumulate water. Vertical surfaces have
 // softer streaks and a slightly discoloured, splash-worn foot.
 vec3 aging=texture2D(erosion,planeUV*vec2(.159,.119)+.02).rgb;
 vec3 speck=texture2D(microNormals,planeUV*.74).rgb;
 float mask=aging.g-.465;
 float up=smoothstep(.56,.96,nFace.y);
 float splash=(1.-smoothstep(.05,.52,mod(fieldPos.y+.035,4.05)))*(1.-abs(nFace.y));
 float outside=smoothstep(.47,.8,openness);
 wet=uRain*outside*finishParams.z*up*clamp(.75-.94*mask,.24,1.);
 #ifdef PAVED
   if(uRain>.001 && up>.05 && fieldPos.y<1.52){
     // Exactly the same outlines clip raindrops and stop wetting below the eaves.
     if(roof(fieldPos.xz)>fieldPos.y+.08)wet=0.;
     float basin=texture2D(erosion,planeUV*vec2(.097,.158)).r;
     float contour=basin*.61+aging.g*.32+speck.g*.07;
     waterFilm=smoothstep(.478,.61,contour)*smoothstep(.04,.56,wet);
     gloss=mix(gloss,.061,waterFilm);
     wet=max(wet,.94*waterFilm);
   }
 #endif
 stain=finishParams.y*(mask*.48-.18*splash*(1.-mask));
 diffuseColor.rgb*=max(.43,1.+stain)*mix(1.,.57,wet);
 diffuseColor.rgb*=mix(vec3(1.),vec3(.99,.961,.91),max(0.,-stain));
 #ifdef STANDARD
   #ifdef USE_NORMALMAP
     vec3 packedSurface=texture2D(normalMap,vNormalMapUv).rgb;
     #ifdef BREAKUP
       packedSurface=mix(packedSurface,texture2D(normalMap,vNormalMapUv+shift).rgb,tileMix);
     #endif
     roughnessFactor*=packedSurface.b;
   #endif
   roughnessFactor+=.125*mask+.08*(speck.b-.78);
   roughnessFactor=mix(roughnessFactor,.112,wet)*(1.-.43*waterFilm);
   gloss=roughnessFactor=clamp(roughnessFactor,.086,.98);
 #endif
`
// Screen derivatives in the shader use the exact tangent frame of the merged
// surface, so mirrored rooms and rounded ceramic pillars share the same maps.
const detail=`
 #if defined(USE_NORMALMAP) && defined(STANDARD)
   vec2 slopes=(packedSurface.rg*2.-1.)*normalScale;
   float nz=sqrt(max(.08,1.-dot(slopes,slopes)));
   normal=normalize(tbn*vec3(slopes,nz));
 #else
   #include <normal_fragment_maps>
 #endif
 vec2 micro=(speck.rg-.5)*nearDetail*finishParams.w;
 vec3 crossGrain=vec3(micro.x,micro.y,-micro.x);
 if(shape.y>.67)crossGrain=vec3(micro.x,0.,micro.y);
 normal=normalize(normal+mat3(viewMatrix)*crossGrain);
 #ifdef CAMPUS_BRUSH
   // Hairline abrasion is strongest across the direction of brushing.
   float line=texture2D(erosion,planeUV*vec2(2.36,.047)).r-.5;
   normal=normalize(normal+mat3(viewMatrix)*vec3(line*.055,line*.007,.052*line));
 #endif
 #ifdef CAMPUS_TRACK
   // Orient the fine ribbing to the straights and carry it around each bend.
   vec2 trackXZ=mat2(.771246,-.636537,.636537,.771246)*(fieldPos.xz-vec2(4.,-140.));
   float along=trackXZ.x;
   if(abs(trackXZ.y)>42. && abs(trackXZ.x)<43.95)
     along=length(vec2(trackXZ.x,abs(trackXZ.y)-42.));
   float grooves=along*62.;
   float rib=sin(6.283185*grooves)*(1.-smoothstep(.13,.49,fwidth(grooves)));
   float grit=texture2D(microNormals,planeUV*3.83).x-.5;
   diffuseColor.rgb*=1.+.078*rib+.23*nearDetail*grit;
   if(trackXZ.x>51.69 && abs(trackXZ.y)<40.){
     diffuseColor.rgb*=mix(1.,.54,smoothstep(51.6,55.,trackXZ.x));
     roughnessFactor=.79;
   }
 #endif
 #ifdef CAMPUS_WATER
   vec2 r1=texture2D(erosion,fieldPos.xz*vec2(.33,1.1)+uTime*vec2(.018,.039)).rg;
   vec2 r2=texture2D(microNormals,fieldPos.zx*vec2(.16,.32)+uTime*vec2(-.032,.014)).rg;
   vec2 ripple=(r1-.5)*.085+(r2-.5)*.32;
   normal=normalize(normal+mat3(viewMatrix)*vec3(ripple.x,0.,ripple.y));
   diffuseColor.rgb*=vec3(.35,.61,.59);
 #endif
 normal=normalize(mix(normal,normalize(vNormal),waterFilm*.89));
 #ifdef STANDARD
   // Widen the specular lobe where micro-normals vary inside one pixel.
   vec3 du=dFdx(normal),dv=dFdy(normal);
   float scatter=min(.15,.22*(dot(du,du)+dot(dv,dv)));
   roughnessFactor=clamp(sqrt(roughnessFactor*roughnessFactor+scatter),.061,.995);
   gloss=roughnessFactor;
 #endif
`

const radiance=`
 vec3 nWorld=inverseTransformDirection(normal,viewMatrix);
 float facing=clamp(abs(dot(nWorld,V)),0.,1.);
 vec3 R=reflect(-V,nWorld);
 float edge=pow(1.-facing,5.);
 float metalWeight=0.;
 #ifdef STANDARD
   metalWeight=metalnessFactor;
 #endif
 float skyAccess=smoothstep(.04,.96,openness);
 float skyMix=.234+.79*skyAccess;
 vec2 bentSky=(baked.ba-vec2(128./255.))*1.82;
 vec3 indirect=reflectedLight.indirectDiffuse*skyMix*clamp(1.+dot(nFace.xz,bentSky)*.39,.75,1.25);
 float power=1.;
 if(abs(fieldPos.x)<49. && fieldPos.z> -33. && fieldPos.z<48. && fieldPos.y>4.)power-=uClosed*.83;
 if(fieldPos.x>98. && fieldPos.x<183. && (abs(fieldPos.z+33.)<4.6 || abs(fieldPos.z+2.)<4.6))power-=uSleep*.83;
 vec3 bounce=vec3(.97,.895,.775)*sampleField.g*power;
 // Preserve the warm strip inside the study, with a separate curfew.
 if(abs(fieldPos.x-179.72)<1.49 && abs(fieldPos.z+33.51)<5.12 && fieldPos.y<3.1){
   float inset=abs(fieldPos.x-179.72);
   float strip=.52+.15*cos((fieldPos.z+33.57)*1.94);
   bounce+=vec3(.95,.819,.652)*(1.-uSleep)*strip*(1.-.22*inset)*(.12+.36*vNight);
 }
 // A249/A260: warm light is concentrated inside the open teaching bays.
 // Fall off before the outer parapet and restore the dark gallery at curfew.
 if(abs(fieldPos.x)<49. && fieldPos.z> -32. && fieldPos.z<37. && fieldPos.y<24.35){
   float strip=smoothstep(29.8,35.8,abs(fieldPos.x));
   float level=floor(fieldPos.y/4.05);
   float row=fract((fieldPos.z+17.24)/11.57);
   float bay=smoothstep(.0,.12,min(row,1.-row));
   float strength=level<1.?1.12:(1.-uClosed)*(.54+.35*bay+.12*cos(level*4.2));
   bounce+=vec3(.45,.321,.145)*strip*strength*(1.-openness)*smoothstep(.03,.81,vNight+.35*uDusk);
 }
 bounce+=vec3(.089,.088,.084)*(1.-openness)*(.83+.43*nWorld.y)*(1.-.65*vNight);
 vec3 allLight=reflectedLight.directDiffuse*1.56+indirect+totalEmissiveRadiance;
 allLight+=diffuseColor.rgb*bounce*(1.-metalWeight);
 allLight+=reflectedLight.directSpecular+reflectedLight.indirectSpecular;
 #ifdef CAMPUS_LEAF
   float backlight=0.;
   #if NUM_DIR_LIGHTS > 0
     backlight=pow(max(0.,dot(normalize(-vViewPosition),directionalLights[0].direction)),2.);
   #endif
   allLight+=diffuseColor.rgb*(.115+vec3(.55,.54,.19)*backlight*openness)*(1.-.8*vNight);
 #else
   vec3 image=gloss>.74?vec3(.21,.23,.26)*skyMix*(1.-.82*vNight):campusReflection(fieldPos,R,gloss,openness);
   vec3 baseF=mix(vec3(.039),diffuseColor.rgb,metalWeight);
   vec3 fresnel=baseF+(max(vec3(1.-gloss),baseF)-baseF)*edge;
   float response=1.-gloss*.9;
   vec3 specEnv=image*fresnel*response;
   #ifdef CAMPUS_CLOTH
     vec2 weave=planeUV*vec2(410.,335.);
     float clarity=1.-smoothstep(.24,.62,max(fwidth(weave.x),fwidth(weave.y)));
     allLight*=1.+clarity*.069*cos(weave.x*6.28)*sin(weave.y*6.28);
     allLight+=.091*diffuseColor.rgb*edge;
   #endif
   #ifdef CAMPUS_GLASS
     // Low opacity windows retain visibility through the cabin and classrooms.
     float glassReflect=.27+.67*edge;
     allLight=allLight*.53+image*glassReflect;
     if(opacity<.99){
       diffuseColor.a=min(.76,opacity+.36*edge);
       allLight+=image*.55;
     }
   #else
     allLight+=specEnv*(1.04+.61*wet);
       allLight=mix(allLight,image*vec3(.78,.83,.87),waterFilm*(.12+.44*edge));
     #ifdef CAMPUS_BRUSH
       allLight+=.105*diffuseColor.rgb*(1.-.77*vNight);
     #endif
   #endif
   #ifdef WASH_MIRROR
     if(uPlane==2. && nWorld.z<-.9){
       allLight=planarColor(fieldPos,vec2(0.),image)*vec3(.94,.976,.958);
     }
   #endif
   #ifdef CAMPUS_WATER
     float rim=smoothstep(12.,14.52,length(fieldPos.xz));
     allLight=mix(allLight*.37,image*vec3(.48,.65,.59),.175+.43*edge);
     allLight*=1.-.32*rim;
     if(length(fieldPos.xz)<14.6)allLight=allLight*vec3(.82,.71,.36)+vec3(.025,.018,.004)*(1.-.86*vNight);
     allLight*=.72+.28*smoothstep(1.81,2.4,abs(fieldPos.x));
     // Intersect the reflected water ray with the six wet granite spheres.
     // Ripples perturb R, so the reflections follow the camera and weather.
     float gardenR=length(fieldPos.xz);
     if(uPlane==1. && gardenR<14.56 && nWorld.y>.7){
       vec3 reflected=planarColor(fieldPos,.034*nWorld.xz,image);
       allLight=mix(allLight,reflected*vec3(.71,.86,.79),.43+.46*edge);
     }else if(gardenR<14.56 && fieldPos.z<0. && R.y>0.){
       for(int k=3;k<=8;k++){
         float theta=(float(k)+.5)*.523598776;
         vec3 delta=vec3(13.29*sin(theta),.934,13.29*cos(theta))-fieldPos;
         float t=dot(R,delta);
         float miss=dot(delta,delta)-t*t;
         if(t>0. && miss<.71){
           vec3 face=normalize(R*(t-sqrt(max(.0,.7056-miss)))-delta);
           float f=.56+.32*dot(face,normalize(vec3(.35,.86,.2)));
           allLight=mix(allLight,vec3(.058,.051,.032)*f*(1.-.88*vNight),.77*(1.-smoothstep(.53,.71,miss)));
         }
       }
     }
     if(abs(fieldPos.z)<2. && gardenR>14.4 && gardenR<32.){
       float stream=sin(gardenR*17.-uTime*2.6+5.*sin(fieldPos.z*9.));
       allLight=allLight*1.65+vec3(.016,.049,.044)*(.86+.18*stream)*(1.-.85*vNight);
     }

   #endif
 #endif
 // A soft shoulder keeps cream porcelain below clipping in the midday sun.
 vec3 excess=max(vec3(0.),allLight-.55);
 outgoingLight=min(vec3(.55),allLight)+excess/(1.+2.19*excess);
 #include <opaque_fragment>
`
export function daylight(model){
 const volume=lightGrid(),night={value:0},rain={value:0},dusk={value:0},time={value:0},reflection={value:1}
 const common={uClosed:{value:0},uSleep:{value:0},dayVolume:volume,vNight:night,uRain:rain,uDusk:dusk,uTime:time,
   erosion:{value:sheet('patina')},microNormals:{value:sheet('plasterNR')},
   campusProbes:{value:sheet('places')},reflectionGain:reflection}
 const planar={uPlanarMap:{value:null},uProjection:{value:new T.Matrix4()},uPlane:{value:0}}
 const materials=new Set()
 model.traverse(o=>{if(o.isMesh&&(o.material.isMeshStandardMaterial||o.material.isMeshPhongMaterial||o.material.isMeshLambertMaterial))materials.add(o.material)})
 for(const m of materials){
   const n=m.name
   const leaf=/^(hedge|canopy|leaf|bark|turf)$/.test(n),glass=/[gG]lass|glazing|玻璃|透明篮板/.test(n)
   const masonry=/stone|plaster|tiles|reeds|mosaic|ceramic|granite|sanded|terrazz|grass|地砖|麻|jindeStone|track/.test(n)
   const metal=/metal|brushed|steel|镀金|保温台/.test(n)
   const exposure=/stone|granite|track|tiles|terrazz|floor|grass|runner|plaster|reeds|ceramic/.test(n)
   const fineStone=/granite|sanded|runner|track|terrazzo|stone|灰麻/.test(n)
   const params=new T.Vector4(glass?.116:metal?.27:masonry?.47:/木纹|地胶/.test(n)?.32:.81,
     leaf?0:n==='grass'?1.18:n==='stone'?.77:masonry?.54:n==='plain'?.23:.12,
     exposure?1:0,glass?.013:metal?.091:masonry?.21:n==='fabric'?.54:.112)
   const paved=/^(granite-west|stone|granite|track|runner|terrazzo)$/.test(n)
   const anti=!!m.map&&/^(stone|grass|granite-west|track|plaster)$/.test(n)
   const flora=n==='canopy'||n==='leaf'||n==='turf'
   const flags=(paved?'#define PAVED\n':'')+(anti?'#define BREAKUP\n':'')+(n==='granite-west'?'#define WEST_PAVERS\n':'')+(leaf?'#define CAMPUS_LEAF\n':'')+(glass?'#define CAMPUS_GLASS\n':'')+
    (/fabric|床单|silk/.test(n)?'#define CAMPUS_CLOTH\n':'')+(n==='brushed'?'#define CAMPUS_BRUSH\n':'')+(n==='track'?'#define CAMPUS_TRACK\n':'')+(n==='water'?'#define CAMPUS_WATER\n':n==='washMirror'?'#define WASH_MIRROR\n':'')
   // Compose with existing shader hooks (notably the garden pennants).
   const prev=m.onBeforeCompile,oldKey=m.customProgramCacheKey()
   m.onBeforeCompile=function(program,renderer){
     prev.call(this,program,renderer)
     Object.assign(program.uniforms,common,{finishParams:{value:params}})
     if(n==='water'||n==='washMirror')Object.assign(program.uniforms,planar)
     if (fineStone)program.uniforms.microNormals={value:sheet('patinaNR')}
     const sway=flora?(n==='turf'?`
       float anchor=clamp(position.y*9.6,0.,1.);
       float range=1.-smoothstep(23.,34.,distance(cameraPosition,fieldPos));
       transformed.y*=range;
       transformed.x+=range*anchor*anchor*(.012+.027*gust);
       transformed.z+=range*anchor*anchor*.022*gust;
     `:`
       float freeLeaf=smoothstep(.28,5.8,fieldPos.y);
       transformed.x+=gust*freeLeaf*.064;
       transformed.z+=cos(phase*1.28)*freeLeaf*.034;
       transformed.y+=gust*freeLeaf*.018;
     `):''
     program.vertexShader=(flora?'uniform float uTime,uRain;\n':'')+'varying vec3 fieldPos;\n'+program.vertexShader.replace('#include <project_vertex>',`
       vec4 rootPos=vec4(transformed,1.);
       #ifdef USE_INSTANCING
         rootPos=instanceMatrix*rootPos;
       #endif
       fieldPos=(modelMatrix*rootPos).xyz;
       ${flora?`
         float phase=dot(fieldPos.xz,vec2(.73,.54))+uTime*1.64;
         float gust=(.69*sin(phase)+.31*cos(phase*2.53+fieldPos.y))*(1.+.68*uRain);
         ${sway}
       `:''}
       #include <project_vertex>
     `)
     program.fragmentShader=flags+uniforms+(leaf?'':reflectCampus)+(paved?campusRoofs:'')+program.fragmentShader
       .replace('#include <map_fragment>',anti?breakup:'#include <map_fragment>')
       .replace('#include <normal_fragment_begin>',surfaceField+(leaf?'':weathering)+'\n#include <normal_fragment_begin>')
       .replace('#include <normal_fragment_maps>',leaf?'#include <normal_fragment_maps>':detail)
       .replace('#include <opaque_fragment>',radiance)
   }
   m.customProgramCacheKey=()=>'shipai-surface-4/'+(n==='turf'?2:flora?1:0)+'/'+flags+'/'+oldKey
 }
 const update=(v,r,d,t,m=720)=>{
   night.value=+v;rain.value=+r;dusk.value=+d;time.value=t
   common.uClosed.value=m>=1320||m<390?1:m>=790&&m<850?.56:0
   common.uSleep.value=m>=1350||m<390||m>=790&&m<850?1:0
 }
 return Object.assign(update,{volume,reflection,planar,captures})
}