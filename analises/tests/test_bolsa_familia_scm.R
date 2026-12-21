# Testes unitários e de identificação sintética para analises/bolsa_familia_scm.R
# Executar da raiz do repositório:
#   Rscript analises/tests/test_bolsa_familia_scm.R

library(testthat)

localizar_script_analise <- function() {
  candidatos <- c(
    file.path("analises", "bolsa_familia_scm.R"),
    file.path("..", "bolsa_familia_scm.R")
  )
  encontrado <- candidatos[file.exists(candidatos)]
  if (length(encontrado) == 0L) {
    stop("Nao foi possivel localizar analises/bolsa_familia_scm.R.", call. = FALSE)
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

criar_painel_sintetico_scm <- function(
  n_trat = 12L,
  n_ctrl = 48L,
  tau_verdadeiro = 0.10,
  ruido_sd = 0.008,
  seed = 123L
) {
  set.seed(seed)
  n_tot <- n_trat + n_ctrl
  anos <- 2013:2025
  codigos <- 3100001L + seq_len(n_tot)

  # Fatores latentes + covariaveis correlacionadas com os fatores
  f1 <- stats::rnorm(n_tot, mean = 0, sd = 1)
  f2 <- stats::rnorm(n_tot, mean = 0, sd = 1)
  # Selecao moderada dos tratados em f1 (garantindo suporte comum dentro do casco convexo)
  f1[seq_len(n_trat)] <- stats::runif(n_trat, min = -0.8, max = 0.8)
  f2[seq_len(n_trat)] <- stats::runif(n_trat, min = -0.8, max = 0.8)

  log_pib_pc <- 10 + 0.4 * f1 + stats::rnorm(n_tot, 0, 0.05)
  autonomia <- pmin(pmax(0.5 + 0.12 * f1 + stats::rnorm(n_tot, 0, 0.02), 0.05), 0.95)
  investimento <- pmin(pmax(0.5 + 0.12 * f2 + stats::rnorm(n_tot, 0, 0.02), 0.05), 0.95)
  pop_base <- rep(25000, n_tot)

  coortes_trat <- rep(c(2021L, 2022L, 2023L, 2024L), length.out = n_trat)
  g_vec <- c(coortes_trat, rep(0L, n_ctrl))
  trat_vec <- c(rep(1L, n_trat), rep(0L, n_ctrl))

  # Cargas temporais comuns + fatores latentes
  tempo_idx <- seq_along(anos) - 1
  lambda_t1 <- 0.03 * tempo_idx + 0.04 * sin(tempo_idx / 2)
  lambda_t2 <- -0.02 * tempo_idx + 0.03 * cos(tempo_idx / 2)
  choque_nacional <- ifelse(anos >= 2022L, 0.25, 0) + 0.02 * tempo_idx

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
      log_familias = 7.0 +
        0.35 * f1[idx] +
        0.25 * f2[idx] +
        choque_nacional[t_pos] +
        f1[idx] * lambda_t1[t_pos] +
        f2[idx] * lambda_t2[t_pos] +
        tau_verdadeiro * tratado_ativo +
        stats::rnorm(dplyr::n(), 0, ruido_sd),
      media_familias = exp(log_familias),
      log_familias_dez = log_familias,
      taxa_familias_mil_hab = (media_familias / pop_base) * 1000
    )

  pre_mean <- grid |>
    dplyr::filter(ano %in% 2013:2019) |>
    dplyr::group_by(code_muni) |>
    dplyr::summarise(
      log_fam_pre = mean(log_familias),
      fam_pre = mean(media_familias),
      .groups = "drop"
    )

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

  # Trava contra sobreposicao vigentes x encerradas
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

  # Trava contra codigo fora do geobr
  vig_bad <- vig
  vig_bad$`Codigo IBGE`[3] <- 9999999
  expect_error(padronizar_tarifa_zero(vig_bad, enc, geo), "ausentes no geobr")

  # Trava contra UF divergente
  vig_uf <- vig
  vig_uf$Estado[3] <- "MG"
  expect_error(padronizar_tarifa_zero(vig_uf, enc, geo), "Divergencia entre UF")
})

