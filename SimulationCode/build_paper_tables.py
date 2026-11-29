"""Build publication-style Excel tables from the locked evaluation results.

The script creates two formatted worksheets:

* ``Table1_MSE_T...`` reports mean out-of-sample MSE for LTS and ten
  comparison methods.
* ``Table2_Paired_t_T...`` reports 1,000 times the paired mean MSE difference
  (comparison minus LTS), with the paired t-statistic in parentheses.

Scientifically compatible results are validated using the 100 evaluation
replications, summary/detail MSE reconciliation, and exact pairing fields.
Missing method/scenario results are reported and represented by blank cells;
they do not prevent the available results from being written.
"""

from __future__ import annotations

import argparse
from dataclasses import dataclass
import math
import os
from pathlib import Path
import re
import sys
from typing import Iterable

import numpy as np
import pandas as pd
from openpyxl import Workbook, load_workbook
from openpyxl.styles import Alignment, Border, Font, Side
from openpyxl.worksheet.worksheet import Worksheet


# ============================ Parameters to modify ============================
T_NEW_LIST = [500,1000]  # Sample lengths displayed in the paper tables.
TRNWIN_LIST = [60, 120]
N_MC = 100
MSE_DIFF_SCALE = 1000.0

TARGET_R2 = 0.05
TARGET_Q = 1.0
TARGET_SIGMA_EPS = 1.0
TARGET_STRIDE = 2
EXPECTED_MC_IDS = list(range(20001, 20101))

METHOD_SPECS = [
    ("LTS", "LTS-Nyström"),
    ("Ensemble UTS", "Ensemble UTS-Nyström"),
    ("UTS", "UTS-Nyström"),
    ("Noise ensemble", "Ensemble Noise"),
    ("Noise", "Noise"),
    ("RFF ensemble", "Ensemble RFF"),
    ("RFF", "RFF"),
    ("RF", "RF"),
    ("CatBoost", "CATB"),
    ("XGBoost", "XGB"),
    ("NN", "NN"),
]

LTS_METHOD = "LTS"
EXPECTED_METHODS = [method for method, _ in METHOD_SPECS]
DISPLAY_NAMES = dict(METHOD_SPECS)

EXPECTED_DGP = "arfirst_kappa_snr"
EXPECTED_RESIDUAL_SAMPLING = "circular_block_bootstrap_block54"
EXPECTED_GLOBAL_MODE = "zscore_fixed_gamma24_sqrt_m"
EXPECTED_SELECTION_STATUS = "pilot_MSE_min"
EXPECTED_PILOT_COUNT = 20

# Numerical tolerances apply only to consistency checks.  Display rounding is
# handled separately and never enters the calculations.
SUMMARY_RTOL = 1e-10
SUMMARY_ATOL = 1e-12


@dataclass(frozen=True)
class EvaluationRecord:
    method: str
    trnwin: int
    t_new: int
    detail_path: Path
    summary_path: Path
    params: pd.DataFrame
    detail: pd.DataFrame
    mse_mean: float
    mse_summary_mean: float

    @property
    def key(self) -> tuple[str, int, int]:
        return self.method, self.trnwin, self.t_new


def _one_value(frame: pd.DataFrame, column: str):
    if len(frame) != 1 or column not in frame.columns:
        raise ValueError(
            f"Parameters must contain one row and column {column!r}."
        )
    value = frame.iloc[0][column]
    if pd.isna(value):
        raise ValueError(f"Parameters column {column!r} is missing a value.")
    return value


def _as_text(value) -> str:
    return str(value).strip()


def _as_float(frame: pd.DataFrame, column: str) -> float:
    value = pd.to_numeric(pd.Series([_one_value(frame, column)]), errors="coerce").iloc[0]
    if pd.isna(value) or not math.isfinite(float(value)):
        raise ValueError(f"Parameters column {column!r} is not finite.")
    return float(value)


def _as_int(frame: pd.DataFrame, column: str) -> int:
    value = _as_float(frame, column)
    rounded = int(round(value))
    if not math.isclose(value, rounded, rel_tol=0.0, abs_tol=1e-12):
        raise ValueError(f"Parameters column {column!r} is not an integer: {value}.")
    return rounded


def _assert_text(frame: pd.DataFrame, column: str, expected: str, source: Path) -> None:
    actual = _as_text(_one_value(frame, column))
    if actual != expected:
        raise ValueError(
            f"Unexpected {column} in {source.name}: {actual!r}; expected {expected!r}."
        )


