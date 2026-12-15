# Dicionário de dados — frota de veículos por município e tipo de combustível (SENATRAN)

## Identificação da base

- **Asset publicado:** `frota_combustivel_mensal_municipio.parquet` (release `data`, repositório `pedreirajr/av_imp_tz`)
- **Script produtor:** `scripts_dados/frota_combustivel_denatran.R`
- **Documentação do pipeline:** `scripts_dados/docs/frota_combustivel_denatran.md`
- **Fonte:** SENATRAN (Ministério dos Transportes), RENAVAM, planilha mensal *"Frota por UF, Município e Combustível"*.
- **Nível de observação:** município × mês.
- **Chave única:** `code_muni` × `ano` × `mes`.
- **Período:** jan/2014 até o último mês publicado pela SENATRAN (out/2026 na execução de 26/11/2026), **sem dez/2021**, descartado porque o arquivo da fonte é cópia do de jan/2022.
- **Abrangência:** 5.570 municípios por mês até jun/2025 e 5.571 a partir de jul/2025 (Boa Esperança do Norte, MT, 5101837). Veículos com UF ou município "Sem Informação" na fonte ficam fora do painel.
- **Referência territorial:** `geobr::lookup_muni(year = 2022, name_muni = "all")`, com uma exceção: Fernando de Noronha (2605459), que não está no `geobr`, tem nome e UF tirados da API de localidades do IBGE.

## Colunas

| coluna | tipo | unidade | descrição | valores possíveis e `NA` |
|---|---|---|---|---|
| `code_muni` | `integer` | — | Código IBGE do município (7 dígitos). A planilha da SENATRAN não traz código: ele é obtido casando o par (UF, município) com a API do IBGE e com o de-para manual `CROSSWALK` do script. | Código existente no `geobr` 2022, ou 2605459 (Fernando de Noronha). Não tem `NA`: o script para com erro se algum nome ficar sem código. |
| `name_muni` | `character` | — | Nome do município segundo o `geobr` 2022, e não a grafia da planilha. Fernando de Noronha vem da API do IBGE. | Não tem `NA`. |
| `abbrev_state` | `character` | — | Sigla da UF, do `geobr` 2022 (Fernando de Noronha: API do IBGE). | As 27 siglas, incluindo `DF`. Não tem `NA`. |
| `ano` | `integer` | ano | Ano de referência da frota. | 2014 em diante. Não tem `NA`. |
| `mes` | `integer` | mês | Mês de referência da frota. | 1 a 12; não há linha para `ano = 2021`, `mes = 12`. Não tem `NA`. |
| *(uma coluna por categoria de combustível, ver abaixo)* | `integer` | veículos | Quantidade de veículos registrados no município, no mês, com aquele combustível. | Inteiro ≥ 0. Não tem `NA`: categoria sem veículos no município e mês vale 0. |

As colunas de combustível vêm em ordem alfabética, depois das cinco de identificação. O nome de cada uma é a categoria da SENATRAN em minúsculas, sem acento e com `_` no lugar de espaços e símbolos (ex.: `ALCOOL/GASOLINA` → `alcool_gasolina`).

## Categorias de combustível

O painel publicado tem 29 categorias. **"Desde"** é o primeiro mês em que a categoria tem frota maior que zero no painel. Antes disso o valor é 0 porque a categoria não existia na classificação da fonte, e não porque não havia veículos daquele tipo.

