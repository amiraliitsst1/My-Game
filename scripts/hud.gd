class_name HUD
extends Control
## Fully custom-drawn Persian HUD + touch controls + menus:
## start menu with settings (traffic mode, traffic speed, traffic density),
## controls help, pause / settings / controls / crash overlays, record,
## speed / distance, gear, lights / hazard / camera / pause buttons,
## steering circles (bottom-left) and brake & gas pedals (bottom-right).

signal start_pressed
signal pause_pressed
signal resume_pressed
signal restart_pressed
signal menu_pressed
signal camera_pressed
signal lights_pressed
signal hazard_pressed
signal option_changed(group: String, value: int)

enum Overlay { NONE, MENU, SETTINGS, CONTROLS, PAUSE, CRASH }

const GREEN := Color(0.30, 1.0, 0.47)
const ORANGE := Color(1.0, 0.60, 0.20)
const RED := Color(1.0, 0.24, 0.22)
const CYAN := Color(0.22, 0.90, 0.93)
const YELLOW := Color(1.0, 0.85, 0.28)
const WHITE_SOFT := Color(1, 1, 1, 0.93)
const PILL_BG := Color(0.06, 0.08, 0.11, 0.82)
const PILL_BORDER := Color(1, 1, 1, 0.26)

const OPTION_LABELS := {
	"mode": ["یک‌طرفه", "دوطرفه"],
	"speed": ["کم", "متوسط", "زیاد"],
	"density": ["کم", "متوسط", "زیاد"],
}
const OPTION_TITLES := {
	"mode": "حالت ترافیک",
	"speed": "سرعت ترافیک",
	"density": "میزان ترافیک",
}

# --- data mirrored from main ---
var score := 0
var best := 0
var speed_kmh := 0.0
var distance_km := 0.0
var gear := 1
var lights_on := true
var hazard_on := false
var hazard_blink := false
var camera_mode := 0
var overlay: int = Overlay.NONE
var overlay_score := 0
var overlay_best := 0
var overlay_new_record := false

# --- settings (selected by the player before / during the game) ---
var traffic_two_way := false
var speed_level := 1
var density_level := 1
var _return_overlay := Overlay.MENU

# --- fonts ---
var f_reg: Font
var f_med: Font
var f_bold: Font
var f_black: Font

# --- layout (recomputed from control size) ---
var _s := 1.0
var _pad_centers: Dictionary = {}
var _pad_radius := 64.0
var _rects: Dictionary = {}
var _overlay_buttons: Dictionary = {}
var _overlay_panel := Rect2()
var _option_rows: Array = []

# --- input state ---
var _pad_pressed := {"left": false, "right": false, "brake": false, "gas": false}
var _pointer_map: Dictionary = {}        # pointer id -> {type, id}
var _mouse_pos := Vector2(-1000, -1000)

# --- animation state ---
var _time := 0.0
var _popup_text := ""
var _popup_color := YELLOW
var _popup_t := 0.0
var _popup_life := 1.15
var _combo_text := ""
var _combo_t := 0.0
var _hint_time := 0.0
var _hint_hidden := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	f_reg = load("res://assets/fonts/Vazirmatn-Regular.ttf")
	f_med = load("res://assets/fonts/Vazirmatn-Medium.ttf")
	f_bold = load("res://assets/fonts/Vazirmatn-Bold.ttf")
	f_black = load("res://assets/fonts/Vazirmatn-Black.ttf")
	_layout()


func _process(delta: float) -> void:
	_time += delta
	if _popup_t > 0.0:
		_popup_t = maxf(0.0, _popup_t - delta)
	if _combo_t > 0.0:
		_combo_t = maxf(0.0, _combo_t - delta)
	if not _hint_hidden and overlay == Overlay.NONE:
		_hint_time += delta
	_layout()
	queue_redraw()


# --------------------------------------------------------------------------- #
#  Public API
# --------------------------------------------------------------------------- #
func is_pad_pressed(pad_name: String) -> bool:
	return bool(_pad_pressed.get(pad_name, false))


func show_menu() -> void:
	overlay = Overlay.MENU
	_release_all()


func show_settings() -> void:
	if overlay == Overlay.PAUSE or overlay == Overlay.MENU:
		_return_overlay = overlay
	overlay = Overlay.SETTINGS
	_release_all()


func show_controls() -> void:
	if overlay == Overlay.PAUSE or overlay == Overlay.MENU:
		_return_overlay = overlay
	overlay = Overlay.CONTROLS
	_release_all()


func show_pause(p_score: int, p_best: int) -> void:
	overlay = Overlay.PAUSE
	_return_overlay = Overlay.PAUSE
	overlay_score = p_score
	overlay_best = p_best
	_release_all()


func show_crash(p_score: int, p_best: int, new_record: bool) -> void:
	overlay = Overlay.CRASH
	overlay_score = p_score
	overlay_best = p_best
	overlay_new_record = new_record
	_release_all()


func hide_overlay() -> void:
	overlay = Overlay.NONE
	_release_all()


