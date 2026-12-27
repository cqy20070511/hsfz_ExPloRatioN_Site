class_name DouzeroInference
extends RefCounted

const WEIGHTS_PATH := "res://assets/models/douzero_wp_fp16.bin"
const MAGIC := "DZ16"

const LSTM_SHADER_SRC := """#version 450
layout(local_size_x = 128, local_size_y = 1, local_size_z = 1) in;

layout(set = 0, binding = 0, std430) readonly buffer BufZ { float z[]; };
layout(set = 0, binding = 1, std430) readonly buffer BufWIH { float w_ih[]; };
layout(set = 0, binding = 2, std430) readonly buffer BufWHH { float w_hh[]; };
layout(set = 0, binding = 3, std430) readonly buffer BufBias { float bias[]; };
layout(set = 0, binding = 4, std430) writeonly buffer BufOut { float h_out[]; };

shared float sH[128];

float safe_sigmoid(float x) {
	return 1.0 / (1.0 + exp(-clamp(x, -40.0, 40.0)));
}

float safe_tanh(float x) {
	float ax = abs(x);
	float e = exp(-2.0 * min(ax, 20.0));
	float r = (1.0 - e) / (1.0 + e);
	return x >= 0.0 ? r : -r;
}

void main() {
	uint tid = gl_LocalInvocationID.x;
	float c_val = 0.0;
	sH[tid] = 0.0;
	barrier();

	uint r_i = tid;
	uint r_f = tid + 128u;
	uint r_g = tid + 256u;
	uint r_o = tid + 384u;

	for (uint t = 0u; t < 5u; ++t) {
		float acc_i = bias[r_i];
		float acc_f = bias[r_f];
		float acc_g = bias[r_g];
		float acc_o = bias[r_o];

		uint z_base = t * 162u;
		for (uint k = 0u; k < 162u; ++k) {
			float zv = z[z_base + k];
			acc_i += w_ih[r_i * 162u + k] * zv;
			acc_f += w_ih[r_f * 162u + k] * zv;
			acc_g += w_ih[r_g * 162u + k] * zv;
			acc_o += w_ih[r_o * 162u + k] * zv;
		}
		for (uint k = 0u; k < 128u; ++k) {
			float hv = sH[k];
			acc_i += w_hh[r_i * 128u + k] * hv;
			acc_f += w_hh[r_f * 128u + k] * hv;
			acc_g += w_hh[r_g * 128u + k] * hv;
			acc_o += w_hh[r_o * 128u + k] * hv;
		}

		float i_gate = safe_sigmoid(acc_i);
		float f_gate = safe_sigmoid(acc_f);
		float g_gate = safe_tanh(acc_g);
		float o_gate = safe_sigmoid(acc_o);

		c_val = f_gate * c_val + i_gate * g_gate;
		barrier();
		sH[tid] = o_gate * safe_tanh(c_val);
		barrier();
	}

	h_out[tid] = sH[tid];
}
"""

const ASSEMBLE_X_SHADER_SRC := """#version 450
layout(local_size_x = 64, local_size_y = 4, local_size_z = 1) in;

layout(push_constant, std430) uniform Params {
	uint batch_size;
	uint state_dim;
	uint in_dim_padded;
	uint pad0;
} pc;

layout(set = 0, binding = 0, std430) readonly buffer BufLstm { float lstm[]; };
layout(set = 0, binding = 1, std430) readonly buffer BufState { float st[]; };
layout(set = 0, binding = 2, std430) readonly buffer BufAct { float act[]; };
layout(set = 0, binding = 3, std430) writeonly buffer BufX { float x_out[]; };

void main() {
	uint col = gl_GlobalInvocationID.x;
	uint row = gl_GlobalInvocationID.y;
	if (row >= pc.batch_size || col >= pc.in_dim_padded) {
		return;
	}
	float v = 0.0;
	if (col < 128u) {
		v = lstm[col];
	} else if (col < 128u + pc.state_dim) {
		v = st[col - 128u];
	} else if (col < 128u + pc.state_dim + 54u) {
		v = act[row * 54u + (col - 128u - pc.state_dim)];
	}
	x_out[row * pc.in_dim_padded + col] = v;
}
"""

