class_name IntroPlan
extends RefCounted
## The timing of the opening splash screens, with no scene in it so it can be tested on its own. The slides cycle (each one
## fades in from black, holds, fades out to black) until the game has finished loading AND at least `min_seconds` have passed;
## the slide on screen then finishes, and the black fades away to the game (`reveal`). Tuning: data/ui/intro.json.
## Design: design/gdd/intro_screen.md.

enum Phase { SLIDES, REVEAL, DONE }

var slides := 1                 # how many slides there are (a title card counts as one)
var seconds_per_slide := 3.5    # fade in + hold + fade out
var fade := 0.8                 # seconds of each fade (in and out)
var min_seconds := 4.0          # the splash shows at least this long, however fast the game loads
var reveal_seconds := 1.2       # black to the game

var phase := Phase.SLIDES
var slide := 0
var loaded := false
var elapsed := 0.0              # seconds since the start
var _t := 0.0                   # seconds into the current slide (SLIDES) or the reveal (REVEAL)


static func from_data(d: Dictionary, slide_count: int) -> IntroPlan:
	var p := IntroPlan.new()
	p.slides = maxi(1, slide_count)
	p.seconds_per_slide = maxf(0.2, float(d.get("seconds_per_image", 3.5)))
	p.fade = clampf(float(d.get("fade_seconds", 0.8)), 0.0, p.seconds_per_slide * 0.5)
	p.min_seconds = maxf(0.0, float(d.get("min_seconds", 4.0)))
	p.reveal_seconds = maxf(0.05, float(d.get("reveal_seconds", 1.2)))
	return p


func mark_loaded() -> void:
	loaded = true


## Jump to the reveal (any key, once loaded). Ignored while the game is still loading.
func skip() -> void:
	if loaded and phase == Phase.SLIDES:
		_begin_reveal()


func advance(delta: float) -> void:
	elapsed += delta
	match phase:
		Phase.SLIDES:
			_t += delta
			if _t >= seconds_per_slide:
				_t -= seconds_per_slide
				if loaded and elapsed >= min_seconds:
					_begin_reveal()
				else:
					slide = (slide + 1) % slides
		Phase.REVEAL:
			_t += delta
			if _t >= reveal_seconds:
				phase = Phase.DONE


## How visible the current slide is, 0 to 1: it fades in, holds, fades out.
func image_alpha() -> float:
	if phase != Phase.SLIDES:
		return 0.0
	if fade <= 0.0:
		return 1.0
	return minf(clampf(_t / fade, 0.0, 1.0), clampf((seconds_per_slide - _t) / fade, 0.0, 1.0))


## The black over the game: solid until the reveal, then fading to nothing.
func black_alpha() -> float:
	match phase:
		Phase.SLIDES:
			return 1.0
		Phase.REVEAL:
			return 1.0 - clampf(_t / reveal_seconds, 0.0, 1.0)
	return 0.0


func is_done() -> bool:
	return phase == Phase.DONE


func _begin_reveal() -> void:
	phase = Phase.REVEAL
	_t = 0.0
