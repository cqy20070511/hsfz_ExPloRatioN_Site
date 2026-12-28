class_name GeneralsInference
extends RefCounted

const WEIGHTS_PATH := "res://assets/models/generals_ffa_fp16.bin"
const MAGIC := "GNET"
const VERSION: int = 2
const IN_CH: int = 32
const C1: int = 48
const C2: int = 96
const C3: int = 128
const N_HEADS: int = 4
const FFN_DIM: int = 256
const TOTAL_BLOCKS: int = 33
const GRID_H: int = 32
const GRID_W: int = 32
const N_CELLS: int = 1024
const N_MOVE_LOGITS: int = 8 * 1024
const N_ACTIONS: int = N_MOVE_LOGITS + 1

const CONV2D_FP16_SHADER_SRC := """#version 450
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(push_constant, std430) uniform Params {
	uint batch_size;
	uint ic;
	uint ih;
	uint iw;
	uint oc;
	uint oh;
	uint ow;
	uint flags; // kh | (stride << 4) | (pad << 8) | (mode << 12)
} pc;

layout(set = 0, binding = 0, std430) readonly buffer BufIn { float x_in[]; };
layout(set = 0, binding = 1, std430) readonly buffer BufSkip { float skip_in[]; };
layout(set = 0, binding = 2, std430) readonly buffer BufW { uint w_packed[]; };
layout(set = 0, binding = 3, std430) readonly buffer BufB { float b_in[]; };
layout(set = 0, binding = 4, std430) writeonly buffer BufOut { float y_out[]; };

float read_w16(uint idx) {
	vec2 p = unpackHalf2x16(w_packed[idx >> 1u]);
	return (idx & 1u) == 0u ? p.x : p.y;
}

float silu(float x) {
	return x / (1.0 + exp(-clamp(x, -40.0, 40.0)));
}

void main() {
	uint ox = gl_GlobalInvocationID.x;
	uint oy = gl_GlobalInvocationID.y;
	uint bz = gl_GlobalInvocationID.z;
	uint batch_i = bz / pc.oc;
	uint out_c = bz % pc.oc;
	if (batch_i >= pc.batch_size || ox >= pc.ow || oy >= pc.oh) {
		return;
	}

	uint kh = pc.flags & 0xFu;
	uint stride = (pc.flags >> 4u) & 0xFu;
	uint pad = (pc.flags >> 8u) & 0xFu;
	uint mode = (pc.flags >> 12u) & 0xFu;

	uint in_plane = pc.ih * pc.iw;
	uint in_b_off = batch_i * pc.ic * in_plane;
	uint kk = kh * kh;
	uint w_c_off = out_c * pc.ic * kk;

	float acc = b_in[out_c];
	for (uint c = 0u; c < pc.ic; ++c) {
		uint x_c_off = in_b_off + c * in_plane;
		uint wc_off = w_c_off + c * kk;
		for (uint ky = 0u; ky < kh; ++ky) {
			int iy = int(oy * stride + ky) - int(pad);
			if (iy < 0 || iy >= int(pc.ih)) {
				continue;
			}
			uint x_y_off = x_c_off + uint(iy) * pc.iw;
			uint wk_y = wc_off + ky * kh;
			for (uint kx = 0u; kx < kh; ++kx) {
				int ix = int(ox * stride + kx) - int(pad);
				if (ix < 0 || ix >= int(pc.iw)) {
					continue;
				}
				acc += x_in[x_y_off + uint(ix)] * read_w16(wk_y + kx);
			}
		}
	}

	uint out_idx = (batch_i * pc.oc + out_c) * (pc.oh * pc.ow) + oy * pc.ow + ox;
	if (mode == 1u) {
		acc = silu(acc);
	} else if (mode == 2u) {
		acc = silu(acc + skip_in[out_idx]);
	}
	y_out[out_idx] = acc;
}
"""

const UPSAMPLE_ADD_SHADER_SRC := """#version 450
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(push_constant, std430) uniform Params {
	uint batch_size;
	uint ch;
	uint in_hw;
	uint out_hw;
} pc;

layout(set = 0, binding = 0, std430) readonly buffer BufInSmall { float u_in[]; };
layout(set = 0, binding = 1, std430) readonly buffer BufSkip { float skip_in[]; };
layout(set = 0, binding = 2, std430) writeonly buffer BufOut { float y_out[]; };

void main() {
	uint ox = gl_GlobalInvocationID.x;
	uint oy = gl_GlobalInvocationID.y;
	uint bz = gl_GlobalInvocationID.z;
	uint batch_i = bz / pc.ch;
	uint c = bz % pc.ch;
	if (batch_i >= pc.batch_size || ox >= pc.out_hw || oy >= pc.out_hw) {
		return;
	}
	uint out_plane = pc.out_hw * pc.out_hw;
	uint in_plane = pc.in_hw * pc.in_hw;
	uint idx_out = (batch_i * pc.ch + c) * out_plane + oy * pc.out_hw + ox;
	uint idx_in = (batch_i * pc.ch + c) * in_plane + (oy >> 1u) * pc.in_hw + (ox >> 1u);
	y_out[idx_out] = u_in[idx_in] + skip_in[idx_out];
}
"""