const MLP_FP16_SHADER_SRC := """#version 450
layout(local_size_x = 16, local_size_y = 16, local_size_z = 1) in;

layout(push_constant, std430) uniform Params {
	uint batch_size;
	uint in_pairs;
	uint out_dim;
	uint apply_relu;
} pc;

layout(set = 0, binding = 0, std430) readonly buffer BufIn { float x_in[]; };
layout(set = 0, binding = 1, std430) readonly buffer BufW { uint w_packed[]; };
layout(set = 0, binding = 2, std430) readonly buffer BufB { float b_in[]; };
layout(set = 0, binding = 3, std430) writeonly buffer BufOut { float y_out[]; };

shared float sX[16][32];
shared float sW[16][32];

void main() {
	uint lx = gl_LocalInvocationID.x;
	uint ly = gl_LocalInvocationID.y;
	uint row = gl_WorkGroupID.y * 16u + ly;
	uint out_col = gl_WorkGroupID.x * 16u + lx;
	uint w_row = gl_WorkGroupID.x * 16u + ly;
	uint in_dim = pc.in_pairs * 2u;

	float acc = 0.0;
	for (uint kt = 0u; kt < pc.in_pairs; kt += 16u) {
		uint k_pair = kt + lx;
		if (row < pc.batch_size && k_pair < pc.in_pairs) {
			uint x_idx = row * in_dim + k_pair * 2u;
			sX[ly][lx * 2u] = x_in[x_idx];
			sX[ly][lx * 2u + 1u] = x_in[x_idx + 1u];
		} else {
			sX[ly][lx * 2u] = 0.0;
			sX[ly][lx * 2u + 1u] = 0.0;
		}

		if (w_row < pc.out_dim && k_pair < pc.in_pairs) {
			vec2 wv = unpackHalf2x16(w_packed[w_row * pc.in_pairs + k_pair]);
			sW[ly][lx * 2u] = wv.x;
			sW[ly][lx * 2u + 1u] = wv.y;
		} else {
			sW[ly][lx * 2u] = 0.0;
			sW[ly][lx * 2u + 1u] = 0.0;
		}

		barrier();
		for (uint k = 0u; k < 32u; ++k) {
			acc += sX[ly][k] * sW[lx][k];
		}
		barrier();
	}

	if (row < pc.batch_size && out_col < pc.out_dim) {
		acc += b_in[out_col];
		if (pc.apply_relu != 0u && acc < 0.0) {
			acc = 0.0;
		}
		y_out[row * pc.out_dim + out_col] = acc;
	}
}
"""

var loaded: bool = false
var using_gpu: bool = false
var last_infer_ms: float = 0.0

var _roles_cpu: Array = [] # Array of Dictionaries with CPU weights
var _rd: RenderingDevice = null
var _sh_lstm := RID()
var _sh_assemble := RID()
var _sh_mlp := RID()
var _pl_lstm := RID()
var _pl_assemble := RID()
var _pl_mlp := RID()

var _role_gpu: Array = [] # per-role static weight RIDs + uniform sets
var _max_batch: int = 0
var _buf_z := RID()
var _buf_state := RID()
var _buf_act := RID()
var _buf_lstm := RID()
var _buf_x := RID()
var _buf_a := RID()
var _buf_b := RID()
var _buf_out := RID()
var _dyn_rids: Array[RID] = []
var _dyn_sets: Array[RID] = []


