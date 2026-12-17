# FDI sensitivity analyses for Reviewers 2 and 3.
# Each model is written explicitly; results are collected in sections 8 and 9.
# Input: df_gkg-tms_3.csv. Exports remain commented.

library(dplyr)
library(tidyr)
library(lme4)
library(lmerTest)
library(emmeans)

# Show full model summaries and variance components in addition to the tables.
show_model_details <- FALSE

# 1. Read and prepare the data -------------------------------------------------

data_file <- path.expand(
  "~/pCloud Sync/Obsidian-Vault/Manuscripts/Manuscript_TMS-GKg/data/df_gkg-tms_3.csv"
)
df <- read.csv(
  data_file,
  colClasses = c(context = "character"),
  na.strings = c("", "NA"),
  check.names = FALSE
) %>% as_tibble()

required_columns <- c(
  "volunteer", "trial", "block_info", "type_block", "MEPpp_FDI_µV",
  "context", "last_random_was_error", "last_random_transition_trial",
  "trial_in_block", "volunteer_choice", "stochastic_chain", "result"
)
# select(all_of(required_columns)) below also checks that the columns exist.
stopifnot(
  !anyDuplicated(df[c("volunteer", "trial")]),
  all(na.omit(df$context) %in% c("1", "10", "2", "20", "00")),
  all(na.omit(df$last_random_was_error) %in% c(0, 1))
)

# The five-context model does not require error history. Neither sample needs RT
# or FDS measurements; dat_fdi below additionally requires Error_Prev.
dat_contexts <- df %>%
  filter(
    type_block == "Pulse",
    block_info %in% c(2, 4, 6),
    context %in% c("1", "10", "2", "20", "00"),
    volunteer_choice %in% c(0, 1, 2)
  ) %>%
  select(all_of(required_columns)) %>%
  drop_na(volunteer, trial, block_info, MEPpp_FDI_µV, context, trial_in_block) %>%
  mutate(
    # Factors used in the fixed effects.
    volunteer = factor(volunteer),
    ctx = factor(context, levels = c("1", "10", "2", "20", "00")),
    Block_Factor = factor(block_info, levels = c(2, 4, 6)),
    Error_Prev = factor(last_random_was_error, levels = c(0, 1),
                        labels = c("Success", "Failure")),
    Finger = factor(if_else(volunteer_choice == 0, "index", "other"),
                    levels = c("other", "index")),
    I_index = as.numeric(Finger == "index"),
    Predictability = factor(
      if_else(context %in% c("1", "10"), "Unpredictable", "Predictable"),
      levels = c("Predictable", "Unpredictable")
    ),
    # Numeric indicators used for uncorrelated random slopes.
    P_unpred = as.numeric(Predictability == "Unpredictable"),
    E_error = as.numeric(Error_Prev == "Failure"),
    B4 = as.numeric(block_info == 4),
    B6 = as.numeric(block_info == 6),
    C10 = as.numeric(ctx == "10"),
    C2 = as.numeric(ctx == "2"),
    C20 = as.numeric(ctx == "20"),
    C00 = as.numeric(ctx == "00")
  )

# Check the values before taking logs; do not apply new exclusion thresholds.
stopifnot(
  all(is.finite(dat_contexts$MEPpp_FDI_µV)),
  all(dat_contexts$MEPpp_FDI_µV > 0),
  all(is.finite(dat_contexts$trial_in_block))
)
dat_contexts <- dat_contexts %>% mutate(log_y = log(MEPpp_FDI_µV))
dat_fdi <- dat_contexts %>% drop_na(Error_Prev)

# Use the same time centering/scaling in every model, based on dat_fdi.
trial_center <- mean(dat_fdi$trial_in_block)
trial_scale <- sd(dat_fdi$trial_in_block)
stopifnot(nrow(dat_fdi) > 0, is.finite(trial_scale), trial_scale > 0)
dat_contexts <- dat_contexts %>% mutate(
  trial_in_block_z = (trial_in_block - trial_center) / trial_scale
)
dat_fdi <- dat_fdi %>% mutate(
  trial_in_block_z = (trial_in_block - trial_center) / trial_scale
)

