// Cells use octahedral directions plus a 3% guard band for rough surfaces.
// At most two taps, even where the outdoor corridor connects several buildings.
export const reflectCampus=`
uniform sampler2D campusProbes;
uniform float reflectionGain;
vec3 correctedRay(vec3 d, vec3 o, vec3 size){
 vec3 h=clamp(o,-size+.03,size-.03);
 vec3 t=(size-sign(d)*h)/max(abs(d),vec3(.001));
 return h+d*min(min(t.x,t.z),t.y);
}
vec3 localSample(float id,vec2 q,float mip){
 vec2 cell=vec2(mod(id,6.),floor(id/6.));
 return textureLod(campusProbes,(cell+.5+q*.47)/vec2(6.,4.),mip).rgb;
}
vec3 campusReflection(vec3 pos,vec3 r,float rough,float open){
 float x=pos.x,z=pos.z,y=pos.y,a=abs(x);
 vec3 D=r;
 // Regional pairs are ordered along the walking direction. Closed rooms
 // use a box projection with a floor-local eye height and no outdoor blend.
 vec3 pair=vec3(0.);
 if(a>26.1&&a<30.51&&abs(z-32.8)<2.16){
   pair.x=3.;D.x*=sign(x);
   D=correctedRay(D,vec3(a-28.35,mod(y+.007,4.05)-1.65,z-32.8),vec3(2.07,1.63,2.06));
 }else if(a>32.48&&a<48.6&&z> -22.2&&z<32.2&&y>3.82&&y<24.4){
   D.x*=sign(x);
   if(a<35.85){
     pair.x=1.;
     D=correctedRay(D,vec3(a-34.13,mod(y-.05,4.05)-1.68,0.),vec3(1.62,1.85,8.5));
   }else{
     pair.x=2.;
     D=correctedRay(D,vec3(a-39.37,mod(y-.05,4.05)-1.71,mod(z+17.24,11.57)-5.79),vec3(4.76,1.86,5.75));
   }
 }else if(x>78.&&z< -43.){
   pair=vec3(10.,15.,smoothstep(-67.,-43.,z));
 }else if(z< -66.){
   float stand=dot(pos.xz-vec2(4.,-140.),vec2(.771246,.636537));
   pair=vec3(5.,20.,smoothstep(17.,48.,stand));
 }else if(x< -49.){
   if(z< -9.)pair=vec3(11.,12.,smoothstep(-28.,-9.,z));
   else if(x< -66.)pair=vec3(13.,9.,smoothstep(32.,49.,z));
   else if(z<34.65)pair=vec3(12.,21.,smoothstep(9.,34.,z));
   else pair=vec3(21.,9.,smoothstep(34.65,45.,z));
 }else if(x>49.){
   if(x>96.&&z<4.)pair=vec3(15.,14.,smoothstep(96.,101.,x));
   else if(z> -8.)pair=vec3(x>76.?15.:4.,16.,smoothstep(-8.,27.,z)*smoothstep(56.,83.,x));
   else pair=vec3(22.,15.,smoothstep(59.,87.,x));
 }else if(z< -41.){
   pair=vec3(y>3.98?6.:7.,18.,smoothstep(16.,34.,a));
   if(x<0.)D.x*=-1.;
 }else if(z< -22.){
   pair=vec3(23.,18.,smoothstep(12.,31.,a));
   if(x<0.)D.x*=-1.;
 }else if(z>35.){
   pair=vec3(17.,8.,smoothstep(42.,57.,z));
 }else if(a>25.&&y<4.){
   pair=vec3(0.,19.,smoothstep(25.,32.,a));
   if(x<0.)D.x*=-1.;
 }else if(z>16.)pair=vec3(0.,17.,smoothstep(16.,35.,z));
 else if(z< -14.)pair=vec3(0.,23.,smoothstep(14.,22.,-z));
 D/=max(.00001,dot(abs(D),vec3(1.)));
 vec2 q=D.xz;
 if(D.y<0.)q=(1.-abs(q.yx))*sign(q.xy);
 float mip=clamp(.58+8.1*rough,0.,4.);
 vec3 radiance=localSample(pair.z>=1.?pair.y:pair.x,q,mip);
 if(pair.z>0.&&pair.z<1.)radiance=mix(radiance,localSample(pair.y,q,mip),pair.z);
 float sunlit=smoothstep(.51,1.,radiance.b);
 // Eliminate oversaturated scan reflections in brushed metals.
 radiance=mix(radiance,vec3(dot(radiance,vec3(.25,.65,.1))),.44*smoothstep(.1,.45,rough));
 radiance*=1.06+sunlit*1.21;
 vec3 indoor=vec3(.56,.52,.45);
 vec3 env=mix(vec3(.13,.15,.16),vec3(.58,.84,1.1),smoothstep(-.1,.65,r.y));
 radiance=mix(mix(indoor,env,open)*.71,radiance,reflectionGain);
 radiance*=mix(vec3(1.),vec3(.69,.78,.87),uRain);
 radiance*=mix(vec3(1.),vec3(1.45,.73,.54),uDusk);
 radiance*=mix(vec3(1.),mix(vec3(.45,.40,.37),vec3(.06,.095,.18),open),vNight);
 return radiance;
}
`
