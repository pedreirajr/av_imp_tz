# Executar da raiz: Rscript scripts_dados/tests/test_rais_estoque.R
if (.Platform$OS.type == "windows") {
  Sys.setlocale("LC_CTYPE", "Portuguese_Brazil.utf8")
}
library(testthat)

script <- if (file.exists("../rais_estoque.R")) {
  "../rais_estoque.R"
} else {
  "scripts_dados/rais_estoque.R"
}
source(script, encoding = "UTF-8")

test_that("SQL da RAIS consulta total, recorte CLT do CAGED e remuneração média em ativos de 31/12", {
  sql <- montar_query_rais_estoque(ano_inicial = 2009L)

  expect_match(sql, "basedosdados\\.br_me_rais\\.microdados_vinculos")
  expect_match(sql, "WHERE ano >= 2009")
  expect_match(sql, "COUNTIF\\(TRIM\\(CAST\\(vinculo_ativo_3112 AS STRING\\)\\) = '1'\\) AS vinculos_ativos")
  expect_match(
    sql,
    "AND TRIM\\(CAST\\(tipo_vinculo AS STRING\\)\\) IN \\('10', '15', '20', '25', '55', '60', '65', '70', '75', '90'\\)"
  )
  expect_match(sql, "AS vinculos_ativos_clt")
  expect_match(sql, "valor_remuneracao_media > 0")
  expect_match(sql, "AS soma_remuneracao_media")
  expect_match(sql, "AS n_remuneracao_media")
  expect_match(sql, "GROUP BY ano, sigla_uf_fonte, id_municipio_fonte")
  expect_error(montar_query_rais_estoque(ano_inicial = 1984L), ">= 1985")
  expect_error(montar_query_rais_estoque(ano_inicial = NA_integer_), ">= 1985")
})

test_that("trava de BILLING_ID e limite de bytes no dry-run protegem custo e rejeitam estimativa vazia", {
  expect_error(validar_billing_id(""), "BILLING_ID")
  expect_error(validar_billing_id("seuprojeto"), "BILLING_ID")
  expect_error(validar_billing_id("  SEUPROJETO  "), "BILLING_ID")
  expect_error(validar_billing_id(NA_character_), "BILLING_ID")
  expect_identical(validar_billing_id("meu-projeto"), "meu-projeto")

  limite <- 250 * 1024^3
  expect_true(verificar_limite_bytes(0, max_bytes = limite))
  expect_true(verificar_limite_bytes(41.54 * 1024^3, max_bytes = limite))
  expect_true(verificar_limite_bytes(limite, max_bytes = limite))
  expect_error(
    verificar_limite_bytes(limite + 1024^3, max_bytes = limite),
    "251\\.00 GB.*250\\.00 GB"
  )
  expect_error(verificar_limite_bytes(-1, max_bytes = limite), "inválida")
  expect_error(verificar_limite_bytes(NA_real_, max_bytes = limite), "inválida")
  expect_error(verificar_limite_bytes(numeric(0), max_bytes = limite), "inválida ou ausente")

  chamou_query <- FALSE
  expect_error(
    baixar_resumo_rais_bigquery(
      billing_id = "meu-projeto",
      max_bytes = 50 * 1024^3,
      usar_cache = FALSE,
      cache_path = NULL,
      dry_run_fn = function(sql, billing) 80 * 1024^3,
      query_fn = function(sql, billing, max_bytes) {
        chamou_query <<- TRUE
        data.frame()
      }
    ),
    "80\\.00 GB.*50\\.00 GB"
  )
  expect_false(chamou_query)

  expect_error(
    baixar_resumo_rais_bigquery(
      billing_id = "meu-projeto",
      usar_cache = FALSE,
      cache_path = NULL,
      dry_run_fn = function(sql, billing) numeric(0),
      query_fn = function(sql, billing, max_bytes) {
        chamou_query <<- TRUE
        data.frame()
      }
    ),
    "inválida ou ausente"
  )
  expect_false(chamou_query)
})

