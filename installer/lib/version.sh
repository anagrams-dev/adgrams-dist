# shellcheck shell=bash

# semver 2.0 に v を付けた形 (先頭の 0・空の識別子・build metadata は無い)。release.yml と release/build-bundle.sh も同じ式で確かめる (test/version.bats が突き合わせる)
ADGRAMS_VERSION_RE='^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(-(0|[1-9][0-9]*|[0-9]*[A-Za-z-][0-9A-Za-z-]*)(\.(0|[1-9][0-9]*|[0-9]*[A-Za-z-][0-9A-Za-z-]*))*)?$'

version_is_valid() { _inputs_match "$1" "${ADGRAMS_VERSION_RE}"; }

_version_cmp_text() {
  if [ "$1" = "$2" ]; then
    echo 0
  elif (
    LC_ALL=C
    [[ "$1" < "$2" ]]
  ); then
    echo -1
  else
    echo 1
  fi
}

# 先頭の 0 は形で断ってあるので、桁の数で比べてから文字で比べる (bash の数は桁あふれする)
_version_cmp_number() {
  if [ "${#1}" -lt "${#2}" ]; then
    echo -1
  elif [ "${#1}" -gt "${#2}" ]; then
    echo 1
  else
    _version_cmp_text "$1" "$2"
  fi
}

# semver の 11.4: 数字だけの識別子は数で比べ、英字を含むものより古い。英字を含むものは ASCII の順
_version_cmp_identifier() {
  local a_number=0 b_number=0
  if _inputs_match "$1" '^[0-9]+$'; then a_number=1; fi
  if _inputs_match "$2" '^[0-9]+$'; then b_number=1; fi
  if [ "${a_number}${b_number}" = 11 ]; then
    _version_cmp_number "$1" "$2"
  elif [ "${a_number}" -eq 1 ]; then
    echo -1
  elif [ "${b_number}" -eq 1 ]; then
    echo 1
  else
    _version_cmp_text "$1" "$2"
  fi
}

