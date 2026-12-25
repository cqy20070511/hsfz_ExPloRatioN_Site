import {turnstiles,ledWall} from './gardenDevices.js'
const {sin,cos,PI}=Math
const pale='#ebd9b9'

function courtFlowers(w){
  w.at(118.3,0,0,()=>{
    // The scalloped turquoise fascia surrounds a raised metal heart.
    const r=a=>3.047+.52*cos(4*a)
    for(let i=0;i<64;i++){
      const a=i*PI/32,b=(i+1)*PI/32
      const x=r(a)*cos(a),z=r(a)*sin(a),X=r(b)*cos(b),Z=r(b)*sin(b)
      const angle=Math.atan2(z-Z,X-x),len=Math.hypot(x-X,z-Z)
      w.box((x+X)/2,.188,(z+Z)/2,len+.039,.262,.167,'#a6917c',angle,'stone')
      w.box((x+X)/2,.244,(z+Z)/2,len+.045,.133,.184,'#659ba3',angle,'tiles')
      w.box((x+X)/2,.346,(z+Z)/2,len+.064,.073,.247,pale,angle,'granite')
    }
    for(let i=0;i<4;i++){
      const a=i*PI/2
      w.cyl(1.943*sin(a),.187,1.943*cos(a),1.409,1.408,.243,'#9e815e',24,'stone')
      w.hit(1.81*sin(a),.221,1.81*cos(a),2.6,.37,3.43,a)
    }
    w.cyl(0,.187,0,2.483,2.483,.272,'#9c795a',40,'stone')
    w.hit(0,.529,0,3.811,.957,3.811)
    const heart=a=>[1.771*cos(a)-.52*cos(2*a)-.217*cos(3*a)+.126,2.333*sin(a)**3]
    for(let i=0;i<64;i++){
      const [x,z]=heart(i*PI/32),[X,Z]=heart((i+1)*PI/32)
      const a=Math.atan2(z-Z,X-x),l=Math.hypot(X-x,Z-z)
      w.box((x+X)/2,.582,(z+Z)/2,l+.04,.522,.079,'#935849',a,'metal')
      w.box((x+X)/2,.854,(z+Z)/2,l+.04,.046,.093,'#b9826b',a,'metal')
    }
    for(let i=0;i<105;i++){
      const a=i*2.39996,r=Math.sqrt((i+.9)/105)*.822,[x,z]=heart(a)
      w.bush(x*r,.673,z*r,.347,.204,.33,['#782d33','#91423c','#ad423a'][i%3])
    }
    for(let i=0;i<107;i++){
      const a=i*2.4,d=r(a)-.258-(i%3)*.13
      w.bush(d*cos(a),.354,d*sin(a),.17,.083,.166,i%2?'#718047':'#78874b')
    }
    for(let i=-2;i<=2;i++){
      w.cyl(-.084,.853,i*.426,.018,.018,.378,'#745954')
      w.box(-.084,1.042,i*.426,.461,.042,.383,'#83584c')
    }
    w.sign('D R E A M',-.084,1.069,0,2.075,.438,'#efc5ab','transparent',-PI/2,true)
    w.box(-3.263,.431,0,.132,.185,.284,'#394044')
  })
}
export function residenceGarden(w){
  const seed=w.seed
  w.at(0,-17.5,0,()=>{
    w.box(123,.018,0,51,.054,16.89,'#c2bdb6',0,'stone')
    for(const s of [-1,1])for(const d of [4.57,7.246])
      w.box(121.82,.05,s*d,23.4,.012,.179,'#eee5cf',0,'granite')
    for(let j=0;j<3;j++)w.box(111.23+.848*j,.051,0,.163,.013,14.4,'#efe5d0')
    turnstiles(w)
    courtFlowers(w)
    ledWall(w)
  })
  w.seed=seed
}