test_that("baixar_resumo_rais_bigquery consulta por padrão, versiona cache v2 e usa cache só com usar_cache = TRUE", {
  expect_match(basename(caminho_cache_padrao(2009L)), "^resumo_rais_bq_v2_2009\\.rds$")

  cache_tmp <- tempfile(fileext = ".rds")
  on.exit(unlink(cache_tmp), add = TRUE)

  antigo <- data.frame(
    ano = 2009L,
    sigla_uf_fonte = "AC",
    id_municipio_fonte = "1200401",
    vinculos_ativos = 50L,
    vinculos_ativos_clt = 30L,
    soma_remuneracao_media = 75000,
    n_remuneracao_media = 50L,
    stringsAsFactors = FALSE
  )
  saveRDS(antigo, cache_tmp)

  novo <- data.frame(
    ano = 2009L,
    sigla_uf_fonte = "AC",
    id_municipio_fonte = "1200401",
    vinculos_ativos = 99L,
    vinculos_ativos_clt = 70L,
    soma_remuneracao_media = 198000,
    n_remuneracao_media = 99L,
    stringsAsFactors = FALSE
  )

  chamou_dry <- 0L
  chamou_query <- 0L
  res_padrao <- baixar_resumo_rais_bigquery(
    billing_id = "meu-projeto",
    cache_path = cache_tmp,
    dry_run_fn = function(sql, billing) {
      chamou_dry <<- chamou_dry + 1L
      41.54 * 1024^3
    },
    query_fn = function(sql, billing, max_bytes) {
      chamou_query <<- chamou_query + 1L
      novo
    }
  )
  expect_identical(chamou_dry, 1L)
  expect_identical(chamou_query, 1L)
  expect_identical(res_padrao$vinculos_ativos, 99L)
  expect_identical(res_padrao$vinculos_ativos_clt, 70L)
  expect_identical(readRDS(cache_tmp)$vinculos_ativos, 99L)

  res_cache <- baixar_resumo_rais_bigquery(
    billing_id = "seuprojeto",
    usar_cache = TRUE,
    cache_path = cache_tmp,
    dry_run_fn = function(sql, billing) stop("não deveria consultar dry_run com cache"),
    query_fn = function(sql, billing, max_bytes) stop("não deveria consultar query com cache")
  )
  expect_identical(res_cache$vinculos_ativos, 99L)
  expect_identical(res_cache$vinculos_ativos_clt, 70L)
})

municipios_mock <- data.frame(
  code_muni = c(1200401L, 2605459L, 2927408L, 3550308L, 5101837L),
  name_muni = c("Rio Branco", "Fernando de Noronha", "Salvador", "São Paulo", "Boa Esperança do Norte"),
  abbrev_state = c("AC", "PE", "BA", "SP", "MT"),
  code_state = c(12L, 26L, 29L, 35L, 51L),
  stringsAsFactors = FALSE
)

brutos_mock <- data.frame(
  ano = c(2008L, 2009L, 2009L, 2009L, 2009L, 2009L, 2010L, 2010L),
  sigla_uf_fonte = c("AC", "AC", "PE", "SP", "MT", NA, "BA", "SP"),
  id_municipio_fonte = c("1200401", "1200401", "260545", "359999", "5101837", "{ñ class}", "2927408", "3550308"),
  vinculos_ativos = c(500, 1200, 350, 42, 0, 15, 8000, 25000),
  vinculos_ativos_clt = c(300, 800, 300, 30, 0, 12, 6500, 21000),
  soma_remuneracao_media = c(750000, 2400000, 875000, 105000, 0, 30000, 16000000, 75000000),
  n_remuneracao_media = c(500, 1200, 350, 42, 0, 10, 8000, 25000),
  stringsAsFactors = FALSE
)