def _assert_number(
    frame: pd.DataFrame,
    column: str,
    expected: float,
    source: Path,
    tolerance: float = 1e-12,
) -> None:
    actual = _as_float(frame, column)
    if not math.isclose(actual, expected, rel_tol=0.0, abs_tol=tolerance):
        raise ValueError(
            f"Unexpected {column} in {source.name}: {actual}; expected {expected}."
        )


def _read_parameters(path: Path) -> pd.DataFrame:
    try:
        return pd.read_excel(path, sheet_name="Parameters", engine="openpyxl")
    except Exception as exc:  # pragma: no cover - message adds source context
        raise ValueError(f"Cannot read Parameters from {path}: {exc}") from exc


def _validate_parameters(
    params: pd.DataFrame,
    path: Path,
    method: str,
    trnwin: int,
    t_new: int,
) -> None:
    _assert_text(params, "method", method, path)
    _assert_text(params, "phase", "evaluation", path)
    _assert_number(params, "nMC", N_MC, path)
    _assert_number(params, "mc_id_first", EXPECTED_MC_IDS[0], path)
    _assert_number(params, "mc_id_last", EXPECTED_MC_IDS[-1], path)
    _assert_text(params, "selection_status", EXPECTED_SELECTION_STATUS, path)
    _assert_number(params, "nMC_select", EXPECTED_PILOT_COUNT, path)
    _assert_text(params, "dgp_name", EXPECTED_DGP, path)
    _assert_text(params, "residual_sampling", EXPECTED_RESIDUAL_SAMPLING, path)
    _assert_number(params, "q", TARGET_Q, path)
    _assert_number(params, "R2_target", TARGET_R2, path)
    _assert_number(params, "sigma_eps", TARGET_SIGMA_EPS, path)
    _assert_number(params, "T_new", t_new, path)
    _assert_number(params, "trnwin", trnwin, path)
    _assert_number(params, "stride", TARGET_STRIDE, path)

    expected_global_mode = (
        EXPECTED_GLOBAL_MODE if method == LTS_METHOD else "not_applicable"
    )
    _assert_text(params, "global_mode", expected_global_mode, path)


def _validate_detail(
    detail: pd.DataFrame,
    params: pd.DataFrame,
    path: Path,
    method: str,
) -> pd.DataFrame:
    required = {
        "mc",
        "mc_id",
        "seed_mc",
        "input_hash",
        "MSE",
        "method",
        "phase",
        "dgp_name",
        "residual_sampling",
        "global_mode",
    }
    missing = sorted(required.difference(detail.columns))
    if missing:
        raise ValueError(f"{path.name} is missing MC_detail columns: {missing}.")
    if len(detail) != N_MC:
        raise ValueError(f"{path.name} must contain exactly {N_MC} MC rows.")

    out = detail.copy()
    for column in ("mc", "mc_id", "seed_mc"):
        numeric = pd.to_numeric(out[column], errors="coerce")
        if numeric.isna().any() or not np.allclose(
            numeric.to_numpy(dtype=float),
            np.rint(numeric.to_numpy(dtype=float)),
            rtol=0.0,
            atol=1e-12,
        ):
            raise ValueError(f"{path.name} contains invalid integer column {column}.")
        out[column] = np.rint(numeric.to_numpy(dtype=float)).astype(np.int64)

    out["MSE"] = pd.to_numeric(out["MSE"], errors="coerce")
    if out["MSE"].isna().any() or not np.isfinite(out["MSE"].to_numpy()).all():
        raise ValueError(f"{path.name} contains non-finite MSE values.")

    out = out.sort_values(["mc_id", "mc"], kind="mergesort").reset_index(drop=True)
    if out["mc"].tolist() != list(range(1, N_MC + 1)):
        raise ValueError(f"{path.name} must contain local MC indices 1:{N_MC}.")
    if out["mc_id"].tolist() != EXPECTED_MC_IDS:
        raise ValueError(
            f"{path.name} must contain evaluation MC IDs "
            f"{EXPECTED_MC_IDS[0]}:{EXPECTED_MC_IDS[-1]}."
        )

    hashes = out["input_hash"].astype(str).str.strip()
    if hashes.str.fullmatch(r"[0-9a-fA-F]{64}").ne(True).any():
        raise ValueError(f"{path.name} contains an invalid input_hash.")
    out["input_hash"] = hashes

    expected_values = {
        "method": method,
        "phase": "evaluation",
        "dgp_name": EXPECTED_DGP,
        "residual_sampling": EXPECTED_RESIDUAL_SAMPLING,
        "global_mode": (
            EXPECTED_GLOBAL_MODE if method == LTS_METHOD else "not_applicable"
        ),
    }
    for column, expected in expected_values.items():
        actual = set(out[column].astype(str).str.strip())
        if actual != {expected}:
            raise ValueError(
                f"Unexpected {column} values in {path.name}: {sorted(actual)}; "
                f"expected {expected!r}."
            )

    # Keep a second metadata-to-detail check for fields that drive pairing.
    if _as_text(_one_value(params, "method")) != method:
        raise ValueError(f"Method metadata mismatch in {path.name}.")
    return out


