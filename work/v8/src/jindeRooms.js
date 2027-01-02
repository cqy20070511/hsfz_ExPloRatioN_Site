import * as T from 'three'

// Local Z increases toward the forecourt; north corridor entry is at Z=-4.246.
// Floors 2-6 halve the south recess (2.2 m -> 1.1 m), giving 9.7 m room depth
// centered at Z=+0.55. Floors 2F and 5F share the 20 + 12 + 12 + 20 m layout.
const P = Math.PI
const white = '#fbf8ef', steel = '#b6c3c3', ink = '#274050', oak = '#dbb882', trim = '#467a78', slate = '#414a50'
const files = ['#356895', '#8b3437', '#91b7bf', '#36725f', '#f4e0ac', '#36475e']

const Z_NORTH = -4.246
const Z_SOUTH = 5.337
const Z_MID = 0.55
const ROOM_DEPTH = 9.70
const hexCache = new Map()

// Shared regular hexagon prism with flat edges along +/-Z (edge normals at k * PI/3)
// and soft top/bottom bevel rings so table rims catch highlights cleanly.
function hexTopGeo(radius, height, bevel = 0.008) {
  const key = [radius, height, bevel].join(':')
  if (hexCache.has(key)) return hexCache.get(key)
  const h = height * 0.5
  const rIn = radius - bevel
  const rings = [
    [-h, rIn, -1, 0],
    [-h + bevel, radius, -0.32, 0.947],
    [h - bevel, radius, 0.32, 0.947],
    [h, rIn, 1, 0],
  ]
  const p = [], n = [], u = [], ix = []
  for (const [yy, rr, ny, nr] of rings) {
    for (let k = 0; k < 6; k++) {
      const a = (k + 0.5) * P / 3
      const sx = Math.sin(a), cz = Math.cos(a)
      p.push(sx * rr, yy, cz * rr)
      n.push(sx * nr, ny, cz * nr)
      u.push(0.5 + sx * rr * 0.5, 0.5 + cz * rr * 0.5)
    }
  }
  const botCenter = p.length / 3
  p.push(0, -h, 0); n.push(0, -1, 0); u.push(0.5, 0.5)
  const topCenter = p.length / 3
  p.push(0, h, 0); n.push(0, 1, 0); u.push(0.5, 0.5)
  for (let k = 0; k < 6; k++) {
    const j = (k + 1) % 6
    // Bottom cap (-Y outward)
    ix.push(botCenter, j, k)
    // Side & bevel bands (outward CCW)
    for (let r = 0; r < 3; r++) {
      const a = r * 6
      const b = (r + 1) * 6
      ix.push(a + k, a + j, b + k, a + j, b + j, b + k)
    }
    // Top cap (+Y outward)
    ix.push(topCenter, 18 + k, 18 + j)
  }
  const g = new T.BufferGeometry()
  g.setAttribute('position', new T.Float32BufferAttribute(p, 3))
  g.setAttribute('normal', new T.Float32BufferAttribute(n, 3))
  g.setAttribute('uv', new T.Float32BufferAttribute(u, 2))
  g.setIndex(ix)
  g.userData.alongZ = false
  hexCache.set(key, g)
  return g
}

function makeHelpers(w, Y) {
  return {
    b: (x, y, z, W, H, D, c, m = 'plain', a = 0) => w.box(x, Y + y, z, W, H, D, c, a, m),
    h: (x, y, z, W, H, D, a = 0, cam = true) => w.hit(x, Y + y, z, W, H, D, a, cam),
    t: (x, y, z, r, H, c, n = 10, m = 'plain') => w.cyl(x, y + Y, z, r, r, H, c, n, m),
    label: (s, x, y, z, W, H, c = white, bg = 'transparent', a = 0) => w.sign(s, x, Y + y, z, W, H, c, bg, a),
    rod: (x, y, z, X, U, Z, r, c, m = 'plain') => w.beam(x, Y + y, z, X, Y + U, Z, r, c, 6, m),
    clear: (x, y, z, W, H, c, m = 'jindeGlass') => w.box(x, Y + y, z, W, H, 0.012, c, 0, m),
    plant: (x, z) => {
      w.cyl(x, Y + 0.256, z, 0.229, 0.17, 0.456, '#91614a')
      w.cyl(x, Y + 0.487, z, 0.217, 0.217, 0.03, '#534439', 10)
      for (let j = 0; j < 8; j++) {
        const a = 2.4 * j, X = x + 0.201 * Math.sin(a), Z = z + 0.193 * Math.cos(a), y = 0.814 + 0.088 * j
        w.beam(x, Y + 0.47, z, X, Y + y, Z, 0.012, '#6a7850', 6)
        w.bush(X, y + Y, Z, 0.218, 0.109, 0.163, j % 2 ? '#497947' : '#70905a')
      }
      w.hit(x, Y + 0.436, z, 0.427, 0.732, 0.427)
    },
  }
}

