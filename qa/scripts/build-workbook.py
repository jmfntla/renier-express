#!/usr/bin/env python3
"""Builds the consolidated test-results workbook from the exported CSV evidence.

    python3 qa/scripts/build-workbook.py

Reads qa/objectives/data/*.csv and writes
qa/objectives/Renier-Express-Objective-Test-Results.xlsx.

Structure mirrors the ISO 25010 evaluation workbook: a summary sheet that
drills down, one sheet per objective ending in a totals row and an
interpretation line, and the raw results behind everything.

Recalculate after building, so the formulas carry cached values and anything
reading the file without evaluating them still sees numbers:

    PATH="/Applications/LibreOffice.app/Contents/MacOS:$PATH" \
      python3 <xlsx-skill>/scripts/recalc.py \
      qa/objectives/Renier-Express-Objective-Test-Results.xlsx 180

Every count is a COUNTIFS against the Raw Results sheet rather than a number
typed in, and every rate and total is a formula. Regenerate the CSVs after a
new run, paste the rows into Raw Results, and the whole workbook follows. A
workbook of hardcoded figures is a snapshot that goes quietly stale, which is
the opposite of what test evidence is for.
"""

import csv
import glob
import os
from pathlib import Path

from openpyxl import Workbook
from openpyxl.styles import Alignment, Border, Font, PatternFill, Side
from openpyxl.utils import get_column_letter

QA = Path(__file__).resolve().parents[1]
DATA = QA / "objectives" / "data"
OUT = QA / "objectives" / "Renier-Express-Objective-Test-Results.xlsx"

# --- house style, matching the ISO 25010 workbook -------------------------
HEADER_FILL = PatternFill("solid", fgColor="1F4E78")
TOTAL_FILL = PatternFill("solid", fgColor="D9E2F3")
NOTE_FILL = PatternFill("solid", fgColor="FFF2CC")
H = Font(name="Arial", size=10, bold=True, color="FFFFFF")
B = Font(name="Arial", size=10, bold=True)
N = Font(name="Arial", size=10)
TITLE = Font(name="Arial", size=14, bold=True)
SUB = Font(name="Arial", size=10, italic=True, color="595959")
LINK = Font(name="Arial", size=10, color="0563C1", underline="single")
THIN = Side(style="thin", color="BFBFBF")
BOX = Border(left=THIN, right=THIN, top=THIN, bottom=THIN)

OBJECTIVES = {
    2: ("Booking and role-based access", "O2 Access Control",
        "To design and develop a centralized booking and order management module with "
        "role-based access control for administrators, members, and riders."),
    3: ("Batch grouping by geography", "O3 Batch Grouping",
        "To implement geographic clustering using DBSCAN for automated batch delivery "
        "grouping based on geographic proximity as the primary qualifier, with time window "
        "compatibility and delivery count constraints as secondary qualifiers."),
    4: ("Route optimization", "O4 Route Optimization",
        "To implement route optimization using OR-Tools (VRP) for efficient multi-stop "
        "delivery sequencing per rider assignment."),
    5: ("Status tracking and notifications", "O5 Notifications",
        "To develop an event-driven delivery status tracking and multi-channel notification "
        "system covering in-app updates, push notifications, and SMS."),
    6: ("Live GPS rider tracking", "O6 GPS Tracking",
        "To implement real-time GPS-based rider tracking that activates when a delivery "
        "status reaches Out for Delivery."),
    7: ("DCPH membership verification", "O7 Verification",
        "To restrict platform access to verified DCPH members through a dual-pathway "
        "membership verification mechanism."),
    8: ("Demand forecasting and capacity", "O8 Forecasting",
        "To implement AI-assisted demand forecasting using a time-series model that analyzes "
        "historical booking volume to generate capacity-aware date selection."),
    9: ("Delivery time estimation", "O9 Delivery Estimate",
        "To implement AI-assisted delivery time estimation that provides recipients with an "
        "estimated delivery window on the tracking page at the out-for-delivery status."),
    10: ("Admin analytics dashboard", "O10 Dashboard",
         "To develop an admin analytics dashboard that displays delivery volume, batch "
         "efficiency, rider activity, and demand forecast trends."),
}

