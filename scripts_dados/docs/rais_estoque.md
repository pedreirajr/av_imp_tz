# Documentação: RAIS Estoque Anual Municipal

## Fonte

- **Instituição primária:** Ministério do Trabalho e Emprego (MTE) / Programa de Disseminação das Estatísticas do Trabalho (PDET) — Relação Anual de Informações Sociais (RAIS), microdados públicos de vínculos empregatícios.
- **Página oficial da fonte:** <https://www.gov.br/trabalho-e-emprego/pt-br/acesso-a-informacao/acoes-e-programas/programas-projetos-acoes-obras-e-atividades/estatisticas-trabalho/microdados-rais-e-caged>
- **FTP oficial do MTE:** `ftp://ftp.mtps.gov.br/pdet/microdados/RAIS/`
- **Repositório de extração utilizado:** Base dos Dados (`basedosdados.br_me_rais.microdados_vinculos`), catálogo em <https://basedosdados.org/dataset/br-me-rais>.
- **Data da extração e auditoria:** 07/12/2026 (benchmark inicial do `raisr`/FTP realizado em 24/11/2026).

### Escolha da fonte: avaliação empírica de `raisr` (FTP do MTE) vs. Base dos Dados

Antes de adotar a agregação no BigQuery (padrão já adotado em `scripts_dados/frota_denatran.R` e `scripts_dados/bolsa_familia.R`), o pacote `raisr` (`v0.1.0`, CRAN) foi instalado e testado em 24/11/2026 contra o FTP oficial do PDET/MTE:

1. **Catálogo e volume no FTP oficial (`raisr::rais_available(2009:2025)`):** os 17 anos finais (`2009` a `2025`) somam **295 arquivos `.7z`** (27 arquivos estaduais por ano em `2009`–`2017`; 6 arquivos macro-regionais por ano em `2018`–`2021`; 7 arquivos em `2022`–`2025`, incluindo `RAIS_VINC_PUB_NI.7z`), totalizando **38,37 GB compactados** (~1,24 bilhão de vínculos).
2. **Vazão real e tempo projetado:** o download de `AC2009.7z` (`2,6 MB`) levou `4,2 s` (`0,62 MB/s`) mais `3,2 s` de leitura em *streaming*; o arquivo `RAIS_VINC_PUB_NORTE.7z` (`2025`, `202 MB`) excedeu `3m42s` (`< 0,90 MB/s`). Nessa taxa, baixar e ler todos os 295 arquivos de `2009`–`2025` exigiria **~18 a 25 horas** por máquina.
3. **Limitações operacionais observadas no `raisr` (`v0.1.0`):** `raisr::rais_stock()` agrupa com `interaction(keys, drop = TRUE)`, descartando linhas com `municipio = NA`; `raisr::rais_files()` filtrado pelas 27 UFs omite `RAIS_VINC_PUB_NI.7z`; e as pastas `2023/` e `2024/` do FTP contêm arquivos `.htm` com nomes em Latin-1 que exigem conversão explícita sob locale UTF-8 no Windows.
4. **Desempenho e fidelidade da Base dos Dados:** a consulta agregada sobre `basedosdados.br_me_rais.microdados_vinculos` cobre exatamente os mesmos 17 anos (**`2009` a `2025`**, sem bloqueio de *Row-Level Security*), estima **41,54 GB** no *dry-run* (4,1% da franquia gratuita de 1 TB/mês), executa de ponta a ponta em **78,7 segundos** e fecha com **zero diferença** frente aos arquivos oficiais do FTP lidos pelo `raisr` (ver conferência abaixo).

## O que o script faz

Script: `scripts_dados/rais_estoque.R`.