func load_weights(path: String = WEIGHTS_PATH, force_cpu: bool = false) -> bool:
	dispose()
	if not FileAccess.file_exists(path):
		push_error("[DouzeroInference] Missing weights file: %s" % path)
		return false

	var fa := FileAccess.open(path, FileAccess.READ)
	if fa == null:
		push_error("[DouzeroInference] Failed to open weights file: %s" % path)
		return false

	var magic_bytes := fa.get_buffer(4)
	if magic_bytes.get_string_from_ascii() != MAGIC:
		push_error("[DouzeroInference] Invalid magic in %s" % path)
		return false
	var version := fa.get_32()
	var role_count := fa.get_32()
	if version != 1 or role_count != 3:
		push_error("[DouzeroInference] Unsupported version=%d role_count=%d" % [version, role_count])
		return false

	_roles_cpu.clear()
	for _r in range(role_count):
		var x_dim := int(fa.get_32())
		var d1_in_pad := int(fa.get_32())
		var state_dim := x_dim - 54

		var w_ih_bytes := fa.get_buffer(512 * 162 * 4)
		var w_hh_bytes := fa.get_buffer(512 * 128 * 4)
		var b_l0_bytes := fa.get_buffer(512 * 4)

		var layer_specs: Array = [
			{"out": 512, "in_pad": d1_in_pad, "relu": 1},
			{"out": 512, "in_pad": 512, "relu": 1},
			{"out": 512, "in_pad": 512, "relu": 1},
			{"out": 512, "in_pad": 512, "relu": 1},
			{"out": 512, "in_pad": 512, "relu": 1},
			{"out": 1, "in_pad": 512, "relu": 0},
		]
		var layers: Array = []
		for ls_v in layer_specs:
			var ls: Dictionary = ls_v
			var o_dim := int(ls["out"])
			var i_pad := int(ls["in_pad"])
			var w_bytes := fa.get_buffer(o_dim * i_pad * 2)
			var b_bytes := fa.get_buffer(o_dim * 4)
			layers.append({
				"out": o_dim,
				"in_pad": i_pad,
				"in_pairs": int(i_pad / 2),
				"relu": int(ls["relu"]),
				"w_bytes": w_bytes,
				"b_bytes": b_bytes,
			})

		_roles_cpu.append({
			"x_dim": x_dim,
			"state_dim": state_dim,
			"d1_in_pad": d1_in_pad,
			"w_ih_bytes": w_ih_bytes,
			"w_hh_bytes": w_hh_bytes,
			"b_l0_bytes": b_l0_bytes,
			"layers": layers,
		})

	if not force_cpu:
		using_gpu = _init_gpu()
	else:
		using_gpu = false

	loaded = true
	return true


func _compile_shader(src_text: String, shader_name: String) -> RID:
	var src := RDShaderSource.new()
	src.language = RenderingDevice.SHADER_LANGUAGE_GLSL
	src.source_compute = src_text
	var spirv := _rd.shader_compile_spirv_from_source(src)
	var err := spirv.get_stage_compile_error(RenderingDevice.SHADER_STAGE_COMPUTE)
	if not err.is_empty():
		push_error("[DouzeroInference] Shader compile error (%s): %s" % [shader_name, err])
		return RID()
	return _rd.shader_create_from_spirv(spirv)


