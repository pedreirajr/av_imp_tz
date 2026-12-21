# Estimação causal da Tarifa Zero sobre a movimentação formal do CAGED
# Método: Coarsened Exact Matching (CEM) + Staggered DiD de Callaway & Sant'Anna
#
# Executar da raiz do repositório:
#   Rscript analises/caged_cem_did.R
#   Rscript analises/caged_cem_did.R --usar-cache
#
# Fontes oficiais (lidas em memória/tempdir(), sem gravar dados no repositório):
#   - Release `data` de pedreirajr/av_imp_tz:
#       caged_movimentacoes_mensais.parquet
#       rais_estoque_anual_municipio.parquet
#       pib_municipal_per_capita.parquet
#       firjan_dados_longo_completo.parquet
#   - Cadastro público "TZ no Brasil" (Daniel Santini, FAU-USP / Harvard Dataverse
#     doi:10.7910/DVN/QD2E2P), abas `vigentes` (gid=1819998120) e `encerradas`:
#       https://docs.google.com/spreadsheets/d/10dHfQIlruRbNq7Ml9ENoUQmi06JOyaRN5wvz-jMrjkA
#
# Decisões metodológicas principais:
#   - Painel anual do Novo CAGED (2020-2025; coortes 2021-2025) para evitar cruzar
#     a quebra metodológica de 2020 (Antigo vs. Novo CAGED). O Antigo CAGED
#     (2013-2019; coortes 2014-2019) entra como estimação de robustez separada.
#   - Desfechos normalizados pelo estoque CLT defasado da RAIS (vinculos_ativos_clt
#     em t-1), conforme orientação do PR #22.
#   - Covariáveis pré-tratamento: média 2017-2019 de log(pib_pc), autonomia (IFGF)
#     e investimento (IFGF); baseline 2013 na robustez 2013-2019.
#   - Exclusão explícita dos 11 municípios da aba `encerradas` (evita contaminação
#     do grupo de controle e violação de tratamento absorvente) e dos já-tratados
#     antes/no primeiro ano do painel.

REPO_GITHUB <- "pedreirajr/av_imp_tz"
RELEASE_TAG <- "data"
URL_TARIFA_ZERO <- paste0(
  "https://docs.google.com/spreadsheets/d/",
  "10dHfQIlruRbNq7Ml9ENoUQmi06JOyaRN5wvz-jMrjkA/",
  "edit?gid=1819998120#gid=1819998120"
)
GID_TZ_VIGENTES <- 1819998120L

ASSETS_RELEASE <- c(
  caged = "caged_movimentacoes_mensais.parquet",
  rais = "rais_estoque_anual_municipio.parquet",
  pib = "pib_municipal_per_capita.parquet",
  firjan = "firjan_dados_longo_completo.parquet"
)

COVS_MODELO <- c("log_pib_pc", "autonomia", "investimento")

PACOTES_OBRIGATORIOS <- c(
  "arrow",
  "dplyr",
  "tidyr",
  "ggplot2",
  "geobr",
  "sf",
  "piggyback",
  "googlesheets4",
  "MatchIt",
  "cobalt",
  "did",
  "modelsummary",
  "kableExtra",
  "tinytable",
  "scales",
  "patchwork"
)

# ------------------------------------------------------------------------------
# 1. Dependências e aquisição reprodutível de dados
# ------------------------------------------------------------------------------

verificar_pacotes_analise <- function(pacotes = PACOTES_OBRIGATORIOS) {
  faltantes <- pacotes[
    !vapply(pacotes, requireNamespace, logical(1), quietly = TRUE)
  ]
  if (length(faltantes) > 0L) {
    stop(
      "Pacotes obrigatorios ausentes: ",
      paste(faltantes, collapse = ", "),
      ". Instale-os antes de executar a analise.",
      call. = FALSE
    )
  }
  invisible(TRUE)
}

diretorio_cache_analise <- function() {
  dir_cache <- tools::R_user_dir("av_imp_tz_caged_cem_did", which = "cache")
  if (!dir.exists(dir_cache)) {
    dir.create(dir_cache, recursive = TRUE, showWarnings = FALSE)
  }
  dir_cache
}

baixar_com_tentativas <- function(fn, descricao, tentativas = 3L, espera = 2) {
  ultimo_erro <- NULL
  for (i in seq_len(tentativas)) {
    res <- tryCatch(
      fn(),
      error = function(e) {
        ultimo_erro <<- e
        NULL
      }
    )
    if (!is.null(res)) {
      return(res)
    }
    if (i < tentativas) {
      Sys.sleep(espera * i)
    }
  }
  stop(
    sprintf(
      "Falha ao obter %s apos %d tentativas: %s",
      descricao,
      tentativas,
      conditionMessage(ultimo_erro)
    ),
    call. = FALSE
  )
}

baixar_assets_release <- function(
  assets = ASSETS_RELEASE,
  repo = REPO_GITHUB,
  tag = RELEASE_TAG,
  usar_cache = FALSE
) {
  dir_destino <- if (isTRUE(usar_cache)) {
    diretorio_cache_analise()
  } else {
    dir_tmp <- file.path(
      tempdir(),
      sprintf("av_imp_tz_assets_%s", Sys.getpid())
    )
    dir.create(dir_tmp, recursive = TRUE, showWarnings = FALSE)
    on.exit(unlink(dir_tmp, recursive = TRUE, force = TRUE), add = TRUE)
    dir_tmp
  }

  dados <- lapply(names(assets), function(chave) {
    nome_arquivo <- assets[[chave]]
    caminho <- file.path(dir_destino, nome_arquivo)

    precisa_baixar <- !isTRUE(usar_cache) ||
      !file.exists(caminho) ||
      file.size(caminho) == 0

    if (precisa_baixar) {
      baixar_com_tentativas(
        function() {
          piggyback::pb_download(
            file = nome_arquivo,
            dest = dir_destino,
            repo = repo,
            tag = tag,
            overwrite = TRUE
          )
          if (!file.exists(caminho) || file.size(caminho) <= 0) {
            stop("Arquivo baixado ausente ou vazio: ", nome_arquivo, call. = FALSE)
          }
          TRUE
        },
        descricao = paste("asset", nome_arquivo)
      )
    }

    arrow::read_parquet(caminho)
  })

  names(dados) <- names(assets)
  dados
}

ler_tarifa_zero_gsheets <- function(
  url = URL_TARIFA_ZERO,
  gid_vigentes = GID_TZ_VIGENTES,
  usar_cache = FALSE
) {
  caminho_cache <- file.path(diretorio_cache_analise(), "tz_gsheets_cache.rds")
  if (isTRUE(usar_cache) && file.exists(caminho_cache)) {
    return(readRDS(caminho_cache))
  }

  googlesheets4::gs4_deauth()
  props <- baixar_com_tentativas(
    function() googlesheets4::sheet_properties(url),
    descricao = "metadados da planilha TZ no Brasil"
  )

  aba_vigentes <- props$name[as.integer(props$id) == as.integer(gid_vigentes)]
  if (length(aba_vigentes) != 1L) {
    stop(
      sprintf("Nao foi possivel localizar a aba vigentes (gid=%s).", gid_vigentes),
      call. = FALSE
    )
  }
  if (!"encerradas" %in% props$name) {
    stop("Aba 'encerradas' nao encontrada na planilha TZ no Brasil.", call. = FALSE)
  }

  vigentes <- baixar_com_tentativas(
    function() googlesheets4::read_sheet(url, sheet = aba_vigentes),
    descricao = "aba vigentes da planilha TZ no Brasil"
  )
  encerradas <- baixar_com_tentativas(
    function() googlesheets4::read_sheet(url, sheet = "encerradas"),
    descricao = "aba encerradas da planilha TZ no Brasil"
  )

  out <- list(
    vigentes = vigentes,
    encerradas = encerradas,
    data_extracao = Sys.Date()
  )
  if (isTRUE(usar_cache)) {
    saveRDS(out, caminho_cache)
  }
  out
}

