# shellcheck shell=bash

# variables.tf の validation と同じ正規表現 (test/inputs.bats が突き合わせる)
ADGRAMS_DOMAIN_RE='^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,}$'
ADGRAMS_CLIENT_ID_RE='^[0-9]+-[a-z0-9]+\.apps\.googleusercontent\.com$'
ADGRAMS_MEMBER_RE='^(user|group|domain):.+$'
ADGRAMS_PROJECT_ID_RE='^[a-z][a-z0-9-]{4,28}[a-z0-9]$'
ADGRAMS_REGION_RE='^[a-z]+-[a-z]+[0-9]+$'
# domain: で通すと、そのドメインの Google アカウントの誰でも画面の入口に来られる
ADGRAMS_PERSONAL_DOMAINS=(gmail.com googlemail.com)

_INPUTS_PROJECT_ID_MSG='project_id は、プロジェクト ID の形 (英小文字で始まり、英小文字・数字・- の 6〜30 文字) にしてください。'
_INPUTS_REGION_MSG='region は、asia-northeast1 のようなリージョンの名前にしてください。'
_INPUTS_APP_DOMAIN_MSG='app_domain は null か、adgrams.example.com の形 (小文字・末尾のドットなし) にしてください。'
_INPUTS_APP_DOMAIN_ASK_MSG='ドメインは adgrams.example.com の形 (小文字・末尾のドットなし) にするか、使わないなら空のまま Enter してください。'
_INPUTS_CLAUDE_AI_MSG='connector_client_ids.claude_ai は、Google のクライアント ID の形 (数字-文字.apps.googleusercontent.com) にしてください。'
_INPUTS_CLAUDE_CODE_MSG='connector_client_ids.claude_code は、空か、Google のクライアント ID の形 (数字-文字.apps.googleusercontent.com) にしてください。'
_INPUTS_MEMBER_MSG='iap_accessors の「%s」は、user:・group:・domain: のどれかで始めてください。'
_INPUTS_PERSONAL_MSG='iap_accessors の「%s」は個人のドメインです。会社のドメインにするか、人やグループを user:・group: で入れてください。'
_INPUTS_ACCESSOR_ASK_MSG='「%s」は、会社のドメイン (example.com の形。gmail.com などの個人のドメインは入れられません) か、user:・group:・domain: で始まる値にしてください。'
_INPUTS_CIDR_MSG='mcp_allowed_source_ranges の「%s」は、CIDR (例 160.79.104.0/21) ではありません。'
_INPUTS_RANGES_COUNT_MSG='mcp_allowed_source_ranges は 5 つまでにしてください。空なら送り元で絞りません。'
_INPUTS_RANGES_NEED_APP_DOMAIN_MSG='mcp_allowed_source_ranges で送り元を絞るには、app_domain が要ります (ALB の Cloud Armor で絞るため)。'
# %s は 2 つとも app_domain。variables.tf では ${coalesce(var.app_domain, "-")}
_INPUTS_APP_DOMAIN_IS_COMPANY_MSG='app_domain に、IAP を通す会社のドメイン (%s) と同じ値が入っています。会社のドメインそのものを ADgrams に向けると、会社のサイトが止まります。adgrams.%s のようなサブドメインか、ADgrams 専用に取ったドメインにしてください。'
# %s は 2 つとも前の domain の値
_INPUTS_LEGACY_DOMAIN_MSG='domain は使いません。画面のドメインを app_domain に入れてください (前の domain が %s なら "app_domain": "adgrams.%s")。'

# [a-z] が大文字に合うロケールがあるので、C で照合する
_inputs_match() {
  (
    LC_ALL=C
    [[ "$1" =~ $2 ]]
  )
}

inputs_is_project_id() { _inputs_match "$1" "${ADGRAMS_PROJECT_ID_RE}"; }
inputs_is_region() { _inputs_match "$1" "${ADGRAMS_REGION_RE}"; }
inputs_is_domain() { _inputs_match "$1" "${ADGRAMS_DOMAIN_RE}"; }
inputs_is_client_id() { _inputs_match "$1" "${ADGRAMS_CLIENT_ID_RE}"; }
inputs_is_member() { _inputs_match "$1" "${ADGRAMS_MEMBER_RE}"; }