def _summary_path(detail_path: Path) -> Path:
    name = detail_path.name
    prefix = "MC_OOS_detail-"
    if not name.startswith(prefix):
        raise ValueError(f"Unexpected evaluation detail filename: {name}.")
    return detail_path.with_name("MC_OOS_summary-" + name[len(prefix) :])


def _read_and_validate_record(
    detail_path: Path,
    params: pd.DataFrame,
    method: str,
    trnwin: int,
    t_new: int,
) -> EvaluationRecord:
    _validate_parameters(params, detail_path, method, trnwin, t_new)

    try:
        raw_detail = pd.read_excel(
            detail_path, sheet_name="MC_detail", engine="openpyxl"
        )
    except Exception as exc:
        raise ValueError(f"Cannot read MC_detail from {detail_path}: {exc}") from exc
    detail = _validate_detail(raw_detail, params, detail_path, method)

    summary_path = _summary_path(detail_path)
    if not summary_path.is_file():
        raise FileNotFoundError(f"Missing matching summary workbook: {summary_path}")
    try:
        summary = pd.read_excel(summary_path, sheet_name="OOS", engine="openpyxl")
    except Exception as exc:
        raise ValueError(f"Cannot read OOS from {summary_path}: {exc}") from exc
    if len(summary) != 1 or "MSE_mean" not in summary.columns:
        raise ValueError(f"{summary_path.name} must contain one OOS row with MSE_mean.")

    mse_mean = float(detail["MSE"].mean())
    mse_summary_mean = float(
        pd.to_numeric(pd.Series([summary.iloc[0]["MSE_mean"]]), errors="coerce").iloc[0]
    )
    if not math.isfinite(mse_summary_mean) or not math.isclose(
        mse_mean,
        mse_summary_mean,
        rel_tol=SUMMARY_RTOL,
        abs_tol=SUMMARY_ATOL,
    ):
        raise ValueError(
            f"MSE summary/detail mismatch for {detail_path.name}: "
            f"detail={mse_mean:.17g}, summary={mse_summary_mean:.17g}."
        )
    if "MSE_std" in summary.columns:
        mse_std = float(detail["MSE"].std(ddof=1))
        reported_std = float(
            pd.to_numeric(
                pd.Series([summary.iloc[0]["MSE_std"]]), errors="coerce"
            ).iloc[0]
        )
        if not math.isfinite(reported_std) or not math.isclose(
            mse_std,
            reported_std,
            rel_tol=SUMMARY_RTOL,
            abs_tol=SUMMARY_ATOL,
        ):
            raise ValueError(
                f"MSE std summary/detail mismatch for {detail_path.name}: "
                f"detail={mse_std:.17g}, summary={reported_std:.17g}."
            )

    return EvaluationRecord(
        method=method,
        trnwin=trnwin,
        t_new=t_new,
        detail_path=detail_path,
        summary_path=summary_path,
        params=params,
        detail=detail,
        mse_mean=mse_mean,
        mse_summary_mean=mse_summary_mean,
    )


