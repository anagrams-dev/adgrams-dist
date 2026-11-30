# shellcheck shell=bash

_tf_dir() {
  printf '%s\n' "${BUNDLE_DIR:?}/infrastructure/terraform"
}

# init は backend (プロジェクトの tfstate のバケット) を TF_DATA_DIR に覚えるので、同じ Cloud Shell で別のプロジェクトを扱っても混ざらないように分ける
tf_data_dir() {
  printf '%s\n' "${WORK_DIR:?}/tfdata/${PROJECT_ID:?}"
}

_tf_bin_dir() {
  printf '%s\n' "${WORK_DIR:?}/bin/terraform-${TERRAFORM_VERSION}"
}

tf_deployer() {
  printf 'adgrams-deployer@%s.iam.gserviceaccount.com\n' "${PROJECT_ID:?}"
}

_tf_bin() {
  printf '%s\n' "$(_tf_bin_dir)/terraform"
}

tf_install() {
  install_verified_tool Terraform terraform "${TERRAFORM_VERSION}" "${TERRAFORM_URL}" "${TERRAFORM_SHA256}" terraform
}

# -chdir の先にあると、Terraform が黙って読み、入力値のバケットの値を上書きする
_tf_refuse_local_inputs() {
  local file
  local -a found=()
  for file in "$(_tf_dir)"/terraform.tfvars "$(_tf_dir)"/terraform.tfvars.json "$(_tf_dir)"/*.auto.tfvars "$(_tf_dir)"/*.auto.tfvars.json; do
    if [ -e "${file}" ]; then found+=("${file}"); fi
  done
  if [ "${#found[@]}" -gt 0 ]; then
    die "Terraform のフォルダに、Terraform が自動で読む入力値のファイルがあります: ${found[*]}。入力値は入力値のバケットの terraform.tfvars.json だけを使うので、このファイルを消すか、フォルダの外に移してから、もう一度実行してください。"
  fi
}

# PATH の terraform (Cloud Shell のものなど) は、版も中身も確かめていないので使わない
tf() {
  local bin
  bin="$(_tf_bin)"
  [ -x "${bin}" ] && [ -s "${bin}" ] || die "確かめた Terraform がありません (${bin})。tf_install が先に要ります。"
  _tf_refuse_local_inputs
  TF_DATA_DIR="$(tf_data_dir)" \
    GOOGLE_IMPERSONATE_SERVICE_ACCOUNT="$(tf_deployer)" \
    "${bin}" -chdir="$(_tf_dir)" "$@"
}

tf_wait_impersonation() {
  local deployer
  deployer="$(tf_deployer)"
  wait_impersonation "${deployer}" \
    run_gcloud storage ls "gs://${PROJECT_ID}-adgrams-tfstate" --impersonate-service-account="${deployer}"
}

# state はいつもバケットにあり、backend の設定は PROJECT_ID だけで決まるので、前の設定は移さずに捨てる (-migrate-state は前のプロジェクトの state を写してしまう)
tf_init() {
  tf_install
  tf_wait_impersonation
  tf init -input=false -reconfigure \
    -backend-config="bucket=${PROJECT_ID}-adgrams-tfstate" \
    -backend-config="prefix=adgrams" \
    -backend-config="impersonate_service_account=$(tf_deployer)"
}
