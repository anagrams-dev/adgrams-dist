# shellcheck shell=bash

# データを日本の中に置く。大阪で、使う機能 (FQDN ルール・HSM の鍵など) がすべて使えるかは要確認
ADGRAMS_SUPPORTED_REGIONS=(asia-northeast1 asia-northeast2)

# ADgrams が CMEK を付けずに作るもの。Firestore は firestore_cmek で選べる
_PRECHECK_NON_CMEK_SERVICES=(storage.googleapis.com logging.googleapis.com artifactregistry.googleapis.com run.googleapis.com)

_precheck_problem() {
  PRECHECK_PROBLEMS+=("$1")
}

_precheck_join() {
  jq -rn '$ARGS.positional | join("・")' --args "$@"
}

_precheck_inputs() {
  local tfvars="$1" project line
  while IFS= read -r line; do
    _precheck_problem "${line}"
  done < <(inputs_problems "${tfvars}")
  project="$(jq -r '.project_id? // empty' "${tfvars}")"
  if [ "${project}" != "${PROJECT_ID}" ]; then
    _precheck_problem "入力値の project_id (${project}) が、いまのプロジェクト (${PROJECT_ID}) と違います。"
  fi
}

_precheck_region() {
  local region="$1" supported
  # 無いときは、入力値の形の検査が出す
  [ -n "${region}" ] || return 0
  for supported in "${ADGRAMS_SUPPORTED_REGIONS[@]}"; do
    [ "${region}" != "${supported}" ] || return 0
  done
  _precheck_problem "region の ${region} には建てられません。${ADGRAMS_SUPPORTED_REGIONS[*]} のどれかにしてください。"
}

_precheck_billing() {
  local enabled
  if ! enabled="$(run_gcloud billing projects describe "${PROJECT_ID}" --format='value(billingEnabled)' 2>/dev/null)"; then
    _precheck_problem "プロジェクト ${PROJECT_ID} の課金の状態を確かめられませんでした。プロジェクト ID と、あなたの権限を確かめてください。"
  elif [ "${enabled}" != "True" ]; then
    _precheck_problem "プロジェクト ${PROJECT_ID} の課金が有効ではありません。請求先アカウントをつないでください (gcloud billing projects link ${PROJECT_ID} --billing-account=<請求先アカウントの ID>)。"
  fi
}

# install が使う権限。testIamPermissions は、グループ・フォルダ・組織からの付与と gcloud のなりすましも数える
# バケットの読み書きは確かめない。owner にはバケットの既定の IAM (projectOwner) が許すもので、プロジェクトの testIamPermissions には出ない
PRECHECK_PERMISSIONS=(
  resourcemanager.projects.get
  resourcemanager.projects.setIamPolicy
  serviceusage.services.enable
  iam.serviceAccounts.create
  iam.serviceAccounts.setIamPolicy
  resourcemanager.projects.getIamPolicy
  iam.serviceAccounts.get
  iam.serviceAccounts.getIamPolicy
  storage.buckets.create
  artifactregistry.repositories.uploadArtifacts
  artifactregistry.repositories.downloadArtifacts
  artifactregistry.repositories.getIamPolicy
  artifactregistry.repositories.setIamPolicy
)

_precheck_permission_use() {
  case "$1" in
    resourcemanager.projects.get) echo "プロジェクトを読む" ;;
    resourcemanager.projects.setIamPolicy) echo "adgrams-deployer などに権限を付ける" ;;
    serviceusage.services.enable) echo "API を有効にする" ;;
    iam.serviceAccounts.create) echo "adgrams-deployer と adgrams-updater を作る" ;;
    iam.serviceAccounts.setIamPolicy) echo "adgrams-deployer になりすませるようにする" ;;
    storage.buckets.create) echo "tfstate と入力値のバケットを作る" ;;
    resourcemanager.projects.getIamPolicy) echo "プロジェクトの権限を読んでから足す" ;;
    iam.serviceAccounts.get) echo "adgrams-deployer と adgrams-updater があるかを見る" ;;
    iam.serviceAccounts.getIamPolicy) echo "adgrams-deployer の権限を読んでから足す" ;;
    artifactregistry.repositories.uploadArtifacts) echo "署名を確かめたイメージを、このプロジェクトのレジストリに複製する" ;;
    artifactregistry.repositories.downloadArtifacts) echo "複製の前に、このプロジェクトのレジストリにあるものを確かめる" ;;
    artifactregistry.repositories.getIamPolicy) echo "レジストリの権限を読んでから足す" ;;
    artifactregistry.repositories.setIamPolicy) echo "adgrams-updater に、レジストリへの書き込みを付ける" ;;
    *) echo "install に要る" ;;
  esac
}

