# Módulo Transporte da MUNIC (IBGE)

Script de extração do bloco de Transporte da **Pesquisa de Informações Básicas Municipais (MUNIC)**, do IBGE. O script baixa as planilhas publicadas no FTP oficial, extrai as respostas do questionário de transporte para todos os municípios e publica o painel como asset da release do repositório. O dicionário das variáveis fica em `scripts_dados/dics/munic_transporte.md`.

- **Fonte:** IBGE, [Pesquisa de Informações Básicas Municipais](https://www.ibge.gov.br/estatisticas/sociais/protecao-social/10586-pesquisa-de-informacoes-basicas-municipais.html), bases completas em [ftp.ibge.gov.br/Perfil_Municipios](https://ftp.ibge.gov.br/Perfil_Municipios/).
- **Data da extração:** 14/11/2026 (edições de 2017, 2020 e 2024). Atualizar ao republicar com a edição de 2012.

---

## O que o script faz

1. Baixa as bases completas da MUNIC das edições com módulo de Transporte, direto do FTP do IBGE.
2. Localiza, em cada planilha, a aba de transporte e a aba de dicionário.
3. Extrai as variáveis de transporte (`MtraNN` em 2017, 2020 e 2024; `A143` a `A169` em 2012) e as converte para formato longo, com `ano` e `code_muni` inteiros.
4. Monta o dicionário `código → descrição` de cada edição, recuperando os níveis-pai de cada quesito.
5. Confere o resultado e **para com erro** se algo não bater: chave sem duplicatas, municípios conferidos com o `geobr` (com as exceções documentadas), número de municípios de cada edição, variáveis dos dados iguais às do dicionário e nenhuma descrição repetida dentro da mesma edição.
6. Grava as tabelas do dicionário em Markdown em `tempdir()`, para atualizar o `.md` do dicionário.
7. Grava o Parquet em pasta temporária, publica na release e apaga os temporários.

Nada é gravado no repositório: o Git guarda apenas o código, e os dados vivem como assets da release.

---

## Edições cobertas

| Edição | Arquivo no FTP |
|---|---|
| 2012 | `base_MUNIC_xls_2012.zip` |
| 2017 | `Base_MUNIC_2017_xls.zip` |
| 2020 | `Base_MUNIC_2020.xlsx` |
| 2024 | `Base_MUNIC_2024_20251107.xlsx` |

Das edições publicadas no FTP de 2011 a 2025, **só essas quatro trazem o módulo de Transporte**. A pesquisa aplica blocos temáticos em rodízio, então nem todo ano traz todos os temas. A edição de 2025 já está no FTP, mas não tem transporte.

A edição de 2012 tem a aba "Transporte", com 27 variáveis (`A143` a `A169`) para 5.565 municípios, segundo a revisão do PR (ainda não conferido numa execução do script): órgão gestor, conselho, fundo, plano municipal, serviços de transporte e ônibus intramunicipal e intermunicipal. Os códigos seguem a numeração sequencial do questionário daquele ano (`A###`), e não o padrão `MtraNN` adotado a partir de 2017, por isso não há correspondência direta de códigos entre 2012 e as demais edições.

---

## Por que FTP e não `sidrar` / `ibger`

A MUNIC **está** disponível no SIDRA — são 187 tabelas sob a pesquisa `PM`, 17 delas de transporte, acessíveis pelo pacote `sidrar` e chegando ao nível municipal. Ou seja, não é caso de indisponibilidade.

O problema é que o SIDRA publica um **produto diferente**: tabulações agregadas, não as respostas do questionário.

Consultando o município de São Paulo pelas duas vias:

| | SIDRA (tabela 8453) | FTP (planilha 2024) |
|---|---|---|
| Retorno | 1 linha | 96 variáveis |
| Conteúdo | "Municípios com Plano Municipal de Transporte → 1" | `Mtra01 = Secretaria municipal exclusiva`, `Mtra04 = 47`, `Mtra06 = Especialização`, ... |
| Período | só 2020 | a edição inteira |

Três consequências práticas:

- **Os códigos `MtraNN` não existem no SIDRA.** Eles vêm do questionário da pesquisa; o SIDRA usa identificadores próprios de variável e classificação, sem correspondência publicada.
- **Não há dicionário equivalente.** A aba de dicionário está dentro do próprio arquivo do FTP.
- **Uma tabela por quesito, por edição.** Reproduzir um único arquivo exigiria descobrir e costurar dezenas de tabelas, cada uma com sua estrutura de classificações.

---

## Por que o formato longo

Os códigos **não são estáveis entre edições**. Em 2024 o IBGE inseriu o quesito "A política de financiamento extratarifário" como `MTRA084`, deslocando os seguintes:

| Código | 2017 e 2020 | 2024 |
|---|---|---|
| `MTRA084` | A estrutura... do espaço viário de uso público | **A política de financiamento extratarifário** |
| `MTRA085` | O uso pelo pedestre e pelo ciclista... | A estrutura... do espaço viário de uso público |
| `MTRA086` | A inclusão de pessoas com deficiência... | O uso pelo pedestre e pelo ciclista... |

Dos 58 códigos presentes nas três edições, 15 mudam de descrição — parte por reescrita de redação (`MTRA03`: "Sexo do(a) titular do órgão gestor" → "Sexo"), parte por deslocamento real de quesito, como acima.

Se as edições fossem empilhadas numa tabela larga, com uma coluna por código, a coluna `MTRA084` conteria duas perguntas diferentes sem qualquer sinal disso. No formato longo o significado vem do dicionário por `(ano, variavel)`, e comparar edições passa a ser uma decisão explícita de quem analisa.

> Atenção especial para este projeto: o quesito novo de 2024 trata de **financiamento extratarifário**, diretamente relacionado a políticas de tarifa zero.

---

## Requisitos

### Pacotes R

```r
install.packages(c("readxl", "dplyr", "tidyr", "purrr", "stringr", "tibble",
                   "arrow", "geobr", "piggyback", "gitcreds"))
```

### Token do GitHub

A publicação na release exige um Personal Access Token **classic** com escopo `repo`. Há duas formas de configurá-lo:

1. pelo pacote [`gitcreds`](https://gitcreds.r-lib.org/), com `gitcreds::gitcreds_set()`, que guarda o token no gerenciador de credenciais do Git;
2. pela variável `GITHUB_PAT`, num `.Renviron` na raiz do projeto (já está no `.gitignore`):

```
GITHUB_PAT=seu_token_aqui
```

> Use token **classic**, não fine-grained. O repositório pertence a outro usuário, e tokens fine-grained só alcançam repositórios do próprio resource owner.

---

## Configuração

| Variável | Descrição | Exemplo |
|---|---|---|
| `REPO` | Repositório GitHub onde os dados são publicados | `"pedreirajr/av_imp_tz"` |
| `TAG` | Tag da release usada para publicar | `"data"` |
| `fontes` | Tabela com ano e URL de cada edição | ver seção 1 do script |

A release indicada em `TAG` **precisa existir** — o script não a cria, apenas envia os assets.

---

## Como rodar

```r
source("scripts_dados/munic_transporte.R")
```

O download total é de cerca de 60 MB e costuma levar alguns minutos, dependendo da velocidade do FTP do IBGE (o `timeout` está em 600 segundos por isso). O FTP recusa conexões com frequência, por isso cada arquivo tem até 8 tentativas, com espera crescente; se todas falharem, o script para com erro.

---

## Saídas

Nenhuma fica no projeto. O único asset publicado na release é:

| Asset | Conteúdo |
|---|---|
| `munic_transporte.parquet` | Painel longo: ano × município × variável |

O dicionário não é publicado na release: fica em `scripts_dados/dics/munic_transporte.md`. O asset antigo `munic_dicionario.xlsx` deve ser removido da release.

### `munic_transporte.parquet`

1.297.810 linhas nas edições de 2017, 2020 e 2024, mais as de 2012 (a conferir na primeira execução com essa edição).

| Coluna | Tipo | Descrição |
|---|---|---|
| `ano` | inteiro | Edição da MUNIC (2012, 2017, 2020 ou 2024) |
| `code_muni` | inteiro | Código IBGE de 7 dígitos do município |
| `variavel` | texto | Código do quesito, em maiúsculas (`A143`, `MTRA01`, `MTRA084`, ...) |
| `valor` | texto | Resposta registrada na pesquisa |

> `valor` é texto para todas as variáveis, porque as respostas misturam tipos: "Sim"/"Não", idades, descrições de cargo, categorias. A conversão para outros tipos fica a cargo da análise, quesito a quesito.

O nome `code_muni` segue a convenção do pacote [`geobr`](https://ipeagit.github.io/geobr/), igual ao painel do DENATRAN, facilitando o join entre as bases do projeto.

---

## Como usar

```r
piggyback::pb_download("munic_transporte.parquet",
                       repo = "pedreirajr/av_imp_tz", tag = "data")
dados <- arrow::read_parquet("munic_transporte.parquet")
```

O significado de cada código está nas tabelas por edição de `scripts_dados/dics/munic_transporte.md`. Consulte sempre pelo par (`ano`, `variavel`), nunca só por `variavel`, porque alguns códigos mudaram de significado entre edições.

---

## Limitações conhecidas

- **Comparação entre edições exige cuidado.** Além do deslocamento de códigos descrito acima, quesitos entram e saem entre edições: entre 2017, 2020 e 2024, 58 códigos aparecem nas três, 98 no total, e 20 existem apenas em 2024. Os códigos de 2012 (`A143` a `A169`) não têm correspondência direta com os `MTRA`.
- **Atributos do município variam por edição.** A planilha de 2017 traz apenas o código do município; 2020 acrescenta UF, nome, faixa populacional e região; 2024 acrescenta também a população. Como essa informação não é uniforme, o painel guarda apenas `code_muni` — nome e UF devem vir do diretório de municípios ou do `geobr`.
- **Cobertura temporal esparsa.** Quatro pontos no tempo (2012, 2017, 2020, 2024), não uma série anual.
- **Não resposta não é resposta válida.** Em 2020, 90 municípios responderam `Recusa` em todo o módulo (6.930 linhas); em 2024, foram 7 municípios (672 linhas). `Não informou` aparece 100 vezes em 2017, 1.133 em 2020 e 1.453 em 2024. Os 70 `NA` estão todos em `MTRA192` de 2017. Esses casos devem sair do denominador em contagens e proporções.
- **Municípios diferentes do `geobr`.** Fernando de Noronha (2605459), distrito estadual, está nos dados e não no `geobr`. Boa Esperança do Norte (5101837) está no `geobr` e não aparece em nenhuma edição. Em 2012 devem faltar também os cinco municípios instalados em 2013 (1504752, 4212650, 4220000, 4314548 e 5006275), a confirmar na primeira execução com essa edição.

---

## Fonte dos dados

- **MUNIC:** IBGE, [Pesquisa de Informações Básicas Municipais](https://www.ibge.gov.br/estatisticas/sociais/protecao-social/10586-pesquisa-de-informacoes-basicas-municipais.html), bases completas publicadas em [ftp.ibge.gov.br/Perfil_Municipios](https://ftp.ibge.gov.br/Perfil_Municipios/).
- **Dicionário:** aba de dicionário incluída em cada planilha de base completa, reproduzida por edição em `scripts_dados/dics/munic_transporte.md`.
