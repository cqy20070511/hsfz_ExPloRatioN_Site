import {shopFront} from './shopFront.js'
import {terraceWindow} from './terraceWindow.js'
import {shopU,shopV} from './diningPlan.js'
import * as T from 'three'

// Local z=0 at the roller shutter. The two checkout lanes flank a wide entrance.
// Each chiller is modelled in cross section with five rows behind glass.
const H=Math.PI/2,sides=[-1,1],paper='#fff9ec',ink='#223638',pine='#17645c',bronze='#9e7147',glazing='食堂 · 透明玻璃'
const plane=new T.PlaneGeometry(),stock='小卖部 · 包装'
const labels=[
 ['鲜奶','#197cb0','#ebf9fc'],['酸奶','#ce5258','#fff5e7'],['鲜酪','#5550a6','#ece9ff'],['原味','#187452','#e6f4d8'],
 ['红茶','#b02229','#f15e43'],['橙汁','#ed7631','#fff491'],['气泡水','#304cb8','#c3e7ff'],['清泉','#1775ac','#d2f4fb'],
 ['抽纸','#217785','#a1dfdc'],['手帕纸','#4a72b7','#edfaff'],['洗衣液','#ca6258','#ffede2'],['洗发水','#176356','#e0f6ed'],
 ['笔记本','#a95e38','#e4cbb2'],['练习本','#236c7f','#afdae4'],['中性笔','#334457','#c8d1dd'],['文具','#8469ad','#eae5fa'],
 ['吐司','#994623','#f9dda7'],['奶茶','#993a32','#f9e5bc'],['芝士','#c07022','#fff7be'],['可可','#633d2c','#f7d7b2'],
 ['脆片','#963026','#fc9e34'],['海苔','#205745','#aed34e'],['曲奇','#69341e','#f3c857'],['米饼','#aa3937','#ffe0a8']
]
function packaging(w){
  const c=document.createElement('canvas');c.width=1024;c.height=1536
  const g=c.getContext('2d')
  labels.forEach(([txt,dark,pale],i)=>{
    g.save();g.translate((i%4)*256,Math.floor(i/4)*256)
    g.fillStyle=pale;g.fillRect(0,0,256,256)
    g.fillStyle=dark;g.fillRect(0,0,256,19);g.fillRect(0,234,256,22)
    g.beginPath();g.moveTo(0,199);g.bezierCurveTo(84,119,161,249,256,151);g.lineTo(256,246);g.lineTo(0,246);g.fill()
    g.textAlign='center';g.font='bold 22px Arial';g.fillText(['FRESH  MILK','ORCHARD','EVERYDAY','CAMPUS','BAKERY','SNACKS'][i>>2],128,59)
    g.font='bold 64px Microsoft YaHei';g.fillText(txt,128,138,218)
    g.fillStyle='#fffdf6';g.font='bold 16px Arial';g.fillText('•    •    •',128,226);g.restore()
  })
  const t=new T.CanvasTexture(c);t.colorSpace=T.SRGBColorSpace;t.anisotropy=4
  w.materials[stock]=new T.MeshLambertMaterial({name:stock,map:t,vertexColors:true})
  return (i,x,y,z,width,height)=>w.add(plane,x,y,z,width,height,1,'#fff',0,stock,null,
    {x:(i%4+.008)/4,y:1-(Math.floor(i/4)+.992)/6,w:.984/4,h:.984/6})
}
export function campusStore(w){
  const parent=w.name
  const b=(x,y,z,W,Y,Z,c,m='plain')=>w.box(x,y,z,W,Y,Z,c,0,m)
  const wall=(x,y,z,W,Y,Z,c,m='tiles')=>w.wall(x,y,z,W,Y,Z,c,0,m)
  const sign=(str,x,y,z,W,Y,c=paper,bg='transparent')=>w.sign(str,x,y,z,W,Y,c,bg)
  const led=(x,y,z,W,D)=>b(x,y,z,W,.027,D,'#fffbe6','light')
  const face=packaging(w)
  function cooler(dairy,j){
    const color=dairy?'#4d6ca4':'#254689',width=1.64
    b(0,1.225,0,width,2.307,.645,'#2b3839','metal')
    for(let s of sides)b(s*.8,1.201,.524,.038,1.81,.415,'#273545','metal')
    b(0,1.232,.339,1.576,1.799,.076,'#b8c9e8')
    b(0,2.204,.518,width,.272,.499,color)
    sign(dairy?['鲜牛奶','低温酸奶','乳酸菌饮品'][j]:['果汁','茶饮','饮用水'][j],0,2.203,.775,1.01,.181)
    b(0,.203,.505,width,.263,.462,'#283038','metal')
    for(let k=0;k<6;k++)b(0,.144+.032*k,.713,1.434,.014,.066,'#728382','metal')
    for(let r=0;r<5;r++){
      const y=.36+.343*r
      b(0,y,.531,1.539,.025,.381,paper)
      b(0,y,.733,1.56,.044,.017,'#c5d3cf','metal')
      for(let x of [-.37,.37])b(x,y,.744,.171,.039,.007,'#ffe7a5')
      led(0,y+.322,.655,1.459,.031)
      for(let a=0;a<10;a++){
        const x=(a-4.5)*.145, k=(dairy?0:4)+((j+r+(a>=5&&r%2===1?1:0))%4)
        const [,base,tone]=labels[k]
        if(dairy && r%2===1){
          b(x,y+.133,.604,.117,.232,.139,tone)
          b(x,y+.259,.604,.114,.021,.134,base)
          face(k,x,y+.135,.675,.107,.154)
        }else{
          const cup=dairy && j!==0,h=cup?.138:.213
          w.cyl(x,y+.017+h*.5,.602,cup?.067:.055,cup?.05:.056,h,cup?paper:tone,8)
          if(!cup)w.cyl(x,y+.255,.602,.03,.055,.05,tone,8)
          w.cyl(x,y+(cup?.165:.294),.602,cup?.068:.031,cup?.068:.031,.024,base,8)
          w.cyl(x,y+.101,.602,cup?.065:.057,cup?.059:.057,.076,base,8)
          face(k,x,y+.105,.67,.085,.077)
        }
      }
    }
    for(let s of sides){
      b(s*.391,1.209,.767,.747,1.676,.014,'#bfcffc',glazing)
      b(s*.777,1.216,.765,.037,1.722,.053,'#1b222b','metal')
      b(s*.012,1.212,.775,.022,1.722,.046,ink,'metal')
      b(s*.093,1.285,.843,.031,.497,.043,ink,'metal')
      for(let y of [1.061,1.509])b(s*.093,y,.813,.038,.037,.092,ink,'metal')
      b(s*.723,1.209,.751,.022,1.637,.019,'#d9eaff','light')
    }
  }
  function goods(x,y,k){
    const [,base,tone]=labels[k]
    if(k<16){
      const h=k<10?.147:k<12?.244:.221
      if(k===10||k===11){
        b(x,y+h*.48,.222,.162,h*.96,.115,tone)
        b(x,y+h,.222,.089,.06,.094,base)
        b(x+.022,y+h+.034,.222,.117,.018,.028,'#fff')
      }else{
        b(x,y+h/2,.201,.219,h,.157,tone)
        if(k>=12)b(x-.096,y+h*.5,.287,.018,h,.012,base)
      }
      face(k,x,y+h*.49,.285,k===10||k===11?.148:.186,h*.82)
    }else if(k===16){
      w.cyl(x,y+.095,.208,.116,.117,.169,'#de924d',8)
      b(x,y+.096,.208,.173,.173,.18,'#f4ce86')
      for(let i=-2;i<=2;i++)b(x+i*.031,y+.186,.201,.012,.009,.134,'#efb354')
      face(16,x,y+.098,.327,.092,.107)
    }else if(k===17){
      w.cyl(x,y+.116,.225,.093,.063,.229,'#e7c195',10)
      w.cyl(x,y+.239,.225,.095,.094,.031,base,10)
      face(17,x,y+.131,.318,.137,.121)
    }else{
      b(x,y+.017,.201,.228,.023,.244,ink)
      b(x,y+.087,.201,.192,.11,.195,k===18?'#e6a749':'#874429')
      b(x,y+.14,.201,.193,.035,.199,k===18?'#fff2ce':'#f5d3ad')
      w.cyl(x,y+.173,.213,.036,.042,.037,k===18?'#bf4337':'#563229',8)
      b(x,y+.119,.201,.229,.18,.239,'#fbf6e6',glazing)
      face(k,x,y+.067,.327,.076,.07)
    }
  }
  function rack(n,kind,levels){
    const width=n*.266+.08
    b(0,.149,.175,width,.145,.38,'#5b5148')
    b(0,.201+levels*.157,0,width,.17+levels*.311,.054,'#c9b99d')
    for(const s of sides)b(s*(width/2-.02),.205+levels*.157,.159,.041,levels*.318+.203,.369,'#c6b8a0','brushed')
    for(let j=0;j<levels;j++){
      const y=.232+j*.317
      b(0,y,.18,width,.037,.363,paper)
      b(0,y,.37,width,.045,.019,j%2?pine:bronze)
      for(let i=0;i<n;i++){
        const x=(i-(n-1)/2)*.266
        goods(x,y+.019,kind+(j+(i>n*.53?1:0))%4)
        if(i%2===0) b(x,y,.381,.098,.034,.006,'#ffeabd')
        if(i%2===0)sign(['2.50','3.00','5.00','4.50'][j%4],x,y,.385,.078,.031,ink)
      }
    }
    b(0,.217+levels*.317,.174,width,.037,.376,'#f1e4cc')
  }
  function snacks(){
    w.hit(0,1.043,.355,.864,1.942,.699)
    b(0,1.063,.021,.858,2.006,.078,ink)
    for(let s of sides)b(s*.415,1.032,.363,.031,1.938,.712,'#382e2b','metal')
    for(let j=0;j<6;j++){
      const y=.161+j*.32
      b(0,y,.346,.847,.053,.711,'#40332c')
      b(0,y,.708,.856,.046,.018,'#e6bd39')
      for(let a=-1;a<=1;a++){
        const x=.259*a,k=20+(a+j+1)%4,col=labels[k][2]
        w.tilt(x,y+.162,.575,.206,.229,.108,col,-.143)
        for(let t of [-1,1])b(x,y+.161+.113*t,.571-t*.017,.224,.034,.062,col)
        face(k,x,y+.164,.651,.204,.202)
        b(x,y,.72,.114,.035,.012,paper)
        sign(['4.00','2.00','3.50','5.00'][k-20],x,y,.727,.088,.029,ink)
      }
    }
  }
  function register(s){
    const red='#be3631',ivory='#f0e8cf'
    wall(0,.54,0,2.31,.921,.784,ivory,'plain')
    b(0,1.022,0,2.414,.086,.857,'#776860','brushed')
    b(0,.976,.397,2.376,.044,.032,red)
    b(0,.164,0,2.338,.156,.793,'#4d4641','metal')
    for(let t of sides){
      b(1.143*t,.598,0,.072,.736,.815,red)
      b(.553*t,.59,.398,1.097,.684,.021,'#fcf4e2')
      b(.553*t,.88,.411,.135,.019,.028,'#a59b86','brushed')
    }
    b(s*.804,1.183,.322,.501,.224,.164,'#fcf4ee')
    for(let j=0;j<3;j++)b(s*.804,1.12+j*.064,.406,.467,.012,.008,'#bcb1a4')
    w.tilt(s*.806,1.327,.321,.28,.079,.021,paper,.21)
    b(-s*.743,.769,.416,.478,.166,.018,red)
    sign('收银  0'+(s<0?1:2),-s*.743,.768,.428,.38,.111)
    // POS display, card reader with balance screen, receipt printer and cable.
    b(0,1.089,0,.398,.043,.247,ink)
    b(0,1.228,0,.097,.296,.091,ink)
    b(0,1.443,0,.573,.337,.061,ink,'metal')
    b(0,1.443,.034,.536,.296,.018,'#09292b')
    sign('欢迎光临',0,1.487,.047,.361,.078,'#baffda')
    sign('校园卡支付',0,1.391,.048,.346,.045,'#d0efe1')
    const x=-s*.73
    b(x,1.127,.205,.291,.122,.262,'#354c4c','metal')
    b(x,1.201,.212,.258,.031,.223,'#14292b')
    w.tilt(x,1.312,.126,.296,.217,.057,ink,-.26)
    b(x,1.309,.179,.249,.111,.016,'#70cfba','light')
    sign('¥ 0.00',x,1.313,.194,.212,.074,'#132a27')
    b(x,1.224,.248,.138,.011,.102,'#26786a')
    for(let i=0;i<3;i++)b(x+(.02*i-.02),1.232,.25,.009,.009,.028+i*.014,paper)
    sign('请刷卡',x,1.132,.34,.194,.057,paper)
    b(s*.62,1.163,.052,.333,.19,.286,'#435861')
    b(s*.62,1.254,.052,.27,.024,.051,'#1d262b')
    w.tilt(s*.62,1.293,.058,.182,.078,.012,paper,-.24)
    w.beam(0,1.11,.052,x,1.087,.104,.009,ink,6)
    if(s<0)w.at(-1.328,.06,0,()=>{
      w.cyl(0,.405,0,.113,.116,.625,'#bb241c',14)
      w.cyl(0,.754,0,.037,.112,.084,'#c32216',14)
      w.cyl(0,.803,0,.027,.027,.067,'#a69c86',9,'metal')
      b(0,.838,0,.192,.034,.032,ink)
      b(0,.472,.11,.107,.229,.012,'#ffedde')
      w.beam(-.093,.838,0,-.151,.393,0,.016,ink,8)
    })
  }

  w.group('师生食堂 · 小卖部')
  w.at(shopU,shopV,0,()=>{
    const trim='#395652'
    b(0,.049,-4.675,9.2,.043,9.35,'#eee4ce','floor')
    b(0,3.589,-4.53,9.42,.431,9.85,'#e4dccc')
    for(let i=-7;i<=7;i++){
      b(.6*i,3.367,-4.69,.018,.028,9.21,'#b3af9e')
      b(0,3.367,-4.69+i*.6,9.11,.028,.018,'#b3af9e')
    }
    for(let x of [-3,-.6,.6,3])for(let v of [-1.08,-3.48,-5.88,-8.28]){
      b(x,3.341,v,.582,.059,.582,'#c5c4b8')
      led(x,3.3,v,.535,.535)
    }
    // Enclosure, narrow shopfront piers, shutter guides and raised slats.
    for(let s of sides){
      wall(4.5*s,1.728,-4.675,.193,3.34,9.334,'#f2ece2')
      w.at(4.605*s,-4.65,s*H,()=>{
        if(s<0)return terraceWindow(w)
        b(0,.238,0,9.26,.359,.064,'#74634d','stone')
        b(0,3.31,0,9.28,.163,.079,pine)
        for(let j=-1;j<=1;j++){
          const x=j*2.52
          b(x,1.94,.035,1.536,1.846,.076,bronze,'oak')
          b(x,1.94,.082,1.464,1.762,.029,paper)
          const k=[1,5,7][j+1]
          face(k,x,2.058,.104,1.321,1.307)
          sign(['均衡膳食','选择多样','适量饮水'][j+1],x,1.257,.108,1.219,.153,pine)
        }
      })
      wall(4.112*s,1.712,0,.964,3.309,.26,'#873c32')
      b(3.671*s,1.583,.147,.093,3.069,.131,'#777e77','metal')
      b(3.632*s,1.583,.189,.032,3.088,.079,ink,'metal')
      b(s*4.134,1.626,.164,.833,3.112,.076,'#743629','wood')
      b(s*4.134,.297,.21,.857,.454,.073,'#696965','granite')
      w.cyl(s*4.464,1.792,.264,.047,.047,3.47,'#b6b9af',10,'metal')
      for(let y of [.58,1.72,2.94])b(4.464*s,y,.259,.129,.039,.127,'#858c85','metal')
      w.at(s*2.465,-1.01,0,()=>register(s))
      w.at(s*4.075,-4.93,-s*H,()=>{
        w.hit(0,1.206,.21,5.017,2.285,1.174)
        for(let j=-1;j<=1;j++)w.at(j*1.66,0,0,()=>cooler(s<0,j+1))
        w.at(2.946,0,0,snacks)
      })
    }
    shopFront(w)
    b(0,.075,.639,9.302,.012,1.014,'#c4c0b6','stone')
    for(let j=0;j<3;j++)b(0,.083,.84+.095*j,9.282,.005,.028,'#898d87','granite')
    for(let j=0;j<9;j++){
      b(0,2.606+j*.065,.127,7.29,.068,.106,j%2?'#c5c8c0':'#d6d9d6','brushed')
      b(0,2.602+j*.065,.19,7.279,.014,.024,'#85918f','metal')
    }
    b(0,2.562,.124,7.319,.077,.185,trim,'metal')
    for(let i=-1;i<=1;i++)b(i*2.35,2.532,.173,.294,.047,.085,ink,'metal')
    b(0,.077,0,7.226,.015,.256,'#8e938f','metal')
    b(0,.08,-.85,2.448,.017,1.247,'#9e3a2b','granite')
    for(let s of sides)b(0,.092,-.85+s*.55,2.38,.01,.031,'#e5b665')
    // Four gondola bays, two back-to-back faces per bay and a low bakery end cap.
    for(let s of sides){
      let x=s*1.438
      w.hit(x,.946,-4.993,.864,1.836,4.502)
      for(let j=0;j<2;j++){
        const v=-3.993-j*2.061
        for(let t of sides)w.at(x,v,t*H,()=>rack(7,j===0?16:s<0?8:12,4+j))
        b(x,1.561+.317*j,v,.061,.127,1.98,bronze)
      }
      w.at(x,-2.995,0,()=>{
        b(0,.816,.005,.789,1.48,.066,bronze,'oak')
        rack(3,16,3)
        sign(s<0?'松软面包':'西点蛋糕',0,1.374,.045,.76,.199,paper,'#92582f')
      })
      for(let v of [-4.01,-6.37]){
        for(let j of sides)b(x+j*.485,2.953,v,.014,.698,.014,ink,'metal')
        const label=v> -5?(s<0?'面包 · 吐司':'蛋糕 · 奶茶'):(s<0?'清洁 · 纸品':'文具 · 本册')
        for(let a of [0,Math.PI])w.sign(label,x,2.503,v+(a===0?.015:0),1.497,.28,paper,v> -5?'#ab6639':pine,a)
      }
    }
    w.hit(0,1.16,-8.973,8.727,2.241,.532)
    for(let k=-2;k<=2;k++)w.at(k*1.701,-9.175,0,()=>rack(6,k>0?12:8,6))
    sign('日 用 百 货     ·     学 习 用 品',0,2.503,-9.128,8.37,.445,paper,pine)
    for(let j=-2;j<=2;j++)led(j*1.64,2.243,-8.86,1.544,.116)
    for(let s of sides)wall(4.231*s,1.159,-8.511,.351,2.192,1.431,'#be986e','oak')
  })
  w.group(parent)
}