func show_popup(text: String, color: Color = YELLOW, life: float = 1.15) -> void:
	_popup_text = text
	_popup_color = color
	_popup_t = life
	_popup_life = life
	_hint_hidden = true


func show_combo(text: String) -> void:
	_combo_text = text
	_combo_t = 1.6


func reset_hud() -> void:
	overlay = Overlay.NONE
	_popup_t = 0.0
	_combo_t = 0.0
	_hint_time = 0.0
	_hint_hidden = false
	_release_all()


func _release_all() -> void:
	for k in _pad_pressed.keys():
		_pad_pressed[k] = false
	_pointer_map.clear()


# --------------------------------------------------------------------------- #
#  Layout & pointer handling
# --------------------------------------------------------------------------- #
func _layout() -> void:
	var w := size.x
	var h := size.y
	if w <= 1.0 or h <= 1.0:
		return
	_s = h / 720.0
	var s := _s
	_pad_radius = 64.0 * s
	_pad_centers = {
		"left": Vector2(106.0 * s, h - 102.0 * s),
		"right": Vector2(256.0 * s, h - 102.0 * s),
	}
	_rects = {
		"brake": Rect2(w - 344.0 * s, h - 104.0 * s, 130.0 * s, 70.0 * s),
		"gas": Rect2(w - 194.0 * s, h - 174.0 * s, 86.0 * s, 140.0 * s),
		"pause": Rect2(w - 78.0 * s, 14.0 * s, 62.0 * s, 62.0 * s),
		"camera": Rect2(w - 148.0 * s, 14.0 * s, 62.0 * s, 62.0 * s),
		"hazard": Rect2(w - 354.0 * s, 12.0 * s, 74.0 * s, 58.0 * s),
		"lights": Rect2(w - 276.0 * s, 12.0 * s, 74.0 * s, 58.0 * s),
	}
	_overlay_buttons.clear()
	_option_rows.clear()
	_overlay_panel = Rect2()
	if overlay == Overlay.NONE:
		return

	var pw := 640.0 * s
	var ph := 460.0 * s
	match overlay:
		Overlay.MENU:
			pw = 640.0 * s
			ph = 566.0 * s
		Overlay.PAUSE:
			pw = 520.0 * s
			ph = 470.0 * s
		Overlay.CRASH:
			pw = 520.0 * s
			ph = 410.0 * s
		Overlay.SETTINGS:
			pw = 640.0 * s
			ph = 424.0 * s
		Overlay.CONTROLS:
			pw = 660.0 * s
			ph = 474.0 * s
	var panel := Rect2((w - pw) * 0.5, maxf(0.0, (h - ph) * 0.5), pw, ph)
	_overlay_panel = panel
	var cx := panel.position.x
	var top := panel.position.y
	var btn_w := 360.0 * s
	var btn_x := cx + (pw - btn_w) * 0.5

	match overlay:
		Overlay.MENU:
			_overlay_buttons["start"] = Rect2(btn_x, top + 372.0 * s, btn_w, 62.0 * s)
			_overlay_buttons["controls"] = Rect2(btn_x, top + 452.0 * s, btn_w, 56.0 * s)
			_build_option_rows(panel, [top + 112.0 * s, top + 186.0 * s, top + 260.0 * s])
		Overlay.SETTINGS:
			_build_option_rows(panel, [top + 104.0 * s, top + 172.0 * s, top + 240.0 * s])
			_overlay_buttons["back"] = Rect2(btn_x, top + 330.0 * s, btn_w, 56.0 * s)
		Overlay.CONTROLS:
			_overlay_buttons["back"] = Rect2(btn_x, top + 382.0 * s, btn_w, 56.0 * s)
		Overlay.PAUSE:
			_overlay_buttons["resume"] = Rect2(btn_x, top + 168.0 * s, btn_w, 54.0 * s)
			_overlay_buttons["restart"] = Rect2(btn_x, top + 230.0 * s, btn_w, 54.0 * s)
			_overlay_buttons["settings"] = Rect2(btn_x, top + 292.0 * s, btn_w, 54.0 * s)
			_overlay_buttons["menu"] = Rect2(btn_x, top + 354.0 * s, btn_w, 54.0 * s)
		Overlay.CRASH:
			_overlay_buttons["restart"] = Rect2(btn_x, top + 236.0 * s, btn_w, 56.0 * s)
			_overlay_buttons["menu"] = Rect2(btn_x, top + 302.0 * s, btn_w, 56.0 * s)


func _build_option_rows(panel: Rect2, ys: Array) -> void:
	var s := _s
	var groups := ["mode", "speed", "density"]
	for i in groups.size():
		var group: String = groups[i]
		var labels: Array = OPTION_LABELS[group]
		var n := labels.size()
		var y: float = ys[i]
		var x0 := panel.position.x + 34.0 * s
		var label_w := 170.0 * s
		var x1 := panel.position.x + panel.size.x - 34.0 * s - label_w - 14.0 * s
		var gap := 10.0 * s
		var cw := (x1 - x0 - gap * float(n - 1)) / float(n)
		var chips: Array = []
		for k in n:
			chips.append(Rect2(x0 + k * (cw + gap), y, cw, 52.0 * s))
		_option_rows.append({
			"group": group,
			"chips": chips,
			"label_rect": Rect2(panel.position.x + panel.size.x - 34.0 * s - label_w, y, label_w, 52.0 * s),
		})


