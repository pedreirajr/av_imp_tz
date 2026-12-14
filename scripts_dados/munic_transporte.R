# -----------------------------------------------------------------------------
# MUNIC / IBGE — módulo Transporte, por município e edição
#
# Extrai o bloco de transporte da Pesquisa de Informações Básicas Municipais
# (MUNIC) e publica o resultado como asset da release do repositório.
#
# Fonte: https://www.ibge.gov.br/estatisticas/sociais/protecao-social/10586-pesquisa-de-informacoes-basicas-municipais.html
# Bases completas: https://ftp.ibge.gov.br/Perfil_Municipios/
#
# Saída (nada fica no repositório; o arquivo vai para tempdir() e sobe à release):
#   munic_transporte.parquet  painel longo: ano x município x variável
#
# O dicionário (código -> descrição, por edição) NÃO é publicado na release.
# Ele fica em scripts_dados/dics/munic_transporte.md. Para facilitar sua
# atualização, o script grava as tabelas código -> descrição em Markdown em
# file.path(tempdir(), "munic_transporte_variaveis.md") e informa o caminho.
#
# POR QUE FTP E NÃO `sidrar`/`ibger`
# A MUNIC está no SIDRA (187 tabelas sob a pesquisa "PM", 17 delas de
# transporte), então o `sidrar` funciona. O problema é o produto: o SIDRA
# publica tabulações agregadas, não as respostas do questionário. Para o
# município de São Paulo, a tabela 8453 devolve uma linha ("tem Plano
# Municipal de Transporte? -> 1"), enquanto a planilha do FTP devolve as 96
# variáveis MtraNN daquela edição. Os códigos MtraNN são do questionário e
# não existem no SIDRA, nem o dicionário que os descreve — e a issue pede
# justamente os dois. Cada tabela do SIDRA cobre ainda um quesito de uma
# edição, o que exigiria costurar dezenas delas para reproduzir um arquivo.
#
# FORMATO LONGO, E POR QUÊ
# Os códigos NÃO são estáveis entre edições. Em 2024 o IBGE inseriu o quesito
# "A política de financiamento extratarifário" como MTRA084, deslocando os
# seguintes: o MTRA084 de 2017/2020 ("estrutura do espaço viário") virou
# MTRA085 em 2024. Em 2012 os códigos são outros (A143 a A169). Empilhar as
# edições numa tabela larga, uma coluna por código, misturaria perguntas
# diferentes na mesma coluna. No formato longo o significado vem do dicionário
# por (ano, variavel), e comparar edições passa a ser uma decisão explícita de
# quem analisa.
#
# EDIÇÕES COBERTAS
# 2012, 2017, 2020 e 2024 — as edições a partir de 2010 com módulo de
# Transporte. A de 2012 usa códigos A### (A143 a A169) em vez de MtraNN. As
# demais edições de 2011 a 2025 publicadas no FTP não trazem o módulo.
# -----------------------------------------------------------------------------

library(readxl)
library(dplyr)
library(tidyr)
library(purrr)
library(stringr)
library(tibble)
library(arrow)
library(geobr)
library(piggyback)

options(timeout = 600)  # arquivos de 8 a 24 MB; o FTP do IBGE às vezes é lento

REPO <- "pedreirajr/av_imp_tz" # repositório GitHub onde os assets são publicados
TAG  <- "data"                 # release "Dados do Projeto", onde a turma junta os dados

# nada é gravado no repositório: downloads e saídas ficam em pasta temporária
dir_tmp <- file.path(tempdir(), "munic")
dir.create(dir_tmp, recursive = TRUE, showWarnings = FALSE)


# -----------------------------------------------------------------------------
# 1. Fontes (FTP oficial do IBGE)
#    padrao: expressão que identifica as colunas de transporte na aba
# -----------------------------------------------------------------------------
fontes <- tibble::tribble(
  ~ano,  ~padrao,       ~url,
  2012L, "^A1(4[3-9]|5[0-9]|6[0-9])$",
         "https://ftp.ibge.gov.br/Perfil_Municipios/2012/base_MUNIC_xls_2012.zip",
  2017L, "^MTRA",
         "https://ftp.ibge.gov.br/Perfil_Municipios/2017/Base_de_Dados/Base_MUNIC_2017_xls.zip",
  2020L, "^MTRA",
         "https://ftp.ibge.gov.br/Perfil_Municipios/2020/Base_de_Dados/Base_MUNIC_2020.xlsx",
  2024L, "^MTRA",
         "https://ftp.ibge.gov.br/Perfil_Municipios/2024/Base_de_Dados/Base_MUNIC_2024_20251107.xlsx"
)