const TF_NCHW_TO_TOK_POS_SRC := """#version 450
layout(local_size_x = 128, local_size_y = 1, local_size_z = 1) in;

layout(push_constant, std430) uniform Params {
	uint batch_size;
	uint pad0;
	uint pad1;
	uint pad2;
} pc;

layout(set = 0, binding = 0, std430) readonly buffer BufIn { float x_nchw[]; };
layout(set = 0, binding = 1, std430) readonly buffer BufPos { uint pos_packed[]; };
layout(set = 0, binding = 2, std430) writeonly buffer BufOut { float tok_out[]; };

float read_p16(uint idx) {
	vec2 p = unpackHalf2x16(pos_packed[idx >> 1u]);
	return (idx & 1u) == 0u ? p.x : p.y;
}

void main() {
	uint c = gl_LocalInvocationID.x;
	uint tok = gl_WorkGroupID.x;
	uint batch_i = gl_WorkGroupID.y;
	if (batch_i >= pc.batch_size || tok >= 64u || c >= 128u) {
		return;
	}
	uint in_idx = (batch_i * 128u + c) * 64u + tok;
	uint pos_idx = tok * 128u + c;
	uint out_idx = (batch_i * 64u + tok) * 128u + c;
	tok_out[out_idx] = x_nchw[in_idx] + read_p16(pos_idx);
}
"""

const TF_TOK_TO_NCHW_SRC := """#version 450
layout(local_size_x = 128, local_size_y = 1, local_size_z = 1) in;

layout(push_constant, std430) uniform Params {
	uint batch_size;
	uint pad0;
	uint pad1;
	uint pad2;
} pc;

layout(set = 0, binding = 0, std430) readonly buffer BufIn { float tok_in[]; };
layout(set = 0, binding = 1, std430) writeonly buffer BufOut { float x_nchw[]; };

void main() {
	uint c = gl_LocalInvocationID.x;
	uint tok = gl_WorkGroupID.x;
	uint batch_i = gl_WorkGroupID.y;
	if (batch_i >= pc.batch_size || tok >= 64u || c >= 128u) {
		return;
	}
	uint in_idx = (batch_i * 64u + tok) * 128u + c;
	uint out_idx = (batch_i * 128u + c) * 64u + tok;
	x_nchw[out_idx] = tok_in[in_idx];
}
"""

const TF_LAYERNORM_SRC := """#version 450
layout(local_size_x = 128, local_size_y = 1, local_size_z = 1) in;

layout(push_constant, std430) uniform Params {
	uint batch_size;
	uint pad0;
	uint pad1;
	uint pad2;
} pc;

layout(set = 0, binding = 0, std430) readonly buffer BufIn { float x_in[]; };
layout(set = 0, binding = 1, std430) readonly buffer BufW { uint w_packed[]; };
layout(set = 0, binding = 2, std430) readonly buffer BufB { float b_in[]; };
layout(set = 0, binding = 3, std430) writeonly buffer BufOut { float y_out[]; };

shared float sVal[128];
shared float sMean;
shared float sInvStd;

float read_w16(uint idx) {
	vec2 p = unpackHalf2x16(w_packed[idx >> 1u]);
	return (idx & 1u) == 0u ? p.x : p.y;
}

void main() {
	uint c = gl_LocalInvocationID.x;
	uint tok = gl_WorkGroupID.x;
	uint batch_i = gl_WorkGroupID.y;
	if (batch_i >= pc.batch_size) {
		return;
	}
	uint base = (batch_i * 64u + tok) * 128u;
	float v = x_in[base + c];
	sVal[c] = v;
	barrier();
	if (c == 0u) {
		float sum = 0.0;
		for (uint i = 0u; i < 128u; ++i) {
			sum += sVal[i];
		}
		float mean = sum * (1.0 / 128.0);
		float vs = 0.0;
		for (uint i = 0u; i < 128u; ++i) {
			float d = sVal[i] - mean;
			vs += d * d;
		}
		sMean = mean;
		sInvStd = inversesqrt(vs * (1.0 / 128.0) + 1e-5);
	}
	barrier();
	y_out[base + c] = (v - sMean) * sInvStd * read_w16(c) + b_in[c];
}
"""

const TF_LINEAR_SRC := """#version 450
layout(local_size_x = 64, local_size_y = 1, local_size_z = 1) in;

layout(push_constant, std430) uniform Params {
	uint batch_size;
	uint in_dim;
	uint out_dim;
	uint mode; // 0=plain, 1=silu, 2=add_residual
} pc;

layout(set = 0, binding = 0, std430) readonly buffer BufIn { float x_in[]; };
layout(set = 0, binding = 1, std430) readonly buffer BufRes { float res_in[]; };
layout(set = 0, binding = 2, std430) readonly buffer BufW { uint w_packed[]; };
layout(set = 0, binding = 3, std430) readonly buffer BufB { float b_in[]; };
layout(set = 0, binding = 4, std430) writeonly buffer BufOut { float y_out[]; };

float read_w16(uint idx) {
	vec2 p = unpackHalf2x16(w_packed[idx >> 1u]);
	return (idx & 1u) == 0u ? p.x : p.y;
}

float silu(float x) {
	return x / (1.0 + exp(-clamp(x, -40.0, 40.0)));
}

void main() {
	uint o = gl_GlobalInvocationID.x;
	uint tok = gl_WorkGroupID.y;
	uint batch_i = gl_WorkGroupID.z;
	if (batch_i >= pc.batch_size || tok >= 64u || o >= pc.out_dim) {
		return;
	}
	uint x_off = (batch_i * 64u + tok) * pc.in_dim;
	uint w_off = o * pc.in_dim;
	float acc = b_in[o];
	for (uint i = 0u; i < pc.in_dim; ++i) {
		acc += x_in[x_off + i] * read_w16(w_off + i);
	}
	uint out_idx = (batch_i * 64u + tok) * pc.out_dim + o;
	if (pc.mode == 1u) {
		acc = silu(acc);
	} else if (pc.mode == 2u) {
		acc += res_in[out_idx];
	}
	y_out[out_idx] = acc;
}
"""

