"""
DBSCAN + OR-Tools Benchmark
===========================
Generates synthetic stops, runs DBSCAN parameter grid search, then
benchmarks OR-Tools against NN / 2-opt / brute-force baselines.

Usage:
    python benchmark/run_benchmark.py [--hub bulacan|makati|both] [--seed N] [--output path.json]
"""

import argparse
import json
import os
import sys
import time
from typing import Any, Dict, List, Optional

import numpy as np
from sklearn.metrics import davies_bouldin_score, silhouette_score

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from benchmark.baselines import brute_force_tsp, nearest_neighbor, two_opt
from benchmark.generate_stops import HUBS, generate_stops
from cluster import cluster_stops, haversine_km
from optimize import solve_vrp

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

def _physical_km(depot: Dict, ordered_ids: List[str], stops: List[Dict]) -> float:
    """Re-compute actual haversine distance from an ordered stop list.

    Measures the OPEN path: depot -> stops in order, with no leg home. That
    matches solve_vrp's own total_distance_km and the baselines in
    benchmark/baselines.py, so everything this harness compares is measured the
    same way. (qa/python/test_o4_routing.py deliberately uses a CLOSED tour
    instead, because the RoutingModel optimises one; do not mix the two.)

    This docstring used to say OR-Tools embedded time-window penalties in its
    cost function and that total_distance_km was penalised cost / 1000. That
    was true until 2026-05-10 (commit ecdc951), which removed the penalty.
    Recomputing here is still the right thing - it works for the baselines,
    which report no distance of their own - but it is no longer undoing
    anything.
    """
    stop_map = {s["id"]: s for s in stops}
    route = [depot] + [stop_map[sid] for sid in ordered_ids if sid in stop_map]
    return sum(
        haversine_km(route[i]["lat"], route[i]["lng"], route[i + 1]["lat"], route[i + 1]["lng"])
        for i in range(len(route) - 1)
    )


# ---------------------------------------------------------------------------
# Clustering metrics
# ---------------------------------------------------------------------------

def compute_clustering_metrics(stops: List[Dict], clusters: List[List[str]]) -> Dict:
    if len(clusters) < 2:
        return {
            "n_clusters": len(clusters),
            "n_stops": len(stops),
            "silhouette": None,
            "davies_bouldin": None,
            "avg_intra_dist_km": None,
            "avg_diameter_km": None,
            "max_diameter_km": None,
            "size_std": None,
            "sizes": [len(c) for c in clusters],
        }

    stop_map  = {s["id"]: s for s in stops}
    all_ids   = [s["id"] for s in stops]
    labels    = [-1] * len(stops)
    for ci, cluster_ids in enumerate(clusters):
        for sid in cluster_ids:
            try:
                labels[all_ids.index(sid)] = ci
            except ValueError:
                pass

    n = len(stops)
    dist_matrix = np.zeros((n, n))
    for i in range(n):
        for j in range(i + 1, n):
            d = haversine_km(stops[i]["lat"], stops[i]["lng"], stops[j]["lat"], stops[j]["lng"])
            dist_matrix[i][j] = d
            dist_matrix[j][i] = d

    labels_arr = np.array(labels)
    assigned   = labels_arr >= 0

    # Silhouette - precomputed haversine distances for accuracy
    silhouette: Optional[float] = None
    if assigned.sum() >= 2 and len(set(labels_arr[assigned])) >= 2:
        try:
            sub = dist_matrix[np.ix_(assigned.nonzero()[0], assigned.nonzero()[0])]
            silhouette = float(silhouette_score(sub, labels_arr[assigned], metric="precomputed"))
        except Exception:
            pass

    # Davies-Bouldin - needs feature vectors; lat/lng is good enough at 14°N
    db_score: Optional[float] = None
    coords = np.array([[s["lat"], s["lng"]] for s in stops])
    if assigned.sum() >= 2 and len(set(labels_arr[assigned])) >= 2:
        try:
            db_score = float(davies_bouldin_score(coords[assigned], labels_arr[assigned]))
        except Exception:
            pass

    # Domain metrics
    intra_dists: List[float] = []
    diameters:   List[float] = []
    sizes:       List[int]   = []
    for cluster_ids in clusters:
        cs = [stop_map[sid] for sid in cluster_ids if sid in stop_map]
        sizes.append(len(cs))
        if len(cs) < 2:
            diameters.append(0.0)
            continue
        pairwise = [
            haversine_km(cs[i]["lat"], cs[i]["lng"], cs[j]["lat"], cs[j]["lng"])
            for i in range(len(cs))
            for j in range(i + 1, len(cs))
        ]
        intra_dists.extend(pairwise)
        diameters.append(max(pairwise))

    return {
        "n_clusters":        len(clusters),
        "n_stops":           len(stops),
        "silhouette":        round(silhouette, 4) if silhouette is not None else None,
        "davies_bouldin":    round(db_score,   4) if db_score   is not None else None,
        "avg_intra_dist_km": round(sum(intra_dists) / len(intra_dists), 4) if intra_dists else None,
        "avg_diameter_km":   round(sum(diameters)   / len(diameters),   4) if diameters   else None,
        "max_diameter_km":   round(max(diameters),                       4) if diameters   else None,
        "size_std":          round(float(np.std(sizes)), 2),
        "sizes":             sizes,
    }


