class_name GameConfig
extends RefCounted
## Shared constants for LayeKesh (all gameplay units are SI: metres, seconds).

# --- Road layout -----------------------------------------------------------
const LANE_WIDTH := 3.6
const LANE_CENTERS: Array[float] = [1.8, 5.4, 9.0]      # player carriageway (right)
const ROAD_PAVED_HALF := 11.6
const GUARDRAIL_X := 12.05
const CHUNK_LENGTH := 60.0
const CHUNK_COUNT := 6
const PLAYER_MIN_X := 0.72
const PLAYER_MAX_X := 10.30

# --- Player car ------------------------------------------------------------
const PLAYER_CAR_COLOR := Color(0.93, 0.93, 0.93)        # change this to recolour the 405
const PLAYER_HALF_WIDTH := 0.86
const PLAYER_HALF_LENGTH := 2.20
const WHEEL_RADIUS := 0.305
const MAX_SPEED := 66.0                                  # m/s (~238 km/h)
const START_SPEED := 13.0                                # m/s rolling start (~47 km/h)
const BRAKE_DECEL := 23.0
const GEAR_TOPS_KMH: Array[float] = [38.0, 74.0, 116.0, 165.0, 238.0]

# --- Traffic ---------------------------------------------------------------
const TRAFFIC_POOL_SIZE := 16
const TRAFFIC_SPAWN_Z := -262.0
const TRAFFIC_DESPAWN_FRONT := -345.0
const TRAFFIC_DESPAWN_BEHIND := 45.0
const LANE_SPEED_KMH: Array[float] = [118.0, 96.0, 78.0]  # left lane is fastest

const TRAFFIC_TYPES: Array[Dictionary] = [
	{"model": "pride", "length": 3.93, "width": 1.60, "weight": 2.6,
		"colors": [Color(0.92, 0.92, 0.9), Color(0.86, 0.86, 0.84), Color(0.82, 0.68, 0.14), Color(0.55, 0.56, 0.58), Color(0.78, 0.1, 0.1), Color(0.38, 0.42, 0.28)]},
	{"model": "pars", "length": 4.50, "width": 1.74, "weight": 2.6,
		"colors": [Color(0.93, 0.93, 0.93), Color(0.70, 0.72, 0.75), Color(0.06, 0.065, 0.07), Color(0.42, 0.43, 0.45), Color(0.12, 0.2, 0.42), Color(0.72, 0.71, 0.65)]},
	{"model": "samand", "length": 4.52, "width": 1.76, "weight": 2.0,
		"colors": [Color(0.93, 0.93, 0.93), Color(0.72, 0.73, 0.76), Color(0.07, 0.075, 0.08), Color(0.5, 0.13, 0.1), Color(0.72, 0.7, 0.64)]},
	{"model": "p206", "length": 3.84, "width": 1.66, "weight": 2.0,
		"colors": [Color(0.9, 0.9, 0.9), Color(0.68, 0.7, 0.74), Color(0.07, 0.075, 0.08), Color(0.78, 0.12, 0.1), Color(0.13, 0.3, 0.55), Color(0.2, 0.48, 0.36)]},
	{"model": "suv", "length": 4.60, "width": 1.88, "weight": 1.2,
		"colors": [Color(0.9, 0.9, 0.9), Color(0.52, 0.54, 0.57), Color(0.05, 0.05, 0.055), Color(0.62, 0.6, 0.55), Color(0.16, 0.2, 0.26)]},
	{"model": "sedan", "length": 4.72, "width": 1.84, "weight": 1.4,
		"colors": [Color(0.92, 0.92, 0.92), Color(0.72, 0.73, 0.76), Color(0.09, 0.095, 0.1), Color(0.16, 0.17, 0.4), Color(0.6, 0.62, 0.66), Color(0.45, 0.08, 0.07)]},
]

# --- Scoring ---------------------------------------------------------------
const OVERTAKE_MIN_SPEED_KMH := 45.0
const OVERTAKE_MAX_GAP := 3.85
const CLOSE_GAP := 2.70
const STICKY_GAP := 2.15
const COMBO_WINDOW := 2.8
const COMBO_MAX := 9


static func lane_x(lane: int) -> float:
	return LANE_CENTERS[clampi(lane, 0, 2)]


const PERSIAN_DIGITS := "۰۱۲۳۴۵۶۷۸۹"


static func to_persian_number(text: String) -> String:
	var out := ""
	for ch in text:
		if ch >= "0" and ch <= "9":
			out += PERSIAN_DIGITS[ch.to_int()]
		elif ch == ".":
			out += "٫"
		else:
			out += ch
	return out


static func format_distance(km: float) -> String:
	return to_persian_number("%.2f" % km)


static func gear_for_speed(kmh: float) -> int:
	for i in GEAR_TOPS_KMH.size():
		if kmh < GEAR_TOPS_KMH[i]:
			return i
	return GEAR_TOPS_KMH.size() - 1


static func rpm_ratio(kmh: float) -> float:
	## 0.22 at the bottom of a gear, 1.0 at the redline. Gives audible gear shifts.
	var g := gear_for_speed(kmh)
	var top := GEAR_TOPS_KMH[g]
	var low := 0.0 if g == 0 else GEAR_TOPS_KMH[g - 1] * 0.62
	if g == 0:
		low = 0.0
	return clampf(0.22 + 0.78 * (kmh - low) / maxf(top - low, 1.0), 0.15, 1.0)


static func to_persian_digits(value: int) -> String:
	return to_persian_number(str(value))
