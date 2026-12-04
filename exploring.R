###############################################################
# LMM - FDI & FDS: FLEXIBLE CONTEXT ANALYSIS
###############################################################

library(tidyverse)
library(lme4)
library(lmerTest)
library(emmeans)
library(patchwork)


###############################################################
# 0. ANALYSIS SETTINGS
###############################################################

# Select between 2 and 5 contexts
# Available: "1", "10", "2", "20", "00"

CONTEXTS <- c("20", "00")

# Include previous error in the model and plot?

INCLUDE_ERROR <- TRUE

# Plot blocks separately?
# TRUE: separate panels for blocks 2, 4 and 6
# FALSE: estimated marginal means across blocks

SEPARATE_BLOCKS <- TRUE

# Show 95% confidence intervals?

SHOW_CI <- FALSE

###############################################################
# 1. DATA IMPORT
###############################################################

df <- read.csv(
  "~/pCloud Sync/Obsidian-Vault/Manuscripts/Manuscript_TMS-GKg/data/df_gkg-tms_2.csv",
  colClasses = c(context = "character")
)


###############################################################
# 2. GENERAL PREPROCESSING
###############################################################

# Validate selected contexts

stopifnot(
  length(CONTEXTS) >= 2,
  length(CONTEXTS) <= 5,
  !anyDuplicated(CONTEXTS),
  all(CONTEXTS %in% c("1", "10", "2", "20", "00"))
)


df_base <- df %>%
  filter(type_block == "Pulse") %>%
  group_by(volunteer, block_info) %>%
  mutate(trial_in_block = trial - min(trial) + 1) %>%
  ungroup() %>%
  mutate(
    # Restore context 00
    context = trimws(as.character(context)),
    context = recode(context, "0" = "00")
  ) %>%
  filter(
    block_info %in% c(2, 4, 6),
    context %in% CONTEXTS
  ) %>%
  mutate(
    Context = factor(
      context,
      levels = CONTEXTS
    ),

    Error_Prev = factor(
      last_random_was_error,
      levels = c(0, 1),
      labels = c("Success", "Failure")
    ),

    Block_Factor = factor(
      block_info,
      levels = c(2, 4, 6)
    ),

    volunteer = factor(volunteer),

    # Numeric dummies for uncorrelated random slopes
    E_error = as.numeric(Error_Prev == "Failure"),
    B4      = as.numeric(block_info == 4),
    B6      = as.numeric(block_info == 6)
  )


###############################################################
# 3. MUSCLE-SPECIFIC PREPROCESSING
###############################################################

prepare_data <- function(data, muscle) {

  mep_col <- paste0("MEPpp_", muscle, "_µV")

  data <- data %>%
    mutate(
      MEP = .data[[mep_col]]
    ) %>%
    filter(
      is.finite(MEP),
      MEP > 0
    ) %>%
    mutate(
      log_MEP = log(MEP)
    ) %>%
    drop_na(
      volunteer,
      Context,
      Block_Factor,
      log_MEP,
      trial_in_block
    )

  # Remove missing previous outcomes only when error is modeled

  if (INCLUDE_ERROR) {

    data <- data %>%
      drop_na(Error_Prev)

  }

  # Standardize trial position

  data <- data %>%
    mutate(
      trial_in_block_z = as.numeric(scale(trial_in_block))
    ) %>%
    droplevels()

  # Check available levels

  stopifnot(
    nlevels(data$Context) == length(CONTEXTS),
    nlevels(data$Block_Factor) == 3
  )

  if (INCLUDE_ERROR) {

    stopifnot(nlevels(data$Error_Prev) == 2)

  }

  # Create k-1 context dummies for k context levels

  for (ctx in CONTEXTS[-1]) {

    dummy_name <- paste0("C_", ctx)

    data[[dummy_name]] <- as.numeric(
      data$Context == ctx
    )

  }

  return(data)

}


# Prepare independent datasets for FDI and FDS

df_FDI <- prepare_data(df_base, "FDI")
df_FDS <- prepare_data(df_base, "FDS")


###############################################################
# 4. NUMBER OF OBSERVATIONS
###############################################################

print_counts <- function(data, muscle) {

  cat("\n========================================\n")
  cat("NUMBER OF MEPS:", muscle, "\n")
  cat("========================================\n")

  cat("Total MEPs:", nrow(data), "\n")
  cat("Participants:", n_distinct(data$volunteer), "\n\n")

  print(table(data$Context))

  if (INCLUDE_ERROR) {

    print(with(
      data,
      table(Context, Error_Prev, Block_Factor)
    ))

  } else {

    print(with(
      data,
      table(Context, Block_Factor)
    ))

  }

}


print_counts(df_FDI, "FDI")
print_counts(df_FDS, "FDS")


###############################################################
# 5. AUTOMATIC MODEL FORMULA
###############################################################

# Fixed effects

