# Dicionário de dados — módulo Transporte da MUNIC

## Identificação da base

- **Script produtor:** `scripts_dados/munic_transporte.R`
- **Documentação do pipeline:** `scripts_dados/docs/munic_transporte.md`
- **Asset na release `data`:** `munic_transporte.parquet` (o dicionário fica só neste arquivo, não na release)
- **Nível da tabela:** ano × município × variável
- **Chave única:** `ano`, `code_muni`, `variavel`
- **Recorte temporal:** edições de 2012, 2017, 2020 e 2024, as únicas a partir de 2010 com módulo de Transporte
- **Abrangência geográfica:** todos os municípios de cada edição (5.570 em 2017, 2020 e 2024, conferidos no arquivo publicado; 5.565 em 2012, segundo a revisão do PR, ainda não conferido numa execução do script), com duas diferenças em relação ao `geobr`:
  - **Fernando de Noronha (PE, 2605459)** está nos dados de todas as edições, mas não está no `geobr`, porque é distrito estadual;
  - **Boa Esperança do Norte (MT, 5101837)** está no `geobr`, mas não aparece em nenhuma edição, porque foi instalado depois da última.
  - Em 2012 devem faltar ainda os cinco municípios instalados em 2013 (a confirmar na primeira execução com 2012; a checagem do script para se a lista não bater): Mojuí dos Campos (PA, 1504752), Pescaria Brava (SC, 4212650), Balneário Rincão (SC, 4220000), Pinto Bandeira (RS, 4314548) e Paraíso das Águas (MS, 5006275).
- **Fonte:** IBGE, Pesquisa de Informações Básicas Municipais, bases completas do FTP

Linhas por edição, conferidas no `munic_transporte.parquet` publicado em 14/11/2026: 334.200 em 2017 (60 variáveis), 428.890 em 2020 (77 variáveis) e 534.720 em 2024 (96 variáveis). Para 2012 (27 variáveis, `A143` a `A169`), o número de linhas ainda não foi conferido: preencher após a primeira execução com essa edição.

## Colunas de `munic_transporte.parquet`

