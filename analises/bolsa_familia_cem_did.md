Impacto da Tarifa Zero no Número de Famílias Beneficiárias do Bolsa
Família: CEM + Staggered DiD (Callaway & Sant’Anna)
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
- [3. Seleção na adoção e equilíbrio pós-matching (CEM × PSM ×
  Bruto)](#3-seleção-na-adoção-e-equilíbrio-pós-matching-cem--psm--bruto)
  - [3.1 Tabela de equilíbrio de covariáveis (média
    `2017–2019`)](#31-tabela-de-equilíbrio-de-covariáveis-média-20172019)
  - [3.2 Diagnóstico de desequilíbrio residual pós-CEM (porte, região e
    nível
    pré-tratamento)](#32-diagnóstico-de-desequilíbrio-residual-pós-cem-porte-região-e-nível-pré-tratamento)
- [4. Event Study e validação das tendências
  paralelas](#4-event-study-e-validação-das-tendências-paralelas)
  - [4.1 Event Study principal —
    `log(média mensal anual de qtd_familias)`](#41-event-study-principal--logmédia-mensal-anual-de-qtd_familias)
  - [4.2 Event Study dos desfechos alternativos — Taxa por 1.000 hab. e
    Dezembro](#42-event-study-dos-desfechos-alternativos--taxa-por-1000-hab-e-dezembro)
  - [4.3 Tabela completa de coeficientes do Event Study (`e = -12` a
    `+4`, Principal e Desfechos
    Alternativos)](#43-tabela-completa-de-coeficientes-do-event-study-e---12-a-4-principal-e-desfechos-alternativos)
  - [4.4 Diagnóstico fino das pré-tendências (violação de tendências
    paralelas)](#44-diagnóstico-fino-das-pré-tendências-violação-de-tendências-paralelas)
  - [4.5 Event Study comparativo — CEM vs. PSM vs. Sem Matching
    (`e = -8` a
    `+4`)](#45-event-study-comparativo--cem-vs-psm-vs-sem-matching-e---8-a-4)
- [5. Resultados principais e
  heterogeneidade](#5-resultados-principais-e-heterogeneidade)
  - [5.1 Tabela principal de resultados (`CEM q5` + Doubly Robust
    `nevertreated`)](#51-tabela-principal-de-resultados-cem-q5--doubly-robust-nevertreated)
  - [5.2 Heterogeneidade por coorte de adoção (`g = 2021–2025`) e por
    ano-calendário
    (`t = 2021–2025`)](#52-heterogeneidade-por-coorte-de-adoção-g--20212025-e-por-ano-calendário-t--20212025)
- [6. Bateria de robustez — Tabelas comparativas (`modelsummary`, padrão
  de
  artigo)](#6-bateria-de-robustez--tabelas-comparativas-modelsummary-padrão-de-artigo)
  - [6.1 Painel A — Comparação de matching e grupo de controle
    (`log_familias`)](#61-painel-a--comparação-de-matching-e-grupo-de-controle-log_familias)
  - [6.2 Painel B — Sensibilidade de amostra, controles, antecipação,
    baseline e coortes
    (`log_familias`)](#62-painel-b--sensibilidade-de-amostra-controles-antecipação-baseline-e-coortes-log_familias)
- [7. Limitações, interpretação cautelosa e como
  reproduzir](#7-limitações-interpretação-cautelosa-e-como-reproduzir)
  - [7.1 Fatos verificados vs. hipóteses
    interpretativas](#71-fatos-verificados-vs-hipóteses-interpretativas)
  - [7.2 Como reproduzir](#72-como-reproduzir)

<!-- bolsa_familia_cem_did.md é gerado a partir de bolsa_familia_cem_did.Rmd. Edite o arquivo .Rmd. -->

## 1. Objetivo, fontes oficiais e estratégia de identificação

Este relatório avalia o efeito da adoção municipal da **Tarifa Zero**
sobre o **número de famílias beneficiárias do Bolsa Família**
(`2013–2025`), combinando **Coarsened Exact Matching (CEM)** com o
estimador de **Diferenças-em-Diferenças escalonado de Callaway &
Sant’Anna (`did::att_gt`)** e **Event Study** prévio para testar a
hipótese identificadora de tendências paralelas.

> **Síntese do diagnóstico de identificação:** embora o CEM em quintis
> alcance equilíbrio praticamente exato nas três covariáveis fiscais e
> econômicas (`L1` de 0,5513 para 0,0000, `|SMD| <=` 0,011, retendo
> 165/165 tratados), **o Event Study rejeita claramente a hipótese de
> tendências paralelas** (`p-valor Wald =` 0,0000, com 4 leads
> individuais simultaneamente significativos a 95% e inclinação
> ascendente monotônica pré-tratamento de aproximadamente `+` 0,011
> log-pontos/ano entre `e = -8` e `e = -1`). Consequentemente, o ATT
> positivo estimado pelo DiD (`+` 0,0560 log-pontos, ou aproximadamente
> `+` 5,8%) **não pode ser interpretado diretamente como efeito causal
> isolado da Tarifa Zero** sem considerar a trajetória pré-existente e a
> interação com a expansão nacional do Auxílio Brasil / Novo Bolsa
> Família pós-2021.

### 1.1 Fontes oficiais utilizadas (extração em 21/12/2026)

Todas as bases são lidas diretamente de suas fontes oficiais em
memória/`tempdir()`, sem gravar nem versionar arquivos de dados no
repositório (cache local estritamente *opt-in* via `--usar-cache`):

- **Bolsa Família (desfecho):** `bolsa_familia_mensal_municipio.parquet`
  (release
  [`data`](https://github.com/pedreirajr/av_imp_tz/releases/tag/data) de
  `pedreirajr/av_imp_tz`). Conforme auditoria do PR \#20, utiliza-se
  **`qtd_familias`** (número de famílias beneficiárias, isto é, NIS
  distintos dos titulares — não indivíduos), variável consistente com os
  totais oficiais do MDS ao longo de toda a série `2013–2025`. Os campos
  monetários `valor_total` e `valor_medio` **não** entram na estimação
  por serem subestimados na folha regular do Auxílio Brasil (`2021-12` a
  `2023-02`, ausência do Benefício Extraordinário e descontos de
  consignado).
- **Riqueza municipal:** `pib_municipal_per_capita.parquet` (release
  [`data`](https://github.com/pedreirajr/av_imp_tz/releases/tag/data)),
  via `log(pib_pc)` médio pré-tratamento (além da população implícita
  `pib * 1000 / pib_pc` para a taxa por 1.000 habitantes na robustez e o
  diagnóstico de porte).
- **Capacidade de investimento e autonomia fiscal:**
  `firjan_dados_longo_completo.parquet` (release
  [`data`](https://github.com/pedreirajr/av_imp_tz/releases/tag/data)),
  indicadores `investimento` e `autonomia` (`tipo == "indice"`, escala
  `[0, 1]`, preservando `"Dados Indisponíveis"` como `NA`, nunca `0`).
- **Cadastro de Tarifa Zero:** planilha pública [TZ no Brasil — Google
  Planilhas](https://docs.google.com/spreadsheets/d/10dHfQIlruRbNq7Ml9ENoUQmi06JOyaRN5wvz-jMrjkA/edit?gid=787273366#gid=787273366)
  (Daniel Santini, FAU-USP / Harvard Dataverse
  `doi:10.7910/DVN/QD2E2P`), acessada diretamente pelo pacote
  **`googlesheets4` sem necessidade de autenticação**
  (`googlesheets4::gs4_deauth()`), lendo explicitamente as abas
  **`vigentes`** (`gid = 1819998120`) e **`encerradas`**
  (`gid = 787273366`).
- **Referência territorial:** união de `geobr::read_municipality(2022)`
  e `geobr::lookup_muni(2022)` (`5.571` municípios oficiais, incluindo
  Fernando de Noronha `2605459` e Boa Esperança do Norte `5101837`).

### 1.2 Decisões de desenho econométrico

1.  **Frequência anual (`2013–2025`) e desfecho principal
    `log(média mensal anual de qtd_familias)`:** como `Ano_inicio` na
    planilha *TZ no Brasil* tem granularidade anual e `2026` possui
    apenas quatro meses no Parquet do Bolsa Família (`2026-01` a
    `2026-04`), agrega-se o painel em frequência anual de `2013` a
    `2025`, exigindo `12` meses completos em todos os `13` anos. O
    logaritmo natural da média mensal anual permite interpretação
    aproximada em variação percentual
    ($\approx (e^{\hat{\tau}} - 1) \times 100\%$), evita que grandes
    municípios dominem o ATT agregado e cobre `2024–2025` sem depender
    da população anual do PIB (publicada até `2023`). Como desfechos
    alternativos, estimam-se a **taxa de famílias por 1.000 habitantes**
    (denominador populacional fixo do baseline `2017–2019`, evitando
    endogeneidade pós-tratamento) e **`log(qtd_familias)` em dezembro**
    (posição de fim de ano).
2.  **Coortes principais `2021–2025` e baseline `2017–2019`:** garante
    `8` a `12` anos pré-tratamento para o Event Study, alinha o conjunto
    de municípios tratados aos estudos de CAGED (PR \#26) e Controle
    Sintético do Bolsa Família (PR \#29) e mantém as covariáveis
    pré-tratamento estritamente pré-pandemia (`2017–2019`). A coorte
    `2026` entra como `g = 0` no principal (idêntico ao PR \#26) e é
    excluída na robustez; as coortes ampliadas (`2017–2025` e
    `2014–2025`), o baseline `2013–2019` e o subpainel `2020–2025`
    também são avaliados na bateria de robustez.
3.  **Pré-processamento via CEM (`q5`) + Callaway & Sant’Anna Doubly
    Robust (`did::att_gt`):** o CEM em quintis atua estritamente sobre
    as três covariáveis fiscais/econômicas (`log_pib_pc`, `autonomia`,
    `investimento`), sem parear diretamente sobre níveis pré-tratamento
    do desfecho (evitando viés de regressão à média no DiD). Os pesos
    ATT resultantes alimentam
    `did::att_gt(..., weightsname = "peso_matching", xformla = ~ log_pib_pc + autonomia + investimento, est_method = "dr", control_group = "nevertreated", base_period = "universal", clustervars = "code_muni", bstrap = TRUE, cband = TRUE, biters = 1000)`.

------------------------------------------------------------------------

## 2. Auditoria das bases e funil da amostra

Na auditoria automática das fontes:

- **Planilha *TZ no Brasil* (`googlesheets4::gs4_deauth()`):** 253
  registros em `vigentes` (`gid = 1819998120`) e **11 experiências
  encerradas** em `encerradas` (`gid = 787273366`), sem sobreposição de
  códigos IBGE. O código duplicado de `Teodoro Sampaio (SP)` (`3553658`
  → `3554300`) foi corrigido e validado no `geobr` (1 caso), e
  divergências de grafia (como `Baddy Bassitt` → `Bady Bassitt`) foram
  padronizadas pelo `geobr`.
- **Exclusão integral das experiências encerradas (11 municípios):**
  todos os municípios da aba `encerradas` foram removidos **tanto do
  grupo tratado quanto do grupo de controle** em todas as
  especificações, com trava fatal anti-vazamento (`stop()`), impedindo
  contaminação dos controles e violação do pressuposto de tratamento
  absorvente do estimador de Callaway & Sant’Anna.
- **Bolsa Família (`2013–2025`):** das 892.090 linhas brutas do Parquet,
  foram removidas 7 linhas sem código municipal (`code_muni = NA` em
  MT), 22.280 linhas fora da janela (`2026`, ano incompleto com 4 meses)
  e **934 linhas retroativas** de `auxilio_brasil` com competência
  anterior a `2021-11`, restando zero duplicatas na chave
  `(code_muni, ano, mes)`. Exigindo painel balanceado de `12` meses/ano
  em todos os `13` anos (sem imputar ausência como zero), saem 5
  municípios emancipados em 2013 (1504752, 4212650, 4220000, 4314548,
  5006275), entre os quais **`Pescaria Brava (SC, 4212650)`**, da coorte
  `2025` — razão pela qual o painel principal `2013–2025` retém **165**
  tratados (enquanto o subpainel de robustez `2020–2025` retém **166**).
- **PIB per capita e IFGF Firjan (`2017–2019`):** 0 observações não
  positivas em `pib_pc` e 1.022 células `NA` na Firjan na janela base
  foram preservadas como `NA` (nunca convertidas em zero).

### 2.1 Funil de construção do painel principal (`2013–2025`, coortes `2021–2025`)

| Etapa de construção da amostra | Municípios | Tratados (2021–2025) |
|:---|---:|---:|
| Municípios oficiais geobr (2022) | 5.571 | 166 |
| (-) Encerradas (aba encerradas, gid=787273366) | -11 | 0 |
| (-) Já tratados antes de 2021 | -66 | 0 |
| (-) Outros filtros de amostra (modal/pós-janela) | 0 | 0 |
| Elegíveis após filtros de tratamento | 5.494 | 166 |
| Com covariáveis completas no baseline (PIB + Autonomia + Investimento) | 5.470 | 166 |
| Painel anual estritamente balanceado (2013–2025, 12 meses/ano) | 5.465 | 165 |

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

## 3. Seleção na adoção e equilíbrio pós-matching (CEM × PSM × Bruto)

Antes do matching, há forte seleção positiva na adoção da Tarifa Zero:
os 165 municípios tratados apresentam PIB per capita muito mais alto
(`SMD =` 0,873) e autonomia fiscal substancialmente superior (`SMD =`
1,404), com indicador de investimento mais baixo (`SMD =` -0,211).

O **CEM em quintis (`q5`)** retém **165/165 (100,0%)** dos municípios
tratados e **2.860** controles em **45** estratos pareados (tamanho
efetivo de amostra **ESS = 1.732,3** controles), reduzindo o
desequilíbrio multivariado $L_1$ na grade fixa de **0,5513** para
**0,0000** e levando todas as SMDs para `|SMD| <=` 0,011 com razões de
variância entre 1,004 e 1,035. O **PSM (logit 1:1, caliper 0,2)** também
equilibra as médias marginais (`|SMD| <=` 0,065), porém com menor
tamanho efetivo (**ESS = 165,0**) e maior desequilíbrio multivariado
(`L1 =` 0,2848).

### 3.1 Tabela de equilíbrio de covariáveis (média `2017–2019`)

| Método | Covariável (2017–2019) | SMD Bruto | SMD Ajustado | Razão Var. Bruta | Razão Var. Ajustada | \|SMD\| \< 0,10 |
|:---|:---|---:|---:|---:|---:|:--:|
| CEM (q5) | Log(PIB per capita) | 0,873 | -0,005 | 0,574 | 1,006 | Sim |
| CEM (q5) | IFGF Autonomia | 1,404 | 0,011 | 0,567 | 1,035 | Sim |
| CEM (q5) | IFGF Investimento | -0,211 | 0,004 | 0,923 | 1,004 | Sim |
| PSM (logit, 1:1, caliper 0.2) | Log(PIB per capita) | 0,873 | 0,065 | 0,574 | 0,942 | Sim |
| PSM (logit, 1:1, caliper 0.2) | IFGF Autonomia | 1,404 | 0,012 | 0,567 | 0,938 | Sim |
| PSM (logit, 1:1, caliper 0.2) | IFGF Investimento | -0,211 | -0,004 | 0,923 | 1,129 | Sim |

![](bolsa_familia_cem_did_files/figure-gfm/fig-love-plot-1.png)<!-- -->

### 3.2 Diagnóstico de desequilíbrio residual pós-CEM (porte, região e nível pré-tratamento)

Mesmo após balancear quase exatamente PIB per capita, autonomia e
investimento via CEM, permanecem diferenças estruturais relevantes em
dimensões **não** incluídas no pareamento — sobretudo **porte
populacional** e **concentração regional no Sudeste/Sul**, que são
determinantes importantes da dinâmica do Bolsa Família ao longo de
`2013–2025`:

| Grupo (amostra CEM q5) | N Municípios | Pop. mediana (2017–2019) | Média pond. log(pop.) | Famílias PBF mediana (2017–2019) | Média pond. log(famílias) | % Sudeste/Sul (pond.) |
|:---|---:|---:|---:|---:|---:|---:|
| Controles ponderados (CEM q5) | 2.860 | 12.924 | 10,019 | 697 | 6,807 | 75,5% |
| Tratados (TZ 2021–2025) | 165 | 23.136 | 10,129 | 971 | 6,915 | 89,7% |

------------------------------------------------------------------------

## 4. Event Study e validação das tendências paralelas

A especificação principal utiliza `base_period = "universal"`, fixando
`e = -1` (ano imediatamente anterior à adoção) como referência para
todos os períodos pré-tratamento (`e = -12` a `e = -2`, com faixa comum
balanceada das 5 coortes em `e = -8` a `-2`) e pós-tratamento (`e = 0` a
`e = +4`), com bandas de confiança simultâneas de 95% por *multiplier
bootstrap* clusterizado por município (1000 iterações).

### 4.1 Event Study principal — `log(média mensal anual de qtd_familias)`

![](bolsa_familia_cem_did_files/figure-gfm/fig-event-study-principal-1.png)<!-- -->

### 4.2 Event Study dos desfechos alternativos — Taxa por 1.000 hab. e Dezembro

![](bolsa_familia_cem_did_files/figure-gfm/fig-event-study-alt-1.png)<!-- -->

### 4.3 Tabela completa de coeficientes do Event Study (`e = -12` a `+4`, Principal e Desfechos Alternativos)

| Desfecho | Evento (e = t − g) | ATT(e) | EP | IC Simultâneo 95% | Sig. 95% |
|:---|---:|---:|---:|:--:|:--:|
| log(Famílias média anual) | -12 | -0,1148 | 0,0592 | \[-0,2785; 0,0489\] | Não |
| log(Famílias média anual) | -11 | -0,0699 | 0,0498 | \[-0,2078; 0,0681\] | Não |
| log(Famílias média anual) | -10 | -0,1192 | 0,0391 | \[-0,2274; -0,0109\] | Sim |
| log(Famílias média anual) | -9 | -0,0873 | 0,0319 | \[-0,1755; 0,0009\] | Não |
| log(Famílias média anual) | -8 | -0,0771 | 0,0268 | \[-0,1514; -0,0028\] | Sim |
| log(Famílias média anual) | -7 | -0,0722 | 0,0243 | \[-0,1394; -0,0050\] | Sim |
| log(Famílias média anual) | -6 | -0,0644 | 0,0224 | \[-0,1263; -0,0025\] | Sim |
| log(Famílias média anual) | -5 | -0,0488 | 0,0200 | \[-0,1042; 0,0067\] | Não |
| log(Famílias média anual) | -4 | -0,0368 | 0,0181 | \[-0,0868; 0,0131\] | Não |
| log(Famílias média anual) | -3 | -0,0193 | 0,0139 | \[-0,0578; 0,0191\] | Não |
| log(Famílias média anual) | -2 | -0,0161 | 0,0091 | \[-0,0413; 0,0092\] | Não |
| log(Famílias média anual) | -1 | 0,0000 | — | Referência (e = -1) | Não |
| log(Famílias média anual) | 0 | 0,0242 | 0,0084 | \[0,0009; 0,0474\] | Sim |
| log(Famílias média anual) | 1 | 0,0468 | 0,0138 | \[0,0085; 0,0851\] | Sim |
| log(Famílias média anual) | 2 | 0,0731 | 0,0197 | \[0,0187; 0,1275\] | Sim |
| log(Famílias média anual) | 3 | 0,1045 | 0,0344 | \[0,0094; 0,1996\] | Sim |
| log(Famílias média anual) | 4 | 0,1490 | 0,0359 | \[0,0496; 0,2485\] | Sim |
| Taxa / 1.000 hab. | -12 | -5,5700 | 3,7410 | \[-15,6518; 4,5117\] | Não |
| Taxa / 1.000 hab. | -11 | -2,8292 | 2,8418 | \[-10,4876; 4,8292\] | Não |
| Taxa / 1.000 hab. | -10 | -4,6441 | 2,3323 | \[-10,9296; 1,6413\] | Não |
| Taxa / 1.000 hab. | -9 | -2,6479 | 1,9467 | \[-7,8942; 2,5983\] | Não |
| Taxa / 1.000 hab. | -8 | -2,6554 | 1,5870 | \[-6,9322; 1,6214\] | Não |
| Taxa / 1.000 hab. | -7 | -2,6858 | 1,5460 | \[-6,8522; 1,4806\] | Não |
| Taxa / 1.000 hab. | -6 | -2,4984 | 1,3533 | \[-6,1453; 1,1485\] | Não |
| Taxa / 1.000 hab. | -5 | -1,8690 | 1,1336 | \[-4,9239; 1,1859\] | Não |
| Taxa / 1.000 hab. | -4 | -1,4376 | 1,0629 | \[-4,3020; 1,4268\] | Não |
| Taxa / 1.000 hab. | -3 | -0,8921 | 0,7924 | \[-3,0276; 1,2435\] | Não |
| Taxa / 1.000 hab. | -2 | -0,6270 | 0,7292 | \[-2,5922; 1,3381\] | Não |
| Taxa / 1.000 hab. | -1 | 0,0000 | — | Referência (e = -1) | Não |
| Taxa / 1.000 hab. | 0 | 1,0698 | 0,5504 | \[-0,4134; 2,5531\] | Não |
| Taxa / 1.000 hab. | 1 | 2,2903 | 1,0088 | \[-0,4283; 5,0088\] | Não |
| Taxa / 1.000 hab. | 2 | 3,8595 | 1,6518 | \[-0,5920; 8,3109\] | Não |
| Taxa / 1.000 hab. | 3 | 5,3469 | 2,3344 | \[-0,9442; 11,6381\] | Não |
| Taxa / 1.000 hab. | 4 | 9,1662 | 4,1092 | \[-1,9079; 20,2403\] | Não |
| log(Famílias dezembro) | -12 | -0,0970 | 0,0586 | \[-0,2580; 0,0640\] | Não |
| log(Famílias dezembro) | -11 | -0,0626 | 0,0518 | \[-0,2048; 0,0796\] | Não |
| log(Famílias dezembro) | -10 | -0,1266 | 0,0390 | \[-0,2338; -0,0194\] | Sim |
| log(Famílias dezembro) | -9 | -0,1009 | 0,0327 | \[-0,1906; -0,0112\] | Sim |
| log(Famílias dezembro) | -8 | -0,0838 | 0,0279 | \[-0,1603; -0,0073\] | Sim |
| log(Famílias dezembro) | -7 | -0,0826 | 0,0251 | \[-0,1514; -0,0137\] | Sim |
| log(Famílias dezembro) | -6 | -0,0718 | 0,0233 | \[-0,1357; -0,0078\] | Sim |
| log(Famílias dezembro) | -5 | -0,0526 | 0,0216 | \[-0,1118; 0,0065\] | Não |
| log(Famílias dezembro) | -4 | -0,0482 | 0,0191 | \[-0,1006; 0,0042\] | Não |
| log(Famílias dezembro) | -3 | -0,0261 | 0,0158 | \[-0,0696; 0,0173\] | Não |
| log(Famílias dezembro) | -2 | -0,0345 | 0,0114 | \[-0,0658; -0,0033\] | Sim |
| log(Famílias dezembro) | -1 | 0,0000 | — | Referência (e = -1) | Não |
| log(Famílias dezembro) | 0 | 0,0132 | 0,0106 | \[-0,0158; 0,0422\] | Não |
| log(Famílias dezembro) | 1 | 0,0374 | 0,0156 | \[-0,0055; 0,0803\] | Não |
| log(Famílias dezembro) | 2 | 0,0554 | 0,0204 | \[-0,0005; 0,1113\] | Não |
| log(Famílias dezembro) | 3 | 0,1126 | 0,0336 | \[0,0204; 0,2049\] | Sim |
| log(Famílias dezembro) | 4 | 0,1566 | 0,0400 | \[0,0467; 0,2665\] | Sim |

### 4.4 Diagnóstico fino das pré-tendências (violação de tendências paralelas)

O Event Study expõe uma **violação sistemática da hipótese de tendências
paralelas** antes da implementação da Tarifa Zero:

1.  **Rampa ascendente monotônica pré-tratamento:** em `log_familias`,
    os coeficientes pré-tratamento sobem monotonicamente de **-0,0771**
    em `e = -8` até **-0,0161** em `e = -2` e `0,0000` em `e = -1`
    (inclinação média pré-tratamento de aproximadamente **`+` 0,011
    log-pontos/ano**, ou ~`+1,1%/ano`). Quatro leads (e = -10, e = -8, e
    = -7, e = -6) excluem zero no intervalo de confiança simultâneo de
    95%, e o teste conjunto de Wald sobre todos os pares pré-tratamento
    `(g, t < g - 1)` rejeita tendências paralelas em **todas as 18
    especificações estimadas** (`p =` 0,0000 no principal; `p =` 0,0040
    em taxa por 1.000 hab.; `p =` 0,0064 no PSM).
2.  **Inspeção das células individuais `ATT(g, t)` pré-tratamento:** a
    tabela abaixo lista os 15 pares pré-tratamento com maior `|z|` no
    modelo principal. Observa-se que a divergência pré-tratamento é
    especialmente pronunciada na maior coorte do painel (**`g = 2023`**,
    `n = 53` municípios, com `z` entre -2,61 e -3,97 em todos os anos
    `2013–2021`), mas aparece com o mesmo sinal negativo crescente em
    `g = 2025` e `g = 2021` — confirmando tratar-se de uma tendência
    estrutural do conjunto tratado, e não de um outlier isolado.
3.  **Papel parcial de porte e região:** ao incluir
    **`+ log_pop + regiao`** na regressão DR sobre os pesos CEM
    (`cem_dr_pop_regiao`), os leads pré-tratamento caem quase pela
    metade (ex.: `e = -8` recua de -0,0771 para -0,0464, e nenhum lead
    individual permanece significativo no IC simultâneo de 95%), mas o
    padrão ascendente monotônico e a rejeição no teste de Wald persistem
    (`p =` 0,0005).
4.  **Inclinação pós-tratamento mais acentuada, porém confundida com a
    pré-tendência:** após `e = -1`, os coeficientes sobem de **`+`
    0,0242** em `e = 0` para **`+` 0,1490** em `e = +4` (inclinação de
    ~`+` 0,030 log-pontos/ano), refletindo tanto a continuação da
    trajetória diferencial pré-existente quanto o período coincidente da
    expansão nacional do Auxílio Brasil / Novo Bolsa Família
    (`2022–2023`).

| Coorte (g) | Ano (t) | Evento (e) | ATT(g, t) |     EP | Estatística z |
|-----------:|--------:|-----------:|----------:|-------:|--------------:|
|       2023 |    2021 |         -2 |   -0,0750 | 0,0189 |         -3,97 |
|       2023 |    2013 |        -10 |   -0,1855 | 0,0496 |         -3,74 |
|       2023 |    2020 |         -3 |   -0,0731 | 0,0206 |         -3,55 |
|       2023 |    2014 |         -9 |   -0,1655 | 0,0494 |         -3,35 |
|       2023 |    2015 |         -8 |   -0,1588 | 0,0485 |         -3,28 |
|       2023 |    2019 |         -4 |   -0,0702 | 0,0252 |         -2,78 |
|       2023 |    2017 |         -6 |   -0,1072 | 0,0402 |         -2,66 |
|       2023 |    2018 |         -5 |   -0,0816 | 0,0311 |         -2,62 |
|       2023 |    2016 |         -7 |   -0,1314 | 0,0504 |         -2,61 |
|       2025 |    2021 |         -4 |   -0,0850 | 0,0394 |         -2,16 |
|       2025 |    2020 |         -5 |   -0,0828 | 0,0400 |         -2,07 |
|       2025 |    2013 |        -12 |   -0,1148 | 0,0592 |         -1,94 |
|       2021 |    2015 |         -6 |   -0,0766 | 0,0401 |         -1,91 |
|       2025 |    2019 |         -6 |   -0,0765 | 0,0419 |         -1,83 |
|       2025 |    2014 |        -11 |   -0,0967 | 0,0550 |         -1,76 |

### 4.5 Event Study comparativo — CEM vs. PSM vs. Sem Matching (`e = -8` a `+4`)

![](bolsa_familia_cem_did_files/figure-gfm/fig-comp-es-1.png)<!-- -->

------------------------------------------------------------------------

## 5. Resultados principais e heterogeneidade

### 5.1 Tabela principal de resultados (`CEM q5` + Doubly Robust `nevertreated`)

As estimativas abaixo resumem o ATT agregado e a janela `e = -5` a `+4`
do Event Study para o desfecho principal e os dois desfechos
alternativos. Diante da violação de tendências paralelas documentada na
Seção 4, os coeficientes positivos abaixo representam **diferenças
associadas após pareamento fiscal/econômico** e **não devem ser lidos
isoladamente como efeito causal não viesado da Tarifa Zero**.

<img src="bolsa_familia_cem_did_files/figure-gfm/tab_principal_bolsa_familia_did.png" alt="" width="100%" />

*Versão LaTeX (`booktabs`) para artigo:*
[`tabelas_latex/tab_principal_bolsa_familia_did.tex`](tabelas_latex/tab_principal_bolsa_familia_did.tex).

### 5.2 Heterogeneidade por coorte de adoção (`g = 2021–2025`) e por ano-calendário (`t = 2021–2025`)

![](bolsa_familia_cem_did_files/figure-gfm/fig-heterogeneidade-1.png)<!-- -->

| Agregação | Coorte / Ano | N Trat. | ATT (log) | EP | IC Simultâneo 95% | Sig. 95% |
|:---|---:|---:|---:|---:|:--:|:--:|
| Por coorte (g) | 2021 | 22 | 0,1021 | 0,0233 | \[0,0445; 0,1597\] | Sim |
| Por coorte (g) | 2022 | 30 | 0,0744 | 0,0400 | \[-0,0242; 0,1730\] | Não |
| Por coorte (g) | 2023 | 53 | 0,0319 | 0,0156 | \[-0,0067; 0,0706\] | Não |
| Por coorte (g) | 2024 | 16 | 0,0176 | 0,0218 | \[-0,0362; 0,0715\] | Não |
| Por coorte (g) | 2025 | 44 | 0,0056 | 0,0111 | \[-0,0218; 0,0329\] | Não |
| Por ano-calendário (t) | 2021 | — | 0,0031 | 0,0146 | \[-0,0321; 0,0383\] | Não |
| Por ano-calendário (t) | 2022 | — | 0,0669 | 0,0219 | \[0,0142; 0,1196\] | Sim |
| Por ano-calendário (t) | 2023 | — | 0,0687 | 0,0161 | \[0,0299; 0,1074\] | Sim |
| Por ano-calendário (t) | 2024 | — | 0,0565 | 0,0159 | \[0,0182; 0,0949\] | Sim |
| Por ano-calendário (t) | 2025 | — | 0,0512 | 0,0147 | \[0,0157; 0,0866\] | Sim |

A decomposição revela dois padrões importantes:

1.  **Concentração na coorte `2021`:** no IC simultâneo de 95%, apenas a
    coorte **`2021`** (`n = 22`, maior horizonte pós-tratamento e
    exposta integralmente à transição Bolsa Família → Auxílio Brasil →
    Novo Bolsa Família) é estatisticamente diferente de zero (`+` 0,1021
    log-pontos); todas as demais coortes (`2022` a `2025`) incluem zero
    no IC simultâneo e decrescem monotonicamente até `+` 0,0056 em
    `2025`.
2.  **Salto por ano-calendário em `2022–2023`:** em `2021` (antes da
    expansão massiva do Auxílio Brasil), o ATT calendário é praticamente
    nulo (`+` 0,0031), saltando para `+` 0,0669 em `2022` e `+` 0,0687
    em `2023` — exatamente quando o programa federal expandiu fortemente
    a cobertura em municípios urbanos do Sudeste/Sul.

------------------------------------------------------------------------

## 6. Bateria de robustez — Tabelas comparativas (`modelsummary`, padrão de artigo)

### 6.1 Painel A — Comparação de matching e grupo de controle (`log_familias`)

<img src="bolsa_familia_cem_did_files/figure-gfm/tab_robustez_a_bolsa_familia_did.png" alt="" width="100%" />

*Versão LaTeX (`booktabs`) para artigo:*
[`tabelas_latex/tab_robustez_a_bolsa_familia_did.tex`](tabelas_latex/tab_robustez_a_bolsa_familia_did.tex).

### 6.2 Painel B — Sensibilidade de amostra, controles, antecipação, baseline e coortes (`log_familias`)

<img src="bolsa_familia_cem_did_files/figure-gfm/tab_robustez_b_bolsa_familia_did.png" alt="" width="100%" />

*Versão LaTeX (`booktabs`) para artigo:*
[`tabelas_latex/tab_robustez_b_bolsa_familia_did.tex`](tabelas_latex/tab_robustez_b_bolsa_familia_did.tex).

Em todas as 18 especificações avaliadas, o ATT simples de `log_familias`
situa-se em uma faixa estreita (`+` 0,0469 a `+` 0,0766 log-pontos), mas
**em 100% delas o teste conjunto de Wald rejeita tendências paralelas
(`p <=` 0,0070)**, demonstrando que a instabilidade identificadora não
decorre da escolha de grupo de controle, do método de pareamento, da
coorte `2026`, de modais atípicos ou da janela do baseline — e sim de
uma diferença estrutural na trajetória pré-tratamento do Bolsa Família
entre municípios que adotaram Tarifa Zero e os demais municípios.

------------------------------------------------------------------------

## 7. Limitações, interpretação cautelosa e como reproduzir

### 7.1 Fatos verificados vs. hipóteses interpretativas

- **Fatos verificados nos dados:**
  1.  O CEM em quintis sobre `log_pib_pc`, `autonomia` e `investimento`
      (`2017–2019`) equilibra com precisão as três covariáveis (`L1 =`
      0,0000, `|SMD| <=` 0,011, 165/165 tratados), mas deixa
      desequilíbrio residual relevante em porte populacional e
      concentração no Sudeste/Sul (89,7% vs. 75,5% ponderado).
  2.  O Event Study mostra uma pré-tendência ascendente monotônica em
      `log_familias` antes da adoção da Tarifa Zero (`e = -8` a `-1`,
      ~`+` 1,1%/ano) e rejeição sistemática de tendências paralelas no
      teste de Wald (`p =` 0,0000 no principal e `p <=` 0,0070 em toda a
      bateria de robustez).
  3.  O crescimento pós-tratamento concentra-se estatisticamente na
      coorte `2021` e no biênio `2022–2023`, coincidindo com a transição
      institucional nacional para o Auxílio Brasil / Novo Bolsa Família.
- **Hipóteses (não comprovadas causalmente neste DiD):**
  1.  É plausível que municípios urbanos mais dinâmicos do Sudeste/Sul —
      que partiam de cobertura relativa menor do Bolsa Família em 2013 e
      apresentavam crescimento populacional mais rápido — tenham passado
      por maior expansão relativa no Cadastro Único / Bolsa Família ao
      longo de toda a década e especialmente na flexibilização de
      critérios em `2022–2023`, gerando tanto a rampa pré-tratamento
      quanto parte ou a totalidade do salto pós-2021.
  2.  Não se descarta um eventual efeito residual positivo (por exemplo,
      via facilitação de acesso físico ao CRAS/Cadastro Único com o
      transporte gratuito), mas o desenho CEM + DiD **não consegue
      separar esse canal** da pré-tendência preexistente.
- **Diálogo com o Controle Sintético (PR \#29):** essa conclusão
  converge diretamente com o estudo complementar por Controle Sintético
  Aumentado (`multisynth`, PR \#29), que ajusta explicitamente a
  trajetória pré-tratamento do desfecho (`pré-RMSPE ≈ 0`) e encontra
  efeito menor e estatisticamente indistinguível de zero (`+0,0383`,
  `EP = 0,0275`, `p = 0,164`; placebo no espaço `p = 0,510`).
- **Outras limitações estruturais:**
  - `Ano_inicio` na planilha *TZ no Brasil* tem resolução anual (não
    mensal), diluindo eventuais efeitos no ano `e = 0` conforme o mês de
    início da política.
  - A variável `qtd_familias` contabiliza titulares/famílias com
    pagamento na competência, não total de pessoas atendidas nem renda
    per capita domiciliar.

### 7.2 Como reproduzir

A partir da raiz do repositório (sem credenciais Google nem arquivos de
dados locais):

``` bash
# 1. Suíte de testes unitários e de identificação sintética offline
Rscript -e "testthat::test_file('analises/tests/test_bolsa_familia_cem_did.R', stop_on_failure = TRUE)"

# 2. Execução ponta a ponta em sessão limpa (baixa dados em tempdir())
Rscript analises/bolsa_familia_cem_did.R

# 3. Renderização do relatório e exportação das tabelas PNG/LaTeX
Rscript -e "rmarkdown::render('analises/bolsa_familia_cem_did.Rmd', output_format = 'github_document')"
```
