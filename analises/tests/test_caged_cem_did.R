# Testes unitários e de identificação sintética para analises/caged_cem_did.R
# Executar da raiz do repositório:
#   Rscript analises/tests/test_caged_cem_did.R

library(testthat)

localizar_script_analise <- function() {
  candidatos <- c(
    file.path("analises", "caged_cem_did.R"),
    file.path("..", "caged_cem_did.R")
  )
  encontrado <- candidatos[file.exists(candidatos)]
  if (length(encontrado) == 0L) {
    stop("Nao foi possivel localizar analises/caged_cem_did.R.", call. = FALSE)
  }
  encontrado[1]
}

source(localizar_script_analise(), encoding = "UTF-8")

# ------------------------------------------------------------------------------
# Helpers sintéticos (100% offline, sem acesso à rede)
# ------------------------------------------------------------------------------

criar_geobr_ficticio <- function(n_munis = 60L) {
  ufs <- data.frame(
    code_state = c(31L, 35L, 41L, 23L, 17L, 22L, 26L),
    abbrev_state = c("MG", "SP", "PR", "CE", "TO", "PI", "PE"),
    stringsAsFactors = FALSE
  )
  codigos_base <- c(3554300L, 3553658L, 3504602L, 1721000L, 2211001L, 3546108L, 2605459L)
  extras <- 3100001L + seq_len(max(0L, n_munis - length(codigos_base)))
  codigos <- c(codigos_base, extras)[seq_len(n_munis)]
  nomes <- c(
    "Teodoro Sampaio",
    "Taquaral",
    "Bady Bassitt",
    "Palmas",
    "Teresina",
    "Santa Clara d'Oeste",
    "Fernando de Noronha",
    paste0("Municipio_", seq_len(max(0L, n_munis - length(codigos_base))))
  )[seq_len(n_munis)]

  tibble::tibble(
    code_muni = as.integer(codigos),
    name_muni = nomes,
    code_state = as.integer(codigos %/% 100000L)
  ) |>
    dplyr::left_join(ufs, by = "code_state")
}

# ------------------------------------------------------------------------------
# 1. Limpeza e travas da base de Tarifa Zero
# ------------------------------------------------------------------------------

test_that("padronizar_tarifa_zero corrige Teodoro Sampaio, reconcilia geobr e trava erros", {
  geo <- criar_geobr_ficticio(10L)

  vig <- tibble::tibble(
    Cidades = c("Teodoro Sampaio", "Taquaral", "Baddy Bassitt"),
    Estado = c("SP", "SP", "SP"),
    Ano_inicio = c(2025, 2025, 2025),
    `Codigo IBGE` = c(3553658, 3553658, 3504602),
    Tipo = c("Ônibus", "Ônibus", "Ônibus")
  )
  enc <- tibble::tibble(
    Cidades = "Palmas",
    Estado = "TO",
    Ano_inicio = 2023,
    Ano_fim = 2023,
    `Codigo IBGE` = 1721000
  )

  res <- padronizar_tarifa_zero(vig, enc, geo)
  expect_equal(res$auditoria$n_codigos_corrigidos, 1L)
  expect_equal(
    res$vigentes$code_muni[res$vigentes$name_muni == "Teodoro Sampaio"],
    3554300L
  )
  expect_true("Bady Bassitt" %in% res$vigentes$name_muni)
  expect_equal(nrow(res$encerradas), 1L)

  # Trava contra duplicata nao mapeada
  vig_dup <- dplyr::bind_rows(
    vig,
    tibble::tibble(
      Cidades = "Taquaral",
      Estado = "SP",
      Ano_inicio = 2024,
      `Codigo IBGE` = 3553658,
      Tipo = "Ônibus"
    )
  )
  expect_error(padronizar_tarifa_zero(vig_dup, enc, geo), "duplicados")

  # Trava contra codigo ausente no geobr
  vig_invalido <- vig
  vig_invalido$`Codigo IBGE`[3] <- 9999999
  expect_error(padronizar_tarifa_zero(vig_invalido, enc, geo), "ausentes no geobr")

  # Trava contra sobreposicao vigentes x encerradas
  enc_sobrep <- dplyr::bind_rows(
    enc,
    tibble::tibble(
      Cidades = "Bady Bassitt",
      Estado = "SP",
      Ano_inicio = 2025,
      Ano_fim = 2025,
      `Codigo IBGE` = 3504602
    )
  )
  expect_error(padronizar_tarifa_zero(vig, enc_sobrep, geo), "simultaneamente")
})

# ------------------------------------------------------------------------------
# 2. Covariáveis, painel CAGED/RAIS, NA != 0 e quedas transitórias
# ------------------------------------------------------------------------------

