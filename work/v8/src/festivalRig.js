import * as T from 'three'

// Dimensions are in the unscaled auditorium frame. Keep all of the equipment
// in its existing batches so it follows the hall's visibility and lighting.
export function festivalRig(w) {
  const floor=12.15, stage=13.345-floor+.004, sides=[-1,1]
  const black='#10111a',rubber='#080910',shell='#222532',rim='#404451',steel='#838997'
  const box=(x,y,z,b,h,d,c,m='plain')=>w.box(x,floor+y,z,b,h,d,c,0,m)
  const tilt=(x,y,z,b,h,d,c,a)=>w.tilt(x,floor+y,z,b,h,d,c,a)
  const rod=(x,y,z,X,Y,Z,r,c=black,n=6)=>w.beam(x,floor+y,z,X,floor+Y,Z,r,c,n,'metal')
  const led=(x,y,z,b,h,d,c)=>box(x,y,z,b,h,d,c,'light')
  const hit=(x,y,z,b,h,d)=>w.hit(x,floor+y,z,b,h,d,0,false)
  function cord(points,r=.012){
    for(let i=1;i<points.length;i++)rod(...points[i-1],...points[i],r,rubber,5)
  }
  function slack(a,b,sag,r){
    const points=[]
    for(let i=0;i<=8;i++){
      const t=i/8
      points.push(a.map((x,k)=>x+(b[k]-x)*t-(k===1?4*sag*t*(1-t):0)))
    }
    cord(points,r)
  }

  // Maple nosing and jointed navy fascia to either side of the central stairs.
  // The stage's own collision extends to the front edge of the deck.
  function fascia(s){
    const mid=s*10.325
    box(mid,.516,-20.924,15.12,.868,.055,'#18295c')
    box(mid,.067,-20.91,15.12,.119,.083,'#8a532b','wood')
    box(mid,1.056,-20.905,15.12,.272,.095,'#b57440','wood')
    box(mid,1.178,-20.849,15.12,.031,.021,'#e3a362','wood')
    box(mid,.907,-20.88,15.12,.032,.036,'#101735')
    for(let i=1;i<28;i++)box(s*(2.765+i*.54),.509,-20.894,.013,.77,.009,'#101c43')
    for(const offset of [4.45,8.35,12.25,16.15]){
      const x=s*offset
      box(x,.485,-20.865,1.81,.433,.075,'#818887','metal')
      box(x,.485,-20.821,1.686,.354,.019,'#111622')
      for(let i=-2;i<=2;i++)tilt(x,.484+i*.067,-20.797,1.68,.024,.075,'#99a09a',-.4)
    }
    // Paired power sockets on the wall, one occupied feed running down to the skirting.
    for(const offset of [5.56,9.46]){
      const x=s*offset
      box(x,.45,-20.869,.292,.147,.066,'#575c65')
      for(const k of sides){
        const X=x+.069*k
        box(X,.451,-20.831,.123,.123,.02,'#dedbca')
        for(const t of sides)box(X+.025*t,.442,-20.818,.012,.031,.009,rim)
        box(X,.477,-20.818,.016,.014,.009,rim)
      }
    }
    rod(5.56*s+.069,.45,-20.83,5.56*s+.069,.45,-20.716,.043,black,8)
    cord([[5.56*s+.069,.45,-20.716],[5.56*s+.069,.308,-20.699],[5.8*s,.115,-20.683],
      [6.28*s,.033,-20.68],[9.55*s,.034,-20.66],[12.06*s,.035,-20.588]])
  }

  // Trapezoidal monitor cabinets. The sloping grille faces the performers,
  // with a recessed carry handle on the audience side and a jack in the end.
  const profile=new T.Shape()
  profile.moveTo(-.24,0)
  for(const [z,y] of [[.4,.32],[.34,.5],[.09,.58],[-.4,.25],[-.2,0]])profile.lineTo(-z,y)
  profile.closePath()
  const wedge=new T.ExtrudeGeometry(profile,{depth:1.08,bevelEnabled:false})
  function monitor(){
    w.add(wedge,-.54,floor+stage,0,1,1,1,shell,Math.PI/2)
    tilt(0,stage+.424,-.162,1.037,.023,.572,black,-.593)
    for(let i=-3;i<=3;i++)tilt(0,stage+.437+i*.039,-.171+i*.058,.966,.009,.016,rim,-.593)
    tilt(0,stage+.412,.377,.39,.127,.032,black,-.322)
    tilt(0,stage+.438,.386,.247,.031,.025,rim,-.322)
    tilt(0,stage+.188,.344,.143,.059,.016,'#666d78',.464)
    for(const s of sides){
      box(.542*s,stage+.252,0,.016,.175,.249,black)
      rod(.543*s,stage+.252,.034,.575*s,stage+.252,.034,.043,rim,8)
    }
    hit(0,stage+.29,0,1.08,.58,.8)
  }
  for(const s of sides){
    fascia(s)
    for(const x of [6.15,8.13]){
      const a=(x<7?.16:.31)*s
      w.at(x*s,-21.51,a,monitor)
      cord([[s*(x+.57*Math.cos(a)),stage+.252,-21.476-s*.57*Math.sin(a)],
        [s*(x+.72),stage+.175,-21.52],[s*(x+.75),stage+.037,-21.39],
        [s*(x+.64),stage+.014,-21.19],[s*(x+.29),stage+.015,-21.069],
        [s*(x-.22),stage+.015,-21.084],[s*(x-.59),stage+.015,-21.207]])
    }
    cord([[5.56*s,stage+.015,-21.207],[5.28*s,stage+.015,-21.122],[5.08*s,stage+.015,-21.06],
      [5.23*s,stage+.015,-21.01],[7.14*s,stage+.015,-20.996],[7.54*s,stage+.015,-21.207],
      [7.19*s,stage+.016,-21.49],[7.04*s,stage+.016,-21.795],[7.48*s,stage+.016,-22.094],
      [9.74*s,stage+.016,-22.135],[10.87*s,stage+.016,-22.37],[10.99*s,stage+.016,-23.1]])
  }
  wedge.dispose()

  // Two floor stacks up against the apron, outside the sightline to the steps.
  for(const s of sides)w.at(s*13,-20.34,-s*.12,()=>{
    for(const k of sides){
      const x=.468*k
      box(x,.745,0,.921,1.449,.878,black)
      for(const z of sides)box(x,.047,z*.313,.808,.092,.127,rubber)
      box(x,.75,.447,.838,1.34,.021,'#292c39')
      rod(x,.641,.459,x,.641,.474,.364,'#151723',16)
      rod(x,.641,.474,x,.641,.48,.17,shell,12)
      box(x,1.193,.465,.584,.195,.015,black)
      for(let i=0;i<13;i++)box(x,.213+i*.09,.488,.823,.018,.013,shell)
      box(x,.133,.47,.13,.055,.021,steel,'metal')
      box(.93*k,.824,0,.012,.262,.355,rim)
      box(.94*k,.824,0,.022,.225,.307,rubber)
      box(.95*k,.854,0,.028,.044,.297,shell)
    }
    hit(0,.735,0,1.869,1.47,.947)
  })

  function tripod(h,r){
    for(let i=0;i<3;i++)w.at(0,0,i*2*Math.PI/3,()=>{
      rod(0,h,0,0,.059,r,.035,rim)
      for(const k of sides)rod(k*.039,h,0,k*.039,h*.43,r*.589,.024,black)
      rod(0,.187,0,0,.135,r*.95,.019)
      box(0,.052,r,.128,.103,.162,rubber)
      box(0,h*.43,r*.589,.143,.071,.093,black)
    })
    rod(0,h-.06,0,0,h+.092,0,.144,black,10)
  }
  function camera(y){
    box(0,y,0,.29,.248,.477,black)
    box(-.152,y,.025,.039,.168,.256,rim)
    box(0,y+.206,.018,.056,.037,.254,shell)
    for(const z of [-.072,.108])box(0,y+.158,z,.037,.103,.037,shell)
    rod(0,y,-.227,0,y,-.517,.101,black,12)
    rod(0,y,-.374,0,y,-.405,.108,'#984139',12)
    rod(0,y,-.469,0,y,-.535,.145,shell,12)
    rod(0,y,-.534,0,y,-.544,.115,'#23364d',12)
    box(0,y,.242,.203,.161,.062,rim)
    led(0,y+.085,.275,.048,.028,.018,'#ed403f')
    box(.136,y+.144,-.034,.027,.026,.184,rim)
    rod(.148,y+.15,-.011,.148,y+.15,-.306,.037,rubber)
  }

  // Viewer-left travelling jib, confined to the apron in front of the first
  // row. The mast rises clear of the side balcony before crossing its lip.
  w.at(-14,-14.95,.58,()=>{
    tripod(1.58,.962)
    rod(0,1.624,0,0,1.945,0,.109,shell,10)
    rod(0,1.93,-.193,0,1.93,.193,.157,rim,10)
    for(const s of sides){
      rod(-1.29,1.015,s*.069,5.59,5.895,s*.069,.059)
      rod(0,2.13,s*.07,5.59,5.895,s*.07,.031,shell)
      rod(-1.108,1.15,s*.079,.26,2.762,s*.079,.015)
      rod(.26,2.762,s*.079,5.059,5.623,s*.079,.014)
    }
    rod(.26,2.113,0,.26,2.77,0,.043,shell)
    for(const t of [.7,1.85,3.01,4.11,5.05]){
      const y=1.93+t*.71
      rod(t,y-.042,0,t,2.171+t*.672,0,.084,rim)
    }
    rod(-1.21,1.064,-.43,-1.21,1.064,.43,.051,rim)
    for(const s of sides){
      for(let i=0;i<3;i++)rod(-1.21,1.064,s*(.117+i*.097),-1.21,1.064,s*(.206+i*.097),.228,black,12)
      box(5.523,5.878,s*.204,.45,.076,.078,rim)
      rod(5.61,5.871,s*.204,5.42,5.56,s*.204,.032)
      rod(5.42,5.56,s*.204,5.437,5.106,s*.204,.039)
    }
    rod(5.437,5.15,-.237,5.437,5.15,.237,.044,rim)
    box(5.435,5.173,0,.322,.074,.334,black)
    w.at(5.435,0,-1.43,()=>camera(5.339))
    slack([4.4,5.128,.089],[5.42,5.11,.219],.375)
    slack([4.728,5.348,-.085],[5.54,5.25,-.14],.27,.009)
    slack([5.1,5.595,.143],[5.58,5.322,.2],.151,.008)
    rod(-.987,1.211,0,-.987,1.53,0,.027,rim)
    w.at(-.987,0,-Math.PI/2,()=>{
      box(0,1.619,0,.496,.308,.068,black)
      led(0,1.619,.036,.434,.247,.012,'#304b74')
      led(0,1.56,.043,.255,.03,.009,'#8aaede')
    })
    hit(-.311,1.044,0,2.01,2.088,1.719)
  })

  // The video operator and sound desk sit together, leaving the full side
  // entrance and the cross passage between the PA and the equipment free.
  w.at(11.77,-14.95,.853,()=>{
    tripod(1.442,.779)
    box(0,1.576,0,.227,.139,.292,shell)
    camera(1.767)
    rod(.125,1.575,0,.231,1.413,.492,.021,rim)
    rod(.231,1.413,.492,.269,1.376,.602,.036)
    slack([.125,1.715,.177],[.024,.834,.341],.064)
    cord([[.024,.834,.341],[.009,.224,.684],[.011,.043,.789],[.3,.038,.92]])
    hit(0,.975,0,1.179,1.95,1.261)
  })
  cord([[12.66,.038,-14.57],[12.897,.042,-14.489],[13.08,.043,-14.697],[13.304,.039,-14.741]])
  w.at(14.3,-14.95,0,()=>{
    box(0,.525,0,2.15,.882,1.089,black)
    for(const k of sides){
      for(const s of sides){
        box(1.04*s,.529,.522*k,.094,.926,.081,steel,'metal')
        box(.941*s,.053,.413*k,.13,.106,.166,rubber)
      }
      box(0,.579,.548*k,2.15,.062,.031,rim)
      box(0,.294,.548*k,.375,.114,.038,rim)
      box(0,.298,.573*k,.265,.066,.023,black)
    }
    box(0,.978,0,2.203,.055,1.12,rim)
    box(-.244,1.029,.11,1.561,.079,.707,shell)
    box(.789,1.056,.197,.423,.111,.569,black)
    led(.787,1.115,.121,.337,.016,.274,'#345787')
    for(let i=0;i<12;i++){
      const x=-.929+.122*i
      box(x,1.071,.246,.021,.012,.261,rubber)
      box(x,1.084,.181+.044*(i*7%5),.069,.026,.046,i%4?'#c5cada':'#bc443d')
      box(x,1.094,.034,.052,.052,.05,i%4?'#56637e':'#528daf')
      led(x,1.075,-.071,.037,.012,.074+.016*(i%5),i%5?'#40cc9c':'#efa72a')
    }
    for(const s of sides){
      const x=s*.456
      box(x,1.191,-.372,.063,.38,.068,rim)
      box(x,1.406,-.371,.838,.499,.066,black)
      led(x,1.408,-.336,.773,.437,.009,'#192641')
      led(x,1.586,-.329,.735,.03,.009,'#375981')
      for(let j=0;j<6;j++){
        const h=.081+.041*((j*7+s+2)%6)
        led(x-.304+j*.063,1.232+h*.5,-.328,.044,h,.008,j%3?'#3a967b':'#bf815b')
      }
      led(x+.178,1.411,-.328,.308,.221,.011,s<0?'#54659a':'#825385')
      led(x+.178,1.265,-.328,.278,.024,.011,'#798fae')
      slack([x,1.277,-.393],[x+.149,1.013,-.491],.096)
    }
    hit(0,.837,0,2.186,1.674,1.089)
  })
}
