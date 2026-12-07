# Dicionário de dados: RAIS Estoque Anual Municipal

## Identificação da base

- **Asset publicado:** `rais_estoque_anual_municipio.parquet` (release `data`, repositório `pedreirajr/av_imp_tz`)
- **Script produtor:** `scripts_dados/rais_estoque.R`
- **Fonte primária:** Ministério do Trabalho e Emprego (MTE) / PDET — Relação Anual de Informações Sociais (RAIS), microdados públicos de vínculos consolidados na Base dos Dados (`basedosdados.br_me_rais.microdados_vinculos`).
- **Nível de observação:** município × ano.
- **Chave única:** `ano` × `code_state` × `code_muni`.
- **Período:** `2009` a `2025` (17 anos contínuos na auditoria de 07/12/2026).
- **Abrangência:** 27 UFs e entre 5.564 e 5.571 municípios identificados na referência territorial `geobr` 2022 (incluindo Distrito Federal, Fernando de Noronha e Boa Esperança do Norte), totalizando **94.677 linhas** e **9 colunas** (`2,25 MB`), incluindo 5 linhas sem UF/município identificados entre `2021` e `2025` (16.959 vínculos totais; 16.307 vínculos celetistas).

## Cobertura anual auditada (07/12/2026)

| `ano` | linhas | municípios identificados | total Brasil (`vinculos_ativos`) | total Brasil CLT (`vinculos_ativos_clt`) | % CLT | mediana municipal de `remuneracao_media` (R\$) | mediana municipal de `remuneracao_mediana` (R\$) |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 2009 | 5.564 | 5.564 | 41.207.546 | 32.359.983 | 78,53% | 845,81 | 647,66 |
| 2010 | 5.565 | 5.565 | 44.068.355 | 34.974.046 | 79,36% | 929,54 | 717,56 |
| 2011 | 5.565 | 5.565 | 46.310.631 | 37.088.560 | 80,09% | 1.027,37 | 794,47 |
| 2012 | 5.565 | 5.565 | 47.458.712 | 38.375.626 | 80,86% | 1.162,58 | 901,65 |
| 2013 | 5.570 | 5.570 | 48.948.433 | 39.423.038 | 80,54% | 1.283,98 | 993,06 |
| 2014 | 5.570 | 5.570 | 49.571.510 | 40.008.750 | 80,71% | 1.403,01 | 1.088,41 |
| 2015 | 5.570 | 5.570 | 48.060.807 | 38.649.760 | 80,42% | 1.530,48 | 1.193,97 |
| 2016 | 5.570 | 5.570 | 46.060.198 | 37.010.300 | 80,35% | 1.676,37 | 1.309,34 |
| 2017 | 5.570 | 5.570 | 46.281.590 | 36.779.633 | 79,47% | 1.788,49 | 1.394,65 |
| 2018 | 5.570 | 5.570 | 46.631.115 | 37.204.401 | 79,78% | 1.863,47 | 1.440,39 |
| 2019 | 5.570 | 5.570 | 46.716.492 | 37.514.640 | 80,30% | 1.949,20 | 1.518,38 |
| 2020 | 5.570 | 5.570 | 46.236.176 | 37.157.994 | 80,37% | 2.029,85 | 1.588,46 |
| 2021 | 5.571 | 5.570 | 48.728.871 | 39.373.697 | 80,80% | 2.130,44 | 1.668,30 |
| 2022 | 5.571 | 5.570 | 52.790.864 | 43.143.363 | 81,73% | 2.609,77 | 1.879,32 |
| 2023 | 5.572 | 5.571 | 55.818.007 | 44.698.565 | 80,08% | 2.671,55 | 2.068,15 |
| 2024 | 5.572 | 5.571 | 57.800.651 | 46.345.667 | 80,18% | 2.898,14 | 2.246,20 |
| 2025 | 5.572 | 5.571 | 60.691.770 | 47.643.912 | 78,50% | 3.080,70 | 2.401,81 |

## Colunas