# ---------------------------------------------------------------------------
# DBSCAN grid search
# ---------------------------------------------------------------------------

def run_dbscan_grid(stops: List[Dict]) -> List[Dict]:
    eps_values        = [1.5, 2.0, 2.5, 3.0, 3.5, 4.0, 5.0]
    min_samples_vals  = [2, 3]
    results: List[Dict] = []

    for eps in eps_values:
        for min_s in min_samples_vals:
            payload = {
                "stops":  stops,
                "params": {
                    "eps_km":             eps,
                    "min_samples":        min_s,
                    "min_stops_per_batch": 2,
                    "max_stops_per_batch": 25,
                    "target_batches":     0,
                },
            }
            t0      = time.perf_counter()
            output  = cluster_stops(payload)
            elapsed = (time.perf_counter() - t0) * 1000

            clusters = [c["stop_ids"] for c in output["clusters"]]
            m = compute_clustering_metrics(stops, clusters)
            m["eps_km"]     = eps
            m["min_samples"]= min_s
            m["elapsed_ms"] = round(elapsed, 1)
            m["is_default"] = (eps == 2.0 and min_s == 2)
            results.append(m)

    return results


# ---------------------------------------------------------------------------
# Routing benchmark
# ---------------------------------------------------------------------------

_TW_RANK = {"morning": 0, "afternoon": 1, "evening": 2}


def _tw_violations(ordered_ids: List[str], stop_map: Dict) -> int:
    """Count consecutive pairs where the next stop has a lower time-window rank."""
    violations = 0
    for i in range(len(ordered_ids) - 1):
        cur  = _TW_RANK.get(stop_map.get(ordered_ids[i],     {}).get("time_window"), 1)
        nxt  = _TW_RANK.get(stop_map.get(ordered_ids[i + 1], {}).get("time_window"), 1)
        if nxt < cur:
            violations += 1
    return violations


def run_routing_benchmark(
    hub_info: Dict,
    stops:    List[Dict],
    clusters: List[Dict],
) -> List[Dict]:
    results: List[Dict] = []

    for cluster in clusters:
        ids_set        = set(cluster["stop_ids"])
        cluster_stops  = [s for s in stops if s["id"] in ids_set]
        stop_map_local = {s["id"]: s for s in cluster_stops}
        n              = len(cluster_stops)
        if n == 0:
            continue

        # --- Nearest neighbor ---
        t0             = time.perf_counter()
        nn_ids, nn_km  = nearest_neighbor(hub_info, cluster_stops)
        nn_ms          = (time.perf_counter() - t0) * 1000
        nn_tw_viol     = _tw_violations(nn_ids, stop_map_local)

        # --- 2-opt ---
        t0                      = time.perf_counter()
        two_opt_ids, two_opt_km = two_opt(hub_info, cluster_stops, nn_ids)
        two_opt_ms              = (time.perf_counter() - t0) * 1000
        two_opt_tw_viol         = _tw_violations(two_opt_ids, stop_map_local)

        # --- OR-Tools ---
        or_payload = {
            "hub":   {"lat": hub_info["lat"], "lng": hub_info["lng"]},
            "stops": [
                {"id": s["id"], "lat": s["lat"], "lng": s["lng"], "time_window": s.get("time_window")}
                for s in cluster_stops
            ],
            "precedence_pairs": [],
        }
        t0        = time.perf_counter()
        or_result = solve_vrp(or_payload)
        or_ms     = (time.perf_counter() - t0) * 1000

        # Physical distance - avoids penalty inflation in OR-Tools reported value
        or_km      = _physical_km(hub_info, or_result["ordered_stop_ids"], cluster_stops)
        or_tw_viol = _tw_violations(or_result["ordered_stop_ids"], stop_map_local)

        row: Dict[str, Any] = {
            "cluster_id":             cluster["cluster_id"],
            "n_stops":                n,
            "nn_km":                  round(nn_km,      3),
            "nn_tw_violations":       nn_tw_viol,
            "nn_ms":                  round(nn_ms,      1),
            "two_opt_km":             round(two_opt_km, 3),
            "two_opt_tw_violations":  two_opt_tw_viol,
            "two_opt_ms":             round(two_opt_ms, 1),
            "or_tools_km":            round(or_km,      3),
            "or_tools_tw_violations": or_tw_viol,
            "or_tools_ms":            round(or_ms,      1),
            "gap_2opt_vs_nn_pct":     round((nn_km      - two_opt_km) / nn_km      * 100, 2) if nn_km      > 0 else 0.0,
            "gap_ortools_vs_nn_pct":  round((nn_km      - or_km)      / nn_km      * 100, 2) if nn_km      > 0 else 0.0,
            "gap_ortools_vs_2opt_pct":round((two_opt_km - or_km)      / two_opt_km * 100, 2) if two_opt_km > 0 else 0.0,
        }

        # Brute-force exact optimal for small clusters
        if n <= 10:
            t0             = time.perf_counter()
            bf_ids, bf_km  = brute_force_tsp(hub_info, cluster_stops)
            bf_ms          = (time.perf_counter() - t0) * 1000
            bf_tw_viol     = _tw_violations(bf_ids, stop_map_local)
            row["brute_force_km"]           = round(bf_km, 3)
            row["brute_force_tw_violations"]= bf_tw_viol
            row["bf_ms"]                    = round(bf_ms, 1)
            row["optimality_gap_pct"]       = round((or_km - bf_km) / bf_km * 100, 2) if bf_km > 0 else 0.0

        results.append(row)

    return results