obter_referencia_geobr <- function(ano = 2022L, usar_cache = FALSE) {
  caminho_cache <- file.path(
    diretorio_cache_analise(),
    sprintf("geobr_muni_%d.rds", as.integer(ano))
  )
  if (isTRUE(usar_cache) && file.exists(caminho_cache)) {
    return(readRDS(caminho_cache))
  }

  # Combina read_municipality() (inclui Fernando de Noronha 2605459) com
  # lookup_muni() (inclui municipios recem-instalados como Boa Esperanca do Norte 5101837).
  malha <- baixar_com_tentativas(
    function() {
      geobr::read_municipality(year = ano, simplified = TRUE, showProgress = FALSE) |>
        sf::st_drop_geometry()
    },
    descricao = paste("malha municipal geobr", ano)
  ) |>
    dplyr::transmute(
      code_muni = as.integer(code_muni),
      name_muni = as.character(name_muni),
      code_state = as.integer(code_state),
      abbrev_state = as.character(abbrev_state)
    )

  lookup <- baixar_com_tentativas(
    function() geobr::lookup_muni(year = ano, name_muni = "all"),
    descricao = paste("lookup geobr", ano)
  ) |>
    dplyr::transmute(
      code_muni = as.integer(code_muni),
      name_muni = as.character(name_muni),
      code_state = as.integer(code_state),
      abbrev_state = as.character(abbrev_state)
    )

  geo <- dplyr::bind_rows(malha, lookup) |>
    dplyr::distinct(code_muni, .keep_all = TRUE) |>
    dplyr::arrange(code_muni)

  if (nrow(geo) < 5570L || anyNA(geo$code_muni) || any(nchar(geo$code_muni) != 7L)) {
    stop("Tabela de referencia do geobr invalida ou incompleta.", call. = FALSE)
  }

  if (isTRUE(usar_cache)) {
    saveRDS(geo, caminho_cache)
  }
  geo
}

# ------------------------------------------------------------------------------
# 2. Limpeza e validação da base de Tarifa Zero
# ------------------------------------------------------------------------------

padronizar_tarifa_zero <- function(vigentes_bruto, encerradas_bruto, municipios_geobr) {
  cols_vig <- c("Cidades", "Estado", "Ano_inicio", "Codigo IBGE", "Tipo")
  cols_enc <- c("Cidades", "Estado", "Ano_inicio", "Ano_fim", "Codigo IBGE")
  if (!all(cols_vig %in% names(vigentes_bruto))) {
    stop("Colunas obrigatorias ausentes na aba vigentes.", call. = FALSE)
  }
  if (!all(cols_enc %in% names(encerradas_bruto))) {
    stop("Colunas obrigatorias ausentes na aba encerradas.", call. = FALSE)
  }

  # Correcao documentada na auditoria: na planilha TZ no Brasil, Teodoro Sampaio (SP)
  # compartilha o codigo IBGE de Taquaral (3553658); o codigo oficial geobr e 3554300.
  vig <- vigentes_bruto |>
    dplyr::transmute(
      cidade_fonte = trimws(as.character(Cidades)),
      estado_fonte = toupper(trimws(as.character(Estado))),
      ano_inicio = suppressWarnings(as.integer(Ano_inicio)),
      code_muni_bruto = suppressWarnings(as.integer(`Codigo IBGE`)),
      tipo = trimws(as.character(Tipo))
    )

  mask_teodoro <- vig$cidade_fonte == "Teodoro Sampaio" &
    vig$estado_fonte == "SP" &
    vig$code_muni_bruto == 3553658L

  vig <- vig |>
    dplyr::mutate(
      code_muni = ifelse(mask_teodoro, 3554300L, code_muni_bruto),
      codigo_corrigido = mask_teodoro
    )

  enc <- encerradas_bruto |>
    dplyr::transmute(
      cidade_fonte = trimws(as.character(Cidades)),
      estado_fonte = toupper(trimws(as.character(Estado))),
      ano_inicio = suppressWarnings(as.integer(Ano_inicio)),
      ano_fim = suppressWarnings(as.integer(Ano_fim)),
      code_muni = suppressWarnings(as.integer(`Codigo IBGE`))
    )

  if (anyNA(vig$code_muni) || anyNA(vig$ano_inicio)) {
    stop("Ha registros sem Codigo IBGE ou Ano_inicio validos em vigentes.", call. = FALSE)
  }
  if (anyNA(enc$code_muni)) {
    stop("Ha registros sem Codigo IBGE valido em encerradas.", call. = FALSE)
  }
  if (anyDuplicated(vig$code_muni)) {
    dups <- unique(vig$code_muni[duplicated(vig$code_muni)])
    stop(
      "Codigos IBGE duplicados em vigentes apos limpeza: ",
      paste(dups, collapse = ", "),
      call. = FALSE
    )
  }
  if (anyDuplicated(enc$code_muni)) {
    dups <- unique(enc$code_muni[duplicated(enc$code_muni)])
    stop(
      "Codigos IBGE duplicados em encerradas: ",
      paste(dups, collapse = ", "),
      call. = FALSE
    )
  }

  sobrepostos <- intersect(vig$code_muni, enc$code_muni)
  if (length(sobrepostos) > 0L) {
    stop(
      "Codigos presentes simultaneamente em vigentes e encerradas: ",
      paste(sobrepostos, collapse = ", "),
      call. = FALSE
    )
  }

  vig_geo <- vig |>
    dplyr::left_join(municipios_geobr, by = "code_muni")
  enc_geo <- enc |>
    dplyr::left_join(municipios_geobr, by = "code_muni")

  if (anyNA(vig_geo$name_muni)) {
    invalidos <- vig_geo$code_muni[is.na(vig_geo$name_muni)]
    stop(
      "Codigos de vigentes ausentes no geobr: ",
      paste(invalidos, collapse = ", "),
      call. = FALSE
    )
  }
  if (anyNA(enc_geo$name_muni)) {
    invalidos <- enc_geo$code_muni[is.na(enc_geo$name_muni)]
    stop(
      "Codigos de encerradas ausentes no geobr: ",
      paste(invalidos, collapse = ", "),
      call. = FALSE
    )
  }
  if (any(vig_geo$estado_fonte != vig_geo$abbrev_state)) {
    div <- vig_geo |>
      dplyr::filter(estado_fonte != abbrev_state)
    stop(
      "Divergencia entre UF da planilha e geobr em vigentes: ",
      paste(div$code_muni, collapse = ", "),
      call. = FALSE
    )
  }
  if (any(enc_geo$estado_fonte != enc_geo$abbrev_state)) {
    div <- enc_geo |>
      dplyr::filter(estado_fonte != abbrev_state)
    stop(
      "Divergencia entre UF da planilha e geobr em encerradas: ",
      paste(div$code_muni, collapse = ", "),
      call. = FALSE
    )
  }

  nomes_divergentes <- vig_geo |>
    dplyr::filter(
      tolower(iconv(cidade_fonte, to = "ASCII//TRANSLIT")) !=
        tolower(iconv(name_muni, to = "ASCII//TRANSLIT"))
    ) |>
    dplyr::select(code_muni, cidade_fonte, name_muni, abbrev_state, ano_inicio)

  list(
    vigentes = vig_geo |>
      dplyr::select(
        code_muni,
        name_muni,
        code_state,
        abbrev_state,
        ano_inicio,
        tipo,
        codigo_corrigido
      ) |>
      dplyr::arrange(ano_inicio, code_muni),
    encerradas = enc_geo |>
      dplyr::select(
        code_muni,
        name_muni,
        code_state,
        abbrev_state,
        ano_inicio,
        ano_fim
      ) |>
      dplyr::arrange(ano_inicio, code_muni),
    auditoria = list(
      n_vigentes = nrow(vig_geo),
      n_encerradas = nrow(enc_geo),
      n_codigos_corrigidos = sum(vig_geo$codigo_corrigido),
      nomes_divergentes = nomes_divergentes
    )
  )
}

# ------------------------------------------------------------------------------
# 3. Diagnóstico RAIS, covariáveis pré-tratamento e montagem do painel
# ------------------------------------------------------------------------------

identificar_quedas_transitorias_rais <- function(
  rais,
  coluna = "vinculos_ativos_clt",
  anos_avaliados = 2019:2024,
  min_base = 100L,
  queda_max = 0.5,
  retorno_min = 0.75
) {
  if (!coluna %in% names(rais)) {
    stop("Coluna nao encontrada na RAIS: ", coluna, call. = FALSE)
  }

  episodios <- rais |>
    dplyr::filter(!is.na(code_muni)) |>
    dplyr::arrange(code_muni, ano) |>
    dplyr::group_by(code_muni) |>
    dplyr::mutate(
      v_atual = .data[[coluna]],
      v_ant = dplyr::lag(v_atual, 1L),
      v_prox = dplyr::lead(v_atual, 1L),
      ano_ant = dplyr::lag(ano, 1L),
      ano_prox = dplyr::lead(ano, 1L)
    ) |>
    dplyr::ungroup() |>
    dplyr::filter(
      ano %in% anos_avaliados,
      ano_ant == ano - 1L,
      ano_prox == ano + 1L,
      !is.na(v_ant),
      !is.na(v_atual),
      !is.na(v_prox),
      v_ant >= min_base,
      v_atual < queda_max * v_ant,
      v_prox >= retorno_min * v_ant
    ) |>
    dplyr::select(code_muni, ano, v_ant, v_atual, v_prox)

  list(
    episodios = episodios,
    municipios_afetados = unique(episodios$code_muni)
  )
}

