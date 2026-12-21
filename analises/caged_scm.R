# Estimação causal da Tarifa Zero sobre a movimentação formal do CAGED
# Estratégias:
#   1. Principal: Controle Sintético Aumentado com Pooling Parcial para adoção
#      escalonada (augsynth::multisynth — Ben-Michael, Feller & Rothstein, 2022)
#   2. Comparação: Controle Sintético Clássico empilhado (unit-by-unit SCM no
#      simplex via osqp — Abadie, Diamond & Hainmueller, 2010/2015)
#
# Executar da raiz do repositório:
#   Rscript analises/caged_scm.R
#   Rscript analises/caged_scm.R --usar-cache
#
# Fontes oficiais (lidas em memória/tempdir(), sem gravar dados no repositório):
#   - Release `data` de pedreirajr/av_imp_tz:
#       caged_movimentacoes_mensais.parquet
#       rais_estoque_anual_municipio.parquet
#       pib_municipal_per_capita.parquet
#       firjan_dados_longo_completo.parquet
#   - Planilha pública "TZ no Brasil" (Daniel Santini, FAU-USP / Harvard Dataverse
#     doi:10.7910/DVN/QD2E2P), lida via googlesheets4::gs4_deauth() SEM
#     necessidade de autenticação (abas `vigentes`, gid=1819998120, e
#     `encerradas`, gid=787273366):
#       https://docs.google.com/spreadsheets/d/10dHfQIlruRbNq7Ml9ENoUQmi06JOyaRN5wvz-jMrjkA/edit?gid=1819998120#gid=1819998120
#   - Referência territorial geobr (2022): read_municipality + lookup_muni.
#
# Decisões metodológicas:
#   - Respeito à quebra metodológica de 2020 (Antigo vs. Novo CAGED): painel
#     principal anual do Novo CAGED (2020-2025, coortes 2021-2025, 166 tratados)
#     com fixedeff = FALSE no multisynth (coorte 2021 tem T_pre = 1 em 2020);
#     robustez explícita em 2022-2025 (144 tratados, T_pre >= 2, fixedeff = TRUE)
#     e painel histórico separado do Antigo CAGED (2013-2019, coortes 2015-2019,
#     28 tratados, fixedeff = TRUE).
#   - Desfecho principal: taxa_saldo = (saldo / vinculos_ativos_clt_{t-1}) * 100,
#     com decomposição em taxa_admissoes e taxa_desligamentos e robustez em
#     taxa_saldo_fixo (estoque CLT fixo 2019), log(admissoes) e log(desligamentos).
#   - Pré-seleção Mahalanobis (K = 50): estritamente as 4 variáveis do guia
#     (log_pib_pc, autonomia, investimento na média 2017-2019 + taxa_saldo_pre).
#   - Exclusão integral das 11 experiências encerradas e isolamento do donor pool
#     (excluindo tratados anteriores e coorte pós-janela 2026).

REPO_GITHUB <- "pedreirajr/av_imp_tz"
RELEASE_TAG <- "data"
URL_TARIFA_ZERO <- paste0(
  "https://docs.google.com/spreadsheets/d/",
  "10dHfQIlruRbNq7Ml9ENoUQmi06JOyaRN5wvz-jMrjkA/",
  "edit?gid=1819998120#gid=1819998120"
)
GID_TZ_VIGENTES <- 1819998120L
GID_TZ_ENCERRADAS <- 787273366L

ASSETS_RELEASE <- c(
  caged = "caged_movimentacoes_mensais.parquet",
  rais = "rais_estoque_anual_municipio.parquet",
  pib = "pib_municipal_per_capita.parquet",
  firjan = "firjan_dados_longo_completo.parquet"
)

COVS_MODELO <- c("log_pib_pc", "autonomia", "investimento")
VARS_MAHALANOBIS <- c("log_pib_pc", "autonomia", "investimento", "taxa_saldo_pre")

PACOTES_OBRIGATORIOS <- c(
  "arrow",
  "dplyr",
  "tidyr",
  "ggplot2",
  "geobr",
  "sf",
  "piggyback",
  "googlesheets4",
  "osqp",
  "Matrix",
  "augsynth",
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
      ". Instale-os antes de executar a analise (augsynth via ",
      "remotes::install_github('ebenmichael/augsynth')).",
      call. = FALSE
    )
  }
  invisible(TRUE)
}

