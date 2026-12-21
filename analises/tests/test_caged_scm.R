# Testes unitários e de identificação sintética para analises/caged_scm.R
# Executar da raiz do repositório:
#   Rscript analises/tests/test_caged_scm.R

library(testthat)

localizar_script_analise <- function() {
  candidatos <- c(
    file.path("analises", "caged_scm.R"),
    file.path("..", "caged_scm.R")
  )
  encontrado <- candidatos[file.exists(candidatos)]
  if (length(encontrado) == 0L) {
    stop("Nao foi possivel localizar analises/caged_scm.R.", call. = FALSE)
  }
  encontrado[1]
}

source(localizar_script_analise(), encoding = "UTF-8")

# ------------------------------------------------------------------------------
# Helpers sintéticos (100% offline, sem acesso à rede)
# ------------------------------------------------------------------------------

criar_geobr_ficticio <- function(n_munis = 80L) {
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

criar_painel_sintetico_caged_scm <- function(
  n_trat = 40L,
  n_ctrl = 80L,
  coortes_trat_vec = c(2021L, 2022L, 2023L, 2024L, 2025L),
  tau_verdadeiro = 2.0,
  ruido_sd = 0.08,
  seed = 123L
) {
  set.seed(seed)
  n_tot <- n_trat + n_ctrl
  anos <- 2020:2025
  codigos <- 3100001L + seq_len(n_tot)

  f1 <- stats::rnorm(n_tot, mean = 0, sd = 1)
  f2 <- stats::rnorm(n_tot, mean = 0, sd = 1)
  f1[seq_len(n_trat)] <- stats::runif(n_trat, min = -0.7, max = 0.7)
  f2[seq_len(n_trat)] <- stats::runif(n_trat, min = -0.7, max = 0.7)

  log_pib_pc <- 10 + 0.4 * f1 + stats::rnorm(n_tot, 0, 0.04)
  autonomia <- pmin(pmax(0.5 + 0.12 * f1 + stats::rnorm(n_tot, 0, 0.02), 0.05), 0.95)
  investimento <- pmin(pmax(0.5 + 0.12 * f2 + stats::rnorm(n_tot, 0, 0.02), 0.05), 0.95)
  pop_base <- rep(25000, n_tot)
  clt_base <- rep(5000, n_tot)

  coortes_trat <- rep(as.integer(coortes_trat_vec), length.out = n_trat)
  g_vec <- c(coortes_trat, rep(0L, n_ctrl))
  trat_vec <- c(rep(1L, n_trat), rep(0L, n_ctrl))

  tempo_idx <- seq_along(anos) - 1
  lambda_t1 <- 0.35 * tempo_idx + 0.25 * sin(tempo_idx)
  lambda_t2 <- -0.25 * tempo_idx + 0.20 * cos(tempo_idx)
  choque_nacional <- c(-2.0, 3.5, 2.8, 1.9, 2.2, 1.5)

  grid <- expand.grid(idx = seq_len(n_tot), ano = anos) |>
    tibble::as_tibble()

  grid <- grid |>
    dplyr::mutate(
      code_muni = codigos[idx],
      name_muni = paste0("Muni_", idx),
      code_state = 31L,
      abbrev_state = "MG",
      regiao = "Sudeste",
      tratado = trat_vec[idx],
      g_trat = g_vec[idx],
      tratado_ativo = as.integer(tratado == 1L & ano >= g_trat),
      t_pos = match(ano, anos),
      log_pib_pc = log_pib_pc[idx],
      pib_pc_base = exp(log_pib_pc),
      autonomia = autonomia[idx],
      investimento = investimento[idx],
      pop_base = pop_base[idx],
      log_pop = log(pop_base),
      log_clt_base = log(clt_base[idx]),
      taxa_saldo = 1.0 +
        0.8 * f1[idx] +
        0.5 * f2[idx] +
        choque_nacional[t_pos] +
        f1[idx] * lambda_t1[t_pos] +
        f2[idx] * lambda_t2[t_pos] +
        tau_verdadeiro * tratado_ativo +
        stats::rnorm(dplyr::n(), 0, ruido_sd),
      taxa_admissoes = 25 + taxa_saldo,
      taxa_desligamentos = 25,
      taxa_saldo_fixo = taxa_saldo,
      log_admissoes = log(pmax(100 + 10 * taxa_admissoes, 1)),
      log_desligamentos = log(350)
    )

  anos_pre_comuns <- anos[anos < min(coortes_trat_vec)]
  pre_mean <- grid |>
    dplyr::filter(ano %in% anos_pre_comuns) |>
    dplyr::group_by(code_muni) |>
    dplyr::summarise(taxa_saldo_pre = mean(taxa_saldo), .groups = "drop")

  grid |>
    dplyr::left_join(pre_mean, by = "code_muni") |>
    dplyr::select(-idx, -t_pos) |>
    dplyr::arrange(code_muni, ano)
}

# ------------------------------------------------------------------------------
# 1. Padronização da Tarifa Zero e travas de integridade
# ------------------------------------------------------------------------------

test_that("padronizar_tarifa_zero corrige Teodoro Sampaio, valida geobr e trava sobreposicao com encerradas", {
  geo <- criar_geobr_ficticio(12L)

  vig <- tibble::tibble(
    Cidades = c("Teodoro Sampaio", "Taquaral", "Baddy Bassitt"),
    Estado = c("SP", "SP", "SP"),
    Ano_inicio = c(2025, 2025, 2023),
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
  expect_equal(res$encerradas$code_muni, 1721000L)

  enc_sobrep <- dplyr::bind_rows(
    enc,
    tibble::tibble(
      Cidades = "Bady Bassitt",
      Estado = "SP",
      Ano_inicio = 2023,
      Ano_fim = 2024,
      `Codigo IBGE` = 3504602
    )
  )
  expect_error(padronizar_tarifa_zero(vig, enc_sobrep, geo), "simultaneamente")

  vig_bad <- vig
  vig_bad$`Codigo IBGE`[3] <- 9999999
  expect_error(padronizar_tarifa_zero(vig_bad, enc, geo), "ausentes no geobr")

  vig_uf <- vig
  vig_uf$Estado[3] <- "MG"
  expect_error(padronizar_tarifa_zero(vig_uf, enc, geo), "Divergencia entre UF")
})

# ------------------------------------------------------------------------------
# 2. Montagem do painel CAGED + RAIS, quebra de série, NA != 0 e quedas RAIS
# ------------------------------------------------------------------------------

test_that("montar_painel_caged_scm respeita quebra de serie, exclui encerradas/2026, preserva NA != 0 e detecta quedas RAIS", {
  geo <- criar_geobr_ficticio(16L)
  anos <- 2020:2025

  caged <- expand.grid(code_muni = geo$code_muni, ano = anos, mes = c(1L, 6L)) |>
    tibble::as_tibble() |>
    dplyr::mutate(
      serie = "novo",
      admissoes = 60L,
      desligamentos = 50L,
      saldo = 10L
    )

  rais <- expand.grid(code_muni = geo$code_muni, ano = 2019:2024) |>
    tibble::as_tibble() |>
    dplyr::mutate(vinculos_ativos_clt = 1000L)
  # Estoque CLT zero persistente em um controle -> deve gerar NA e excluir do balanceado
  rais$vinculos_ativos_clt[rais$code_muni == geo$code_muni[16] & rais$ano >= 2021L] <- 0L
  # Queda transitoria > 50% com retorno >= 75% em 2021
  rais$vinculos_ativos_clt[rais$code_muni == geo$code_muni[13] & rais$ano == 2021L] <- 300L

  quedas <- identificar_quedas_transitorias_rais(rais, anos_avaliados = 2019:2024)
  expect_equal(quedas$municipios_afetados, geo$code_muni[13])

  pib <- expand.grid(code_muni = geo$code_muni, ano = 2017:2019) |>
    tibble::as_tibble() |>
    dplyr::mutate(pib = 100000, pib_pc = 25000)
  pib$pib_pc[pib$code_muni == geo$code_muni[15]] <- -1200

  firjan <- expand.grid(
    code_muni = geo$code_muni,
    ano = 2017:2019,
    indicador = c("autonomia", "investimento")
  ) |>
    tibble::as_tibble() |>
    dplyr::mutate(tipo = "indice", valor = 0.6)
  firjan$valor[firjan$code_muni == geo$code_muni[14]] <- NA_real_

  covs <- preparar_covariaveis_pre(pib, firjan, geo, anos_base = 2017:2019)
  expect_true(is.na(covs$dados$log_pib_pc[covs$dados$code_muni == geo$code_muni[15]]))
  expect_true(is.na(covs$dados$autonomia[covs$dados$code_muni == geo$code_muni[14]]))

  tz_limpo <- list(
    vigentes = tibble::tibble(
      code_muni = c(3554300L, 3553658L, 3504602L, 2211001L),
      name_muni = c("Teodoro Sampaio", "Taquaral", "Bady Bassitt", "Teresina"),
      code_state = c(35L, 35L, 35L, 22L),
      abbrev_state = c("SP", "SP", "SP", "PI"),
      ano_inicio = c(2022L, 2024L, 2019L, 2026L),
      tipo = c("Ônibus", "Ônibus", "Ônibus", "Metrô/VLT"),
      codigo_corrigido = c(TRUE, FALSE, FALSE, FALSE)
    ),
    encerradas = tibble::tibble(
      code_muni = 1721000L,
      name_muni = "Palmas",
      code_state = 17L,
      abbrev_state = "TO",
      ano_inicio = 2023L,
      ano_fim = 2023L
    )
  )

  p <- montar_painel_caged_scm(
    caged = caged,
    rais = rais,
    covs_pre = covs$dados,
    tz_limpo = tz_limpo,
    anos_painel = anos,
    coortes_alvo = 2021:2025,
    serie_esperada = "novo",
    ano_estoque_fixo = 2019L
  )

  cods_finais <- unique(p$painel$code_muni)
  # Encerradas (Palmas), ja-tratado anterior (2019) e pos-janela (2026) fora de tudo
  expect_false(1721000L %in% cods_finais)
  expect_false(3504602L %in% cods_finais)
  expect_false(2211001L %in% cods_finais)
  # NA em Firjan, PIB negativo e CLT = 0 fora sem imputacao
  expect_false(geo$code_muni[14] %in% cods_finais)
  expect_false(geo$code_muni[15] %in% cods_finais)
  expect_false(geo$code_muni[16] %in% cods_finais)
  expect_setequal(unique(p$painel$code_muni[p$painel$tratado == 1L]), c(3554300L, 3553658L))
  # Taxa saldo = (20 / 1000) * 100 = 2.0 p.p.
  expect_equal(p$painel$taxa_saldo[p$painel$code_muni == 3554300L][1], 2.0)

  # Trava contra mistura de series (antigo vs novo)
  caged_mix <- caged
  caged_mix$serie[caged_mix$ano == 2020L] <- "antigo"
  expect_error(
    montar_painel_caged_scm(caged_mix, rais, covs$dados, tz_limpo, anos_painel = anos, coortes_alvo = 2021:2025),
    "Serie CAGED inesperada"
  )

  # Trava contra inconsistencia contabil saldo != admissoes - desligamentos
  caged_bad_saldo <- caged
  caged_bad_saldo$saldo[1] <- 999L
  expect_error(
    montar_painel_caged_scm(caged_bad_saldo, rais, covs$dados, tz_limpo, anos_painel = anos, coortes_alvo = 2021:2025),
    "Inconsistencia contabil"
  )
})

# ------------------------------------------------------------------------------
# 3. Placebo no tempo (-2 anos, 2020-2023): zero vazamento de tratados <= 2023
# ------------------------------------------------------------------------------

test_that("construir_painel_placebo_tempo isola apenas coortes reais 2024-2025 em 2020-2023 sem vazar tratados <=2023", {
  geo <- criar_geobr_ficticio(25L)
  anos <- 2020:2025

  caged <- expand.grid(code_muni = geo$code_muni, ano = anos, mes = 1L) |>
    tibble::as_tibble() |>
    dplyr::mutate(
      serie = "novo",
      admissoes = 100L + (code_muni %% 30L),
      desligamentos = 90L,
      saldo = admissoes - desligamentos
    )
  rais <- expand.grid(code_muni = geo$code_muni, ano = 2019:2024) |>
    tibble::as_tibble() |>
    dplyr::mutate(vinculos_ativos_clt = 1000L + (code_muni %% 50L) * 10L)
  pib <- expand.grid(code_muni = geo$code_muni, ano = 2017:2019) |>
    tibble::as_tibble() |>
    dplyr::mutate(pib = 100000 + (code_muni %% 50) * 1000, pib_pc = 20000 + (code_muni %% 50) * 200)
  firjan <- expand.grid(
    code_muni = geo$code_muni,
    ano = 2017:2019,
    indicador = c("autonomia", "investimento")
  ) |>
    tibble::as_tibble() |>
    dplyr::mutate(tipo = "indice", valor = 0.4 + ((code_muni %% 30) / 100))

  covs <- preparar_covariaveis_pre(pib, firjan, geo, anos_base = 2017:2019)

  tz_limpo <- list(
    vigentes = tibble::tibble(
      code_muni = c(3554300L, 3553658L, 3504602L, 2211001L, 3546108L),
      name_muni = c("Teodoro Sampaio", "Taquaral", "Bady Bassitt", "Teresina", "Santa Clara d'Oeste"),
      code_state = c(35L, 35L, 35L, 22L, 35L),
      abbrev_state = c("SP", "SP", "SP", "PI", "SP"),
      ano_inicio = c(2021L, 2023L, 2024L, 2025L, 2026L),
      tipo = rep("Ônibus", 5L),
      codigo_corrigido = rep(FALSE, 5L)
    ),
    encerradas = tibble::tibble(
      code_muni = 1721000L,
      name_muni = "Palmas",
      code_state = 17L,
      abbrev_state = "TO",
      ano_inicio = 2023L,
      ano_fim = 2023L
    )
  )

  pl <- construir_painel_placebo_tempo(caged, rais, covs$dados, tz_limpo, deslocamento_anos = 2L, k_doadores = 5L)
  p_df <- pl$painel$painel

  # Reais <= 2023 (2021, 2023), 2026 e encerrada (1721000) fora de tudo
  expect_false(3554300L %in% p_df$code_muni)
  expect_false(3553658L %in% p_df$code_muni)
  expect_false(3546108L %in% p_df$code_muni)
  expect_false(1721000L %in% p_df$code_muni)
  # Apenas reais 2024-2025 viram placebo 2022-2023
  trat_pl <- p_df |> dplyr::filter(tratado == 1L) |> dplyr::distinct(code_muni, g_trat)
  expect_setequal(trat_pl$code_muni, c(3504602L, 2211001L))
  expect_setequal(trat_pl$g_trat, c(2022L, 2023L))
  expect_equal(range(p_df$ano), c(2020L, 2023L))
})

# ------------------------------------------------------------------------------
# 4. Identificação sintética: SCM Clássico Empilhado (osqp)
# ------------------------------------------------------------------------------

test_that("SCM classico empilhado respeita simplex e recupera ATT verdadeiro (+2.0 p.p.) e efeito nulo (0.0 p.p.)", {
  skip_if_not_installed("osqp")

  painel_pos <- criar_painel_sintetico_caged_scm(
    n_trat = 20L, n_ctrl = 60L, tau_verdadeiro = 2.0, ruido_sd = 0.08, seed = 42L
  )
  mahal_pos <- selecionar_doadores_mahalanobis(painel_pos, k_doadores = 25L)

  prep <- preparar_matrizes_painel(painel_pos, "taxa_saldo")
  cod1 <- as.character(painel_pos$code_muni[painel_pos$tratado == 1L & painel_pos$g_trat == 2023L][1])
  d1 <- as.character(mahal_pos$mapa_doadores[[cod1]])
  sol1 <- resolver_scm_unidade(
    y_trat_all = prep$Y_mat[, cod1],
    Y_ctrl_all = prep$Y_mat[, d1, drop = FALSE],
    idx_pre = which(prep$anos < 2023L)
  )
  expect_equal(sum(sol1$pesos), 1, tolerance = 1e-6)
  expect_gte(min(sol1$pesos), 0)

  est_pos <- estimar_scm_empilhado(
    painel = painel_pos,
    mapa_doadores = mahal_pos$mapa_doadores,
    desfecho = "taxa_saldo",
    covs = COVS_MODELO,
    e_min = -5L,
    e_max = 4L,
    n_placebos_espaco = 20L,
    k_placebo = 25L,
    seed = 42L
  )
  expect_lt(abs(est_pos$resumo$att_medio - 2.0), 0.35)
  expect_true(est_pos$resumo$sig_95)
  expect_equal(est_pos$placebo_espaco$n_placebos, 20L)

  painel_zero <- criar_painel_sintetico_caged_scm(
    n_trat = 20L, n_ctrl = 60L, tau_verdadeiro = 0.0, ruido_sd = 0.08, seed = 99L
  )
  mahal_zero <- selecionar_doadores_mahalanobis(painel_zero, k_doadores = 25L)
  est_zero <- estimar_scm_empilhado(
    painel = painel_zero,
    mapa_doadores = mahal_zero$mapa_doadores,
    desfecho = "taxa_saldo",
    covs = COVS_MODELO,
    e_min = -5L,
    e_max = 4L,
    n_placebos_espaco = 0L,
    seed = 99L
  )
  expect_lt(abs(est_zero$resumo$att_medio), 0.35)

  est_corte <- estimar_scm_empilhado(
    painel = painel_pos,
    mapa_doadores = mahal_pos$mapa_doadores,
    desfecho = "taxa_saldo",
    covs = COVS_MODELO,
    e_min = -5L,
    e_max = 4L,
    corte_rmspe_mult = 1.2,
    n_placebos_espaco = 0L,
    seed = 42L
  )
  expect_lte(est_corte$resumo$n_tratados, est_pos$resumo$n_tratados)
  expect_gt(est_corte$resumo$n_tratados, 0L)
})

# ------------------------------------------------------------------------------
# 5. Identificação sintética: augsynth::multisynth (FE=FALSE e FE=TRUE) + LaTeX + cidades
# ------------------------------------------------------------------------------

test_that("augsynth::multisynth recupera ATT verdadeiro em 2021-2025 (FE=F) e 2022-2025 (FE=T) e exporta LaTeX e PNGs", {
  skip_if_not_installed("augsynth")

  # Painel 2021-2025 (FE = FALSE, igual ao principal do CAGED)
  painel_pos <- criar_painel_sintetico_caged_scm(
    n_trat = 40L, n_ctrl = 80L,
    coortes_trat_vec = 2021:2025,
    tau_verdadeiro = 2.0, ruido_sd = 0.08, seed = 42L
  )
  mahal_pos <- selecionar_doadores_mahalanobis(painel_pos, k_doadores = 30L)

  est_ms <- estimar_multisynth_scm(
    painel_uniao = mahal_pos$painel_uniao,
    desfecho = "taxa_saldo",
    covs = COVS_MODELO,
    n_leads = 5L,
    n_lags = 5L,
    fixedeff = FALSE,
    time_cohort = TRUE,
    inf_type = "bootstrap",
    n_boot = 200L,
    seed = 42L
  )
  expect_lt(abs(est_ms$resumo$att_medio - 2.0), 0.35)
  expect_true(est_ms$resumo$sig_95)
  expect_equal(est_ms$dinamico$e, -5:4)
  expect_equal(nrow(est_ms$coortes), 5L)

  # Cenario placebo nulo (tau = 0)
  painel_zero <- criar_painel_sintetico_caged_scm(
    n_trat = 40L, n_ctrl = 80L,
    coortes_trat_vec = 2021:2025,
    tau_verdadeiro = 0.0, ruido_sd = 0.08, seed = 99L
  )
  mahal_zero <- selecionar_doadores_mahalanobis(painel_zero, k_doadores = 30L)
  est_ms_zero <- estimar_multisynth_scm(
    painel_uniao = mahal_zero$painel_uniao,
    desfecho = "taxa_saldo",
    covs = COVS_MODELO,
    n_leads = 5L,
    n_lags = 5L,
    fixedeff = FALSE,
    time_cohort = TRUE,
    inf_type = "bootstrap",
    n_boot = 200L,
    seed = 99L
  )
  expect_lt(abs(est_ms_zero$resumo$att_medio), 0.35)
  expect_false(est_ms_zero$resumo$sig_95)

  # Painel 2022-2025 (FE = TRUE, T_pre >= 2)
  painel_2225 <- criar_painel_sintetico_caged_scm(
    n_trat = 32L, n_ctrl = 80L,
    coortes_trat_vec = 2022:2025,
    tau_verdadeiro = 2.0, ruido_sd = 0.08, seed = 42L
  )
  mahal_2225 <- selecionar_doadores_mahalanobis(painel_2225, k_doadores = 30L)
  est_ms_fe <- estimar_multisynth_scm(
    painel_uniao = mahal_2225$painel_uniao,
    desfecho = "taxa_saldo",
    covs = COVS_MODELO,
    n_leads = 4L,
    n_lags = 5L,
    fixedeff = TRUE,
    time_cohort = TRUE,
    inf_type = "bootstrap",
    n_boot = 200L,
    seed = 42L
  )
  expect_lt(abs(est_ms_fe$resumo$att_medio - 2.0), 0.35)
  expect_true(est_ms_fe$resumo$sig_95)

  # Exportacao LaTeX (booktabs com '%' escapado) e graficos cidades/ em tempdir
  est_scm <- estimar_scm_empilhado(
    painel = painel_pos,
    mapa_doadores = mahal_pos$mapa_doadores,
    desfecho = "taxa_saldo",
    covs = COVS_MODELO,
    e_min = -5L,
    e_max = 4L,
    n_placebos_espaco = 10L,
    k_placebo = 20L,
    seed = 42L
  )

  res_fake <- list(
    principal = list(
      multisynth = est_ms,
      scm_empilhado = est_scm,
      admissoes_ms = est_ms,
      admissoes_scm = est_scm,
      desligamentos_ms = est_ms,
      desligamentos_scm = est_scm
    ),
    robustez = list(
      corte_rmspe_scm = est_scm,
      placebo_tempo_ms = est_ms,
      placebo_tempo_scm = est_scm,
      coortes_2225_ms = est_ms_fe,
      coortes_2225_scm = est_scm,
      antigo_1519_ms = est_ms_fe,
      antigo_1519_scm = est_scm,
      fixo19_ms = est_ms,
      fixo19_scm = est_scm,
      log_adm_ms = est_ms,
      log_adm_scm = est_scm,
      log_desl_ms = est_ms,
      log_desl_scm = est_scm,
      k30_ms = est_ms,
      k30_scm = est_scm,
      k100_ms = est_ms,
      k100_scm = est_scm,
      sem_covs_ms = est_ms,
      sem_covs_scm = est_scm,
      nu0_ms = est_ms,
      nu1_ms = est_ms,
      onibus_ms = est_ms,
      onibus_scm = est_scm,
      sem_quedas_ms = est_ms,
      sem_quedas_scm = est_scm
    )
  )

  dir_tmp <- file.path(tempdir(), sprintf("test_caged_scm_%s", Sys.getpid()))
  on.exit(unlink(dir_tmp, recursive = TRUE, force = TRUE), add = TRUE)

  arqs <- exportar_tabelas_latex(res_fake, dir_saida = dir_tmp, dir_fig = NULL)
  tex_paths <- vapply(arqs, `[[`, character(1), "tex")
  expect_equal(length(tex_paths), 4L)
  expect_true(all(file.exists(tex_paths)))
  expect_true(all(file.size(tex_paths) > 200))
  tex_princ <- paste(readLines(tex_paths[["principal"]], encoding = "UTF-8"), collapse = "\n")
  expect_true(grepl("ATT", tex_princ))
  expect_true(grepl("toprule", tex_princ))
  expect_true(grepl("95\\\\%", tex_princ))

  dir_cid <- file.path(dir_tmp, "cidades")
  cat_cid <- exportar_graficos_cidades_scm(est_scm, dir_saida = dir_cid, dpi = 72)
  expect_equal(nrow(cat_cid), est_scm$resumo$n_tratados)
  expect_true(all(file.exists(cat_cid$arquivo_abs)))
})