# version_compare <版 a> <版 b>: a が b より古ければ -1、同じなら 0、新しければ 1 を出す (semver の順)。版の形でなければ止まる
version_compare() {
  local a="$1" b="$2" i result
  local -a core_a core_b pre_a=() pre_b=()
  version_is_valid "${a}" || die "版の形 (v1.2.3) ではありません: ${a:-空}"
  version_is_valid "${b}" || die "版の形 (v1.2.3) ではありません: ${b:-空}"
  a="${a#v}" b="${b#v}"
  IFS=. read -r -a core_a <<<"${a%%-*}"
  IFS=. read -r -a core_b <<<"${b%%-*}"
  if [[ "${a}" == *-* ]]; then IFS=. read -r -a pre_a <<<"${a#*-}"; fi
  if [[ "${b}" == *-* ]]; then IFS=. read -r -a pre_b <<<"${b#*-}"; fi
  for i in 0 1 2; do
    result="$(_version_cmp_number "${core_a[i]}" "${core_b[i]}")"
    if [ "${result}" != 0 ]; then
      echo "${result}"
      return 0
    fi
  done
  # 同じ番号なら、プレリリースの印の無いほうが新しい
  if [ "${#pre_a[@]}" -eq 0 ] || [ "${#pre_b[@]}" -eq 0 ]; then
    _version_cmp_number "${#pre_b[@]}" "${#pre_a[@]}"
    return 0
  fi
  for ((i = 0; i < ${#pre_a[@]} && i < ${#pre_b[@]}; i++)); do
    result="$(_version_cmp_identifier "${pre_a[i]}" "${pre_b[i]}")"
    if [ "${result}" != 0 ]; then
      echo "${result}"
      return 0
    fi
  done
  _version_cmp_number "${#pre_a[@]}" "${#pre_b[@]}"
}

release_version() {
  jq -r '.version' "${BUNDLE_DIR:?}/release.json"
}

_deployed_url() {
  printf 'gs://%s/deployed-release.json\n' "$(_inputs_bucket)"
}

# 入れた版の記録を ${WORK_DIR}/deployed-release.json に読む。記録がまだ無いときだけ 1 を返し、読めない・版の形でないときは止まる
deployed_release_read() {
  local file="${WORK_DIR:?}/deployed-release.json" version
  rm -f "${file}"
  _inputs_object_read deployed-release.json 入れた版の記録 "${file}" || return 1
  version="$(jq -r '.version? // empty' "${INPUTS_OBJECT_FILE}" 2>/dev/null)" || version=""
  if ! version_is_valid "${version}"; then
    rm -f "${INPUTS_OBJECT_FILE}"
    die "入れた版の記録 ($(_deployed_url)) の版 (${version:-なし}) を読めません。止まります。"
  fi
  # 呼ぶ側の if や || の中では errexit が効かないので、置けなかったことを記録が無いことにしない
  mv "${INPUTS_OBJECT_FILE}" "${file}" || die "入れた版の記録を ${file} に置けません。"
}

# apply か 3 つのサービスの差し替えが通った後に呼ぶ。次の install・update が、黙って版を替えないため
deployed_release_save() {
  local version
  version="$(release_version)"
  bucket_belongs_to_project "$(_inputs_bucket)" || die "入力値のバケット gs://$(_inputs_bucket) がありません。"
  run_gcloud storage cp "${BUNDLE_DIR}/release.json" "$(_deployed_url)" ||
    die "入れた版 (${version}) を $(_deployed_url) に記録できません。上のエラーを直してから、同じコマンドをもう一度実行してください。"
  log_info "入れた版 (${version}) を $(_deployed_url) に記録しました。"
}

# 記録が無いときに、すでに動いているサービスがこの配布物のものかを見る。Cloud Run の API が無効ならサービスは無い (describe は API を有効にするかを聞いてくることがある)
_version_check_existing_services() {
  local bundle="$1" region enabled name want json image error_file
  region="$(jq -r '.region // empty' "${WORK_DIR}/terraform.tfvars.json")"
  [ -n "${region}" ] || die "入力値の region を読めません。"
  enabled="$(run_gcloud services list --enabled --filter=config.name=run.googleapis.com --format='value(config.name)')" ||
    die "Cloud Run の API が有効かを確かめられません。上のエラーを確かめてから、もう一度実行してください。"
  grep -qx run.googleapis.com <<<"${enabled}" || return 0
  error_file="$(mktemp)"
  for name in "${ADGRAMS_IMAGES[@]}"; do
    want="${region}-docker.pkg.dev/${PROJECT_ID}/adgrams/${name}@$(jq -r --arg n "${name}" '.images[$n]' "${BUNDLE_DIR}/release.json")"
    if ! json="$(run_gcloud run services describe "adgrams-${name}" --region="${region}" --format=json 2>"${error_file}")"; then
      if grep -qF "Cannot find service [adgrams-${name}]" "${error_file}"; then continue; fi
      log_warn "$(cat "${error_file}")"
      rm -f "${error_file}"
      die "Cloud Run のサービス adgrams-${name} があるかを確かめられません。止まります。"
    fi
    image="$(jq -r '.spec.template.spec.containers[0].image // empty' <<<"${json}" 2>/dev/null)" || image=""
    if [ "${image}" != "${want}" ]; then
      rm -f "${error_file}"
      die "入れた版の記録 ($(_deployed_url)) が無いのに、adgrams-${name} が、この配布物 (${bundle}) とは別のイメージ (${image:-不明}) で動いています。install はサービスのイメージを替えないので、版がずれます。~/bin/adgrams update --project=${PROJECT_ID} --version=${bundle} を実行し、版を打って ${bundle} にそろえてください。"
    fi
  done
  rm -f "${error_file}"
}

# install の apply は Cloud Run のイメージを替えない (ignore_changes) ので、入れた版と同じ版の配布物でだけ進める。版を替えるのは update
version_check_install() {
  local bundle deployed order
  release_check
  bundle="$(release_version)"
  if ! deployed_release_read; then
    _version_check_existing_services "${bundle}"
    return 0
  fi
  deployed="$(jq -r '.version' "${WORK_DIR}/deployed-release.json")"
  order="$(version_compare "${bundle}" "${deployed}")" || die "版を比べられません。"
  case "${order}" in
    0) ;;
    1) die "この配布物の版 (${bundle}) は、プロジェクト ${PROJECT_ID} に入れた版 (${deployed}) より新しいので、install しません。install はサービスのイメージを替えないので、Terraform とイメージの版がずれます。${bundle} に上げるときは、~/bin/adgrams update --project=${PROJECT_ID} --version=${bundle} を実行してください。" ;;
    *) die "この配布物の版 (${bundle}) は、プロジェクト ${PROJECT_ID} に入れた版 (${deployed}) より古いので、install しません。最後に install・update した版で実行してください (~/bin/adgrams install --project=${PROJECT_ID} --version=${deployed})。前の版に戻すときは、~/bin/adgrams update --project=${PROJECT_ID} --version=${bundle} を実行します。" ;;
  esac
}

# _version_confirm <版> <何をするか>: 端末で、替える先の版をそのまま打ってもらう。端末でない・入力が終わった・違うときは止まる
_version_confirm() {
  local bundle="$1" what="$2" answer
  stdin_is_terminal ||
    die "${what} update は、入力をパイプやファイルから渡さずに、端末で実行してください (替える先の版を打って確かめるため)。何も替えていません。"
  printf '%sなら、替える先の版 (%s) をそのまま打ってください: ' "${what}" "${bundle}" >&2
  IFS= read -r answer || die "入力が終わりました。何も替えません。"
  [ "${answer}" = "${bundle}" ] || die "打った版 (${answer}) が ${bundle} と違うので、何も替えません。"
}

# 前の版に戻す update と、記録が無く今の版が分からない update は、替える先の版を打ってもらってから進める (古い配布物のフォルダを取り違えて、黙って戻さないため)
version_check_update() {
  local bundle="$1" deployed order
  if ! deployed_release_read; then
    log_warn "プロジェクト ${PROJECT_ID} に入れた版の記録 ($(_deployed_url)) がありません。いま動いている版が分からないので、前の版に戻すことにもなりえます。"
    _version_confirm "${bundle}" "記録の無いプロジェクトをこの版にそろえる"
    return 0
  fi
  deployed="$(jq -r '.version' "${WORK_DIR}/deployed-release.json")"
  order="$(version_compare "${bundle}" "${deployed}")" || die "版を比べられません。"
  case "${order}" in
    1) log_info "いま入っている版は ${deployed} です。" ;;
    0) log_info "いま入っている版と同じ ${bundle} で、もう一度そろえます。" ;;
    *)
      log_warn "いま入っている版は ${deployed} です。この配布物の ${bundle} は、それより古い版です (前の版に戻します)。"
      _version_confirm "${bundle}" "前の版に戻す"
      ;;
  esac
}
