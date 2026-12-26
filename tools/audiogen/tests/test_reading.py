"""Rules for the reading field (R1-R6), the splice markers and the numeral helpers."""

from __future__ import annotations

import pytest

from dot_audiogen.reading import (
    MAX_SEGMENT_CHARS,
    ReadingError,
    digits,
    native,
    needs_reading,
    parse_reading,
    reading_problems,
    sino,
    spoken,
)


def test_plain_hangul_needs_no_reading() -> None:
    assert not needs_reading("새 직원이 배정되었습니다.")
    assert reading_problems("새 직원이 배정되었습니다.", None) == []


@pytest.mark.parametrize("text", ["현재 시각은 16시 47분입니다.", "오늘은 1,848번째 첫 출근입니다.", "T-01을 반납하십시오.", "수명선 ±12시간."])
def test_r3_digits_latin_and_symbols_need_an_explicit_reading(text: str) -> None:
    assert needs_reading(text)
    problems = reading_problems(text, None)
    assert len(problems) == 1 and problems[0].startswith("R3")


def test_a_spelled_out_reading_passes() -> None:
    assert reading_problems("현재 시각은 16시 47분입니다.", "현재 시각은 십육 시 사십칠 분입니다.") == []
    assert reading_problems("오늘은 귀하의 1,848번째 첫 출근입니다.", "오늘은 귀하의 천팔백사십팔 번째 첫 출근입니다.") == []


@pytest.mark.parametrize("reading", ["현재 시각은 16시입니다.", "티 minus 일을 반납하십시오.", "반납하십시오 (조용히).", "時間을 반납하십시오."])
def test_r1_r2_reading_is_hangul_and_plain_punctuation_only(reading: str) -> None:
    assert any(p.startswith("R1/R2") for p in reading_problems("반납하십시오.", reading, free=True))


def test_r4_reading_may_not_drop_or_change_the_text() -> None:
    problems = reading_problems("잘하셨습니다. 케이크는 귀하의 것이었습니다.", "잘하셨습니다. 케이크는 귀하의 것입니다.")
    assert any(p.startswith("R4") for p in problems)
    # a deliberate respelling is allowed when the line says so
    assert reading_problems("결재.", "결째.", free=True) == []


def test_r5_reading_ends_with_terminal_punctuation() -> None:
    assert any(p.startswith("R5") for p in reading_problems("반출 결재", "반출 결재"))


def test_r6_long_segments_must_be_split() -> None:
    long = "가" * (MAX_SEGMENT_CHARS + 1) + "."
    assert any(p.startswith("R6") for p in reading_problems(long, long))
    half = "가" * 60
    assert reading_problems(f"{half} {half}.", f"{half} <300> {half}.") == []


def test_pause_and_emphasis_markers_split_segments() -> None:
    segments = parse_reading("현재 시각은 *십육 시 사십칠 분*입니다. <400> 반납 조회까지 한 시간 남았습니다.")
    assert [(s.text, s.emphasis, s.pause_after_ms) for s in segments] == [
        ("현재 시각은", False, None),
        ("십육 시 사십칠 분", True, None),
        ("입니다.", False, 400),
        ("반납 조회까지 한 시간 남았습니다.", False, None),
    ]
    assert spoken("현재 시각은 *십육 시 사십칠 분*입니다. <400> 끝.") == "현재 시각은 십육 시 사십칠 분입니다. 끝."


@pytest.mark.parametrize(
    "reading",
    ["<400> 시작합니다.", "끝났습니다. <400>", "하나. <20> 둘.", "하나. <9999> 둘.", "하나. <abc> 둘.", "하나. <300> <300> 둘.", "하나 ** 둘.", "하나 *둘."],
)
def test_malformed_markers_are_rejected(reading: str) -> None:
    with pytest.raises(ReadingError):
        parse_reading(reading)
    assert any(p.startswith("markers") for p in reading_problems("하나 둘.", reading, free=True))


def test_numeral_helpers() -> None:
    assert sino(1848) == "천팔백사십팔"
    assert sino(16) == "십육" and sino(47) == "사십칠" and sino(24) == "이십사"
    assert sino(10000) == "만" and sino(410000) == "사십일만" and sino(100000000) == "일억"
    assert sino(0) == "영"
    assert digits("000001") == "공공공공공일"
    assert native(1, counter=True) == "한" and native(13) == "열셋" and native(20, counter=True) == "스무"
    with pytest.raises(ValueError):
        native(100)
