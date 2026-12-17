"""Summarize finger choices without conflating behavior and model inclusion.

Availability flags describe nonmissing values, not a new signal-quality check.
The three analytical samples reproduce the main_stats_*_v3.R preprocessing.
Counting within each sample additionally requires a recognized finger response.
Samples overlap and must not be added together. No function writes files.
"""

from pathlib import Path

import numpy as np
import pandas as pd


FINGERS = {0: "index", 1: "middle", 2: "ring"}
SAMPLES = ("all_responses", "fdi_analysis", "fds_analysis", "rt_analysis")
COUNT_COLUMNS = [f"n_{finger}" for finger in FINGERS.values()]
PERCENT_COLUMNS = [f"%_{finger}" for finger in FINGERS.values()]
REQUIRED_COLUMNS = [
    "volunteer", "block_info", "type_block", "trial", "trial_in_block",
    "stochastic_chain", "volunteer_choice", "context", "last_random_was_error",
    "MEPpp_FDI_µV", "MEPpp_FDS_µV", "response_time_ms",
]


def read_counting_trials(path):
    """Read the corrected CSV, keeping context '00' as text, then add flags."""
    source = pd.read_csv(
        Path(path).expanduser(),
        dtype={"volunteer": "string", "context": "string"},
    )
    return prepare_counting_trials(source)


def prepare_counting_trials(source):
    """Return a copy with availability and analytical-sample membership flags.

    has_response: choice is 0, 1 or 2.
    has_fdi / has_fds / has_rt: the respective measurement is nonmissing.
    has_context / has_error_history: the respective label is nonmissing.
    in_*_analysis: the corresponding R preprocessing retains the trial.
    No predictability classification is needed for these counting tables.
    """
    missing = set(REQUIRED_COLUMNS) - set(source.columns)
    if missing:
        raise ValueError(f"Missing columns: {sorted(missing)}")

    trials = source.copy()
    for column in ("volunteer", "context", "type_block"):
        trials[column] = trials[column].astype("string").str.strip().replace("", pd.NA)
    for column in ("block_info", "trial", "trial_in_block", "stochastic_chain",
                   "volunteer_choice", "last_random_was_error",
                   "MEPpp_FDI_µV", "MEPpp_FDS_µV", "response_time_ms"):
        trials[column] = pd.to_numeric(trials[column], errors="raise")

    if trials[["volunteer", "block_info", "trial"]].isna().any().any():
        raise ValueError("Every trial must have a participant, block and trial ID.")
    if trials["volunteer"].eq("All").any():
        raise ValueError("The participant label 'All' is reserved for pooled rows.")
    if trials.duplicated(["volunteer", "trial"]).any():
        raise ValueError("Duplicate volunteer + trial identifiers.")
    if not trials["block_info"].isin(range(1, 7)).all():
        raise ValueError("Expected experimental blocks 1 through 6.")
    if not trials["stochastic_chain"].isin(FINGERS).all():
        raise ValueError("stochastic_chain must contain only 0, 1 or 2.")
    if not trials["context"].dropna().isin(["1", "10", "2", "20", "00"]).all():
        raise ValueError("Unexpected context code in the corrected CSV.")
    if not trials["last_random_was_error"].dropna().isin([0, 1]).all():
        raise ValueError("Error labels must be 0, 1 or missing.")

    trials = trials.sort_values(
        ["volunteer", "block_info", "trial"], kind="stable"
    ).reset_index(drop=True)
    trials["block_info"] = trials["block_info"].astype("Int64")
    trials["trial"] = trials["trial"].astype("Int64")

    trials["has_response"] = trials["volunteer_choice"].isin(FINGERS)
    trials["has_fdi"] = trials["MEPpp_FDI_µV"].notna()
    trials["has_fds"] = trials["MEPpp_FDS_µV"].notna()
    trials["has_rt"] = trials["response_time_ms"].notna()
    trials["has_context"] = trials["context"].notna()
    trials["has_error_history"] = trials["last_random_was_error"].notna()
    trials["Error_Prev"] = trials["last_random_was_error"].map(
        {0: "Success", 1: "Failure"}
    ).astype("string")

    # Reproduce the shared drop_na() selection in the three R scripts.
    # Do not require the other outcomes, or volunteer_choice, for model membership.
    model_columns = [
        "volunteer", "trial", "block_info", "context",
        "last_random_was_error", "trial_in_block",
    ]
    trials["in_model_blocks"] = (
        trials["type_block"].eq("Pulse").fillna(False)
        & trials["block_info"].isin([2, 4, 6])
    )
    common = trials["in_model_blocks"] & trials[model_columns].notna().all(axis=1)
    trials["in_all_responses"] = trials["has_response"]
    trials["in_fdi_analysis"] = common & trials["has_fdi"]
    trials["in_fds_analysis"] = common & trials["has_fds"]
    trials["in_rt_analysis"] = (
        common & trials["has_rt"] & trials["response_time_ms"].gt(0).fillna(False)
    )
    return trials


