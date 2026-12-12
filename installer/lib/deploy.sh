# shellcheck shell=bash

# 値は出さない (show -json には state の値がそのまま入る)。数と、作り直すもの・消すものの名前だけを出す
_deploy_summary() {
  local plan="$1" summary
  summary="$(tf show -json "${plan}" | jq -r '
    def kind: if (any(.[]; . == "create") and any(.[]; . == "delete")) then "replace"
      elif . == ["create"] then "create" elif . == ["update"] then "update" elif . == ["delete"] then "delete"
      else "other" end;
    [.resource_changes[]? | {address, kind: (.change.actions | kind)}] as $c
    | def n(k): [$c[] | select(.kind == k)] | length;
    "plan の要約: 作る \(n("create"))・変える \(n("update"))・作り直す \(n("replace"))・消す \(n("delete"))",
    ($c[] | select(.kind == "replace") | "  作り直す: \(.address)"),
    ($c[] | select(.kind == "delete") | "  消す: \(.address)")')" ||
    die "plan の要約を作れません。apply せずに止まります。"
  log_info ""
  log_info "${summary}"
  _DEPLOY_CREATES=0
  if [[ "${summary}" =~ 作る\ ([0-9]+) ]]; then _DEPLOY_CREATES="${BASH_REMATCH[1]}"; fi
  if [[ "${summary}" == *"作り直す: "* || "${summary}" == *"消す: "* ]]; then
    log_warn "作り直すもの・消すものがあります。消えてよいものかを確かめてから、yes と打ってください。分からなければ yes を打たずに止めて、アナグラムに知らせてください。"
  else
    log_info "作り直すもの・消すものはありません。"
  fi
}

# 実行用の SA として動かす権限と、イメージを置く権限。adgrams-updater が Cloud Run のイメージを差し替えるのに要る
_deploy_grant_updater() {
  local region updater accounts email
  region="$(jq -r '.region // empty' "${WORK_DIR}/terraform.tfvars.json")"
  [ -n "${region}" ] || die "入力値の region を読めません。"
  updater="adgrams-updater@${PROJECT_ID}.iam.gserviceaccount.com"
  accounts="$(tf output -json service_account_emails | jq -r '.api // empty, .mcp // empty, .frontend // empty')" || accounts=""
  local -a emails=()
  while IFS= read -r email; do
    if [[ "${email}" =~ ^[a-z][a-z0-9-]{4,28}[a-z0-9]@${PROJECT_ID}\.iam\.gserviceaccount\.com$ ]]; then emails+=("${email}"); fi
  done <<<"${accounts}"
  [ "${#emails[@]}" -eq 3 ] ||
    die "Terraform の出力 service_account_emails から、実行用のサービスアカウント 3 つを読めません。"

  log_info "adgrams-updater に、イメージの差し替えに要る権限を付けます。"
  for email in "${emails[@]}"; do
    grant_with_retry run_gcloud iam service-accounts add-iam-policy-binding "${email}" \
      --member="serviceAccount:${updater}" --role=roles/iam.serviceAccountUser --condition=None --quiet --format=none
  done
  grant_with_retry run_gcloud artifacts repositories add-iam-policy-binding adgrams --location="${region}" \
    --member="serviceAccount:${updater}" --role=roles/artifactregistry.writer --condition=None --quiet --format=none
}

deploy_run() {
  local tfvars="${WORK_DIR}/terraform.tfvars.json" images="${WORK_DIR}/images.json" plan="${WORK_DIR}/plan.bin" changes=0
  [ -f "${images}" ] || die "イメージの指定 (${images}) がありません。イメージの段が先に要ります。"
  tf_init
  rm -f "${plan}"
  log_info "adgrams-deployer として plan を作ります。"
  tf plan -input=false -detailed-exitcode -var-file="${tfvars}" -var-file="${images}" -out="${plan}" || changes=$?
  case "${changes}" in
    0)
      rm -f "${plan}"
      log_info "変更はありません。apply を飛ばします。"
      ;;
    2)
      _deploy_summary "${plan}"
      if ! confirm "上の plan を apply します。"; then
        rm -f "${plan}"
        log_info "apply しませんでした。何も変えていません。進めるときは、もう一度実行してください。"
        exit 1
      fi
      # 初めての install は数十を作るので、待つ時間を出す (update は数分で終わる)
      if [ "${_DEPLOY_CREATES:-0}" -ge 20 ]; then log_info "apply します。30 分ほどかかります。"; fi
      if ! tf apply -input=false "${plan}"; then
        rm -f "${plan}"
        die "apply が失敗しました。上の Terraform のエラーを確かめてから、もう一度実行してください。"
      fi
      rm -f "${plan}"
      ;;
    *)
      rm -f "${plan}"
      die "plan を作れません。上の Terraform のエラーを確かめてください。"
      ;;
  esac
  _deploy_grant_updater
}
