# shellcheck shell=bash
# install・update の終わりの案内 (続けてすること・本番の点検) と、なりすましの権限を外すこと

# finish_next_steps <画面の URL> <MCP の URL>: install の後に、システム担当者がすること
finish_next_steps() {
  local app="$1" mcp="$2" tfvars="${WORK_DIR}/terraform.tfvars.json" clients
  clients="$(jq -r '[.connector_client_ids.claude_ai // empty, .connector_client_ids.claude_code // empty] | join("・")' "${tfvars}")" ||
    clients=""
  log_info ""
  log_info "まだなら、次の 5 つを行ってください (済んでいれば要りません)。"
  log_info " 1. 画面の URL を、最初の ADgrams の管理者になる人に、すぐに渡して開いてもらう (管理者を決めるまでは、社員の誰でも先に決められます。決めた後に、管理者が決めるはずの人だけかを確かめてもらう)"
  log_info " 2. Google Auth Platform の「クライアント」で、コネクタ用と同じように、媒体連携用のクライアントを作る (種類はウェブ アプリケーション、名前は ADgrams 媒体連携。「AI 搭載エージェントに使用する」の印は付けない)。承認済みのリダイレクト URI には、次を足す:"
  log_info "      ${app}/connections/google/callback"
  log_info "    できたクライアントの ID と secret を、ADgrams の管理者に渡す"
  log_info " 3. MCP の URL (${mcp}) と、コネクタ用 (claude.ai) のクライアントの ID と secret を、claude.ai の組織のオーナーに渡す"
  log_info " 4. Google Workspace の管理者に、管理コンソールの「API の制御」で、コネクタ用 (${clients}) と媒体連携用のクライアントを信頼済みにしてもらう"
  log_info " 5. 媒体アプリ (Google 広告の開発者トークン・Meta App・Yahoo の API) を、媒体アプリの手順書のとおりに用意する (審査に日数がかかります)。Meta App の「App Secret を要する」を有効にし、GTM のコンテナの「公開」の権限は、ADgrams の案件で責任者の人だけにする"
  log_info "secret は渡す人にだけ渡し、チャットやチケットに残さないでください。"
}

# finish_check: 本番で外れていてはいけない入力値を、注意として出す (止めない)
finish_check() {
  local tfvars="${WORK_DIR}/terraform.tfvars.json" note
  local -a notes=()
  [ "$(jq -r '.audit_bucket_locked == true' "${tfvars}")" = true ] ||
    notes+=("監査ログのバケットをロックしていません。本番なら、保持の日数 (audit_retention_days。既定 400 日) を決めてから、audit_bucket_locked を true にしてください (ロックは戻せません)。")
  [ "$(jq -r '(.alert_notification_channels // []) | length > 0' "${tfvars}")" = true ] ||
    notes+=("アラートの通知先がありません。Cloud Monitoring で通知チャネルを作り、alert_notification_channels に入れてください (projects/<p>/notificationChannels/<id> の形)。")
  [ "$(jq -r '(.kms_protection_level // "HSM") == "HSM"' "${tfvars}")" = true ] ||
    notes+=("kms_protection_level が HSM ではありません。テストの環境のときだけにしてください (後から変えられません)。")
  [ "$(jq -r '.restrict_mcp_egress == false or .restrict_api_egress == false' "${tfvars}")" = false ] ||
    notes+=("restrict_mcp_egress・restrict_api_egress が false です。障害の切り分けが終わったら true に戻してください (false では、持ち出されたトークンの宛先を止めません)。")
  [ "$(jq -r '.binary_authorization_policy == null' "${tfvars}")" = true ] ||
    notes+=("binary_authorization_policy が入っています。いまの版では使わないので、外してください。")
  [ "$(jq -r '(.app_domain // "") != "" and ((.mcp_allowed_source_ranges // []) | length == 0 or any(.[]; endswith("/0")))' "${tfvars}")" = false ] ||
    notes+=("独自ドメインの形なのに、MCP に届いてよい送り元 (mcp_allowed_source_ranges) を絞っていません。claude.ai の出口と、会社の固定の IP に絞ってください。")
  [ "${#notes[@]}" -gt 0 ] || return 0
  log_info ""
  log_info "本番の点検で、${#notes[@]} つの注意があります。入力値の直し方は、手順書の「困ったとき → 入力値を直す」にあります。"
  for note in "${notes[@]}"; do log_warn "${note}"; done
}

# finish_revoke_impersonation <member> <SA のメール>...: 終えた後に、実行した人のなりすましの権限を外す (次の install・update がまた付ける)
finish_revoke_impersonation() {
  local member="$1" email error failed=0
  shift
  for email in "$@"; do
    if ! error="$(run_gcloud iam service-accounts remove-iam-policy-binding "${email}" \
      --member="${member}" --role=roles/iam.serviceAccountTokenCreator --condition=None --quiet --format=none 2>&1 >/dev/null)"; then
      # install は updater を付けないので、前の update が外し終えていれば binding は無い
      [[ "${error}" != *"Policy binding with the specified "*" not found"* ]] || continue
      log_warn "${email} になりすます権限を、${member} から外せませんでした (${error##*$'\n'})。次のコマンドで外してください: gcloud iam service-accounts remove-iam-policy-binding ${email} --member=${member} --role=roles/iam.serviceAccountTokenCreator --condition=None --project=${PROJECT_ID}"
      failed=1
    fi
  done
  [ "${failed}" -eq 1 ] || log_info "${member} から、ADgrams のサービスアカウントになりすます権限を外しました (次に install・update を実行すると、また付きます)。"
}

# finish_other_impersonators <実行した人の member> <SA のメール>...: 外すのは実行した人の分だけなので、前の版の実行や途中で止まった実行が残した分を知らせる
finish_other_impersonators() {
  local member="$1" email others
  shift
  for email in "$@"; do
    if ! others="$(run_gcloud iam service-accounts get-iam-policy "${email}" --format=json 2>/dev/null |
      jq -r --arg me "${member}" '[.bindings[]? | select(.role == "roles/iam.serviceAccountTokenCreator") | .members[]? | select(. != $me)] | unique | join(", ")')"; then
      log_warn "${email%%@*} になりすませる人を読めませんでした。次のコマンドで確かめてください: gcloud iam service-accounts get-iam-policy ${email} --project=${PROJECT_ID}"
      continue
    fi
    [ -z "${others}" ] ||
      log_warn "ほかにも、${email%%@*} になりすませる人・サービスアカウントがあります: ${others}。要らなければ、次のコマンドで外してください: gcloud iam service-accounts remove-iam-policy-binding ${email} --member=<外す人> --role=roles/iam.serviceAccountTokenCreator --condition=None --project=${PROJECT_ID}"
  done
}
