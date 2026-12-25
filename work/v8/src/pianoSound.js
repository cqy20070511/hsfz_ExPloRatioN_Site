import {clips} from './pianoSamples.js'

// One recording every minor third. Each chromatic neighbour moves by at most
// one semitone, so attacks, sympathetic strings and decays keep their character.
export function pianoSound(report){
  let ctx,master,volume=.72,pedal=false
  const samples=[],playing=new Set()
  function prepare(){
    try{
      if(!ctx){
        ctx=new (window.AudioContext||window.webkitAudioContext)({latencyHint:'interactive'})
        const compressor=ctx.createDynamicsCompressor()
        compressor.threshold.value=-12
        compressor.ratio.value=5
        compressor.attack.value=.003
        compressor.release.value=.18
        master=ctx.createGain()
        master.gain.value=volume
        master.connect(compressor).connect(ctx.destination)
        for(const clip of clips){
          const bytes=Uint8Array.from(atob(clip),c=>c.charCodeAt(0))
          samples.push(ctx.decodeAudioData(bytes.buffer).then(buffer=>{
            const pcm=buffer.getChannelData(0)
            let start=0
            while(start<pcm.length&&Math.abs(pcm[start])<.003)start++
            return {buffer,offset:Math.max(0,Math.min(.16,start/buffer.sampleRate-.002))}
          }).catch(()=>null))
        }
      }
      if(ctx.state!=='running')ctx.resume().catch(()=>report('请轻点琴键启用声音'))
      return true
    }catch{report('浏览器未能开启声音');return false}
  }
  function damp(v,fast=false){
    if(v.done)return
    v.done=true
    playing.delete(v)
    if(!v.source)return
    const t=ctx.currentTime
    v.gain.gain.setTargetAtTime(0,t,fast?.012:.063)
    v.source.stop(t+(fast?.08:.46))
  }
  // A small decaying harmonic bank keeps the keyboard usable on browsers
  // without MP3 decoding. The default sound is the embedded acoustic piano.
  function fallback(key,gain){
    const f=440*2**((key-21)/12),t=ctx.currentTime
    const partials=[1,.44,.21,.1,.045].map((a,k)=>{
      const o=ctx.createOscillator(),g=ctx.createGain()
      o.frequency.value=f*(k+1)*Math.sqrt(1+.00014*k*k)
      g.gain.setValueAtTime(0,t)
      g.gain.linearRampToValueAtTime(.19*a,t+.004)
      g.gain.exponentialRampToValueAtTime(.00001,t+8/(1+k*.58))
      o.connect(g).connect(gain);o.start(t);o.stop(t+8)
      return o
    })
    return {stop:when=>partials.forEach(o=>o.stop(when))}
  }
  function play(key,strength=1){
    if(!prepare())return
    for(const old of playing)if(old.key===key)damp(old,true)
    if(playing.size>=32)damp(playing.values().next().value,true)
    const v={key,held:true,done:false}
    playing.add(v)
    const index=Math.round(key/3)
    samples[index].then(clip=>{
      if(v.done)return
      const gain=v.gain=ctx.createGain()
      gain.gain.value=strength
      gain.connect(master)
      if(clip){
        const source=v.source=ctx.createBufferSource()
        source.buffer=clip.buffer
        source.playbackRate.value=2**((key-3*index)/12)
        source.connect(gain)
        source.onended=()=>playing.delete(v)
        source.start(0,clip.offset)
      }else v.source=fallback(key,gain)
      if(!v.held&&!pedal)damp(v)
    })
  }
  function lift(key){
    for(const v of playing)if(v.key===key){
      v.held=false
      if(!pedal&&v.source)damp(v)
    }
  }
  function sustain(on){
    pedal=on
    if(!on)for(const v of playing)if(!v.held&&v.source)damp(v)
  }
  return {prepare,play,lift,sustain,
    volume(value){volume=value;if(master)master.gain.setTargetAtTime(volume,ctx.currentTime,.015)},
    clear(){pedal=false;for(const v of playing)damp(v,true)}
  }
}