preparar_covariaveis_baseline <- function(
  pib,
  firjan,
  municipios_geobr,
  anos_base = 2017:2019
) {
  pib_base <- pib |>
    dplyr::filter(ano %in% anos_base) |>
    dplyr::mutate(
      pib_pc_pos = ifelse(!is.na(pib_pc) & pib_pc > 0, pib_pc, NA_real_),
      pop_est = ifelse(!is.na(pib) & !is.na(pib_pc_pos), (pib * 1000) / pib_pc_pos, NA_real_)
    ) |>
    dplyr::group_by(code_muni) |>
    dplyr::summarise(
      pib_pc_base = mean(pib_pc_pos, na.rm = TRUE),
      pop_base = mean(pop_est, na.rm = TRUE),
      .groups = "drop"
    ) |>
    dplyr::mutate(
      pib_pc_base = ifelse(is.nan(pib_pc_base), NA_real_, pib_pc_base),
      pop_base = ifelse(is.nan(pop_base), NA_real_, pop_base),
      log_pib_pc = ifelse(!is.na(pib_pc_base) & pib_pc_base > 0, log(pib_pc_base), NA_real_),
      log_pop = ifelse(!is.na(pop_base) & pop_base > 0, log(pop_base), NA_real_)
    )

  firjan_base <- firjan |>
    dplyr::filter(
      tipo == "indice",
      indicador %in% c("autonomia", "investimento"),
      ano %in% anos_base
    ) |>
    dplyr::select(ano, code_muni, indicador, valor) |>
    tidyr::pivot_wider(names_from = indicador, values_from = valor) |>
    dplyr::group_by(code_muni) |>
    dplyr::summarise(
      autonomia = mean(autonomia, na.rm = TRUE),
      investimento = mean(investimento, na.rm = TRUE),
      .groups = "drop"
    ) |>
    dplyr::mutate(
      autonomia = ifelse(is.nan(autonomia), NA_real_, autonomia),
      investimento = ifelse(is.nan(investimento), NA_real_, investimento)
    )

  municipios_geobr |>
    dplyr::mutate(
      regiao = dplyr::case_when(
        code_state %in% 11:17 ~ "Norte",
        code_state %in% 21:29 ~ "Nordeste",
        code_state %in% 31:35 ~ "Sudeste",
        code_state %in% 41:43 ~ "Sul",
        code_state %in% 50:53 ~ "Centro-Oeste",
        TRUE ~ NA_character_
      )
    ) |>
    dplyr::left_join(pib_base, by = "code_muni") |>
    dplyr::left_join(firjan_base, by = "code_muni")
}

montar_painel_caged_rais <- function(
  caged,
  rais,
  covs,
  tz_limpo,
  anos_painel = 2020:2025,
  serie_esperada = "novo",
  ano_estoque_fixo = 2019L,
  excluir_tipos = character(),
  excluir_coorte_pos = FALSE,
  excluir_munis = integer()
) {
  ano_min <- min(anos_painel)
  ano_max <- max(anos_painel)
  n_anos <- length(anos_painel)

  caged_janela <- caged |>
    dplyr::filter(!is.na(code_muni), ano %in% anos_painel)

  series_obs <- unique(caged_janela$serie)
  if (!identical(sort(series_obs), serie_esperada)) {
    stop(
      sprintf(
        "Serie CAGED inesperada na janela %d-%d: esperado '%s', encontrado '%s'.",
        ano_min,
        ano_max,
        serie_esperada,
        paste(series_obs, collapse = ", ")
      ),
      call. = FALSE
    )
  }

  caged_anual <- caged_janela |>
    dplyr::group_by(code_muni, ano) |>
    dplyr::summarise(
      meses_obs = dplyr::n_distinct(mes),
      admissoes = sum(admissoes),
      desligamentos = sum(desligamentos),
      saldo = sum(saldo),
      .groups = "drop"
    )

  if (any(caged_anual$saldo != caged_anual$admissoes - caged_anual$desligamentos)) {
    stop("Inconsistencia contabil: saldo != admissoes - desligamentos.", call. = FALSE)
  }

  rais_lag <- rais |>
    dplyr::filter(!is.na(code_muni), ano %in% (anos_painel - 1L)) |>
    dplyr::transmute(
      code_muni = as.integer(code_muni),
      ano = as.integer(ano) + 1L,
      clt_tm1 = as.numeric(vinculos_ativos_clt),
      total_tm1 = as.numeric(vinculos_ativos)
    )

  rais_fixo <- rais |>
    dplyr::filter(!is.na(code_muni), ano == as.integer(ano_estoque_fixo)) |>
    dplyr::transmute(
      code_muni = as.integer(code_muni),
      clt_fixo = as.numeric(vinculos_ativos_clt)
    )

  if (anyDuplicated(paste(rais_lag$code_muni, rais_lag$ano))) {
    stop("Chave (code_muni, ano) duplicada na RAIS defasada.", call. = FALSE)
  }
  if (anyDuplicated(rais_fixo$code_muni)) {
    stop("Chave code_muni duplicada na RAIS de ano fixo.", call. = FALSE)
  }

  # Classificacao dos municipios em relacao ao tratamento na janela
  vig <- tz_limpo$vigentes
  cod_encerradas <- tz_limpo$encerradas$code_muni
  cod_ja_tratados <- vig$code_muni[vig$ano_inicio <= ano_min]
  cod_tipo_excl <- if (length(excluir_tipos) > 0L) {
    vig$code_muni[vig$tipo %in% excluir_tipos]
  } else {
    integer()
  }
  cod_pos_janela <- vig$code_muni[vig$ano_inicio > ano_max]

  muni_elegiveis <- covs |>
    dplyr::left_join(
      vig |> dplyr::select(code_muni, ano_inicio, tipo),
      by = "code_muni"
    ) |>
    dplyr::mutate(
      status_tz = dplyr::case_when(
        code_muni %in% cod_encerradas ~ "encerrada",
        code_muni %in% cod_ja_tratados ~ "ja_tratado_pre_janela",
        code_muni %in% cod_tipo_excl ~ "tipo_excluido",
        isTRUE(excluir_coorte_pos) & code_muni %in% cod_pos_janela ~ "pos_janela_excluido",
        code_muni %in% excluir_munis ~ "excluido_sensibilidade",
        !is.na(ano_inicio) & ano_inicio > ano_min & ano_inicio <= ano_max ~ "tratado_janela",
        !is.na(ano_inicio) & ano_inicio > ano_max ~ "controle_pos_janela",
        TRUE ~ "nunca_tratado"
      )
    )

  n_inicial <- nrow(muni_elegiveis)
  muni_apos_tz <- muni_elegiveis |>
    dplyr::filter(status_tz %in% c("tratado_janela", "controle_pos_janela", "nunca_tratado")) |>
    dplyr::mutate(
      g_trat = ifelse(status_tz == "tratado_janela", as.integer(ano_inicio), 0L),
      tratado = as.integer(g_trat > 0L)
    )

  muni_apos_covs <- muni_apos_tz |>
    dplyr::filter(
      !is.na(log_pib_pc),
      !is.na(autonomia),
      !is.na(investimento)
    )

  grade <- tidyr::expand_grid(
    code_muni = muni_apos_covs$code_muni,
    ano = as.integer(anos_painel)
  ) |>
    dplyr::left_join(muni_apos_covs, by = "code_muni") |>
    dplyr::left_join(caged_anual, by = c("code_muni", "ano")) |>
    dplyr::left_join(rais_lag, by = c("code_muni", "ano")) |>
    dplyr::left_join(rais_fixo, by = "code_muni") |>
    dplyr::mutate(
      # Ausencia ou estoque zero gera NA, nunca 0 ou Inf
      taxa_saldo = ifelse(!is.na(saldo) & !is.na(clt_tm1) & clt_tm1 > 0, (saldo / clt_tm1) * 100, NA_real_),
      taxa_admissoes = ifelse(!is.na(admissoes) & !is.na(clt_tm1) & clt_tm1 > 0, (admissoes / clt_tm1) * 100, NA_real_),
      taxa_desligamentos = ifelse(!is.na(desligamentos) & !is.na(clt_tm1) & clt_tm1 > 0, (desligamentos / clt_tm1) * 100, NA_real_),
      taxa_saldo_fixo = ifelse(!is.na(saldo) & !is.na(clt_fixo) & clt_fixo > 0, (saldo / clt_fixo) * 100, NA_real_),
      log_admissoes = ifelse(!is.na(admissoes) & admissoes > 0, log(admissoes), NA_real_),
      log_desligamentos = ifelse(!is.na(desligamentos) & desligamentos > 0, log(desligamentos), NA_real_)
    )

  munis_completos <- grade |>
    dplyr::group_by(code_muni) |>
    dplyr::summarise(
      completo = dplyr::n() == n_anos &&
        all(!is.na(taxa_saldo)) &&
        all(!is.na(taxa_admissoes)) &&
        all(!is.na(taxa_desligamentos)),
      .groups = "drop"
    ) |>
    dplyr::filter(completo) |>
    dplyr::pull(code_muni)

  painel <- grade |>
    dplyr::filter(code_muni %in% munis_completos) |>
    dplyr::arrange(code_muni, ano)

  if (nrow(painel) == 0L) {
    stop("Painel resultante vazio apos filtros.", call. = FALSE)
  }
  if (anyDuplicated(paste(painel$code_muni, painel$ano))) {
    stop("Duplicidade na chave (code_muni, ano) do painel final.", call. = FALSE)
  }
  contagem_anos <- painel |>
    dplyr::count(code_muni)
  if (any(contagem_anos$n != n_anos)) {
    stop("Painel final nao esta estritamente balanceado.", call. = FALSE)
  }
  if (any(!is.finite(painel$taxa_saldo))) {
    stop("Valores nao finitos em taxa_saldo no painel final.", call. = FALSE)
  }

  funil <- tibble::tibble(
    etapa = c(
      "Municípios oficiais geobr (2022)",
      "(-) Encerradas (aba encerradas)",
      "(-) Já tratados antes/no início da janela",
      "(-) Outros filtros de amostra (modal/pós-janela/RAIS)",
      "Elegíveis após filtros de tratamento",
      "Com covariáveis completas no baseline (PIB + Autonomia + Investimento)",
      "Painel anual estritamente balanceado (CAGED + RAIS CLT t-1 > 0)"
    ),
    n_municipios = c(
      n_inicial,
      -sum(muni_elegiveis$status_tz == "encerrada"),
      -sum(muni_elegiveis$status_tz == "ja_tratado_pre_janela"),
      -sum(muni_elegiveis$status_tz %in% c("tipo_excluido", "pos_janela_excluido", "excluido_sensibilidade")),
      nrow(muni_apos_tz),
      nrow(muni_apos_covs),
      dplyr::n_distinct(painel$code_muni)
    ),
    n_tratados = c(
      sum(muni_elegiveis$status_tz == "tratado_janela"),
      0L,
      0L,
      0L,
      sum(muni_apos_tz$tratado == 1L),
      sum(muni_apos_covs$tratado == 1L),
      dplyr::n_distinct(painel$code_muni[painel$tratado == 1L])
    )
  )

  list(
    painel = painel,
    funil = funil
  )
}

