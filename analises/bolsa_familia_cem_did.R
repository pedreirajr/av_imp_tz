# Estimação causal da Tarifa Zero sobre o número de famílias beneficiárias do Bolsa Família
# Método: Coarsened Exact Matching (CEM) + Staggered DiD de Callaway & Sant'Anna + Event Study
#
# Executar da raiz do repositório:
#   Rscript analises/bolsa_familia_cem_did.R
#   Rscript analises/bolsa_familia_cem_did.R --usar-cache
#
# Fontes oficiais (lidas em memória/tempdir(), sem gravar dados no repositório):
#   - Release `data` de pedreirajr/av_imp_tz:
#       bolsa_familia_mensal_municipio.parquet
#       pib_municipal_per_capita.parquet
#       firjan_dados_longo_completo.parquet
#   - Planilha pública "TZ no Brasil" (Daniel Santini, FAU-USP / Harvard Dataverse
#     doi:10.7910/DVN/QD2E2P), lida via googlesheets4::gs4_deauth() sem necessidade
#     de autenticação, abas `vigentes` (gid=1819998120) e `encerradas` (gid=787273366):
#       https://docs.google.com/spreadsheets/d/10dHfQIlruRbNq7Ml9ENoUQmi06JOyaRN5wvz-jMrjkA/edit?gid=787273366#gid=787273366
#   - Referência territorial geobr (2022): read_municipality + lookup_muni.
#
# Decisões metodológicas principais:
#   - Painel anual estritamente balanceado 2013-2025 (12 meses/ano) sobre `qtd_familias`
#     (famílias beneficiárias / NIS do titular), consistente com o MDS em toda a série;
#     `valor_total` e `valor_medio` ficam fora pela subestimação no Auxílio Brasil
#     (2021-12 a 2023-02) documentada no PR #20.
#   - Desfecho principal: log(média mensal anual de qtd_familias), com taxa por 1.000
#     habitantes (população fixa do baseline 2017-2019) e log(qtd_familias em dezembro)
#     como desfechos alternativos.
#   - Coortes tratadas principais: 2021-2025 (165 municípios no painel balanceado
#     2013-2025; 166 no subpainel 2020-2025 incluindo Pescaria Brava-SC). Coortes
#     2017-2025 e 2014-2025 entram na bateria de robustez.
#   - Covariáveis pré-tratamento (média 2017-2019): log(pib_pc) (riqueza municipal),
#     autonomia (IFGF Firjan) e investimento (IFGF Firjan).
#   - Exclusão integral de todos os municípios da aba `encerradas` tanto do grupo
#     tratado quanto do grupo de controle em todas as especificações.

REPO_GITHUB <- "pedreirajr/av_imp_tz"
RELEASE_TAG <- "data"
URL_TARIFA_ZERO <- paste0(
  "https://docs.google.com/spreadsheets/d/",
  "10dHfQIlruRbNq7Ml9ENoUQmi06JOyaRN5wvz-jMrjkA/",
  "edit?gid=787273366#gid=787273366"
)
GID_TZ_VIGENTES <- 1819998120L
GID_TZ_ENCERRADAS <- 787273366L

