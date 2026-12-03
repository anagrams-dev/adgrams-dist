# shellcheck shell=bash
# Firestore・KMS・監査ログのバケットは削除から守ってあり terraform destroy では消えないので、プロジェクトごと消す

_uninstall_manual_cleanup() {
  local tfvars="${WORK_DIR}/terraform.tfvars.json" app_domain="<ADgrams のドメイン>" n=0 clients="入力値を読めないので ID は不明"
  if [ -f "${tfvars}" ] && [ "$(jq -r '.project_id // empty' "${tfvars}" 2>/dev/null)" = "${PROJECT_ID}" ]; then
    app_domain="$(jq -r '.app_domain // empty' "${tfvars}")"
    clients="$(jq -r '[.connector_client_ids // {} | .[] | select(. != null)] | join("・")' "${tfvars}")"
    [ -n "${clients}" ] || clients="入力値に ID がありません"
  fi
  log_info ""
  log_info "プロジェクトの外に残るので、手で戻すもの:"
  if [ -n "${app_domain}" ]; then
    n=$((n + 1))
    log_info "  ${n}. 顧客の DNS に足した、${app_domain} と mcp.${app_domain} の A レコード (残すと、手放した ALB の IP がほかの人に割り当てられたとき、その人がこの名前を名乗れる)"
    n=$((n + 1))
    log_info "  ${n}. ${app_domain} を ADgrams のために取ったときは、ドメインの更新を止める前に、媒体アプリ (Google・Meta・Yahoo) の redirect URI と、claude.ai・Claude Code のコネクタを消す (失効した後に他人が取り直すと、残った登録がその人のサーバーに向く)"
  fi
  n=$((n + 1))
  log_info "  ${n}. Google の OAuth クライアント 2 つ (コネクタ用: ${clients}・媒体連携用)。このプロジェクトの外で作ったときは、作ったプロジェクトで消す"
  n=$((n + 1))
  log_info "  ${n}. claude.ai のコネクタ (Claude Code に足した MCP の設定も)"
  n=$((n + 1))
  log_info "  ${n}. 配布用の Terraform の customer_readers に入っている、あなたのアカウントかグループ (adgrams-updater@${PROJECT_ID}.iam.gserviceaccount.com を足していれば、それも。アナグラムに外すよう頼む)"
  n=$((n + 1))
  log_info "  ${n}. この Cloud Shell の、このプロジェクトの Terraform の作業フォルダ: rm -rf $(tf_data_dir)"
}

uninstall_run() {
  local answer state
  [ -n "${PROJECT_ID:-}" ] || die "プロジェクトが決まっていません。--project=<プロジェクト ID> を付けて実行してください。"
  # gcloud の確認は、入力が終わっていると yes として進むので、打ち直しも gcloud の確認も、人が端末で答えるときだけにする
  stdin_is_terminal ||
    die "uninstall は、入力をパイプやファイルから渡さずに、端末で実行してください (gcloud の削除の確認が、答えなしで進んでしまうため)。"
  log_warn "プロジェクト ${PROJECT_ID} を、中のものごと消します。Firestore のデータと媒体連携のトークンも消え、ADgrams は使えなくなります。"
  printf '確かめのため、消すプロジェクトの ID をもう一度打ってください: ' >&2
  IFS= read -r answer || die "入力が終わりました。何も消しません。"
  [ "${answer}" = "${PROJECT_ID}" ] || die "打った ID (${answer}) が ${PROJECT_ID} と違うので、何も消しません。"

  # 一覧にドメインとクライアント ID を出すためだけに読む。読めなくても消せる
  (inputs_load) >/dev/null 2>&1 || true
  _uninstall_manual_cleanup
  log_info ""
  # core/disable_prompts を入れている人にも、gcloud の確認を出す
  CLOUDSDK_CORE_DISABLE_PROMPTS=0 gcloud projects delete "${PROJECT_ID}" ||
    die "プロジェクト ${PROJECT_ID} を消せませんでした。上のエラーを確かめてください。"
  # gcloud の確認で n と答えても、gcloud は 0 で終わる
  state="$(gcloud projects describe "${PROJECT_ID}" --format='value(lifecycleState)' 2>/dev/null)" ||
    die "プロジェクト ${PROJECT_ID} を消したかを確かめられません。gcloud projects describe ${PROJECT_ID} で状態を確かめてください。"
  [ "${state}" = "DELETE_REQUESTED" ] || die "プロジェクト ${PROJECT_ID} は消していません (状態: ${state:-不明})。"
  log_info "プロジェクト ${PROJECT_ID} を消しました。上の一覧のものを、手で戻してください。"
}
