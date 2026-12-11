class_name IntroPlan
extends RefCounted
## The timing of the opening splash screens, with no scene in it so it can be tested on its own. The slides cycle (each one
## fades in from black, holds, fades out to black) until the game has finished loading AND at least `min_seconds` have passed;
## every picture before the last has been shown once, the plan then goes to the LAST slide (the title art) and holds it, waiting for a tap: TITLE. A tap (only once the title is
## fully shown) fades the picture out (LEAVE) and the black away to the game (REVEAL). Tuning: data/ui/intro.json.
## Design: design/gdd/intro_screen.md.

enum Phase { SLIDES, TITLE, LEAVE, REVEAL, DONE }

var slides := 1                 # how many slides there are (a title card counts as one)
var seconds_per_slide := 3.5    # fade in + hold + fade out
var fade := 0.8                 # seconds of each fade (in and out)
var min_seconds := 4.0          # the splash shows at least this long, however fast the game loads
var reveal_seconds := 1.2       # black to the game
var leave_seconds := 0.6        # the title picture fading out after the tap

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
	p.leave_seconds = maxf(0.05, float(d.get("leave_seconds", 0.6)))
	return p


func mark_loaded() -> void:
	loaded = true


## A tap or key press. Taken only when the title is on screen and fully shown (never while the game is loading or the slides
## are still cycling). Returns whether it was taken.
func skip() -> bool:
	if not prompt_ready():
		return false
	phase = Phase.LEAVE
	_t = 0.0
	return true


## The title is up and fully visible: "tap to enter" is showing and a tap counts.
func prompt_ready() -> bool:
	return phase == Phase.TITLE and _t >= fade


func advance(delta: float) -> void:
	elapsed += delta
	match phase:
		Phase.SLIDES:
			_t += delta
			var ready := loaded and elapsed >= min_seconds
			if ready and slide == slides - 1 and _t >= fade and _t <= seconds_per_slide - fade:
				phase = Phase.TITLE   # the title is already up and holding: it just stays (no flicker)
			elif _t >= seconds_per_slide:
				_t -= seconds_per_slide
				if ready and slide >= slides - 2:   # every picture before the title has been shown by now
					slide = slides - 1
					phase = Phase.TITLE
					_t = 0.0
				else:
					slide = (slide + 1) % slides
		Phase.TITLE:
			_t += delta
		Phase.LEAVE:
			_t += delta
			if _t >= leave_seconds:
				phase = Phase.REVEAL
				_t = 0.0
		Phase.REVEAL:
			_t += delta
			if _t >= reveal_seconds:
				phase = Phase.DONE


## How visible the current slide is, 0 to 1: it fades in, holds, fades out (the title only fades in, and out again after the tap).
func image_alpha() -> float:
	match phase:
		Phase.SLIDES:
			if fade <= 0.0:
				return 1.0
			return minf(clampf(_t / fade, 0.0, 1.0), clampf((seconds_per_slide - _t) / fade, 0.0, 1.0))
		Phase.TITLE:
			return 1.0 if fade <= 0.0 else clampf(_t / fade, 0.0, 1.0)
		Phase.LEAVE:
			return 1.0 - clampf(_t / leave_seconds, 0.0, 1.0)
	return 0.0


## The black over the game: solid until the reveal, then fading to nothing.
func black_alpha() -> float:
	match phase:
		Phase.SLIDES, Phase.TITLE, Phase.LEAVE:
			return 1.0
		Phase.REVEAL:
			return 1.0 - clampf(_t / reveal_seconds, 0.0, 1.0)
	return 0.0


## Something is fading right now (the moments a hitch would show): used to hold back the world's building.
func is_fading() -> bool:
	match phase:
		Phase.SLIDES:
			return _t < fade or _t > seconds_per_slide - fade
		Phase.TITLE:
			return _t < fade
		Phase.LEAVE, Phase.REVEAL:
			return true
	return false


## The 3D game behind the black is not drawn until the reveal (so the splash is smooth however slow the game is).
func covers_game() -> bool:
	return phase != Phase.REVEAL and phase != Phase.DONE


func is_done() -> bool:
	return phase == Phase.DONE