test_that("preparar_covariaveis_baseline trata PIB negativo como NA sem gerar NaN/Inf", {
  geo <- criar_geobr_ficticio(6L)
  pib <- tidyr::expand_grid(code_muni = geo$code_muni, ano = 2017:2019) |>
    dplyr::mutate(
      pib_pc = ifelse(code_muni == geo$code_muni[1], -500, 20000),
      pib = pib_pc * 10
    )
  firjan <- tidyr::expand_grid(
    code_muni = geo$code_muni,
    ano = 2017:2019,
    indicador = c("autonomia", "investimento"),
    tipo = "indice"
  ) |>
    dplyr::mutate(valor = 0.5)

  covs <- preparar_covariaveis_baseline(pib, firjan, geo, anos_base = 2017:2019)
  expect_true(is.na(covs$log_pib_pc[covs$code_muni == geo$code_muni[1]]))
  expect_false(any(is.infinite(covs$log_pib_pc), na.rm = TRUE))
})

test_that("montar_painel_caged_rais exclui encerradas/ja-tratados, mantem 2026 como g=0 e preserva NA!=0", {
  geo <- criar_geobr_ficticio(10L)
  tz_limpo <- list(
    vigentes = tibble::tibble(
      code_muni = c(geo$code_muni[1], geo$code_muni[2], geo$code_muni[3], geo$code_muni[5]),
      name_muni = geo$name_muni[c(1, 2, 3, 5)],
      code_state = geo$code_state[c(1, 2, 3, 5)],
      abbrev_state = geo$abbrev_state[c(1, 2, 3, 5)],
      ano_inicio = c(2023L, 2019L, 2026L, 2025L),
      tipo = c("Ônibus", "Ônibus", "Ônibus", "Metrô/VLT"),
      codigo_corrigido = FALSE
    ),
    encerradas = tibble::tibble(
      code_muni = geo$code_muni[4],
      name_muni = geo$name_muni[4],
      code_state = geo$code_state[4],
      abbrev_state = geo$abbrev_state[4],
      ano_inicio = 2023L,
      ano_fim = 2023L
    )
  )

  covs <- geo |>
    dplyr::mutate(
      regiao = "Sudeste",
      pib_pc_base = 25000,
      pop_base = 30000,
      log_pib_pc = log(25000),
      log_pop = log(30000),
      autonomia = 0.6,
      investimento = 0.4
    )

  caged <- tidyr::expand_grid(code_muni = geo$code_muni, ano = 2020:2025, mes = 1:2) |>
    dplyr::mutate(
      serie = "novo",
      admissoes = 100L,
      desligamentos = 80L,
      saldo = 20L
    )

  # Municipio 6 tem vinculos_ativos_clt = 0 em 2021 -> deve sair do painel balanceado (NA, nunca Inf/0)
  rais <- tidyr::expand_grid(code_muni = geo$code_muni, ano = 2019:2024) |>
    dplyr::mutate(
      vinculos_ativos = 2000L,
      vinculos_ativos_clt = ifelse(code_muni == geo$code_muni[6] & ano == 2021L, 0L, 1000L)
    )

  res <- montar_painel_caged_rais(caged, rais, covs, tz_limpo, anos_painel = 2020:2025)
  p <- res$painel

  expect_false(geo$code_muni[4] %in% p$code_muni) # encerrada excluida
  expect_false(geo$code_muni[2] %in% p$code_muni) # ja tratado 2019 excluido
  expect_false(geo$code_muni[6] %in% p$code_muni) # clt_tm1 == 0 excluido do balanceado
  expect_equal(unique(p$g_trat[p$code_muni == geo$code_muni[3]]), 0L) # 2026 como g = 0
  expect_equal(unique(p$g_trat[p$code_muni == geo$code_muni[1]]), 2023L)
  # Soma 2 meses: saldo = 40, clt_tm1 = 1000 -> taxa_saldo = 4.0%
  expect_equal(unique(p$taxa_saldo), 4.0)

  # Filtro de tipo exclui Teresina (Metro/VLT)
  res_sem_vlt <- montar_painel_caged_rais(
    caged, rais, covs, tz_limpo,
    anos_painel = 2020:2025,
    excluir_tipos = "Metrô/VLT"
  )
  expect_false(geo$code_muni[5] %in% res_sem_vlt$painel$code_muni)
})

test_that("identificar_quedas_transitorias_rais detecta queda >50% com retorno >=75%", {
  rais_sint <- tibble::tibble(
    code_muni = rep(c(3100001L, 3100002L), each = 4L),
    ano = rep(2019:2022, 2L),
    vinculos_ativos_clt = c(
      500L, 100L, 450L, 480L, # queda 80% em 2020 e retorno 90% em 2021 -> episodio
      500L, 450L, 440L, 460L  # estavel -> sem episodio
    )
  )
  q <- identificar_quedas_transitorias_rais(rais_sint, anos_avaliados = 2020:2021)
  expect_equal(q$municipios_afetados, 3100001L)
  expect_equal(q$episodios$ano, 2020L)
})

# ------------------------------------------------------------------------------
# 3. Matching (CEM/PSM) + Callaway & Sant'Anna end-to-end em painel sintético
# ------------------------------------------------------------------------------

