import {W,H,colors} from './whiteboardArt.js'

export const storageKey='juqing-east403-v1'
export const maxFileBytes=2*1024*1024
const maxOps=5000,maxCoords=300000
const tooLarge=data=>data.length>maxFileBytes||new TextEncoder().encode(data).length>maxFileBytes
export const limits={pen:[2,22],erase:[12,150],text:[18,100]}
export const maxLines=5
export const maxLetters=160
export function encode(ops){return JSON.stringify({board:'E403',version:1,ops})}

// Treat imported copies and local storage identically. Only drawing data can
// enter a document. Limit both the serialized size and the cost of replaying it.
export function decode(source){
  if(typeof source!=='string'||tooLarge(source))throw Error('白板副本过大')
  const doc=JSON.parse(source)
  const check=valid=>{if(!valid)throw Error('无法识别这份东 403 白板副本')}
  check(doc?.board==='E403'&&doc.version===1&&Array.isArray(doc.ops)&&doc.ops.length<=maxOps)
  let budget=maxCoords
  const coord=(v,n)=>Number.isInteger(v)&&v>=0&&v<=n
  return doc.ops.map((op,index)=>{
    if(!index&&op?.kind==='blank')return {kind:'blank'}
    check(typeof op?.kind==='string'&&Object.hasOwn(limits,op.kind))
    const {kind,size,color,text,x,y,points}=op
    const [min,max]=limits[kind]
    check(Number.isInteger(size)&&size>=min&&size<=max)
    if(kind!=='erase')check(colors.includes(color))
    if(kind==='text'){
      check(coord(x,W)&&coord(y,H)&&typeof text==='string'&&text.trim()&&text.length<=maxLetters&&text.split('\n').length<=maxLines)
      return {kind,size,color,text,x,y,clean:op.clean===true}
    }
    check(Array.isArray(points)&&points.length>=2&&points.length%2===0)
    budget-=points.length
    check(budget>=0&&points.every((v,i)=>coord(v,i%2?H:W)))
    return kind==='erase'?{kind,size,points}:{kind,size,color,points}
  })
}

// Snapshot just the operation list. Already committed labels and point arrays
// are immutable, so even a long undo history never duplicates canvas bitmaps.
export function boardDocument(render,report){
  let ops=[],past=[],future=[]
  function save(data=encode(ops)){
    try{
      if(!ops.length)localStorage.removeItem(storageKey)
      else localStorage.setItem(storageKey,data)
      report(ops.length?'已保存到本机':'原始板面')
    }catch{report('未能保存，请导出副本',true)}
  }
  function load(){
    try{
      const data=localStorage.getItem(storageKey)
      if(data){
        ops=decode(data)
        render(ops)
      }
      report(ops.length?'已保存到本机':'原始板面')
    }catch{report('未能读取本机记录',true)}
  }
  function move(to,from){
    if(!from.length)return
    to.push(ops);ops=from.pop();render(ops);save()
  }
  function commit(next){
    const data=encode(next)
    if(next.length>maxOps||tooLarge(data)||next.reduce((n,a)=>n+(a.points?.length||0),0)>maxCoords){
      render(ops)
      report('白板已满，这次修改未保存',true)
      return false
    }
    past.push(ops)
    if(past.length>60)past.shift()
    ops=next;future=[]
    render(ops);save(data)
    return true
  }
  return {load,commit,undo:()=>move(future,past),redo:()=>move(past,future),
    get ops(){return ops},get canUndo(){return !!past.length},get canRedo(){return !!future.length}}
}