diretorio_cache_analise <- function() {
  dir_cache <- tools::R_user_dir("av_imp_tz_caged_scm", which = "cache")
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
      sprintf("av_imp_tz_caged_scm_%s", Sys.getpid())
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
  gid_encerradas = GID_TZ_ENCERRADAS,
  usar_cache = FALSE
) {
  caminho_cache <- file.path(diretorio_cache_analise(), "tz_gsheets_cache.rds")
  if (isTRUE(usar_cache) && file.exists(caminho_cache)) {
    return(readRDS(caminho_cache))
  }

  # Acesso publico sem autenticacao Google/OAuth.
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

  aba_encerradas <- props$name[as.integer(props$id) == as.integer(gid_encerradas)]
  if (length(aba_encerradas) != 1L) {
    aba_encerradas <- props$name[tolower(trimws(props$name)) == "encerradas"]
  }
  if (length(aba_encerradas) != 1L) {
    stop(
      sprintf(
        "Nao foi possivel localizar a aba encerradas (gid=%s).",
        gid_encerradas
      ),
      call. = FALSE
    )
  }

  vigentes <- baixar_com_tentativas(
    function() googlesheets4::read_sheet(url, sheet = aba_vigentes),
    descricao = "aba vigentes da planilha TZ no Brasil"
  )
  encerradas <- baixar_com_tentativas(
    function() googlesheets4::read_sheet(url, sheet = aba_encerradas),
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

  # Une read_municipality (inclui Fernando de Noronha 2605459) e lookup_muni
  # (inclui municipios recem-instalados como Boa Esperanca do Norte 5101837).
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
# 2. Limpeza da Tarifa Zero, diagnóstico RAIS CLT, covariáveis e painel CAGED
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

  # Correcao auditada: na planilha TZ no Brasil, Teodoro Sampaio (SP) compartilha
  # o codigo IBGE de Taquaral (3553658); o codigo oficial geobr e 3554300.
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

  vig_geo <- dplyr::left_join(vig, municipios_geobr, by = "code_muni")
  enc_geo <- dplyr::left_join(enc, municipios_geobr, by = "code_muni")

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
    div <- vig_geo |> dplyr::filter(estado_fonte != abbrev_state)
    stop(
      "Divergencia entre UF da planilha e geobr em vigentes: ",
      paste(div$code_muni, collapse = ", "),
      call. = FALSE
    )
  }
  if (any(enc_geo$estado_fonte != enc_geo$abbrev_state)) {
    div <- enc_geo |> dplyr::filter(estado_fonte != abbrev_state)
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

preparar_covariaveis_pre <- function(
  pib,
  firjan,
  municipios_geobr,
  anos_base = 2017:2019
) {
  anos_base <- as.integer(sort(unique(anos_base)))

  pib_sub <- pib |>
    dplyr::filter(ano %in% anos_base)
  n_pib_nao_pos <- sum(!is.na(pib_sub$pib_pc) & pib_sub$pib_pc <= 0)

  pib_base <- pib_sub |>
    dplyr::mutate(
      pib_pc_pos = ifelse(!is.na(pib_pc) & pib_pc > 0, as.numeric(pib_pc), NA_real_),
      pop_est = ifelse(
        !is.na(pib) & pib > 0 & !is.na(pib_pc_pos),
        (as.numeric(pib) * 1000) / pib_pc_pos,
        NA_real_
      )
    ) |>
    dplyr::group_by(code_muni) |>
    dplyr::summarise(
      pib_pc_base = mean(pib_pc_pos, na.rm = TRUE),
      pop_base = mean(pop_est, na.rm = TRUE),
      .groups = "drop"
    ) |>
    dplyr::mutate(
      code_muni = as.integer(code_muni),
      pib_pc_base = ifelse(is.nan(pib_pc_base), NA_real_, pib_pc_base),
      pop_base = ifelse(is.nan(pop_base), NA_real_, pop_base),
      log_pib_pc = ifelse(!is.na(pib_pc_base) & pib_pc_base > 0, log(pib_pc_base), NA_real_),
      log_pop = ifelse(!is.na(pop_base) & pop_base > 0, log(pop_base), NA_real_)
    )

  firjan_sub <- firjan |>
    dplyr::filter(
      tipo == "indice",
      indicador %in% c("autonomia", "investimento"),
      ano %in% anos_base
    )
  n_firjan_na <- sum(is.na(firjan_sub$valor))

  firjan_base <- firjan_sub |>
    dplyr::select(ano, code_muni, indicador, valor) |>
    tidyr::pivot_wider(names_from = indicador, values_from = valor) |>
    dplyr::group_by(code_muni) |>
    dplyr::summarise(
      autonomia = mean(as.numeric(autonomia), na.rm = TRUE),
      investimento = mean(as.numeric(investimento), na.rm = TRUE),
      .groups = "drop"
    ) |>
    dplyr::mutate(
      code_muni = as.integer(code_muni),
      autonomia = ifelse(is.nan(autonomia), NA_real_, autonomia),
      investimento = ifelse(is.nan(investimento), NA_real_, investimento)
    )

  covs <- municipios_geobr |>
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

  list(
    dados = covs,
    auditoria = list(
      anos_base = anos_base,
      n_pib_nao_pos = n_pib_nao_pos,
      n_firjan_na = n_firjan_na
    )
  )
}

montar_painel_caged_scm <- function(
  caged,
  rais,
  covs_pre,
  tz_limpo,
  anos_painel = 2020:2025,
  coortes_alvo = 2021:2025,
  serie_esperada = "novo",
  ano_estoque_fixo = 2019L,
  excluir_tipos = character(),
  excluir_munis = integer()
) {
  cols_caged <- c("code_muni", "ano", "mes", "serie", "admissoes", "desligamentos", "saldo")
  cols_rais <- c("code_muni", "ano", "vinculos_ativos_clt")
  if (!all(cols_caged %in% names(caged))) {
    stop("Colunas obrigatorias ausentes na base do CAGED.", call. = FALSE)
  }
  if (!all(cols_rais %in% names(rais))) {
    stop("Colunas obrigatorias ausentes na base da RAIS.", call. = FALSE)
  }

  anos_painel <- as.integer(sort(unique(anos_painel)))
  coortes_alvo <- as.integer(sort(unique(coortes_alvo)))
  ano_min <- min(anos_painel)
  ano_max <- max(anos_painel)
  c_min <- min(coortes_alvo)
  c_max <- max(coortes_alvo)
  n_anos <- length(anos_painel)

  anos_pre_comuns <- anos_painel[anos_painel < c_min]
  if (length(anos_pre_comuns) < 1L) {
    stop("Janela sem anos pre-tratamento comuns antes da primeira coorte alvo.", call. = FALSE)
  }

  n_linhas_brutas_caged <- nrow(caged)
  n_sem_muni_caged <- sum(is.na(caged$code_muni))
  n_fora_anos_caged <- sum(!is.na(caged$code_muni) & !(caged$ano %in% anos_painel))

  caged_janela <- caged |>
    dplyr::filter(!is.na(code_muni), ano %in% anos_painel)

  series_obs <- unique(as.character(caged_janela$serie))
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

  chaves_dup_caged <- caged_janela |>
    dplyr::count(code_muni, ano, mes) |>
    dplyr::filter(n > 1L)
  if (nrow(chaves_dup_caged) > 0L) {
    stop(
      sprintf("Chave (code_muni, ano, mes) duplicada no CAGED em %d registros.", nrow(chaves_dup_caged)),
      call. = FALSE
    )
  }

  # Conforme scripts_dados/mercado_trabalho.R, dentro das competencias
  # cobertas da fonte (12 meses/ano em 2013-2019 e 2020-2025), ausencia de linha
  # municipal em um mes indica ausencia de movimentacao naquele mes.
  caged_anual <- caged_janela |>
    dplyr::group_by(code_muni, ano) |>
    dplyr::summarise(
      meses_obs = dplyr::n_distinct(mes),
      admissoes = sum(as.numeric(admissoes)),
      desligamentos = sum(as.numeric(desligamentos)),
      saldo = sum(as.numeric(saldo)),
      .groups = "drop"
    ) |>
    dplyr::mutate(
      code_muni = as.integer(code_muni),
      ano = as.integer(ano)
    )

  if (any(abs(caged_anual$saldo - (caged_anual$admissoes - caged_anual$desligamentos)) > 1e-8)) {
    stop("Inconsistencia contabil no CAGED: saldo != admissoes - desligamentos.", call. = FALSE)
  }

  rais_lag <- rais |>
    dplyr::filter(!is.na(code_muni), ano %in% (anos_painel - 1L)) |>
    dplyr::transmute(
      code_muni = as.integer(code_muni),
      ano = as.integer(ano) + 1L,
      clt_tm1 = as.numeric(vinculos_ativos_clt)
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

  vig <- tz_limpo$vigentes
  cod_encerradas <- tz_limpo$encerradas$code_muni
  cod_tipo_excl <- if (length(excluir_tipos) > 0L) {
    vig$code_muni[vig$tipo %in% excluir_tipos]
  } else {
    integer()
  }

  # Isolamento estrito do donor pool: exclui encerradas, tratados antes da janela
  # alvo e tratados apos o fim da janela alvo (ex.: coorte 2026).
  classif <- covs_pre |>
    dplyr::left_join(
      vig |> dplyr::select(code_muni, ano_inicio, tipo),
      by = "code_muni"
    ) |>
    dplyr::mutate(
      status_amostra = dplyr::case_when(
        code_muni %in% cod_encerradas ~ "encerrada",
        code_muni %in% cod_tipo_excl ~ "tipo_excluido",
        code_muni %in% excluir_munis ~ "excluido_sensibilidade",
        !is.na(ano_inicio) & ano_inicio < c_min ~ "tratado_anterior",
        !is.na(ano_inicio) & ano_inicio > c_max ~ "tratado_posterior",
        !is.na(ano_inicio) & ano_inicio %in% coortes_alvo ~ "tratado_janela",
        TRUE ~ "nunca_tratado"
      )
    )

  elegiveis <- classif |>
    dplyr::filter(status_amostra %in% c("tratado_janela", "nunca_tratado")) |>
    dplyr::mutate(
      tratado = as.integer(status_amostra == "tratado_janela"),
      g_trat = ifelse(status_amostra == "tratado_janela", as.integer(ano_inicio), 0L),
      tipo_tz = ifelse(status_amostra == "tratado_janela", tipo, NA_character_)
    )

  com_covs <- elegiveis |>
    dplyr::filter(
      !is.na(log_pib_pc),
      !is.na(autonomia),
      !is.na(investimento)
    )

  # Trava explicita contra qualquer vazamento de municipio encerrado.
  if (any(com_covs$code_muni %in% cod_encerradas)) {
    stop("Erro critico: municipio da aba encerradas presente nos elegiveis.", call. = FALSE)
  }

  grade <- tidyr::expand_grid(
    code_muni = com_covs$code_muni,
    ano = anos_painel
  ) |>
    dplyr::left_join(com_covs, by = "code_muni") |>
    dplyr::left_join(caged_anual, by = c("code_muni", "ano")) |>
    dplyr::left_join(rais_lag, by = c("code_muni", "ano")) |>
    dplyr::left_join(rais_fixo, by = "code_muni") |>
    dplyr::mutate(
      # Ausencia ou estoque nao positivo gera NA, nunca 0 ou Inf.
      taxa_saldo = ifelse(!is.na(saldo) & !is.na(clt_tm1) & clt_tm1 > 0, (saldo / clt_tm1) * 100, NA_real_),
      taxa_admissoes = ifelse(!is.na(admissoes) & !is.na(clt_tm1) & clt_tm1 > 0, (admissoes / clt_tm1) * 100, NA_real_),
      taxa_desligamentos = ifelse(!is.na(desligamentos) & !is.na(clt_tm1) & clt_tm1 > 0, (desligamentos / clt_tm1) * 100, NA_real_),
      taxa_saldo_fixo = ifelse(!is.na(saldo) & !is.na(clt_fixo) & clt_fixo > 0, (saldo / clt_fixo) * 100, NA_real_),
      log_admissoes = ifelse(!is.na(admissoes) & admissoes > 0, log(admissoes), NA_real_),
      log_desligamentos = ifelse(!is.na(desligamentos) & desligamentos > 0, log(desligamentos), NA_real_),
      log_clt_base = ifelse(!is.na(clt_fixo) & clt_fixo > 0, log(clt_fixo), NA_real_),
      tratado_ativo = as.integer(tratado == 1L & ano >= g_trat)
    )

  munis_completos <- grade |>
    dplyr::group_by(code_muni) |>
    dplyr::summarise(
      completo = dplyr::n() == n_anos &&
        all(is.finite(taxa_saldo)) &&
        all(is.finite(taxa_admissoes)) &&
        all(is.finite(taxa_desligamentos)),
      .groups = "drop"
    ) |>
    dplyr::filter(completo) |>
    dplyr::pull(code_muni)

  painel_base <- grade |>
    dplyr::filter(code_muni %in% munis_completos)

  pre_saldo <- painel_base |>
    dplyr::filter(ano %in% anos_pre_comuns) |>
    dplyr::group_by(code_muni) |>
    dplyr::summarise(
      taxa_saldo_pre = mean(taxa_saldo),
      .groups = "drop"
    )

  painel <- painel_base |>
    dplyr::left_join(pre_saldo, by = "code_muni") |>
    dplyr::arrange(code_muni, ano)

  n_munis_finais <- dplyr::n_distinct(painel$code_muni)
  if (nrow(painel) == 0L || nrow(painel) != n_munis_finais * n_anos) {
    stop("Painel final vazio ou nao estritamente balanceado.", call. = FALSE)
  }
  if (anyDuplicated(painel[, c("code_muni", "ano")])) {
    stop("Chave (code_muni, ano) duplicada no painel final.", call. = FALSE)
  }
  if (any(painel$code_muni %in% cod_encerradas)) {
    stop("Erro critico: municipio encerrado vazou para o painel final.", call. = FALSE)
  }
  if (any(!is.finite(painel$taxa_saldo)) || any(!is.finite(painel$taxa_saldo_pre))) {
    stop("Valores nao finitos em taxa_saldo ou taxa_saldo_pre no painel final.", call. = FALSE)
  }

  n_trat_final <- dplyr::n_distinct(painel$code_muni[painel$tratado == 1L])
  n_ctrl_final <- dplyr::n_distinct(painel$code_muni[painel$tratado == 0L])
  if (n_trat_final == 0L || n_ctrl_final == 0L) {
    stop("Painel final sem tratados ou sem controles elegiveis.", call. = FALSE)
  }

  funil <- tibble::tibble(
    etapa = c(
      "Municípios oficiais geobr (2022)",
      "Após excluir experiências encerradas (aba encerradas)",
      sprintf("Após isolar coortes %d–%d e nunca-tratados (excl. anteriores, pós-janela e filtros)", c_min, c_max),
      "Após exigir covariáveis pré-tratamento completas (PIB + IFGF)",
      sprintf("Painel anual balanceado CAGED (%s, %d–%d) + RAIS CLT (t−1) > 0", serie_esperada, ano_min, ano_max)
    ),
    n_municipios = c(
      nrow(classif),
      sum(classif$status_amostra != "encerrada"),
      nrow(elegiveis),
      nrow(com_covs),
      n_munis_finais
    ),
    n_tratados = c(
      sum(classif$status_amostra == "tratado_janela"),
      sum(classif$status_amostra == "tratado_janela"),
      sum(elegiveis$tratado == 1L),
      sum(com_covs$tratado == 1L),
      n_trat_final
    )
  )

  coortes <- painel |>
    dplyr::filter(tratado == 1L) |>
    dplyr::distinct(code_muni, g_trat) |>
    dplyr::count(g_trat, name = "n_municipios") |>
    dplyr::arrange(g_trat)

  list(
    painel = painel,
    funil = funil,
    coortes = coortes,
    anos_pre_comuns = anos_pre_comuns,
    excluidos_por_status = classif |>
      dplyr::count(status_amostra, name = "n_municipios"),
    auditoria_caged = list(
      n_linhas_brutas = n_linhas_brutas_caged,
      n_sem_muni = n_sem_muni_caged,
      n_fora_anos = n_fora_anos_caged,
      n_munis_caged_janela = dplyr::n_distinct(caged_anual$code_muni),
      n_trat_menos_12m = painel |>
        dplyr::filter(tratado == 1L, meses_obs < 12L) |>
        dplyr::pull(code_muni) |>
        dplyr::n_distinct()
    )
  )
}

filtrar_painel_desfecho_finito <- function(painel, desfecho) {
  if (!desfecho %in% names(painel)) {
    stop("Desfecho ausente no painel: ", desfecho, call. = FALSE)
  }
  n_anos <- dplyr::n_distinct(painel$ano)
  munis_ok <- painel |>
    dplyr::group_by(code_muni) |>
    dplyr::summarise(
      ok = dplyr::n() == n_anos && all(is.finite(.data[[desfecho]])),
      .groups = "drop"
    ) |>
    dplyr::filter(ok) |>
    dplyr::pull(code_muni)

  painel |>
    dplyr::filter(code_muni %in% munis_ok) |>
    dplyr::arrange(code_muni, ano)
}

# ------------------------------------------------------------------------------
# 3. Pré-seleção do donor pool por distância de Mahalanobis
# ------------------------------------------------------------------------------

calcular_fator_mahalanobis <- function(mat_ref) {
  cov_mat <- stats::cov(mat_ref)
  if (any(!is.finite(cov_mat))) {
    stop("Matriz de covariancia invalida na selecao Mahalanobis.", call. = FALSE)
  }
  eig <- eigen(cov_mat, symmetric = TRUE, only.values = TRUE)$values
  if (min(eig) <= 1e-10 * max(eig)) {
    cov_mat <- cov_mat + diag(1e-8 * max(eig, 1), nrow(cov_mat))
  }
  chol(cov_mat)
}

calcular_distancias_mahalanobis <- function(mat_alvo, mat_doadores, chol_cov) {
  u_alvo <- t(backsolve(chol_cov, t(mat_alvo), transpose = TRUE))
  v_doad <- t(backsolve(chol_cov, t(mat_doadores), transpose = TRUE))
  norm_u <- rowSums(u_alvo^2)
  norm_v <- rowSums(v_doad^2)
  d2 <- outer(norm_u, norm_v, "+") - 2 * tcrossprod(u_alvo, v_doad)
  pmax(d2, 0)
}

selecionar_doadores_mahalanobis <- function(
  painel,
  vars_dist = VARS_MAHALANOBIS,
  k_doadores = 50L
) {
  k_doadores <- as.integer(k_doadores)
  if (k_doadores < 2L) {
    stop("k_doadores deve ser pelo menos 2.", call. = FALSE)
  }

  base_muni <- painel |>
    dplyr::distinct(code_muni, tratado, g_trat, dplyr::across(dplyr::all_of(vars_dist))) |>
    dplyr::arrange(code_muni)

  trat_df <- base_muni |> dplyr::filter(tratado == 1L)
  ctrl_df <- base_muni |> dplyr::filter(tratado == 0L)

  if (nrow(ctrl_df) < k_doadores) {
    stop(
      sprintf(
        "Numero de doadores elegiveis (%d) menor que k_doadores (%d).",
        nrow(ctrl_df),
        k_doadores
      ),
      call. = FALSE
    )
  }

  mat_trat <- as.matrix(trat_df[, vars_dist, drop = FALSE])
  mat_ctrl <- as.matrix(ctrl_df[, vars_dist, drop = FALSE])
  chol_cov <- calcular_fator_mahalanobis(mat_ctrl)
  d2 <- calcular_distancias_mahalanobis(mat_trat, mat_ctrl, chol_cov)

  mapa_doadores <- vector("list", nrow(trat_df))
  names(mapa_doadores) <- as.character(trat_df$code_muni)
  dist_mediana <- numeric(nrow(trat_df))

  for (i in seq_len(nrow(trat_df))) {
    ord <- order(d2[i, ], ctrl_df$code_muni)
    idx_k <- ord[seq_len(k_doadores)]
    mapa_doadores[[i]] <- ctrl_df$code_muni[idx_k]
    dist_mediana[i] <- stats::median(sqrt(d2[i, idx_k]))
  }

  doadores_uniao <- sort(unique(unlist(mapa_doadores, use.names = FALSE)))
  painel_uniao <- painel |>
    dplyr::filter(tratado == 1L | code_muni %in% doadores_uniao) |>
    dplyr::arrange(code_muni, ano)

  list(
    k_doadores = k_doadores,
    vars_dist = vars_dist,
    mapa_doadores = mapa_doadores,
    doadores_uniao = doadores_uniao,
    painel_uniao = painel_uniao,
    n_tratados = nrow(trat_df),
    n_doadores_total = nrow(ctrl_df),
    n_doadores_uniao = length(doadores_uniao),
    dist_mediana_mahalanobis = stats::median(dist_mediana)
  )
}

# ------------------------------------------------------------------------------
# 4. Estimador 1: Partially Pooled Augmented SCM (augsynth::multisynth)
# ------------------------------------------------------------------------------

estimar_multisynth_scm <- function(
  painel_uniao,
  desfecho = "taxa_saldo",
  covs = COVS_MODELO,
  nu = NULL,
  lambda = 1e-4,
  n_leads = 5L,
  n_lags = 5L,
  fixedeff = FALSE,
  time_cohort = TRUE,
  inf_type = "bootstrap",
  n_boot = 1000L,
  seed = 20261220L,
  especificacao = "multisynth (Partially Pooled)"
) {
  if (!desfecho %in% names(painel_uniao)) {
    stop("Desfecho ausente no painel: ", desfecho, call. = FALSE)
  }

  form_str <- if (length(covs) > 0L) {
    paste(desfecho, "~ tratado_ativo |", paste(covs, collapse = " + "))
  } else {
    paste(desfecho, "~ tratado_ativo")
  }
  form <- stats::as.formula(form_str)

  dados_ms <- as.data.frame(painel_uniao)

  # lambda = 1e-4 garante convexidade estrita no OSQP quando N_doadores >> T_pre.
  fit <- augsynth::multisynth(
    form = form,
    unit = code_muni,
    time = ano,
    data = dados_ms,
    n_leads = as.integer(n_leads),
    n_lags = if (is.null(n_lags)) NULL else as.integer(n_lags),
    nu = nu,
    lambda = lambda,
    fixedeff = isTRUE(fixedeff),
    time_cohort = isTRUE(time_cohort)
  )

  w_check <- as.matrix(fit$weights)
  if (any(!is.finite(w_check)) || any(abs(colSums(w_check) - 1) > 1e-2)) {
    stop(
      sprintf("Falha de convergencia nos pesos de multisynth em '%s'.", especificacao),
      call. = FALSE
    )
  }

  set.seed(as.integer(seed))
  summ <- if (identical(inf_type, "bootstrap")) {
    summary(fit, inf_type = "bootstrap", n_boot = as.integer(n_boot))
  } else {
    summary(fit, inf_type = inf_type)
  }

  att_df <- tibble::as_tibble(summ$att) |>
    dplyr::mutate(
      p_valor = ifelse(
        !is.na(Std.Error) & Std.Error > 0,
        2 * stats::pnorm(-abs(Estimate / Std.Error)),
        NA_real_
      ),
      sig_95 = !is.na(lower_bound) & !is.na(upper_bound) &
        (lower_bound > 0 | upper_bound < 0)
    )

  n_lags_lim <- if (is.null(n_lags)) {
    max(abs(att_df$Time[!is.na(att_df$Time) & att_df$Time < 0]), na.rm = TRUE)
  } else {
    as.integer(n_lags)
  }

  dinamico <- att_df |>
    dplyr::filter(
      Level == "Average",
      !is.na(Time),
      Time >= -n_lags_lim,
      Time <= (as.integer(n_leads) - 1L)
    ) |>
    dplyr::transmute(
      especificacao = especificacao,
      metodo = "multisynth",
      desfecho = desfecho,
      e = as.integer(Time),
      att = Estimate,
      ep = Std.Error,
      ic_inf = lower_bound,
      ic_sup = upper_bound,
      p_valor = p_valor,
      sig_95 = sig_95
    ) |>
    dplyr::arrange(e)

  att_medio_row <- att_df |>
    dplyr::filter(Level == "Average", is.na(Time))
  if (nrow(att_medio_row) != 1L) {
    stop("Nao foi possivel extrair o ATT medio global de multisynth.", call. = FALSE)
  }

  coortes_att <- att_df |>
    dplyr::filter(Level != "Average", is.na(Time)) |>
    dplyr::transmute(
      especificacao = especificacao,
      metodo = "multisynth",
      coorte = suppressWarnings(as.integer(Level)),
      nivel = Level,
      att = Estimate,
      ep = Std.Error,
      ic_inf = lower_bound,
      ic_sup = upper_bound,
      p_valor = p_valor,
      sig_95 = sig_95
    ) |>
    dplyr::arrange(coorte)

  rmspe_pre_medio <- sqrt(mean(dinamico$att[dinamico$e < 0L]^2, na.rm = TRUE))
  trajetorias <- extrair_trajetorias_multisynth(
    painel_uniao = painel_uniao,
    dinamico = dinamico,
    desfecho = desfecho
  )

  w_mat <- as.matrix(fit$weights)
  unidades_fit <- as.integer(fit$data$units)
  muni_info <- painel_uniao |>
    dplyr::distinct(
      code_muni,
      tratado,
      g_trat,
      regiao,
      log_pop,
      log_clt_base,
      dplyr::across(dplyr::all_of(VARS_MAHALANOBIS))
    )

  coortes_ord <- sort(unique(muni_info$g_trat[muni_info$tratado == 1L]))
  n_por_coorte <- vapply(
    coortes_ord,
    function(g) sum(muni_info$tratado == 1L & muni_info$g_trat == g),
    integer(1)
  )

  if (isTRUE(time_cohort) && ncol(w_mat) == length(coortes_ord)) {
    peso_coorte <- n_por_coorte / sum(n_por_coorte)
    w_doador_medio <- as.numeric(w_mat %*% peso_coorte)
    hhi_coortes <- colSums(w_mat^2)
    hhi_medio <- sum(peso_coorte * hhi_coortes)
    n_ativos <- sum(rowSums(abs(w_mat)) > 1e-4)
  } else {
    w_doador_medio <- rowMeans(w_mat)
    hhi_medio <- mean(colSums(w_mat^2))
    n_ativos <- sum(rowSums(abs(w_mat)) > 1e-4)
  }

  pesos_df <- tibble::tibble(
    code_muni = unidades_fit,
    peso_sintetico = w_doador_medio
  )

  balanco <- calcular_balanco_sintetico(
    muni_info = muni_info,
    pesos_doadores = pesos_df,
    vars = VARS_MAHALANOBIS,
    rotulo_metodo = "Sintetico multisynth"
  )

  n_trat <- sum(muni_info$tratado == 1L)
  n_doad <- sum(muni_info$tratado == 0L)

  resumo <- tibble::tibble(
    especificacao = especificacao,
    metodo = "multisynth",
    desfecho = desfecho,
    fixedeff = isTRUE(fixedeff),
    att_medio = att_medio_row$Estimate,
    ep = att_medio_row$Std.Error,
    ic_inf = att_medio_row$lower_bound,
    ic_sup = att_medio_row$upper_bound,
    p_valor = att_medio_row$p_valor,
    sig_95 = att_medio_row$sig_95,
    rmspe_pre = rmspe_pre_medio,
    global_l2 = fit$global_l2,
    scaled_global_l2 = fit$scaled_global_l2,
    ind_l2 = fit$ind_l2,
    nu = fit$nu,
    n_tratados = n_trat,
    n_doadores = n_doad,
    n_doadores_ativos = n_ativos,
    hhi_medio = hhi_medio
  )

  list(
    fit = fit,
    summary = summ,
    resumo = resumo,
    dinamico = dinamico,
    coortes = coortes_att,
    trajetorias = trajetorias,
    balanco = balanco,
    pesos_doadores = pesos_df
  )
}

extrair_trajetorias_multisynth <- function(painel_uniao, dinamico, desfecho) {
  obs_trat <- painel_uniao |>
    dplyr::filter(tratado == 1L) |>
    dplyr::mutate(e = as.integer(ano - g_trat)) |>
    dplyr::group_by(e) |>
    dplyr::summarise(
      y_tratado = mean(.data[[desfecho]], na.rm = TRUE),
      n_trat_e = dplyr::n(),
      .groups = "drop"
    )

  dinamico |>
    dplyr::inner_join(obs_trat, by = "e") |>
    dplyr::mutate(
      y_sintetico = y_tratado - att
    ) |>
    dplyr::select(especificacao, metodo, e, n_trat_e, y_tratado, y_sintetico, att, ep, ic_inf, ic_sup)
}

# ------------------------------------------------------------------------------
# 5. Estimador 2: Controle Sintético Clássico Empilhado (unit-by-unit via osqp)
# ------------------------------------------------------------------------------

resolver_scm_unidade <- function(
  y_trat_all,
  Y_ctrl_all,
  idx_pre,
  x_trat = NULL,
  X_ctrl = NULL,
  peso_covs_total = 0.25,
  reg_l2 = 1e-6
) {
  k <- ncol(Y_ctrl_all)
  if (k < 2L) {
    stop("Cada unidade tratada requer pelo menos 2 doadores.", call. = FALSE)
  }

  z1 <- as.numeric(y_trat_all[idx_pre])
  Z0 <- Y_ctrl_all[idx_pre, , drop = FALSE]
  n_pre <- length(idx_pre)

  if (!is.null(x_trat) && length(x_trat) > 0L) {
    p_cov <- length(x_trat)
    z1 <- c(z1, as.numeric(x_trat))
    Z0 <- rbind(Z0, X_ctrl)
    v_diag <- c(
      rep((1 - peso_covs_total) / n_pre, n_pre),
      rep(peso_covs_total / p_cov, p_cov)
    )
  } else {
    v_diag <- rep(1 / n_pre, n_pre)
  }

  Z_comb <- cbind(z1, Z0)
  mu_z <- rowMeans(Z_comb)
  sd_z <- apply(Z_comb, 1L, stats::sd)
  ativos <- is.finite(sd_z) & sd_z > 1e-12
  if (!any(ativos)) {
    w <- rep(1 / k, k)
  } else {
    z1_s <- (z1[ativos] - mu_z[ativos]) / sd_z[ativos]
    Z0_s <- (Z0[ativos, , drop = FALSE] - mu_z[ativos]) / sd_z[ativos]
    v_s <- v_diag[ativos]
    v_s <- v_s / sum(v_s)

    sqrt_v <- sqrt(v_s)
    Z0_w <- Z0_s * sqrt_v
    z1_w <- z1_s * sqrt_v

    P_mat <- 2 * (crossprod(Z0_w) + diag(reg_l2, k))
    P_mat <- (P_mat + t(P_mat)) / 2
    q_vec <- -2 * as.numeric(crossprod(Z0_w, z1_w))

    A_mat <- Matrix::rbind2(
      Matrix::Matrix(1, nrow = 1L, ncol = k, sparse = TRUE),
      Matrix::Diagonal(k)
    )
    l_vec <- c(1, rep(0, k))
    u_vec <- c(1, rep(1, k))

    sol <- osqp::solve_osqp(
      P = Matrix::Matrix(P_mat, sparse = TRUE),
      q = q_vec,
      A = A_mat,
      l = l_vec,
      u = u_vec,
      pars = osqp::osqpSettings(
        verbose = FALSE,
        eps_abs = 1e-8,
        eps_rel = 1e-8,
        max_iter = 10000L,
        polishing = TRUE
      )
    )

    w <- as.numeric(sol$x)
    if (length(w) != k || any(!is.finite(w)) || abs(sum(w) - 1) > 1e-2 || min(w) < -1e-2) {
      stop(
        sprintf(
          "Falha de convergencia no QP simplex (status=%s, sum=%.4f, min=%.4f).",
          sol$info$status,
          sum(w),
          min(w)
        ),
        call. = FALSE
      )
    }
    w <- pmax(w, 0)
    w <- w / sum(w)
  }

  y_sint <- as.numeric(Y_ctrl_all %*% w)
  gap <- as.numeric(y_trat_all - y_sint)
  idx_pos <- setdiff(seq_along(y_trat_all), idx_pre)

  rmspe_pre <- sqrt(mean(gap[idx_pre]^2))
  rmspe_pos <- if (length(idx_pos) > 0L) sqrt(mean(gap[idx_pos]^2)) else NA_real_
  razao_rmspe <- if (!is.na(rmspe_pos) && rmspe_pre > 1e-12) {
    rmspe_pos / rmspe_pre
  } else {
    NA_real_
  }

  x_sint <- if (!is.null(X_ctrl)) as.numeric(X_ctrl %*% w) else NULL

  list(
    pesos = w,
    y_sint = y_sint,
    gap = gap,
    rmspe_pre = rmspe_pre,
    rmspe_pos = rmspe_pos,
    razao_rmspe = razao_rmspe,
    hhi = sum(w^2),
    n_doadores_ativos = sum(w > 1e-4),
    x_sint = x_sint
  )
}

preparar_matrizes_painel <- function(painel, desfecho) {
  anos <- sort(unique(painel$ano))
  muni_meta <- painel |>
    dplyr::distinct(
      code_muni,
      name_muni,
      abbrev_state,
      tratado,
      g_trat,
      dplyr::across(dplyr::all_of(VARS_MAHALANOBIS))
    ) |>
    dplyr::arrange(code_muni)

  wide_y <- painel |>
    dplyr::select(code_muni, ano, valor = dplyr::all_of(desfecho)) |>
    tidyr::pivot_wider(names_from = code_muni, values_from = valor) |>
    dplyr::arrange(ano)

  Y_mat <- as.matrix(wide_y[, as.character(muni_meta$code_muni), drop = FALSE])
  rownames(Y_mat) <- as.character(wide_y$ano)

  list(
    anos = anos,
    muni_meta = muni_meta,
    Y_mat = Y_mat
  )
}

estimar_scm_empilhado <- function(
  painel,
  mapa_doadores,
  desfecho = "taxa_saldo",
  covs = COVS_MODELO,
  e_min = -5L,
  e_max = 4L,
  peso_covs_total = 0.25,
  corte_rmspe_mult = NULL,
  n_placebos_espaco = 200L,
  k_placebo = 50L,
  vars_dist = VARS_MAHALANOBIS,
  seed = 20261220L,
  especificacao = "SCM Classico Empilhado (unit-by-unit)"
) {
  prep <- preparar_matrizes_painel(painel, desfecho)
  anos <- prep$anos
  meta <- prep$muni_meta
  Y_mat <- prep$Y_mat

  trat_meta <- meta |> dplyr::filter(tratado == 1L)
  n_trat_total <- nrow(trat_meta)

  cov_mat_all <- if (length(covs) > 0L) {
    m <- t(as.matrix(meta[, covs, drop = FALSE]))
    colnames(m) <- as.character(meta$code_muni)
    m
  } else {
    NULL
  }

  cov_all_bal <- t(as.matrix(meta[, VARS_MAHALANOBIS, drop = FALSE]))
  colnames(cov_all_bal) <- as.character(meta$code_muni)

  gaps_lista <- vector("list", n_trat_total)
  diag_lista <- vector("list", n_trat_total)
  x_sint_bal_mat <- matrix(NA_real_, nrow = length(VARS_MAHALANOBIS), ncol = n_trat_total)
  rownames(x_sint_bal_mat) <- VARS_MAHALANOBIS

  for (i in seq_len(n_trat_total)) {
    cod <- as.character(trat_meta$code_muni[i])
    g_i <- trat_meta$g_trat[i]
    doadores_i <- as.character(mapa_doadores[[cod]])
    if (length(doadores_i) < 2L) {
      stop("Doadores insuficientes para o municipio ", cod, call. = FALSE)
    }

    idx_pre <- which(anos < g_i)
    y_trat_all <- Y_mat[, cod]
    Y_ctrl_all <- Y_mat[, doadores_i, drop = FALSE]

    x_t <- if (!is.null(cov_mat_all)) cov_mat_all[, cod] else NULL
    X_c <- if (!is.null(cov_mat_all)) cov_mat_all[, doadores_i, drop = FALSE] else NULL

    sol <- resolver_scm_unidade(
      y_trat_all = y_trat_all,
      Y_ctrl_all = Y_ctrl_all,
      idx_pre = idx_pre,
      x_trat = x_t,
      X_ctrl = X_c,
      peso_covs_total = peso_covs_total
    )

    x_sint_bal_mat[, i] <- as.numeric(cov_all_bal[, doadores_i, drop = FALSE] %*% sol$pesos)

    gaps_lista[[i]] <- tibble::tibble(
      code_muni = trat_meta$code_muni[i],
      g_trat = g_i,
      ano = anos,
      e = as.integer(anos - g_i),
      y_tratado = as.numeric(y_trat_all),
      y_sintetico = sol$y_sint,
      gap = sol$gap
    )

    diag_lista[[i]] <- tibble::tibble(
      code_muni = trat_meta$code_muni[i],
      name_muni = trat_meta$name_muni[i],
      abbrev_state = trat_meta$abbrev_state[i],
      g_trat = g_i,
      rmspe_pre = sol$rmspe_pre,
      rmspe_pos = sol$rmspe_pos,
      razao_rmspe = sol$razao_rmspe,
      att_unidade = mean(sol$gap[anos >= g_i]),
      hhi = sol$hhi,
      n_doadores_ativos = sol$n_doadores_ativos
    )
  }

  diag_unidades <- dplyr::bind_rows(diag_lista)
  gaps_df <- dplyr::bind_rows(gaps_lista)

  limiar_rmspe <- NA_real_
  if (!is.null(corte_rmspe_mult) && is.finite(corte_rmspe_mult)) {
    limiar_rmspe <- as.numeric(corte_rmspe_mult) * stats::median(diag_unidades$rmspe_pre)
    retidos <- diag_unidades$code_muni[diag_unidades$rmspe_pre <= limiar_rmspe]
    idx_ret <- diag_unidades$code_muni %in% retidos
    diag_unidades <- diag_unidades[idx_ret, , drop = FALSE]
    gaps_df <- gaps_df |> dplyr::filter(code_muni %in% retidos)
    x_sint_bal_mat <- x_sint_bal_mat[, idx_ret, drop = FALSE]
  }

  dinamico <- gaps_df |>
    dplyr::filter(e >= as.integer(e_min), e <= as.integer(e_max)) |>
    dplyr::group_by(e) |>
    dplyr::summarise(
      n_trat_e = dplyr::n(),
      y_tratado = mean(y_tratado),
      y_sintetico = mean(y_sintetico),
      att = mean(gap),
      ep = stats::sd(gap) / sqrt(dplyr::n()),
      .groups = "drop"
    ) |>
    dplyr::mutate(
      especificacao = especificacao,
      metodo = "scm_empilhado",
      desfecho = desfecho,
      ic_inf = att - stats::qnorm(0.975) * ep,
      ic_sup = att + stats::qnorm(0.975) * ep,
      p_valor = ifelse(ep > 0, 2 * stats::pnorm(-abs(att / ep)), NA_real_),
      sig_95 = !is.na(ic_inf) & !is.na(ic_sup) & (ic_inf > 0 | ic_sup < 0)
    ) |>
    dplyr::arrange(e)

  n1_eff <- nrow(diag_unidades)
  att_medio <- mean(diag_unidades$att_unidade)
  ep_medio <- stats::sd(diag_unidades$att_unidade) / sqrt(n1_eff)
  ic_inf_m <- att_medio - stats::qnorm(0.975) * ep_medio
  ic_sup_m <- att_medio + stats::qnorm(0.975) * ep_medio
  p_jk <- ifelse(ep_medio > 0, 2 * stats::pnorm(-abs(att_medio / ep_medio)), NA_real_)

  coortes_att <- diag_unidades |>
    dplyr::group_by(g_trat) |>
    dplyr::summarise(
      n_tratados = dplyr::n(),
      att = mean(att_unidade),
      ep = stats::sd(att_unidade) / sqrt(dplyr::n()),
      rmspe_pre_mediana = stats::median(rmspe_pre),
      razao_rmspe_mediana = stats::median(razao_rmspe, na.rm = TRUE),
      .groups = "drop"
    ) |>
    dplyr::mutate(
      especificacao = especificacao,
      metodo = "scm_empilhado",
      coorte = as.integer(g_trat),
      nivel = as.character(g_trat),
      ic_inf = att - stats::qnorm(0.975) * ep,
      ic_sup = att + stats::qnorm(0.975) * ep,
      p_valor = ifelse(ep > 0, 2 * stats::pnorm(-abs(att / ep)), NA_real_),
      sig_95 = !is.na(ic_inf) & !is.na(ic_sup) & (ic_inf > 0 | ic_sup < 0)
    ) |>
    dplyr::arrange(coorte)

  balanco <- calcular_balanco_empilhado(
    meta_trat = meta |> dplyr::filter(code_muni %in% diag_unidades$code_muni),
    meta_ctrl = meta |> dplyr::filter(tratado == 0L),
    x_sint_mat = x_sint_bal_mat,
    vars = VARS_MAHALANOBIS
  )

  placebo_espaco <- NULL
  p_placebo_rmspe <- NA_real_
  p_placebo_pos_rmspe <- NA_real_
  p_placebo_att <- NA_real_
  if (!is.null(n_placebos_espaco) && as.integer(n_placebos_espaco) > 0L) {
    placebo_espaco <- rodar_placebo_espaco_scm(
      prep = prep,
      covs = covs,
      coortes_empiricas = diag_unidades$g_trat,
      n_placebos = as.integer(n_placebos_espaco),
      k_doadores = as.integer(k_placebo),
      vars_dist = vars_dist,
      peso_covs_total = peso_covs_total,
      seed = seed
    )
    med_trat_razao <- stats::median(diag_unidades$razao_rmspe, na.rm = TRUE)
    p_placebo_rmspe <- mean(
      placebo_espaco$unidades$razao_rmspe >= med_trat_razao,
      na.rm = TRUE
    )
    med_trat_pos <- stats::median(diag_unidades$rmspe_pos, na.rm = TRUE)
    p_placebo_pos_rmspe <- mean(
      placebo_espaco$unidades$rmspe_pos >= med_trat_pos,
      na.rm = TRUE
    )
    set.seed(as.integer(seed) + 17L)
    vals_pl <- placebo_espaco$unidades$att_unidade
    medias_pl <- replicate(
      1000L,
      mean(sample(vals_pl, size = min(n1_eff, length(vals_pl)), replace = TRUE))
    )
    p_placebo_att <- mean(abs(medias_pl) >= abs(att_medio))
    placebo_espaco$medias_permutacao <- medias_pl
    placebo_espaco$p_valor_rmspe <- p_placebo_rmspe
    placebo_espaco$p_valor_pos_rmspe <- p_placebo_pos_rmspe
    placebo_espaco$p_valor_att <- p_placebo_att
  }

  rmspe_pre_traj <- sqrt(mean(dinamico$att[dinamico$e < 0L]^2, na.rm = TRUE))

  resumo <- tibble::tibble(
    especificacao = especificacao,
    metodo = "scm_empilhado",
    desfecho = desfecho,
    att_medio = att_medio,
    ep = ep_medio,
    ic_inf = ic_inf_m,
    ic_sup = ic_sup_m,
    p_valor = p_jk,
    sig_95 = !is.na(ic_inf_m) & !is.na(ic_sup_m) & (ic_inf_m > 0 | ic_sup_m < 0),
    rmspe_pre = rmspe_pre_traj,
    rmspe_pre_mediana_unid = stats::median(diag_unidades$rmspe_pre),
    rmspe_pos_mediana_unid = stats::median(diag_unidades$rmspe_pos, na.rm = TRUE),
    razao_rmspe_mediana = stats::median(diag_unidades$razao_rmspe, na.rm = TRUE),
    p_placebo_rmspe = p_placebo_rmspe,
    p_placebo_pos_rmspe = p_placebo_pos_rmspe,
    p_placebo_att = p_placebo_att,
    limiar_rmspe = limiar_rmspe,
    n_tratados = n1_eff,
    n_doadores = length(unique(unlist(mapa_doadores[as.character(diag_unidades$code_muni)]))),
    n_doadores_ativos_med = stats::median(diag_unidades$n_doadores_ativos),
    hhi_medio = mean(diag_unidades$hhi)
  )

  list(
    resumo = resumo,
    dinamico = dinamico,
    coortes = coortes_att,
    diag_unidades = diag_unidades,
    gaps = gaps_df,
    balanco = balanco,
    placebo_espaco = placebo_espaco
  )
}

rodar_placebo_espaco_scm <- function(
  prep,
  covs,
  coortes_empiricas,
  n_placebos = 200L,
  k_doadores = 50L,
  vars_dist = VARS_MAHALANOBIS,
  peso_covs_total = 0.25,
  seed = 20261220L
) {
  anos <- prep$anos
  meta <- prep$muni_meta
  Y_mat <- prep$Y_mat

  ctrl_meta <- meta |> dplyr::filter(tratado == 0L)
  n_ctrl <- nrow(ctrl_meta)
  n_pl <- min(as.integer(n_placebos), n_ctrl)
  k_eff <- min(as.integer(k_doadores), n_ctrl - 1L)

  set.seed(as.integer(seed))
  idx_pl <- sort(sample.int(n_ctrl, size = n_pl, replace = FALSE))
  pl_meta <- ctrl_meta[idx_pl, , drop = FALSE]
  pseudo_coortes <- sample(coortes_empiricas, size = n_pl, replace = TRUE)

  mat_ctrl <- as.matrix(ctrl_meta[, vars_dist, drop = FALSE])
  mat_pl <- as.matrix(pl_meta[, vars_dist, drop = FALSE])
  chol_cov <- calcular_fator_mahalanobis(mat_ctrl)
  d2 <- calcular_distancias_mahalanobis(mat_pl, mat_ctrl, chol_cov)

  cov_mat_all <- if (length(covs) > 0L) {
    m <- t(as.matrix(ctrl_meta[, covs, drop = FALSE]))
    colnames(m) <- as.character(ctrl_meta$code_muni)
    m
  } else {
    NULL
  }

  pl_res <- vector("list", n_pl)
  for (i in seq_len(n_pl)) {
    cod <- as.character(pl_meta$code_muni[i])
    g_i <- as.integer(pseudo_coortes[i])
    d_row <- d2[i, ]
    d_row[ctrl_meta$code_muni == pl_meta$code_muni[i]] <- Inf
    ord <- order(d_row, ctrl_meta$code_muni)
    doadores_i <- as.character(ctrl_meta$code_muni[ord[seq_len(k_eff)]])

    idx_pre <- which(anos < g_i)
    sol <- resolver_scm_unidade(
      y_trat_all = Y_mat[, cod],
      Y_ctrl_all = Y_mat[, doadores_i, drop = FALSE],
      idx_pre = idx_pre,
      x_trat = if (!is.null(cov_mat_all)) cov_mat_all[, cod] else NULL,
      X_ctrl = if (!is.null(cov_mat_all)) cov_mat_all[, doadores_i, drop = FALSE] else NULL,
      peso_covs_total = peso_covs_total
    )

    pl_res[[i]] <- tibble::tibble(
      code_muni = pl_meta$code_muni[i],
      g_placebo = g_i,
      rmspe_pre = sol$rmspe_pre,
      rmspe_pos = sol$rmspe_pos,
      razao_rmspe = sol$razao_rmspe,
      att_unidade = mean(sol$gap[anos >= g_i])
    )
  }

  list(
    n_placebos = n_pl,
    unidades = dplyr::bind_rows(pl_res)
  )
}

# ------------------------------------------------------------------------------
# 6. Diagnósticos de balanceamento pré-tratamento e Placebo no Tempo
# ------------------------------------------------------------------------------

calcular_balanco_sintetico <- function(muni_info, pesos_doadores, vars, rotulo_metodo) {
  df <- muni_info |>
    dplyr::left_join(pesos_doadores, by = "code_muni") |>
    dplyr::mutate(peso_sintetico = ifelse(is.na(peso_sintetico), 0, peso_sintetico))

  trat <- df |> dplyr::filter(tratado == 1L)
  ctrl <- df |> dplyr::filter(tratado == 0L)
  w_c <- ctrl$peso_sintetico
  if (sum(w_c) > 0) {
    w_c <- w_c / sum(w_c)
  }

  dplyr::bind_rows(lapply(vars, function(v) {
    xt <- trat[[v]]
    xc <- ctrl[[v]]
    sd_t <- stats::sd(xt, na.rm = TRUE)
    m_t <- mean(xt, na.rm = TRUE)
    m_c_bruto <- mean(xc, na.rm = TRUE)
    m_c_sint <- sum(w_c * xc, na.rm = TRUE)
    tibble::tibble(
      metodo = rotulo_metodo,
      variavel = v,
      media_tratado = m_t,
      media_doador_uniao = m_c_bruto,
      media_sintetico = m_c_sint,
      smd_doador_uniao = (m_t - m_c_bruto) / sd_t,
      smd_sintetico = (m_t - m_c_sint) / sd_t
    )
  }))
}

calcular_balanco_empilhado <- function(meta_trat, meta_ctrl, x_sint_mat, vars) {
  dplyr::bind_rows(lapply(vars, function(v) {
    xt <- meta_trat[[v]]
    xc <- meta_ctrl[[v]]
    xs <- x_sint_mat[v, ]
    sd_t <- stats::sd(xt, na.rm = TRUE)
    m_t <- mean(xt, na.rm = TRUE)
    m_c <- mean(xc, na.rm = TRUE)
    m_s <- mean(xs, na.rm = TRUE)
    tibble::tibble(
      metodo = "Sintetico Classico Empilhado",
      variavel = v,
      media_tratado = m_t,
      media_doador_bruto = m_c,
      media_sintetico = m_s,
      smd_bruto = (m_t - m_c) / sd_t,
      smd_sintetico = (m_t - m_s) / sd_t
    )
  }))
}

calcular_diagnostico_residual_porte <- function(painel_uniao, pesos_ms) {
  df <- painel_uniao |>
    dplyr::distinct(code_muni, tratado, regiao, log_pop, log_clt_base, pop_base) |>
    dplyr::left_join(pesos_ms, by = "code_muni") |>
    dplyr::mutate(peso_sintetico = ifelse(is.na(peso_sintetico), 0, peso_sintetico))

  trat <- df |> dplyr::filter(tratado == 1L)
  ctrl <- df |> dplyr::filter(tratado == 0L)
  w_c <- ctrl$peso_sintetico
  if (sum(w_c) > 0) {
    w_c <- w_c / sum(w_c)
  }

  tibble::tibble(
    grupo = c("Tratados (2021–2025)", "Doadores união (não ponderado)", "Sintético multisynth (ponderado)"),
    log_clt_2019 = c(
      mean(trat$log_clt_base, na.rm = TRUE),
      mean(ctrl$log_clt_base, na.rm = TRUE),
      sum(w_c * ctrl$log_clt_base, na.rm = TRUE)
    ),
    log_pop_1719 = c(
      mean(trat$log_pop, na.rm = TRUE),
      mean(ctrl$log_pop, na.rm = TRUE),
      sum(w_c * ctrl$log_pop, na.rm = TRUE)
    ),
    pct_se_sul = c(
      mean(trat$regiao %in% c("Sudeste", "Sul"), na.rm = TRUE) * 100,
      mean(ctrl$regiao %in% c("Sudeste", "Sul"), na.rm = TRUE) * 100,
      sum(w_c * as.numeric(ctrl$regiao %in% c("Sudeste", "Sul")), na.rm = TRUE) * 100
    )
  )
}

construir_painel_placebo_tempo <- function(
  caged,
  rais,
  covs_pre,
  tz_limpo,
  deslocamento_anos = 2L,
  k_doadores = 50L
) {
  # Usa estritamente o pre-periodo 2020-2023 do Novo CAGED (sem cruzar a quebra
  # de 2020) e antecipa g_trat em 2 anos para as coortes reais 2024-2025
  # (placebos 2022-2023, T_pre = 2..3 anos), excluindo todos os tratados reais
  # <= 2023, coorte 2026 e experiencias encerradas.
  anos_pl <- 2020:2023
  tz_pl <- tz_limpo
  tz_pl$vigentes <- tz_limpo$vigentes |>
    dplyr::mutate(
      ano_inicio = dplyr::case_when(
        ano_inicio <= 2023L ~ 1900L,
        ano_inicio %in% 2024:2025 ~ as.integer(ano_inicio - as.integer(deslocamento_anos)),
        TRUE ~ as.integer(ano_inicio)
      )
    )

  painel_pl <- montar_painel_caged_scm(
    caged = caged,
    rais = rais,
    covs_pre = covs_pre,
    tz_limpo = tz_pl,
    anos_painel = anos_pl,
    coortes_alvo = 2022:2023,
    serie_esperada = "novo",
    ano_estoque_fixo = 2019L
  )

  mahal_pl <- selecionar_doadores_mahalanobis(
    painel_pl$painel,
    vars_dist = VARS_MAHALANOBIS,
    k_doadores = k_doadores
  )

  list(painel = painel_pl, mahal = mahal_pl)
}

# ------------------------------------------------------------------------------
# 7. Gráficos padronizados e exportação modelsummary (PNG + LaTeX booktabs)
# ------------------------------------------------------------------------------

plotar_balanceamento_covs <- function(bal_ms, bal_scm) {
  rotulos <- c(
    log_pib_pc = "Log(PIB per capita)",
    autonomia = "IFGF Autonomia",
    investimento = "IFGF Investimento",
    taxa_saldo_pre = "Taxa de saldo CAGED (2020)"
  )

  df <- dplyr::bind_rows(
    bal_scm |>
      dplyr::transmute(variavel, estagio = "1. Doadores brutos", smd_abs = abs(smd_bruto)),
    bal_ms |>
      dplyr::transmute(variavel, estagio = "2. União Mahalanobis", smd_abs = abs(smd_doador_uniao)),
    bal_ms |>
      dplyr::transmute(variavel, estagio = "3. Sintético multisynth", smd_abs = abs(smd_sintetico)),
    bal_scm |>
      dplyr::transmute(variavel, estagio = "4. Sintético Clássico Empilhado", smd_abs = abs(smd_sintetico))
  ) |>
    dplyr::mutate(
      variavel_rot = factor(rotulos[variavel], levels = rev(rotulos))
    )

  ggplot2::ggplot(df, ggplot2::aes(x = smd_abs, y = variavel_rot, color = estagio, shape = estagio)) +
    ggplot2::geom_vline(xintercept = 0.1, linetype = "dashed", color = "grey45") +
    ggplot2::geom_point(size = 3.2, position = ggplot2::position_dodge(width = 0.35)) +
    ggplot2::scale_color_manual(values = c(
      "1. Doadores brutos" = "#95A5A6",
      "2. União Mahalanobis" = "#2E86C1",
      "3. Sintético multisynth" = "#1B4F72",
      "4. Sintético Clássico Empilhado" = "#B03A2E"
    )) +
    ggplot2::labs(
      title = "Equilíbrio de Covariáveis Pré-Tratamento (2017–2019 e Saldo 2020)",
      subtitle = "Diferença Padronizada Absoluta de Médias (|SMD|); linha tracejada em 0,10",
      x = "|SMD| (Tratados − Controles)",
      y = NULL,
      color = NULL,
      shape = NULL
    ) +
    ggplot2::theme_minimal(base_size = 11) +
    ggplot2::theme(legend.position = "bottom", panel.grid.minor = ggplot2::element_blank())
}

plotar_event_study_comparativo <- function(
  din_ms,
  din_scm,
  titulo = "Event Study: Efeito da Tarifa Zero sobre a Taxa Líquida do CAGED (p.p.)",
  subtitulo = "Novo CAGED 2020–2025 (coortes 2021–2025) | IC 95% (Wild Bootstrap no multisynth; Jackknife no SCM empilhado)",
  eixo_y = "Efeito estimado em p.p. sobre estoque CLT (t − 1)"
) {
  df <- dplyr::bind_rows(
    din_ms |> dplyr::mutate(rotulo = "Augmented SCM (multisynth)"),
    din_scm |> dplyr::mutate(rotulo = "SCM Clássico Empilhado (unit-by-unit)")
  )

  ggplot2::ggplot(
    df,
    ggplot2::aes(x = e, y = att, color = rotulo, fill = rotulo, shape = rotulo)
  ) +
    ggplot2::geom_hline(yintercept = 0, linetype = "dashed", color = "grey45") +
    ggplot2::geom_vline(xintercept = -0.5, linetype = "dotted", color = "grey35") +
    ggplot2::geom_ribbon(
      ggplot2::aes(ymin = ic_inf, ymax = ic_sup),
      alpha = 0.14,
      color = NA
    ) +
    ggplot2::geom_line(linewidth = 0.85, position = ggplot2::position_dodge(width = 0.18)) +
    ggplot2::geom_point(size = 2.4, position = ggplot2::position_dodge(width = 0.18)) +
    ggplot2::scale_x_continuous(breaks = sort(unique(df$e))) +
    ggplot2::scale_color_manual(values = c(
      "Augmented SCM (multisynth)" = "#1B4F72",
      "SCM Clássico Empilhado (unit-by-unit)" = "#B03A2E"
    )) +
    ggplot2::scale_fill_manual(values = c(
      "Augmented SCM (multisynth)" = "#1B4F72",
      "SCM Clássico Empilhado (unit-by-unit)" = "#B03A2E"
    )) +
    ggplot2::labs(
      title = titulo,
      subtitle = subtitulo,
      x = "Tempo relativo à adoção da Tarifa Zero (anos, e = t − g)",
      y = eixo_y,
      color = NULL,
      fill = NULL,
      shape = NULL
    ) +
    ggplot2::theme_minimal(base_size = 11) +
    ggplot2::theme(
      legend.position = "bottom",
      panel.grid.minor = ggplot2::element_blank()
    )
}

plotar_event_study_decomp <- function(adm_ms, adm_scm, desl_ms, desl_scm) {
  p1 <- plotar_event_study_comparativo(
    adm_ms$dinamico,
    adm_scm$dinamico,
    titulo = "A. Taxa de Admissões (p.p.)",
    subtitulo = NULL,
    eixo_y = "Efeito estimado (p.p.)"
  )
  p2 <- plotar_event_study_comparativo(
    desl_ms$dinamico,
    desl_scm$dinamico,
    titulo = "B. Taxa de Desligamentos (p.p.)",
    subtitulo = NULL,
    eixo_y = "Efeito estimado (p.p.)"
  )
  p1 + p2 + patchwork::plot_layout(guides = "collect") &
    ggplot2::theme(legend.position = "bottom")
}

plotar_trajetorias_tratado_sintetico <- function(traj_ms, din_scm) {
  df_ms <- traj_ms |>
    dplyr::select(e, y_tratado, y_sintetico) |>
    tidyr::pivot_longer(
      cols = c(y_tratado, y_sintetico),
      names_to = "serie",
      values_to = "valor"
    ) |>
    dplyr::mutate(
      painel = "A. Augmented SCM (multisynth)",
      serie = ifelse(serie == "y_tratado", "Tratados (observado)", "Controle sintético")
    )

  df_scm <- din_scm |>
    dplyr::select(e, y_tratado, y_sintetico) |>
    tidyr::pivot_longer(
      cols = c(y_tratado, y_sintetico),
      names_to = "serie",
      values_to = "valor"
    ) |>
    dplyr::mutate(
      painel = "B. SCM Clássico Empilhado (unit-by-unit)",
      serie = ifelse(serie == "y_tratado", "Tratados (observado)", "Controle sintético")
    )

  df <- dplyr::bind_rows(df_ms, df_scm)

  ggplot2::ggplot(df, ggplot2::aes(x = e, y = valor, color = serie, linetype = serie)) +
    ggplot2::geom_hline(yintercept = 0, color = "grey75", linewidth = 0.4) +
    ggplot2::geom_vline(xintercept = -0.5, linetype = "dotted", color = "grey35") +
    ggplot2::geom_line(linewidth = 0.9) +
    ggplot2::geom_point(size = 1.9) +
    ggplot2::facet_wrap(~ painel, ncol = 2L) +
    ggplot2::scale_x_continuous(breaks = sort(unique(df$e))) +
    ggplot2::scale_color_manual(values = c(
      "Tratados (observado)" = "#1B4F72",
      "Controle sintético" = "#D35400"
    )) +
    ggplot2::scale_linetype_manual(values = c(
      "Tratados (observado)" = "solid",
      "Controle sintético" = "dashed"
    )) +
    ggplot2::labs(
      title = "Trajetória Média em Tempo de Evento: Municípios Tratados vs. Contrafactual Sintético",
      x = "Tempo relativo à adoção (anos, e = t − g)",
      y = "Taxa líquida de movimentação CAGED (p.p.)",
      color = NULL,
      linetype = NULL
    ) +
    ggplot2::theme_minimal(base_size = 11) +
    ggplot2::theme(
      legend.position = "bottom",
      panel.grid.minor = ggplot2::element_blank()
    )
}

plotar_placebos <- function(din_pl_ms, din_pl_scm, diag_trat, pl_espaco) {
  df_tempo <- dplyr::bind_rows(
    din_pl_ms |> dplyr::mutate(rotulo = "multisynth (placebo -2 anos)"),
    din_pl_scm |> dplyr::mutate(rotulo = "SCM Empilhado (placebo -2 anos)")
  )

  p_tempo <- ggplot2::ggplot(
    df_tempo,
    ggplot2::aes(x = e, y = att, color = rotulo, fill = rotulo)
  ) +
    ggplot2::geom_hline(yintercept = 0, linetype = "dashed", color = "grey45") +
    ggplot2::geom_vline(xintercept = -0.5, linetype = "dotted", color = "grey35") +
    ggplot2::geom_ribbon(ggplot2::aes(ymin = ic_inf, ymax = ic_sup), alpha = 0.14, color = NA) +
    ggplot2::geom_line(linewidth = 0.8) +
    ggplot2::geom_point(size = 2.1) +
    ggplot2::scale_x_continuous(breaks = sort(unique(df_tempo$e))) +
    ggplot2::scale_color_manual(values = c(
      "multisynth (placebo -2 anos)" = "#1B4F72",
      "SCM Empilhado (placebo -2 anos)" = "#B03A2E"
    )) +
    ggplot2::scale_fill_manual(values = c(
      "multisynth (placebo -2 anos)" = "#1B4F72",
      "SCM Empilhado (placebo -2 anos)" = "#B03A2E"
    )) +
    ggplot2::labs(
      title = "A. Placebo no Tempo (-2 anos, 2020–2023)",
      x = "Tempo relativo fictício (anos)",
      y = "Efeito placebo (p.p.)",
      color = NULL,
      fill = NULL
    ) +
    ggplot2::theme_minimal(base_size = 10.5) +
    ggplot2::theme(legend.position = "bottom", panel.grid.minor = ggplot2::element_blank())

  df_rmspe <- dplyr::bind_rows(
    tibble::tibble(grupo = "Tratados", razao = diag_trat$razao_rmspe),
    tibble::tibble(grupo = "Placebos no espaço", razao = pl_espaco$unidades$razao_rmspe)
  ) |>
    dplyr::filter(is.finite(razao), razao > 0)

  # Com T_pre curto (1-5 anos) e K=50, muitas unidades atingem pre-RMSPE ~ 10^-6
  # no casco convexo; escala log10 exibe toda a distribuicao sem distorcao visual.
  med_t <- stats::median(diag_trat$razao_rmspe, na.rm = TRUE)
  med_p <- stats::median(pl_espaco$unidades$razao_rmspe, na.rm = TRUE)

  p_espaco <- ggplot2::ggplot(
    df_rmspe,
    ggplot2::aes(x = razao, fill = grupo, color = grupo)
  ) +
    ggplot2::geom_density(alpha = 0.25, linewidth = 0.8) +
    ggplot2::geom_vline(xintercept = med_t, color = "#B03A2E", linetype = "solid", linewidth = 0.8) +
    ggplot2::geom_vline(xintercept = med_p, color = "#5D6D7E", linetype = "dashed", linewidth = 0.8) +
    ggplot2::scale_x_log10(
      labels = scales::label_log(digits = 1)
    ) +
    ggplot2::scale_fill_manual(values = c("Tratados" = "#B03A2E", "Placebos no espaço" = "#5D6D7E")) +
    ggplot2::scale_color_manual(values = c("Tratados" = "#B03A2E", "Placebos no espaço" = "#5D6D7E")) +
    ggplot2::labs(
      title = sprintf(
        "B. Razão Pós/Pré-RMSPE (p = %.3f)",
        pl_espaco$p_valor_rmspe
      ),
      x = "Razão Pós-RMSPE / Pré-RMSPE (escala log10)",
      y = "Densidade",
      fill = NULL,
      color = NULL
    ) +
    ggplot2::theme_minimal(base_size = 10.5) +
    ggplot2::theme(legend.position = "bottom", panel.grid.minor = ggplot2::element_blank())

  p_tempo + p_espaco
}

slugificar_nome <- function(texto) {
  s <- iconv(as.character(texto), from = "UTF-8", to = "ASCII//TRANSLIT")
  s <- ifelse(is.na(s), as.character(texto), s)
  s <- tolower(s)
  s <- gsub("[^a-z0-9]+", "_", s)
  gsub("^_+|_+$", "", s)
}

plotar_cidade_scm <- function(
  df_cidade,
  nome_muni,
  uf,
  g_trat
) {
  rot_obs <- sprintf("%s (%s)", nome_muni, uf)
  rot_sint <- sprintf("Sint. %s", nome_muni)

  df_plot <- df_cidade |>
    dplyr::arrange(ano) |>
    dplyr::select(ano, obs = y_tratado, sint = y_sintetico) |>
    tidyr::pivot_longer(cols = c(obs, sint), names_to = "serie", values_to = "valor") |>
    dplyr::mutate(
      serie = factor(
        ifelse(serie == "obs", rot_obs, rot_sint),
        levels = c(rot_obs, rot_sint)
      )
    )

  ano_ini <- min(df_plot$ano)
  ano_fim <- max(df_plot$ano)
  passo_x <- if ((ano_fim - ano_ini) <= 6L) 1L else 2L
  anos_breaks <- seq(ano_ini, ano_fim, by = passo_x)

  ggplot2::ggplot(df_plot, ggplot2::aes(x = ano, y = valor, linetype = serie, linewidth = serie)) +
    ggplot2::geom_hline(yintercept = 0, color = "grey82", linewidth = 0.4) +
    ggplot2::geom_vline(
      xintercept = as.integer(g_trat),
      linetype = "dashed",
      color = "grey65",
      linewidth = 0.55
    ) +
    ggplot2::geom_line(color = "black") +
    ggplot2::scale_linetype_manual(values = stats::setNames(c("solid", "dashed"), c(rot_obs, rot_sint))) +
    ggplot2::scale_linewidth_manual(values = stats::setNames(c(1.15, 0.9), c(rot_obs, rot_sint))) +
    ggplot2::scale_x_continuous(breaks = anos_breaks) +
    ggplot2::scale_y_continuous(
      labels = scales::label_number(big.mark = ".", decimal.mark = ",", accuracy = 0.1)
    ) +
    ggplot2::labs(
      title = sprintf("%s (%s) — Tarifa Zero (%d)", nome_muni, uf, as.integer(g_trat)),
      x = "Ano",
      y = "Taxa líquida CAGED (p.p. sobre CLT t−1)",
      linetype = NULL,
      linewidth = NULL
    ) +
    ggplot2::theme_classic(base_size = 11) +
    ggplot2::theme(
      plot.title = ggplot2::element_text(size = 11, hjust = 0.5, margin = ggplot2::margin(b = 6)),
      axis.line = ggplot2::element_line(color = "black", linewidth = 0.5),
      axis.ticks = ggplot2::element_line(color = "black", linewidth = 0.45),
      axis.ticks.length = grid::unit(0.16, "cm"),
      axis.text = ggplot2::element_text(color = "black"),
      legend.position = "bottom",
      legend.background = ggplot2::element_rect(color = "black", fill = "white", linewidth = 0.45),
      legend.key.width = grid::unit(1.6, "cm"),
      legend.margin = ggplot2::margin(4, 10, 4, 10),
      legend.box.margin = ggplot2::margin(t = 6)
    )
}

exportar_graficos_cidades_scm <- function(
  scm_obj,
  dir_saida,
  prefixo_rel = NULL,
  largura = 6.2,
  altura = 4.3,
  dpi = 120
) {
  dir.create(dir_saida, recursive = TRUE, showWarnings = FALSE)
  meta <- scm_obj$diag_unidades |>
    dplyr::arrange(g_trat, abbrev_state, name_muni)
  gaps <- scm_obj$gaps

  registros <- vector("list", nrow(meta))
  for (i in seq_len(nrow(meta))) {
    cod <- meta$code_muni[i]
    nm <- meta$name_muni[i]
    uf <- meta$abbrev_state[i]
    g_i <- meta$g_trat[i]

    nome_arq <- sprintf("%d_%s_%s.png", cod, slugificar_nome(nm), tolower(uf))
    caminho_abs <- file.path(dir_saida, nome_arq)
    caminho_rel <- if (is.null(prefixo_rel)) nome_arq else file.path(prefixo_rel, nome_arq)
    caminho_rel <- gsub("\\\\", "/", caminho_rel)

    df_i <- gaps[gaps$code_muni == cod, , drop = FALSE]
    p_i <- plotar_cidade_scm(df_i, nome_muni = nm, uf = uf, g_trat = g_i)

    ggplot2::ggsave(
      filename = caminho_abs,
      plot = p_i,
      width = largura,
      height = altura,
      dpi = dpi,
      bg = "white"
    )

    registros[[i]] <- tibble::tibble(
      code_muni = cod,
      name_muni = nm,
      abbrev_state = uf,
      g_trat = g_i,
      rmspe_pre = meta$rmspe_pre[i],
      att_unidade = meta$att_unidade[i],
      arquivo_abs = caminho_abs,
      arquivo_rel = caminho_rel
    )
  }

  dplyr::bind_rows(registros)
}

criar_modelo_modelsummary <- function(
  modelo_item,
  metodo_rotulo = NULL,
  donor_rotulo = "Mahalanobis (K=50)",
  covs_rotulo = "PIB + IFGF (2)",
  incluir_event_study = FALSE,
  horizontes_es = 0:4
) {
  r <- modelo_item$resumo
  if (is.null(metodo_rotulo)) {
    metodo_rotulo <- ifelse(r$metodo == "multisynth", "multisynth", "SCM Empilhado")
  }

  tidy_base <- data.frame(
    term = "ATT Médio (Pós)",
    estimate = as.numeric(r$att_medio),
    std.error = as.numeric(r$ep),
    p.value = as.numeric(r$p_valor),
    conf.low = as.numeric(r$ic_inf),
    conf.high = as.numeric(r$ic_sup),
    stringsAsFactors = FALSE
  )

  if (isTRUE(incluir_event_study) && !is.null(modelo_item$dinamico)) {
    es <- modelo_item$dinamico |>
      dplyr::filter(e %in% as.integer(horizontes_es), !is.na(ep))
    if (nrow(es) > 0L) {
      tidy_es <- data.frame(
        term = sprintf("Evento e = %+d", es$e),
        estimate = as.numeric(es$att),
        std.error = as.numeric(es$ep),
        p.value = as.numeric(es$p_valor),
        conf.low = as.numeric(es$ic_inf),
        conf.high = as.numeric(es$ic_sup),
        stringsAsFactors = FALSE
      )
      tidy_base <- rbind(tidy_base, tidy_es)
    }
  }

  glance_df <- data.frame(
    metodo = as.character(metodo_rotulo),
    donor_pool = as.character(donor_rotulo),
    covariaveis = as.character(covs_rotulo),
    rmspe_pre = as.numeric(r$rmspe_pre),
    hhi_medio = as.numeric(r$hhi_medio),
    n_tratados = as.integer(r$n_tratados),
    n_doadores = as.integer(r$n_doadores),
    stringsAsFactors = FALSE
  )

  structure(
    list(tidy = tidy_base, glance = glance_df),
    class = "modelsummary_list"
  )
}

obter_gof_map_scm <- function() {
  tibble::tribble(
    ~raw,          ~clean,                  ~fmt,
    "metodo",      "Estimador",             0,
    "donor_pool",  "Donor pool",            0,
    "covariaveis", "Covariáveis",           0,
    "rmspe_pre",   "Pré-RMSPE (traj.)",     3,
    "hhi_medio",   "HHI médio dos pesos",   4,
    "n_tratados",  "N Municípios tratados", 0,
    "n_doadores",  "N Doadores no pool",    0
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

  modelsummary::modelsummary(
    models = lista_modelos,
    output = output,
    title = titulo,
    fmt = 3,
    stars = c("*" = 0.1, "**" = 0.05, "***" = 0.01),
    statistic = c("({std.error})", "[{conf.low}; {conf.high}]"),
    gof_map = obter_gof_map_scm(),
    notes = notas
  )
}

exportar_tabela_artigo_modelsummary <- function(
  lista_modelos,
  caminho_tex,
  caminho_png = NULL,
  titulo = NULL,
  notas = NULL
) {
  dir.create(dirname(caminho_tex), recursive = TRUE, showWarnings = FALSE)
  gof_mapa <- obter_gof_map_scm()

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

  # Escapa '%' nao escapado nas linhas de nota para compilacao LaTeX limpa.
  linhas_tex <- readLines(caminho_tex, encoding = "UTF-8", warn = FALSE)
  idx_nota <- grepl("^\\\\multicolumn\\{", linhas_tex)
  linhas_tex[idx_nota] <- gsub("(?<!\\\\)%", "\\\\%", linhas_tex[idx_nota], perl = TRUE)
  writeLines(linhas_tex, caminho_tex, useBytes = TRUE)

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

montar_listas_modelsummary <- function(resultado) {
  princ <- list(
    "(1) multisynth (Saldo)" = criar_modelo_modelsummary(
      resultado$principal$multisynth,
      metodo_rotulo = "multisynth (FE=F)",
      donor_rotulo = "União K=50",
      covs_rotulo = "PIB + IFGF (2)",
      incluir_event_study = TRUE
    ),
    "(2) SCM Clássico (Saldo)" = criar_modelo_modelsummary(
      resultado$principal$scm_empilhado,
      metodo_rotulo = "SCM Empilhado",
      donor_rotulo = "Top-50/unid.",
      covs_rotulo = "PIB + IFGF (2)",
      incluir_event_study = TRUE
    ),
    "(3) SCM (<= 2x RMSPE)" = criar_modelo_modelsummary(
      resultado$robustez$corte_rmspe_scm,
      metodo_rotulo = "SCM Empilhado",
      donor_rotulo = "Top-50 (corte)",
      covs_rotulo = "PIB + IFGF (2)",
      incluir_event_study = TRUE
    ),
    "(4) multisynth (Adm.)" = criar_modelo_modelsummary(
      resultado$principal$admissoes_ms,
      metodo_rotulo = "multisynth (FE=F)",
      donor_rotulo = "União K=50",
      covs_rotulo = "PIB + IFGF (2)",
      incluir_event_study = TRUE
    ),
    "(5) multisynth (Desl.)" = criar_modelo_modelsummary(
      resultado$principal$desligamentos_ms,
      metodo_rotulo = "multisynth (FE=F)",
      donor_rotulo = "União K=50",
      covs_rotulo = "PIB + IFGF (2)",
      incluir_event_study = TRUE
    )
  )

  rob_a <- list(
    "(1) Pl. -2a (ms)" = criar_modelo_modelsummary(resultado$robustez$placebo_tempo_ms, "multisynth (FE=F)", "União K=50 (20-21)", "PIB + IFGF (2)"),
    "(2) Pl. -2a (SCM)" = criar_modelo_modelsummary(resultado$robustez$placebo_tempo_scm, "SCM Empilhado", "Top-50 (20-21)", "PIB + IFGF (2)"),
    "(3) 22-25 FE (ms)" = criar_modelo_modelsummary(resultado$robustez$coortes_2225_ms, "multisynth (FE=T)", "União K=50 (20-21)", "PIB + IFGF (2)"),
    "(4) 22-25 (SCM)" = criar_modelo_modelsummary(resultado$robustez$coortes_2225_scm, "SCM Empilhado", "Top-50 (20-21)", "PIB + IFGF (2)"),
    "(5) Antigo 15-19 (ms)" = criar_modelo_modelsummary(resultado$robustez$antigo_1519_ms, "multisynth (FE=T)", "União K=50 (13-14)", "PIB + IFGF (2)"),
    "(6) Antigo 15-19 (SCM)" = criar_modelo_modelsummary(resultado$robustez$antigo_1519_scm, "SCM Empilhado", "Top-50 (13-14)", "PIB + IFGF (2)"),
    "(7) Fixo 2019 (ms)" = criar_modelo_modelsummary(resultado$robustez$fixo19_ms, "multisynth (FE=F)", "União K=50", "PIB + IFGF (2)"),
    "(8) Fixo 2019 (SCM)" = criar_modelo_modelsummary(resultado$robustez$fixo19_scm, "SCM Empilhado", "Top-50/unid.", "PIB + IFGF (2)")
  )

  rob_b <- list(
    "(1) K=30" = criar_modelo_modelsummary(resultado$robustez$k30_ms, "multisynth", "União K=30", "PIB + IFGF (2)"),
    "(2) K=100" = criar_modelo_modelsummary(resultado$robustez$k100_ms, "multisynth", "União K=100", "PIB + IFGF (2)"),
    "(3) Sem Covs" = criar_modelo_modelsummary(resultado$robustez$sem_covs_ms, "multisynth", "União K=50", "Nenhuma"),
    "(4) nu = 0" = criar_modelo_modelsummary(resultado$robustez$nu0_ms, "multisynth (nu=0)", "União K=50", "PIB + IFGF (2)"),
    "(5) nu = 1" = criar_modelo_modelsummary(resultado$robustez$nu1_ms, "multisynth (nu=1)", "União K=50", "PIB + IFGF (2)"),
    "(6) Ônibus" = criar_modelo_modelsummary(resultado$robustez$onibus_ms, "multisynth", "União K=50", "PIB + IFGF (2)"),
    "(7) S/ Quedas" = criar_modelo_modelsummary(resultado$robustez$sem_quedas_ms, "multisynth", "União K=50", "PIB + IFGF (2)"),
    "(8) Log(Adm.)" = criar_modelo_modelsummary(resultado$robustez$log_adm_ms, "multisynth", "União K=50", "PIB + IFGF (2)"),
    "(9) Log(Desl.)" = criar_modelo_modelsummary(resultado$robustez$log_desl_ms, "multisynth", "União K=50", "PIB + IFGF (2)")
  )

  rob_c <- list(
    "(1) K=30" = criar_modelo_modelsummary(resultado$robustez$k30_scm, "SCM Empilhado", "Top-30/unid.", "PIB + IFGF (2)"),
    "(2) K=100" = criar_modelo_modelsummary(resultado$robustez$k100_scm, "SCM Empilhado", "Top-100/unid.", "PIB + IFGF (2)"),
    "(3) Sem Covs" = criar_modelo_modelsummary(resultado$robustez$sem_covs_scm, "SCM Empilhado", "Top-50/unid.", "Nenhuma"),
    "(4) Ônibus" = criar_modelo_modelsummary(resultado$robustez$onibus_scm, "SCM Empilhado", "Top-50/unid.", "PIB + IFGF (2)"),
    "(5) S/ Quedas" = criar_modelo_modelsummary(resultado$robustez$sem_quedas_scm, "SCM Empilhado", "Top-50/unid.", "PIB + IFGF (2)"),
    "(6) Taxa Adm." = criar_modelo_modelsummary(resultado$principal$admissoes_scm, "SCM Empilhado", "Top-50/unid.", "PIB + IFGF (2)"),
    "(7) Taxa Desl." = criar_modelo_modelsummary(resultado$principal$desligamentos_scm, "SCM Empilhado", "Top-50/unid.", "PIB + IFGF (2)"),
    "(8) Log(Adm.)" = criar_modelo_modelsummary(resultado$robustez$log_adm_scm, "SCM Empilhado", "Top-50/unid.", "PIB + IFGF (2)"),
    "(9) Log(Desl.)" = criar_modelo_modelsummary(resultado$robustez$log_desl_scm, "SCM Empilhado", "Top-50/unid.", "PIB + IFGF (2)")
  )

  list(principal = princ, robustez_a = rob_a, robustez_b = rob_b, robustez_c = rob_c)
}

exportar_tabelas_latex <- function(
  resultado,
  dir_saida = file.path("analises", "tabelas_latex"),
  dir_fig = NULL
) {
  listas <- montar_listas_modelsummary(resultado)

  png_princ <- if (!is.null(dir_fig)) file.path(dir_fig, "tab_principal_caged_scm.png") else NULL
  png_rob_a <- if (!is.null(dir_fig)) file.path(dir_fig, "tab_robustez_a_caged_scm.png") else NULL
  png_rob_b <- if (!is.null(dir_fig)) file.path(dir_fig, "tab_robustez_b_caged_scm.png") else NULL
  png_rob_c <- if (!is.null(dir_fig)) file.path(dir_fig, "tab_robustez_c_caged_scm.png") else NULL

  arq_princ <- exportar_tabela_artigo_modelsummary(
    lista_modelos = listas$principal,
    caminho_tex = file.path(dir_saida, "tab_principal_caged_scm.tex"),
    caminho_png = png_princ,
    titulo = "Tabela 1: Impacto da Tarifa Zero na Movimentação Formal do CAGED (2020–2025, p.p.)",
    notas = paste(
      "Desfechos em p.p. sobre o estoque CLT defasado da RAIS (t-1). Erros-padrão em parênteses",
      "(Wild Bootstrap 1.000 iter. no multisynth; Jackknife entre unidades no SCM Clássico) e IC 95% entre colchetes."
    )
  )

  arq_rob_a <- exportar_tabela_artigo_modelsummary(
    lista_modelos = listas$robustez_a,
    caminho_tex = file.path(dir_saida, "tab_robustez_a_caged_scm.tex"),
    caminho_png = png_rob_a,
    titulo = "Tabela 2 (Painel A): Robustez — Placebo no Tempo (-2a), Coortes 2022–2025 (FE), Antigo CAGED e Denom. Fixo 2019",
    notas = paste(
      "Desfecho: taxa líquida de movimentação do CAGED em p.p. (colunas 7-8 normalizadas pelo estoque CLT fixo de 2019).",
      "Erros-padrão em parênteses e IC 95% entre colchetes."
    )
  )

  arq_rob_b <- exportar_tabela_artigo_modelsummary(
    lista_modelos = listas$robustez_b,
    caminho_tex = file.path(dir_saida, "tab_robustez_b_caged_scm.tex"),
    caminho_png = png_rob_b,
    titulo = "Tabela 2 (Painel B): Robustez — Augmented SCM (multisynth): K, Covariáveis, nu, Amostra e Escala Log",
    notas = paste(
      "Colunas (1)-(7) em p.p. (taxa_saldo); colunas (8)-(9) em log-pontos (log_admissoes e log_desligamentos).",
      "Erros-padrão Wild Bootstrap (1.000 iter.) em parênteses e IC 95% entre colchetes."
    )
  )

  arq_rob_c <- exportar_tabela_artigo_modelsummary(
    lista_modelos = listas$robustez_c,
    caminho_tex = file.path(dir_saida, "tab_robustez_c_caged_scm.tex"),
    caminho_png = png_rob_c,
    titulo = "Tabela 2 (Painel C): Robustez — SCM Clássico Empilhado: K, Covariáveis, Amostra, Fluxos e Escala Log",
    notas = paste(
      "Colunas (1)-(7) em p.p. sobre estoque CLT (t-1); colunas (8)-(9) em log-pontos (admissões e desligamentos).",
      "Erros-padrão Jackknife entre unidades em parênteses e IC 95% entre colchetes."
    )
  )

  invisible(list(
    principal = arq_princ,
    robustez_a = arq_rob_a,
    robustez_b = arq_rob_b,
    robustez_c = arq_rob_c
  ))
}

# ------------------------------------------------------------------------------
# 8. Orquestrador principal
# ------------------------------------------------------------------------------

rodar_analise_completa <- function(
  usar_cache = FALSE,
  n_boot = 1000L,
  n_placebos_espaco = 200L,
  k_principal = 50L,
  seed = 20261220L,
  exportar_latex = TRUE
) {
  verificar_pacotes_analise()

  message("1/6 Baixando assets da release data, planilha TZ (gs4_deauth) e referencia geobr...")
  bases <- baixar_assets_release(usar_cache = usar_cache)
  tz_bruto <- ler_tarifa_zero_gsheets(usar_cache = usar_cache)
  geo <- obter_referencia_geobr(ano = 2022L, usar_cache = usar_cache)

  message("2/6 Auditando Tarifa Zero (excluindo encerradas), RAIS CLT e montando painel Novo CAGED 2020-2025...")
  tz_limpo <- padronizar_tarifa_zero(tz_bruto$vigentes, tz_bruto$encerradas, geo)
  quedas_rais <- identificar_quedas_transitorias_rais(
    bases$rais,
    coluna = "vinculos_ativos_clt",
    anos_avaliados = 2019:2024
  )
  covs_1719 <- preparar_covariaveis_pre(
    pib = bases$pib,
    firjan = bases$firjan,
    municipios_geobr = geo,
    anos_base = 2017:2019
  )

  painel_princ <- montar_painel_caged_scm(
    caged = bases$caged,
    rais = bases$rais,
    covs_pre = covs_1719$dados,
    tz_limpo = tz_limpo,
    anos_painel = 2020:2025,
    coortes_alvo = 2021:2025,
    serie_esperada = "novo",
    ano_estoque_fixo = 2019L
  )

  message(sprintf("3/6 Selecionando donor pool por Mahalanobis (K = %d por tratado)...", k_principal))
  mahal_50 <- selecionar_doadores_mahalanobis(
    painel_princ$painel,
    vars_dist = VARS_MAHALANOBIS,
    k_doadores = k_principal
  )

  message("4/6 Estimando estrategias principais (multisynth e SCM Classico Empilhado: saldo, admissoes e desligamentos)...")
  # fixedeff = FALSE obrigatorio com coorte 2021 (T_pre = 1 em 2020).
  ms_princ <- estimar_multisynth_scm(
    painel_uniao = mahal_50$painel_uniao,
    desfecho = "taxa_saldo",
    covs = COVS_MODELO,
    nu = NULL,
    n_leads = 5L,
    n_lags = 5L,
    fixedeff = FALSE,
    time_cohort = TRUE,
    inf_type = "bootstrap",
    n_boot = n_boot,
    seed = seed,
    especificacao = "Principal: taxa_saldo, Coortes 2021-2025, K=50, 3 covs"
  )

  scm_princ <- estimar_scm_empilhado(
    painel = painel_princ$painel,
    mapa_doadores = mahal_50$mapa_doadores,
    desfecho = "taxa_saldo",
    covs = COVS_MODELO,
    e_min = -5L,
    e_max = 4L,
    n_placebos_espaco = n_placebos_espaco,
    k_placebo = k_principal,
    seed = seed,
    especificacao = "Principal: taxa_saldo, Coortes 2021-2025, K=50, 3 covs"
  )

  adm_ms <- estimar_multisynth_scm(
    painel_uniao = mahal_50$painel_uniao,
    desfecho = "taxa_admissoes",
    covs = COVS_MODELO,
    n_leads = 5L,
    n_lags = 5L,
    fixedeff = FALSE,
    time_cohort = TRUE,
    inf_type = "bootstrap",
    n_boot = n_boot,
    seed = seed,
    especificacao = "Decomposicao: taxa_admissoes (p.p.)"
  )
  adm_scm <- estimar_scm_empilhado(
    painel = painel_princ$painel,
    mapa_doadores = mahal_50$mapa_doadores,
    desfecho = "taxa_admissoes",
    covs = COVS_MODELO,
    e_min = -5L,
    e_max = 4L,
    n_placebos_espaco = 0L,
    seed = seed,
    especificacao = "Decomposicao: taxa_admissoes (p.p.)"
  )

  desl_ms <- estimar_multisynth_scm(
    painel_uniao = mahal_50$painel_uniao,
    desfecho = "taxa_desligamentos",
    covs = COVS_MODELO,
    n_leads = 5L,
    n_lags = 5L,
    fixedeff = FALSE,
    time_cohort = TRUE,
    inf_type = "bootstrap",
    n_boot = n_boot,
    seed = seed,
    especificacao = "Decomposicao: taxa_desligamentos (p.p.)"
  )
  desl_scm <- estimar_scm_empilhado(
    painel = painel_princ$painel,
    mapa_doadores = mahal_50$mapa_doadores,
    desfecho = "taxa_desligamentos",
    covs = COVS_MODELO,
    e_min = -5L,
    e_max = 4L,
    n_placebos_espaco = 0L,
    seed = seed,
    especificacao = "Decomposicao: taxa_desligamentos (p.p.)"
  )

  diag_residual <- calcular_diagnostico_residual_porte(
    mahal_50$painel_uniao,
    ms_princ$pesos_doadores
  )

  message("5/6 Executando bateria completa de placebos e robustez...")
  # R1: Placebo no tempo (-2 anos no pre-periodo 2020-2023, coortes reais 2024-2025)
  pl_tempo_obj <- construir_painel_placebo_tempo(
    caged = bases$caged,
    rais = bases$rais,
    covs_pre = covs_1719$dados,
    tz_limpo = tz_limpo,
    deslocamento_anos = 2L,
    k_doadores = k_principal
  )
  r1_pl_ms <- estimar_multisynth_scm(
    painel_uniao = pl_tempo_obj$mahal$painel_uniao,
    desfecho = "taxa_saldo",
    covs = COVS_MODELO,
    n_leads = 2L,
    n_lags = 3L,
    fixedeff = FALSE,
    time_cohort = TRUE,
    inf_type = "bootstrap",
    n_boot = n_boot,
    seed = seed,
    especificacao = "Placebo no tempo (-2 anos, 2020-2023)"
  )
  r1_pl_scm <- estimar_scm_empilhado(
    painel = pl_tempo_obj$painel$painel,
    mapa_doadores = pl_tempo_obj$mahal$mapa_doadores,
    desfecho = "taxa_saldo",
    covs = COVS_MODELO,
    e_min = -3L,
    e_max = 1L,
    n_placebos_espaco = 0L,
    seed = seed,
    especificacao = "Placebo no tempo (-2 anos, 2020-2023)"
  )

  # R2: Coortes 2022-2025 com fixedeff = TRUE (T_pre = 2..5 anos)
  painel_2225 <- montar_painel_caged_scm(
    caged = bases$caged,
    rais = bases$rais,
    covs_pre = covs_1719$dados,
    tz_limpo = tz_limpo,
    anos_painel = 2020:2025,
    coortes_alvo = 2022:2025,
    serie_esperada = "novo",
    ano_estoque_fixo = 2019L
  )
  mahal_2225 <- selecionar_doadores_mahalanobis(
    painel_2225$painel,
    vars_dist = VARS_MAHALANOBIS,
    k_doadores = k_principal
  )
  r2_2225_ms <- estimar_multisynth_scm(
    painel_uniao = mahal_2225$painel_uniao,
    desfecho = "taxa_saldo",
    covs = COVS_MODELO,
    n_leads = 4L,
    n_lags = 5L,
    fixedeff = TRUE,
    time_cohort = TRUE,
    inf_type = "bootstrap",
    n_boot = n_boot,
    seed = seed,
    especificacao = "Coortes 2022-2025 com efeito fixo (T_pre >= 2)"
  )
  r2_2225_scm <- estimar_scm_empilhado(
    painel = painel_2225$painel,
    mapa_doadores = mahal_2225$mapa_doadores,
    desfecho = "taxa_saldo",
    covs = COVS_MODELO,
    e_min = -5L,
    e_max = 3L,
    n_placebos_espaco = 0L,
    seed = seed,
    especificacao = "Coortes 2022-2025 (T_pre >= 2)"
  )

  # R3: Painel historico separado — Antigo CAGED (2013-2019, coortes 2015-2019, FE=TRUE)
  covs_1314 <- preparar_covariaveis_pre(
    pib = bases$pib,
    firjan = bases$firjan,
    municipios_geobr = geo,
    anos_base = 2013:2014
  )
  painel_antigo <- montar_painel_caged_scm(
    caged = bases$caged,
    rais = bases$rais,
    covs_pre = covs_1314$dados,
    tz_limpo = tz_limpo,
    anos_painel = 2013:2019,
    coortes_alvo = 2015:2019,
    serie_esperada = "antigo",
    ano_estoque_fixo = 2013L
  )
  mahal_antigo <- selecionar_doadores_mahalanobis(
    painel_antigo$painel,
    vars_dist = VARS_MAHALANOBIS,
    k_doadores = k_principal
  )
  r3_antigo_ms <- estimar_multisynth_scm(
    painel_uniao = mahal_antigo$painel_uniao,
    desfecho = "taxa_saldo",
    covs = COVS_MODELO,
    n_leads = 5L,
    n_lags = 6L,
    fixedeff = TRUE,
    time_cohort = TRUE,
    inf_type = "bootstrap",
    n_boot = n_boot,
    seed = seed,
    especificacao = "Antigo CAGED 2013-2019 (coortes 2015-2019, FE=T)"
  )
  r3_antigo_scm <- estimar_scm_empilhado(
    painel = painel_antigo$painel,
    mapa_doadores = mahal_antigo$mapa_doadores,
    desfecho = "taxa_saldo",
    covs = COVS_MODELO,
    e_min = -6L,
    e_max = 4L,
    n_placebos_espaco = 0L,
    seed = seed,
    especificacao = "Antigo CAGED 2013-2019 (coortes 2015-2019)"
  )

  # R4: Desfechos alternativos (denominador fixo 2019 e escala logaritmica)
  painel_fixo19 <- filtrar_painel_desfecho_finito(painel_princ$painel, "taxa_saldo_fixo")
  mahal_fixo19 <- selecionar_doadores_mahalanobis(painel_fixo19, k_doadores = k_principal)
  r4_fixo19_ms <- estimar_multisynth_scm(
    mahal_fixo19$painel_uniao, "taxa_saldo_fixo", COVS_MODELO,
    n_leads = 5L, n_lags = 5L, fixedeff = FALSE, n_boot = n_boot, seed = seed,
    especificacao = "Desfecho alternativo: taxa_saldo (CLT fixo 2019)"
  )
  r4_fixo19_scm <- estimar_scm_empilhado(
    painel_fixo19, mahal_fixo19$mapa_doadores, "taxa_saldo_fixo", COVS_MODELO,
    e_min = -5L, e_max = 4L, n_placebos_espaco = 0L, seed = seed,
    especificacao = "Desfecho alternativo: taxa_saldo (CLT fixo 2019)"
  )

  painel_log_adm <- filtrar_painel_desfecho_finito(painel_princ$painel, "log_admissoes")
  mahal_log_adm <- selecionar_doadores_mahalanobis(painel_log_adm, k_doadores = k_principal)
  r4_log_adm_ms <- estimar_multisynth_scm(
    mahal_log_adm$painel_uniao, "log_admissoes", COVS_MODELO,
    n_leads = 5L, n_lags = 5L, fixedeff = FALSE, n_boot = n_boot, seed = seed,
    especificacao = "Desfecho alternativo: log(admissoes)"
  )
  r4_log_adm_scm <- estimar_scm_empilhado(
    painel_log_adm, mahal_log_adm$mapa_doadores, "log_admissoes", COVS_MODELO,
    e_min = -5L, e_max = 4L, n_placebos_espaco = 0L, seed = seed,
    especificacao = "Desfecho alternativo: log(admissoes)"
  )

  painel_log_desl <- filtrar_painel_desfecho_finito(painel_princ$painel, "log_desligamentos")
  mahal_log_desl <- selecionar_doadores_mahalanobis(painel_log_desl, k_doadores = k_principal)
  r4_log_desl_ms <- estimar_multisynth_scm(
    mahal_log_desl$painel_uniao, "log_desligamentos", COVS_MODELO,
    n_leads = 5L, n_lags = 5L, fixedeff = FALSE, n_boot = n_boot, seed = seed,
    especificacao = "Desfecho alternativo: log(desligamentos)"
  )
  r4_log_desl_scm <- estimar_scm_empilhado(
    painel_log_desl, mahal_log_desl$mapa_doadores, "log_desligamentos", COVS_MODELO,
    e_min = -5L, e_max = 4L, n_placebos_espaco = 0L, seed = seed,
    especificacao = "Desfecho alternativo: log(desligamentos)"
  )

  # R5: Sensibilidade de K (K = 30 e K = 100)
  mahal_30 <- selecionar_doadores_mahalanobis(painel_princ$painel, k_doadores = 30L)
  mahal_100 <- selecionar_doadores_mahalanobis(painel_princ$painel, k_doadores = 100L)

  r5_k30_ms <- estimar_multisynth_scm(
    mahal_30$painel_uniao, "taxa_saldo", COVS_MODELO,
    n_leads = 5L, n_lags = 5L, fixedeff = FALSE, n_boot = n_boot, seed = seed,
    especificacao = "Sensibilidade donor pool (K = 30)"
  )
  r5_k30_scm <- estimar_scm_empilhado(
    painel_princ$painel, mahal_30$mapa_doadores, "taxa_saldo", COVS_MODELO,
    e_min = -5L, e_max = 4L, n_placebos_espaco = 0L, seed = seed,
    especificacao = "Sensibilidade donor pool (K = 30)"
  )
  r5_k100_ms <- estimar_multisynth_scm(
    mahal_100$painel_uniao, "taxa_saldo", COVS_MODELO,
    n_leads = 5L, n_lags = 5L, fixedeff = FALSE, n_boot = n_boot, seed = seed,
    especificacao = "Sensibilidade donor pool (K = 100)"
  )
  r5_k100_scm <- estimar_scm_empilhado(
    painel_princ$painel, mahal_100$mapa_doadores, "taxa_saldo", COVS_MODELO,
    e_min = -5L, e_max = 4L, n_placebos_espaco = 0L, seed = seed,
    especificacao = "Sensibilidade donor pool (K = 100)"
  )

  # R6: Sem covariaveis e sensibilidade de nu (nu = 0 e nu = 1)
  r6_semcov_ms <- estimar_multisynth_scm(
    mahal_50$painel_uniao, "taxa_saldo", character(),
    n_leads = 5L, n_lags = 5L, fixedeff = FALSE, n_boot = n_boot, seed = seed,
    especificacao = "Sem covariaveis auxiliares"
  )
  r6_semcov_scm <- estimar_scm_empilhado(
    painel_princ$painel, mahal_50$mapa_doadores, "taxa_saldo", character(),
    e_min = -5L, e_max = 4L, n_placebos_espaco = 0L, seed = seed,
    especificacao = "Sem covariaveis auxiliares"
  )
  r6_nu0_ms <- estimar_multisynth_scm(
    mahal_50$painel_uniao, "taxa_saldo", COVS_MODELO,
    nu = 0, n_leads = 5L, n_lags = 5L, fixedeff = FALSE, n_boot = n_boot, seed = seed,
    especificacao = "multisynth sem pooling (nu = 0)"
  )
  r6_nu1_ms <- estimar_multisynth_scm(
    mahal_50$painel_uniao, "taxa_saldo", COVS_MODELO,
    nu = 1, n_leads = 5L, n_lags = 5L, fixedeff = FALSE, n_boot = n_boot, seed = seed,
    especificacao = "multisynth pooling total (nu = 1)"
  )

  # R7: Corte de ajuste pre-tratamento (RMSPE <= 2x mediana)
  r7_corte_scm <- estimar_scm_empilhado(
    painel_princ$painel, mahal_50$mapa_doadores, "taxa_saldo", COVS_MODELO,
    e_min = -5L, e_max = 4L, corte_rmspe_mult = 2.0, n_placebos_espaco = 0L, seed = seed,
    especificacao = "Corte ajuste pre-tratamento (RMSPE <= 2x mediana)"
  )

  # R8: Filtros de amostra (somente Onibus urbano e sem quedas transitorias RAIS CLT)
  tipos_nao_onibus <- setdiff(unique(tz_limpo$vigentes$tipo), "Ônibus")
  painel_onibus <- montar_painel_caged_scm(
    caged = bases$caged,
    rais = bases$rais,
    covs_pre = covs_1719$dados,
    tz_limpo = tz_limpo,
    anos_painel = 2020:2025,
    coortes_alvo = 2021:2025,
    serie_esperada = "novo",
    ano_estoque_fixo = 2019L,
    excluir_tipos = tipos_nao_onibus
  )
  mahal_onibus <- selecionar_doadores_mahalanobis(painel_onibus$painel, k_doadores = k_principal)
  r8_onibus_ms <- estimar_multisynth_scm(
    mahal_onibus$painel_uniao, "taxa_saldo", COVS_MODELO,
    n_leads = 5L, n_lags = 5L, fixedeff = FALSE, n_boot = n_boot, seed = seed,
    especificacao = "Somente modalidade Onibus urbano"
  )
  r8_onibus_scm <- estimar_scm_empilhado(
    painel_onibus$painel, mahal_onibus$mapa_doadores, "taxa_saldo", COVS_MODELO,
    e_min = -5L, e_max = 4L, n_placebos_espaco = 0L, seed = seed,
    especificacao = "Somente modalidade Onibus urbano"
  )

  painel_sem_quedas <- montar_painel_caged_scm(
    caged = bases$caged,
    rais = bases$rais,
    covs_pre = covs_1719$dados,
    tz_limpo = tz_limpo,
    anos_painel = 2020:2025,
    coortes_alvo = 2021:2025,
    serie_esperada = "novo",
    ano_estoque_fixo = 2019L,
    excluir_munis = quedas_rais$municipios_afetados
  )
  mahal_sem_quedas <- selecionar_doadores_mahalanobis(painel_sem_quedas$painel, k_doadores = k_principal)
  r8_sem_quedas_ms <- estimar_multisynth_scm(
    mahal_sem_quedas$painel_uniao, "taxa_saldo", COVS_MODELO,
    n_leads = 5L, n_lags = 5L, fixedeff = FALSE, n_boot = n_boot, seed = seed,
    especificacao = "Sem quedas transitorias da RAIS CLT"
  )
  r8_sem_quedas_scm <- estimar_scm_empilhado(
    painel_sem_quedas$painel, mahal_sem_quedas$mapa_doadores, "taxa_saldo", COVS_MODELO,
    e_min = -5L, e_max = 4L, n_placebos_espaco = 0L, seed = seed,
    especificacao = "Sem quedas transitorias da RAIS CLT"
  )

  resumo_principal <- dplyr::bind_rows(
    ms_princ$resumo,
    scm_princ$resumo,
    adm_ms$resumo,
    adm_scm$resumo,
    desl_ms$resumo,
    desl_scm$resumo
  )

  robustez_a <- dplyr::bind_rows(
    r1_pl_ms$resumo,
    r1_pl_scm$resumo,
    r2_2225_ms$resumo,
    r2_2225_scm$resumo,
    r3_antigo_ms$resumo,
    r3_antigo_scm$resumo,
    r4_fixo19_ms$resumo,
    r4_fixo19_scm$resumo
  )

  robustez_b <- dplyr::bind_rows(
    r5_k30_ms$resumo,
    r5_k30_scm$resumo,
    r5_k100_ms$resumo,
    r5_k100_scm$resumo,
    r6_semcov_ms$resumo,
    r6_semcov_scm$resumo,
    r6_nu0_ms$resumo,
    r6_nu1_ms$resumo,
    r7_corte_scm$resumo,
    r8_onibus_ms$resumo,
    r8_onibus_scm$resumo,
    r8_sem_quedas_ms$resumo,
    r8_sem_quedas_scm$resumo,
    r4_log_adm_ms$resumo,
    r4_log_adm_scm$resumo,
    r4_log_desl_ms$resumo,
    r4_log_desl_scm$resumo
  )

  resultado <- list(
    data_extracao = tz_bruto$data_extracao,
    auditoria_tz = tz_limpo$auditoria,
    encerradas = tz_limpo$encerradas,
    quedas_rais = quedas_rais,
    auditoria_caged = painel_princ$auditoria_caged,
    auditoria_covs = covs_1719$auditoria,
    funil_principal = painel_princ$funil,
    funil_antigo = painel_antigo$funil,
    coortes_principal = painel_princ$coortes,
    coortes_antigo = painel_antigo$coortes,
    excluidos_principal = painel_princ$excluidos_por_status,
    mahalanobis = mahal_50,
    diag_residual = diag_residual,
    principal = list(
      multisynth = ms_princ,
      scm_empilhado = scm_princ,
      admissoes_ms = adm_ms,
      admissoes_scm = adm_scm,
      desligamentos_ms = desl_ms,
      desligamentos_scm = desl_scm
    ),
    robustez = list(
      placebo_tempo_ms = r1_pl_ms,
      placebo_tempo_scm = r1_pl_scm,
      coortes_2225_ms = r2_2225_ms,
      coortes_2225_scm = r2_2225_scm,
      antigo_1519_ms = r3_antigo_ms,
      antigo_1519_scm = r3_antigo_scm,
      fixo19_ms = r4_fixo19_ms,
      fixo19_scm = r4_fixo19_scm,
      log_adm_ms = r4_log_adm_ms,
      log_adm_scm = r4_log_adm_scm,
      log_desl_ms = r4_log_desl_ms,
      log_desl_scm = r4_log_desl_scm,
      k30_ms = r5_k30_ms,
      k30_scm = r5_k30_scm,
      k100_ms = r5_k100_ms,
      k100_scm = r5_k100_scm,
      sem_covs_ms = r6_semcov_ms,
      sem_covs_scm = r6_semcov_scm,
      nu0_ms = r6_nu0_ms,
      nu1_ms = r6_nu1_ms,
      corte_rmspe_scm = r7_corte_scm,
      onibus_ms = r8_onibus_ms,
      onibus_scm = r8_onibus_scm,
      sem_quedas_ms = r8_sem_quedas_ms,
      sem_quedas_scm = r8_sem_quedas_scm
    ),
    tabelas = list(
      resumo_principal = resumo_principal,
      robustez_a = robustez_a,
      robustez_b = robustez_b,
      resumo_geral = dplyr::bind_rows(resumo_principal, robustez_a, robustez_b)
    )
  )

  if (isTRUE(exportar_latex)) {
    message("6/6 Exportando tabelas LaTeX em analises/tabelas_latex/...")
    resultado$arquivos_latex <- exportar_tabelas_latex(resultado)
  }

  resultado
}

# ------------------------------------------------------------------------------
# 9. Ponto de entrada CLI
# ------------------------------------------------------------------------------

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  usar_cache <- "--usar-cache" %in% args

  resultado <- rodar_analise_completa(usar_cache = usar_cache)

  cat("\n=== RESUMO PRINCIPAL (multisynth vs SCM Classico Empilhado) ===\n")
  print(as.data.frame(
    resultado$tabelas$resumo_principal |>
      dplyr::select(
        desfecho, metodo, att_medio, ep, ic_inf, ic_sup, p_valor, rmspe_pre, n_tratados, n_doadores
      )
  ))

  cat("\n=== EVENT STUDY PRINCIPAL — multisynth (taxa_saldo, e = -5..+4) ===\n")
  print(as.data.frame(
    resultado$principal$multisynth$dinamico |>
      dplyr::select(e, att, ep, ic_inf, ic_sup, p_valor, sig_95)
  ))

  cat("\n=== EVENT STUDY PRINCIPAL — SCM Classico Empilhado (taxa_saldo, e = -5..+4) ===\n")
  print(as.data.frame(
    resultado$principal$scm_empilhado$dinamico |>
      dplyr::select(e, att, ep, ic_inf, ic_sup, p_valor, sig_95)
  ))

  cat("\n=== PLACEBO NO ESPACO (SCM Classico Empilhado) ===\n")
  cat(sprintf(
    "Mediana pos/pre-RMSPE tratados: %.3f | placebos (%d): %.3f | p-valor RMSPE: %.4f | p-valor ATT: %.4f\n",
    resultado$principal$scm_empilhado$resumo$razao_rmspe_mediana,
    resultado$principal$scm_empilhado$placebo_espaco$n_placebos,
    stats::median(resultado$principal$scm_empilhado$placebo_espaco$unidades$razao_rmspe, na.rm = TRUE),
    resultado$principal$scm_empilhado$resumo$p_placebo_rmspe,
    resultado$principal$scm_empilhado$resumo$p_placebo_att
  ))

  cat("\n=== ROBUSTEZ RESUMO GERAL ===\n")
  print(as.data.frame(
    dplyr::bind_rows(resultado$tabelas$robustez_a, resultado$tabelas$robustez_b) |>
      dplyr::select(especificacao, metodo, desfecho, att_medio, ep, p_valor, n_tratados, n_doadores)
  ))
}