function roomShell(w, Y, W, isEastmost, floorCol) {
  const { b, h, clear } = makeHelpers(w, Y)
  const halfW = W * 0.5

  // Terrazzo floor slab and floor collision covering expanded 9.7 m depth.
  b(0, 0.025, Z_MID, W - 0.04, 0.02, ROOM_DEPTH - 0.04, floorCol, 'terrazzo')
  h(0, -0.1, Z_MID, W, 0.24, ROOM_DEPTH + 0.02)

  // Continuous suspended ceiling with 1 m grid and luminaire array.
  b(0, 3.645, Z_MID, W - 0.24, 0.162, ROOM_DEPTH - 0.05, '#f2f2ea')
  for (let i = -Math.floor(halfW) + 1; i <= Math.floor(halfW) - 1; i++) {
    b(i, 3.561, Z_MID, 0.012, 0.008, ROOM_DEPTH - 0.14, '#c9cdcd')
  }
  for (let z = -3.45; z <= 4.55 + 0.01; z += 1.0) {
    b(0, 3.56, z, W - 0.1, 0.008, 0.012, '#c9cdcd')
  }
  const lampXs = W === 20 ? [-7.5, -4.5, -1.5, 1.5, 4.5, 7.5] : [-4.5, -1.5, 1.5, 4.5]
  for (const x of lampXs) {
    for (const z of [-2.5, Z_MID, 3.6]) {
      b(x, 3.533, z, 1.66, 0.064, 0.62, steel)
      b(x, 3.499, z, 1.58, 0.011, 0.56, '#fff9e4', 'light')
    }
  }

  // Side partition walls (west wall always, east wall only on eastmost office to avoid overlap).
  for (const s of [-1, 1]) {
    if (s < 0 || isEastmost) {
      b(s * (halfW - 0.069), 1.94, Z_MID, 0.138, 3.875, ROOM_DEPTH + 0.03, white, 'tiles')
      h(s * (halfW - 0.069), 1.94, Z_MID, 0.158, 3.875, ROOM_DEPTH + 0.03)
    }
    b(s * (halfW - 0.158), 0.106, Z_MID, 0.045, 0.17, ROOM_DEPTH - 0.22, slate)
    const acX = s * (halfW - (W === 20 ? 2.2 : 1.9))
    b(acX, 3.54, -1.2, 0.92, 0.068, 0.92, '#aeb5b2')
    b(acX, 3.5, -1.2, 0.771, 0.052, 0.771, '#757f80')
    b(acX, 3.461, -1.2, 0.674, 0.031, 0.674, white)
  }

  // South exterior window wall aligned with the 4 m orange structural columns.
  h(0, 1.91, Z_SOUTH, W, 3.8, 0.18)
  b(0, 3.434, Z_SOUTH, W - 0.09, 0.838, 0.176, white, 'tiles')
  b(0, 0.447, Z_SOUTH, W - 0.04, 0.871, 0.18, '#efece2', 'tiles')
  const bays = W === 20 ? [-8, -4, 0, 4, 8] : [-4, 0, 4]
  for (const x of bays) {
    clear(x, 1.943, Z_SOUTH + 0.026, 3.71, 2.142, '#90bdd2', 'jindeGlass')
    b(x, 0.882, Z_SOUTH - 0.017, 3.88, 0.082, 0.354, '#ddd5c7', 'granite')
    for (const i of [-1.5, -0.5, 0.5, 1.5]) {
      b(x + i * 1.214, 1.918, Z_SOUTH + 0.01, 0.062, 2.22, 0.123, ink, 'jindeFrame')
    }
    for (const y of [0.945, 2.542, 3.016]) {
      b(x, y, Z_SOUTH, 3.73, 0.062, 0.141, ink, 'jindeFrame')
    }
    for (const d of [-1, 1]) {
      b(x + d * 1.944, 1.919, Z_SOUTH - 0.003, 0.163, 2.231, 0.18, white, 'tiles')
      for (let j = 0; j < 4; j++) {
        b(x + d * (1.781 - 0.094 * j), 1.93, Z_SOUTH - 0.218 + 0.038 * (j % 2), 0.118, 2.57, 0.096, j % 2 ? '#a1b8cb' : '#879eb3')
      }
    }
    b(x, 3.208, Z_SOUTH - 0.2, 3.917, 0.138, 0.23, '#dee2df')
  }
}

// Unified 2F/5F corridor partition:
//   0.00..0.80 m solid dado wall, 0.80..2.40 m glazing, 2.40..3.65 m continuous header wall.
//   0.80 m solid piers separate each doorway frame from the glass window band.
function corridorWall(w, Y, W) {
  const { b, h, rod, clear } = makeHelpers(w, Y)
  const halfW = W * 0.5
  const doorX = W === 20 ? 7.55 : 4.65
  const doorHalf = 0.80
  const doorIn = doorX - doorHalf
  const doorOut = doorX + doorHalf
  const pierW = 0.80
  const winHalf = doorIn - pierW
  const winW = winHalf * 2
  const paneCount = W === 20 ? 8 : 4
  const paneW = winW / paneCount
  const stubW = halfW - doorOut
  const glassMat = 'jindeGlass'
  const glassCol = '#94c4d4'

  // Continuous upper wall across the entire room width (y = 2.40..3.65 m).
  b(0, 3.025, Z_NORTH, W - 0.02, 1.25, 0.165, '#f2f1e7', 'tiles')

  // Outer wall stubs and 0.80 m piers beside the glass band (y = 0..2.40 m).
  for (const s of [-1, 1]) {
    const stubCx = s * (halfW - stubW * 0.5)
    b(stubCx, 1.20, Z_NORTH, stubW, 2.40, 0.165, '#f2f1e7', 'tiles')
    b(stubCx, 0.095, Z_NORTH + 0.095, stubW, 0.17, 0.032, slate)
    h(stubCx, 1.83, Z_NORTH, stubW, 3.64, 0.165)

    const pierCx = s * (winHalf + pierW * 0.5)
    b(pierCx, 1.20, Z_NORTH, pierW, 2.40, 0.165, '#f2f1e7', 'tiles')
    b(pierCx, 0.095, Z_NORTH + 0.095, pierW, 0.17, 0.032, slate)
  }

  // Lower solid dado wall under the window band (y = 0..0.80 m) + granite sill.
  b(0, 0.40, Z_NORTH, winW, 0.80, 0.165, '#f2f1e7', 'tiles')
  b(0, 0.095, Z_NORTH + 0.095, winW, 0.17, 0.032, slate)
  b(0, 0.785, Z_NORTH, winW + 0.04, 0.04, 0.24, '#ddd5c7', 'granite')

  // Single solid full-height collider spanning both 0.80 m piers and the entire glass band.
  h(0, 1.83, Z_NORTH, doorIn * 2, 3.64, 0.165)

  // Window frame (jindeFrame stays in CampusShell so thin mullions never vanish at distance).
  b(0, 0.8225, Z_NORTH, winW, 0.045, 0.11, ink, 'jindeFrame')
  b(0, 2.3775, Z_NORTH, winW, 0.045, 0.11, ink, 'jindeFrame')
  for (let i = 0; i <= paneCount; i++) {
    b(-winHalf + i * paneW, 1.60, Z_NORTH, 0.045, 1.60, 0.11, ink, 'jindeFrame')
  }
  for (let i = 0; i < paneCount; i++) {
    clear(-winHalf + (i + 0.5) * paneW, 1.60, Z_NORTH, paneW - 0.042, 1.515, glassCol, glassMat)
  }

  // Two open doorways with headers aligned flush to the 2.40 m window top.
  for (const s of [-1, 1]) {
    const x = s * doorX
    b(x, 2.40, Z_NORTH, 1.60, 0.08, 0.21, ink, 'jindeFrame')
    for (const d of [-1, 1]) {
      b(x + d * 0.755, 1.20, Z_NORTH, 0.09, 2.40, 0.21, ink, 'jindeFrame')
    }
    b(x, 0.024, Z_NORTH, 1.44, 0.017, 0.31, steel, 'brushed')
    const q = x + s * 0.697
    b(q, 0.52, -3.536, 0.08, 1.00, 1.36, '#915c39', 'oak')
    for (const z of [-4.17, -2.90]) {
      b(q, 1.68, z, 0.08, 1.34, 0.10, '#945e3c', 'oak')
    }
    b(q, 2.32, -3.536, 0.08, 0.10, 1.36, '#865436')
    b(q, 1.64, -3.536, 0.016, 1.26, 1.18, '#aacdd7', 'jindeGlass')
    rod(q - 0.109, 0.98, -3.029, q + 0.109, 0.98, -3.029, 0.032, steel)
    h(q, 1.19, -3.536, 0.09, 2.38, 1.36)
  }
}

