# -----------------------------------------------------------------------------
# SENATRAN / RENAVAM — frota de veículos por município e tipo de combustível
#
# Raspa as páginas anuais de frota da SENATRAN, baixa a planilha de
# combustível de cada mês (jan/2014 em diante), casa os nomes dos municípios
# com o código IBGE e publica o painel como asset da release do repositório.
#
# Fonte: https://www.gov.br/transportes/pt-br/assuntos/transito/conteudo-Senatran
# Saída: frota_combustivel_mensal_municipio.parquet (código IBGE × ano × mês,
#        uma coluna inteira por combustível), gravado em tempdir()
# Documentação: scripts_dados/docs/frota_combustivel_denatran.md
#
# A fonte tem três erros conhecidos, corrigidos na seção "tratamento" (ver
# "Erros da fonte corrigidos" na documentação). Cada correção só é aplicada
# depois de confirmar que o erro continua no arquivo; se a SENATRAN tiver
# corrigido o arquivo, o script para com erro, para a correção ser revista.
# -----------------------------------------------------------------------------

library(httr)
library(readxl)
library(dplyr)
library(tidyr)
library(stringi)
library(jsonlite)
library(arrow)
library(geobr)
library(piggyback)
# archive é necessário para os meses distribuídos em .zip/.rar (2015/2016)

ANO_INICIAL <- 2014                       # 2013 só existe em Access (.mdb)
ANO_FINAL   <- as.integer(format(Sys.Date(), "%Y"))

REPO     <- "pedreirajr/av_imp_tz"
TAG      <- "data"
PUBLICAR <- TRUE                          # FALSE para só gerar o parquet, sem subir no release

URL_BASE   <- "https://www.gov.br"
URL_PAGINA <- paste0(URL_BASE, "/transportes/pt-br/assuntos/transito/conteudo-Senatran/frota-de-veiculos-%d")
URL_IBGE   <- "https://servicodados.ibge.gov.br/api/v1/localidades/municipios"
UA         <- user_agent("Mozilla/5.0")

MESES <- c(janeiro = 1, fevereiro = 2, marco = 3, abril = 4, maio = 5, junho = 6,
           julho = 7, agosto = 8, setembro = 9, outubro = 10, novembro = 11, dezembro = 12)
# abreviações e grafias quebradas que aparecem nos nomes dos arquivos
MESES_ABREV <- c(jan = 1, fev = 2, mar = 3, maro = 3, abr = 4, mai = 5, jun = 6,
                 jul = 7, ago = 8, set = 9, out = 10, nov = 11, dez = 12)