1. Monta uma consulta Standard SQL sobre `basedosdados.br_me_rais.microdados_vinculos` filtrando `ano >= 2009`, agregando por `ano`, `sigla_uf_fonte` e `id_municipio_fonte` e calculando:
   - `vinculos_ativos`: contagem de vínculos com `vinculo_ativo_3112 = '1'`;
   - `vinculos_ativos_clt`: contagem de vínculos com `vinculo_ativo_3112 = '1'` e `tipo_vinculo` nos **10 códigos oficiais celetistas cobertos pelo CAGED** conforme `basedosdados.br_me_rais.dicionario`: `10` (`CLT U/PJ IND`), `15` (`CLT U/PF IND`), `20` (`CLT R/PJ IND`), `25` (`CLT R/PF IND`), `55` (`APREND CONTR`), `60` (`CLT U/PJ DET`), `65` (`CLT U/PF DET`), `70` (`CLT R/PJ DET`), `75` (`CLT R/PF DET`) e `90` (`CONT PRZ DET` — Lei nº 9.601/1998). Ficam fora estatutários (`30`, `31`, `35`), avulsos (`40`), temporários Lei 6.019/1974 (`50`), diretores sem vínculo (`80`), temporários públicos (`95` federal, `96` estadual e `97` municipal) e códigos não classificados (`999`);
   - `soma_remuneracao_media` e `n_remuneracao_media`: soma e contagem de vínculos ativos em 31/12 com `valor_remuneracao_media > 0`, permitindo calcular a média ponderada exata (`remuneracao_media`) mesmo quando sentinelas de município não identificado são consolidadas no R;
   - `remuneracao_mediana`: mediana mensal nominal exata calculada no BigQuery via `PERCENTILE_CONT(remun_ativa_pos, 0.5) OVER (PARTITION BY ano, sigla_uf_fonte, id_municipio_fonte)` sobre os mesmos vínculos ativos com `valor_remuneracao_media > 0` (usando `IFNULL(..., '')` nas chaves para preservar corretamente os registros `NI` no `LEFT JOIN`).
2. Consulta sempre o BigQuery por padrão (`usar_cache = FALSE`). Antes da execução real, realiza um *dry-run* gratuito (`bigrquery::bq_perform_query_dry_run()`) exigindo estimativa numérica válida e aplicando trava dupla de volume (`250 GB` no cliente e `maximumBytesBilled` no servidor). O resumo agregado é salvo em cache local versionado fora do repositório (`tools::R_user_dir("av_imp_tz_rais_estoque", "cache")`, arquivo `resumo_rais_bq_v3_2009.rds`), reutilizado apenas quando a flag `--usar-cache` é informada explicitamente.
3. Constrói a referência territorial do `geobr` (2022) unindo `geobr::read_municipality(year = 2022, simplified = TRUE)` e `geobr::lookup_muni(year = 2022, name_muni = "all")` (5.571 unidades oficiais, cobrindo simultaneamente Fernando de Noronha `2605459` e Boa Esperança do Norte `5101837`).
4. Converte códigos IBGE de 7 dígitos (ou 6 dígitos sem dígito verificador) para `code_muni` inteiro de 7 dígitos, obtém `name_muni`, `abbrev_state` e `code_state` exclusivamente do `geobr`, preserva em linha própria registros sem município identificado (`code_muni = NA`, `name_muni = NA`, com UF conhecida ou `99`/`"NI"`) e interrompe com erro diante de qualquer código desconhecido ou incompatível com a UF.
5. Executa travas rígidas em `validar_rais_estoque()`: bloqueia saída vazia, divergência de esquema, duplicatas na chave `ano × code_state × code_muni`, `NA` em colunas obrigatórias, buracos no calendário anual, ausência de qualquer uma das 27 UFs em qualquer ano, valores negativos ou `vinculos_ativos_clt > vinculos_ativos`, valores não positivos/não finitos em `remuneracao_media` ou `remuneracao_mediana` (ou não-`NA` quando `vinculos_ativos == 0`), e qualquer divergência de reconciliação contra a consulta bruta em `vinculos_ativos`, `vinculos_ativos_clt` (por `ano × code_state`), `remuneracao_media` e `remuneracao_mediana` (por `ano × code_state × code_muni`, tolerância relativa `1e-9`).
6. Grava `rais_estoque_anual_municipio.parquet` (`2,25 MB`, 94.677 linhas, 9 colunas) exclusivamente em `tempdir()`. Com `--publicar`, envia o asset para a release `data` via `piggyback::pb_upload(..., overwrite = TRUE)` e apaga o temporário com `unlink()` em `on.exit()`, inclusive em caso de erro no upload.