# ------------------------------------------------------------------------------
# 2. Agregação anual do Bolsa Família, NA != 0 e exclusão de encerradas
# ------------------------------------------------------------------------------

test_that("agregar_bolsa_familia_anual remove retroativos <2021-11, exige 12 meses/ano e trava duplicatas", {
  anos <- 2020:2022
  base_m1 <- expand.grid(code_muni = 3100001L, ano = anos, mes = 1:12) |>
    tibble::as_tibble() |>
    dplyr::mutate(
      programa = ifelse(ano * 100L + mes < 202111L, "bolsa_familia", "auxilio_brasil"),
      qtd_familias = 1000L
    )
  # Municipio incompleto (faltando jan/2020) — deve sair sem imputar zero
  base_m2 <- base_m1 |>
    dplyr::mutate(code_muni = 3100002L) |>
    dplyr::filter(!(ano == 2020L & mes == 1L))
  # Linha retroativa de auxilio_brasil em 2021-05 (deve ser removida)
  retro <- tibble::tibble(
    code_muni = 3100001L,
    ano = 2021L,
    mes = 5L,
    programa = "auxilio_brasil",
    qtd_familias = 12L
  )
  # Linha sem code_muni (deve ser auditada e removida)
  sem_muni <- tibble::tibble(
    code_muni = NA_integer_,
    ano = 2022L,
    mes = 1L,
    programa = "auxilio_brasil",
    qtd_familias = 50L
  )

  bf <- dplyr::bind_rows(base_m1, base_m2, retro, sem_muni)
  res <- agregar_bolsa_familia_anual(bf, anos_painel = anos)

  expect_equal(res$auditoria$n_sem_muni, 1L)
  expect_equal(res$auditoria$n_retro_auxilio, 1L)
  expect_equal(res$auditoria$n_munis_balanceados, 1L)
  expect_equal(res$auditoria$munis_incompletos, 3100002L)
  expect_equal(unique(res$dados$code_muni), 3100001L)
  expect_equal(res$dados$log_familias, rep(log(1000), 3L))

  # Duplicata real no mesmo programa deve falhar com stop()
  bf_dup <- dplyr::bind_rows(base_m1, base_m1[1, ])
  expect_error(agregar_bolsa_familia_anual(bf_dup, anos_painel = anos), "duplicada")
})

