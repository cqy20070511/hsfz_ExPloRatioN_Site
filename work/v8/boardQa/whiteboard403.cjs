const assert=require('node:assert/strict')
const {readFileSync}=require('node:fs')
const {resolve}=require('node:path')
const {pathToFileURL}=require('node:url')
const {chromium}=require('playwright-core')
const url=pathToFileURL(resolve(__dirname,'../../../outputs/校园复原版/聚清漫游.html')).href
const storageKey='juqing-east403-v1'

async function check(browser,mobile){
  const page=await browser.newPage({offline:true,hasTouch:mobile,isMobile:mobile,
    viewport:mobile?{width:844,height:390}:{width:1366,height:768}})
  const errors=[]
  page.on('pageerror',e=>errors.push(e.message))
  page.on('request',r=>{if(/^https?:/.test(r.url()))errors.push(r.url())})
  page.setDefaultTimeout(20000)
  const click=selector=>page.locator(selector)[mobile?'tap':'click']()
  const press=key=>page.keyboard.press(key)
  const doAction=key=>click('#board403 [data-action="'+key+'"]')
  const tool=key=>click('#board403 button[data-tool="'+key+'"]')
  const data=()=>page.evaluate(key=>JSON.parse(localStorage.getItem(key))?.ops||[],storageKey)
  const pixel=(x,y)=>page.evaluate(([x,y])=>Array.from(document.querySelector('#board403 canvas').getContext('2d').getImageData(x,y,1,1).data),[x,y])
  const point=async(x,y)=>{
    const r=await page.locator('#board403 canvas').boundingBox()
    return [r.x+x*r.width/1500,r.y+y*r.height/1240]
  }
  const tapAt=async(x,y)=>{
    const at=await point(x,y)
    if(mobile)await page.touchscreen.tap(...at)
    else await page.mouse.click(...at)
  }
  const open=async()=>{
    if(mobile)await click('#enter')
    else await press('e')
    await page.waitForSelector('#board403[open]')
  }
  const ready=()=>page.waitForFunction(()=>document.getElementById('cover').hidden,undefined,{timeout:90000})
  await page.goto(url+(mobile?'#board=E403':'#test'),{timeout:90000})
  await ready()
  if(!mobile){
    const result=await page.evaluate(()=>{
      const {views,interaction,p,mv,roomPoint,pos,face}=dev
      const i=views.findIndex(([name])=>name==='东 403 · 娱乐白板')
      const targets=[]
      for(const side of [-1,1])for(let floor=2;floor<=6;floor++)for(let bay=0;bay<5;bay++){
        const [x,z]=roomPoint(side,bay,-side*3.56,-3.71)
        face(-side*Math.PI/6,-.142)
        pos(x,(floor-1)*4.05+.14,z)
        if(interaction.current?.type==='whiteboard')targets.push([side,floor,bay])
      }
      dev.visit(i)
      const free=mv.fits(p.x,p.y,p.z)
      const here=interaction.current?.type
      face(Math.PI-Math.PI/6);interaction.refresh()
      const away=interaction.current?.type
      dev.visit(i)
      return {number:i+1,free,here,away,targets}
    })
    assert.equal(result.number,321)
    assert.deepEqual(result.targets,[[1,4,2]])
    assert(result.free&&result.here==='whiteboard'&&result.away!=='whiteboard')
    await press('x')
    assert.notEqual(await page.evaluate(()=>dev.interaction.current.type),'whiteboard')
    await press('p')
    await page.locator('#findView').fill('东403')
    await click('#visits button:visible')
  }
  assert.match(await page.locator('#name').textContent(),/东 403 高三13班/)
  assert.match(await page.locator('#enter').textContent(),/娱乐白板/)
  await open()
  const ink=await page.evaluate(()=>{
    const c=document.querySelector('#board403 canvas').getContext('2d')
    const {data}=c.getImageData(680,500,200,200)
    for(let k=0;k<data.length;k+=4)if(data[k]<48)return [680+k/4%200,500+Math.floor(k/800)]
  })
  const dark=await pixel(...ink)
  await tool('erase');await tapAt(...ink)
  assert((await pixel(...ink))[0]>130,'The eraser must remove original handwriting')
  await doAction('undo')
  assert.deepEqual(await pixel(...ink),dark)
  await doAction('redo')
  assert.equal((await data())[0].kind,'erase')
  await doAction('blank');await click('#wbConfirm [data-dismiss]')
  assert.equal((await data())[0].kind,'erase')
  await doAction('blank');await click('#wbConfirm .wbPrimary')
  assert.equal((await data())[0].kind,'blank')
  await doAction('undo')
  await tool('pen');await click('#board403 aside [aria-label="红色"]')
  if(mobile){
    // Starting a pinch in pen mode must cancel the initial dot.
    const touch=await page.context().newCDPSession(page)
    const [x,y]=await point(750,620)
    const gesture=(type,...offsets)=>touch.send('Input.dispatchTouchEvent',{
      type,touchPoints:offsets.map((dx,id)=>({id,x:x+dx,y}))
    })
    const snapshot=await data(),sample=await pixel(750,620)
    await gesture('touchStart',0)
    await gesture('touchCancel')
    assert.deepEqual(await pixel(750,620),sample)
    await gesture('touchStart',-40,40)
    await gesture('touchMove',-80,80)
    await gesture('touchEnd')
    assert.equal(await page.locator('#board403 [data-action=fit]').innerText(),'200%')
    assert.deepEqual(await data(),snapshot)
    await doAction('fit')
    await touch.detach()
  }
  await doAction('in')
  if(mobile)await tapAt(750,620)
  else{
    await page.mouse.move(...await point(563,620));await page.mouse.down()
    await page.mouse.move(...await point(930,620),{steps:15});await page.mouse.up()
  }
  const [red,green]=await pixel(750,620)
  assert(red>green+60,'Stroke did not follow zoomed coordinates')
  await doAction('fit')
  const before=await data()
  assert.equal(before.length,2)
  await tool('text');await tapAt(310,280)
  const text=page.locator('#wbText textarea')
  await text.fill('高三13班 · WASD')
  await click('#wbText [type=submit]')
  await tapAt(337,306)
  assert.equal(await text.inputValue(),'高三13班 · WASD')
  await text.fill('东 403，毕业快乐！')
  await click('#wbText [type=submit]')
  assert.equal((await data()).at(-1).text,'东 403，毕业快乐！')
  if(!mobile){
    await page.mouse.move(...await point(335,307));await page.mouse.down()
    await page.mouse.move(...await point(571,508),{steps:4});await page.mouse.up()
    assert((await data()).at(-1).x>500)
    await press('Control+z');assert((await data()).at(-1).x<350)
    await press('Control+y');assert((await data()).at(-1).x>500)
  }
  await doAction('done')
  await page.waitForSelector('#board403[open]',{state:'hidden'})
  if(!mobile)assert(await page.evaluate(()=>dev.w.whiteboard403.material.map.version>1))
  const expected=await data()
  await page.evaluate(()=>location.hash='#p=321')
  await page.reload({timeout:90000});await ready()
  const viewport=page.viewportSize()
  if(mobile)await page.touchscreen.tap(viewport.width*.56,viewport.height*.46)
  else await page.mouse.click(viewport.width*.56,viewport.height*.46)
  await page.waitForSelector('#board403[open]')
  assert.deepEqual(await data(),expected)
  assert.deepEqual((await pixel(750,620)).slice(0,2),[red,green])
  if(mobile){
    await page.setViewportSize({width:390,height:844})
    await tool('pen')
    assert(await page.evaluate(()=>{const a=document.querySelector('#board403 aside');return a.scrollWidth===a.clientWidth}))
  }
  await doAction('files')
  const [download]=await Promise.all([page.waitForEvent('download'),doAction('export')])
  const contents=readFileSync(await download.path())
  assert.deepEqual(JSON.parse(contents).ops,expected)
  await doAction('image')
  await page.waitForFunction(()=>document.querySelector('#wbPhoto img').naturalWidth===1500)
  await click('#wbPhoto [data-dismiss]')
  await doAction('reset');await click('#wbConfirm .wbPrimary')
  assert.deepEqual(await data(),[])
  assert.deepEqual(await pixel(...ink),dark)
  await doAction('files')
  const upload=buffer=>page.locator('#wbFiles input').setInputFiles({name:'board.json',mimeType:'application/json',buffer})
  await upload(Buffer.from('{"board":"E403","version":1,"ops":[{"kind":"text","text":"bad"}]}'))
  await page.waitForSelector('#wbFiles [role=alert]:visible')
  assert.deepEqual(await data(),[])
  await upload(contents);await click('#wbConfirm .wbPrimary')
  assert.deepEqual(await data(),expected)
  await press('Escape')
  await page.waitForSelector('#board403[open]',{state:'hidden'})
  assert.deepEqual(errors,[])
  await page.close()
  console.log(mobile?'Touch':'Desktop','E403 editing, restore, persistence and import/export PASS')
}
;(async()=>{
  const browser=await chromium.launch({channel:'chrome',args:['--enable-unsafe-swiftshader']})
  try{await check(browser,false);await check(browser,true)}finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1})