# Grafias do DENATRAN que não batem com o IBGE -> código IBGE
CROSSWALK <- c(
  "BAHIA|LAGEDO DO TABOCAL"                   = 2919058,
  "BAHIA|SANTA TERESINHA"                     = 2928505,
  "GOIAS|BOM JESUS"                           = 5203500, # Bom Jesus de Goiás
  "MATO GROSSO|POXOREO"                       = 5107008,
  "MATO GROSSO|SANTO ANTONIO DO LEVERGER"     = 5107800,
  "MINAS GERAIS|AMPARO DA SERRA"              = 3102506,
  "MINAS GERAIS|BARAO D MONTE ALTO"           = 3105509,
  "MINAS GERAIS|BRASOPOLIS"                   = 3108909,
  "MINAS GERAIS|GOUVEA"                       = 3127602,
  "MINAS GERAIS|QUELUZITA"                    = 3153806,
  "PARA|ELDORADO DOS CARAJAS"                 = 1502954,
  "PARA|SANTA ISABEL DO PARA"                 = 1506500,
  "PARAIBA|CAMPO DE SANTANA"                  = 2516409, # atual Tacima
  "PARAIBA|SANTAREM"                          = 2513653, # atual Joca Claudino
  "PARAIBA|SAO DOMINGOS DE POMBAL"            = 2513968, # atual São Domingos
  "PARANA|BELA VISTA DO CAROBA"               = 4102752,
  "PARANA|MUNHOZ DE MELLO"                    = 4116307,
  "PARANA|PINHAL DO SAO BENTO"                = 4119251,
  "PARANA|SANTA CRUZ DO MONTE CASTELO"        = 4123303,
  "PERNAMBUCO|BELEM DE SAO FRANCISCO"         = 2601607,
  "PERNAMBUCO|IGUARACI"                       = 2606903,
  "PERNAMBUCO|LAGOA DO ITAENGA"               = 2608503,
  "RIO DE JANEIRO|ARMACAO DE BUZIOS"          = 3300233,
  "RIO DE JANEIRO|PARATI"                     = 3303807,
  "RIO DE JANEIRO|TRAJANO DE MORAIS"          = 3305901,
  "RIO GRANDE DO NORTE|ARES"                  = 2401206,
  "RIO GRANDE DO NORTE|BOA SAUDE"             = 2405306, # atual Januário Cicco
  "RIO GRANDE DO NORTE|LAGOA DANTA"           = 2406205,
  "RIO GRANDE DO SUL|SANTANA DO LIVRAMENTO"   = 4317103,
  "RONDONIA|NOVA DO MAMORE"                   = 1100338,
  "RORAIMA|SAO LUIZ"                          = 1400605, # São Luiz do Anauá
  "SANTA CATARINA|BALNEARIO DE PICARRAS"      = 4212809,
  "SANTA CATARINA|LAGEADO GRANDE"             = 4209458,
  "SANTA CATARINA|PRESIDENTE CASTELO BRANCO"  = 4213906,
  "SANTA CATARINA|SAO LOURENCO D OESTE"       = 4216909,
  "SANTA CATARINA|SAO MIGUEL D OESTE"         = 4217204,
  "SAO PAULO|EMBU"                            = 3515004, # Embu das Artes
  "SERGIPE|AMPARO DE SAO FRANCISCO"           = 2800100,
  "TOCANTINS|COUTO DE MAGALHAES"              = 1706001,
  "TOCANTINS|FORTALEZA DO TABOCAO"            = 1708254, # atual Tabocão
  "TOCANTINS|SAO VALERIO DA NATIVIDADE"       = 1720499, # atual São Valério
  "SAO PAULO|IBITIUVA"                        = 3539509, # distrito de Pitangueiras (somado)
  "MARANHAO|GOVERNADOR EDISON LOBAO"          = 2104552  # IBGE renomeou p/ Ribeirãozinho do Maranhão
)


NAO_MUNICIPIO <- c("SEM INFORMACAO", "NAO IDENTIFICADO", "NAO SE APLICA")

# Código fora do geobr 2022 aceito no painel: Fernando de Noronha (PE) é
# distrito estadual e não está no geobr; nome e UF vêm da API do IBGE.
FORA_DO_GEOBR <- 2605459L

# Único mês descartado do painel (arquivo da fonte é cópia de jan/2022)
MES_DESCARTADO <- c(ano = 2021L, mes = 12L)


#funções auxiliares

# Desfaz textos UTF-8 lidos como latin1 ("InformaÃ§Ã£o" -> "Informação")
corrige_encoding <- function(x) {
  ruim <- !is.na(x) & grepl("Ã", x)
  corrigido <- iconv(x[ruim], from = "UTF-8", to = "latin1")
  Encoding(corrigido) <- "UTF-8"   # os bytes resultantes já são UTF-8 válido
  x[ruim] <- ifelse(is.na(corrigido), x[ruim], corrigido)
  x
}

# Chave de casamento: maiúsculo, sem acento, só letras e espaços
normaliza <- function(x) {
  x <- toupper(stri_trans_general(corrige_encoding(x), "Latin-ASCII"))
  trimws(gsub("\\s+", " ", gsub("[^A-Z]", " ", x)))
}

# Nome de coluna snake_case a partir da categoria de combustível
nome_coluna <- function(x) {
  x <- tolower(stri_trans_general(corrige_encoding(x), "Latin-ASCII"))
  x <- gsub("_+", "_", gsub("[^a-z0-9]", "_", trimws(x)))
  gsub("^_|_$", "", x)
}

