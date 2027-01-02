const fs = require('fs')
const path = require('path')
const { chromium } = require('playwright-core')

process.chdir(__dirname)
const outDir = path.resolve('cppExport')
const texOutDir = path.join(outDir, 'textures')
fs.mkdirSync(texOutDir, { recursive: true })
for (const oldFile of fs.readdirSync(texOutDir)) {
  if (oldFile.endsWith('.png')) fs.unlinkSync(path.join(texOutDir, oldFile))
}

function findChrome() {
  const candidates = process.platform === 'win32'
    ? [
        'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe',
        'C:\\Program Files (x86)\\Google\\Chrome\\Application\\chrome.exe',
        'C:\\Program Files\\Microsoft\\Edge\\Application\\msedge.exe',
      ]
    : [
        '/usr/bin/google-chrome',
        '/usr/bin/chromium',
        '/usr/bin/chromium-browser',
      ]
  for (const p of candidates) {
    if (fs.existsSync(p)) return p
  }
  return undefined
}

;(async () => {
  const maps = {}
  for (const file of fs.readdirSync('webSurfaces').filter(f => f.endsWith('.webp'))) {
    // Privacy: never bake local heroFace portrait into C++ campus export
    if (file === 'heroFace.webp') continue
    maps[path.basename(file, '.webp')] = fs.readFileSync('webSurfaces/' + file).toString('base64')
  }

  const script = require('esbuild')
    .buildSync({ entryPoints: ['exportCpp.js'], bundle: true, write: false })
    .outputFiles[0].text
    .replace('__WEB_FINISHES__', () => JSON.stringify(JSON.stringify(maps)).slice(1, -1))

  const executablePath = findChrome()
  const launchOpts = { headless: true }
  if (executablePath) launchOpts.executablePath = executablePath
  else launchOpts.channel = 'chrome'

  const browser = await chromium.launch(launchOpts)
  try {
    const pg = await browser.newPage({ acceptDownloads: true })
    const wenkaiPath = path.resolve(__dirname, '..', '..', '.cache', 'fonts', 'LXGWWenKaiScreen.ttf')
    if (fs.existsSync(wenkaiPath)) {
      const wenkaiB64 = fs.readFileSync(wenkaiPath).toString('base64')
      await pg.addStyleTag({
        content: `@font-face { font-family: "CampusWenKai"; src: url("data:font/ttf;base64,${wenkaiB64}") format("truetype"); font-weight: 100 900; font-display: block; }`,
      })
      await pg.evaluate(() => document.fonts.load('bold 48px "CampusWenKai"'))
      console.log('[exportCpp] Loaded CampusWenKai from', wenkaiPath)
    }
    pg.on('console', m => {
      if (m.type() === 'error') console.error('[CHROME ERR]', m.text().slice(0, 200))
    })
    pg.on('pageerror', err => console.error('[PAGE ERR]', err))

    const downloads = []
    pg.on('download', dl => downloads.push(dl))

    await pg.exposeFunction('saveFile', (relPath, base64) => {
      const full = path.join(outDir, relPath)
      fs.mkdirSync(path.dirname(full), { recursive: true })
      fs.writeFileSync(full, Buffer.from(base64, 'base64'))
    })

    await pg.addScriptTag({ content: script })
    const cc0Dir = path.resolve(__dirname, '..', '..', '.cache', 'cc0_trees')
    const cc0MetaPath = path.join(cc0Dir, 'cc0_trees_meta.json')
    const hasCc0Trees = process.env.USE_CC0_TREES === '1' &&
                        fs.existsSync(cc0MetaPath) &&
                        fs.existsSync(path.join(cc0Dir, 'cc0_trees_verts.bin')) &&
                        fs.existsSync(path.join(cc0Dir, 'cc0_trees_indices.bin'))
    if (hasCc0Trees) {
      await pg.evaluate(() => { window.__CC0_EXTERNAL_TREES__ = true })
    }
    const result = await pg.evaluate(() => window.stageCpp())

    // Wait for all 5 binary downloads to settle
    const deadline = Date.now() + 120000
    while (downloads.length < 5 && Date.now() < deadline) {
      await new Promise(r => setTimeout(r, 100))
    }
    if (downloads.length < 5) {
      throw new Error(`Expected 5 binary downloads, got ${downloads.length}`)
    }
    for (const dl of downloads) {
      const name = dl.suggestedFilename()
      await dl.saveAs(path.join(outDir, name))
    }

    // Inject Poly Haven CC0 photogrammetric 3D trees directly into baked meshes & SceneNodeDesc
    if (hasCc0Trees && Array.isArray(result.treeSpecs) && result.treeSpecs.length > 0) {
      const cc0Meta = JSON.parse(fs.readFileSync(cc0MetaPath, 'utf8'))
      const cc0Verts = fs.readFileSync(path.join(cc0Dir, 'cc0_trees_verts.bin'))
      const cc0Indices = fs.readFileSync(path.join(cc0Dir, 'cc0_trees_indices.bin'))
      const bvPath = path.join(outDir, 'baked_verts.bin')
      const biPath = path.join(outDir, 'baked_indices.bin')
      fs.writeFileSync(bvPath, Buffer.concat([fs.readFileSync(bvPath), cc0Verts]))
      fs.writeFileSync(biPath, Buffer.concat([fs.readFileSync(biPath), cc0Indices]))

      const manifest = result.manifest
      const texMap = new Map()
      for (const t of cc0Meta.textures) {
        texMap.set(t.name, manifest.textures.length)
        manifest.textures.push({
          file: t.file,
          isWebpRef: true,
          width: t.name.includes('Leaf') || t.name.includes('Blossom') ? 512 : 1024,
          height: t.name.includes('Leaf') || t.name.includes('Blossom') ? 512 : 1024,
          isLinear: Boolean(t.isLinear),
          repeat: Boolean(t.repeat),
          name: t.name,
        })
      }

      const matMap = new Map()
      for (const m of cc0Meta.materials) {
        matMap.set(m.name, manifest.materials.length)
        const isBark = m.kind === 'bark'
        // DoubleSide(4) | VertexColor(1024) | Bark(8192) or Foliage(64)
        const flags = 4 | 1024 | (isBark ? (1 << 13) : 64)
        manifest.materials.push({
          name: m.name,
          diffuseTex: texMap.get(m.diff),
          normalTex: texMap.get(m.nr),
          color: [1, 1, 1, 1],
          roughness: m.roughness,
          metalness: 0.0,
          alphaTest: 0.0,
          normalGain: m.normalGain,
          uvOffset: [0, 0],
          uvRepeat: [1, 1],
          flags,
        })
      }

      const bvBase = manifest.counts.bakedVertexCount
      const biBase = manifest.counts.bakedIndexCount
      const meshIdxRemap = []
      for (const bm of cc0Meta.bakedMeshes) {
        meshIdxRemap.push(manifest.bakedMeshes.length)
        manifest.bakedMeshes.push({
          name: bm.name,
          vertexOffset: bvBase + bm.vertexOffset,
          vertexCount: bm.vertexCount,
          indexOffset: biBase + bm.indexOffset,
          indexCount: bm.indexCount,
          materialIndex: matMap.get(bm.matName),
          aabbMin: bm.aabbMin,
          aabbMax: bm.aabbMax,
        })
      }

      const makeRng = seed => {
        let s = seed >>> 0
        return () => ((s = (Math.imul(1664525, s) + 1013904223) >>> 0) / 4294967296)
      }
      const makeWorldMat = (tx, ty, tz, yaw, tiltX, tiltZ, sx, sy, sz) => {
        const cy = Math.cos(yaw), syw = Math.sin(yaw)
        const cx = Math.cos(tiltX), sxx = Math.sin(tiltX)
        const cz = Math.cos(tiltZ), szz = Math.sin(tiltZ)
        // R = Ry(yaw) * Rx(tiltX) * Rz(tiltZ)
        const r00 = cy * cz + syw * sxx * szz
        const r01 = -cy * szz + syw * sxx * cz
        const r02 = syw * cx
        const r10 = cx * szz
        const r11 = cx * cz
        const r12 = -sxx
        const r20 = -syw * cz + cy * sxx * szz
        const r21 = syw * szz + cy * sxx * cz
        const r22 = cy * cx
        return [
          r00 * sx, r10 * sx, r20 * sx, 0,
          r01 * sy, r11 * sy, r21 * sy, 0,
          r02 * sz, r12 * sz, r22 * sz, 0,
          tx, ty, tz, 1,
        ]
      }

      const containerIdx = manifest.nodes.length
      manifest.nodes.push({
        name: '校园 · CC0实拍乔木',
        parentIndex: 0,
        chunkType: 0,
        chunkIndex: -1,
        materialIndex: -1,
        worldMat: [1,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,1],
        flags: 2,
      })

      for (let ti = 0; ti < result.treeSpecs.length; ti++) {
        const s = result.treeSpecs[ti]
        const arch = s.pink ? (3 + (Math.abs(s.seed) % 2)) : (Math.abs(s.seed) % 3)
        const r = makeRng(s.seed ^ 0x51a7b3)
        const yaw = r() * Math.PI * 2
        const tiltX = (r() - 0.5) * 0.08
        const tiltZ = (r() - 0.5) * 0.08
        const sx = 0.90 + r() * 0.22
        const sz = 0.90 + r() * 0.22
        const sy = 0.92 + r() * 0.18
        const wm = makeWorldMat(s.x, s.y, s.z, yaw, tiltX, tiltZ, s.R * sx, s.H * sy, s.R * sz)
        const subMeshes = cc0Meta.archetypes[arch]
        for (const localIdx of subMeshes) {
          const globalMeshIdx = meshIdxRemap[localIdx]
          const bm = manifest.bakedMeshes[globalMeshIdx]
          manifest.nodes.push({
            name: `${bm.name} #${ti}`,
            parentIndex: containerIdx,
            chunkType: 2,
            chunkIndex: globalMeshIdx,
            materialIndex: bm.materialIndex,
            worldMat: wm,
            flags: 3, // CastShadow | VisibleDefault
          })
        }
      }

      manifest.counts.bakedMeshCount = manifest.bakedMeshes.length
      manifest.counts.bakedVertexCount += cc0Meta.totalVerts
      manifest.counts.bakedIndexCount += cc0Meta.totalIndices
      manifest.counts.materialCount = manifest.materials.length
      manifest.counts.textureCount = manifest.textures.length
      manifest.counts.sceneNodeCount = manifest.nodes.length
      manifest.sizes.bvBytes += cc0Verts.length
      manifest.sizes.biBytes += cc0Indices.length
      console.log(`Injected ${result.treeSpecs.length} CC0 scanned trees (+${cc0Meta.bakedMeshes.length} meshes, +${cc0Meta.totalVerts} verts)`)
    }

    fs.writeFileSync(
      path.join(outDir, 'scene_manifest.json'),
      JSON.stringify(result.manifest)
    )
    fs.writeFileSync(
      path.join(outDir, 'CampusData.json'),
      JSON.stringify(result.gameplay, (k, v) => (typeof v === 'number' ? +v.toFixed(7) : v))
    )

    console.log('exportCpp complete:', result.manifest.counts)
    console.log('binary sizes:', result.manifest.sizes)
  } finally {
    await browser.close()
  }
})()
