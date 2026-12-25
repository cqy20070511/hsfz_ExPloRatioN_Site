// 石牌校区普通教学日。华南师大附中办公室 2025-02-13
// https://www.hsfz.net.cn/list_61/3414.html
export const secondsPerMinute=5,day=1440
export const wrap=m=>(m%day+day)%day
export const stamp=m=>[Math.floor(wrap(m)/60),Math.floor(wrap(m)%60)].map(n=>('0'+n).slice(-2)).join(':')
const minute=t=>Number(t.slice(0,2))*60+Number(t.slice(3))
const periods=[
 ['00:00','晚休','sleep'],
 ['06:30','起床','morning'],['06:50','早操','morning'],['07:10','早餐','morning'],['07:30','晨读前','morning'],
 ['07:35','晨读','lesson'],['07:55','晨读后','break','07:58'],
 ['08:00','第一节','lesson'],['08:40','课间','break','08:48'],
 ['08:50','第二节','lesson'],['09:30','课间','break','09:38'],
 ['09:40','第三节','lesson'],['10:20','课间操','break','10:43'],['10:40','课间','break','10:43'],
 ['10:45','第四节','lesson'],['11:25','课间','break','11:33'],
 ['11:35','第五节','lesson'],['12:15','午餐','lunch'],['13:00','回寝','lunch'],
 ['13:10','午休','sleep'],['14:10','午休结束','back','14:25'],
 ['14:30','第六节','lesson'],['15:10','课间','break','15:18'],
 ['15:20','第七节','lesson'],['16:00','眼保健操','eyes'],['16:05','课间','break','16:13'],
 ['16:15','第八节','lesson'],['17:15','体锻与晚餐','dinner'],['18:15','晚餐','dinner'],
 ['18:40','晚自习前','dinner','18:58'],['19:00','第一节晚自习','lesson'],
 ['20:25','眼保健操','eyes'],['20:30','晚间体锻','break','20:48'],['20:45','课间','break','20:48'],
 ['20:50','第二节晚自习','lesson'],['22:00','晚自习结束 · 回寝','night'],['22:30','晚休','sleep']
]
export const schedule=periods.map(([t,name,kind,ready],i)=>{
  let first=i,last=i
  while(periods[first-1]?.[2]===kind)first--
  while(periods[last+1]?.[2]===kind)last++
  return {name,kind,start:minute(t),next:periods[i+1]?minute(periods[i+1][0]):day,
    ready:ready?minute(ready):Infinity,from:minute(periods[first][0]),until:periods[last+1]?minute(periods[last+1][0]):day}
})
export function at(m){
  for(let i=schedule.length-1;i>=0;i--)if(m>=schedule[i].start)return schedule[i]
  return schedule[0]
}
export function describe(m){
  const p=at(m)
  return m>=p.ready?'预备铃 · 返班':p.name
}
export function bell(m){
  const p=at(m)
  if(m===p.ready)return ['预备铃 · 请返回教室',1]
  if(m!==p.start||!m)return null
  if(p.kind==='lesson')return [p.name+' · 上课铃',2]
  if(at(m-1).kind==='lesson')return ['下课铃 · '+p.name,0]
  if([390,790,850,1350].includes(m))return [p.name,1]
  return null
}