func _init_gpu() -> bool:
	_rd = RenderingServer.create_local_rendering_device()
	if _rd == null:
		return false

	_sh_lstm = _compile_shader(LSTM_SHADER_SRC, "lstm")
	_sh_assemble = _compile_shader(ASSEMBLE_X_SHADER_SRC, "assemble_x")
	_sh_mlp = _compile_shader(MLP_FP16_SHADER_SRC, "mlp_fp16")
	if not _sh_lstm.is_valid() or not _sh_assemble.is_valid() or not _sh_mlp.is_valid():
		dispose()
		return false

	_pl_lstm = _rd.compute_pipeline_create(_sh_lstm)
	_pl_assemble = _rd.compute_pipeline_create(_sh_assemble)
	_pl_mlp = _rd.compute_pipeline_create(_sh_mlp)

	# Upload static weights for all 3 roles once
	_role_gpu.clear()
	for r in range(_roles_cpu.size()):
		var rc: Dictionary = _roles_cpu[r]
		var w_ih := _rd.storage_buffer_create((rc["w_ih_bytes"] as PackedByteArray).size(), rc["w_ih_bytes"])
		var w_hh := _rd.storage_buffer_create((rc["w_hh_bytes"] as PackedByteArray).size(), rc["w_hh_bytes"])
		var b_l0 := _rd.storage_buffer_create((rc["b_l0_bytes"] as PackedByteArray).size(), rc["b_l0_bytes"])
		var gpu_layers: Array = []
		var cpu_layers: Array = rc["layers"]
		for li in range(cpu_layers.size()):
			var cl: Dictionary = cpu_layers[li]
			var wb: PackedByteArray = cl["w_bytes"]
			var bb: PackedByteArray = cl["b_bytes"]
			gpu_layers.append({
				"out": int(cl["out"]),
				"in_pad": int(cl["in_pad"]),
				"in_pairs": int(cl["in_pairs"]),
				"relu": int(cl["relu"]),
				"w": _rd.storage_buffer_create(wb.size(), wb),
				"b": _rd.storage_buffer_create(bb.size(), bb),
			})
		_role_gpu.append({
			"state_dim": int(rc["state_dim"]),
			"d1_in_pad": int(rc["d1_in_pad"]),
			"w_ih": w_ih,
			"w_hh": w_hh,
			"b_l0": b_l0,
			"layers": gpu_layers,
			"us_lstm": RID(),
			"us_assemble": RID(),
			"us_mlp": [],
		})

	_ensure_dynamic_buffers(256)
	# Release duplicate CPU weight copies only after GPU init succeeded (keep CPU arrays empty to save RAM)
	return true


func _make_uniform(binding: int, buf: RID) -> RDUniform:
	var u := RDUniform.new()
	u.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	u.binding = binding
	u.add_id(buf)
	return u


func _clear_dynamic_buffers() -> void:
	if _rd == null:
		return
	for us in _dyn_sets:
		if us.is_valid():
			_rd.free_rid(us)
	_dyn_sets.clear()
	for rid in _dyn_rids:
		if rid.is_valid():
			_rd.free_rid(rid)
	_dyn_rids.clear()
	for rg_v in _role_gpu:
		var rg: Dictionary = rg_v
		rg["us_lstm"] = RID()
		rg["us_assemble"] = RID()
		rg["us_mlp"] = []


func _ensure_dynamic_buffers(batch_needed: int) -> void:
	if batch_needed <= _max_batch:
		return
	_clear_dynamic_buffers()
	_max_batch = maxi(batch_needed, maxi(256, _max_batch * 2))

	_buf_z = _rd.storage_buffer_create(810 * 4)
	_buf_state = _rd.storage_buffer_create(430 * 4) # fits both 319 and 430
	_buf_act = _rd.storage_buffer_create(_max_batch * 54 * 4)
	_buf_lstm = _rd.storage_buffer_create(128 * 4)
	_buf_x = _rd.storage_buffer_create(_max_batch * 612 * 4) # fits both 502 and 612
	_buf_a = _rd.storage_buffer_create(_max_batch * 512 * 4)
	_buf_b = _rd.storage_buffer_create(_max_batch * 512 * 4)
	_buf_out = _rd.storage_buffer_create(_max_batch * 4)
	_dyn_rids = [_buf_z, _buf_state, _buf_act, _buf_lstm, _buf_x, _buf_a, _buf_b, _buf_out]

	for rg_v in _role_gpu:
		var rg: Dictionary = rg_v
		var us_lstm := _rd.uniform_set_create([
			_make_uniform(0, _buf_z),
			_make_uniform(1, rg["w_ih"] as RID),
			_make_uniform(2, rg["w_hh"] as RID),
			_make_uniform(3, rg["b_l0"] as RID),
			_make_uniform(4, _buf_lstm),
		], _sh_lstm, 0)
		var us_asm := _rd.uniform_set_create([
			_make_uniform(0, _buf_lstm),
			_make_uniform(1, _buf_state),
			_make_uniform(2, _buf_act),
			_make_uniform(3, _buf_x),
		], _sh_assemble, 0)
		var us_mlp: Array[RID] = []
		var glayers: Array = rg["layers"]
		# Ping-pong: dense1(x->a), dense2(a->b), dense3(b->a), dense4(a->b), dense5(b->a), dense6(a->out)
		var in_bufs: Array[RID] = [_buf_x, _buf_a, _buf_b, _buf_a, _buf_b, _buf_a]
		var out_bufs: Array[RID] = [_buf_a, _buf_b, _buf_a, _buf_b, _buf_a, _buf_out]
		for li in range(glayers.size()):
			var gl: Dictionary = glayers[li]
			var us := _rd.uniform_set_create([
				_make_uniform(0, in_bufs[li]),
				_make_uniform(1, gl["w"] as RID),
				_make_uniform(2, gl["b"] as RID),
				_make_uniform(3, out_bufs[li]),
			], _sh_mlp, 0)
			us_mlp.append(us)
			_dyn_sets.append(us)
		_dyn_sets.append(us_lstm)
		_dyn_sets.append(us_asm)
		rg["us_lstm"] = us_lstm
		rg["us_assemble"] = us_asm
		rg["us_mlp"] = us_mlp