| nome original na fonte | coluna | tipo | unidade | descrição | valores possíveis e `NA` |
| --- | --- | --- | --- | --- | --- |
| `ano` | `ano` | `integer` | ano | Ano-base de referência da RAIS; os estoques retratam a posição em **31 de dezembro** desse ano. | Inteiros contínuos de `2009` a `2025`. Não tem `NA`. |
| — (`geobr` / `sigla_uf`) | `code_state` | `integer` | — | Código IBGE da UF (2 dígitos), obtido do `geobr` 2022 a partir de `code_muni` (ou da `sigla_uf` da fonte quando `code_muni` é `NA`). | Códigos IBGE das 27 UFs (`11` a `53`) e `99` para UF não identificada (5 linhas em `2021`–`2025`). Não tem `NA`. |
| — (`geobr` / `sigla_uf`) | `abbrev_state` | `character` | — | Sigla oficial da UF obtida do `geobr` 2022 a partir de `code_muni` (ou `"NI"` quando UF não identificada). | As 27 siglas de UF (`AC` a `TO`) e `"NI"` (5 linhas em `2021`–`2025`). Não tem `NA`. |
| `id_municipio` | `code_muni` | `integer` | — | Código IBGE do município (7 dígitos), reconciliado exclusivamente contra `geobr` 2022 (`read_municipality` + `lookup_muni`). | Até 5.571 códigos municipais válidos. `NA` exclusivamente em registros sem município identificado na fonte (5 linhas `99`/`"NI"` em `2021`–`2025`). |
| — (`geobr`) | `name_muni` | `character` | — | Nome oficial do município obtido exclusivamente do `geobr` 2022. | Nomes oficiais do `geobr`. `NA` exclusivamente quando `code_muni` é `NA` (5 linhas). |
| `COUNTIF(vinculo_ativo_3112 = '1')` | `vinculos_ativos` | `integer` | vínculos ativos em 31/12 | Estoque total de vínculos empregatícios formais ativos em 31 de dezembro (setores privado e público, incluindo estatutários). Mede vínculos (um trabalhador pode manter múltiplos vínculos simultâneos), não pessoas únicas. | Inteiro não negativo (`>= 0`). Há 2 linhas com valor `0` (`Guaribas-PI` em `2010` e `Marajá do Sena-MA` em `2015`), prováveis casos extremos de omissão de declaração (ver `scripts_dados/docs/rais_estoque.md`). Não tem `NA`. |
| `COUNTIF(vinculo_ativo_3112 = '1' AND tipo_vinculo IN (...))` | `vinculos_ativos_clt` | `integer` | vínculos ativos em 31/12 | Estoque de vínculos celetistas ativos em 31 de dezembro sob o escopo do CAGED, filtrando `tipo_vinculo` nos 10 códigos oficiais: `10`, `15`, `20`, `25` (CLT urbano/rural PJ/PF prazo indeterminado), `55` (aprendiz), `60`, `65`, `70`, `75` (CLT prazo determinado) e `90` (contrato prazo determinado Lei nº 9.601/1998). Exclui estatutários (`30`, `31`, `35`), avulsos (`40`), temporários Lei 6.019 (`50`), diretores (`80`) e temporários públicos (`95`, `96`, `97`). | Inteiro não negativo (`0 <= vinculos_ativos_clt <= vinculos_ativos`). Há 61 linhas com valor `0` (municípios pequenos com vínculos ativos exclusivamente não celetistas naquele ano, além dos 2 casos acima). Não tem `NA`. |
| `AVG(valor_remuneracao_media)` (ativos com valor `> 0`) | `remuneracao_media` | `double` | R\$ correntes / vínculo | Remuneração média mensal nominal no ano-base dos vínculos ativos em 31 de dezembro com `valor_remuneracao_media > 0` no município. Valores nominais (sem deflacionamento). Em `2022`, `valor_remuneracao_media` na fonte contém distorção severa por outliers extremos (ver regra 4 e `scripts_dados/docs/rais_estoque.md`). | Número real estritamente positivo (`> 0`). `NA` apenas quando nenhum vínculo ativo no município/ano possui `valor_remuneracao_media > 0` (2 linhas: `Guaribas-PI` em `2010` e `Marajá do Sena-MA` em `2015`). |
| `PERCENTILE_CONT(valor_remuneracao_media, 0.5)` (ativos com valor `> 0`) | `remuneracao_mediana` | `double` | R\$ correntes / vínculo | Remuneração mediana mensal nominal exata (percentil 50 contínuo) no ano-base dos vínculos ativos em 31 de dezembro com `valor_remuneracao_media > 0` no município. Robusta a outliers extremos (inclusive em `2022`). Valores nominais. | Número real estritamente positivo (`> 0`). `NA` apenas quando nenhum vínculo ativo possui `valor_remuneracao_media > 0` (2 linhas: `Guaribas-PI` em `2010` e `Marajá do Sena-MA` em `2015`). |