const TF_MHSA_4H_SRC := """#version 450
layout(local_size_x = 64, local_size_y = 1, local_size_z = 1) in;

layout(push_constant, std430) uniform Params {
	uint batch_size;
	uint pad0;
	uint pad1;
	uint pad2;
} pc;

layout(set = 0, binding = 0, std430) readonly buffer BufQKV { float qkv[]; };
layout(set = 0, binding = 1, std430) writeonly buffer BufOut { float attn_out[]; };

shared float sScore[64];

void main() {
	uint k_tok = gl_LocalInvocationID.x; // 0..63
	uint q_tok = gl_WorkGroupID.x;       // 0..63
	uint h = gl_WorkGroupID.y;           // 0..3
	uint batch_i = gl_WorkGroupID.z;     // 0..B-1
	if (batch_i >= pc.batch_size) {
		return;
	}

	uint q_base = ((batch_i * 64u + q_tok) * 3u + 0u) * 128u + h * 32u;
	uint k_base = ((batch_i * 64u + k_tok) * 3u + 1u) * 128u + h * 32u;
	float dot_v = 0.0;
	for (uint d = 0u; d < 32u; ++d) {
		dot_v += qkv[q_base + d] * qkv[k_base + d];
	}
	sScore[k_tok] = dot_v * 0.1767766953; // 1.0 / sqrt(32.0)
	barrier();

	if (k_tok == 0u) {
		float max_s = -1e20;
		for (uint i = 0u; i < 64u; ++i) {
			max_s = max(max_s, sScore[i]);
		}
		float sum_e = 0.0;
		for (uint i = 0u; i < 64u; ++i) {
			float e = exp(sScore[i] - max_s);
			sScore[i] = e;
			sum_e += e;
		}
		float inv_s = 1.0 / max(sum_e, 1e-8);
		for (uint i = 0u; i < 64u; ++i) {
			sScore[i] *= inv_s;
		}
	}
	barrier();

	if (k_tok < 32u) {
		uint d = k_tok;
		float acc = 0.0;
		for (uint j = 0u; j < 64u; ++j) {
			uint v_idx = ((batch_i * 64u + j) * 3u + 2u) * 128u + h * 32u + d;
			acc += sScore[j] * qkv[v_idx];
		}
		uint out_idx = (batch_i * 64u + q_tok) * 128u + h * 32u + d;
		attn_out[out_idx] = acc;
	}
}
"""

const NOOP_HEAD_SHADER_SRC := """#version 450
layout(local_size_x = 48, local_size_y = 1, local_size_z = 1) in;

layout(push_constant, std430) uniform Params {
	uint batch_size;
	uint pad0;
	uint pad1;
	uint pad2;
} pc;

layout(set = 0, binding = 0, std430) readonly buffer BufD { float d_feat[]; };
layout(set = 0, binding = 1, std430) readonly buffer BufW { uint w_packed[]; };
layout(set = 0, binding = 2, std430) readonly buffer BufBias { float bias[]; };
layout(set = 0, binding = 3, std430) writeonly buffer BufOut { float out_noop[]; };

shared float sMean[48];

float read_w16(uint idx) {
	vec2 p = unpackHalf2x16(w_packed[idx >> 1u]);
	return (idx & 1u) == 0u ? p.x : p.y;
}

void main() {
	uint batch_i = gl_WorkGroupID.x;
	uint c = gl_LocalInvocationID.x;
	uint base = (batch_i * 48u + c) * 1024u;
	float sum = 0.0;
	for (uint i = 0u; i < 1024u; ++i) {
		sum += d_feat[base + i];
	}
	sMean[c] = sum * (1.0 / 1024.0);
	barrier();

	if (c == 0u) {
		float acc = bias[0];
		for (uint k = 0u; k < 48u; ++k) {
			acc += sMean[k] * read_w16(k);
		}
		out_noop[batch_i] = acc;
	}
}
"""

var loaded: bool = false
var using_gpu: bool = false
var last_infer_ms: float = 0.0

var _rd: RenderingDevice = null
var _sh_conv := RID()
var _sh_up := RID()
var _sh_to_tok := RID()
var _sh_to_nchw := RID()
var _sh_ln := RID()
var _sh_lin := RID()
var _sh_mhsa := RID()
var _sh_noop := RID()

var _pl_conv := RID()
var _pl_up := RID()
var _pl_to_tok := RID()
var _pl_to_nchw := RID()
var _pl_ln := RID()
var _pl_lin := RID()
var _pl_mhsa := RID()
var _pl_noop := RID()

var _layer_w: Array[RID] = []
var _layer_b: Array[RID] = []

var _max_batch: int = 0
var _buf_obs := RID()
var _buf_x1 := RID()
var _buf_x2 := RID()
var _buf_skip1 := RID()
var _buf_m1 := RID()
var _buf_m2 := RID()
var _buf_skip2 := RID()
var _buf_u16 := RID()
var _buf_b1 := RID()
var _buf_b2 := RID()
var _buf_b3 := RID()
var _buf_tok := RID()
var _buf_tok2 := RID()
var _buf_ln := RID()
var _buf_qkv := RID()
var _buf_attn := RID()
var _buf_ffn := RID()
var _buf_move := RID()
var _buf_noop := RID()