func evaluate_batch(
	role_id: int,
	z: PackedFloat32Array,
	x_no_action: PackedFloat32Array,
	actions_flat: PackedFloat32Array,
	batch_size: int
) -> PackedFloat32Array:
	var t0 := Time.get_ticks_usec()
	if not loaded or batch_size <= 0 or role_id < 0 or role_id >= 3:
		return PackedFloat32Array()

	var res: PackedFloat32Array
	if using_gpu and _rd != null:
		res = _eval_gpu(role_id, z, x_no_action, actions_flat, batch_size)
	else:
		res = _eval_cpu(role_id, z, x_no_action, actions_flat, batch_size)
	last_infer_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	return res


func _eval_gpu(
	role_id: int,
	z: PackedFloat32Array,
	x_no_action: PackedFloat32Array,
	actions_flat: PackedFloat32Array,
	batch_size: int
) -> PackedFloat32Array:
	_ensure_dynamic_buffers(batch_size)
	var rg: Dictionary = _role_gpu[role_id]
	var state_dim := int(rg["state_dim"])
	var d1_in_pad := int(rg["d1_in_pad"])

	var zb := z.to_byte_array()
	var sb := x_no_action.to_byte_array()
	var ab := actions_flat.to_byte_array()
	_rd.buffer_update(_buf_z, 0, zb.size(), zb)
	_rd.buffer_update(_buf_state, 0, sb.size(), sb)
	_rd.buffer_update(_buf_act, 0, ab.size(), ab)

	var cl := _rd.compute_list_begin()

	# 1. LSTM (5 steps, 128 hidden)
	_rd.compute_list_bind_compute_pipeline(cl, _pl_lstm)
	_rd.compute_list_bind_uniform_set(cl, rg["us_lstm"] as RID, 0)
	_rd.compute_list_dispatch(cl, 1, 1, 1)
	_rd.compute_list_add_barrier(cl)

	# 2. Assemble X batch [batch_size, d1_in_pad]
	var pc_asm := PackedInt32Array([batch_size, state_dim, d1_in_pad, 0]).to_byte_array()
	_rd.compute_list_bind_compute_pipeline(cl, _pl_assemble)
	_rd.compute_list_bind_uniform_set(cl, rg["us_assemble"] as RID, 0)
	_rd.compute_list_set_push_constant(cl, pc_asm, pc_asm.size())
	_rd.compute_list_dispatch(cl, int(ceili(float(d1_in_pad) / 64.0)), int(ceili(float(batch_size) / 4.0)), 1)
	_rd.compute_list_add_barrier(cl)

	# 3. 6-layer MLP (FP16 weights unpacked to FP32 in tiled shared-mem GEMM)
	_rd.compute_list_bind_compute_pipeline(cl, _pl_mlp)
	var glayers: Array = rg["layers"]
	var us_mlp: Array = rg["us_mlp"]
	var gy := int(ceili(float(batch_size) / 16.0))
	for li in range(glayers.size()):
		var gl: Dictionary = glayers[li]
		var out_dim := int(gl["out"])
		var in_pairs := int(gl["in_pairs"])
		var relu := int(gl["relu"])
		var pc := PackedInt32Array([batch_size, in_pairs, out_dim, relu]).to_byte_array()
		_rd.compute_list_bind_uniform_set(cl, us_mlp[li] as RID, 0)
		_rd.compute_list_set_push_constant(cl, pc, pc.size())
		_rd.compute_list_dispatch(cl, int(ceili(float(out_dim) / 16.0)), gy, 1)
		if li + 1 < glayers.size():
			_rd.compute_list_add_barrier(cl)

	_rd.compute_list_end()
	_rd.submit()
	_rd.sync()

	var out_bytes := _rd.buffer_get_data(_buf_out, 0, batch_size * 4)
	return out_bytes.to_float32_array()