# ------------------------------------------------------------------------------
# 4. Matching (CEM e PSM) e diagnóstico de balanceamento
# ------------------------------------------------------------------------------

extrair_cross_section_municipios <- function(painel) {
  painel |>
    dplyr::distinct(
      code_muni,
      name_muni,
      code_state,
      abbrev_state,
      regiao,
      g_trat,
      tratado,
      pib_pc_base,
      log_pib_pc,
      autonomia,
      investimento,
      pop_base,
      log_pop
    )
}

criar_grade_l1 <- function(df_muni, vars = COVS_MODELO, k_bins = 5L) {
  stats::setNames(
    lapply(vars, function(v) {
      br <- unique(stats::quantile(
        df_muni[[v]],
        probs = seq(0, 1, length.out = k_bins + 1L),
        na.rm = TRUE
      ))
      br[1L] <- -Inf
      br[length(br)] <- Inf
      br
    }),
    vars
  )
}

calcular_l1_multivariado <- function(
  df_muni,
  vars = COVS_MODELO,
  k_bins = 5L,
  col_tratado = "tratado",
  col_peso = NULL,
  breaks_list = NULL
) {
  if (is.null(breaks_list)) {
    breaks_list <- criar_grade_l1(df_muni, vars = vars, k_bins = k_bins)
  }
  celulas <- lapply(vars, function(v) {
    cut(df_muni[[v]], breaks = breaks_list[[v]], include.lowest = TRUE)
  })
  estrato <- do.call(paste, c(celulas, sep = "|"))

  pesos <- if (is.null(col_peso)) rep(1, nrow(df_muni)) else df_muni[[col_peso]]
  trat <- df_muni[[col_tratado]] == 1L

  f_trat <- tapply(pesos[trat], estrato[trat], sum)
  f_ctrl <- tapply(pesos[!trat], estrato[!trat], sum)

  estratos_todos <- union(names(f_trat), names(f_ctrl))
  p_trat <- setNames(rep(0, length(estratos_todos)), estratos_todos)
  p_ctrl <- setNames(rep(0, length(estratos_todos)), estratos_todos)
  p_trat[names(f_trat)] <- as.numeric(f_trat) / sum(pesos[trat])
  p_ctrl[names(f_ctrl)] <- as.numeric(f_ctrl) / sum(pesos[!trat])

  0.5 * sum(abs(p_trat - p_ctrl))
}

extrair_tabela_balanceamento <- function(match_obj, df_muni, metodo_rotulo, k_bins = 5L) {
  bt <- cobalt::bal.tab(
    match_obj,
    stats = c("m", "v"),
    un = TRUE,
    thresholds = c(m = 0.1)
  )

  bal_df <- tibble::as_tibble(bt$Balance, rownames = "variavel") |>
    dplyr::filter(variavel != "distance") |>
    dplyr::transmute(
      metodo = metodo_rotulo,
      variavel = variavel,
      smd_bruto = as.numeric(Diff.Un),
      smd_ajustado = as.numeric(Diff.Adj),
      razao_var_bruta = as.numeric(V.Ratio.Un),
      razao_var_ajustada = as.numeric(V.Ratio.Adj),
      equilibrado_01 = abs(smd_ajustado) < 0.1
    )

  df_w <- df_muni |>
    dplyr::mutate(peso_tmp = match_obj$weights)
  # Grade fixa calculada na amostra bruta para comparar L1 bruto e ajustado nas mesmas celulas
  grade_fixa <- criar_grade_l1(df_w, vars = COVS_MODELO, k_bins = k_bins)
  l1_bruto <- calcular_l1_multivariado(
    df_w, vars = COVS_MODELO, col_peso = NULL, breaks_list = grade_fixa
  )
  l1_ajustado <- calcular_l1_multivariado(
    df_w |> dplyr::filter(peso_tmp > 0),
    vars = COVS_MODELO,
    col_peso = "peso_tmp",
    breaks_list = grade_fixa
  )

  nn <- summary(match_obj)$nn
  list(
    tabela = bal_df,
    bal_tab = bt,
    l1_bruto = l1_bruto,
    l1_ajustado = l1_ajustado,
    n_trat_total = as.integer(nn["All", "Treated"]),
    n_trat_retidos = as.integer(nn["Matched", "Treated"]),
    n_ctrl_total = as.integer(nn["All", "Control"]),
    n_ctrl_retidos = as.integer(nn["Matched", "Control"]),
    ess_ctrl = as.numeric(nn["Matched (ESS)", "Control"])
  )
}

anexar_pesos_ao_painel <- function(painel, df_pesos) {
  if (anyNA(df_pesos$peso_matching) || any(df_pesos$peso_matching < 0)) {
    stop("Pesos de matching invalidos (NA ou negativos).", call. = FALSE)
  }

  retidos <- df_pesos |>
    dplyr::filter(peso_matching > 0)

  if (any(abs(retidos$peso_matching[retidos$tratado == 1L] - 1) > 1e-8)) {
    stop("Tratados retidos no ATT devem ter peso igual a 1.", call. = FALSE)
  }

  painel_w <- painel |>
    dplyr::inner_join(
      retidos |> dplyr::select(code_muni, peso_matching),
      by = "code_muni"
    )

  # Confirma constancia temporal do peso por municipio (exigencia do did::att_gt)
  var_peso <- painel_w |>
    dplyr::group_by(code_muni) |>
    dplyr::summarise(n_pesos = dplyr::n_distinct(peso_matching), .groups = "drop")
  if (any(var_peso$n_pesos != 1L)) {
    stop("Peso de matching varia no tempo dentro de um mesmo municipio.", call. = FALSE)
  }

  painel_w
}

