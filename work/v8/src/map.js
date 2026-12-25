import {eastRoof} from './eastPlan.js'
import {fieldAngle,kerb,laneCount,laneWidth,stand,onRearStair,fieldPoint,campusPoint,northRoad,westRoad,scienceWalk,northFence} from './fieldPlan.js'
import {classPlate} from './classPlates.js'
import {diningArea} from './diningPlan.js'
import {westPlace} from './westPlan.js'
import {balconyAt,bays,roomAt,roomPoint,yawDelta,lessonYaw,along,stepZ} from './plan.js'
import {boundary} from './grounds.js'
const pi=Math.PI
// x,z, facing in radians from -Z, depth, label and map coordinates
export const sites=[
  ['聚清园','状元桥',0,19,0,0,0,0],
  ['正门','进德广场',-.2,117,0,0,0,102],
  ['进德楼','首层穿堂',2,48,0,0,0,44],
  ['修业楼','二层教室',...roomPoint(-1,2,3.69,-1.86),lessonYaw(-1),1,-38,4],
  ['致知楼','二层教室',...roomPoint(1,2,-3.69,-1.86),lessonYaw(1),1,38,4],
  ['格物楼','一楼左侧 · 钢琴',0,-46.29,-.23,0,0,-51],
  ['图书馆','南门入馆',-84.2,25,0,0,-94,15],
  ['田径运动场','足球场',0,-106,.67,0,4,-140],
  ['室外球场','篮球场',-112,98,pi*.75,0,-87,103],
  ['东南电梯','致知楼南端',34.51,32.8,-pi/2,0,33,33],
  ['西南电梯','修业楼南端',-34.51,32.8,pi/2,0,-33,33],
  ['自华园','宿舍门厅',97.51,-17.5,pi/2,0,134,-17],
  ['体育馆','四楼礼堂',-92.004,-19.374,.34,4,-84,-42],
  ['师生食堂','西门前廊',102,-70,pi/2,0,118,-70],
  ['东南办公室','五楼南梯旁',37.84,38.84,1.769,5,51,39],
  ['西南办公室','五楼南梯旁',-37.43,38.84,-1.926,5,-51,39],
  ['化学实验室','格物楼二层',12.36,-46.42,.27,2,22,-51],
  ['室内篮球场','体育馆首层',-73.089,-30.864,-.93,0,-77,-64],
  ['西阶梯教室','格物楼西侧',-33.5,-43.18,1.047,0,-40,-52],
  ['宿舍样间','自华园',108.57,-29.84,0,0,113,-33],
  ['东阶梯教室','格物楼东侧',33.5,-43.18,-1.047,0,43,-52],
  ['物理实验室','进德楼五层',-3.18,44,-pi/2,5,-15,56],
  ['教师办公室','进德楼东二层',30.64,44,-pi/2,2,17,56],
  ['奥翔楼','国际部大堂',119,35.62,0,0,118,31],
  ['德政楼','北门厅',-79,42,pi,0,-81,55],
  ['聚菁园','德政楼内院',-94,44,pi,0,-103,50],
  ['格物楼天文台','屋顶观测平台',0,-43.5,0,6,0,-71],
]
for(const id of [12,17]){
  const r=sites[id]
  r[2]=-84-1.4*Math.cos(.34)+.79*(r[2]+84)
  r[3]=-42-1.4*Math.sin(.34)+.79*(r[3]+42)
}
export function place(p){
  const {x,z,y}=p,a=Math.abs(x)
  if(y>16.21&&a<28.2&&z>-58.7&&z<-41.95){
    if(y<20.24)return ['格物楼 · 通往天文台的楼梯',5]
    return [Math.hypot(x,z+49.75)<3.1?'格物楼 · 天文台':'格物楼 · 屋顶观测平台',26]
  }
  if(y<2&&x>43&&x<133){
    if(x>109.9&&x<132.6&&Math.abs(z+17.5)<7)return ['自华园 · 庭院大屏',11]
    for(const [a,b,c,d,name] of eastRoof)if(x>=a&&x<=b&&z>=c&&z<=d)
      return [name,name.includes('自华园')?11:name.includes('食堂')?13:name.includes('奥翔')?23:-1]
  }
  const west=westPlace(x,z,y);if(west)return west
  const balc=y>3.9&&balconyAt(x,z)
  if(balc)return [(x>0?'东 ':'西 ')+((1+Math.round(y/4.05))*100+balc.i+1)+' · 小阳台',x>0?4:3]
  const level=Math.round(y/4.05)+1
  if(y<1){
    const side=x>0?'致知楼':'修业楼'
    if(a>=25.46&&a<28.08&&z>=-31&&z<=-22)return [side+' · 聚清园侧柱廊',-1]
    if(a>=25.45&&a<32.42&&z>=-34&&z< -31)return [side+' · 北侧转角',-1]
    if(a>=33.1&&a<=35.9&&z< -34&&z>=-39.4)return [side+' · 格物楼连廊下',5]
    if(a>=25.28&&a<31.68&&z>=-42.1&&z<=-38.68)return ['格物楼 · '+(x>0?'东':'西')+'侧廊下',5]
    if(a>=6.78&&a<32&&z>=37.14&&z<=40.73)return ['进德楼 · '+(x>0?'东':'西')+'侧敞廊',2]
    if(a>=24.7&&a<36.7&&z>24.45&&z<30.52&&z>27.92-.674*(a-24.75))return [side+' · 南侧架空层',-1]
  }
  if(z>=39.75&&z<48.4&&a<32&&(level===5||level===2&&x>16))return ['进德楼 · '+level+'F '+(x>0?'东 ':'西 ')+(a<16?'物理实验室':'教师办公室'),a<16?21:22]
  if(x>=94.55&&x<101&&Math.abs(z-30)<7)return ['奥翔楼 · 西门',23]
  if(x>=61&&x<94.55&&z>=17&&z<49)return [x>90&&Math.abs(z-25)<2?'奥翔楼 · 花坛边':'奥翔楼 · 校友园',-1]
  if(x>=101&&x<=176&&z>=23&&z<=37.4){
    const label=level===1&&x<105.7?'门厅':z<33&&x>125.25?(level===3?'讲学厅':level===1?'iStudy':'国际部课室'):z<33&&x<112.55?(level===2?'国际部课室':'国际部办公室'):z<28?'楼梯':'大堂'
    return ['奥翔楼 · '+level+'F '+label,23]
  }
  const u=.942755*(x+84)+.333487*(z+42),v=-.333487*(x+84)+.942755*(z+42)
  if(u>=14.8&&u<=18.3&&v>=-19.52&&v<=4&&y>.08&&y<12.15)return ['体育馆 · 大楼梯',-1]
  if(y<1&&u>=-16&&u<=18.65&&Math.abs(v)<21)return [u>13?'体育馆 · 一楼门厅':'体育馆 · 首层球场',17]
  if(y>3.91&&y<4.35&&z<-34&&z>-42.4&&a>=25.28&&a<49.55)return ['格物楼 · 二层连廊',5]
  if(a>=28.5&&a<=49.5&&z>=-61&&z<=-41)return [x>0?'格物楼 · 东阶梯教室':'格物楼 · 西阶梯教室',x>0?20:18]
  if(y>3.7&&z>=-44.97&&z<=-42.1&&a<28.1)return ['格物楼 · '+(Math.round(y/4.05)+1)+'F 外廊',5]
  if(y>10&&Math.abs(x+84)<31&&Math.abs(z+42)<40)return ['体育馆 · 四楼礼堂',12]
  if(z<=-22&&z>=-34&&a>25.4&&a<43.03&&!(p.y<.15&&a<32.4&&z<-31)){
    return [(x>0?'东北':'西北')+(a>36.58?'楼梯':a<32.4?'卫生间':'走廊')+' · '+(Math.round(y/4.05)+1)+'F',-1]
  }
  if(z>=stepZ&&z<=42.57&&a>=26.41&&a<=43.54){
    const fl=Math.round(y/4.05)+1
    if(a>36.58&&a<42.23&&z>36.61&&y>3.6)return [(x>0?'东南':'西南')+'小办公室 · '+fl+'F',x>0?14:15]
    return [(x>0?'东南':'西南')+(a>36.58&&z>=31.43&&z<36.64?'楼梯':a<30.56&&Math.abs(z-32.8)<2.27?'电梯':'连接厅')+' · '+fl+'F',x>0?9:10]
  }
  if(y>3.8&&z>=23.53&&z<stepZ&&a>=24.62&&a<36.7&&roomAt(x,z)<0){
    return [(x>0?'东南':'西南')+'花坛前厅 · '+(Math.round(y/4.05)+1)+'F',-1]
  }
  if(y>3.95&&z>=37.3&&z<40&&a<26.42)return ['进德楼 · '+(Math.round(y/4.05)+1)+'F 连廊',2]
  if(y>3.9&&a>=18.5&&a<49.8&&z>-22.06&&z<28.06){
    let i=roomAt(x,z),fl=Math.round(y/4.05)+1
    if(i>=0||a>26||z>7.34)return [(x>0?'致知楼':'修业楼')+' · '+(i>=0?((x>0?'东 ':'西 ')+(100*fl+i+1)+(fl>=2&&fl<=6?' '+classPlate(x>0?1:-1,fl,i).label:'')):fl+'F '+(a>35.72||a<32.54?'教室短廊':'公共走廊')),i>=0?(x>0?4:3):-1]
  }
  if(y<3.91&&a>36.6&&a<43&&z>-22&&z<-19.87)return [(x>0?'东北':'西北')+' · 首层斜梯',-1]
  if(a>=31&&a<45&&z>-22&&z<28)return [(x>0?'致知楼':'修业楼')+' · 架空层',-1]
  if(x>=62.85&&x<=81.1&&z>=-97.1&&z<=-71.9)return ['气排球场',-1]
  const hall=diningArea(x,z)
  if(hall)return ['师生食堂 · '+hall,13]
  if(z< -62.72&&z> -69.04&&x>18.9&&x<38.66)return [x>30.4?'校友廊 · 往田径场':'田径场 · 南侧闸门',7]
  if(Math.hypot(x-45.4,z+76.28)<7.45)return ['校友廊',-1]
  if(x>=61&&x<=69&&z>=-59.82&&z< -52.36)return ['文艺小广场 · 音控室',-1]
  if(x>=62&&x<91.55&&z>=-62.98&&z< -40.5)return [Math.hypot(x-79.6,z+41.6)<5.65?'文艺小广场 · 音乐角':'文艺小广场',-1]
  if(x>96.45&&x<116.48&&z> -58&&z< -39.85)return ['聚芳园',-1]
  if(x>60&&x<91.55&&z>=-40.5&&z< -23)return ['文艺小广场 · 亭边小径',-1]
  if(x>=81&&x<=91.55&&z>=-102&&z<=-67)return ['食堂西侧 · 球场边',13]
  if(x>=29&&x<91.55&&z>=-69&&z< -60)return [x<56?'东阶梯教室 · 北门外':'文艺小广场 · 北侧校道',-1]
  if(z<-60&&x<91){
    const [u,v]=fieldPoint(x,z)
    if(u>63.14&&u<66.67&&v>20.36&&v<39.68)return ['田径场 · 看台后小路',7]
    if(onRearStair(u,Math.abs(v)))return [v>0?'田径场 · 看台南后梯':'田径场 · 看台北后梯',7]
    if(Math.abs(v)<stand.half&&u>=stand.stair&&u<stand.back){
      if(u<stand.front&&Math.abs(v)>=stand.landing&&Math.abs(v)<=stand.start)return ['田径场 · 看台楼梯',7]
      if(u>=stand.front)return [y<2.63?'田径场 · 看台架空层':'田径场 · 主看台',7]
    }
    if(z< -220&&x>75)return ['北门',-1]
    if(x>51&&u>67)return ['北门校道',-1]
    return ['田径运动场',7]
  }
  if(z>92&&x<-32&&z<115)return ['室外球场',8]
  if(x<-49&&x>-74&&z<-17&&z>-48)return ['体育馆 · 入口广场',-1]
  if(x<-55&&z<0)return ['体育馆旁',-1]
  if(x<-67&&z>=35)return ['德政楼旁',-1]
  if(x>90&&z<-47)return [z<-99?'北区':'师生食堂',-1]
  if(x>=98&&x<=182){
    const north=z< -17.5,v=north?z+33:-2-z,u=Math.abs(x-140)
    if(v> -5.87&&v<6.84){
      const j=Math.round((y-.069)/3.3)+1
      if(north&&j===1&&x>178.24&&x<181.2&&v<4.55)return ['自华园 · 北楼1F · 自习室',11]
      const room=u>2.245&&u<38.165&&v<4.55
      const area=room?(v< -3.16?'阳台':(j===1&&north&&Math.abs(x-108.57)<2.22?'宿舍样间':'宿舍')):
        u<2.245&&v<4.55?'楼梯':'走廊'
      return ['自华园 · '+(north?'北楼':'南楼')+j+'F · '+area,room?19:11]
    }
  }
  if(x>90&&z<40)return ['自华园',11]
  if(x>82&&z>=40)return ['游泳馆旁',-1]
  if(a<28.1&&z<-44.91&&z>-58.65){
    let f=Math.round(y/4.05)+1,lab=a>10.54
    let stairs=(z<-55.2&&a>1.65||z<-50.18&&a>6.36)&&a<9.4
    return ['格物楼 · '+f+'F '+(lab?(x>0?'东':'西')+(a<19.24?'一':'二')+(f===5?'生物实验室':'化学实验室'):stairs?'折梯':'中厅'),lab&&f!==5?16:5]
  }
  if(z<-31&&a<53)return ['格物楼前',-1]
  if(a<32&&z>37.25&&z<51)return ['进德楼 · 首层穿堂',2]
  if(a<25&&z>91)return ['石牌校区正门',1]
  if(a<42&&z>51)return ['进德广场',-1]
  if(a<26&&z>-32&&z<=37.25)return [a<2&&Math.abs(z)<12?'状元桥':'聚清园',0]
  return [x>0?'东校道':'西校道',-1]
}
export function drawMap(canvas,p,yaw,collected,big=false){
  const g=canvas.getContext('2d'),W=canvas.width,H=canvas.height
  g.resetTransform();g.clearRect(0,0,W,H)
  let scale=W/(big?464:128),u=W*.5-scale*(big?0:p.x),v=H*.5-scale*(big?-35:p.z)
  g.translate(u,v);g.scale(scale,scale)
  const rect=(x,z,w,h,col,ang=0,r=0)=>{
    g.save();g.translate(x,z);g.rotate(-ang);g.fillStyle=col;g.beginPath();g.roundRect(-w/2,-h/2,w,h,r);g.fill();g.restore()
  }
  let disk=(x,z,r,c)=>rect(x,z,r*2,r*2,c,0,r)
  const paper='#f9f6e8',roof='#829e99',dark='#315657',green='#a4c587'
  rect(0,0,1200,1200,'#e3e4d4')
  g.beginPath();for(let [x,z] of boundary)g.lineTo(x,z);g.closePath();g.fillStyle='#c5dabc';g.fill()
  const path=(points,width,color)=>{
    g.beginPath();for(const [x,z] of points)g.lineTo(x,z)
    g.lineWidth=width;g.strokeStyle=color;g.stroke()
  }
  path([campusPoint(-73,-135),campusPoint(-73,135),[-183,22],[-240,149]],26,'#b0afaa')
  path(northRoad,7.02,paper);path(northRoad,5.3,'#bab7a9')
  path(westRoad,6,paper)
  path(scienceWalk,6,paper)
  rect(0,6,99,108,paper);rect(0,83,27,67,paper)
  for(let s of [-1,1]){
    rect(s*55,25,10,135,paper);if(s>0)rect(95,15,82,8,paper);rect(0,87,195,10,paper)
    rect(0,-36,113,11,paper);rect(s*34.1,3,3.22,50,roof,0,.48)
    for(let i=0;i<5;i++){
      const [X,Z]=roomPoint(s,i,0,-1.865)
      rect(X,Z,9.5,7.85,roof,-s*pi/2-yawDelta(s,i),.37)
      let A=bays[i]
      for(const dt of [1.47,9.3])rect(s*(i===4?31:37.6),along(A,dt)+3,5.01,1.24,roof)
    }
    rect(s*34.9,33.5,17.3,12.8,roof,0,1.2);rect(s*39.33,39.57,5.75,6,roof,0,.6)
    rect(s*34,-28,17,12,roof,0,1);for(let t of [-1,1]){rect(s*11,t*24,14,13,green);rect(s*21,t*11,6,15,green)}
  }
  rect(77.73,33,33.46,32,green,0,.4)
  g.strokeStyle=paper;g.lineWidth=1.9;g.beginPath();g.moveTo(44,31.5);g.bezierCurveTo(59,32,68,29.7,94.6,30);g.moveTo(64,31);g.bezierCurveTo(69,25,76,14,71.8,17);g.moveTo(64,31);g.bezierCurveTo(73,43,85,43,90,30);g.moveTo(71.6,27);g.bezierCurveTo(80,26,84,18,91,30);g.moveTo(76.8,30);g.bezierCurveTo(78,40,76,42,70,50);g.stroke()
  disk(85.65,41,3.9,paper);disk(72.37,34.95,2.6,paper);rect(94.67,30,13.07,6.96,paper);rect(98.1,30,6.37,6.85,'#c19d8b')
  rect(98,-71,37,10,paper)
  rect(77.25,-52.2,28.5,21.2,'#d9cbb9')
  disk(79.6,-41.6,5.1,'#6198b3')
  rect(65.8,-57.6,4.9,3.1,roof,-.18,.86)
  rect(70,-29.14,5.55,5.55,'#b8795d')
  path([[56,-34],[94,-34]],3.72,paper)
  rect(106.58,-49.05,19.93,16.9,green,0,.6)
  path([[94,-45],[117.3,-45]],3.7,paper)
  disk(45.4,-76.28,7.2,paper);disk(45.4,-76.28,6.2,'#b59a83');disk(45.4,-76.28,4.3,green)
  rect(107.25,-99,19.2,5,paper)
  rect(106,-103,31,3.5,green)
  rect(86,-85,8,33,paper)
  rect(91,-89.6,8,6.6,paper)
  rect(121,-96,9.3,10,roof)
  rect(130,-44.1,27,9,paper)
  for(let s of [-1,1]){
    rect(s*33.5,-51,4.04,27,paper)
    for(let t of [-1,1])for(let j=0;j<3;j++)rect(s*33.5,-51+t*(10.21+j*.48),3.8,.22,'#a49084')
  }
  rect(-84.5,33.5,58,11,paper)
  for(const z of [14.5,49.6])rect(-67.5,z,13,z<30?25:21,green)
  for(const x of [-60.75,-51.26]){
    rect(x,14.3,.94,25.52,green);rect(x,60,.94,42.54,green)
    for(let i=0;i<9;i++)rect(x,3+i*2.77,.5,2.49,'#486d72')
  }
  rect(-56.28,33.3,27.35,9.05,'#acc5c9',0,.44)
  for(let i=0;i<9;i++)rect(-61.41+i*1.29,33.3,.12,9,'#698087')
  rect(-53.04,91.76,12.6,1.2,'#984f3e')
  for(let x of [-52.02,-55.07,-58.72])disk(x,82.66,.56,'#b07849')
  for(let i=0;i<7;i++)rect(-68-i,33.3,.34,9,'#afa896')
  for(const [a,b,c,d] of eastRoof)rect((a+b)/2,(c+d)/2,b-a,d-c,'#a3c1c0')
  for(const z of [-19.65,-18.45,-16.55,-15.35])rect(104.6,z,1.69,.43,'#745855')
  rect(128.616,-17.5,.65,6,'#674d4d')
  disk(118.3,-17.5,3.24,'#b2806e')
  rect(-94,51,20,24,green)
  rect(-94,50,8.8,6.5,'#528c89');rect(-94,50,3.26,3.26,paper);rect(-97,50,2.8,1.74,paper)
  rect(-79,49.5,10,21,roof)
  g.beginPath()
  for(const [x,z] of [[-74,60],[-91,77],[-124,77],[-124,49],[-104,49],[-104,62],[-89,62],[-84,57],[-84,59]])g.lineTo(x,z)
  g.closePath();g.fillStyle=roof;g.fill()
  rect(-84.2,28,4.4,1.86,paper)
  rect(-79,39,4.2,1.86,paper)
  for(let [x,z,a,d,theta=0] of [[-94,15,38,26],[-84,-42,38,70,-.34],[0,-50,60,16],[-39,-51,21,20],[39,-51,21,20],[0,44,64,13],[142.8,-70,52,42],[107.25,-86.325,18.5,20.05],[94,-97,8,8],[93.325,-81.5,9.35,9.2],[108,-61.4,6,6.3],[140,-33,84,12],[140,-2,84,12],[138.5,30,75,14],[156,67,80,34],[125,-123,40,36],[105.5,-205,26.6,13],[136.1,-205,26.6,13],[105.5,-177,26.6,13],[136.1,-177,26.6,13]])rect(x,z,a,d,roof,theta,1.5)
  for(let x of [-113,-81,-49]){rect(x,102,30.5,19,'#cf8f74');rect(x,102,26,15,'#81b8ac')}
  g.save();g.translate(4,-140);g.rotate(fieldAngle)
  rect(0,0,91,175,'#c56853',0,45.5)
  for(let j=0;j<=laneCount;j++){
    const r=kerb+j*laneWidth
    g.strokeStyle='#eebaa2';g.lineWidth=.22;g.beginPath();g.roundRect(-r,-42-r,2*r,84+2*r,r);g.stroke()
  }
  rect(47.92,-4,8,114,'#ba5d47')
  rect(44.85,-4,1.72,114,'#507b66')
  rect(0,0,70,106,green)
  rect(0,0,66,100,paper);rect(0,0,65,99,'#84b879')
  rect(0,0,66,.65,paper);disk(0,0,9,paper);disk(0,0,8,'#84b879')
  for(const s of [-1,1]){
    rect(0,s*41.75,40,16.5,paper);rect(0,s*41.75,39,15.5,'#84b879')
    rect(0,s*50.65,7.54,1.63,paper)
    rect(50.56,s*14.5,2.25,7.8,paper)
  }
  path(northFence,1.04,'#556c61')
  rect(57.48,0,11.55,80,'#348062')
  for(const v of stand.aisles)rect(57.44,v,11.5,1.35,paper)
  path([[64.83,40.9],[65.13,21.61],[66.82,18.5],[66.82,15.95],[70.14,7]],1.847,paper)
  path([[64.38,-15.9],[74,-16.5]],2.14,paper)
  rect(59,0,16.8,31.6,'#c46348')
  for(const s of [-1,1]){
    rect(64.3,17.8*s,2.56,5.17,'#9e9b8b')
    for(let j=0;j<=6;j++)rect(64.3,(16.63+j*.415)*s,2.4,.202,paper)
  }
  g.restore()
  path([[19,-65.91],[41.42,-65.91]],5.77,paper)
  rect(27.59,-62.95,.764,3.714,dark,.076)
  rect(27.14,-68.86,.766,.71,dark)
  rect(72,-84.5,18.33,25.3,'#265e51')
  rect(72,-84.5,17.4,24.4,'#58a69f')
  for(const z of [-90.5,-78.5]){
    rect(72,z,12,6,paper);rect(72,z,11.42,5.46,'#76b7d7')
    for(const dx of [-2,0,2])rect(72+dx,z,dx?.23:.5,6,dx?paper:'#295566')
  }
  rect(81,-81.5,1.28,2.94,paper)
  for(const s of [-1,1])path([[13*s,0],[18*s,0],[19*s,-1.5*s],[20*s,1.6*s],[21*s,-1.5*s],[23*s,1.5*s],[25*s,0],[32*s,0]],.81,'#4c938d')
  disk(0,0,15.5,'#b8b2a1')
  g.fillStyle='#5b9996';g.beginPath();g.arc(0,0,14.5,pi,2*pi);g.fill()
  disk(0,0,11.2,paper);disk(0,0,8.48,'#747671');disk(0,0,7.56,'#548e89')
  for(let i=0;i<12;i++)disk(13.29*Math.sin((i+.5)*pi/6),13.29*Math.cos((i+.5)*pi/6),.8,'#e2dbcb')
  rect(0,0,3.82,28,paper)
  g.textAlign='center';g.textBaseline='middle'
  function label(str,x,z,col,size){
    g.font='bold '+size+'px "Microsoft YaHei",sans-serif';g.fillStyle=col;g.fillText(str,x,z)
  }
  if(big){
    for(let [t,x,z] of [['师生食堂',141,-75],['游泳馆',156,67],['学生宿舍',140,-33],['学生宿舍',140,-2],['奥翔楼',151,30],['北区',119,-124]])label(t,x,z,'#fbfaf4',6.4)
    label('文艺小广场',78.9,-51.5,dark,4.34);label('聚芳园',106.7,-50,dark,3.64)
    label('校友廊',45.4,-76.28,dark,3.32)
    label('气排球',72,-84.5,'#fffdf9',4.13);label('小卖部',93.32,-81.5,'#fffdf9',3.09)
    label('北门',84,-221,dark,6.5);label('西门',-99,-101,dark,6.5)
    g.save();g.translate(...campusPoint(-73,2));g.rotate(fieldAngle-pi/2)
    label('五 山 路',0,0,dark,7.4);g.restore()
    g.save();g.translate(...campusPoint(59,0));g.rotate(fieldAngle-pi/2)
    label('看 台',0,0,'#fff5eb',6.1);g.restore()
    label('N',-192,-187,dark,9);label('▲',-192,-199,dark,10)
  }
  sites.forEach(([name,info,x,z,a,fl,X,Z],i)=>{
    const size=big?7.75:3.3,done=collected.has(i)
    disk(X,Z,size+1,'#ffffff');disk(X,Z,size,done?'#197566':'#c57436')
    if(big)label(i+1,X,Z,'#fff',9.2)
    else if(done)label('✓',X,Z,'#fff',4.5)
    else disk(X,Z,1.12,'#fff')
    if(!big&&(i<7||i>=24)&&Math.hypot(X-p.x,Z-p.z)<55){
      g.font='bold 7.8px "Microsoft YaHei"';g.lineWidth=1.47;g.strokeStyle=paper;g.strokeText(name,X,Z+8.35)
      label(name,X,Z+8.35,dark,7.8)
    }
  })
  for(let s of [-1,1]){
    let x=35*s,z=-28
    rect(x,z,12,10,dark,0,2)
    for(let i=0;i<4;i++)rect(x-3.2+i*2.08,z+2-i*.7,2,1.5+i*1.4,paper)
    if(big)label(s>0?'东北楼梯':'西北楼梯',s*62,-27,dark,6)
  }
  g.save();g.translate(p.x,p.z);g.rotate(yaw)
  if(big)g.scale(.86,.86)
  g.fillStyle='#16587229';g.beginPath();g.moveTo(0,0);g.arc(0,0,20,-2.17,-.97);g.closePath();g.fill()
  g.fillStyle='#0b4c74';g.strokeStyle='#fff';g.lineWidth=1.36;g.beginPath();g.moveTo(0,-8);g.lineTo(5.4,6);g.lineTo(0,4);g.lineTo(-5.4,6);g.closePath();g.fill();g.stroke();g.restore()
  if(!big){disk(p.x,p.z-54,7.5,dark);label('N',p.x,p.z-54,'#fff',8.5)}
  return (mx,my)=>sites.findIndex(([, , , , , ,X,Z])=>Math.hypot((mx-u)/scale-X,(my-v)/scale-Z)<13)
}