static func _half_to_float(h: int) -> float:
	var sign_bit := (h >> 15) & 1
	var exp_bits := (h >> 10) & 0x1F
	var mant := h & 0x3FF
	var val := 0.0
	if exp_bits == 0:
		if mant != 0:
			val = float(mant) * pow(2.0, -24.0)
	elif exp_bits == 31:
		val = INF if mant == 0 else NAN
	else:
		val = float(1024 + mant) * pow(2.0, float(exp_bits - 25))
	return -val if sign_bit != 0 else val


static func _sigmoid(x: float) -> float:
	return 1.0 / (1.0 + exp(-clampf(x, -40.0, 40.0)))


static func _safe_tanh(x: float) -> float:
	var ax := absf(x)
	var e := exp(-2.0 * minf(ax, 20.0))
	var r := (1.0 - e) / (1.0 + e)
	return r if x >= 0.0 else -r


func _eval_cpu(
	role_id: int,
	z: PackedFloat32Array,
	x_no_action: PackedFloat32Array,
	actions_flat: PackedFloat32Array,
	batch_size: int
) -> PackedFloat32Array:
	var rc: Dictionary = _roles_cpu[role_id]
	var state_dim := int(rc["state_dim"])
	var d1_in_pad := int(rc["d1_in_pad"])
	var w_ih := (rc["w_ih_bytes"] as PackedByteArray).to_float32_array()
	var w_hh := (rc["w_hh_bytes"] as PackedByteArray).to_float32_array()
	var b_l0 := (rc["b_l0_bytes"] as PackedByteArray).to_float32_array()

	# LSTM forward (5 steps)
	var h := PackedFloat32Array()
	h.resize(128)
	h.fill(0.0)
	var c := PackedFloat32Array()
	c.resize(128)
	c.fill(0.0)
	var h_next := PackedFloat32Array()
	h_next.resize(128)

	for t in range(5):
		var z_off := t * 162
		for j in range(128):
			var gi := b_l0[j]
			var gf := b_l0[j + 128]
			var gg := b_l0[j + 256]
			var go := b_l0[j + 384]
			var ri := j * 162
			var rf := (j + 128) * 162
			var rg := (j + 256) * 162
			var ro := (j + 384) * 162
			for k in range(162):
				var zv := z[z_off + k]
				if zv != 0.0:
					gi += w_ih[ri + k] * zv
					gf += w_ih[rf + k] * zv
					gg += w_ih[rg + k] * zv
					go += w_ih[ro + k] * zv
			var hi := j * 128
			var hf := (j + 128) * 128
			var hg := (j + 256) * 128
			var ho := (j + 384) * 128
			for k in range(128):
				var hv := h[k]
				gi += w_hh[hi + k] * hv
				gf += w_hh[hf + k] * hv
				gg += w_hh[hg + k] * hv
				go += w_hh[ho + k] * hv
			var iv := _sigmoid(gi)
			var fv := _sigmoid(gf)
			var gv := _safe_tanh(gg)
			var ov := _sigmoid(go)
			c[j] = fv * c[j] + iv * gv
			h_next[j] = ov * _safe_tanh(c[j])
		for j in range(128):
			h[j] = h_next[j]

	# Decode layers once and evaluate batch
	var layers: Array = rc["layers"]
	var decoded_w: Array = []
	var decoded_b: Array = []
	for li in range(layers.size()):
		var ly: Dictionary = layers[li]
		var wb: PackedByteArray = ly["w_bytes"]
		var count := int(wb.size() / 2)
		var wf := PackedFloat32Array()
		wf.resize(count)
		for idx in range(count):
			var u16 := wb[idx * 2] | (wb[idx * 2 + 1] << 8)
			wf[idx] = _half_to_float(u16)
		decoded_w.append(wf)
		decoded_b.append((ly["b_bytes"] as PackedByteArray).to_float32_array())

	# Precompute shared prefix contribution for layer 1
	var l0: Dictionary = layers[0]
	var w0: PackedFloat32Array = decoded_w[0]
	var b0: PackedFloat32Array = decoded_b[0]
	var prefix_dim := 128 + state_dim
	var base0 := PackedFloat32Array()
	base0.resize(512)
	for o in range(512):
		var acc := b0[o]
		var r_off := o * d1_in_pad
		for k in range(128):
			acc += w0[r_off + k] * h[k]
		for k in range(state_dim):
			var sv := x_no_action[k]
			if sv != 0.0:
				acc += w0[r_off + 128 + k] * sv
		base0[o] = acc

	var results := PackedFloat32Array()
	results.resize(batch_size)
	var buf_a := PackedFloat32Array()
	buf_a.resize(512)
	var buf_b := PackedFloat32Array()
	buf_b.resize(512)

	for row in range(batch_size):
		var a_off := row * 54
		for o in range(512):
			var acc := base0[o]
			var r_off := o * d1_in_pad + prefix_dim
			for k in range(54):
				var av := actions_flat[a_off + k]
				if av != 0.0:
					acc += w0[r_off + k] * av
			buf_a[o] = acc if acc > 0.0 else 0.0

		for li in range(1, 5):
			var wl: PackedFloat32Array = decoded_w[li]
			var bl: PackedFloat32Array = decoded_b[li]
			var src_arr := buf_a if (li % 2 == 1) else buf_b
			var dst_arr := buf_b if (li % 2 == 1) else buf_a
			for o in range(512):
				var acc := bl[o]
				var r_off := o * 512
				for k in range(512):
					var xv := src_arr[k]
					if xv != 0.0:
						acc += wl[r_off + k] * xv
				dst_arr[o] = acc if acc > 0.0 else 0.0

		# Layer 6 (output 1) uses buf_a (since li=4 wrote to buf_a)
		var w5: PackedFloat32Array = decoded_w[5]
		var b5: PackedFloat32Array = decoded_b[5]
		var out_val := b5[0]
		for k in range(512):
			out_val += w5[k] * buf_a[k]
		results[row] = out_val

	return results


func dispose() -> void:
	if _rd != null:
		_clear_dynamic_buffers()
		for rg_v in _role_gpu:
			var rg: Dictionary = rg_v
			for rk in ["w_ih", "w_hh", "b_l0"]:
				var rid: RID = rg[rk]
				if rid.is_valid():
					_rd.free_rid(rid)
			var glayers: Array = rg["layers"]
			for gl_v in glayers:
				var gl: Dictionary = gl_v
				var wr: RID = gl["w"]
				var br: RID = gl["b"]
				if wr.is_valid():
					_rd.free_rid(wr)
				if br.is_valid():
					_rd.free_rid(br)
		_role_gpu.clear()
		for pl in [_pl_lstm, _pl_assemble, _pl_mlp]:
			if pl.is_valid():
				_rd.free_rid(pl)
		for sh in [_sh_lstm, _sh_assemble, _sh_mlp]:
			if sh.is_valid():
				_rd.free_rid(sh)
		_pl_lstm = RID()
		_pl_assemble = RID()
		_pl_mlp = RID()
		_sh_lstm = RID()
		_sh_assemble = RID()
		_sh_mlp = RID()
		_rd.free()
		_rd = null
	using_gpu = false
	loaded = false
	_max_batch = 0