func _option_value(group: String) -> int:
	match group:
		"mode":
			return 1 if traffic_two_way else 0
		"speed":
			return speed_level
		"density":
			return density_level
	return 0


func _select_option(group: String, value: int) -> void:
	match group:
		"mode":
			traffic_two_way = value == 1
		"speed":
			speed_level = clampi(value, 0, 2)
		"density":
			density_level = clampi(value, 0, 2)
	option_changed.emit(group, value)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_pointer_down("t%d" % event.index, event.position)
		else:
			_pointer_up("t%d" % event.index)
	elif event is InputEventScreenDrag:
		_pointer_drag("t%d" % event.index, event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_mouse_pos = event.position
		if event.pressed:
			_pointer_down("mouse", event.position)
		else:
			_pointer_up("mouse")
	elif event is InputEventMouseMotion:
		_mouse_pos = event.position
		if _pointer_map.has("mouse"):
			_pointer_drag("mouse", event.position)


func _pointer_down(id: String, pos: Vector2) -> void:
	_layout()
	if overlay != Overlay.NONE:
		for row in _option_rows:
			var chips: Array = row["chips"]
			for k in chips.size():
				if (chips[k] as Rect2).has_point(pos):
					_select_option(str(row["group"]), k)
					return
		for btn_id in _overlay_buttons.keys():
			if (_overlay_buttons[btn_id] as Rect2).has_point(pos):
				_emit_action(btn_id)
				return
		return
	# pads (circles and pedals)
	for pad_name in ["left", "right"]:
		if pos.distance_to(_pad_centers[pad_name]) <= _pad_radius * 1.12:
			_pointer_map[id] = {"type": "pad", "id": pad_name}
			_pad_pressed[pad_name] = true
			return
	for pad_name in ["brake", "gas"]:
		if (_rects[pad_name] as Rect2).grow(_s * 8.0).has_point(pos):
			_pointer_map[id] = {"type": "pad", "id": pad_name}
			_pad_pressed[pad_name] = true
			return
	for btn_id in ["pause", "camera", "lights", "hazard"]:
		if (_rects[btn_id] as Rect2).has_point(pos):
			_emit_action(btn_id)
			return


func _pointer_up(id: String) -> void:
	if not _pointer_map.has(id):
		return
	var info: Dictionary = _pointer_map[id]
	if info["type"] == "pad":
		_pad_pressed[info["id"]] = false
	_pointer_map.erase(id)


func _pointer_drag(id: String, pos: Vector2) -> void:
	if not _pointer_map.has(id):
		return
	var info: Dictionary = _pointer_map[id]
	if info["type"] != "pad":
		return
	var pad_name: String = info["id"]
	if pad_name == "left" or pad_name == "right":
		if pos.distance_to(_pad_centers[pad_name]) > _pad_radius * 1.35:
			_pad_pressed[pad_name] = false
			_pointer_map.erase(id)
	elif not (_rects[pad_name] as Rect2).grow(_s * 34.0).has_point(pos):
		_pad_pressed[pad_name] = false
		_pointer_map.erase(id)


func _emit_action(btn_id: String) -> void:
	match btn_id:
		"start":
			start_pressed.emit()
		"pause":
			pause_pressed.emit()
		"resume":
			resume_pressed.emit()
		"restart":
			restart_pressed.emit()
		"menu":
			menu_pressed.emit()
		"camera":
			camera_pressed.emit()
		"lights":
			lights_pressed.emit()
		"hazard":
			hazard_pressed.emit()
		"settings":
			show_settings()
		"controls":
			show_controls()
		"back":
			overlay = _return_overlay
			_release_all()


# --------------------------------------------------------------------------- #
#  Drawing helpers
# --------------------------------------------------------------------------- #
func _sb(bg: Color, radius: float, border: Color = Color(0, 0, 0, 0), bw: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(int(radius))
	sb.set_border_width_all(bw)
	sb.border_color = border
	sb.anti_aliasing = true
	return sb


func _text(font: Font, rect: Rect2, text: String, fsize: float, color: Color, align: int = HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var baseline := rect.position.y + rect.size.y * 0.5 + fsize * 0.36
	draw_string(font, Vector2(rect.position.x, baseline), text, align, rect.size.x, int(fsize), color)


func _text_bold(font: Font, rect: Rect2, text: String, fsize: float, color: Color, align: int = HORIZONTAL_ALIGNMENT_CENTER, outline: Color = Color(0, 0, 0, 0.75)) -> void:
	var o := maxf(2.0, fsize * 0.09)
	for off in [Vector2(o, 0), Vector2(-o, 0), Vector2(0, o), Vector2(0, -o), Vector2(o * 0.7, o * 0.7), Vector2(-o * 0.7, o * 0.7), Vector2(o * 0.7, -o * 0.7), Vector2(-o * 0.7, -o * 0.7)]:
		_text(font, Rect2(rect.position + off, rect.size), text, fsize, outline, align)
	_text(font, rect, text, fsize, color, align)


func _pill(rect: Rect2, text: String, point_right: bool) -> void:
	var s := _s
	var x := rect.position.x
	var y := rect.position.y
	var w := rect.size.x
	var hh := rect.size.y
	var tip := 11.0 * s
	var pts := PackedVector2Array()
	if point_right:
		pts = PackedVector2Array([Vector2(x, y), Vector2(x + w - tip, y), Vector2(x + w, y + hh * 0.5), Vector2(x + w - tip, y + hh), Vector2(x, y + hh)])
	else:
		pts = PackedVector2Array([Vector2(x + tip, y), Vector2(x + w, y), Vector2(x + w, y + hh), Vector2(x + tip, y + hh), Vector2(x, y + hh * 0.5)])
	draw_colored_polygon(pts, PILL_BG)
	var outline := PackedVector2Array(pts)
	outline.append(pts[0])
	draw_polyline(outline, PILL_BORDER, 1.6 * s, true)
	var tr := Rect2(x + (14.0 * s if point_right else 20.0 * s), y, w - 34.0 * s, hh)
	_text(f_med, tr, text, 19.0 * s, Color(0.95, 0.96, 0.98), HORIZONTAL_ALIGNMENT_CENTER)


func _round_icon_bg(center: Vector2, radius: float, active: bool = false) -> void:
	var bg := Color(0.08, 0.10, 0.13, 0.72)
	if active:
		bg = Color(0.10, 0.22, 0.20, 0.82)
	draw_circle(center, radius, bg, true, -1.0, true)
	draw_arc(center, radius - 0.8 * _s, 0.0, TAU, 40, Color(1, 1, 1, 0.28), 1.6 * _s, true)


func _icon_pause(c: Vector2, size: float) -> void:
	var bar_w := size * 0.20
	var bar_h := size * 0.64
	draw_rect(Rect2(c.x - size * 0.27, c.y - bar_h * 0.5, bar_w, bar_h), WHITE_SOFT)
	draw_rect(Rect2(c.x + size * 0.07, c.y - bar_h * 0.5, bar_w, bar_h), WHITE_SOFT)


func _icon_camera(c: Vector2, size: float) -> void:
	var body := Rect2(c.x - size * 0.42, c.y - size * 0.22, size * 0.84, size * 0.50)
	draw_style_box(_sb(WHITE_SOFT, 4.0 * _s), body)
	draw_colored_polygon(PackedVector2Array([
		Vector2(c.x - size * 0.22, c.y - size * 0.22), Vector2(c.x - size * 0.10, c.y - size * 0.38),
		Vector2(c.x + size * 0.16, c.y - size * 0.38), Vector2(c.x + size * 0.26, c.y - size * 0.22)]), WHITE_SOFT)
	draw_circle(Vector2(c.x + size * 0.24, c.y + size * 0.02), size * 0.11, Color(0.92, 0.3, 0.26))
	draw_circle(Vector2(c.x - size * 0.05, c.y + size * 0.03), size * 0.14, Color(0.12, 0.15, 0.20))


func _icon_headlight(c: Vector2, size: float, color: Color) -> void:
	# low-beam symbol: a "D" shaped lamp with rays to the left
	var r := size * 0.34
	draw_arc(c, r, -PI * 0.5, PI * 0.5, 20, color, 2.6 * _s, true)
	draw_line(c + Vector2(0, -r), c + Vector2(0, r), color, 2.6 * _s, true)
	for i in 4:
		var yy := -r * 0.72 + i * r * 0.48
		var x1 := -r * 0.55
		var x2 := -r * (1.15 + 0.22 * (i % 2))
		draw_line(c + Vector2(x2, yy), c + Vector2(x1, yy), color, 2.4 * _s, true)


func _icon_hazard(c: Vector2, size: float, color: Color) -> void:
	var r := size * 0.46
	var pts := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r * 0.92, r * 0.72), c + Vector2(-r * 0.92, r * 0.72), c + Vector2(0, -r)])
	draw_polyline(pts, color, 2.8 * _s, true)
	draw_line(c + Vector2(0, -r * 0.34), c + Vector2(0, r * 0.24), color, 2.8 * _s, true)
	draw_circle(c + Vector2(0, r * 0.46), 1.9 * _s, color, true, -1.0, true)


