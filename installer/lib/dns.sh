# shellcheck shell=bash
# ドメインがあるとき: 証明書の DNS 認証は委任が見えてから通るので、ゾーンと Artifact Registry だけを先に作り、委任が見えるまで止まる
# ドメインが無いとき: ゾーンも NS の待ちも無いので、Artifact Registry だけを作って進む

_dns_normalize() {
  tr '[:upper:]' '[:lower:]' | sed 's/\.$//' | sed '/^$/d' | sort -u
}

# dns_delegated <domain> <期待する NS>...: 期待と同じ組なら 0、違うなら 1、問い合わせに失敗したら 2。いまの NS は DNS_CURRENT_NS に残す
dns_delegated() {
  local domain="$1" expected
  shift
  # 公開の DNS に聞く。Cloud Shell の resolver の古い答えで、足した委任を見落とさないため
  DNS_CURRENT_NS="$(dig @8.8.8.8 +short NS "adgrams.${domain}" 2>/dev/null)" || return 2
  expected="$(printf '%s\n' "$@" | _dns_normalize)"
  [ -n "${expected}" ] && [ "${expected}" = "$(printf '%s\n' "${DNS_CURRENT_NS}" | _dns_normalize)" ]
}

# release.json の digest から、配布用レジストリのイメージの指定を作る。targeted な apply は Cloud Run に触れず、形の検証だけ通ればよい
_dns_write_images() {
  local release="${BUNDLE_DIR:?}/release.json" out="${WORK_DIR}/images.dns.json"
  release_check
  jq '.registry as $r | {images: (.images | with_entries(.value = "\($r)/\(.key)@\(.value)"))}' "${release}" >"${out}"
}

dns_run() {
  local domain servers state delegated=0
  domain="$(jq -r '.domain // empty' "${WORK_DIR}/terraform.tfvars.json")"
  jq -e . "${WORK_DIR}/terraform.tfvars.json" >/dev/null || die "入力値を読めません。"
  _dns_write_images

  tf_init
  state="$(tf state list)" || die "Terraform の state を読めません。上のエラーを確かめてから、もう一度実行してください。"
  if [ -z "${domain}" ]; then
    if grep -q '^module\.artifact_registry\.' <<<"${state}"; then
      log_info "Artifact Registry は、もう作ってあります。"
    else
      log_info "Artifact Registry を作ります。"
      tf apply -auto-approve -input=false \
        -var-file="${WORK_DIR}/terraform.tfvars.json" -var-file="${WORK_DIR}/images.dns.json" \
        -target=module.artifact_registry
    fi
    return 0
  fi
  # 確かめずに作る apply は、まだ無いときの 1 回だけにする。ある後の変更は、plan を見て yes と打つ apply で入れる
  if grep -qxF 'module.dns[0].google_dns_managed_zone.this' <<<"${state}" && grep -q '^module\.artifact_registry\.' <<<"${state}"; then
    log_info "DNS のゾーンと Artifact Registry は、もう作ってあります。"
  else
    log_info "DNS のゾーンと Artifact Registry を作ります。"
    tf apply -auto-approve -input=false \
      -var-file="${WORK_DIR}/terraform.tfvars.json" -var-file="${WORK_DIR}/images.dns.json" \
      '-target=module.dns[0].google_dns_managed_zone.this' -target=module.artifact_registry
  fi

  servers="$(tf output -json dns_name_servers | jq -r '.[]?')" || servers=""
  [ -n "${servers}" ] || die "DNS ゾーンのネームサーバーを読めません (出力 dns_name_servers が空です)。"

  local -a expected
  mapfile -t expected <<<"${servers}"
  dns_delegated "${domain}" "${expected[@]}" || delegated=$?
  case "${delegated}" in
    0)
      log_info "adgrams.${domain} の委任を確かめました。続けます。"
      return 0
      ;;
    1) ;;
    *) die "adgrams.${domain} の NS を問い合わせられませんでした (dig が失敗しました)。ネットワークと DNS の設定を確かめてから、もう一度実行してください。" ;;
  esac

  log_info ""
  log_info "adgrams.${domain} の NS レコードを、親の DNS (${domain} を持つところ) に足してください。"
  log_info "足す NS レコード:"
  printf '  %s\n' "${expected[@]}" >&2
  if [ -n "${DNS_CURRENT_NS}" ]; then
    log_info "いま見えている NS (期待と違います):"
    printf '  %s\n' "${DNS_CURRENT_NS}" >&2
  else
    log_info "いまは NS がまだ見えません。"
  fi
  log_info "親の DNS に足してから、もう一度 adgrams install を実行してください (反映に数分から数時間かかることがあります)。"
  exit 0
}