def collect_records(
    evaluation_dir: Path,
    trnwin_list: list[int],
    t_new_list: list[int],
) -> tuple[
    dict[tuple[str, int, int], EvaluationRecord],
    list[tuple[str, int, int]],
]:
    if not evaluation_dir.is_dir():
        raise FileNotFoundError(f"Evaluation directory not found: {evaluation_dir}")

    records: dict[tuple[str, int, int], EvaluationRecord] = {}
    for detail_path in sorted(evaluation_dir.glob("MC_OOS_detail-*.xlsx")):
        params = _read_parameters(detail_path)
        if len(params) != 1 or "method" not in params.columns:
            continue
        method = _as_text(_one_value(params, "method"))
        if method not in EXPECTED_METHODS:
            continue
        if "T_new" not in params.columns or "trnwin" not in params.columns:
            continue
        t_new = _as_int(params, "T_new")
        trnwin = _as_int(params, "trnwin")
        if t_new not in t_new_list or trnwin not in trnwin_list:
            continue

        # Files for another R2/q/sigma/stride experiment are not members of
        # this locked table and are ignored rather than treated as duplicates.
        filter_fields = {"R2_target", "q", "sigma_eps", "stride"}
        if not filter_fields.issubset(params.columns):
            raise ValueError(f"Locked metadata is missing from {detail_path.name}.")
        if not (
            math.isclose(_as_float(params, "R2_target"), TARGET_R2, abs_tol=1e-12)
            and math.isclose(_as_float(params, "q"), TARGET_Q, abs_tol=1e-12)
            and math.isclose(
                _as_float(params, "sigma_eps"), TARGET_SIGMA_EPS, abs_tol=1e-12
            )
            and _as_int(params, "stride") == TARGET_STRIDE
        ):
            continue

        record = _read_and_validate_record(
            detail_path, params, method, trnwin, t_new
        )
        if record.key in records:
            previous = records[record.key]
            raise ValueError(
                "Duplicate evaluation result for "
                f"method={method}, Tr={trnwin}, n={t_new}:\n"
                f"  {previous.detail_path}\n  {detail_path}"
            )
        records[record.key] = record

    missing = [
        (method, trnwin, t_new)
        for trnwin in trnwin_list
        for t_new in t_new_list
        for method in EXPECTED_METHODS
        if (method, trnwin, t_new) not in records
    ]
    return records, missing


def validate_pairing(
    records: dict[tuple[str, int, int], EvaluationRecord],
    scenarios: list[tuple[int, int]],
) -> None:
    for trnwin, t_new in scenarios:
        lts_key = (LTS_METHOD, trnwin, t_new)
        if lts_key not in records:
            continue
        lts_record = records[lts_key]
        baseline = lts_record.detail
        for method in EXPECTED_METHODS[1:]:
            comparison_key = (method, trnwin, t_new)
            if comparison_key not in records:
                continue
            comparison = records[comparison_key].detail
            for column in ("mc", "mc_id", "seed_mc", "input_hash"):
                left = baseline[column].reset_index(drop=True)
                right = comparison[column].reset_index(drop=True)
                if not left.equals(right):
                    mismatch = np.flatnonzero(left.to_numpy() != right.to_numpy())
                    first = int(mismatch[0]) if len(mismatch) else -1
                    raise ValueError(
                        f"Pairing mismatch in {column}: LTS vs "
                        f"{DISPLAY_NAMES[method]}, Tr={trnwin}, n={t_new}, "
                        f"row={first + 1}."
                    )


def calculate_tables(
    records: dict[tuple[str, int, int], EvaluationRecord],
    scenarios: list[tuple[int, int]],
) -> tuple[
    dict[str, list[float | None]],
    dict[str, list[tuple[float, float] | None]],
]:
    mse_table: dict[str, list[float | None]] = {}
    paired_table: dict[str, list[tuple[float, float] | None]] = {}

    for method in EXPECTED_METHODS:
        mse_table[method] = [
            records[(method, trnwin, t_new)].mse_mean
            if (method, trnwin, t_new) in records
            else None
            for trnwin, t_new in scenarios
        ]

    for method in EXPECTED_METHODS[1:]:
        cells: list[tuple[float, float] | None] = []
        for trnwin, t_new in scenarios:
            lts_key = (LTS_METHOD, trnwin, t_new)
            comparison_key = (method, trnwin, t_new)
            if lts_key not in records or comparison_key not in records:
                cells.append(None)
                continue
            lts_mse = records[lts_key].detail[
                "MSE"
            ].to_numpy(dtype=float)
            comparison_mse = records[comparison_key].detail[
                "MSE"
            ].to_numpy(dtype=float)
            differences = comparison_mse - lts_mse
            mean_difference = float(differences.mean())
            std_difference = float(differences.std(ddof=1))
            if not math.isfinite(std_difference) or std_difference <= 0.0:
                raise ValueError(
                    f"Paired differences have zero/non-finite variance for "
                    f"{DISPLAY_NAMES[method]}, Tr={trnwin}, n={t_new}."
                )
            t_stat = mean_difference / (std_difference / math.sqrt(N_MC))
            cells.append((mean_difference, float(t_stat)))
        paired_table[method] = cells
    return mse_table, paired_table