function officeDeskIsland(w, Y, gx, gz, islandIdx) {
  const { b, h, t, rod } = makeHelpers(w, Y)
  w.at(gx, gz, P * 0.5, () => {
    for (const c of [-1, 0, 1]) {
      const X = c * 1.108
      b(X, 0.768, 0, 1.102, 0.064, 1.526, oak, 'oak')
      b(X, 0.733, 0, 1.099, 0.014, 1.521, '#977656')
      b(X + 0.535, 0.935, 0, 0.028, 0.396, 1.452, steel)
      if (c === -1) b(X - 0.535, 0.935, 0, 0.028, 0.396, 1.452, steel)
      b(X, 1.039, 0, 1.084, 0.488, 0.047, ['#72999c', '#809faa', '#72999c', '#7c9ea3'][islandIdx])
      b(X, 1.296, 0, 1.107, 0.031, 0.06, steel)
      h(X, 0.665, 0, 1.108, 1.27, 1.53)
      for (const d of [-1, 1]) {
        w.at(X, 0, d === 1 ? 0 : P, () => {
          const variation = (islandIdx * 7 + (c + 1) * 3 + (d > 0 ? 1 : 0) + Math.round(Y) + 18) % 6
          // 3-drawer pedestal + opposite-side PC tower box under desktop.
          b(-0.352, 0.427, 0.376, 0.324, 0.691, 0.676, '#d8d8d2')
          for (const v of [0.239, 0.47, 0.651]) {
            b(-0.352, v, 0.719, 0.316, 0.165, 0.025, white)
            b(-0.352, v + 0.038, 0.743, 0.111, 0.026, 0.029, steel)
          }
          b(0.48, 0.413, 0.375, 0.059, 0.708, 0.721, '#e0e0dc')
          b(0.355, 0.215, 0.34, 0.185, 0.41, 0.44, '#2d3439')
          b(0.355, 0.37, 0.562, 0.032, 0.012, 0.008, '#5eb890', 'light')
          // Monitor, keyboard, mouse, binders, stacked papers, mug, pen holder & desk calendar.
          b(-0.027, 0.816, 0.232, 0.242, 0.026, 0.197, slate)
          b(-0.024, 0.961, 0.195, 0.052, 0.292, 0.052, slate)
          b(-0.024, 1.103, 0.249, 0.534, 0.335, 0.037, '#263237')
          b(-0.024, 1.107, 0.271, 0.503, 0.298, 0.014, variation < 3 ? '#376285' : '#182635', 'glass')
          if (variation < 3) {
            b(-0.012, 1.106, 0.281, 0.307, 0.228, 0.006, '#d7e0e5')
            b(-0.012, 1.206, 0.286, 0.306, 0.026, 0.006, '#5a97b9')
            for (let i = 0; i < 4; i++) {
              b(-0.038, 1.153 - 0.033 * i, 0.286, 0.196, 0.009, 0.007, '#829da4')
            }
          }
          b(0.026, 0.818, 0.59, 0.389, 0.027, 0.149, slate)
          b(0.32, 0.814, 0.592, 0.067, 0.025, 0.101, slate)
          for (let i = 0; i < 3; i++) {
            const H = 0.233 + ((variation + i) % 3) * 0.042
            b(0.305 + 0.078 * i, 0.804 + H * 0.5, 0.202, 0.071, H, 0.241, files[(variation + i) % 6])
            b(0.305 + 0.078 * i, 0.931, 0.326, 0.054, 0.138, 0.009, white)
          }
          for (let i = 0; i < 2 + variation % 3; i++) {
            b(-0.356 + 0.005 * d * i, 0.816 + i * 0.032, 0.509, 0.248, 0.031, 0.287, files[5 - i], 'plain', 0.076 * i)
            b(-0.356 + 0.005 * d * i, 0.819 + i * 0.032, 0.51, 0.233, 0.022, 0.291, white, 'plain', 0.076 * i)
          }
          t(-0.389, 0.893, 0.169, 0.055, 0.18, files[variation], 8)
          t(-0.389, 0.982, 0.169, 0.058, 0.023, steel, 8)
          if (variation % 2 === 0) {
            t(-0.27, 0.856, 0.16, 0.036, 0.105, '#6a8e94', 8)
            for (let k = -1; k <= 1; k++) {
              rod(-0.27 + k * 0.012, 0.88, 0.16, -0.27 + k * 0.018, 0.96, 0.168, 0.006, ['#2b4a66', '#b83c3c', '#3c454a'][k + 1])
            }
          } else {
            b(0.24, 0.865, 0.43, 0.135, 0.12, 0.055, white, 'plain', -0.22)
            b(0.24, 0.895, 0.455, 0.118, 0.035, 0.008, '#9b3a3a', 'plain', -0.22)
          }
          // Rolling mesh chair facing desk (-Z in local frame).
          w.at(0, 1.177, 0, () => {
            h(0, 0.535, 0.025, 0.606, 1, 0.607)
            t(0, 0.293, 0, 0.051, 0.392, ink)
            for (let i = 0; i < 5; i++) {
              w.at(0, 0, 2 * P * i / 5, () => {
                rod(0, 0.173, 0, 0, 0.094, 0.269, 0.026, slate)
                t(0, 0.081, 0.269, 0.042, 0.083, ink, 6)
              })
            }
            b(0, 0.487, 0, 0.526, 0.113, 0.491, slate)
            b(0, 0.772, 0.249, 0.496, 0.543, 0.069, ink)
            b(0, 0.814, 0.251, 0.442, 0.384, 0.092, variation === 2 ? '#903d48' : '#435d69')
            for (const side of [-1, 1]) {
              b(side * 0.288, 0.574, 0.029, 0.035, 0.227, 0.038, slate)
              b(side * 0.288, 0.696, 0.055, 0.051, 0.042, 0.309, slate)
            }
            w.seat(0, Y + 0.543, 0, P, '办公椅')
          })
        })
      }
    }
  })
}