test_that("padronizar_rais_estoque reconcilia 6/7 dígitos no geobr, calcula CLT e remuneração média e preserva 0/NA", {
  res <- padronizar_rais_estoque(brutos_mock, municipios_mock, ano_inicial = 2009L)

  expect_identical(
    names(res),
    c(
      "ano", "code_state", "abbrev_state", "code_muni", "name_muni",
      "vinculos_ativos", "vinculos_ativos_clt", "remuneracao_media"
    )
  )
  expect_type(res$ano, "integer")
  expect_type(res$code_state, "integer")
  expect_type(res$abbrev_state, "character")
  expect_type(res$code_muni, "integer")
  expect_type(res$name_muni, "character")
  expect_type(res$vinculos_ativos, "integer")
  expect_type(res$vinculos_ativos_clt, "integer")
  expect_type(res$remuneracao_media, "double")
  expect_true(all(res$ano >= 2009L))

  fn <- subset(res, code_muni == 2605459L)
  expect_identical(nrow(fn), 1L)
  expect_identical(fn$name_muni, "Fernando de Noronha")
  expect_identical(fn$code_state, 26L)
  expect_identical(fn$vinculos_ativos, 350L)
  expect_identical(fn$vinculos_ativos_clt, 300L)
  expect_equal(fn$remuneracao_media, 2500)

  zero_row <- subset(res, code_muni == 5101837L)
  expect_identical(zero_row$vinculos_ativos, 0L)
  expect_identical(zero_row$vinculos_ativos_clt, 0L)
  expect_true(is.na(zero_row$remuneracao_media))
  expect_identical(zero_row$name_muni, "Boa Esperança do Norte")

  sp_ign <- subset(res, ano == 2009L & code_state == 35L)
  expect_identical(nrow(sp_ign), 1L)
  expect_true(is.na(sp_ign$code_muni))
  expect_true(is.na(sp_ign$name_muni))
  expect_identical(sp_ign$abbrev_state, "SP")
  expect_identical(sp_ign$vinculos_ativos, 42L)
  expect_identical(sp_ign$vinculos_ativos_clt, 30L)
  expect_equal(sp_ign$remuneracao_media, 2500)

  ni_row <- subset(res, code_state == 99L)
  expect_identical(nrow(ni_row), 1L)
  expect_identical(ni_row$abbrev_state, "NI")
  expect_true(is.na(ni_row$code_muni))
  expect_true(is.na(ni_row$name_muni))
  expect_identical(ni_row$vinculos_ativos, 15L)
  expect_identical(ni_row$vinculos_ativos_clt, 12L)
  expect_equal(ni_row$remuneracao_media, 3000)

  expect_true(validar_rais_estoque(res, brutos_mock, municipios_mock, exigir_27_ufs = FALSE))
})

test_that("padronizar_rais_estoque consolida sentinelas preservando média ponderada exata e converte integer64", {
  skip_if_not_installed("bit64")
  brutos_sent <- data.frame(
    ano = c(2009L, 2009L, 2009L, 2009L),
    sigla_uf_fonte = c("SP", "SP", "SP", ""),
    id_municipio_fonte = c("", "0000000", "359999", "9999999"),
    vinculos_ativos = bit64::as.integer64(c(10, 20, 30, 5)),
    vinculos_ativos_clt = bit64::as.integer64(c(8, 15, 25, 4)),
    soma_remuneracao_media = c(10000, 40000, 90000, 0),
    n_remuneracao_media = bit64::as.integer64(c(10, 20, 20, 0)),
    stringsAsFactors = FALSE
  )
  res <- padronizar_rais_estoque(brutos_sent, municipios_mock, ano_inicial = 2009L)

  expect_identical(nrow(res), 2L)
  sp_row <- subset(res, code_state == 35L)
  expect_identical(sp_row$vinculos_ativos, 60L)
  expect_identical(sp_row$vinculos_ativos_clt, 48L)
  expect_equal(sp_row$remuneracao_media, 140000 / 50)

  ni_row <- subset(res, code_state == 99L)
  expect_identical(ni_row$vinculos_ativos, 5L)
  expect_identical(ni_row$vinculos_ativos_clt, 4L)
  expect_true(is.na(ni_row$remuneracao_media))

  expect_true(validar_rais_estoque(res, brutos_sent, municipios_mock, exigir_27_ufs = FALSE))
})

test_that("padronizar_rais_estoque rejeita códigos IBGE inválidos, inexistentes ou incompatíveis com UF", {
  mk <- function(uf, muni) {
    data.frame(
      ano = 2009L, sigla_uf_fonte = uf, id_municipio_fonte = muni,
      vinculos_ativos = 10L, vinculos_ativos_clt = 8L,
      soma_remuneracao_media = 20000, n_remuneracao_media = 10L,
      stringsAsFactors = FALSE
    )
  }
  expect_error(padronizar_rais_estoque(mk("BA", "29274"), municipios_mock), "formato inválido")
  expect_error(padronizar_rais_estoque(mk("BA", "2999991"), municipios_mock), "ausente no geobr")
  expect_error(padronizar_rais_estoque(mk("SP", "2927408"), municipios_mock), "Inconsistência geográfica")
})

