class_name ParametricCampusBuilder
extends RefCounted

const MAGIC := "SHPP"
const FORMAT_VERSION := 2
const NUM_SECTIONS := 8
const PLACE_FLAG_STRIP_BOTTOM_CAP := 1 << 0
const PLACE_FLAG_HAS_WORLD_MAT := 1 << 1
const BATCH_VERT_BUDGET := 524288
const MAX_WORKGROUP_X := 32768

const MAT_UNLIT := 1 << 0
const MAT_TRANSPARENT := 1 << 1
const MAT_DOUBLE_SIDE := 1 << 2
const MAT_FOLIAGE := 1 << 6
const MAT_LIGHT := 1 << 7
const MAT_ALPHA_TEST := 1 << 9
const MAT_BARK := 1 << 13

const EXPECTED_FORMAT: int = 0x80000101f # ARRAY_FORMAT_VERSION | VERTEX | NORMAL | TANGENT | COLOR | TEX_UV | INDEX
const EXPECTED_FORMAT_UV2: int = 0x80000103f # + TEX_UV2
const EXPECTED_FORMAT_SHADOW: int = 0x800001001 # ARRAY_FORMAT_VERSION | VERTEX | INDEX

const EXPAND_VERTS_SHADER_SRC := """#version 450
layout(local_size_x = 64, local_size_y = 1, local_size_z = 1) in;

struct PrimDesc {
	uint vertexOffset;
	uint vertexCount;
	uint indexOffset;
	uint indexCount;
};

struct PrimVertex {
	float px, py, pz;
	float nx, ny, nz;
	float u, v;
	uint packedTangent;
	float u2, v2;
};

struct Placement {
	mat4 worldMat;
	uvec4 instInfo;  // inst_start, inst_count, dest_v_off, dest_i_off
	uvec4 flagInfo;  // flags, place_uv2_base, pad1, pad2
};

struct SurfDesc {
	uvec4 baseInfo;  // v_base, i_base, v_count, strip_flag
	uvec4 attrInfo;  // attr_word_base, has_uv2, pad0, pad1
};

layout(push_constant, std430) uniform Params {
	uint workCount;
	uint planeStrideU32;
	uint pad0;
	uint pad1;
} pc;

layout(set = 0, binding = 0, std430) readonly buffer PrimDescsBuf { PrimDesc primDescs[]; };
layout(set = 0, binding = 1, std430) readonly buffer PrimVertsBuf { PrimVertex primVerts[]; };
layout(set = 0, binding = 2, std430) readonly buffer PrimIndicesBuf { uint primIndices[]; };
layout(set = 0, binding = 3, std430) readonly buffer SoaInstBuf { uint soaWords[]; };
layout(set = 0, binding = 4, std430) readonly buffer PlacementsBuf { Placement placements[]; };
layout(set = 0, binding = 5, std430) readonly buffer WorkItemsBuf { uvec4 workItems[]; }; // place_idx, local_inst_idx, surf_idx, 0
layout(set = 0, binding = 6, std430) readonly buffer SurfDescsBuf { SurfDesc surfDescs[]; };
layout(set = 0, binding = 7, std430) writeonly buffer OutPosBuf { float outPos[]; };
layout(set = 0, binding = 8, std430) writeonly buffer OutNTBuf { uint outNT[]; };
layout(set = 0, binding = 9, std430) writeonly buffer OutAttrBuf { uint outAttr[]; };
layout(set = 0, binding = 10, std430) writeonly buffer OutIdxU32Buf { uint outIdx[]; };
layout(set = 0, binding = 11, std430) readonly buffer InstUv2OffBuf { uint instUv2Off[]; };
layout(set = 0, binding = 12, std430) readonly buffer Uv2RectsBuf { uvec2 uv2Rects[]; };

const float kPi = 3.14159265358979323846;

const uint kFlagHasUvRect   = 1u << 0;
const uint kFlagIsUnit      = 1u << 1;
const uint kFlagIsLeaf      = 1u << 2;
const uint kFlagIsAlongZ    = 1u << 3;
const uint kFlagHasRot      = 1u << 4;
const uint kFlagHasNormCtr  = 1u << 5;
const uint kFlagIsTallBox   = 1u << 6;

const uint kPlaceFlagHasWorldMat = 1u << 1;

const uint kUvNone        = 0u;
const uint kUvExplicit    = 1u;
const uint kUvBoxPlanar   = 2u;
const uint kUvWoodGrain   = 3u;
const uint kUvArcLength   = 4u;
const uint kUvUprightCyl  = 5u;
const uint kUvHedgeBox    = 6u;
const uint kUvUprightWall = 7u;

uint read_soa_byte(uint plane, uint instId) {
	uint word = soaWords[plane * pc.planeStrideU32 + (instId >> 2u)];
	return (word >> ((instId & 3u) * 8u)) & 0xFFu;
}

uint read_soa_u32(uint slot, uint instId) {
	uint p = slot * 4u;
	return read_soa_byte(p, instId)
		| (read_soa_byte(p + 1u, instId) << 8u)
		| (read_soa_byte(p + 2u, instId) << 16u)
		| (read_soa_byte(p + 3u, instId) << 24u);
}

float read_soa_f32(uint slot, uint instId) {
	return uintBitsToFloat(read_soa_u32(slot, instId));
}

mat3 safe_normal_mat(mat3 m) {
	vec3 c0 = cross(m[1], m[2]);
	vec3 c1 = cross(m[2], m[0]);
	vec3 c2 = cross(m[0], m[1]);
	float det = dot(m[0], c0);
	if (abs(det) < 1e-12) {
		return mat3(1.0);
	}
	float invDet = 1.0 / det;
	return mat3(c0 * invDet, c1 * invDet, c2 * invDet);
}

vec4 unpack_snorm8x4(uint p) {
	int x = int(p << 24u) >> 24;
	int y = int(p << 16u) >> 24;
	int z = int(p << 8u) >> 24;
	int w = int(p) >> 24;
	return clamp(vec4(x, y, z, w) / 127.0, -1.0, 1.0);
}

vec3 safe_ortho_tangent(vec3 n) {
	vec3 ref = abs(n.y) > 0.9 ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0);
	vec3 t = cross(ref, n);
	float l = length(t);
	return l > 1e-6 ? (t / l) : vec3(1.0, 0.0, 0.0);
}

vec2 oct_encode(vec3 v) {
	float denom = max(abs(v.x) + abs(v.y) + abs(v.z), 1e-8);
	vec3 n = v / denom;
	vec2 o = n.z >= 0.0 ? n.xy : ((1.0 - abs(n.yx)) * vec2(n.x >= 0.0 ? 1.0 : -1.0, n.y >= 0.0 ? 1.0 : -1.0));
	return clamp(o * 0.5 + 0.5, 0.0, 1.0);
}

vec2 oct_tangent_encode(vec3 t, float sgn) {
	const float bias = 1.0 / 32767.0;
	vec2 res = oct_encode(t);
	res.y = max(res.y, bias);
	res.y = res.y * 0.5 + 0.5;
	res.y = (sgn >= 0.0) ? res.y : (1.0 - res.y);
	return clamp(res, 0.0, 1.0);
}

uint pack_u16_pair(vec2 v01) {
	uint x = uint(clamp(v01.x * 65535.0, 0.0, 65535.0));
	uint y = uint(clamp(v01.y * 65535.0, 0.0, 65535.0));
	return x | (y << 16u);
}

uint pack_rgba8(vec3 rgb, float a) {
	uint r = uint(clamp(round(rgb.r * 255.0), 0.0, 255.0));
	uint g = uint(clamp(round(rgb.g * 255.0), 0.0, 255.0));
	uint b = uint(clamp(round(rgb.b * 255.0), 0.0, 255.0));
	uint ai = uint(clamp(round(a * 255.0), 0.0, 255.0));
	return r | (g << 8u) | (b << 16u) | (ai << 24u);
}

vec3 unpack_rgb8(uint c) {
	return vec3(
		float(c & 0xFFu) / 255.0,
		float((c >> 8u) & 0xFFu) / 255.0,
		float((c >> 16u) & 0xFFu) / 255.0
	);
}

void main() {
	uint wgId = gl_WorkGroupID.y * gl_NumWorkGroups.x + gl_WorkGroupID.x;
	if (wgId >= pc.workCount) {
		return;
	}

	uvec4 wi = workItems[wgId];
	Placement pl = placements[wi.x];
	SurfDesc sd = surfDescs[wi.z];

	uint instId = pl.instInfo.x + wi.y;
	uint primId = read_soa_u32(34u, instId);
	uint instVOff = read_soa_u32(35u, instId);
	uint instIOff = read_soa_u32(36u, instId);
	PrimDesc pd = primDescs[primId];

	mat4 modelMat = mat4(
		vec4(read_soa_f32(0u, instId), read_soa_f32(1u, instId), read_soa_f32(2u, instId), read_soa_f32(3u, instId)),
		vec4(read_soa_f32(4u, instId), read_soa_f32(5u, instId), read_soa_f32(6u, instId), read_soa_f32(7u, instId)),
		vec4(read_soa_f32(8u, instId), read_soa_f32(9u, instId), read_soa_f32(10u, instId), read_soa_f32(11u, instId)),
		vec4(read_soa_f32(12u, instId), read_soa_f32(13u, instId), read_soa_f32(14u, instId), read_soa_f32(15u, instId))
	);
	mat3 model3 = mat3(modelMat);
	mat3 normalMat = safe_normal_mat(model3);
	float modelDetSign = determinant(model3) < 0.0 ? -1.0 : 1.0;

	bool hasWorld = (pl.flagInfo.x & kPlaceFlagHasWorldMat) != 0u;
	mat3 world3 = hasWorld ? mat3(pl.worldMat) : mat3(1.0);
	mat3 worldNrmMat = hasWorld ? safe_normal_mat(world3) : mat3(1.0);
	float worldDetSign = (hasWorld && determinant(world3) < 0.0) ? -1.0 : 1.0;

	vec4 uvRect = vec4(read_soa_f32(16u, instId), read_soa_f32(17u, instId), read_soa_f32(18u, instId), read_soa_f32(19u, instId));
	vec4 normalCenter = vec4(read_soa_f32(20u, instId), read_soa_f32(21u, instId), read_soa_f32(22u, instId), read_soa_f32(23u, instId));
	vec4 extra0 = vec4(read_soa_f32(24u, instId), read_soa_f32(25u, instId), read_soa_f32(26u, instId), read_soa_f32(27u, instId));
	vec4 extra1 = vec4(read_soa_f32(28u, instId), read_soa_f32(29u, instId), read_soa_f32(30u, instId), read_soa_f32(31u, instId));

	uint colorRgba = read_soa_u32(32u, instId);
	uint instFlags = read_soa_u32(33u, instId);
	float hScale = read_soa_f32(37u, instId);
	float dScale = read_soa_f32(38u, instId);

	uint fl = instFlags & 0xFFFFu;
	uint uvMode = (instFlags >> 16u) & 0xFFu;
	float aoParam = float((instFlags >> 24u) & 0xFFu) / 255.0;

	bool hasUvRect  = (fl & kFlagHasUvRect) != 0u;
	bool isUnit     = (fl & kFlagIsUnit) != 0u;
	bool isLeaf     = (fl & kFlagIsLeaf) != 0u;
	bool isAlongZ   = (fl & kFlagIsAlongZ) != 0u;
	bool hasRot     = (fl & kFlagHasRot) != 0u;
	bool hasNormCtr = (fl & kFlagHasNormCtr) != 0u;
	bool isTall     = (fl & kFlagIsTallBox) != 0u;

	vec3 baseColor = unpack_rgb8(colorRgba);
	float px = extra0.x;
	float pyBase = extra0.y;
	float pz = extra0.z;
	float rep = max(extra0.w, 1e-6);
	float ss = extra1.x;
	float cc = extra1.y;
	float wScale = extra1.z;
	float aux = extra1.w;

	uint surfLocalVBase = pl.instInfo.z + instVOff;
	uint dstVBase = sd.baseInfo.x + surfLocalVBase;
	uint dstIBase = sd.baseInfo.y + pl.instInfo.w + instIOff;

	uint tid = gl_LocalInvocationID.x;
	for (uint i = tid; i < pd.vertexCount; i += 64u) {
		PrimVertex pv = primVerts[pd.vertexOffset + i];
		vec3 lp = vec3(pv.px, pv.py, pv.pz);
		vec3 ln = vec3(pv.nx, pv.ny, pv.nz);

		vec3 wp = (modelMat * vec4(lp, 1.0)).xyz;
		vec3 wnRaw = normalMat * ln;
		float wnLen = length(wnRaw);
		vec3 wn = wnLen > 1e-6 ? (wnRaw / wnLen) : vec3(0.0, 1.0, 0.0);

		float ao = 1.0;
		if (hasNormCtr) {
			vec3 nc = normalCenter.xyz;
			float r = normalCenter.w;
			vec3 o = vec3(wp.x - nc.x, wp.y - nc.y + 0.18 * r, wp.z - nc.z);
			float olen = length(o);
			if (olen > 1e-5) {
				vec3 blended = mix(wn, o / olen, aux);
				float bl = length(blended);
				wn = bl > 1e-6 ? (blended / bl) : wn;
			}
			float dist = length(wp - nc);
			ao = aoParam + (1.0 - aoParam) * min(1.0, dist / max(0.05, r));
		}

		float k = 1.0;
		if (!hasUvRect) {
			if (isLeaf) {
				k = 0.85 + 0.14 * lp.y;
			} else if (isUnit && hScale > 1.2 && wn.y < 0.4) {
				k = lp.y < 0.0 ? 0.84 : 1.0;
			}
		}
		k *= ao;

		vec2 uv = vec2(0.0);
		bool top = abs(wn.y) > 0.7;
		bool absNx = abs(wn.x) > 0.7;
		float dx = top ? wp.x : (absNx ? wp.z : wp.x);
		float dy = top ? wp.z : wp.y;

		vec4 lt = unpack_snorm8x4(pv.packedTangent);
		vec3 wtRaw = model3 * lt.xyz;
		vec3 wt = wtRaw - wn * dot(wn, wtRaw);
		float wtLen = length(wt);
		float tSign = lt.w >= 0.0 ? modelDetSign : -modelDetSign;
		if (wtLen > 1e-6) {
			wt /= wtLen;
		} else {
			wt = safe_ortho_tangent(wn);
			tSign = 1.0;
		}

		if (uvMode == kUvExplicit) {
			uv = uvRect.xy + uvRect.zw * vec2(pv.u, pv.v);
		} else if (uvMode == kUvBoxPlanar) {
			uv = vec2(dx, dy) / rep;
			vec3 gu = top ? vec3(1.0, 0.0, 0.0) : (absNx ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0));
			vec3 gv = top ? vec3(0.0, 0.0, -1.0) : vec3(0.0, -1.0, 0.0);
			vec3 tProj = gu - wn * dot(wn, gu);
			float tl = length(tProj);
			if (tl > 1e-6) {
				wt = tProj / tl;
				tSign = dot(cross(wn, wt), gv) >= 0.0 ? 1.0 : -1.0;
			}
		} else if (uvMode == kUvWoodGrain) {
			float xo = (wp.x - px) * cc - (wp.z - pz) * ss;
			float zo = (wp.x - px) * ss + (wp.z - pz) * cc;
			float across = isTall ? (wScale > dScale ? xo : zo)
								  : ((hasRot && !isUnit) ? (wp.y - pyBase) : (isAlongZ ? xo : zo));
			float along = isTall ? wp.y : (isAlongZ ? zo : xo);
			float offset = (top || hasRot || isTall) ? 0.0 : (wp.y - pyBase);
			uv = vec2((across + 0.31 * px + 0.41 * pz + offset) / rep,
					  (along + 0.52 * pz + 0.09 * px) / rep);
			vec3 dXo = vec3(cc, 0.0, -ss);
			vec3 dZo = vec3(ss, 0.0, cc);
			vec3 dY = vec3(0.0, 1.0, 0.0);
			vec3 dAcross = isTall ? (wScale > dScale ? dXo : dZo)
								  : ((hasRot && !isUnit) ? dY : (isAlongZ ? dXo : dZo));
			vec3 dAlong = isTall ? dY : (isAlongZ ? dZo : dXo);
			vec3 dOffset = (top || hasRot || isTall) ? vec3(0.0) : dY;
			vec3 gu = dAcross + dOffset;
			vec3 gv = -dAlong;
			vec3 tProj = gu - wn * dot(wn, gu);
			float tl = length(tProj);
			if (tl > 1e-6) {
				wt = tProj / tl;
				tSign = dot(cross(wn, wt), gv) >= 0.0 ? 1.0 : -1.0;
			}
		} else if (uvMode == kUvArcLength) {
			if (!top) {
				uv = vec2(pv.u * 2.0 * kPi * wScale / rep, wp.y / rep);
			} else {
				uv = vec2(dx, dy) / rep;
			}
		} else if (uvMode == kUvUprightCyl) {
			if (!top) {
				uv = vec2(pv.u * aux, wp.y / rep);
			} else {
				uv = vec2(dx, dy) / rep;
			}
		} else if (uvMode == kUvHedgeBox) {
			uv = vec2(pv.u * uvRect.x / rep,
					  pv.v * (top ? uvRect.z : uvRect.y) / rep);
		} else if (uvMode == kUvUprightWall) {
			if (!top) {
				uv = vec2((wn.z * wp.x - wn.x * wp.z) / rep, wp.y / rep);
				vec3 gu = vec3(wn.z, 0.0, -wn.x);
				vec3 gv = vec3(0.0, -1.0, 0.0);
				float tl = length(gu);
				if (tl > 1e-6) {
					wt = gu / tl;
					tSign = dot(cross(wn, wt), gv) >= 0.0 ? 1.0 : -1.0;
				}
			} else {
				uv = vec2(dx, dy) / rep;
				vec3 gu = vec3(1.0, 0.0, 0.0);
				vec3 gv = vec3(0.0, 0.0, -1.0);
				vec3 tProj = gu - wn * dot(wn, gu);
				float tl = length(tProj);
				if (tl > 1e-6) {
					wt = tProj / tl;
					tSign = dot(cross(wn, wt), gv) >= 0.0 ? 1.0 : -1.0;
				}
			}
		}

		// glTF V-flip: OpenGL bottom-left -> glTF/Godot top-left
		uv.y = 1.0 - uv.y;

		if (hasWorld) {
			wp = (pl.worldMat * vec4(wp, 1.0)).xyz;
			vec3 wn2 = worldNrmMat * wn;
			float nl2 = length(wn2);
			wn = nl2 > 1e-6 ? (wn2 / nl2) : vec3(0.0, 1.0, 0.0);
			vec3 wt2 = world3 * wt;
			wt2 = wt2 - wn * dot(wn, wt2);
			float tl2 = length(wt2);
			if (tl2 > 1e-6) {
				wt = wt2 / tl2;
				tSign *= worldDetSign;
			} else {
				wt = safe_ortho_tangent(wn);
				tSign = 1.0;
			}
		}

		uint vo = dstVBase + i;
		outPos[vo * 3u + 0u] = wp.x;
		outPos[vo * 3u + 1u] = wp.y;
		outPos[vo * 3u + 2u] = wp.z;

		outNT[vo * 2u + 0u] = pack_u16_pair(oct_encode(wn));
		outNT[vo * 2u + 1u] = pack_u16_pair(oct_tangent_encode(wt, tSign));

		if (sd.attrInfo.y != 0u) {
			uint rawOff = instUv2Off[pl.flagInfo.y + wi.y];
			bool isBox = (rawOff & 0x80000000u) != 0u;
			uint rBase = rawOff & 0x7FFFFFFFu;
			uint rIdx = isBox ? (rBase + (i >> 2u)) : rBase;
			uvec2 pk = uv2Rects[rIdx];
			float u0 = float(pk.x & 0xFFFFu) / 65535.0;
			float v0 = float(pk.x >> 16u) / 65535.0;
			float du = float(pk.y & 0xFFFFu) / 65535.0;
			float dv = float(pk.y >> 16u) / 65535.0;
			vec2 uv2 = vec2(u0 + du * pv.u2, v0 + dv * pv.v2);
			uint ao = sd.attrInfo.x + (surfLocalVBase + i) * 5u;
			outAttr[ao + 0u] = pack_rgba8(baseColor * k, 1.0);
			outAttr[ao + 1u] = floatBitsToUint(uv.x);
			outAttr[ao + 2u] = floatBitsToUint(uv.y);
			outAttr[ao + 3u] = floatBitsToUint(uv2.x);
			outAttr[ao + 4u] = floatBitsToUint(uv2.y);
		} else {
			uint ao = sd.attrInfo.x + (surfLocalVBase + i) * 3u;
			outAttr[ao + 0u] = pack_rgba8(baseColor * k, 1.0);
			outAttr[ao + 1u] = floatBitsToUint(uv.x);
			outAttr[ao + 2u] = floatBitsToUint(uv.y);
		}
	}

	for (uint i = tid; i < pd.indexCount; i += 64u) {
		outIdx[dstIBase + i] = surfLocalVBase + primIndices[pd.indexOffset + i];
	}
}
"""

