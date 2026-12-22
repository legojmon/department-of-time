"""Rules for the ``reading`` field: the exact Hangul string an engine speaks.

``text`` is what the player reads in the subtitle (``16시 47분``, ``1,848번째``). No engine may guess
how a number, a symbol or a Latin letter is pronounced, so every line carries a ``reading`` in which
those are spelled in Hangul (``십육 시 사십칠 분``, ``천팔백사십팔 번째``). The rules:

R1  A reading holds Hangul syllables, spaces and ``. , ? !`` only, plus the two markers below.
R2  No digit, Latin letter, Hanja or symbol anywhere outside a marker.
R3  A line whose ``text`` holds anything a reader must interpret (digits, Latin, symbols) must give
    its ``reading`` explicitly; otherwise the reading defaults to the text.
R4  Every Hangul syllable of ``text`` appears in the reading in the same order: a reading only adds
    the spelled-out parts. A line that must respell Hangul (to steer pronunciation) sets
    ``reading_free: true`` and explains why in ``note``.
R5  A reading ends with ``.``, ``?`` or ``!``.
R6  No spliced segment is longer than ``MAX_SEGMENT_CHARS``; longer lines are split with a pause marker.

Markers (the announcements are spliced tape in the fiction, so splices are part of the style):

``<400>``    a pause of 400 ms: the line is cut here and the parts are synthesised separately.
``*words*``  emphasis: the words become their own slower segment with a short gap on both sides.
"""

from __future__ import annotations

import re
from dataclasses import dataclass

MAX_SEGMENT_CHARS = 110
MIN_PAUSE_MS = 40
MAX_PAUSE_MS = 3000
TERMINAL = ".?!"

_HANGUL = re.compile(r"[\uac00-\ud7a3]")
_PLAIN_TEXT = re.compile(r"^[\uac00-\ud7a3 .,?!]*$")
_TOKEN = re.compile(r"(<[^<>]*>|\*[^*]*\*)")
_PAUSE = re.compile(r"^<(\d{1,5})>$")
_SPACES = re.compile(r" {2,}")


@dataclass(frozen=True)
class Segment:
    """One separately synthesised piece of a line."""

    text: str
    emphasis: bool = False
    # Silence spliced after this segment. None means "use the default gap for this kind of joint"
    # (the emphasis gap next to an emphasised segment); the last segment always has None.
    pause_after_ms: int | None = None


class ReadingError(ValueError):
    """A reading breaks a rule; ``problems`` lists every finding."""

    def __init__(self, problems: list[str]) -> None:
        super().__init__("; ".join(problems))
        self.problems = problems


def needs_reading(text: str) -> bool:
    """R3: does ``text`` hold anything other than Hangul, spaces and plain sentence punctuation?"""
    return not _PLAIN_TEXT.match(text)


def hangul_of(value: str) -> str:
    return "".join(_HANGUL.findall(value))


def spoken(reading: str) -> str:
    """The reading with its markers removed: what a listener should hear."""
    out = []
    for token in _TOKEN.split(reading):
        if not token or _PAUSE.match(token):
            out.append(" ")
        elif token.startswith("*") and token.endswith("*") and len(token) >= 2:
            out.append(token[1:-1])
        else:
            out.append(token)
    return _SPACES.sub(" ", "".join(out)).strip()


def _is_subsequence(needle: str, haystack: str) -> bool:
    it = iter(haystack)
    return all(ch in it for ch in needle)


def parse_reading(reading: str) -> tuple[Segment, ...]:
    """Split a reading into segments. Raises ``ReadingError`` when the markers are malformed."""
    problems: list[str] = []
    pieces: list[tuple[str, bool]] = []  # (text, emphasis)
    pauses: dict[int, int] = {}  # index of the piece the pause follows -> ms
    for token in _TOKEN.split(reading):
        if not token.strip():
            continue
        if token.startswith("<"):
            match = _PAUSE.match(token)
            if not match:
                problems.append(f"malformed pause marker {token!r}; write <milliseconds>, for example <400>")
                continue
            ms = int(match[1])
            if not MIN_PAUSE_MS <= ms <= MAX_PAUSE_MS:
                problems.append(f"pause {token} is outside {MIN_PAUSE_MS}-{MAX_PAUSE_MS} ms")
            if not pieces:
                problems.append(f"pause {token} at the start of the reading; a pause must follow speech")
            elif len(pieces) - 1 in pauses:
                problems.append(f"two pause markers in a row before {token}")
            else:
                pauses[len(pieces) - 1] = ms
        elif token.startswith("*"):
            inner = token[1:-1].strip()
            if not inner:
                problems.append("empty emphasis marker **")
            pieces.append((inner, True))
        else:
            if "<" in token or ">" in token or "*" in token:
                problems.append(f"unbalanced marker in {token.strip()!r}")
            pieces.append((_SPACES.sub(" ", token).strip(), False))
    if pieces and len(pieces) - 1 in pauses:
        problems.append("pause marker at the end of the reading; trailing silence is set by the pipeline")
    if not pieces:
        problems.append("reading has no speech")
    if problems:
        raise ReadingError(problems)
    return tuple(
        Segment(text=text, emphasis=emphasis, pause_after_ms=pauses.get(i)) for i, (text, emphasis) in enumerate(pieces)
    )