## Requisitos

- Pacotes R: `bigrquery`, `dplyr`, `geobr`, `sf`, `arrow`, `jsonlite` (e `piggyback`, `gh`, `httr` para `--publicar`; `testthat` e `bit64` para a suíte de testes).
- Projeto Google Cloud com API do BigQuery habilitada (funciona no BigQuery Sandbox gratuito com cota de 1 TB/mês). Definir `BILLING_ID=<id-do-projeto>` no arquivo `.Renviron` na raiz do repositório (nunca versionado) e autenticar via `bigrquery::bq_auth()`.
- Para publicar na release (`--publicar`), token do GitHub com permissão de escrita em `GITHUB_PAT` ou configurado via `gitcreds`.

Execução a partir da raiz do repositório:

```bash
Rscript scripts_dados/rais_estoque.R
Rscript scripts_dados/rais_estoque.R --publicar
Rscript scripts_dados/rais_estoque.R --usar-cache
Rscript scripts_dados/tests/test_rais_estoque.R
```

## Conferência externa (MTE oficial e FTP via `raisr`)

### 1. Totais nacionais contra divulgações oficiais do MTE

Os totais nacionais de `vinculos_ativos` (somando todas as linhas do Parquet, inclusive `99`/`"NI"`) foram comparados com os estoques oficiais em 31 de dezembro publicados pelo MTE:

| Ano-base | `vinculos_ativos` (Parquet) | Total oficial MTE | Diferença | `vinculos_ativos_clt` (% do total) | Observação metodológica |
| ---: | ---: | ---: | ---: | ---: | --- |
| 2009 | 41.207.546 | 41.207.546 | 0 (0,00%) | 32.359.983 (78,53%) | Série histórica GDRAIS |
| 2010 | 44.068.355 | 44.068.355 | 0 (0,00%) | 34.974.046 (79,36%) | Série histórica GDRAIS |
| 2013 | 48.948.433 | 48.948.433 | 0 (0,00%) | 39.423.038 (80,54%) | Ingresso dos 5 municípios emancipados em 2013 |
| 2015 | 48.060.807 | 48.060.807 | 0 (0,00%) | 38.649.760 (80,42%) | Série histórica GDRAIS |
| 2018 | 46.631.115 | 46.631.115 | 0 (0,00%) | 37.204.401 (79,78%) | Início da distribuição em arquivos regionais |
| 2019 | 46.716.492 | 46.716.492 | 0 (0,00%) | 37.514.640 (80,30%) | Início gradual da substituição pelo eSocial |
| 2020 | 46.236.176 | 46.236.176 | 0 (0,00%) | 37.157.994 (80,37%) | Transição GDRAIS/eSocial |
| 2021 | 48.728.871 | 48.728.871 | 0 (0,00%) | 39.373.697 (80,80%) | Transição GDRAIS/eSocial; 14 vínculos em `NI` |
| 2022 | 52.790.864 | 52.790.864 | 0 (0,00%) | 43.143.363 (81,73%) | Consolidação eSocial; 1.925 vínculos em `NI` |
| 2023 | 55.818.007 | 55.818.007 | 0 (0,00%) | 44.698.565 (80,08%) | Republicação MTE/eSocial de maio/2026 (1ª divulgação em `Legado/` tinha 54.706.385) |
| 2024 | 57.800.651 | 57.800.651 | 0 (0,00%) | 46.345.667 (80,18%) | Republicação MTE/eSocial de maio/2026 |
| 2025 | 60.691.770 | 60.691.770 | 0 (0,00%) | 47.643.912 (78,50%) | Publicação MTE/eSocial de maio/2026 |