# ---------------------------------------------------------------------------
# Auto-recommendations
# ---------------------------------------------------------------------------

def generate_recommendations(
    grid_results:    List[Dict],
    routing_results: List[Dict],
) -> List[Dict]:
    recs: List[Dict] = []
    valid = [r for r in grid_results if r["silhouette"] is not None]

    if valid:
        best    = max(valid, key=lambda r: r["silhouette"])
        default = next((r for r in grid_results if r["is_default"]), None)
        def_sil = default["silhouette"] if default else -1

        if best["silhouette"] > (def_sil or -1) + 0.02:
            recs.append({
                "component": "DBSCAN",
                "issue": f"Default eps=3.0 silhouette={def_sil:.4f} is not optimal",
                "recommendation": (
                    f"Change eps_km to {best['eps_km']} "
                    f"(silhouette={best['silhouette']:.4f}, "
                    f"DB-index={best['davies_bouldin']:.4f})"
                ),
                "impact": "high" if best["silhouette"] - (def_sil or -1) > 0.05 else "medium",
            })

        if default and best.get("avg_diameter_km") and default.get("avg_diameter_km"):
            delta = default["avg_diameter_km"] - best["avg_diameter_km"]
            if delta > 0.5:
                recs.append({
                    "component": "DBSCAN",
                    "issue": f"Default avg cluster diameter={default['avg_diameter_km']:.2f} km",
                    "recommendation": (
                        f"Best config reduces avg diameter to {best['avg_diameter_km']:.2f} km "
                        f"(-{delta:.2f} km per batch)"
                    ),
                    "impact": "medium",
                })

    if routing_results:
        avg_vs_2opt = sum(r["gap_ortools_vs_2opt_pct"] for r in routing_results) / len(routing_results)
        avg_vs_nn   = sum(r["gap_ortools_vs_nn_pct"]   for r in routing_results) / len(routing_results)


        if avg_vs_nn < 5.0:
            recs.append({
                "component": "OR-Tools",
                "issue": (
                    f"OR-Tools physical distance is {avg_vs_nn:.1f}% vs nearest-neighbor "
                    f"(negative = OR is trading km for time-window compliance)"
                ),
                "recommendation": (
                    "Add a dedicated time-window dimension constraint so OR-Tools can "
                    "enforce ordering as a hard/soft constraint instead of inflating arc costs"
                ),
                "impact": "high" if avg_vs_nn < -5.0 else "medium",
            })

        small = [r for r in routing_results if "optimality_gap_pct" in r]
        if small:
            avg_gap = sum(r["optimality_gap_pct"] for r in small) / len(small)
            if avg_gap > 5.0:
                recs.append({
                    "component": "OR-Tools",
                    "issue": f"Avg optimality gap on small clusters (≤10 stops): {avg_gap:.1f}%",
                    "recommendation": (
                        "Try SAVINGS or CHRISTOFIDES as first_solution_strategy; "
                        "increase time_limit"
                    ),
                    "impact": "high" if avg_gap > 10.0 else "medium",
                })

    return recs