# -----------------------------------------------------------------------------
# 2. Download com novas tentativas e descompactação
#    O FTP do IBGE recusa conexões com frequência. Cada arquivo tem até
#    N_TENTATIVAS, com espera crescente; se todas falharem, o script para.
# -----------------------------------------------------------------------------
N_TENTATIVAS <- 8

baixar_com_tentativas <- function(url, destino) {
  parcial <- paste0(destino, ".part")
  for (tentativa in seq_len(N_TENTATIVAS)) {
    ok <- tryCatch({
      download.file(url, parcial, mode = "wb", quiet = TRUE)
      file.exists(parcial) && file.size(parcial) > 0
    }, error = function(e) {
      message("  tentativa ", tentativa, " falhou: ", conditionMessage(e))
      FALSE
    })
    if (isTRUE(ok)) {
      file.rename(parcial, destino)
      return(invisible(destino))
    }
    unlink(parcial)
    Sys.sleep(5 * tentativa)
  }
  stop("Falha ao baixar ", url, " após ", N_TENTATIVAS, " tentativas.")
}

baixar_base <- function(ano, url) {
  destino <- file.path(dir_tmp, basename(url))
  if (!file.exists(destino)) {
    message("Baixando MUNIC ", ano, " ...")
    baixar_com_tentativas(url, destino)
  }
  if (str_detect(destino, "\\.zip$")) {
    pasta <- file.path(dir_tmp, paste0("munic_", ano))
    unzip(destino, exdir = pasta)
    planilhas <- list.files(pasta, pattern = "\\.xlsx?$", full.names = TRUE,
                            recursive = TRUE)
    if (length(planilhas) != 1) {
      stop("MUNIC ", ano, ": esperava 1 planilha no zip, encontrei ",
           length(planilhas), ".")
    }
    destino <- planilhas
  }
  destino
}

fontes <- fontes |>
  mutate(arquivo = purrr::map2_chr(ano, url, baixar_base))


# -----------------------------------------------------------------------------
# 3. Funções auxiliares
# -----------------------------------------------------------------------------

# Acha a aba cujo nome contém o padrão (ex.: "transp", "dicion")
achar_aba <- function(arq, padrao) {
  abas <- readxl::excel_sheets(arq)
  hit  <- abas[str_detect(str_to_lower(abas), padrao)]
  if (length(hit) == 0) return(NA_character_)
  hit[1]
}

# Acha a coluna com o código IBGE de 7 dígitos do município
achar_col_codigo <- function(df) {
  candidatas <- names(df)[purrr::map_lgl(df, function(x) {
    x <- as.character(x)
    mean(str_detect(x, "^\\d{7}$"), na.rm = TRUE) > 0.9
  })]
  if (length(candidatas) == 0) stop("Não achei coluna com código de 7 dígitos.")
  candidatas[1]
}


# -----------------------------------------------------------------------------
# 4. Extração do bloco de transporte, já em formato longo
# -----------------------------------------------------------------------------
extrair_transporte <- function(ano, padrao, arq) {
  aba <- achar_aba(arq, "transp")
  if (is.na(aba)) stop("MUNIC ", ano, ": nenhuma aba de transporte encontrada.")

  df <- readxl::read_excel(arq, sheet = aba, col_types = "text",
                           .name_repair = "unique_quiet")
  col_cod <- achar_col_codigo(df)
  vars <- names(df)[str_detect(toupper(trimws(names(df))), padrao)]
  if (length(vars) == 0) stop("MUNIC ", ano, ": nenhuma variável com padrão ", padrao, ".")

  longo <- df |>
    select(code_muni = all_of(col_cod), all_of(vars)) |>
    pivot_longer(-code_muni, names_to = "variavel", values_to = "valor") |>
    mutate(ano = ano,
           code_muni = as.integer(code_muni),
           variavel = toupper(trimws(variavel)),
           .before = 1)

  message(sprintf("MUNIC %d | aba '%s' | %s municípios | %d variáveis | %s linhas",
                  ano, aba, format(n_distinct(longo$code_muni), big.mark = ".", decimal.mark = ","),
                  length(vars), format(nrow(longo), big.mark = ".", decimal.mark = ",")))
  longo
}

transporte <- purrr::pmap(list(fontes$ano, fontes$padrao, fontes$arquivo),
                          extrair_transporte) |>
  bind_rows() |>
  arrange(ano, code_muni, variavel)


