"""Rank the available methods using the available evaluation results.

No hyperparameter is selected here. Grid methods must already contain the
single configuration selected by the pilot. A scenario does not need
all 11 methods to be present: every available, valid method is ranked.
"""
from __future__ import annotations

from pathlib import Path
import math
import pandas as pd

ROOT = Path(__file__).resolve().parent
RESULT_ROOT = ROOT / "results_group4_arfirst_s04"
EVALUATION = RESULT_ROOT / "evaluation"
EXPECTED_METHODS = [
    "LTS",
    "UTS",
    "Ensemble UTS",
    "RFF",
    "RFF ensemble",
    "Noise",
    "Noise ensemble",
    "RF",
    "NN",
    "XGBoost",
    "CatBoost",
]
METRICS = [
    "MSE_mean", "MSE_std", "R2_mean", "R2_std",
    "R2_step2_mean", "R2_step2_std", "SR_mean", "SR_std",
    "SR_sqrt_mean", "SR_sqrt_std",
]
DETAIL_TO_SUMMARY = {
    "MSE": ("MSE_mean", "MSE_std"),
    "R2": ("R2_mean", "R2_std"),
    "R2_step2": ("R2_step2_mean", "R2_step2_std"),
    "SR": ("SR_mean", "SR_std"),
}
GRID_METHODS = {
    "LTS", "UTS", "Ensemble UTS",
    "RFF", "RFF ensemble", "Noise", "Noise ensemble",
}
ML_PILOT_FIELDS = {
    "RF": "model_minLeafSize",
    "NN": "model_hidden_layers",
    "XGBoost": "model_max_depth",
    "CatBoost": "model_depth",
}


def one_value(frame: pd.DataFrame, name: str):
    if name not in frame.columns or len(frame) != 1:
        raise ValueError(f"Parameters must have one row and column {name}")
    return frame.iloc[0][name]


def scalar(value):
    return value.item() if hasattr(value, "item") else value


