# Testes unitários e de identificação sintética para analises/bolsa_familia_cem_did.R
# Executar da raiz do repositório:
#   Rscript analises/tests/test_bolsa_familia_cem_did.R

library(testthat)

localizar_script_analise <- function() {
  candidatos <- c(
    file.path("analises", "bolsa_familia_cem_did.R"),
    file.path("..", "bolsa_familia_cem_did.R")
  )
  encontrado <- candidatos[file.exists(candidatos)]
  if (length(encontrado) == 0L) {
    stop("Nao foi possivel localizar analises/bolsa_familia_cem_did.R.", call. = FALSE)
  }
  encontrado[1]
}

source(localizar_script_analise(), encoding = "UTF-8")

# ------------------------------------------------------------------------------
# Helpers sintéticos (100% offline, sem acesso à rede)
# ------------------------------------------------------------------------------

criar_geobr_ficticio <- function(n_munis = 60L) {
  ufs <- data.frame(
    code_state = c(31L, 35L, 41L, 42L, 23L, 17L, 22L, 26L),
    abbrev_state = c("MG", "SP", "PR", "SC", "CE", "TO", "PI", "PE"),
    stringsAsFactors = FALSE
  )
  codigos_base <- c(
    3554300L, 3553658L, 3504602L, 1721000L,
    2211001L, 3546108L, 2605459L, 4212650L
  )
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
    "Pescaria Brava",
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
# 1. Limpeza e travas da planilha de Tarifa Zero (vigentes + encerradas)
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

  # Trava contra duplicata nao mapeada em vigentes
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

  # Trava contra divergencia de UF em encerradas
  enc_uf_errada <- enc
  enc_uf_errada$Estado <- "SP"
  expect_error(padronizar_tarifa_zero(vig, enc_uf_errada, geo), "Divergencia entre UF")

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
# 2. Limpeza e agregação anual do Bolsa Família
# ------------------------------------------------------------------------------

test_that("agregar_bolsa_familia_anual remove retroativos, NA e incompletos sem imputar zero", {
  bf_base <- tidyr::expand_grid(
    code_muni = c(3554300L, 3553658L, 4212650L),
    ano = 2020:2022,
    mes = 1:12
  ) |>
    dplyr::mutate(
      programa = ifelse(ano * 100L + mes < 202111L, "bolsa_familia", "auxilio_brasil"),
      qtd_familias = ifelse(mes == 12L, 200L, 100L)
    ) |>
    # Pescaria Brava (4212650) sem janeiro/2020 -> deve sair do painel balanceado
    dplyr::filter(!(code_muni == 4212650L & ano == 2020L & mes == 1L))

  # Adiciona 1 linha retroativa de auxilio_brasil (< 2021-11), 1 linha code_muni = NA e 1 linha em 2026
  bf_extras <- tibble::tibble(
    code_muni = c(3554300L, NA_integer_, 3554300L),
    ano = c(2021L, 2022L, 2026L),
    mes = c(5L, 1L, 1L),
    programa = c("auxilio_brasil", "auxilio_brasil", "novo_bolsa_familia"),
    qtd_familias = c(5L, 10L, 150L)
  )

  res <- agregar_bolsa_familia_anual(
    dplyr::bind_rows(bf_base, bf_extras),
    anos_painel = 2020:2022
  )

  expect_equal(res$auditoria$n_retro_auxilio, 1L)
  expect_equal(res$auditoria$n_sem_muni, 1L)
  expect_equal(res$auditoria$n_fora_anos, 1L)
  expect_equal(res$auditoria$munis_incompletos, 4212650L)
  expect_false(4212650L %in% res$dados$code_muni)
  expect_equal(nrow(res$dados), 2L * 3L)

  # Media anual com 11 meses=100 e dez=200 -> 1300/12
  expect_equal(res$dados$media_familias[1], 1300 / 12, tolerance = 1e-10)
  expect_equal(res$dados$log_familias[1], log(1300 / 12), tolerance = 1e-10)
  expect_equal(res$dados$log_familias_dez[1], log(200), tolerance = 1e-10)

  # Trava contra duplicidade em (code_muni, ano, mes)
  bf_dup <- dplyr::bind_rows(bf_base, bf_base[1, ])
  expect_error(agregar_bolsa_familia_anual(bf_dup, anos_painel = 2020:2022), "duplicada")

  # Trava contra qtd_familias <= 0
  bf_zero <- bf_base
  bf_zero$qtd_familias[1] <- 0L
  expect_error(agregar_bolsa_familia_anual(bf_zero, anos_painel = 2020:2022), "nao positivos")
})

# ------------------------------------------------------------------------------
# 3. Covariáveis pré-tratamento e montagem do painel (exclusão de encerradas)
# ------------------------------------------------------------------------------

test_that("preparar_covariaveis_baseline trata PIB negativo e Firjan NA sem gerar NaN/Inf", {
  geo <- criar_geobr_ficticio(6L)
  pib <- tidyr::expand_grid(code_muni = geo$code_muni, ano = 2017:2019) |>
    dplyr::mutate(
      pib_pc = ifelse(code_muni == geo$code_muni[1], -500, 20000),
      pib = ifelse(code_muni == geo$code_muni[1], -5000, 20000 * 10)
    )
  firjan <- tidyr::expand_grid(
    code_muni = geo$code_muni,
    ano = 2017:2019,
    indicador = c("autonomia", "investimento"),
    tipo = "indice"
  ) |>
    dplyr::mutate(
      valor = ifelse(code_muni == geo$code_muni[2] & indicador == "autonomia", NA_real_, 0.5)
    )

  covs <- preparar_covariaveis_baseline(pib, firjan, geo, anos_base = 2017:2019)
  expect_true(is.na(covs$log_pib_pc[covs$code_muni == geo$code_muni[1]]))
  expect_true(is.na(covs$autonomia[covs$code_muni == geo$code_muni[2]]))
  expect_false(any(is.infinite(covs$log_pib_pc), na.rm = TRUE))
  expect_false(any(is.nan(covs$autonomia)))
  expect_equal(attr(covs, "auditoria_covs")$n_pib_nao_pos, 3L)
  expect_equal(attr(covs, "auditoria_covs")$n_firjan_na, 3L)
})

test_that("montar_painel_bolsa_familia exclui encerradas, ja-tratados, trata 2026 e calcula taxa", {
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
      pop_base = 20000,
      log_pib_pc = log(25000),
      log_pop = log(20000),
      autonomia = 0.6,
      investimento = 0.4
    )

  bf_anual <- tidyr::expand_grid(code_muni = geo$code_muni, ano = 2018:2025) |>
    dplyr::mutate(
      n_meses = 12L,
      media_familias = 1000,
      familias_dez = 1050,
      log_familias = log(1000),
      log_familias_dez = log(1050)
    )

  res <- montar_painel_bolsa_familia(
    bf_anual, covs, tz_limpo,
    anos_painel = 2018:2025,
    coortes_alvo = 2021:2025
  )
  p <- res$painel

  expect_false(geo$code_muni[4] %in% p$code_muni) # encerrada excluida de tratados e controles
  expect_false(geo$code_muni[2] %in% p$code_muni) # ja tratado 2019 excluido
  expect_equal(unique(p$g_trat[p$code_muni == geo$code_muni[3]]), 0L) # 2026 como g = 0
  expect_equal(unique(p$g_trat[p$code_muni == geo$code_muni[1]]), 2023L)
  # 1000 familias / 20000 hab * 1000 = 50 familias por 1.000 hab
  expect_equal(unique(p$taxa_familias_mil_hab), 50, tolerance = 1e-10)

  # Exclusao opcional da coorte 2026
  res_sem_2026 <- montar_painel_bolsa_familia(
    bf_anual, covs, tz_limpo,
    anos_painel = 2018:2025,
    coortes_alvo = 2021:2025,
    excluir_coorte_pos = TRUE
  )
  expect_false(geo$code_muni[3] %in% res_sem_2026$painel$code_muni)

  # Filtro de tipo exclui Metro/VLT
  res_sem_vlt <- montar_painel_bolsa_familia(
    bf_anual, covs, tz_limpo,
    anos_painel = 2018:2025,
    coortes_alvo = 2021:2025,
    excluir_tipos = "Metrô/VLT"
  )
  expect_false(geo$code_muni[5] %in% res_sem_vlt$painel$code_muni)
})

