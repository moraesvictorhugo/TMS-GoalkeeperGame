###############################################################
# Additional analysis for submission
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
# 3. DATAFRAME FORMATATION
###############################################################
df_FDI <- df %>%
  filter(type_block == "Pulse") %>%
  group_by(volunteer, block_info) %>%
  mutate(trial_in_block = trial - min(trial) + 1) %>%
  ungroup() %>%
  select(volunteer, trial, block_info, MEPpp_FDI_µV,
         context, last_random_was_error, trial_in_block) %>%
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

    # Numeric dummies for uncorrelated random slopes (|| syntax)
    P_unpred = as.numeric(Predictability == "Unpredictable"),
    E_error  = as.numeric(Error_Prev == "Failure"),
    B4       = as.numeric(block_info == 4),
    B6       = as.numeric(block_info == 6),

    trial_in_block_z = as.numeric(scale(trial_in_block))
  ) %>%
  filter(block_info %in% c(2, 4, 6))

##########################################################################
# 4. Number of trials for each context, participant, block, and exclusions
##########################################################################
dat_fdi <- df_FDI %>%
  mutate(ctx = recode(as.character(context), "0" = "00"),
         Finger = factor(ifelse(volunteer_choice == 0, "index", "other"),
                         levels = c("other", "index")))

# trials por célula e contexto (repita agrupando também por volunteer)
dat_fdi %>%
  count(Block_Factor, Predictability, Error_Prev, ctx) %>%
  pivot_wider(names_from = ctx, values_from = n, values_fill = 0)

# % de respostas com o indicador em cada célula
dat_fdi %>%
  group_by(Block_Factor, Predictability, Error_Prev) %>%
  summarise(n = n(), pct_index = 100 * mean(Finger == "index"), .groups = "drop")
