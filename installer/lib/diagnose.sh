# shellcheck shell=bash
# アナグラムは先方の環境に入れないので、秘密と業務のデータを除いた版・状態・直近のエラーを 1 つのファイルにして、送ってもらう

# ログの本文や gcloud のエラーにトークンや秘密鍵が混じりうるので、書き出す前に形で消す。行ごとに見るので、複数行の鍵は本文の行も消す
diagnose_scrub() {
  local program
  program="$(
    cat <<'EOF'
s#-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----.*#[秘密鍵を消しました]#
s#.*-----END [A-Z0-9 ]*PRIVATE KEY-----#[秘密鍵を消しました]#
s#^[[:space:]]*[A-Za-z0-9+/=]{40,}[[:space:]]*$#[消しました]#
s#([Aa][Uu][Tt][Hh][Oo][Rr][Ii][Zz][Aa][Tt][Ii][Oo][Nn]\\?["']?[[:space:]]*[:=][[:space:]]*)[^"'\\]+#\1[消しました]#g
s#([Bb][Ee][Aa][Rr][Ee][Rr][[:space:]]+)[^"'&[:space:],;}\\]+#\1[消しました]#g
s#([A-Za-z0-9_-]*([Tt][Oo][Kk][Ee][Nn]|[Ss][Ee][Cc][Rr][Ee][Tt]|[Pp][Aa][Ss][Ss][Ww][Oo][Rr][Dd]|[Aa][Pp][Ii][_-]?[Kk][Ee][Yy]|[Pp][Rr][Oo][Oo][Ff])\\?["']?[[:space:]]*[:=][[:space:]]*\\?["']?)[^"'&[:space:],;}\\]+#\1[消しました]#g
s#ya29\.[A-Za-z0-9._-]+#[消しました]#g
s#1//[A-Za-z0-9_-]{10,}#[消しました]#g
s#eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]*#[消しました]#g
s#EAA[A-Za-z0-9]{20,}#[消しました]#g
EOF
  )"
  LC_ALL=C sed -E "${program}"
}

# 1 つが失敗しても、ほかは書く。失敗したものには、終了コードとエラーの末尾を書く
_diagnose_section() {
  local title="$1" error_file status
  shift
  printf '\n== %s ==\n' "${title}"
  error_file="$(mktemp "${WORK_DIR}/diagnose.XXXXXX")"
  (
    set -e
    "$@"
  ) 2>"${error_file}"
  status=$?
  if [ "${status}" -ne 0 ]; then
    printf '(読めませんでした。終了コード %s)\n' "${status}"
    tail -n 5 "${error_file}"
  fi
  rm -f "${error_file}"
}

# describe の答えには環境変数の値も入っているので、イメージだけを抜く
_diagnose_running_image() {
  local revision="$1" region="$2" image
  if [ -z "${revision}" ]; then
    printf '  動いているイメージ: (動いているリビジョンがありません)\n'
    return 0
  fi
  if image="$(run_gcloud run revisions describe "${revision}" --region="${region}" --format=json 2>/dev/null |
    jq -r '.spec.containers[0].image // empty')" && [ -n "${image}" ]; then
    printf '  動いているイメージ: %s\n' "${image}"
  else
    printf '  動いているイメージ: 読めません (%s)\n' "${revision}"
  fi
}

