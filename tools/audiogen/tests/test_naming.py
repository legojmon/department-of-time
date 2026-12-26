"""Deterministic file names and seeds."""

from __future__ import annotations

from pathlib import Path, PurePosixPath

import pytest

from dot_audiogen.naming import line_id_of, master_path, relative_stem, segment_seed, ship_path


def test_a_line_id_maps_to_one_path_and_back(tmp_path: Path) -> None:
    assert relative_stem("ko", "pa.edu01.enter") == PurePosixPath("ko/pa/edu01/enter")
    ship = ship_path(tmp_path / "vo", "ko", "pa.edu01.enter")
    master = master_path(tmp_path / "dry", "ko", "pa.edu01.enter")
    assert ship == tmp_path / "vo" / "ko" / "pa" / "edu01" / "enter.ogg"
    assert master == tmp_path / "dry" / "ko" / "pa" / "edu01" / "enter.wav"
    ship.parent.mkdir(parents=True)
    ship.touch()
    assert line_id_of(tmp_path / "vo", ship) == ("ko", "pa.edu01.enter")


@pytest.mark.parametrize("bad", ["enter", "PA.enter", "pa..enter", "pa.enter.", "pa/enter", "pa.en ter", "1pa.enter"])
def test_bad_line_ids_are_rejected(bad: str) -> None:
    with pytest.raises(ValueError):
        relative_stem("ko", bad)


def test_bad_language_is_rejected() -> None:
    with pytest.raises(ValueError):
        relative_stem("kor", "pa.enter")


def test_segment_seeds_are_stable_and_independent() -> None:
    first = segment_seed(1848, "pa.edu01.enter", 0)
    assert first == segment_seed(1848, "pa.edu01.enter", 0)
    assert first == 989768083  # pinned: changing the derivation would silently change every voice line
    others = {segment_seed(1848, "pa.edu01.enter", 1), segment_seed(1848, "pa.edu01.done", 0), segment_seed(1849, "pa.edu01.enter", 0)}
    assert first not in others and len(others) == 3
    assert all(0 <= seed < 2**31 for seed in (first, *others))
