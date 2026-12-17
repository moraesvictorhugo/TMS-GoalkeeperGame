from pathlib import Path

import numpy as np
import pandas as pd


SOURCE_COLUMNS = [
    "volunteer",
    "trial",
    "response_time",
    "volunteer_choice",
    "stochastic_chain",
    "result",
    "last_random_was_error",
    "context",
    "block_info",
    "type_block",
    "MEPpp_FDI_µV",
    "MEPpp_FDS_µV",
    "relMean_MEPpp_FDI",
    "relMean_MEPpp_FDS",
]

MEP_COLUMNS = [
    "MEPpp_FDI_µV",
    "MEPpp_FDS_µV",
    "relMean_MEPpp_FDI",
    "relMean_MEPpp_FDS",
]

GROUP = ["volunteer", "block_info"]


def read_trial_source(path):
    """Lê o CSV oficial preservando os códigos de contexto como texto."""
    df = pd.read_csv(
        Path(path).expanduser(),
        dtype="string",
    )

    missing = set(SOURCE_COLUMNS) - set(df.columns)

    if missing:
        raise ValueError(f"Colunas ausentes: {sorted(missing)}")

    # Padronizar espaços e células vazias.
    return df.apply(
        lambda column: column.str.strip().replace("", pd.NA)
    )