# -----------------------------------------------------------------------------
# 5. Dicionário de variáveis (aba da própria planilha)
#    Na aba Dicionário, cada nível hierárquico do quesito fica numa coluna
#    (1ª coluna = pergunta principal, 2ª = subitem, ...), e os níveis-pai
#    aparecem em linhas ANTERIORES à do código. Por isso a aba é percorrida
#    linha a linha, guardando o texto vigente de cada nível; quando uma linha
#    traz um código de variável, a descrição é a cadeia dos níveis vigentes
#    até ela, separados por " > ".
# -----------------------------------------------------------------------------
montar_descricoes <- function(textos, codigos) {
  niveis <- rep(NA_character_, ncol(textos))
  descricao <- rep(NA_character_, nrow(textos))
  for (i in seq_len(nrow(textos))) {
    linha <- trimws(as.character(unlist(textos[i, ])))
    linha[linha == ""] <- NA
    preenchidas <- which(!is.na(linha))
    if (length(preenchidas) == 0) next
    k <- preenchidas[1]
    niveis[k] <- paste(linha[preenchidas], collapse = " > ")
    if (k < length(niveis)) niveis[(k + 1):length(niveis)] <- NA
    if (!is.na(codigos[i])) {
      descricao[i] <- paste(na.omit(niveis[seq_len(k)]), collapse = " > ")
    }
  }
  descricao
}

extrair_dicionario <- function(ano, padrao, arq) {
  aba <- achar_aba(arq, "dicion")
  if (is.na(aba)) stop("MUNIC ", ano, ": nenhuma aba de dicionário encontrada.")

  d <- readxl::read_excel(arq, sheet = aba, col_types = "text",
                          .name_repair = "unique_quiet")

  col_var  <- grep("^vari", names(d), ignore.case = TRUE, value = TRUE)
  if (length(col_var) == 0) stop("MUNIC ", ano, ": aba de dicionário sem coluna de variável.")
  cols_txt <- setdiff(names(d), col_var)
  codigos  <- toupper(trimws(d[[col_var[1]]]))

  dic <- tibble(
    ano       = ano,
    variavel  = codigos,
    descricao = montar_descricoes(d[cols_txt], codigos)
  ) |>
    filter(!is.na(variavel), str_detect(variavel, padrao))

  if (anyDuplicated(dic$variavel)) {
    stop("MUNIC ", ano, ": código repetido no dicionário: ",
         paste(unique(dic$variavel[duplicated(dic$variavel)]), collapse = ", "))
  }

  message(sprintf("MUNIC %d | dicionário: %d variáveis", ano, nrow(dic)))
  dic
}

dicionario <- purrr::pmap(list(fontes$ano, fontes$padrao, fontes$arquivo),
                          extrair_dicionario) |>
  bind_rows() |>
  arrange(ano, variavel)

# Códigos do dicionário que são só cabeçalho de bloco, sem coluna de dados.
# MTRA24A (2024) é o enunciado "Existem no município", cujos itens vêm em
# MTRA24A1, MTRA24A2, ... Retirá-lo é o que iguala as 96 variáveis dos dados.
SO_CABECALHO <- tibble::tribble(
  ~ano,  ~variavel,
  2024L, "MTRA24A"
)
dicionario <- anti_join(dicionario, SO_CABECALHO, by = c("ano", "variavel"))


# -----------------------------------------------------------------------------
# 6. Checagens de integridade: qualquer falha interrompe o script
# -----------------------------------------------------------------------------
message(sprintf("\nPainel longo: %s linhas | %d edições | %s municípios",
                format(nrow(transporte), big.mark = ".", decimal.mark = ","),
                n_distinct(transporte$ano),
                format(n_distinct(transporte$code_muni), big.mark = ".", decimal.mark = ",")))

# (0) edições esperadas e nenhum code_muni perdido na conversão para inteiro
stopifnot(
  "Edições diferentes das esperadas" = setequal(unique(transporte$ano), fontes$ano),
  "code_muni vazio ou não numérico"  = !anyNA(transporte$code_muni)
)

# (i) nenhuma linha duplicada pela chave ano x code_muni x variavel
stopifnot(
  "Chave ano x code_muni x variavel duplicada" =
    !anyDuplicated(transporte[c("ano", "code_muni", "variavel")])
)

# (ii) todo code_muni existe no geobr, salvo as exceções documentadas, e
# (iii) cada edição tem exatamente os municípios esperados.
#   - Fernando de Noronha (2605459) é distrito estadual: está na MUNIC e não
#     no geobr.
#   - Boa Esperança do Norte (5101837) está no geobr, mas foi instalado depois
#     da última edição e não aparece em nenhuma delas.
#   - Em 2012 ainda não existiam os 5 municípios instalados em 2013.
referencia <- geobr::lookup_muni(year = 2022, name_muni = "all")
codigos_geobr <- as.integer(referencia$code_muni)