inputs_is_personal_domain() {
  local domain personal
  domain="$(printf '%s' "${1#domain:}" | tr '[:upper:]' '[:lower:]')"
  for personal in "${ADGRAMS_PERSONAL_DOMAINS[@]}"; do
    [ "${domain}" != "${personal}" ] || return 0
  done
  return 1
}

_inputs_is_allowed_member() { inputs_is_member "$1" && { [[ "$1" != domain:* ]] || ! inputs_is_personal_domain "$1"; }; }

# 会社のドメインの問いの答え。ドメインだけなら domain: を付けて入れる
_inputs_is_accessor_answer() {
  if [[ "$1" == *:* ]]; then
    _inputs_is_allowed_member "$1"
  else
    inputs_is_domain "$1" && ! inputs_is_personal_domain "$1"
  fi
}

# 実行している人のアカウントのドメイン。サービス アカウントと個人のドメインなら空にする
_inputs_runner_domain() {
  local account domain
  account="$(gcloud config get-value account 2>/dev/null)" || account=""
  [[ "${account}" == *@* ]] || return 0
  domain="$(printf '%s' "${account##*@}" | tr '[:upper:]' '[:lower:]')"
  if [[ "${domain}" == *.gserviceaccount.com ]] || inputs_is_personal_domain "${domain}" || ! inputs_is_domain "${domain}"; then
    return 0
  fi
  printf '%s' "${domain}"
}

_inputs_is_optional_client_id() { [ -z "$1" ] || inputs_is_client_id "$1"; }
_inputs_is_optional_domain() { [ -z "$1" ] || inputs_is_domain "$1"; }

# Terraform は cidrhost で確かめる。IPv6 は形だけを見て、細かい誤りは plan に任せる
inputs_is_cidr() {
  local address="${1%/*}" prefix="${1##*/}" octet
  local -a octets
  [[ "$1" == */* ]] || return 1
  _inputs_match "${prefix}" '^[0-9]{1,3}$' || return 1
  if [[ "${address}" == *:* ]]; then
    _inputs_match "${address}" '^[0-9a-fA-F:.]+$' && [ "$((10#${prefix}))" -le 128 ]
    return
  fi
  _inputs_match "${address}" '^[0-9]{1,3}(\.[0-9]{1,3}){3}$' || return 1
  IFS=. read -r -a octets <<<"${address}"
  for octet in "${octets[@]}"; do
    [ "$((10#${octet}))" -le 255 ] || return 1
  done
  [ "$((10#${prefix}))" -le 32 ]
}

_inputs_trim() {
  local value="$1"
  value="${value#"${value%%[![:space:]]*}"}"
  value="${value%"${value##*[![:space:]]}"}"
  printf '%s' "${value}"
}

_inputs_bucket() {
  printf '%s-adgrams-inputs' "${PROJECT_ID}"
}

_inputs_url() {
  printf 'gs://%s/terraform.tfvars.json' "$(_inputs_bucket)"
}

# 呼び出し元の変数と名前がぶつからないように、ここの変数は _ で始める
_inputs_ask() {
  local _var="$1" _question="$2" _default="$3" _check="$4" _message="$5" _answer
  while :; do
    if [ -n "${_default}" ]; then
      printf '%s [%s]: ' "${_question}" "${_default}" >&2
    else
      printf '%s: ' "${_question}" >&2
    fi
    IFS= read -r _answer || die "入力が途中で終わりました。もう一度実行してください。"
    _answer="$(_inputs_trim "${_answer}")"
    _answer="${_answer:-${_default}}"
    if "${_check}" "${_answer}"; then
      printf -v "${_var}" '%s' "${_answer}"
      return 0
    fi
    log_warn "${_message}"
  done
}

_inputs_ask_list() {
  local _var="$1" _question="$2" _check="$3" _item_message="$4" _min="$5" _max="$6" _count_message="$7" _default="${8:-}"
  local _answer _item _ok _warning
  local -a _parts _items
  while :; do
    if [ -n "${_default}" ]; then
      printf '%s [%s]: ' "${_question}" "${_default}" >&2
    else
      printf '%s: ' "${_question}" >&2
    fi
    IFS= read -r _answer || die "入力が途中で終わりました。もう一度実行してください。"
    if [ -z "$(_inputs_trim "${_answer}")" ]; then _answer="${_default}"; fi
    _items=()
    IFS=',' read -r -a _parts <<<"${_answer}"
    for _item in "${_parts[@]}"; do
      _item="$(_inputs_trim "${_item}")"
      if [ -n "${_item}" ]; then _items+=("${_item}"); fi
    done
    _ok=1
    if [ "${#_items[@]}" -lt "${_min}" ] || [ "${#_items[@]}" -gt "${_max}" ]; then
      log_warn "${_count_message}"
      _ok=0
    else
      for _item in "${_items[@]}"; do
        if ! "${_check}" "${_item}"; then
          # shellcheck disable=SC2059 # 文の型はこのファイルの定数。値は引数で渡す
          printf -v _warning "${_item_message}" "${_item}"
          log_warn "${_warning}"
          _ok=0
        fi
      done
    fi
    if [ "${_ok}" -eq 1 ]; then
      printf -v "${_var}" '%s' "$(jq -nc '$ARGS.positional' --args "${_items[@]}")"
      return 0
    fi
  done
}

# jq の path の文字列。無い・null なら空、文字列でなければ、どの形にも合わない印を出す
_inputs_string() {
  jq -r "(${2})? | if . == null then \"\" elif type == \"string\" then . else \"(文字列ではありません)\" end" "$1"
}

_inputs_list_problems() {
  local file="$1" key="$2" check="$3" item_message="$4" min="${5:-0}" max="${6:-}" count_message="${7:-}" item
  local -a items
  if ! jq -e --arg key "${key}" '.[$key] | type == "array" and all(.[]; type == "string")' "${file}" >/dev/null 2>&1; then
    printf '%s は、文字列の一覧 (JSON の配列) にしてください。\n' "${key}"
    return 0
  fi
  mapfile -t items < <(jq -r --arg key "${key}" '.[$key][]' "${file}")
  if [ -n "${max}" ] && { [ "${#items[@]}" -lt "${min}" ] || [ "${#items[@]}" -gt "${max}" ]; }; then
    printf '%s\n' "${count_message}"
  fi
  for item in "${items[@]}"; do
    # shellcheck disable=SC2059 # 文の型はこのファイルの定数。値は引数で渡す
    "${check}" "${item}" || printf "${item_message}\n" "${item}"
  done
}

# 前の版の domain (親のドメイン) は app_domain と意味が違うので、読み替えずに直し方を 1 行出す (無ければ何も出さない)
inputs_legacy_domain_problem() {
  local value
  jq -e '(.domain // null) != null' "$1" >/dev/null 2>&1 || return 0
  value="$(_inputs_string "$1" .domain)"
  # shellcheck disable=SC2059 # 文の型はこのファイルの定数。値は引数で渡す
  printf "${_INPUTS_LEGACY_DOMAIN_MSG}\n" "${value}" "${value}"
}

# 入力値のファイルの、形の違うものを 1 行ずつ出す (無ければ何も出さない)。形は variables.tf の validation に合わせる
inputs_problems() {
  local file="$1" value legacy app_domain="" has_app_domain=0
  if ! jq -e 'type == "object"' "${file}" >/dev/null 2>&1; then
    printf '入力値のファイル (%s) を、JSON のオブジェクトとして読めません。\n' "${file}"
    return 0
  fi
  if jq -e '[.. | strings | select(test("[[:cntrl:]]"))] | length > 0' "${file}" >/dev/null; then
    printf '%s\n' "入力値に、改行などの制御文字が入っています。"
  fi
  legacy="$(inputs_legacy_domain_problem "${file}")"
  if [ -n "${legacy}" ]; then printf '%s\n' "${legacy}"; fi

  value="$(_inputs_string "${file}" .project_id)"
  inputs_is_project_id "${value}" || printf '%s\n' "${_INPUTS_PROJECT_ID_MSG}"
  value="$(_inputs_string "${file}" .region)"
  inputs_is_region "${value}" || printf '%s\n' "${_INPUTS_REGION_MSG}"
  if ! jq -e '(.app_domain // null) == null' "${file}" >/dev/null 2>&1; then
    has_app_domain=1
    app_domain="$(_inputs_string "${file}" .app_domain)"
    if ! inputs_is_domain "${app_domain}"; then
      printf '%s\n' "${_INPUTS_APP_DOMAIN_MSG}"
      app_domain=""
    fi
  fi
  value="$(_inputs_string "${file}" .connector_client_ids.claude_ai)"
  inputs_is_client_id "${value}" || printf '%s\n' "${_INPUTS_CLAUDE_AI_MSG}"
  value="$(_inputs_string "${file}" .connector_client_ids.claude_code)"
  _inputs_is_optional_client_id "${value}" || printf '%s\n' "${_INPUTS_CLAUDE_CODE_MSG}"

  _inputs_list_problems "${file}" iap_accessors inputs_is_member "${_INPUTS_MEMBER_MSG}"
  if jq -e '.iap_accessors | type == "array" and all(.[]; type == "string")' "${file}" >/dev/null 2>&1; then
    local accessor
    while IFS= read -r accessor; do
      # shellcheck disable=SC2059 # 文の型はこのファイルの定数。値は引数で渡す
      if [[ "${accessor}" == domain:* ]] && inputs_is_personal_domain "${accessor}"; then printf "${_INPUTS_PERSONAL_MSG}\n" "${accessor}"; fi
    done < <(jq -r '.iap_accessors[]' "${file}")
    if [ -n "${app_domain}" ] && jq -e --arg app_domain "${app_domain}" \
      'any(.iap_accessors[]; startswith("domain:") and (ltrimstr("domain:") | ascii_downcase) == $app_domain)' "${file}" >/dev/null; then
      # shellcheck disable=SC2059 # 文の型はこのファイルの定数。値は引数で渡す
      printf "${_INPUTS_APP_DOMAIN_IS_COMPANY_MSG}\n" "${app_domain}" "${app_domain}"
    fi
  fi
  # 無いときは Terraform の既定の [] になる
  if jq -e 'has("mcp_allowed_source_ranges")' "${file}" >/dev/null 2>&1; then
    _inputs_list_problems "${file}" mcp_allowed_source_ranges inputs_is_cidr "${_INPUTS_CIDR_MSG}" 0 5 "${_INPUTS_RANGES_COUNT_MSG}"
    # 前の domain の入力値では、送り元を消せと読めてしまうので出さない
    if [ "${has_app_domain}" -eq 0 ] && [ -z "${legacy}" ] &&
      jq -e '.mcp_allowed_source_ranges | type == "array" and length > 0' "${file}" >/dev/null 2>&1; then
      printf '%s\n' "${_INPUTS_RANGES_NEED_APP_DOMAIN_MSG}"
    fi
  fi
}

inputs_collect() {
  local file="${WORK_DIR}/terraform.tfvars.json" tmp problems line project
  mkdir -p "${WORK_DIR}"

  if [ -n "${ADGRAMS_INPUTS_FILE:-}" ]; then
    tmp="$(mktemp "${file}.XXXXXX")"
    # images はインストーラが配布物の digest から作るので、入力値には置かない。bootstrap_admin_emails は前の版の入力値に残っていることがある
    if ! jq 'del(.images, .bootstrap_admin_emails)' "${ADGRAMS_INPUTS_FILE}" >"${tmp}" 2>/dev/null; then
      rm -f "${tmp}"
      die "ADGRAMS_INPUTS_FILE のファイル (${ADGRAMS_INPUTS_FILE}) を JSON として読めません。"
    fi
  else
    local project_id region app_domain claude_ai claude_code accessors ranges runner_domain
    log_info "ADgrams の入力値を聞きます。どれも秘密ではありません。秘密 (コネクタや媒体アプリの secret など) は、ここに入れないでください。"
    if [ -n "${PROJECT_ID:-}" ]; then
      project_id="${PROJECT_ID}"
      log_info "プロジェクト: ${PROJECT_ID} (ほかのプロジェクトに建てるなら、--project=<プロジェクト ID> を付けて実行し直す)"
    else
      _inputs_ask project_id "ADgrams を建てるプロジェクトの ID" "" inputs_is_project_id "${_INPUTS_PROJECT_ID_MSG}"
    fi
    _inputs_ask region "リージョン (東京は asia-northeast1、大阪は asia-northeast2。後から変えられない)" asia-northeast1 inputs_is_region "${_INPUTS_REGION_MSG}"
    _inputs_ask app_domain "独自ドメイン (決めていなければ空のまま Enter。入れると、画面は https://{ドメイン}、MCP は https://mcp.{ドメイン}。例 adgrams.example.com、専用に取ったドメインなら adgrams.jp)" "" \
      _inputs_is_optional_domain "${_INPUTS_APP_DOMAIN_ASK_MSG}"
    _inputs_ask claude_ai "claude.ai のコネクタ用の OAuth クライアントの ID (Google Auth Platform の「クライアント」で作った「ADgrams コネクタ (claude.ai)」の ID。….apps.googleusercontent.com の形。secret は入れない)" "" inputs_is_client_id "${_INPUTS_CLAUDE_AI_MSG}"
    _inputs_ask claude_code "Claude Code のコネクタ用の OAuth クライアントの ID (使わないなら空のまま Enter)" "" \
      _inputs_is_optional_client_id "${_INPUTS_CLAUDE_CODE_MSG}"
    runner_domain="$(_inputs_runner_domain)"
    _inputs_ask_list accessors "ADgrams を使う人の Google アカウントのドメイン (メールアドレスの @ より後ろ。会社のサイトのドメインと違うことがある。カンマで複数。人やグループを直に入れるなら user:・group: で始める)" \
      _inputs_is_accessor_answer "${_INPUTS_ACCESSOR_ASK_MSG}" 1 1000 \
      "会社のドメインを、1 つ以上入れてください (いないと、誰も管理画面に入れません)。" "${runner_domain}"
    accessors="$(jq -c 'map(if test(":") then . else "domain:" + . end)' <<<"${accessors}")"
    ranges='[]'
    if [ -n "${app_domain}" ]; then
      log_info "MCP に届いてよい送り元には、claude.ai の出口 (160.79.104.0/21 と 153.61.208.0/20) と、Claude Code を使う会社の固定の送り元を入れます。"
      _inputs_ask_list ranges "MCP に届いてよい送り元の CIDR (0〜5 個。カンマで区切る。絞らないなら空のまま Enter)" inputs_is_cidr \
        "${_INPUTS_CIDR_MSG}" 0 5 "${_INPUTS_RANGES_COUNT_MSG}"
    fi

    tmp="$(mktemp "${file}.XXXXXX")"
    jq -n \
      --arg project_id "${project_id}" --arg region "${region}" --arg app_domain "${app_domain}" \
      --arg claude_ai "${claude_ai}" --arg claude_code "${claude_code}" \
      --argjson accessors "${accessors}" --argjson ranges "${ranges}" \
      '{
        project_id: $project_id,
        region: $region,
        app_domain: (if $app_domain == "" then null else $app_domain end),
        connector_client_ids: ({claude_ai: $claude_ai} + (if $claude_code == "" then {} else {claude_code: $claude_code} end)),
        iap_accessors: $accessors,
        mcp_allowed_source_ranges: $ranges
      }' >"${tmp}"
  fi

  problems="$(inputs_problems "${tmp}")"
  if [ -n "${problems}" ]; then
    rm -f "${tmp}"
    while IFS= read -r line; do printf ' - %s\n' "${line}" >&2; done <<<"${problems}"
    die "入力値の形が違います。直してから、もう一度実行してください。"
  fi
  # --project か gcloud で決めたプロジェクトを、入力値で黙って替えない
  project="$(jq -r .project_id "${tmp}")"
  if [ -n "${PROJECT_ID:-}" ] && [ "${project}" != "${PROJECT_ID}" ]; then
    rm -f "${tmp}"
    die "入力値の project_id (${project}) が、いまのプロジェクト (${PROJECT_ID}。--project か gcloud で選んだもの) と違います。どちらかを直してください。"
  fi
  mv "${tmp}" "${file}"
  PROJECT_ID="${PROJECT_ID:-${project}}"
  log_info "入力値を ${file} に書きました。"
}

inputs_save() {
  local file="${WORK_DIR}/terraform.tfvars.json"
  [ -f "${file}" ] || die "入力値のファイル (${file}) がありません。"
  [ "$(jq -r .project_id "${file}")" = "${PROJECT_ID:-}" ] ||
    die "入力値の project_id が、いまのプロジェクト (${PROJECT_ID:-なし}) と違います。"
  bucket_belongs_to_project "$(_inputs_bucket)" || die "入力値のバケット gs://$(_inputs_bucket) がありません。"
  run_gcloud storage cp "${file}" "$(_inputs_url)"
  log_info "入力値を $(_inputs_url) に置きました。"
}

# _inputs_object_read <オブジェクト> <表示名> <置き先>: 置き先の隣の一時のファイルに読み、その名前を INPUTS_OBJECT_FILE に入れる。バケットかオブジェクトがまだ無いときだけ 1 を返し、ほかの失敗では止まる
_inputs_object_read() {
  local label="$2" url error
  url="gs://$(_inputs_bucket)/$1"
  bucket_belongs_to_project "$(_inputs_bucket)" || return 1
  # gcloud storage cat は、無いオブジェクトを 404 ではなく「合うものが無い」と言うので、先に describe で確かめる
  if ! error="$(run_gcloud storage objects describe "${url}" --format='value(name)' 2>&1 >/dev/null)"; then
    if [[ "${error}" == *"${url} not found: 404"* ]]; then return 1; fi
    log_warn "${error}"
    die "${label} (${url}) を確かめられません。止まります。"
  fi
  mkdir -p "${WORK_DIR}"
  INPUTS_OBJECT_FILE="$(mktemp "$3.XXXXXX")"
  if ! error="$(run_gcloud storage cat "${url}" 2>&1 >"${INPUTS_OBJECT_FILE}")"; then
    rm -f "${INPUTS_OBJECT_FILE}"
    log_warn "${error}"
    die "${label} (${url}) を読めません。止まります。"
  fi
}

# 入力値のバケットから ${WORK_DIR}/terraform.tfvars.json に読む。バケットか入力値がまだ無いときだけ 1 を返し、ほかの失敗では止まる
inputs_load() {
  local file="${WORK_DIR}/terraform.tfvars.json"
  [ -n "${PROJECT_ID:-}" ] || return 1
  _inputs_object_read terraform.tfvars.json 入力値 "${file}" || return 1
  if [ "$(jq -r '.project_id? // empty' "${INPUTS_OBJECT_FILE}" 2>/dev/null)" != "${PROJECT_ID}" ]; then
    rm -f "${INPUTS_OBJECT_FILE}"
    die "$(_inputs_url) の入力値が、読めないか、プロジェクト ${PROJECT_ID} のものではありません。"
  fi
  # 呼ぶ側の if や || の中では errexit が効かないので、置けなかったことを読めなかったことにしない
  mv "${INPUTS_OBJECT_FILE}" "${file}" || die "入力値を ${file} に置けません。"
}
