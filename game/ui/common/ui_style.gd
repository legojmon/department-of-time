class_name UiStyle
## Colour tokens, type scale, faces and motion timings of the interface
## (docs/design/20-ui-typography.md). Every widget takes its values from here or from the
## theme built out of these values ([UiThemeBuilder]), never from literals.
##
## Blue [constant PAST] and orange [constant FUTURE] mean "the side that gives time" and "the
## side that receives time" and nothing else. They always come with a shape: [constant
## PAST_GLYPH] and inward arrows for the past, [constant FUTURE_GLYPH] and outward arrows for
## the future, so the meaning survives colour blindness.

## Typefaces by role. Each maps to a FontVariation in [constant FACE_PATHS].
enum Face {
	BODY,
	BODY_SEMIBOLD,
	BODY_BOLD,
	TRACKED,
	OFFICIAL,
	OFFICIAL_BOLD,
	GAUGE,
	DISPLAY,
	HAND,
	SCREEN,
	SCREEN_BOLD,
}

## Which side of a transfer something belongs to.
enum Role { NEUTRAL, PAST, FUTURE }

## 먹: panel ground, shadows.
const INK: Color = Color("#08171d")
## 종이: body text, documents.
const PAPER: Color = Color("#f5f4e9")
## 재: secondary text, scale ticks.
const ASH: Color = Color("#a2b3b9")
## 관청 청록: the bureau's colour.
const TEAL: Color = Color("#286064")
## 황동: ports, rims, accent rules.
const BRASS: Color = Color("#c79755")
## 과거: the side that loses time. Never used for anything else.
const PAST: Color = Color("#67baff")
## 미래: the side that gains time. Never used for anything else.
const FUTURE: Color = Color("#ffa659")
## 도장 빨강: approvals, warnings, embezzlement.
const STAMP_RED: Color = Color("#b23a2e")
## 납부 민트: remitted amounts, completion.
const MINT: Color = Color("#52f2dc")
## Stamp red lifted for text and marks on dark glass, where the print red is too dark.
const WARNING: Color = Color("#e0705f")

## Ink used for text printed on paper: the ink token lifted slightly so it reads as print.
const PRINT: Color = Color("#17262c")
## Secondary print on paper (form labels, notes).
const PRINT_SOFT: Color = Color("#17262c", 0.62)
## Rules and boxes printed on paper.
const PRINT_RULE: Color = Color("#17262c", 0.28)
## Text and ticks that are present but switched off.
const MUTED: Color = Color("#a2b3b9", 0.45)

## Type scale at 1080p. No other sizes are used.
const SIZE_CAPTION: int = 13
const SIZE_SMALL: int = 15
const SIZE_BODY: int = 18
const SIZE_LEAD: int = 22
const SIZE_HEADING: int = 28
const SIZE_TITLE: int = 40
const SIZE_DISPLAY: int = 64
## Every allowed size, smallest first.
const SIZES: PackedInt32Array = [13, 15, 18, 22, 28, 40, 64]
## Subtitles never go below this size (doc 20 §1).
const SUBTITLE_MIN_SIZE: int = 22
## Subtitle band opacity floor (doc 20 §1: 75 % or more).
const SUBTITLE_BAND_ALPHA: float = 0.78

## Transition lengths (doc 20 §6: 150-250 ms, nothing bouncy).
const MOTION_FAST: float = 0.15
const MOTION_BASE: float = 0.2
const MOTION_SLOW: float = 0.25
## A stamp lands faster than a transition: it is a blow, not a slide.
const MOTION_STAMP: float = 0.09

## Margin between screen edges and HUD blocks at 1080p.
const SCREEN_MARGIN: float = 40.0

## Colour-blind glyphs that always accompany the past and future colours.
const PAST_GLYPH: String = "◀"
const FUTURE_GLYPH: String = "▶"
## Glyph of a moved amount.
const EXCHANGE_GLYPH: String = "⇄"

## FontVariation resource of each [enum Face].
const FACE_PATHS: Dictionary[Face, String] = {
	Face.BODY: "res://ui/fonts/body.tres",
	Face.BODY_SEMIBOLD: "res://ui/fonts/body_semibold.tres",
	Face.BODY_BOLD: "res://ui/fonts/body_bold.tres",
	Face.TRACKED: "res://ui/fonts/tracked.tres",
	Face.OFFICIAL: "res://ui/fonts/official.tres",
	Face.OFFICIAL_BOLD: "res://ui/fonts/official_bold.tres",
	Face.GAUGE: "res://ui/fonts/gauge.tres",
	Face.DISPLAY: "res://ui/fonts/display.tres",
	Face.HAND: "res://ui/fonts/hand.tres",
	Face.SCREEN: "res://ui/fonts/screen.tres",
	Face.SCREEN_BOLD: "res://ui/fonts/screen_bold.tres",
}

## The interface theme.
const THEME_PATH: String = "res://ui/theme/bureau_theme.tres"


## The font of [param face].
static func font(face: Face) -> Font:
	return load(FACE_PATHS[face]) as Font


## The interface theme resource.
static func theme() -> Theme:
	return load(THEME_PATH) as Theme


## Colour of [param role]: [constant PAST], [constant FUTURE] or [param neutral].
static func role_color(role: Role, neutral: Color = PAPER) -> Color:
	match role:
		Role.PAST:
			return PAST
		Role.FUTURE:
			return FUTURE
	return neutral


## Colour-blind glyph of [param role]; empty for [constant Role.NEUTRAL].
static func role_glyph(role: Role) -> String:
	match role:
		Role.PAST:
			return PAST_GLYPH
		Role.FUTURE:
			return FUTURE_GLYPH
	return ""


## True when [param size] is on the type scale.
static func is_scale_size(size: int) -> bool:
	return SIZES.has(size)
