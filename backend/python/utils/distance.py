import math

import numpy as np


def haversine_km(lat1, lon1, lat2, lon2):
    radius_km = 6371.0
    dlat = math.radians(lat2 - lat1)
    dlon = math.radians(lon2 - lon1)
    a = (
        math.sin(dlat / 2) ** 2
        + math.cos(math.radians(lat1))
        * math.cos(math.radians(lat2))
        * math.sin(dlon / 2) ** 2
    )
    return radius_km * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a))


def build_distance_matrix(points):
    """Build a symmetric distance matrix in meters (integers) for OR-Tools.

    points: list of dicts with 'lat' and 'lng' keys.
    Returns a 2D numpy array of integer distances in meters.
    """
    n = len(points)
    matrix = np.zeros((n, n), dtype=int)
    for i in range(n):
        for j in range(i + 1, n):
            d = haversine_km(
                points[i]["lat"], points[i]["lng"],
                points[j]["lat"], points[j]["lng"],
            )
            meters = int(round(d * 1000))
            matrix[i][j] = meters
            matrix[j][i] = meters
    return matrix