var _dyn_rids: Array[RID] = []
var _dyn_sets: Array[RID] = []
var _conv_sets: Array[RID] = []
var _us_up2 := RID()
var _us_up1 := RID()
var _us_to_tok := RID()
var _us_ln1 := RID()
var _us_qkv := RID()
var _us_mhsa := RID()
var _us_proj := RID()
var _us_ln2 := RID()
var _us_ffn1 := RID()
var _us_ffn2 := RID()
var _us_to_nchw := RID()
var _us_noop := RID()


func load_weights(path: String = WEIGHTS_PATH) -> bool:
	dispose()
	if not FileAccess.file_exists(path):
		push_warning("[GeneralsInference] Weights not found: %s (falling back to heuristic AI)" % path)
		return false

	_rd = RenderingServer.create_local_rendering_device()
	if _rd == null:
		return false

	var fa := FileAccess.open(path, FileAccess.READ)
	if fa == null:
		push_error("[GeneralsInference] Failed to open weights: %s" % path)
		dispose()
		return false

	var magic := fa.get_buffer(4).get_string_from_ascii()
	var version := int(fa.get_32())
	var in_ch := int(fa.get_32())
	var c1 := int(fa.get_32())
	var c2 := int(fa.get_32())
	var c3 := int(fa.get_32())
	var n_heads := int(fa.get_32())
	var ffn_dim := int(fa.get_32())
	var num_blocks := int(fa.get_32())
	if magic != MAGIC or version != VERSION or in_ch != IN_CH or c1 != C1 or c2 != C2 or c3 != C3 or n_heads != N_HEADS or ffn_dim != FFN_DIM or num_blocks != TOTAL_BLOCKS:
		push_error(
			"[GeneralsInference] Unexpected GNET v2 header: magic=%s v=%d in=%d c=%d/%d/%d h=%d ffn=%d blocks=%d"
			% [magic, version, in_ch, c1, c2, c3, n_heads, ffn_dim, num_blocks]
		)
		dispose()
		return false

	_sh_conv = _compile_shader(CONV2D_FP16_SHADER_SRC, "conv2d_fp16")
	_sh_up = _compile_shader(UPSAMPLE_ADD_SHADER_SRC, "upsample_add")
	_sh_to_tok = _compile_shader(TF_NCHW_TO_TOK_POS_SRC, "tf_nchw_to_tok")
	_sh_to_nchw = _compile_shader(TF_TOK_TO_NCHW_SRC, "tf_tok_to_nchw")
	_sh_ln = _compile_shader(TF_LAYERNORM_SRC, "tf_layernorm")
	_sh_lin = _compile_shader(TF_LINEAR_SRC, "tf_linear")
	_sh_mhsa = _compile_shader(TF_MHSA_4H_SRC, "tf_mhsa_4h")
	_sh_noop = _compile_shader(NOOP_HEAD_SHADER_SRC, "noop_head")
	for sh in [_sh_conv, _sh_up, _sh_to_tok, _sh_to_nchw, _sh_ln, _sh_lin, _sh_mhsa, _sh_noop]:
		if not sh.is_valid():
			dispose()
			return false

	_pl_conv = _rd.compute_pipeline_create(_sh_conv)
	_pl_up = _rd.compute_pipeline_create(_sh_up)
	_pl_to_tok = _rd.compute_pipeline_create(_sh_to_tok)
	_pl_to_nchw = _rd.compute_pipeline_create(_sh_to_nchw)
	_pl_ln = _rd.compute_pipeline_create(_sh_ln)
	_pl_lin = _rd.compute_pipeline_create(_sh_lin)
	_pl_mhsa = _rd.compute_pipeline_create(_sh_mhsa)
	_pl_noop = _rd.compute_pipeline_create(_sh_noop)

	_layer_w.clear()
	_layer_b.clear()
	for i in range(num_blocks):
		var d0 := int(fa.get_32())
		var d1 := int(fa.get_32())
		var d2 := int(fa.get_32())
		var d3 := int(fa.get_32())
		var w_bytes := fa.get_buffer(d0 * d1 * d2 * d3 * 2)
		_layer_w.append(_rd.storage_buffer_create(w_bytes.size(), w_bytes))
		if i == 24:
			# pos_emb has NO bias tensor
			_layer_b.append(RID())
		else:
			var b_bytes := fa.get_buffer(d0 * 4)
			_layer_b.append(_rd.storage_buffer_create(b_bytes.size(), b_bytes))

	_ensure_dynamic_buffers(8)
	using_gpu = true
	loaded = true
	return true


func _compile_shader(src_text: String, shader_name: String) -> RID:
	var src := RDShaderSource.new()
	src.language = RenderingDevice.SHADER_LANGUAGE_GLSL
	src.source_compute = src_text
	var spirv := _rd.shader_compile_spirv_from_source(src)
	var err := spirv.get_stage_compile_error(RenderingDevice.SHADER_STAGE_COMPUTE)
	if not err.is_empty():
		push_error("[GeneralsInference] Shader compile error (%s): %s" % [shader_name, err])
		return RID()
	return _rd.shader_create_from_spirv(spirv)


func _make_u(binding: int, rid: RID) -> RDUniform:
	var u := RDUniform.new()
	u.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	u.binding = binding
	u.add_id(rid)
	return u


