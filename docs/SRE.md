# Confiabilidade de doações

Os SLIs usam requisições que chegam ao `POST /donations`. Respostas 2xx, 429 e 5xx compõem as requisições elegíveis. Entradas inválidas do cliente estão fora do denominador. A indisponibilidade antes da aplicação é acompanhada separadamente por uma sonda externa. Janelas sem tráfego aparecem como sem dados.

| SLI | Fórmula | Meta em 30 dias |
| --- | --- | --- |
| Sucesso | requisições elegíveis com HTTP 2xx ÷ total de requisições elegíveis | 99,9% |
| Latência | requisições com HTTP 2xx e duração de até 500 ms ÷ total de requisições elegíveis | 99% |

O orçamento de erros de sucesso é 0,1%. O de latência é 1%. O consumo no Grafana é a proporção de requisições ruins dividida pelo orçamento. A taxa de queima é calculada em cinco minutos para sinalizar incidentes agudos. Os painéis também mostram latência p95, volume e erros.

O SLA acadêmico propõe sucesso de 99,5% por mês civil, com o mesmo denominador e confirmação do impacto por sonda externa. Uma violação exige informar as ONGs parceiras, comunicar mitigação e publicar o resultado do pós-incidente. Sem tráfego suficiente, informe o volume observado e a ausência de cobertura histórica.

O MTTR é a média do intervalo entre início do impacto e primeira recuperação confirmada. Registre horário da primeira falha, detecção, reconhecimento e primeiro 2xx após a ação corretiva. Relacione o ganho observado à descoberta da anomalia, à correlação com traces e ao encaminhamento automático para o responsável.

## Ensaio de 9 de dezembro de 2026

Antes da injeção, as duas rodadas de carga processaram 154 e 150 doações. A amostra após o ajuste de recursos registrou 100% de sucesso e 99,63% das requisições em até 500 ms.

O teste controlado injetou 29 respostas 503. A detecção ocorreu em 81,3 segundos e a primeira nova doação foi confirmada em 81,7 segundos. O indicador de recuperação representa uma única amostra do ensaio.