_precheck_permissions() {
  local account token body code answer missing permission
  account="$(gcloud config get-value account 2>/dev/null)" || account=""
  if [ -z "${account}" ]; then
    _precheck_problem "gcloud にログインしていません。gcloud auth login でログインしてから、もう一度実行してください。"
    return 0
  fi
  if ! token="$(gcloud auth print-access-token 2>/dev/null)" || [ -z "${token}" ]; then
    _precheck_problem "gcloud のアクセストークンを取れません。gcloud auth login でログインし直してください。"
    return 0
  fi
  body="$(jq -nc '{permissions: $ARGS.positional}' --args "${PRECHECK_PERMISSIONS[@]}")"
  answer="$(mktemp)"
  # トークンを引数に置くと ps で見えるので、頭は標準入力から渡す
  code="$(printf 'Authorization: Bearer %s\n' "${token}" | curl -sS -o "${answer}" -w '%{http_code}' -H @- \
    -H 'Content-Type: application/json' --data "${body}" \
    "https://cloudresourcemanager.googleapis.com/v3/projects/${PROJECT_ID}:testIamPermissions" 2>/dev/null)" || code=""
  if [ "${code}" != 200 ]; then
    rm -f "${answer}"
    _precheck_problem "${account} の、プロジェクト ${PROJECT_ID} での権限を確かめられませんでした (HTTP ${code:-なし})。"
    return 0
  fi
  # 空の答えや JSON の object でない答えを通さない (jq は入力が空でも 0 で終わるので、input で読む)
  if ! missing="$(jq -rn 'input | if type != "object" then error("not an object") else ($ARGS.positional - (.permissions // [])) | .[] end' --args "${PRECHECK_PERMISSIONS[@]}" <"${answer}" 2>/dev/null)"; then
    rm -f "${answer}"
    _precheck_problem "${account} の、プロジェクト ${PROJECT_ID} での権限を確かめられませんでした (答えが JSON ではありません)。"
    return 0
  fi
  rm -f "${answer}"
  while IFS= read -r permission; do
    [ -n "${permission}" ] || continue
    _precheck_problem "${account} に、${permission} の権限がありません ($(_precheck_permission_use "${permission}")のに要る)。プロジェクトで roles/owner を付けてください。"
  done <<<"${missing}"
}

# 読めたものを PRECHECK_POLICY に入れる。読めないものは止めずに PRECHECK_UNREADABLE に足し、最後に数を出す
_precheck_policy() {
  # 要確認: 組織ポリシーの効いたプロジェクトで、--effective の出力の形 (spec.rules) を確かめる
  if ! PRECHECK_POLICY="$(run_gcloud org-policies describe "$1" --effective --format=json 2>/dev/null)"; then
    PRECHECK_UNREADABLE+=("$1")
    log_warn "組織ポリシー $1 を読めませんでした。"
    return 1
  fi
  [ -n "${PRECHECK_POLICY}" ] || PRECHECK_POLICY='{}'
}

_precheck_enforced() {
  jq -e 'any(.spec.rules[]? | select(has("condition") | not); .enforce == true)' <<<"$1" >/dev/null
}

# allow・deny・unknown (知らない値のグループ) を出す。条件付きのルール (タグ) は、このプロジェクトに効くかが分からないので見ない
_precheck_verdict() {
  local policy="$1"
  shift
  jq -r '
    def strip: sub("^is:"; "");
    [.spec.rules[]? | select(has("condition") | not)] as $rules
    | [$rules[].values.allowedValues[]? | strip] as $allowed
    | [$rules[].values.deniedValues[]? | strip] as $denied
    | $ARGS.positional as $want
    | if any($rules[]; .denyAll == true) then "deny"
      elif ($want - ($want - $denied)) != [] then "deny"
      elif any($rules[]; .allowAll == true) then "allow"
      elif $allowed == [] then "allow"
      elif ($want - ($want - $allowed)) != [] then "allow"
      elif any($allowed[]; startswith("in:")) then "unknown"
      else "deny" end' --args "$@" <<<"${policy}"
}

