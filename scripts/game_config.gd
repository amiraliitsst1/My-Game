class_name GameConfig
extends RefCounted
## Shared constants for LayeKesh (all gameplay units are SI: metres, seconds).

# --- Road layout -----------------------------------------------------------
const LANE_WIDTH := 3.6
# Lane centres of the four-lane road model (highway-straight-section.glb):
# two lanes on each side of the double yellow centre line.
const LANE_CENTERS: Array[float] = [3.2, 6.8]            # right carriageway
const PLAYER_START_X := 6.8                              # right lane
const ROAD_PAVED_HALF := 11.1                            # asphalt edge in the model
const ROAD_SHOULDER_HALF := 12.5                         # gravel edge in the model
const CHUNK_LENGTH := 24.0                               # one road section
const CHUNK_COUNT := 16                                  # pooled sections (~370 m)
# The whole paved road (all four lanes) is drivable. There is no wall at the
# centre line and no guard rail: only the asphalt edges stop the car.
const PLAYER_MIN_X := -10.20
const PLAYER_MAX_X := 10.20

# --- Player car ------------------------------------------------------------
const PLAYER_HALF_WIDTH := 0.86
const PLAYER_HALF_LENGTH := 2.05
const MAX_SPEED := 66.0                                  # m/s (~238 km/h)
const START_SPEED := 13.0                                # m/s rolling start (~47 km/h)
const ACCEL_BASE := 8.6                                  # m/s^2 at low speed
const BRAKE_DECEL := 23.0
const GEAR_TOPS_KMH: Array[float] = [38.0, 74.0, 116.0, 165.0, 238.0]

# --- Traffic ---------------------------------------------------------------
const TRAFFIC_POOL_SIZE := 16
const TRAFFIC_SPAWN_Z := -262.0
const TRAFFIC_DESPAWN_FRONT := -345.0
const TRAFFIC_DESPAWN_BEHIND := 45.0
# One-way traffic uses the two left lanes of the player's carriageway
# (right side of the road). Two-way traffic uses the two lanes of the opposite
# carriageway (left side of the road) and drives toward the player.
const TRAFFIC_LANES: Array[float] = [3.2, 6.8]
const TRAFFIC_LANES_TWOWAY: Array[float] = [-3.2, -6.8]
const TRAFFIC_MODELS: Array[int] = [2, 3]                # car2.glb, car3.glb
# Lane pace in km/h: [left lane, middle lane] for one-way / two-way.
const TRAFFIC_SPEED_ONEWAY_KMH: Array[float] = [106.0, 84.0]
const TRAFFIC_SPEED_TWOWAY_KMH: Array[float] = [78.0, 64.0]
const TRAFFIC_SPEED_SCALE: Array[float] = [0.72, 1.0, 1.28]     # low / medium / high
const TRAFFIC_DENSITY_MAX: Array[int] = [6, 10, 16]             # low / medium / high
const TRAFFIC_DENSITY_INTERVAL: Array[Vector2] = [Vector2(1.6, 2.8), Vector2(0.85, 1.55), Vector2(0.40, 0.82)]
const TRAFFIC_DENSITY_PREFILL: Array[int] = [3, 5, 7]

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