FONT_NAME = "Times New Roman"
THIN_BLACK = Side(style="thin", color="000000")
MEDIUM_BLACK = Side(style="medium", color="000000")


def _set_font(
    cell,
    *,
    size: float = 11,
    bold: bool = False,
    italic: bool = False,
) -> None:
    cell.font = Font(
        name=FONT_NAME,
        size=size,
        bold=bold,
        italic=italic,
        color="000000",
    )


def _configure_sheet(ws: Worksheet) -> None:
    ws.sheet_view.showGridLines = False
    ws.sheet_view.zoomScale = 100
    ws.freeze_panes = None
    ws.page_setup.orientation = "landscape"
    ws.page_setup.fitToWidth = 1
    ws.page_setup.fitToHeight = 0
    ws.sheet_properties.pageSetUpPr.fitToPage = True
    ws.page_margins.left = 0.35
    ws.page_margins.right = 0.35
    ws.page_margins.top = 0.5
    ws.page_margins.bottom = 0.5
    ws.column_dimensions["A"].width = 31
    for column in ("B", "C", "D", "E"):
        ws.column_dimensions[column].width = 18


def _scenario_label(trnwin: int, t_new: int) -> str:
    return f"Tᵣ = {trnwin}\nn = {t_new}"


def _write_common_header(
    ws: Worksheet,
    title: str,
    scenarios: list[tuple[int, int]],
    metric_label: str,
) -> None:
    ws.merge_cells("A1:E1")
    ws["A1"] = title
    _set_font(ws["A1"], size=14, bold=True)
    ws["A1"].alignment = Alignment(horizontal="left", vertical="center")
    ws.row_dimensions[1].height = 24

    ws["A3"] = "Method"
    _set_font(ws["A3"], size=12)
    ws["A3"].alignment = Alignment(horizontal="left", vertical="center")
    for index, (trnwin, t_new) in enumerate(scenarios, start=1):
        column = index + 1
        header = ws.cell(row=3, column=column)
        header.value = f"({index})\n{metric_label}"
        _set_font(header, size=12)
        header.alignment = Alignment(
            horizontal="center", vertical="center", wrap_text=True
        )
        scenario_cell = ws.cell(row=4, column=column)
        scenario_cell.value = _scenario_label(trnwin, t_new)
        _set_font(scenario_cell, size=11, italic=True)
        scenario_cell.alignment = Alignment(
            horizontal="center", vertical="center", wrap_text=True
        )

    # Match the reference's compact three-line table: the top rule begins at
    # the numeric columns, followed by one header rule across the whole table.
    for column in range(2, 6):
        ws.cell(row=3, column=column).border = Border(top=MEDIUM_BLACK)
    for column in range(1, 6):
        ws.cell(row=4, column=column).border = Border(bottom=THIN_BLACK)
    ws.row_dimensions[3].height = 37
    ws.row_dimensions[4].height = 37