const STRIP_BOTTOM_CAP_SHADER_SRC := """#version 450
layout(local_size_x = 64, local_size_y = 1, local_size_z = 1) in;

layout(push_constant, std430) uniform Params {
	uint taskCount;
	uint pad0;
	uint pad1;
	uint pad2;
} pc;

// Each task: (i_base, tri_count, v_base, 0)
layout(set = 0, binding = 0, std430) readonly buffer StripTasksBuf { uvec4 tasks[]; };
layout(set = 0, binding = 1, std430) readonly buffer OutPosBuf { float outPos[]; };
layout(set = 0, binding = 2, std430) buffer OutIdxU32Buf { uint outIdx[]; };

vec3 read_pos(uint vo) {
	return vec3(outPos[vo * 3u + 0u], outPos[vo * 3u + 1u], outPos[vo * 3u + 2u]);
}

void main() {
	uint taskId = gl_WorkGroupID.y;
	if (taskId >= pc.taskCount) {
		return;
	}
	uvec4 t = tasks[taskId];
	uint iBase = t.x;
	uint triCount = t.y;
	uint vBase = t.z;

	uint tri = gl_WorkGroupID.x * 64u + gl_LocalInvocationID.x;
	if (tri >= triCount) {
		return;
	}
	uint idxOff = iBase + tri * 3u;
	uint i0 = outIdx[idxOff + 0u];
	uint i1 = outIdx[idxOff + 1u];
	uint i2 = outIdx[idxOff + 2u];
	vec3 p0 = read_pos(vBase + i0);
	vec3 p1 = read_pos(vBase + i1);
	vec3 p2 = read_pos(vBase + i2);
	float yMax = max(max(p0.y, p1.y), p2.y);
	if (yMax <= 0.08) {
		vec3 fn = cross(p2 - p0, p1 - p0);
		float fnLen = length(fn);
		if (fnLen > 1e-10 && fn.y < -0.85 * fnLen) {
			outIdx[idxOff + 0u] = 0u;
			outIdx[idxOff + 1u] = 0u;
			outIdx[idxOff + 2u] = 0u;
		}
	}
}
"""

const WELD_SHADOW_SHADER_SRC := """#version 450
layout(local_size_x = 64, local_size_y = 1, local_size_z = 1) in;

layout(push_constant, std430) uniform Params {
	uint workCount;
	uint pad0;
	uint pad1;
	uint pad2;
} pc;

layout(set = 0, binding = 0, std430) readonly buffer ShWorkItemsBuf { uvec4 shWork[]; };
layout(set = 0, binding = 1, std430) readonly buffer FirstOrigVBuf { uint firstOrigV[]; };
layout(set = 0, binding = 2, std430) readonly buffer OrigToUniqBuf { uint origToUniq[]; };
layout(set = 0, binding = 3, std430) readonly buffer OutPosBuf { float outPos[]; };
layout(set = 0, binding = 4, std430) readonly buffer OutIdxU32Buf { uint outIdx[]; };
layout(set = 0, binding = 5, std430) writeonly buffer ShOutPosBuf { float shOutPos[]; };
layout(set = 0, binding = 6, std430) writeonly buffer ShOutIdxU32Buf { uint shOutIdx[]; };

void main() {
	uint wgId = gl_WorkGroupID.y * gl_NumWorkGroups.x + gl_WorkGroupID.x;
	if (wgId >= pc.workCount) {
		return;
	}
	uvec4 w0 = shWork[wgId * 3u + 0u];
	uvec4 w1 = shWork[wgId * 3u + 1u];
	uvec4 w2 = shWork[wgId * 3u + 2u];

	uint srcVBase = w0.x;
	uint shDstVBase = w0.y;
	uint uOff = w0.z;
	uint uVCnt = w0.w;

	uint srcIBase = w1.x;
	uint iCnt = w1.y;
	uint surfLocalVBase = w1.z;
	uint origVo = w1.w;

	uint shCellIBase = w2.x;
	uint shCellLocalVBase = w2.y;

	uint tid = gl_LocalInvocationID.x;
	for (uint u = tid; u < uVCnt; u += 64u) {
		uint sv = srcVBase + firstOrigV[uOff + u];
		uint dv = shDstVBase + u;
		shOutPos[dv * 3u + 0u] = outPos[sv * 3u + 0u];
		shOutPos[dv * 3u + 1u] = outPos[sv * 3u + 1u];
		shOutPos[dv * 3u + 2u] = outPos[sv * 3u + 2u];
	}

	for (uint k = tid; k < iCnt; k += 64u) {
		uint rawIdx = outIdx[srcIBase + k];
		uint cIdx = shCellLocalVBase;
		if (rawIdx >= surfLocalVBase) {
			uint localV = rawIdx - surfLocalVBase;
			uint uniqV = origToUniq[origVo + localV];
			cIdx = shCellLocalVBase + uniqV;
		}
		shOutIdx[shCellIBase + k] = cIdx;
	}
}
"""