def reading_problems(text: str, reading: str | None, *, free: bool = False) -> list[str]:
    """Every rule the pair (``text``, ``reading``) breaks, or an empty list.

    ``reading`` may be None when the text needs no interpretation (R3).
    """
    problems: list[str] = []
    if reading is None:
        if needs_reading(text):
            odd = sorted({ch for ch in text if not _PLAIN_TEXT.match(ch)})
            problems.append(f"R3: text holds {''.join(odd)!r}; spell it out in an explicit reading")
            return problems
        reading = text
    if reading != reading.strip() or "\n" in reading or "\t" in reading:
        problems.append("reading has leading, trailing or control whitespace")
    try:
        segments = parse_reading(reading)
    except ReadingError as exc:
        return problems + [f"markers: {p}" for p in exc.problems]
    for seg in segments:
        bad = sorted({ch for ch in seg.text if not _PLAIN_TEXT.match(ch)})
        if bad:
            problems.append(f"R1/R2: {''.join(bad)!r} in {seg.text!r}; a reading is Hangul, spaces and . , ? ! only")
        if not _HANGUL.search(seg.text):
            problems.append(f"R1: segment {seg.text!r} has no Hangul to speak")
        if len(seg.text) > MAX_SEGMENT_CHARS:
            problems.append(f"R6: segment of {len(seg.text)} characters; split it with a pause marker (max {MAX_SEGMENT_CHARS})")
    if segments[-1].text[-1:] not in TERMINAL:
        problems.append("R5: reading must end with . ? or !")
    if not free and not _is_subsequence(hangul_of(text), hangul_of(spoken(reading))):
        problems.append("R4: the reading drops or changes Hangul of the text (set reading_free: true and a note if intended)")
    return problems


# --------------------------------------------------------------------------- numeral helpers
_SINO_DIGITS = ("", "일", "이", "삼", "사", "오", "육", "칠", "팔", "구")
_SINO_SMALL = ("", "십", "백", "천")
_SINO_LARGE = ("", "만", "억", "조", "경")
_READ_DIGITS = ("공", "일", "이", "삼", "사", "오", "육", "칠", "팔", "구")
_NATIVE_ONES = ("", "하나", "둘", "셋", "넷", "다섯", "여섯", "일곱", "여덟", "아홉")
_NATIVE_ONES_COUNTER = ("", "한", "두", "세", "네", "다섯", "여섯", "일곱", "여덟", "아홉")
_NATIVE_TENS = ("", "열", "스물", "서른", "마흔", "쉰", "예순", "일흔", "여든", "아흔")


def _sino_group(n: int) -> str:
    """1..9999 in Sino-Korean; a leading 일 before 십, 백, 천 is dropped (천팔백, not 일천팔백)."""
    out = []
    for power in (3, 2, 1, 0):
        digit = (n // 10**power) % 10
        if digit == 0:
            continue
        out.append(("" if digit == 1 and power > 0 else _SINO_DIGITS[digit]) + _SINO_SMALL[power])
    return "".join(out)


def sino(n: int) -> str:
    """Sino-Korean reading of a non-negative integer: 1848 -> 천팔백사십팔, 410000 -> 사십일만."""
    if n < 0:
        raise ValueError("sino() reads non-negative integers")
    if n == 0:
        return "영"
    if n >= 10 ** (4 * len(_SINO_LARGE)):
        raise ValueError("number too large to read")
    out = []
    for index in range(len(_SINO_LARGE) - 1, -1, -1):
        group = (n // 10 ** (4 * index)) % 10000
        if group == 0:
            continue
        # 만 alone for 10000 (만, not 일만); larger units keep the 일 (일억).
        out.append(("" if group == 1 and index == 1 else _sino_group(group)) + _SINO_LARGE[index])
    return "".join(out)


def digits(value: str, *, zero: str = "공") -> str:
    """Digit-by-digit reading for numbers that are labels (employee 000001 -> 공공공공공일)."""
    if not value.isdigit():
        raise ValueError("digits() reads a string of decimal digits")
    return "".join(zero if ch == "0" else _READ_DIGITS[int(ch)] for ch in value)


def native(n: int, *, counter: bool = False) -> str:
    """Native Korean reading of 1..99. ``counter=True`` gives the form before a counter (한, 두, 스무)."""
    if not 1 <= n <= 99:
        raise ValueError("native() reads 1 to 99")
    tens, ones = divmod(n, 10)
    if counter and n == 20:
        return "스무"
    return _NATIVE_TENS[tens] + (_NATIVE_ONES_COUNTER if counter else _NATIVE_ONES)[ones]
