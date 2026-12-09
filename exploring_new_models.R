###############################################################
# LINEAR MIXED EFFECTS MODELS - MEPs FDI ANALYSIS
# Order: Robust model > Simplest model > Aggregated RM-ANOVA
###############################################################


###############################################################
# 1. PACKAGES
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
# 2. DATA IMPORT
###############################################################

df <- read.csv("~/pCloud Sync/Obsidian-Vault/Manuscripts/Manuscript_TMS-GKg/data/df_gkg-tms_2.csv")

###############################################################
# 3. FDI - PREPROCESSING
###############################################################

df_FDI <- df %>%
  filter(type_block == "Pulse") %>%
  group_by(volunteer, block_info) %>%
  mutate(trial_in_block = trial - min(trial) + 1) %>%
  ungroup() %>%
  select(volunteer, trial, block_info, MEPpp_FDI_µV,
         context, last_random_was_error, trial_in_block, volunteer_choice) %>%
  drop_na() %>%
  mutate(
    log_MEP_FDI    = log(MEPpp_FDI_µV),

    Predictability = ifelse(context %in% c(1, 10),
                            "Unpredictable", "Predictable"),
    Predictability = factor(Predictability,
                            levels = c("Predictable", "Unpredictable")),

    Error_Prev     = factor(last_random_was_error,
                            levels = c(0, 1),
                            labels = c("Success", "Failure")),

    Block_Factor   = factor(block_info, levels = c(2, 4, 6)),
    volunteer      = factor(volunteer),
    response_finger = factor(volunteer_choice,
                            levels = c(0, 1, 2),
                            labels = c("index", "middle", "ring")),
    # Numeric dummies for uncorrelated random slopes (|| syntax)
    P_unpred = as.numeric(Predictability == "Unpredictable"),
    E_error  = as.numeric(Error_Prev == "Failure"),
    B4       = as.numeric(block_info == 4),
    B6       = as.numeric(block_info == 6),

    trial_in_block_z = as.numeric(scale(trial_in_block))
  ) %>%
  filter(block_info %in% c(2, 4, 6))

table(df_FDI$Predictability, df_FDI$Error_Prev)


###############################################################
#                                                             #
#                      TESTTING MODEL                         #
#                                                             #
###############################################################

###############################################################
# 4. FDI - TESTING MODEL (random intercept + uncorrelated slopes)
###############################################################

cat("\n=== FITTING ROBUST MODEL FDI (random slopes) ===\n")

ctrl <- lmerControl(optimizer = "bobyqa", optCtrl = list(maxfun = 2e5))

# Model
fdi_model <- lmer(
  log_MEP_FDI ~ Predictability * Error_Prev * response_finger * Block_Factor +
    (1 + Predictability + Error_Prev + response_finger | volunteer),
  data = df_FDI, REML = TRUE, control = ctrl
)

print(summary(fdi_model))

cat("\n=== TYPE III ANOVA - FDI ROBUST MODEL ===\n")
print(anova(fdi_model, type = 3))

# ========================================
# DIAGNOSTICS
# ========================================

# --- 1. Computational fit ---
cat("\n=== SINGULAR FIT CHECK - FDI MODEL ===\n")
print(isSingular(fdi_model))

# Convergence (was missing!)
cat("\n=== CONVERGENCE MESSAGES ===\n")
print(fdi_model@optinfo$conv$lme4$messages)

# --- 2. Variance structure ---
cat("\n=== VARIANCE COMPONENTS ===\n")
print(VarCorr(fdi_model))

# --- 3. Assumptions (plot) ---
p <- plot(check_model(fdi_model))