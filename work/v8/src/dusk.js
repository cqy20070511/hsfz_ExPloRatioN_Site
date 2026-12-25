// The gradient and cloud colours below are specified in display space. The
// optional AO pass expects linear RGB, while direct rendering targets sRGB.
export const duskSky = `
  varying vec3 v;
  uniform float day, rain, night;
  uniform vec3 light;

  float hash(vec2 p){return fract(sin(dot(mod(p,300.),vec2(12.476,34.18)))*43758.54);}
  float noise(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.),f.x),f.y);}

  // Four lattice values per operation. The high cloud layer is swept along
  // the north-south axis, with perspective compression near the horizon.
  float mist(vec2 p){
    vec2 i=floor(p), u=fract(p);
    vec4 x=fract((i.x+vec4(0.,1.,0.,1.))*.1031);
    vec4 y=fract((i.y+vec4(0.,0.,1.,1.))*.0973);
    vec4 d=x*(y+33.33)+y*(x+19.19);
    vec4 c=fract((x+d)*(y+d));
    u=u*u*(3.-2.*u);
    vec2 t=mix(c.xz,c.yw,u.x);
    return mix(t.x,t.y,u.y);
  }

  vec3 evening(vec3 n, vec3 sun){
    float h=max(0.,n.y), d=length(n-sun);
    float west=max(0.,dot(n.xz,normalize(sun.xz)));
    float glow=exp(-3.8*d);
    vec3 horizon=mix(vec3(.97,.65,.67),vec3(1.,.851,.591),west*west);
    vec3 pink=mix(vec3(.86,.568,.718),vec3(1.,.707,.632),west);
    vec3 sky=mix(horizon,pink,smoothstep(.00,.265,h));
    sky=mix(sky,vec3(.509,.455,.711),smoothstep(.16,.62,h));
    sky=mix(sky,vec3(.209,.289,.528),smoothstep(.46,.99,h));
    sky+=vec3(.20,.25,.129)*glow;

    vec2 p=mat2(.986,.166,-.166,.986)*n.xz/(h+.084);
    vec2 a=p*vec2(2.8,.62)+vec2(8.37,-5.68);
    float warp=mist(p*1.22+vec2(3.16,1.85));
    a.x+=1.04*warp;
    float layer=.50*mist(a)+.237*mist(a*2.23+6.7)
               +.15*mist(a*4.94-3.18)+.073*mist(a*9.38)+.04*mist(a*19.1+8.);
    float f=layer+.094*(warp-.5);
    float cover=smoothstep(.427,.663,f)*smoothstep(.038,.18,h);
    // Restrict warm light to the thin edges of the violet cloud masses.
    float shade=smoothstep(.488,.762,f+.102*h);
    vec3 edge=mix(vec3(1.,.72,.806),vec3(1.,.828,.64),west);
    vec3 deep=mix(vec3(.428,.321,.581),vec3(.75,.438,.547),west*(1.-h));
    vec3 cloud=mix(edge,deep,shade)+glow*vec3(.23,.245,.145);
    sky=mix(sky,cloud,cover*.93);

    float rim=exp(-20.*d)*(1.-.68*shade);
    sky+=vec3(.22,.295,.166)*rim;
    float disk=1.-smoothstep(.013,.0165,d);
    sky=mix(sky,vec3(1.,.996,.864),disk*(1.-.76*shade));
    return pow(clamp(sky,0.,1.),vec3(2.2));
  }

  void main(){
    vec3 n=normalize(v);
    float h=max(.0,n.y);float t=pow(h,.62);
    vec3 a=mix(vec3(1.,.715,.47),vec3(.79,.913,1.),day),b=mix(vec3(.27,.366,.645),vec3(.155,.515,.84),day);
    vec3 col=mix(a,b,min(1.,t*1.3));vec2 p=n.xz/(h+.11)*3.4;
    float f=.54*noise(p)+.27*noise(p*2.32)+.14*noise(p*4.82)+.07*noise(p*11.7);
    col=mix(col,mix(vec3(1.,.82,.67),vec3(1.,.985,.952),day),smoothstep(.485,.78,f)*smoothstep(.035,.32,h)*.89);
    float k=max(0.,dot(n,normalize(light)));col+=vec3(1.,.81,.5)*(.27*pow(k,12.)+.5*pow(k,255.));
    if(day<.999 && night<1.){
      vec3 dusk=evening(n,normalize(light));
      if(light.x>0.)dusk=mix(dusk,vec3(.54,.75,.91)-vec3(.40,.45,.46)*h,.44);
      col=mix(dusk,col,day);
    }
    col=mix(col,vec3(.52,.61,.717)+.21*f-.096*h,rain);
    if(night>0.){
      vec3 moon=normalize(vec3(.36,.62,-.58));
      float r=length(moon-n);
      vec2 grid=n.xz/(h+.22)*108.;
      float st=step(.988,hash(floor(grid)))*(1.-smoothstep(.017,.138,length(fract(grid)-.5)));
      vec3 blue=mix(vec3(.055,.087,.172),vec3(.009,.021,.061),t)+.025*f;
      blue+=(1.-rain)*(vec3(.72,.82,1.)*(st*smoothstep(.15,.37,h)*.53+.108*exp(-8.*r)+.87*(1.-smoothstep(.022,.024,r))));
      col=mix(col,blue,night);
    }
    gl_FragColor=vec4(col,1.);
    #include <colorspace_fragment>
  }
`