| coluna | tipo | unidade | descrição | valores possíveis | significado de `NA` |
|---|---|---|---|---|---|
| `ano` | `integer` | ano | Edição da MUNIC à qual a resposta se refere. | `2012`, `2017`, `2020` ou `2024`. | Não permitido pelo pipeline. |
| `code_muni` | `integer` | — | Código IBGE de sete dígitos do município, padrão `geobr`. | Códigos municipais presentes na planilha da edição. | Não permitido pelo pipeline. |
| `variavel` | `character` | — | Código do quesito no questionário, normalizado para maiúsculas. | `A143` a `A169` em 2012; `MTRA01` a `MTRA25` em 2017, 2020 e 2024. O conjunto varia por edição (ver [Variáveis por edição](#variáveis-por-edição)). | Não permitido pelo pipeline. |
| `valor` | `character` | — | Resposta registrada na pesquisa, exatamente como publicada pelo IBGE. | Texto livre: `Sim`, `Não`, `-`, idades em anos, categorias de escolaridade, cargos etc. Ver também [Não resposta](#não-resposta). | 70 ocorrências, todas na variável `MTRA192` de 2017: célula vazia na planilha de origem. Distinto de `-`. |

> `valor` é texto para **todas** as variáveis. As respostas misturam naturezas (binárias, numéricas, categóricas e descritivas) e o pipeline não converte tipos. A conversão fica a cargo da análise, quesito a quesito.

## Valores especiais em `valor`

Contagens das edições de 2017, 2020 e 2024 (versão publicada antes da inclusão de 2012).

| valor | ocorrências | participação | significado |
|---|---:|---:|---|
| `-` | 750.671 | 57,8% | **Não aplicável.** O quesito não foi perguntado em função de uma resposta anterior. |
| `Não` | 338.719 | 26,1% | Resposta negativa. |
| `Sim` | 125.459 | 9,7% | Resposta afirmativa. |
| `Recusa` | 7.602 | 0,6% | **Não resposta.** Ver [Não resposta](#não-resposta). |
| `Não informou` | 2.686 | 0,2% | **Não resposta.** Ver [Não resposta](#não-resposta). |
| `NA` | 70 | 0,0% | Célula vazia na planilha de origem (todas em `MTRA192` de 2017). |

O `-` decorre do encadeamento do questionário. Exemplo observado em Alta Floresta D'Oeste (RO) em 2024:

```
MTRA07    Não   Plano Municipal de Transporte - existência
MTRA081   -     A política de circulação viária e de transportes
MTRA083   -     A política tarifária
MTRA084   -     A política de financiamento extratarifário
```

O município declarou não possuir Plano Municipal de Transporte, de modo que os quesitos sobre o conteúdo do plano não se aplicam.

## Não resposta

Além do `-` (não aplicável), a fonte traz respostas que indicam **ausência de informação** e que **não devem ser tratadas como resposta válida** em contagens e proporções:

| valor | edição | ocorrências | observação |
|---|---|---:|---|
| `Recusa` | 2020 | 6.930 | 90 municípios recusaram **todo** o módulo de transporte (90 × 77 variáveis). |
| `Recusa` | 2024 | 672 | 7 municípios recusaram **todo** o módulo de transporte (7 × 96 variáveis). |
| `Não informou` | 2017 | 100 | |
| `Não informou` | 2020 | 1.133 | |
| `Não informou` | 2024 | 1.453 | |
| `NA` | 2017 | 70 | Todos na variável `MTRA192`. |

Em 2024 há ainda quatro variáveis cuja descrição no dicionário é só "Não sabe informar", ou seja, a opção "não sabe" de uma pergunta de múltipla escolha (`MTRA1714`, `MTRA18A5`, `MTRA224` e `MTRA24A4`). Elas valem `Sim` quando o município não soube responder à pergunta-pai, e também indicam não resposta a essa pergunta.

## Correspondência entre a fonte e a saída

| origem na planilha | coluna final | tratamento |
|---|---|---|
| Aba cujo nome contém "transp" | — | Localizada por busca no nome das abas, pois varia entre edições. |
| Coluna com código IBGE de 7 dígitos | `code_muni` | Identificada por padrão `^\d{7}$` em mais de 90% das linhas; renomeada para a convenção `geobr` e convertida para inteiro (nenhum código de município começa com zero). |
| Colunas `MtraNN` (2017 a 2024) e `A143` a `A169` (2012) | `variavel`, `valor` | Convertidas de formato largo para longo; o nome da coluna vira `variavel` em maiúsculas e o conteúdo vira `valor`. |
| Ano da edição | `ano` | Atribuído a partir da fonte, não lido da planilha. |
| Aba cujo nome contém "dicion" | tabela [Variáveis por edição](#variáveis-por-edição) | A coluna `variável` fornece o código. Cada nível do quesito fica numa coluna, e os níveis-pai ficam em linhas anteriores; a descrição é a cadeia desses níveis, separados por ` > `. O `MTRA24A` de 2024 é só cabeçalho ("Existem no município"), sem dados, e foi retirado. |
| `Uf`, `Desc Mun`, `Populacao`, `Regiao`, `Faixa_populacao` | *(descartadas)* | Presentes de forma desigual entre edições — 2017 traz apenas o código do município. Nome e UF devem vir do `geobr` ou do diretório de municípios. |

## Regras de interpretação

1. **O significado de um código depende de `ano`.** Consultar a descrição só por `variavel` atribui descrição errada aos códigos que mudaram de significado entre edições.
2. **Os códigos não são estáveis ao longo do tempo.** Em 2024 o IBGE inseriu o quesito "A política de financiamento extratarifário" como `MTRA084`, deslocando os seguintes: o `MTRA084` de 2017 e 2020 corresponde ao `MTRA085` de 2024. Dos 58 códigos presentes nas três edições, 15 mudam de descrição.
3. **`-` não é ausência de informação.** É não aplicabilidade determinada pelo questionário, e deve ser distinguido de `NA`, `Recusa` e `Não informou` nas contagens e proporções.
4. **O conjunto de variáveis difere entre edições.** Entre 2017, 2020 e 2024 são 98 códigos `MTRA` distintos, dos quais 58 aparecem nas três edições e 20 existem apenas em 2024. Em 2012 os códigos são outros (`A143` a `A169`) e não há correspondência direta com os `MTRA`. A tabela longa não é um painel balanceado.
5. **Não há série anual.** As quatro edições são pontos isolados no tempo (2012, 2017, 2020, 2024), não uma série contínua.
6. **Nenhuma conversão de tipo foi aplicada.** Idades, por exemplo, estão como texto e precisam de conversão explícita antes de uso numérico.

## Variáveis por edição

O significado de alguns códigos muda entre edições (por exemplo, `MTRA084`, ver a documentação), por isso há uma tabela por edição. As tabelas abaixo são geradas pelo script (seção 7), que grava o Markdown em `file.path(tempdir(), "munic_transporte_variaveis.md")`.

<!-- TABELAS: colar aqui o conteúdo de munic_transporte_variaveis.md gerado pelo script -->
