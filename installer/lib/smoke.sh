# shellcheck shell=bash
# ホームは IAP の後ろでトークン無しには開けないので、人にブラウザで確かめてもらう

_SMOKE_MCP_BODY='{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"adgrams-installer","version":"1"}}}'

_smoke_answer() {
  if [[ "$1" =~ ^[1-5][0-9][0-9]$ ]]; then printf 'HTTP %s\n' "$1"; else printf '答えなし (つながりません)\n'; fi
}

# curl は既定で証明書を確かめるので、HTTP の答えが返れば、証明書は効いている
_smoke_wait_certificate() {
  local url="$1" app_domain="$2" interval timeout attempts attempt=1 code
  interval="${ADGRAMS_SMOKE_INTERVAL:-60}"
  timeout="${ADGRAMS_SMOKE_TIMEOUT:-3600}"
  attempts=$((timeout / (interval > 0 ? interval : 1)))
  [ "${attempts}" -ge 1 ] || attempts=1
  log_info "証明書が効くのを待ちます (${url})。証明書の発行には、数分から 1 時間ほどかかります。"
  while true; do
    code="$(curl -sS -o /dev/null -w '%{http_code}' --max-time 30 "${url}" 2>/dev/null)" || code=""
    if [[ "${code}" =~ ^[1-5][0-9][0-9]$ ]]; then
      log_info "証明書が効きました (HTTP ${code})。"
      return 0
    fi
    if [ "${attempt}" -ge "${attempts}" ]; then
      die "証明書が効きません (${url})。${app_domain} と mcp.${app_domain} の A レコードが ALB の IP だけを指し、AAAA レコードが無く、CAA レコード (親のドメインのものも) が pki.goog か letsencrypt.org を許していることと、gcloud certificate-manager certificates list --project=${PROJECT_ID} の状態を確かめてから、もう一度実行してください。"
    fi
    log_info "  まだ効いていません。待ちます (${attempt}/${attempts})。"
    attempt=$((attempt + 1))
    sleep "${interval}"
  done
}

_smoke_output() {
  local value
  value="$(tf output -raw "$1")" || value=""
  [[ "${value}" =~ ^https://[^[:space:]]+$ ]] || die "Terraform の出力 $1 を読めません。"
  printf '%s\n' "${value%/}"
}

smoke_run() {
  local app_domain ranges app mcp prm body headers code restricted=0 armor=0
  app_domain="$(jq -r '.app_domain // empty' "${WORK_DIR}/terraform.tfvars.json")"
  ranges="$(jq -r '(.mcp_allowed_source_ranges // []) | length' "${WORK_DIR}/terraform.tfvars.json")"
  app="$(_smoke_output app_url)/"
  mcp="$(_smoke_output mcp_url)"
  prm="${mcp%/mcp}/.well-known/oauth-protected-resource/mcp"
  [ -z "${app_domain}" ] || [ "${ranges}" -eq 0 ] || armor=1
  local -a problems=()

  [ -z "${app_domain}" ] || _smoke_wait_certificate "${app}" "${app_domain}"

  body="$(mktemp)"
  code="$(curl -sS -o "${body}" -w '%{http_code}' --max-time 30 "${prm}" 2>/dev/null)" || code="${code:-000}"
  case "${code}" in
    200)
      # MCP (pydantic の AnyHttpUrl) は末尾に / を付けて返すので、/ を除いて比べる
      jq -e '.authorization_servers | type == "array" and any(.[]; type == "string" and rtrimstr("/") == "https://accounts.google.com")' \
        "${body}" >/dev/null 2>&1 ||
        problems+=("PRM (${prm}) の authorization_servers に https://accounts.google.com (末尾の / はあってもよい) がありません。")
      ;;
    403)
      if [ "${armor}" -eq 1 ]; then restricted=1; else problems+=("PRM (${prm}) が HTTP 403 でした。送り元を絞っていない形では返らない答えです。"); fi
      ;;
    *) problems+=("PRM (${prm}) が 200 ではなく、$(_smoke_answer "${code}") でした。") ;;
  esac
  rm -f "${body}"

  # 送り元で止まっていても、トークン無しで通ってしまうことだけは見逃さないように、PRM の答えによらず確かめる
  headers="$(mktemp)"
  code="$(curl -sS -o /dev/null -D "${headers}" -w '%{http_code}' --max-time 30 -X POST \
    -H 'Content-Type: application/json' -H 'Accept: application/json, text/event-stream' \
    --data "${_SMOKE_MCP_BODY}" "${mcp}" 2>/dev/null)" || code="${code:-000}"
  case "${code}" in
    401)
      grep -qi '^www-authenticate:' "${headers}" ||
        problems+=("トークン無しの POST ${mcp} は 401 でしたが、WWW-Authenticate の頭がありません (コネクタが認可サーバーを見つけられません)。")
      ;;
    403)
      if [ "${armor}" -eq 1 ]; then restricted=1; else problems+=("トークン無しの POST (${mcp}) が HTTP 403 でした。送り元を絞っていない形では返らない答えです。"); fi
      ;;
    2??)
      if [ -z "${app_domain}" ]; then
        problems+=("トークン無しの POST ${mcp} が HTTP ${code} を返しました。MCP の認証が効いていません。すぐに MCP を止めてください。")
      else
        problems+=("トークン無しの POST ${mcp} が HTTP ${code} を返しました。MCP の認証が効いていません。すぐに mcp_allowed_source_ranges を絞るか、MCP を止めてください。")
      fi
      ;;
    *) problems+=("トークン無しの POST ${mcp} が 401 ではなく、$(_smoke_answer "${code}") でした。") ;;
  esac
  rm -f "${headers}"

  if [ "${#problems[@]}" -gt 0 ]; then
    log_info "動作確認で、${#problems[@]} つの問題が見つかりました。"
    printf ' - %s\n' "${problems[@]}" >&2
    die "動作確認が通りません。"
  fi

  if [ "${restricted}" -eq 1 ]; then
    log_info ""
    log_info "この Cloud Shell の送り元は mcp_allowed_source_ranges に入っていないので、MCP に届きません (Cloud Armor の 403)。"
    log_info "mcp_allowed_source_ranges に入れた端末から、次の 2 つのコマンドで確かめてください。"
    log_info "  curl -sS ${prm}"
    log_info "    → 200 で、authorization_servers に https://accounts.google.com があること (末尾の / はあってもよい)"
    log_info "  curl -sS -o /dev/null -D - -X POST -H 'Content-Type: application/json' -H 'Accept: application/json, text/event-stream' --data '${_SMOKE_MCP_BODY}' ${mcp}"
    log_info "    → 401 で、WWW-Authenticate の頭があること"
  else
    log_info "MCP の PRM と、トークン無しの /mcp が 401 になることを確かめました。"
  fi
  log_info ""
  log_info "ブラウザで ${app} を開き、IAP のログインの後に、ADgrams のホームが出ることを確かめてください。"
}