def _summarize_responses(trials, included, group_columns):
    """Aggregate counts first, so pooled percentages use trial denominators."""
    work = trials[group_columns].copy()
    work["n_eligible"] = 1
    work["n_included"] = included.astype("int64")
    for code, finger in FINGERS.items():
        work[f"n_{finger}"] = (
            included & trials["volunteer_choice"].eq(code).fillna(False)
        ).astype("int64")

    counts = ["n_eligible", "n_included"] + COUNT_COLUMNS
    # Keep block-start trials in explicit missing-context/error groups.
    summary = work.groupby(
        group_columns, dropna=False, observed=True, sort=True
    )[counts].sum().reset_index()
    summary["n_excluded"] = summary["n_eligible"] - summary["n_included"]
    denominator = summary["n_included"].replace(0, np.nan)
    for finger in FINGERS.values():
        summary[f"%_{finger}"] = 100 * summary[f"n_{finger}"] / denominator
    return summary


def build_response_tables(trials):
    """Return general and condition-level summaries, including 'All' rows.

    General: one row per participant/block, using every recognized response.
    By condition: one row per participant/block/context/error/sample.

    n_eligible counts trials BEFORE sample exclusions in each group. For
    all_responses, the domain is blocks 1..6; for analytical samples, it is
    Pulse blocks 2, 4 and 6. n_included counts recognized responses surviving
    that sample's filters; n_excluded = n_eligible - n_included.
    Percentages use n_included, and remain missing when it is zero.
    'All' rows pool trials across participants, rather than averaging percentages.
    """
    general_parts = []
    for keys in (["volunteer", "block_info"], ["block_info"]):
        part = _summarize_responses(trials, trials["has_response"], keys)
        if "volunteer" not in keys:
            part["volunteer"] = "All"
        general_parts.append(part)
    general = pd.concat(general_parts, ignore_index=True).rename(
        columns={"n_included": "n_trials"}
    )
    general = general[
        ["volunteer", "block_info", "n_trials"] + COUNT_COLUMNS + PERCENT_COLUMNS
    ]

    condition_keys = ["block_info", "context", "Error_Prev"]
    condition_parts = []
    for sample in SAMPLES:
        # Eligibility concerns the block domain, not whether the model's labels
        # or outcome are present. This keeps excluded trials visible in the table.
        eligible = trials if sample == "all_responses" else trials.loc[
            trials["in_model_blocks"]
        ]
        included = eligible[f"in_{sample}"] & eligible["has_response"]
        for keys in (["volunteer"] + condition_keys, condition_keys):
            part = _summarize_responses(eligible, included, keys)
            if "volunteer" not in keys:
                part["volunteer"] = "All"
            part["sample"] = sample
            condition_parts.append(part)
    by_condition = pd.concat(condition_parts, ignore_index=True)
    by_condition = by_condition[
        ["volunteer"] + condition_keys + ["sample", "n_eligible", "n_included",
                                          "n_excluded"]
        + COUNT_COLUMNS + PERCENT_COLUMNS
    ]
    return general, by_condition


def audit_error_history(trials):
    """Independently rebuild the current-inclusive error history in each block.

    This audit uses all events, before exclusions for any counting sample.
    An unrecognized/missing response at a new transition yields unknown history
    until the next classifiable transition; it never carries an older result.
    """
    check = trials.sort_values(
        ["volunteer", "block_info", "trial"], kind="stable"
    ).reset_index(drop=True).copy()
    group_keys = [check["volunteer"], check["block_info"]]
    check["previous_event"] = check.groupby(
        ["volunteer", "block_info"], sort=False
    )["stochastic_chain"].shift(1)
    transition = (
        check["previous_event"].eq(1) & check["stochastic_chain"].isin([0, 2])
    ).fillna(False)
    check["source_trial"] = check["trial"].where(transition).groupby(
        group_keys, sort=False
    ).ffill().astype("Int64")
    transition_error = check["volunteer_choice"].ne(
        check["stochastic_chain"]
    ).astype("Int64").where(transition & check["has_response"])
    episode = transition.astype("int64").groupby(group_keys, sort=False).cumsum()
    check["expected_error"] = transition_error.groupby(
        group_keys + [episode], sort=False
    ).transform("first").astype("Int64")
    check["recorded_error"] = check["last_random_was_error"].astype("Int64")
    check["mismatch"] = (
        check["recorded_error"].isna().ne(check["expected_error"].isna())
        | check["recorded_error"].ne(check["expected_error"]).fillna(False)
    )
    return check[
        ["volunteer", "block_info", "trial", "type_block", "context",
         "previous_event", "stochastic_chain", "volunteer_choice",
         "source_trial", "recorded_error", "expected_error", "mismatch"]
    ]