# ------------------------------------------------------------------------------
# 4. Matching (CEM/PSM) + Callaway & Sant'Anna end-to-end em painel sintético
# ------------------------------------------------------------------------------

test_that("CEM + did::att_gt recupera efeito causal verdadeiro e pre-tendencia nula", {
  skip_if_not_installed("MatchIt")
  skip_if_not_installed("cobalt")
  skip_if_not_installed("did")

  set.seed(42)
  n_munis <- 320L
  geo <- criar_geobr_ficticio(n_munis)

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

  prob_trat <- stats::plogis(-2.1 + 1.1 * (muni_df$log_pib_pc - 10) + 1.4 * (muni_df$autonomia - 0.5))
  eh_trat <- stats::rbinom(n_munis, 1L, prob_trat)
  coortes <- ifelse(eh_trat == 1L, sample(c(2022L, 2024L), n_munis, replace = TRUE), 0L)

  muni_df <- muni_df |>
    dplyr::mutate(
      g_trat = coortes,
      tratado = as.integer(g_trat > 0L),
      fe_muni = stats::rnorm(n_munis, 7, 0.8)
    )

  # Efeito causal verdadeiro = +0.08 log-pontos em todos os anos pos-tratamento (t >= g)
  painel_sint <- tidyr::expand_grid(code_muni = muni_df$code_muni, ano = 2017:2025) |>
    dplyr::left_join(muni_df, by = "code_muni") |>
    dplyr::mutate(
      fe_ano = 0.03 * (ano - 2017) + ifelse(ano >= 2022L, 0.25, 0),
      efeito_real = ifelse(g_trat > 0L & ano >= g_trat, 0.08, 0),
      log_familias = fe_muni + fe_ano + 0.02 * (ano - 2017) * (autonomia - 0.5) + efeito_real + stats::rnorm(dplyr::n(), 0, 0.025)
    )

  cem_res <- executar_matching_cem(painel_sint, k_quantis = 4L, seed = 42L)
  expect_lt(cem_res$balanceamento$l1_ajustado, cem_res$balanceamento$l1_bruto)
  expect_true(all(abs(cem_res$balanceamento$tabela$smd_ajustado) < 0.15))

  # Confirma peso = 1 nos tratados e constancia temporal
  w_trat <- cem_res$painel$peso_matching[cem_res$painel$tratado == 1L]
  expect_true(all(abs(w_trat - 1) < 1e-8))

  est <- estimar_did_cs(
    cem_res$painel,
    yname = "log_familias",
    xformla = ~ log_pib_pc + autonomia + investimento,
    control_group = "nevertreated",
    weightsname = "peso_matching",
    est_method = "dr",
    biters = 200L,
    seed = 42L
  )

  tabs <- extrair_tabelas_coeficientes(est, "CEM sintético", "log_familias")
  expect_true(abs(tabs$resumo$att_simples - 0.08) < 0.025)
  expect_true(tabs$resumo$sig_simples_95)
  expect_true(est$p_pretrend_wald > 0.05)

  leads <- tabs$dinamico |> dplyr::filter(termo < -1L)
  expect_true(all(!leads$sig_95))
  expect_true(nrow(est$pre_cells) > 0L)
})

