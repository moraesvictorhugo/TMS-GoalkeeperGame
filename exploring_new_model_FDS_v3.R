###############################################################
# LINEAR MIXED-EFFECTS MODELS - FDS MEP ANALYSIS
# Corrected-data copy of exploring_new_model_FDS.R; input: df_gkg-tms_3.csv.
# Original model formulas and response filters retained.
# No output files are saved by this script.
###############################################################
#
# MODEL 1:
# - Contexts 20 and 00
# - Middle-finger responses only
# - Within-block temporal adjustment
#
# MODEL 2:
# - Contexts 20 and 00
# - All recorded finger responses
# - Within-block temporal adjustment
#
# Both models:
# - Log-transformed MEP amplitudes
# - Full factorial fixed-effects structure
# - Random intercepts and uncorrelated random slopes
# - REML estimation
# - Type III ANOVA with Satterthwaite degrees of freedom
#
###############################################################



###############################################################
###############################################################
#                                                             #
#          MODEL 1 - MIDDLE-FINGER RESPONSES ONLY               #
#                                                             #
###############################################################
###############################################################


###############################################################
# 1.1. PACKAGES
###############################################################

if (!require(tidyverse))   install.packages("tidyverse")
if (!require(lme4))        install.packages("lme4")
if (!require(lmerTest))    install.packages("lmerTest")
if (!require(performance)) install.packages("performance")
if (!require(see))         install.packages("see")
if (!require(emmeans))     install.packages("emmeans")
if (!require(effectsize))  install.packages("effectsize")
if (!require(rstatix))     install.packages("rstatix")
if (!require(ggplot2))     install.packages("ggplot2")

library(tidyverse)
library(lme4)
library(lmerTest)
library(performance)
library(see)
library(emmeans)
library(effectsize)
library(rstatix)
library(ggplot2)


###############################################################
# 1.2. DATA IMPORT
###############################################################

df_index <- read.csv(
  "~/pCloud Sync/Obsidian-Vault/Manuscripts/Manuscript_TMS-GKg/data/df_gkg-tms_3.csv",
  colClasses = c(context = "character"),
  na.strings = c("", "NA"),
  check.names = FALSE
)


###############################################################
# 1.3. DATA PREPROCESSING - FDS
###############################################################

df_FDS_index <- df_index %>%

  # Retain TMS blocks only
  filter(type_block == "Pulse") %>%

  # Use trial_in_block and the corrected error label from the CSV.
  # Error labels include the current random transition and reset per block.

  # Select contexts and experimental blocks
  filter(
    context %in% c("20", "00"),
    block_info %in% c(2, 4, 6)
  ) %>%

  # Retain middle-finger responses only
  filter(volunteer_choice == 1) %>%

  # Select variables of interest
  select(
    volunteer,
    trial,
    block_info,
    MEPpp_FDS_µV,
    context,
    last_random_was_error,
    trial_in_block,
    volunteer_choice
  ) %>%

  # Remove observations with missing values
  drop_na() %>%

  mutate(

    # Natural logarithm of peak-to-peak MEP amplitude
    log_MEP_FDS = log(MEPpp_FDS_µV),

    # Experimental context
    Context = factor(
      context,
      levels = c("20", "00")
    ),

    # Outcome of the most recent random transition, including the current trial
    Error_Prev = factor(
      last_random_was_error,
      levels = c(0, 1),
      labels = c("Success", "Failure")
    ),

    # Experimental block
    Block_Factor = factor(
      block_info,
      levels = c(2, 4, 6)
    ),

    # Participant identifier
    volunteer = factor(volunteer),

    # Finger used for the current response
    response_finger = factor(
      volunteer_choice,
      levels = c(0, 1, 2),
      labels = c("index", "middle", "ring")
    ),

    # Numeric dummy variables for uncorrelated random slopes
    # Reference levels: Context 20, Success, Block 2
    w00     = as.integer(Context == "00"),
    E_error = as.numeric(Error_Prev == "Failure"),
    B4      = as.numeric(block_info == 4),
    B6      = as.numeric(block_info == 6),

    # Standardized trial position within blocks
    # Included as both a fixed effect and a random slope
    trial_in_block_z = as.numeric(scale(trial_in_block))
  )


###############################################################
# 1.4. MODEL SPECIFICATION AND FITTING
###############################################################

cat("\n====================================================\n")
cat("MODEL 1 - MIDDLE-FINGER RESPONSES ONLY\n")
cat("With within-block temporal adjustment\n")
cat("====================================================\n")


# -------------------------------------------------------------
# Optimizer settings
# -------------------------------------------------------------

ctrl_index <- lmerControl(
  optimizer = "bobyqa",
  optCtrl = list(maxfun = 2e5)
)


# -------------------------------------------------------------
# Linear mixed-effects model
#
# Fixed effects:
# - Context
# - Previous outcome
# - Experimental block
# - All two-way and three-way interactions
# - Standardized within-block trial position
#
# Random effects:
# - Participant-specific intercepts
# - Uncorrelated slopes for context, previous outcome and block
# - Uncorrelated slope for within-block trial position
# -------------------------------------------------------------