FORA_DO_GEOBR <- 2605459L
AUSENTES <- list(
  "2012" = c(1504752L, 4212650L, 4220000L, 4314548L, 5006275L, 5101837L),
  "2017" = 5101837L,
  "2020" = 5101837L,
  "2024" = 5101837L
)

for (a in fontes$ano) {
  cods <- unique(transporte$code_muni[transporte$ano == a])
  sem_geobr <- setdiff(cods, c(codigos_geobr, FORA_DO_GEOBR))
  if (length(sem_geobr) > 0) {
    stop("MUNIC ", a, ": code_muni fora do geobr: ", paste(sem_geobr, collapse = ", "))
  }
  esperados <- union(setdiff(codigos_geobr, AUSENTES[[as.character(a)]]), FORA_DO_GEOBR)
  faltando <- setdiff(esperados, cods)
  if (length(faltando) > 0) {
    stop("MUNIC ", a, ": municípios esperados que não vieram: ",
         paste(faltando, collapse = ", "))
  }
  message(sprintf("MUNIC %d | %s municípios, todos conferidos com o geobr",
                  a, format(length(cods), big.mark = ".", decimal.mark = ",")))
}

# (iv) variáveis dos dados iguais às do dicionário, edição por edição
so_dados <- anti_join(distinct(transporte, ano, variavel), dicionario,
                      by = c("ano", "variavel"))
so_dic   <- anti_join(dicionario, distinct(transporte, ano, variavel),
                      by = c("ano", "variavel"))
if (nrow(so_dados) > 0 || nrow(so_dic) > 0) {
  stop("Variáveis dos dados e do dicionário não conferem.\n",
       "  só nos dados: ", paste(so_dados$ano, so_dados$variavel, collapse = ", "), "\n",
       "  só no dicionário: ", paste(so_dic$ano, so_dic$variavel, collapse = ", "))
}
if (anyNA(dicionario$descricao) || any(dicionario$descricao == "")) {
  stop("Há variáveis sem descrição no dicionário.")
}
message("Variáveis dos dados e do dicionário conferem em todas as edições.")

# (v) nenhuma descrição repetida dentro da mesma edição. Descrição repetida é
# sinal de que o nível-pai do quesito se perdeu (era o caso de MTRA192 e
# MTRA193, ambos "Concedida através de licitação", e dos "Outros").
desc_repetidas <- dicionario |>
  group_by(ano, descricao) |>
  filter(n() > 1) |>
  summarise(variaveis = paste(variavel, collapse = ", "), .groups = "drop")
if (nrow(desc_repetidas) > 0) {
  stop("Descrições repetidas no dicionário (nível-pai perdido?):\n",
       paste0("  ", desc_repetidas$ano, " | ", desc_repetidas$variaveis,
              " | ", desc_repetidas$descricao, collapse = "\n"))
}
message("Nenhuma descrição repetida no dicionário.")


# -----------------------------------------------------------------------------
# 7. Tabelas do dicionário em Markdown (para scripts_dados/dics/)
#    Gravadas fora do repositório; copie o conteúdo para o .md do dicionário
#    sempre que a extração mudar.
# -----------------------------------------------------------------------------
f_md <- file.path(tempdir(), "munic_transporte_variaveis.md")
tabelas_md <- purrr::map_chr(fontes$ano, function(a) {
  dic_a <- filter(dicionario, ano == a)
  linhas <- sprintf("| `%s` | %s |", dic_a$variavel,
                    str_replace_all(dic_a$descricao, "\\|", "\\\\|"))
  paste(c(sprintf("### Edição %d (%d variáveis)", a, nrow(dic_a)), "",
          "| código | descrição |", "|---|---|", linhas, ""),
        collapse = "\n")
})
writeLines(tabelas_md, f_md)
message("Tabelas do dicionário em Markdown: ", f_md)


# -----------------------------------------------------------------------------
# 8. Gravação em pasta temporária e publicação na release
# -----------------------------------------------------------------------------
f_dados <- file.path(dir_tmp, "munic_transporte.parquet")
write_parquet(transporte, f_dados)

pb_upload(file = f_dados, repo = REPO, tag = TAG, overwrite = TRUE)
unlink(dir_tmp, recursive = TRUE)

message(sprintf("Publicado em https://github.com/%s/releases/tag/%s", REPO, TAG))