function fileCabinet(w, Y, x, z, rot) {
  const { b, h } = makeHelpers(w, Y)
  w.at(x, z, rot, () => {
    b(0, 1.102, 0, 1.119, 2.118, 0.52, '#d4d6d4')
    h(0, 1.102, 0, 1.119, 2.118, 0.52)
    for (const d of [-1, 1]) {
      b(d * 0.268, 0.484, 0.262, 0.517, 0.779, 0.036, '#f3f2e9')
      b(d * 0.268, 1.462, 0.273, 0.507, 1.089, 0.025, '#50707c', 'glass')
      b(d * 0.052, 0.655, 0.303, 0.029, 0.185, 0.028, ink)
      for (const y of [1.26, 1.625]) {
        b(d * 0.268, y, 0.299, 0.51, 0.023, 0.029, steel)
      }
    }
  })
}

function teacherOffice(w, Y, C, isEastmost) {
  const fl = Y < 6 ? '2' : '5'
  w.group('进德楼 · ' + fl + 'F · ' + (C > 0 ? '东侧' : '西侧') + '教师办公室')
  roomShell(w, Y, 20, isEastmost, '#e9e0d2')
  corridorWall(w, Y, 20)
  const { b, h, t, label, rod, plant } = makeHelpers(w, Y)

  // Four double-sided workstation islands (4 x 6 = 24 teacher seats).
  const islandXs = [-6.60, -2.20, 2.20, 6.60]
  for (let i = 0; i < islandXs.length; i++) {
    officeDeskIsland(w, Y, islandXs[i], Z_MID, i)
  }

  // Side walls hold tall cabinets and notice board; corridor frosted window stays fully clear.
  for (const cz of [-1.25, -0.05, 1.15, 2.35]) {
    fileCabinet(w, Y, -9.55, cz, P * 0.5)
  }
  for (const cz of [-2.25, 3.35]) {
    fileCabinet(w, Y, 9.55, cz, -P * 0.5)
  }

  // East wall teaching and notice board facing -X.
  w.at(9.50 - 3.545, Z_MID, P * 0.5, () => {
    b(0, 1.746, 3.545, 4.19, 1.574, 0.117, steel, 'metal')
    b(0.761, 1.746, 3.478, 2.592, 1.476, 0.036, '#1d423b')
    b(-1.334, 1.746, 3.478, 1.451, 1.476, 0.036, '#687f81')
    b(0.761, 1.024, 3.405, 2.634, 0.034, 0.182, steel, 'metal')
    h(0, 1.283, 3.539, 4.2, 2.525, 0.498)
    for (const s of [-1, 1]) {
      const x = s * 1.789
      b(x, 0.537, 3.54, 0.067, 0.924, 0.067, slate, 'metal')
      b(x, 0.131, 3.54, 0.068, 0.054, 0.56, slate, 'metal')
      for (const z of [3.308, 3.772]) t(x, 0.08, z, 0.044, 0.087, ink, 6)
      rod(x, 0.616, 3.541, x - s * 0.328, 0.991, 3.541, 0.018, steel)
    }
    label('本 周 工 作', 0.762, 2.275, 3.45, 1.178, 0.238, '#f7dea1', 'transparent', P)
    b(0.763, 2.115, 3.451, 2.251, 0.009, 0.011, '#e6ebdc')
    for (let i = 0; i < 3; i++) {
      const y = 1.925 - 0.306 * i
      label(['周 一', '周 三', '周 五'][i], 1.481, y, 3.45, 0.45, 0.177, '#c2ded6', 'transparent', P)
      label(['集 体 备 课', '公 开 课 研 讨', '教 学 反 思'][i], 0.507, y, 3.45, 1.156, 0.177, '#edf0e1', 'transparent', P)
    }
    for (let i = 0; i < 3; i++) {
      b(0.622 + i * 0.15, 1.052, 3.381, 0.098, 0.016, 0.017, [white, '#efb2ab', '#e2cd89'][i])
    }
    b(1.648, 1.069, 3.388, 0.143, 0.051, 0.075, '#c1a069')
    label('教 研 通 知', -1.335, 2.265, 3.45, 0.981, 0.189, white, 'transparent', P)
    for (let i = 0; i < 6; i++) {
      const x = -0.905 - i % 3 * 0.427, y = i < 3 ? 1.887 : 1.381
      b(x, y, 3.453, 0.352, 0.436, 0.017, i % 3 === 1 ? '#e6edcd' : white)
      b(x, y + 0.127, 3.441, 0.202, 0.03, 0.008, trim)
      for (let j = 0; j < 4; j++) {
        b(x, y + 0.044 - j * 0.051, 3.441, 0.256 - 0.022 * (j % 2), 0.012, 0.008, '#839393')
      }
      b(x, y + 0.205, 3.436, 0.036, 0.036, 0.022, i % 2 ? '#bd4940' : '#4c7aa5')
    }
  })

  // North outer wall stubs: water dispenser (west) and printer console (east), clear of glass.
  b(-9.15, 0.50, -3.72, 0.38, 0.98, 0.38, '#e8eceb')
  b(-9.15, 0.68, -3.52, 0.26, 0.22, 0.03, '#334d56')
  t(-9.15, 1.18, -3.72, 0.135, 0.38, '#8ec3d6', 12, 'jindeGlass')
  h(-9.15, 0.68, -3.72, 0.42, 1.36, 0.42)

  b(9.05, 0.42, -3.65, 1.30, 0.80, 0.64, oak, 'oak')
  h(9.05, 0.63, -3.65, 1.30, 1.24, 0.64)
  b(9.05, 1.05, -3.65, 0.86, 0.44, 0.54, white)
  b(9.05, 1.07, -3.37, 0.66, 0.13, 0.04, ink)
  b(9.05, 1.00, -3.30, 0.60, 0.02, 0.18, white)
  b(9.05, 1.30, -3.65, 0.90, 0.07, 0.56, slate)

  for (const s of [-1, 1]) {
    plant(s * 9.05, 4.35)
  }
}

