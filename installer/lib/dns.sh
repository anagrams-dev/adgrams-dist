# shellcheck shell=bash
# ドメインがあるとき: 証明書のロードバランサの認証は A レコードが ALB を指してから通るので、ALB の固定の IP と Artifact Registry だけを先に作り、A レコードが ALB を指すまで止まる
# ドメインが無いとき: A レコードの待ちも無いので、Artifact Registry だけを作って進む

# dns_lookup <A|AAAA> <名前>: その種類のアドレスの行だけを出す (CNAME のたどり先の名前は除く)。問い合わせに失敗したら 2
dns_lookup() {
  local type="$1" name="$2" answer pattern
  # 公開の DNS に聞く。Cloud Shell の resolver の古い答えで、足したレコードを見落とさないため
  answer="$(dig @8.8.8.8 +short "${type}" "${name}" 2>/dev/null)" || return 2
  case "${type}" in
    A) pattern='^[0-9]{1,3}(\.[0-9]{1,3}){3}$' ;;
    *) pattern='^[0-9A-Fa-f:]*:[0-9A-Fa-f:]*$' ;;
  esac
  grep -E "${pattern}" <<<"${answer}" | sort -u || true
}

# dns_caa <名前>: 証明書の発行元は名前から親へたどって最初の CAA を見る (RFC 8659) ので、ラベルが 2 つの名前までたどり、見つかった名前を DNS_CAA_FOUND、その行を DNS_CAA_VALUES に入れる。無ければ 1、問い合わせに失敗したら 2
dns_caa() {
  local name="$1" answer records
  DNS_CAA_FOUND="" DNS_CAA_VALUES=""
  while :; do
    answer="$(dig @8.8.8.8 +short CAA "${name}" 2>/dev/null)" || return 2
    records="$(grep -E '^[0-9]+ [A-Za-z0-9]+ ' <<<"${answer}" || true)"
    if [ -n "${records}" ]; then
      DNS_CAA_FOUND="${name}" DNS_CAA_VALUES="${records}"
      return 0
    fi
    [[ "${name#*.}" == *.* ]] || return 1
    name="${name#*.}"
  done
}

# DNS_CAA_VALUES の issue が、どれも証明書の発行元でなければ 0。issue が無ければ発行元を限らない (RFC 8659)
_dns_caa_forbids() {
  local line issuer issue=0 pattern='^[0-9]+ issue "(.*)"$'
  while IFS= read -r line; do
    [[ "${line,,}" =~ ${pattern} ]] || continue
    issue=1
    read -r issuer <<<"${BASH_REMATCH[1]%%;*}"
    case "${issuer}" in pki.goog | letsencrypt.org) return 1 ;; esac
  done <<<"${DNS_CAA_VALUES}"
  [ "${issue}" -eq 1 ]
}

# _dns_join <行> [<空のときの文>]
_dns_join() {
  local line out=""
  while IFS= read -r line; do
    [ -z "${line}" ] || out+="${out:+・}${line}"
  done <<<"$1"
  printf '%s\n' "${out:-${2:-}}"
}

# _dns_warn <ALB の IP> <名前> <A の答え> <名前> <A の答え>: 会社のサイトの名前に向けかけたときと、証明書が発行されないときの注意 (止めない)
_dns_warn() {
  local ip="$1" i others aaaa
  local -a names=("$2" "$4") answers=("$3" "$5") found=("" "") values=("" "") targets=("$2" "$4")
  for i in 0 1; do
    others="$(grep -vxF "${ip}" <<<"${answers[i]}" || true)"
    [ -z "${others}" ] ||
      log_warn "${names[i]} には、ADgrams の ALB (${ip}) ではない A レコード ($(_dns_join "${others}")) があります。会社のサイトなどに使っている名前なら、置き換えずに、入力値の app_domain を直してください。"
  done
  for i in 0 1; do
    aaaa="$(dns_lookup AAAA "${names[i]}")" || continue
    [ -z "${aaaa}" ] ||
      log_warn "${names[i]} に AAAA レコード ($(_dns_join "${aaaa}")) があります。ADgrams の ALB は IPv4 だけなので、別の IPv6 のアドレスに向いたままだと、証明書の発行と IPv6 での接続が失敗します。消すか、会社のサイトなどに使っている名前なら、入力値の app_domain を直してください。"
  done
  for i in 0 1; do
    if dns_caa "${names[i]}" && _dns_caa_forbids; then
      found[i]="${DNS_CAA_FOUND}" values[i]="$(_dns_join "${DNS_CAA_VALUES}")"
    fi
  done
  if [ -n "${found[0]}" ] && [ "${found[0]}" = "${found[1]}" ]; then
    targets[0]="${names[0]}・${names[1]}" found[1]=""
  fi
  for i in 0 1; do
    [ -z "${found[i]}" ] ||
      log_warn "${found[i]} の CAA レコード (${values[i]}) が、証明書の発行元 (pki.goog・letsencrypt.org) を許していないので、${targets[i]} の証明書が発行されません。${names[0]} に CAA レコード 0 issue \"pki.goog\" と 0 issue \"letsencrypt.org\" を足すか、${found[i]} の CAA に足してください。"
  done
}

