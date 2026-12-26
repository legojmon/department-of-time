# Tone of the rooms

One rule decides every material, lamp, prop and line of text: **the world is a black and white
photograph of a public office, taken somewhere between 1970 and 1990, and only time has
colour.** `PlaytestTone` holds the numbers, and `playtest_things_test.gd` fails when a room
breaks them.

## Colour

| What | Colour |
| --- | --- |
| Walls, floor, furniture, paper, lamps, signs | Grey. Saturation at most 0.07 |
| A registered object | Its own colour, through `ChromaDriver` |
| The T-01 | Its own colour: ivory, brass, black |
| Time taken out | Blue, in the beam and as blue ink |
| Time put in | Orange, in the beam and as orange ink |

Nothing else is blue or orange. A player who sees colour can trust that it matters.

## Light

- Halls are lit by a few hanging enamel lamps. They make pools; the roof stays dark. Some
  lamps are dead (`energy` 0) and nobody has replaced them.
- The way out is always the lightest wall.
- Desks have their own small lamp. Every lamp with a switch works.
- Dust hangs in the light and stops while time moves.
- Fill light has a direction (`PlaytestAir.bounce`). It rises from the lit floor and is stronger
  from one end of the hall, so two walls that meet never share a grey. The sky behind it stays at
  128 px or more: the engine reads eight steps of it, and steps that do not exist light the walls
  with whatever was left in memory.

## Surfaces

- Walls: cast concrete panels with thin joints, water stains below the joints, an enamel band
  up to 1.25 m that is chipped where trolleys pass.
- Floors: dark waxed terrazzo, polished by a machine and dull where people walk.
- Metal, wood and card are scans with their colour removed (`scan_grey.gdshader`).
- `film.gdshader` lays grain, a soft vignette and lifted blacks over the picture, under the
  display.

## The display

The display is the glass of old picture tubes: status windows that stand in the picture, lean a
little towards its middle and are lettered by a beam (DOT Beam, `tools/fonts/build_beam_font.py`).
Paper stays in the world, where it can be picked up. The reference for restraint is a test-chamber
game: few words, large shapes, nothing on screen that does not help the next step.

- A window is dark glass with a slight bulge, scan lines and an uneven edge. It switches on like a
  tube and off like one. It has no frame.
- What is aimed at gets a window with its name, its hours as a gauge and what a transfer will do.
- Plain verbs: "시간 빼기", "시간 넣기". No system words such as "대상" or "결속".
- Say what will happen before it happens: "3시간 넣으면 '넘어짐'".
- One thing is taught at a time, and it waits until it has been done.
- The picture stays empty until there is something to say.
- Not used: glowing borders, corner brackets, rounded glass cards, gradients, bracketed tags,
  arrows as decoration, English subtitles under Korean titles, dashes for missing values.

## Props

- Everything loose can be picked up, thrown and kicked, and R puts it back. None of it is on
  the ledger, and none of it can be used to climb.
- Everything that looks as if it opens, turns or rings does.
- Writing is found on paper that can be picked up, not stuck to walls.
- Every room ends in the same waxed lobby with a lift (`PlaytestLobby`, `PlaytestLift`). It comes
  when somebody walks up or presses the button. Its mirror (`PlaytestMirror`) is a true second
  view, drawn only while it can be seen, and shows the wearer as tall and as old as they are.