fds_model_index <- lmer(
  log_MEP_FDS ~ Context * Error_Prev * Block_Factor + trial_in_block_z +
    (1 + w00 + E_error + B4 + B6 + trial_in_block_z || volunteer),
  data = df_FDS_index,
  REML = TRUE,
  control = ctrl_index
)

###############################################################
# 1.5. MODEL RESULTS
###############################################################

# -------------------------------------------------------------
# Model summary
# -------------------------------------------------------------

cat("\n=== MODEL 1 - SUMMARY ===\n")

print(summary(fds_model_index))


# -------------------------------------------------------------
# Type III ANOVA
# Satterthwaite approximation for degrees of freedom
# -------------------------------------------------------------

cat("\n=== MODEL 1 - TYPE III ANOVA ===\n")

print(anova(fds_model_index, type = 3))


###############################################################
# 1.6. MODEL DIAGNOSTICS
###############################################################

# -------------------------------------------------------------
# Singular fit
# -------------------------------------------------------------

cat("\n=== MODEL 1 - SINGULAR FIT CHECK ===\n")

print(isSingular(fds_model_index))


# -------------------------------------------------------------
# Convergence messages
# -------------------------------------------------------------

cat("\n=== MODEL 1 - CONVERGENCE MESSAGES ===\n")

print(fds_model_index@optinfo$conv$lme4$messages)


# -------------------------------------------------------------
# Random-effects variance components
# -------------------------------------------------------------

cat("\n=== MODEL 1 - VARIANCE COMPONENTS ===\n")

print(VarCorr(fds_model_index))


# -------------------------------------------------------------
# Graphical assessment of model assumptions
# -------------------------------------------------------------

p_diag_index <- plot(check_model(fds_model_index))
print(p_diag_index)


###############################################################
# 1.7. NUMBER OF OBSERVATIONS
###############################################################

# Number of observations per experimental cell

cat("\n=== MODEL 1 - OBSERVATIONS PER CELL ===\n")

n_index <- with(
  df_FDS_index,
  table(Context, Error_Prev, Block_Factor)
)

print(n_index)


###############################################################
# 1.8. ESTIMATED MARGINAL MEANS AND PLOTTING
###############################################################

# Three-way interaction: Context × Error_Prev × Block_Factor
# Back-transformed estimated marginal means; CIs omitted from plots

rg_index <- update(
  ref_grid(fds_model_index),
  tran = "log"
)

p_emm_index <- emmip(
  rg_index,
  Error_Prev ~ Context | Block_Factor,
  CIs = FALSE,
  type = "response"
) +
  scale_color_manual(
    values = c("Success" = "grey60", "Failure" = "black")
  ) +
  labs(
    title = "Model 1 - Middle-finger responses only",
    x = "Context",
    y = "MEP amplitude in FDS (µV)",
    color = "Previous outcome"
  ) +
  theme_classic(base_size = 14)

print(p_emm_index)




###############################################################
###############################################################
#                                                             #
#             MODEL 2 - ALL FINGER RESPONSES                  #
#                                                             #
###############################################################
###############################################################


###############################################################
# 2.1. PACKAGES
###############################################################

if (!require(tidyverse))   install.packages("tidyverse")
if (!require(lme4))        install.packages("lme4")
if (!require(lmerTest))    install.packages("lmerTest")
if (!require(performance)) install.packages("performance")
if (!require(see))         install.packages("see")
if (!require(emmeans))     install.packages("emmeans")
if (!require(effectsize))  install.packages("effectsize")
if (!require(rstatix))     install.packages("rstatix")
if (!require(ggplot2))     install.packages("ggplot2")

library(tidyverse)
library(lme4)
library(lmerTest)
library(performance)
library(see)
library(emmeans)
library(effectsize)
library(rstatix)
library(ggplot2)


###############################################################
# 2.2. DATA IMPORT
###############################################################

df_all <- read.csv(
  "~/pCloud Sync/Obsidian-Vault/Manuscripts/Manuscript_TMS-GKg/data/df_gkg-tms_3.csv",
  colClasses = c(context = "character"),
  na.strings = c("", "NA"),
  check.names = FALSE
)


###############################################################
# 2.3. DATA PREPROCESSING - FDS
###############################################################

