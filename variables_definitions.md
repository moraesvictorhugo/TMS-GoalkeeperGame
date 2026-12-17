| Variável | Tipo / unidade | Definição |
|---|---|---|
| `volunteer` | Texto | Identificador original do participante. |
| `block_info` | Inteiro | Bloco experimental, de 1 a 6. |
| `type_block` | Texto | `Pulse` nos blocos 2, 4 e 6; `noPulse` nos blocos 1, 3 e 5. |
| `trial` | Inteiro | Número original da tentativa, sem renumeração. |
| `trial_in_block` | Inteiro | Posição da tentativa dentro do bloco, começando em 1. Calculada com todas as tentativas presentes. |
| `stochastic_chain` | Inteiro | Evento produzido pelo algoritmo: `0`, `1` ou `2`. |
| `previous_event` | Inteiro | Evento da tentativa imediatamente anterior no mesmo participante/bloco. Ausente na primeira tentativa do bloco. |
| `context` | Texto | Contexto original: `"1"`, `"10"`, `"2"`, `"20"` ou `"00"`. O código original `0` é padronizado para `"00"`. |
| `context_status` | Texto | `formed` quando há contexto; `not_formed` quando ainda não foi formado no começo do bloco. |
| `volunteer_choice` | Inteiro | Resposta original do participante: `0`, `1` ou `2`. |
| `response_finger` | Texto | Dedo correspondente à resposta: `0 = index`, `1 = middle`, `2 = ring`. |
| `result` | Texto | Resultado da tentativa atual: `correct` se resposta e evento forem iguais; `incorrect` se forem diferentes. |
| `response_time_ms` | Milissegundos | Tempo de resposta convertido de segundos para milissegundos: `response_time` do CSV original × 1000. Ausências originais são preservadas; nenhuma nova exclusão é aplicada. |
| `rt_status` | Texto | `valid` quando o tempo está disponível; `missing_or_excluded` quando está ausente na origem. |
| `is_random_transition` | Booleano | Verdadeiro quando o evento atual é `0/2` imediatamente após um evento `1`, dentro do mesmo bloco. |
| `random_transition_error` | Inteiro | Resultado da transição atual: `0 = sucesso`, `1 = erro`. Ausente nas tentativas que não são transições aleatórias. |
| `last_random_was_error` | Inteiro | Resultado da transição aleatória mais recente, **incluindo a tentativa atual**. Atualizado na própria transição e mantido até a próxima. Ausente antes da primeira transição do bloco. |
| `last_random_transition_trial` | Inteiro | Número original do trial da transição que originou a classificação vigente. Ausente antes da primeira transição do bloco. |
| `trials_since_random_transition` | Inteiro | Quantidade de trials desde essa transição. Zero na própria tentativa; ausente antes da primeira transição do bloco. |
| `MEPpp_FDI_µV` | µV | Amplitude pico a pico original de FDI nos blocos com pulso. Ausente nos blocos sem pulso e nas exclusões/ausências originais. |
| `mep_fdi_status` | Texto | Situação da amplitude de FDI: `valid`, `missing_or_excluded` ou `not_applicable`. |
| `MEPpp_FDS_µV` | µV | Amplitude pico a pico original de FDS nos blocos com pulso. Ausente nos blocos sem pulso e nas exclusões/ausências originais. |
| `mep_fds_status` | Texto | Situação da amplitude de FDS: `valid`, `missing_or_excluded` ou `not_applicable`. |
| `relMean_MEPpp_FDI` | Adimensional | Normalização de FDI já existente no CSV, sem recálculo. Ausente nos blocos sem pulso. |
| `relMean_MEPpp_FDS` | Adimensional | Normalização de FDS já existente no CSV, sem recálculo. Ausente nos blocos sem pulso. |