| coluna | categoria na fonte | desde | frota em out/2026 | observação |
|---|---|---|---:|---|
| `alcool_gasolina` | ALCOOL/GASOLINA | 01/2014 | 58.421.371 | flex |
| `gasolina` | GASOLINA | 01/2014 | 52.311.738 | |
| `diesel` | DIESEL | 01/2014 | 10.487.278 | |
| `sem_informacao` | Sem Informação | 01/2014 | 4.507.534 | combustível não informado; em jan/2018 a fonte rotula como "SEM COMBUSTIVEL", e o script unifica |
| `alcool` | ALCOOL | 01/2014 | 4.160.917 | |
| `gasolina_alcool_gas_natural` | GASOLINA/ALCOOL/GAS NATURAL | 01/2014 | 1.274.621 | |
| `gasolina_gas_natural_veicular` | GASOLINA/GAS NATURAL VEICULAR | 01/2014 | 1.162.547 | |
| `gasolina_eletrico` | GASOLINA/ELETRICO | 01/2014 | 393.659 | |
| `eletrico_fonte_externa` | ELETRICO/FONTE EXTERNA | 01/2014 | 345.793 | |
| `gasolina_alcool_eletrico` | GASOLINA/ALCOOL/ELETRICO | 09/2019 | 288.337 | |
| `alcool_gas_natural_veicular` | ALCOOL/GAS NATURAL VEICULAR | 01/2014 | 91.093 | |
| `hibrido_plug_in` | HIBRIDO PLUG-IN | 04/2022 | 81.335 | |
| `hibrido` | HIBRIDO | 03/2023 | 40.527 | |
| `eletrico` | ELETRICO | 10/2022 | 38.354 | 1 veículo em 10/2022, zero de 11/2022 a 05/2023 e contínua a partir de 06/2023 |
| `eletrico_fonte_interna` | ELETRICO/FONTE INTERNA | 01/2014 | 27.110 | |
| `diesel_eletrico` | DIESEL/ELETRICO | 03/2021 | 13.300 | |
| `gasol_gas_natural_combustivel` | GASOL/GAS NATURAL COMBUSTIVEL | 01/2014 | 9.157 | |
| `gas_metano` | GAS METANO | 01/2014 | 4.344 | |
| `gas_natural_veicular` | GAS NATURAL VEICULAR | 01/2014 | 2.420 | |
| `alcool_gas_natural_combustivel` | ALCOOL/GAS NATURAL COMBUSTIVEL | 01/2014 | 2.040 | |
| `diesel_gas_natural_veicular` | DIESEL/GAS NATURAL VEICULAR | 01/2014 | 527 | |
| `gasogenio` | GASOGENIO | 01/2014 | 345 | |
| `vide_campo_observacao` | VIDE/CAMPO/OBSERVACAO | 01/2014 | 153 | residual |
| `gas_natural_liquefeito` | GAS/NATURAL/LIQUEFEITO | 12/2019 | 57 | |
| `diesel_gas_natural_combustivel` | DIESEL/GAS NATURAL COMBUSTIVEL | 01/2014 | 37 | |
| `celula_combustivel` | CELULA COMBUSTIVEL | 12/2022 | 13 | |
| `nao_identificado` | Não Identificado | 01/2014 | 7 | residual |
| `etanol_eletrico` | ETANOL/ELETRICO | 03/2022 | 2 | |
| `hibrido_gas_natural_veicular` | HIBRIDO/GAS NATURAL VEICULAR | 09/2023 | 1 | intermitente: só 7 meses com frota > 0 (09/2023, 09/2025 e 06 a 10/2026) |

Os valores de "frota em out/2026" são a soma nacional dos municípios no asset publicado em 26/11/2026. A coluna "categoria na fonte" mostra o rótulo como aparece nas planilhas; a acentuação e as maiúsculas variam entre os anos, mas todas as grafias caem na mesma coluna.

## Regras de interpretação

1. **Categorias novas não reclassificam o histórico.** Elétricos e híbridos de antes de 2022 provavelmente estão em `eletrico_fonte_externa`, `gasolina_eletrico` etc. Para séries temporais, agrupe as categorias (por exemplo: fóssil, flex, elétrico/híbrido, outros) em vez de usar as colunas isoladamente.
2. **Zero não é dado ausente**, mas antes do mês em "desde" o zero só reflete a classificação da fonte.
3. **dez/2021 não existe no painel.** Para uma série contínua, interpole ou use nov/2021 ou jan/2022 como aproximação, deixando isso explícito na análise.
4. **A soma dos municípios não é o total do Brasil.** Cerca de 2% a 3% da frota nacional está na fonte com UF "Sem Informação" e fica de fora.
5. **Cruzamento com a frota por tipo.** As colunas de identificação seguem o mesmo padrão do `frota_mensal_municipio.parquet`, então os dois painéis se cruzam por `code_muni`, `ano` e `mes`. Os totais por município batem na grande maioria dos meses; as exceções conhecidas (jan/2017 e jul/2025) estão na documentação do pipeline.
