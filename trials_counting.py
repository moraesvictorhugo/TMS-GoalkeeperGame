"""Generate general and analytical-sample finger counts from the corrected CSV.

Run from the project root: python trials_counting.py
The DataFrames remain available for inspection; CSV exports are commented.
"""

from pathlib import Path

from modules.trial_counts import (
    audit_error_history,
    build_response_tables,
    read_counting_trials,
)


DATA_DIR = Path(
    "~/pCloud Sync/Obsidian-Vault/Manuscripts/Manuscript_TMS-GKg/data"
).expanduser()
INPUT_FILE = DATA_DIR / "df_gkg-tms_3.csv"
GENERAL_OUTPUT = INPUT_FILE.parent / "response_counts_general_v3.csv"
CONDITION_OUTPUT = INPUT_FILE.parent / "response_counts_by_condition_v3.csv"

# Availability and membership flags are derived in memory; the CSV is unchanged.
trial_data = read_counting_trials(INPUT_FILE)
response_counts_general, response_counts_by_condition = build_response_tables(
    trial_data
)

# Keep the independent error audit from the previous R counting script.
previous_error_check = audit_error_history(trial_data)
previous_error_mismatches = previous_error_check.loc[
    previous_error_check["mismatch"]
].copy()
block_starts = previous_error_check.groupby(
    ["volunteer", "block_info"], sort=False
).head(6)

# Exclude pooled 'All' rows to avoid counting every trial twice in this summary.
sample_summary = (
    response_counts_by_condition.loc[
        response_counts_by_condition["volunteer"].ne("All")
    ]
    .groupby("sample", sort=False)[["n_eligible", "n_included", "n_excluded"]]
    .sum()
)
print("\nRESPONSE COUNTS BY SAMPLE")
print(sample_summary.to_string())
print("\nGENERAL RESPONSE COUNTS — FIRST 12 ROWS")
print(response_counts_general.head(12).to_string(index=False))
print("\nRESPONSE COUNTS BY CONDITION — FIRST 12 ROWS")
print(response_counts_by_condition.head(12).to_string(index=False))
print(f"\nTrials checked for the corrected error label: {len(previous_error_check)}")
print(f"Error-label mismatches: {len(previous_error_mismatches)}")

# Optional exports to the same directory as the input CSV.
# response_counts_general.to_csv(GENERAL_OUTPUT, index=False, encoding="utf-8", na_rep="")
# response_counts_by_condition.to_csv(CONDITION_OUTPUT, index=False, encoding="utf-8", na_rep="")