def prepare_trial_table(source):
    """
    Organiza as tentativas e retorna:
        organized: nova tabela;
        audit: contagens para conferência.

    O DataFrame recebido não é modificado.
    Nenhum arquivo é exportado.
    """
    df = source.copy()
    n_source = len(df)

    # Remover somente linhas sem conteúdo de tentativa.
    # A linha residual do CSV contém apenas last_random_was_error = 0.
    trial_columns = [
        column
        for column in SOURCE_COLUMNS
        if column != "last_random_was_error"
    ]

    empty_trial = df[trial_columns].isna().all(axis=1)
    df = df.loc[~empty_trial].copy()

    # Não remover silenciosamente tentativas com informações essenciais ausentes.
    required = GROUP + [
        "trial",
        "stochastic_chain",
        "volunteer_choice",
        "result",
    ]

    if df[required].isna().any().any():
        raise ValueError(
            "Uma tentativa tem identificador, evento, resposta "
            "ou resultado ausente. Confira a origem."
        )

    # Tipos numéricos com suporte a valores ausentes.
    integer_columns = [
        "trial",
        "block_info",
        "stochastic_chain",
        "volunteer_choice",
        "last_random_was_error",
    ]

    for column in integer_columns:
        df[column] = pd.to_numeric(
            df[column], errors="raise"
        ).astype("Int64")

    for column in ["response_time"] + MEP_COLUMNS:
        df[column] = pd.to_numeric(
            df[column], errors="raise"
        ).astype("Float64")

    # Converter os segundos da origem para milissegundos na nova tabela.
    df = df.rename(columns={"response_time": "response_time_ms"})
    df["response_time_ms"] = df["response_time_ms"] * 1000

    # Conferir códigos conhecidos.
    allowed = {
        "block_info": {1, 2, 3, 4, 5, 6},
        "stochastic_chain": {0, 1, 2},
        "volunteer_choice": {0, 1, 2},
        "last_random_was_error": {0, 1},
        "result": {"correct", "incorrect"},
    }

    for column, values in allowed.items():
        if not df[column].dropna().isin(values).all():
            raise ValueError(f"Valores inesperados em {column}.")

    if df.duplicated(["volunteer", "trial"]).any():
        raise ValueError("Existem duplicatas de volunteer + trial.")

    # Todas as reconstruções ocorrem antes de qualquer filtro por medida.
    df = df.sort_values(
        GROUP + ["trial"],
        kind="stable",
    ).reset_index(drop=True)

    step = df.groupby(
        GROUP, sort=False
    )["trial"].diff()

    if step.dropna().ne(1).any():
        raise ValueError(
            "Há trials não consecutivos dentro de um bloco. "
            "Confira a origem antes de reconstruir o histórico."
        )

    # Conferir e padronizar presença de pulso.
    observed_type = df["type_block"].str.lower()

    expected_type = pd.Series(
        np.where(
            df["block_info"].isin([2, 4, 6]),
            "pulse",
            "nopulse",
        ),
        index=df.index,
        dtype="string",
    )

    if (
        observed_type.isna()
        | observed_type.ne(expected_type)
    ).any():
        raise ValueError("block_info e type_block são incompatíveis.")

    df["type_block"] = df["block_info"].map({
        1: "noPulse",
        2: "Pulse",
        3: "noPulse",
        4: "Pulse",
        5: "noPulse",
        6: "Pulse",
    }).astype("string")

    # Posição e evento anterior dentro de participante/bloco.
    df["trial_in_block"] = (
        df.groupby(GROUP, sort=False)
        .cumcount()
        .add(1)
        .astype("Int64")
    )

    df["previous_event"] = (
        df.groupby(GROUP, sort=False)["stochastic_chain"]
        .shift(1)
        .astype("Int64")
    )

    df["response_finger"] = df["volunteer_choice"].map({
        0: "index",
        1: "middle",
        2: "ring",
    }).astype("string")

    # Conferir o resultado original usando evento e resposta.
    correct = df["volunteer_choice"].eq(df["stochastic_chain"])

    expected_result = pd.Series(
        np.where(correct, "correct", "incorrect"),
        index=df.index,
        dtype="string",
    )

    if df["result"].ne(expected_result).any():
        raise ValueError(
            "result é incompatível com volunteer_choice "
            "e stochastic_chain."
        )

    # Rebuild context from prior events in the SAME participant and block.
    # Never reuse the stored context label: it may contain boundary leakage.
    original_context = df["context"].replace({"0": "00"}).copy()
    two_events_back = (
        df.groupby(GROUP, sort=False)["stochastic_chain"]
        .shift(2)
        .astype("Int64")
    )
    df["context"] = pd.Series(pd.NA, index=df.index, dtype="string")

    # Contexts 1 and 2 need one preceding event. Contexts ending in 0 need two.
    # The current event is not part of the context assigned to its own trial.
    df.loc[df["previous_event"].eq(1), "context"] = "1"
    df.loc[df["previous_event"].eq(2), "context"] = "2"
    for earlier_event in (0, 1, 2):
        formed = df["previous_event"].eq(0) & two_events_back.eq(earlier_event)
        df.loc[formed, "context"] = f"{earlier_event}0"

    context_changed = (
        original_context.isna().ne(df["context"].isna())
        | original_context.ne(df["context"]).fillna(False)
    )

    if not df["context"].dropna().isin(
        ["1", "10", "2", "20", "00"]
    ).all():
        raise ValueError("Código de contexto inesperado.")

    df["context_status"] = pd.Series(
        np.where(
            df["context"].isna(),
            "not_formed",
            "formed",
        ),
        index=df.index,
        dtype="string",
    )

    # Usar a classificação original somente na auditoria em memória.
    original_error = df["last_random_was_error"].copy()

    # A tentativa atual é 2 ou 0, imediatamente após um evento 1.
    df["is_random_transition"] = (
        df["previous_event"].eq(1)
        & df["stochastic_chain"].isin([0, 2])
    ).fillna(False).astype("boolean")

    # Resultado apenas da tentativa de transição:
    # 0 = acerto; 1 = erro; NA = não é uma transição aleatória.
    df["random_transition_error"] = (
        (~correct)
        .astype("Int64")
        .where(df["is_random_transition"], pd.NA)
    )

    # Identificar qual transição originou o estado vigente.
    df["last_random_transition_trial"] = (
        df["trial"]
        .where(df["is_random_transition"])
        .groupby(
            [df[column] for column in GROUP],
            sort=False,
        )
        .ffill()
        .astype("Int64")
    )

    # Atualizar na própria tentativa da transição.
    # Não transportar o histórico entre blocos.
    # Antes da primeira transição do bloco, manter NA.
    df["last_random_was_error"] = (
        df.groupby(GROUP, sort=False)["random_transition_error"]
        .ffill()
        .astype("Int64")
    )

    df["trials_since_random_transition"] = (
        df["trial"] - df["last_random_transition_trial"]
    ).astype("Int64")

    # NA quando uma das duas classificações estiver ausente.
    comparison = (
        df["last_random_was_error"]
        .eq(original_error)
        .astype("boolean")
    )

    # Marcar as medidas sem pulso como não aplicáveis.
    # Os valores originais permanecem disponíveis no CSV de origem.
    pulse = df["type_block"].eq("Pulse")

    for column in MEP_COLUMNS:
        df.loc[~pulse, column] = pd.NA

    # Não aplicar novos critérios de exclusão.
    # Interromper se aparecer um valor incompatível com estas medidas.
    for column in ["response_time_ms"] + MEP_COLUMNS:
        present = df[column].dropna()

        if not (
            np.isfinite(present.astype(float))
            & present.gt(0)
        ).all():
            raise ValueError(
                f"Valores não finitos ou não positivos em {column}."
            )

    # Situação das amplitudes disponíveis para análise.
    for muscle in ["FDI", "FDS"]:
        column = f"MEPpp_{muscle}_µV"

        status = pd.Series(
            "not_applicable",
            index=df.index,
            dtype="string",
        )

        status.loc[pulse & df[column].isna()] = "missing_or_excluded"
        status.loc[pulse & df[column].notna()] = "valid"

        df[f"mep_{muscle.lower()}_status"] = status

    df["rt_status"] = pd.Series(
        np.where(
            df["response_time_ms"].isna(),
            "missing_or_excluded",
            "valid",
        ),
        index=df.index,
        dtype="string",
    )

    # Ordem das colunas na nova tabela.
    ordered = [
        "volunteer",
        "block_info",
        "type_block",
        "trial",
        "trial_in_block",
        "stochastic_chain",
        "previous_event",
        "context",
        "context_status",
        "volunteer_choice",
        "response_finger",
        "result",
        "response_time_ms",
        "rt_status",
        "is_random_transition",
        "random_transition_error",
        "last_random_was_error",
        "last_random_transition_trial",
        "trials_since_random_transition",
        "MEPpp_FDI_µV",
        "mep_fdi_status",
        "MEPpp_FDS_µV",
        "mep_fds_status",
        "relMean_MEPpp_FDI",
        "relMean_MEPpp_FDS",
    ]

    # Preservar eventuais colunas adicionais da origem.
    extras = [
        column
        for column in df.columns
        if column not in ordered
    ]

    audit = {
        "source_rows": n_source,
        "empty_rows_removed": int(empty_trial.sum()),
        "output_rows": len(df),
        "participants": df["volunteer"].nunique(),
        "participant_blocks": df.groupby(GROUP).ngroups,
        "context_labels_different": int(context_changed.sum()),
        "contexts_formed": int(df["context"].notna().sum()),
        "contexts_not_formed": int(df["context"].isna().sum()),
        "random_transitions": int(df["is_random_transition"].sum()),
        "error_labels_compared": int(comparison.notna().sum()),
        "error_labels_different": int(comparison.eq(False).sum()),
        "error_labels_not_comparable": int(comparison.isna().sum()),
    }

    return df[ordered + extras], audit