# ---------------------------------------------------------------------------
# Pretty printers
# ---------------------------------------------------------------------------

def _fmt(val, fmt=".3f") -> str:
    return format(val, fmt) if val is not None else "N/A"


def _print_dbscan_table(grid: List[Dict], hub: str) -> None:
    W = 96
    print(f"\n{'=' * W}")
    print(f"  DBSCAN GRID SEARCH - {hub.upper()} HUB")
    print(f"{'=' * W}")
    hdr = (
        f"{'eps':>5} {'minsmp':>6} {'n_clust':>7} {'silhouette':>11}"
        f" {'DB_idx':>8} {'avg_intra':>10} {'avg_diam':>9} {'max_diam':>9} {'sz_std':>7}  note"
    )
    print(hdr)
    print("-" * W)

    valid    = [r for r in grid if r["silhouette"] is not None]
    best_sil = max((r["silhouette"] for r in valid), default=None)

    for r in grid:
        sil  = r["silhouette"]
        db   = r["davies_bouldin"]
        note = ""
        if r["is_default"]:
            note = " [DEFAULT]"
        if sil is not None and sil == best_sil:
            note += " <-- best silhouette"

        print(
            f"{r['eps_km']:>5.1f} {r['min_samples']:>6}"
            f" {r['n_clusters']:>7}"
            f" {_fmt(sil, '.4f'):>11}"
            f" {_fmt(db,  '.4f'):>8}"
            f" {_fmt(r['avg_intra_dist_km']):>10}"
            f" {_fmt(r['avg_diameter_km']):>9}"
            f" {_fmt(r['max_diameter_km']):>9}"
            f" {_fmt(r['size_std'], '.2f'):>7}"
            f"{note}"
        )


def _print_routing_table(results: List[Dict], hub: str) -> None:
    has_bf = any("brute_force_km" in r for r in results)
    W      = 115 + (20 if has_bf else 0)
    print(f"\n{'=' * W}")
    print(f"  ROUTING BENCHMARK - {hub.upper()} HUB")
    print(f"  (tw_viol = time-window order violations; lower is better)")
    print(f"{'=' * W}")

    hdr = (
        f"{'Clust':>5} {'Stops':>5}"
        f" {'NN km':>8} {'NNviol':>6}"
        f" {'2opt km':>8} {'2oviol':>6}"
        f" {'OR km':>7} {'ORviol':>6}"
        f" {'NN->2opt%':>9} {'NN->OR%':>8} {'2opt->OR%':>9}"
    )
    if has_bf:
        hdr += f" {'BF km':>8} {'BFviol':>6} {'->Opt%':>7}"
    print(hdr)
    print("-" * W)

    for r in results:
        line = (
            f"{r['cluster_id']:>5} {r['n_stops']:>5}"
            f" {r['nn_km']:>8.3f} {r['nn_tw_violations']:>6}"
            f" {r['two_opt_km']:>8.3f} {r['two_opt_tw_violations']:>6}"
            f" {r['or_tools_km']:>7.3f} {r['or_tools_tw_violations']:>6}"
            f" {r['gap_2opt_vs_nn_pct']:>9.1f} {r['gap_ortools_vs_nn_pct']:>8.1f}"
            f" {r['gap_ortools_vs_2opt_pct']:>9.1f}"
        )
        if has_bf:
            bf     = r.get("brute_force_km",            "")
            bfviol = r.get("brute_force_tw_violations", "")
            gopt   = r.get("optimality_gap_pct",        "")
            line += f" {(f'{bf:.3f}'   if isinstance(bf,     float) else 'N/A'):>8}"
            line += f" {(str(bfviol)   if isinstance(bfviol, int)   else 'N/A'):>6}"
            line += f" {(f'{gopt:.1f}' if isinstance(gopt,   float) else 'N/A'):>7}"
        print(line)

    if results:
        tot_nn   = sum(r["nn_km"]       for r in results)
        tot_2opt = sum(r["two_opt_km"]  for r in results)
        tot_or   = sum(r["or_tools_km"] for r in results)
        tot_stops= sum(r["n_stops"]     for r in results)
        nn_viol  = sum(r["nn_tw_violations"]       for r in results)
        to_viol  = sum(r["two_opt_tw_violations"]  for r in results)
        or_viol  = sum(r["or_tools_tw_violations"] for r in results)
        print("-" * W)
        line = (
            f"{'TOTAL':>5} {tot_stops:>5}"
            f" {tot_nn:>8.3f} {nn_viol:>6}"
            f" {tot_2opt:>8.3f} {to_viol:>6}"
            f" {tot_or:>7.3f} {or_viol:>6}"
            f" {(tot_nn - tot_2opt) / tot_nn * 100:>9.1f}"
            f" {(tot_nn - tot_or)   / tot_nn * 100:>8.1f}"
            f" {(tot_2opt - tot_or) / tot_2opt * 100:>9.1f}"
        )
        if has_bf:
            small_or = [r for r in results if "brute_force_km" in r]
            if small_or:
                s_or   = sum(r["or_tools_km"]            for r in small_or)
                s_bf   = sum(r["brute_force_km"]         for r in small_or)
                s_bfv  = sum(r["brute_force_tw_violations"] for r in small_or)
                line += f" {s_bf:>8.3f} {s_bfv:>6} {(s_or - s_bf) / s_bf * 100:>7.1f}"
        print(line)


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