# ------------------------------------------------------------------------------
# 5. Exportação modelsummary (Markdown, LaTeX booktabs e PNG)
# ------------------------------------------------------------------------------

test_that("exportar_tabela_artigo_modelsummary gera Markdown, .tex e .png sem residuos no repo", {
  skip_if_not_installed("modelsummary")
  skip_if_not_installed("kableExtra")
  skip_if_not_installed("tinytable")

  fake_item <- list(
    tabs = list(
      resumo = tibble::tibble(
        especificacao = "Teste",
        desfecho = "log_familias",
        att_simples = 0.021,
        ep_simples = 0.015,
        ic_simples_inf = -0.008,
        ic_simples_sup = 0.050,
        sig_simples_95 = FALSE,
        att_dinamico = 0.024,
        ep_dinamico = 0.016,
        ic_dinamico_inf = -0.007,
        ic_dinamico_sup = 0.055,
        p_pretrend_wald = 0.412,
        n_tratados = 165L,
        n_controles = 2800L,
        n_obs = 38545L
      ),
      dinamico = tibble::tibble(
        termo = c(-3L, -2L, -1L, 0L, 1L),
        att = c(-0.005, 0.002, NA_real_, 0.018, 0.025),
        ep = c(0.010, 0.009, NA_real_, 0.014, 0.017),
        ic_inf = c(-0.030, -0.020, NA_real_, -0.017, -0.018),
        ic_sup = c(0.020, 0.024, NA_real_, 0.053, 0.068)
      )
    )
  )

  m_ms <- list(
    "(1) log(Famílias)" = criar_modelo_modelsummary(
      fake_item,
      matching_rotulo = "CEM (q5)",
      controle_rotulo = "nevertreated",
      incluir_event_study = TRUE,
      janela_event_study = c(-3L, 1L)
    )
  )

  md_out <- renderizar_modelsummary(m_ms, output = "markdown")
  expect_true(length(as.character(md_out)) > 0L)

  dir_tmp <- file.path(tempdir(), sprintf("test_bf_ms_%s", Sys.getpid()))
  on.exit(unlink(dir_tmp, recursive = TRUE, force = TRUE), add = TRUE)
  arq_tex <- file.path(dir_tmp, "tab_teste_bolsa_familia_did.tex")
  arq_png <- file.path(dir_tmp, "tab_teste_bolsa_familia_did.png")

  res_exp <- exportar_tabela_artigo_modelsummary(
    lista_modelos = m_ms,
    caminho_tex = arq_tex,
    caminho_png = arq_png,
    titulo = "Tabela Teste",
    notas = "IC 95% entre colchetes."
  )

  expect_true(file.exists(res_exp$tex))
  expect_gt(file.size(res_exp$tex), 0)
  linhas_tex <- readLines(res_exp$tex, encoding = "UTF-8", warn = FALSE)
  expect_true(any(grepl("toprule", linhas_tex)))
  expect_true(any(grepl("95\\\\%", linhas_tex)))
  expect_false(any(grepl("textbackslash", linhas_tex)))
  expect_true(file.exists(res_exp$png))
  expect_gt(file.size(res_exp$png), 0)
})