### 2. Conferência direta município a município contra o FTP oficial (`raisr`)

- **Acre, ano-base `2009` (`AC2009.7z`):** todos os **22 municípios** do estado foram comparados individualmente entre o Parquet gerado e o arquivo baixado diretamente do FTP do MTE via `raisr::rais_read()`, apresentando **diferença máxima absoluta igual a `0`** (`106.013` vínculos ativos em ambas as fontes; ex.: Acrelândia `690`, Brasiléia `1.155`, Cruzeiro do Sul `5.960`).
- **Não identificados, ano-base `2025` (`RAIS_VINC_PUB_NI.7z`):** o arquivo oficial do FTP contém `6.208` registros com código `999999` e exatamente **`3.066` vínculos ativos em 31/12**, idêntico à linha `ano = 2025`, `code_state = 99`, `abbrev_state = "NI"`, `code_muni = NA` do Parquet (`3.066`).

## Problemas, lacunas e cuidados

- **Quedas transitórias no estoque total (>50% em um ano com retorno no ano seguinte) e recomendação de uso de `vinculos_ativos_clt`.** Em municípios com pelo menos 100 vínculos em $t - 1$, o estoque total (`vinculos_ativos`) registra **527 casos em 442 municípios** de queda superior a 50% em $t$ seguida de retorno a pelo menos 50% do patamar anterior em $t + 1$ — ou **459 casos em 391 municípios** exigindo retorno a pelo menos 75% do patamar de $t - 1$. Esses eventos concentram-se em municípios pequenos do Norte e Nordeste, liderados por **MA (`85` casos sob retorno $\ge 75\%$; `98` sob retorno $\ge 50\%$)**, **BA (`64`/`67`)**, **PI (`55`/`60`)**, **PB (`37`/`40`)** e **AM (`33`/`38`)**.
  - **Hipótese:** em municípios de pequeno porte, a prefeitura costuma ser o maior empregador formal (com vínculos predominantemente estatutários ou temporários municipais `97`), de modo que a não entrega ou entrega parcial da RAIS pela administração municipal derruba o estoque total naquele ano e o restaura no ano seguinte.
  - **Evidência comparativa (`vinculos_ativos` vs. `vinculos_ativos_clt`):** o recorte celetista (`vinculos_ativos_clt`) reduz as quedas transitórias de **459 casos (391 municípios)** para **81 casos (74 municípios)** sob retorno $\ge 75\%$ (**redução de 82,4%**) e de **527 casos (442 municípios)** para **159 casos (148 municípios)** sob retorno $\ge 50\%$ (**redução de 69,8%**). Exemplos concretos:
    - *Várzea Branca-PI* (`2211357`): total cai `162 → 1 (2010) → 184` e `173 → 17 (2021) → 224`; em CLT permanece estável em `2 → 1 → 3` e `15 → 17 → 22`.
    - *Cajapió-MA* (`2102408`): total cai `248 → 5 (2012) → 8 (2013) → 268`; em CLT segue `5 → 5 → 6 → 10`.
    - *Santa Isabel do Rio Negro-AM* (`1303601`): total cai `1.291 → 29 (2023) → 222 → 1.741`; em CLT permanece `30 → 24 → 32 → 32`.
    - *Bezerros-PE* (`2601904`): total cai `14.580 → 5.424 (2012) → 10.860` e CLT também cai (`13.277 → 3.564 → 8.918`), ilustrando que quedas residuais na coluna CLT refletem flutuações de grandes empregadores privados ou omissões de empresas celetistas.
  - **Recomendação para taxas percentuais do CAGED:** utilize **`vinculos_ativos_clt`** em `ano == t - 1` como denominador padrão dos fluxos de `caged_movimentacoes_mensais.parquet` (mesmo escopo celetista e muito menor exposição a omissões municipais), tratando os `61` registros com `vinculos_ativos_clt == 0` como `NA` e sinalizando ou suavizando eventuais quedas transitórias residuais em municípios pequenos. Caso utilize `vinculos_ativos`, lembre que a RAIS inclui vínculos estatutários/públicos (fora do CAGED) e que quedas transitórias inflam artificialmente as taxas.