executar_matching_cem <- function(painel, k_quantis = 5L, seed = 20261220L) {
  set.seed(seed)
  df_muni <- extrair_cross_section_municipios(painel)
  cut_spec <- stats::setNames(
    as.list(rep(paste0("q", as.integer(k_quantis)), length(COVS_MODELO))),
    COVS_MODELO
  )

  m_cem <- MatchIt::matchit(
    formula = stats::as.formula(
      paste("tratado ~", paste(COVS_MODELO, collapse = " + "))
    ),
    data = df_muni,
    method = "cem",
    cutpoints = cut_spec,
    estimand = "ATT"
  )

  df_pesos <- df_muni |>
    dplyr::mutate(peso_matching = as.numeric(m_cem$weights))

  bal <- extrair_tabela_balanceamento(
    m_cem,
    df_muni,
    metodo_rotulo = sprintf("CEM (q%d)", k_quantis),
    k_bins = k_quantis
  )

  list(
    match_obj = m_cem,
    painel = anexar_pesos_ao_painel(painel, df_pesos),
    balanceamento = bal,
    n_estratos_pareados = length(unique(stats::na.omit(m_cem$subclass)))
  )
}

executar_matching_psm <- function(
  painel,
  caliper = 0.2,
  ratio = 1L,
  k_bins_l1 = 5L,
  seed = 20261220L
) {
  set.seed(seed)
  df_muni <- extrair_cross_section_municipios(painel)

  m_psm <- MatchIt::matchit(
    formula = stats::as.formula(
      paste("tratado ~", paste(COVS_MODELO, collapse = " + "))
    ),
    data = df_muni,
    method = "nearest",
    distance = "glm",
    link = "logit",
    ratio = as.integer(ratio),
    caliper = caliper,
    estimand = "ATT"
  )

  df_pesos <- df_muni |>
    dplyr::mutate(peso_matching = as.numeric(m_psm$weights))

  bal <- extrair_tabela_balanceamento(
    m_psm,
    df_muni,
    metodo_rotulo = sprintf("PSM (logit, 1:%d, caliper %.1f)", ratio, caliper),
    k_bins = k_bins_l1
  )

  list(
    match_obj = m_psm,
    painel = anexar_pesos_ao_painel(painel, df_pesos),
    balanceamento = bal
  )
}

# ------------------------------------------------------------------------------
# 5. Estimação Staggered DiD (Callaway & Sant'Anna) e extração de coeficientes
# ------------------------------------------------------------------------------

estimar_did_cs <- function(
  painel_est,
  yname = "taxa_saldo",
  xformla = ~ log_pib_pc + autonomia + investimento,
  control_group = "nevertreated",
  weightsname = "peso_matching",
  est_method = "dr",
  base_period = "universal",
  anticipation = 0L,
  biters = 1000L,
  seed = 20261220L
) {
  if (!yname %in% names(painel_est)) {
    stop("Desfecho ausente no painel: ", yname, call. = FALSE)
  }

  # Garante painel balanceado caso algum desfecho alternativo (ex.: log_admissoes) tenha NA
  n_anos <- dplyr::n_distinct(painel_est$ano)
  munis_validos <- painel_est |>
    dplyr::group_by(code_muni) |>
    dplyr::summarise(
      ok = dplyr::n() == n_anos && all(is.finite(.data[[yname]])),
      .groups = "drop"
    ) |>
    dplyr::filter(ok) |>
    dplyr::pull(code_muni)

  dados_did <- painel_est |>
    dplyr::filter(code_muni %in% munis_validos) |>
    dplyr::arrange(code_muni, ano) |>
    as.data.frame()

  if (!is.null(weightsname) && !weightsname %in% names(dados_did)) {
    stop("Coluna de peso ausente no painel: ", weightsname, call. = FALSE)
  }

  set.seed(seed)
  mp <- suppressWarnings(
    did::att_gt(
      yname = yname,
      tname = "ano",
      idname = "code_muni",
      gname = "g_trat",
      xformla = xformla,
      data = dados_did,
      panel = TRUE,
      allow_unbalanced_panel = FALSE,
      control_group = control_group,
      anticipation = as.integer(anticipation),
      weightsname = weightsname,
      alp = 0.05,
      bstrap = TRUE,
      cband = TRUE,
      biters = as.integer(biters),
      clustervars = "code_muni",
      est_method = est_method,
      base_period = base_period,
      print_details = FALSE
    )
  )

  # Re-fixa a semente para o bootstrap das agregacoes
  set.seed(seed)
  agg_simple <- did::aggte(mp, type = "simple", na.rm = TRUE, bstrap = TRUE, cband = TRUE, biters = as.integer(biters))
  set.seed(seed)
  agg_dynamic <- did::aggte(mp, type = "dynamic", na.rm = TRUE, bstrap = TRUE, cband = TRUE, biters = as.integer(biters))
  set.seed(seed)
  agg_group <- did::aggte(mp, type = "group", na.rm = TRUE, bstrap = TRUE, cband = TRUE, biters = as.integer(biters))
  set.seed(seed)
  agg_calendar <- did::aggte(mp, type = "calendar", na.rm = TRUE, bstrap = TRUE, cband = TRUE, biters = as.integer(biters))

  p_wald <- if (!is.null(mp$Wpval) && length(mp$Wpval) > 0L) {
    as.numeric(mp$Wpval)[1]
  } else {
    NA_real_
  }

  list(
    mp = mp,
    simple = agg_simple,
    dynamic = agg_dynamic,
    group = agg_group,
    calendar = agg_calendar,
    p_pretrend_wald = p_wald,
    n_tratados = dplyr::n_distinct(dados_did$code_muni[dados_did$g_trat > 0L]),
    n_controles = dplyr::n_distinct(dados_did$code_muni[dados_did$g_trat == 0L]),
    n_obs = nrow(dados_did)
  )
}

extrair_tabelas_coeficientes <- function(res_did, especificacao, desfecho) {
  z_95 <- stats::qnorm(0.975)

  extrair_vetor <- function(agg_obj, tipo_nome) {
    crit <- if (!is.null(agg_obj$crit.val.egt) && is.finite(agg_obj$crit.val.egt)) {
      as.numeric(agg_obj$crit.val.egt)
    } else {
      z_95
    }
    att <- as.numeric(agg_obj$att.egt)
    ep <- as.numeric(agg_obj$se.egt)
    ic_inf <- att - crit * ep
    ic_sup <- att + crit * ep
    tibble::tibble(
      especificacao = especificacao,
      desfecho = desfecho,
      tipo = tipo_nome,
      termo = as.integer(agg_obj$egt),
      att = att,
      ep = ep,
      crit_simultaneo = crit,
      ic_inf = ic_inf,
      ic_sup = ic_sup,
      ic_pontual_inf = att - z_95 * ep,
      ic_pontual_sup = att + z_95 * ep,
      sig_95 = !is.na(ic_inf) & !is.na(ic_sup) & (ic_inf > 0 | ic_sup < 0)
    )
  }

  s_att <- as.numeric(res_did$simple$overall.att)
  s_ep <- as.numeric(res_did$simple$overall.se)
  d_att <- as.numeric(res_did$dynamic$overall.att)
  d_ep <- as.numeric(res_did$dynamic$overall.se)

  resumo <- tibble::tibble(
    especificacao = especificacao,
    desfecho = desfecho,
    att_simples = s_att,
    ep_simples = s_ep,
    ic_simples_inf = s_att - z_95 * s_ep,
    ic_simples_sup = s_att + z_95 * s_ep,
    sig_simples_95 = !is.na(s_ep) & ((s_att - z_95 * s_ep) > 0 | (s_att + z_95 * s_ep) < 0),
    att_dinamico = d_att,
    ep_dinamico = d_ep,
    ic_dinamico_inf = d_att - z_95 * d_ep,
    ic_dinamico_sup = d_att + z_95 * d_ep,
    p_pretrend_wald = res_did$p_pretrend_wald,
    n_tratados = res_did$n_tratados,
    n_controles = res_did$n_controles,
    n_obs = res_did$n_obs
  )

  list(
    resumo = resumo,
    dinamico = extrair_vetor(res_did$dynamic, "dynamic"),
    coorte = extrair_vetor(res_did$group, "group"),
    calendario = extrair_vetor(res_did$calendar, "calendar")
  )
}

