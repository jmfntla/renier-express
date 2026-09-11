"""Shared fixtures for the objective verification suite's Python layer.

Objectives 3 and 4 are tested against `cluster.py` and `optimize.py` directly
rather than through the API. That is deliberate: a synthetic geometry whose
correct answer can be stated exactly is worth far more as evidence than
inspecting whatever the live batcher happened to produce today, and it needs
no seeded environment to run.
"""

import math
import random
import sys
from pathlib import Path

import pytest

# The scripts import each other by bare name and resolve from the backend cwd.
PYTHON_ROOT = Path(__file__).resolve().parents[2] / "backend" / "python"
sys.path.insert(0, str(PYTHON_ROOT))


@pytest.fixture(scope="session")
def python_root() -> Path:
    return PYTHON_ROOT


def pytest_configure(config):
    config.addinivalue_line(
        "markers",
        "case(id): the objective verification plan case this test reports under, "
        "e.g. @pytest.mark.case('RX-O3-TC-01'). Written into the JUnit XML so a "
        "run's results can be merged with the API and device layers under one "
        "case id.",
    )


def pytest_runtest_setup(item):
    """Carry the case id into the JUnit report as a property."""
    marker = item.get_closest_marker("case")
    if marker and marker.args:
        item.user_properties.append(("case_id", marker.args[0]))


def haversine_km(lat1, lon1, lat2, lon2):
    """Standalone copy so tests never depend on the code under test for truth."""
    radius = 6371.0
    d_lat = math.radians(lat2 - lat1)
    d_lon = math.radians(lon2 - lon1)
    a = (
        math.sin(d_lat / 2) ** 2
        + math.cos(math.radians(lat1)) * math.cos(math.radians(lat2)) * math.sin(d_lon / 2) ** 2
    )
    return 2 * radius * math.asin(math.sqrt(a))


# Live tuning, from GET /settings on staging (2026-09-11).
LIVE_PARAMS = {
    "eps_km": 2.0,
    "min_samples": 2,
    "min_stops_per_batch": 2,
    "max_stops_per_batch": 25,
}

# Real hub positions, from backend/.env.
HUB_BULACAN = {"lat": 14.7946, "lng": 120.8799}


def make_stop(stop_id, lat, lng, **extra):
    return {"id": stop_id, "lat": lat, "lng": lng, **extra}


def tight_group(prefix, centre_lat, centre_lng, count, spread_deg=0.004, seed=0):
    """`count` stops within roughly half a kilometre of a centre."""
    rng = random.Random(seed)
    return [
        make_stop(
            f"{prefix}-{i}",
            centre_lat + rng.uniform(-spread_deg, spread_deg),
            centre_lng + rng.uniform(-spread_deg, spread_deg),
        )
        for i in range(count)
    ]


@pytest.fixture
def three_neighbourhoods():
    """Three tight groups, tens of kilometres apart. The intended answer is three.

    Centres are real places inside the live coverage areas so the fixture is
    not geometrically convenient in a way the real service never is.
    """
    return (
        tight_group("malolos", 14.8433, 120.8114, 3, seed=1)
        + tight_group("meycauayan", 14.7369, 120.9600, 3, seed=2)
        + tight_group("makati", 14.5547, 121.0244, 3, seed=3)
    )


@pytest.fixture
def far_outlier():
    """San Fernando, Pampanga: inside coverage, ~25 km from anything else."""
    return make_stop("outlier-pampanga", 15.0343, 120.6840)