func _clear_dynamic() -> void:
	if _rd == null:
		return
	for us in _dyn_sets:
		if us.is_valid():
			_rd.free_rid(us)
	_dyn_sets.clear()
	_conv_sets.clear()
	for r in _dyn_rids:
		if r.is_valid():
			_rd.free_rid(r)
	_dyn_rids.clear()
	_us_up2 = RID()
	_us_up1 = RID()
	_us_to_tok = RID()
	_us_ln1 = RID()
	_us_qkv = RID()
	_us_mhsa = RID()
	_us_proj = RID()
	_us_ln2 = RID()
	_us_ffn1 = RID()
	_us_ffn2 = RID()
	_us_to_nchw = RID()
	_us_noop = RID()


func _make_conv_set(layer_idx: int, in_buf: RID, skip_buf: RID, out_buf: RID) -> RID:
	var us := _rd.uniform_set_create([
		_make_u(0, in_buf),
		_make_u(1, skip_buf),
		_make_u(2, _layer_w[layer_idx]),
		_make_u(3, _layer_b[layer_idx]),
		_make_u(4, out_buf),
	], _sh_conv, 0)
	_dyn_sets.append(us)
	return us


func _make_lin_set(layer_idx: int, in_buf: RID, res_buf: RID, out_buf: RID) -> RID:
	var us := _rd.uniform_set_create([
		_make_u(0, in_buf),
		_make_u(1, res_buf),
		_make_u(2, _layer_w[layer_idx]),
		_make_u(3, _layer_b[layer_idx]),
		_make_u(4, out_buf),
	], _sh_lin, 0)
	_dyn_sets.append(us)
	return us


func _make_ln_set(layer_idx: int, in_buf: RID, out_buf: RID) -> RID:
	var us := _rd.uniform_set_create([
		_make_u(0, in_buf),
		_make_u(1, _layer_w[layer_idx]),
		_make_u(2, _layer_b[layer_idx]),
		_make_u(3, out_buf),
	], _sh_ln, 0)
	_dyn_sets.append(us)
	return us


