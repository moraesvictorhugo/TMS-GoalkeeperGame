library(dplyr)
library(tidyr)

df <- read.csv("~/pCloud Sync/Obsidian-Vault/Manuscripts/Manuscript_TMS-GKg/data/df_gkg-tms_2.csv")

###############################################################################
### Contagem de trials para cada célula de: contexto x bloco x erro e exclusões
###############################################################################

target_blocks <- c(2, 4, 6)

# Keep a row ID to track which records survived the original preprocessing.
pulse <- df %>%
  mutate(source_row = row_number()) %>%
  filter(type_block == "Pulse") %>%
  group_by(volunteer, block_info) %>%
  mutate(trial_in_block = trial - min(trial) + 1) %>%
  ungroup()

# Reproduce the original preprocessing, including scaling before block filtering.
fdi_rows <- pulse %>%
  select(source_row, volunteer, trial, block_info, MEPpp_FDI_µV,
         context, last_random_was_error, trial_in_block) %>%
  drop_na() %>%
  mutate(
    log_MEP_FDI = log(MEPpp_FDI_µV),
    Predictability = factor(
      ifelse(context %in% c(1, 10), "Unpredictable", "Predictable"),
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

df_FDI <- fdi_rows %>% select(-source_row)

# Count exclusions only among Pulse records in the three target blocks.
# Missing context or Previous-Error remains visible as NA in the table.
fdi_trial_counts <- pulse %>%
  filter(block_info %in% target_blocks) %>%
  mutate(
    included = source_row %in% fdi_rows$source_row,
    Block_Factor = factor(block_info, levels = target_blocks),
    ctx = if_else(as.character(context) == "0", "00", as.character(context)),
    Error_Prev = factor(last_random_was_error, levels = c(0, 1),
                        labels = c("Success", "Failure"))
  ) %>%
  group_by(volunteer, Block_Factor, ctx, Error_Prev) %>%
  summarise(
    n_trials = sum(included),
    n_excluded = sum(!included),
    # Code 0 is index; codes 1 and 2 are other fingers.
    pct_index = if (any(included)) {
      100 * mean(volunteer_choice[included] == 0)
    } else {
      NA_real_
    },
    .groups = "drop"
  )

stopifnot(sum(fdi_trial_counts$n_trials) == nrow(df_FDI))

print(colSums(fdi_trial_counts[c("n_trials", "n_excluded")]))

# Pool counts across volunteers and weight percentages by included trials.
fdi_condition_totals <- fdi_trial_counts %>%
  group_by(Block_Factor, ctx, Error_Prev) %>%
  summarise(
    pct_index = if (any(n_trials > 0)) {
      weighted.mean(pct_index[n_trials > 0], n_trials[n_trials > 0])
    } else {
      NA_real_
    },
    n_trials = sum(n_trials),
    n_excluded = sum(n_excluded),
    .groups = "drop"
  ) %>%
  mutate(volunteer = "Todos")

fdi_trial_counts_final <- bind_rows(
  fdi_trial_counts %>% mutate(volunteer = as.character(volunteer)),
  fdi_condition_totals
)

View(fdi_trial_counts_final)

# Rebuild Previous-Error before dropping any events within a block.
fdi_previous_error <- df %>%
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
fdi_block_start <- fdi_previous_error %>%
  group_by(volunteer, block_info) %>%
  slice_head(n = 6) %>%
  ungroup()

fdi_previous_error_mismatches <- fdi_previous_error %>%
  filter(mismatch)

###############################################################################
### Controlar dedo da resposta
###############################################################################