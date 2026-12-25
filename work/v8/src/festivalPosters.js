// The four 384 × 576 panels share one texture and the hall's existing UVs.
export function sportsPosters(c){
  const ink='#13234a', white='#fffafa', shadow='#c1d3ec', skin='#f1aa8d'
  function path(d,color,width=0){
    const p=new Path2D(d)
    if(width){c.strokeStyle=color;c.lineWidth=width;c.stroke(p)}
    else {c.fillStyle=color;c.fill(p)}
  }
  function oval(x,y,rx,ry,color,a=0){
    c.beginPath();c.ellipse(x,y,rx,ry,a,0,Math.PI*2);c.fillStyle=color;c.fill()
  }
  function panel(i,top,bottom,draw){
    c.save();c.translate(i*384,0)
    c.beginPath();c.rect(0,0,384,576);c.clip()
    c.lineCap='round';c.lineJoin='round'
    const bg=c.createLinearGradient(0,0,0,576)
    bg.addColorStop(0,top);bg.addColorStop(1,bottom)
    c.fillStyle=bg;c.fillRect(0,0,384,576)
    draw()
    c.restore()
  }
  function vertical(x,y,first,second,en,size){
    c.save();c.translate(x,y);c.textAlign='center';c.textBaseline='middle'
    c.font='900 '+size+'px "Microsoft YaHei", "Noto Sans CJK SC", sans-serif'
    c.lineWidth=4;c.strokeStyle='#ffffffbf';c.fillStyle=ink
    const step=size*1.09
    for(const [i,ch] of [...first+second].entries()){
      const Y=i*step+(i>=first.length?step*.56:0)
      c.strokeText(ch,0,Y);c.fillText(ch,0,Y)
    }
    c.translate(-size*.89,-size*.45);c.rotate(Math.PI/2)
    c.font='bold 13px Arial, sans-serif';c.textAlign='left'
    c.fillText(en,0,0,(first.length+second.length+.4)*step)
    c.restore()
  }

  // A low lunge meeting a high parry.
  panel(0,'#f6543c','#ff895b',()=>{
    vertical(77,86,'进取','创新','ENTERPRISE  AND  INNOVATION',50)
    path('M-6 524L390 506M-8 538L390 518','#ffd5b2',2)
    path('M184 318L337 269 M248 319L136 286',white,2.2)
    path('M79 432L31 486L11 500L17 507L44 503L101 452L130 461L125 491L135 501L154 496L141 485L154 450Q152 435 105 429Z',shadow)
    path('M78 429L102 377L61 378L34 393L21 392L44 375L98 360L125 349L171 337L195 319L202 327L174 351L143 364L111 422L150 438L152 453L92 444L38 489L29 485Z',white)
    oval(132,335,16,20,white,.58);oval(143,338,7,12,shadow,.64)
    oval(199,322,5,11,white,.98)
    path('M300 384L259 403L228 486L210 496L210 502L239 502L276 424L315 409L336 496L357 501L357 493L349 484L345 414L319 378Z',shadow)
    path('M296 371L283 321L253 331L235 319L237 312L256 314L281 298L307 286L335 288L345 254L343 242L351 239L355 257L349 301L313 309L323 372L343 413L346 468L335 463L317 422L302 397L265 422L242 469L232 464L251 405Z',white)
    oval(287,273,16,20,white,-.44);oval(277,277,7,12,shadow,-.52)
    oval(238,316,5,11,white,-.3)
  })

  // Freestyle recovery, with a dark cap and goggles above the waterline.
  panel(1,'#1689da','#62c8ef',()=>{
    path('M-5 357Q95 325 194 373T397 382L396 576H-5Z','#46ade6')
    path('M-12 372Q76 343 184 383T390 391M-8 420Q126 376 248 421T397 426','#a2e8fa',4)
    path('M-15 265Q76 265 172 297L228 331L192 367Q101 349-12 324Z',shadow)
    path('M-21 302Q81 279 139 286L105 176Q97 133 130 123Q150 118 173 164L229 280L292 308L284 359L193 370Q80 339-22 341Z',white)
    path('M138 291L110 190Q149 246 172 292L221 324L174 313Z','#cce5f3')
    path('M177 274L65 302L41 315L25 315L42 300L81 275L158 250Z',white)
    oval(287,336,43,60,white,-.87)
    path('M244 296Q291 259 338 306Q364 340 338 369L302 319Z',ink)
    path('M260 333L278 314L320 357L291 375L270 366Z',ink)
    oval(293,350,11,16,'#83d8ff',-.73)
    path('M282 395L326 384L368 392L391 384V444L241 442Z','#4fbcea')
    path('M52 364L130 358L177 374L215 358L253 383L279 375L311 394L361 376M111 393L160 385L209 395L258 391M250 423L352 409',white,5)
    for(let j=0;j<14;j++)oval(113+18*j,355+27*Math.sin(j*5),2+j%4,4+j%4,'#e7fbff',.71)
    vertical(75,299,'团结','拼搏','UNITY  AND  DEDICATION',49)
  })

  // Still rings, with the legs held forward in an L-sit.
  panel(2,'#ffd43a','#ffec94',()=>{
    vertical(333,88,'坚持','奋进','PERSEVERANCE  AND  PROGRESS',46)
    path('M120 -2V374M247 -2V374','#815646',5)
    path('M120 245V370M247 245V370',ink,9)
    for(const x of [120,247]){
      oval(x,398,18,30,'#a75e40');oval(x,398,12,23,'#ffe077')
    }
    path('M149 224Q132 230 132 264L109 386Q104 405 122 402L130 390L142 320L164 259L199 267L215 329L236 391Q241 406 251 398L253 383L232 316L221 243L201 218Z',skin)
    path('M155 435L195 428L198 361L216 256L198 219L160 216L148 249L154 330Z','#167968')
    path('M156 220L166 201L190 198L204 220Q181 270 156 220Z',skin)
    path('M150 220L163 261L181 278L199 222M154 355Q183 361 200 355',white,7)
    oval(174,181,25,33,skin,-.26)
    path('M149 191Q131 151 155 146Q186 128 201 159L195 194L184 166L144 166Z',ink)
    path('M154 195L166 198L168 194M153 181L158 181M172 178L177 178',ink,2)
    path('M196 361Q219 433 183 448L138 435L44 292L38 270L54 278L98 314L149 371Z',shadow)
    path('M189 367Q215 418 177 431L132 409L52 289L57 275L79 288L151 360Z',white)
    path('M53 289L41 272L46 262L58 270L79 288L66 307Z','#586990')
    path('M76 299L139 397L169 419M56 319L128 421','#8da7cd',3)
  })

  panel(3,'#e6f6ff','#65d063',()=>{
    path('M0 375L381 254V573H0Z','#a9e881')
    path('M-5 541L391 386M68 586L394 453M225 580L391 520','#f2ffe1',6)
    for(let i=0;i<20;i++)oval(132+(i*107)%272,246+92*Math.sin(i*1.67),8,26,'#53ad7055',.49)
    function runner(x,y,scale,jersey,shorts){
      c.save();c.translate(x,y);c.scale(scale,scale)
      path('M0 175L30 239L-17 270M25 174L-9 228L12 316',skin,20)
      path('M-23 259L-39 287L-32 291L-8 271ZM2 316L5 331L39 329L29 319Z',ink)
      path('M-11 127L47 129L45 192L20 198L12 178L8 202L-23 194Z',shorts)
      path('M-2 57L-41 113L-77 92M41 62L65 107L90 61',skin,14)
      path('M-2 48L31 43L55 65L43 80L44 145L-15 142L-1 84L-20 76Z',jersey)
      path('M6 44L13 59L30 41M-5 114L42 102',white,5)
      oval(19,24,17,24,skin)
      path('M2 33Q-9-2 17-4Q36-6 40 13L12 12Z',ink)
      c.restore()
    }
    runner(290,155,.91,'#1473b1','#234b7e')
    runner(180,140,1.14,'#ec4748','#effbff')
    vertical(65,55,'生命不止','运动不息','LIFE  IN  MOTION',46)
  })
}