func _ensure_dynamic_buffers(batch_needed: int) -> void:
	if batch_needed <= _max_batch:
		return
	_clear_dynamic()
	_max_batch = maxi(batch_needed, maxi(8, _max_batch * 2))

	_buf_obs = _rd.storage_buffer_create(_max_batch * IN_CH * N_CELLS * 4)
	_buf_x1 = _rd.storage_buffer_create(_max_batch * C1 * 1024 * 4)
	_buf_x2 = _rd.storage_buffer_create(_max_batch * C1 * 1024 * 4)
	_buf_skip1 = _rd.storage_buffer_create(_max_batch * C1 * 1024 * 4)
	_buf_m1 = _rd.storage_buffer_create(_max_batch * C2 * 256 * 4)
	_buf_m2 = _rd.storage_buffer_create(_max_batch * C2 * 256 * 4)
	_buf_skip2 = _rd.storage_buffer_create(_max_batch * C2 * 256 * 4)
	_buf_u16 = _rd.storage_buffer_create(_max_batch * C2 * 256 * 4)
	_buf_b1 = _rd.storage_buffer_create(_max_batch * C3 * 64 * 4)
	_buf_b2 = _rd.storage_buffer_create(_max_batch * C3 * 64 * 4)
	_buf_b3 = _rd.storage_buffer_create(_max_batch * C3 * 64 * 4)
	_buf_tok = _rd.storage_buffer_create(_max_batch * 64 * C3 * 4)
	_buf_tok2 = _rd.storage_buffer_create(_max_batch * 64 * C3 * 4)
	_buf_ln = _rd.storage_buffer_create(_max_batch * 64 * C3 * 4)
	_buf_qkv = _rd.storage_buffer_create(_max_batch * 64 * (C3 * 3) * 4)
	_buf_attn = _rd.storage_buffer_create(_max_batch * 64 * C3 * 4)
	_buf_ffn = _rd.storage_buffer_create(_max_batch * 64 * FFN_DIM * 4)
	_buf_move = _rd.storage_buffer_create(_max_batch * N_MOVE_LOGITS * 4)
	_buf_noop = _rd.storage_buffer_create(_max_batch * 4)

	_dyn_rids = [
		_buf_obs, _buf_x1, _buf_x2, _buf_skip1,
		_buf_m1, _buf_m2, _buf_skip2, _buf_u16,
		_buf_b1, _buf_b2, _buf_b3,
		_buf_tok, _buf_tok2, _buf_ln, _buf_qkv, _buf_attn, _buf_ffn,
		_buf_move, _buf_noop,
	]

	_conv_sets = [
		_make_conv_set(0, _buf_obs, _buf_obs, _buf_skip1),     # 0: stem -> skip1
		_make_conv_set(1, _buf_skip1, _buf_obs, _buf_x1),      # 1: enc1_1_c1
		_make_conv_set(2, _buf_x1, _buf_skip1, _buf_x2),       # 2: enc1_1_c2
		_make_conv_set(3, _buf_x2, _buf_obs, _buf_x1),         # 3: enc1_2_c1
		_make_conv_set(4, _buf_x1, _buf_x2, _buf_skip1),       # 4: enc1_2_c2 -> skip1!
		_make_conv_set(5, _buf_skip1, _buf_obs, _buf_skip2),   # 5: down1 s=2 -> skip2
		_make_conv_set(6, _buf_skip2, _buf_obs, _buf_m1),      # 6: enc2_1_c1
		_make_conv_set(7, _buf_m1, _buf_skip2, _buf_m2),       # 7: enc2_1_c2
		_make_conv_set(8, _buf_m2, _buf_obs, _buf_m1),         # 8: enc2_2_c1
		_make_conv_set(9, _buf_m1, _buf_m2, _buf_skip2),       # 9: enc2_2_c2 -> skip2!
		_make_conv_set(10, _buf_skip2, _buf_obs, _buf_b3),     # 10: down2 s=2 -> b3
		_make_conv_set(11, _buf_b3, _buf_obs, _buf_b1),        # 11: bot_1_c1
		_make_conv_set(12, _buf_b1, _buf_b3, _buf_b2),         # 12: bot_1_c2
		_make_conv_set(13, _buf_b2, _buf_obs, _buf_b1),        # 13: bot_2_c1
		_make_conv_set(14, _buf_b1, _buf_b2, _buf_b3),         # 14: bot_2_c2 -> b3!
		_make_conv_set(15, _buf_b3, _buf_obs, _buf_b1),        # 15: up2 (1x1, 128->96 on 8x8)
		_make_conv_set(16, _buf_m1, _buf_obs, _buf_m2),        # 16: dec2_1_c1
		_make_conv_set(17, _buf_m2, _buf_m1, _buf_u16),        # 17: dec2_1_c2
		_make_conv_set(18, _buf_u16, _buf_obs, _buf_m1),       # 18: dec2_2_c1
		_make_conv_set(19, _buf_m1, _buf_u16, _buf_m2),        # 19: dec2_2_c2 -> m2!
		_make_conv_set(20, _buf_m2, _buf_obs, _buf_u16),       # 20: up1 (1x1, 96->48 on 16x16)
		_make_conv_set(21, _buf_x1, _buf_obs, _buf_x2),        # 21: dec1_1_c1
		_make_conv_set(22, _buf_x2, _buf_x1, _buf_skip1),      # 22: dec1_1_c2 -> skip1 (= d1!)
		_make_conv_set(23, _buf_skip1, _buf_obs, _buf_x1),     # 23: pol1 (3x3, 48->48)
		_make_conv_set(31, _buf_x1, _buf_obs, _buf_move),      # 24: pol_out (1x1, 48->8)
	]

	_us_to_tok = _rd.uniform_set_create([
		_make_u(0, _buf_b3),
		_make_u(1, _layer_w[24]),
		_make_u(2, _buf_tok),
	], _sh_to_tok, 0)
	_us_ln1 = _make_ln_set(25, _buf_tok, _buf_ln)
	_us_qkv = _make_lin_set(26, _buf_ln, _buf_ln, _buf_qkv)
	_us_mhsa = _rd.uniform_set_create([
		_make_u(0, _buf_qkv),
		_make_u(1, _buf_attn),
	], _sh_mhsa, 0)
	_us_proj = _make_lin_set(27, _buf_attn, _buf_tok, _buf_tok2)
	_us_ln2 = _make_ln_set(28, _buf_tok2, _buf_ln)
	_us_ffn1 = _make_lin_set(29, _buf_ln, _buf_ln, _buf_ffn)
	_us_ffn2 = _make_lin_set(30, _buf_ffn, _buf_tok2, _buf_tok)
	_us_to_nchw = _rd.uniform_set_create([
		_make_u(0, _buf_tok),
		_make_u(1, _buf_b3),
	], _sh_to_nchw, 0)

	_us_up2 = _rd.uniform_set_create([
		_make_u(0, _buf_b1),
		_make_u(1, _buf_skip2),
		_make_u(2, _buf_m1),
	], _sh_up, 0)
	_us_up1 = _rd.uniform_set_create([
		_make_u(0, _buf_u16),
		_make_u(1, _buf_skip1),
		_make_u(2, _buf_x1),
	], _sh_up, 0)
	_us_noop = _rd.uniform_set_create([
		_make_u(0, _buf_skip1),
		_make_u(1, _layer_w[32]),
		_make_u(2, _layer_b[32]),
		_make_u(3, _buf_noop),
	], _sh_noop, 0)

	_dyn_sets.append(_us_to_tok)
	_dyn_sets.append(_us_mhsa)
	_dyn_sets.append(_us_to_nchw)
	_dyn_sets.append(_us_up2)
	_dyn_sets.append(_us_up1)
	_dyn_sets.append(_us_noop)


func _dispatch_conv(cl: int, step_idx: int, batch: int, ic: int, ih: int, iw: int, oc: int, oh: int, ow: int, kh: int, stride: int, pad: int, mode: int) -> void:
	var flags := kh | (stride << 4) | (pad << 8) | (mode << 12)
	var pc := PackedInt32Array([batch, ic, ih, iw, oc, oh, ow, flags]).to_byte_array()
	_rd.compute_list_bind_uniform_set(cl, _conv_sets[step_idx], 0)
	_rd.compute_list_set_push_constant(cl, pc, pc.size())
	_rd.compute_list_dispatch(cl, int(ceili(float(ow) / 8.0)), int(ceili(float(oh) / 8.0)), batch * oc)
	_rd.compute_list_add_barrier(cl)


