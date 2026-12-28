class_name ParametricCampusBuilder
extends RefCounted

const MAGIC := "SHPP"
const FORMAT_VERSION := 1
const NUM_SECTIONS := 7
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
};

struct Placement {
	mat4 worldMat;
	uvec4 instInfo;  // inst_start, inst_count, dest_v_off, dest_i_off
	uvec4 flagInfo;  // flags, pad0, pad1, pad2
};

struct SurfDesc {
	uvec4 baseInfo;  // v_base, i_base, v_count, strip_flag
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

		outAttr[vo * 3u + 0u] = pack_rgba8(baseColor * k, 1.0);
		outAttr[vo * 3u + 1u] = floatBitsToUint(uv.x);
		outAttr[vo * 3u + 2u] = floatBitsToUint(uv.y);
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
	var ok: bool = (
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
	if not ok:
		push_error("[ParametricCampus] Unexpected Godot surface format=0x%x (expected 0x%x)" % [fmt, EXPECTED_FORMAT])
	return ok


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
	var sh_pack := _compile_shader(rd, PACK_IDX_SHADER_SRC, "pack_idx")
	if not sh_expand.is_valid() or not sh_strip.is_valid() or not sh_pack.is_valid():
		if sh_expand.is_valid(): rd.free_rid(sh_expand)
		if sh_strip.is_valid(): rd.free_rid(sh_strip)
		if sh_pack.is_valid(): rd.free_rid(sh_pack)
		rd.free()
		return result

	var pl_expand := rd.compute_pipeline_create(sh_expand)
	var pl_strip := rd.compute_pipeline_create(sh_strip)
	var pl_pack := rd.compute_pipeline_create(sh_pack)

	var buf_prim_descs := rd.storage_buffer_create(raw_sections[0].size(), raw_sections[0])
	var buf_prim_verts := rd.storage_buffer_create(raw_sections[1].size(), raw_sections[1])
	var buf_prim_indices := rd.storage_buffer_create(raw_sections[2].size(), raw_sections[2])
	var buf_soa := rd.storage_buffer_create(raw_sections[3].size(), raw_sections[3])
	var buf_placements := rd.storage_buffer_create(pl_bytes.size(), pl_bytes)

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
	var max_batch_i := maxi(1, max_surf_indices)
	var max_batch_packed_w := maxi(1, max_surf_indices)
	var max_work_items := 1
	var max_strip_tasks := 1
	var max_pack_tasks := 1
	var max_surfs_in_batch := 1

	for ci in range(cells_meta.size()):
		var cell: Dictionary = cells_meta[ci]
		var s_start: int = int(cell["surface_start"])
		var s_count: int = int(cell["surface_count"])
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
			cur_batch.append({"cell_idx": ci, "surf_idx": si})
			cur_v += vc
			cur_i += ic
	if not cur_batch.is_empty():
		batches.append(cur_batch)

	for b in batches:
		var bv := 0
		var bi := 0
		var bp := 0
		var bw := 0
		var bs := 0
		for item in b:
			var sinfo: Dictionary = surfaces_info[int(item["surf_idx"])]
			var vc: int = int(sinfo["v_count"])
			var ic: int = int(sinfo["i_count"])
			var p_start: int = int(sinfo["place_start"])
			var p_cnt: int = int(sinfo["place_count"])
			bv += vc
			bi += ic
			var is_u16 := vc <= 65536
			bp += ((ic + 1) >> 1) if is_u16 else ic
			for pi in range(p_cnt):
				bw += int(pl_u32[(p_start + pi) * 24 + 17]) # inst_count
			if (int(sinfo["flags"]) & PLACE_FLAG_STRIP_BOTTOM_CAP) != 0:
				bs += 1
		max_batch_v = maxi(max_batch_v, bv)
		max_batch_i = maxi(max_batch_i, bi)
		max_batch_packed_w = maxi(max_batch_packed_w, bp)
		max_work_items = maxi(max_work_items, bw)
		max_strip_tasks = maxi(max_strip_tasks, bs)
		max_pack_tasks = maxi(max_pack_tasks, b.size())
		max_surfs_in_batch = maxi(max_surfs_in_batch, b.size())

	# Allocate reusable output & scratch buffers once
	var buf_out_pos := rd.storage_buffer_create(max_batch_v * 12)
	var buf_out_nt := rd.storage_buffer_create(max_batch_v * 8)
	var buf_out_attr := rd.storage_buffer_create(max_batch_v * 12)
	var buf_out_idx_u32 := rd.storage_buffer_create(max_batch_i * 4)
	var buf_out_idx_packed := rd.storage_buffer_create(max_batch_packed_w * 4)

	var buf_work_items := rd.storage_buffer_create(max_work_items * 16)
	var buf_surf_descs := rd.storage_buffer_create(max_surfs_in_batch * 16)
	var buf_strip_tasks := rd.storage_buffer_create(max_strip_tasks * 16)
	var buf_pack_tasks := rd.storage_buffer_create(max_pack_tasks * 16)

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

	# Collect per-cell surface dicts to assemble one ArrayMesh per cell
	var cell_surfaces: Array = []
	cell_surfaces.resize(cells_meta.size())
	for ci in range(cells_meta.size()):
		cell_surfaces[ci] = []

	var total_verts := 0
	var total_indices := 0
	var total_surfs := 0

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
		sd_arr.resize(batch_len * 4)
		var st_arr := PackedInt32Array()
		var pk_arr := PackedInt32Array()
		pk_arr.resize(batch_len * 4)

		var slices: Array = []
		slices.resize(batch_len)

		var v_cursor := 0
		var i_cursor := 0
		var packed_word_cursor := 0
		var max_strip_tris := 0
		var max_pack_words := 0

		for bi_idx in range(batch_len):
			var item: Dictionary = b[bi_idx]
			var ci: int = int(item["cell_idx"])
			var si: int = int(item["surf_idx"])
			var sinfo: Dictionary = surfaces_info[si]
			var vc: int = int(sinfo["v_count"])
			var ic: int = int(sinfo["i_count"])
			var s_flags: int = int(sinfo["flags"])
			var p_start: int = int(sinfo["place_start"])
			var p_cnt: int = int(sinfo["place_count"])
			var is_u16 := vc <= 65536
			var pack_words := ((ic + 1) >> 1) if is_u16 else ic

			sd_arr[bi_idx * 4 + 0] = v_cursor
			sd_arr[bi_idx * 4 + 1] = i_cursor
			sd_arr[bi_idx * 4 + 2] = vc
			sd_arr[bi_idx * 4 + 3] = 1 if (s_flags & PLACE_FLAG_STRIP_BOTTOM_CAP) != 0 else 0

			for pi in range(p_cnt):
				var p_idx := p_start + pi
				var icnt_p := int(pl_u32[p_idx * 24 + 17])
				for li in range(icnt_p):
					wi_arr[wi_off + 0] = p_idx
					wi_arr[wi_off + 1] = li
					wi_arr[wi_off + 2] = bi_idx
					wi_arr[wi_off + 3] = 0
					wi_off += 4

			if (s_flags & PLACE_FLAG_STRIP_BOTTOM_CAP) != 0:
				var tri_cnt := ic / 3
				if tri_cnt > 0:
					st_arr.append(i_cursor)
					st_arr.append(tri_cnt)
					st_arr.append(v_cursor)
					st_arr.append(0)
					max_strip_tris = maxi(max_strip_tris, tri_cnt)

			pk_arr[bi_idx * 4 + 0] = i_cursor
			pk_arr[bi_idx * 4 + 1] = ic
			pk_arr[bi_idx * 4 + 2] = packed_word_cursor
			pk_arr[bi_idx * 4 + 3] = 1 if is_u16 else 0
			max_pack_words = maxi(max_pack_words, pack_words)

			slices[bi_idx] = {
				"cell_idx": ci,
				"surf_idx": si,
				"v_base": v_cursor,
				"v_count": vc,
				"i_count": ic,
				"is_u16": is_u16,
				"packed_word_base": packed_word_cursor,
				"packed_byte_len": ic * (2 if is_u16 else 4),
			}
			v_cursor += vc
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

		var work_cnt := wi_arr.size() / 4
		var gx_e := mini(work_cnt, MAX_WORKGROUP_X)
		var gy_e := (work_cnt + gx_e - 1) / gx_e

		var cl := rd.compute_list_begin()
		# Pass 1: Expand vertices & indices
		rd.compute_list_bind_compute_pipeline(cl, pl_expand)
		rd.compute_list_bind_uniform_set(cl, u_set_expand, 0)
		pc_buf.encode_u32(0, work_cnt)
		pc_buf.encode_u32(4, plane_stride_u32)
		pc_buf.encode_u32(8, 0)
		pc_buf.encode_u32(12, 0)
		rd.compute_list_set_push_constant(cl, pc_buf, 16)
		rd.compute_list_dispatch(cl, gx_e, gy_e, 1)

		# Pass 2: Strip buried downward-facing bottom caps on pond-overlapping surfaces
		if strip_cnt > 0 and max_strip_tris > 0:
			rd.compute_list_add_barrier(cl)
			rd.compute_list_bind_compute_pipeline(cl, pl_strip)
			rd.compute_list_bind_uniform_set(cl, u_set_strip, 0)
			pc_buf.encode_u32(0, strip_cnt)
			pc_buf.encode_u32(4, 0)
			pc_buf.encode_u32(8, 0)
			pc_buf.encode_u32(12, 0)
			rd.compute_list_set_push_constant(cl, pc_buf, 16)
			rd.compute_list_dispatch(cl, (max_strip_tris + 63) / 64, strip_cnt, 1)

		# Pass 3: Pack uint32 indices -> uint16 (for <= 65536 verts) or uint32
		rd.compute_list_add_barrier(cl)
		rd.compute_list_bind_compute_pipeline(cl, pl_pack)
		rd.compute_list_bind_uniform_set(cl, u_set_pack, 0)
		pc_buf.encode_u32(0, batch_len)
		pc_buf.encode_u32(4, 0)
		pc_buf.encode_u32(8, 0)
		pc_buf.encode_u32(12, 0)
		rd.compute_list_set_push_constant(cl, pc_buf, 16)
		rd.compute_list_dispatch(cl, (max_pack_words + 63) / 64, batch_len, 1)
		rd.compute_list_end()

		rd.submit()
		rd.sync()

		var pos_all := rd.buffer_get_data(buf_out_pos, 0, v_cursor * 12)
		var nt_all := rd.buffer_get_data(buf_out_nt, 0, v_cursor * 8)
		var attr_all := rd.buffer_get_data(buf_out_attr, 0, v_cursor * 12)
		var idx_all := rd.buffer_get_data(buf_out_idx_packed, 0, packed_word_cursor * 4)

		for sl in slices:
			var sl_d: Dictionary = sl
			var ci: int = int(sl_d["cell_idx"])
			var si: int = int(sl_d["surf_idx"])
			var vb: int = int(sl_d["v_base"])
			var vc: int = int(sl_d["v_count"])
			var ic: int = int(sl_d["i_count"])
			var pwb: int = int(sl_d["packed_word_base"])
			var pbl: int = int(sl_d["packed_byte_len"])
			var sinfo: Dictionary = surfaces_info[si]
			var amin: Vector3 = sinfo["aabb_min"]
			var amax: Vector3 = sinfo["aabb_max"]
			var vdata := pos_all.slice(vb * 12, (vb + vc) * 12)
			vdata.append_array(nt_all.slice(vb * 8, (vb + vc) * 8))
			var adata := attr_all.slice(vb * 12, (vb + vc) * 12)
			var idata := idx_all.slice(pwb * 4, pwb * 4 + pbl)

			var surf_dict := {
				"primitive": Mesh.PRIMITIVE_TRIANGLES,
				"format": EXPECTED_FORMAT,
				"vertex_data": vdata,
				"attribute_data": adata,
				"index_data": idata,
				"vertex_count": vc,
				"index_count": ic,
				"aabb": AABB(amin, amax - amin),
				"material": base_mats[int(sinfo["mat_idx"])],
			}
			(cell_surfaces[ci] as Array).append(surf_dict)
			total_verts += vc
			total_indices += ic
			total_surfs += 1

	# Free all local RenderingDevice resources immediately so runtime overhead is zero
	rd.free_rid(u_set_expand)
	rd.free_rid(u_set_strip)
	rd.free_rid(u_set_pack)
	rd.free_rid(buf_work_items)
	rd.free_rid(buf_surf_descs)
	rd.free_rid(buf_strip_tasks)
	rd.free_rid(buf_pack_tasks)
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
	rd.free_rid(pl_expand)
	rd.free_rid(pl_strip)
	rd.free_rid(pl_pack)
	rd.free_rid(sh_expand)
	rd.free_rid(sh_strip)
	rd.free_rid(sh_pack)
	rd.free()

	# Assemble one ArrayMesh + MeshInstance3D per spatial cell
	var mounted_cells := 0
	for ci in range(cells_meta.size()):
		var surfs: Array = cell_surfaces[ci]
		if surfs.is_empty():
			continue
		var cell: Dictionary = cells_meta[ci]
		var am := ArrayMesh.new()
		am.set("_surfaces", surfs)
		var mi := MeshInstance3D.new()
		mi.name = str(cell["name"])
		mi.mesh = am
		var bt: int = int(cell["bucket"])
		mi.set_meta("cell_bucket", bt)
		if bt == 2 or bt == 5 or bt == 6:
			indoor_root.add_child(mi)
		else:
			shell_root.add_child(mi)
		mounted_cells += 1

	var dt_ms := Time.get_ticks_msec() - t0_ms
	print("[ParametricCampus] Expanded %d cells, %d surfaces (%d batches, %d verts, %d tris) from %d unique insts / %d prims in %d ms" % [
		mounted_cells, total_surfs, batches.size(), total_verts, total_indices / 3, num_unique_insts, num_prims, dt_ms
	])
	return result