# Mês a partir da URL: primeiro a pasta (".../2018/dezembro/..."),
# depois o nome do arquivo (nome completo do mês ou abreviação)
mes_da_url <- function(url) {
  u <- tolower(URLdecode(url))
  pasta <- regmatches(u, regexec("/renavam/\\d{4}/([a-z]+)/", u))[[1]]
  if (length(pasta) == 2 && pasta[2] %in% names(MESES)) return(MESES[[pasta[2]]])

  arq <- sub("/@@download/file$", "", u)
  arq <- sub(".*/", "", arq)
  tokens <- strsplit(arq, "[^a-z]+")[[1]]
  hit <- tokens[tokens %in% names(MESES)]
  if (length(hit)) return(MESES[[hit[1]]])
  # abreviações coladas no ano, ex.: "abr2014", "ago2013"
  tokens <- c(tokens, regmatches(arq, gregexpr("[a-z]{3,4}(?=\\d{2,4})", arq, perl = TRUE))[[1]])
  hit <- tokens[tokens %in% names(MESES_ABREV)]
  if (length(hit)) return(MESES_ABREV[[hit[1]]])
  NA_integer_
}

# Lista os links de combustível de uma página anual
links_do_ano <- function(ano) {
  resp <- GET(sprintf(URL_PAGINA, ano), UA, timeout(120))
  if (status_code(resp) != 200) {
    message(sprintf("  %d: página não encontrada (HTTP %d)", ano, status_code(resp)))
    return(NULL)
  }
  html <- content(resp, as = "text", encoding = "UTF-8")
  hrefs <- regmatches(html, gregexpr('href="[^"]+"', html))[[1]]
  hrefs <- unique(gsub('^href="|"$', "", hrefs))
  hrefs <- hrefs[grepl("combust", hrefs, ignore.case = TRUE) & grepl("@@download", hrefs)]
  if (!length(hrefs)) return(NULL)
  data.frame(
    ano = as.integer(ano),
    mes = vapply(hrefs, mes_da_url, numeric(1), USE.NAMES = FALSE),
    url = ifelse(startsWith(hrefs, "http"), hrefs, paste0(URL_BASE, hrefs))
  )
}

# Extensão do arquivo (os slugs de "centrais-de-conteudo" terminam em "-xlsx")
extensao <- function(url) {
  u <- tolower(sub("/@@download/file$", "", url))
  m <- regmatches(u, regexec("[.-](xlsx|xls|zip|rar|mdb|accdb)$", u))[[1]]
  if (length(m) == 2) m[2] else NA_character_
}

# Baixa e lê a planilha de um mês; devolve data.frame cru (uf, municipio, combustivel, qtd)
le_mes <- function(url) {
  ext <- extensao(url)
  if (is.na(ext) || ext %in% c("mdb", "accdb")) {
    warning("Formato não suportado, ignorado: ", url, call. = FALSE)
    return(NULL)
  }
  dir_tmp <- tempfile("frota_comb_")
  dir.create(dir_tmp)
  on.exit(unlink(dir_tmp, recursive = TRUE), add = TRUE)

  arq <- file.path(dir_tmp, paste0("arquivo.", ext))
  resp <- RETRY("GET", url, UA, timeout(300), write_disk(arq, overwrite = TRUE), times = 3)
  stop_for_status(resp)

  if (ext %in% c("zip", "rar")) {
    if (!requireNamespace("archive", quietly = TRUE))
      stop("Instale o pacote 'archive' para ler arquivos .zip/.rar", call. = FALSE)
    archive::archive_extract(arq, dir = file.path(dir_tmp, "x"))
    arq <- list.files(file.path(dir_tmp, "x"), pattern = "\\.xlsx?$",
                      recursive = TRUE, full.names = TRUE, ignore.case = TRUE)
    if (length(arq) != 1) {
      warning("Arquivo compactado sem planilha única, ignorado: ", url, call. = FALSE)
      return(NULL)
    }
  }

  x <- read_excel(arq, sheet = 1, col_types = "text", .name_repair = "minimal")
  if (ncol(x) < 4) stop("Layout inesperado (", ncol(x), " colunas): ", url)
  x <- x[, 1:4]
  names(x) <- c("uf", "municipio", "combustivel", "qtd")
  x
}


#municípios IBGE

