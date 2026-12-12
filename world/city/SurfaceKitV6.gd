extends RefCounted
## Отдельный комплект покрытий, не меняет исходные ресурсы в assets/materials.
## В finish каналы R/G/B/A соответствуют бетону, керамике, стали и настилу.
const DATA := {
	"tex_concrete":preload("res://world/city/finish_v6/tex_concrete.png"),
	"nrm_concrete":preload("res://world/city/finish_v6/nrm_concrete.png"),
	"tex_panel":preload("res://world/city/finish_v6/tex_panel.png"),
	"nrm_panel":preload("res://world/city/finish_v6/nrm_panel.png"),
	"tex_metal":preload("res://world/city/finish_v6/tex_metal.png"),
	"nrm_metal":preload("res://world/city/finish_v6/nrm_metal.png"),
	"tex_deck":preload("res://world/city/finish_v6/tex_deck.png"),
	"nrm_deck":preload("res://world/city/finish_v6/nrm_deck.png"),
	"finish_v6":preload("res://world/city/finish_v6/finish.png")
}

static func apply(m:ShaderMaterial)->void:
	for id in DATA:m.set_shader_parameter(id,DATA[id])
	m.set_shader_parameter("mean_lin",Vector4(0.184,0.125,0.092,0.14))
	m.set_shader_parameter("tile_m",Vector4(9.6,4.8,4.8,2.4))
	m.set_shader_parameter("coated_v6",true)
	m.set_shader_parameter("facade_contrast",0.69)