func _icon_arrow(c: Vector2, size: float, dir: int, color: Color) -> void:
	# indicator arrow: dir = -1 points left, +1 points right
	var p := PackedVector2Array([
		c + Vector2(dir * size * 0.42, 0),
		c + Vector2(-dir * size * 0.10, -size * 0.36),
		c + Vector2(-dir * size * 0.10, -size * 0.14),
		c + Vector2(-dir * size * 0.42, -size * 0.14),
		c + Vector2(-dir * size * 0.42, size * 0.14),
		c + Vector2(-dir * size * 0.10, size * 0.14),
		c + Vector2(-dir * size * 0.10, size * 0.36),
	])
	draw_colored_polygon(p, color)


func _chevron(c: Vector2, size: float, dir: int, color: Color) -> void:
	# thick rounded chevron: dir = -1 is "<", +1 is ">"
	var w := 13.0 * _s
	var pts := PackedVector2Array([
		c + Vector2(-dir * size * 0.40, -size * 0.52),
		c + Vector2(dir * size * 0.34, 0),
		c + Vector2(-dir * size * 0.40, size * 0.52),
	])
	draw_polyline(pts, color, w, true)
	draw_circle(pts[0], w * 0.5, color, true, -1.0, true)
	draw_circle(pts[1], w * 0.5, color, true, -1.0, true)
	draw_circle(pts[2], w * 0.5, color, true, -1.0, true)


