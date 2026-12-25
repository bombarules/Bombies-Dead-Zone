class_name Perf
extends RefCounted

# Performance budget switches. `low` is on for phones/tablets (and DZ_LOW=1 for testing):
# lighter character models (*_lite.glb), fewer effect lights, smaller particle bursts,
# fewer ripples, no haze cards, and cheaper shadows.

static var low: bool = false
static var _decided: bool = false

static func init() -> void:
	if _decided:
		return
	_decided = true
	# phones and tablets (every Android device, touch or not) run the lite path:
	# lite models (the full-detail ones aren't even in the APK), fewer particles, thinner haze
	low = OS.has_environment("DZ_LOW") or OS.get_name() == "Android" or TouchControls.is_touch_device()

# A model path, swapped for its phone version when one exists and we're on a phone.
static func model(path: String) -> String:
	init()
	var lite := path.replace(".glb", "_lite.glb")
	if (low or not ResourceLoader.exists(path)) and ResourceLoader.exists(lite):
		return lite
	return path

# lights that are only decoration far away (city fires) are skipped on low-end
static func decor_light() -> bool:
	init()
	return not low

static func particles(n: int) -> int:
	init()
	return maxi(4, n / 3) if low else n