# 状態の項目だけを抜く。describe の答えには環境変数の値も入っている
_diagnose_cloud_run() {
  local region="$1" name json error_file
  if [ -z "${region}" ]; then
    printf '保存した入力値から region を読めないので、確かめていません。\n'
    return 0
  fi
  error_file="$(mktemp "${WORK_DIR}/diagnose.XXXXXX")"
  for name in "${ADGRAMS_IMAGES[@]}"; do
    if ! json="$(run_gcloud run services describe "adgrams-${name}" --region="${region}" --format=json 2>"${error_file}")"; then
      printf 'adgrams-%s: 読めません: %s\n' "${name}" "$(head -n 1 "${error_file}")"
    elif [ -z "${json}" ]; then
      printf 'adgrams-%s: 答えが空です\n' "${name}"
    else
      jq -r --arg n "adgrams-${name}" '(.status.conditions // [] | map(select(.type == "Ready")) | first // {}) as $ready
        | "\($n): Ready=\($ready.status // "不明")・最新のリビジョン \(.status.latestCreatedRevisionName // "なし")・動いているリビジョン \(.status.latestReadyRevisionName // "なし")",
          (if ($ready.status // "") != "True" and ($ready.message // "") != "" then "  理由: \($ready.message)" else empty end)' \
        <<<"${json}" || printf 'adgrams-%s: 答えを読めません\n' "${name}"
      _diagnose_running_image "$(jq -r '.status.latestReadyRevisionName // empty' <<<"${json}" 2>/dev/null)" "${region}"
    fi
  done
  rm -f "${error_file}"
}

_diagnose_deployed() {
  if ! deployed_release_read; then
    printf '(記録がありません)\n'
    return 0
  fi
  jq -r '"版: \(.version)", (.images // {} | to_entries[] | "\(.key): \(.value)")' "${WORK_DIR}/deployed-release.json"
}

# 診断は手元を変えずに見たままを残すので、IPv6 は止めない (止まれば、その理由が診断に出る)
_diagnose_ipv6() {
  ADGRAMS_IPV6_FIX=0 tf_check_ipv6
  printf 'IPv6 で止まる形ではありません\n'
}

# install・update の終わりになりすましの権限を外すので、なりすまさずに roles/owner のまま state のバケットを読む。値 (秘密を含む) は出さず、terraform state list と同じ名前だけを出す
_diagnose_terraform() {
  local bucket="${PROJECT_ID}-adgrams-tfstate"
  bucket_belongs_to_project "${bucket}" || {
    printf 'gs://%s が、このプロジェクトのものではないか、ありません。\n' "${bucket}"
    return 1
  }
  run_gcloud storage cat "gs://${bucket}/adgrams/default.tfstate" | jq -r '[.resources[]?
    | ((if .module then .module + "." else "" end) + (if .mode == "data" then "data." else "" end) + .type + "." + .name) as $a
    | .instances[]?
    | if .index_key == null then $a
      elif (.index_key | type) == "number" then "\($a)[\(.index_key)]"
      else "\($a)[\"\(.index_key)\"]" end] | sort[]'
}

# 業務のデータ (監査の記録・リクエスト・ほかの項目) を持ち出さないように、時刻・サービス・message の先頭だけを抜く
_diagnose_logs() {
  local filter lines
  filter='severity>=ERROR AND resource.type="cloud_run_revision"'
  filter+=' AND resource.labels.service_name=("adgrams-api" OR "adgrams-mcp" OR "adgrams-frontend")'
  filter+=' AND NOT labels.adgrams_audit:*'
  lines="$(run_gcloud logging read "${filter}" --freshness=7d --limit=50 --format=json | jq -r '.[:50][] | [
      (.timestamp // "-"),
      (.resource.labels.service_name // "-"),
      (.jsonPayload.message // null | if . == null then "(jsonPayload.message なし)" elif type == "string" then . else tojson end
        | .[0:200] | explode | map(if . < 32 or . == 127 then 32 else . end) | implode)
    ] | join(" ")')"
  if [ -n "${lines}" ]; then printf '%s\n' "${lines}"; else printf '(ありません)\n'; fi
}

_diagnose_collect() {
  local stamp="$1" region="$2"
  printf 'ADgrams の診断の情報\n作った時刻 (UTC): %s\nプロジェクト: %s\n' "${stamp}" "${PROJECT_ID}"
  _diagnose_section "配布物の版 (release.json)" jq -er '.version' "${BUNDLE_DIR}/release.json"
  _diagnose_section "最後に install・update した版の記録 (deployed-release.json)" _diagnose_deployed
  _diagnose_section "有効な API" run_gcloud services list --enabled --format='value(config.name)'
  _diagnose_section "Cloud Run のサービス (状態・最新のリビジョン・動いているイメージ)" _diagnose_cloud_run "${region}"
  log_info "Terraform の state の一覧を読みます。"
  _diagnose_section "Terraform が IPv6 で止まる形か" _diagnose_ipv6
  _diagnose_section "Terraform の state にあるリソース (terraform state list と同じ名前)" _diagnose_terraform
  _diagnose_section "直近の ERROR のログ (時刻・サービス・jsonPayload.message の先頭 200 文字。新しい順に最大 50 件)" _diagnose_logs
  return 0
}

diagnose_run() {
  local stamp file tmp content region
  [ -n "${PROJECT_ID:-}" ] || die "プロジェクトが決まっていません。--project=<プロジェクト ID> を付けて実行してください。"
  mkdir -p "${WORK_DIR}"
  stamp="$(date -u +%Y%m%dT%H%M%SZ)"
  file="${PWD}/adgrams-diagnose-${stamp}.txt"
  # Cloud Run の region を読むためだけに使う。読めなくても、ほかのものは書く
  (inputs_load) || true
  region="$(jq -r --arg p "${PROJECT_ID}" 'select(.project_id == $p) | .region // empty' "${WORK_DIR}/terraform.tfvars.json" 2>/dev/null)" ||
    region=""
  [ -n "${region}" ] || log_warn "保存した入力値から region を読めないので、Cloud Run のサービスは確かめません。"
  log_info "診断の情報を集めます (秘密と業務のデータは書きません)。"
  # 消す前の中身はファイルに置かない
  content="$(_diagnose_collect "${stamp}" "${region}")"
  tmp="$(mktemp "${file}.XXXXXX")" || die "いまのフォルダ (${PWD}) に書けません。書けるフォルダに移ってから、もう一度実行してください。"
  if ! printf '%s\n' "${content}" | diagnose_scrub >"${tmp}"; then
    rm -f "${tmp}"
    die "診断の情報を書けません。"
  fi
  mv "${tmp}" "${file}"
  log_info "診断の情報を ${file} に書きました。中身を確かめてから、アナグラムに送ってください (Cloud Shell では、メニューの「ダウンロード」で取り出せます)。"
}
