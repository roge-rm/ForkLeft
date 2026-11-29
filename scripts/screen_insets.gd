extends RefCounted


static func get_insets(canvas: Vector2) -> Vector4:
	if OS.get_name() != "Android":
		return Vector4.ZERO
	var safe := DisplayServer.get_display_safe_area()
	var screen := DisplayServer.screen_get_size()
	if not safe.has_area() or screen.x < 1 or screen.y < 1:
		return Vector4.ZERO
	var scale := canvas / Vector2(screen)
	return Vector4(
		maxi(0, safe.position.x) * scale.x, maxi(0, safe.position.y) * scale.y,
		maxi(0, screen.x - safe.end.x) * scale.x, maxi(0, screen.y - safe.end.y) * scale.y)