def _write_table1(
    ws: Worksheet,
    scenarios: list[tuple[int, int]],
    mse_table: dict[str, list[float | None]],
) -> None:
    _configure_sheet(ws)
    _write_common_header(
        ws,
        "Table 1: Monte Carlo simulation results.",
        scenarios,
        "MSE",
    )

    data_start = 5
    column_minima: list[float | None] = []
    for column in range(len(scenarios)):
        available = [
            value
            for method in EXPECTED_METHODS
            if (value := mse_table[method][column]) is not None
        ]
        column_minima.append(min(available) if available else None)
    for row_offset, method in enumerate(EXPECTED_METHODS):
        row = data_start + row_offset
        method_cell = ws.cell(row=row, column=1, value=DISPLAY_NAMES[method])
        _set_font(method_cell, size=11)
        method_cell.alignment = Alignment(horizontal="left", vertical="center")
        for column_offset, value in enumerate(mse_table[method]):
            cell = ws.cell(
                row=row,
                column=2 + column_offset,
                value=float(value) if value is not None else None,
            )
            minimum = column_minima[column_offset]
            is_minimum = value is not None and minimum is not None and math.isclose(
                value, minimum, rel_tol=0.0, abs_tol=1e-15
            )
            _set_font(cell, size=11, bold=is_minimum)
            cell.number_format = "0.00000"
            cell.alignment = Alignment(horizontal="center", vertical="center")
        ws.row_dimensions[row].height = 21

    data_end = data_start + len(EXPECTED_METHODS) - 1
    for column in range(1, 6):
        current = ws.cell(row=data_end, column=column)
        current.border = Border(bottom=MEDIUM_BLACK)

    note_row = data_end + 2
    ws.merge_cells(start_row=note_row, start_column=1, end_row=note_row + 1, end_column=5)
    note = ws.cell(row=note_row, column=1)
    first_n, second_n = [t_new for _, t_new in scenarios[:2]]
    first_tr, second_tr = scenarios[0][0], scenarios[2][0]
    note.value = (
        "Notes: Entries report the average out-of-sample MSE over 100 Monte "
        "Carlo replications. The four simulation configurations are formed by "
        f"all combinations of Tᵣ ∈ {{{first_tr}, {second_tr}}} and "
        f"n ∈ {{{first_n}, {second_n}}}. The lowest MSE in each column is "
        "shown in bold. RF, CATB, XGB, and NN denote random forest, CatBoost, "
        "XGBoost, and neural network, respectively. Blank cells indicate "
        "unavailable evaluation results."
    )
    _set_font(note, size=10)
    note.alignment = Alignment(horizontal="left", vertical="top", wrap_text=True)
    ws.row_dimensions[note_row].height = 46
    ws.print_area = f"A1:E{note_row + 1}"


def _write_table2(
    ws: Worksheet,
    scenarios: list[tuple[int, int]],
    paired_table: dict[str, list[tuple[float, float] | None]],
) -> None:
    _configure_sheet(ws)
    _write_common_header(
        ws,
        "Table 2: Paired t-tests of MSE differences relative to LTS-Nyström.",
        scenarios,
        "MSE diff.",
    )

    data_start = 5
    comparison_methods = EXPECTED_METHODS[1:]
    for row_offset, method in enumerate(comparison_methods):
        row = data_start + row_offset
        method_cell = ws.cell(row=row, column=1, value=DISPLAY_NAMES[method])
        _set_font(method_cell, size=11)
        method_cell.alignment = Alignment(horizontal="left", vertical="center")
        for column_offset, result in enumerate(paired_table[method]):
            cell = ws.cell(row=row, column=2 + column_offset)
            if result is not None:
                mean_difference, t_stat = result
                cell.value = (
                    f"{MSE_DIFF_SCALE * mean_difference:.3f}\n"
                    f"({t_stat:.2f})"
                )
            _set_font(cell, size=11)
            cell.alignment = Alignment(
                horizontal="center", vertical="center", wrap_text=True
            )
        ws.row_dimensions[row].height = 34

    data_end = data_start + len(comparison_methods) - 1
    for column in range(1, 6):
        ws.cell(row=data_end, column=column).border = Border(bottom=MEDIUM_BLACK)

    note_row = data_end + 2
    ws.merge_cells(start_row=note_row, start_column=1, end_row=note_row + 2, end_column=5)
    note = ws.cell(row=note_row, column=1)
    note.value = (
        "Notes: Each entry reports 10³ times the sample mean of the paired "
        "replication-level MSE differential, with the paired t-statistic in "
        "parentheses. The differential is defined as the comparison method's "
        "MSE minus the MSE of LTS-Nyström, so positive values favor "
        "LTS-Nyström. Statistics use 100 paired Monte Carlo replications and "
        "the unrounded replication-level MSE values. Blank cells indicate "
        "unavailable evaluation results."
    )
    _set_font(note, size=10)
    note.alignment = Alignment(horizontal="left", vertical="top", wrap_text=True)
    ws.row_dimensions[note_row].height = 58
    ws.print_area = f"A1:E{note_row + 2}"


def _tnew_token(scenarios: list[tuple[int, int]]) -> str:
    values: list[int] = []
    for _, t_new in scenarios:
        if t_new not in values:
            values.append(t_new)
    return "Tnew-" + "-".join(str(value) for value in values)


