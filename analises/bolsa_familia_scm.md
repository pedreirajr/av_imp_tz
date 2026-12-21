Impacto da Tarifa Zero no Bolsa Família Municipal: Controle Sintético
Aumentado (multisynth) e Controle Sintético Clássico Empilhado
================

- [1. Objetivo, fontes oficiais e estratégia de
  identificação](#1-objetivo-fontes-oficiais-e-estratégia-de-identificação)
  - [1.1 Fontes oficiais utilizadas (extração em
    21/12/2026)](#11-fontes-oficiais-utilizadas-extração-em-21122026)
  - [1.2 Decisões de desenho
    econométrico](#12-decisões-de-desenho-econométrico)
- [2. Auditoria das bases e funil da
  amostra](#2-auditoria-das-bases-e-funil-da-amostra)
  - [2.1 Funil de construção do painel principal (`2013–2025`, coortes
    `2021–2025`)](#21-funil-de-construção-do-painel-principal-20132025-coortes-20212025)
  - [2.2 Distribuição das coortes tratadas
    (`2021–2025`)](#22-distribuição-das-coortes-tratadas-20212025)
  - [2.3 Experiências encerradas excluídas da análise (aba `encerradas`,
    `gid = 787273366`)](#23-experiências-encerradas-excluídas-da-análise-aba-encerradas-gid--787273366)
- [3. Seleção na adoção e equilíbrio
  pré-tratamento](#3-seleção-na-adoção-e-equilíbrio-pré-tratamento)
  - [3.1 Tabela de equilíbrio de covariáveis pré-tratamento
    (`2013–2019`)](#31-tabela-de-equilíbrio-de-covariáveis-pré-tratamento-20132019)
- [4. Resultados principais: `multisynth` vs. SCM Clássico
  Empilhado](#4-resultados-principais-multisynth-vs-scm-clássico-empilhado)
  - [4.1 Tabela principal de resultados (`modelsummary`, PNG em estilo
    LaTeX
    `booktabs`)](#41-tabela-principal-de-resultados-modelsummary-png-em-estilo-latex-booktabs)
  - [4.2 Event Study comparativo em tempo de evento
    (`e = -8..+4`)](#42-event-study-comparativo-em-tempo-de-evento-e---84)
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
  - [6.1 Robustez A — Placebo no tempo, coortes `2017–2025` e desfechos
    alternativos (`modelsummary`,
    PNG)](#61-robustez-a--placebo-no-tempo-coortes-20172025-e-desfechos-alternativos-modelsummary-png)
  - [6.2 Robustez B — Augmented SCM (`multisynth`): `K`, covariáveis,
    `nu` e modalidade (`modelsummary`,
    PNG)](#62-robustez-b--augmented-scm-multisynth-k-covariáveis-nu-e-modalidade-modelsummary-png)
  - [6.3 Robustez C — SCM Clássico Empilhado: `K`, covariáveis, corte
    pré-RMSPE e modalidade (`modelsummary`,
    PNG)](#63-robustez-c--scm-clássico-empilhado-k-covariáveis-corte-pré-rmspe-e-modalidade-modelsummary-png)
- [7. Síntese, limitações e distinção entre fatos verificados e
  hipóteses](#7-síntese-limitações-e-distinção-entre-fatos-verificados-e-hipóteses)
  - [Fatos verificados nos dados](#fatos-verificados-nos-dados)
  - [Hipóteses interpretativas (não testáveis diretamente nesta
    base)](#hipóteses-interpretativas-não-testáveis-diretamente-nesta-base)
  - [Limitações metodológicas e artefatos
    produzidos](#limitações-metodológicas-e-artefatos-produzidos)

<!-- bolsa_familia_scm.md é gerado a partir de bolsa_familia_scm.Rmd. Edite o arquivo .Rmd. -->

## 1. Objetivo, fontes oficiais e estratégia de identificação

Este relatório avalia o efeito causal da adoção municipal da **Tarifa
Zero** sobre o **número de famílias beneficiárias do Bolsa Família**
(`2013–2025`), comparando lado a lado duas estratégias de **Controle
Sintético** para adoção escalonada:

1.  **Estratégia principal — Controle Sintético Aumentado com Pooling
    Parcial (`augsynth::multisynth`, Ben-Michael, Feller & Rothstein,
    2022):** estima pesos sintéticos por coorte de adoção
    (`time_cohort = TRUE`) com efeitos fixos (`fixedeff = TRUE`),
    equilibrando simultaneamente o ajuste pré-tratamento individual de
    cada coorte e o ajuste da média agregada em tempo de evento
    ($e = t - g$), incorporando as três covariáveis pré-tratamento
    (**PIB per capita**, **autonomia fiscal IFGF** e **investimentos
    IFGF**). Utiliza regularização mínima `lambda = 1e-4` para garantir
    convexidade estrita no solver OSQP quando
    $N_{\text{doadores}} \gg T_{\text{pré}}$, com inferência via *wild
    bootstrap* (1.000 replicações).
2.  **Estratégia comparativa — Controle Sintético Clássico Empilhado
    (*unit-by-unit SCM*, Abadie, Diamond & Hainmueller, 2010/2015):**
    ajusta um controle sintético independente no simplex
    ($w_{ij} \ge 0$, $\sum_j w_{ij} = 1$) via programação quadrática
    exata (`osqp`) para cada município tratado sobre seus 50 doadores
    mais próximos em distância de Mahalanobis, agregando o ATT médio em
    tempo de evento (peso igual por município tratado) com inferência
    por *jackknife* entre unidades e **teste placebo no espaço** (200
    placebos para distribuição da razão pós/pré-RMSPE).

### 1.1 Fontes oficiais utilizadas (extração em 21/12/2026)

Todas as bases são lidas diretamente de suas fontes oficiais em
memória/`tempdir()`, sem gravar nem versionar arquivos de dados no
repositório:

- **Bolsa Família (desfecho):** `bolsa_familia_mensal_municipio.parquet`
  (release
  [`data`](https://github.com/pedreirajr/av_imp_tz/releases/tag/data) de
  `pedreirajr/av_imp_tz`). Conforme auditoria do PR \#20, utiliza-se
  **`qtd_familias`** (NIS distintos dos titulares das famílias
  beneficiárias, não pessoas individuais), variável consistente com os
  totais do MDS em toda a série `2013–2025` (ao contrário de
  `valor_total`/`valor_medio`, subestimados no Auxílio Brasil entre
  `2021-12` e `2023-02`).
- **Riqueza municipal:** `pib_municipal_per_capita.parquet` (release
  [`data`](https://github.com/pedreirajr/av_imp_tz/releases/tag/data)),
  via `log(pib_pc)` médio pré-tratamento (e população estimada
  `pib * 1000 / pib_pc` para a taxa por 1.000 habitantes na robustez).
- **Capacidade de investimento e autonomia fiscal:**
  `firjan_dados_longo_completo.parquet` (release
  [`data`](https://github.com/pedreirajr/av_imp_tz/releases/tag/data)),
  indicadores `investimento` e `autonomia` (`tipo == "indice"`, escala
  `[0, 1]`).
- **Cadastro de Tarifa Zero:** planilha pública [TZ no
  Brasil](https://docs.google.com/spreadsheets/d/10dHfQIlruRbNq7Ml9ENoUQmi06JOyaRN5wvz-jMrjkA/edit?gid=1819998120#gid=1819998120)
  (Daniel Santini, FAU-USP / Harvard Dataverse
  `doi:10.7910/DVN/QD2E2P`), acessada diretamente via pacote
  **`googlesheets4` sem necessidade de autenticação**
  (`googlesheets4::gs4_deauth()`), lendo as abas `vigentes`
  (`gid = 1819998120`) e `encerradas` (`gid = 787273366`).
- **Referência territorial:** união de `geobr::read_municipality(2022)`
  e `geobr::lookup_muni(2022)` (`5.571` municípios oficiais).

### 1.2 Decisões de desenho econométrico

1.  **Frequência anual (`2013–2025`) e escala logarítmica do desfecho:**
    como `Ano_inicio` na planilha *TZ no Brasil* tem granularidade anual
    e `2026` possui apenas 4 meses no Parquet do Bolsa Família,
    agrega-se o painel em frequência anual de `2013` a `2025` (exigindo
    12 meses completos em todos os 13 anos). O desfecho principal é
    **`log(média mensal anual de qtd_familias)`**, permitindo
    interpretação em variação percentual aproximada
    ($\approx (e^{\hat{\tau}} - 1) \times 100\%$), impedindo que grandes
    municípios dominem o ATT agregado e cobrindo `2024–2025` sem
    depender da população do PIB (disponível até `2023`).
2.  **Coortes principais `2021–2025` (`8` a `12` anos pré-tratamento):**
    assegura janela pré-tratamento longa conforme recomendação de
    Abadie (2021) para evitar sobreajuste nos pesos sintéticos, mantém
    alinhamento direto com a amostra de tratados do estudo de CAGED (PR
    \#26) e permite usar a média pré-pandemia **`2013–2019`** para as
    covariáveis em 100% da amostra. As coortes **`2017–2025`** (`>= 4`
    anos pré-tratamento, covariáveis em `2013–2016`) entram como
    checagem de robustez.
3.  **Pré-seleção do *donor pool* por distância de Mahalanobis
    (`K = 50`):** entre os 5.297 municípios nunca-tratados com
    covariáveis completas, selecionam-se para cada tratado os 50
    doadores mais próximos em distância de Mahalanobis nas 3 covariáveis
    (`log_pib_pc`, `autonomia`, `investimento`) e no nível
    pré-tratamento `log_fam_pre` — reduzindo o risco de viés de
    interpolação (Abadie, 2021). O SCM clássico empilhado utiliza os 50
    doadores específicos de cada município; o `multisynth` utiliza a
    união desses doadores (2.624 municípios).

------------------------------------------------------------------------

## 2. Auditoria das bases e funil da amostra

Na auditoria automática das fontes:

- **Planilha *TZ no Brasil*:** 253 registros em `vigentes` e **11
  experiências encerradas** na aba `encerradas` (sem sobreposição de
  códigos IBGE). O código duplicado de `Teodoro Sampaio (SP)` (`3553658`
  → `3554300`) foi corrigido e validado no `geobr` (1 correção).
- **Exclusão integral das experiências encerradas:** todos os 11
  municípios da aba `encerradas` foram removidos **tanto do grupo
  tratado quanto do *donor pool***, evitando contaminação do
  contrafactual sintético e violação do pressuposto de tratamento
  absorvente.
- **Bolsa Família (`2013–2025`):** das 892.090 linhas brutas, foram
  excluídas 7 linhas sem código municipal (`code_muni = NA` em MT),
  22.280 linhas fora da janela (`2026`, ano incompleto com 4 meses) e
  **934 linhas retroativas** de `auxilio_brasil` com competência
  anterior a `2021-11`, restando zero duplicatas em
  `(code_muni, ano, mes)`. Exigindo painel balanceado de 12 meses/ano em
  todos os 13 anos (sem imputar ausência como zero), saem 5 municípios
  emancipados em 2013 (`1504752`, `4212650`, `4220000`, `4314548` e
  `5006275`), entre os quais **`Pescaria Brava (SC, 4212650)`**, da
  coorte `2025` — razão pela qual o painel principal retém **165** dos
  166 tratados de `2021–2025`.
- **PIB per capita e IFGF Firjan (`2013–2019`):** 0 observações não
  positivas em `pib_pc` na janela base e 3.300 células `NA` na Firjan
  foram preservadas como `NA` (nunca convertidas em zero); a média
  pré-tratamento `2013–2019` preserva 100% dos 165 tratados balanceados
  e 5.297 nunca-tratados.

### 2.1 Funil de construção do painel principal (`2013–2025`, coortes `2021–2025`)

| Etapa de construção da amostra | Municípios | Tratados (2021–2025) |
|:---|---:|---:|
| Painel balanceado Bolsa Familia (2013-2025, 12 meses/ano) | 5.565 | 165 |
| Apos excluir experiencias encerradas (aba encerradas) | 5.554 | 165 |
| Apos excluir tratados fora de 2021-2025 e modalidades filtradas | 5.467 | 165 |
| Apos exigir covariaveis pre-tratamento completas (PIB, IFGF, PBF) | 5.462 | 165 |

### 2.2 Distribuição das coortes tratadas (`2021–2025`)

| Coorte (Ano início) | Municípios tratados | Participação (%) | Anos pré | Anos pós |
|--------------------:|--------------------:|-----------------:|---------:|---------:|
|                2021 |                  22 |             13,3 |        8 |        5 |
|                2022 |                  30 |             18,2 |        9 |        4 |
|                2023 |                  53 |             32,1 |       10 |        3 |
|                2024 |                  16 |              9,7 |       11 |        2 |
|                2025 |                  44 |             26,7 |       12 |        1 |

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

Antes da ponderação sintética, há forte seleção positiva na adoção da
Tarifa Zero: em comparação aos 5.297 nunca-tratados, os 165 municípios
tratados apresentam PIB per capita substancialmente mais alto (`SMD =`
0,905) e autonomia fiscal muito superior (`SMD =` 1,417), com indicador
de investimento ligeiramente menor (`SMD =` -0,125).

A pré-seleção por Mahalanobis (`K = 50`, gerando união de 2.624
doadores) já reduz drasticamente o desequilíbrio, e os pesos sintéticos
eliminam quase integralmente a diferença média em ambas as estratégias:
no **SCM Clássico Empilhado**, todas as quatro variáveis atingem
`|SMD| <= 0,014`; no **`multisynth`**, `log_pib_pc`, `autonomia` e
`log_fam_pre` ficam com `|SMD| <= 0,044` e `investimento` em `|SMD| =`
0,117.

### 3.1 Tabela de equilíbrio de covariáveis pré-tratamento (`2013–2019`)

| Variável (média 2013–2019) | Tratados | Doadores brutos | SMD bruto | SMD Mahalanobis | Sint. multisynth | SMD multisynth | Sint. SCM Clássico | SMD SCM Clássico |
|:---|---:|---:|---:|---:|---:|---:|---:|---:|
| Log(PIB per capita) | 10,145 | 9,665 | 0,905 | 0,280 | 10,142 | 0,005 | 10,148 | -0,006 |
| IFGF Autonomia | 0,758 | 0,347 | 1,417 | 0,688 | 0,746 | 0,044 | 0,754 | 0,014 |
| IFGF Investimento | 0,460 | 0,484 | -0,125 | -0,085 | 0,438 | 0,117 | 0,459 | 0,004 |
| Log(Famílias PBF pré) | 6,943 | 6,853 | 0,083 | 0,117 | 6,910 | 0,030 | 6,946 | -0,003 |

![](bolsa_familia_scm_files/figure-gfm/fig-balanceamento-1.png)<!-- -->

------------------------------------------------------------------------

## 4. Resultados principais: `multisynth` vs. SCM Clássico Empilhado

Os dois métodos apontam para um sinal médio positivo em
`log(qtd_familias)` após a adoção da Tarifa Zero, porém com diferenças
importantes de **ajuste pré-tratamento** e **precisão inferencial**:

- **Augmented SCM (`augsynth::multisynth`, principal):** atinge ajuste
  pré-tratamento praticamente exato na trajetória média (`pré-RMSPE =`
  7,15e-11, `nu =` 0,224), estimando um **ATT médio pós-tratamento de
  0,0383 log-pontos (3,9%)**, com erro-padrão *wild bootstrap* de 0,0275
  (IC 95% \[-0,0125; 0,0929\], `p =` 0,164 — **não estatisticamente
  significativo a 5% na média global**). No perfil dinâmico, os
  coeficientes crescem monotonicamente de `e = 0` (0,0202, `p =` 0,403)
  até `e = +4` (0,1497, `p =` 0,046 — único horizonte estatisticamente
  significativo a 5%, porém sustentado apenas pelos `22` municípios da
  coorte `2021`).
- **SCM Clássico Empilhado (`unit-by-unit` via `osqp`, amostra completa
  `n = 165`):** estima um **ATT médio de 0,0673 log-pontos (7,0%)**, com
  EP *jackknife* de 0,0160 (IC 95% \[0,0359; 0,0986\], `p < 0,001`).
  Contudo, a inspeção do *event study* revela **desajuste pré-tratamento
  crescente antes da adoção** (`pré-RMSPE =` 0,0110, com `e = -6` em
  -0,0123 e `e = -1` em 0,0223, `p =` 0,028).
- **Convergência ao filtrar municípios de mau ajuste pré-tratamento:**
  no SCM clássico sem intercepto por unidade, uma minoria de municípios
  tratados altamente voláteis fica fora do casco convexo de seus 50
  vizinhos (os três maiores `pré-RMSPE` são Balneário Camboriú-SC
  (0,466), Abadia de Goiás-GO (0,256), Quatro Barras-PR (0,229), contra
  mediana de 0,0364). Ao aplicar o critério padrão de Abadie et
  al. (`pré-RMSPE <= 2× mediana`, retendo **125** municípios), o
  `pré-RMSPE` da trajetória média cai para 0,0023 e o ATT recua para
  **0,0330 (3,4%, EP 0,0121)** — convergindo de forma estreita para o
  valor pontual do `multisynth` (0,0383).

### 4.1 Tabela principal de resultados (`modelsummary`, PNG em estilo LaTeX `booktabs`)

![](bolsa_familia_scm_files/figure-gfm/tab_principal_bolsa_familia_scm.png)

*Código LaTeX (`booktabs`, `modelsummary`):*
[`tabelas_latex/tab_principal_bolsa_familia_scm.tex`](tabelas_latex/tab_principal_bolsa_familia_scm.tex).

### 4.2 Event Study comparativo em tempo de evento (`e = -8..+4`)

| e (t − g) | N trat. | ATT (multisynth) | EP (multisynth) | IC 95% (multisynth) | ATT (SCM Clássico) | EP (SCM Clássico) | IC 95% (SCM Clássico) |
|---:|---:|---:|---:|---:|---:|---:|---:|
| -8 | 165 | -5,68e-11 | 0,0139 | \[-0,0275; 0,0259\] | -0,0000 | 0,0049 | \[-0,0095; 0,0095\] |
| -7 | 165 | -4,90e-11 | 0,0111 | \[-0,0215; 0,0206\] | -0,0076 | 0,0052 | \[-0,0178; 0,0025\] |
| -6 | 165 | -3,50e-11 | 0,0092 | \[-0,0185; 0,0174\] | -0,0123 | 0,0050 | \[-0,0220; -0,0025\] |
| -5 | 165 | -2,50e-12 | 0,0095 | \[-0,0191; 0,0191\] | -0,0076 | 0,0053 | \[-0,0181; 0,0028\] |
| -4 | 165 | 2,36e-11 | 0,0114 | \[-0,0206; 0,0225\] | -0,0053 | 0,0057 | \[-0,0166; 0,0059\] |
| -3 | 165 | 6,97e-11 | 0,0132 | \[-0,0261; 0,0265\] | 0,0034 | 0,0056 | \[-0,0075; 0,0143\] |
| -2 | 165 | 9,45e-11 | 0,0157 | \[-0,0284; 0,0306\] | 0,0131 | 0,0072 | \[-0,0010; 0,0272\] |
| -1 | 165 | 1,41e-10 | 0,0197 | \[-0,0358; 0,0372\] | 0,0223 | 0,0101 | \[0,0024; 0,0422\] |
| 0 | 165 | 0,0202 | 0,0241 | \[-0,0270; 0,0687\] | 0,0485 | 0,0141 | \[0,0210; 0,0761\] |
| 1 | 121 | 0,0451 | 0,0322 | \[-0,0212; 0,1093\] | 0,0803 | 0,0212 | \[0,0387; 0,1218\] |
| 2 | 105 | 0,0673 | 0,0401 | \[-0,0114; 0,1449\] | 0,1155 | 0,0259 | \[0,0648; 0,1662\] |
| 3 | 52 | 0,1041 | 0,0555 | \[-0,0019; 0,2103\] | 0,1087 | 0,0373 | \[0,0355; 0,1818\] |
| 4 | 22 | 0,1497 | 0,0750 | \[0,0042; 0,2936\] | 0,1435 | 0,0489 | \[0,0476; 0,2393\] |

![](bolsa_familia_scm_files/figure-gfm/fig-event-study-1.png)<!-- -->

![](bolsa_familia_scm_files/figure-gfm/fig-trajetorias-1.png)<!-- -->

### 4.3 Heterogeneidade por coorte de adoção (`2021–2025`)

| Coorte | N trat. | ATT multisynth | EP multisynth | p (multisynth) | ATT SCM Clássico | EP SCM Clássico | Pré-RMSPE med. | Razão Pós/Pré |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 2021 | 22 | 0,1021 | 0,0539 | 0,058 | 0,1038 | 0,0318 | 0,0253 | 7,28 |
| 2022 | 30 | 0,0732 | 0,0672 | 0,276 | 0,0912 | 0,0478 | 0,0409 | 4,21 |
| 2023 | 53 | 0,0220 | 0,0467 | 0,637 | 0,1030 | 0,0346 | 0,0493 | 2,78 |
| 2024 | 16 | 0,0207 | 0,0713 | 0,772 | -0,0436 | 0,0334 | 0,0392 | 1,85 |
| 2025 | 44 | 0,0085 | 0,0411 | 0,837 | 0,0300 | 0,0171 | 0,0340 | 1,85 |

### 4.4 Municípios com maior erro pré-tratamento no SCM Clássico (top 10)

| Código IBGE | Município | UF | Coorte | Pré-RMSPE | Pós-RMSPE | Razão | ATT unidade | Doad. ativos |
|---:|:---|:--:|---:|---:|---:|---:|---:|---:|
| 4202008 | Balneário Camboriú | SC | 2023 | 0,4656 | 1,2827 | 2,75 | 1,2809 | 4 |
| 5200050 | Abadia de Goiás | GO | 2023 | 0,2563 | 0,7634 | 2,98 | 0,7522 | 4 |
| 4120804 | Quatro Barras | PR | 2022 | 0,2290 | 0,9202 | 4,02 | 0,9125 | 4 |
| 4218301 | Três Barras | SC | 2024 | 0,2087 | 0,3301 | 1,58 | -0,3282 | 6 |
| 4315305 | Quaraí | RS | 2022 | 0,1949 | 0,4381 | 2,25 | 0,4254 | 3 |
| 3161908 | São Gonçalo do Rio Abaixo | MG | 2023 | 0,1869 | 0,2850 | 1,52 | -0,2843 | 4 |
| 3504602 | Bady Bassitt | SP | 2025 | 0,1846 | 0,2470 | 1,34 | 0,2470 | 6 |
| 4201950 | Balneário Arroio do Silva | SC | 2025 | 0,1826 | 0,3958 | 2,17 | 0,3958 | 6 |
| 3106408 | Belo Vale | MG | 2023 | 0,1786 | 0,4019 | 2,25 | 0,3862 | 5 |
| 3112802 | Capitólio | MG | 2025 | 0,1683 | 0,0637 | 0,38 | 0,0637 | 5 |

### 4.5 Gráficos individuais de todos os municípios tratados (Observado vs. Controle Sintético)

Os gráficos individuais no padrão clássico de Controle Sintético (linha
contínua preta = município observado; linha tracejada preta = controle
sintético; linha vertical tracejada cinza = ano de início da Tarifa
Zero; eixo vertical em média mensal anual de famílias beneficiárias)
estão exibidos abaixo para **todos os 165 municípios tratados do painel
principal (`2021–2025`)** e, em seguida, para **todos os 24 municípios
adicionais das coortes `2017–2020`** (da estimação de robustez
`2017–2025`), totalizando **189 gráficos individuais** salvos em
`bolsa_familia_scm_files/figure-gfm/cidades/`. *(Ficam fora apenas as 11
experiências encerradas, os municípios sem janela pré/pós no PBF —
adoção `<= 2013`, `2014–2016` com 1–3 anos pré e `2026` — e Pescaria
Brava-SC por incompletude em 2013.)*

#### Coorte 2021 — 22 municípios (painel principal)

**Caucaia (CE)** — IBGE `2303709` \| Coorte 2021 \| Pré-RMSPE: `0,0364`
\| ATT (log): `0,2546`

![](bolsa_familia_scm_files/figure-gfm/cidades/2303709_caucaia_ce.png)

**Formosa (GO)** — IBGE `5208004` \| Coorte 2021 \| Pré-RMSPE: `0,0193`
\| ATT (log): `-0,0501`

![](bolsa_familia_scm_files/figure-gfm/cidades/5208004_formosa_go.png)

**Goiás (GO)** — IBGE `5208905` \| Coorte 2021 \| Pré-RMSPE: `0,0056` \|
ATT (log): `0,1873`

![](bolsa_familia_scm_files/figure-gfm/cidades/5208905_goias_go.png)

**Caeté (MG)** — IBGE `3110004` \| Coorte 2021 \| Pré-RMSPE: `0,0184` \|
ATT (log): `-0,1296`

![](bolsa_familia_scm_files/figure-gfm/cidades/3110004_caete_mg.png)

**Cláudio (MG)** — IBGE `3116605` \| Coorte 2021 \| Pré-RMSPE: `0,0271`
\| ATT (log): `0,0402`

![](bolsa_familia_scm_files/figure-gfm/cidades/3116605_claudio_mg.png)

**Conceição dos Ouros (MG)** — IBGE `3117801` \| Coorte 2021 \|
Pré-RMSPE: `0,0374` \| ATT (log): `0,2322`

![](bolsa_familia_scm_files/figure-gfm/cidades/3117801_conceicao_dos_ouros_mg.png)

**Lagoa da Prata (MG)** — IBGE `3137205` \| Coorte 2021 \| Pré-RMSPE:
`0,0028` \| ATT (log): `-0,0152`

![](bolsa_familia_scm_files/figure-gfm/cidades/3137205_lagoa_da_prata_mg.png)

**Prata (MG)** — IBGE `3152808` \| Coorte 2021 \| Pré-RMSPE: `0,0500` \|
ATT (log): `0,1864`

![](bolsa_familia_scm_files/figure-gfm/cidades/3152808_prata_mg.png)

**Queluzito (MG)** — IBGE `3153806` \| Coorte 2021 \| Pré-RMSPE:
`0,0447` \| ATT (log): `-0,2067`

![](bolsa_familia_scm_files/figure-gfm/cidades/3153806_queluzito_mg.png)

**Santana do Deserto (MG)** — IBGE `3158607` \| Coorte 2021 \|
Pré-RMSPE: `0,0173` \| ATT (log): `0,1336`

![](bolsa_familia_scm_files/figure-gfm/cidades/3158607_santana_do_deserto_mg.png)

**São Joaquim de Bicas (MG)** — IBGE `3162922` \| Coorte 2021 \|
Pré-RMSPE: `0,0711` \| ATT (log): `0,1240`

![](bolsa_familia_scm_files/figure-gfm/cidades/3162922_sao_joaquim_de_bicas_mg.png)

**Costa Rica (MS)** — IBGE `5003256` \| Coorte 2021 \| Pré-RMSPE:
`0,0728` \| ATT (log): `0,1517`

![](bolsa_familia_scm_files/figure-gfm/cidades/5003256_costa_rica_ms.png)

**Tanguá (RJ)** — IBGE `3305752` \| Coorte 2021 \| Pré-RMSPE: `0,0018`
\| ATT (log): `0,1181`

![](bolsa_familia_scm_files/figure-gfm/cidades/3305752_tangua_rj.png)

**Araçariguama (SP)** — IBGE `3502754` \| Coorte 2021 \| Pré-RMSPE:
`0,0318` \| ATT (log): `0,3164`

![](bolsa_familia_scm_files/figure-gfm/cidades/3502754_aracariguama_sp.png)

**Artur Nogueira (SP)** — IBGE `3503802` \| Coorte 2021 \| Pré-RMSPE:
`0,0263` \| ATT (log): `0,2433`

![](bolsa_familia_scm_files/figure-gfm/cidades/3503802_artur_nogueira_sp.png)

**Assis (SP)** — IBGE `3504008` \| Coorte 2021 \| Pré-RMSPE: `0,0243` \|
ATT (log): `0,1265`

![](bolsa_familia_scm_files/figure-gfm/cidades/3504008_assis_sp.png)

**Cananéia (SP)** — IBGE `3509908` \| Coorte 2021 \| Pré-RMSPE: `0,0067`
\| ATT (log): `0,3316`

![](bolsa_familia_scm_files/figure-gfm/cidades/3509908_cananeia_sp.png)

**Itapeva (SP)** — IBGE `3522406` \| Coorte 2021 \| Pré-RMSPE: `0,0105`
\| ATT (log): `-0,1426`

![](bolsa_familia_scm_files/figure-gfm/cidades/3522406_itapeva_sp.png)

**Itararé (SP)** — IBGE `3523206` \| Coorte 2021 \| Pré-RMSPE: `0,0358`
\| ATT (log): `-0,0342`

![](bolsa_familia_scm_files/figure-gfm/cidades/3523206_itarare_sp.png)

**Luís Antônio (SP)** — IBGE `3527603` \| Coorte 2021 \| Pré-RMSPE:
`0,0554` \| ATT (log): `0,0325`

![](bolsa_familia_scm_files/figure-gfm/cidades/3527603_luis_antonio_sp.png)

**São Lourenço da Serra (SP)** — IBGE `3549953` \| Coorte 2021 \|
Pré-RMSPE: `0,0224` \| ATT (log): `0,1834`

![](bolsa_familia_scm_files/figure-gfm/cidades/3549953_sao_lourenco_da_serra_sp.png)

**São Simão (SP)** — IBGE `3550902` \| Coorte 2021 \| Pré-RMSPE:
`0,0145` \| ATT (log): `0,1995`

![](bolsa_familia_scm_files/figure-gfm/cidades/3550902_sao_simao_sp.png)

#### Coorte 2022 — 30 municípios (painel principal)

**Quirinópolis (GO)** — IBGE `5218508` \| Coorte 2022 \| Pré-RMSPE:
`0,1334` \| ATT (log): `-0,0694`

![](bolsa_familia_scm_files/figure-gfm/cidades/5218508_quirinopolis_go.png)

**Andrelândia (MG)** — IBGE `3102803` \| Coorte 2022 \| Pré-RMSPE:
`0,0037` \| ATT (log): `0,0259`

![](bolsa_familia_scm_files/figure-gfm/cidades/3102803_andrelandia_mg.png)

**Arcos (MG)** — IBGE `3104205` \| Coorte 2022 \| Pré-RMSPE: `0,0301` \|
ATT (log): `0,1525`

![](bolsa_familia_scm_files/figure-gfm/cidades/3104205_arcos_mg.png)

**Dores do Indaiá (MG)** — IBGE `3123205` \| Coorte 2022 \| Pré-RMSPE:
`0,0768` \| ATT (log): `0,0158`

![](bolsa_familia_scm_files/figure-gfm/cidades/3123205_dores_do_indaia_mg.png)

**Mariana (MG)** — IBGE `3140001` \| Coorte 2022 \| Pré-RMSPE: `0,0036`
\| ATT (log): `-0,1421`

![](bolsa_familia_scm_files/figure-gfm/cidades/3140001_mariana_mg.png)

**Nova Ponte (MG)** — IBGE `3145000` \| Coorte 2022 \| Pré-RMSPE:
`0,0127` \| ATT (log): `-0,1670`

![](bolsa_familia_scm_files/figure-gfm/cidades/3145000_nova_ponte_mg.png)

**Ouro Branco (MG)** — IBGE `3145901` \| Coorte 2022 \| Pré-RMSPE:
`0,0991` \| ATT (log): `0,4843`

![](bolsa_familia_scm_files/figure-gfm/cidades/3145901_ouro_branco_mg.png)

**Pirapora (MG)** — IBGE `3151206` \| Coorte 2022 \| Pré-RMSPE: `0,0068`
\| ATT (log): `-0,1121`

![](bolsa_familia_scm_files/figure-gfm/cidades/3151206_pirapora_mg.png)

**São Lourenço (MG)** — IBGE `3163706` \| Coorte 2022 \| Pré-RMSPE:
`0,0057` \| ATT (log): `0,2634`

![](bolsa_familia_scm_files/figure-gfm/cidades/3163706_sao_lourenco_mg.png)

**Ariranha do Ivaí (PR)** — IBGE `4101853` \| Coorte 2022 \| Pré-RMSPE:
`0,0692` \| ATT (log): `0,1462`

![](bolsa_familia_scm_files/figure-gfm/cidades/4101853_ariranha_do_ivai_pr.png)

**Bituruna (PR)** — IBGE `4102901` \| Coorte 2022 \| Pré-RMSPE: `0,0353`
\| ATT (log): `0,1147`

![](bolsa_familia_scm_files/figure-gfm/cidades/4102901_bituruna_pr.png)

**Mandirituba (PR)** — IBGE `4114302` \| Coorte 2022 \| Pré-RMSPE:
`0,0569` \| ATT (log): `0,1115`

![](bolsa_familia_scm_files/figure-gfm/cidades/4114302_mandirituba_pr.png)

**Matinhos (PR)** — IBGE `4115705` \| Coorte 2022 \| Pré-RMSPE: `0,0395`
\| ATT (log): `0,1841`

![](bolsa_familia_scm_files/figure-gfm/cidades/4115705_matinhos_pr.png)

**Palmas (PR)** — IBGE `4117602` \| Coorte 2022 \| Pré-RMSPE: `0,0151`
\| ATT (log): `-0,0510`

![](bolsa_familia_scm_files/figure-gfm/cidades/4117602_palmas_pr.png)

**Paranaguá (PR)** — IBGE `4118204` \| Coorte 2022 \| Pré-RMSPE:
`0,0736` \| ATT (log): `0,1223`

![](bolsa_familia_scm_files/figure-gfm/cidades/4118204_paranagua_pr.png)

**Quatro Barras (PR)** — IBGE `4120804` \| Coorte 2022 \| Pré-RMSPE:
`0,2290` \| ATT (log): `0,9125`

![](bolsa_familia_scm_files/figure-gfm/cidades/4120804_quatro_barras_pr.png)

**Rio Branco do Sul (PR)** — IBGE `4122206` \| Coorte 2022 \| Pré-RMSPE:
`0,0596` \| ATT (log): `-0,2642`

![](bolsa_familia_scm_files/figure-gfm/cidades/4122206_rio_branco_do_sul_pr.png)

**Parobé (RS)** — IBGE `4314050` \| Coorte 2022 \| Pré-RMSPE: `0,0492`
\| ATT (log): `0,1657`

![](bolsa_familia_scm_files/figure-gfm/cidades/4314050_parobe_rs.png)

**Portão (RS)** — IBGE `4314803` \| Coorte 2022 \| Pré-RMSPE: `0,0830`
\| ATT (log): `-0,1574`

![](bolsa_familia_scm_files/figure-gfm/cidades/4314803_portao_rs.png)

**Quaraí (RS)** — IBGE `4315305` \| Coorte 2022 \| Pré-RMSPE: `0,1949`
\| ATT (log): `0,4254`

![](bolsa_familia_scm_files/figure-gfm/cidades/4315305_quarai_rs.png)

**Bombinhas (SC)** — IBGE `4202453` \| Coorte 2022 \| Pré-RMSPE:
`0,1158` \| ATT (log): `0,5412`

![](bolsa_familia_scm_files/figure-gfm/cidades/4202453_bombinhas_sc.png)

**Boa Esperança do Sul (SP)** — IBGE `3506706` \| Coorte 2022 \|
Pré-RMSPE: `0,0282` \| ATT (log): `-0,1994`

![](bolsa_familia_scm_files/figure-gfm/cidades/3506706_boa_esperanca_do_sul_sp.png)

**Cafelândia (SP)** — IBGE `3508801` \| Coorte 2022 \| Pré-RMSPE:
`0,0223` \| ATT (log): `0,1550`

![](bolsa_familia_scm_files/figure-gfm/cidades/3508801_cafelandia_sp.png)

**Maracaí (SP)** — IBGE `3528809` \| Coorte 2022 \| Pré-RMSPE: `0,0308`
\| ATT (log): `-0,2424`

![](bolsa_familia_scm_files/figure-gfm/cidades/3528809_maracai_sp.png)

**Piratininga (SP)** — IBGE `3539400` \| Coorte 2022 \| Pré-RMSPE:
`0,0422` \| ATT (log): `0,1137`

![](bolsa_familia_scm_files/figure-gfm/cidades/3539400_piratininga_sp.png)

**Ribeirão Corrente (SP)** — IBGE `3543105` \| Coorte 2022 \| Pré-RMSPE:
`0,0598` \| ATT (log): `0,3910`

![](bolsa_familia_scm_files/figure-gfm/cidades/3543105_ribeirao_corrente_sp.png)

**Santa Rosa de Viterbo (SP)** — IBGE `3547601` \| Coorte 2022 \|
Pré-RMSPE: `0,0358` \| ATT (log): `-0,1424`

![](bolsa_familia_scm_files/figure-gfm/cidades/3547601_santa_rosa_de_viterbo_sp.png)

**Santo Anastácio (SP)** — IBGE `3547700` \| Coorte 2022 \| Pré-RMSPE:
`0,0198` \| ATT (log): `-0,0692`

![](bolsa_familia_scm_files/figure-gfm/cidades/3547700_santo_anastacio_sp.png)

**Tambaú (SP)** — IBGE `3553302` \| Coorte 2022 \| Pré-RMSPE: `0,0781`
\| ATT (log): `0,0398`

![](bolsa_familia_scm_files/figure-gfm/cidades/3553302_tambau_sp.png)

**Taquarituba (SP)** — IBGE `3553807` \| Coorte 2022 \| Pré-RMSPE:
`0,0136` \| ATT (log): `-0,0116`

![](bolsa_familia_scm_files/figure-gfm/cidades/3553807_taquarituba_sp.png)

#### Coorte 2023 — 53 municípios (painel principal)

**Mata de São João (BA)** — IBGE `2921005` \| Coorte 2023 \| Pré-RMSPE:
`0,0733` \| ATT (log): `0,0145`

![](bolsa_familia_scm_files/figure-gfm/cidades/2921005_mata_de_sao_joao_ba.png)

**Quixeré (CE)** — IBGE `2311504` \| Coorte 2023 \| Pré-RMSPE: `0,0278`
\| ATT (log): `-0,0698`

![](bolsa_familia_scm_files/figure-gfm/cidades/2311504_quixere_ce.png)

**Barra de São Francisco (ES)** — IBGE `3200904` \| Coorte 2023 \|
Pré-RMSPE: `0,0512` \| ATT (log): `-0,1574`

![](bolsa_familia_scm_files/figure-gfm/cidades/3200904_barra_de_sao_francisco_es.png)

**Abadia de Goiás (GO)** — IBGE `5200050` \| Coorte 2023 \| Pré-RMSPE:
`0,2563` \| ATT (log): `0,7522`

![](bolsa_familia_scm_files/figure-gfm/cidades/5200050_abadia_de_goias_go.png)

**Luziânia (GO)** — IBGE `5212501` \| Coorte 2023 \| Pré-RMSPE: `0,0846`
\| ATT (log): `0,1688`

![](bolsa_familia_scm_files/figure-gfm/cidades/5212501_luziania_go.png)

**Belo Vale (MG)** — IBGE `3106408` \| Coorte 2023 \| Pré-RMSPE:
`0,1786` \| ATT (log): `0,3862`

![](bolsa_familia_scm_files/figure-gfm/cidades/3106408_belo_vale_mg.png)

**Brumadinho (MG)** — IBGE `3109006` \| Coorte 2023 \| Pré-RMSPE:
`0,0634` \| ATT (log): `0,0067`

![](bolsa_familia_scm_files/figure-gfm/cidades/3109006_brumadinho_mg.png)

**Coromandel (MG)** — IBGE `3119302` \| Coorte 2023 \| Pré-RMSPE:
`0,0203` \| ATT (log): `-0,0607`

![](bolsa_familia_scm_files/figure-gfm/cidades/3119302_coromandel_mg.png)

**Ibirité (MG)** — IBGE `3129806` \| Coorte 2023 \| Pré-RMSPE: `0,0227`
\| ATT (log): `-0,0677`

![](bolsa_familia_scm_files/figure-gfm/cidades/3129806_ibirite_mg.png)

**Ituiutaba (MG)** — IBGE `3134202` \| Coorte 2023 \| Pré-RMSPE:
`0,0665` \| ATT (log): `0,2237`

![](bolsa_familia_scm_files/figure-gfm/cidades/3134202_ituiutaba_mg.png)

**Leopoldina (MG)** — IBGE `3138401` \| Coorte 2023 \| Pré-RMSPE:
`0,0770` \| ATT (log): `0,0776`

![](bolsa_familia_scm_files/figure-gfm/cidades/3138401_leopoldina_mg.png)

**Monte Santo de Minas (MG)** — IBGE `3143203` \| Coorte 2023 \|
Pré-RMSPE: `0,0143` \| ATT (log): `-0,0093`

![](bolsa_familia_scm_files/figure-gfm/cidades/3143203_monte_santo_de_minas_mg.png)

**Piumhi (MG)** — IBGE `3151503` \| Coorte 2023 \| Pré-RMSPE: `0,0166`
\| ATT (log): `0,0312`

![](bolsa_familia_scm_files/figure-gfm/cidades/3151503_piumhi_mg.png)

**Sarzedo (MG)** — IBGE `3165537` \| Coorte 2023 \| Pré-RMSPE: `0,1214`
\| ATT (log): `0,3420`

![](bolsa_familia_scm_files/figure-gfm/cidades/3165537_sarzedo_mg.png)

**São Gonçalo do Rio Abaixo (MG)** — IBGE `3161908` \| Coorte 2023 \|
Pré-RMSPE: `0,1869` \| ATT (log): `-0,2843`

![](bolsa_familia_scm_files/figure-gfm/cidades/3161908_sao_goncalo_do_rio_abaixo_mg.png)

**Chapadão do Sul (MS)** — IBGE `5002951` \| Coorte 2023 \| Pré-RMSPE:
`0,1253` \| ATT (log): `0,3521`

![](bolsa_familia_scm_files/figure-gfm/cidades/5002951_chapadao_do_sul_ms.png)

**Carambeí (PR)** — IBGE `4104659` \| Coorte 2023 \| Pré-RMSPE: `0,0795`
\| ATT (log): `-0,0923`

![](bolsa_familia_scm_files/figure-gfm/cidades/4104659_carambei_pr.png)

**Cianorte (PR)** — IBGE `4105508` \| Coorte 2023 \| Pré-RMSPE: `0,0117`
\| ATT (log): `-0,0075`

![](bolsa_familia_scm_files/figure-gfm/cidades/4105508_cianorte_pr.png)

**Clevelândia (PR)** — IBGE `4105706` \| Coorte 2023 \| Pré-RMSPE:
`0,1028` \| ATT (log): `-0,1421`

![](bolsa_familia_scm_files/figure-gfm/cidades/4105706_clevelandia_pr.png)

**Engenheiro Beltrão (PR)** — IBGE `4107504` \| Coorte 2023 \|
Pré-RMSPE: `0,0135` \| ATT (log): `-0,1722`

![](bolsa_familia_scm_files/figure-gfm/cidades/4107504_engenheiro_beltrao_pr.png)

**Realeza (PR)** — IBGE `4121406` \| Coorte 2023 \| Pré-RMSPE: `0,0452`
\| ATT (log): `0,1328`

![](bolsa_familia_scm_files/figure-gfm/cidades/4121406_realeza_pr.png)

**Carmo (RJ)** — IBGE `3301207` \| Coorte 2023 \| Pré-RMSPE: `0,0194` \|
ATT (log): `-0,2009`

![](bolsa_familia_scm_files/figure-gfm/cidades/3301207_carmo_rj.png)

**Casimiro de Abreu (RJ)** — IBGE `3301306` \| Coorte 2023 \| Pré-RMSPE:
`0,0408` \| ATT (log): `0,1235`

![](bolsa_familia_scm_files/figure-gfm/cidades/3301306_casimiro_de_abreu_rj.png)

**Conceição de Macabu (RJ)** — IBGE `3301405` \| Coorte 2023 \|
Pré-RMSPE: `0,0570` \| ATT (log): `0,1439`

![](bolsa_familia_scm_files/figure-gfm/cidades/3301405_conceicao_de_macabu_rj.png)

**Guapimirim (RJ)** — IBGE `3301850` \| Coorte 2023 \| Pré-RMSPE:
`0,1398` \| ATT (log): `0,3905`

![](bolsa_familia_scm_files/figure-gfm/cidades/3301850_guapimirim_rj.png)

**Paracambi (RJ)** — IBGE `3303609` \| Coorte 2023 \| Pré-RMSPE:
`0,0276` \| ATT (log): `0,0265`

![](bolsa_familia_scm_files/figure-gfm/cidades/3303609_paracambi_rj.png)

**São Sebastião do Alto (RJ)** — IBGE `3305307` \| Coorte 2023 \|
Pré-RMSPE: `0,0051` \| ATT (log): `-0,0461`

![](bolsa_familia_scm_files/figure-gfm/cidades/3305307_sao_sebastiao_do_alto_rj.png)

**Cacoal (RO)** — IBGE `1100049` \| Coorte 2023 \| Pré-RMSPE: `0,1006`
\| ATT (log): `0,0173`

![](bolsa_familia_scm_files/figure-gfm/cidades/1100049_cacoal_ro.png)

**Cerro Branco (RS)** — IBGE `4305132` \| Coorte 2023 \| Pré-RMSPE:
`0,0208` \| ATT (log): `0,0496`

![](bolsa_familia_scm_files/figure-gfm/cidades/4305132_cerro_branco_rs.png)

**Lagoa Bonita do Sul (RS)** — IBGE `4311239` \| Coorte 2023 \|
Pré-RMSPE: `0,0210` \| ATT (log): `-0,0768`

![](bolsa_familia_scm_files/figure-gfm/cidades/4311239_lagoa_bonita_do_sul_rs.png)

**Araranguá (SC)** — IBGE `4201406` \| Coorte 2023 \| Pré-RMSPE:
`0,1333` \| ATT (log): `0,2918`

![](bolsa_familia_scm_files/figure-gfm/cidades/4201406_ararangua_sc.png)

**Balneário Camboriú (SC)** — IBGE `4202008` \| Coorte 2023 \|
Pré-RMSPE: `0,4656` \| ATT (log): `1,2809`

![](bolsa_familia_scm_files/figure-gfm/cidades/4202008_balneario_camboriu_sc.png)

**Balneário Piçarras (SC)** — IBGE `4212809` \| Coorte 2023 \|
Pré-RMSPE: `0,0444` \| ATT (log): `0,2469`

![](bolsa_familia_scm_files/figure-gfm/cidades/4212809_balneario_picarras_sc.png)

**Forquilhinha (SC)** — IBGE `4205456` \| Coorte 2023 \| Pré-RMSPE:
`0,0297` \| ATT (log): `0,4138`

![](bolsa_familia_scm_files/figure-gfm/cidades/4205456_forquilhinha_sc.png)

**Garopaba (SC)** — IBGE `4205704` \| Coorte 2023 \| Pré-RMSPE: `0,0524`
\| ATT (log): `0,2131`

![](bolsa_familia_scm_files/figure-gfm/cidades/4205704_garopaba_sc.png)

**Governador Celso Ramos (SC)** — IBGE `4206009` \| Coorte 2023 \|
Pré-RMSPE: `0,0945` \| ATT (log): `0,2204`

![](bolsa_familia_scm_files/figure-gfm/cidades/4206009_governador_celso_ramos_sc.png)

**Major Gercino (SC)** — IBGE `4210209` \| Coorte 2023 \| Pré-RMSPE:
`0,0493` \| ATT (log): `0,0673`

![](bolsa_familia_scm_files/figure-gfm/cidades/4210209_major_gercino_sc.png)

**Capão Bonito (SP)** — IBGE `3510203` \| Coorte 2023 \| Pré-RMSPE:
`0,0626` \| ATT (log): `-0,0857`

![](bolsa_familia_scm_files/figure-gfm/cidades/3510203_capao_bonito_sp.png)

**Ibaté (SP)** — IBGE `3519303` \| Coorte 2023 \| Pré-RMSPE: `0,0222` \|
ATT (log): `0,1172`

![](bolsa_familia_scm_files/figure-gfm/cidades/3519303_ibate_sp.png)

**Ipaussu (SP)** — IBGE `3520905` \| Coorte 2023 \| Pré-RMSPE: `0,0262`
\| ATT (log): `-0,0088`

![](bolsa_familia_scm_files/figure-gfm/cidades/3520905_ipaussu_sp.png)

**Itapetininga (SP)** — IBGE `3522307` \| Coorte 2023 \| Pré-RMSPE:
`0,0157` \| ATT (log): `-0,0871`

![](bolsa_familia_scm_files/figure-gfm/cidades/3522307_itapetininga_sp.png)

**Jales (SP)** — IBGE `3524808` \| Coorte 2023 \| Pré-RMSPE: `0,0102` \|
ATT (log): `-0,1352`

![](bolsa_familia_scm_files/figure-gfm/cidades/3524808_jales_sp.png)

**Juquitiba (SP)** — IBGE `3526209` \| Coorte 2023 \| Pré-RMSPE:
`0,0106` \| ATT (log): `-0,0048`

![](bolsa_familia_scm_files/figure-gfm/cidades/3526209_juquitiba_sp.png)

**Lins (SP)** — IBGE `3527108` \| Coorte 2023 \| Pré-RMSPE: `0,0054` \|
ATT (log): `0,0365`

![](bolsa_familia_scm_files/figure-gfm/cidades/3527108_lins_sp.png)

**Nazaré Paulista (SP)** — IBGE `3532405` \| Coorte 2023 \| Pré-RMSPE:
`0,0205` \| ATT (log): `0,0297`

![](bolsa_familia_scm_files/figure-gfm/cidades/3532405_nazare_paulista_sp.png)

**Orlândia (SP)** — IBGE `3534302` \| Coorte 2023 \| Pré-RMSPE: `0,0538`
\| ATT (log): `0,0667`

![](bolsa_familia_scm_files/figure-gfm/cidades/3534302_orlandia_sp.png)

**Piedade (SP)** — IBGE `3537800` \| Coorte 2023 \| Pré-RMSPE: `0,0952`
\| ATT (log): `0,2899`

![](bolsa_familia_scm_files/figure-gfm/cidades/3537800_piedade_sp.png)

**Porto Feliz (SP)** — IBGE `3540606` \| Coorte 2023 \| Pré-RMSPE:
`0,0301` \| ATT (log): `0,2072`

![](bolsa_familia_scm_files/figure-gfm/cidades/3540606_porto_feliz_sp.png)

**Quatá (SP)** — IBGE `3541703` \| Coorte 2023 \| Pré-RMSPE: `0,0533` \|
ATT (log): `-0,0308`

![](bolsa_familia_scm_files/figure-gfm/cidades/3541703_quata_sp.png)

**Reginópolis (SP)** — IBGE `3542503` \| Coorte 2023 \| Pré-RMSPE:
`0,0706` \| ATT (log): `-0,1034`

![](bolsa_familia_scm_files/figure-gfm/cidades/3542503_reginopolis_sp.png)

**Santa Isabel (SP)** — IBGE `3546801` \| Coorte 2023 \| Pré-RMSPE:
`0,0058` \| ATT (log): `0,1348`

![](bolsa_familia_scm_files/figure-gfm/cidades/3546801_santa_isabel_sp.png)

**São Caetano do Sul (SP)** — IBGE `3548807` \| Coorte 2023 \|
Pré-RMSPE: `0,0719` \| ATT (log): `0,3003`

![](bolsa_familia_scm_files/figure-gfm/cidades/3548807_sao_caetano_do_sul_sp.png)

**Tietê (SP)** — IBGE `3554508` \| Coorte 2023 \| Pré-RMSPE: `0,0313` \|
ATT (log): `0,1441`

![](bolsa_familia_scm_files/figure-gfm/cidades/3554508_tiete_sp.png)

#### Coorte 2024 — 16 municípios (painel principal)

**Barão de Cocais (MG)** — IBGE `3105400` \| Coorte 2024 \| Pré-RMSPE:
`0,0347` \| ATT (log): `-0,1591`

![](bolsa_familia_scm_files/figure-gfm/cidades/3105400_barao_de_cocais_mg.png)

**Florestal (MG)** — IBGE `3126000` \| Coorte 2024 \| Pré-RMSPE:
`0,0776` \| ATT (log): `0,0958`

![](bolsa_familia_scm_files/figure-gfm/cidades/3126000_florestal_mg.png)

**Machado (MG)** — IBGE `3139003` \| Coorte 2024 \| Pré-RMSPE: `0,0177`
\| ATT (log): `0,0882`

![](bolsa_familia_scm_files/figure-gfm/cidades/3139003_machado_mg.png)

**São José da Lapa (MG)** — IBGE `3162955` \| Coorte 2024 \| Pré-RMSPE:
`0,0368` \| ATT (log): `0,0136`

![](bolsa_familia_scm_files/figure-gfm/cidades/3162955_sao_jose_da_lapa_mg.png)

**Ribas do Rio Pardo (MS)** — IBGE `5007109` \| Coorte 2024 \|
Pré-RMSPE: `0,0415` \| ATT (log): `-0,1258`

![](bolsa_familia_scm_files/figure-gfm/cidades/5007109_ribas_do_rio_pardo_ms.png)

**Antonina (PR)** — IBGE `4101200` \| Coorte 2024 \| Pré-RMSPE: `0,0313`
\| ATT (log): `-0,0332`

![](bolsa_familia_scm_files/figure-gfm/cidades/4101200_antonina_pr.png)

**Morretes (PR)** — IBGE `4116208` \| Coorte 2024 \| Pré-RMSPE: `0,0843`
\| ATT (log): `-0,2308`

![](bolsa_familia_scm_files/figure-gfm/cidades/4116208_morretes_pr.png)

**Cantagalo (RJ)** — IBGE `3301108` \| Coorte 2024 \| Pré-RMSPE:
`0,0367` \| ATT (log): `-0,1165`

![](bolsa_familia_scm_files/figure-gfm/cidades/3301108_cantagalo_rj.png)

**São Fidélis (RJ)** — IBGE `3304805` \| Coorte 2024 \| Pré-RMSPE:
`0,0042` \| ATT (log): `0,0023`

![](bolsa_familia_scm_files/figure-gfm/cidades/3304805_sao_fidelis_rj.png)

**Canoas (RS)** — IBGE `4304606` \| Coorte 2024 \| Pré-RMSPE: `0,0303`
\| ATT (log): `0,1347`

![](bolsa_familia_scm_files/figure-gfm/cidades/4304606_canoas_rs.png)

**Charqueadas (RS)** — IBGE `4305355` \| Coorte 2024 \| Pré-RMSPE:
`0,0364` \| ATT (log): `-0,0315`

![](bolsa_familia_scm_files/figure-gfm/cidades/4305355_charqueadas_rs.png)

**Três Barras (SC)** — IBGE `4218301` \| Coorte 2024 \| Pré-RMSPE:
`0,2087` \| ATT (log): `-0,3282`

![](bolsa_familia_scm_files/figure-gfm/cidades/4218301_tres_barras_sc.png)

**Igarapava (SP)** — IBGE `3520103` \| Coorte 2024 \| Pré-RMSPE:
`0,0506` \| ATT (log): `0,0116`

![](bolsa_familia_scm_files/figure-gfm/cidades/3520103_igarapava_sp.png)

**Regente Feijó (SP)** — IBGE `3542404` \| Coorte 2024 \| Pré-RMSPE:
`0,0768` \| ATT (log): `0,1600`

![](bolsa_familia_scm_files/figure-gfm/cidades/3542404_regente_feijo_sp.png)

**Santa Clara d’Oeste (SP)** — IBGE `3546108` \| Coorte 2024 \|
Pré-RMSPE: `0,0859` \| ATT (log): `-0,1259`

![](bolsa_familia_scm_files/figure-gfm/cidades/3546108_santa_clara_d_oeste_sp.png)

**Santo Antônio de Posse (SP)** — IBGE `3548005` \| Coorte 2024 \|
Pré-RMSPE: `0,0503` \| ATT (log): `-0,0525`

![](bolsa_familia_scm_files/figure-gfm/cidades/3548005_santo_antonio_de_posse_sp.png)

#### Coorte 2025 — 44 municípios (painel principal)

**Santa Cruz Cabrália (BA)** — IBGE `2927705` \| Coorte 2025 \|
Pré-RMSPE: `0,0385` \| ATT (log): `0,0445`

![](bolsa_familia_scm_files/figure-gfm/cidades/2927705_santa_cruz_cabralia_ba.png)

**Bom Sucesso (MG)** — IBGE `3108008` \| Coorte 2025 \| Pré-RMSPE:
`0,1410` \| ATT (log): `-0,2599`

![](bolsa_familia_scm_files/figure-gfm/cidades/3108008_bom_sucesso_mg.png)

**Cajuri (MG)** — IBGE `3110202` \| Coorte 2025 \| Pré-RMSPE: `0,0220`
\| ATT (log): `-0,0386`

![](bolsa_familia_scm_files/figure-gfm/cidades/3110202_cajuri_mg.png)

**Capitólio (MG)** — IBGE `3112802` \| Coorte 2025 \| Pré-RMSPE:
`0,1683` \| ATT (log): `0,0637`

![](bolsa_familia_scm_files/figure-gfm/cidades/3112802_capitolio_mg.png)

**Conceição das Alagoas (MG)** — IBGE `3117306` \| Coorte 2025 \|
Pré-RMSPE: `0,0724` \| ATT (log): `0,1341`

![](bolsa_familia_scm_files/figure-gfm/cidades/3117306_conceicao_das_alagoas_mg.png)

**Desterro de Entre Rios (MG)** — IBGE `3121407` \| Coorte 2025 \|
Pré-RMSPE: `0,0335` \| ATT (log): `-0,0967`

![](bolsa_familia_scm_files/figure-gfm/cidades/3121407_desterro_de_entre_rios_mg.png)

**Dom Silvério (MG)** — IBGE `3122702` \| Coorte 2025 \| Pré-RMSPE:
`0,0136` \| ATT (log): `-0,0455`

![](bolsa_familia_scm_files/figure-gfm/cidades/3122702_dom_silverio_mg.png)

**Ijaci (MG)** — IBGE `3130408` \| Coorte 2025 \| Pré-RMSPE: `0,0566` \|
ATT (log): `0,1467`

![](bolsa_familia_scm_files/figure-gfm/cidades/3130408_ijaci_mg.png)

**Nova Resende (MG)** — IBGE `3145109` \| Coorte 2025 \| Pré-RMSPE:
`0,0177` \| ATT (log): `0,0275`

![](bolsa_familia_scm_files/figure-gfm/cidades/3145109_nova_resende_mg.png)

**Pains (MG)** — IBGE `3146503` \| Coorte 2025 \| Pré-RMSPE: `0,0450` \|
ATT (log): `-0,0700`

![](bolsa_familia_scm_files/figure-gfm/cidades/3146503_pains_mg.png)

**Palma (MG)** — IBGE `3146701` \| Coorte 2025 \| Pré-RMSPE: `0,0079` \|
ATT (log): `-0,0498`

![](bolsa_familia_scm_files/figure-gfm/cidades/3146701_palma_mg.png)

**Pirapetinga (MG)** — IBGE `3151107` \| Coorte 2025 \| Pré-RMSPE:
`0,0413` \| ATT (log): `-0,0862`

![](bolsa_familia_scm_files/figure-gfm/cidades/3151107_pirapetinga_mg.png)

**São João del Rei (MG)** — IBGE `3162500` \| Coorte 2025 \| Pré-RMSPE:
`0,0158` \| ATT (log): `-0,0409`

![](bolsa_familia_scm_files/figure-gfm/cidades/3162500_sao_joao_del_rei_mg.png)

**Camapuã (MS)** — IBGE `5002605` \| Coorte 2025 \| Pré-RMSPE: `0,0130`
\| ATT (log): `-0,0126`

![](bolsa_familia_scm_files/figure-gfm/cidades/5002605_camapua_ms.png)

**Sorriso (MT)** — IBGE `5107925` \| Coorte 2025 \| Pré-RMSPE: `0,0544`
\| ATT (log): `0,1765`

![](bolsa_familia_scm_files/figure-gfm/cidades/5107925_sorriso_mt.png)

**Teresina (PI)** — IBGE `2211001` \| Coorte 2025 \| Pré-RMSPE: `0,0174`
\| ATT (log): `-0,0666`

![](bolsa_familia_scm_files/figure-gfm/cidades/2211001_teresina_pi.png)

**Irati (PR)** — IBGE `4110706` \| Coorte 2025 \| Pré-RMSPE: `0,0925` \|
ATT (log): `0,0774`

![](bolsa_familia_scm_files/figure-gfm/cidades/4110706_irati_pr.png)

**Mauá da Serra (PR)** — IBGE `4115754` \| Coorte 2025 \| Pré-RMSPE:
`0,0484` \| ATT (log): `0,0980`

![](bolsa_familia_scm_files/figure-gfm/cidades/4115754_maua_da_serra_pr.png)

**Sertanópolis (PR)** — IBGE `4126504` \| Coorte 2025 \| Pré-RMSPE:
`0,0232` \| ATT (log): `0,1527`

![](bolsa_familia_scm_files/figure-gfm/cidades/4126504_sertanopolis_pr.png)

**Itaboraí (RJ)** — IBGE `3301900` \| Coorte 2025 \| Pré-RMSPE: `0,0851`
\| ATT (log): `0,0223`

![](bolsa_familia_scm_files/figure-gfm/cidades/3301900_itaborai_rj.png)

**Itaocara (RJ)** — IBGE `3302106` \| Coorte 2025 \| Pré-RMSPE: `0,0287`
\| ATT (log): `-0,0038`

![](bolsa_familia_scm_files/figure-gfm/cidades/3302106_itaocara_rj.png)

**Japeri (RJ)** — IBGE `3302270` \| Coorte 2025 \| Pré-RMSPE: `0,0197`
\| ATT (log): `-0,0292`

![](bolsa_familia_scm_files/figure-gfm/cidades/3302270_japeri_rj.png)

**Mendes (RJ)** — IBGE `3302809` \| Coorte 2025 \| Pré-RMSPE: `0,0364`
\| ATT (log): `0,0511`

![](bolsa_familia_scm_files/figure-gfm/cidades/3302809_mendes_rj.png)

**Vilhena (RO)** — IBGE `1100304` \| Coorte 2025 \| Pré-RMSPE: `0,0650`
\| ATT (log): `0,1410`

![](bolsa_familia_scm_files/figure-gfm/cidades/1100304_vilhena_ro.png)

**Balneário Arroio do Silva (SC)** — IBGE `4201950` \| Coorte 2025 \|
Pré-RMSPE: `0,1826` \| ATT (log): `0,3958`

![](bolsa_familia_scm_files/figure-gfm/cidades/4201950_balneario_arroio_do_silva_sc.png)

**Bela Vista do Toldo (SC)** — IBGE `4202131` \| Coorte 2025 \|
Pré-RMSPE: `0,0224` \| ATT (log): `-0,0606`

![](bolsa_familia_scm_files/figure-gfm/cidades/4202131_bela_vista_do_toldo_sc.png)

**Aguaí (SP)** — IBGE `3500303` \| Coorte 2025 \| Pré-RMSPE: `0,0228` \|
ATT (log): `-0,0274`

![](bolsa_familia_scm_files/figure-gfm/cidades/3500303_aguai_sp.png)

**Bady Bassitt (SP)** — IBGE `3504602` \| Coorte 2025 \| Pré-RMSPE:
`0,1846` \| ATT (log): `0,2470`

![](bolsa_familia_scm_files/figure-gfm/cidades/3504602_bady_bassitt_sp.png)

**Guararema (SP)** — IBGE `3518305` \| Coorte 2025 \| Pré-RMSPE:
`0,0274` \| ATT (log): `0,1062`

![](bolsa_familia_scm_files/figure-gfm/cidades/3518305_guararema_sp.png)

**Igaratá (SP)** — IBGE `3520202` \| Coorte 2025 \| Pré-RMSPE: `0,0345`
\| ATT (log): `-0,1003`

![](bolsa_familia_scm_files/figure-gfm/cidades/3520202_igarata_sp.png)

**Ilha Comprida (SP)** — IBGE `3520426` \| Coorte 2025 \| Pré-RMSPE:
`0,0424` \| ATT (log): `0,1934`

![](bolsa_familia_scm_files/figure-gfm/cidades/3520426_ilha_comprida_sp.png)

**Pedro de Toledo (SP)** — IBGE `3537206` \| Coorte 2025 \| Pré-RMSPE:
`0,0041` \| ATT (log): `0,0366`

![](bolsa_familia_scm_files/figure-gfm/cidades/3537206_pedro_de_toledo_sp.png)

**Penápolis (SP)** — IBGE `3537305` \| Coorte 2025 \| Pré-RMSPE:
`0,0246` \| ATT (log): `0,0663`

![](bolsa_familia_scm_files/figure-gfm/cidades/3537305_penapolis_sp.png)

**Pradópolis (SP)** — IBGE `3540903` \| Coorte 2025 \| Pré-RMSPE:
`0,0322` \| ATT (log): `0,0103`

![](bolsa_familia_scm_files/figure-gfm/cidades/3540903_pradopolis_sp.png)

**Santa Cruz do Rio Pardo (SP)** — IBGE `3546405` \| Coorte 2025 \|
Pré-RMSPE: `0,0295` \| ATT (log): `-0,0711`

![](bolsa_familia_scm_files/figure-gfm/cidades/3546405_santa_cruz_do_rio_pardo_sp.png)

**Sud Mennucci (SP)** — IBGE `3552304` \| Coorte 2025 \| Pré-RMSPE:
`0,1019` \| ATT (log): `0,1651`

![](bolsa_familia_scm_files/figure-gfm/cidades/3552304_sud_mennucci_sp.png)

**São José da Bela Vista (SP)** — IBGE `3549508` \| Coorte 2025 \|
Pré-RMSPE: `0,0276` \| ATT (log): `-0,1035`

![](bolsa_familia_scm_files/figure-gfm/cidades/3549508_sao_jose_da_bela_vista_sp.png)

**Taquaral (SP)** — IBGE `3553658` \| Coorte 2025 \| Pré-RMSPE: `0,1085`
\| ATT (log): `0,0606`

![](bolsa_familia_scm_files/figure-gfm/cidades/3553658_taquaral_sp.png)

**Tarumã (SP)** — IBGE `3553955` \| Coorte 2025 \| Pré-RMSPE: `0,0247`
\| ATT (log): `-0,0229`

![](bolsa_familia_scm_files/figure-gfm/cidades/3553955_taruma_sp.png)

**Teodoro Sampaio (SP)** — IBGE `3554300` \| Coorte 2025 \| Pré-RMSPE:
`0,0236` \| ATT (log): `0,0304`

![](bolsa_familia_scm_files/figure-gfm/cidades/3554300_teodoro_sampaio_sp.png)

**Tuiuti (SP)** — IBGE `3554953` \| Coorte 2025 \| Pré-RMSPE: `0,0488`
\| ATT (log): `0,0417`

![](bolsa_familia_scm_files/figure-gfm/cidades/3554953_tuiuti_sp.png)

**Tupã (SP)** — IBGE `3555000` \| Coorte 2025 \| Pré-RMSPE: `0,0214` \|
ATT (log): `-0,0696`

![](bolsa_familia_scm_files/figure-gfm/cidades/3555000_tupa_sp.png)

**Vargem (SP)** — IBGE `3556354` \| Coorte 2025 \| Pré-RMSPE: `0,1457`
\| ATT (log): `0,0997`

![](bolsa_familia_scm_files/figure-gfm/cidades/3556354_vargem_sp.png)

**Águas da Prata (SP)** — IBGE `3500402` \| Coorte 2025 \| Pré-RMSPE:
`0,0720` \| ATT (log): `-0,0151`

![](bolsa_familia_scm_files/figure-gfm/cidades/3500402_aguas_da_prata_sp.png)

#### Coorte 2017 — 6 municípios (robustez 2017–2025)

**Ibaiti (PR)** — IBGE `4109708` \| Coorte 2017 \| Pré-RMSPE: `0,0000`
\| ATT (log): `-0,2623`

![](bolsa_familia_scm_files/figure-gfm/cidades/4109708_ibaiti_pr.png)

**Lidianópolis (PR)** — IBGE `4113429` \| Coorte 2017 \| Pré-RMSPE:
`0,0264` \| ATT (log): `0,0301`

![](bolsa_familia_scm_files/figure-gfm/cidades/4113429_lidianopolis_pr.png)

**Conchal (SP)** — IBGE `3512209` \| Coorte 2017 \| Pré-RMSPE: `0,0000`
\| ATT (log): `0,1545`

![](bolsa_familia_scm_files/figure-gfm/cidades/3512209_conchal_sp.png)

**Pedregulho (SP)** — IBGE `3537008` \| Coorte 2017 \| Pré-RMSPE:
`0,0033` \| ATT (log): `0,1676`

![](bolsa_familia_scm_files/figure-gfm/cidades/3537008_pedregulho_sp.png)

**Santa Cruz das Palmeiras (SP)** — IBGE `3546306` \| Coorte 2017 \|
Pré-RMSPE: `0,0576` \| ATT (log): `0,0595`

![](bolsa_familia_scm_files/figure-gfm/cidades/3546306_santa_cruz_das_palmeiras_sp.png)

**Santa Rita do Passa Quatro (SP)** — IBGE `3547502` \| Coorte 2017 \|
Pré-RMSPE: `0,0048` \| ATT (log): `-0,1723`

![](bolsa_familia_scm_files/figure-gfm/cidades/3547502_santa_rita_do_passa_quatro_sp.png)

#### Coorte 2018 — 5 municípios (robustez 2017–2025)

**Aquiraz (CE)** — IBGE `2301000` \| Coorte 2018 \| Pré-RMSPE: `0,0089`
\| ATT (log): `-0,0176`

![](bolsa_familia_scm_files/figure-gfm/cidades/2301000_aquiraz_ce.png)

**Atílio Vivácqua (ES)** — IBGE `3200706` \| Coorte 2018 \| Pré-RMSPE:
`0,0009` \| ATT (log): `0,2630`

![](bolsa_familia_scm_files/figure-gfm/cidades/3200706_atilio_vivacqua_es.png)

**São José da Barra (MG)** — IBGE `3162948` \| Coorte 2018 \| Pré-RMSPE:
`0,0060` \| ATT (log): `0,7138`

![](bolsa_familia_scm_files/figure-gfm/cidades/3162948_sao_jose_da_barra_mg.png)

**São João da Barra (RJ)** — IBGE `3305000` \| Coorte 2018 \| Pré-RMSPE:
`0,1223` \| ATT (log): `0,2861`

![](bolsa_familia_scm_files/figure-gfm/cidades/3305000_sao_joao_da_barra_rj.png)

**Pedro Osório (RS)** — IBGE `4314209` \| Coorte 2018 \| Pré-RMSPE:
`0,0000` \| ATT (log): `0,0715`

![](bolsa_familia_scm_files/figure-gfm/cidades/4314209_pedro_osorio_rs.png)

#### Coorte 2019 — 9 municípios (robustez 2017–2025)

**Venda Nova do Imigrante (ES)** — IBGE `3205069` \| Coorte 2019 \|
Pré-RMSPE: `0,0408` \| ATT (log): `0,3334`

![](bolsa_familia_scm_files/figure-gfm/cidades/3205069_venda_nova_do_imigrante_es.png)

**Arceburgo (MG)** — IBGE `3104106` \| Coorte 2019 \| Pré-RMSPE:
`0,0737` \| ATT (log): `0,0898`

![](bolsa_familia_scm_files/figure-gfm/cidades/3104106_arceburgo_mg.png)

**Campo Belo (MG)** — IBGE `3111200` \| Coorte 2019 \| Pré-RMSPE:
`0,0088` \| ATT (log): `-0,0222`

![](bolsa_familia_scm_files/figure-gfm/cidades/3111200_campo_belo_mg.png)

**Rio das Flores (RJ)** — IBGE `3304508` \| Coorte 2019 \| Pré-RMSPE:
`0,0199` \| ATT (log): `0,1411`

![](bolsa_familia_scm_files/figure-gfm/cidades/3304508_rio_das_flores_rj.png)

**Alumínio (SP)** — IBGE `3501152` \| Coorte 2019 \| Pré-RMSPE: `0,0028`
\| ATT (log): `-0,3252`

![](bolsa_familia_scm_files/figure-gfm/cidades/3501152_aluminio_sp.png)

**Jardinópolis (SP)** — IBGE `3525102` \| Coorte 2019 \| Pré-RMSPE:
`0,0216` \| ATT (log): `0,1712`

![](bolsa_familia_scm_files/figure-gfm/cidades/3525102_jardinopolis_sp.png)

**Morungaba (SP)** — IBGE `3532009` \| Coorte 2019 \| Pré-RMSPE:
`0,0001` \| ATT (log): `0,3134`

![](bolsa_familia_scm_files/figure-gfm/cidades/3532009_morungaba_sp.png)

**Novo Horizonte (SP)** — IBGE `3533502` \| Coorte 2019 \| Pré-RMSPE:
`0,0176` \| ATT (log): `-0,0042`

![](bolsa_familia_scm_files/figure-gfm/cidades/3533502_novo_horizonte_sp.png)

**Vargem Grande Paulista (SP)** — IBGE `3556453` \| Coorte 2019 \|
Pré-RMSPE: `0,0232` \| ATT (log): `-0,3342`

![](bolsa_familia_scm_files/figure-gfm/cidades/3556453_vargem_grande_paulista_sp.png)

#### Coorte 2020 — 4 municípios (robustez 2017–2025)

**Comendador Levy Gasparian (RJ)** — IBGE `3300951` \| Coorte 2020 \|
Pré-RMSPE: `0,0166` \| ATT (log): `0,1554`

![](bolsa_familia_scm_files/figure-gfm/cidades/3300951_comendador_levy_gasparian_rj.png)

**Buri (SP)** — IBGE `3508009` \| Coorte 2020 \| Pré-RMSPE: `0,0044` \|
ATT (log): `0,1405`

![](bolsa_familia_scm_files/figure-gfm/cidades/3508009_buri_sp.png)

**Cerquilho (SP)** — IBGE `3511508` \| Coorte 2020 \| Pré-RMSPE:
`0,1895` \| ATT (log): `0,3025`

![](bolsa_familia_scm_files/figure-gfm/cidades/3511508_cerquilho_sp.png)

**Guaiçara (SP)** — IBGE `3517208` \| Coorte 2020 \| Pré-RMSPE: `0,0154`
\| ATT (log): `0,0620`

![](bolsa_familia_scm_files/figure-gfm/cidades/3517208_guaicara_sp.png)

------------------------------------------------------------------------

## 5. Validação causal: Placebo no tempo e Placebo no espaço

1.  **Placebo no tempo (`-3 anos`, pré-período `2013–2020`, 105
    municípios reais das coortes `2021–2023` atribuídos a datas
    fictícias `2018–2020`, excluindo integralmente tratados reais
    `<= 2020` e encerradas):** ambos os métodos produzem **efeito
    estatisticamente indistinguível de zero** — **-0,0025** (`EP =`
    0,0227, `p =` 0,912) no `multisynth` e **0,0033** (`EP =` 0,0135,
    `p =` 0,809) no SCM clássico empilhado.
2.  **Placebo no espaço (200 municípios nunca-tratados sob o mesmo
    algoritmo SCM clássico e mesma distribuição de coortes):** a
    **mediana da razão pós/pré-RMSPE** dos municípios tratados (2,755)
    **não supera** a mediana dos placebos (2,811, **`p =` 0,510**).
    Embora a permutação da média direcional do ATT apresente `p =`
    0,0000 (refletindo assimetria positiva nos gaps tratados frente à
    distribuição centrada em zero dos placebos), a ausência de
    deslocamento na razão pós/pré-RMSPE indica que a dispersão
    pós-tratamento em nível municipal individual foi elevada em todo o
    país após `2021`, recomendando prudência quanto à magnitude causal.

![](bolsa_familia_scm_files/figure-gfm/fig-placebos-1.png)<!-- -->

------------------------------------------------------------------------

## 6. Bateria completa de robustez

As tabelas abaixo consolidam todas as especificações alternativas
estimadas:

- **Robustez A:** placebo no tempo (`-3 anos`), ampliação para coortes
  **`2017–2025`** (189 tratados, covariáveis `2013–2016`), desfecho de
  dezembro (`log(qtd_familias)` em dezembro) e taxa por 1.000 habitantes
  (normalizada pela população média `2013–2019` derivada do PIB).
- **Robustez B:** sensibilidade do tamanho do *donor pool* Mahalanobis
  (`K = 30` e `K = 100`), estimação sem covariáveis auxiliares, variação
  extrema do parâmetro de *pooling* do `multisynth` (`nu = 0` sem
  *pooling* e `nu = 1` *pooling* total), corte de ajuste pré-tratamento
  (`pré-RMSPE <= 2× mediana`) e restrição à modalidade `Ônibus` urbano
  (163 tratados).

Em todas as especificações em escala logarítmica sobre os dados reais
(exceto o placebo no tempo, que é nulo), o `multisynth` permanece
estável entre **0,0348** e **0,0453 log-pontos** (sempre com
`pré-RMSPE ~ 10^-11`), e a taxa por 1.000 habitantes mantém a mesma
direção (2,30 famílias/1.000 hab., `p =` 0,177).

### 6.1 Robustez A — Placebo no tempo, coortes `2017–2025` e desfechos alternativos (`modelsummary`, PNG)

![](bolsa_familia_scm_files/figure-gfm/tab_robustez_a_bolsa_familia_scm.png)

*Código LaTeX (`booktabs`, `modelsummary`):*
[`tabelas_latex/tab_robustez_a_bolsa_familia_scm.tex`](tabelas_latex/tab_robustez_a_bolsa_familia_scm.tex).

### 6.2 Robustez B — Augmented SCM (`multisynth`): `K`, covariáveis, `nu` e modalidade (`modelsummary`, PNG)

![](bolsa_familia_scm_files/figure-gfm/tab_robustez_b_bolsa_familia_scm.png)

*Código LaTeX (`booktabs`, `modelsummary`):*
[`tabelas_latex/tab_robustez_b_bolsa_familia_scm.tex`](tabelas_latex/tab_robustez_b_bolsa_familia_scm.tex).

### 6.3 Robustez C — SCM Clássico Empilhado: `K`, covariáveis, corte pré-RMSPE e modalidade (`modelsummary`, PNG)

![](bolsa_familia_scm_files/figure-gfm/tab_robustez_c_bolsa_familia_scm.png)

*Código LaTeX (`booktabs`, `modelsummary`):*
[`tabelas_latex/tab_robustez_c_bolsa_familia_scm.tex`](tabelas_latex/tab_robustez_c_bolsa_familia_scm.tex).

------------------------------------------------------------------------

## 7. Síntese, limitações e distinção entre fatos verificados e hipóteses

### Fatos verificados nos dados

1.  **Ausência de evidência robusta de redução no Bolsa Família:** em
    nenhuma das 21 especificações estimadas (principais ou de robustez)
    observa-se efeito negativo estatisticamente significativo da Tarifa
    Zero sobre o número de famílias beneficiárias do Bolsa Família.
2.  **Sinal pontual moderadamente positivo, mas estatisticamente
    impreciso no estimador principal:** o `multisynth` estima **0,0383
    log-pontos (3,9%, IC 95% \[-0,0125; 0,0929\], `p =` 0,164)**,
    estável entre `K = 30/50/100`, `2017–2025`, dezembro, modalidade
    ônibus e valores extremos de `nu`. O único horizonte individualmente
    significativo a 5% no `multisynth` é `e = +4` (0,1497, `p =` 0,046),
    composto apenas pelos 22 municípios da coorte `2021`.
3.  **Sensibilidade do SCM clássico sem intercepto a municípios fora do
    casco convexo:** o ATT de 0,0673 (`p < 0,001`) na amostra bruta do
    SCM empilhado vem acompanhado de pré-tendência positiva em `e = -1`
    (0,0223, `p =` 0,028) e concentra-se em municípios de alto
    `pré-RMSPE`. Ao restringir aos 125 municípios com bom ajuste
    pré-tratamento (`pré-RMSPE <= 2× mediana`), a estimativa cai para
    **0,0330 (3,4%)**, alinhando-se ao `multisynth`. Além disso, a
    mediana da razão pós/pré-RMSPE dos tratados (2,755) não excede a dos
    placebos no espaço (2,811, `p =` 0,510).
4.  **Placebo no tempo nulo:** antecipando em 3 anos o tratamento das
    coortes `2021–2023` no pré-período `2013–2020`, ambos os estimadores
    retornam efeito próximo de zero (-0,0025, `p =` 0,912 no
    `multisynth`; 0,0033, `p =` 0,809 no SCM clássico).

### Hipóteses interpretativas (não testáveis diretamente nesta base)

- **Acesso administrativo / atualização cadastral:** caso o pequeno
  diferencial positivo (`+3% a +4%`) represente efeito real, uma
  hipótese é que a gratuidade no transporte facilite o deslocamento de
  famílias vulneráveis a postos do CRAS/CadÚnico, reduzindo bloqueios
  por desatualização cadastral e ampliando a taxa de cobertura efetiva.
- **Migração intrarregional ou dinâmica demográfica diferenciada:**
  municípios que adotam Tarifa Zero possuem maior riqueza
  (`PIB per capita`) e autonomia fiscal; parte do crescimento relativo
  das famílias beneficiárias nas coortes `2021–2023` pode refletir
  crescimento populacional mais acelerado (não capturado integralmente
  nas covariáveis `2013–2019`) ou interação diferenciada com a grande
  expansão nacional do Auxílio Brasil / Novo Bolsa Família em
  `2022–2023`.

### Limitações metodológicas e artefatos produzidos

- **Granularidade anual de `Ano_inicio`:** como a planilha *TZ no
  Brasil* registra apenas o ano de início, o período `e = 0` mistura
  meses pré e pós-implementação dentro do ano de adoção (atenuando o
  efeito contemporâneo em `e = 0`).

- **Expansão nacional de cobertura (`2022–2023`):** o salto nacional de
  ~14 milhões para ~21 milhões de famílias no Auxílio Brasil / Novo
  Bolsa Família eleva a variância pós-tratamento de todos os municípios
  (explicando razões pós/pré-RMSPE elevadas tanto em tratados quanto em
  placebos).

- **Tabelas `modelsummary` (PNG embutidos acima + LaTeX `booktabs` para
  artigo):**

  - [`tabelas_latex/tab_principal_bolsa_familia_scm.tex`](tabelas_latex/tab_principal_bolsa_familia_scm.tex)
  - [`tabelas_latex/tab_robustez_a_bolsa_familia_scm.tex`](tabelas_latex/tab_robustez_a_bolsa_familia_scm.tex)
  - [`tabelas_latex/tab_robustez_b_bolsa_familia_scm.tex`](tabelas_latex/tab_robustez_b_bolsa_familia_scm.tex)
  - [`tabelas_latex/tab_robustez_c_bolsa_familia_scm.tex`](tabelas_latex/tab_robustez_c_bolsa_familia_scm.tex)

- **Reprodutibilidade:** o relatório completo pode ser regenerado a
  partir da raiz do repositório com:

  ``` bash
  Rscript analises/tests/test_bolsa_familia_scm.R
  Rscript analises/bolsa_familia_scm.R
  Rscript -e "rmarkdown::render('analises/bolsa_familia_scm.Rmd', output_format = 'github_document')"
  ```