test_that("CEM + did::att_gt recupera efeito causal verdadeiro e pre-tendencia nula", {
  skip_if_not_installed("MatchIt")
  skip_if_not_installed("cobalt")
  skip_if_not_installed("did")

  set.seed(42)
  n_munis <- 320L
  geo <- criar_geobr_ficticio(n_munis)

  # Gera selecao nas 3 covariaveis (tratados mais ricos e mais autonomos)
  muni_df <- geo |>
    dplyr::mutate(
      regiao = "Sudeste",
      log_pib_pc = stats::rnorm(n_munis, mean = 10, sd = 0.5),
      autonomia = stats::plogis(stats::rnorm(n_munis, mean = 0, sd = 1)),
      investimento = stats::plogis(stats::rnorm(n_munis, mean = 0, sd = 0.8)),
      pib_pc_base = exp(log_pib_pc),
      pop_base = 20000,
      log_pop = log(20000)
    )

  prob_trat <- stats::plogis(-2.2 + 1.2 * (muni_df$log_pib_pc - 10) + 1.5 * (muni_df$autonomia - 0.5))
  eh_trat <- stats::rbinom(n_munis, 1L, prob_trat)
  coortes <- ifelse(eh_trat == 1L, sample(c(2022L, 2024L), n_munis, replace = TRUE), 0L)

  muni_df <- muni_df |>
    dplyr::mutate(
      g_trat = coortes,
      tratado = as.integer(g_trat > 0L),
      fe_muni = stats::rnorm(n_munis, 0, 1.5)
    )

  # Efeito causal verdadeiro = +5.0 p.p. em todos os anos pos-tratamento (t >= g)
  painel_sint <- tidyr::expand_grid(code_muni = muni_df$code_muni, ano = 2020:2025) |>
    dplyr::left_join(muni_df, by = "code_muni") |>
    dplyr::mutate(
      fe_ano = (ano - 2020) * 0.4,
      efeito = ifelse(g_trat > 0L & ano >= g_trat, 5.0, 0.0),
      taxa_saldo = 2.0 + fe_muni + fe_ano + 0.5 * log_pib_pc + 1.0 * autonomia + efeito + stats::rnorm(dplyr::n(), 0, 0.4)
    )

  res_cem <- executar_matching_cem(painel_sint, k_quantis = 4L, seed = 42L)
  expect_true(res_cem$balanceamento$l1_ajustado <= res_cem$balanceamento$l1_bruto)
  expect_lt(res_cem$balanceamento$l1_ajustado, 1e-6)
  expect_true(all(res_cem$painel$peso_matching > 0))
  expect_true(all(abs(res_cem$painel$peso_matching[res_cem$painel$tratado == 1L] - 1) < 1e-8))

  res_psm <- executar_matching_psm(painel_sint, caliper = 0.2, ratio = 1L, seed = 42L)
  expect_gt(res_psm$balanceamento$n_trat_retidos, 10L)

  est <- estimar_did_cs(
    painel_est = res_cem$painel,
    yname = "taxa_saldo",
    xformla = ~ log_pib_pc + autonomia + investimento,
    control_group = "nevertreated",
    weightsname = "peso_matching",
    est_method = "dr",
    base_period = "universal",
    biters = 200L,
    seed = 42L
  )

  tabs <- extrair_tabelas_coeficientes(est, "CEM sint", "taxa_saldo")
  expect_true(all(c("att_simples", "ep_simples", "p_pretrend_wald") %in% names(tabs$resumo)))
  expect_equal(tabs$resumo$att_simples, 5.0, tolerance = 0.4)

  # Pre-tendencias (e < -1) devem ser estatisticamente compativeis com zero
  pre <- tabs$dinamico |>
    dplyr::filter(termo < -1L)
  expect_true(all(abs(pre$att) < 0.5))
  expect_false(any(pre$sig_95))

  # Formatacao via modelsummary
  skip_if_not_installed("modelsummary")
  skip_if_not_installed("kableExtra")
  ms_obj <- criar_modelo_modelsummary(
    list(est = est, tabs = tabs),
    matching_rotulo = "CEM (q4)",
    controle_rotulo = "nevertreated",
    incluir_event_study = TRUE
  )
  expect_s3_class(ms_obj, "modelsummary_list")
  expect_true(all(c("ATT Simples", "ATT Dinâmico (Pós)") %in% ms_obj$tidy$term))
  tab_md <- renderizar_modelsummary(list("(1) Sintético" = ms_obj))
  expect_true(any(grepl("ATT Simples", as.character(tab_md))))

  # Exportacao LaTeX (booktabs) em tempdir()
  tex_tmp <- file.path(tempdir(), sprintf("test_ms_%s.tex", Sys.getpid()))
  on.exit(unlink(tex_tmp, force = TRUE), add = TRUE)
  exportar_tabela_artigo_modelsummary(
    lista_modelos = list("(1) Sintético" = ms_obj),
    caminho_tex = tex_tmp,
    caminho_png = NULL,
    titulo = "Tabela Sintética"
  )
  linhas_tex <- paste(readLines(tex_tmp, warn = FALSE), collapse = "\n")
  expect_true(grepl("\\\\toprule", linhas_tex))
  expect_true(grepl("\\\\bottomrule", linhas_tex))
  expect_true(grepl("ATT Simples", linhas_tex))
})