func _pedal(rect: Rect2, pressed: bool, grooves: int, caption: String, vertical: bool) -> void:
	var s := _s
	var bg := Color(0.93, 0.95, 0.97, 0.50 if pressed else 0.27)
	var border := Color(1, 1, 1, 0.55 if pressed else 0.32)
	draw_style_box(_sb(bg, 14.0 * s, border, int(2.0 * s)), rect)
	var gcol := Color(0.30, 0.34, 0.40, 0.78 if pressed else 0.60)
	var gw := 5.0 * s
	var inner := rect.grow(-16.0 * s)
	inner.position.y += 13.0 * s
	inner.size.y -= 15.0 * s
	for i in grooves:
		var t := (i + 0.5) / grooves
		var y := inner.position.y + inner.size.y * t
		draw_line(Vector2(inner.position.x, y), Vector2(inner.position.x + inner.size.x, y), gcol, gw, true)
	var cap_rect := Rect2(rect.position.x, rect.position.y + 3.0 * s, rect.size.x, 22.0 * s)
	_text(f_bold, cap_rect, caption, 14.0 * s, Color(0.12, 0.15, 0.2, 0.82 if pressed else 0.68))


# --------------------------------------------------------------------------- #
#  Main draw
# --------------------------------------------------------------------------- #
func _draw() -> void:
	_layout()
	if size.x < 2.0:
		return
	if overlay == Overlay.NONE or overlay == Overlay.PAUSE or overlay == Overlay.CRASH:
		_draw_top_hud()
		_draw_controls()
		if _popup_t > 0.0:
			_draw_popup()
		if _hint_time < 8.0 and not _hint_hidden and overlay == Overlay.NONE:
			_draw_hint()
	if overlay != Overlay.NONE:
		_draw_overlay()