def _sheet_names(scenarios: list[tuple[int, int]]) -> tuple[str, str]:
    suffix = _tnew_token(scenarios).replace("Tnew-", "T")
    names = (f"Table1_MSE_{suffix}", f"Table2_Paired_t_{suffix}")
    if any(len(name) > 31 for name in names):
        raise ValueError(f"Generated worksheet name exceeds 31 characters: {names}")
    return names


def write_workbook(
    output_path: Path,
    scenarios: list[tuple[int, int]],
    mse_table: dict[str, list[float | None]],
    paired_table: dict[str, list[tuple[float, float] | None]],
) -> None:
    output_path.parent.mkdir(parents=True, exist_ok=True)
    workbook = Workbook()
    workbook.remove(workbook.active)
    tnew_token = _tnew_token(scenarios)
    workbook.properties.title = (
        f"Monte Carlo simulation and paired MSE tables ({tnew_token})"
    )
    workbook.properties.subject = "LTS versus ten comparison methods"
    workbook.properties.creator = "group4_arfirst_s04"

    table1_name, table2_name = _sheet_names(scenarios)
    table1 = workbook.create_sheet(table1_name)
    table2 = workbook.create_sheet(table2_name)
    _write_table1(table1, scenarios, mse_table)
    _write_table2(table2, scenarios, paired_table)

    temporary_path = output_path.with_name(
        f".{output_path.stem}.tmp{output_path.suffix}"
    )
    try:
        workbook.save(temporary_path)
        os.replace(temporary_path, output_path)
    finally:
        if temporary_path.exists():
            temporary_path.unlink()


def validate_written_workbook(
    output_path: Path,
    scenarios: list[tuple[int, int]],
    mse_table: dict[str, list[float | None]],
    paired_table: dict[str, list[tuple[float, float] | None]],
) -> None:
    workbook = load_workbook(output_path, data_only=False)
    table1_name, table2_name = _sheet_names(scenarios)
    if workbook.sheetnames != [table1_name, table2_name]:
        raise AssertionError(f"Unexpected worksheets: {workbook.sheetnames}")

    table1 = workbook[table1_name]
    for row_offset, method in enumerate(EXPECTED_METHODS):
        row = 5 + row_offset
        if table1.cell(row=row, column=1).value != DISPLAY_NAMES[method]:
            raise AssertionError(f"Table 1 method order mismatch at row {row}.")
        for column_offset, expected in enumerate(mse_table[method]):
            cell = table1.cell(row=row, column=2 + column_offset)
            if expected is None:
                if cell.value is not None:
                    raise AssertionError(
                        f"Table 1 missing cell is not blank for {method}, "
                        f"column {column_offset + 1}."
                    )
                continue
            if not math.isclose(
                float(cell.value), expected, rel_tol=0.0, abs_tol=1e-15
            ):
                raise AssertionError(
                    f"Table 1 value mismatch for {method}, column {column_offset + 1}."
                )
            if cell.number_format != "0.00000":
                raise AssertionError("Table 1 MSE precision is not five decimals.")

    table2 = workbook[table2_name]
    display_pattern = re.compile(r"^-?\d+\.\d{3}\n\(-?\d+\.\d{2}\)$")
    for row_offset, method in enumerate(EXPECTED_METHODS[1:]):
        row = 5 + row_offset
        if table2.cell(row=row, column=1).value != DISPLAY_NAMES[method]:
            raise AssertionError(f"Table 2 method order mismatch at row {row}.")
        for column_offset, result in enumerate(paired_table[method]):
            cell = table2.cell(row=row, column=2 + column_offset)
            if result is None:
                if cell.value is not None:
                    raise AssertionError(
                        f"Table 2 missing cell is not blank for {method}, "
                        f"column {column_offset + 1}."
                    )
                continue
            mean_difference, t_stat = result
            expected = (
                f"{MSE_DIFF_SCALE * mean_difference:.3f}\n"
                f"({t_stat:.2f})"
            )
            if cell.value != expected or not display_pattern.fullmatch(str(cell.value)):
                raise AssertionError(
                    f"Table 2 display mismatch for {method}, column {column_offset + 1}."
                )

    # Check bolding against unrounded minima rather than displayed values.
    for column_offset in range(len(scenarios)):
        values = [mse_table[method][column_offset] for method in EXPECTED_METHODS]
        available = [value for value in values if value is not None]
        minimum = min(available) if available else None
        for row_offset, value in enumerate(values):
            cell = table1.cell(row=5 + row_offset, column=2 + column_offset)
            expected_bold = (
                value is not None
                and minimum is not None
                and math.isclose(value, minimum, rel_tol=0.0, abs_tol=1e-15)
            )
            if bool(cell.font.bold) != expected_bold:
                raise AssertionError(
                    f"Incorrect minimum bolding in Table 1 column {column_offset + 1}."
                )

    # Header labels provide a final guard against accidental scenario reordering.
    for column_offset, (trnwin, t_new) in enumerate(scenarios):
        expected_label = _scenario_label(trnwin, t_new)
        for sheet in (table1, table2):
            if sheet.cell(row=4, column=2 + column_offset).value != expected_label:
                raise AssertionError("Scenario header order mismatch.")


