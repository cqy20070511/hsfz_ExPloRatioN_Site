class_name GeneralsInference
extends RefCounted

const WEIGHTS_PATH := "res://assets/models/generals_ffa_fp16.bin"
const MAGIC := "GNET"
const IN_CH: int = 16
const GRID_H: int = 24
const GRID_W: int = 24
const N_CELLS: int = 576
const N_MOVE_LOGITS: int = 8 * 576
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

const CTX_ADD_SHADER_SRC := """#version 450
layout(local_size_x = 96, local_size_y = 1, local_size_z = 1) in;

layout(push_constant, std430) uniform Params {
	uint batch_size;
	uint pad0;
	uint pad1;
	uint pad2;
} pc;

layout(set = 0, binding = 0, std430) buffer BufB { float b_feat[]; };
layout(set = 0, binding = 1, std430) readonly buffer BufW { uint w_packed[]; };
layout(set = 0, binding = 2, std430) readonly buffer BufBias { float bias[]; };

shared float sMean[96];

float read_w16(uint idx) {
	vec2 p = unpackHalf2x16(w_packed[idx >> 1u]);
	return (idx & 1u) == 0u ? p.x : p.y;
}

float silu(float x) {
	return x / (1.0 + exp(-clamp(x, -40.0, 40.0)));
}

void main() {
	uint batch_i = gl_WorkGroupID.x;
	uint c = gl_LocalInvocationID.x;
	uint base = (batch_i * 96u + c) * 144u;
	float sum = 0.0;
	for (uint i = 0u; i < 144u; ++i) {
		sum += b_feat[base + i];
	}
	sMean[c] = sum * (1.0 / 144.0);
	barrier();

	float acc = bias[c];
	uint w_off = c * 96u;
	for (uint k = 0u; k < 96u; ++k) {
		acc += sMean[k] * read_w16(w_off + k);
	}
	float add_v = silu(acc);
	for (uint i = 0u; i < 144u; ++i) {
		b_feat[base + i] += add_v;
	}
}
"""

const UPSAMPLE_ADD_SHADER_SRC := """#version 450
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(push_constant, std430) uniform Params {
	uint batch_size;
	uint ch;
	uint pad0;
	uint pad1;
} pc;

layout(set = 0, binding = 0, std430) readonly buffer BufU12 { float u12[]; };
layout(set = 0, binding = 1, std430) readonly buffer BufSkip { float skip_in[]; };
layout(set = 0, binding = 2, std430) writeonly buffer BufOut { float y_out[]; };

void main() {
	uint ox = gl_GlobalInvocationID.x;
	uint oy = gl_GlobalInvocationID.y;
	uint bz = gl_GlobalInvocationID.z;
	uint batch_i = bz / pc.ch;
	uint c = bz % pc.ch;
	if (batch_i >= pc.batch_size || ox >= 24u || oy >= 24u) {
		return;
	}
	uint idx24 = (batch_i * pc.ch + c) * 576u + oy * 24u + ox;
	uint idx12 = (batch_i * pc.ch + c) * 144u + (oy >> 1u) * 12u + (ox >> 1u);
	y_out[idx24] = u12[idx12] + skip_in[idx24];
}
"""