ASSETS_RELEASE <- c(
  bolsa_familia = "bolsa_familia_mensal_municipio.parquet",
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
  dir_cache <- tools::R_user_dir("av_imp_tz_bolsa_familia_cem_did", which = "cache")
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
      sprintf("av_imp_tz_bf_did_%s", Sys.getpid())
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
# 2. Limpeza da base de Tarifa Zero e agregação anual do Bolsa Família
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

agregar_bolsa_familia_anual <- function(bf, anos_painel = 2013:2025) {
  cols_req <- c("ano", "mes", "code_muni", "programa", "qtd_familias")
  if (!all(cols_req %in% names(bf))) {
    stop("Colunas obrigatorias ausentes na base do Bolsa Familia.", call. = FALSE)
  }

  anos_painel <- as.integer(sort(unique(anos_painel)))
  n_linhas_brutas <- nrow(bf)
  n_sem_muni <- sum(is.na(bf$code_muni))
  n_fora_anos <- sum(!is.na(bf$code_muni) & !(bf$ano %in% anos_painel))

  bf_janela <- bf |>
    dplyr::filter(!is.na(code_muni), ano %in% anos_painel)

  # Remove parcelas retroativas de auxilio_brasil com competencia < 2021-11 (PR #20).
  mask_retro <- bf_janela$programa == "auxilio_brasil" &
    (as.integer(bf_janela$ano) * 100L + as.integer(bf_janela$mes)) < 202111L
  n_retro_auxilio <- sum(mask_retro)

  bf_limpo <- bf_janela[!mask_retro, , drop = FALSE]

  if (nrow(bf_limpo) == 0L) {
    stop("Base do Bolsa Familia vazia apos filtros da janela.", call. = FALSE)
  }
  if (anyNA(bf_limpo$qtd_familias) || any(bf_limpo$qtd_familias <= 0)) {
    stop("Valores NA ou nao positivos encontrados em qtd_familias.", call. = FALSE)
  }

  chaves_dup <- bf_limpo |>
    dplyr::count(code_muni, ano, mes) |>
    dplyr::filter(n > 1L)
  if (nrow(chaves_dup) > 0L) {
    stop(
      sprintf(
        "Chave (code_muni, ano, mes) duplicada em %d registros apos remocao de retroativos.",
        nrow(chaves_dup)
      ),
      call. = FALSE
    )
  }

  anual <- bf_limpo |>
    dplyr::group_by(code_muni, ano) |>
    dplyr::summarise(
      n_meses = dplyr::n(),
      media_familias = mean(as.numeric(qtd_familias)),
      familias_dez = {
        idx <- which(mes == 12L)
        if (length(idx) == 1L) as.numeric(qtd_familias[idx]) else NA_real_
      },
      .groups = "drop"
    ) |>
    dplyr::mutate(
      code_muni = as.integer(code_muni),
      ano = as.integer(ano),
      log_familias = log(media_familias),
      log_familias_dez = ifelse(
        !is.na(familias_dez) & familias_dez > 0,
        log(familias_dez),
        NA_real_
      )
    )

  # Painel estritamente balanceado com 12 meses/ano (ausencia nao e zero).
  bal <- anual |>
    dplyr::group_by(code_muni) |>
    dplyr::summarise(
      n_anos = dplyr::n(),
      min_meses = min(n_meses),
      .groups = "drop"
    )

  munis_completos <- bal$code_muni[
    bal$n_anos == length(anos_painel) & bal$min_meses == 12L
  ]
  munis_incompletos <- setdiff(bal$code_muni, munis_completos)

  anual_bal <- anual |>
    dplyr::filter(code_muni %in% munis_completos) |>
    dplyr::arrange(code_muni, ano)

  if (nrow(anual_bal) == 0L || nrow(anual_bal) != length(munis_completos) * length(anos_painel)) {
    stop("Falha no balanceamento do painel anual do Bolsa Familia.", call. = FALSE)
  }

  list(
    dados = anual_bal,
    auditoria = list(
      anos_painel = anos_painel,
      n_linhas_brutas = n_linhas_brutas,
      n_sem_muni = n_sem_muni,
      n_fora_anos = n_fora_anos,
      n_retro_auxilio = n_retro_auxilio,
      n_munis_total = nrow(bal),
      n_munis_balanceados = length(munis_completos),
      munis_incompletos = sort(munis_incompletos)
    )
  )
}

# ------------------------------------------------------------------------------
# 3. Covariáveis pré-tratamento e montagem do painel balanceado
# ------------------------------------------------------------------------------

preparar_covariaveis_baseline <- function(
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

  dados <- municipios_geobr |>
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

  attr(dados, "auditoria_covs") <- list(
    anos_base = anos_base,
    n_pib_nao_pos = n_pib_nao_pos,
    n_firjan_na = n_firjan_na
  )
  dados
}

montar_painel_bolsa_familia <- function(
  bf_anual,
  covs,
  tz_limpo,
  anos_painel = 2013:2025,
  coortes_alvo = 2021:2025,
  excluir_tipos = character(),
  excluir_coorte_pos = FALSE
) {
  anos_painel <- as.integer(sort(unique(anos_painel)))
  coortes_alvo <- as.integer(sort(unique(coortes_alvo)))
  ano_min <- min(anos_painel)
  ano_max <- max(anos_painel)
  c_min <- min(coortes_alvo)
  c_max <- max(coortes_alvo)
  n_anos <- length(anos_painel)

  if (c_min <= ano_min || c_max > ano_max) {
    stop("coortes_alvo deve estar contido em (min(anos_painel) + 1)..max(anos_painel).", call. = FALSE)
  }

  vig <- tz_limpo$vigentes
  cod_encerradas <- tz_limpo$encerradas$code_muni
  cod_ja_tratados <- vig$code_muni[vig$ano_inicio < c_min]
  cod_tipo_excl <- if (length(excluir_tipos) > 0L) {
    vig$code_muni[vig$tipo %in% excluir_tipos]
  } else {
    integer()
  }
  cod_pos_janela <- vig$code_muni[vig$ano_inicio > c_max]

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
        !is.na(ano_inicio) & ano_inicio %in% coortes_alvo ~ "tratado_janela",
        !is.na(ano_inicio) & ano_inicio > c_max ~ "controle_pos_janela",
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

  bf_sub <- bf_anual |>
    dplyr::filter(ano %in% anos_painel)

  grade <- tidyr::expand_grid(
    code_muni = muni_apos_covs$code_muni,
    ano = anos_painel
  ) |>
    dplyr::left_join(muni_apos_covs, by = "code_muni") |>
    dplyr::left_join(bf_sub, by = c("code_muni", "ano")) |>
    dplyr::mutate(
      # Ausencia ou populacao nao positiva gera NA, nunca 0 ou Inf.
      taxa_familias_mil_hab = ifelse(
        !is.na(media_familias) & !is.na(pop_base) & pop_base > 0,
        (media_familias / pop_base) * 1000,
        NA_real_
      )
    )

  munis_completos <- grade |>
    dplyr::group_by(code_muni) |>
    dplyr::summarise(
      completo = dplyr::n() == n_anos &&
        all(is.finite(log_familias)) &&
        all(is.finite(log_familias_dez)),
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
  # Trava explicita anti-vazamento contra qualquer municipio da aba encerradas.
  if (any(painel$code_muni %in% cod_encerradas)) {
    stop("Erro critico: municipio da aba encerradas presente no painel final.", call. = FALSE)
  }
  if (anyDuplicated(paste(painel$code_muni, painel$ano))) {
    stop("Duplicidade na chave (code_muni, ano) do painel final.", call. = FALSE)
  }
  contagem_anos <- painel |>
    dplyr::count(code_muni)
  if (any(contagem_anos$n != n_anos)) {
    stop("Painel final nao esta estritamente balanceado.", call. = FALSE)
  }
  if (any(!is.finite(painel$log_familias))) {
    stop("Valores nao finitos em log_familias no painel final.", call. = FALSE)
  }
  if (!any(painel$tratado == 1L) || !any(painel$tratado == 0L)) {
    stop("Painel final sem tratados ou sem controles elegiveis.", call. = FALSE)
  }

  funil <- tibble::tibble(
    etapa = c(
      "Municípios oficiais geobr (2022)",
      "(-) Encerradas (aba encerradas, gid=787273366)",
      sprintf("(-) Já tratados antes de %d", c_min),
      "(-) Outros filtros de amostra (modal/pós-janela)",
      "Elegíveis após filtros de tratamento",
      "Com covariáveis completas no baseline (PIB + Autonomia + Investimento)",
      sprintf("Painel anual estritamente balanceado (%d–%d, 12 meses/ano)", ano_min, ano_max)
    ),
    n_municipios = c(
      n_inicial,
      -sum(muni_elegiveis$status_tz == "encerrada"),
      -sum(muni_elegiveis$status_tz == "ja_tratado_pre_janela"),
      -sum(muni_elegiveis$status_tz %in% c("tipo_excluido", "pos_janela_excluido")),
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

  coortes <- painel |>
    dplyr::filter(tratado == 1L) |>
    dplyr::distinct(code_muni, g_trat) |>
    dplyr::count(g_trat, name = "n_municipios") |>
    dplyr::mutate(
      anos_pre = g_trat - ano_min,
      anos_pos = ano_max - g_trat + 1L
    ) |>
    dplyr::arrange(g_trat)

  list(
    painel = painel,
    funil = funil,
    coortes = coortes,
    excluidos_por_status = muni_elegiveis |>
      dplyr::count(status_tz, name = "n_municipios")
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
  p_trat <- stats::setNames(rep(0, length(estratos_todos)), estratos_todos)
  p_ctrl <- stats::setNames(rep(0, length(estratos_todos)), estratos_todos)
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
  # Grade fixa na amostra bruta para comparar L1 bruto e ajustado nas mesmas celulas.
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

  # Confirma constancia temporal do peso por municipio (exigencia do did::att_gt).
  var_peso <- painel_w |>
    dplyr::group_by(code_muni) |>
    dplyr::summarise(n_pesos = dplyr::n_distinct(peso_matching), .groups = "drop")
  if (any(var_peso$n_pesos != 1L)) {
    stop("Peso de matching varia no tempo dentro de um mesmo municipio.", call. = FALSE)
  }

  painel_w
}

executar_matching_cem <- function(painel, k_quantis = 5L, seed = 20261221L) {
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
  seed = 20261221L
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
  yname = "log_familias",
  xformla = ~ log_pib_pc + autonomia + investimento,
  control_group = "nevertreated",
  weightsname = "peso_matching",
  est_method = "dr",
  base_period = "universal",
  anticipation = 0L,
  biters = 1000L,
  seed = 20261221L
) {
  if (!yname %in% names(painel_est)) {
    stop("Desfecho ausente no painel: ", yname, call. = FALSE)
  }

  # Garante painel balanceado caso algum desfecho alternativo (ex.: taxa por 1.000 hab.) tenha NA.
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

  # Re-fixa a semente para o bootstrap das agregacoes.
  set.seed(seed)
  agg_simple <- did::aggte(
    mp, type = "simple", na.rm = TRUE,
    bstrap = TRUE, cband = TRUE, biters = as.integer(biters)
  )
  set.seed(seed)
  agg_dynamic <- did::aggte(
    mp, type = "dynamic", na.rm = TRUE,
    bstrap = TRUE, cband = TRUE, biters = as.integer(biters)
  )
  set.seed(seed)
  agg_group <- did::aggte(
    mp, type = "group", na.rm = TRUE,
    bstrap = TRUE, cband = TRUE, biters = as.integer(biters)
  )
  set.seed(seed)
  agg_calendar <- did::aggte(
    mp, type = "calendar", na.rm = TRUE,
    bstrap = TRUE, cband = TRUE, biters = as.integer(biters)
  )

  p_wald <- if (!is.null(mp$Wpval) && length(mp$Wpval) > 0L) {
    as.numeric(mp$Wpval)[1]
  } else {
    NA_real_
  }

  pre_cells <- tibble::tibble(
    coorte_g = as.integer(mp$group),
    ano_t = as.integer(mp$t),
    evento_e = as.integer(mp$t - mp$group),
    att = as.numeric(mp$att),
    ep = as.numeric(mp$se)
  ) |>
    dplyr::mutate(
      z = ifelse(!is.na(ep) & ep > 0, att / ep, NA_real_)
    ) |>
    dplyr::filter(evento_e < -1L - as.integer(anticipation)) |>
    dplyr::arrange(dplyr::desc(abs(z)))

  list(
    mp = mp,
    simple = agg_simple,
    dynamic = agg_dynamic,
    group = agg_group,
    calendar = agg_calendar,
    pre_cells = pre_cells,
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
  incluir_event_study = FALSE,
  janela_event_study = c(-5L, 4L)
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
      dplyr::filter(
        termo != -1L,
        !is.na(ep),
        termo >= min(janela_event_study),
        termo <= max(janela_event_study)
      )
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
    p_pretrend_wald = ifelse(
      is.na(r$p_pretrend_wald),
      "—",
      sprintf("%.4f", r$p_pretrend_wald)
    ),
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
    "p_pretrend_wald", "p-valor Wald pré-tend.",   0,
    "n_tratados",      "N Municípios tratados",    0,
    "n_controles",     "N Municípios controle",    0,
    "n_obs",           "N Observações (muni×ano)", 0
  )

  modelsummary::modelsummary(
    models = lista_modelos,
    output = output,
    title = titulo,
    fmt = 4,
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
  fmt = 4
) {
  dir.create(dirname(caminho_tex), recursive = TRUE, showWarnings = FALSE)

  gof_mapa <- tibble::tribble(
    ~raw,              ~clean,                     ~fmt,
    "matching",        "Matching",                 0,
    "estimador",       "Estimador DiD",            0,
    "controle",        "Grupo de controle",        0,
    "p_pretrend_wald", "p-valor Wald pré-tend.",   0,
    "n_tratados",      "N Municípios tratados",    0,
    "n_controles",     "N Municípios controle",    0,
    "n_obs",           "N Observações (muni×ano)", 0
  )

  # Exporta versao LaTeX padrao artigo (booktabs puro, sem dependencia obrigatoria de siunitx).
  op_tex <- options(
    modelsummary_factory_latex = "kableExtra",
    modelsummary_format_numeric_latex = "plain"
  )
  on.exit(options(op_tex), add = TRUE)

  modelsummary::modelsummary(
    models = lista_modelos,
    output = caminho_tex,
    title = titulo,
    fmt = fmt,
    stars = c("*" = 0.1, "**" = 0.05, "***" = 0.01),
    statistic = c("({std.error})", "[{conf.low}; {conf.high}]"),
    gof_map = gof_mapa,
    notes = notas
  )

  if (!file.exists(caminho_tex) || file.size(caminho_tex) <= 0) {
    stop("Falha ao exportar tabela LaTeX: ", caminho_tex, call. = FALSE)
  }

  # Escapa '%' nao escapado nas linhas LaTeX para evitar truncamento como comentario.
  linhas_tex <- readLines(caminho_tex, encoding = "UTF-8", warn = FALSE)
  linhas_tex <- gsub("(?<!\\\\)%", "\\\\%", linhas_tex, perl = TRUE)
  writeLines(linhas_tex, caminho_tex, useBytes = TRUE)

  # Exporta imagem PNG em estilo artigo via tinytable.
  if (!is.null(caminho_png)) {
    dir.create(dirname(caminho_png), recursive = TRUE, showWarnings = FALSE)
    op_def <- options(modelsummary_factory_default = "tinytable")
    on.exit(options(op_def), add = TRUE)

    tab_tt <- modelsummary::modelsummary(
      models = lista_modelos,
      output = "tinytable",
      title = titulo,
      fmt = fmt,
      stars = c("*" = 0.1, "**" = 0.05, "***" = 0.01),
      statistic = c("({std.error})", "[{conf.low}; {conf.high}]"),
      gof_map = gof_mapa,
      notes = notas
    )

    if (length(lista_modelos) >= 7L) {
      tab_tt <- tinytable::style_tt(tab_tt, fontsize = 0.85)
    }

    tinytable::save_tt(tab_tt, output = caminho_png, overwrite = TRUE)

    if (!file.exists(caminho_png) || file.size(caminho_png) <= 0) {
      stop("Falha ao exportar imagem PNG da tabela: ", caminho_png, call. = FALSE)
    }
  }

  invisible(list(tex = caminho_tex, png = caminho_png))
}

# ------------------------------------------------------------------------------
# 6. Gráficos padronizados (Love plot, Event Study, comparação e heterogeneidade)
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
  eixo_y = "ATT(e) em log-pontos (qtd_familias)",
  destacar_janela_comum = c(-8L, -1L)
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

  g <- ggplot2::ggplot(df_p, ggplot2::aes(x = termo, y = att, color = periodo))

  if (!is.null(destacar_janela_comum) && min(df_p$termo) < destacar_janela_comum[1L]) {
    g <- g +
      ggplot2::annotate(
        "rect",
        xmin = min(df_p$termo) - 0.45,
        xmax = destacar_janela_comum[1L] - 0.5,
        ymin = -Inf,
        ymax = Inf,
        fill = "grey92",
        alpha = 0.7
      )
  }

  g +
    ggplot2::geom_hline(yintercept = 0, color = "grey35", linewidth = 0.5) +
    ggplot2::geom_vline(xintercept = -0.5, linetype = "dashed", color = "grey45", linewidth = 0.5) +
    ggplot2::geom_errorbar(
      ggplot2::aes(ymin = ic_inf_plot, ymax = ic_sup_plot),
      width = 0.24,
      linewidth = 0.7
    ) +
    ggplot2::geom_point(size = 2.6) +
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

plotar_comparacao_event_studies <- function(
  df_dinamico_comp,
  titulo = "Event Study Comparativo: CEM vs. PSM vs. Sem Matching",
  janela = c(-8L, 4L)
) {
  df_p <- df_dinamico_comp |>
    dplyr::filter(termo >= min(janela), termo <= max(janela)) |>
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
      position = ggplot2::position_dodge(width = 0.42)
    ) +
    ggplot2::geom_point(size = 2.4, position = ggplot2::position_dodge(width = 0.42)) +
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
      subtitle = "Desfecho: log(média mensal anual de qtd_familias) na janela comum (e = −8..+4); IC simultâneo 95%",
      x = "Anos relativos à adoção da Tarifa Zero (e = t − g)",
      y = "ATT(e) em log-pontos",
      color = "Especificação",
      shape = "Especificação"
    ) +
    ggplot2::theme_minimal(base_size = 11) +
    ggplot2::theme(legend.position = "bottom") +
    ggplot2::guides(color = ggplot2::guide_legend(nrow = 2))
}

plotar_heterogeneidade_coorte_calendario <- function(df_coorte, df_calendario) {
  p_coorte <- ggplot2::ggplot(df_coorte, ggplot2::aes(x = termo, y = att)) +
    ggplot2::geom_hline(yintercept = 0, color = "grey35", linewidth = 0.5) +
    ggplot2::geom_errorbar(
      ggplot2::aes(ymin = ic_inf, ymax = ic_sup),
      width = 0.2,
      linewidth = 0.7,
      color = "#1B7837"
    ) +
    ggplot2::geom_point(size = 2.8, color = "#1B7837") +
    ggplot2::scale_x_continuous(breaks = sort(unique(df_coorte$termo))) +
    ggplot2::labs(
      title = "ATT por Coorte de Adoção (g)",
      subtitle = "IC simultâneo de 95%",
      x = "Ano de início da Tarifa Zero",
      y = "ATT em log-pontos"
    ) +
    ggplot2::theme_minimal(base_size = 11)

  p_cal <- ggplot2::ggplot(df_calendario, ggplot2::aes(x = termo, y = att)) +
    ggplot2::geom_hline(yintercept = 0, color = "grey35", linewidth = 0.5) +
    ggplot2::geom_errorbar(
      ggplot2::aes(ymin = ic_inf, ymax = ic_sup),
      width = 0.2,
      linewidth = 0.7,
      color = "#2166AC"
    ) +
    ggplot2::geom_point(size = 2.8, color = "#2166AC") +
    ggplot2::scale_x_continuous(breaks = sort(unique(df_calendario$termo))) +
    ggplot2::labs(
      title = "ATT por Ano-Calendário (t)",
      subtitle = "IC simultâneo de 95%",
      x = "Ano-calendário",
      y = "ATT em log-pontos"
    ) +
    ggplot2::theme_minimal(base_size = 11)

  p_coorte + p_cal
}

# ------------------------------------------------------------------------------
# 7. Orquestração completa da análise (Principal + Event Study + Robustez)
# ------------------------------------------------------------------------------

rodar_analise_completa <- function(usar_cache = FALSE, biters = 1000L, seed = 20261221L) {
  verificar_pacotes_analise()

  message("1/6 Baixando bases da release 'data' e planilha TZ no Brasil (googlesheets4)...")
  bases <- baixar_assets_release(usar_cache = usar_cache)
  tz_bruto <- ler_tarifa_zero_gsheets(usar_cache = usar_cache)
  geo <- obter_referencia_geobr(ano = 2022L, usar_cache = usar_cache)

  message("2/6 Padronizando Tarifa Zero (excluindo encerradas) e agregando Bolsa Familia (2013-2025)...")
  tz_limpo <- padronizar_tarifa_zero(tz_bruto$vigentes, tz_bruto$encerradas, geo)
  bf_1325 <- agregar_bolsa_familia_anual(bases$bolsa_familia, anos_painel = 2013:2025)
  bf_2025 <- agregar_bolsa_familia_anual(bases$bolsa_familia, anos_painel = 2020:2025)

  message("3/6 Montando painel principal (2013-2025, coortes 2021-2025, baseline 2017-2019)...")
  covs_1719 <- preparar_covariaveis_baseline(bases$pib, bases$firjan, geo, anos_base = 2017:2019)
  painel_princ <- montar_painel_bolsa_familia(
    bf_anual = bf_1325$dados,
    covs = covs_1719,
    tz_limpo = tz_limpo,
    anos_painel = 2013:2025,
    coortes_alvo = 2021:2025
  )

  message("4/6 Executando CEM (quintis q5, q4) e PSM (logit 1:1)...")
  res_cem <- executar_matching_cem(painel_princ$painel, k_quantis = 5L, seed = seed)
  res_cem_q4 <- executar_matching_cem(painel_princ$painel, k_quantis = 4L, seed = seed)
  res_psm <- executar_matching_psm(painel_princ$painel, caliper = 0.2, ratio = 1L, seed = seed)

  # Diagnostico descritivo de desequilibrio residual em porte, regiao e nivel pre-tratamento do PBF.
  pbf_pre_1719 <- painel_princ$painel |>
    dplyr::filter(ano %in% 2017:2019) |>
    dplyr::group_by(code_muni) |>
    dplyr::summarise(
      log_fam_pre_1719 = mean(log_familias),
      fam_pre_1719 = mean(media_familias),
      .groups = "drop"
    )
  df_cem_muni <- res_cem$painel |>
    dplyr::distinct(code_muni, tratado, peso_matching, pop_base, log_pop, regiao) |>
    dplyr::left_join(pbf_pre_1719, by = "code_muni")

  diag_residual <- df_cem_muni |>
    dplyr::group_by(tratado) |>
    dplyr::summarise(
      n = dplyr::n(),
      pop_mediana = stats::median(pop_base, na.rm = TRUE),
      log_pop_media_pond = stats::weighted.mean(log_pop, peso_matching, na.rm = TRUE),
      fam_mediana_1719 = stats::median(fam_pre_1719, na.rm = TRUE),
      log_fam_media_pond = stats::weighted.mean(log_fam_pre_1719, peso_matching, na.rm = TRUE),
      pct_se_sul_pond = stats::weighted.mean(regiao %in% c("Sudeste", "Sul"), peso_matching, na.rm = TRUE) * 100,
      .groups = "drop"
    )

  message("5/6 Estimando Callaway & Sant'Anna (Principal + Event Study + Robustez de matching/desfechos)...")
  rodar_espec <- function(
    nome,
    painel_uso,
    yname,
    xformla,
    cg,
    wname,
    est_m = "dr",
    antic = 0L
  ) {
    est <- estimar_did_cs(
      painel_est = painel_uso,
      yname = yname,
      xformla = xformla,
      control_group = cg,
      weightsname = wname,
      est_method = est_m,
      base_period = "universal",
      anticipation = antic,
      biters = biters,
      seed = seed
    )
    list(
      est = est,
      tabs = extrair_tabelas_coeficientes(est, especificacao = nome, desfecho = yname)
    )
  }

  x_3covs <- ~ log_pib_pc + autonomia + investimento

  # --- Principal e desfechos alternativos (CEM q5 + DR [nevertreated]) ---
  m_princ_log <- rodar_espec("CEM (quintis) + DR [nevertreated]", res_cem$painel, "log_familias", x_3covs, "nevertreated", "peso_matching")
  m_taxa_mil <- rodar_espec("CEM (quintis) + DR [taxa/1.000 hab.]", res_cem$painel, "taxa_familias_mil_hab", x_3covs, "nevertreated", "peso_matching")
  m_log_dez <- rodar_espec("CEM (quintis) + DR [log dezembro]", res_cem$painel, "log_familias_dez", x_3covs, "nevertreated", "peso_matching")

  # --- Robustez A: Grupo de controle e metodo de matching ---
  m_cem_nyt <- rodar_espec("CEM (quintis) + DR [notyettreated]", res_cem$painel, "log_familias", x_3covs, "notyettreated", "peso_matching")
  m_cem_puro <- rodar_espec("CEM (quintis) ponderado puro [x = ~1]", res_cem$painel, "log_familias", ~ 1, "nevertreated", "peso_matching", est_m = "reg")
  m_cem_q4 <- rodar_espec("CEM (quartis q4) + DR [nevertreated]", res_cem_q4$painel, "log_familias", x_3covs, "nevertreated", "peso_matching")
  m_psm_nt <- rodar_espec("PSM (logit) + DR [nevertreated]", res_psm$painel, "log_familias", x_3covs, "nevertreated", "peso_matching")
  m_psm_nyt <- rodar_espec("PSM (logit) + DR [notyettreated]", res_psm$painel, "log_familias", x_3covs, "notyettreated", "peso_matching")
  m_raw_nt <- rodar_espec("Sem Matching + DR [nevertreated]", painel_princ$painel, "log_familias", x_3covs, "nevertreated", NULL)
  m_raw_nyt <- rodar_espec("Sem Matching + DR [notyettreated]", painel_princ$painel, "log_familias", x_3covs, "notyettreated", NULL)

  # --- Robustez B: Amostra, antecipacao, baseline e janelas/coortes alternativas ---
  message("6/6 Estimando robustez de amostra, antecipacao, baseline 2013-2019 e coortes alternativas...")
  painel_sem_2026 <- montar_painel_bolsa_familia(
    bf_1325$dados, covs_1719, tz_limpo,
    anos_painel = 2013:2025, coortes_alvo = 2021:2025,
    excluir_coorte_pos = TRUE
  )
  cem_sem_2026 <- executar_matching_cem(painel_sem_2026$painel, k_quantis = 5L, seed = seed)
  m_sem_2026 <- rodar_espec("CEM + DR [sem coorte 2026 no controle]", cem_sem_2026$painel, "log_familias", x_3covs, "nevertreated", "peso_matching")

  painel_sem_atip <- montar_painel_bolsa_familia(
    bf_1325$dados, covs_1719, tz_limpo,
    anos_painel = 2013:2025, coortes_alvo = 2021:2025,
    excluir_tipos = c("Metrô/VLT", "Ônibus intermunicipal")
  )
  cem_sem_atip <- executar_matching_cem(painel_sem_atip$painel, k_quantis = 5L, seed = seed)
  m_sem_atip <- rodar_espec("CEM + DR [somente ônibus urbano]", cem_sem_atip$painel, "log_familias", x_3covs, "nevertreated", "peso_matching")

  m_antic_1 <- rodar_espec("CEM + DR [antecipação = 1 ano]", res_cem$painel, "log_familias", x_3covs, "nevertreated", "peso_matching", antic = 1L)
  m_dr_pop_reg <- rodar_espec(
    "CEM + DR [+ log_pop e região]",
    res_cem$painel,
    "log_familias",
    ~ log_pib_pc + autonomia + investimento + log_pop + regiao,
    "nevertreated",
    "peso_matching"
  )

  covs_1319 <- preparar_covariaveis_baseline(bases$pib, bases$firjan, geo, anos_base = 2013:2019)
  painel_b1319 <- montar_painel_bolsa_familia(
    bf_1325$dados, covs_1319, tz_limpo,
    anos_painel = 2013:2025, coortes_alvo = 2021:2025
  )
  cem_b1319 <- executar_matching_cem(painel_b1319$painel, k_quantis = 5L, seed = seed)
  m_b1319 <- rodar_espec("CEM + DR [baseline 2013-2019]", cem_b1319$painel, "log_familias", x_3covs, "nevertreated", "peso_matching")

  painel_sub2025 <- montar_painel_bolsa_familia(
    bf_2025$dados, covs_1719, tz_limpo,
    anos_painel = 2020:2025, coortes_alvo = 2021:2025
  )
  cem_sub2025 <- executar_matching_cem(painel_sub2025$painel, k_quantis = 5L, seed = seed)
  m_sub2025 <- rodar_espec("CEM + DR [subpainel 2020-2025]", cem_sub2025$painel, "log_familias", x_3covs, "nevertreated", "peso_matching")

  covs_1316 <- preparar_covariaveis_baseline(bases$pib, bases$firjan, geo, anos_base = 2013:2016)
  painel_1725 <- montar_painel_bolsa_familia(
    bf_1325$dados, covs_1316, tz_limpo,
    anos_painel = 2013:2025, coortes_alvo = 2017:2025
  )
  cem_1725 <- executar_matching_cem(painel_1725$painel, k_quantis = 5L, seed = seed)
  # Coortes menores em 2017-2020 podem ter tamanho pequeno para regressao/IPW conjunto no DR;
  # verifica tamanho minimo de coorte e usa `reg` se alguma coorte tiver <= 5 municipios.
  min_coorte_1725 <- min(
    cem_1725$painel |>
      dplyr::filter(tratado == 1L) |>
      dplyr::distinct(code_muni, g_trat) |>
      dplyr::count(g_trat) |>
      dplyr::pull(n)
  )
  est_1725 <- if (min_coorte_1725 <= 5L) "reg" else "dr"
  m_1725 <- rodar_espec(
    sprintf("CEM (q5) + %s [coortes 2017-2025]", toupper(est_1725)),
    cem_1725$painel, "log_familias", x_3covs, "nevertreated", "peso_matching", est_m = est_1725
  )

  covs_2013 <- preparar_covariaveis_baseline(bases$pib, bases$firjan, geo, anos_base = 2013L)
  painel_1425 <- montar_painel_bolsa_familia(
    bf_1325$dados, covs_2013, tz_limpo,
    anos_painel = 2013:2025, coortes_alvo = 2014:2025
  )
  cem_1425 <- executar_matching_cem(painel_1425$painel, k_quantis = 4L, seed = seed)
  min_coorte_1425 <- min(
    cem_1425$painel |>
      dplyr::filter(tratado == 1L) |>
      dplyr::distinct(code_muni, g_trat) |>
      dplyr::count(g_trat) |>
      dplyr::pull(n)
  )
  est_1425 <- if (min_coorte_1425 <= 5L) "reg" else "dr"
  m_1425 <- rodar_espec(
    sprintf("CEM (q4) + %s [coortes 2014-2025]", toupper(est_1425)),
    cem_1425$painel, "log_familias", x_3covs, "nevertreated", "peso_matching", est_m = est_1425
  )

  modelos <- list(
    principal_log_familias = m_princ_log,
    taxa_familias_mil_hab = m_taxa_mil,
    log_familias_dez = m_log_dez,
    cem_notyettreated = m_cem_nyt,
    cem_puro = m_cem_puro,
    cem_q4 = m_cem_q4,
    psm_nevertreated = m_psm_nt,
    psm_notyettreated = m_psm_nyt,
    sem_matching_nevertreated = m_raw_nt,
    sem_matching_notyettreated = m_raw_nyt,
    sem_coorte_2026 = m_sem_2026,
    sem_atipicos = m_sem_atip,
    antecipacao_1 = m_antic_1,
    cem_dr_pop_regiao = m_dr_pop_reg,
    baseline_2013_2019 = m_b1319,
    subpainel_2020_2025 = m_sub2025,
    coortes_2017_2025 = m_1725,
    coortes_2014_2025 = m_1425
  )

  tabela_resumo_geral <- dplyr::bind_rows(lapply(modelos, function(x) x$tabs$resumo))
  tabela_dinamico_principal <- dplyr::bind_rows(
    m_princ_log$tabs$dinamico,
    m_taxa_mil$tabs$dinamico,
    m_log_dez$tabs$dinamico
  )
  tabela_dinamico_comparativo <- dplyr::bind_rows(
    m_princ_log$tabs$dinamico,
    m_psm_nt$tabs$dinamico,
    m_raw_nt$tabs$dinamico
  )

  list(
    data_extracao = tz_bruto$data_extracao,
    auditoria_tz = tz_limpo$auditoria,
    auditoria_bf_1325 = bf_1325$auditoria,
    auditoria_bf_2025 = bf_2025$auditoria,
    auditoria_covs_1719 = attr(covs_1719, "auditoria_covs"),
    encerradas = tz_limpo$encerradas,
    funil_principal = painel_princ$funil,
    coortes_principal = painel_princ$coortes,
    coortes_1725 = painel_1725$coortes,
    coortes_1425 = painel_1425$coortes,
    est_method_1725 = est_1725,
    est_method_1425 = est_1425,
    cem = res_cem,
    cem_q4 = res_cem_q4,
    psm = res_psm,
    diag_residual_cem = diag_residual,
    modelos = modelos,
    tabelas = list(
      resumo_geral = tabela_resumo_geral,
      dinamico_principal = tabela_dinamico_principal,
      dinamico_comparativo = tabela_dinamico_comparativo,
      coorte_principal = m_princ_log$tabs$coorte,
      calendario_principal = m_princ_log$tabs$calendario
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
    "L1 multivariado -> Bruto: %.4f | CEM (q5): %.4f (tratados %d/%d, ESS = %.1f) | PSM: %.4f (tratados %d/%d, ESS = %.1f)\n",
    resultado$cem$balanceamento$l1_bruto,
    resultado$cem$balanceamento$l1_ajustado,
    resultado$cem$balanceamento$n_trat_retidos,
    resultado$cem$balanceamento$n_trat_total,
    resultado$cem$balanceamento$ess_ctrl,
    resultado$psm$balanceamento$l1_ajustado,
    resultado$psm$balanceamento$n_trat_retidos,
    resultado$psm$balanceamento$n_trat_total,
    resultado$psm$balanceamento$ess_ctrl
  ))

  cat("\n=== EVENT STUDY PRINCIPAL (log_familias — CEM q5 + DR [nevertreated]) ===\n")
  print(as.data.frame(
    resultado$modelos$principal_log_familias$tabs$dinamico |>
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
    "(1) log(Famílias Média)" = criar_modelo_modelsummary(resultado$modelos$principal_log_familias, "CEM (q5)", "nevertreated"),
    "(2) Taxa / 1.000 hab." = criar_modelo_modelsummary(resultado$modelos$taxa_familias_mil_hab, "CEM (q5)", "nevertreated"),
    "(3) log(Famílias Dez.)" = criar_modelo_modelsummary(resultado$modelos$log_familias_dez, "CEM (q5)", "nevertreated")
  )
  print(renderizar_modelsummary(ms_princ))
}