criar_modelo_modelsummary <- function(
  modelo_item,
  matching_rotulo,
  controle_rotulo,
  estimador_rotulo = "DR (3 covs)",
  incluir_event_study = FALSE
) {
  r <- modelo_item$tabs$resumo
  p_simples <- 2 * stats::pnorm(-abs(r$att_simples / r$ep_simples))
  p_dinamico <- 2 * stats::pnorm(-abs(r$att_dinamico / r$ep_dinamico))

  tidy_base <- data.frame(
    term = c("ATT Simples", "ATT Dinâmico (Pós)"),
    estimate = c(r$att_simples, r$att_dinamico),
    std.error = c(r$ep_simples, r$ep_dinamico),
    p.value = c(p_simples, p_dinamico),
    conf.low = c(r$ic_simples_inf, r$ic_dinamico_inf),
    conf.high = c(r$ic_simples_sup, r$ic_dinamico_sup),
    stringsAsFactors = FALSE
  )

  if (isTRUE(incluir_event_study)) {
    es <- modelo_item$tabs$dinamico |>
      dplyr::filter(termo != -1L, !is.na(ep))
    p_es <- 2 * stats::pnorm(-abs(es$att / es$ep))
    tidy_es <- data.frame(
      term = sprintf("Evento e = %+d", es$termo),
      estimate = es$att,
      std.error = es$ep,
      p.value = p_es,
      conf.low = es$ic_inf,
      conf.high = es$ic_sup,
      stringsAsFactors = FALSE
    )
    tidy_base <- rbind(tidy_base, tidy_es)
  }

  glance_df <- data.frame(
    matching = matching_rotulo,
    estimador = estimador_rotulo,
    controle = controle_rotulo,
    p_pretrend_wald = r$p_pretrend_wald,
    n_tratados = as.integer(r$n_tratados),
    n_controles = as.integer(r$n_controles),
    n_obs = as.integer(r$n_obs),
    stringsAsFactors = FALSE
  )

  structure(
    list(tidy = tidy_base, glance = glance_df),
    class = "modelsummary_list"
  )
}

renderizar_modelsummary <- function(
  lista_modelos,
  titulo = NULL,
  notas = NULL,
  output = "markdown"
) {
  op_ant <- options(modelsummary_factory_markdown = "kableExtra")
  on.exit(options(op_ant), add = TRUE)

  gof_mapa <- tibble::tribble(
    ~raw,              ~clean,                     ~fmt,
    "matching",        "Matching",                 0,
    "estimador",       "Estimador DiD",            0,
    "controle",        "Grupo de controle",        0,
    "p_pretrend_wald", "p-valor Wald pré-tend.",   4,
    "n_tratados",      "N Municípios tratados",    0,
    "n_controles",     "N Municípios controle",    0,
    "n_obs",           "N Observações (muni×ano)", 0
  )

  modelsummary::modelsummary(
    models = lista_modelos,
    output = output,
    title = titulo,
    fmt = 3,
    stars = c("*" = 0.1, "**" = 0.05, "***" = 0.01),
    statistic = c("({std.error})", "[{conf.low}; {conf.high}]"),
    gof_map = gof_mapa,
    notes = notas
  )
}

exportar_tabela_artigo_modelsummary <- function(
  lista_modelos,
  caminho_tex,
  caminho_png = NULL,
  titulo = NULL,
  notas = NULL,
  largura_px = 1200L
) {
  dir.create(dirname(caminho_tex), recursive = TRUE, showWarnings = FALSE)

  gof_mapa <- tibble::tribble(
    ~raw,              ~clean,                     ~fmt,
    "matching",        "Matching",                 0,
    "estimador",       "Estimador DiD",            0,
    "controle",        "Grupo de controle",        0,
    "p_pretrend_wald", "p-valor Wald pré-tend.",   4,
    "n_tratados",      "N Municípios tratados",    0,
    "n_controles",     "N Municípios controle",    0,
    "n_obs",           "N Observações (muni×ano)", 0
  )

  # Exporta versao LaTeX padrao artigo (booktabs puro, sem dependencia obrigatoria de siunitx)
  op_tex <- options(
    modelsummary_factory_latex = "kableExtra",
    modelsummary_format_numeric_latex = "plain"
  )
  on.exit(options(op_tex), add = TRUE)

  modelsummary::modelsummary(
    models = lista_modelos,
    output = caminho_tex,
    title = titulo,
    fmt = 3,
    stars = c("*" = 0.1, "**" = 0.05, "***" = 0.01),
    statistic = c("({std.error})", "[{conf.low}; {conf.high}]"),
    gof_map = gof_mapa,
    notes = notas
  )

  if (!file.exists(caminho_tex) || file.size(caminho_tex) <= 0) {
    stop("Falha ao exportar tabela LaTeX: ", caminho_tex, call. = FALSE)
  }

  # Exporta imagem PNG em estilo artigo (tipografia serifada + regras booktabs via tinytable)
  if (!is.null(caminho_png)) {
    dir.create(dirname(caminho_png), recursive = TRUE, showWarnings = FALSE)
    op_def <- options(modelsummary_factory_default = "tinytable")
    on.exit(options(op_def), add = TRUE)

    tab_tt <- modelsummary::modelsummary(
      models = lista_modelos,
      output = "tinytable",
      title = titulo,
      fmt = 3,
      stars = c("*" = 0.1, "**" = 0.05, "***" = 0.01),
      statistic = c("({std.error})", "[{conf.low}; {conf.high}]"),
      gof_map = gof_mapa,
      notes = notas
    )

    tinytable::save_tt(tab_tt, output = caminho_png, overwrite = TRUE)

    if (!file.exists(caminho_png) || file.size(caminho_png) <= 0) {
      stop("Falha ao exportar imagem PNG da tabela: ", caminho_png, call. = FALSE)
    }
  }

  invisible(list(tex = caminho_tex, png = caminho_png))
}

# ------------------------------------------------------------------------------
# 6. Gráficos padronizados (Love plot, Event Study e comparação de modelos)
# ------------------------------------------------------------------------------

plotar_love_plot <- function(tabela_bal_cem, tabela_bal_psm) {
  rotulos <- c(
    log_pib_pc = "Log(PIB per capita)",
    autonomia = "IFGF Autonomia",
    investimento = "IFGF Investimento"
  )

  df_plot <- dplyr::bind_rows(
    tabela_bal_cem |>
      dplyr::transmute(variavel, amostra = "Bruto (sem matching)", smd = smd_bruto),
    tabela_bal_cem |>
      dplyr::transmute(variavel, amostra = "CEM (quintis)", smd = smd_ajustado),
    tabela_bal_psm |>
      dplyr::transmute(variavel, amostra = "PSM (logit)", smd = smd_ajustado)
  ) |>
    dplyr::mutate(
      variavel_rotulo = factor(rotulos[variavel], levels = rev(unname(rotulos))),
      amostra = factor(
        amostra,
        levels = c("Bruto (sem matching)", "PSM (logit)", "CEM (quintis)")
      )
    )

  ggplot2::ggplot(df_plot, ggplot2::aes(x = smd, y = variavel_rotulo, color = amostra, shape = amostra)) +
    ggplot2::geom_vline(xintercept = 0, color = "grey30", linewidth = 0.5) +
    ggplot2::geom_vline(xintercept = c(-0.1, 0.1), linetype = "dashed", color = "firebrick", linewidth = 0.5) +
    ggplot2::geom_point(size = 3.2, position = ggplot2::position_dodge(width = 0.25)) +
    ggplot2::scale_color_manual(
      values = c(
        "Bruto (sem matching)" = "#B2182B",
        "PSM (logit)" = "#2166AC",
        "CEM (quintis)" = "#1B7837"
      )
    ) +
    ggplot2::labs(
      title = "Equilíbrio de Covariáveis Pré-Tratamento (Média 2017–2019)",
      subtitle = "Diferença padronizada de médias (SMD); linhas tracejadas em ±0,10",
      x = "Diferença Padronizada de Médias (SMD)",
      y = NULL,
      color = "Amostra",
      shape = "Amostra"
    ) +
    ggplot2::theme_minimal(base_size = 11) +
    ggplot2::theme(legend.position = "bottom")
}