ctrl <- lmerControl(optimizer = "bobyqa", optCtrl = list(maxfun = 2e5))
singular_tol <- 1e-4

# 2. Check the observed design and the timing of the error label ----------------

context_finger_counts <- dat_fdi %>%
  count(ctx, Finger, Block_Factor, .drop = FALSE, name = "n_trials")
cat("\n=== CONTEXT BY EXECUTED FINGER AND BLOCK ===\n")
print(context_finger_counts, n = Inf)

# result describes the current response; Error_Prev is the stored transition outcome.
nonindex_2_10_outcomes <- dat_fdi %>%
  filter(context %in% c("2", "10"), Finger == "other") %>%
  count(ctx, result, name = "n_trials")
cat("\n=== CURRENT-TRIAL OUTCOMES AFTER EXCLUDING INDEX IN CONTEXTS 2/10 ===\n")
print(nonindex_2_10_outcomes)

error_timing_by_context <- dat_fdi %>%
  group_by(ctx, .drop = FALSE) %>%
  summarise(
    n_trials = n(),
    n_current_transition = sum(trial == last_random_transition_trial, na.rm = TRUE),
    n_earlier_transition = sum(trial > last_random_transition_trial, na.rm = TRUE),
    .groups = "drop"
  )
cat("\n=== TIMING OF THE STORED ERROR LABEL ===\n")
print(error_timing_by_context)

# 3. Original reference model and executed-finger adjustment --------------------

cat("\n=== FITTING THE ORIGINAL REFERENCE MODEL ===\n")
m_original <- lmer(
  log_y ~ Predictability * Error_Prev * Block_Factor + trial_in_block_z +
    (1 + P_unpred + E_error + B4 + B6 + trial_in_block_z || volunteer),
  data = dat_fdi, REML = TRUE, control = ctrl
)

# Adjust for index vs middle/ring, allowing the finger effect to vary by block.
cat("\n=== FITTING THE FINGER-ADJUSTED MODEL ===\n")
m_finger <- lmer(
  log_y ~ Predictability * Error_Prev * Block_Factor +
    Finger * Block_Factor + trial_in_block_z +
    (1 + P_unpred + E_error + B4 + B6 + trial_in_block_z + I_index || volunteer),
  data = dat_fdi, REML = TRUE, control = ctrl
)

# 4. Sensitivity variant 1: exclude context 10 ----------------------------------

# Keep all fingers and the original formula; change only the context subset.
dat_no10 <- dat_fdi %>% filter(context != "10") %>% droplevels()
cat("\n=== FITTING THE ORIGINAL MODEL WITHOUT CONTEXT 10 ===\n")
m_no10 <- lmer(
  log_y ~ Predictability * Error_Prev * Block_Factor + trial_in_block_z +
    (1 + P_unpred + E_error + B4 + B6 + trial_in_block_z || volunteer),
  data = dat_no10, REML = TRUE, control = ctrl
)

# 5. Sensitivity variant 2: reclassify context 10 as predictable -----------------

# Only context 1 remains unpredictable; update both the factor and its dummy.
dat_10_predictable <- dat_fdi %>%
  mutate(
    Predictability = factor(
      if_else(context == "1", "Unpredictable", "Predictable"),
      levels = c("Predictable", "Unpredictable")
    ),
    P_unpred = as.numeric(Predictability == "Unpredictable")
  )
cat("\n=== FITTING THE ORIGINAL MODEL WITH CONTEXT 10 RECLASSIFIED ===\n")
m_10_predictable <- lmer(
  log_y ~ Predictability * Error_Prev * Block_Factor + trial_in_block_z +
    (1 + P_unpred + E_error + B4 + B6 + trial_in_block_z || volunteer),
  data = dat_10_predictable, REML = TRUE, control = ctrl
)

# 6. Sensitivity variant 3: context 1 vs 20, non-index responses -----------------

# Context 1 = Unpredictable; context 20 = Predictable. Finger is constant (other).
dat_limpo <- dat_fdi %>%
  filter(context %in% c("1", "20"), Finger == "other") %>% droplevels()

clean_cell_counts <- dat_limpo %>%
  count(volunteer, Predictability, Error_Prev, Block_Factor,
        .drop = FALSE, name = "n_trials")