const NOOP_HEAD_SHADER_SRC := """#version 450
layout(local_size_x = 64, local_size_y = 1, local_size_z = 1) in;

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

shared float sMean[64];

float read_w16(uint idx) {
	vec2 p = unpackHalf2x16(w_packed[idx >> 1u]);
	return (idx & 1u) == 0u ? p.x : p.y;
}

void main() {
	uint batch_i = gl_WorkGroupID.x;
	uint c = gl_LocalInvocationID.x;
	uint base = (batch_i * 64u + c) * 576u;
	float sum = 0.0;
	for (uint i = 0u; i < 576u; ++i) {
		sum += d_feat[base + i];
	}
	sMean[c] = sum * (1.0 / 576.0);
	barrier();

	if (c == 0u) {
		float acc = bias[0];
		for (uint k = 0u; k < 64u; ++k) {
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
var _sh_ctx := RID()
var _sh_up := RID()
var _sh_noop := RID()
var _pl_conv := RID()
var _pl_ctx := RID()
var _pl_up := RID()
var _pl_noop := RID()

var _layer_w: Array[RID] = []
var _layer_b: Array[RID] = []
var _layer_meta: Array = [] # {oc, ic, kh, kw}

var _max_batch: int = 0
var _buf_obs := RID()
var _buf_x1 := RID()
var _buf_x2 := RID()
var _buf_skip := RID()
var _buf_b1 := RID()
var _buf_b2 := RID()
var _buf_b3 := RID()
var _buf_u12 := RID()
var _buf_move := RID()
var _buf_noop := RID()
var _dyn_rids: Array[RID] = []
var _dyn_sets: Array[RID] = []
var _conv_sets: Array[RID] = [] # indexed by step 0..21 matching pipeline order
var _us_ctx := RID()
var _us_up := RID()
var _us_noop := RID()


func load_weights(path: String = WEIGHTS_PATH) -> bool:
	dispose()
	if not FileAccess.file_exists(path):
		push_warning("[GeneralsInference] Weights not found: %s (falling back to heuristic AI)" % path)
		return false

	_rd = RenderingServer.create_local_rendering_device()
	if _rd == null:
		# Headless mode: clean fallback to heuristic AI
		return false

	var fa := FileAccess.open(path, FileAccess.READ)
	if fa == null:
		push_error("[GeneralsInference] Failed to open weights: %s" % path)
		dispose()
		return false

	var magic := fa.get_buffer(4).get_string_from_ascii()
	var version := fa.get_32()
	var in_ch := int(fa.get_32())
	var c1 := int(fa.get_32())
	var c2 := int(fa.get_32())
	var num_layers := int(fa.get_32())
	if magic != MAGIC or version != 1 or in_ch != IN_CH or c1 != 64 or c2 != 96 or num_layers != 23:
		push_error("[GeneralsInference] Unexpected header: magic=%s v=%d in=%d c1=%d c2=%d layers=%d" % [magic, version, in_ch, c1, c2, num_layers])
		dispose()
		return false

	_sh_conv = _compile_shader(CONV2D_FP16_SHADER_SRC, "conv2d_fp16")
	_sh_ctx = _compile_shader(CTX_ADD_SHADER_SRC, "ctx_add")
	_sh_up = _compile_shader(UPSAMPLE_ADD_SHADER_SRC, "upsample_add")
	_sh_noop = _compile_shader(NOOP_HEAD_SHADER_SRC, "noop_head")
	if not _sh_conv.is_valid() or not _sh_ctx.is_valid() or not _sh_up.is_valid() or not _sh_noop.is_valid():
		dispose()
		return false

	_pl_conv = _rd.compute_pipeline_create(_sh_conv)
	_pl_ctx = _rd.compute_pipeline_create(_sh_ctx)
	_pl_up = _rd.compute_pipeline_create(_sh_up)
	_pl_noop = _rd.compute_pipeline_create(_sh_noop)

	_layer_w.clear()
	_layer_b.clear()
	_layer_meta.clear()
	for _i in range(num_layers):
		var oc := int(fa.get_32())
		var ic := int(fa.get_32())
		var kh := int(fa.get_32())
		var kw := int(fa.get_32())
		var w_bytes := fa.get_buffer(oc * ic * kh * kw * 2)
		var b_bytes := fa.get_buffer(oc * 4)
		_layer_w.append(_rd.storage_buffer_create(w_bytes.size(), w_bytes))
		_layer_b.append(_rd.storage_buffer_create(b_bytes.size(), b_bytes))
		_layer_meta.append({"oc": oc, "ic": ic, "kh": kh, "kw": kw})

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
	_us_ctx = RID()
	_us_up = RID()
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


func _ensure_dynamic_buffers(batch_needed: int) -> void:
	if batch_needed <= _max_batch:
		return
	_clear_dynamic()
	_max_batch = maxi(batch_needed, maxi(8, _max_batch * 2))

	_buf_obs = _rd.storage_buffer_create(_max_batch * IN_CH * N_CELLS * 4)
	_buf_x1 = _rd.storage_buffer_create(_max_batch * 64 * N_CELLS * 4)
	_buf_x2 = _rd.storage_buffer_create(_max_batch * 64 * N_CELLS * 4)
	_buf_skip = _rd.storage_buffer_create(_max_batch * 64 * N_CELLS * 4)
	_buf_b1 = _rd.storage_buffer_create(_max_batch * 96 * 144 * 4)
	_buf_b2 = _rd.storage_buffer_create(_max_batch * 96 * 144 * 4)
	_buf_b3 = _rd.storage_buffer_create(_max_batch * 96 * 144 * 4)
	_buf_u12 = _rd.storage_buffer_create(_max_batch * 64 * 144 * 4)
	_buf_move = _rd.storage_buffer_create(_max_batch * N_MOVE_LOGITS * 4)
	_buf_noop = _rd.storage_buffer_create(_max_batch * 4)
	_dyn_rids = [_buf_obs, _buf_x1, _buf_x2, _buf_skip, _buf_b1, _buf_b2, _buf_b3, _buf_u12, _buf_move, _buf_noop]

	# Dummy skip binding when mode != 2 (must be distinct from out_buf)
	_conv_sets = [
		_make_conv_set(0, _buf_obs, _buf_obs, _buf_x1),     # 0: stem
		_make_conv_set(1, _buf_x1, _buf_obs, _buf_x2),      # 1: enc1_c1
		_make_conv_set(2, _buf_x2, _buf_x1, _buf_skip),     # 2: enc1_c2 (+x1 -> skip)
		_make_conv_set(3, _buf_skip, _buf_obs, _buf_x1),    # 3: enc2_c1
		_make_conv_set(4, _buf_x1, _buf_skip, _buf_x2),     # 4: enc2_c2 (+skip -> x2)
		_make_conv_set(5, _buf_x2, _buf_obs, _buf_x1),      # 5: enc3_c1
		_make_conv_set(6, _buf_x1, _buf_x2, _buf_skip),     # 6: enc3_c2 (+x2 -> skip=U-Net skip!)
		_make_conv_set(7, _buf_skip, _buf_obs, _buf_b1),    # 7: down s=2
		_make_conv_set(8, _buf_b1, _buf_obs, _buf_b2),      # 8: bot1_c1
		_make_conv_set(9, _buf_b2, _buf_b1, _buf_b3),       # 9: bot1_c2 (+b1 -> b3)
		_make_conv_set(10, _buf_b3, _buf_obs, _buf_b1),     # 10: bot2_c1
		_make_conv_set(11, _buf_b1, _buf_b3, _buf_b2),      # 11: bot2_c2 (+b3 -> b2)
		_make_conv_set(12, _buf_b2, _buf_obs, _buf_b1),     # 12: bot3_c1
		_make_conv_set(13, _buf_b1, _buf_b2, _buf_b3),      # 13: bot3_c2 (+b2 -> b3)
		_make_conv_set(14, _buf_b3, _buf_obs, _buf_u12),    # 14: up (1x1, no silu)
		_make_conv_set(15, _buf_x1, _buf_obs, _buf_x2),     # 15: dec1_c1
		_make_conv_set(16, _buf_x2, _buf_x1, _buf_skip),    # 16: dec1_c2 (+x1 -> skip)
		_make_conv_set(17, _buf_skip, _buf_obs, _buf_x1),   # 17: dec2_c1
		_make_conv_set(18, _buf_x1, _buf_skip, _buf_x2),    # 18: dec2_c2 (+skip -> x2=d!)
		_make_conv_set(19, _buf_x2, _buf_obs, _buf_x1),     # 19: pol1
		_make_conv_set(21, _buf_x1, _buf_obs, _buf_move),   # 20: pol_out (1x1, no silu)
	]

	_us_ctx = _rd.uniform_set_create([
		_make_u(0, _buf_b3),
		_make_u(1, _layer_w[20]),
		_make_u(2, _layer_b[20]),
	], _sh_ctx, 0)
	_us_up = _rd.uniform_set_create([
		_make_u(0, _buf_u12),
		_make_u(1, _buf_skip),
		_make_u(2, _buf_x1),
	], _sh_up, 0)
	_us_noop = _rd.uniform_set_create([
		_make_u(0, _buf_x2),
		_make_u(1, _layer_w[22]),
		_make_u(2, _layer_b[22]),
		_make_u(3, _buf_noop),
	], _sh_noop, 0)
	_dyn_sets.append(_us_ctx)
	_dyn_sets.append(_us_up)
	_dyn_sets.append(_us_noop)


func _dispatch_conv(cl: int, step_idx: int, batch: int, ic: int, ih: int, iw: int, oc: int, oh: int, ow: int, kh: int, stride: int, pad: int, mode: int) -> void:
	var flags := kh | (stride << 4) | (pad << 8) | (mode << 12)
	var pc := PackedInt32Array([batch, ic, ih, iw, oc, oh, ow, flags]).to_byte_array()
	_rd.compute_list_bind_uniform_set(cl, _conv_sets[step_idx], 0)
	_rd.compute_list_set_push_constant(cl, pc, pc.size())
	_rd.compute_list_dispatch(cl, int(ceili(float(ow) / 8.0)), int(ceili(float(oh) / 8.0)), batch * oc)
	_rd.compute_list_add_barrier(cl)


func evaluate_batch(obs_flat: PackedFloat32Array, batch_size: int) -> PackedFloat32Array:
	var t0 := Time.get_ticks_usec()
	if not loaded or not using_gpu or _rd == null or batch_size <= 0:
		return PackedFloat32Array()

	_ensure_dynamic_buffers(batch_size)
	var obs_bytes := obs_flat.to_byte_array()
	_rd.buffer_update(_buf_obs, 0, obs_bytes.size(), obs_bytes)

	var cl := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(cl, _pl_conv)

	# Encoder (24x24)
	_dispatch_conv(cl, 0, batch_size, 16, 24, 24, 64, 24, 24, 3, 1, 1, 1)
	_dispatch_conv(cl, 1, batch_size, 64, 24, 24, 64, 24, 24, 3, 1, 1, 1)
	_dispatch_conv(cl, 2, batch_size, 64, 24, 24, 64, 24, 24, 3, 1, 1, 2)
	_dispatch_conv(cl, 3, batch_size, 64, 24, 24, 64, 24, 24, 3, 1, 1, 1)
	_dispatch_conv(cl, 4, batch_size, 64, 24, 24, 64, 24, 24, 3, 1, 1, 2)
	_dispatch_conv(cl, 5, batch_size, 64, 24, 24, 64, 24, 24, 3, 1, 1, 1)
	_dispatch_conv(cl, 6, batch_size, 64, 24, 24, 64, 24, 24, 3, 1, 1, 2)

	# Downsample + Bottleneck (12x12)
	_dispatch_conv(cl, 7, batch_size, 64, 24, 24, 96, 12, 12, 3, 2, 1, 1)
	_dispatch_conv(cl, 8, batch_size, 96, 12, 12, 96, 12, 12, 3, 1, 1, 1)
	_dispatch_conv(cl, 9, batch_size, 96, 12, 12, 96, 12, 12, 3, 1, 1, 2)
	_dispatch_conv(cl, 10, batch_size, 96, 12, 12, 96, 12, 12, 3, 1, 1, 1)
	_dispatch_conv(cl, 11, batch_size, 96, 12, 12, 96, 12, 12, 3, 1, 1, 2)
	_dispatch_conv(cl, 12, batch_size, 96, 12, 12, 96, 12, 12, 3, 1, 1, 1)
	_dispatch_conv(cl, 13, batch_size, 96, 12, 12, 96, 12, 12, 3, 1, 1, 2)

	# Global Context Add (12x12 in-place on b3)
	var pc_b := PackedInt32Array([batch_size, 0, 0, 0]).to_byte_array()
	_rd.compute_list_bind_compute_pipeline(cl, _pl_ctx)
	_rd.compute_list_bind_uniform_set(cl, _us_ctx, 0)
	_rd.compute_list_set_push_constant(cl, pc_b, pc_b.size())
	_rd.compute_list_dispatch(cl, batch_size, 1, 1)
	_rd.compute_list_add_barrier(cl)

	# Up projection (12x12, no SiLU)
	_rd.compute_list_bind_compute_pipeline(cl, _pl_conv)
	_dispatch_conv(cl, 14, batch_size, 96, 12, 12, 64, 12, 12, 1, 1, 0, 0)

	# 2x Nearest Upsample + Skip Add -> x1
	var pc_up := PackedInt32Array([batch_size, 64, 0, 0]).to_byte_array()
	_rd.compute_list_bind_compute_pipeline(cl, _pl_up)
	_rd.compute_list_bind_uniform_set(cl, _us_up, 0)
	_rd.compute_list_set_push_constant(cl, pc_up, pc_up.size())
	_rd.compute_list_dispatch(cl, 3, 3, batch_size * 64)
	_rd.compute_list_add_barrier(cl)

	# Decoder + Policy Conv
	_rd.compute_list_bind_compute_pipeline(cl, _pl_conv)
	_dispatch_conv(cl, 15, batch_size, 64, 24, 24, 64, 24, 24, 3, 1, 1, 1)
	_dispatch_conv(cl, 16, batch_size, 64, 24, 24, 64, 24, 24, 3, 1, 1, 2)
	_dispatch_conv(cl, 17, batch_size, 64, 24, 24, 64, 24, 24, 3, 1, 1, 1)
	_dispatch_conv(cl, 18, batch_size, 64, 24, 24, 64, 24, 24, 3, 1, 1, 2)
	_dispatch_conv(cl, 19, batch_size, 64, 24, 24, 64, 24, 24, 3, 1, 1, 1)
	_dispatch_conv(cl, 20, batch_size, 64, 24, 24, 8, 24, 24, 1, 1, 0, 0)

	# NO-OP Head (reads d in x2)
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
		_layer_meta.clear()
		for pl in [_pl_conv, _pl_ctx, _pl_up, _pl_noop]:
			if pl.is_valid():
				_rd.free_rid(pl)
		for sh in [_sh_conv, _sh_ctx, _sh_up, _sh_noop]:
			if sh.is_valid():
				_rd.free_rid(sh)
		_pl_conv = RID()
		_pl_ctx = RID()
		_pl_up = RID()
		_pl_noop = RID()
		_sh_conv = RID()
		_sh_ctx = RID()
		_sh_up = RID()
		_sh_noop = RID()
		_rd.free()
		_rd = null
	using_gpu = false
	loaded = false
	_max_batch = 0