test_that("validar_rais_estoque barra duplicatas, negativos, CLT > total, remuneração inválida e erro de reconciliação", {
  res <- padronizar_rais_estoque(brutos_mock, municipios_mock, ano_inicial = 2009L)

  expect_error(
    validar_rais_estoque(rbind(res, res[1, ]), brutos_mock, municipios_mock, exigir_27_ufs = FALSE),
    "duplicad"
  )

  neg <- res
  neg$vinculos_ativos[1] <- -1L
  expect_error(
    validar_rais_estoque(neg, brutos_mock, municipios_mock, exigir_27_ufs = FALSE),
    "negativ"
  )

  neg_clt <- res
  neg_clt$vinculos_ativos_clt[1] <- -1L
  expect_error(
    validar_rais_estoque(neg_clt, brutos_mock, municipios_mock, exigir_27_ufs = FALSE),
    "vinculos_ativos_clt"
  )

  clt_maior <- res
  clt_maior$vinculos_ativos_clt[1] <- clt_maior$vinculos_ativos[1] + 1L
  expect_error(
    validar_rais_estoque(clt_maior, brutos_mock, municipios_mock, exigir_27_ufs = FALSE),
    "celetista.*excede"
  )

  rem_zero <- res
  rem_zero$remuneracao_media[1] <- 0
  expect_error(
    validar_rais_estoque(rem_zero, brutos_mock, municipios_mock, exigir_27_ufs = FALSE),
    "remuneracao_media"
  )

  rem_com_estoque_zero <- res
  idx_z <- which(rem_com_estoque_zero$vinculos_ativos == 0L)[1]
  rem_com_estoque_zero$remuneracao_media[idx_z] <- 1500
  expect_error(
    validar_rais_estoque(rem_com_estoque_zero, brutos_mock, municipios_mock, exigir_27_ufs = FALSE),
    "remuneracao_media"
  )

  rem_divergente <- res
  rem_divergente$remuneracao_media[1] <- rem_divergente$remuneracao_media[1] + 10
  expect_error(
    validar_rais_estoque(rem_divergente, brutos_mock, municipios_mock, exigir_27_ufs = FALSE),
    "remuneracao_media divergem"
  )

  na_val <- res
  na_val$vinculos_ativos[1] <- NA_integer_
  expect_error(
    validar_rais_estoque(na_val, brutos_mock, municipios_mock, exigir_27_ufs = FALSE),
    "ausent"
  )

  buraco_brutos <- data.frame(
    ano = c(2009L, 2011L),
    sigla_uf_fonte = c("AC", "AC"),
    id_municipio_fonte = c("1200401", "1200401"),
    vinculos_ativos = c(100L, 120L),
    vinculos_ativos_clt = c(80L, 90L),
    soma_remuneracao_media = c(200000, 264000),
    n_remuneracao_media = c(100L, 120L),
    stringsAsFactors = FALSE
  )
  buraco_res <- padronizar_rais_estoque(buraco_brutos, municipios_mock, ano_inicial = 2009L)
  expect_error(
    validar_rais_estoque(buraco_res, buraco_brutos, municipios_mock, exigir_27_ufs = FALSE),
    "Anos ausentes"
  )

  expect_error(
    validar_rais_estoque(res, brutos_mock, municipios_mock, exigir_27_ufs = TRUE),
    "UFs ausentes"
  )

  divergente <- res
  divergente$vinculos_ativos[1] <- divergente$vinculos_ativos[1] + 1L
  expect_error(
    validar_rais_estoque(divergente, brutos_mock, municipios_mock, exigir_27_ufs = FALSE),
    "Totais reconciliados"
  )

  divergente_clt <- res
  divergente_clt$vinculos_ativos_clt[1] <- divergente_clt$vinculos_ativos_clt[1] - 1L
  expect_error(
    validar_rais_estoque(divergente_clt, brutos_mock, municipios_mock, exigir_27_ufs = FALSE),
    "Totais reconciliados"
  )

  nome_errado <- res
  nome_errado$name_muni[1] <- "Nome Inventado"
  expect_error(
    validar_rais_estoque(nome_errado, brutos_mock, municipios_mock, exigir_27_ufs = FALSE),
    "geográficos municipais"
  )
})

