# Contagem de trials e dedos nas células da análise de FDI
library(dplyr)
library(tidyr)

arquivo <- "~/pCloud Sync/Obsidian-Vault/Manuscripts/Manuscript_TMS-GKg/data/df_gkg-tms_2.csv"
df <- read.csv(arquivo, check.names = FALSE, colClasses = c(context = "character"))
contextos <- c("1", "10", "2", "20", "00")
blocos <- c(2, 4, 6)

# Mantém a classificação original para reproduzir as células do manuscrito.
# A escolha do dedo e o RT não são critérios de exclusão do FDI.
base_fdi <- df |>
  filter(type_block == "Pulse", block_info %in% blocos) |>
  transmute(
    volunteer, trial, Block_Factor = block_info,
    ctx = case_when(context == "0" ~ "00", context == "" ~ NA_character_,
                    TRUE ~ context),
    Predictability = case_when(
      ctx %in% c("1", "10") ~ "Unpredictable",
      ctx %in% c("2", "20", "00") ~ "Predictable"),
    Error_Prev = factor(last_random_was_error, 0:1, c("Success", "Failure")),
    Finger = factor(volunteer_choice, 0:2, c("index", "middle", "ring")),
    sem_RT = is.na(response_time),
    MEP = MEPpp_FDI_µV,
    # Motivos mutuamente exclusivos, em ordem de prioridade
    motivo = case_when(
      is.na(ctx) ~ "sem_contexto",
      is.na(Error_Prev) ~ "sem_desfecho",
      is.na(MEP) ~ "sem_MEP",
      !is.finite(MEP) | MEP <= 0 ~ "MEP_invalido",
      TRUE ~ "incluido"),
    valido = motivo == "incluido"
  )

stopifnot(nrow(base_fdi) > 0, !anyNA(base_fdi[c("volunteer", "trial")]),
          !anyDuplicated(base_fdi[c("volunteer", "Block_Factor", "trial")]),
          all(na.omit(base_fdi$ctx) %in% contextos))

df_FDI <- filter(base_fdi, valido)
exclusoes <- count(base_fdi, motivo)
trials_excluidos <- filter(base_fdi, !valido)

# Cada linha do CSV de entrada conta uma vez. Percentuais com denominador
# zero ficam NA. As frequências de dedos usam só escolhas conhecidas.
resumo <- function(dados, ...) {
  dados |>
    group_by(...) |>
    summarise(
      n_total = sum(!is.na(motivo)),
      n_incluidos = sum(valido, na.rm = TRUE),
      n_excluidos = n_total - n_incluidos,
      sem_contexto = sum(motivo == "sem_contexto", na.rm = TRUE),
      sem_desfecho = sum(motivo == "sem_desfecho", na.rm = TRUE),
      sem_MEP = sum(motivo == "sem_MEP", na.rm = TRUE),
      MEP_invalido = sum(motivo == "MEP_invalido", na.rm = TRUE),
      n_sem_RT = sum(valido & sem_RT, na.rm = TRUE),
      n_index = sum(valido & Finger == "index", na.rm = TRUE),
      n_middle = sum(valido & Finger == "middle", na.rm = TRUE),
      n_ring = sum(valido & Finger == "ring", na.rm = TRUE),
      .groups = "drop"
    ) |>
    mutate(
      n_dedo = n_index + n_middle + n_ring,
      n_sem_dedo = n_incluidos - n_dedo,
      pct_excluidos = 100 * n_excluidos / na_if(n_total, 0L),
      pct_index = 100 * n_index / na_if(n_dedo, 0L),
      pct_middle = 100 * n_middle / na_if(n_dedo, 0L),
      pct_ring = 100 * n_ring / na_if(n_dedo, 0L)
    )
}

por_bloco <- resumo(base_fdi, volunteer, Block_Factor)
# Ensaios sem contexto ou desfecho só entram na auditoria acima.
# A grade inclui combinações vazias, sem cruzar contextos com a classe errada.
grade <- base_fdi |>
  filter(!is.na(ctx), !is.na(Error_Prev)) |>
  complete(volunteer = unique(base_fdi$volunteer), Block_Factor = blocos,
           ctx = contextos, Error_Prev) |>
  mutate(Predictability = if_else(ctx %in% c("1", "10"),
                                  "Unpredictable", "Predictable"))

por_participante_contexto <- resumo(grade, volunteer, Block_Factor,
                                    Predictability, Error_Prev, ctx)
por_contexto <- resumo(grade, Block_Factor, Predictability, Error_Prev, ctx)
por_participante <- resumo(grade, volunteer, Block_Factor, Predictability, Error_Prev)
por_celula <- resumo(grade, Block_Factor, Predictability, Error_Prev)
por_condicao <- resumo(grade, Predictability, Error_Prev)
contagens <- por_contexto |>
  select(Block_Factor, Predictability, Error_Prev, ctx, n_incluidos) |>
  pivot_wider(names_from = ctx, values_from = n_incluidos, names_prefix = "ctx_")
# NA na tabela larga indica combinação estruturalmente impossível.
stopifnot(sum(por_participante_contexto$n_incluidos) == nrow(df_FDI),
          sum(por_bloco$n_total) == nrow(base_fdi))

# Análise exploratória. Compara as 12 células dentro de cada participante.
# Um teste global por dedo, com ajuste de Holm entre os três testes.
testar_dedos <- function(tabela) {
  longo <- tabela |>
    mutate(celula = interaction(Block_Factor, Predictability, Error_Prev)) |>
    select(volunteer, celula, pct_index, pct_middle, pct_ring) |>
    pivot_longer(starts_with("pct_"), names_to = "dedo", values_to = "pct")
  stopifnot(!anyNA(longo$pct))
  longo |>
    group_by(dedo) |>
    summarise(teste = list(friedman.test(pct, celula, volunteer)), .groups = "drop") |>
    transmute(dedo, chi2 = sapply(teste, function(x) x$statistic),
              gl = sapply(teste, function(x) x$parameter),
              p = sapply(teste, function(x) x$p.value),
              p_Holm = p.adjust(p, "holm"))
}

testes <- testar_dedos(por_participante)
# Sensibilidade restrita aos trials com RT registrado
testes_com_RT <- grade |>
  mutate(valido = valido & !sem_RT) |>
  resumo(volunteer, Block_Factor, Predictability, Error_Prev) |>
  testar_dedos()

print(exclusoes)
print(contagens)
print(select(por_celula, Block_Factor, Predictability, Error_Prev,
             n_incluidos, n_excluidos, starts_with("pct_")))
print(testes)
print(testes_com_RT)
# No Positron, abra por_participante_contexto para as 480 combinações.
