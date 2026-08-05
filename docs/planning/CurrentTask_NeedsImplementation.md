# Current Tasks — Needs Implementation

## 1. Proper Separation of Pickups and Deliveries (Batch Management)

**Status:** Not yet fixed — currently only deliveries are shown.

The batch cards need to consistently display both pickups and deliveries. Specifically, if there are **no pickups** in a batch, the card should still explicitly show **"0 Pickups"** so that the visual layout remains consistent across all batch cards regardless of content.

---

## 2. Map Preview in "Review Batches" (Before Confirm & Assign)

**Status:** Partially working — all stop pins appear on the map, but they are all stacking on top of each other.

**Root cause:** There is currently no way to differentiate the pickup point location between stops, so all pickup stop pins render at the exact same coordinates and overlap.

### What needs to be addressed:

- **Zoom controls:** The admin must be able to zoom in and out on the map preview so they can inspect stops that are very close together or overlapping.
- **Visual differentiation for exact duplicate locations:** If two or more stops share the *exact same coordinates*, there must be a clear visual indicator that makes it obvious multiple stops exist at that location (e.g., a stacked icon, a badge/count, a slightly offset cluster). The overlap must be *noticeable* — it should not look like a single stop.

---

## 3. Pickup Point Selection (Priority — Needed to Properly Test Map Preview)

**Status:** Not yet implemented.

The pickup point selection feature needs to be implemented. It should **default to the saved/default address of the user who made the booking**.

### Why this is a priority:
Without this feature, all pickup stops default to the same address (whatever is currently set for the seeded member), causing all pickup pins to stack on top of each other on the map. This makes it impossible to properly test whether the map preview is correctly fitting all stops into frame or not.

Once pickup point selection is working with varied addresses, the map preview can be properly evaluated.

---

## 4. Route/Road Highlighting Between Stops in Map Preview

**Status:** Uncertain — stop pins with numbering are visible, but it is unclear whether road/route highlighting between stops is already implemented.

**Problem with verifying:** Because all pickup pins are currently stacking on top of each other (same address on the seeded member), it is very difficult to tell whether routing lines between stops are being drawn or not.

### What is needed:
- Visual highlight/polyline of the **road/route connecting stops** in sequence on the map preview.
- This should become clearly verifiable once Task 3 (pickup point selection with varied addresses) is implemented, since stops will no longer all originate from the same location.