const EXPAND_LOD_IDX_SHADER_SRC := """#version 450
layout(local_size_x = 64, local_size_y = 1, local_size_z = 1) in;

struct Placement {
	mat4 worldMat;
	uvec4 instInfo;  // inst_start, inst_count, dest_v_off, dest_i_off
	uvec4 flagInfo;  // flags, place_uv2_base, dest_lod1_i_off, dest_lod2_i_off
};

layout(push_constant, std430) uniform Params {
	uint workCount;
	uint planeStrideU32;
	uint pad0;
	uint pad1;
} pc;

layout(set = 0, binding = 0, std430) readonly buffer PrimLodDescsBuf { uvec4 primLodDescs[]; }; // lod1Off, lod1Cnt, lod2Off, lod2Cnt
layout(set = 0, binding = 1, std430) readonly buffer PrimIndicesBuf { uint primIndices[]; };
layout(set = 0, binding = 2, std430) readonly buffer SoaInstBuf { uint soaWords[]; };
layout(set = 0, binding = 3, std430) readonly buffer InstLod2TriOffBuf { uint instLod2TriOff[]; };
layout(set = 0, binding = 4, std430) readonly buffer PlacementsBuf { Placement placements[]; };
layout(set = 0, binding = 5, std430) readonly buffer LodWorkItemsBuf { uvec4 lodWork[]; }; // place_idx, local_inst_idx, surfLod1Base, surfLod2Base
layout(set = 0, binding = 6, std430) writeonly buffer OutLodIdxU32Buf { uint outLodIdx[]; };

uint read_soa_byte(uint plane, uint instId) {
	uint word = soaWords[plane * pc.planeStrideU32 + (instId >> 2u)];
	return (word >> ((instId & 3u) * 8u)) & 0xFFu;
}

uint read_soa_u32(uint slot, uint instId) {
	uint p = slot * 4u;
	return read_soa_byte(p, instId)
		| (read_soa_byte(p + 1u, instId) << 8u)
		| (read_soa_byte(p + 2u, instId) << 16u)
		| (read_soa_byte(p + 3u, instId) << 24u);
}

void emit_inst_lod(
	uint mask,
	uint primIdxOff,
	uint primIdxCnt,
	uint surfLocalVBase,
	uint dstBase
) {
	uint tid = gl_LocalInvocationID.x;
	if (mask == 0x3Fu) {
		for (uint i = tid; i < primIdxCnt; i += 64u) {
			outLodIdx[dstBase + i] = surfLocalVBase + primIndices[primIdxOff + i];
		}
	} else {
		uint totalSubIdx = uint(bitCount(mask)) * 6u;
		for (uint k = tid; k < totalSubIdx; k += 64u) {
			uint targetSlot = k / 6u;
			uint rem = k - targetSlot * 6u;
			uint curSlot = 0u;
			uint faceIdx = 0u;
			for (uint fi = 0u; fi < 6u; fi++) {
				if ((mask & (1u << fi)) != 0u) {
					if (curSlot == targetSlot) {
						faceIdx = fi;
						break;
					}
					curSlot++;
				}
			}
			outLodIdx[dstBase + k] = surfLocalVBase + primIndices[primIdxOff + faceIdx * 6u + rem];
		}
	}
}

void main() {
	uint wgId = gl_WorkGroupID.y * gl_NumWorkGroups.x + gl_WorkGroupID.x;
	if (wgId >= pc.workCount) {
		return;
	}
	uvec4 lw = lodWork[wgId];
	Placement pl = placements[lw.x];
	uint instId = pl.instInfo.x + lw.y;
	uint primId = read_soa_u32(34u, instId);
	uint instVOff = read_soa_u32(35u, instId);
	uint lodSlot = read_soa_u32(39u, instId);

	uint mask1 = lodSlot & 0x3Fu;
	uint mask2 = (lodSlot >> 6u) & 0x3Fu;
	uint surfLocalVBase = pl.instInfo.z + instVOff;
	uvec4 pld = primLodDescs[primId];

	if (lw.z != 0xFFFFFFFFu && mask1 != 0u) {
		uint instLod1IOff = (lodSlot >> 12u) * 3u;
		emit_inst_lod(mask1, pld.x, pld.y, surfLocalVBase, lw.z + pl.flagInfo.z + instLod1IOff);
	}
	if (lw.w != 0xFFFFFFFFu && mask2 != 0u) {
		uint instLod2IOff = instLod2TriOff[instId] * 3u;
		emit_inst_lod(mask2, pld.z, pld.w, surfLocalVBase, lw.w + pl.flagInfo.w + instLod2IOff);
	}
}
"""

const PACK_IDX_SHADER_SRC := """#version 450
layout(local_size_x = 64, local_size_y = 1, local_size_z = 1) in;

layout(push_constant, std430) uniform Params {
	uint taskCount;
	uint pad0;
	uint pad1;
	uint pad2;
} pc;

// Each task: (src_i_base, idx_count, dst_word_base, is_u16)
layout(set = 0, binding = 0, std430) readonly buffer PackTasksBuf { uvec4 tasks[]; };
layout(set = 0, binding = 1, std430) readonly buffer OutIdxU32Buf { uint outIdx[]; };
layout(set = 0, binding = 2, std430) writeonly buffer OutIdxPackedBuf { uint outPacked[]; };

void main() {
	uint taskId = gl_WorkGroupID.y;
	if (taskId >= pc.taskCount) {
		return;
	}
	uvec4 t = tasks[taskId];
	uint srcBase = t.x;
	uint idxCount = t.y;
	uint dstBase = t.z;
	bool isU16 = (t.w != 0u);
	uint wordCount = isU16 ? ((idxCount + 1u) >> 1u) : idxCount;

	uint k = gl_WorkGroupID.x * 64u + gl_LocalInvocationID.x;
	if (k >= wordCount) {
		return;
	}
	if (isU16) {
		uint i0 = outIdx[srcBase + k * 2u] & 0xFFFFu;
		uint i1 = (k * 2u + 1u < idxCount) ? (outIdx[srcBase + k * 2u + 1u] & 0xFFFFu) : 0u;
		outPacked[dstBase + k] = i0 | (i1 << 16u);
	} else {
		outPacked[dstBase + k] = outIdx[srcBase + k];
	}
}
"""


static func _compile_shader(rd: RenderingDevice, src_text: String, shader_name: String) -> RID:
	var src := RDShaderSource.new()
	src.language = RenderingDevice.SHADER_LANGUAGE_GLSL
	src.source_compute = src_text
	var spirv := rd.shader_compile_spirv_from_source(src)
	var err := spirv.get_stage_compile_error(RenderingDevice.SHADER_STAGE_COMPUTE)
	if not err.is_empty():
		push_error("[ParametricCampus] Shader compile error (%s): %s" % [shader_name, err])
		return RID()
	return rd.shader_create_from_spirv(spirv)


static func _make_u(binding: int, rid: RID) -> RDUniform:
	var u := RDUniform.new()
	u.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	u.binding = binding
	u.add_id(rid)
	return u


static func _verify_godot_surface_format() -> bool:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.UP])
	arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP])
	arr[Mesh.ARRAY_TANGENT] = PackedFloat32Array([1, 0, 0, 1, 1, 0, 0, 1, 1, 0, 0, 1])
	arr[Mesh.ARRAY_COLOR] = PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE])
	arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.UP])
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
	var probe := ArrayMesh.new()
	probe.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var sd: Dictionary = RenderingServer.mesh_get_surface(probe.get_rid(), 0)
	var fmt: int = int(sd.get("format", 0))
	var ok1: bool = (
		fmt == EXPECTED_FORMAT
		and RenderingServer.mesh_surface_get_format_vertex_stride(fmt, 3) == 12
		and RenderingServer.mesh_surface_get_format_normal_tangent_stride(fmt, 3) == 8
		and RenderingServer.mesh_surface_get_format_attribute_stride(fmt, 3) == 12
		and RenderingServer.mesh_surface_get_format_offset(fmt, 3, Mesh.ARRAY_VERTEX) == 0
		and RenderingServer.mesh_surface_get_format_offset(fmt, 3, Mesh.ARRAY_NORMAL) == 36
		and RenderingServer.mesh_surface_get_format_offset(fmt, 3, Mesh.ARRAY_TANGENT) == 40
		and RenderingServer.mesh_surface_get_format_offset(fmt, 3, Mesh.ARRAY_COLOR) == 0
		and RenderingServer.mesh_surface_get_format_offset(fmt, 3, Mesh.ARRAY_TEX_UV) == 4
	)
	arr[Mesh.ARRAY_TEX_UV2] = PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.UP])
	var probe2 := ArrayMesh.new()
	probe2.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var sd2: Dictionary = RenderingServer.mesh_get_surface(probe2.get_rid(), 0)
	var fmt2: int = int(sd2.get("format", 0))
	var ok2: bool = (
		fmt2 == EXPECTED_FORMAT_UV2
		and RenderingServer.mesh_surface_get_format_attribute_stride(fmt2, 3) == 20
		and RenderingServer.mesh_surface_get_format_offset(fmt2, 3, Mesh.ARRAY_COLOR) == 0
		and RenderingServer.mesh_surface_get_format_offset(fmt2, 3, Mesh.ARRAY_TEX_UV) == 4
		and RenderingServer.mesh_surface_get_format_offset(fmt2, 3, Mesh.ARRAY_TEX_UV2) == 12
	)
	var sh_arr := []
	sh_arr.resize(Mesh.ARRAY_MAX)
	sh_arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.UP])
	sh_arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
	var probe3 := ArrayMesh.new()
	probe3.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sh_arr)
	var sd3: Dictionary = RenderingServer.mesh_get_surface(probe3.get_rid(), 0)
	var fmt3: int = int(sd3.get("format", 0))
	var ok3: bool = (
		fmt3 == EXPECTED_FORMAT_SHADOW
		and RenderingServer.mesh_surface_get_format_vertex_stride(fmt3, 3) == 12
		and RenderingServer.mesh_surface_get_format_normal_tangent_stride(fmt3, 3) == 0
		and RenderingServer.mesh_surface_get_format_attribute_stride(fmt3, 3) == 0
	)
	if not (ok1 and ok2 and ok3):
		push_error("[ParametricCampus] Unexpected Godot surface formats: base=0x%x(exp 0x%x) uv2=0x%x(exp 0x%x) sh=0x%x(exp 0x%x)" % [fmt, EXPECTED_FORMAT, fmt2, EXPECTED_FORMAT_UV2, fmt3, EXPECTED_FORMAT_SHADOW])
	return ok1 and ok2 and ok3


