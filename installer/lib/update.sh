# shellcheck shell=bash

_update_updater() {
  printf 'adgrams-updater@%s.iam.gserviceaccount.com\n' "${PROJECT_ID:?}"
}

# _update_report <版> <region> <替えるはずのイメージ>...: 前の実行で一部だけ替わっていることもあるので、この実行の進み具合ではなく Cloud Run の答えで出す
_update_report() {
  local version="$1" region="$2" i service state fresh=0
  shift 2
  local -a refs=("$@") lines=()
  for i in "${!ADGRAMS_IMAGES[@]}"; do
    service="adgrams-${ADGRAMS_IMAGES[i]}"
    # 新しいリビジョンが動かないと、指定は新しくても、Cloud Run は前のリビジョンに流し続ける
    if ! state="$(run_gcloud run services describe "${service}" --region="${region}" --format=json 2>/dev/null | jq -r --arg want "${refs[i]}" '
      (.spec.template.spec.containers[0].image // "") as $image
      | if $image == "" then "unknown\t"
        elif $image != $want then "other\t\($image)"
        elif (.status.latestCreatedRevisionName // "") != (.status.latestReadyRevisionName // "") then "pending\t\(.status.latestReadyRevisionName // "なし")"
        else "new\t" end')" || [ -z "${state}" ]; then
      state=$'unknown\t'
    fi
    case "${state%%$'\t'*}" in
      new)
        fresh=$((fresh + 1))
        lines+=("  ${service}: 新しい版 (${version})")
        ;;
      pending) lines+=("  ${service}: 新しい版 (${version}) の指定ですが、新しいリビジョンが動いていません (動いているのは ${state#*$'\t'})") ;;
      other) lines+=("  ${service}: 別の版 (${state#*$'\t'})") ;;
      *) lines+=("  ${service}: 読めませんでした") ;;
    esac
  done
  if [ "${fresh}" -eq "${#ADGRAMS_IMAGES[@]}" ]; then
    log_info "Cloud Run では、3 つとも ${version} になっています:"
  elif [ "${fresh}" -gt 0 ]; then
    log_warn "サービスの版がそろっていません。いまの Cloud Run のサービス:"
  else
    log_info "いまの Cloud Run のサービス:"
  fi
  printf '%s\n' "${lines[@]}" >&2
}

# 3 つの digest をすべて確かめてから替え始める。途中で止まると版の組がずれるため
_update_swap_services() {
  local version="$1" region="$2" updater i name ref
  updater="$(_update_updater)"
  local -a refs=()
  for name in "${ADGRAMS_IMAGES[@]}"; do
    ref="$(jq -r --arg n "${name}" '.images[$n] // empty' "${WORK_DIR}/images.json" 2>/dev/null)" || ref=""
    [[ "${ref}" =~ ^${region}-docker\.pkg\.dev/${PROJECT_ID}/adgrams/${name}@sha256:[0-9a-f]{64}$ ]] ||
      die "images.json の ${name} が、先方のレジストリの digest の指定ではありません (${ref:-なし})。何も替えずに止まります。"
    refs+=("${ref}")
  done

  log_info "adgrams-updater として、3 つのサービスを ${version} に替えます。"
  for i in "${!ADGRAMS_IMAGES[@]}"; do
    name="${ADGRAMS_IMAGES[i]}"
    if ! run_gcloud run services update "adgrams-${name}" --image="${refs[i]}" --region="${region}" \
      --impersonate-service-account="${updater}"; then
      log_warn "adgrams-${name} を ${version} に替えられませんでした。"
      _update_report "${version}" "${region}" "${refs[@]}"
      die "上のエラーを確かめてから、同じ版で ~/bin/adgrams update --project=${PROJECT_ID} --version=${version} をもう一度実行してください。複製したイメージと差分の無い apply は飛ばし、3 つのサービスを ${version} にそろえ直します。"
    fi
  done
  log_info "3 つのサービスを ${version} にそろえました。"
}

update_run() {
  local tfvars="${WORK_DIR}/terraform.tfvars.json" version region member updater legacy
  [ -n "${PROJECT_ID:-}" ] || die "プロジェクトが決まっていません。--project=<プロジェクト ID> を付けて実行してください。"
  # 更新は、導入した人とは別の人が、手元のファイルの無い Cloud Shell で行うこともあるので、保存した入力値だけを使う
  inputs_load ||
    die "保存した入力値 (gs://${PROJECT_ID}-adgrams-inputs/terraform.tfvars.json) がありません。先に adgrams install で建ててください。"
  # update は事前チェックを流さず、Terraform は知らない変数 (domain) を警告だけで通すので、止めないと既定の形の plan になる
  legacy="$(inputs_legacy_domain_problem "${tfvars}")"
  if [ -n "${legacy}" ]; then
    printf ' - %s\n' "${legacy}" >&2
    die "入力値の形が違います。直してから、もう一度実行してください。"
  fi
  release_check
  version="$(release_version)"
  region="$(jq -r '.region // empty' "${tfvars}")"
  [ -n "${region}" ] || die "入力値の region を読めません (${tfvars})。"
  log_info "プロジェクト ${PROJECT_ID} の ADgrams を ${version} に更新します。"
  version_check_update "${version}"

  updater="$(_update_updater)"
  # 導入した人とは別の人も更新できるように、実行する人が apply (deployer) と差し替え (updater) のためになりすませるようにする
  member="$(base_runner_member)"
  base_grant_token_creator "${member}" "$(tf_deployer)" "${updater}"

  images_run
  deploy_run
  wait_impersonation "${updater}"
  _update_swap_services "${version}" "${region}"
  deployed_release_save
  smoke_run
  finish_revoke_impersonation "${member}" "$(tf_deployer)" "${updater}"
  log_info ""
  log_info "${version} への更新が終わりました。"
  finish_check
  finish_other_impersonators "${member}" "$(tf_deployer)" "${updater}"
}