function hexagonalDesk(w, Y, cx, cz, idx) {
  const { b, h, t } = makeHelpers(w, Y)
  const R = 0.72
  const rimGeo = hexTopGeo(R + 0.008, 0.032, 0.006)
  const topGeo = hexTopGeo(R, 0.036, 0.008)
  w.at(cx, cz, 0, () => {
    // Light-grey edge band under the rounded sky-blue hexagonal tabletop (#9DD9EE, top y=0.75).
    w.add(rimGeo, 0, Y + 0.726, 0, 1, 1, 1, '#cfd7db', 0, 'plain')
    w.add(topGeo, 0, Y + 0.732, 0, 1, 1, 1, '#9dd9ee', 0, 'plain')
    h(0, 0.38, 0, 1.32, 0.76, 1.24)
    // Six inset silver-grey steel legs + under-frame apron rails.
    for (let k = 0; k < 6; k++) {
      const a = (k + 0.5) * P / 3
      const lx = Math.sin(a) * R * 0.76
      const lz = Math.cos(a) * R * 0.76
      t(lx, 0.355, lz, 0.022, 0.70, '#b4bec2', 8, 'metal')
      t(lx, 0.015, lz, 0.028, 0.03, slate, 8)
      const aNext = (k + 1.5) * P / 3
      const nx = Math.sin(aNext) * R * 0.76
      const nz = Math.cos(aNext) * R * 0.76
      w.beam(lx, Y + 0.66, lz, nx, Y + 0.66, nz, 0.016, '#9ca8ad', 6, 'metal')
    }
    // Lightweight study props kept low so transparent corridor windows stay open.
    if (idx % 2 === 0) {
      b(-0.18, 0.765, 0.14, 0.30, 0.016, 0.22, '#2d3740', 'plain', 0.25)
      b(-0.20, 0.85, 0.04, 0.30, 0.18, 0.016, '#39454f', 'plain', 0.25)
      b(-0.20, 0.85, 0.052, 0.27, 0.15, 0.008, '#5389a6', 'light', 0.25)
    } else {
      b(0.16, 0.76, -0.10, 0.21, 0.014, 0.28, white, 'plain', -0.18)
      b(-0.12, 0.765, 0.20, 0.19, 0.024, 0.26, files[idx % files.length], 'plain', 0.32)
    }
    // Six compact armless chairs aligned with flat edge normals (k * PI/3), facing table center.
    const rChair = 0.86
    for (let k = 0; k < 6; k++) {
      const theta = k * P / 3
      const dx = Math.sin(theta) * rChair
      const dz = Math.cos(theta) * rChair
      w.at(dx, dz, theta + P, () => {
        for (const sx of [-0.155, 0.155]) {
          for (const sz of [-0.155, 0.155]) {
            t(sx, 0.215, sz, 0.014, 0.43, '#aeb8bc', 6, 'metal')
            t(sx, 0.01, sz, 0.018, 0.02, slate, 6)
          }
          w.beam(sx, Y + 0.44, -0.16, sx, Y + 0.78, -0.185, 0.014, '#aeb8bc', 6, 'metal')
        }
        b(0, 0.44, 0, 0.38, 0.042, 0.38, (k + idx) % 3 === 0 ? '#507d8e' : '#3d5866')
        b(0, 0.675, -0.18, 0.37, 0.25, 0.036, (k + idx) % 3 === 0 ? '#6294a6' : '#4a6a7a')
        h(0, 0.40, 0, 0.38, 0.80, 0.38, 0, false)
        w.seat(0, Y + 0.462, 0, 0, '讨论椅')
      })
    }
  })
}