static func _build_base_material(md: Dictionary) -> StandardMaterial3D:
	var sm := StandardMaterial3D.new()
	var mname: String = str(md.get("name", ""))
	sm.resource_name = mname
	var flags: int = int(md.get("flags", 0))
	var is_unlit := (flags & MAT_UNLIT) != 0
	var is_trans := (flags & MAT_TRANSPARENT) != 0
	var is_double := (flags & MAT_DOUBLE_SIDE) != 0
	var is_foliage := (flags & MAT_FOLIAGE) != 0
	var is_light := (flags & MAT_LIGHT) != 0
	var is_alpha := (flags & MAT_ALPHA_TEST) != 0
	var is_bark := (flags & MAT_BARK) != 0

	var col_arr: Array = md.get("color", [1.0, 1.0, 1.0, 1.0])
	var c_lin := Color(float(col_arr[0]), float(col_arr[1]), float(col_arr[2]), float(col_arr[3]))
	sm.albedo_color = c_lin.linear_to_srgb()
	sm.metallic = float(md.get("metalness", 0.0))

	var d_path: String = str(md.get("diffuse", ""))
	var n_path: String = str(md.get("normal", ""))
	var o_path: String = str(md.get("orm", ""))
	var has_nrm := not n_path.is_empty() and ResourceLoader.exists(n_path)
	sm.roughness = 1.0 if (has_nrm and (is_bark or is_foliage)) else float(md.get("roughness", 0.85))
	sm.vertex_color_is_srgb = false

	if not d_path.is_empty() and ResourceLoader.exists(d_path):
		sm.albedo_texture = load(d_path) as Texture2D
		if not bool(md.get("diffuseRepeat", true)):
			sm.texture_repeat = false
	elif has_nrm and not bool(md.get("normalRepeat", true)):
		sm.texture_repeat = false

	if has_nrm:
		sm.normal_enabled = true
		sm.normal_texture = load(n_path) as Texture2D
		sm.normal_scale = float(md.get("normalGain", 1.0))
		if not o_path.is_empty() and ResourceLoader.exists(o_path):
			sm.roughness_texture = load(o_path) as Texture2D
			sm.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN

	if is_double:
		sm.cull_mode = BaseMaterial3D.CULL_DISABLED

	if is_alpha:
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		sm.alpha_scissor_threshold = maxf(float(md.get("alphaTest", 0.40)), 0.40)
	elif is_trans:
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	if is_light:
		sm.emission_enabled = true
		sm.emission = sm.albedo_color
	elif is_unlit:
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return sm