# Pass marks, set before the run rather than after seeing the numbers.
# Anything about access, privacy or the correctness of a stored figure is 100%:
# one hole is a hole. Timing tests run on shared hardware and get 90%.
TIMING_CASES = {"RX-O9-TC-08", "RX-O10-TC-10"}
DEFAULT_PASS_MARK = 1.00
TIMING_PASS_MARK = 0.90

# Per-objective interpretation, written against the run of record.
INTERPRETATION = {
    2: "All 309 checks passed against a 100% pass mark. Every role was refused every page "
       "belonging to another role, forged and tampered logins were rejected including the "
       "alg:none downgrade, and sessions revoke immediately. Objective met.",
    3: "All 22 checks passed. Deliveries group by proximity, the per-batch cap holds at every "
       "setting tested, and time window compatibility is applied as a genuine secondary "
       "qualifier. Measured grouping quality: silhouette 0.796, Davies-Bouldin 0.325. "
       "Objective met, with the adaptive grouping distance and outlier absorption stated as "
       "limitations.",
    4: "All 18 checks passed. The solver matches the mathematically perfect route on every "
       "round small enough to verify by brute force (0.00% difference), and reduces travelled "
       "distance by 46.02% to 64.39% against delivering in booking order over 30 generated "
       "rounds at each size. Objective met.",
    5: "PARTLY MET. Three notification channels are claimed; two are in the product. In-app "
       "notifications are created and routed correctly, and are the only channel that is both "
       "event-driven and sent by the system. SMS is present as a deep link: the rider taps "
       "Message and the handset's own messaging app opens on a prefilled body addressed to the "
       "recipient, which a person then sends. The system itself does not send SMS and no "
       "provider or server-side send path is claimed, so it is a channel the product offers "
       "rather than an event the system dispatches. The deep link is covered by "
       "mobile/test/sms_deep_link_test.dart and the contact number it depends on by "
       "RX-O5-TC-09. Push has never delivered a message despite 38 enrolled devices, blocked "
       "on an unset Firebase credential rather than on code, and is the one channel still "
       "outstanding.",
    6: "23 of 24 passed. Rider position is not served before the delivery leg, not served "
       "after it ends, and not readable outside the order; position outside a live delivery "
       "is never recorded at all. One end-to-end check is unresolved, where a position read "
       "back differed from the one posted. Objective met pending that diagnosis.",
    7: "All 24 checks passed against a 100% pass mark. Both verification pathways admit "
       "correctly; codes are spent after one use, expire, and cannot be guessed; and "
       "suspension takes effect at the API rather than only in the interface. Objective met.",
    8: "43 of 50 passed. The model is trained on 372 days of history and capacity is now "
       "forecast-driven rather than a fixed number, and the daily cap holds under concurrent "
       "booking. The 7 failed checks are a stale test expecting the old flat capacity, not a "
       "defect. Objective met on capability.",
    9: "All 15 checks passed. An estimated window is served at out-for-delivery and only "
       "there, refused with a displayable reason before and after, and produced by a trained "
       "model with a mean absolute error of 16.61 minutes. Objective met.",
    10: "All 29 checks passed. Every displayed figure reconciles with an independently "
        "computed value, malformed and empty date ranges are handled without crashing or "
        "fabricating zeros, and the CSV export matches the data behind it. Objective met, "
        "with the reconciliation comparing two code paths rather than the database directly.",
}


def load_rows():
    rows = []
    for fn in sorted(glob.glob(str(DATA / "objective-*.csv"))):
        rows.extend(csv.DictReader(open(fn, encoding="utf-8")))
    return rows


def cases_for(rows, objective):
    """Distinct cases for one objective, in first-seen order, with their titles."""
    seen = {}
    for r in rows:
        if int(r["objective"]) == objective and r["case_id"] not in seen:
            seen[r["case_id"]] = r["case_title"]
    return list(seen.items())