func _dispatch_lin(cl: int, us: RID, batch: int, in_dim: int, out_dim: int, mode: int) -> void:
	var pc := PackedInt32Array([batch, in_dim, out_dim, mode]).to_byte_array()
	_rd.compute_list_bind_uniform_set(cl, us, 0)
	_rd.compute_list_set_push_constant(cl, pc, pc.size())
	_rd.compute_list_dispatch(cl, int(ceili(float(out_dim) / 64.0)), 64, batch)
	_rd.compute_list_add_barrier(cl)


func evaluate_batch(obs_flat: PackedFloat32Array, batch_size: int) -> PackedFloat32Array:
	var t0 := Time.get_ticks_usec()
	if not loaded or not using_gpu or _rd == null or batch_size <= 0:
		return PackedFloat32Array()

	_ensure_dynamic_buffers(batch_size)
	var obs_bytes := obs_flat.to_byte_array()
	_rd.buffer_update(_buf_obs, 0, obs_bytes.size(), obs_bytes)

	var pc_b := PackedInt32Array([batch_size, 0, 0, 0]).to_byte_array()
	var cl := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(cl, _pl_conv)

	# Encoder 32x32 (c1=48)
	_dispatch_conv(cl, 0, batch_size, IN_CH, 32, 32, C1, 32, 32, 3, 1, 1, 1)
	_dispatch_conv(cl, 1, batch_size, C1, 32, 32, C1, 32, 32, 3, 1, 1, 1)
	_dispatch_conv(cl, 2, batch_size, C1, 32, 32, C1, 32, 32, 3, 1, 1, 2)
	_dispatch_conv(cl, 3, batch_size, C1, 32, 32, C1, 32, 32, 3, 1, 1, 1)
	_dispatch_conv(cl, 4, batch_size, C1, 32, 32, C1, 32, 32, 3, 1, 1, 2)

	# Encoder 16x16 (c2=96)
	_dispatch_conv(cl, 5, batch_size, C1, 32, 32, C2, 16, 16, 3, 2, 1, 1)
	_dispatch_conv(cl, 6, batch_size, C2, 16, 16, C2, 16, 16, 3, 1, 1, 1)
	_dispatch_conv(cl, 7, batch_size, C2, 16, 16, C2, 16, 16, 3, 1, 1, 2)
	_dispatch_conv(cl, 8, batch_size, C2, 16, 16, C2, 16, 16, 3, 1, 1, 1)
	_dispatch_conv(cl, 9, batch_size, C2, 16, 16, C2, 16, 16, 3, 1, 1, 2)

	# Bottleneck 8x8 (c3=128)
	_dispatch_conv(cl, 10, batch_size, C2, 16, 16, C3, 8, 8, 3, 2, 1, 1)
	_dispatch_conv(cl, 11, batch_size, C3, 8, 8, C3, 8, 8, 3, 1, 1, 1)
	_dispatch_conv(cl, 12, batch_size, C3, 8, 8, C3, 8, 8, 3, 1, 1, 2)
	_dispatch_conv(cl, 13, batch_size, C3, 8, 8, C3, 8, 8, 3, 1, 1, 1)
	_dispatch_conv(cl, 14, batch_size, C3, 8, 8, C3, 8, 8, 3, 1, 1, 2)

	# 8x8 4-head Transformer Block
	_rd.compute_list_bind_compute_pipeline(cl, _pl_to_tok)
	_rd.compute_list_bind_uniform_set(cl, _us_to_tok, 0)
	_rd.compute_list_set_push_constant(cl, pc_b, pc_b.size())
	_rd.compute_list_dispatch(cl, 64, batch_size, 1)
	_rd.compute_list_add_barrier(cl)

	_rd.compute_list_bind_compute_pipeline(cl, _pl_ln)
	_rd.compute_list_bind_uniform_set(cl, _us_ln1, 0)
	_rd.compute_list_set_push_constant(cl, pc_b, pc_b.size())
	_rd.compute_list_dispatch(cl, 64, batch_size, 1)
	_rd.compute_list_add_barrier(cl)

	_rd.compute_list_bind_compute_pipeline(cl, _pl_lin)
	_dispatch_lin(cl, _us_qkv, batch_size, C3, C3 * 3, 0)

	_rd.compute_list_bind_compute_pipeline(cl, _pl_mhsa)
	_rd.compute_list_bind_uniform_set(cl, _us_mhsa, 0)
	_rd.compute_list_set_push_constant(cl, pc_b, pc_b.size())
	_rd.compute_list_dispatch(cl, 64, N_HEADS, batch_size)
	_rd.compute_list_add_barrier(cl)

	_rd.compute_list_bind_compute_pipeline(cl, _pl_lin)
	_dispatch_lin(cl, _us_proj, batch_size, C3, C3, 2)

	_rd.compute_list_bind_compute_pipeline(cl, _pl_ln)
	_rd.compute_list_bind_uniform_set(cl, _us_ln2, 0)
	_rd.compute_list_set_push_constant(cl, pc_b, pc_b.size())
	_rd.compute_list_dispatch(cl, 64, batch_size, 1)
	_rd.compute_list_add_barrier(cl)

	_rd.compute_list_bind_compute_pipeline(cl, _pl_lin)
	_dispatch_lin(cl, _us_ffn1, batch_size, C3, FFN_DIM, 1)
	_dispatch_lin(cl, _us_ffn2, batch_size, FFN_DIM, C3, 2)

	_rd.compute_list_bind_compute_pipeline(cl, _pl_to_nchw)
	_rd.compute_list_bind_uniform_set(cl, _us_to_nchw, 0)
	_rd.compute_list_set_push_constant(cl, pc_b, pc_b.size())
	_rd.compute_list_dispatch(cl, 64, batch_size, 1)
	_rd.compute_list_add_barrier(cl)

	# Up2 (8x8: 128->96) + Upsample 8->16 + skip2 -> m1
	_rd.compute_list_bind_compute_pipeline(cl, _pl_conv)
	_dispatch_conv(cl, 15, batch_size, C3, 8, 8, C2, 8, 8, 1, 1, 0, 0)

	var pc_up2 := PackedInt32Array([batch_size, C2, 8, 16]).to_byte_array()
	_rd.compute_list_bind_compute_pipeline(cl, _pl_up)
	_rd.compute_list_bind_uniform_set(cl, _us_up2, 0)
	_rd.compute_list_set_push_constant(cl, pc_up2, pc_up2.size())
	_rd.compute_list_dispatch(cl, 2, 2, batch_size * C2)
	_rd.compute_list_add_barrier(cl)

	# Decoder 16x16 (c2=96)
	_rd.compute_list_bind_compute_pipeline(cl, _pl_conv)
	_dispatch_conv(cl, 16, batch_size, C2, 16, 16, C2, 16, 16, 3, 1, 1, 1)
	_dispatch_conv(cl, 17, batch_size, C2, 16, 16, C2, 16, 16, 3, 1, 1, 2)
	_dispatch_conv(cl, 18, batch_size, C2, 16, 16, C2, 16, 16, 3, 1, 1, 1)
	_dispatch_conv(cl, 19, batch_size, C2, 16, 16, C2, 16, 16, 3, 1, 1, 2)

	# Up1 (16x16: 96->48) + Upsample 16->32 + skip1 -> x1
	_dispatch_conv(cl, 20, batch_size, C2, 16, 16, C1, 16, 16, 1, 1, 0, 0)

	var pc_up1 := PackedInt32Array([batch_size, C1, 16, 32]).to_byte_array()
	_rd.compute_list_bind_compute_pipeline(cl, _pl_up)
	_rd.compute_list_bind_uniform_set(cl, _us_up1, 0)
	_rd.compute_list_set_push_constant(cl, pc_up1, pc_up1.size())
	_rd.compute_list_dispatch(cl, 4, 4, batch_size * C1)
	_rd.compute_list_add_barrier(cl)

	# Decoder 32x32 (c1=48) + Policy Head
	_rd.compute_list_bind_compute_pipeline(cl, _pl_conv)
	_dispatch_conv(cl, 21, batch_size, C1, 32, 32, C1, 32, 32, 3, 1, 1, 1)
	_dispatch_conv(cl, 22, batch_size, C1, 32, 32, C1, 32, 32, 3, 1, 1, 2)
	_dispatch_conv(cl, 23, batch_size, C1, 32, 32, C1, 32, 32, 3, 1, 1, 1)
	_dispatch_conv(cl, 24, batch_size, C1, 32, 32, 8, 32, 32, 1, 1, 0, 0)

	# NOOP Head (reads d1 in skip1)
	_rd.compute_list_bind_compute_pipeline(cl, _pl_noop)
	_rd.compute_list_bind_uniform_set(cl, _us_noop, 0)
	_rd.compute_list_set_push_constant(cl, pc_b, pc_b.size())
	_rd.compute_list_dispatch(cl, batch_size, 1, 1)

	_rd.compute_list_end()
	_rd.submit()
	_rd.sync()

	var moves_f := _rd.buffer_get_data(_buf_move, 0, batch_size * N_MOVE_LOGITS * 4).to_float32_array()
	var noop_f := _rd.buffer_get_data(_buf_noop, 0, batch_size * 4).to_float32_array()

	var out := PackedFloat32Array()
	out.resize(batch_size * N_ACTIONS)
	for b in range(batch_size):
		var src_off := b * N_MOVE_LOGITS
		var dst_off := b * N_ACTIONS
		for i in range(N_MOVE_LOGITS):
			out[dst_off + i] = moves_f[src_off + i]
		out[dst_off + N_MOVE_LOGITS] = noop_f[b]

	last_infer_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	return out