## Regras de interpretação

1. **Cruzamento com o CAGED mensal para fluxos percentuais.** Como os estoques retratam a posição em **31 de dezembro** de `ano`, o denominador pré-período para os fluxos mensais de `caged_movimentacoes_mensais.parquet` no ano $t$ (meses 1 a 12) é o estoque da RAIS em **`ano == t - 1`** (ou o estoque mensal evoluído $E_{i,t,m-1} = E_{i,t-1} + \sum_{k=1}^{m-1} \text{saldo}_{i,t,k}$). Por isso a base inicia em `2009`, cobrindo o CAGED desde `2010-01`. **Recomenda-se usar `vinculos_ativos_clt` como denominador padrão:** além de alinhar o escopo ao CAGED (celetistas), reduz em até 82,4% as quedas transitórias (>50% em um ano com retorno no ano seguinte) que distorcem fortemente as taxas no estoque total (`vinculos_ativos`) em municípios pequenos por provável omissão de declaração de prefeituras (ver `scripts_dados/docs/rais_estoque.md`). Trate como `NA` os casos com denominador igual a zero (`2` linhas em `vinculos_ativos`; `61` linhas em `vinculos_ativos_clt`) e considere sinalizar ou suavizar eventuais quedas transitórias residuais.
2. **Diferença entre `0` e ausência de linha.** As 2 linhas com `vinculos_ativos = 0` (`Guaribas-PI` em `2010` e `Marajá do Sena-MA` em `2015`) aparecem na base bruta com vínculos encerrados antes de 31/12, mas a trajetória desses municípios indica provável omissão de declaração de um grande empregador local (ver `scripts_dados/docs/rais_estoque.md`). Já a **ausência de linha** indica município ainda não instalado/emancipado ou sem registro na fonte naquele ano (`São Roberto-MA` `2111672` em `2009`, os 5 municípios instalados em `2013` no período `2009`–`2012` e `Boa Esperança do Norte-MT` `5101837` em `2009`–`2022`); ausência nunca é preenchida com `0`.
3. **Linhas `99`/`"NI"` sem município identificado.** Os 5 registros sem município e sem UF identificados (`2021` a `2025`, total de 16.959 vínculos totais e 16.307 CLT) correspondem aos arquivos `RAIS_VINC_PUB_NI.7z` do MTE e permanecem em linha própria com `code_muni = NA` para fechamento exato com o total nacional oficial. Note que a linha `NI` de `2021` tem apenas 14 vínculos com valores atípicos (`remuneracao_media = R\$ 42.269,46`, `remuneracao_mediana = R\$ 25.204,10`).
4. **Distorção na remuneração média em `2022`, robustez da mediana e valores nominais.** Tanto `remuneracao_media` quanto `remuneracao_mediana` estão em reais correntes (exigem deflacionamento via IPCA/INPC para comparações reais). No ano-base `2022`, `valor_remuneracao_media` apresenta outliers extremos na fonte (`18.952` vínculos acima de R\$ 200 mil/mês), elevando artificialmente `remuneracao_media`; já **`remuneracao_mediana` permanece suave e robusta** ao longo de `2021`–`2025` (mediana municipal evoluindo de R\$ 1.668,30 em `2021` para R\$ 1.879,32 em `2022` e R\$ 2.068,15 em `2023`, com máximo de R\$ 4.445,36 em `2022`), sendo preferível para comparações temporais que atravessem `2022`.
5. **Quebra metodológica (GDRAIS → eSocial) e detalhes completos** de auditoria externa contra o MTE constam em `scripts_dados/docs/rais_estoque.md`.
