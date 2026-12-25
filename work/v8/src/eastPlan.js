// Ground-level covered rectangles in campus coordinates. Geometry, map,
// location labels and rain all use the same eaves. +X east, +Z south.
export const eastRoof=[
  // west, east, north, south, name
  [43.34,91.55,-20.35,-14.65,'东楼连廊'],
  [91.55,96.45,-20.35,-14.65,'自华园 · 连廊路口'],
  [96.45,110.1,-25.98,-9.02,'自华园 · 门厅'],
  [91.55,96.45,-67.68,-20.35,'食堂连廊'],
  [91.55,103.56,-72.32,-67.68,'师生食堂 · 门廊'],
  [91.55,96.45,-14.65,22.51,'奥翔楼连廊'],
  [91.55,95.45,22.51,32.7,'奥翔楼 · 西门']
]
export const eastMask=eastRoof.map(([a,b,c,d])=>
  'inside(p,vec2('+[(a+b)/2,(c+d)/2].map(n=>n.toFixed(3))+'),vec2('+[(b-a)/2,(d-c)/2].map(n=>n.toFixed(3))+'))'
).join(' || ')
