extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var capture = load("res://tools/capture_visible_horizon.gd")
	var visible := Image.create(160, 160, false, Image.FORMAT_RGBA8)
	var baseline := Image.create(160, 160, false, Image.FORMAT_RGBA8)
	visible.fill(Color(0.8, 0.8, 0.8, 1.0))
	baseline.fill(Color(0.8, 0.8, 0.8, 1.0))
	var identical: int = capture._sample_contrast(visible, baseline, Vector2(80, 80))
	visible.fill_rect(Rect2i(0, 0, 40, 40), Color.BLACK)
	var changed: int = capture._sample_contrast(visible, baseline, Vector2(80, 80))
	var outside: int = capture._sample_contrast(visible, baseline, Vector2(-200, -200))
	var passed := identical == 0 and changed == 100 and outside == 0
	print("HORIZON SAMPLING PASS" if passed else "HORIZON SAMPLING FAIL: identical=%d changed=%d outside=%d" % [identical, changed, outside])
	quit(0 if passed else 1)
