extends RefCounted
## Optional CPU-only kernels. The two solvers retain ownership of all motion history.
const CLASS := &"WardenCoatKernel"
const LIB := "res://addons/megapost_warden/contact/warden_coat.gdextension"

static func create() -> RefCounted:
	if not OS.has_feature("windows") or not OS.has_feature("x86_64"): return null
	if PackedVector3Array([Vector3.ZERO]).to_byte_array().size() != 12: return null
	if not ClassDB.class_exists(CLASS):
		if not FileAccess.file_exists(LIB): return null
		if GDExtensionManager.load_extension(LIB) != GDExtensionManager.LOAD_STATUS_OK: return null
	return ClassDB.instantiate(CLASS) as RefCounted

# Build from the actual probe resource. No second hand-maintained table or clip bake.
static func pack_samples(table: Array) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(32 * table.size())
	for n in table.size():
		var p: Vector3 = table[n][0]
		var ids: Vector4i = table[n][1]
		var w: Vector4 = table[n][2]
		var at := n * 32
		bytes.encode_float(at,p.x); bytes.encode_float(at+4,p.y); bytes.encode_float(at+8,p.z)
		for k in 4:
			if ids[k] < 0 or ids[k] > 255: return PackedByteArray()
			bytes[at+12+k] = ids[k]
			bytes.encode_float(at+16+k*4,w[k])
	return bytes