test_that("preparar_asset escreve Parquet válido com 8 colunas exclusivamente em tempdir()", {
  res <- padronizar_rais_estoque(brutos_mock, municipios_mock, ano_inicial = 2009L)
  caminho <- preparar_asset(res)
  on.exit(unlink(caminho), add = TRUE)

  expect_identical(basename(caminho), "rais_estoque_anual_municipio.parquet")
  expect_identical(
    normalizePath(dirname(caminho), winslash = "/"),
    normalizePath(tempdir(), winslash = "/")
  )
  expect_true(file.exists(caminho))

  lido <- arrow::read_parquet(caminho)
  expect_identical(nrow(lido), nrow(res))
  expect_identical(names(lido), names(res))
  expect_identical(as.integer(lido$vinculos_ativos), as.integer(res$vinculos_ativos))
  expect_identical(as.integer(lido$vinculos_ativos_clt), as.integer(res$vinculos_ativos_clt))
  expect_equal(as.double(lido$remuneracao_media), as.double(res$remuneracao_media))
})

test_that("executar rejeita argumentos inválidos e apaga Parquet temporário em --publicar mesmo sob falha", {
  expect_error(executar(c("--invalido")), "Argumento inválido")

  skip_if_not_installed("bigrquery")
  skip_if_not_installed("piggyback")
  skip_if_not_installed("gh")
  skip_if_not_installed("httr")

  env_orig <- list(
    baixar = baixar_resumo_rais_bigquery,
    geobr = obter_referencia_geobr,
    validar = validar_rais_estoque,
    publicar = publicar_asset
  )
  on.exit({
    assign("baixar_resumo_rais_bigquery", env_orig$baixar, envir = .GlobalEnv)
    assign("obter_referencia_geobr", env_orig$geobr, envir = .GlobalEnv)
    assign("validar_rais_estoque", env_orig$validar, envir = .GlobalEnv)
    assign("publicar_asset", env_orig$publicar, envir = .GlobalEnv)
  }, add = TRUE)

  usar_cache_recebido <- NA
  assign("baixar_resumo_rais_bigquery", function(usar_cache = FALSE, ...) {
    usar_cache_recebido <<- usar_cache
    brutos_mock
  }, envir = .GlobalEnv)
  assign("obter_referencia_geobr", function() municipios_mock, envir = .GlobalEnv)
  assign("validar_rais_estoque", function(dados_finais, dados_brutos, municipios_geobr, ...) {
    env_orig$validar(dados_finais, dados_brutos, municipios_geobr, exigir_27_ufs = FALSE)
  }, envir = .GlobalEnv)
  assign("publicar_asset", function(arquivo) stop("falha simulada de upload"), envir = .GlobalEnv)

  destino <- file.path(tempdir(), asset_nome)
  unlink(destino)

  expect_error(executar(c("--publicar")), "falha simulada de upload")
  expect_false(usar_cache_recebido)
  expect_false(file.exists(destino))

  arq_local <- executar(c("--usar-cache"))
  on.exit(unlink(arq_local), add = TRUE)
  expect_true(usar_cache_recebido)
  expect_true(file.exists(arq_local))
})