def _two_distinct_positive(values: Iterable[int], label: str) -> list[int]:
    result = [int(value) for value in values]
    if len(result) != 2 or len(set(result)) != 2 or any(value <= 0 for value in result):
        raise argparse.ArgumentTypeError(
            f"{label} requires exactly two distinct positive integers."
        )
    return result


def parse_args() -> argparse.Namespace:
    root = Path(__file__).resolve().parent
    default_result_root = root / "results_group4_arfirst_s04"
    parser = argparse.ArgumentParser(
        description="Build publication-style Excel MSE and paired-t tables."
    )
    parser.add_argument(
        "--result-root",
        type=Path,
        default=default_result_root,
        help="Result directory containing the evaluation subdirectory.",
    )
    parser.add_argument(
        "--t-new",
        nargs=2,
        type=int,
        default=T_NEW_LIST,
        metavar=("N1", "N2"),
        help="Two T_new sample lengths in display order.",
    )
    parser.add_argument(
        "--trnwin",
        nargs=2,
        type=int,
        default=TRNWIN_LIST,
        metavar=("TR1", "TR2"),
        help="Two training-window lengths in display order.",
    )
    parser.add_argument(
        "--output",
        type=Path,
        default=None,
        help=(
            "Output xlsx path (default includes the selected T_new values: "
            "RESULT_ROOT/paper_tables_LTS_vs_all_Tnew-N1-N2.xlsx)."
        ),
    )
    args = parser.parse_args()
    try:
        args.t_new = _two_distinct_positive(args.t_new, "--t-new")
        args.trnwin = _two_distinct_positive(args.trnwin, "--trnwin")
    except argparse.ArgumentTypeError as exc:
        parser.error(str(exc))
    args.result_root = args.result_root.expanduser().resolve()
    if args.output is None:
        tnew_label = "-".join(str(value) for value in args.t_new)
        args.output = (
            args.result_root
            / f"paper_tables_LTS_vs_all_Tnew-{tnew_label}.xlsx"
        )
    else:
        args.output = args.output.expanduser().resolve()
    return args


def main() -> None:
    args = parse_args()
    scenarios = [
        (trnwin, t_new) for trnwin in args.trnwin for t_new in args.t_new
    ]
    evaluation_dir = args.result_root / "evaluation"
    records, missing = collect_records(evaluation_dir, args.trnwin, args.t_new)
    validate_pairing(records, scenarios)
    mse_table, paired_table = calculate_tables(records, scenarios)
    write_workbook(args.output, scenarios, mse_table, paired_table)
    validate_written_workbook(args.output, scenarios, mse_table, paired_table)

    print(f"Validated {len(records)} available method/scenario records.")
    if missing:
        print(f"Missing {len(missing)} method/scenario result(s); cells left blank:")
        for method, trnwin, t_new in missing:
            print(f"  - {DISPLAY_NAMES[method]}: Tr={trnwin}, n={t_new}")
    else:
        print("Missing method/scenario results: 0 (complete grid).")
    mse_count = sum(
        value is not None for values in mse_table.values() for value in values
    )
    paired_count = sum(
        value is not None for values in paired_table.values() for value in values
    )
    print(
        f"Table 1 contains {mse_count} available MSE means and "
        f"{len(EXPECTED_METHODS) * len(scenarios) - mse_count} blank cell(s); "
        f"Table 2 contains {paired_count} available paired comparisons and "
        f"{(len(EXPECTED_METHODS) - 1) * len(scenarios) - paired_count} "
        "blank cell(s)."
    )
    print(f"Saved workbook: {args.output}")


if __name__ == "__main__":
    try:
        main()
    except RuntimeError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        raise SystemExit(2) from None