# release.json の digest から、配布用レジストリのイメージの指定を作る。targeted な apply は Cloud Run に触れず、形の検証だけ通ればよい
_dns_write_images() {
  local release="${BUNDLE_DIR:?}/release.json" out="${WORK_DIR}/images.dns.json"
  release_check
  jq '.registry as $r | {images: (.images | with_entries(.value = "\($r)/\(.key)@\(.value)"))}' "${release}" >"${out}"
}

dns_run() {
  local app_domain state ip name answer ready=1 width=0 i
  local -a names answers=()
  app_domain="$(jq -r '.app_domain // empty' "${WORK_DIR}/terraform.tfvars.json")"
  jq -e . "${WORK_DIR}/terraform.tfvars.json" >/dev/null || die "入力値を読めません。"
  _dns_write_images

  tf_init
  state="$(tf state list)" || die "Terraform の state を読めません。上のエラーを確かめてから、もう一度実行してください。"
  if [ -z "${app_domain}" ]; then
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
  if grep -qxF 'module.lb[0].google_compute_global_address.this' <<<"${state}" && grep -q '^module\.artifact_registry\.' <<<"${state}"; then
    log_info "ALB の IP と Artifact Registry は、もう作ってあります。"
  else
    log_info "ALB の IP と Artifact Registry を作ります。"
    tf apply -auto-approve -input=false \
      -var-file="${WORK_DIR}/terraform.tfvars.json" -var-file="${WORK_DIR}/images.dns.json" \
      '-target=module.lb[0].google_compute_global_address.this' -target=module.artifact_registry
  fi

  ip="$(tf output -raw lb_ip_address)" || ip=""
  [[ "${ip}" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]] || die "Terraform の出力 lb_ip_address (ALB の IP) を読めません。"
  # 名前は出力 dns_records でなく入力値から作る。2 回目は apply を飛ばすので、間に直したドメインが出力に入らない
  names=("${app_domain}" "mcp.${app_domain}")
  for name in "${names[@]}"; do
    answer="$(dns_lookup A "${name}")" ||
      die "${name} の A レコードを問い合わせられませんでした (dig が失敗しました)。ネットワークと DNS の設定を確かめてから、もう一度実行してください。"
    [ "${answer}" = "${ip}" ] || ready=0
    answers+=("${answer}")
  done
  _dns_warn "${ip}" "${names[0]}" "${answers[0]}" "${names[1]}" "${answers[1]}"
  if [ "${ready}" -eq 1 ]; then
    log_info "${app_domain} と mcp.${app_domain} の A レコードが ALB の IP (${ip}) を指すことを確かめました。続けます。"
    return 0
  fi

  for name in "${names[@]}"; do
    if [ $((${#name} + 1)) -gt "${width}" ]; then width=$((${#name} + 1)); fi
  done
  log_info ""
  log_info "${app_domain} の DNS に、次の A レコードを足してください:"
  for name in "${names[@]}"; do
    printf '  %-*s  A  %s\n' "${width}" "${name}." "${ip}" >&2
  done
  log_info " - 会社のドメインのサブドメイン (例 adgrams.example.com) なら: 会社のドメインの DNS を持つ人に足してもらう"
  log_info " - 専用に取ったドメイン (例 adgrams.jp) なら: ドメインを取った登録事業者 (レジストラ) の DNS の画面で足す"
  log_info "いま見えている A レコード:"
  for i in "${!names[@]}"; do
    log_info "  ${names[i]}: $(_dns_join "${answers[i]}" "(無い)")"
  done
  log_info "足して反映してから (数分から数時間かかることがあります)、次のコマンドで続きを進めてください。2 回目は何も聞かれず、証明書を待つので最大 1 時間ほどかかります。"
  log_info "  ~/bin/adgrams install --project=${PROJECT_ID} --version=$(release_version)"
  exit 0
}