function mathModelRoom(w, Y, roomIndex) {
  const roman = roomIndex === 1 ? 'Ⅰ' : 'Ⅱ'
  w.group('进德楼 · 2F · 数学建模室' + roman)
  roomShell(w, Y, 12, false, '#e4ecea')
  corridorWall(w, Y, 12)
  const { b, h, label, rod, plant } = makeHelpers(w, Y)

  // Both rooms share identical non-mirrored layout: teaching wall on West (-X).
  w.at(-5.80, 0.70, P * 0.5, () => {
    // Sliding green/white board backdrop.
    b(0, 1.72, 0.04, 5.40, 1.65, 0.11, steel, 'metal')
    b(-1.82, 1.72, 0.10, 1.70, 1.54, 0.025, '#1e4a41')
    b(1.82, 1.72, 0.10, 1.70, 1.54, 0.025, '#f0f2ea')
    for (const y of [0.90, 2.54]) b(0, y, 0.12, 5.44, 0.055, 0.15, steel, 'metal')

    // Centered 86-inch interactive AIO display (screen 1.90 x 1.07 m, center y = 1.65 m).
    b(0, 1.65, 0.13, 2.02, 1.19, 0.075, '#1a2228', 'metal')
    b(0, 1.65, 0.172, 1.90, 1.07, 0.02, '#163649', 'light')
    b(0, 2.08, 0.186, 1.90, 0.21, 0.008, '#235c6e', 'light')
    label('数学建模室' + roman, -0.50, 2.08, 0.194, 0.78, 0.125)
    label(roomIndex === 1 ? '函数拟合与优化' : '几何建模与分析', 0.45, 2.08, 0.194, 0.80, 0.105, '#ffe69a')
    b(0.86, 1.14, 0.182, 0.036, 0.014, 0.014, '#75d997', 'light')

    const line = (x, y, X, V, col = '#d5eee8') => rod(x, y, 0.192, X, V, 0.192, 0.009, col)
    if (roomIndex === 1) {
      // Axes, nonlinear curve fit, and scatter dots.
      line(-0.78, 1.24, 0.82, 1.24)
      line(-0.68, 1.20, -0.68, 1.90)
      const pts = [[-0.60, 1.30], [-0.30, 1.48], [0.00, 1.60], [0.30, 1.66], [0.60, 1.82]]
      for (let i = 0; i < pts.length - 1; i++) {
        line(pts[i][0], pts[i][1], pts[i + 1][0], pts[i + 1][1], '#ffbe56')
      }
      for (const [px, py] of [[-0.56, 1.34], [-0.28, 1.43], [0.04, 1.64], [0.34, 1.61], [0.58, 1.86]]) {
        rod(px, py, 0.188, px, py, 0.205, 0.024, '#8ee0f0')
      }
      label('y = a x² + b x + c', -0.05, 1.82, 0.196, 0.92, 0.11, '#fff4c6')
    } else {
      // Bar chart + hexagonal graph nodes.
      line(-0.80, 1.24, -0.05, 1.24)
      const barHs = [0.22, 0.42, 0.31, 0.52, 0.38]
      for (let i = 0; i < barHs.length; i++) {
        const bx = -0.72 + i * 0.145
        b(bx, 1.24 + barHs[i] * 0.5, 0.192, 0.095, barHs[i], 0.01, i % 2 ? '#7ad4ee' : '#ffbe56', 'light')
      }
      const cx = 0.44, cy = 1.56, gr = 0.24
      for (let k = 0; k < 6; k++) {
        const a0 = k * P / 3, a1 = (k + 1) * P / 3
        line(cx + Math.cos(a0) * gr, cy + Math.sin(a0) * gr, cx + Math.cos(a1) * gr, cy + Math.sin(a1) * gr, '#9dd9ee')
        rod(cx + Math.cos(a0) * gr, cy + Math.sin(a0) * gr, 0.188, cx + Math.cos(a0) * gr, cy + Math.sin(a0) * gr, 0.205, 0.022, '#ffe08a')
      }
      label('R² = 0.96', -0.44, 1.84, 0.196, 0.50, 0.10, '#fff4c6')
    }

    // Teacher podium (1.50 x 0.95 x 0.70 m).
    b(0, 0.45, 1.15, 1.44, 0.88, 0.64, '#d5dfdb')
    b(0, 0.92, 1.15, 1.50, 0.06, 0.70, oak, 'oak')
    b(0, 0.50, 1.48, 1.18, 0.48, 0.05, trim)
    h(0, 0.48, 1.15, 1.50, 0.96, 0.70)
    b(-0.36, 1.00, 1.14, 0.44, 0.04, 0.24, ink)
    b(-0.36, 1.18, 1.18, 0.48, 0.30, 0.036, '#242c30')
    b(0.32, 0.965, 1.16, 0.36, 0.025, 0.26, white, 'plain', 0.12)
  })

  // 3 x 2 sky-blue hexagonal discussion tables (non-mirrored, 6 tables x 6 seats = 36 seats).
  const tableXs = [-1.80, 1.15, 4.10]
  const tableZs = [-1.15, 2.55]
  let idx = 0
  for (const tz of tableZs) {
    for (const tx of tableXs) {
      hexagonalDesk(w, Y, tx, tz, idx++)
    }
  }

  // Slim display board on East wall (kept narrow to preserve rear aisle).
  b(5.78, 1.62, 0.70, 0.06, 1.38, 3.60, steel, 'metal')
  b(5.74, 1.62, 0.70, 0.025, 1.28, 3.48, '#e8efe9')
  h(5.78, 1.62, 0.70, 0.12, 1.42, 3.62)
  label('建模成果展示', 5.71, 2.04, 0.70, 1.35, 0.22, '#27575a', 'transparent', -P * 0.5)

  plant(-5.15, 4.35)
  plant(5.15, 4.35)
}