func _draw_top_hud() -> void:
	var w := size.x
	var s := _s
	# --- record (top-left) ---
	_pill(Rect2(16.0 * s, 12.0 * s, 162.0 * s, 36.0 * s), "رکورد", true)
	_text(f_black, Rect2(20.0 * s, 52.0 * s, 160.0 * s, 36.0 * s), GameConfig.to_persian_digits(best), 28.0 * s, GREEN, HORIZONTAL_ALIGNMENT_LEFT)
	if _combo_t > 0.0 and _combo_text != "":
		var a := clampf(_combo_t / 0.35, 0.0, 1.0)
		_text(f_bold, Rect2(20.0 * s, 90.0 * s, 220.0 * s, 28.0 * s), _combo_text, 19.0 * s, Color(ORANGE.r, ORANGE.g, ORANGE.b, a), HORIZONTAL_ALIGNMENT_LEFT)

	# --- speed / distance (top-right) ---
	_pill(Rect2(w - 204.0 * s, 86.0 * s, 188.0 * s, 34.0 * s), "سرعت", false)
	var kmh := int(round(speed_kmh))
	_text(f_black, Rect2(w - 204.0 * s, 122.0 * s, 186.0 * s, 42.0 * s), GameConfig.to_persian_digits(kmh), 34.0 * s, GREEN, HORIZONTAL_ALIGNMENT_RIGHT)
	_text(f_reg, Rect2(w - 204.0 * s, 135.0 * s, 110.0 * s, 24.0 * s), "km/h", 14.0 * s, Color(0.88, 0.92, 0.97, 0.78), HORIZONTAL_ALIGNMENT_LEFT)
	_pill(Rect2(w - 204.0 * s, 172.0 * s, 188.0 * s, 32.0 * s), "مسافت طی شده", false)
	_text(f_black, Rect2(w - 204.0 * s, 206.0 * s, 186.0 * s, 34.0 * s), GameConfig.format_distance(distance_km), 26.0 * s, GREEN, HORIZONTAL_ALIGNMENT_RIGHT)
	_text(f_reg, Rect2(w - 204.0 * s, 213.0 * s, 110.0 * s, 24.0 * s), "کیلومتر", 14.0 * s, Color(0.88, 0.92, 0.97, 0.78), HORIZONTAL_ALIGNMENT_LEFT)

	# --- gear + status icons (right of centre) ---
	draw_style_box(_sb(Color(0.06, 0.08, 0.11, 0.62), 10.0 * s, Color(1, 1, 1, 0.18), int(1.2 * s)), Rect2(w - 562.0 * s, 14.0 * s, 190.0 * s, 44.0 * s))
	_text(f_black, Rect2(w - 556.0 * s, 14.0 * s, 176.0 * s, 44.0 * s), "دنده " + GameConfig.to_persian_digits(gear), 24.0 * s, CYAN, HORIZONTAL_ALIGNMENT_CENTER)
	var row_y := 98.0 * s
	var dim := Color(0.80, 0.85, 0.9, 0.42)
	_icon_headlight(Vector2(w - 382.0 * s, row_y), 30.0 * s, GREEN if lights_on else dim)
	var blink_on := hazard_on and hazard_blink
	_icon_arrow(Vector2(w - 342.0 * s, row_y), 30.0 * s, -1, ORANGE if blink_on else dim)
	_icon_arrow(Vector2(w - 312.0 * s, row_y), 30.0 * s, 1, ORANGE if blink_on else dim)
	_icon_hazard(Vector2(w - 262.0 * s, row_y), 30.0 * s, Color(RED.r, RED.g, RED.b, 1.0 if hazard_on and hazard_blink else 0.55))

	# --- round buttons: camera + pause ---
	var cam_c: Vector2 = (_rects["camera"] as Rect2).get_center()
	_round_icon_bg(cam_c, 26.0 * s, false)
	_icon_camera(cam_c + Vector2(0, -2.0 * s), 28.0 * s)
	_text(f_med, Rect2(cam_c.x - 34.0 * s, cam_c.y + 14.0 * s, 68.0 * s, 16.0 * s), "دوربین", 11.0 * s, Color(0.9, 0.93, 0.97, 0.8))
	var pause_c: Vector2 = (_rects["pause"] as Rect2).get_center()
	_round_icon_bg(pause_c, 26.0 * s, false)
	_icon_pause(pause_c + Vector2(0, -2.0 * s), 28.0 * s)
	_text(f_med, Rect2(pause_c.x - 34.0 * s, pause_c.y + 14.0 * s, 68.0 * s, 16.0 * s), "توقف", 11.0 * s, Color(0.9, 0.93, 0.97, 0.8))

	# --- small camera mode label at the top centre ---
	draw_style_box(_sb(Color(0.06, 0.08, 0.11, 0.55), 9.0 * s, Color(1, 1, 1, 0.14), int(1.0 * s)), Rect2(w * 0.5 - 110.0 * s, 12.0 * s, 220.0 * s, 32.0 * s))
	_text(f_med, Rect2(w * 0.5 - 110.0 * s, 12.0 * s, 220.0 * s, 32.0 * s), CameraRig.MODE_NAMES[clampi(camera_mode, 0, 2)], 16.0 * s, Color(0.86, 0.92, 0.97, 0.9), HORIZONTAL_ALIGNMENT_CENTER)

	# --- lights & hazard buttons ---
	for btn_id in ["hazard", "lights"]:
		var r: Rect2 = _rects[btn_id]
		var active: bool = (btn_id == "lights" and lights_on) or (btn_id == "hazard" and hazard_on)
		var bg := Color(0.08, 0.10, 0.13, 0.74)
		var border := Color(1, 1, 1, 0.26)
		if active:
			bg = Color(0.10, 0.20, 0.19, 0.88)
			border = Color(0.32, 0.92, 0.62, 0.55)
		draw_style_box(_sb(bg, 12.0 * s, border, int(1.6 * s)), r)
		var c := r.position + Vector2(r.size.x * 0.5, 21.0 * s)
		if btn_id == "lights":
			_icon_headlight(c, 29.0 * s, GREEN if lights_on else Color(0.82, 0.86, 0.9, 0.75))
		else:
			var hz := RED if (hazard_on and hazard_blink) or not hazard_on else Color(1.0, 0.55, 0.5)
			_icon_hazard(c, 29.0 * s, hz if hazard_on else Color(0.82, 0.86, 0.9, 0.75))
		_text(f_med, Rect2(r.position.x, r.position.y + 36.0 * s, r.size.x, 20.0 * s), "چراغ" if btn_id == "lights" else "راهنما", 13.0 * s, Color(0.92, 0.95, 0.98, 0.9))


func _draw_controls() -> void:
	var s := _s
	# --- steering circles (bottom-left) ---
	for side in ["left", "right"]:
		var c: Vector2 = _pad_centers[side]
		var pressed: bool = _pad_pressed[side]
		draw_circle(c, _pad_radius, Color(0.90, 0.93, 0.96, 0.46 if pressed else 0.24), true, -1.0, true)
		draw_arc(c, _pad_radius - 1.0 * s, 0.0, TAU, 56, Color(1, 1, 1, 0.58 if pressed else 0.36), 2.2 * s, true)
		var dir := -1 if side == "left" else 1
		_chevron(c, _pad_radius * 0.95, dir, Color(0.24, 0.28, 0.34, 0.95 if pressed else 0.80))
	# --- pedals (bottom-right) ---
	_pedal(_rects["brake"], _pad_pressed["brake"], 3, "ترمز", false)
	_pedal(_rects["gas"], _pad_pressed["gas"], 6, "گاز", true)