clean_context_error_counts <- dat_limpo %>%
  count(ctx, Error_Prev, .drop = FALSE, name = "n_trials")
clean_executed_finger_counts <- dat_limpo %>%
  mutate(executed_finger = factor(volunteer_choice, levels = c(1, 2),
                                  labels = c("middle", "ring"))) %>%
  count(ctx, executed_finger, .drop = FALSE, name = "n_trials")
stopifnot(
  nlevels(dat_limpo$Predictability) == 2,
  nlevels(dat_limpo$Error_Prev) == 2,
  nlevels(dat_limpo$Block_Factor) == 3,
  all(clean_context_error_counts$n_trials > 0)
)
cat("\n=== CONTEXT 1/20: ERROR-LABEL COUNTS ===\n")
print(clean_context_error_counts)
cat("\n=== CONTEXT 1/20: EXECUTED MIDDLE/RING COUNTS ===\n")
print(clean_executed_finger_counts)
cat("Empty participant-by-predictability-by-error-by-block cells:",
    sum(clean_cell_counts$n_trials == 0), "\n")

# Fit the full structure before deciding whether to remove the E_error slope.
cat("\n=== FITTING CONTEXT 1/20 WITH THE E_error RANDOM SLOPE ===\n")
m_limpo_full <- lmer(
  log_y ~ Predictability * Error_Prev * Block_Factor + trial_in_block_z +
    (1 + P_unpred + E_error + B4 + B6 + trial_in_block_z || volunteer),
  data = dat_limpo, REML = TRUE, control = ctrl
)
clean_variance_components <- as.data.frame(VarCorr(m_limpo_full)) %>%
  filter(grp != "Residual", is.na(var2)) %>%
  mutate(sd_relative_to_residual = sdcor / sigma(m_limpo_full))
cat("\n=== FULL CONTEXT 1/20 RANDOM-EFFECT VARIANCES ===\n")
print(clean_variance_components)

# For these uncorrelated terms, SD / residual SD is theta. Use the isSingular tolerance.
# Reference: https://lme4.github.io/lme4/reference/isSingular.html
remove_error_slope <- isSingular(m_limpo_full, tol = singular_tol) &&
  any(clean_variance_components$var1 == "E_error" &
        clean_variance_components$sd_relative_to_residual < singular_tol)

if (remove_error_slope) {
  clean_random_slope_decision <- "Removed only the near-zero E_error random slope."
  # Remove only the random slope; keep all fixed Error_Prev effects/interactions.
  m_limpo <- lmer(
    log_y ~ Predictability * Error_Prev * Block_Factor + trial_in_block_z +
      (1 + P_unpred + B4 + B6 + trial_in_block_z || volunteer),
    data = dat_limpo, REML = TRUE, control = ctrl
  )
} else {
  clean_random_slope_decision <- "Retained the full random-effects structure."
  m_limpo <- m_limpo_full
}
cat("\nContext 1/20 decision:", clean_random_slope_decision, "\n")
if (isSingular(m_limpo, tol = singular_tol)) {
  warning("The final context 1/20 model remains singular; inspect VarCorr(). ",
          "No other random slopes were automatically removed.", call. = FALSE)
}

# 7. Reviewer 3: five separate contexts and executed-finger adjustment -----------

# Replace Predictability with five contexts and omit Error_Prev, as proposed.
# Use dat_contexts, which also retains trials without error history.
five_context_cell_counts <- dat_contexts %>%
  count(volunteer, ctx, Finger, Block_Factor, .drop = FALSE, name = "n_trials")
five_context_totals <- five_context_cell_counts %>%
  group_by(ctx, Finger, Block_Factor) %>%
  summarise(n_trials = sum(n_trials), .groups = "drop")
cat("\n=== FIVE-CONTEXT MODEL: ITS OWN ELIGIBLE CELL COUNTS ===\n")
print(five_context_totals, n = Inf)
cat("Empty participant-by-context-by-finger-by-block cells:",
    sum(five_context_cell_counts$n_trials == 0), "\n")