test_that("regressão da auditoria real: zeros, ausências sem preenchimento, NI, CLT e remuneração média", {
  municipios_audit <- data.frame(
    code_muni = c(1303601L, 2106359L, 2111672L, 2204550L, 2605459L, 5101837L),
    name_muni = c(
      "Santa Isabel do Rio Negro", "Marajá do Sena", "São Roberto",
      "Guaribas", "Fernando de Noronha", "Boa Esperança do Norte"
    ),
    abbrev_state = c("AM", "MA", "MA", "PI", "PE", "MT"),
    code_state = c(13L, 21L, 21L, 22L, 26L, 51L),
    stringsAsFactors = FALSE
  )

  # Espelha achados reais:
  # - São Roberto (2111672) ausente em 2009 e presente a partir de 2010
  # - Guaribas (2204550) com 0 em 2010 e Marajá do Sena (2106359) com 0 em 2011 (remuneracao_media = NA)
  # - Santa Isabel do Rio Negro (1303601): queda transitória no total (1291 -> 29) com CLT estável (30 -> 24)
  # - Fernando de Noronha (2605459), Boa Esperança do Norte (5101837) e NI (99/"NI", 3066 ativos)
  brutos_audit <- data.frame(
    ano = c(2009L, 2009L, 2009L, 2010L, 2010L, 2010L, 2010L, 2011L, 2011L, 2011L, 2011L),
    sigla_uf_fonte = c("AM", "PE", "PI", "AM", "MA", "PI", "PE", "MA", "PE", "MT", NA),
    id_municipio_fonte = c(
      "1303601", "2605459", "2204550",
      "1303601", "2111672", "2204550", "2605459",
      "2106359", "2605459", "5101837", "999999"
    ),
    vinculos_ativos = c(1291L, 1025L, 10L, 29L, 180L, 0L, 1049L, 0L, 1102L, 143L, 3066L),
    vinculos_ativos_clt = c(30L, 800L, 10L, 24L, 15L, 0L, 820L, 0L, 860L, 120L, 2900L),
    soma_remuneracao_media = c(
      3227500, 2050000, 12000,
      72500, 270000, 0, 2202900,
      0, 2424400, 429000, 9198000
    ),
    n_remuneracao_media = c(1291L, 1025L, 10L, 29L, 180L, 0L, 1049L, 0L, 1102L, 143L, 3066L),
    stringsAsFactors = FALSE
  )

  res <- padronizar_rais_estoque(brutos_audit, municipios_audit, ano_inicial = 2009L)

  expect_identical(nrow(res), 11L)
  expect_identical(nrow(subset(res, ano == 2009L & code_muni == 2111672L)), 0L)
  expect_identical(subset(res, ano == 2010L & code_muni == 2204550L)$vinculos_ativos, 0L)
  expect_true(is.na(subset(res, ano == 2010L & code_muni == 2204550L)$remuneracao_media))
  expect_identical(subset(res, ano == 2011L & code_muni == 2106359L)$vinculos_ativos, 0L)
  expect_identical(subset(res, ano == 2010L & code_muni == 1303601L)$vinculos_ativos_clt, 24L)
  expect_equal(subset(res, ano == 2010L & code_muni == 1303601L)$remuneracao_media, 2500)
  expect_identical(subset(res, ano == 2011L & code_muni == 5101837L)$vinculos_ativos, 143L)
  expect_identical(subset(res, ano == 2011L & code_state == 99L)$abbrev_state, "NI")
  expect_identical(subset(res, ano == 2011L & code_state == 99L)$vinculos_ativos_clt, 2900L)
  expect_true(is.na(subset(res, ano == 2011L & code_state == 99L)$code_muni))
  expect_true(validar_rais_estoque(res, brutos_audit, municipios_audit, exigir_27_ufs = FALSE))
})

test_that("remuneração média retorna NA quando município tem vínculos ativos mas nenhum com remuneração > 0", {
  brutos_sem_rem <- data.frame(
    ano = 2009L,
    sigla_uf_fonte = "AC",
    id_municipio_fonte = "1200401",
    vinculos_ativos = 12L,
    vinculos_ativos_clt = 4L,
    soma_remuneracao_media = 0,
    n_remuneracao_media = 0L,
    stringsAsFactors = FALSE
  )
  res <- padronizar_rais_estoque(brutos_sem_rem, municipios_mock, ano_inicial = 2009L)
  expect_identical(res$vinculos_ativos, 12L)
  expect_identical(res$vinculos_ativos_clt, 4L)
  expect_true(is.na(res$remuneracao_media))
  expect_true(validar_rais_estoque(res, brutos_sem_rem, municipios_mock, exigir_27_ufs = FALSE))

  # Espelha os 59 casos reais com vínculos ativos estatutários mas vinculos_ativos_clt == 0
  brutos_so_estat <- data.frame(
    ano = 2014L,
    sigla_uf_fonte = "AC",
    id_municipio_fonte = "1200401",
    vinculos_ativos = 167L,
    vinculos_ativos_clt = 0L,
    soma_remuneracao_media = 250500,
    n_remuneracao_media = 167L,
    stringsAsFactors = FALSE
  )
  res_estat <- padronizar_rais_estoque(brutos_so_estat, municipios_mock, ano_inicial = 2009L)
  expect_identical(res_estat$vinculos_ativos, 167L)
  expect_identical(res_estat$vinculos_ativos_clt, 0L)
  expect_equal(res_estat$remuneracao_media, 1500)
  expect_true(validar_rais_estoque(res_estat, brutos_so_estat, municipios_mock, exigir_27_ufs = FALSE))
})