df_FDS_all <- df_all %>%

  # Retain TMS blocks only
  filter(type_block == "Pulse") %>%

  # Use trial_in_block and the corrected error label from the CSV.
  # Error labels include the current random transition and reset per block.

  # Select contexts and experimental blocks
  filter(
    context %in% c("20", "00"),
    block_info %in% c(2, 4, 6)
  ) %>%

  # Retain all recorded finger responses
  # Uncomment the following line to retain index responses only
  # filter(volunteer_choice == 0) %>%

  # Select variables of interest
  select(
    volunteer,
    trial,
    block_info,
    MEPpp_FDS_µV,
    context,
    last_random_was_error,
    trial_in_block,
    volunteer_choice
  ) %>%

  # Remove observations with missing values
  drop_na() %>%

  mutate(

    # Natural logarithm of peak-to-peak MEP amplitude
    log_MEP_FDS = log(MEPpp_FDS_µV),

    # Experimental context
    Context = factor(
      context,
      levels = c("20", "00")
    ),

    # Outcome of the most recent random transition, including the current trial
    Error_Prev = factor(
      last_random_was_error,
      levels = c(0, 1),
      labels = c("Success", "Failure")
    ),

    # Experimental block
    Block_Factor = factor(
      block_info,
      levels = c(2, 4, 6)
    ),

    # Participant identifier
    volunteer = factor(volunteer),

    # Finger used for the current response
    response_finger = factor(
      volunteer_choice,
      levels = c(0, 1, 2),
      labels = c("index", "middle", "ring")
    ),

    # Numeric dummy variables for uncorrelated random slopes
    # Reference levels: Context 20, Success, Block 2
    w00     = as.integer(Context == "00"),
    E_error = as.numeric(Error_Prev == "Failure"),
    B4      = as.numeric(block_info == 4),
    B6      = as.numeric(block_info == 6),

    # Standardized trial position within blocks
    # Included as both a fixed effect and a random slope
    trial_in_block_z = as.numeric(scale(trial_in_block))
  )


###############################################################
# 2.4. MODEL SPECIFICATION AND FITTING
###############################################################

cat("\n====================================================\n")
cat("MODEL 2 - ALL FINGER RESPONSES\n")
cat("With within-block temporal adjustment\n")
cat("====================================================\n")


# -------------------------------------------------------------
# Optimizer settings
# -------------------------------------------------------------

ctrl_all <- lmerControl(
  optimizer = "bobyqa",
  optCtrl = list(maxfun = 2e5)
)


# -------------------------------------------------------------
# Linear mixed-effects model
#
# Fixed effects:
# - Context
# - Previous outcome
# - Experimental block
# - All two-way and three-way interactions among these factors
# - Standardized within-block trial position
#
# Random effects:
# - Participant-specific intercepts
# - Uncorrelated slopes for context, previous outcome and block
# - Uncorrelated slope for within-block trial position
# -------------------------------------------------------------

fds_model_all <- lmer(
  log_MEP_FDS ~ Context * Error_Prev * Block_Factor +
    trial_in_block_z +
    (1 + w00 + E_error + B4 + B6 + trial_in_block_z || volunteer),
  data = df_FDS_all,
  REML = TRUE,
  control = ctrl_all
)


###############################################################
# 2.5. MODEL RESULTS
###############################################################

# -------------------------------------------------------------
# Model summary
# -------------------------------------------------------------

cat("\n=== MODEL 2 - SUMMARY ===\n")

print(summary(fds_model_all))


# -------------------------------------------------------------
# Type III ANOVA
# Satterthwaite approximation for degrees of freedom
# -------------------------------------------------------------

cat("\n=== MODEL 2 - TYPE III ANOVA ===\n")

print(anova(fds_model_all, type = 3))


###############################################################
# 2.6. MODEL DIAGNOSTICS
###############################################################

# -------------------------------------------------------------
# Singular fit
# -------------------------------------------------------------

cat("\n=== MODEL 2 - SINGULAR FIT CHECK ===\n")

print(isSingular(fds_model_all))


# -------------------------------------------------------------
# Convergence messages
# -------------------------------------------------------------

cat("\n=== MODEL 2 - CONVERGENCE MESSAGES ===\n")

print(fds_model_all@optinfo$conv$lme4$messages)


# -------------------------------------------------------------
# Random-effects variance components
# -------------------------------------------------------------

cat("\n=== MODEL 2 - VARIANCE COMPONENTS ===\n")

print(VarCorr(fds_model_all))


# -------------------------------------------------------------
# Graphical assessment of model assumptions
# -------------------------------------------------------------

p_diag_all <- plot(check_model(fds_model_all))

print(p_diag_all)


###############################################################
# 2.7. NUMBER OF OBSERVATIONS
###############################################################

# Number of observations per experimental cell

cat("\n=== MODEL 2 - OBSERVATIONS PER CELL ===\n")

n_all <- with(
  df_FDS_all,
  table(Context, Error_Prev, Block_Factor)
)

print(n_all)


###############################################################
# 2.8. ESTIMATED MARGINAL MEANS AND PLOTTING
###############################################################

# Three-way interaction: Context × Error_Prev × Block_Factor
# Back-transformed estimated marginal means; CIs omitted from plots
# Within-block trial position held at its standardized mean

rg_all <- update(
  ref_grid(
    fds_model_all,
    at = list(trial_in_block_z = 0)
  ),
  tran = "log"
)

p_emm_all <- emmip(
  rg_all,
  Error_Prev ~ Context | Block_Factor,
  CIs = FALSE,
  type = "response"
) +
  scale_color_manual(
    values = c("Success" = "grey60", "Failure" = "black")
  ) +
  labs(
    title = "Model 2 - All finger responses",
    x = "Context",
    y = "MEP amplitude in FDS (µV)",
    color = "Previous outcome"
  ) +
  theme_classic(base_size = 14)

print(p_emm_all)
