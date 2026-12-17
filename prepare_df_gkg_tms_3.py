from pathlib import Path

from modules.prepare_trial_table import (
    prepare_trial_table,
    read_trial_source,
)

# Caminhos
DATA_DIR = Path(
    "~/pCloud Sync/Obsidian-Vault/Manuscripts/Manuscript_TMS-GKg/data"
).expanduser()

INPUT_FILE = DATA_DIR / "df_gkg-tms_2.csv"
OUTPUT_FILE = DATA_DIR / "df_gkg-tms_3.csv"


# Leitura e organização
df_source = read_trial_source(INPUT_FILE)

df_gkg_tms_3, audit = prepare_trial_table(df_source)


# Resumo da transformação
print("\nRESUMO DA PREPARAÇÃO")

for name, value in audit.items():
    print(f"{name}: {value}")


# Conferir quantidade de tentativas por participante e bloco
block_counts = (
    df_gkg_tms_3
    .groupby(["volunteer", "block_info"], sort=False)
    .size()
    .rename("n_trials")
)

print("\nTENTATIVAS POR PARTICIPANTE/BLOCO")
print(block_counts.to_string())


# Conferir situação das medidas
for column in ["mep_fdi_status", "mep_fds_status", "rt_status"]:
    print(f"\n{column}")
    print(df_gkg_tms_3[column].value_counts(dropna=False).to_string())


# Conferir primeiras tentativas de cada bloco
block_starts = (
    df_gkg_tms_3
    .groupby(["volunteer", "block_info"], sort=False)
    .head(4)
)

print("\nINÍCIO DOS BLOCOS — PRIMEIRAS 24 LINHAS")
print(
    block_starts[
        [
            "volunteer",
            "block_info",
            "trial",
            "trial_in_block",
            "stochastic_chain",
            "context",
            "context_status",
            "is_random_transition",
            "last_random_was_error",
        ]
    ]
    .head(24)
    .to_string(index=False)
)


# Exportação: descomente quando decidir gerar o arquivo.
df_gkg_tms_3.to_csv(OUTPUT_FILE, index=False, encoding="utf-8", na_rep="")