func _draw_popup() -> void:
	var s := _s
	var w := size.x
	var h := size.y
	var t := 1.0 - _popup_t / maxf(_popup_life, 0.01)      # 0 -> 1
	var alpha := clampf(_popup_t / 0.28, 0.0, 1.0)
	var rise := ease(clampf(t * 1.6, 0.0, 1.0), 0.3) * 46.0 * s
	var col := Color(_popup_color.r, _popup_color.g, _popup_color.b, alpha)
	var rect := Rect2(0.0, h * 0.215 - rise, w, 60.0 * s)
	_text_bold(f_black, rect, _popup_text, 42.0 * s, col, HORIZONTAL_ALIGNMENT_CENTER, Color(0.02, 0.03, 0.05, 0.85 * alpha))


func _draw_hint() -> void:
	var s := _s
	var w := size.x
	var h := size.y
	var a := clampf((8.0 - _hint_time) / 1.6, 0.0, 1.0)
	if a <= 0.01:
		return
	var rect := Rect2(w * 0.5 - 380.0 * s, h - 74.0 * s, 760.0 * s, 34.0 * s)
	_text_bold(f_bold, rect, "گاز را نگه دار؛ نزدیک از کنار ماشین‌ها لایی بکش!", 19.0 * s, Color(1, 1, 1, 0.95 * a), HORIZONTAL_ALIGNMENT_CENTER, Color(0.02, 0.03, 0.05, 0.75 * a))


# --------------------------------------------------------------------------- #
#  Overlays: menu, settings, controls, pause, crash
# --------------------------------------------------------------------------- #
func _draw_overlay() -> void:
	var w := size.x
	var h := size.y
	var s := _s
	var dim := 0.56 if overlay == Overlay.MENU else 0.66
	draw_rect(Rect2(0, 0, w, h), Color(0.015, 0.025, 0.045, dim))
	var panel := _overlay_panel
	draw_style_box(_sb(Color(0.06, 0.08, 0.11, 0.96), 22.0 * s, Color(1, 1, 1, 0.16), int(2.0 * s)), panel)
	var cx := panel.position.x
	var top := panel.position.y
	var pw := panel.size.x
	var px := cx + 34.0 * s
	var inner_w := pw - 68.0 * s

	match overlay:
		Overlay.MENU:
			_text_bold(f_black, Rect2(cx, top + 26.0 * s, pw, 66.0 * s), "لایی‌کش", 54.0 * s, GREEN, HORIZONTAL_ALIGNMENT_CENTER, Color(0.02, 0.03, 0.05, 0.9))
			_text(f_med, Rect2(cx, top + 82.0 * s, pw, 26.0 * s), "رانندگی و لایی‌کشی سه‌بعدی", 19.0 * s, Color(0.82, 0.88, 0.94, 0.88))
			_draw_option_rows()
			_draw_overlay_button("start", "شروع بازی", Color(0.12, 0.42, 0.30, 0.98), 28.0 * s)
			_draw_overlay_button("controls", "کنترل‌ها", Color(0.16, 0.22, 0.32, 0.96), 22.0 * s)
			_text(f_reg, Rect2(px, top + 520.0 * s, inner_w, 28.0 * s), "رکورد فعلی: " + GameConfig.to_persian_digits(best), 17.0 * s, Color(0.8, 0.86, 0.92, 0.8))
		Overlay.SETTINGS:
			_text_bold(f_black, Rect2(cx, top + 22.0 * s, pw, 60.0 * s), "تنظیمات", 42.0 * s, WHITE_SOFT, HORIZONTAL_ALIGNMENT_CENTER, Color(0.02, 0.03, 0.05, 0.9))
			_draw_option_rows()
			_draw_overlay_button("back", "بازگشت", Color(0.16, 0.22, 0.32, 0.96), 23.0 * s)
		Overlay.CONTROLS:
			_text_bold(f_black, Rect2(cx, top + 22.0 * s, pw, 58.0 * s), "کنترل‌ها", 42.0 * s, WHITE_SOFT, HORIZONTAL_ALIGNMENT_CENTER, Color(0.02, 0.03, 0.05, 0.9))
			var lines := [
				"گاز و ترمز: دکمه‌های پایین سمت راست",
				"فرمان چپ و راست: دکمه‌های پایین سمت چپ",
				"تغییر دوربین: دکمه دوربین در بالای صفحه",
				"چراغ و راهنما: دکمه‌های بالای صفحه",
				"توقف بازی: دکمه توقف در بالای صفحه",
				"صفحه‌کلید: W/S یا ↑/↓ گاز و ترمز، A/D یا ←/→ فرمان",
				"C دوربین، L چراغ، H راهنما، P یا Esc توقف، R شروع دوباره",
			]
			for i in lines.size():
				_text(f_med, Rect2(px, top + 86.0 * s + i * 38.0 * s, inner_w, 34.0 * s), lines[i], 17.0 * s, Color(0.9, 0.93, 0.97, 0.95), HORIZONTAL_ALIGNMENT_RIGHT)
			_draw_overlay_button("back", "بازگشت", Color(0.16, 0.22, 0.32, 0.96), 23.0 * s)
		Overlay.PAUSE:
			_text_bold(f_black, Rect2(cx, top + 22.0 * s, pw, 56.0 * s), "بازی متوقف شد", 38.0 * s, WHITE_SOFT, HORIZONTAL_ALIGNMENT_CENTER, Color(0.02, 0.03, 0.05, 0.9))
			_text(f_med, Rect2(cx, top + 82.0 * s, pw, 34.0 * s), "امتیاز: " + GameConfig.to_persian_digits(overlay_score), 24.0 * s, GREEN)
			_text(f_med, Rect2(cx, top + 116.0 * s, pw, 30.0 * s), "رکورد: " + GameConfig.to_persian_digits(overlay_best), 20.0 * s, Color(0.85, 0.9, 0.95, 0.85))
			_draw_overlay_button("resume", "ادامه بازی", Color(0.12, 0.36, 0.28, 0.96), 23.0 * s)
			_draw_overlay_button("restart", "شروع مجدد", Color(0.16, 0.32, 0.52, 0.96), 23.0 * s)
			_draw_overlay_button("settings", "تنظیمات", Color(0.16, 0.22, 0.32, 0.96), 23.0 * s)
			_draw_overlay_button("menu", "بازگشت به منوی اصلی", Color(0.34, 0.16, 0.16, 0.96), 23.0 * s)
			_text(f_med, Rect2(cx, top + 418.0 * s, pw, 26.0 * s), "ترافیک: %s  |  سرعت: %s  |  تراکم: %s" % [OPTION_LABELS["mode"][1 if traffic_two_way else 0], OPTION_LABELS["speed"][speed_level], OPTION_LABELS["density"][density_level]], 15.0 * s, Color(0.78, 0.84, 0.9, 0.8))
		Overlay.CRASH:
			_text_bold(f_black, Rect2(cx, top + 20.0 * s, pw, 60.0 * s), "تصادف!", 46.0 * s, RED, HORIZONTAL_ALIGNMENT_CENTER, Color(0.02, 0.03, 0.05, 0.9))
			_text(f_med, Rect2(cx, top + 86.0 * s, pw, 40.0 * s), "امتیاز شما: " + GameConfig.to_persian_digits(overlay_score), 28.0 * s, WHITE_SOFT)
			_text(f_med, Rect2(cx, top + 126.0 * s, pw, 32.0 * s), "رکورد: " + GameConfig.to_persian_digits(overlay_best), 22.0 * s, GREEN)
			if overlay_new_record:
				var badge := Rect2(cx + pw * 0.5 - 90.0 * s, top + 166.0 * s, 180.0 * s, 36.0 * s)
				draw_style_box(_sb(Color(0.95, 0.72, 0.15, 0.95), 18.0 * s), badge)
				_text(f_black, badge, "رکورد جدید!", 20.0 * s, Color(0.1, 0.08, 0.02))
			else:
				_text(f_reg, Rect2(cx, top + 168.0 * s, pw, 30.0 * s), "از کنار ماشین‌ها با فاصله رد شو تا فقط برخورد کوچک شود.", 15.0 * s, Color(0.8, 0.86, 0.92, 0.8))
			_draw_overlay_button("restart", "شروع دوباره", Color(0.16, 0.32, 0.52, 0.96), 24.0 * s)
			_draw_overlay_button("menu", "بازگشت به منوی اصلی", Color(0.34, 0.16, 0.16, 0.96), 24.0 * s)