cat("\n=== FITTING FIVE SEPARATE CONTEXTS ===\n")
m_contexts_full <- lmer(
  log_y ~ ctx * Block_Factor + Finger * Block_Factor + trial_in_block_z +
    (1 + C10 + C2 + C20 + C00 + B4 + B6 + trial_in_block_z + I_index || volunteer),
  data = dat_contexts, REML = TRUE, control = ctrl
)

# Remove C2 only if its random slope is near zero and the full fit is singular.
# Keep the full fit for inspection; context 2 remains in all fixed effects.
context_variance_components <- as.data.frame(VarCorr(m_contexts_full)) %>%
  filter(grp != "Residual", is.na(var2)) %>%
  mutate(sd_relative_to_residual = sdcor / sigma(m_contexts_full))
cat("\n=== FULL FIVE-CONTEXT RANDOM-EFFECT VARIANCES ===\n")
print(context_variance_components)
remove_context2_slope <- isSingular(m_contexts_full, tol = singular_tol) &&
  any(context_variance_components$var1 == "C2" &
        context_variance_components$sd_relative_to_residual < singular_tol)

if (remove_context2_slope) {
  context_random_slope_decision <- "Removed only the near-zero C2 random slope."
  m_contexts <- lmer(
    log_y ~ ctx * Block_Factor + Finger * Block_Factor + trial_in_block_z +
      (1 + C10 + C20 + C00 + B4 + B6 + trial_in_block_z + I_index || volunteer),
    data = dat_contexts, REML = TRUE, control = ctrl
  )
} else {
  context_random_slope_decision <- "Retained the full random-effects structure."
  m_contexts <- m_contexts_full
}
cat("\nFive-context decision:", context_random_slope_decision, "\n")
if (isSingular(m_contexts, tol = singular_tol)) {
  warning("The final five-context model remains singular; inspect VarCorr(). ",
          "No other random slopes were automatically removed.", call. = FALSE)
}

# 8. Type III ANOVAs, convergence, singularity and fixed-effect rank -------------

models <- list(
  original = m_original,
  finger_adjusted = m_finger,
  without_context10 = m_no10,
  context10_predictable = m_10_predictable,
  context1_20_full = m_limpo_full,
  context1_20_final = m_limpo,
  five_contexts_full = m_contexts_full,
  five_contexts_final = m_contexts
)
anova_tables <- list()
variance_components <- list()
diagnostic_rows <- list()
anova_rows <- list()

for (model_name in names(models)) {
  fitted_model <- models[[model_name]]
  cat("\n=== MODEL:", model_name, "===\n")
  anova_tables[[model_name]] <- anova(fitted_model, type = 3, ddf = "Satterthwaite")
  print(anova_tables[[model_name]])
  variance_components[[model_name]] <- as.data.frame(VarCorr(fitted_model))

  if (show_model_details) {
    print(summary(fitted_model))
    print(VarCorr(fitted_model))
  }

  # Collect diagnostics separately from the ANOVA results.
  convergence_messages <- fitted_model@optinfo$conv$lme4$messages
  dropped_terms <- names(attr(getME(fitted_model, "X"), "col.dropped"))
  vc <- variance_components[[model_name]]
  near_zero <- vc$var1[
    vc$grp != "Residual" & is.na(vc$var2) &
      vc$sdcor / sigma(fitted_model) < singular_tol
  ]
  if (!length(near_zero)) near_zero <- "none"
  if (!length(convergence_messages)) convergence_messages <- "none"
  if (!length(dropped_terms)) dropped_terms <- "none"

  diagnostic_rows[[model_name]] <- tibble(
    model = model_name,
    n_trials = nobs(fitted_model),
    n_participants = nlevels(model.frame(fitted_model)$volunteer),
    singular = isSingular(fitted_model, tol = singular_tol),
    near_zero_random_terms = paste(near_zero, collapse = "; "),
    convergence_messages = paste(convergence_messages, collapse = "; "),
    dropped_fixed_terms = paste(dropped_terms, collapse = "; ")
  )
  aov_table <- as.data.frame(anova_tables[[model_name]])
  anova_rows[[model_name]] <- tibble(
    model = model_name, term = rownames(aov_table),
    NumDF = aov_table$NumDF, DenDF = aov_table$DenDF,
    F_value = aov_table$`F value`, p_value = aov_table$`Pr(>F)`
  )
}
model_diagnostics <- bind_rows(diagnostic_rows)
anova_results <- bind_rows(anova_rows)
cat("\n=== MODEL DIAGNOSTICS ===\n")
print(model_diagnostics, n = Inf, width = Inf)