if (INCLUDE_ERROR) {

  fixed_effects <- paste(
    "Context * Error_Prev * Block_Factor",
    "+ trial_in_block_z"
  )

} else {

  fixed_effects <- paste(
    "Context * Block_Factor",
    "+ trial_in_block_z"
  )

}


# Context-specific random slopes

context_slopes <- paste0("C_", CONTEXTS[-1])


# Random effects

random_slopes <- c(
  context_slopes,
  if (INCLUDE_ERROR) "E_error",
  "B4",
  "B6",
  "trial_in_block_z"
)


random_effects <- paste(
  "(1 +",
  paste(random_slopes, collapse = " + "),
  "|| volunteer)"
)


# Complete model formula

model_formula <- as.formula(
  paste(
    "log_MEP ~",
    fixed_effects,
    "+",
    random_effects
  )
)


cat("\n=== MODEL FORMULA - FDI AND FDS ===\n")

print(model_formula)


###############################################################
# 6. LINEAR MIXED EFFECTS MODELS
###############################################################

ctrl <- lmerControl(
  optimizer = "bobyqa",
  optCtrl = list(maxfun = 2e5)
)


# FDI model

cat("\n=== FITTING FDI MODEL ===\n")

fdi_model <- lmer(
  formula = model_formula,
  data = df_FDI,
  REML = TRUE,
  control = ctrl
)


# FDS model

cat("\n=== FITTING FDS MODEL ===\n")

fds_model <- lmer(
  formula = model_formula,
  data = df_FDS,
  REML = TRUE,
  control = ctrl
)


###############################################################
# 7. TYPE III ANOVA
###############################################################

cat("\n========================================\n")
cat("TYPE III ANOVA - FDI\n")
cat("========================================\n")

anova_FDI <- anova(
  fdi_model,
  type = 3,
  ddf = "Satterthwaite"
)

print(anova_FDI)


cat("\n========================================\n")
cat("TYPE III ANOVA - FDS\n")
cat("========================================\n")

anova_FDS <- anova(
  fds_model,
  type = 3,
  ddf = "Satterthwaite"
)

print(anova_FDS)


###############################################################
# 8. AUTOMATIC PLOT FORMULA
###############################################################

if (INCLUDE_ERROR) {

  if (SEPARATE_BLOCKS) {

    plot_formula <- Context ~ Error_Prev | Block_Factor

  } else {

    plot_formula <- Context ~ Error_Prev

  }

} else {

  if (SEPARATE_BLOCKS) {

    plot_formula <- ~ Context | Block_Factor

  } else {

    plot_formula <- ~ Context

  }

}


###############################################################
# 9. FUNCTION TO CREATE EMM PLOTS
###############################################################

create_emm_plot <- function(model, muscle) {

  p <- emmip(
    model,
    plot_formula,
    at = list(trial_in_block_z = 0),
    CIs = SHOW_CI,
    tran = "log",
    type = "response",
    weights = "equal"
  ) +
    labs(
      title = muscle,
      x = if (INCLUDE_ERROR) "Previous outcome" else "Context",
      y = "MEP amplitude (µV)",
      color = "Context"
    ) +
    theme_classic(base_size = 14) +
    theme(
      plot.title = element_text(
        face = "bold",
        hjust = 0
      ),
      legend.position = "top",
      strip.background = element_blank(),
      strip.text = element_text(face = "bold")
    )


  # Use black and grey when comparing two contexts
  # Use default colors when comparing more than two contexts

  if (INCLUDE_ERROR && length(CONTEXTS) == 2) {

    p <- p +
      scale_color_manual(
        values = setNames(
          c("black", "grey60"),
          CONTEXTS
        )
      )

  }


  # Customize block labels

  if (SEPARATE_BLOCKS) {

    p <- p +
      facet_wrap(
        ~ Block_Factor,
        nrow = 1,
        labeller = labeller(
          Block_Factor = function(x) paste("Block:", x)
        )
      )

  }


  # Remove legend when previous error is not included

  if (!INCLUDE_ERROR) {

    p <- p +
      theme(legend.position = "none")

  }


  return(p)

}


###############################################################
# 10. INDIVIDUAL EMM PLOTS
###############################################################

p_FDI <- create_emm_plot(
  fdi_model,
  "FDI"
)

p_FDS <- create_emm_plot(
  fds_model,
  "FDS"
)


###############################################################
# 11. COMBINED PLOT - FDI AND FDS
###############################################################

p_combined <- (p_FDI / p_FDS) +
  plot_layout(
    guides = "collect",
    heights = c(1, 1)
  ) &
  theme(
    legend.position = "top"
  )

print(p_combined)


###############################################################
# 12. SAVE FIGURE (OPTIONAL)
###############################################################

# ggsave(
#   filename = "MEP_contexts_FDI_FDS.png",
#   plot = p_combined,
#   width = if (SEPARATE_BLOCKS) 12 else 6,
#   height = 8,
#   units = "in",
#   dpi = 600
# )