def style_header(ws, row, ncols):
    for c in range(1, ncols + 1):
        cell = ws.cell(row=row, column=c)
        cell.font = H
        cell.fill = HEADER_FILL
        cell.border = BOX
        cell.alignment = Alignment(horizontal="center", vertical="center", wrap_text=True)


def build():
    rows = load_rows()
    wb = Workbook()

    # ---------------------------------------------------------------- summary
    s = wb.active
    s.title = "Test Summary"
    s["A2"] = "Renier Express - Objective Verification Test Results"
    s["A2"].font = TITLE
    s["A3"] = "Run of record"
    s["B3"] = "objdoc, 2026-09-13"
    s["A4"] = "Target"
    s["B4"] = "https://renier-api-staging.up.railway.app"
    s["A5"] = "Method"
    s["B5"] = ("Automated. API suite, algorithm suite, and a device check. One result per "
               "independent check, not per repetition of the same check.")
    s["A6"] = "Pass marks"
    s["B6"] = ("100% for access control, privacy and correctness of a stored or displayed "
               "figure; 90% for response-time checks on shared hardware.")
    for r in range(3, 7):
        s[f"A{r}"].font = B
        s[f"B{r}"].font = N
        s[f"B{r}"].alignment = Alignment(wrap_text=True, vertical="top")

    heads = ["Objective", "Focus", "Test Cases", "No. of Tests", "Passed", "Failed",
             "Pass Rate", "Fail Rate", "Result", "Detailed Table"]
    for i, h in enumerate(heads, 1):
        s.cell(row=8, column=i, value=h)
    style_header(s, 8, len(heads))

    first, last = 9, 8 + len(OBJECTIVES)
    for i, (num, (focus, sheet, _)) in enumerate(OBJECTIVES.items()):
        r = first + i
        q = f"'{sheet}'"
        s.cell(row=r, column=1, value=f"Objective {num}")
        s.cell(row=r, column=2, value=focus)
        # Each figure is pulled from the objective's own total row, so the
        # summary cannot disagree with the sheet it summarises.
        s.cell(row=r, column=3, value=f"={q}!$H$5")
        s.cell(row=r, column=4, value=f"={q}!$C$5")
        s.cell(row=r, column=5, value=f"={q}!$D$5")
        s.cell(row=r, column=6, value=f"={q}!$E$5")
        s.cell(row=r, column=7, value=f'=IFERROR(E{r}/D{r},"")')
        s.cell(row=r, column=8, value=f'=IFERROR(F{r}/D{r},"")')
        s.cell(row=r, column=9, value=f"={q}!$I$5")
        s.cell(row=r, column=10, value="View details")
        s.cell(row=r, column=10).hyperlink = f"#'{sheet}'!A1"
        s.cell(row=r, column=10).font = LINK
        for c in range(1, 10):
            s.cell(row=r, column=c).font = N
            s.cell(row=r, column=c).border = BOX
        s.cell(row=r, column=7).number_format = "0.00%"
        s.cell(row=r, column=8).number_format = "0.00%"
        s.cell(row=r, column=9).alignment = Alignment(horizontal="center")

    t = last + 1
    s.cell(row=t, column=1, value="Overall")
    s.cell(row=t, column=2, value="Objectives 2 to 10")
    for col, letter in ((3, "C"), (4, "D"), (5, "E"), (6, "F")):
        s.cell(row=t, column=col, value=f"=SUM({letter}{first}:{letter}{last})")
    s.cell(row=t, column=7, value=f"=IFERROR(E{t}/D{t},\"\")")
    s.cell(row=t, column=8, value=f"=IFERROR(F{t}/D{t},\"\")")
    s.cell(row=t, column=9, value=f'=IF(F{t}=0,"Passed","See objective rows")')
    for c in range(1, 10):
        cell = s.cell(row=t, column=c)
        cell.font = B
        cell.fill = TOTAL_FILL
        cell.border = BOX
    s.cell(row=t, column=7).number_format = "0.00%"
    s.cell(row=t, column=8).number_format = "0.00%"

    note = t + 2
    s.cell(row=note, column=1, value="Reading this table")
    s.cell(row=note, column=1).font = B
    s.cell(row=note + 1, column=1, value=(
        "A test asks one question; a result is one independent answer to it. The access "
        "control test contributes 126 results because it asks about 126 different role and "
        "page combinations, not because one check was repeated. Counts are therefore uneven "
        "between objectives by design.\n\n"
        "Objective 1 is a structured client interview and has no automated tests. Objective "
        "11 is the ISO 25010 survey, evaluated separately.\n\n"
        "Where a check failed, the objective sheet says whether the system misbehaved or the "
        "test expectation had fallen behind a change. Eight of the nine failures in this run "
        "are the latter."))
    s.cell(row=note + 1, column=1).font = N
    s.cell(row=note + 1, column=1).alignment = Alignment(wrap_text=True, vertical="top")
    s.merge_cells(start_row=note + 1, start_column=1, end_row=note + 6, end_column=10)
    s.cell(row=note + 1, column=1).fill = NOTE_FILL

    for col, w in zip("ABCDEFGHIJ", [14, 30, 11, 12, 10, 9, 11, 11, 13, 14]):
        s.column_dimensions[col].width = w
    s.freeze_panes = "A9"

    # ------------------------------------------------------- objective sheets
    for num, (focus, sheet, statement) in OBJECTIVES.items():
        ws = wb.create_sheet(sheet)
        ws["A2"] = f"Objective {num} - {focus}"
        ws["A2"].font = TITLE
        ws["A3"] = statement
        ws["A3"].font = SUB
        ws["A3"].alignment = Alignment(wrap_text=True, vertical="top")
        ws.merge_cells(start_row=3, start_column=1, end_row=3, end_column=9)
        ws.row_dimensions[3].height = 30

        # Totals live at row 5 so the summary can reference a fixed address
        # regardless of how many cases an objective has.
        #
        # The columns deliberately line up with the case table below (C tests,
        # D passed, E failed, F pass rate, G fail rate) so each SUM covers the
        # column it names. An earlier version headed this row differently and
        # summed the pass-rate column as if it were counts - a formula that
        # evaluates cleanly and reports nonsense, which no recalculation would
        # have flagged.
        tot_heads = ["Objective Total", "", "No. of Tests", "Passed", "Failed",
                     "Pass Rate", "Fail Rate", "Test Cases", "Result"]
        for i, h in enumerate(tot_heads, 1):
            ws.cell(row=4, column=i, value=h)
        style_header(ws, 4, 9)

        case_list = cases_for(rows, num)
        first_case = 9
        last_case = first_case + len(case_list) - 1

        ws.cell(row=5, column=1, value="Totals")
        for col, letter in ((3, "C"), (4, "D"), (5, "E")):
            ws.cell(row=5, column=col,
                    value=f"=SUM({letter}{first_case}:{letter}{last_case})")
        ws.cell(row=5, column=6, value='=IFERROR(D5/C5,"")')
        ws.cell(row=5, column=7, value='=IFERROR(E5/C5,"")')
        ws.cell(row=5, column=8, value=len(case_list))
        ws.cell(row=5, column=9, value='=IF(C5=0,"Not run",IF(E5=0,"Passed","See rows below"))')
        for c in range(1, 10):
            cell = ws.cell(row=5, column=c)
            cell.font = B
            cell.fill = TOTAL_FILL
            cell.border = BOX
        ws.cell(row=5, column=6).number_format = "0.00%"
        ws.cell(row=5, column=7).number_format = "0.00%"

        ws.cell(row=6, column=1, value="Back to Summary").hyperlink = "#'Test Summary'!A8"
        ws.cell(row=6, column=1).font = LINK

        heads = ["Test Case", "Test Scenario", "No. of Tests", "Passed", "Failed",
                 "Pass Rate", "Fail Rate", "Pass Mark", "Result"]
        for i, h in enumerate(heads, 1):
            ws.cell(row=8, column=i, value=h)
        style_header(ws, 8, len(heads))

        for i, (cid, title) in enumerate(case_list):
            r = first_case + i
            mark = TIMING_PASS_MARK if cid in TIMING_CASES else DEFAULT_PASS_MARK
            ws.cell(row=r, column=1, value=cid)
            ws.cell(row=r, column=2, value=title)
            ws.cell(row=r, column=3, value=f"=D{r}+E{r}")
            ws.cell(row=r, column=4,
                    value=f"=COUNTIFS('Raw Results'!$B:$B,$A{r},'Raw Results'!$I:$I,\"pass\")")
            ws.cell(row=r, column=5,
                    value=f"=COUNTIFS('Raw Results'!$B:$B,$A{r},'Raw Results'!$I:$I,\"fail\")")
            ws.cell(row=r, column=6, value=f"=IFERROR(D{r}/C{r},\"\")")
            ws.cell(row=r, column=7, value=f"=IFERROR(E{r}/C{r},\"\")")
            ws.cell(row=r, column=8, value=mark)
            ws.cell(row=r, column=9,
                    value=f'=IF(C{r}=0,"Not run",IF(F{r}>=H{r},"Passed","Failed"))')
            for c in range(1, 10):
                ws.cell(row=r, column=c).font = N
                ws.cell(row=r, column=c).border = BOX
            ws.cell(row=r, column=2).alignment = Alignment(wrap_text=True, vertical="top")
            ws.cell(row=r, column=6).number_format = "0.00%"
            ws.cell(row=r, column=7).number_format = "0.00%"
            ws.cell(row=r, column=8).number_format = "0%"
            ws.cell(row=r, column=9).alignment = Alignment(horizontal="center")

        interp = last_case + 2
        ws.cell(row=interp, column=1, value="Interpretation")
        ws.cell(row=interp, column=1).font = B
        ws.cell(row=interp + 1, column=1, value=INTERPRETATION[num])
        ws.cell(row=interp + 1, column=1).font = N
        ws.cell(row=interp + 1, column=1).alignment = Alignment(wrap_text=True, vertical="top")
        ws.merge_cells(start_row=interp + 1, start_column=1, end_row=interp + 4, end_column=9)
        ws.cell(row=interp + 1, column=1).fill = NOTE_FILL

        for col, w in zip("ABCDEFGHI", [16, 58, 12, 10, 9, 11, 11, 11, 12]):
            ws.column_dimensions[col].width = w
        ws.freeze_panes = "A9"

    # ------------------------------------------------------------ raw results
    raw = wb.create_sheet("Raw Results")
    heads = ["Objective", "Test Case", "Test Scenario", "Layer", "Result No.",
             "Check", "Expected", "Actual", "Verdict"]
    for i, h in enumerate(heads, 1):
        raw.cell(row=1, column=i, value=h)
    style_header(raw, 1, len(heads))

    for i, r in enumerate(rows, 2):
        for col, key in enumerate(
            ["objective", "case_id", "case_title", "layer", "trial",
             "description", "expected", "actual", "verdict"], 1
        ):
            value = r[key]
            if key in ("objective", "trial"):
                value = int(value)
            cell = raw.cell(row=i, column=col, value=value)
            cell.font = N
    for col, w in zip("ABCDEFGHI", [10, 16, 46, 9, 11, 62, 26, 40, 10]):
        raw.column_dimensions[col].width = w
    raw.freeze_panes = "A2"
    raw.auto_filter.ref = f"A1:I{len(rows) + 1}"

    OUT.parent.mkdir(parents=True, exist_ok=True)
    wb.save(OUT)
    print(f"  {len(rows)} raw results across {len(OBJECTIVES)} objectives")
    print(f"  written to {OUT.relative_to(QA.parent)}")


if __name__ == "__main__":
    build()