- **Dois registros com `vinculos_ativos = 0` (`Guaribas-PI` em `2010` e `Marajá do Sena-MA` em `2015`) vs. ausência na fonte (`São Roberto-MA` em `2009`).**
  - **Hipótese de omissão de declaração nos dois zeros:** embora `Guaribas-PI` (`2204550`, `2010`) e `Marajá do Sena-MA` (`2106359`, `2015`) constem na base bruta com vínculos desligados antes de 31/12 (e zero ativos em 31/12), suas séries históricas mostram oscilações abruptas incompatíveis com encerramento real de todo o emprego formal local: `Guaribas` vai de `10` vínculos em `2009` a `0` em `2010`, sobe para `103` em `2011` e `109` em `2012`, cai a `19`–`20` em `2013`–`2014`, volta a `204` em `2015` e cai a `17` em `2016`; `Marajá do Sena` vai de `167` em `2014` a `0` em `2015`, volta a `195` em `2016` e `206` em `2017`, cai a `5` em `2018`–`2019`, sobe a `306` em `2020`, cai a `11` em `2021` e volta a `281` em `2022` (com `vinculos_ativos_clt = 0` em `2013`–`2015`). Isso sugere que ambos os zeros são provavelmente os casos extremos das quedas transitórias acima (ausência de declaração de um grande empregador local, possivelmente a prefeitura), e não extinção efetiva dos vínculos. Esses dois registros são também as únicas duas linhas com `remuneracao_media = NA` e `remuneracao_mediana = NA`.
  - **Ausência na fonte em `2009`:** `São Roberto` (MA, `2111672`) não possui registros na RAIS `2009` (totalizando 5.564 municípios em `2009` contra 5.565 em `2010`–`2012`). Conforme a regra do projeto (*ausência de dado não é zero*), nenhuma linha sintética com `0` foi criada.

- **Distorção de `valor_remuneracao_media` no ano-base `2022`, robustez de `remuneracao_mediana` e valores nominais.**
  - As colunas `remuneracao_media` (média ponderada) e `remuneracao_mediana` (percentil 50 contínuo exato via `PERCENTILE_CONT`) resumem `valor_remuneracao_media` (R\$ correntes) sobre os vínculos ativos em 31/12 com remuneração estritamente positiva (`> 0`). A parcela de vínculos ativos com `valor_remuneracao_media == 0` (excluídos do cálculo) cresce de `1,4%` em `2009` (`556.828` vínculos) para `11,0%` em `2025` (`6.658.334` vínculos) com a adoção do eSocial.
  - **Anomalia na fonte em `2022`:** no ano-base `2022` (primeiro ano de consolidação plena do eSocial), a variável `valor_remuneracao_media` nos microdados apresenta distorção grave por outliers extremos: **`1.118.968` vínculos ativos** têm `valor_remuneracao_media > 2 × valor_remuneracao_dezembro`, **`613.337`** superam `5 ×` a remuneração de dezembro e **`18.952`** excedem R\$ 200 mil/mês (`1.353` acima de R\$ 1 milhão/mês, chegando a R\$ 3.755.863/mês — ao passo que nos demais anos os valores respeitam o teto de ~150 salários mínimos e `valor_remuneracao_dezembro` em `2022` fechou em R\$ 3.754,80, idêntico ao Sumário Executivo do MTE). Como consequência, a média nacional salta artificialmente de **R\$ 3.177,19** (`2021`) para **R\$ 4.104,15** (`2022`, +29,2%) e recua para **R\$ 3.782,48** (`2023`), com máximo municipal de `remuneracao_media` em R\$ 15.573,99 em `2022`.
  - **Robustez de `remuneracao_mediana`:** por ser resistente a valores extremos, `remuneracao_mediana` não apresenta o salto anômalo em `2022` — a mediana municipal de `remuneracao_mediana` evolui de forma contínua de **R\$ 1.668,30** (`2021`) para **R\$ 1.879,32** (`2022`, +12,6%), **R\$ 2.068,15** (`2023`, +10,0%), **R\$ 2.246,20** (`2024`, +8,6%) e **R\$ 2.401,81** (`2025`, +6,9%), com máximo municipal de R\$ 4.445,36 em `2022` (em São Paulo capital `3550308`, `remuneracao_media` salta `4.515,43 → 6.048,09 → 5.393,93`, enquanto `remuneracao_mediana` segue suave em `2.521,92 → 2.872,08 → 2.901,97`).
  - **Recomendação analítica:** os valores são nominais (deflacionar por IPCA/INPC para análises reais). Prefira **`remuneracao_mediana`** em séries longitudinais que atravessem `2022` e evite comparar `remuneracao_media` de `2022` diretamente contra `2021`/`2023` sem tratamento de outliers.