func _draw_option_rows() -> void:
	var s := _s
	for row in _option_rows:
		var group: String = row["group"]
		var labels: Array = OPTION_LABELS[group]
		var selected := _option_value(group)
		var label_rect: Rect2 = row["label_rect"]
		_text(f_bold, label_rect, OPTION_TITLES[group], 20.0 * s, Color(0.92, 0.95, 0.98, 0.95), HORIZONTAL_ALIGNMENT_RIGHT)
		var chips: Array = row["chips"]
		for k in chips.size():
			var r: Rect2 = chips[k]
			var is_sel := k == selected
			var bg := Color(0.10, 0.38, 0.28, 0.96) if is_sel else Color(0.12, 0.15, 0.20, 0.9)
			var border := Color(0.36, 0.95, 0.64, 0.75) if is_sel else Color(1, 1, 1, 0.18)
			draw_style_box(_sb(bg, 12.0 * s, border, int(2.0 * s)), r)
			_text(f_bold if is_sel else f_med, r, labels[k], 20.0 * s, WHITE_SOFT if is_sel else Color(0.86, 0.9, 0.95, 0.88))


func _draw_overlay_button(btn_id: String, label: String, bg: Color, fsize: float = -1.0) -> void:
	if not _overlay_buttons.has(btn_id):
		return
	var s := _s
	if fsize < 0.0:
		fsize = 24.0 * s
	var r: Rect2 = _overlay_buttons[btn_id]
	draw_style_box(_sb(bg, 14.0 * s, Color(1, 1, 1, 0.22), int(1.6 * s)), r)
	_text(f_bold, r, label, fsize, WHITE_SOFT)