plotar_event_study <- function(
  df_dinamico,
  titulo = "Event Study — Callaway & Sant'Anna (CEM + Doubly Robust)",
  subtitulo = "IC simultâneo de 95% (bootstrap multiplicativo, ref. e = -1)",
  eixo_y = "Efeito estimado (p.p.)"
) {
  df_p <- df_dinamico |>
    dplyr::mutate(
      periodo = factor(
        ifelse(termo < 0L, "Pré-tratamento", "Pós-tratamento"),
        levels = c("Pré-tratamento", "Pós-tratamento")
      ),
      ic_inf_plot = ifelse(is.na(ic_inf), att, ic_inf),
      ic_sup_plot = ifelse(is.na(ic_sup), att, ic_sup)
    )

  ggplot2::ggplot(df_p, ggplot2::aes(x = termo, y = att, color = periodo)) +
    ggplot2::geom_hline(yintercept = 0, color = "grey35", linewidth = 0.5) +
    ggplot2::geom_vline(xintercept = -0.5, linetype = "dashed", color = "grey45", linewidth = 0.5) +
    ggplot2::geom_errorbar(
      ggplot2::aes(ymin = ic_inf_plot, ymax = ic_sup_plot),
      width = 0.22,
      linewidth = 0.7
    ) +
    ggplot2::geom_point(size = 2.8) +
    ggplot2::scale_x_continuous(breaks = sort(unique(df_p$termo))) +
    ggplot2::scale_color_manual(
      values = c("Pré-tratamento" = "#4575B4", "Pós-tratamento" = "#D73027")
    ) +
    ggplot2::labs(
      title = titulo,
      subtitle = subtitulo,
      x = "Anos relativos à adoção da Tarifa Zero (e = t − g)",
      y = eixo_y,
      color = NULL
    ) +
    ggplot2::theme_minimal(base_size = 11) +
    ggplot2::theme(legend.position = "bottom")
}

plotar_comparacao_event_studies <- function(df_dinamico_comp, titulo = "Event Study Comparativo: CEM vs. PSM vs. Sem Matching") {
  df_p <- df_dinamico_comp |>
    dplyr::mutate(
      ic_inf_plot = ifelse(is.na(ic_inf), att, ic_inf),
      ic_sup_plot = ifelse(is.na(ic_sup), att, ic_sup)
    )

  ggplot2::ggplot(df_p, ggplot2::aes(x = termo, y = att, color = especificacao, shape = especificacao)) +
    ggplot2::geom_hline(yintercept = 0, color = "grey35", linewidth = 0.5) +
    ggplot2::geom_vline(xintercept = -0.5, linetype = "dashed", color = "grey45", linewidth = 0.5) +
    ggplot2::geom_errorbar(
      ggplot2::aes(ymin = ic_inf_plot, ymax = ic_sup_plot),
      width = 0.2,
      linewidth = 0.6,
      position = ggplot2::position_dodge(width = 0.35)
    ) +
    ggplot2::geom_point(size = 2.5, position = ggplot2::position_dodge(width = 0.35)) +
    ggplot2::scale_x_continuous(breaks = sort(unique(df_p$termo))) +
    ggplot2::scale_color_manual(
      values = c(
        "CEM (quintis) + DR [nevertreated]" = "#1B7837",
        "PSM (logit) + DR [nevertreated]" = "#2166AC",
        "Sem Matching + DR [nevertreated]" = "#B2182B"
      )
    ) +
    ggplot2::labs(
      title = titulo,
      subtitle = "Desfecho: Taxa líquida de movimentação do CAGED (p.p. sobre estoque CLT em t−1); IC simultâneo 95%",
      x = "Anos relativos à adoção da Tarifa Zero (e = t − g)",
      y = "ATT(e) em p.p.",
      color = "Especificação",
      shape = "Especificação"
    ) +
    ggplot2::theme_minimal(base_size = 11) +
    ggplot2::theme(legend.position = "bottom") +
    ggplot2::guides(color = ggplot2::guide_legend(nrow = 2))
}

# ------------------------------------------------------------------------------
# 7. Orquestração completa da análise (Principal + Robustez)
# ------------------------------------------------------------------------------