_precheck_org_policies() {
  local tfvars="$1" location value binary_authorization verdict app_domain public_ingress=all
  local -a missing locations services

  # ドメインを読めない・空のときは、既定の形として見る (ALB の形のときだけ足す確かめを飛ばし、ingress は all を求める)
  app_domain="$(jq -r '.app_domain // empty' "${tfvars}")"
  if [ -n "${app_domain}" ]; then public_ingress=internal-and-cloud-load-balancing; fi

  # 新しいプロジェクトでは無効で、組織ポリシーを読めない。有効にできなくても、読めたものは使う
  if ! run_gcloud services enable orgpolicy.googleapis.com >/dev/null 2>&1; then
    log_warn "組織ポリシーを読むための orgpolicy.googleapis.com を有効にできませんでした。"
  fi

  if _precheck_policy run.managed.requireInvokerIam && _precheck_enforced "${PRECHECK_POLICY}"; then
    _precheck_problem "組織ポリシー run.managed.requireInvokerIam が効いています。ADgrams は Cloud Run の呼び出しの IAM を外す (invoker_iam_disabled。既定の形では MCP を run.app で公開し、独自ドメインの形では LB の後ろに置く) ので、このプロジェクトに例外が要ります。"
  fi

  if _precheck_policy run.allowedIngress; then
    missing=()
    for value in internal "${public_ingress}"; do
      [ "$(_precheck_verdict "${PRECHECK_POLICY}" "${value}")" = allow ] || missing+=("${value}")
    done
    if [ "${#missing[@]}" -gt 0 ]; then
      if [ -n "${app_domain}" ]; then
        _precheck_problem "組織ポリシー run.allowedIngress で、Cloud Run の ingress の $(_precheck_join "${missing[@]}") が許されていません (API は internal、MCP と Frontend は internal-and-cloud-load-balancing を使う)。"
      elif [[ " ${missing[*]} " == *" all "* ]]; then
        _precheck_problem "組織ポリシー run.allowedIngress で、Cloud Run の ingress の $(_precheck_join "${missing[@]}") が許されていません (API は internal、MCP と Frontend は all を使う)。入力値に独自ドメイン (app_domain) を入れて、ALB の形で建ててください。"
      else
        _precheck_problem "組織ポリシー run.allowedIngress で、Cloud Run の ingress の $(_precheck_join "${missing[@]}") が許されていません (API は、どちらの形でも internal を使う)。"
      fi
    fi
  fi

  if _precheck_policy run.allowedVPCEgress && [ "$(_precheck_verdict "${PRECHECK_POLICY}" all-traffic)" != allow ]; then
    _precheck_problem "組織ポリシー run.allowedVPCEgress で、all-traffic が許されていません (MCP の外向きを、すべて VPC に通して絞るため)。"
  fi

  binary_authorization="$(jq -r '.binary_authorization_policy? // empty' "${tfvars}")"
  if _precheck_policy run.allowedBinaryAuthorizationPolicies; then
    if [ -z "${binary_authorization}" ]; then
      # 値を何も渡さないと、許す値の一覧があるときに deny になる (ポリシーを付けないサービスは建たない)
      verdict="$(_precheck_verdict "${PRECHECK_POLICY}")"
    else
      verdict="$(_precheck_verdict "${PRECHECK_POLICY}" "${binary_authorization}")"
    fi
    if [ "${verdict}" != allow ]; then
      _precheck_problem "組織ポリシー run.allowedBinaryAuthorizationPolicies で、Binary Authorization のポリシー (binary_authorization_policy: ${binary_authorization:-付けない}) が許されていません。例外を入れるか、許されたポリシーを入力値に足してください。"
    fi
  fi

  if _precheck_policy gcp.resourceLocations; then
    mapfile -t locations < <(jq -r '[.region // "asia-northeast1", .firestore_location // "asia-northeast1"] | unique[]' "${tfvars}")
    for location in "${locations[@]}"; do
      case "$(_precheck_verdict "${PRECHECK_POLICY}" "${location}" "in:${location}-locations")" in
        allow) ;;
        unknown)
          log_warn "組織ポリシー gcp.resourceLocations の値のグループ ($(jq -r '[.spec.rules[]?.values.allowedValues[]?] | join("・")' <<<"${PRECHECK_POLICY}")) に、${location} が入っているかを確かめられません。入っていなければ、例外が要ります。"
          ;;
        *) _precheck_problem "組織ポリシー gcp.resourceLocations で、${location} に置くことが許されていません (region・firestore_location)。" ;;
      esac
    done
  fi

  if _precheck_policy gcp.restrictNonCmekServices; then
    services=("${_PRECHECK_NON_CMEK_SERVICES[@]}")
    if [ "$(jq -r '.firestore_cmek // false' "${tfvars}")" != true ]; then services+=(firestore.googleapis.com); fi
    missing=()
    for value in "${services[@]}"; do
      [ "$(_precheck_verdict "${PRECHECK_POLICY}" "${value}")" != deny ] || missing+=("${value}")
    done
    if [ "${#missing[@]}" -gt 0 ]; then
      _precheck_problem "組織ポリシー gcp.restrictNonCmekServices で、$(_precheck_join "${missing[@]}") に CMEK が求められています。ADgrams はこれらを CMEK なしで作る (Firestore は firestore_cmek で選べる) ので、例外が要ります。"
    fi
  fi

  if [ -n "${app_domain}" ] && _precheck_policy compute.restrictLoadBalancerCreationForTypes &&
    [ "$(_precheck_verdict "${PRECHECK_POLICY}" GLOBAL_EXTERNAL_MANAGED_HTTP_HTTPS in:EXTERNAL)" != allow ]; then
    _precheck_problem "組織ポリシー compute.restrictLoadBalancerCreationForTypes で、グローバルの外部アプリケーション LB (GLOBAL_EXTERNAL_MANAGED_HTTP_HTTPS) が許されていません。"
  fi

  if _precheck_policy iam.allowedPolicyMemberDomains && [ "$(_precheck_verdict "${PRECHECK_POLICY}")" != allow ]; then
    log_warn "組織ポリシー iam.allowedPolicyMemberDomains (ドメイン制限付き共有) が効いています。iap_accessors の人とグループが、許されたドメインのものかを確かめてください。"
  fi
}