func dispose() -> void:
	if _rd != null:
		_clear_dynamic()
		for r in _layer_w:
			if r.is_valid():
				_rd.free_rid(r)
		for r in _layer_b:
			if r.is_valid():
				_rd.free_rid(r)
		_layer_w.clear()
		_layer_b.clear()
		for pl in [_pl_conv, _pl_up, _pl_to_tok, _pl_to_nchw, _pl_ln, _pl_lin, _pl_mhsa, _pl_noop]:
			if pl.is_valid():
				_rd.free_rid(pl)
		for sh in [_sh_conv, _sh_up, _sh_to_tok, _sh_to_nchw, _sh_ln, _sh_lin, _sh_mhsa, _sh_noop]:
			if sh.is_valid():
				_rd.free_rid(sh)
		_pl_conv = RID()
		_pl_up = RID()
		_pl_to_tok = RID()
		_pl_to_nchw = RID()
		_pl_ln = RID()
		_pl_lin = RID()
		_pl_mhsa = RID()
		_pl_noop = RID()
		_sh_conv = RID()
		_sh_up = RID()
		_sh_to_tok = RID()
		_sh_to_nchw = RID()
		_sh_ln = RID()
		_sh_lin = RID()
		_sh_mhsa = RID()
		_sh_noop = RID()
		_rd.free()
		_rd = null
	using_gpu = false
	loaded = false
	_max_batch = 0
