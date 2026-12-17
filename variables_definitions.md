| Variável | Tipo / unidade | Definição |
|---|---|---|
| `volunteer` | Texto | Identificador original do participante. |
| `block_info` | Inteiro | Bloco experimental, de 1 a 6. |
| `type_block` | Texto | `Pulse` nos blocos 2, 4 e 6; `noPulse` nos blocos 1, 3 e 5. |
| `trial` | Inteiro | Número original da tentativa, sem renumeração. |
| `trial_in_block` | Inteiro | Posição da tentativa dentro do bloco, começando em 1. Calculada com todas as tentativas presentes. |
| `stochastic_chain` | Inteiro | Evento produzido pelo algoritmo: `0`, `1` ou `2`. |
| `previous_event` | Inteiro | Evento da tentativa imediatamente anterior no mesmo participante/bloco. Ausente na primeira tentativa do bloco. |
| `context` | Texto | Contexto reconstruído exclusivamente com eventos anteriores do mesmo participante e bloco. Evento anterior `1` ou `2` forma `"1"` ou `"2"`; evento anterior `0` exige também o penúltimo evento para formar `"00"`, `"10"` ou `"20"`. Ausente quando o histórico necessário não está disponível. O evento da tentativa atual não compõe seu próprio contexto. |
| `context_status` | Texto | `formed` quando o histórico do mesmo participante/bloco permite formar o contexto; `not_formed` quando esse histórico é insuficiente. A primeira tentativa de cada bloco é sempre `not_formed`; a segunda pode formar `"1"` ou `"2"`, mas não os contextos de dois eventos. |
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