- **Quebra de série metodológica (GDRAIS → eSocial) e republicação de maio/2026.** A partir do ano-base `2019`, a captação da RAIS migrou gradualmente da declaração GDRAIS para os eventos contínuos do **eSocial** (consolidados em `2022` e reformulados no layout de `2023` em diante). Em maio de 2026, o MTE republicou os microdados de `2023` (elevando o total de `54.706.385` na versão inicial, hoje na pasta `Legado/` do FTP, para `55.818.007`) e divulgou `2024` (`57.800.651`) e `2025` (`60.691.770`). Análises longitudinais devem incluir efeitos fixos de ano ou checar sensibilidade pré/pós-2022.

- **Emancipações municipais (`2013` e `2023`) e Fernando de Noronha (`2605459`).**
  - Os 5 municípios instalados em `2013` passam a constar na RAIS exatamente em `2013` (elevando a cobertura de 5.565 para 5.570 municípios): `Mojuí dos Campos` (PA, `1504752`), `Pescaria Brava` (SC, `4212650`), `Balneário Rincão` (SC, `4220000`), `Pinto Bandeira` (RS, `4314548`) e `Paraíso das Águas` (MS, `5006275`).
  - `Boa Esperança do Norte` (MT, `5101837`) ingressa na RAIS a partir de `2023` (elevando a cobertura para 5.571 unidades em `2023`–`2025`), com `143` vínculos ativos em `2023`, `945` em `2024` e `1.047` em `2025`.
  - `Fernando de Noronha` (PE, `2605459`) aparece em todos os 17 anos (`1.025` vínculos em `2009` até `2.828` em `2025`), preservado graças à combinação de `read_municipality(2022)` e `lookup_muni(2022)` do `geobr`.

- **5 linhas sem UF/município identificados (`code_state = 99`, `abbrev_state = "NI"`, `code_muni = NA`).** Presentes de `2021` a `2025` (`14` vínculos em `2021`, `1.925` em `2022`, `829` em `2023`, `11.125` em `2024` e `3.066` em `2025`, somando `16.959` vínculos totais e `16.307` CLT). Foram preservadas para fechamento exato com os totais oficiais do MTE e conferem integralmente com `RAIS_VINC_PUB_NI.7z` em `2025`. Em `2021`, essa linha de apenas 14 vínculos registra `remuneracao_media = R$ 42.269,46` e `remuneracao_mediana = R$ 25.204,10`, respondendo pelo maior valor da tabela.

- **Unidade estatística (`vínculos` ≠ `pessoas`).** Cada linha dos microdados representa um vínculo empregatício; trabalhadores com múltiplos vínculos ativos em 31 de dezembro são contabilizados em cada vínculo.