# Do not use REML likelihood-ratio tests/AIC to compare these different subsets.
if (any(model_diagnostics$singular)) {
  cat("\nFull singular fits are retained and flagged. The only automatic reductions",
      "are the documented near-zero E_error and C2 random slopes.\n")
}
if (any(model_diagnostics$dropped_fixed_terms != "none")) {
  warning("At least one model has dropped fixed effects; inspect model_diagnostics ",
          "before interpreting its ANOVA or EMMs.", call. = FALSE)
}

# 9. Estimated marginal means -------------------------------------------------

# Specify the precomputed log transformation to return geometric means in µV.
# ANOVAs use Satterthwaite; EMMs use asymptotic inference, as in the earlier scripts.
predictability_emms <- list()
predictability_emm_rows <- list()
for (model_name in c("original", "finger_adjusted", "without_context10",
                     "context10_predictable", "context1_20_final")) {
  predictability_emms[[model_name]] <- emmeans(
    models[[model_name]], ~ Predictability * Error_Prev | Block_Factor,
    at = list(trial_in_block_z = 0),
    tran = "log", type = "response", weights = "equal",
    lmer.df = "asymptotic"
  )
  cat("\n=== PREDICTABILITY EMMs:", model_name, "===\n")
  print(predictability_emms[[model_name]])
  predictability_emm_rows[[model_name]] <- as.data.frame(
    predictability_emms[[model_name]]
  ) %>% mutate(model = model_name, .before = 1)
}
predictability_emm_results <- bind_rows(predictability_emm_rows)

# Five-context means use 50% index / 50% other, with a second table by finger.
# Reference: https://rvlenth.github.io/emmeans/articles/messy-data.html
emm_contexts <- emmeans(
  m_contexts, ~ ctx | Block_Factor,
  at = list(trial_in_block_z = 0),
  tran = "log", type = "response", weights = "equal",
  lmer.df = "asymptotic"
)
emm_contexts_by_finger <- emmeans(
  m_contexts, ~ ctx | Block_Factor * Finger,
  at = list(trial_in_block_z = 0),
  tran = "log", type = "response", lmer.df = "asymptotic"
)
context_pairs <- pairs(emm_contexts, adjust = "BH")
cat("\n=== FIVE-CONTEXT EMMs WITHIN BLOCK ===\n")
print(emm_contexts)
cat("\n=== FIVE-CONTEXT EMMs WITHIN BLOCK AND FINGER ===\n")
print(emm_contexts_by_finger)
cat("\n=== CONTEXT COMPARISONS: BH ADJUSTMENT WITHIN EACH BLOCK ===\n")
print(context_pairs)

# 10. Interpretation limits ---------------------------------------------------

# Finger is a post-pulse proxy, and 'other' pools middle/ring responses.
# Error_Prev uses the current transition in context 1 and an earlier one in 20.

cat("\nINTERPRETATION NOTES:\n",
    "- Executed finger is a post-pulse proxy for preparation.\n",
    "- Non-index responses do not demonstrate absence of FDI involvement.\n",
    "- Middle/ring composition differs across contexts 1 and 20.\n",
    "- Error_Prev has different temporal origins across those contexts.\n",
    "- The five-context model omits Error_Prev and uses its own eligible sample.\n",
    sep = "")

# Optional exports to the same directory as the corrected input CSV.
# write.csv(model_diagnostics, file.path(dirname(data_file), "reviewer_fdi_model_diagnostics_v3.csv"), row.names = FALSE)
# write.csv(anova_results, file.path(dirname(data_file), "reviewer_fdi_anova_v3.csv"), row.names = FALSE)
# write.csv(predictability_emm_results, file.path(dirname(data_file), "reviewer_fdi_predictability_emms_v3.csv"), row.names = FALSE)
# write.csv(as.data.frame(emm_contexts), file.path(dirname(data_file), "reviewer_fdi_context_emms_v3.csv"), row.names = FALSE)
