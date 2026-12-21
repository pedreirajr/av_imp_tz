Impacto da Tarifa Zero na Movimentação Formal do CAGED: Controle
Sintético Aumentado (multisynth) e Controle Sintético Clássico Empilhado
================

- [1. Objetivo, fontes oficiais e estratégia de
  identificação](#1-objetivo-fontes-oficiais-e-estratégia-de-identificação)
  - [1.1 Fontes oficiais utilizadas (extração em
    21/12/2026)](#11-fontes-oficiais-utilizadas-extração-em-21122026)
  - [1.2 Decisões de desenho
    econométrico](#12-decisões-de-desenho-econométrico)
- [2. Auditoria das bases e funil da
  amostra](#2-auditoria-das-bases-e-funil-da-amostra)
  - [2.1 Funil de construção do painel principal (`2020–2025`, coortes
    `2021–2025`)](#21-funil-de-construção-do-painel-principal-20202025-coortes-20212025)
  - [2.2 Distribuição das coortes tratadas
    (`2021–2025`)](#22-distribuição-das-coortes-tratadas-20212025)
  - [2.3 Experiências encerradas excluídas da análise (aba `encerradas`,
    `gid = 787273366`)](#23-experiências-encerradas-excluídas-da-análise-aba-encerradas-gid--787273366)
- [3. Seleção na adoção e equilíbrio
  pré-tratamento](#3-seleção-na-adoção-e-equilíbrio-pré-tratamento)
  - [3.1 Tabela de equilíbrio de covariáveis pré-tratamento (`2017–2019`
    e saldo
    `2020`)](#31-tabela-de-equilíbrio-de-covariáveis-pré-tratamento-20172019-e-saldo-2020)
  - [3.2 Diagnóstico descritivo de porte formal e concentração regional
    (fora da
    estimação)](#32-diagnóstico-descritivo-de-porte-formal-e-concentração-regional-fora-da-estimação)
- [4. Resultados principais: `multisynth` vs. SCM Clássico
  Empilhado](#4-resultados-principais-multisynth-vs-scm-clássico-empilhado)
  - [4.1 Tabela principal de resultados (`modelsummary`, PNG em estilo
    LaTeX
    `booktabs`)](#41-tabela-principal-de-resultados-modelsummary-png-em-estilo-latex-booktabs)
  - [4.2 Event Study comparativo em tempo de evento
    (`e = -5..+4`)](#42-event-study-comparativo-em-tempo-de-evento-e---54)
  - [4.3 Heterogeneidade por coorte de adoção
    (`2021–2025`)](#43-heterogeneidade-por-coorte-de-adoção-20212025)
  - [4.4 Municípios com maior erro pré-tratamento no SCM Clássico (top
    10)](#44-municípios-com-maior-erro-pré-tratamento-no-scm-clássico-top-10)
  - [4.5 Gráficos individuais de todos os municípios tratados (Observado
    vs. Controle
    Sintético)](#45-gráficos-individuais-de-todos-os-municípios-tratados-observado-vs-controle-sintético)
- [5. Validação causal: Placebo no tempo e Placebo no
  espaço](#5-validação-causal-placebo-no-tempo-e-placebo-no-espaço)
- [6. Bateria completa de robustez](#6-bateria-completa-de-robustez)
  - [6.1 Robustez A — Placebo no tempo, coortes `2022–2025` (FE), Antigo
    CAGED e denominador fixo `2019` (`modelsummary`,
    PNG)](#61-robustez-a--placebo-no-tempo-coortes-20222025-fe-antigo-caged-e-denominador-fixo-2019-modelsummary-png)
  - [6.2 Robustez B — Augmented SCM (`multisynth`): `K`, covariáveis,
    `nu`, amostra e logs (`modelsummary`,
    PNG)](#62-robustez-b--augmented-scm-multisynth-k-covariáveis-nu-amostra-e-logs-modelsummary-png)
  - [6.3 Robustez C — SCM Clássico Empilhado: `K`, covariáveis, amostra,
    fluxos e logs (`modelsummary`,
    PNG)](#63-robustez-c--scm-clássico-empilhado-k-covariáveis-amostra-fluxos-e-logs-modelsummary-png)
- [7. Síntese, limitações e distinção entre fatos verificados e
  hipóteses](#7-síntese-limitações-e-distinção-entre-fatos-verificados-e-hipóteses)
  - [Fatos verificados nos dados](#fatos-verificados-nos-dados)
  - [Hipóteses interpretativas (não testáveis diretamente nesta
    base)](#hipóteses-interpretativas-não-testáveis-diretamente-nesta-base)
  - [Limitações metodológicas e artefatos
    produzidos](#limitações-metodológicas-e-artefatos-produzidos)

<!-- caged_scm.md é gerado a partir de caged_scm.Rmd. Edite o arquivo .Rmd. -->

## 1. Objetivo, fontes oficiais e estratégia de identificação

Este relatório avalia o efeito causal da adoção municipal da **Tarifa
Zero universal** sobre a **movimentação anual de empregos formais do
CAGED**, aplicando duas estratégias complementares de **Controle
Sintético** em adoção escalonada:

1.  **Estratégia principal — Controle Sintético Aumentado com Pooling
    Parcial (`augsynth::multisynth`, Ben-Michael, Feller & Rothstein,
    2022):** estima pesos sintéticos por coorte de adoção
    (`time_cohort = TRUE`), equilibrando simultaneamente o ajuste
    pré-tratamento de cada coorte e o ajuste da média agregada em tempo
    de evento ($e = t - g$), incorporando as três covariáveis
    pré-tratamento (**PIB per capita**, **autonomia fiscal IFGF** e
    **investimentos IFGF**). Utiliza regularização mínima
    `lambda = 1e-4` para garantir convexidade estrita no solver OSQP
    quando $N_{\text{doadores}} \gg T_{\text{pré}}$, com inferência via
    *wild bootstrap* (1.000 replicações).
2.  **Estratégia comparativa — Controle Sintético Clássico Empilhado
    (*unit-by-unit SCM*, Abadie, Diamond & Hainmueller, 2010/2015):**
    ajusta um controle sintético independente no simplex
    ($w_{ij} \ge 0$, $\sum_j w_{ij} = 1$) via programação quadrática
    exata (`osqp`) para cada município tratado sobre seus 50 doadores
    mais próximos em distância de Mahalanobis, agregando o ATT médio em
    tempo de evento (peso igual por município tratado) com inferência
    por *jackknife* entre unidades e **teste placebo no espaço** (200
    placebos para distribuição da razão pós/pré-RMSPE e do pós-RMSPE).

### 1.1 Fontes oficiais utilizadas (extração em 21/12/2026)

Todas as bases são lidas diretamente de suas fontes oficiais em
memória/`tempdir()`, sem gravar nem versionar arquivos de dados no
repositório:

- **Movimentação formal (desfecho):**
  `caged_movimentacoes_mensais.parquet` (release
  [`data`](https://github.com/pedreirajr/av_imp_tz/releases/tag/data) de
  `pedreirajr/av_imp_tz`).
- **Denominador de estoque celetista:**
  `rais_estoque_anual_municipio.parquet` (release
  [`data`](https://github.com/pedreirajr/av_imp_tz/releases/tag/data)),
  utilizando `vinculos_ativos_clt` defasado em um ano (`t - 1`) para
  alinhar escopo ao CAGED e mitigar omissões de servidores estatutários
  municipais.
- **Riqueza municipal:** `pib_municipal_per_capita.parquet` (release
  [`data`](https://github.com/pedreirajr/av_imp_tz/releases/tag/data)),
  via `log(pib_pc)` médio pré-tratamento (`2017–2019` no painel
  principal; `2013–2014` no Antigo CAGED).
- **Capacidade de investimento e autonomia fiscal:**
  `firjan_dados_longo_completo.parquet` (release
  [`data`](https://github.com/pedreirajr/av_imp_tz/releases/tag/data)),
  indicadores `investimento` e `autonomia` (`tipo == "indice"`, escala
  `[0, 1]`).
- **Cadastro de Tarifa Zero:** planilha pública [TZ no
  Brasil](https://docs.google.com/spreadsheets/d/10dHfQIlruRbNq7Ml9ENoUQmi06JOyaRN5wvz-jMrjkA/edit?gid=1819998120#gid=1819998120)
  (Daniel Santini, FAU-USP / Harvard Dataverse
  `doi:10.7910/DVN/QD2E2P`), acessada diretamente via pacote
  **`googlesheets4` sem autenticação** (`googlesheets4::gs4_deauth()`),
  lendo as abas `vigentes` (`gid = 1819998120`) e `encerradas`
  (`gid = 787273366`).
- **Referência territorial:** união de `geobr::read_municipality(2022)`
  e `geobr::lookup_muni(2022)` (`5.571` municípios oficiais, incluindo
  Fernando de Noronha `2605459` e Boa Esperança do Norte `5101837`).

### 1.2 Decisões de desenho econométrico

1.  **Respeito à quebra metodológica do CAGED em 2020:** o Antigo CAGED
    (`2010–2019`) e o Novo CAGED (`2020–2025`) não são comparáveis em
    nível e nunca são emendados; além disso, `2026` sai por conter
    apenas 7 meses. O painel principal cobre o **Novo CAGED anual
    `2020–2025`** com **todas as coortes `2021–2025` (166 tratados)**.
    Como a coorte `2021` (22 municípios) dispõe de apenas `1` ano
    pré-tratamento (`2020`), o `multisynth` principal utiliza
    `fixedeff = FALSE` (já que `fixedeff = TRUE` exige
    $T_{\text{pré}} \ge 2$). Para contrastar diretamente o aviso do
    pacote sobre conservadorismo do *wild bootstrap* sem efeito fixo, a
    bateria de robustez inclui as **coortes `2022–2025` (144 tratados,
    $T_{\text{pré}} \in [2, 5]$, `fixedeff = TRUE`)** e o painel
    histórico separado do **Antigo CAGED `2013–2019` (28 tratados em
    `2015–2019`, $T_{\text{pré}} \in [2, 6]$, `fixedeff = TRUE`)**.
2.  **Desfecho principal padronizado (`taxa_saldo`) e decomposição de
    fluxos:** o desfecho principal é a **taxa líquida anual de
    movimentação formal**:
    $$\text{taxa\_saldo}_{i,t} = \frac{\text{saldo}_{i,t}}{\text{vinculos\_ativos\_clt}_{i,t-1}} \times 100$$
    em pontos percentuais (p.p.), acompanhada da decomposição em
    **`taxa_admissoes`** e **`taxa_desligamentos`**, e de checagens com
    denominador CLT estritamente pré-tratamento (`taxa_saldo_fixo`,
    estoque `2019`) e em escala logarítmica (`log(admissoes)`,
    `log(desligamentos)`).
3.  **Pré-seleção do *donor pool* por distância de Mahalanobis
    (`K = 50`) e isolamento de controles:** entre os 5.265 municípios
    nunca-tratados com painel e covariáveis completos (excluindo as 11
    encerradas, os já-tratados `<= 2020` e a coorte pós-janela `2026`),
    selecionam-se para cada tratado os 50 doadores mais próximos em
    distância de Mahalanobis sobre estritamente as 4 variáveis do guia:
    **`log_pib_pc`**, **`autonomia`**, **`investimento`** (média
    pré-pandemia `2017–2019`) e **`taxa_saldo_pre`** (nível comum em
    `2020`). O SCM clássico utiliza os 50 doadores individuais de cada
    tratado; o `multisynth` utiliza a união desses doadores (2.652
    municípios).

------------------------------------------------------------------------

## 2. Auditoria das bases e funil da amostra

Na auditoria automática das fontes oficiais:

- **Planilha *TZ no Brasil*:** 253 registros em `vigentes` e **11
  experiências encerradas** na aba `encerradas` (sem sobreposição de
  códigos IBGE). O código duplicado de `Teodoro Sampaio (SP)` (`3553658`
  → `3554300`) foi corrigido e validado no `geobr` (1 correção).
- **Exclusão integral das experiências encerradas e isolamento do *donor
  pool*:** todos os 11 municípios da aba `encerradas` foram removidos
  tanto dos tratados quanto do *donor pool*, assim como os **66
  já-tratados até `2020`** e os **21 municípios da coorte `2026`**
  (tratamento posterior à janela).
- **CAGED (`2020–2025`) e RAIS CLT (`2019–2024`):** das 1.055.264 linhas
  brutas do CAGED, 103 não possuem `code_muni` (UF não identificada ou
  município ignorado) e 664.731 ficam fora da janela `2020–2025` (Antigo
  CAGED e 7 meses parciais de `2026`). Seguindo
  `scripts_dados/mercado_trabalho.R`, dentro das 72 competências mensais
  integralmente cobertas em `2020–2025`, a ausência de linha mensal
  municipal indica mês sem movimentação registrada (preservando os 2
  municípios tratados muito pequenos que tiveram meses sem movimento e
  mantendo 166/166 tratados). Na RAIS CLT (`2019–2024`), o critério de
  queda transitória (queda > 50% com retorno >= 75% no ano seguinte,
  base >= 100 vínculos) identificou **20 episódios em 19 municípios** (0
  entre os 166 tratados), cuja exclusão é testada na bateria de
  robustez.
- **PIB per capita e IFGF Firjan (`2017–2019`):** 0 observações não
  positivas em `pib_pc` e 1.022 células `NA` na Firjan foram preservadas
  como `NA` (nunca preenchidas com zero).

### 2.1 Funil de construção do painel principal (`2020–2025`, coortes `2021–2025`)

| Etapa de construção da amostra | Municípios | Tratados (2021–2025) |
|:---|---:|---:|
| Municípios oficiais geobr (2022) | 5.571 | 166 |
| Após excluir experiências encerradas (aba encerradas) | 5.560 | 166 |
| Após isolar coortes 2021–2025 e nunca-tratados (excl. anteriores, pós-janela e filtros) | 5.473 | 166 |
| Após exigir covariáveis pré-tratamento completas (PIB + IFGF) | 5.449 | 166 |
| Painel anual balanceado CAGED (novo, 2020–2025) + RAIS CLT (t−1) \> 0 | 5.431 | 166 |

### 2.2 Distribuição das coortes tratadas (`2021–2025`)

| Coorte (Ano início) | Municípios tratados | Participação (%) | Anos pré | Anos pós |
|--------------------:|--------------------:|-----------------:|---------:|---------:|
|                2021 |                  22 |             13,3 |        1 |        5 |
|                2022 |                  30 |             18,1 |        2 |        4 |
|                2023 |                  53 |             31,9 |        3 |        3 |
|                2024 |                  16 |              9,6 |        4 |        2 |
|                2025 |                  45 |             27,1 |        5 |        1 |

### 2.3 Experiências encerradas excluídas da análise (aba `encerradas`, `gid = 787273366`)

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

## 3. Seleção na adoção e equilíbrio pré-tratamento

Antes da ponderação sintética, verifica-se forte seleção positiva na
adoção da Tarifa Zero: os 166 municípios tratados possuem PIB per capita
(`SMD =` 0,851) e autonomia fiscal (`SMD =` 1,382) muito superiores aos
5.265 nunca-tratados, com índice de investimento ligeiramente menor
(`SMD =` -0,207) e taxa líquida de movimentação em `2020` muito próxima
(`SMD =` -0,189).

A pré-seleção Mahalanobis (`K = 50`, união de 2.652 doadores) já reduz
fortemente o desequilíbrio, e os pesos sintéticos praticamente eliminam
as diferenças médias nas 4 variáveis: no **SCM Clássico Empilhado**, o
maior `|SMD|` cai para **0,020**; no **`multisynth`**, o maior `|SMD|`
fica em **0,153**.

### 3.1 Tabela de equilíbrio de covariáveis pré-tratamento (`2017–2019` e saldo `2020`)

| Variável pré-tratamento | Tratados | Doadores brutos | SMD bruto | SMD Mahalanobis | Sint. multisynth | SMD multisynth | Sint. SCM Clássico | SMD SCM Clássico |
|:---|---:|---:|---:|---:|---:|---:|---:|---:|
| Log(PIB per capita) | 10,216 | 9,776 | 0,851 | 0,167 | 10,220 | -0,007 | 10,210 | 0,011 |
| IFGF Autonomia | 0,763 | 0,362 | 1,382 | 0,576 | 0,748 | 0,053 | 0,757 | 0,020 |
| IFGF Investimento | 0,385 | 0,426 | -0,207 | -0,205 | 0,354 | 0,153 | 0,384 | 0,003 |
| Taxa de saldo CAGED (2020) | 1,483 | 2,917 | -0,189 | 0,005 | 0,523 | 0,126 | 1,337 | 0,019 |

![](caged_scm_files/figure-gfm/fig-balanceamento-1.png)<!-- -->

### 3.2 Diagnóstico descritivo de porte formal e concentração regional (fora da estimação)

Como o *donor pool* e os modelos usam estritamente as variáveis do guia
(sem porte formal ou dummies regionais), a tabela abaixo registra o
equilíbrio residual em `log(CLT 2019)`, `log(população 2017–2019)` e
participação do eixo Sudeste/Sul:

| Grupo | Log(Vínculos CLT 2019) | Log(População 2017–2019) | % Sudeste/Sul |
|:---|---:|---:|---:|
| Tratados (2021–2025) | 8,22 | 10,12 | 89,8% |
| Doadores união (não ponderado) | 7,46 | 9,70 | 67,6% |
| Sintético multisynth (ponderado) | 8,02 | 10,05 | 74,6% |

------------------------------------------------------------------------

## 4. Resultados principais: `multisynth` vs. SCM Clássico Empilhado

Ambos os estimadores de Controle Sintético convergem para **ausência de
efeito estatisticamente significativo da Tarifa Zero sobre a
movimentação formal do CAGED** em `2020–2025`:

- **Augmented SCM (`augsynth::multisynth`, principal,
  `fixedeff = FALSE`):** atinge ajuste pré-tratamento muito estreito na
  trajetória média (`pré-RMSPE =` 0,086 p.p., `nu =` 0,648), estimando
  um **ATT médio pós-tratamento em `taxa_saldo` de -0,381 p.p.** (`EP =`
  0,333, IC 95% \[-1,071; 0,270\], `p =` 0,252). Nenhum horizonte do
  *event study* (`e = -5..+4`) difere estatisticamente de zero a 5%.
- **SCM Clássico Empilhado (`unit-by-unit` via `osqp`, amostra completa
  `n =` 166):** estima um **ATT médio praticamente idêntico de -0,401
  p.p.** (`EP =` 0,316, IC 95% \[-1,020; 0,219\], `p =` 0,205). No
  *event study* sem efeito fixo, observa-se um desvio pontual isolado em
  `e = -4` (-0,793 p.p., `p =` 0,024) e em `e = 0` (-1,359 p.p., `p =`
  0,021), que desaparece nos anos seguintes (`e = +1` a `+4`, todos
  nulos).
- **Corte de qualidade pré-tratamento (`pré-RMSPE <= 2× mediana`):**
  como $T_{\text{pré}} \in [1, 5]$ com `K = 50` doadores, mais da metade
  das unidades cai estritamente no interior do casco convexo (mediana de
  `pré-RMSPE` individual igual a 3,44e-06 p.p.). Ao aplicar o critério
  padrão de Abadie et al. (2010), retêm-se **89 municípios** com ajuste
  pré-tratamento praticamente exato (`pré-RMSPE` da trajetória média de
  0,000 p.p.), e o ATT médio converge virtualmente para zero: **-0,013
  p.p.** (`EP =` 0,305, `p =` 0,967).
- **Decomposição em fluxos brutos:** tanto `taxa_admissoes`
  (`multisynth`: **-0,692 p.p.**, `p =` 0,565; SCM Clássico: **-1,025
  p.p.**, `p =` 0,206) quanto `taxa_desligamentos` (`multisynth`:
  **-0,910 p.p.**, `p =` 0,452; SCM Clássico: **-0,377 p.p.**, `p =`
  0,606) apresentam estimativas estatisticamente indistinguíveis de zero
  — descartando a hipótese de que a nulidade no saldo oculte aumento
  simultâneo de admissões e rotatividade.

### 4.1 Tabela principal de resultados (`modelsummary`, PNG em estilo LaTeX `booktabs`)

![](caged_scm_files/figure-gfm/tab_principal_caged_scm.png)

*Código LaTeX (`booktabs`, `modelsummary`):*
[`tabelas_latex/tab_principal_caged_scm.tex`](tabelas_latex/tab_principal_caged_scm.tex).

### 4.2 Event Study comparativo em tempo de evento (`e = -5..+4`)

| e (t − g) | N trat. | ATT (multisynth) | EP (multisynth) | IC 95% (multisynth) | ATT (SCM Clássico) | EP (SCM Clássico) | IC 95% (SCM Clássico) |
|---:|---:|---:|---:|---:|---:|---:|---:|
| -5 | 45 | -3,78e-13 | 0,895 | \[-1,790; 1,683\] | -0,018 | 0,326 | \[-0,658; 0,621\] |
| -4 | 61 | -1,68e-13 | 1,126 | \[-2,267; 2,080\] | -0,793 | 0,350 | \[-1,480; -0,107\] |
| -3 | 114 | 0,131 | 0,870 | \[-1,642; 1,637\] | 0,435 | 0,304 | \[-0,161; 1,031\] |
| -2 | 144 | -0,113 | 0,703 | \[-1,614; 1,027\] | 0,443 | 0,513 | \[-0,563; 1,450\] |
| -1 | 166 | -0,085 | 0,528 | \[-1,181; 0,931\] | 0,289 | 0,297 | \[-0,293; 0,872\] |
| 0 | 166 | -0,806 | 0,550 | \[-1,925; 0,230\] | -1,359 | 0,587 | \[-2,510; -0,208\] |
| 1 | 121 | -0,088 | 0,406 | \[-0,880; 0,774\] | 0,076 | 0,523 | \[-0,949; 1,101\] |
| 2 | 105 | 0,457 | 0,679 | \[-0,972; 1,702\] | 0,928 | 0,809 | \[-0,658; 2,514\] |
| 3 | 52 | -0,693 | 0,872 | \[-2,327; 1,080\] | -0,725 | 0,818 | \[-2,328; 0,878\] |
| 4 | 22 | 0,910 | 1,103 | \[-1,558; 2,818\] | 0,968 | 0,988 | \[-0,968; 2,904\] |

![](caged_scm_files/figure-gfm/fig-event-study-1.png)<!-- -->

![](caged_scm_files/figure-gfm/fig-event-study-decomp-1.png)<!-- -->

![](caged_scm_files/figure-gfm/fig-trajetorias-1.png)<!-- -->

### 4.3 Heterogeneidade por coorte de adoção (`2021–2025`)

| Coorte | N trat. | ATT multisynth | EP multisynth | p (multisynth) | ATT SCM Clássico | EP SCM Clássico | Pré-RMSPE med. | Razão Pós/Pré |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 2021 | 22 | 0,009 | 0,670 | 0,989 | -0,197 | 0,717 | 1,94e-07 | 1,95e+07 |
| 2022 | 30 | -0,576 | 0,427 | 0,178 | -0,653 | 0,410 | 4,82e-07 | 8,50e+06 |
| 2023 | 53 | 0,222 | 0,485 | 0,647 | 0,255 | 0,536 | 4,80e-06 | 1,01e+06 |
| 2024 | 16 | -1,364 | 0,933 | 0,144 | -1,233 | 0,873 | 0,021 | 2,46e+05 |
| 2025 | 45 | -0,802 | 0,860 | 0,351 | -0,807 | 0,821 | 0,737 | 3,87 |

### 4.4 Municípios com maior erro pré-tratamento no SCM Clássico (top 10)

| Código IBGE | Município | UF | Coorte | Pré-RMSPE | Pós-RMSPE | Razão | ATT unidade | Doad. ativos |
|---:|:---|:--:|---:|---:|---:|---:|---:|---:|
| 5007109 | Ribas do Rio Pardo | MS | 2024 | 35,511 | 19,348 | 0,54 | -10,489 | 3 |
| 3542503 | Reginópolis | SP | 2023 | 28,952 | 35,899 | 1,24 | -2,977 | 2 |
| 3161908 | São Gonçalo do Rio Abaixo | MG | 2023 | 12,628 | 5,950 | 0,47 | -3,619 | 4 |
| 3553658 | Taquaral | SP | 2025 | 7,094 | 0,024 | 0,00 | 0,024 | 7 |
| 3552304 | Sud Mennucci | SP | 2025 | 7,033 | 7,436 | 1,06 | -7,436 | 4 |
| 3504602 | Bady Bassitt | SP | 2025 | 6,851 | 2,371 | 0,35 | -2,371 | 5 |
| 3105400 | Barão de Cocais | MG | 2024 | 6,774 | 3,870 | 0,57 | -2,618 | 4 |
| 4206009 | Governador Celso Ramos | SC | 2023 | 6,212 | 18,362 | 2,96 | 16,389 | 2 |
| 3520426 | Ilha Comprida | SP | 2025 | 5,049 | 1,607 | 0,32 | -1,607 | 4 |
| 3112802 | Capitólio | MG | 2025 | 4,866 | 0,519 | 0,11 | -0,519 | 4 |

### 4.5 Gráficos individuais de todos os municípios tratados (Observado vs. Controle Sintético)

Os gráficos individuais no padrão clássico de Controle Sintético (linha
preta contínua espessa = município observado; linha preta tracejada =
controle sintético; linha vertical tracejada cinza = ano de início da
Tarifa Zero; eixo vertical em taxa líquida anual do CAGED em p.p. sobre
o estoque CLT defasado) são apresentados abaixo para **todos os 166
municípios tratados do painel principal (`2021–2025`, Novo CAGED)** e,
em seguida, para **todos os 28 municípios tratados da robustez histórica
(`2015–2019`, Antigo CAGED)**, totalizando **194 gráficos individuais**
salvos em `caged_scm_files/figure-gfm/cidades/`. *(Ficam fora apenas as
11 experiências encerradas e municípios sem janela pré/pós válida nas
duas séries — adoções `<= 2014`, `2020` e `2026`.)*

#### Coorte 2021 — 22 municípios (painel principal — Novo CAGED 2020–2025)

**Caucaia (CE)** — IBGE `2303709` \| Coorte 2021 \| Pré-RMSPE:
`4,83e-08` p.p. \| ATT: `-2,368` p.p.

![](caged_scm_files/figure-gfm/cidades/2303709_caucaia_ce.png)

**Formosa (GO)** — IBGE `5208004` \| Coorte 2021 \| Pré-RMSPE:
`4,16e-08` p.p. \| ATT: `2,136` p.p.

![](caged_scm_files/figure-gfm/cidades/5208004_formosa_go.png)

**Goiás (GO)** — IBGE `5208905` \| Coorte 2021 \| Pré-RMSPE: `1,08e-08`
p.p. \| ATT: `-2,374` p.p.

![](caged_scm_files/figure-gfm/cidades/5208905_goias_go.png)

**Caeté (MG)** — IBGE `3110004` \| Coorte 2021 \| Pré-RMSPE: `2,22e-07`
p.p. \| ATT: `-0,540` p.p.

![](caged_scm_files/figure-gfm/cidades/3110004_caete_mg.png)

**Cláudio (MG)** — IBGE `3116605` \| Coorte 2021 \| Pré-RMSPE:
`7,70e-08` p.p. \| ATT: `-1,224` p.p.

![](caged_scm_files/figure-gfm/cidades/3116605_claudio_mg.png)

**Conceição dos Ouros (MG)** — IBGE `3117801` \| Coorte 2021 \|
Pré-RMSPE: `1,67e-06` p.p. \| ATT: `-4,572` p.p.

![](caged_scm_files/figure-gfm/cidades/3117801_conceicao_dos_ouros_mg.png)

**Lagoa da Prata (MG)** — IBGE `3137205` \| Coorte 2021 \| Pré-RMSPE:
`3,00e-07` p.p. \| ATT: `0,160` p.p.

![](caged_scm_files/figure-gfm/cidades/3137205_lagoa_da_prata_mg.png)

**Prata (MG)** — IBGE `3152808` \| Coorte 2021 \| Pré-RMSPE: `8,71e-09`
p.p. \| ATT: `1,728` p.p.

![](caged_scm_files/figure-gfm/cidades/3152808_prata_mg.png)

**Queluzito (MG)** — IBGE `3153806` \| Coorte 2021 \| Pré-RMSPE:
`4,76e-08` p.p. \| ATT: `2,681` p.p.

![](caged_scm_files/figure-gfm/cidades/3153806_queluzito_mg.png)

**Santana do Deserto (MG)** — IBGE `3158607` \| Coorte 2021 \|
Pré-RMSPE: `2,12e-07` p.p. \| ATT: `0,334` p.p.

![](caged_scm_files/figure-gfm/cidades/3158607_santana_do_deserto_mg.png)

**São Joaquim de Bicas (MG)** — IBGE `3162922` \| Coorte 2021 \|
Pré-RMSPE: `1,52e-07` p.p. \| ATT: `10,688` p.p.

![](caged_scm_files/figure-gfm/cidades/3162922_sao_joaquim_de_bicas_mg.png)

**Costa Rica (MS)** — IBGE `5003256` \| Coorte 2021 \| Pré-RMSPE:
`3,78e-07` p.p. \| ATT: `0,064` p.p.

![](caged_scm_files/figure-gfm/cidades/5003256_costa_rica_ms.png)

**Tanguá (RJ)** — IBGE `3305752` \| Coorte 2021 \| Pré-RMSPE: `2,85e-07`
p.p. \| ATT: `1,720` p.p.

![](caged_scm_files/figure-gfm/cidades/3305752_tangua_rj.png)

**Araçariguama (SP)** — IBGE `3502754` \| Coorte 2021 \| Pré-RMSPE:
`1,86e-07` p.p. \| ATT: `1,453` p.p.

![](caged_scm_files/figure-gfm/cidades/3502754_aracariguama_sp.png)

**Artur Nogueira (SP)** — IBGE `3503802` \| Coorte 2021 \| Pré-RMSPE:
`2,02e-07` p.p. \| ATT: `0,288` p.p.

![](caged_scm_files/figure-gfm/cidades/3503802_artur_nogueira_sp.png)

**Assis (SP)** — IBGE `3504008` \| Coorte 2021 \| Pré-RMSPE: `5,26e-08`
p.p. \| ATT: `-0,817` p.p.

![](caged_scm_files/figure-gfm/cidades/3504008_assis_sp.png)

**Cananéia (SP)** — IBGE `3509908` \| Coorte 2021 \| Pré-RMSPE:
`8,63e-07` p.p. \| ATT: `0,687` p.p.

![](caged_scm_files/figure-gfm/cidades/3509908_cananeia_sp.png)

**Itapeva (SP)** — IBGE `3522406` \| Coorte 2021 \| Pré-RMSPE:
`5,93e-09` p.p. \| ATT: `-1,438` p.p.

![](caged_scm_files/figure-gfm/cidades/3522406_itapeva_sp.png)

**Itararé (SP)** — IBGE `3523206` \| Coorte 2021 \| Pré-RMSPE:
`1,44e-07` p.p. \| ATT: `-0,684` p.p.

![](caged_scm_files/figure-gfm/cidades/3523206_itarare_sp.png)

**Luís Antônio (SP)** — IBGE `3527603` \| Coorte 2021 \| Pré-RMSPE:
`7,41e-07` p.p. \| ATT: `-2,105` p.p.

![](caged_scm_files/figure-gfm/cidades/3527603_luis_antonio_sp.png)

**São Lourenço da Serra (SP)** — IBGE `3549953` \| Coorte 2021 \|
Pré-RMSPE: `1,791` p.p. \| ATT: `-7,392` p.p.

![](caged_scm_files/figure-gfm/cidades/3549953_sao_lourenco_da_serra_sp.png)

**São Simão (SP)** — IBGE `3550902` \| Coorte 2021 \| Pré-RMSPE:
`2,48e-07` p.p. \| ATT: `-2,765` p.p.

![](caged_scm_files/figure-gfm/cidades/3550902_sao_simao_sp.png)

#### Coorte 2022 — 30 municípios (painel principal — Novo CAGED 2020–2025)

**Quirinópolis (GO)** — IBGE `5218508` \| Coorte 2022 \| Pré-RMSPE:
`2,36e-07` p.p. \| ATT: `-0,166` p.p.

![](caged_scm_files/figure-gfm/cidades/5218508_quirinopolis_go.png)

**Andrelândia (MG)** — IBGE `3102803` \| Coorte 2022 \| Pré-RMSPE:
`4,13e-07` p.p. \| ATT: `-2,871` p.p.

![](caged_scm_files/figure-gfm/cidades/3102803_andrelandia_mg.png)

**Arcos (MG)** — IBGE `3104205` \| Coorte 2022 \| Pré-RMSPE: `8,03e-07`
p.p. \| ATT: `-0,044` p.p.

![](caged_scm_files/figure-gfm/cidades/3104205_arcos_mg.png)

**Dores do Indaiá (MG)** — IBGE `3123205` \| Coorte 2022 \| Pré-RMSPE:
`1,95e-07` p.p. \| ATT: `0,719` p.p.

![](caged_scm_files/figure-gfm/cidades/3123205_dores_do_indaia_mg.png)

**Mariana (MG)** — IBGE `3140001` \| Coorte 2022 \| Pré-RMSPE: `0,189`
p.p. \| ATT: `-4,882` p.p.

![](caged_scm_files/figure-gfm/cidades/3140001_mariana_mg.png)

**Nova Ponte (MG)** — IBGE `3145000` \| Coorte 2022 \| Pré-RMSPE:
`0,831` p.p. \| ATT: `-6,319` p.p.

![](caged_scm_files/figure-gfm/cidades/3145000_nova_ponte_mg.png)

**Ouro Branco (MG)** — IBGE `3145901` \| Coorte 2022 \| Pré-RMSPE:
`1,98e-06` p.p. \| ATT: `-0,051` p.p.

![](caged_scm_files/figure-gfm/cidades/3145901_ouro_branco_mg.png)

**Pirapora (MG)** — IBGE `3151206` \| Coorte 2022 \| Pré-RMSPE: `0,094`
p.p. \| ATT: `-4,197` p.p.

![](caged_scm_files/figure-gfm/cidades/3151206_pirapora_mg.png)

**São Lourenço (MG)** — IBGE `3163706` \| Coorte 2022 \| Pré-RMSPE:
`6,08e-07` p.p. \| ATT: `-0,930` p.p.

![](caged_scm_files/figure-gfm/cidades/3163706_sao_lourenco_mg.png)

**Ariranha do Ivaí (PR)** — IBGE `4101853` \| Coorte 2022 \| Pré-RMSPE:
`4,26e-07` p.p. \| ATT: `-3,051` p.p.

![](caged_scm_files/figure-gfm/cidades/4101853_ariranha_do_ivai_pr.png)

**Bituruna (PR)** — IBGE `4102901` \| Coorte 2022 \| Pré-RMSPE:
`3,90e-07` p.p. \| ATT: `-3,258` p.p.

![](caged_scm_files/figure-gfm/cidades/4102901_bituruna_pr.png)

**Mandirituba (PR)** — IBGE `4114302` \| Coorte 2022 \| Pré-RMSPE:
`1,26e-06` p.p. \| ATT: `2,024` p.p.

![](caged_scm_files/figure-gfm/cidades/4114302_mandirituba_pr.png)

**Matinhos (PR)** — IBGE `4115705` \| Coorte 2022 \| Pré-RMSPE:
`2,08e-07` p.p. \| ATT: `-1,433` p.p.

![](caged_scm_files/figure-gfm/cidades/4115705_matinhos_pr.png)

**Palmas (PR)** — IBGE `4117602` \| Coorte 2022 \| Pré-RMSPE: `6,34e-07`
p.p. \| ATT: `-0,967` p.p.

![](caged_scm_files/figure-gfm/cidades/4117602_palmas_pr.png)

**Paranaguá (PR)** — IBGE `4118204` \| Coorte 2022 \| Pré-RMSPE:
`1,56e-07` p.p. \| ATT: `0,560` p.p.

![](caged_scm_files/figure-gfm/cidades/4118204_paranagua_pr.png)

**Quatro Barras (PR)** — IBGE `4120804` \| Coorte 2022 \| Pré-RMSPE:
`3,13e-06` p.p. \| ATT: `0,341` p.p.

![](caged_scm_files/figure-gfm/cidades/4120804_quatro_barras_pr.png)

**Rio Branco do Sul (PR)** — IBGE `4122206` \| Coorte 2022 \| Pré-RMSPE:
`1,606` p.p. \| ATT: `3,385` p.p.

![](caged_scm_files/figure-gfm/cidades/4122206_rio_branco_do_sul_pr.png)

**Parobé (RS)** — IBGE `4314050` \| Coorte 2022 \| Pré-RMSPE: `3,24e-06`
p.p. \| ATT: `-0,548` p.p.

![](caged_scm_files/figure-gfm/cidades/4314050_parobe_rs.png)

**Portão (RS)** — IBGE `4314803` \| Coorte 2022 \| Pré-RMSPE: `7,68e-08`
p.p. \| ATT: `-0,351` p.p.

![](caged_scm_files/figure-gfm/cidades/4314803_portao_rs.png)

**Quaraí (RS)** — IBGE `4315305` \| Coorte 2022 \| Pré-RMSPE: `5,80e-08`
p.p. \| ATT: `1,448` p.p.

![](caged_scm_files/figure-gfm/cidades/4315305_quarai_rs.png)

**Bombinhas (SC)** — IBGE `4202453` \| Coorte 2022 \| Pré-RMSPE:
`2,01e-07` p.p. \| ATT: `-1,717` p.p.

![](caged_scm_files/figure-gfm/cidades/4202453_bombinhas_sc.png)

**Boa Esperança do Sul (SP)** — IBGE `3506706` \| Coorte 2022 \|
Pré-RMSPE: `2,42e-08` p.p. \| ATT: `0,481` p.p.

![](caged_scm_files/figure-gfm/cidades/3506706_boa_esperanca_do_sul_sp.png)

**Cafelândia (SP)** — IBGE `3508801` \| Coorte 2022 \| Pré-RMSPE:
`1,361` p.p. \| ATT: `1,302` p.p.

![](caged_scm_files/figure-gfm/cidades/3508801_cafelandia_sp.png)

**Maracaí (SP)** — IBGE `3528809` \| Coorte 2022 \| Pré-RMSPE:
`8,51e-08` p.p. \| ATT: `-1,850` p.p.

![](caged_scm_files/figure-gfm/cidades/3528809_maracai_sp.png)

**Piratininga (SP)** — IBGE `3539400` \| Coorte 2022 \| Pré-RMSPE:
`0,186` p.p. \| ATT: `1,045` p.p.

![](caged_scm_files/figure-gfm/cidades/3539400_piratininga_sp.png)

**Ribeirão Corrente (SP)** — IBGE `3543105` \| Coorte 2022 \| Pré-RMSPE:
`5,38e-07` p.p. \| ATT: `2,995` p.p.

![](caged_scm_files/figure-gfm/cidades/3543105_ribeirao_corrente_sp.png)

**Santa Rosa de Viterbo (SP)** — IBGE `3547601` \| Coorte 2022 \|
Pré-RMSPE: `1,37e-07` p.p. \| ATT: `0,740` p.p.

![](caged_scm_files/figure-gfm/cidades/3547601_santa_rosa_de_viterbo_sp.png)

**Santo Anastácio (SP)** — IBGE `3547700` \| Coorte 2022 \| Pré-RMSPE:
`0,300` p.p. \| ATT: `0,735` p.p.

![](caged_scm_files/figure-gfm/cidades/3547700_santo_anastacio_sp.png)

**Tambaú (SP)** — IBGE `3553302` \| Coorte 2022 \| Pré-RMSPE: `3,18e-07`
p.p. \| ATT: `-2,695` p.p.

![](caged_scm_files/figure-gfm/cidades/3553302_tambau_sp.png)

**Taquarituba (SP)** — IBGE `3553807` \| Coorte 2022 \| Pré-RMSPE:
`3,94e-07` p.p. \| ATT: `-0,042` p.p.

![](caged_scm_files/figure-gfm/cidades/3553807_taquarituba_sp.png)

#### Coorte 2023 — 53 municípios (painel principal — Novo CAGED 2020–2025)

**Mata de São João (BA)** — IBGE `2921005` \| Coorte 2023 \| Pré-RMSPE:
`2,609` p.p. \| ATT: `3,934` p.p.

![](caged_scm_files/figure-gfm/cidades/2921005_mata_de_sao_joao_ba.png)

**Quixeré (CE)** — IBGE `2311504` \| Coorte 2023 \| Pré-RMSPE: `1,349`
p.p. \| ATT: `-4,981` p.p.

![](caged_scm_files/figure-gfm/cidades/2311504_quixere_ce.png)

**Barra de São Francisco (ES)** — IBGE `3200904` \| Coorte 2023 \|
Pré-RMSPE: `9,59e-07` p.p. \| ATT: `2,825` p.p.

![](caged_scm_files/figure-gfm/cidades/3200904_barra_de_sao_francisco_es.png)

**Abadia de Goiás (GO)** — IBGE `5200050` \| Coorte 2023 \| Pré-RMSPE:
`4,38e-07` p.p. \| ATT: `-1,505` p.p.

![](caged_scm_files/figure-gfm/cidades/5200050_abadia_de_goias_go.png)

**Luziânia (GO)** — IBGE `5212501` \| Coorte 2023 \| Pré-RMSPE:
`6,08e-08` p.p. \| ATT: `3,857` p.p.

![](caged_scm_files/figure-gfm/cidades/5212501_luziania_go.png)

**Belo Vale (MG)** — IBGE `3106408` \| Coorte 2023 \| Pré-RMSPE: `0,133`
p.p. \| ATT: `-7,393` p.p.

![](caged_scm_files/figure-gfm/cidades/3106408_belo_vale_mg.png)

**Brumadinho (MG)** — IBGE `3109006` \| Coorte 2023 \| Pré-RMSPE:
`1,19e-06` p.p. \| ATT: `-6,462` p.p.

![](caged_scm_files/figure-gfm/cidades/3109006_brumadinho_mg.png)

**Coromandel (MG)** — IBGE `3119302` \| Coorte 2023 \| Pré-RMSPE:
`2,26e-07` p.p. \| ATT: `-0,183` p.p.

![](caged_scm_files/figure-gfm/cidades/3119302_coromandel_mg.png)

**Ibirité (MG)** — IBGE `3129806` \| Coorte 2023 \| Pré-RMSPE: `0,002`
p.p. \| ATT: `-1,307` p.p.

![](caged_scm_files/figure-gfm/cidades/3129806_ibirite_mg.png)

**Ituiutaba (MG)** — IBGE `3134202` \| Coorte 2023 \| Pré-RMSPE:
`3,19e-04` p.p. \| ATT: `0,096` p.p.

![](caged_scm_files/figure-gfm/cidades/3134202_ituiutaba_mg.png)

**Leopoldina (MG)** — IBGE `3138401` \| Coorte 2023 \| Pré-RMSPE:
`3,77e-06` p.p. \| ATT: `0,363` p.p.

![](caged_scm_files/figure-gfm/cidades/3138401_leopoldina_mg.png)

**Monte Santo de Minas (MG)** — IBGE `3143203` \| Coorte 2023 \|
Pré-RMSPE: `0,754` p.p. \| ATT: `0,445` p.p.

![](caged_scm_files/figure-gfm/cidades/3143203_monte_santo_de_minas_mg.png)

**Piumhi (MG)** — IBGE `3151503` \| Coorte 2023 \| Pré-RMSPE: `8,77e-07`
p.p. \| ATT: `-1,378` p.p.

![](caged_scm_files/figure-gfm/cidades/3151503_piumhi_mg.png)

**Sarzedo (MG)** — IBGE `3165537` \| Coorte 2023 \| Pré-RMSPE: `3,231`
p.p. \| ATT: `3,063` p.p.

![](caged_scm_files/figure-gfm/cidades/3165537_sarzedo_mg.png)

**São Gonçalo do Rio Abaixo (MG)** — IBGE `3161908` \| Coorte 2023 \|
Pré-RMSPE: `12,628` p.p. \| ATT: `-3,619` p.p.

![](caged_scm_files/figure-gfm/cidades/3161908_sao_goncalo_do_rio_abaixo_mg.png)

**Chapadão do Sul (MS)** — IBGE `5002951` \| Coorte 2023 \| Pré-RMSPE:
`7,04e-07` p.p. \| ATT: `3,128` p.p.

![](caged_scm_files/figure-gfm/cidades/5002951_chapadao_do_sul_ms.png)

**Carambeí (PR)** — IBGE `4104659` \| Coorte 2023 \| Pré-RMSPE:
`5,41e-07` p.p. \| ATT: `0,399` p.p.

![](caged_scm_files/figure-gfm/cidades/4104659_carambei_pr.png)

**Cianorte (PR)** — IBGE `4105508` \| Coorte 2023 \| Pré-RMSPE:
`1,15e-07` p.p. \| ATT: `-1,793` p.p.

![](caged_scm_files/figure-gfm/cidades/4105508_cianorte_pr.png)

**Clevelândia (PR)** — IBGE `4105706` \| Coorte 2023 \| Pré-RMSPE:
`1,341` p.p. \| ATT: `-4,417` p.p.

![](caged_scm_files/figure-gfm/cidades/4105706_clevelandia_pr.png)

**Engenheiro Beltrão (PR)** — IBGE `4107504` \| Coorte 2023 \|
Pré-RMSPE: `5,31e-07` p.p. \| ATT: `-1,548` p.p.

![](caged_scm_files/figure-gfm/cidades/4107504_engenheiro_beltrao_pr.png)

**Realeza (PR)** — IBGE `4121406` \| Coorte 2023 \| Pré-RMSPE:
`4,38e-07` p.p. \| ATT: `-1,132` p.p.

![](caged_scm_files/figure-gfm/cidades/4121406_realeza_pr.png)

**Carmo (RJ)** — IBGE `3301207` \| Coorte 2023 \| Pré-RMSPE: `1,60e-06`
p.p. \| ATT: `-2,582` p.p.

![](caged_scm_files/figure-gfm/cidades/3301207_carmo_rj.png)

**Casimiro de Abreu (RJ)** — IBGE `3301306` \| Coorte 2023 \| Pré-RMSPE:
`2,07e-06` p.p. \| ATT: `2,421` p.p.

![](caged_scm_files/figure-gfm/cidades/3301306_casimiro_de_abreu_rj.png)

**Conceição de Macabu (RJ)** — IBGE `3301405` \| Coorte 2023 \|
Pré-RMSPE: `4,22e-06` p.p. \| ATT: `3,795` p.p.

![](caged_scm_files/figure-gfm/cidades/3301405_conceicao_de_macabu_rj.png)

**Guapimirim (RJ)** — IBGE `3301850` \| Coorte 2023 \| Pré-RMSPE:
`1,044` p.p. \| ATT: `7,821` p.p.

![](caged_scm_files/figure-gfm/cidades/3301850_guapimirim_rj.png)

**Paracambi (RJ)** — IBGE `3303609` \| Coorte 2023 \| Pré-RMSPE:
`7,24e-07` p.p. \| ATT: `8,599` p.p.

![](caged_scm_files/figure-gfm/cidades/3303609_paracambi_rj.png)

**São Sebastião do Alto (RJ)** — IBGE `3305307` \| Coorte 2023 \|
Pré-RMSPE: `1,789` p.p. \| ATT: `5,780` p.p.

![](caged_scm_files/figure-gfm/cidades/3305307_sao_sebastiao_do_alto_rj.png)

**Cacoal (RO)** — IBGE `1100049` \| Coorte 2023 \| Pré-RMSPE: `5,47e-07`
p.p. \| ATT: `0,540` p.p.

![](caged_scm_files/figure-gfm/cidades/1100049_cacoal_ro.png)

**Cerro Branco (RS)** — IBGE `4305132` \| Coorte 2023 \| Pré-RMSPE:
`0,431` p.p. \| ATT: `4,495` p.p.

![](caged_scm_files/figure-gfm/cidades/4305132_cerro_branco_rs.png)

**Lagoa Bonita do Sul (RS)** — IBGE `4311239` \| Coorte 2023 \|
Pré-RMSPE: `0,079` p.p. \| ATT: `-1,336` p.p.

![](caged_scm_files/figure-gfm/cidades/4311239_lagoa_bonita_do_sul_rs.png)

**Araranguá (SC)** — IBGE `4201406` \| Coorte 2023 \| Pré-RMSPE:
`1,89e-07` p.p. \| ATT: `-0,968` p.p.

![](caged_scm_files/figure-gfm/cidades/4201406_ararangua_sc.png)

**Balneário Camboriú (SC)** — IBGE `4202008` \| Coorte 2023 \|
Pré-RMSPE: `0,094` p.p. \| ATT: `-1,999` p.p.

![](caged_scm_files/figure-gfm/cidades/4202008_balneario_camboriu_sc.png)

**Balneário Piçarras (SC)** — IBGE `4212809` \| Coorte 2023 \|
Pré-RMSPE: `0,270` p.p. \| ATT: `1,821` p.p.

![](caged_scm_files/figure-gfm/cidades/4212809_balneario_picarras_sc.png)

**Forquilhinha (SC)** — IBGE `4205456` \| Coorte 2023 \| Pré-RMSPE:
`5,34e-07` p.p. \| ATT: `-1,182` p.p.

![](caged_scm_files/figure-gfm/cidades/4205456_forquilhinha_sc.png)

**Garopaba (SC)** — IBGE `4205704` \| Coorte 2023 \| Pré-RMSPE:
`2,71e-05` p.p. \| ATT: `-2,451` p.p.

![](caged_scm_files/figure-gfm/cidades/4205704_garopaba_sc.png)

**Governador Celso Ramos (SC)** — IBGE `4206009` \| Coorte 2023 \|
Pré-RMSPE: `6,212` p.p. \| ATT: `16,389` p.p.

![](caged_scm_files/figure-gfm/cidades/4206009_governador_celso_ramos_sc.png)

**Major Gercino (SC)** — IBGE `4210209` \| Coorte 2023 \| Pré-RMSPE:
`8,42e-06` p.p. \| ATT: `0,138` p.p.

![](caged_scm_files/figure-gfm/cidades/4210209_major_gercino_sc.png)

**Capão Bonito (SP)** — IBGE `3510203` \| Coorte 2023 \| Pré-RMSPE:
`2,78e-07` p.p. \| ATT: `-0,397` p.p.

![](caged_scm_files/figure-gfm/cidades/3510203_capao_bonito_sp.png)

**Ibaté (SP)** — IBGE `3519303` \| Coorte 2023 \| Pré-RMSPE: `0,801`
p.p. \| ATT: `-1,266` p.p.

![](caged_scm_files/figure-gfm/cidades/3519303_ibate_sp.png)

**Ipaussu (SP)** — IBGE `3520905` \| Coorte 2023 \| Pré-RMSPE:
`5,37e-07` p.p. \| ATT: `-2,926` p.p.

![](caged_scm_files/figure-gfm/cidades/3520905_ipaussu_sp.png)

**Itapetininga (SP)** — IBGE `3522307` \| Coorte 2023 \| Pré-RMSPE:
`7,97e-07` p.p. \| ATT: `-1,750` p.p.

![](caged_scm_files/figure-gfm/cidades/3522307_itapetininga_sp.png)

**Jales (SP)** — IBGE `3524808` \| Coorte 2023 \| Pré-RMSPE: `3,16e-07`
p.p. \| ATT: `-0,104` p.p.

![](caged_scm_files/figure-gfm/cidades/3524808_jales_sp.png)

**Juquitiba (SP)** — IBGE `3526209` \| Coorte 2023 \| Pré-RMSPE:
`4,80e-06` p.p. \| ATT: `-3,028` p.p.

![](caged_scm_files/figure-gfm/cidades/3526209_juquitiba_sp.png)

**Lins (SP)** — IBGE `3527108` \| Coorte 2023 \| Pré-RMSPE: `0,543` p.p.
\| ATT: `1,956` p.p.

![](caged_scm_files/figure-gfm/cidades/3527108_lins_sp.png)

**Nazaré Paulista (SP)** — IBGE `3532405` \| Coorte 2023 \| Pré-RMSPE:
`0,002` p.p. \| ATT: `3,600` p.p.

![](caged_scm_files/figure-gfm/cidades/3532405_nazare_paulista_sp.png)

**Orlândia (SP)** — IBGE `3534302` \| Coorte 2023 \| Pré-RMSPE: `0,381`
p.p. \| ATT: `-3,187` p.p.

![](caged_scm_files/figure-gfm/cidades/3534302_orlandia_sp.png)

**Piedade (SP)** — IBGE `3537800` \| Coorte 2023 \| Pré-RMSPE:
`6,07e-06` p.p. \| ATT: `1,212` p.p.

![](caged_scm_files/figure-gfm/cidades/3537800_piedade_sp.png)

**Porto Feliz (SP)** — IBGE `3540606` \| Coorte 2023 \| Pré-RMSPE:
`1,13e-07` p.p. \| ATT: `0,759` p.p.

![](caged_scm_files/figure-gfm/cidades/3540606_porto_feliz_sp.png)

**Quatá (SP)** — IBGE `3541703` \| Coorte 2023 \| Pré-RMSPE: `9,24e-07`
p.p. \| ATT: `0,260` p.p.

![](caged_scm_files/figure-gfm/cidades/3541703_quata_sp.png)

**Reginópolis (SP)** — IBGE `3542503` \| Coorte 2023 \| Pré-RMSPE:
`28,952` p.p. \| ATT: `-2,977` p.p.

![](caged_scm_files/figure-gfm/cidades/3542503_reginopolis_sp.png)

**Santa Isabel (SP)** — IBGE `3546801` \| Coorte 2023 \| Pré-RMSPE:
`7,90e-07` p.p. \| ATT: `-2,860` p.p.

![](caged_scm_files/figure-gfm/cidades/3546801_santa_isabel_sp.png)

**São Caetano do Sul (SP)** — IBGE `3548807` \| Coorte 2023 \|
Pré-RMSPE: `0,305` p.p. \| ATT: `0,177` p.p.

![](caged_scm_files/figure-gfm/cidades/3548807_sao_caetano_do_sul_sp.png)

**Tietê (SP)** — IBGE `3554508` \| Coorte 2023 \| Pré-RMSPE: `0,543`
p.p. \| ATT: `0,366` p.p.

![](caged_scm_files/figure-gfm/cidades/3554508_tiete_sp.png)

#### Coorte 2024 — 16 municípios (painel principal — Novo CAGED 2020–2025)

**Barão de Cocais (MG)** — IBGE `3105400` \| Coorte 2024 \| Pré-RMSPE:
`6,774` p.p. \| ATT: `-2,618` p.p.

![](caged_scm_files/figure-gfm/cidades/3105400_barao_de_cocais_mg.png)

**Florestal (MG)** — IBGE `3126000` \| Coorte 2024 \| Pré-RMSPE:
`2,66e-06` p.p. \| ATT: `-3,823` p.p.

![](caged_scm_files/figure-gfm/cidades/3126000_florestal_mg.png)

**Machado (MG)** — IBGE `3139003` \| Coorte 2024 \| Pré-RMSPE:
`1,51e-06` p.p. \| ATT: `2,396` p.p.

![](caged_scm_files/figure-gfm/cidades/3139003_machado_mg.png)

**São José da Lapa (MG)** — IBGE `3162955` \| Coorte 2024 \| Pré-RMSPE:
`3,46e-07` p.p. \| ATT: `-0,633` p.p.

![](caged_scm_files/figure-gfm/cidades/3162955_sao_jose_da_lapa_mg.png)

**Ribas do Rio Pardo (MS)** — IBGE `5007109` \| Coorte 2024 \|
Pré-RMSPE: `35,511` p.p. \| ATT: `-10,489` p.p.

![](caged_scm_files/figure-gfm/cidades/5007109_ribas_do_rio_pardo_ms.png)

**Antonina (PR)** — IBGE `4101200` \| Coorte 2024 \| Pré-RMSPE:
`8,00e-06` p.p. \| ATT: `-0,831` p.p.

![](caged_scm_files/figure-gfm/cidades/4101200_antonina_pr.png)

**Morretes (PR)** — IBGE `4116208` \| Coorte 2024 \| Pré-RMSPE: `1,808`
p.p. \| ATT: `-4,423` p.p.

![](caged_scm_files/figure-gfm/cidades/4116208_morretes_pr.png)

**Cantagalo (RJ)** — IBGE `3301108` \| Coorte 2024 \| Pré-RMSPE: `1,185`
p.p. \| ATT: `4,220` p.p.

![](caged_scm_files/figure-gfm/cidades/3301108_cantagalo_rj.png)

**São Fidélis (RJ)** — IBGE `3304805` \| Coorte 2024 \| Pré-RMSPE:
`4,34e-07` p.p. \| ATT: `0,718` p.p.

![](caged_scm_files/figure-gfm/cidades/3304805_sao_fidelis_rj.png)

**Canoas (RS)** — IBGE `4304606` \| Coorte 2024 \| Pré-RMSPE: `7,38e-07`
p.p. \| ATT: `-0,350` p.p.

![](caged_scm_files/figure-gfm/cidades/4304606_canoas_rs.png)

**Charqueadas (RS)** — IBGE `4305355` \| Coorte 2024 \| Pré-RMSPE:
`0,244` p.p. \| ATT: `-1,691` p.p.

![](caged_scm_files/figure-gfm/cidades/4305355_charqueadas_rs.png)

**Três Barras (SC)** — IBGE `4218301` \| Coorte 2024 \| Pré-RMSPE:
`3,44e-07` p.p. \| ATT: `-2,655` p.p.

![](caged_scm_files/figure-gfm/cidades/4218301_tres_barras_sc.png)

**Igarapava (SP)** — IBGE `3520103` \| Coorte 2024 \| Pré-RMSPE: `0,248`
p.p. \| ATT: `2,971` p.p.

![](caged_scm_files/figure-gfm/cidades/3520103_igarapava_sp.png)

**Regente Feijó (SP)** — IBGE `3542404` \| Coorte 2024 \| Pré-RMSPE:
`0,042` p.p. \| ATT: `0,369` p.p.

![](caged_scm_files/figure-gfm/cidades/3542404_regente_feijo_sp.png)

**Santa Clara d’Oeste (SP)** — IBGE `3546108` \| Coorte 2024 \|
Pré-RMSPE: `1,188` p.p. \| ATT: `-3,452` p.p.

![](caged_scm_files/figure-gfm/cidades/3546108_santa_clara_d_oeste_sp.png)

**Santo Antônio de Posse (SP)** — IBGE `3548005` \| Coorte 2024 \|
Pré-RMSPE: `9,28e-07` p.p. \| ATT: `0,556` p.p.

![](caged_scm_files/figure-gfm/cidades/3548005_santo_antonio_de_posse_sp.png)

#### Coorte 2025 — 45 municípios (painel principal — Novo CAGED 2020–2025)

**Santa Cruz Cabrália (BA)** — IBGE `2927705` \| Coorte 2025 \|
Pré-RMSPE: `6,36e-07` p.p. \| ATT: `-4,003` p.p.

![](caged_scm_files/figure-gfm/cidades/2927705_santa_cruz_cabralia_ba.png)

**Bom Sucesso (MG)** — IBGE `3108008` \| Coorte 2025 \| Pré-RMSPE:
`0,628` p.p. \| ATT: `-1,009` p.p.

![](caged_scm_files/figure-gfm/cidades/3108008_bom_sucesso_mg.png)

**Cajuri (MG)** — IBGE `3110202` \| Coorte 2025 \| Pré-RMSPE: `7,82e-07`
p.p. \| ATT: `5,020` p.p.

![](caged_scm_files/figure-gfm/cidades/3110202_cajuri_mg.png)

**Capitólio (MG)** — IBGE `3112802` \| Coorte 2025 \| Pré-RMSPE: `4,866`
p.p. \| ATT: `-0,519` p.p.

![](caged_scm_files/figure-gfm/cidades/3112802_capitolio_mg.png)

**Conceição das Alagoas (MG)** — IBGE `3117306` \| Coorte 2025 \|
Pré-RMSPE: `0,840` p.p. \| ATT: `2,636` p.p.

![](caged_scm_files/figure-gfm/cidades/3117306_conceicao_das_alagoas_mg.png)

**Desterro de Entre Rios (MG)** — IBGE `3121407` \| Coorte 2025 \|
Pré-RMSPE: `1,50e-05` p.p. \| ATT: `-22,540` p.p.

![](caged_scm_files/figure-gfm/cidades/3121407_desterro_de_entre_rios_mg.png)

**Dom Silvério (MG)** — IBGE `3122702` \| Coorte 2025 \| Pré-RMSPE:
`0,712` p.p. \| ATT: `-0,294` p.p.

![](caged_scm_files/figure-gfm/cidades/3122702_dom_silverio_mg.png)

**Ijaci (MG)** — IBGE `3130408` \| Coorte 2025 \| Pré-RMSPE: `1,473`
p.p. \| ATT: `-1,627` p.p.

![](caged_scm_files/figure-gfm/cidades/3130408_ijaci_mg.png)

**Nova Resende (MG)** — IBGE `3145109` \| Coorte 2025 \| Pré-RMSPE:
`3,204` p.p. \| ATT: `-4,136` p.p.

![](caged_scm_files/figure-gfm/cidades/3145109_nova_resende_mg.png)

**Pains (MG)** — IBGE `3146503` \| Coorte 2025 \| Pré-RMSPE: `0,125`
p.p. \| ATT: `-2,095` p.p.

![](caged_scm_files/figure-gfm/cidades/3146503_pains_mg.png)

**Palma (MG)** — IBGE `3146701` \| Coorte 2025 \| Pré-RMSPE: `1,954`
p.p. \| ATT: `9,561` p.p.

![](caged_scm_files/figure-gfm/cidades/3146701_palma_mg.png)

**Pirapetinga (MG)** — IBGE `3151107` \| Coorte 2025 \| Pré-RMSPE:
`1,117` p.p. \| ATT: `0,323` p.p.

![](caged_scm_files/figure-gfm/cidades/3151107_pirapetinga_mg.png)

**São João del Rei (MG)** — IBGE `3162500` \| Coorte 2025 \| Pré-RMSPE:
`9,80e-07` p.p. \| ATT: `1,590` p.p.

![](caged_scm_files/figure-gfm/cidades/3162500_sao_joao_del_rei_mg.png)

**Camapuã (MS)** — IBGE `5002605` \| Coorte 2025 \| Pré-RMSPE:
`9,40e-07` p.p. \| ATT: `0,656` p.p.

![](caged_scm_files/figure-gfm/cidades/5002605_camapua_ms.png)

**Sorriso (MT)** — IBGE `5107925` \| Coorte 2025 \| Pré-RMSPE: `0,146`
p.p. \| ATT: `-0,803` p.p.

![](caged_scm_files/figure-gfm/cidades/5107925_sorriso_mt.png)

**Teresina (PI)** — IBGE `2211001` \| Coorte 2025 \| Pré-RMSPE: `0,053`
p.p. \| ATT: `1,509` p.p.

![](caged_scm_files/figure-gfm/cidades/2211001_teresina_pi.png)

**Irati (PR)** — IBGE `4110706` \| Coorte 2025 \| Pré-RMSPE: `0,517`
p.p. \| ATT: `-2,825` p.p.

![](caged_scm_files/figure-gfm/cidades/4110706_irati_pr.png)

**Mauá da Serra (PR)** — IBGE `4115754` \| Coorte 2025 \| Pré-RMSPE:
`1,571` p.p. \| ATT: `-2,669` p.p.

![](caged_scm_files/figure-gfm/cidades/4115754_maua_da_serra_pr.png)

**Sertanópolis (PR)** — IBGE `4126504` \| Coorte 2025 \| Pré-RMSPE:
`0,097` p.p. \| ATT: `0,209` p.p.

![](caged_scm_files/figure-gfm/cidades/4126504_sertanopolis_pr.png)

**Itaboraí (RJ)** — IBGE `3301900` \| Coorte 2025 \| Pré-RMSPE: `4,068`
p.p. \| ATT: `4,795` p.p.

![](caged_scm_files/figure-gfm/cidades/3301900_itaborai_rj.png)

**Itaocara (RJ)** — IBGE `3302106` \| Coorte 2025 \| Pré-RMSPE:
`1,66e-06` p.p. \| ATT: `1,257` p.p.

![](caged_scm_files/figure-gfm/cidades/3302106_itaocara_rj.png)

**Japeri (RJ)** — IBGE `3302270` \| Coorte 2025 \| Pré-RMSPE: `1,005`
p.p. \| ATT: `-11,756` p.p.

![](caged_scm_files/figure-gfm/cidades/3302270_japeri_rj.png)

**Mendes (RJ)** — IBGE `3302809` \| Coorte 2025 \| Pré-RMSPE: `3,21e-06`
p.p. \| ATT: `9,848` p.p.

![](caged_scm_files/figure-gfm/cidades/3302809_mendes_rj.png)

**Vilhena (RO)** — IBGE `1100304` \| Coorte 2025 \| Pré-RMSPE: `0,288`
p.p. \| ATT: `-1,208` p.p.

![](caged_scm_files/figure-gfm/cidades/1100304_vilhena_ro.png)

**Balneário Arroio do Silva (SC)** — IBGE `4201950` \| Coorte 2025 \|
Pré-RMSPE: `1,233` p.p. \| ATT: `4,368` p.p.

![](caged_scm_files/figure-gfm/cidades/4201950_balneario_arroio_do_silva_sc.png)

**Bela Vista do Toldo (SC)** — IBGE `4202131` \| Coorte 2025 \|
Pré-RMSPE: `1,405` p.p. \| ATT: `-1,360` p.p.

![](caged_scm_files/figure-gfm/cidades/4202131_bela_vista_do_toldo_sc.png)

**Pescaria Brava (SC)** — IBGE `4212650` \| Coorte 2025 \| Pré-RMSPE:
`2,325` p.p. \| ATT: `-7,197` p.p.

![](caged_scm_files/figure-gfm/cidades/4212650_pescaria_brava_sc.png)

**Aguaí (SP)** — IBGE `3500303` \| Coorte 2025 \| Pré-RMSPE: `1,05e-04`
p.p. \| ATT: `2,002` p.p.

![](caged_scm_files/figure-gfm/cidades/3500303_aguai_sp.png)

**Bady Bassitt (SP)** — IBGE `3504602` \| Coorte 2025 \| Pré-RMSPE:
`6,851` p.p. \| ATT: `-2,371` p.p.

![](caged_scm_files/figure-gfm/cidades/3504602_bady_bassitt_sp.png)

**Guararema (SP)** — IBGE `3518305` \| Coorte 2025 \| Pré-RMSPE:
`4,63e-06` p.p. \| ATT: `3,177` p.p.

![](caged_scm_files/figure-gfm/cidades/3518305_guararema_sp.png)

**Igaratá (SP)** — IBGE `3520202` \| Coorte 2025 \| Pré-RMSPE:
`8,91e-07` p.p. \| ATT: `-8,540` p.p.

![](caged_scm_files/figure-gfm/cidades/3520202_igarata_sp.png)

**Ilha Comprida (SP)** — IBGE `3520426` \| Coorte 2025 \| Pré-RMSPE:
`5,049` p.p. \| ATT: `-1,607` p.p.

![](caged_scm_files/figure-gfm/cidades/3520426_ilha_comprida_sp.png)

**Pedro de Toledo (SP)** — IBGE `3537206` \| Coorte 2025 \| Pré-RMSPE:
`2,824` p.p. \| ATT: `4,160` p.p.

![](caged_scm_files/figure-gfm/cidades/3537206_pedro_de_toledo_sp.png)

**Penápolis (SP)** — IBGE `3537305` \| Coorte 2025 \| Pré-RMSPE:
`4,45e-07` p.p. \| ATT: `2,926` p.p.

![](caged_scm_files/figure-gfm/cidades/3537305_penapolis_sp.png)

**Pradópolis (SP)** — IBGE `3540903` \| Coorte 2025 \| Pré-RMSPE:
`0,737` p.p. \| ATT: `-0,732` p.p.

![](caged_scm_files/figure-gfm/cidades/3540903_pradopolis_sp.png)

**Santa Cruz do Rio Pardo (SP)** — IBGE `3546405` \| Coorte 2025 \|
Pré-RMSPE: `0,585` p.p. \| ATT: `4,904` p.p.

![](caged_scm_files/figure-gfm/cidades/3546405_santa_cruz_do_rio_pardo_sp.png)

**Sud Mennucci (SP)** — IBGE `3552304` \| Coorte 2025 \| Pré-RMSPE:
`7,033` p.p. \| ATT: `-7,436` p.p.

![](caged_scm_files/figure-gfm/cidades/3552304_sud_mennucci_sp.png)

**São José da Bela Vista (SP)** — IBGE `3549508` \| Coorte 2025 \|
Pré-RMSPE: `3,63e-06` p.p. \| ATT: `-0,014` p.p.

![](caged_scm_files/figure-gfm/cidades/3549508_sao_jose_da_bela_vista_sp.png)

**Taquaral (SP)** — IBGE `3553658` \| Coorte 2025 \| Pré-RMSPE: `7,094`
p.p. \| ATT: `0,024` p.p.

![](caged_scm_files/figure-gfm/cidades/3553658_taquaral_sp.png)

**Tarumã (SP)** — IBGE `3553955` \| Coorte 2025 \| Pré-RMSPE: `0,810`
p.p. \| ATT: `-3,140` p.p.

![](caged_scm_files/figure-gfm/cidades/3553955_taruma_sp.png)

**Teodoro Sampaio (SP)** — IBGE `3554300` \| Coorte 2025 \| Pré-RMSPE:
`0,979` p.p. \| ATT: `2,691` p.p.

![](caged_scm_files/figure-gfm/cidades/3554300_teodoro_sampaio_sp.png)

**Tuiuti (SP)** — IBGE `3554953` \| Coorte 2025 \| Pré-RMSPE: `2,940`
p.p. \| ATT: `2,018` p.p.

![](caged_scm_files/figure-gfm/cidades/3554953_tuiuti_sp.png)

**Tupã (SP)** — IBGE `3555000` \| Coorte 2025 \| Pré-RMSPE: `1,445` p.p.
\| ATT: `0,560` p.p.

![](caged_scm_files/figure-gfm/cidades/3555000_tupa_sp.png)

**Vargem (SP)** — IBGE `3556354` \| Coorte 2025 \| Pré-RMSPE: `7,01e-06`
p.p. \| ATT: `-2,363` p.p.

![](caged_scm_files/figure-gfm/cidades/3556354_vargem_sp.png)

**Águas da Prata (SP)** — IBGE `3500402` \| Coorte 2025 \| Pré-RMSPE:
`1,893` p.p. \| ATT: `-10,309` p.p.

![](caged_scm_files/figure-gfm/cidades/3500402_aguas_da_prata_sp.png)

#### Coorte 2015 — 6 municípios (robustez histórica — Antigo CAGED 2013–2019)

**Itatiaiuçu (MG)** — IBGE `3133709` \| Coorte 2015 \| Pré-RMSPE:
`0,208` p.p. \| ATT: `2,415` p.p.

![](caged_scm_files/figure-gfm/cidades/3133709_itatiaiucu_mg.png)

**Perdizes (MG)** — IBGE `3149804` \| Coorte 2015 \| Pré-RMSPE: `3,071`
p.p. \| ATT: `2,697` p.p.

![](caged_scm_files/figure-gfm/cidades/3149804_perdizes_mg.png)

**Tijucas do Sul (PR)** — IBGE `4127601` \| Coorte 2015 \| Pré-RMSPE:
`0,293` p.p. \| ATT: `-4,622` p.p.

![](caged_scm_files/figure-gfm/cidades/4127601_tijucas_do_sul_pr.png)

**Altinópolis (SP)** — IBGE `3501004` \| Coorte 2015 \| Pré-RMSPE:
`1,08e-06` p.p. \| ATT: `2,401` p.p.

![](caged_scm_files/figure-gfm/cidades/3501004_altinopolis_sp.png)

**Dois Córregos (SP)** — IBGE `3514106` \| Coorte 2015 \| Pré-RMSPE:
`1,80e-07` p.p. \| ATT: `0,089` p.p.

![](caged_scm_files/figure-gfm/cidades/3514106_dois_corregos_sp.png)

**Itaporanga (SP)** — IBGE `3522802` \| Coorte 2015 \| Pré-RMSPE:
`3,19e-07` p.p. \| ATT: `-1,126` p.p.

![](caged_scm_files/figure-gfm/cidades/3522802_itaporanga_sp.png)

#### Coorte 2016 — 2 municípios (robustez histórica — Antigo CAGED 2013–2019)

**Sumidouro (RJ)** — IBGE `3305703` \| Coorte 2016 \| Pré-RMSPE: `0,359`
p.p. \| ATT: `1,025` p.p.

![](caged_scm_files/figure-gfm/cidades/3305703_sumidouro_rj.png)

**Bocaina (SP)** — IBGE `3506805` \| Coorte 2016 \| Pré-RMSPE: `5,929`
p.p. \| ATT: `-3,326` p.p.

![](caged_scm_files/figure-gfm/cidades/3506805_bocaina_sp.png)

#### Coorte 2017 — 6 municípios (robustez histórica — Antigo CAGED 2013–2019)

**Ibaiti (PR)** — IBGE `4109708` \| Coorte 2017 \| Pré-RMSPE: `0,342`
p.p. \| ATT: `0,032` p.p.

![](caged_scm_files/figure-gfm/cidades/4109708_ibaiti_pr.png)

**Lidianópolis (PR)** — IBGE `4113429` \| Coorte 2017 \| Pré-RMSPE:
`0,067` p.p. \| ATT: `2,482` p.p.

![](caged_scm_files/figure-gfm/cidades/4113429_lidianopolis_pr.png)

**Conchal (SP)** — IBGE `3512209` \| Coorte 2017 \| Pré-RMSPE: `0,379`
p.p. \| ATT: `2,937` p.p.

![](caged_scm_files/figure-gfm/cidades/3512209_conchal_sp.png)

**Pedregulho (SP)** — IBGE `3537008` \| Coorte 2017 \| Pré-RMSPE:
`9,302` p.p. \| ATT: `-1,249` p.p.

![](caged_scm_files/figure-gfm/cidades/3537008_pedregulho_sp.png)

**Santa Cruz das Palmeiras (SP)** — IBGE `3546306` \| Coorte 2017 \|
Pré-RMSPE: `1,257` p.p. \| ATT: `-3,758` p.p.

![](caged_scm_files/figure-gfm/cidades/3546306_santa_cruz_das_palmeiras_sp.png)

**Santa Rita do Passa Quatro (SP)** — IBGE `3547502` \| Coorte 2017 \|
Pré-RMSPE: `2,206` p.p. \| ATT: `-0,110` p.p.

![](caged_scm_files/figure-gfm/cidades/3547502_santa_rita_do_passa_quatro_sp.png)

#### Coorte 2018 — 5 municípios (robustez histórica — Antigo CAGED 2013–2019)

**Aquiraz (CE)** — IBGE `2301000` \| Coorte 2018 \| Pré-RMSPE: `1,014`
p.p. \| ATT: `0,755` p.p.

![](caged_scm_files/figure-gfm/cidades/2301000_aquiraz_ce.png)

**Atílio Vivácqua (ES)** — IBGE `3200706` \| Coorte 2018 \| Pré-RMSPE:
`0,078` p.p. \| ATT: `-3,279` p.p.

![](caged_scm_files/figure-gfm/cidades/3200706_atilio_vivacqua_es.png)

**São José da Barra (MG)** — IBGE `3162948` \| Coorte 2018 \| Pré-RMSPE:
`3,631` p.p. \| ATT: `1,787` p.p.

![](caged_scm_files/figure-gfm/cidades/3162948_sao_jose_da_barra_mg.png)

**São João da Barra (RJ)** — IBGE `3305000` \| Coorte 2018 \| Pré-RMSPE:
`2,454` p.p. \| ATT: `29,924` p.p.

![](caged_scm_files/figure-gfm/cidades/3305000_sao_joao_da_barra_rj.png)

**Pedro Osório (RS)** — IBGE `4314209` \| Coorte 2018 \| Pré-RMSPE:
`0,336` p.p. \| ATT: `-2,419` p.p.

![](caged_scm_files/figure-gfm/cidades/4314209_pedro_osorio_rs.png)

#### Coorte 2019 — 9 municípios (robustez histórica — Antigo CAGED 2013–2019)

**Venda Nova do Imigrante (ES)** — IBGE `3205069` \| Coorte 2019 \|
Pré-RMSPE: `0,023` p.p. \| ATT: `14,889` p.p.

![](caged_scm_files/figure-gfm/cidades/3205069_venda_nova_do_imigrante_es.png)

**Arceburgo (MG)** — IBGE `3104106` \| Coorte 2019 \| Pré-RMSPE: `1,941`
p.p. \| ATT: `1,795` p.p.

![](caged_scm_files/figure-gfm/cidades/3104106_arceburgo_mg.png)

**Campo Belo (MG)** — IBGE `3111200` \| Coorte 2019 \| Pré-RMSPE:
`1,533` p.p. \| ATT: `1,836` p.p.

![](caged_scm_files/figure-gfm/cidades/3111200_campo_belo_mg.png)

**Rio das Flores (RJ)** — IBGE `3304508` \| Coorte 2019 \| Pré-RMSPE:
`5,833` p.p. \| ATT: `14,411` p.p.

![](caged_scm_files/figure-gfm/cidades/3304508_rio_das_flores_rj.png)

**Alumínio (SP)** — IBGE `3501152` \| Coorte 2019 \| Pré-RMSPE: `1,244`
p.p. \| ATT: `-0,209` p.p.

![](caged_scm_files/figure-gfm/cidades/3501152_aluminio_sp.png)

**Jardinópolis (SP)** — IBGE `3525102` \| Coorte 2019 \| Pré-RMSPE:
`0,095` p.p. \| ATT: `-1,863` p.p.

![](caged_scm_files/figure-gfm/cidades/3525102_jardinopolis_sp.png)

**Morungaba (SP)** — IBGE `3532009` \| Coorte 2019 \| Pré-RMSPE: `6,246`
p.p. \| ATT: `-1,352` p.p.

![](caged_scm_files/figure-gfm/cidades/3532009_morungaba_sp.png)

**Novo Horizonte (SP)** — IBGE `3533502` \| Coorte 2019 \| Pré-RMSPE:
`0,008` p.p. \| ATT: `-2,335` p.p.

![](caged_scm_files/figure-gfm/cidades/3533502_novo_horizonte_sp.png)

**Vargem Grande Paulista (SP)** — IBGE `3556453` \| Coorte 2019 \|
Pré-RMSPE: `2,199` p.p. \| ATT: `7,875` p.p.

![](caged_scm_files/figure-gfm/cidades/3556453_vargem_grande_paulista_sp.png)

------------------------------------------------------------------------

## 5. Validação causal: Placebo no tempo e Placebo no espaço

1.  **Placebo no tempo (`-2 anos`, pré-período `2020–2023`, 61
    municípios reais das coortes `2024–2025` atribuídos a datas
    fictícias `2022–2023`, excluindo integralmente tratados reais
    `<= 2023`, `2026` e encerradas):** por causa da quebra metodológica
    do CAGED em `2020`, não é possível antecipar em `-3 anos` sem cruzar
    a quebra de série; utiliza-se o maior deslocamento limpo com
    $T_{\text{pré}} \ge 2$ dentro do Novo CAGED (`-2 anos`). Ambos os
    métodos retornam **efeito placebo estatisticamente indistinguível de
    zero** — **1,828 p.p.** (`EP =` 1,526, `p =` 0,231) no `multisynth`
    e **1,580 p.p.** (`EP =` 1,053, `p =` 0,133) no SCM clássico
    empilhado.
2.  **Placebo no espaço (200 municípios nunca-tratados sob o mesmo
    algoritmo SCM clássico e mesma distribuição de coortes):** tanto a
    distribuição da **razão pós/pré-RMSPE** (**`p =` 0,460**, exibida em
    escala `log10` no Painel B porque o ajuste exato no casco convexo
    com $T_{\text{pré}} \le 5$ produz denominadores da ordem de `10^-6`)
    quanto o **Pós-RMSPE direto** (mediana de **3,50 p.p.** nos tratados
    contra **6,90 p.p.** nos placebos, **`p =` 0,760**) e a permutação
    da média do ATT (**`p =` 0,904**) confirmam que a trajetória
    pós-tratamento dos municípios com Tarifa Zero não se descola da
    variação aleatória observada em municípios sem a política.

![](caged_scm_files/figure-gfm/fig-placebos-1.png)<!-- -->

------------------------------------------------------------------------

## 6. Bateria completa de robustez

As três tabelas abaixo consolidam todas as especificações alternativas
estimadas:

- **Robustez A:** placebo no tempo (`-2 anos`), restrição às **coortes
  `2022–2025` com efeito fixo (`fixedeff = TRUE`, 144 tratados,
  $T_{\text{pré}} \in [2, 5]$)**, painel histórico separado do **Antigo
  CAGED (`2013–2019`, coortes `2015–2019`, 28 tratados,
  `fixedeff = TRUE`)** e denominador CLT estritamente pré-tratamento
  (**estoque fixo `2019`**).
- **Robustez B (`multisynth`) e Robustez C (SCM Clássico):**
  sensibilidade do *donor pool* Mahalanobis (`K = 30` e `K = 100`),
  remoção das covariáveis auxiliares, valores extremos de *pooling*
  (`nu = 0` e `nu = 1`), restrição à modalidade `Ônibus` urbano (164
  tratados), exclusão dos 19 municípios com quedas transitórias na RAIS
  CLT, fluxos de admissões/desligamentos no SCM clássico e desfechos em
  escala logarítmica (`log(admissoes)` e `log(desligamentos)`).

Em **100% das 31 estimações realizadas** (principais, decomposições,
placebos e robustez), o ATT médio é **estatisticamente indistinguível de
zero** ao nível de 5% (menor p-valor em toda a bateria: `p =` 0,102). Em
especial, nas **coortes `2022–2025` com `fixedeff = TRUE`** — que
removem o aviso de conservadorismo do *wild bootstrap* sem efeito fixo —
o `multisynth` estima **-0,719 p.p.** (`EP =` 0,608, `p =` 0,237) e o
SCM clássico estima **-0,570 p.p.** (`EP =` 0,361, `p =` 0,114). Na
escala logarítmica, `log(admissoes)` (-0,001 no `multisynth`, -0,017 no
SCM) e `log(desligamentos)` (-0,003 e -0,012) permanecem igualmente
nulos.

### 6.1 Robustez A — Placebo no tempo, coortes `2022–2025` (FE), Antigo CAGED e denominador fixo `2019` (`modelsummary`, PNG)

![](caged_scm_files/figure-gfm/tab_robustez_a_caged_scm.png)

*Código LaTeX (`booktabs`, `modelsummary`):*
[`tabelas_latex/tab_robustez_a_caged_scm.tex`](tabelas_latex/tab_robustez_a_caged_scm.tex).

### 6.2 Robustez B — Augmented SCM (`multisynth`): `K`, covariáveis, `nu`, amostra e logs (`modelsummary`, PNG)

![](caged_scm_files/figure-gfm/tab_robustez_b_caged_scm.png)

*Código LaTeX (`booktabs`, `modelsummary`):*
[`tabelas_latex/tab_robustez_b_caged_scm.tex`](tabelas_latex/tab_robustez_b_caged_scm.tex).

### 6.3 Robustez C — SCM Clássico Empilhado: `K`, covariáveis, amostra, fluxos e logs (`modelsummary`, PNG)

![](caged_scm_files/figure-gfm/tab_robustez_c_caged_scm.png)

*Código LaTeX (`booktabs`, `modelsummary`):*
[`tabelas_latex/tab_robustez_c_caged_scm.tex`](tabelas_latex/tab_robustez_c_caged_scm.tex).

------------------------------------------------------------------------

## 7. Síntese, limitações e distinção entre fatos verificados e hipóteses

### Fatos verificados nos dados

1.  **Efeito médio nulo e consistente entre os dois estimadores de
    Controle Sintético:** no painel principal do Novo CAGED
    (`2020–2025`, 166 tratados em `2021–2025`), o `multisynth` estima
    **-0,381 p.p.** (IC 95% \[-1,071; 0,270\], `p =` 0,252) e o SCM
    Clássico Empilhado estima **-0,401 p.p.** (IC 95% \[-1,020; 0,219\],
    `p =` 0,205). Ao filtrar os 89 municípios com
    `pré-RMSPE <= 2× mediana`, a estimativa recua para **-0,013 p.p.**
    (`p =` 0,967).
2.  **Nulidade replicada na decomposição de fluxos e em todas as 25
    checagens de robustez:** não há efeito estatisticamente
    significativo em `taxa_admissoes`, `taxa_desligamentos`, denominador
    fixo `2019`, `log(admissoes)`, `log(desligamentos)`, coortes
    `2022–2025` com `fixedeff = TRUE`, Antigo CAGED `2013–2019`
    (`2015–2019`, `fixedeff = TRUE`), `K = 30/100`, `nu = 0/1`, sem
    covariáveis, modalidade `Ônibus` urbano ou exclusão das quedas
    transitórias da RAIS CLT.
3.  **Validação em placebos:** o placebo no tempo (`-2 anos`,
    `2020–2023`, 61 tratados) é estatisticamente nulo em ambos os
    estimadores (`p =` 0,231 no `multisynth`; `p =` 0,133 no SCM
    clássico), e o placebo no espaço (200 controles) confirma ausência
    de excesso de erro pós-tratamento nos tratados (`p =` 0,460 na razão
    pós/pré-RMSPE; `p =` 0,760 no pós-RMSPE direto; `p =` 0,904 na
    permutação do ATT).
4.  **Equilíbrio pré-tratamento nas covariáveis do guia vs. diferenças
    residuais fora do modelo:** os pesos sintéticos reduzem o maior
    `|SMD|` nas 4 variáveis do guia (`log_pib_pc`, `autonomia`,
    `investimento` e `taxa_saldo_pre`) para **0,153** no `multisynth` e
    **0,020** no SCM clássico, mas persiste concentração regional mais
    alta no eixo Sudeste/Sul nos tratados (89,8% vs. 74,6% no sintético
    `multisynth`).

### Hipóteses interpretativas (não testáveis diretamente nesta base)

- **Ausência de resposta agregada no emprego formal de curto prazo ou
  efeitos localizados em nichos:** a gratuidade no transporte coletivo
  pode reduzir o custo de deslocamento de trabalhadores já empregados
  (efeito renda/bem-estar) ou estimular atividades informais e comércio
  local sem gerar aumento líquido detectável no saldo agregado CLT no
  horizonte de 1 a 4 anos.
- **Substituição do vale-transporte com baixo impacto marginal na
  demanda por trabalho formal:** para empregadores que já recolhiam
  vale-transporte, a economia de custo laboral municipal pode ser
  pequena frente a outros determinantes macroeconômicos de contratação,
  ou concentrada em setores específicos (comércio e serviços
  presenciais) diluídos no agregado municipal do CAGED.

### Limitações metodológicas e artefatos produzidos

- **Janela pré-tratamento curta imposta pela quebra de `2020`:**
  respeitar a não comparabilidade entre Antigo e Novo CAGED limita
  $T_{\text{pré}}$ a `1`–`5` anos no painel principal `2020–2025`
  (exigindo `fixedeff = FALSE` quando a coorte `2021` é incluída, onde o
  `augsynth` adverte para conservadorismo do *wild bootstrap*). A
  convergência de sinal e nulidade na robustez `2022–2025` com
  `fixedeff = TRUE` (`p =` 0,237) e no Antigo CAGED `2013–2019` (`p =`
  0,445) mitiga essa limitação.

- **Granularidade anual de `Ano_inicio` e choque de `2020`:** o ano de
  adoção `e = 0` mistura meses pré e pós-implementação, e `2020` combina
  a estreia do Novo CAGED com a pandemia de COVID-19.

- **Tabelas `modelsummary` (PNG embutidos acima + LaTeX `booktabs` para
  artigo):**

  - [`tabelas_latex/tab_principal_caged_scm.tex`](tabelas_latex/tab_principal_caged_scm.tex)
  - [`tabelas_latex/tab_robustez_a_caged_scm.tex`](tabelas_latex/tab_robustez_a_caged_scm.tex)
  - [`tabelas_latex/tab_robustez_b_caged_scm.tex`](tabelas_latex/tab_robustez_b_caged_scm.tex)
  - [`tabelas_latex/tab_robustez_c_caged_scm.tex`](tabelas_latex/tab_robustez_c_caged_scm.tex)

- **Reprodutibilidade:** o relatório completo pode ser regenerado a
  partir da raiz do repositório com:

  ``` bash
  Rscript analises/tests/test_caged_scm.R
  Rscript analises/caged_scm.R
  Rscript -e "rmarkdown::render('analises/caged_scm.Rmd', output_format = 'github_document')"
  ```