# 足りないものをすべて集めて並べる。1 つでもあれば 1 を返す。すべて通れば何も出さない
precheck_run() {
  local tfvars="${WORK_DIR}/terraform.tfvars.json" problem
  [ -f "${tfvars}" ] || die "入力値 (${tfvars}) がありません。先に入力値を入れてください。"
  jq -e 'type == "object"' "${tfvars}" >/dev/null 2>&1 || die "入力値 (${tfvars}) を、JSON のオブジェクトとして読めません。"
  [ -n "${PROJECT_ID:-}" ] || die "プロジェクトが決まっていません。"
  PRECHECK_PROBLEMS=()
  PRECHECK_UNREADABLE=()

  _precheck_inputs "${tfvars}"
  _precheck_region "$(jq -r '.region? // empty' "${tfvars}")"
  _precheck_billing
  _precheck_permissions
  _precheck_org_policies "${tfvars}"

  if [ "${#PRECHECK_PROBLEMS[@]}" -gt 0 ]; then
    log_info "事前チェックで、直すものが ${#PRECHECK_PROBLEMS[@]} つ見つかりました。直してから、もう一度実行してください。"
    for problem in "${PRECHECK_PROBLEMS[@]}"; do
      printf ' - %s\n' "${problem}" >&2
    done
  fi
  if [ "${#PRECHECK_UNREADABLE[@]}" -gt 0 ]; then
    log_warn "組織ポリシーのうち ${#PRECHECK_UNREADABLE[@]} つ ($(_precheck_join "${PRECHECK_UNREADABLE[@]}")) を読めませんでした。止めずに進めるので、docs/install/troubleshooting.md#組織ポリシー の表で、影響が無いかを確かめてください。"
  fi
  [ "${#PRECHECK_PROBLEMS[@]}" -eq 0 ]
}
