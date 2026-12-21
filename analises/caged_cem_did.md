Impacto da Tarifa Zero na Movimentação do CAGED: CEM + Staggered DiD
(Callaway & Sant’Anna)
================

- [1. Objetivo, fontes e estratégia de
  identificação](#1-objetivo-fontes-e-estratégia-de-identificação)
  - [1.1 Fontes oficiais utilizadas (extração em
    20/12/2026)](#11-fontes-oficiais-utilizadas-extração-em-20122026)
  - [1.2 Decisões de desenho
    econométrico](#12-decisões-de-desenho-econométrico)
- [2. Auditoria das bases e funil da
  amostra](#2-auditoria-das-bases-e-funil-da-amostra)
  - [2.1 Funil de construção do painel principal
    (`2020–2025`)](#21-funil-de-construção-do-painel-principal-20202025)
  - [2.2 Distribuição das coortes tratadas
    (`2021–2025`)](#22-distribuição-das-coortes-tratadas-20212025)
  - [2.3 Municípios excluídos por encerramento da política (aba
    `encerradas`)](#23-municípios-excluídos-por-encerramento-da-política-aba-encerradas)
- [3. Seleção na adoção e equilíbrio pós-matching (CEM × PSM ×
  Bruto)](#3-seleção-na-adoção-e-equilíbrio-pós-matching-cem--psm--bruto)
  - [3.1 Tabela de equilíbrio de covariáveis (média
    `2017–2019`)](#31-tabela-de-equilíbrio-de-covariáveis-média-20172019)
- [4. Event Study e validação de tendências
  paralelas](#4-event-study-e-validação-de-tendências-paralelas)
  - [4.1 Event Study principal — Taxa líquida
    (`taxa_saldo`)](#41-event-study-principal--taxa-líquida-taxa_saldo)
  - [4.2 Decomposição do Event Study — Admissões e
    Desligamentos](#42-decomposição-do-event-study--admissões-e-desligamentos)
  - [4.3 Tabela completa de coeficientes do Event Study (Principal —
    CEM + DR
    `nevertreated`)](#43-tabela-completa-de-coeficientes-do-event-study-principal--cem--dr-nevertreated)
  - [4.4 Diagnóstico fino das pré-tendências (por que o teste conjunto
    de Wald em `taxa_saldo` dá `p =`
    0,0196)](#44-diagnóstico-fino-das-pré-tendências-por-que-o-teste-conjunto-de-wald-em-taxa_saldo-dá-p--00196)
- [5. Resultados principais — Tabelas de coeficientes (`modelsummary`,
  padrão de
  artigo)](#5-resultados-principais--tabelas-de-coeficientes-modelsummary-padrão-de-artigo)
  - [5.1 Tabela principal de resultados (`CEM q5` + Doubly Robust
    `nevertreated`)](#51-tabela-principal-de-resultados-cem-q5--doubly-robust-nevertreated)
  - [5.2 Heterogeneidade por coorte de adoção (`g = 2021–2025`) e por
    ano-calendário
    (`taxa_saldo`)](#52-heterogeneidade-por-coorte-de-adoção-g--20212025-e-por-ano-calendário-taxa_saldo)
- [6. Bateria de robustez — Tabelas comparativas (`modelsummary`, padrão
  de
  artigo)](#6-bateria-de-robustez--tabelas-comparativas-modelsummary-padrão-de-artigo)
  - [6.1 Painel A — Comparação de matching e grupo de controle
    (`taxa_saldo`)](#61-painel-a--comparação-de-matching-e-grupo-de-controle-taxa_saldo)
  - [6.2 Painel B — Desfechos alternativos, filtros de amostra e Antigo
    CAGED](#62-painel-b--desfechos-alternativos-filtros-de-amostra-e-antigo-caged)
  - [6.3 Comparação visual dos Event Studies: CEM × PSM × Sem
    Matching](#63-comparação-visual-dos-event-studies-cem--psm--sem-matching)
  - [6.4 Robustez histórica separada — Event Study do Antigo CAGED
    (`2013–2019`, baseline
    `2013`)](#64-robustez-histórica-separada--event-study-do-antigo-caged-20132019-baseline-2013)
- [7. Síntese dos achados e limitações
  metodológicas](#7-síntese-dos-achados-e-limitações-metodológicas)
  - [Fatos verificados nos dados](#fatos-verificados-nos-dados)
  - [Limitações e hipóteses abertas para investigações
    futuras](#limitações-e-hipóteses-abertas-para-investigações-futuras)
- [Como reproduzir](#como-reproduzir)

<!-- caged_cem_did.md é gerado a partir de caged_cem_did.Rmd. Edite o arquivo .Rmd. -->

## 1. Objetivo, fontes e estratégia de identificação

Este relatório avalia o efeito causal da adoção da política municipal de
**Tarifa Zero universal** sobre a **movimentação anual de empregos
formais (CAGED)**, combinando **Coarsened Exact Matching (CEM)** com o
estimador de **Diferenças-em-Diferenças escalonado de Callaway &
Sant’Anna (`did::att_gt`)** e análise de **Event Study** para
verificação de tendências paralelas.

### 1.1 Fontes oficiais utilizadas (extração em 20/12/2026)

Todas as bases são lidas diretamente de suas fontes oficiais em
memória/`tempdir()`, sem versionar arquivos de dados no repositório:

- **Movimentação formal (desfecho):**
  `caged_movimentacoes_mensais.parquet` (release
  [`data`](https://github.com/pedreirajr/av_imp_tz/releases/tag/data)).
- **Denominador de estoque celetista:**
  `rais_estoque_anual_municipio.parquet` (release
  [`data`](https://github.com/pedreirajr/av_imp_tz/releases/tag/data)),
  utilizando `vinculos_ativos_clt` defasado em um ano (`t - 1`),
  conforme recomendação da revisão do PR \#22 para alinhar escopo ao
  CAGED e mitigar omissões de declarações de servidores estatutários
  municipais.
- **Riqueza municipal:** `pib_municipal_per_capita.parquet` (release
  [`data`](https://github.com/pedreirajr/av_imp_tz/releases/tag/data)),
  via `log(pib_pc)`.
- **Gestão fiscal municipal:** `firjan_dados_longo_completo.parquet`
  (release
  [`data`](https://github.com/pedreirajr/av_imp_tz/releases/tag/data)),
  indicadores `autonomia` e `investimento` (`tipo == "indice"`, escala
  `[0, 1]`).
- **Cadastro de Tarifa Zero:** planilha pública *TZ no Brasil* (Daniel
  Santini, FAU-USP / Harvard Dataverse `doi:10.7910/DVN/QD2E2P`), abas
  `vigentes` (`gid = 1819998120`) e `encerradas`, lidas via
  `googlesheets4::gs4_deauth()`.
- **Referência territorial:** união de `geobr::read_municipality(2022)`
  e `geobr::lookup_muni(2022)` (5.571 municípios oficiais, incluindo
  Fernando de Noronha `2605459` e Boa Esperança do Norte `5101837`).

### 1.2 Decisões de desenho econométrico

1.  **Respeito à quebra metodológica do CAGED em 2020:** o painel
    principal cobre o **Novo CAGED (`2020–2025`, coortes `2021–2025`)**
    em frequência anual (condicionada à granularidade anual de
    `Ano_inicio` na planilha de Tarifa Zero, excluindo `2026` por ter
    apenas 7 meses no CAGED). O **Antigo CAGED (`2013–2019`, coortes
    `2014–2019`, baseline `2013`)** é estimado em painel separado como
    checagem histórica.
2.  **Desfechos padronizados:** para evitar que municípios de grande
    porte dominem o ATT e permitir interpretação comparável, o desfecho
    principal é a **taxa líquida de movimentação formal**:
    $$\text{taxa\_saldo}_{i,t} = \frac{\text{saldo}_{i,t}}{\text{vinculos\_ativos\_clt}_{i,t-1}} \times 100$$
    acompanhada da decomposição em **`taxa_admissoes`** e
    **`taxa_desligamentos`**, além de checagens com denominador fixo em
    `2019` e em escala logarítmica (`log(admissoes)`,
    `log(desligamentos)`).
3.  **Pré-processamento via CEM + estimador Doubly Robust
    (`did::att_gt`):** o CEM em quintis (`k = 5`) utiliza estritamente a
    média pré-tratamento `2017–2019` de **`log_pib_pc`**,
    **`autonomia`** e **`investimento`**. Os pesos ATT resultantes
    entram em
    `did::att_gt(..., weightsname = "peso_matching", xformla = ~ log_pib_pc + autonomia + investimento, est_method = "dr", control_group = "nevertreated", base_period = "universal", clustervars = "code_muni", bstrap = TRUE, cband = TRUE)`.

------------------------------------------------------------------------

## 2. Auditoria das bases e funil da amostra

Na auditoria da planilha *TZ no Brasil* (253 registros em `vigentes` e
11 em `encerradas`):

- **Correção de código IBGE duplicado (1 caso):** `Teodoro Sampaio (SP)`
  (`Ano_inicio = 2025`) constava com o código `3553658` (que pertence a
  `Taquaral (SP)`, também de `2025`) e foi corrigido explicitamente para
  o código oficial `3554300` no `geobr`. A grafia `Baddy Bassitt`
  (`3504602`) foi padronizada para `Bady Bassitt` pelo `geobr`.
- **Exclusão de políticas encerradas (11 municípios):** os municípios da
  aba `encerradas` foram removidos de tratados e controles para impedir
  contaminação do grupo de controle e violação do pressuposto de
  tratamento absorvente do Callaway & Sant’Anna.
- **Quedas transitórias na RAIS CLT (`2019–2024`):** sob o critério do
  PR \#22 (queda \> 50% com retorno \>= 75% no ano seguinte, base \>=
  100 vínculos), foram identificados 20 episódios em 19 municípios
  (nenhum entre os 166 tratados de `2021–2025`).

### 2.1 Funil de construção do painel principal (`2020–2025`)

| Etapa de construção da amostra | Municípios | Tratados (2021–2025) |
|:---|---:|---:|
| Municípios oficiais geobr (2022) | 5.571 | 166 |
| (-) Encerradas (aba encerradas) | -11 | 0 |
| (-) Já tratados antes/no início da janela | -66 | 0 |
| (-) Outros filtros de amostra (modal/pós-janela/RAIS) | 0 | 0 |
| Elegíveis após filtros de tratamento | 5.494 | 166 |
| Com covariáveis completas no baseline (PIB + Autonomia + Investimento) | 5.470 | 166 |
| Painel anual estritamente balanceado (CAGED + RAIS CLT t-1 \> 0) | 5.452 | 166 |

### 2.2 Distribuição das coortes tratadas (`2021–2025`)

| Coorte (Ano de início) | Municípios tratados | Participação (%) |
|-----------------------:|--------------------:|-----------------:|
|                   2021 |                  22 |             13,3 |
|                   2022 |                  30 |             18,1 |
|                   2023 |                  53 |             31,9 |
|                   2024 |                  16 |              9,6 |
|                   2025 |                  45 |             27,1 |

### 2.3 Municípios excluídos por encerramento da política (aba `encerradas`)

| Código IBGE | Município (geobr)     | UF  | Ano início | Ano fim |
|------------:|:----------------------|:---:|-----------:|--------:|
|     4313953 | Pantano Grande        | RS  |       1993 |    2014 |
|     3536505 | Paulínia              | SP  |       1995 |    1997 |
|     3304110 | Porto Real            | RJ  |       2011 |    2017 |
|     3203106 | Jerônimo Monteiro     | ES  |       2019 |    2025 |
|     3524303 | Jaboticabal           | SP  |       2020 |    2021 |
|     3539103 | Pirapora do Bom Jesus | SP  |       2020 |    2022 |
|     1721000 | Palmas                | TO  |       2023 |    2023 |
|     3531803 | Monte Mor             | SP  |       2023 |    2025 |
|     4318309 | São Gabriel           | RS  |       2024 |    2025 |
|     4128005 | Ubiratã               | PR  |       2025 |    2025 |
|     3517000 | Getulina              | SP  |       2026 |    2026 |

------------------------------------------------------------------------

## 3. Seleção na adoção e equilíbrio pós-matching (CEM × PSM × Bruto)

Antes do matching, há forte seleção positiva na adoção da Tarifa Zero:
os municípios tratados apresentam PIB per capita muito mais alto
(`SMD =` 0,847) e autonomia fiscal substancialmente superior (`SMD =`
1,376), além de indicador de investimento ligeiramente menor (`SMD =`
-0,207).

O **CEM em quintis (`q5`)** retém **166/166 (100,0%)** dos municípios
tratados e **2.857** controles distribuídos em **45** estratos pareados
(tamanho efetivo de amostra **ESS = 1.744,6** controles), reduzindo o
desequilíbrio multivariado $L_1$ na grade fixa de **0,5468** para
**0,0001** e levando todas as SMDs para abaixo de `0,02` com razões de
variância próximas de `1,0`. O **PSM (logit 1:1, caliper 0,2)** também
equilibra as médias marginais (`|SMD| <= 0,051`), mas com menor tamanho
efetivo (`ESS =` 166,0), razões de variância mais afastadas de `1,0` e
desequilíbrio multivariado maior (`L1 =` 0,3012).

### 3.1 Tabela de equilíbrio de covariáveis (média `2017–2019`)

| Método | Covariável (2017–2019) | SMD Bruto | SMD Ajustado | Razão Var. Bruta | Razão Var. Ajustada | \|SMD\| \< 0,10 |
|:---|:---|---:|---:|---:|---:|:--:|
| CEM (q5) | Log(PIB per capita) | 0,847 | -0,013 | 0,586 | 1,019 | Sim |
| CEM (q5) | IFGF Autonomia | 1,376 | 0,005 | 0,576 | 1,044 | Sim |
| CEM (q5) | IFGF Investimento | -0,207 | 0,004 | 0,921 | 1,006 | Sim |
| PSM (logit, 1:1, caliper 0.2) | Log(PIB per capita) | 0,847 | 0,019 | 0,586 | 0,854 | Sim |
| PSM (logit, 1:1, caliper 0.2) | IFGF Autonomia | 1,376 | -0,009 | 0,576 | 0,918 | Sim |
| PSM (logit, 1:1, caliper 0.2) | IFGF Investimento | -0,207 | -0,051 | 0,921 | 1,000 | Sim |

![](caged_cem_did_files/figure-gfm/fig-love-plot-1.png)<!-- -->

------------------------------------------------------------------------

## 4. Event Study e validação de tendências paralelas

A especificação principal usa `base_period = "universal"`, fixando
`e = -1` (ano imediatamente anterior à adoção) como referência para
todos os períodos pré-tratamento (`e = -5` a `e = -2`) e pós-tratamento
(`e = 0` a `e = +4`), com bandas de confiança simultâneas de 95% via
bootstrap multiplicativo clusterizado por município (1000 iterações).

### 4.1 Event Study principal — Taxa líquida (`taxa_saldo`)

![](caged_cem_did_files/figure-gfm/fig-event-study-saldo-1.png)<!-- -->

### 4.2 Decomposição do Event Study — Admissões e Desligamentos

![](caged_cem_did_files/figure-gfm/fig-event-study-decomp-1.png)<!-- -->

### 4.3 Tabela completa de coeficientes do Event Study (Principal — CEM + DR `nevertreated`)

| Desfecho | Evento (e = t − g) | ATT(e) | EP | IC Simultâneo 95% | Sig. 95% |
|:---|---:|---:|---:|:--:|:--:|
| Taxa de saldo (p.p.) | -5 | -0,528 | 1,404 | \[-4,106; 3,050\] | Não |
| Taxa de saldo (p.p.) | -4 | -1,683 | 1,112 | \[-4,516; 1,150\] | Não |
| Taxa de saldo (p.p.) | -3 | 0,777 | 0,969 | \[-1,693; 3,246\] | Não |
| Taxa de saldo (p.p.) | -2 | 0,652 | 0,946 | \[-1,758; 3,061\] | Não |
| Taxa de saldo (p.p.) | -1 | 0,000 | — | Referência (e = -1) | Não |
| Taxa de saldo (p.p.) | 0 | -0,725 | 0,795 | \[-2,751; 1,301\] | Não |
| Taxa de saldo (p.p.) | 1 | -0,002 | 0,915 | \[-2,335; 2,330\] | Não |
| Taxa de saldo (p.p.) | 2 | 0,834 | 0,966 | \[-1,627; 3,295\] | Não |
| Taxa de saldo (p.p.) | 3 | -0,374 | 0,893 | \[-2,649; 1,902\] | Não |
| Taxa de saldo (p.p.) | 4 | 2,230 | 1,721 | \[-2,154; 6,615\] | Não |
| Taxa de admissões (p.p.) | -5 | 0,493 | 2,147 | \[-4,951; 5,937\] | Não |
| Taxa de admissões (p.p.) | -4 | -1,492 | 2,684 | \[-8,297; 5,313\] | Não |
| Taxa de admissões (p.p.) | -3 | 2,585 | 1,562 | \[-1,375; 6,546\] | Não |
| Taxa de admissões (p.p.) | -2 | 0,953 | 1,317 | \[-2,385; 4,292\] | Não |
| Taxa de admissões (p.p.) | -1 | 0,000 | — | Referência (e = -1) | Não |
| Taxa de admissões (p.p.) | 0 | -0,610 | 1,055 | \[-3,285; 2,065\] | Não |
| Taxa de admissões (p.p.) | 1 | -1,171 | 1,543 | \[-5,084; 2,742\] | Não |
| Taxa de admissões (p.p.) | 2 | 0,698 | 1,554 | \[-3,244; 4,639\] | Não |
| Taxa de admissões (p.p.) | 3 | -0,681 | 2,394 | \[-6,751; 5,388\] | Não |
| Taxa de admissões (p.p.) | 4 | 2,984 | 2,836 | \[-4,206; 10,173\] | Não |
| Taxa de desligamentos (p.p.) | -5 | 1,021 | 1,938 | \[-4,045; 6,087\] | Não |
| Taxa de desligamentos (p.p.) | -4 | 0,191 | 2,148 | \[-5,424; 5,806\] | Não |
| Taxa de desligamentos (p.p.) | -3 | 1,809 | 1,351 | \[-1,723; 5,340\] | Não |
| Taxa de desligamentos (p.p.) | -2 | 0,302 | 0,748 | \[-1,653; 2,256\] | Não |
| Taxa de desligamentos (p.p.) | -1 | 0,000 | — | Referência (e = -1) | Não |
| Taxa de desligamentos (p.p.) | 0 | 0,115 | 0,682 | \[-1,669; 1,898\] | Não |
| Taxa de desligamentos (p.p.) | 1 | -1,169 | 1,032 | \[-3,867; 1,529\] | Não |
| Taxa de desligamentos (p.p.) | 2 | -0,136 | 1,091 | \[-2,987; 2,715\] | Não |
| Taxa de desligamentos (p.p.) | 3 | -0,308 | 1,974 | \[-5,466; 4,850\] | Não |
| Taxa de desligamentos (p.p.) | 4 | 0,753 | 2,683 | \[-6,260; 7,767\] | Não |

### 4.4 Diagnóstico fino das pré-tendências (por que o teste conjunto de Wald em `taxa_saldo` dá `p =` 0,0196)

Embora **nenhum coeficiente agregado do Event Study (`e = -5` a
`e = -2`) seja estatisticamente diferente de zero** no intervalo de
confiança simultâneo de 95% para nenhum dos três desfechos — e o teste
conjunto de Wald **não rejeite** pré-tendências em `taxa_admissoes`
(`p =` 0,374), `taxa_desligamentos` (`p =` 0,834), `log(admissoes)`
(`p =` 0,209), `log(desligamentos)` (`p =` 0,411), denominador fixo 2019
(`p =` 0,098) e PSM (`p =` 0,078) —, em `taxa_saldo` o teste conjunto de
Wald sobre todos os 10 pares pré-tratamento `(g, t < g - 1)` retorna
`p =` 0,0196.

Inspecionando os 10 pares individuais `ATT(g, t)` pré-tratamento de
`taxa_saldo` (tabela abaixo), verifica-se que **9 de 10 células têm
`|z| <= 1,63`**, e apenas uma única célula concentra o desvio
(`g = 2024`, a menor coorte do painel com `16` municípios, em
`t = 2021`, `e = -3`, `z = -2,43`). Portanto, os resultados de
`taxa_saldo` exigem cautela adicional na leitura específica da coorte de
`2024`, mas a validação de pré-tendências é consistente nos leads
agregados, nos fluxos brutos de admissões/desligamentos, nas
especificações em log e no denominador fixo.

| Coorte (g) | Ano (t) | Evento (e) | ATT(g, t) |    EP | Estatística z |
|-----------:|--------:|-----------:|----------:|------:|--------------:|
|       2024 |    2021 |         -3 |    -3,634 | 1,493 |         -2,43 |
|       2025 |    2023 |         -2 |     1,502 | 0,923 |          1,63 |
|       2024 |    2020 |         -4 |    -2,791 | 1,807 |         -1,54 |
|       2025 |    2022 |         -3 |     1,418 | 1,447 |          0,98 |
|       2023 |    2020 |         -3 |     1,564 | 1,638 |          0,95 |
|       2025 |    2021 |         -4 |    -1,289 | 1,405 |         -0,92 |
|       2025 |    2020 |         -5 |    -0,528 | 1,404 |         -0,38 |
|       2022 |    2020 |         -2 |     0,227 | 1,224 |          0,19 |
|       2023 |    2021 |         -2 |     0,219 | 1,994 |          0,11 |
|       2024 |    2022 |         -2 |     0,490 | 4,937 |          0,10 |

------------------------------------------------------------------------

## 5. Resultados principais — Tabelas de coeficientes (`modelsummary`, padrão de artigo)

### 5.1 Tabela principal de resultados (`CEM q5` + Doubly Robust `nevertreated`)

<img src="caged_cem_did_files/figure-gfm/tab_principal_artigo.png" alt="" width="100%" />

*Versão LaTeX (`booktabs`) para artigo:*
[`tabelas_latex/tab_principal_artigo.tex`](tabelas_latex/tab_principal_artigo.tex).

### 5.2 Heterogeneidade por coorte de adoção (`g = 2021–2025`) e por ano-calendário (`taxa_saldo`)

| Agregação | Coorte / Ano | N Trat. | ATT (p.p.) | EP | IC Simultâneo 95% | Sig. 95% |
|:---|---:|---:|---:|---:|:--:|:--:|
| Por coorte (g) | 2021 | 22 | 1,702 | 1,117 | \[-0,868; 4,273\] | Não |
| Por coorte (g) | 2022 | 30 | -1,123 | 0,781 | \[-2,920; 0,674\] | Não |
| Por coorte (g) | 2023 | 53 | 0,760 | 1,637 | \[-3,006; 4,526\] | Não |
| Por coorte (g) | 2024 | 16 | -3,950 | 2,320 | \[-9,288; 1,388\] | Não |
| Por coorte (g) | 2025 | 45 | -1,120 | 0,969 | \[-3,349; 1,109\] | Não |
| Por ano-calendário (t) | 2021 | — | 1,911 | 1,630 | \[-1,859; 5,681\] | Não |
| Por ano-calendário (t) | 2022 | — | -0,555 | 1,160 | \[-3,237; 2,127\] | Não |
| Por ano-calendário (t) | 2023 | — | 0,515 | 1,087 | \[-1,999; 3,029\] | Não |
| Por ano-calendário (t) | 2024 | — | -0,351 | 1,023 | \[-2,716; 2,014\] | Não |
| Por ano-calendário (t) | 2025 | — | -0,170 | 0,649 | \[-1,671; 1,331\] | Não |

------------------------------------------------------------------------

## 6. Bateria de robustez — Tabelas comparativas (`modelsummary`, padrão de artigo)

As tabelas abaixo, exportadas em LaTeX (`booktabs`) e renderizadas como
imagens via `modelsummary`, comparam lado a lado todas as especificações
estimadas: no **Painel A**, variações do método de pareamento e grupo de
controle sobre `taxa_saldo` (Principal `CEM + DR`, `notyettreated`, CEM
puro, **PSM** e **sem matching**); no **Painel B**, variações de
desfecho (denominador fixo 2019 e logs), filtros de amostra (sem
Teresina/Santa Clara d’Oeste, sem coorte 2026 e sem quedas transitórias
da RAIS CLT) e o painel histórico separado do **Antigo CAGED
(`2013–2019`)**.

### 6.1 Painel A — Comparação de matching e grupo de controle (`taxa_saldo`)

<img src="caged_cem_did_files/figure-gfm/tab_robustez_a_artigo.png" alt="" width="100%" />

*Versão LaTeX (`booktabs`) para artigo:*
[`tabelas_latex/tab_robustez_a_artigo.tex`](tabelas_latex/tab_robustez_a_artigo.tex).

### 6.2 Painel B — Desfechos alternativos, filtros de amostra e Antigo CAGED

<img src="caged_cem_did_files/figure-gfm/tab_robustez_b_artigo.png" alt="" width="100%" />

*Versão LaTeX (`booktabs`) para artigo:*
[`tabelas_latex/tab_robustez_b_artigo.tex`](tabelas_latex/tab_robustez_b_artigo.tex).

### 6.3 Comparação visual dos Event Studies: CEM × PSM × Sem Matching

![](caged_cem_did_files/figure-gfm/fig-comp-es-1.png)<!-- -->

### 6.4 Robustez histórica separada — Event Study do Antigo CAGED (`2013–2019`, baseline `2013`)

Na janela do Antigo CAGED (`2013–2019`), há apenas 36 municípios
tratados com covariáveis completas em `2013`, com coortes muito pequenas
(`n = 2` em `2016` e `n = 5` em `2015`, `2017` e `2018`). O ATT simples
é de 1,733 p.p. (`EP =` 1,127, IC 95% \[-0,476; 3,942\]), também não
significativo a 5%. Embora os leads agregados `e = -6..-2` fiquem
próximos de zero dentro dos ICs simultâneos, o teste conjunto de Wald
(`p < 0,0001`) é instável pela baixa cardinalidade das coortes frente às
três covariáveis no estimador DR.

| Evento (e = t − g) | ATT(e) em p.p. |    EP |  IC Simultâneo 95%  | Sig. 95% |
|-------------------:|---------------:|------:|:-------------------:|:--------:|
|                 -6 |          2,064 | 2,483 |  \[-3,802; 7,930\]  |   Não    |
|                 -5 |          0,117 | 3,169 |  \[-7,370; 7,604\]  |   Não    |
|                 -4 |         -0,265 | 2,430 |  \[-6,004; 5,475\]  |   Não    |
|                 -3 |          0,037 | 1,784 |  \[-4,178; 4,252\]  |   Não    |
|                 -2 |         -0,235 | 2,073 |  \[-5,132; 4,662\]  |   Não    |
|                 -1 |          0,000 |     — | Referência (e = -1) |   Não    |
|                  0 |          1,649 | 1,442 |  \[-1,759; 5,056\]  |   Não    |
|                  1 |          2,173 | 1,486 |  \[-1,338; 5,684\]  |   Não    |
|                  2 |          1,118 | 2,509 |  \[-4,809; 7,045\]  |   Não    |
|                  3 |          0,996 | 2,325 |  \[-4,495; 6,488\]  |   Não    |
|                  4 |          2,168 | 2,369 |  \[-3,429; 7,764\]  |   Não    |
|                  5 |          2,803 | 1,960 |  \[-1,826; 7,433\]  |   Não    |

------------------------------------------------------------------------

## 7. Síntese dos achados e limitações metodológicas

### Fatos verificados nos dados

1.  **Ausência de efeito médio estatisticamente significativo na janela
    `2020–2025`:** no modelo principal (`CEM q5 + DR [nevertreated]`), o
    efeito médio da Tarifa Zero sobre a taxa líquida anual de
    movimentação do CAGED é de **-0,007 p.p.** (`EP =` 0,635, IC 95%
    \[-1,251; 1,236\]), resultado replicado em `taxa_admissoes` (-0,299
    p.p.), `taxa_desligamentos` (-0,292 p.p.) e em todas as 16
    especificações de robustez (incluindo `notyettreated`, PSM, sem
    matching, denominador fixo 2019, escala logarítmica e filtros de
    amostra).
2.  **Ganho de equilíbrio e precisão do CEM sobre o PSM:** usando
    estritamente as três covariáveis pré-tratamento (`log_pib_pc`,
    `autonomia` e `investimento`), o CEM em quintis retém 100% dos 166
    tratados, reduz o desequilíbrio multivariado `L1` de 0,5468 para
    0,0001 e produz erro-padrão menor no DiD (0,635 vs. 0,763 no PSM).
3.  **Desequilíbrio residual em variáveis fora do CEM:** como o matching
    utilizou estritamente riqueza e indicadores fiscais, a amostra
    ponderada do CEM aproximou o porte médio (`log(pop)` médio ponderado
    de 10,12 nos tratados vs. 10,02 nos controles), mas preservou
    concentração regional residual no Sudeste/Sul (89,8% nos tratados
    vs. 75,5% nos controles ponderados; contra 49,6% na amostra bruta).

### Limitações e hipóteses abertas para investigações futuras

- **Granularidade anual de `Ano_inicio`:** a planilha *TZ no Brasil*
  registra apenas o ano de implantação, não o mês. Municípios que
  implementaram a política no segundo semestre passam parte do ano
  `e = 0` ainda sem tarifa zero, o que pode atenuar o coeficiente
  instantâneo `ATT(0)`.
- **Horizonte pós-tratamento curto para ondas recentes:** 45 dos 166
  tratados adotaram em `2025` (contribuindo apenas para `e = 0`), e
  apenas a coorte de `2021` (22 municípios) alcança `e = +4`. Efeitos
  estruturais de médio/longo prazo no mercado de trabalho formal ainda
  têm baixo poder estatístico (`EP =` 1,72 p.p. em `e = +4`).
- **Choque da pandemia em `2020` e desvio na coorte `2024`:** `2020`
  combina o primeiro ano da série do Novo CAGED com a pandemia de
  COVID-19. Na coorte de `2024` (16 municípios), que concentra o desvio
  pré-tratamento detectado no teste conjunto de Wald (`t = 2021`,
  `z = -2,43`), estão incluídos municípios gaúchos afetados pelas
  enchentes de 2024 (como Canoas e Charqueadas) — fato que coincide com
  `ATT(g = 2024) =` -3,95 p.p. (não significativo) — hipótese que pode
  ser investigada futuramente com controles de choques estaduais ou
  estimação mensal a partir da data exata de início das leis municipais.
- **Impossibilidade de emendar as duas séries do CAGED:** conforme
  documentado no `README.md`, o Antigo CAGED (`2010–2019`) e o Novo
  CAGED (`2020+`) não são diretamente comparáveis em nível; as
  estimações `2020–2025` e `2013–2019` devem ser lidas separadamente.

------------------------------------------------------------------------

## Como reproduzir

A partir da raiz do repositório:

``` bash
# 1. Rodar suíte de testes unitários e de identificação sintética
Rscript analises/tests/test_caged_cem_did.R

# 2. Executar estimação completa em sessão limpa (baixa dados da release e Google Sheets)
Rscript analises/caged_cem_did.R

# 3. Renderizar este relatório Markdown
Rscript -e 'rmarkdown::render("analises/caged_cem_did.Rmd", output_format = "github_document")'
```
