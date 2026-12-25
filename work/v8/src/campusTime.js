export const secondsPerMinute=5,day=1440
export const wrap=m=>(m%day+day)%day
export const stamp=m=>[Math.floor(wrap(m)/60),Math.floor(wrap(m)%60)].map(n=>('0'+n).slice(-2)).join(':')
export function describe(value){
  const m=wrap(value)
  return m<320?'深夜':m<390?'拂晓':m<510?'清晨':m<690?'上午':m<810?'正午':m<1010?'午后':m<1090?'傍晚':m<1140?'黄昏':m<1320?'夜晚':'深夜'
}
