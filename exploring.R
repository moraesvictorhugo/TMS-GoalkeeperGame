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


# Include response finger in the model and plot?

INCLUDE_FINGER <- FALSE


# Include interactions between response finger and other factors?
# TRUE: full factorial model including response finger
# FALSE: response finger as an additive fixed effect
# Ignored when INCLUDE_FINGER = FALSE

FINGER_INTERACTIONS <- TRUE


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


# Include response finger when requested

if (INCLUDE_FINGER) {

  df_base <- df_base %>%
    mutate(
      response_finger = factor(
        volunteer_choice,
        levels = c(0, 1, 2),
        labels = c("index", "middle", "ring")
      ),

      # Numeric dummies for uncorrelated random slopes
      # Index finger is the reference level

      F_middle = as.numeric(response_finger == "middle"),
      F_ring   = as.numeric(response_finger == "ring")
    )

}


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


  # Remove missing response fingers only when finger is modeled

  if (INCLUDE_FINGER) {

    data <- data %>%
      drop_na(response_finger)

  }


  # Standardize trial position

  data <- data %>%
    mutate(
      trial_in_block_z = as.numeric(scale(trial_in_block))
    ) %>%
    droplevels()


  # Check available factor levels

  if (nlevels(data$Context) != length(CONTEXTS)) {

    stop(paste(muscle, "- Not all selected contexts are available."))

  }

  if (nlevels(data$Block_Factor) != 3) {

    stop(paste(muscle, "- Not all experimental blocks are available."))

  }

  if (INCLUDE_ERROR) {

    if (nlevels(data$Error_Prev) != 2) {

      stop(paste(muscle, "- Previous error has fewer than 2 levels."))

    }

  }

  if (INCLUDE_FINGER) {

    if (nlevels(data$response_finger) != 3) {

      stop(paste(muscle, "- Not all response fingers are available."))

    }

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


  # Observations per context

  print(table(data$Context))


  # Observations per response finger

  if (INCLUDE_FINGER) {

    cat("\nMEPs per response finger:\n")

    print(table(data$response_finger))

  }


  # Construct frequency table according to active factors

  count_factors <- c(
    "Context",
    if (INCLUDE_ERROR) "Error_Prev",
    if (INCLUDE_FINGER) "response_finger",
    "Block_Factor"
  )

  count_formula <- as.formula(
    paste(
      "~",
      paste(count_factors, collapse = " + ")
    )
  )

  counts <- xtabs(
    count_formula,
    data = data
  )

  cat("\nMEPs per combination of factors:\n")

  print(counts)


  # Warn about empty combinations of factors

  if (any(counts == 0)) {

    warning(
      paste(
        muscle,
        "- Some combinations of factors contain no observations.",
        "Some interaction effects or EMMs may not be estimable."
      ),
      call. = FALSE
    )

  }

}


print_counts(df_FDI, "FDI")
print_counts(df_FDS, "FDS")


###############################################################
# 5. AUTOMATIC MODEL FORMULA
###############################################################

# Base factorial structure

fixed_factors <- c(
  "Context",
  if (INCLUDE_ERROR) "Error_Prev",
  "Block_Factor"
)


# Include response finger in the factorial structure

if (INCLUDE_FINGER && FINGER_INTERACTIONS) {

  fixed_factors <- c(
    fixed_factors,
    "response_finger"
  )

}


# Construct factorial fixed effects

fixed_effects <- paste(
  fixed_factors,
  collapse = " * "
)


# Include response finger as an additive effect, if requested

if (INCLUDE_FINGER && !FINGER_INTERACTIONS) {

  fixed_effects <- paste(
    fixed_effects,
    "+ response_finger"
  )

}


# Include trial position as a covariate

fixed_effects <- paste(
  fixed_effects,
  "+ trial_in_block_z"
)


# Context-specific random slopes

context_slopes <- paste0(
  "C_",
  CONTEXTS[-1]
)


# Response finger random slopes

finger_slopes <- c(
  "F_middle",
  "F_ring"
)


# Construct random-effects structure

random_slopes <- c(
  context_slopes,
  if (INCLUDE_ERROR) "E_error",
  if (INCLUDE_FINGER) finger_slopes,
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

# Define the main plot structure

if (INCLUDE_ERROR) {

  # Context represented by lines
  # Previous outcome represented on the x-axis

  plot_terms <- "Context ~ Error_Prev"

} else {

  # Context represented on the x-axis

  plot_terms <- "~ Context"

}


# Define conditioning factors for separate panels

panel_factors <- c(
  if (INCLUDE_FINGER) "response_finger",
  if (SEPARATE_BLOCKS) "Block_Factor"
)


# Add conditioning factors to the plot formula

if (length(panel_factors) > 0) {

  plot_terms <- paste(
    plot_terms,
    "|",
    paste(panel_factors, collapse = " * ")
  )

}


plot_formula <- as.formula(plot_terms)


cat("\n=== PLOT FORMULA ===\n")

print(plot_formula)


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


  # Finger and block panels
  # Rows = response fingers
  # Columns = experimental blocks

  if (INCLUDE_FINGER && SEPARATE_BLOCKS) {

    p <- p +
      facet_grid(
        rows = vars(response_finger),
        cols = vars(Block_Factor),
        labeller = labeller(
          response_finger = function(x) paste("Finger:", x),
          Block_Factor = function(x) paste("Block:", x)
        )
      )

  }


  # Finger panels only

  if (INCLUDE_FINGER && !SEPARATE_BLOCKS) {

    p <- p +
      facet_wrap(
        ~ response_finger,
        nrow = 1,
        labeller = labeller(
          response_finger = function(x) paste("Finger:", x)
        )
      )

  }


  # Block panels only

  if (!INCLUDE_FINGER && SEPARATE_BLOCKS) {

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
    legend.position = if (INCLUDE_ERROR) "top" else "none"
  )


print(p_combined)


###############################################################
# 12. SAVE FIGURE (OPTIONAL)
###############################################################

# Automatically define figure dimensions

figure_width <- if (
  INCLUDE_FINGER || SEPARATE_BLOCKS
) 12 else 6

figure_height <- if (
  INCLUDE_FINGER && SEPARATE_BLOCKS
) 16 else 8


# ggsave(
#   filename = "MEP_contexts_FDI_FDS.png",
#   plot = p_combined,
#   width = figure_width,
#   height = figure_height,
#   units = "in",
#   dpi = 600
# )