rodar_analise_completa <- function(usar_cache = FALSE, biters = 1000L, seed = 20261220L) {
  verificar_pacotes_analise()

  message("1/6 Baixando bases da release 'data' e cadastro TZ no Brasil...")
  bases <- baixar_assets_release(usar_cache = usar_cache)
  tz_bruto <- ler_tarifa_zero_gsheets(usar_cache = usar_cache)
  geo <- obter_referencia_geobr(ano = 2022L, usar_cache = usar_cache)

  message("2/6 Padronizando Tarifa Zero e diagnosticando RAIS CLT...")
  tz_limpo <- padronizar_tarifa_zero(tz_bruto$vigentes, tz_bruto$encerradas, geo)
  quedas_rais <- identificar_quedas_transitorias_rais(
    bases$rais,
    coluna = "vinculos_ativos_clt",
    anos_avaliados = 2019:2024
  )

  message("3/6 Montando painel principal Novo CAGED (2020-2025) e covariáveis (2017-2019)...")
  covs_1719 <- preparar_covariaveis_baseline(bases$pib, bases$firjan, geo, anos_base = 2017:2019)
  painel_princ <- montar_painel_caged_rais(
    caged = bases$caged,
    rais = bases$rais,
    covs = covs_1719,
    tz_limpo = tz_limpo,
    anos_painel = 2020:2025,
    serie_esperada = "novo",
    ano_estoque_fixo = 2019L
  )

  message("4/6 Executando CEM (quintis) e PSM (logit)...")
  res_cem <- executar_matching_cem(painel_princ$painel, k_quantis = 5L, seed = seed)
  res_psm <- executar_matching_psm(painel_princ$painel, caliper = 0.2, ratio = 1L, seed = seed)

  # Diagnostico descritivo de desequilibrio residual em porte e regiao apos CEM
  df_cem_muni <- res_cem$painel |>
    dplyr::distinct(code_muni, tratado, peso_matching, pop_base, log_pop, regiao)
  diag_residual <- df_cem_muni |>
    dplyr::group_by(tratado) |>
    dplyr::summarise(
      n = dplyr::n(),
      pop_mediana = stats::median(pop_base, na.rm = TRUE),
      log_pop_media_pond = stats::weighted.mean(log_pop, peso_matching, na.rm = TRUE),
      pct_se_sul_pond = stats::weighted.mean(regiao %in% c("Sudeste", "Sul"), peso_matching, na.rm = TRUE) * 100,
      .groups = "drop"
    )

  message("5/6 Estimando Callaway & Sant'Anna (principal + Event Study + bateria de robustez)...")
  rodar_espec <- function(nome, painel_uso, yname, xformla, cg, wname, est_m = "dr") {
    est <- estimar_did_cs(
      painel_est = painel_uso,
      yname = yname,
      xformla = xformla,
      control_group = cg,
      weightsname = wname,
      est_method = est_m,
      base_period = "universal",
      anticipation = 0L,
      biters = biters,
      seed = seed
    )
    list(
      est = est,
      tabs = extrair_tabelas_coeficientes(est, especificacao = nome, desfecho = yname)
    )
  }

  x_3covs <- ~ log_pib_pc + autonomia + investimento

  # --- Principal: 3 desfechos do CAGED (CEM + DR + nevertreated) ---
  m_princ_saldo <- rodar_espec("CEM (quintis) + DR [nevertreated]", res_cem$painel, "taxa_saldo", x_3covs, "nevertreated", "peso_matching")
  m_princ_adm <- rodar_espec("CEM (quintis) + DR [nevertreated]", res_cem$painel, "taxa_admissoes", x_3covs, "nevertreated", "peso_matching")
  m_princ_desl <- rodar_espec("CEM (quintis) + DR [nevertreated]", res_cem$painel, "taxa_desligamentos", x_3covs, "nevertreated", "peso_matching")

  # --- Robustez 1: Controle notyettreated e CEM puro (xformla = ~ 1) ---
  m_cem_nyt <- rodar_espec("CEM (quintis) + DR [notyettreated]", res_cem$painel, "taxa_saldo", x_3covs, "notyettreated", "peso_matching")
  m_cem_puro <- rodar_espec("CEM (quintis) ponderado puro [x = ~1]", res_cem$painel, "taxa_saldo", ~ 1, "nevertreated", "peso_matching", est_m = "reg")

  # --- Robustez 2: PSM (nevertreated e notyettreated) ---
  m_psm_nt <- rodar_espec("PSM (logit) + DR [nevertreated]", res_psm$painel, "taxa_saldo", x_3covs, "nevertreated", "peso_matching")
  m_psm_nyt <- rodar_espec("PSM (logit) + DR [notyettreated]", res_psm$painel, "taxa_saldo", x_3covs, "notyettreated", "peso_matching")

  # --- Robustez 3: Sem Matching (nevertreated e notyettreated) ---
  m_raw_nt <- rodar_espec("Sem Matching + DR [nevertreated]", painel_princ$painel, "taxa_saldo", x_3covs, "nevertreated", NULL)
  m_raw_nyt <- rodar_espec("Sem Matching + DR [notyettreated]", painel_princ$painel, "taxa_saldo", x_3covs, "notyettreated", NULL)

  # --- Robustez 4: Desfechos alternativos (denom fixo 2019 e logs) ---
  m_fixo19 <- rodar_espec("CEM + DR [denominador CLT fixo 2019]", res_cem$painel, "taxa_saldo_fixo", x_3covs, "nevertreated", "peso_matching")
  m_log_adm <- rodar_espec("CEM + DR [log(admissoes)]", res_cem$painel, "log_admissoes", x_3covs, "nevertreated", "peso_matching")
  m_log_desl <- rodar_espec("CEM + DR [log(desligamentos)]", res_cem$painel, "log_desligamentos", x_3covs, "nevertreated", "peso_matching")

  # --- Robustez 5: Filtros de amostra (sem atipicos, sem coorte 2026, sem quedas RAIS) ---
  painel_sem_atip <- montar_painel_caged_rais(
    bases$caged, bases$rais, covs_1719, tz_limpo,
    anos_painel = 2020:2025, serie_esperada = "novo", ano_estoque_fixo = 2019L,
    excluir_tipos = c("Metrô/VLT", "Ônibus intermunicipal")
  )
  cem_sem_atip <- executar_matching_cem(painel_sem_atip$painel, k_quantis = 5L, seed = seed)
  m_sem_atip <- rodar_espec("CEM + DR [sem Teresina e Sta. Clara d'Oeste]", cem_sem_atip$painel, "taxa_saldo", x_3covs, "nevertreated", "peso_matching")

  painel_sem_2026 <- montar_painel_caged_rais(
    bases$caged, bases$rais, covs_1719, tz_limpo,
    anos_painel = 2020:2025, serie_esperada = "novo", ano_estoque_fixo = 2019L,
    excluir_coorte_pos = TRUE
  )
  cem_sem_2026 <- executar_matching_cem(painel_sem_2026$painel, k_quantis = 5L, seed = seed)
  m_sem_2026 <- rodar_espec("CEM + DR [sem coorte 2026 no controle]", cem_sem_2026$painel, "taxa_saldo", x_3covs, "nevertreated", "peso_matching")

  painel_sem_quedas <- montar_painel_caged_rais(
    bases$caged, bases$rais, covs_1719, tz_limpo,
    anos_painel = 2020:2025, serie_esperada = "novo", ano_estoque_fixo = 2019L,
    excluir_munis = quedas_rais$municipios_afetados
  )
  cem_sem_quedas <- executar_matching_cem(painel_sem_quedas$painel, k_quantis = 5L, seed = seed)
  m_sem_quedas <- rodar_espec("CEM + DR [sem quedas transitorias RAIS CLT]", cem_sem_quedas$painel, "taxa_saldo", x_3covs, "nevertreated", "peso_matching")

  # --- Robustez 6: Painel historico separado — Antigo CAGED (2013-2019, baseline 2013) ---
  message("6/6 Estimando robustez historica separada (Antigo CAGED 2013-2019)...")
  covs_2013 <- preparar_covariaveis_baseline(bases$pib, bases$firjan, geo, anos_base = 2013L)
  painel_antigo <- montar_painel_caged_rais(
    bases$caged, bases$rais, covs_2013, tz_limpo,
    anos_painel = 2013:2019, serie_esperada = "antigo", ano_estoque_fixo = 2013L
  )
  cem_antigo <- executar_matching_cem(painel_antigo$painel, k_quantis = 4L, seed = seed)
  m_antigo <- rodar_espec("Antigo CAGED 2013-2019 [CEM q4 + DR]", cem_antigo$painel, "taxa_saldo", x_3covs, "nevertreated", "peso_matching")

  modelos <- list(
    principal_saldo = m_princ_saldo,
    principal_admissoes = m_princ_adm,
    principal_desligamentos = m_princ_desl,
    cem_notyettreated = m_cem_nyt,
    cem_puro = m_cem_puro,
    psm_nevertreated = m_psm_nt,
    psm_notyettreated = m_psm_nyt,
    sem_matching_nevertreated = m_raw_nt,
    sem_matching_notyettreated = m_raw_nyt,
    denom_fixo_2019 = m_fixo19,
    log_admissoes = m_log_adm,
    log_desligamentos = m_log_desl,
    sem_atipicos = m_sem_atip,
    sem_coorte_2026 = m_sem_2026,
    sem_quedas_rais = m_sem_quedas,
    antigo_caged_2013_2019 = m_antigo
  )

  tabela_resumo_geral <- dplyr::bind_rows(lapply(modelos, function(x) x$tabs$resumo))
  tabela_dinamico_principal <- dplyr::bind_rows(
    m_princ_saldo$tabs$dinamico,
    m_princ_adm$tabs$dinamico,
    m_princ_desl$tabs$dinamico
  )
  tabela_dinamico_comparativo <- dplyr::bind_rows(
    m_princ_saldo$tabs$dinamico,
    m_psm_nt$tabs$dinamico,
    m_raw_nt$tabs$dinamico
  )

  list(
    data_extracao = tz_bruto$data_extracao,
    auditoria_tz = tz_limpo$auditoria,
    encerradas = tz_limpo$encerradas,
    quedas_rais = quedas_rais,
    funil_principal = painel_princ$funil,
    funil_antigo = painel_antigo$funil,
    coortes_principal = painel_princ$painel |>
      dplyr::filter(tratado == 1L) |>
      dplyr::distinct(code_muni, g_trat) |>
      dplyr::count(g_trat, name = "n_municipios"),
    coortes_antigo = painel_antigo$painel |>
      dplyr::filter(tratado == 1L) |>
      dplyr::distinct(code_muni, g_trat) |>
      dplyr::count(g_trat, name = "n_municipios"),
    cem = res_cem,
    psm = res_psm,
    cem_antigo = cem_antigo,
    diag_residual_cem = diag_residual,
    modelos = modelos,
    tabelas = list(
      resumo_geral = tabela_resumo_geral,
      dinamico_principal = tabela_dinamico_principal,
      dinamico_comparativo = tabela_dinamico_comparativo,
      coorte_principal = m_princ_saldo$tabs$coorte,
      calendario_principal = m_princ_saldo$tabs$calendario,
      dinamico_antigo = m_antigo$tabs$dinamico
    )
  )
}

# ------------------------------------------------------------------------------
# 8. Ponto de entrada CLI
# ------------------------------------------------------------------------------

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  usar_cache <- "--usar-cache" %in% args

  resultado <- rodar_analise_completa(usar_cache = usar_cache)

  cat("\n=== RESUMO DE BALANCEAMENTO (CEM vs PSM) ===\n")
  print(as.data.frame(dplyr::bind_rows(
    resultado$cem$balanceamento$tabela,
    resultado$psm$balanceamento$tabela
  )))
  cat(sprintf(
    "L1 multivariado -> Bruto: %.3f | CEM: %.3f (tratados %d/%d) | PSM: %.3f (tratados %d/%d)\n",
    resultado$cem$balanceamento$l1_bruto,
    resultado$cem$balanceamento$l1_ajustado,
    resultado$cem$balanceamento$n_trat_retidos,
    resultado$cem$balanceamento$n_trat_total,
    resultado$psm$balanceamento$l1_ajustado,
    resultado$psm$balanceamento$n_trat_retidos,
    resultado$psm$balanceamento$n_trat_total
  ))

  cat("\n=== EVENT STUDY PRINCIPAL (taxa_saldo — CEM + DR [nevertreated]) ===\n")
  print(as.data.frame(
    resultado$modelos$principal_saldo$tabs$dinamico |>
      dplyr::select(termo, att, ep, ic_inf, ic_sup, sig_95)
  ))

  cat("\n=== TABELA COMPARATIVA DE COEFICIENTES (PRINCIPAL + ROBUSTEZ) ===\n")
  print(as.data.frame(
    resultado$tabelas$resumo_geral |>
      dplyr::select(
        especificacao,
        desfecho,
        att_simples,
        ep_simples,
        ic_simples_inf,
        ic_simples_sup,
        p_pretrend_wald,
        n_tratados,
        n_controles
      )
  ))

  cat("\n=== TABELA MODELSUMMARY — RESULTADOS PRINCIPAIS ===\n")
  ms_princ <- list(
    "(1) Taxa Saldo" = criar_modelo_modelsummary(resultado$modelos$principal_saldo, "CEM (q5)", "nevertreated"),
    "(2) Taxa Admissões" = criar_modelo_modelsummary(resultado$modelos$principal_admissoes, "CEM (q5)", "nevertreated"),
    "(3) Taxa Desligamentos" = criar_modelo_modelsummary(resultado$modelos$principal_desligamentos, "CEM (q5)", "nevertreated")
  )
  print(renderizar_modelsummary(ms_princ))
}