function physicsLab(w, Y, mechanics) {
  w.group('进德楼 · 5F · 物理实验室 · ' + (mechanics ? '力学' : '电学'))
  roomShell(w, Y, 12, false, '#c8d8d6')
  corridorWall(w, Y, 12)
  const { b, h, t, label, rod, clear } = makeHelpers(w, Y)
  const resin = '#164f44', edge = '#123e36', panel = '#d5dfdb', chalk = '#f2f0d7'

  // West teaching wall (preserves legacy view orientation facing Xiuye Building).
  w.at(-5.80, Z_MID, P * 0.5, () => {
    b(0, 1.923, 0.06, 5.90, 1.817, 0.132, steel, 'metal')
    b(0, 1.923, 0.135, 5.78, 1.731, 0.032, '#1a423c')
    for (const y of [1.073, 2.78]) b(0, y, 0.192, 5.90, 0.059, 0.167, steel, 'metal')
    for (const s of [-1, 1]) {
      b(s * 1.46, 1.923, 0.173, 0.052, 1.698, 0.076, steel, 'metal')
      b(s * 1.543, 1.923, 0.166, 0.044, 0.319, 0.046, '#152928')
      b(s * 2.95, 2.589, 0.109, 0.28, 0.497, 0.213, '#282c2b')
      b(s * 1.45, 3.106, 0.47, 2.90, 0.084, 0.16, white)
      b(s * 1.45, 3.061, 0.47, 2.80, 0.016, 0.089, '#fffceb', 'light')
      for (const x of [0.396, 2.55]) b(s * x, 3.328, 0.47, 0.019, 0.444, 0.022, steel)
    }
    b(-2.35, 1.132, 0.222, 0.206, 0.059, 0.094, '#836046')
    for (let j = 0; j < 3; j++) {
      b(1.85 + 0.127 * j, 1.114, 0.22, 0.092, 0.019, 0.019, [chalk, '#ec9d8d', '#fade93'][j])
    }
    label(mechanics ? 'T² = 4π² L / g' : 'U = I R', -2.18, 2.238, 0.159, 1.28, 0.24, chalk)
    label(mechanics ? 'g = 4π² L / T²' : 'P = U I', -2.18, 1.702, 0.159, 1.25, 0.22, '#ffe08a')
    label(mechanics ? '测量周期' : '伏安法', 2.18, 2.235, 0.159, 0.98, 0.22, chalk)
    label(mechanics ? 'T = t / n' : 'R = U / I', 2.18, 1.692, 0.159, 1.08, 0.23, '#c7e6ea')

    // Interactive AIO display.
    b(0, 1.928, 0.188, 2.66, 1.60, 0.101, '#172024', 'metal')
    b(0, 1.937, 0.248, 2.56, 1.48, 0.024, '#193d51', 'light')
    b(0, 2.53, 0.264, 2.56, 0.28, 0.008, '#266572', 'light')
    label('物理实验', -0.84, 2.532, 0.274, 0.68, 0.16)
    label(mechanics ? '力学' : '电学', 1.00, 2.532, 0.274, 0.32, 0.148)
    label(mechanics ? '单摆实验' : '测量电阻', -0.58, 1.966, 0.27, 1.18, 0.27, '#fff4c6')
    label(mechanics ? '摆长与周期' : '电压与电流', -0.58, 1.635, 0.27, 1.02, 0.172, '#b6e0dd')
    b(1.19, 1.16, 0.244, 0.044, 0.016, 0.015, '#75d997', 'light')
    const line = (x, y, X, V, col = '#d5eee8') => rod(x, y, 0.276, X, V, 0.276, 0.011, col)
    if (mechanics) {
      line(0.36, 2.24, 0.98, 2.24)
      for (const s of [-1, 0, 1]) {
        line(0.67, 2.24, 0.67 + s * 0.35, s ? 1.59 : 1.49, s ? '#77b1b7' : chalk)
        rod(0.67 + s * 0.35, s ? 1.59 : 1.49, 0.265, 0.67 + s * 0.35, s ? 1.59 : 1.49, 0.292, 0.065, s ? '#75b8c2' : '#ffbe56')
      }
    } else {
      line(0.26, 1.49, 0.26, 2.16)
      line(0.26, 1.49, 1.11, 1.49)
      line(0.26, 1.49, 1.02, 2.07, '#ffbe56')
      for (let j = 1; j < 5; j++) {
        rod(0.26 + 0.155 * j, 1.49 + 0.118 * j, 0.265, 0.26 + 0.155 * j, 1.49 + 0.118 * j, 0.294, 0.028, '#ffbe56')
      }
      label('U', 0.22, 2.25, 0.276, 0.11, 0.115)
      label('I', 1.10, 1.37, 0.276, 0.078, 0.115)
    }

    // Teacher demonstration bench centered at x_local = -4.60 (depth 0.70 m).
    b(0, 0.465, 1.20, 3.46, 0.855, 0.62, panel)
    b(0, 0.924, 1.20, 3.60, 0.085, 0.70, resin)
    h(0, 0.499, 1.20, 3.60, 0.938, 0.70)
    b(0, 0.51, 1.525, 3.12, 0.524, 0.062, trim)
    label('物  理  实  验  室', 0, 0.511, 1.565, 1.76, 0.215)
    b(-1.12, 0.986, 1.18, 0.50, 0.045, 0.27, ink)
    b(-1.12, 1.083, 1.22, 0.084, 0.186, 0.074, ink)
    b(-1.12, 1.238, 1.22, 0.56, 0.351, 0.041, '#242c30')
    b(0.84, 0.983, 1.22, 0.44, 0.03, 0.32, white, 'plain', 0.135)
    b(0.79, 1.009, 1.20, 0.015, 0.015, 0.20, ink, 'plain', -0.342)
  })

  // Rear glass instrument cabinets on East wall (shallow depth 0.46 m to preserve walkway).
  for (let i = -1; i <= 1; i++) {
    w.at(5.68, Z_MID + i * 2.00, -P * 0.5, () => {
      b(0, 1.286, -0.17, 1.90, 2.503, 0.065, '#74878e')
      b(0, 0.436, 0.035, 1.88, 0.774, 0.41, '#cedeeb')
      h(0, 1.286, 0.04, 1.90, 2.503, 0.46)
      for (const side of [-1, 1]) b(0.925 * side, 1.695, 0.03, 0.047, 1.683, 0.44, steel)
      for (let k = 0; k < 4; k++) {
        const y = 0.815 + 0.563 * k
        b(0, y, 0.03, 1.89, 0.033, 0.44, steel)
        if (k < 3) {
          for (let j = 0; j < 4; j++) {
            const u = -0.655 + j * 0.43
            if ((i + k + j) % 2) {
              t(u, y + 0.184, 0.055, 0.095, 0.339, '#42595b')
              t(u, y + 0.195, 0.055, 0.108, 0.221, '#ad6444')
            } else {
              b(u, y + 0.153, 0.065, 0.28, 0.271, 0.24, files[(i + k) % 6])
              b(u, y + 0.178, 0.19, 0.18, 0.073, 0.012, '#f1e7cf')
            }
          }
        }
      }
      clear(0, 1.654, 0.245, 1.86, 1.634, '#a6d0e0', 'jindeGlass')
      b(0, 1.654, 0.252, 0.042, 1.666, 0.043, steel)
    })
  }

  // Compact 5 rows x 2 banks = 40 stations (pitch 1.75 m, clear row aisle 0.71 m > 0.554 m).
  const place = 0.66, length = 4 * place, benchDepth = 0.64, zScale = benchDepth / 0.76
  const rowXs = [-3.05, -1.30, 0.45, 2.20, 3.95]
  const bankZs = [-1.45, 2.55]

  function equipment(r, pair) {
    const scale = place / 1.124
    const eb = (x, y, z, W, H, D, c, m = 'plain', a = 0) => w.box(x * scale, Y + y, z * zScale, W * scale, H, D * zScale, c, a, m)
    const et = (x, y, z, rad, H, c, n = 10) => w.cyl(x * scale, y + Y, z * zScale, rad * 0.80, rad * 0.80, H, c, n)
    const erod = (x, y, z, X, U, Z, rad, c) => w.beam(x * scale, Y + y, z * zScale, X * scale, Y + U, Z * zScale, rad * 0.82, c, 6)
    const elab = (str, x, y, z, W, H, c) => w.sign(str, x * scale, Y + y, z * zScale, W * 0.85, H, c)

    eb(0, 0.969, -0.261, 0.741, 0.224, 0.191, '#d6dedb')
    eb(-0.187, 0.978, -0.159, 0.231, 0.115, 0.017, ink)
    eb(-0.187, 0.978, -0.148, 0.177, 0.071, 0.009, '#3b8284', 'light')
    for (let j = 0; j < 4; j++) {
      erod(0.041 + j * 0.079, 0.981, -0.17, 0.041 + j * 0.079, 0.981, -0.131, 0.026, j % 2 ? ink : '#db6040')
    }
    eb(-0.587, 0.862, 0.156, 0.321, 0.011, 0.351, white, 'plain', 0.105 * pair)
    eb(-0.826, 0.867, 0.183, 0.017, 0.019, 0.222, ink, 'plain', -0.165 * pair)
    if (mechanics) {
      eb(0.454, 0.899, 0.066, 0.243, 0.071, 0.374, ink)
      et(0.453, 1.273, 0.033, 0.014, 0.734, steel, 6)
      erod(0.102, 1.554, 0.032, 0.524, 1.554, 0.032, 0.014, steel)
      const drop = 1.158 + 0.076 * pair - 0.025 * r
      erod(0.154, 1.551, 0.032, 0.154, drop, 0.032, 0.006, '#ebd9a4')
      et(0.154, drop - 0.021, 0.032, 0.048, 0.079, '#e7aa48')
      if (r % 2 === 0) {
        eb(-0.73, 0.889, -0.174, 0.66, 0.065, 0.12, '#b9c4c4')
        for (let j = 0; j < 3; j++) {
          const X = -1.01 + j * 0.271
          eb(X, 0.935, -0.174, 0.067, 0.038, 0.134, ink)
          et(X, 1.023, -0.174, 0.014, 0.191, ink)
          if (j === 1) erod(X - 0.025, 1.173, -0.174, X + 0.025, 1.173, -0.174, 0.083, '#729dc4')
          else eb(X, 1.179, -0.174, 0.021, 0.19, 0.165, j ? white : ink)
        }
      }
    } else {
      eb(0.524, 0.892, 0.051, 0.823, 0.06, 0.442, '#ebe1bd')
      for (const x of [0.295, 0.756]) {
        eb(x, 1.071, 0.019, 0.284, 0.307, 0.187, '#262e30')
        eb(x, 1.111, 0.116, 0.243, 0.168, 0.012, '#f0ece0')
        erod(x, 1.049, 0.126, x - 0.073, 1.149, 0.126, 0.005, ink)
        elab(x < 0.5 ? 'A' : 'V', x + 0.045, 1.149, 0.128, 0.051, 0.051, ink)
        for (const s of [-1, 1]) et(x + s * 0.076, 0.942, 0.193, 0.021, 0.047, s > 0 ? '#bd4840' : ink)
      }
      et(-0.766, 0.969, -0.169, 0.117, 0.218, '#b26a3c', 12)
      et(-0.766, 1.097, -0.169, 0.079, 0.046, ink)
      erod(0.219, 0.96, 0.197, -0.045, 0.87, 0.229, 0.011, ink)
      erod(-0.045, 0.87, 0.229, 0.037, 0.988, -0.168, 0.011, ink)
      erod(0.83, 0.96, 0.197, 0.939, 0.88, 0.256, 0.011, '#ce342a')
      erod(0.939, 0.88, 0.256, 0.977, 0.87, -0.211, 0.011, '#ce342a')
    }
  }

  for (let r = 0; r < rowXs.length; r++) {
    for (const bz of bankZs) {
      w.at(rowXs[r], bz, P * 0.5, () => {
        b(0, 0.816, 0, length, 0.079, benchDepth, resin, 'resin')
        b(0, 0.767, 0, length - 0.039, 0.022, benchDepth - 0.032, edge, 'rubber')
        b(0, 0.537, -0.22, length - 0.172, 0.423, 0.085, panel)
        b(0, 0.68, 0.24, length - 0.201, 0.141, 0.065, panel)
        h(0, 0.451, 0, length, 0.833, benchDepth)
        for (const x of [-1.217, 0, 1.217]) {
          b(x, 0.411, 0, 0.11, 0.757, benchDepth - 0.055, '#b6c6c6')
          b(x, 0.092, 0, 0.129, 0.104, benchDepth - 0.045, '#718b90')
          b(x, 0.405, benchDepth * 0.5 - 0.01, 0.078, 0.505, 0.017, steel, 'metal')
        }
        for (const s of [-1, 1]) {
          for (const x of [place * 0.5 * s, place * 1.5 * s]) {
            t(x, 0.282, 0.54, 0.042, 0.39, steel)
            w.cyl(x, Y + 0.075, 0.54, 0.148, 0.178, 0.071, ink, 10)
            t(x, 0.454, 0.54, 0.15, 0.049, '#1e464d')
            t(x, 0.502, 0.54, 0.18, 0.065, r % 2 ? '#407ca2' : '#2a75a3', 14)
            w.seat(x, Y + 0.5345, 0.54, P, '实验凳')
            h(x, 0.278, 0.54, 0.36, 0.483, 0.36, 0, false)
            b(x, 0.665, 0.28, 0.181, 0.025, 0.024, steel, 'metal')
          }
        }
        for (const pair of [-1, 1]) {
          w.at(place * pair, 0, 0, () => equipment(r, pair))
        }
      })
    }
  }
}

export function jindeRooms(w) {
  // 2F (Y = 4.05): West Office (20 m), Math Modeling I & II (12 m each, non-mirrored), East Office (20 m)
  w.at(-22, 0, 0, () => teacherOffice(w, 4.05, -22, false))
  w.at(-6, 0, 0, () => mathModelRoom(w, 4.05, 1))
  w.at(6, 0, 0, () => mathModelRoom(w, 4.05, 2))
  w.at(22, 0, 0, () => teacherOffice(w, 4.05, 22, true))

  // 5F (Y = 16.2): West Office (20 m), Physics Labs Mechanics & Electricity (12 m each, 5 rows), East Office (20 m)
  w.at(-22, 0, 0, () => teacherOffice(w, 16.2, -22, false))
  w.at(-6, 0, 0, () => physicsLab(w, 16.2, true))
  w.at(6, 0, 0, () => physicsLab(w, 16.2, false))
  w.at(22, 0, 0, () => teacherOffice(w, 16.2, 22, true))
}