test_that("montar_painel_scm exclui encerradas de tratados e doadores e preserva NA em PIB/Firjan", {
  geo <- criar_geobr_ficticio(15L)
  anos <- 2013:2025

  bf_anual <- expand.grid(code_muni = geo$code_muni, ano = anos) |>
    tibble::as_tibble() |>
    dplyr::mutate(
      n_meses = 12L,
      media_familias = 500,
      familias_dez = 510,
      log_familias = log(500),
      log_familias_dez = log(510)
    )

  pib <- expand.grid(code_muni = geo$code_muni, ano = 2013:2019) |>
    tibble::as_tibble() |>
    dplyr::mutate(pib = 100000, pib_pc = 25000)
  # PIB negativo (como Guamare-RN) em um municipio controle -> deve virar NA, nunca NaN/0
  pib$pib_pc[pib$code_muni == geo$code_muni[15]] <- -1500

  firjan <- expand.grid(
    code_muni = geo$code_muni,
    ano = 2013:2019,
    indicador = c("autonomia", "investimento")
  ) |>
    tibble::as_tibble() |>
    dplyr::mutate(tipo = "indice", valor = 0.6)
  # Firjan NA em todos anos para um municipio -> deve ficar NA e sair na etapa de covariaveis
  firjan$valor[firjan$code_muni == geo$code_muni[14]] <- NA_real_

  covs <- preparar_covariaveis_pre(pib, firjan, bf_anual, geo, anos_base = 2013:2019)
  expect_true(is.na(covs$dados$log_pib_pc[covs$dados$code_muni == geo$code_muni[15]]))
  expect_true(is.na(covs$dados$autonomia[covs$dados$code_muni == geo$code_muni[14]]))

  tz_limpo <- list(
    vigentes = tibble::tibble(
      code_muni = c(3554300L, 3553658L, 3504602L, 2211001L),
      name_muni = c("Teodoro Sampaio", "Taquaral", "Bady Bassitt", "Teresina"),
      code_state = c(35L, 35L, 35L, 22L),
      abbrev_state = c("SP", "SP", "SP", "PI"),
      ano_inicio = c(2022L, 2024L, 2018L, 2026L),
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

  p <- montar_painel_scm(bf_anual, covs$dados, tz_limpo, anos_painel = anos, coortes_alvo = 2021:2025)
  cods_finais <- unique(p$painel$code_muni)

  # Experiencia encerrada (Palmas 1721000) JAMAIS pode entrar em tratados ou doadores
  expect_false(1721000L %in% cods_finais)
  # Coorte anterior (2018) e posterior (2026) tambem nao contaminam doadores
  expect_false(3504602L %in% cods_finais)
  expect_false(2211001L %in% cods_finais)
  # Municipios com PIB negativo ou Firjan NA tambem excluidos sem imputacao
  expect_false(geo$code_muni[14] %in% cods_finais)
  expect_false(geo$code_muni[15] %in% cods_finais)
  # Tratados esperados
  expect_setequal(unique(p$painel$code_muni[p$painel$tratado == 1L]), c(3554300L, 3553658L))

  # Mahalanobis nao inclui encerradas nem tratados no mapa de doadores
  mahal <- selecionar_doadores_mahalanobis(p$painel, k_doadores = 4L)
  expect_equal(length(mahal$mapa_doadores[["3554300"]]), 4L)
  expect_false(1721000L %in% mahal$doadores_uniao)
  expect_false(any(c(3554300L, 3553658L) %in% mahal$doadores_uniao))
})

# ------------------------------------------------------------------------------
# 3. Placebo no tempo (-3 anos): zero vazamento de tratados reais <= 2020
# ------------------------------------------------------------------------------

test_that("construir_painel_placebo_tempo isola apenas coortes reais 2021-2023 sem vazar tratados <=2020", {
  geo <- criar_geobr_ficticio(25L)
  anos <- 2013:2025

  bf_anual <- expand.grid(code_muni = geo$code_muni, ano = anos) |>
    tibble::as_tibble() |>
    dplyr::mutate(
      n_meses = 12L,
      media_familias = 500 + (code_muni %% 100),
      familias_dez = media_familias,
      log_familias = log(media_familias),
      log_familias_dez = log_familias
    )
  pib <- expand.grid(code_muni = geo$code_muni, ano = 2013:2019) |>
    tibble::as_tibble() |>
    dplyr::mutate(pib = 100000 + (code_muni %% 50) * 1000, pib_pc = 20000 + (code_muni %% 50) * 200)
  firjan <- expand.grid(
    code_muni = geo$code_muni,
    ano = 2013:2019,
    indicador = c("autonomia", "investimento")
  ) |>
    tibble::as_tibble() |>
    dplyr::mutate(tipo = "indice", valor = 0.4 + ((code_muni %% 30) / 100))

  tz_limpo <- list(
    vigentes = tibble::tibble(
      code_muni = c(3554300L, 3553658L, 3504602L, 2211001L, 3546108L),
      name_muni = c("Teodoro Sampaio", "Taquaral", "Bady Bassitt", "Teresina", "Santa Clara d'Oeste"),
      code_state = c(35L, 35L, 35L, 22L, 35L),
      abbrev_state = c("SP", "SP", "SP", "PI", "SP"),
      ano_inicio = c(2019L, 2021L, 2022L, 2023L, 2025L),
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

  pl <- construir_painel_placebo_tempo(bf_anual, pib, firjan, geo, tz_limpo, deslocamento_anos = 3L, k_doadores = 5L)
  p_df <- pl$painel$painel

  # Real 2019 (3554300), real 2025 (3546108) e encerrada (1721000) fora de tudo
  expect_false(3554300L %in% p_df$code_muni)
  expect_false(3546108L %in% p_df$code_muni)
  expect_false(1721000L %in% p_df$code_muni)
  # Apenas reais 2021-2023 viram placebo 2018-2020
  trat_pl <- p_df |> dplyr::filter(tratado == 1L) |> dplyr::distinct(code_muni, g_trat)
  expect_setequal(trat_pl$code_muni, c(3553658L, 3504602L, 2211001L))
  expect_setequal(trat_pl$g_trat, c(2018L, 2019L, 2020L))
  expect_equal(range(p_df$ano), c(2013L, 2020L))
})

# ------------------------------------------------------------------------------
# 4. Identificação sintética: SCM Clássico Empilhado (osqp)
# ------------------------------------------------------------------------------

test_that("SCM classico empilhado respeita simplex e recupera ATT verdadeiro (+0.10) e efeito nulo (0.00)", {
  skip_if_not_installed("osqp")

  painel_pos <- criar_painel_sintetico_scm(n_trat = 12L, n_ctrl = 48L, tau_verdadeiro = 0.10, ruido_sd = 0.008, seed = 42L)
  mahal_pos <- selecionar_doadores_mahalanobis(painel_pos, k_doadores = 25L)

  # Verifica restricoes do simplex em unidade individual
  prep <- preparar_matrizes_painel(painel_pos, "log_familias")
  cod1 <- as.character(painel_pos$code_muni[painel_pos$tratado == 1L][1])
  d1 <- as.character(mahal_pos$mapa_doadores[[cod1]])
  sol1 <- resolver_scm_unidade(
    y_trat_all = prep$Y_mat[, cod1],
    Y_ctrl_all = prep$Y_mat[, d1, drop = FALSE],
    idx_pre = which(prep$anos < 2021L)
  )
  expect_equal(sum(sol1$pesos), 1, tolerance = 1e-6)
  expect_gte(min(sol1$pesos), 0)

  est_pos <- estimar_scm_empilhado(
    painel = painel_pos,
    mapa_doadores = mahal_pos$mapa_doadores,
    desfecho = "log_familias",
    covs = COVS_MODELO,
    n_placebos_espaco = 20L,
    k_placebo = 25L,
    seed = 42L
  )
  expect_lt(abs(est_pos$resumo$att_medio - 0.10), 0.025)
  expect_lt(est_pos$resumo$rmspe_pre, 0.02)
  expect_true(est_pos$resumo$sig_95)
  expect_equal(est_pos$placebo_espaco$n_placebos, 20L)

  # Cenario placebo (efeito verdadeiro = 0)
  painel_zero <- criar_painel_sintetico_scm(n_trat = 12L, n_ctrl = 48L, tau_verdadeiro = 0.00, ruido_sd = 0.008, seed = 99L)
  mahal_zero <- selecionar_doadores_mahalanobis(painel_zero, k_doadores = 25L)
  est_zero <- estimar_scm_empilhado(
    painel = painel_zero,
    mapa_doadores = mahal_zero$mapa_doadores,
    desfecho = "log_familias",
    covs = COVS_MODELO,
    n_placebos_espaco = 0L,
    seed = 99L
  )
  expect_lt(abs(est_zero$resumo$att_medio), 0.025)

  # Filtro de corte pre-RMSPE reduz ou mantem amostra sem erro
  est_corte <- estimar_scm_empilhado(
    painel = painel_pos,
    mapa_doadores = mahal_pos$mapa_doadores,
    desfecho = "log_familias",
    covs = COVS_MODELO,
    corte_rmspe_mult = 1.2,
    n_placebos_espaco = 0L,
    seed = 42L
  )
  expect_lte(est_corte$resumo$n_tratados, est_pos$resumo$n_tratados)
  expect_gt(est_corte$resumo$n_tratados, 0L)
})

# ------------------------------------------------------------------------------
# 5. Identificação sintética: augsynth::multisynth e exportação LaTeX
# ------------------------------------------------------------------------------

test_that("augsynth::multisynth recupera ATT verdadeiro (+0.15) e exporta tabelas LaTeX em tempdir", {
  skip_if_not_installed("augsynth")

  painel_pos <- criar_painel_sintetico_scm(n_trat = 40L, n_ctrl = 80L, tau_verdadeiro = 0.15, ruido_sd = 0.008, seed = 42L)
  mahal_pos <- selecionar_doadores_mahalanobis(painel_pos, k_doadores = 30L)

  est_ms <- estimar_multisynth_scm(
    painel_uniao = mahal_pos$painel_uniao,
    desfecho = "log_familias",
    covs = COVS_MODELO,
    n_leads = 5L,
    n_lags = 8L,
    fixedeff = TRUE,
    time_cohort = TRUE,
    inf_type = "bootstrap",
    n_boot = 200L,
    seed = 42L
  )

  expect_lt(abs(est_ms$resumo$att_medio - 0.15), 0.025)
  expect_true(est_ms$resumo$sig_95)
  expect_equal(est_ms$dinamico$e, -8:4)
  expect_equal(nrow(est_ms$coortes), 4L)
  expect_equal(nrow(est_ms$balanco), length(VARS_MAHALANOBIS))

  # Cenario placebo (efeito verdadeiro = 0)
  painel_zero <- criar_painel_sintetico_scm(n_trat = 40L, n_ctrl = 80L, tau_verdadeiro = 0.00, ruido_sd = 0.008, seed = 99L)
  mahal_zero <- selecionar_doadores_mahalanobis(painel_zero, k_doadores = 30L)
  est_ms_zero <- estimar_multisynth_scm(
    painel_uniao = mahal_zero$painel_uniao,
    desfecho = "log_familias",
    covs = COVS_MODELO,
    n_leads = 5L,
    n_lags = 8L,
    fixedeff = TRUE,
    time_cohort = TRUE,
    inf_type = "bootstrap",
    n_boot = 200L,
    seed = 99L
  )
  expect_lt(abs(est_ms_zero$resumo$att_medio), 0.025)
  expect_false(est_ms_zero$resumo$sig_95)

  # Testa exportacao LaTeX em diretorio temporario
  est_scm <- estimar_scm_empilhado(
    painel = painel_pos,
    mapa_doadores = mahal_pos$mapa_doadores,
    desfecho = "log_familias",
    covs = COVS_MODELO,
    n_placebos_espaco = 10L,
    k_placebo = 20L,
    seed = 42L
  )

  res_fake <- list(
    principal = list(multisynth = est_ms, scm_empilhado = est_scm),
    robustez = list(
      corte_rmspe_scm = est_scm,
      placebo_tempo_ms = est_ms,
      placebo_tempo_scm = est_scm,
      coortes_1725_ms = est_ms,
      coortes_1725_scm = est_scm,
      dezembro_ms = est_ms,
      dezembro_scm = est_scm,
      taxa_ms = est_ms,
      taxa_scm = est_scm,
      k30_ms = est_ms,
      k30_scm = est_scm,
      k100_ms = est_ms,
      k100_scm = est_scm,
      sem_covs_ms = est_ms,
      sem_covs_scm = est_scm,
      nu0_ms = est_ms,
      nu1_ms = est_ms,
      onibus_ms = est_ms,
      onibus_scm = est_scm
    )
  )
  dir_tmp <- file.path(tempdir(), sprintf("test_latex_%s", Sys.getpid()))
  on.exit(unlink(dir_tmp, recursive = TRUE, force = TRUE), add = TRUE)
  arqs <- exportar_tabelas_latex(res_fake, dir_saida = dir_tmp, dir_fig = NULL)
  tex_paths <- vapply(arqs, `[[`, character(1), "tex")
  expect_equal(length(tex_paths), 4L)
  expect_true(all(file.exists(tex_paths)))
  expect_true(all(file.size(tex_paths) > 200))
  tex_princ <- paste(readLines(tex_paths[["principal"]], encoding = "UTF-8"), collapse = "\n")
  expect_true(grepl("ATT", tex_princ))
  expect_true(grepl("toprule", tex_princ))

  # Testa geracao de graficos individuais por municipio em tempdir
  dir_cid <- file.path(dir_tmp, "cidades")
  cat_cid <- exportar_graficos_cidades_scm(est_scm, dir_saida = dir_cid, dpi = 72)
  expect_equal(nrow(cat_cid), est_scm$resumo$n_tratados)
  expect_true(all(file.exists(cat_cid$arquivo_abs)))
})