# A API do IBGE (nomes atuais) serve só para casar os nomes da SENATRAN com o
# código; nome e UF do painel vêm do geobr 2022, padrão do projeto.
mun_ibge <- fromJSON(URL_IBGE, simplifyVector = FALSE)
ibge <- data.frame(
  code_muni    = vapply(mun_ibge, function(m) as.integer(m$id), integer(1)),
  name_muni    = vapply(mun_ibge, function(m) m$nome, character(1)),
  abbrev_state = vapply(mun_ibge, function(m) m$`regiao-imediata`$`regiao-intermediaria`$UF$sigla, character(1)),
  uf_nome      = vapply(mun_ibge, function(m) m$`regiao-imediata`$`regiao-intermediaria`$UF$nome, character(1))
)
ibge$chave <- paste(normaliza(ibge$uf_nome), normaliza(ibge$name_muni), sep = "|")
stopifnot(!anyDuplicated(ibge$chave))

de_para <- rbind(
  data.frame(chave = ibge$chave, code_muni = ibge$code_muni),
  data.frame(chave = names(CROSSWALK), code_muni = as.integer(unname(CROSSWALK)))
)

referencia <- geobr::lookup_muni(year = 2022, name_muni = "all")
if (is.null(referencia) || !nrow(referencia)) {
  stop("Não foi possível obter a referência municipal do geobr.", call. = FALSE)
}
referencia <- data.frame(
  code_muni    = as.integer(referencia$code_muni),
  name_muni    = referencia$name_muni,
  abbrev_state = referencia$abbrev_state
)
# exceções fora do geobr: nome e UF da API do IBGE
referencia <- rbind(
  referencia,
  ibge[ibge$code_muni %in% FORA_DO_GEOBR, c("code_muni", "name_muni", "abbrev_state")]
)
stopifnot(!anyDuplicated(referencia$code_muni))


#links 

message("Listando arquivos nas páginas da SENATRAN...")
links <- do.call(rbind, lapply(ANO_INICIAL:ANO_FINAL, links_do_ano))
if (anyNA(links$mes)) stop("Não foi possível identificar o mês de: ",
                           paste(links$url[is.na(links$mes)], collapse = "\n"))
# Dois links no mesmo mês podem ser sinal de que mes_da_url() errou o mês
# de algum deles: para, em vez de ficar com o primeiro em silêncio.
dup <- duplicated(links[, c("ano", "mes")]) |
  duplicated(links[, c("ano", "mes")], fromLast = TRUE)
if (any(dup)) {
  stop("Mais de um link para o mesmo mês (conferir mes_da_url()):\n",
       paste(sprintf("  %d-%02d  %s", links$ano[dup], as.integer(links$mes[dup]), links$url[dup]),
             collapse = "\n"), call. = FALSE)
}
links$mes <- as.integer(links$mes)
links <- links[order(links$ano, links$mes), ]
message(sprintf("  %d meses encontrados (%02d/%d a %02d/%d)", nrow(links),
                links$mes[1], links$ano[1], links$mes[nrow(links)], links$ano[nrow(links)]))


#download e empilhamento 

lista <- vector("list", nrow(links))
for (i in seq_len(nrow(links))) {
  message(sprintf("  [%d/%d] %d-%02d", i, nrow(links), links$ano[i], links$mes[i]))
  x <- le_mes(links$url[i])
  if (is.null(x)) next
  x$ano <- links$ano[i]
  x$mes <- links$mes[i]
  lista[[i]] <- x
}
frota_long <- bind_rows(lista)

# Cobertura: todo mês de jan/ANO_INICIAL até o último publicado precisa ter
# chegado (le_mes() devolve NULL, com só um warning, quando não lê o arquivo).
# dez/2021 também precisa chegar, para a checagem da correção abaixo.
am <- function(ano, mes) as.integer(ano) * 100L + as.integer(mes)
fmt_am <- function(x) sprintf("%02d/%d", x %% 100L, x %/% 100L)
ultimo <- am(links$ano[nrow(links)], links$mes[nrow(links)])
esperados <- with(expand.grid(mes = 1:12, ano = ANO_INICIAL:(ultimo %/% 100L)), am(ano, mes))
esperados <- esperados[esperados <= ultimo]
chegaram <- unique(am(frota_long$ano, frota_long$mes))
faltando <- setdiff(esperados, chegaram)
if (length(faltando)) {
  stop("Meses sem dados (link ausente na página ou arquivo não lido): ",
       paste(fmt_am(sort(faltando)), collapse = ", "), call. = FALSE)
}


