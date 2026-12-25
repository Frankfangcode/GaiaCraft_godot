extends RefCounted
const INK := Color("264c46")
const PAPER := Color("fff6dc")
const GOLD := Color("d6ad60")
const MUTED := Color("61766a")
const TEAL := Color("397f73")

static func panel(dark: bool = false, margin: int = 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color("244d46") if dark else PAPER
	s.border_color = GOLD if dark else Color("d8c69d")
	s.set_border_width_all(2)
	s.set_corner_radius_all(12)
	s.set_content_margin_all(margin)
	s.shadow_color = Color(0.08, 0.18, 0.14, 0.22)
	s.shadow_size = 5
	s.shadow_offset = Vector2(0, 3)
	return s