def read_record(path: Path) -> dict:
    params = pd.read_excel(path, sheet_name="Parameters")
    method = str(one_value(params, "method"))
    phase = str(one_value(params, "phase"))
    if method not in EXPECTED_METHODS or phase != "evaluation":
        raise ValueError(f"Unexpected method/phase in {path.name}: {method}/{phase}")
    if str(one_value(params, "dgp_name")) != "arfirst_kappa_snr":
        raise ValueError(f"Unexpected DGP in {path.name}")
    if str(one_value(params, "residual_sampling")) != "circular_block_bootstrap_block54":
        raise ValueError(f"Unexpected residual sampling in {path.name}")
    global_mode = str(one_value(params, "global_mode"))
    expected_mode = "zscore_fixed_gamma24_sqrt_m" if method == "LTS" else "not_applicable"
    if global_mode != expected_mode:
        raise ValueError(f"Unexpected LTS selector mode in {path.name}: {global_mode}")

    oos = pd.read_excel(path, sheet_name="OOS")
    if len(oos) != 1:
        raise ValueError(f"Evaluation OOS must contain one fixed configuration: {path.name}")
    missing = [c for c in METRICS if c not in oos.columns]
    if missing:
        raise ValueError(f"Missing metrics {missing}: {path.name}")

    detail_path = path.with_name(path.name.replace("MC_OOS_summary-", "MC_OOS_detail-"))
    if not detail_path.is_file():
        raise FileNotFoundError(f"Missing detail workbook: {detail_path.name}")
    detail = pd.read_excel(detail_path, sheet_name="MC_detail")
    required = {
        "mc", "mc_id", "seed_mc", "input_hash", "MSE", "R2", "R2_step2", "SR",
        "dgp_name", "residual_sampling", "global_mode",
    }
    if not required.issubset(detail.columns):
        raise ValueError(f"Invalid detail columns: {detail_path.name}")
    n_mc = int(one_value(params, "nMC"))
    if n_mc < 2 or len(detail) != n_mc or detail["mc"].tolist() != list(range(1, n_mc + 1)):
        raise ValueError(f"Detail MC count disagrees with Parameters: {detail_path.name}")
    if detail["mc_id"].nunique() != n_mc or (
        detail["mc_id"].iloc[0], detail["mc_id"].iloc[-1]
    ) != (int(one_value(params, "mc_id_first")), int(one_value(params, "mc_id_last"))):
        raise ValueError(f"Detail MC IDs disagree with Parameters: {detail_path.name}")
    if detail["input_hash"].astype(str).str.len().ne(64).any():
        raise ValueError(f"Invalid input hash: {detail_path.name}")
    expected_detail_values = {
        "dgp_name": "arfirst_kappa_snr",
        "residual_sampling": "circular_block_bootstrap_block54",
        "global_mode": expected_mode,
    }
    for column, expected in expected_detail_values.items():
        if set(detail[column].astype(str)) != {expected}:
            raise ValueError(f"Unexpected {column} in {detail_path.name}")
    for detail_name, (mean_name, std_name) in DETAIL_TO_SUMMARY.items():
        values = pd.to_numeric(detail[detail_name], errors="coerce")
        if values.isna().any():
            raise ValueError(f"Non-finite {detail_name} detail: {detail_path.name}")
        calculated = (float(values.mean()), float(values.std(ddof=1)))
        reported = (float(oos.iloc[0][mean_name]), float(oos.iloc[0][std_name]))
        for label, actual, expected in zip((mean_name, std_name), calculated, reported):
            if not math.isclose(actual, expected, rel_tol=1e-10, abs_tol=1e-12):
                raise ValueError(
                    f"Summary/detail {label} mismatch in {path.name}: "
                    f"calculated={actual:.17g}, reported={expected:.17g}"
                )
    sr_mean = float(oos.iloc[0]["SR_mean"])
    sr_std = float(oos.iloc[0]["SR_std"])
    if not math.isclose(float(oos.iloc[0]["SR_sqrt_mean"]), sr_mean * math.sqrt(12), rel_tol=1e-10, abs_tol=1e-12):
        raise ValueError(f"Invalid annualized SR mean: {path.name}")
    if not math.isclose(float(oos.iloc[0]["SR_sqrt_std"]), sr_std * math.sqrt(12), rel_tol=1e-10, abs_tol=1e-12):
        raise ValueError(f"Invalid annualized SR std: {path.name}")

    selection_status = str(one_value(params, "selection_status"))
    if selection_status != "pilot_MSE_min":
        raise ValueError(f"Method was not selected by pilot MSE: {path.name}")
    if method in GRID_METHODS:
        if not {"P", "lambda"}.issubset(detail.columns):
            raise ValueError(f"Grid detail lacks P/lambda: {detail_path.name}")
        selected_cells = detail[["P", "lambda"]].drop_duplicates()
        if len(selected_cells) != 1:
            raise ValueError(f"Evaluation detail contains multiple configurations: {detail_path.name}")
        selected = selected_cells.iloc[0]
        if int(selected["P"]) != int(one_value(params, "selected_P")) or not math.isclose(
            float(selected["lambda"]), float(one_value(params, "selected_lambda")),
            rel_tol=1e-12, abs_tol=0.0,
        ):
            raise ValueError(f"Detail configuration differs from pilot lock: {detail_path.name}")
    elif method in ML_PILOT_FIELDS:
        model_field = ML_PILOT_FIELDS[method]
        if model_field not in params.columns or model_field not in detail.columns:
            raise ValueError(
                f"Pilot-selected {method} parameter {model_field} is missing: {path.name}"
            )
        expected_value = str(one_value(params, model_field))
        detail_values = set(detail[model_field].astype(str))
        if detail_values != {expected_value}:
            raise ValueError(
                f"{method} detail does not keep the pilot-selected {model_field}: "
                f"{detail_path.name}"
            )
    else:
        raise ValueError(f"Unsupported method in pilot audit: {method}")

    row = {
        "method": method,
        "dgp_name": str(one_value(params, "dgp_name")),
        "global_mode": global_mode,
        "q": float(one_value(params, "q")),
        "R2_target": float(one_value(params, "R2_target")),
        "sigma_eps": float(one_value(params, "sigma_eps")),
        "T_new": int(one_value(params, "T_new")),
        "trnwin": int(one_value(params, "trnwin")),
        "stride": int(one_value(params, "stride")),
        "selection_status": selection_status,
        "nMC_select": int(one_value(params, "nMC_select")),
        "selected_P": scalar(one_value(params, "selected_P")),
        "selected_lambda": scalar(one_value(params, "selected_lambda")),
        "pilot_MSE_mean": scalar(one_value(params, "pilot_MSE_mean")),
        "source_summary": path.name,
        "source_detail": detail_path.name,
    }
    for metric in METRICS:
        row[metric] = float(oos.iloc[0][metric])
    ignored = {"method", "trnwin", *METRICS}
    model_params = []
    for column, value in oos.iloc[0].items():
        if column not in ignored and not pd.isna(value):
            model_params.append(f"{column}={value}")
    row["model_parameters"] = ", ".join(model_params)
    return {"row": row, "detail": detail, "params": params}


def display_frame(frame: pd.DataFrame) -> pd.DataFrame:
    out = frame.copy()
    numeric = out.select_dtypes(include="number").columns
    out[numeric] = out[numeric].round(8)
    return out


def write_workbook(frame: pd.DataFrame, audit: pd.DataFrame, path: Path) -> None:
    with pd.ExcelWriter(path, engine="openpyxl") as writer:
        display_frame(frame).to_excel(writer, sheet_name="Display_8dp", index=False)
        frame.to_excel(writer, sheet_name="full_precision", index=False)
        audit.to_excel(writer, sheet_name="selection_audit", index=False)
        ws = writer.sheets["Display_8dp"]
        ws.freeze_panes = "A2"
        for row in ws.iter_rows(min_row=2):
            for cell in row:
                if isinstance(cell.value, float):
                    cell.number_format = "0.00000000"