# tratamento

qtd_num <- suppressWarnings(as.numeric(frota_long$qtd))
invalidas <- frota_long[is.na(qtd_num), ]
if (nrow(invalidas)) {
  # tipicamente linhas em branco ou notas de rodapé no fim da planilha
  message(sprintf("  %d linha(s) com quantidade não numérica descartadas, ex.:", nrow(invalidas)))
  print(utils::head(as.data.frame(invalidas), 10))
}
frota_long$qtd <- qtd_num
frota_long <- filter(frota_long, !is.na(qtd), !is.na(uf), !is.na(municipio))  # linhas de total/em branco

eh_mes <- function(df, ano, mes) df$ano == ano & df$mes == mes

# Correções da fonte (ver "Erros da fonte corrigidos" na documentação).
# Cada uma confere antes que o erro continua lá; se não continuar, a SENATRAN
# corrigiu o arquivo e aplicar a correção estragaria um dado bom: o script para.

# nov/2021: todas as quantidades vieram multiplicadas por 10 (todos os valores
# terminam em 0 e o total nacional passa de 1 bilhão). Corrige dividindo por 10.
nov21 <- eh_mes(frota_long, 2021L, 11L)
erro_nov21 <- any(nov21) &&
  all(frota_long$qtd[nov21] %% 10 == 0) &&
  sum(frota_long$qtd[nov21]) > 1e9
if (!erro_nov21) {
  stop("nov/2021 não tem mais o erro conhecido (valores multiplicados por 10). ",
       "A SENATRAN pode ter corrigido o arquivo: revisar a correção.", call. = FALSE)
}
frota_long$qtd[nov21] <- frota_long$qtd[nov21] / 10

# dez/2021: o arquivo publicado é cópia exata do de jan/2022. O mês é descartado.
cols_cmp <- c("uf", "municipio", "combustivel", "qtd")
dez21 <- frota_long[eh_mes(frota_long, MES_DESCARTADO[["ano"]], MES_DESCARTADO[["mes"]]), cols_cmp]
jan22 <- frota_long[eh_mes(frota_long, 2022L, 1L), cols_cmp]
copia_dez21 <- nrow(dez21) > 0 && nrow(dez21) == nrow(jan22) &&
  nrow(dplyr::setdiff(dez21, jan22)) == 0
if (!copia_dez21) {
  stop("dez/2021 não é mais cópia de jan/2022. ",
       "A SENATRAN pode ter corrigido o arquivo: revisar o descarte do mês.", call. = FALSE)
}
frota_long <- frota_long[!eh_mes(frota_long, MES_DESCARTADO[["ano"]], MES_DESCARTADO[["mes"]]), ]

# jan/2018: a categoria "Sem Informação" veio rotulada como "SEM COMBUSTIVEL".
# Em qualquer outro mês, esse rótulo é caso novo e precisa ser olhado.
frota_long$combustivel <- nome_coluna(frota_long$combustivel)
sem_comb <- frota_long$combustivel %in% "sem_combustivel"
jan18 <- eh_mes(frota_long, 2018L, 1L)
if (any(sem_comb & !jan18)) {
  stop("Categoria \"SEM COMBUSTIVEL\" fora de jan/2018, em: ",
       paste(fmt_am(sort(unique(am(frota_long$ano, frota_long$mes)[sem_comb & !jan18]))),
             collapse = ", "), call. = FALSE)
}
frota_long$combustivel[which(sem_comb & jan18)] <- "sem_informacao"

# No mesmo mês, a UF "Sem Informação" (veículos sem município) também veio
# como "Sem Combustível". Volta a ser "Sem Informação" para cair no descarte
# de NAO_MUNICIPIO; fora de jan/2018, é caso novo e o script para.
uf_sem_comb <- normaliza(frota_long$uf) %in% "SEM COMBUSTIVEL"
if (any(uf_sem_comb & !jan18)) {
  stop("UF \"SEM COMBUSTIVEL\" fora de jan/2018, em: ",
       paste(fmt_am(sort(unique(am(frota_long$ano, frota_long$mes)[uf_sem_comb & !jan18]))),
             collapse = ", "), call. = FALSE)
}
frota_long$uf[which(uf_sem_comb & jan18)] <- "SEM INFORMACAO"

