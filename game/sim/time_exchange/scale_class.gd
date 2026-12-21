class_name ScaleClass
## The time scale of a room, which sets how fast the T-01 moves time
## (docs/story/04-time-units.md §4). Rates are chosen so that any transfer in a room of that
## scale takes three to eight real seconds.

## [constant Scale.SECONDS]: doors, lifts, conveyors (1 s to 2 min).
## [constant Scale.HOURS]: ice, candles, rice (10 min to 12 h).
## [constant Scale.DAYS]: cakes, flowers, paint (6 h to 60 d).
## [constant Scale.YEARS]: rust, wood, cracked walls (1 y to 300 y).
## [constant Scale.CENTURIES]: year rooms that hold a large vessel such as an oak pillar.
enum Scale { SECONDS, HOURS, DAYS, YEARS, CENTURIES }


## Transfer rate of [param scale] in milliseconds of game time per real second at full speed:
## 2 s, 30 min, 2 d, 1 y and 25 y. Returns 0 for a value outside the enum.
static func rate_ms_per_s(scale: Scale) -> int:
	match scale:
		Scale.SECONDS:
			return 2 * TimeUnits.MS_PER_SECOND
		Scale.HOURS:
			return 30 * TimeUnits.MS_PER_MINUTE
		Scale.DAYS:
			return 2 * TimeUnits.MS_PER_DAY
		Scale.YEARS:
			return TimeUnits.MS_PER_YEAR
		Scale.CENTURIES:
			return 25 * TimeUnits.MS_PER_YEAR
	return 0