def matches_scenario(row: dict, trnwin: int, r2: float, t_new: int, q: float = 1, sigma: float = 1, stride: int = 2) -> bool:
    """Return whether one record belongs to one evaluation scenario."""
    return (
        math.isclose(float(row["R2_target"]), r2, rel_tol=0.0, abs_tol=1e-12)
        and int(row["T_new"]) == t_new
        and int(row["trnwin"]) == trnwin
        and math.isclose(float(row["q"]), q, rel_tol=0.0, abs_tol=1e-12)
        and math.isclose(float(row["sigma_eps"]), sigma, rel_tol=0.0, abs_tol=1e-12)
        and int(row["stride"]) == stride
        and row["dgp_name"] == "arfirst_kappa_snr"
    )


def rank_available_methods(
    records: list[dict], trnwin: int, r2: float, t_new: int, q: float = 1, sigma: float = 1, stride: int = 2
):
    """Validate and rank all methods currently available for one scenario."""
    selected = [
        record
        for record in records
        if matches_scenario(record["row"], trnwin, r2, t_new, q, sigma, stride)
    ]
    if not selected:
        return None, EXPECTED_METHODS.copy()

    methods = [record["row"]["method"] for record in selected]
    duplicates = sorted({method for method in methods if methods.count(method) > 1})
    if duplicates:
        raise ValueError(
            f"Duplicate method summaries for trnwin={trnwin}, "
            f"R2={r2}, T={t_new}: {duplicates}"
        )

    # Every participating method must have seen byte-identical X/y for each MC.
    baseline = selected[0]["detail"].sort_values("mc_id").reset_index(drop=True)
    for record in selected[1:]:
        detail = record["detail"].sort_values("mc_id").reset_index(drop=True)
        if not baseline["mc_id"].equals(detail["mc_id"]):
            raise ValueError(
                f"MC ID mismatch for {record['row']['method']}, "
                f"trnwin={trnwin}, R2={r2}, T={t_new}"
            )
        if not baseline["seed_mc"].equals(detail["seed_mc"]):
            raise ValueError(
                f"Data seed mismatch for {record['row']['method']}, "
                f"trnwin={trnwin}, R2={r2}, T={t_new}"
            )
        if not baseline["input_hash"].astype(str).equals(detail["input_hash"].astype(str)):
            raise ValueError(
                f"Input hash mismatch for {record['row']['method']}, "
                f"trnwin={trnwin}, R2={r2}, T={t_new}"
            )

    scenario = pd.DataFrame([record["row"] for record in selected])
    scenario = scenario.sort_values(["MSE_mean", "method"], kind="mergesort").reset_index(drop=True)
    scenario.insert(0, "rank_MSE", range(1, len(scenario) + 1))
    missing = [method for method in EXPECTED_METHODS if method not in methods]
    return scenario, missing


def main() -> None:
    files = sorted(EVALUATION.glob("MC_OOS_summary-*.xlsx"))
    if not files:
        raise FileNotFoundError(f"No evaluation summaries found in {EVALUATION}")
    records = [read_record(path) for path in files]

    scenarios = sorted({
        tuple(record["row"][key] for key in
              ("trnwin", "R2_target", "T_new", "q", "sigma_eps", "stride"))
        for record in records
    })

    full_frames = []
    audit_frames = []
    for trnwin, r2, t_new, q, sigma, stride in scenarios:
        scenario, missing = rank_available_methods(records, trnwin, r2, t_new, q, sigma, stride)
        if scenario is None:
            print(
                f"Skipped trnwin={trnwin}, R2={r2:g}, T_new={t_new}: "
                "no valid method results found"
            )
            continue

        full_frames.append(scenario)
        audit = scenario[
            [
                "method", "dgp_name", "global_mode", "q", "R2_target",
                "T_new", "trnwin", "stride", "selection_status", "nMC_select",
                "selected_P", "selected_lambda", "pilot_MSE_mean",
                "model_parameters", "source_summary",
            ]
        ].copy()
        audit_frames.append(audit)
        output = RESULT_ROOT / (
            f"method_summary_all_methods_trnwin-{trnwin}_Tnew-{t_new}_q-{q:g}_"
            f"R2-{r2:g}_stride-{stride}"
            + ("" if sigma == 1 else f"_sigma-{sigma:g}") + ".xlsx"
        )
        write_workbook(scenario, audit, output)
        print(
            f"Saved {output.name}: ranked {len(scenario)} available method(s); "
            f"missing {len(missing)} method(s)"
        )
        if missing:
            print("  Missing (not ranked): " + ", ".join(missing))

    if not full_frames:
        raise RuntimeError("No valid method results found")

    combined = pd.concat(full_frames, ignore_index=True)
    combined_audit = pd.concat(audit_frames, ignore_index=True)
    combined_path = RESULT_ROOT / "method_summary_all_methods.xlsx"
    write_workbook(combined, combined_audit, combined_path)
    print(f"Saved {combined_path}")


if __name__ == "__main__":
    main()