frota_long <- frota_long |>
  mutate(
    uf_n  = normaliza(uf),
    mun_n = normaliza(municipio),
    chave = paste(uf_n, mun_n, sep = "|")
  ) |>
  filter(!(uf_n %in% NAO_MUNICIPIO), !(mun_n %in% NAO_MUNICIPIO)) |>
  left_join(de_para, by = "chave")

sem_codigo <- unique(frota_long$chave[is.na(frota_long$code_muni)])
if (length(sem_codigo)) {
  # erro (e não aviso) para não gerar um painel faltando município sem perceber
  stop(sprintf("%d nome(s) sem código IBGE; incluir no CROSSWALK:\n%s",
               length(sem_codigo), paste(sem_codigo, collapse = "\n")), call. = FALSE)
}

frota_agreg <- frota_long |>
  group_by(code_muni, ano, mes, combustivel) |>
  summarise(qtd = sum(qtd), .groups = "drop")

# quantidades de veículos como inteiro: só converte se não houver fração
# (a divisão de nov/2021 é exata, porque todos os valores terminam em 0)
if (any(frota_agreg$qtd != round(frota_agreg$qtd))) {
  stop("Quantidade de veículos não inteira após o tratamento.", call. = FALSE)
}
frota_agreg$qtd <- as.integer(frota_agreg$qtd)
if (anyNA(frota_agreg$qtd)) stop("Quantidade acima do limite de inteiro.", call. = FALSE)

# todo code_muni no geobr 2022, salvo as exceções de FORA_DO_GEOBR
fora_geobr <- setdiff(unique(frota_agreg$code_muni), referencia$code_muni)
if (length(fora_geobr)) {
  stop("code_muni fora do geobr 2022: ", paste(fora_geobr, collapse = ", "), call. = FALSE)
}

frota_wide <- frota_agreg |>
  pivot_wider(names_from = combustivel, values_from = qtd, values_fill = 0L) |>
  left_join(referencia, by = "code_muni") |>
  relocate(code_muni, name_muni, abbrev_state, ano, mes) |>
  arrange(code_muni, ano, mes)

# cobertura do painel final: todos os meses esperados, menos o descartado
meses_painel <- unique(am(frota_wide$ano, frota_wide$mes))
esperados_painel <- setdiff(esperados, am(MES_DESCARTADO[["ano"]], MES_DESCARTADO[["mes"]]))
if (!setequal(meses_painel, esperados_painel)) {
  stop("Meses do painel não conferem. Faltando: ",
       paste(fmt_am(sort(setdiff(esperados_painel, meses_painel))), collapse = ", "),
       " | Sobrando: ", paste(fmt_am(sort(setdiff(meses_painel, esperados_painel))), collapse = ", "),
       call. = FALSE)
}

# colunas de combustível em ordem alfabética, depois das identificadoras
id_cols <- c("code_muni", "name_muni", "abbrev_state", "ano", "mes")
frota_wide <- frota_wide[, c(id_cols, sort(setdiff(names(frota_wide), id_cols)))]

message(sprintf("Categorias de combustível (%d): %s",
                ncol(frota_wide) - length(id_cols),
                paste(setdiff(names(frota_wide), id_cols), collapse = ", ")))
message(sprintf("Painel final: %s linhas, %d colunas, %d municípios",
                format(nrow(frota_wide), big.mark = ".", decimal.mark = ","),
                ncol(frota_wide), length(unique(frota_wide$code_muni))))


# ---- saída ------------------------------------------------------------------

arquivo_saida <- file.path(tempdir(), "frota_combustivel_mensal_municipio.parquet")
write_parquet(frota_wide, arquivo_saida)
message(sprintf("Arquivo salvo: %s", arquivo_saida))

if (PUBLICAR) {
  # publicação no release via piggyback (a release precisa já existir)
  pb_upload(file = arquivo_saida, repo = REPO, tag = TAG, overwrite = TRUE)
  message(sprintf("Publicado em https://github.com/%s/releases/tag/%s", REPO, TAG))
}