static func build(bin_path: String = "res://assets/campus/campus_param.bin") -> Dictionary:
	var shell_root := Node3D.new()
	shell_root.name = "CampusShell"
	var indoor_root := Node3D.new()
	indoor_root.name = "CampusIndoor"
	var result := {"shell_root": shell_root, "indoor_root": indoor_root}

	if DisplayServer.get_name() == "headless":
		print("[ParametricCampus] Headless mode: skipped GPU mesh expansion")
		return result

	var t0_ms := Time.get_ticks_msec()
	if not FileAccess.file_exists(bin_path):
		push_error("[ParametricCampus] Missing %s" % bin_path)
		return result

	var fa := FileAccess.open(bin_path, FileAccess.READ)
	if fa == null:
		push_error("[ParametricCampus] Failed to open %s" % bin_path)
		return result

	var magic := fa.get_buffer(4).get_string_from_ascii()
	var version := int(fa.get_32())
	var num_prims := int(fa.get_32())
	var num_prim_verts := int(fa.get_32())
	var num_prim_indices := int(fa.get_32())
	var num_unique_insts := int(fa.get_32())
	var num_placements := int(fa.get_32())
	var num_cells := int(fa.get_32())
	var num_surfaces := int(fa.get_32())
	var max_surf_verts := int(fa.get_32())
	var max_surf_indices := int(fa.get_32())
	if magic != MAGIC or version != FORMAT_VERSION:
		fa.close()
		push_error("[ParametricCampus] Bad header magic=%s version=%d" % [magic, version])
		return result

	var toc: Array = []
	for _s in range(NUM_SECTIONS):
		var raw_sz := int(fa.get_32())
		var comp_sz := int(fa.get_32())
		toc.append([raw_sz, comp_sz])

	var raw_sections: Array[PackedByteArray] = []
	for s_idx in range(NUM_SECTIONS):
		var entry: Array = toc[s_idx]
		var raw_sz: int = int(entry[0])
		var comp_sz: int = int(entry[1])
		var comp_bytes := fa.get_buffer(comp_sz)
		var dec := comp_bytes.decompress(raw_sz, FileAccess.COMPRESSION_ZSTD)
		if dec.size() != raw_sz:
			fa.close()
			push_error("[ParametricCampus] Zstd decompress mismatch on section %d: got %d expected %d" % [s_idx, dec.size(), raw_sz])
			return result
		raw_sections.append(dec)
	fa.close()

	if not _verify_godot_surface_format():
		return result

	var meta_parsed: Variant = JSON.parse_string(raw_sections[6].get_string_from_utf8())
	if not (meta_parsed is Dictionary):
		push_error("[ParametricCampus] Invalid meta_json")
		return result
	var meta_dict: Dictionary = meta_parsed
	var plane_stride_u32: int = int(meta_dict.get("plane_stride_u32", 0))
	var cells_meta: Array = meta_dict.get("cells", [])
	var mats_meta: Array = meta_dict.get("materials", [])

	# Parse placements & surfaces metadata arrays for batch planning (zero per-vertex CPU work)
	var pl_bytes: PackedByteArray = raw_sections[4]
	var pl_u32 := pl_bytes.to_int32_array()
	var sf_bytes: PackedByteArray = raw_sections[5]
	var sf_u32 := sf_bytes.to_int32_array()
	var sf_f32 := sf_bytes.to_float32_array()

	var surfaces_info: Array = []
	surfaces_info.resize(num_surfaces)
	for si in range(num_surfaces):
		var uo := si * 12
		surfaces_info[si] = {
			"mat_idx": int(sf_u32[uo + 0]),
			"place_start": int(sf_u32[uo + 1]),
			"place_count": int(sf_u32[uo + 2]),
			"v_count": int(sf_u32[uo + 3]),
			"i_count": int(sf_u32[uo + 4]),
			"flags": int(sf_u32[uo + 5]),
			"aabb_min": Vector3(sf_f32[uo + 6], sf_f32[uo + 7], sf_f32[uo + 8]),
			"aabb_max": Vector3(sf_f32[uo + 9], sf_f32[uo + 10], sf_f32[uo + 11]),
		}

	# Initialize local RenderingDevice for one-shot GPU expansion
	var rd := RenderingServer.create_local_rendering_device()
	if rd == null:
		push_error("[ParametricCampus] create_local_rendering_device() returned null")
		return result

	var sh_expand := _compile_shader(rd, EXPAND_VERTS_SHADER_SRC, "expand_verts")
	var sh_strip := _compile_shader(rd, STRIP_BOTTOM_CAP_SHADER_SRC, "strip_bottom_cap")
	var sh_weld := _compile_shader(rd, WELD_SHADOW_SHADER_SRC, "weld_shadow")
	var sh_lod := _compile_shader(rd, EXPAND_LOD_IDX_SHADER_SRC, "expand_lod_idx")
	var sh_pack := _compile_shader(rd, PACK_IDX_SHADER_SRC, "pack_idx")
	if not sh_expand.is_valid() or not sh_strip.is_valid() or not sh_weld.is_valid() or not sh_lod.is_valid() or not sh_pack.is_valid():
		if sh_expand.is_valid(): rd.free_rid(sh_expand)
		if sh_strip.is_valid(): rd.free_rid(sh_strip)
		if sh_weld.is_valid(): rd.free_rid(sh_weld)
		if sh_lod.is_valid(): rd.free_rid(sh_lod)
		if sh_pack.is_valid(): rd.free_rid(sh_pack)
		rd.free()
		return result

	var pl_expand := rd.compute_pipeline_create(sh_expand)
	var pl_strip := rd.compute_pipeline_create(sh_strip)
	var pl_weld := rd.compute_pipeline_create(sh_weld)
	var pl_lod := rd.compute_pipeline_create(sh_lod)
	var pl_pack := rd.compute_pipeline_create(sh_pack)

	# Build bit-exact IEEE-754 per-primitive corner weld table once on CPU (~2744 prims) for ShadowProxy merging
	var pd_u32 := raw_sections[0].to_int32_array()
	var pv_u32 := raw_sections[1].to_int32_array()
	var soa_bytes: PackedByteArray = raw_sections[3]
	var plane_stride_bytes: int = plane_stride_u32 * 4
	var soa_pid_b0: int = (34 * 4 + 0) * plane_stride_bytes
	var soa_pid_b1: int = (34 * 4 + 1) * plane_stride_bytes
	var soa_pid_b2: int = (34 * 4 + 2) * plane_stride_bytes

	var sh_prim_vo := PackedInt32Array()
	var sh_prim_vc_orig := PackedInt32Array()
	var sh_prim_ic := PackedInt32Array()
	var sh_prim_uoff := PackedInt32Array()
	var sh_prim_uvc := PackedInt32Array()
	sh_prim_vo.resize(num_prims)
	sh_prim_vc_orig.resize(num_prims)
	sh_prim_ic.resize(num_prims)
	sh_prim_uoff.resize(num_prims)
	sh_prim_uvc.resize(num_prims)
	var sh_first_orig_v := PackedInt32Array()
	var sh_orig_to_uniq := PackedInt32Array()
	sh_orig_to_uniq.resize(maxi(1, num_prim_verts))
	for pid in range(num_prims):
		var vo_p: int = int(pd_u32[pid * 4 + 0])
		var vc_p: int = int(pd_u32[pid * 4 + 1])
		var ic_p: int = int(pd_u32[pid * 4 + 3])
		sh_prim_vo[pid] = vo_p
		sh_prim_vc_orig[pid] = vc_p
		sh_prim_ic[pid] = ic_p
		var uoff_p: int = sh_first_orig_v.size()
		sh_prim_uoff[pid] = uoff_p
		if vc_p <= 0:
			sh_prim_uvc[pid] = 0
			continue
		var seen_pos: Dictionary = {}
		var u_cnt: int = 0
		for lv in range(vc_p):
			var fb: int = (vo_p + lv) * 11
			var bx: int = int(pv_u32[fb + 0])
			var by: int = int(pv_u32[fb + 1])
			var bz: int = int(pv_u32[fb + 2])
			if bx == -2147483648:
				bx = 0
			if by == -2147483648:
				by = 0
			if bz == -2147483648:
				bz = 0
			var pk := Vector3i(bx, by, bz)
			var u_idx: int = 0
			if seen_pos.has(pk):
				u_idx = int(seen_pos[pk])
			else:
				u_idx = u_cnt
				seen_pos[pk] = u_idx
				sh_first_orig_v.append(lv)
				u_cnt += 1
			sh_orig_to_uniq[vo_p + lv] = u_idx
		sh_prim_uvc[pid] = u_cnt
	if sh_first_orig_v.is_empty():
		sh_first_orig_v.append(0)
	var first_orig_bytes := sh_first_orig_v.to_byte_array()
	var orig_to_uniq_bytes := sh_orig_to_uniq.to_byte_array()
	var buf_first_orig_v := rd.storage_buffer_create(first_orig_bytes.size(), first_orig_bytes)
	var buf_orig_to_uniq := rd.storage_buffer_create(orig_to_uniq_bytes.size(), orig_to_uniq_bytes)

	# Pre-compute welded shadow vertex counts strictly for multi-surface bt in (0, 1) ShadowProxy cells
	var surf_is_shadow := PackedByteArray()
	surf_is_shadow.resize(num_surfaces)
	surf_is_shadow.fill(0)
	var surf_sh_vc := PackedInt32Array()
	surf_sh_vc.resize(num_surfaces)
	var surf_cell_sh_voff := PackedInt32Array()
	surf_cell_sh_voff.resize(num_surfaces)
	var cell_use_proxy := PackedByteArray()
	cell_use_proxy.resize(cells_meta.size())
	cell_use_proxy.fill(0)
	var cell_sh_tot_vc := PackedInt32Array()
	cell_sh_tot_vc.resize(cells_meta.size())
	var cell_sh_tot_ic := PackedInt32Array()
	cell_sh_tot_ic.resize(cells_meta.size())

	for ci_pre in range(cells_meta.size()):
		var c_pre: Dictionary = cells_meta[ci_pre]
		var bt_pre: int = int(c_pre["bucket"])
		if bt_pre != 0 and bt_pre != 1:
			continue
		var ss_pre: int = int(c_pre["surface_start"])
		var sc_pre: int = int(c_pre["surface_count"])
		var non_empty_sc: int = 0
		for off_cnt in range(sc_pre):
			var s_cnt: Dictionary = surfaces_info[ss_pre + off_cnt]
			if int(s_cnt["v_count"]) > 0 and int(s_cnt["i_count"]) > 0:
				non_empty_sc += 1
		if non_empty_sc < 2:
			continue
		cell_use_proxy[ci_pre] = 1
		var c_sh_v: int = 0
		var c_sh_i: int = 0
		for off_pre in range(sc_pre):
			var si_pre: int = ss_pre + off_pre
			var s_pre: Dictionary = surfaces_info[si_pre]
			var vc_pre: int = int(s_pre["v_count"])
			var ic_pre: int = int(s_pre["i_count"])
			if vc_pre == 0 or ic_pre == 0:
				continue
			surf_is_shadow[si_pre] = 1
			var ps_pre: int = int(s_pre["place_start"])
			var pc_pre: int = int(s_pre["place_count"])
			var sh_v_sum: int = 0
			for pi_pre in range(pc_pre):
				var p_idx_pre: int = ps_pre + pi_pre
				var istart_pre: int = int(pl_u32[p_idx_pre * 24 + 16])
				var icnt_pre: int = int(pl_u32[p_idx_pre * 24 + 17])
				for li_pre in range(icnt_pre):
					var gid_pre: int = istart_pre + li_pre
					var pid_pre: int = int(soa_bytes[soa_pid_b0 + gid_pre]) | (int(soa_bytes[soa_pid_b1 + gid_pre]) << 8) | (int(soa_bytes[soa_pid_b2 + gid_pre]) << 8 * 2)
					sh_v_sum += int(sh_prim_uvc[pid_pre])
			surf_sh_vc[si_pre] = sh_v_sum
			surf_cell_sh_voff[si_pre] = c_sh_v
			c_sh_v += sh_v_sum
			c_sh_i += ic_pre
		cell_sh_tot_vc[ci_pre] = c_sh_v
		cell_sh_tot_ic[ci_pre] = c_sh_i

	var buf_prim_descs := rd.storage_buffer_create(raw_sections[0].size(), raw_sections[0])
	var buf_prim_verts := rd.storage_buffer_create(raw_sections[1].size(), raw_sections[1])
	var buf_prim_indices := rd.storage_buffer_create(raw_sections[2].size(), raw_sections[2])
	var buf_soa := rd.storage_buffer_create(raw_sections[3].size(), raw_sections[3])
	var buf_placements := rd.storage_buffer_create(pl_bytes.size(), pl_bytes)

	var uv2_pack: PackedByteArray = raw_sections[7]
	var num_inst_uv2_off: int = int(uv2_pack.decode_u32(0))
	var num_uv2_rects: int = int(uv2_pack.decode_u32(4))
	var off_end: int = 8 + num_inst_uv2_off * 4
	var rects_end: int = off_end + num_uv2_rects * 8
	var inst_uv2_off_bytes: PackedByteArray = uv2_pack.slice(8, off_end) if num_inst_uv2_off > 0 else PackedByteArray([0, 0, 0, 0])
	var uv2_rects_bytes: PackedByteArray = uv2_pack.slice(off_end, rects_end) if num_uv2_rects > 0 else PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0])
	var buf_inst_uv2_off := rd.storage_buffer_create(inst_uv2_off_bytes.size(), inst_uv2_off_bytes)
	var buf_uv2_rects := rd.storage_buffer_create(uv2_rects_bytes.size(), uv2_rects_bytes)

	# Parse optional Format v2 "LOD2" shared-vertex LOD trailer in Section 7
	var has_lod_pack: bool = false
	var prim_lod_bytes := PackedByteArray()
	prim_lod_bytes.resize(16)
	var inst_lod2_bytes := PackedByteArray()
	inst_lod2_bytes.resize(4)
	var surf_has_l1 := PackedByteArray()
	surf_has_l1.resize(num_surfaces)
	surf_has_l1.fill(0)
	var surf_has_l2 := PackedByteArray()
	surf_has_l2.resize(num_surfaces)
	surf_has_l2.fill(0)
	var surf_l1_ic := PackedInt32Array()
	surf_l1_ic.resize(num_surfaces)
	var surf_l2_ic := PackedInt32Array()
	surf_l2_ic.resize(num_surfaces)
	var surf_l1_edge := PackedFloat32Array()
	surf_l1_edge.resize(num_surfaces)
	var surf_l2_edge := PackedFloat32Array()
	surf_l2_edge.resize(num_surfaces)

	if uv2_pack.size() >= rects_end + 16:
		var lod_magic: String = uv2_pack.slice(rects_end, rects_end + 4).get_string_from_ascii()
		var lod_nprims: int = int(uv2_pack.decode_u32(rects_end + 4))
		var lod_nuinst: int = int(uv2_pack.decode_u32(rects_end + 8))
		var lod_nsurfs: int = int(uv2_pack.decode_u32(rects_end + 12))
		var exp_lod_end: int = rects_end + 16 + num_prims * 16 + num_unique_insts * 4 + num_surfaces * 16
		if lod_magic == "LOD2" and lod_nprims == num_prims and lod_nuinst == num_unique_insts and lod_nsurfs == num_surfaces and uv2_pack.size() >= exp_lod_end:
			has_lod_pack = true
			var p0_lod: int = rects_end + 16
			var p1_lod: int = p0_lod + num_prims * 16
			var p2_lod: int = p1_lod + num_unique_insts * 4
			var p3_lod: int = p2_lod + num_surfaces * 16
			if num_prims > 0:
				prim_lod_bytes = uv2_pack.slice(p0_lod, p1_lod)
			if num_unique_insts > 0:
				inst_lod2_bytes = uv2_pack.slice(p1_lod, p2_lod)
			var surf_lod_raw: PackedByteArray = uv2_pack.slice(p2_lod, p3_lod)
			for si_l in range(num_surfaces):
				var base_l: int = si_l * 16
				var raw_l1: int = int(surf_lod_raw.decode_u32(base_l + 0))
				var raw_l2: int = int(surf_lod_raw.decode_u32(base_l + 4))
				if raw_l1 != 0xFFFFFFFF:
					surf_has_l1[si_l] = 1
					surf_l1_ic[si_l] = raw_l1
				if raw_l2 != 0xFFFFFFFF:
					surf_has_l2[si_l] = 1
					surf_l2_ic[si_l] = raw_l2
				surf_l1_edge[si_l] = float(surf_lod_raw.decode_float(base_l + 8))
				surf_l2_edge[si_l] = float(surf_lod_raw.decode_float(base_l + 12))

	var buf_prim_lod_descs := rd.storage_buffer_create(prim_lod_bytes.size(), prim_lod_bytes)
	var buf_inst_lod2_off := rd.storage_buffer_create(inst_lod2_bytes.size(), inst_lod2_bytes)

	# Build base material cache once
	var base_mats: Array[StandardMaterial3D] = []
	base_mats.resize(mats_meta.size())
	for mi_idx in range(mats_meta.size()):
		var md: Dictionary = mats_meta[mi_idx]
		base_mats[mi_idx] = _build_base_material(md)

	# Plan batches bounded by BATCH_VERT_BUDGET so iGPU peak scratch stays ~24-40 MiB
	var batches: Array = []
	var cur_batch: Array = []
	var cur_v := 0
	var cur_i := 0
	var max_batch_v := maxi(1, max_surf_verts)
	var max_batch_attr_w := maxi(1, max_surf_verts * 5)
	var max_batch_i := maxi(1, max_surf_indices)
	var max_batch_packed_w := maxi(1, max_surf_indices)
	var max_work_items := 1
	var max_strip_tasks := 1
	var max_pack_tasks := 1
	var max_surfs_in_batch := 1
	var max_sh_batch_v := 1
	var max_sh_batch_i := 1
	var max_sh_batch_packed_w := 1
	var max_sh_work_items := 1
	var max_sh_pack_tasks := 1
	var max_lod_batch_i := 1
	var max_lod_batch_packed_w := 1
	var max_lod_work_items := 1
	var max_lod_strip_tasks := 1
	var max_lod_pack_tasks := 1

	for ci in range(cells_meta.size()):
		var cell: Dictionary = cells_meta[ci]
		var s_start: int = int(cell["surface_start"])
		var s_count: int = int(cell["surface_count"])
		var c_uv2: bool = bool(cell.get("has_uv2", false))
		for off in range(s_count):
			var si := s_start + off
			var sinfo: Dictionary = surfaces_info[si]
			var vc: int = int(sinfo["v_count"])
			var ic: int = int(sinfo["i_count"])
			if vc == 0 or ic == 0:
				continue
			if not cur_batch.is_empty() and (cur_v + vc > maxi(BATCH_VERT_BUDGET, max_surf_verts)):
				batches.append(cur_batch)
				cur_batch = []
				cur_v = 0
				cur_i = 0
			cur_batch.append({"cell_idx": ci, "surf_idx": si, "has_uv2": c_uv2})
			cur_v += vc
			cur_i += ic
	if not cur_batch.is_empty():
		batches.append(cur_batch)

	for b in batches:
		var bv := 0
		var baw := 0
		var bi := 0
		var bp := 0
		var bw := 0
		var bs := 0
		var b_sh_v := 0
		var b_sh_i := 0
		var b_sh_p := 0
		var b_sh_w := 0
		var b_sh_pt := 0
		var b_lod_i := 0
		var b_lod_p := 0
		var b_lod_w := 0
		var b_lod_s := 0
		var b_lod_pt := 0
		for item in b:
			var it_d: Dictionary = item
			var ci_b: int = int(it_d["cell_idx"])
			var si_b: int = int(it_d["surf_idx"])
			var sinfo: Dictionary = surfaces_info[si_b]
			var vc: int = int(sinfo["v_count"])
			var ic: int = int(sinfo["i_count"])
			var p_start: int = int(sinfo["place_start"])
			var p_cnt: int = int(sinfo["place_count"])
			bv += vc
			baw += vc * (5 if bool(it_d["has_uv2"]) else 3)
			bi += ic
			var is_u16 := vc <= 65536
			bp += ((ic + 1) >> 1) if is_u16 else ic
			var s_wi := 0
			for pi in range(p_cnt):
				s_wi += int(pl_u32[(p_start + pi) * 24 + 17]) # inst_count
			bw += s_wi
			var need_strip: bool = (int(sinfo["flags"]) & PLACE_FLAG_STRIP_BOTTOM_CAP) != 0
			if need_strip:
				bs += 1
			if surf_is_shadow[si_b] != 0:
				var svc: int = int(surf_sh_vc[si_b])
				b_sh_v += svc
				b_sh_w += s_wi
				b_sh_i += ic
				var sh_c_u16: bool = int(cell_sh_tot_vc[ci_b]) <= 65536
				b_sh_p += ((ic + 1) >> 1) if sh_c_u16 else ic
				b_sh_pt += 1
			if has_lod_pack:
				var l1_active: bool = (surf_has_l1[si_b] != 0) and (int(surf_l1_ic[si_b]) > 0)
				var l2_active: bool = (surf_has_l2[si_b] != 0) and (int(surf_l2_ic[si_b]) > 0)
				if l1_active or l2_active:
					b_lod_w += s_wi
				if l1_active:
					var l1c: int = int(surf_l1_ic[si_b])
					b_lod_i += l1c
					b_lod_p += ((l1c + 1) >> 1) if is_u16 else l1c
					b_lod_pt += 1
					if need_strip:
						b_lod_s += 1
				if l2_active:
					var l2c: int = int(surf_l2_ic[si_b])
					b_lod_i += l2c
					b_lod_p += ((l2c + 1) >> 1) if is_u16 else l2c
					b_lod_pt += 1
					if need_strip:
						b_lod_s += 1
		max_batch_v = maxi(max_batch_v, bv)
		max_batch_attr_w = maxi(max_batch_attr_w, baw)
		max_batch_i = maxi(max_batch_i, bi)
		max_batch_packed_w = maxi(max_batch_packed_w, bp)
		max_work_items = maxi(max_work_items, bw)
		max_strip_tasks = maxi(max_strip_tasks, bs)
		max_pack_tasks = maxi(max_pack_tasks, b.size())
		max_surfs_in_batch = maxi(max_surfs_in_batch, b.size())
		max_sh_batch_v = maxi(max_sh_batch_v, b_sh_v)
		max_sh_batch_i = maxi(max_sh_batch_i, b_sh_i)
		max_sh_batch_packed_w = maxi(max_sh_batch_packed_w, b_sh_p)
		max_sh_work_items = maxi(max_sh_work_items, b_sh_w)
		max_sh_pack_tasks = maxi(max_sh_pack_tasks, b_sh_pt)
		max_lod_batch_i = maxi(max_lod_batch_i, b_lod_i)
		max_lod_batch_packed_w = maxi(max_lod_batch_packed_w, b_lod_p)
		max_lod_work_items = maxi(max_lod_work_items, b_lod_w)
		max_lod_strip_tasks = maxi(max_lod_strip_tasks, b_lod_s)
		max_lod_pack_tasks = maxi(max_lod_pack_tasks, b_lod_pt)

	# Allocate reusable output & scratch buffers once
	var buf_out_pos := rd.storage_buffer_create(max_batch_v * 12)
	var buf_out_nt := rd.storage_buffer_create(max_batch_v * 8)
	var buf_out_attr := rd.storage_buffer_create(max_batch_attr_w * 4)
	var buf_out_idx_u32 := rd.storage_buffer_create(max_batch_i * 4)
	var buf_out_idx_packed := rd.storage_buffer_create(max_batch_packed_w * 4)

	var buf_work_items := rd.storage_buffer_create(max_work_items * 16)
	var buf_surf_descs := rd.storage_buffer_create(max_surfs_in_batch * 32)
	var buf_strip_tasks := rd.storage_buffer_create(max_strip_tasks * 16)
	var buf_pack_tasks := rd.storage_buffer_create(max_pack_tasks * 16)

	var buf_sh_work_items := rd.storage_buffer_create(max_sh_work_items * 48)
	var buf_sh_out_pos := rd.storage_buffer_create(max_sh_batch_v * 12)
	var buf_sh_out_idx_u32 := rd.storage_buffer_create(max_sh_batch_i * 4)
	var buf_sh_out_idx_packed := rd.storage_buffer_create(max_sh_batch_packed_w * 4)
	var buf_sh_pack_tasks := rd.storage_buffer_create(max_sh_pack_tasks * 16)

	var buf_lod_work_items := rd.storage_buffer_create(max_lod_work_items * 16)
	var buf_lod_out_idx_u32 := rd.storage_buffer_create(max_lod_batch_i * 4)
	var buf_lod_out_idx_packed := rd.storage_buffer_create(max_lod_batch_packed_w * 4)
	var buf_lod_strip_tasks := rd.storage_buffer_create(max_lod_strip_tasks * 16)
	var buf_lod_pack_tasks := rd.storage_buffer_create(max_lod_pack_tasks * 16)

	var u_set_expand := rd.uniform_set_create([
		_make_u(0, buf_prim_descs),
		_make_u(1, buf_prim_verts),
		_make_u(2, buf_prim_indices),
		_make_u(3, buf_soa),
		_make_u(4, buf_placements),
		_make_u(5, buf_work_items),
		_make_u(6, buf_surf_descs),
		_make_u(7, buf_out_pos),
		_make_u(8, buf_out_nt),
		_make_u(9, buf_out_attr),
		_make_u(10, buf_out_idx_u32),
		_make_u(11, buf_inst_uv2_off),
		_make_u(12, buf_uv2_rects),
	], sh_expand, 0)
	var u_set_strip := rd.uniform_set_create([
		_make_u(0, buf_strip_tasks),
		_make_u(1, buf_out_pos),
		_make_u(2, buf_out_idx_u32),
	], sh_strip, 0)
	var u_set_pack := rd.uniform_set_create([
		_make_u(0, buf_pack_tasks),
		_make_u(1, buf_out_idx_u32),
		_make_u(2, buf_out_idx_packed),
	], sh_pack, 0)
	var u_set_weld := rd.uniform_set_create([
		_make_u(0, buf_sh_work_items),
		_make_u(1, buf_first_orig_v),
		_make_u(2, buf_orig_to_uniq),
		_make_u(3, buf_out_pos),
		_make_u(4, buf_out_idx_u32),
		_make_u(5, buf_sh_out_pos),
		_make_u(6, buf_sh_out_idx_u32),
	], sh_weld, 0)
	var u_set_sh_pack := rd.uniform_set_create([
		_make_u(0, buf_sh_pack_tasks),
		_make_u(1, buf_sh_out_idx_u32),
		_make_u(2, buf_sh_out_idx_packed),
	], sh_pack, 0)
	var u_set_lod := rd.uniform_set_create([
		_make_u(0, buf_prim_lod_descs),
		_make_u(1, buf_prim_indices),
		_make_u(2, buf_soa),
		_make_u(3, buf_inst_lod2_off),
		_make_u(4, buf_placements),
		_make_u(5, buf_lod_work_items),
		_make_u(6, buf_lod_out_idx_u32),
	], sh_lod, 0)
	var u_set_lod_strip := rd.uniform_set_create([
		_make_u(0, buf_lod_strip_tasks),
		_make_u(1, buf_out_pos),
		_make_u(2, buf_lod_out_idx_u32),
	], sh_strip, 0)
	var u_set_lod_pack := rd.uniform_set_create([
		_make_u(0, buf_lod_pack_tasks),
		_make_u(1, buf_lod_out_idx_u32),
		_make_u(2, buf_lod_out_idx_packed),
	], sh_pack, 0)

	# Collect per-cell surface dicts to assemble one ArrayMesh (+ single-surface ShadowProxy) per cell
	var cell_surfaces: Array = []
	var cell_proxy_vdata: Array = []
	var cell_proxy_idata: Array = []
	var cell_aabb_min: Array = []
	var cell_aabb_max: Array = []
	cell_surfaces.resize(cells_meta.size())
	cell_proxy_vdata.resize(cells_meta.size())
	cell_proxy_idata.resize(cells_meta.size())
	cell_aabb_min.resize(cells_meta.size())
	cell_aabb_max.resize(cells_meta.size())
	for ci in range(cells_meta.size()):
		cell_surfaces[ci] = []
		cell_proxy_vdata[ci] = PackedByteArray()
		cell_proxy_idata[ci] = PackedByteArray()
		cell_aabb_min[ci] = Vector3(1e30, 1e30, 1e30)
		cell_aabb_max[ci] = Vector3(-1e30, -1e30, -1e30)

	var total_verts := 0
	var total_indices := 0
	var total_surfs := 0
	var total_sh_verts := 0
	var total_lod1_surfs := 0
	var total_lod2_surfs := 0
	var total_lod_idx_bytes := 0
	var degen_u16 := PackedByteArray()
	degen_u16.resize(6)
	var degen_u32 := PackedByteArray()
	degen_u32.resize(12)

	var pc_buf := PackedByteArray()
	pc_buf.resize(16)

	for b in batches:
		var batch_len: int = b.size()
		var batch_wi_cnt := 0
		for bi_cnt_idx in range(batch_len):
			var sinfo_c: Dictionary = surfaces_info[int((b[bi_cnt_idx] as Dictionary)["surf_idx"])]
			var ps_c: int = int(sinfo_c["place_start"])
			var pc_c: int = int(sinfo_c["place_count"])
			for pi_c in range(pc_c):
				batch_wi_cnt += int(pl_u32[(ps_c + pi_c) * 24 + 17])

		var wi_arr := PackedInt32Array()
		wi_arr.resize(batch_wi_cnt * 4)
		var wi_off := 0
		var sd_arr := PackedInt32Array()
		sd_arr.resize(batch_len * 8)
		var st_arr := PackedInt32Array()
		var pk_arr := PackedInt32Array()
		pk_arr.resize(batch_len * 4)
		var sh_wi_arr := PackedInt32Array()
		var sh_pk_arr := PackedInt32Array()
		var lod_wi_arr := PackedInt32Array()
		var lod_st_arr := PackedInt32Array()
		var lod_pk_arr := PackedInt32Array()

		var slices: Array = []
		slices.resize(batch_len)

		var v_cursor := 0
		var attr_w_cursor := 0
		var i_cursor := 0
		var packed_word_cursor := 0
		var max_strip_tris := 0
		var max_pack_words := 0
		var sh_v_cursor := 0
		var sh_i_cursor := 0
		var sh_packed_word_cursor := 0
		var max_sh_pack_words := 0
		var lod_i_cursor := 0
		var lod_packed_word_cursor := 0
		var max_lod_strip_tris := 0
		var max_lod_pack_words := 0

		for bi_idx in range(batch_len):
			var item: Dictionary = b[bi_idx]
			var ci: int = int(item["cell_idx"])
			var si: int = int(item["surf_idx"])
			var has_uv2: bool = bool(item["has_uv2"])
			var attr_stride_w: int = 5 if has_uv2 else 3
			var sinfo: Dictionary = surfaces_info[si]
			var vc: int = int(sinfo["v_count"])
			var ic: int = int(sinfo["i_count"])
			var s_flags: int = int(sinfo["flags"])
			var p_start: int = int(sinfo["place_start"])
			var p_cnt: int = int(sinfo["place_count"])
			var is_u16 := vc <= 65536
			var pack_words := ((ic + 1) >> 1) if is_u16 else ic

			sd_arr[bi_idx * 8 + 0] = v_cursor
			sd_arr[bi_idx * 8 + 1] = i_cursor
			sd_arr[bi_idx * 8 + 2] = vc
			sd_arr[bi_idx * 8 + 3] = 1 if (s_flags & PLACE_FLAG_STRIP_BOTTOM_CAP) != 0 else 0
			sd_arr[bi_idx * 8 + 4] = attr_w_cursor
			sd_arr[bi_idx * 8 + 5] = 1 if has_uv2 else 0
			sd_arr[bi_idx * 8 + 6] = 0
			sd_arr[bi_idx * 8 + 7] = 0

			for pi in range(p_cnt):
				var p_idx := p_start + pi
				var icnt_p := int(pl_u32[p_idx * 24 + 17])
				for li in range(icnt_p):
					wi_arr[wi_off + 0] = p_idx
					wi_arr[wi_off + 1] = li
					wi_arr[wi_off + 2] = bi_idx
					wi_arr[wi_off + 3] = 0
					wi_off += 4

			var is_sh_surf: bool = (surf_is_shadow[si] != 0)
			var sh_vc_s := 0
			var sh_v_base_s := sh_v_cursor
			var sh_cell_pwb := 0
			var sh_cell_pbl := 0
			if is_sh_surf:
				sh_vc_s = int(surf_sh_vc[si])
				var sh_cell_i_base := sh_i_cursor
				sh_i_cursor += ic
				var c_v_off: int = int(surf_cell_sh_voff[si])
				var orig_surf_v_cur := 0
				var orig_surf_i_cur := 0
				var sh_surf_v_cur := 0
				var sh_surf_i_cur := 0
				for pi_s in range(p_cnt):
					var p_idx_s := p_start + pi_s
					var istart_s := int(pl_u32[p_idx_s * 24 + 16])
					var icnt_s := int(pl_u32[p_idx_s * 24 + 17])
					for li_s in range(icnt_s):
						var gid_s := istart_s + li_s
						var pid_s: int = int(soa_bytes[soa_pid_b0 + gid_s]) | (int(soa_bytes[soa_pid_b1 + gid_s]) << 8) | (int(soa_bytes[soa_pid_b2 + gid_s]) << 16)
						var orig_vc_i: int = int(sh_prim_vc_orig[pid_s])
						var ic_i: int = int(sh_prim_ic[pid_s])
						var uvc_i: int = int(sh_prim_uvc[pid_s])
						var uoff_i: int = int(sh_prim_uoff[pid_s])
						var ovo_i: int = int(sh_prim_vo[pid_s])
						# w0: srcDstVBase, shDstVBase, uOff, uVCnt
						sh_wi_arr.append(v_cursor + orig_surf_v_cur)
						sh_wi_arr.append(sh_v_base_s + sh_surf_v_cur)
						sh_wi_arr.append(uoff_i)
						sh_wi_arr.append(uvc_i)
						# w1: srcDstIBase, iCnt, surfLocalVBase, origVo
						sh_wi_arr.append(i_cursor + orig_surf_i_cur)
						sh_wi_arr.append(ic_i)
						sh_wi_arr.append(orig_surf_v_cur)
						sh_wi_arr.append(ovo_i)
						# w2: shCellIBase, shCellLocalVBase, 0, 0
						sh_wi_arr.append(sh_cell_i_base + sh_surf_i_cur)
						sh_wi_arr.append(c_v_off + sh_surf_v_cur)
						sh_wi_arr.append(0)
						sh_wi_arr.append(0)
						orig_surf_v_cur += orig_vc_i
						orig_surf_i_cur += ic_i
						sh_surf_v_cur += uvc_i
						sh_surf_i_cur += ic_i
				sh_v_cursor += sh_vc_s
				var sh_c_u16 := int(cell_sh_tot_vc[ci]) <= 65536
				var sh_c_pw := ((ic + 1) >> 1) if sh_c_u16 else ic
				sh_pk_arr.append(sh_cell_i_base)
				sh_pk_arr.append(ic)
				sh_pk_arr.append(sh_packed_word_cursor)
				sh_pk_arr.append(1 if sh_c_u16 else 0)
				sh_cell_pwb = sh_packed_word_cursor
				sh_cell_pbl = ic * (2 if sh_c_u16 else 4)
				sh_packed_word_cursor += sh_c_pw
				max_sh_pack_words = maxi(max_sh_pack_words, sh_c_pw)

			if (s_flags & PLACE_FLAG_STRIP_BOTTOM_CAP) != 0:
				var tri_cnt := ic / 3
				if tri_cnt > 0:
					st_arr.append(i_cursor)
					st_arr.append(tri_cnt)
					st_arr.append(v_cursor)
					st_arr.append(0)
					max_strip_tris = maxi(max_strip_tris, tri_cnt)

			var has_l1_s: bool = has_lod_pack and (surf_has_l1[si] != 0)
			var has_l2_s: bool = has_lod_pack and (surf_has_l2[si] != 0)
			var l1_ic_s: int = int(surf_l1_ic[si]) if has_l1_s else 0
			var l2_ic_s: int = int(surf_l2_ic[si]) if has_l2_s else 0
			var l1_i_base_s: int = -1
			var l2_i_base_s: int = -1
			var l1_pwb_s: int = 0
			var l1_pbl_s: int = 0
			var l2_pwb_s: int = 0
			var l2_pbl_s: int = 0
			if has_l1_s and l1_ic_s > 0:
				l1_i_base_s = lod_i_cursor
				lod_i_cursor += l1_ic_s
				var l1_pw: int = ((l1_ic_s + 1) >> 1) if is_u16 else l1_ic_s
				lod_pk_arr.append(l1_i_base_s)
				lod_pk_arr.append(l1_ic_s)
				lod_pk_arr.append(lod_packed_word_cursor)
				lod_pk_arr.append(1 if is_u16 else 0)
				l1_pwb_s = lod_packed_word_cursor
				l1_pbl_s = l1_ic_s * (2 if is_u16 else 4)
				lod_packed_word_cursor += l1_pw
				max_lod_pack_words = maxi(max_lod_pack_words, l1_pw)
				if (s_flags & PLACE_FLAG_STRIP_BOTTOM_CAP) != 0:
					var l1_tris: int = l1_ic_s / 3
					if l1_tris > 0:
						lod_st_arr.append(l1_i_base_s)
						lod_st_arr.append(l1_tris)
						lod_st_arr.append(v_cursor)
						lod_st_arr.append(0)
						max_lod_strip_tris = maxi(max_lod_strip_tris, l1_tris)
			if has_l2_s and l2_ic_s > 0:
				l2_i_base_s = lod_i_cursor
				lod_i_cursor += l2_ic_s
				var l2_pw: int = ((l2_ic_s + 1) >> 1) if is_u16 else l2_ic_s
				lod_pk_arr.append(l2_i_base_s)
				lod_pk_arr.append(l2_ic_s)
				lod_pk_arr.append(lod_packed_word_cursor)
				lod_pk_arr.append(1 if is_u16 else 0)
				l2_pwb_s = lod_packed_word_cursor
				l2_pbl_s = l2_ic_s * (2 if is_u16 else 4)
				lod_packed_word_cursor += l2_pw
				max_lod_pack_words = maxi(max_lod_pack_words, l2_pw)
				if (s_flags & PLACE_FLAG_STRIP_BOTTOM_CAP) != 0:
					var l2_tris: int = l2_ic_s / 3
					if l2_tris > 0:
						lod_st_arr.append(l2_i_base_s)
						lod_st_arr.append(l2_tris)
						lod_st_arr.append(v_cursor)
						lod_st_arr.append(0)
						max_lod_strip_tris = maxi(max_lod_strip_tris, l2_tris)
			if l1_i_base_s >= 0 or l2_i_base_s >= 0:
				for pi_l in range(p_cnt):
					var p_idx_l: int = p_start + pi_l
					var icnt_l: int = int(pl_u32[p_idx_l * 24 + 17])
					for li_l in range(icnt_l):
						lod_wi_arr.append(p_idx_l)
						lod_wi_arr.append(li_l)
						lod_wi_arr.append(l1_i_base_s)
						lod_wi_arr.append(l2_i_base_s)

			pk_arr[bi_idx * 4 + 0] = i_cursor
			pk_arr[bi_idx * 4 + 1] = ic
			pk_arr[bi_idx * 4 + 2] = packed_word_cursor
			pk_arr[bi_idx * 4 + 3] = 1 if is_u16 else 0
			max_pack_words = maxi(max_pack_words, pack_words)

			slices[bi_idx] = {
				"cell_idx": ci,
				"surf_idx": si,
				"v_base": v_cursor,
				"attr_w_base": attr_w_cursor,
				"has_uv2": has_uv2,
				"v_count": vc,
				"i_count": ic,
				"is_u16": is_u16,
				"packed_word_base": packed_word_cursor,
				"packed_byte_len": ic * (2 if is_u16 else 4),
				"is_sh": is_sh_surf,
				"sh_v_base": sh_v_base_s,
				"sh_vc": sh_vc_s,
				"sh_cell_pwb": sh_cell_pwb,
				"sh_cell_pbl": sh_cell_pbl,
				"has_l1": has_l1_s,
				"has_l2": has_l2_s,
				"l1_ic": l1_ic_s,
				"l2_ic": l2_ic_s,
				"l1_pwb": l1_pwb_s,
				"l1_pbl": l1_pbl_s,
				"l2_pwb": l2_pwb_s,
				"l2_pbl": l2_pbl_s,
			}
			v_cursor += vc
			attr_w_cursor += vc * attr_stride_w
			i_cursor += ic
			packed_word_cursor += pack_words

		var wi_bytes := wi_arr.to_byte_array()
		var sd_bytes := sd_arr.to_byte_array()
		var pk_bytes := pk_arr.to_byte_array()
		rd.buffer_update(buf_work_items, 0, wi_bytes.size(), wi_bytes)
		rd.buffer_update(buf_surf_descs, 0, sd_bytes.size(), sd_bytes)
		rd.buffer_update(buf_pack_tasks, 0, pk_bytes.size(), pk_bytes)
		var strip_cnt := st_arr.size() / 4
		if strip_cnt > 0:
			var st_bytes := st_arr.to_byte_array()
			rd.buffer_update(buf_strip_tasks, 0, st_bytes.size(), st_bytes)
		var sh_work_cnt := sh_wi_arr.size() / 12
		var sh_pack_cnt := sh_pk_arr.size() / 4
		if sh_work_cnt > 0:
			var sh_wi_bytes := sh_wi_arr.to_byte_array()
			var sh_pk_bytes := sh_pk_arr.to_byte_array()
			rd.buffer_update(buf_sh_work_items, 0, sh_wi_bytes.size(), sh_wi_bytes)
			rd.buffer_update(buf_sh_pack_tasks, 0, sh_pk_bytes.size(), sh_pk_bytes)
		var lod_work_cnt := lod_wi_arr.size() / 4
		var lod_strip_cnt := lod_st_arr.size() / 4
		var lod_pack_cnt := lod_pk_arr.size() / 4
		if lod_work_cnt > 0:
			var lod_wi_bytes := lod_wi_arr.to_byte_array()
			var lod_pk_bytes := lod_pk_arr.to_byte_array()
			rd.buffer_update(buf_lod_work_items, 0, lod_wi_bytes.size(), lod_wi_bytes)
			rd.buffer_update(buf_lod_pack_tasks, 0, lod_pk_bytes.size(), lod_pk_bytes)
			if lod_strip_cnt > 0:
				var lod_st_bytes := lod_st_arr.to_byte_array()
				rd.buffer_update(buf_lod_strip_tasks, 0, lod_st_bytes.size(), lod_st_bytes)

		var work_cnt := wi_arr.size() / 4
		var gx_e := mini(work_cnt, MAX_WORKGROUP_X)
		var gy_e := (work_cnt + gx_e - 1) / gx_e

		var cl := rd.compute_list_begin()
		# Pass 1: Expand vertices & indices (+ shared-vertex LOD1/LOD2 u32 indices)
		rd.compute_list_bind_compute_pipeline(cl, pl_expand)
		rd.compute_list_bind_uniform_set(cl, u_set_expand, 0)
		pc_buf.encode_u32(0, work_cnt)
		pc_buf.encode_u32(4, plane_stride_u32)
		pc_buf.encode_u32(8, 0)
		pc_buf.encode_u32(12, 0)
		rd.compute_list_set_push_constant(cl, pc_buf, 16)
		rd.compute_list_dispatch(cl, gx_e, gy_e, 1)
		if lod_work_cnt > 0:
			var gx_l := mini(lod_work_cnt, MAX_WORKGROUP_X)
			var gy_l := (lod_work_cnt + gx_l - 1) / gx_l
			rd.compute_list_bind_compute_pipeline(cl, pl_lod)
			rd.compute_list_bind_uniform_set(cl, u_set_lod, 0)
			pc_buf.encode_u32(0, lod_work_cnt)
			pc_buf.encode_u32(4, plane_stride_u32)
			pc_buf.encode_u32(8, 0)
			pc_buf.encode_u32(12, 0)
			rd.compute_list_set_push_constant(cl, pc_buf, 16)
			rd.compute_list_dispatch(cl, gx_l, gy_l, 1)

		# Pass 2: Strip buried downward-facing bottom caps on pond-overlapping surfaces
		if (strip_cnt > 0 and max_strip_tris > 0) or (lod_strip_cnt > 0 and max_lod_strip_tris > 0):
			rd.compute_list_add_barrier(cl)
			rd.compute_list_bind_compute_pipeline(cl, pl_strip)
			if strip_cnt > 0 and max_strip_tris > 0:
				rd.compute_list_bind_uniform_set(cl, u_set_strip, 0)
				pc_buf.encode_u32(0, strip_cnt)
				pc_buf.encode_u32(4, 0)
				pc_buf.encode_u32(8, 0)
				pc_buf.encode_u32(12, 0)
				rd.compute_list_set_push_constant(cl, pc_buf, 16)
				rd.compute_list_dispatch(cl, (max_strip_tris + 63) / 64, strip_cnt, 1)
			if lod_strip_cnt > 0 and max_lod_strip_tris > 0:
				rd.compute_list_bind_uniform_set(cl, u_set_lod_strip, 0)
				pc_buf.encode_u32(0, lod_strip_cnt)
				pc_buf.encode_u32(4, 0)
				pc_buf.encode_u32(8, 0)
				pc_buf.encode_u32(12, 0)
				rd.compute_list_set_push_constant(cl, pc_buf, 16)
				rd.compute_list_dispatch(cl, (max_lod_strip_tris + 63) / 64, lod_strip_cnt, 1)

		# Pass 3: Pack uint32 indices -> uint16 (for <= 65536 verts) or uint32 (+ welded shadow positions & LOD indices)
		rd.compute_list_add_barrier(cl)
		if sh_work_cnt > 0:
			var gx_sh := mini(sh_work_cnt, MAX_WORKGROUP_X)
			var gy_sh := (sh_work_cnt + gx_sh - 1) / gx_sh
			rd.compute_list_bind_compute_pipeline(cl, pl_weld)
			rd.compute_list_bind_uniform_set(cl, u_set_weld, 0)
			pc_buf.encode_u32(0, sh_work_cnt)
			pc_buf.encode_u32(4, 0)
			pc_buf.encode_u32(8, 0)
			pc_buf.encode_u32(12, 0)
			rd.compute_list_set_push_constant(cl, pc_buf, 16)
			rd.compute_list_dispatch(cl, gx_sh, gy_sh, 1)
		rd.compute_list_bind_compute_pipeline(cl, pl_pack)
		rd.compute_list_bind_uniform_set(cl, u_set_pack, 0)
		pc_buf.encode_u32(0, batch_len)
		pc_buf.encode_u32(4, 0)
		pc_buf.encode_u32(8, 0)
		pc_buf.encode_u32(12, 0)
		rd.compute_list_set_push_constant(cl, pc_buf, 16)
		rd.compute_list_dispatch(cl, (max_pack_words + 63) / 64, batch_len, 1)
		if lod_pack_cnt > 0 and max_lod_pack_words > 0:
			rd.compute_list_bind_uniform_set(cl, u_set_lod_pack, 0)
			pc_buf.encode_u32(0, lod_pack_cnt)
			pc_buf.encode_u32(4, 0)
			pc_buf.encode_u32(8, 0)
			pc_buf.encode_u32(12, 0)
			rd.compute_list_set_push_constant(cl, pc_buf, 16)
			rd.compute_list_dispatch(cl, (max_lod_pack_words + 63) / 64, lod_pack_cnt, 1)
		if sh_work_cnt > 0 and sh_pack_cnt > 0 and max_sh_pack_words > 0:
			rd.compute_list_add_barrier(cl)
			rd.compute_list_bind_compute_pipeline(cl, pl_pack)
			rd.compute_list_bind_uniform_set(cl, u_set_sh_pack, 0)
			pc_buf.encode_u32(0, sh_pack_cnt)
			pc_buf.encode_u32(4, 0)
			pc_buf.encode_u32(8, 0)
			pc_buf.encode_u32(12, 0)
			rd.compute_list_set_push_constant(cl, pc_buf, 16)
			rd.compute_list_dispatch(cl, (max_sh_pack_words + 63) / 64, sh_pack_cnt, 1)
		rd.compute_list_end()

		rd.submit()
		rd.sync()

		var pos_all := rd.buffer_get_data(buf_out_pos, 0, v_cursor * 12)
		var nt_all := rd.buffer_get_data(buf_out_nt, 0, v_cursor * 8)
		var attr_all := rd.buffer_get_data(buf_out_attr, 0, attr_w_cursor * 4)
		var idx_all := rd.buffer_get_data(buf_out_idx_packed, 0, packed_word_cursor * 4)
		var sh_pos_all := rd.buffer_get_data(buf_sh_out_pos, 0, sh_v_cursor * 12) if sh_v_cursor > 0 else PackedByteArray()
		var sh_idx_all := rd.buffer_get_data(buf_sh_out_idx_packed, 0, sh_packed_word_cursor * 4) if sh_packed_word_cursor > 0 else PackedByteArray()
		var lod_idx_all := rd.buffer_get_data(buf_lod_out_idx_packed, 0, lod_packed_word_cursor * 4) if lod_packed_word_cursor > 0 else PackedByteArray()

		for sl in slices:
			var sl_d: Dictionary = sl
			var ci: int = int(sl_d["cell_idx"])
			var si: int = int(sl_d["surf_idx"])
			var vb: int = int(sl_d["v_base"])
			var awb: int = int(sl_d["attr_w_base"])
			var has_uv2: bool = bool(sl_d["has_uv2"])
			var attr_stride_b: int = 20 if has_uv2 else 12
			var vc: int = int(sl_d["v_count"])
			var ic: int = int(sl_d["i_count"])
			var sl_u16: bool = bool(sl_d["is_u16"])
			var pwb: int = int(sl_d["packed_word_base"])
			var pbl: int = int(sl_d["packed_byte_len"])
			var sinfo: Dictionary = surfaces_info[si]
			var amin: Vector3 = sinfo["aabb_min"]
			var amax: Vector3 = sinfo["aabb_max"]
			var vdata := pos_all.slice(vb * 12, (vb + vc) * 12)
			vdata.append_array(nt_all.slice(vb * 8, (vb + vc) * 8))
			var adata := attr_all.slice(awb * 4, awb * 4 + vc * attr_stride_b)
			var idata := idx_all.slice(pwb * 4, pwb * 4 + pbl)

			var surf_dict := {
				"primitive": Mesh.PRIMITIVE_TRIANGLES,
				"format": EXPECTED_FORMAT_UV2 if has_uv2 else EXPECTED_FORMAT,
				"vertex_data": vdata,
				"attribute_data": adata,
				"index_data": idata,
				"vertex_count": vc,
				"index_count": ic,
				"aabb": AABB(amin, amax - amin),
				"material": base_mats[int(sinfo["mat_idx"])],
			}
			var lods_arr: Array = []
			if bool(sl_d["has_l1"]):
				var l1_ic_sl: int = int(sl_d["l1_ic"])
				var l1_bytes: PackedByteArray = (degen_u16 if sl_u16 else degen_u32)
				if l1_ic_sl > 0:
					var l1_pwb_sl: int = int(sl_d["l1_pwb"])
					var l1_pbl_sl: int = int(sl_d["l1_pbl"])
					l1_bytes = lod_idx_all.slice(l1_pwb_sl * 4, l1_pwb_sl * 4 + l1_pbl_sl)
				lods_arr.append(float(surf_l1_edge[si]))
				lods_arr.append(l1_bytes)
				total_lod1_surfs += 1
				total_lod_idx_bytes += l1_bytes.size()
			if bool(sl_d["has_l2"]):
				var l2_ic_sl: int = int(sl_d["l2_ic"])
				var l2_bytes: PackedByteArray = (degen_u16 if sl_u16 else degen_u32)
				if l2_ic_sl > 0:
					var l2_pwb_sl: int = int(sl_d["l2_pwb"])
					var l2_pbl_sl: int = int(sl_d["l2_pbl"])
					l2_bytes = lod_idx_all.slice(l2_pwb_sl * 4, l2_pwb_sl * 4 + l2_pbl_sl)
				lods_arr.append(float(surf_l2_edge[si]))
				lods_arr.append(l2_bytes)
				total_lod2_surfs += 1
				total_lod_idx_bytes += l2_bytes.size()
			var disable_param_lod: bool = ("--no-parametric-lod" in OS.get_cmdline_user_args()) or ("--no-parametric-lod" in OS.get_cmdline_args())
			if not lods_arr.is_empty() and not disable_param_lod:
				surf_dict["lods"] = lods_arr
			(cell_surfaces[ci] as Array).append(surf_dict)
			var cmin_prev: Vector3 = cell_aabb_min[ci]
			var cmax_prev: Vector3 = cell_aabb_max[ci]
			cell_aabb_min[ci] = Vector3(minf(cmin_prev.x, amin.x), minf(cmin_prev.y, amin.y), minf(cmin_prev.z, amin.z))
			cell_aabb_max[ci] = Vector3(maxf(cmax_prev.x, amax.x), maxf(cmax_prev.y, amax.y), maxf(cmax_prev.z, amax.z))
			if bool(sl_d["is_sh"]):
				var svb: int = int(sl_d["sh_v_base"])
				var svc: int = int(sl_d["sh_vc"])
				var cpwb: int = int(sl_d["sh_cell_pwb"])
				var cpbl: int = int(sl_d["sh_cell_pbl"])
				var sh_vdata := sh_pos_all.slice(svb * 12, (svb + svc) * 12)
				total_sh_verts += svc
				var pv_acc: PackedByteArray = cell_proxy_vdata[ci]
				pv_acc.append_array(sh_vdata)
				cell_proxy_vdata[ci] = pv_acc
				var pi_acc: PackedByteArray = cell_proxy_idata[ci]
				pi_acc.append_array(sh_idx_all.slice(cpwb * 4, cpwb * 4 + cpbl))
				cell_proxy_idata[ci] = pi_acc
			total_verts += vc
			total_indices += ic
			total_surfs += 1

	# Free all local RenderingDevice resources immediately so runtime overhead is zero
	rd.free_rid(u_set_expand)
	rd.free_rid(u_set_strip)
	rd.free_rid(u_set_weld)
	rd.free_rid(u_set_pack)
	rd.free_rid(u_set_sh_pack)
	rd.free_rid(u_set_lod)
	rd.free_rid(u_set_lod_strip)
	rd.free_rid(u_set_lod_pack)
	rd.free_rid(buf_work_items)
	rd.free_rid(buf_surf_descs)
	rd.free_rid(buf_strip_tasks)
	rd.free_rid(buf_pack_tasks)
	rd.free_rid(buf_sh_work_items)
	rd.free_rid(buf_sh_out_pos)
	rd.free_rid(buf_sh_out_idx_u32)
	rd.free_rid(buf_sh_out_idx_packed)
	rd.free_rid(buf_sh_pack_tasks)
	rd.free_rid(buf_lod_work_items)
	rd.free_rid(buf_lod_out_idx_u32)
	rd.free_rid(buf_lod_out_idx_packed)
	rd.free_rid(buf_lod_strip_tasks)
	rd.free_rid(buf_lod_pack_tasks)
	rd.free_rid(buf_prim_lod_descs)
	rd.free_rid(buf_inst_lod2_off)
	rd.free_rid(buf_first_orig_v)
	rd.free_rid(buf_orig_to_uniq)
	rd.free_rid(buf_out_pos)
	rd.free_rid(buf_out_nt)
	rd.free_rid(buf_out_attr)
	rd.free_rid(buf_out_idx_u32)
	rd.free_rid(buf_out_idx_packed)
	rd.free_rid(buf_prim_descs)
	rd.free_rid(buf_prim_verts)
	rd.free_rid(buf_prim_indices)
	rd.free_rid(buf_soa)
	rd.free_rid(buf_placements)
	rd.free_rid(buf_inst_uv2_off)
	rd.free_rid(buf_uv2_rects)
	rd.free_rid(pl_expand)
	rd.free_rid(pl_strip)
	rd.free_rid(pl_weld)
	rd.free_rid(pl_lod)
	rd.free_rid(pl_pack)
	rd.free_rid(sh_expand)
	rd.free_rid(sh_strip)
	rd.free_rid(sh_weld)
	rd.free_rid(sh_lod)
	rd.free_rid(sh_pack)
	rd.free()

	# Assemble one ArrayMesh + MeshInstance3D per spatial cell (+ merged single-surface ShadowProxies; keep am.shadow_mesh unset for Depth Prepass position invariance)
	var shadow_proxy_group := Node3D.new()
	shadow_proxy_group.name = "CampusShadowProxies"
	var shadow_proxy_mat := StandardMaterial3D.new()
	shadow_proxy_mat.resource_name = "ShadowProxyOpaque"
	var mounted_cells := 0
	var uv2_cells := 0
	var sh_proxy_cells := 0
	var sh_proxy_saved_surfs := 0
	for ci in range(cells_meta.size()):
		var surfs: Array = cell_surfaces[ci]
		if surfs.is_empty():
			continue
		var cell: Dictionary = cells_meta[ci]
		var am := ArrayMesh.new()
		am.set("_surfaces", surfs)
		var c_uv2: bool = bool(cell.get("has_uv2", false))
		if c_uv2:
			var lw: int = maxi(16, int(cell.get("lm_w", 64)))
			var lh: int = maxi(16, int(cell.get("lm_h", 64)))
			am.lightmap_size_hint = Vector2i(lw, lh)
			uv2_cells += 1
		var mi := MeshInstance3D.new()
		var cname_str: String = str(cell["name"])
		mi.name = cname_str
		mi.mesh = am
		var bt: int = int(cell["bucket"])
		mi.set_meta("cell_bucket", bt)
		mi.set_meta("has_uv2", c_uv2)
		var has_proxy := false
		if cell_use_proxy[ci] != 0:
			var pv_bytes: PackedByteArray = cell_proxy_vdata[ci]
			var pi_bytes: PackedByteArray = cell_proxy_idata[ci]
			var pvc: int = int(cell_sh_tot_vc[ci])
			var pic: int = int(cell_sh_tot_ic[ci])
			if pvc > 0 and pic > 0 and pv_bytes.size() == pvc * 12:
				var cmin_v: Vector3 = cell_aabb_min[ci]
				var cmax_v: Vector3 = cell_aabb_max[ci]
				var proxy_am := ArrayMesh.new()
				proxy_am.set("_surfaces", [{
					"primitive": Mesh.PRIMITIVE_TRIANGLES,
					"format": EXPECTED_FORMAT_SHADOW,
					"vertex_data": pv_bytes,
					"index_data": pi_bytes,
					"vertex_count": pvc,
					"index_count": pic,
					"aabb": AABB(cmin_v, cmax_v - cmin_v),
					"material": shadow_proxy_mat,
				}])
				var p_mi := MeshInstance3D.new()
				p_mi.name = "ShadowProxy_" + cname_str
				p_mi.mesh = proxy_am
				p_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				p_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
				p_mi.layers = 4 if bt == 0 else 1
				p_mi.set_meta("is_shadow_proxy", true)
				p_mi.set_meta("cell_bucket", bt)
				shadow_proxy_group.add_child(p_mi)
				has_proxy = true
				sh_proxy_cells += 1
				sh_proxy_saved_surfs += surfs.size() - 1
		mi.set_meta("has_shadow_proxy", has_proxy)
		if bt == 2 or bt == 5 or bt == 6:
			indoor_root.add_child(mi)
		else:
			shell_root.add_child(mi)
		mounted_cells += 1
	if sh_proxy_cells > 0:
		shell_root.add_child(shadow_proxy_group)
	else:
		shadow_proxy_group.free()

	var dt_ms := Time.get_ticks_msec() - t0_ms
	print("[ParametricCampus] Expanded %d cells (%d UV2, %d single-surf proxies/%d welded verts/-%d sh_surfs), %d surfaces (%d batches, %d verts, %d tris, lod1=%d lod2=%d lod_ib=%.1fMB) from %d unique insts / %d prims in %d ms" % [
		mounted_cells, uv2_cells, sh_proxy_cells, total_sh_verts, sh_proxy_saved_surfs, total_surfs, batches.size(), total_verts, total_indices / 3, total_lod1_surfs, total_lod2_surfs, float(total_lod_idx_bytes) / 1048576.0, num_unique_insts, num_prims, dt_ms
	])
	return result
