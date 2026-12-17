# Trial count
# Input: df_gkg-tms_3.csv; original counts and audit logic retained.
# No output files are saved by this script.

library(dplyr)
library(tidyr)

df <- read.csv(
  "~/pCloud Sync/Obsidian-Vault/Manuscripts/Manuscript_TMS-GKg/data/df_gkg-tms_3.csv",
  colClasses = c(context = "character"),
  na.strings = c("", "NA"),
  check.names = FALSE
)

###############################################################################
### Contagem de trials para cada célula de: contexto x bloco x erro e exclusões
###############################################################################

target_blocks <- c(2, 4, 6)

# Keep a row ID to track which records survived the original preprocessing.
pulse <- df %>%
  mutate(source_row = row_number()) %>%
  # Use the complete within-block trial position provided by the CSV.
  filter(type_block == "Pulse")

# Reproduce main_stats_fdi_meps_v3 preprocessing, scaling before block filtering.
analysis_rows <- pulse %>%
  select(source_row, volunteer, trial, block_info, MEPpp_FDI_µV,
         context, last_random_was_error, trial_in_block) %>%
  drop_na() %>%
  mutate(
    log_MEP = log(MEPpp_FDI_µV),
    Predictability = factor(
      ifelse(context %in% c("1", "10"), "Unpredictable", "Predictable"),
      levels = c("Predictable", "Unpredictable")
    ),
    Error_Prev = factor(last_random_was_error, levels = c(0, 1),
                        labels = c("Success", "Failure")),
    Block_Factor = factor(block_info, levels = target_blocks),
    volunteer = factor(volunteer),
    P_unpred = as.numeric(Predictability == "Unpredictable"),
    E_error = as.numeric(Error_Prev == "Failure"),
    B4 = as.numeric(block_info == 4),
    B6 = as.numeric(block_info == 6),
    trial_in_block_z = as.numeric(scale(trial_in_block))
  ) %>%
  filter(block_info %in% target_blocks)

analysis_data <- analysis_rows %>% select(-source_row)

# Count exclusions only among Pulse records in the three target blocks.
# Missing context or Previous-Error remains visible as NA in the table.
# Exclusions include any missing model variable, not only missing MEPs.
trial_counts <- pulse %>%
  filter(block_info %in% target_blocks) %>%
  mutate(
    included = source_row %in% analysis_rows$source_row,
    Block_Factor = factor(block_info, levels = target_blocks),
    ctx = context,
    Error_Prev = factor(last_random_was_error, levels = c(0, 1),
                        labels = c("Success", "Failure"))
  ) %>%
  group_by(volunteer, Block_Factor, ctx, Error_Prev) %>%
  summarise(
    n_trials = sum(included),
    n_excluded = sum(!included),
    # Percentages among included trials: 0 = index, 1 = middle, 2 = ring.
    `%_index` = if (any(included)) {
      100 * mean(volunteer_choice[included] == 0)
    } else {
      NA_real_
    },
    `%_middle` = if (any(included)) {
      100 * mean(volunteer_choice[included] == 1)
    } else {
      NA_real_
    },
    `%_ring` = if (any(included)) {
      100 * mean(volunteer_choice[included] == 2)
    } else {
      NA_real_
    },
    .groups = "drop"
  )

stopifnot(sum(trial_counts$n_trials) == nrow(analysis_data))

print(colSums(trial_counts[c("n_trials", "n_excluded")]))

# Pool counts across volunteers and weight percentages by included trials.
condition_totals <- trial_counts %>%
  group_by(Block_Factor, ctx, Error_Prev) %>%
  summarise(
    across(
      c(`%_index`, `%_middle`, `%_ring`),
      ~ if (any(n_trials > 0)) {
        weighted.mean(.x[n_trials > 0], n_trials[n_trials > 0])
      } else {
        NA_real_
      }
    ),
    n_trials = sum(n_trials),
    n_excluded = sum(n_excluded),
    .groups = "drop"
  ) %>%
  mutate(volunteer = "Todos")

trial_counts_final <- bind_rows(
  trial_counts %>% mutate(volunteer = as.character(volunteer)),
  condition_totals
)

# Open the full table only in interactive R sessions.
if (interactive()) {
  View(trial_counts_final)
}

# Independently rebuild the error history before dropping events within a block.
# Compare it with the corrected labels recorded in df_gkg-tms_3.csv.
previous_error_check <- df %>%
  filter(block_info %in% target_blocks) %>%
  group_by(volunteer, block_info) %>%
  arrange(trial, .by_group = TRUE) %>%
  mutate(
    previous_event = lag(stochastic_chain),
    updates_error = previous_event == 1 & stochastic_chain %in% c(0, 2),
    source_trial = if_else(updates_error, trial, NA, missing = NA),
    expected_error = if_else(
      updates_error, as.integer(volunteer_choice != stochastic_chain),
      NA_integer_
    )
  ) %>%
  # The transition trial gets the new label; earlier trials stay unlabeled.
  fill(source_trial, expected_error, .direction = "down") %>%
  ungroup() %>%
  mutate(
    recorded_error = na_if(as.character(last_random_was_error), ""),
    mismatch = case_when(
      is.na(recorded_error) & is.na(expected_error) ~ FALSE,
      is.na(recorded_error) | is.na(expected_error) ~ TRUE,
      TRUE ~ recorded_error != as.character(expected_error)
    )
  ) %>%
  select(volunteer, block_info, trial, type_block, context,
         previous_event, stochastic_chain, volunteer_choice,
         source_trial, recorded_error, expected_error, mismatch)

# Inspect block starts and any disagreements with the stored label.
block_starts <- previous_error_check %>%
  group_by(volunteer, block_info) %>%
  slice_head(n = 6) %>%
  ungroup()

previous_error_mismatches <- previous_error_check %>%
  filter(mismatch)

cat("\nTrials checked for the corrected error label:",
    nrow(previous_error_check), "\n")
cat("Error-label mismatches:", nrow(previous_error_mismatches), "\n")

# Exportação opcional para o mesmo diretório do CSV de entrada.
# write.csv(trial_counts_final, "~/pCloud Sync/Obsidian-Vault/Manuscripts/Manuscript_TMS-GKg/data/trial_counts_by_context_block_error_v3.csv", row.names = FALSE, na = "", fileEncoding = "UTF-8")