def main() -> None:
    parser = argparse.ArgumentParser(description="DBSCAN + OR-Tools Benchmark")
    parser.add_argument("--hub",    choices=["bulacan", "makati", "both"], default="both")
    parser.add_argument("--seed",   type=int, default=42)
    parser.add_argument("--output", default="benchmark/results/benchmark_results.json")
    args = parser.parse_args()

    hubs_to_run = ["bulacan", "makati"] if args.hub == "both" else [args.hub]
    all_results: Dict[str, Any] = {}

    for hub in hubs_to_run:
        hub_info = HUBS[hub]
        print(f"\n{'#' * 80}\n  BENCHMARKING {hub.upper()}\n{'#' * 80}")

        stops = generate_stops(hub, seed=args.seed)
        print(f"  Generated {len(stops)} synthetic stops")

        # ---- DBSCAN grid ----
        print("\n  Running DBSCAN grid search …")
        grid = run_dbscan_grid(stops)
        _print_dbscan_table(grid, hub)

        valid      = [r for r in grid if r["silhouette"] is not None]
        best_cfg   = max(valid, key=lambda r: r["silhouette"]) if valid else grid[0]
        default_cfg= next((r for r in grid if r["is_default"]), None)
        print(
            f"\n  Best config : eps_km={best_cfg['eps_km']}, min_samples={best_cfg['min_samples']}"
            f"  silhouette={best_cfg['silhouette']}"
        )
        if default_cfg:
            print(
                f"  Default cfg : eps_km=2.0, min_samples=2"
                f"  silhouette={default_cfg['silhouette']}"
            )

        # Run best config to obtain clusters for routing benchmark
        best_clusters = cluster_stops({
            "stops":  stops,
            "params": {
                "eps_km":              best_cfg["eps_km"],
                "min_samples":         best_cfg["min_samples"],
                "min_stops_per_batch": 2,
                "max_stops_per_batch": 25,
                "target_batches":      0,
            },
        })["clusters"]

        # ---- Routing benchmark ----
        print(f"\n  Running routing benchmark on {len(best_clusters)} clusters …")
        routing = run_routing_benchmark(hub_info, stops, best_clusters)
        _print_routing_table(routing, hub)

        # ---- Recommendations ----
        recs = generate_recommendations(grid, routing)
        if recs:
            print(f"\n  RECOMMENDATIONS")
            print(f"  {'-' * 70}")
            for i, rec in enumerate(recs, 1):
                print(f"  {i}. [{rec['impact'].upper():6}] {rec['component']}: {rec['recommendation']}")

        all_results[hub] = {
            "n_stops":            len(stops),
            "dbscan_grid":        grid,
            "best_dbscan_config": {"eps_km": best_cfg["eps_km"], "min_samples": best_cfg["min_samples"]},
            "default_dbscan_config": {"eps_km": 2.0, "min_samples": 2},
            "routing_benchmark":  routing,
            "recommendations":    recs,
        }

    # Save
    script_dir  = os.path.dirname(os.path.abspath(__file__))
    output_path = os.path.normpath(os.path.join(script_dir, "..", args.output))
    os.makedirs(os.path.dirname(output_path), exist_ok=True)
    with open(output_path, "w") as fh:
        json.dump(all_results, fh, indent=2)
    print(f"\n  Full results saved -> {output_path}")


if __name__ == "__main__":
    main()
