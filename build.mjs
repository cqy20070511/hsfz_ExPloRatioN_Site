import {cpSync,mkdirSync,readFileSync,writeFileSync} from 'node:fs'
import {createHash} from 'node:crypto'
import {relative} from 'node:path'
import assert from 'node:assert/strict'

// Split the same self-contained game that the repository's index.html opens.
// Keep the hosted loader's progress, retries and multiplayer opt-in.
const game=readFileSync('outputs/校园复原版/聚清漫游.html','utf8')
const page=readFileSync('public/index.html','utf8')
const start=game.lastIndexOf('<script>'),end=game.lastIndexOf('</script>')
const loader=page.slice(page.lastIndexOf('<script>'))
const manifest=/files=\[[^\]\n]+\]/,total=/const total=\d+/
assert(start>=0&&end>start&&manifest.test(loader)&&total.test(loader),'Missing game or loader')
assert(loader.includes('window.campusSessionEnabled=false'),'Missing multiplayer flag')
const code=Buffer.from(game.slice(start+'<script>'.length,end))
const files=[],chunkSize=3600000
cpSync('public','dist',{recursive:true,filter:src=>!['game','index.html'].includes(relative('public',src))})
mkdirSync('dist/game',{recursive:true})
for(let offset=0;offset<code.length;offset+=chunkSize){
  const chunk=code.subarray(offset,offset+chunkSize)
  const file=createHash('sha256').update(chunk).digest('hex').slice(0,20)+'.bin'
  writeFileSync('dist/game/'+file,chunk)
  files.push(file)
}
const hosted=loader.replace(manifest,'files='+JSON.stringify(files))
  .replace(total,'const total='+code.length)
  .replace('window.campusSessionEnabled=false','window.campusSessionEnabled=true')
writeFileSync('dist/index.html',game.slice(0,start)+hosted)
console.log('Site',files.length,'chunks,',code.length,'bytes')
