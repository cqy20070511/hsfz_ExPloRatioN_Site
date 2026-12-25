// BV1DK411D7dL, 00:27 shows the open frame below the trough, in front of
// the last two notice boards. Tap and dispenser details follow school photo 303.
export function sinkRow(w){
  const steel='#b1bfbd', bright='#dce4de', shade='#687a80'
  const b=(x,y,z,d,h,t,c,m='metal')=>w.box(x,y,z,d,h,t,c,0,m)
  const tube=(x,y,z,X,Y,Z,r,c=steel)=>w.beam(x,y,z,X,Y,Z,r,c,8,'metal')
  // Local +z faces the walkway. The front lip stays behind the planter line.
  w.at(-5.46,28.2,Math.PI/2,()=>{
    const length=6.96, end=length/2
    b(0,.031,-.235,7.12,.059,.944,'#89847b','granite')
    w.hit(0,1.179,.403,7.12,2.246,1.004)

    // Three spans share an open tubular stand and a common waste pipe.
    tube(-end,.278,.197,end,.278,.197,.048,'#91968e')
    for(const z of [.173,.81]){
      b(0,.586,z,length,.052,.043,shade)
      b(0,.548,z,length,.011,.047,bright)
      for(let j=0;j<=6;j++){
        const x=(j-3)*1.142
        tube(x,.083,z,x,.61,z,.021)
        w.cyl(x,.078,z,.038,.042,.032,shade,8,'metal')
        if(z>.5)b(x,.564,.492,.045,.05,.676,steel)
      }
    }
    // Keep the basin hollow. A low rear ledge carries the taps and soap.
    b(0,.621,.493,length,.033,.786,'#869894','brushed')
    b(0,.795,.143,length,.376,.079,steel,'brushed')
    b(0,.975,.151,length,.033,.143,bright)
    b(0,.724,.851,length,.252,.038,steel,'brushed')
    b(0,.844,.85,length+.028,.026,.08,bright)
    for(const s of [-1,1])b(s*end,.725,.498,.027,.255,.743,steel,'brushed')
    for(const x of [-2.32,0,2.32]){
      tube(x,.28,.196,x,.353,.477,.044)
      tube(x,.353,.477,x,.613,.477,.044)
      w.cyl(x,.638,.477,.068,.065,.009,bright,16,'metal')
      w.cyl(x,.645,.477,.048,.048,.007,'#243238',16)
    }

    // Short horizontal wall taps, downturned nozzles and flat lever handles.
    for(let i=0;i<12;i++){
      const x=(i-5.5)*.57
      tube(x,.906,.176,x,.906,.205,.039,shade)
      tube(x,.906,.204,x,.906,.337,.021,bright)
      tube(x,.891,.335,x,.954,.335,.026)
      tube(x,.906,.331,x,.904,.377,.019,bright)
      tube(x,.905,.375,x,.88,.405,.018,bright)
      tube(x,.884,.403,x,.859,.405,.017,steel)
      w.tilt(x,.962,.37,.031,.015,.103,0xcbd7d3,-.12,0,'metal')
    }
    for(const x of [-2.85,-1.14,1.14,2.85]){
      const z=.155
      w.cyl(x,1.059,z,.047,.049,.137,'#7ec8ce',12,'食堂 · 透明玻璃')
      w.cyl(x,1.036,z,.044,.043,.089,'#91d3d3',12)
      w.cyl(x,1.061,z,.049,.05,.034,'#d2f0ee',12)
      w.cyl(x,1.14,z,.021,.047,.03,'#afe2df',12)
      w.cyl(x,1.17,z,.014,.019,.042,'#faf9ef',8)
      b(x,1.191,z+.023,.027,.013,.076,'#fcf9ec')
    }
    b(0,.067,.996,length,.009,.128,'#444c4d')
    for(let j=-52;j<=52;j++)b(j*.066,.074,.996,.033,.008,.126,steel)
  })
}
