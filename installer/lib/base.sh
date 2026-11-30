# shellcheck shell=bash

ADGRAMS_BASE_APIS=(
  serviceusage.googleapis.com
  cloudresourcemanager.googleapis.com
  iam.googleapis.com
  iamcredentials.googleapis.com
  storage.googleapis.com
  artifactregistry.googleapis.com
)

# 無ければ作り、あれば (自分のプロジェクトのものだけ) 使う。どちらでも、設定を毎回入れ直して、途中で止まった実行を直す
_base_bucket() {
  local bucket="$1" region="$2"
  if ! bucket_belongs_to_project "${bucket}"; then
    log_info "バケット gs://${bucket} を作ります。"
    run_gcloud storage buckets create "gs://${bucket}" --location="${region}" \
      --uniform-bucket-level-access --public-access-prevention ||
      die "バケット gs://${bucket} を作れません。"
  fi
  run_gcloud storage buckets update "gs://${bucket}" \
    --uniform-bucket-level-access --public-access-prevention --versioning ||
    die "バケット gs://${bucket} の設定を直せません。"
}

_base_service_account() {
  local name="$1" display="$2" email="${1}@${PROJECT_ID}.iam.gserviceaccount.com"
  if run_gcloud iam service-accounts describe "${email}" >/dev/null 2>&1; then
    return 0
  fi
  log_info "サービスアカウント ${email} を作ります。"
  run_gcloud iam service-accounts create "${name}" --display-name="${display}" ||
    die "サービスアカウント ${name} を作れません。"
}

_base_grant_project() {
  local email="$1" role="$2"
  grant_with_retry run_gcloud projects add-iam-policy-binding "${PROJECT_ID}" \
    --member="serviceAccount:${email}" --role="${role}" --condition=None --quiet --format=none
}

base_runner_member() {
  local account
  account="$(gcloud config get-value account 2>/dev/null)" || account=""
  [ -n "${account}" ] || die "gcloud にログインしていません。gcloud auth login でログインしてから、もう一度実行してください。"
  case "${account}" in
    *.gserviceaccount.com) printf 'serviceAccount:%s\n' "${account}" ;;
    *) printf 'user:%s\n' "${account}" ;;
  esac
}

# base_grant_token_creator <member> <SA のメール>...: その人が、SA になりすませるようにする
base_grant_token_creator() {
  local member="$1" email
  shift
  for email in "$@"; do
    grant_with_retry run_gcloud iam service-accounts add-iam-policy-binding "${email}" \
      --member="${member}" --role=roles/iam.serviceAccountTokenCreator --condition=None --quiet --format=none
  done
}

base_run() {
  local tfvars="${WORK_DIR}/terraform.tfvars.json" region member deployer updater
  region="$(jq -r '.region // empty' "${tfvars}" 2>/dev/null)" || region=""
  [ -n "${region}" ] || die "入力値の region を読めません (${tfvars})。"
  member="$(base_runner_member)"
  deployer="adgrams-deployer@${PROJECT_ID}.iam.gserviceaccount.com"
  updater="adgrams-updater@${PROJECT_ID}.iam.gserviceaccount.com"

  log_info "API を有効にします。"
  run_gcloud services enable "${ADGRAMS_BASE_APIS[@]}" || die "API を有効にできません。"

  _base_bucket "${PROJECT_ID}-adgrams-tfstate" "${region}"
  _base_bucket "${PROJECT_ID}-adgrams-inputs" "${region}"

  _base_service_account adgrams-deployer "ADgrams の構築 (Terraform)"
  _base_service_account adgrams-updater "ADgrams の更新 (Cloud Run のイメージの差し替え)"
  # 要確認: Terraform が作るものが決まったら、roles/owner から絞る
  _base_grant_project "${deployer}" roles/owner
  _base_grant_project "${updater}" roles/run.developer
  base_grant_token_creator "${member}" "${deployer}"
}
