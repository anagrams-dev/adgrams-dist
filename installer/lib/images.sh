# shellcheck shell=bash

ADGRAMS_IMAGES=(api mcp frontend)

# 署名を確かめるイメージと複製の宛先は、この値から作るので、形の違うものを通さない
release_check() {
  local release="${BUNDLE_DIR:?}/release.json" name
  [ -f "${release}" ] || die "${release} がありません。配布物を展開し直してください。"
  version_is_valid "$(jq -r '.version? // empty' "${release}" 2>/dev/null)" ||
    die "release.json の version が、版の形 (v1.2.3) ではありません。配布物を展開し直してください。"
  jq -e '.registry | type == "string" and test("^[a-z0-9-]+-docker\\.pkg\\.dev/[a-z0-9.:-]+/[a-z0-9._-]+$")' "${release}" >/dev/null 2>&1 ||
    die "release.json の registry が、Artifact Registry の場所 (<リージョン>-docker.pkg.dev/<プロジェクト>/<リポジトリ>) ではありません。配布物を展開し直してください。"
  for name in "${ADGRAMS_IMAGES[@]}"; do
    jq -e --arg n "${name}" '.images[$n] | type == "string" and test("^sha256:[0-9a-f]{64}$")' "${release}" >/dev/null 2>&1 ||
      die "release.json の images.${name} が sha256 の digest ではありません。配布物を展開し直してください。"
  done
}

_cosign_bin() {
  printf '%s\n' "${WORK_DIR:?}/bin/cosign-${COSIGN_VERSION}/cosign"
}

cosign_install() {
  install_verified_tool cosign cosign "${COSIGN_VERSION}" "${COSIGN_URL}" "${COSIGN_SHA256}"
}

# PATH の cosign は、版も中身も確かめていないので使わない。レジストリの認証は、この段だけの Docker の設定から読む (本人の ~/.docker は変えない)
cosign_run() {
  local bin
  bin="$(_cosign_bin)"
  [ -x "${bin}" ] && [ -s "${bin}" ] || die "確かめた cosign がありません (${bin})。cosign_install が先に要ります。"
  DOCKER_CONFIG="${WORK_DIR}/docker" "${bin}" "$@"
}

# credHelper にする。トークンは cosign が呼ぶ docker-credential-gcloud が渡すので、引数にもファイルにも出ない
_images_docker_auth() {
  local hosts="$1" error_file
  [ "$2" = "$1" ] || hosts+=",$2"
  mkdir -p "${WORK_DIR}/docker"
  error_file="$(mktemp)"
  if ! DOCKER_CONFIG="${WORK_DIR}/docker" gcloud auth configure-docker "${hosts}" --quiet >/dev/null 2>"${error_file}"; then
    log_warn "$(cat "${error_file}")"
    rm -f "${error_file}"
    die "レジストリ (${hosts}) の認証を設定できません。"
  fi
  rm -f "${error_file}"
}

# 透明性ログには上げていない (配布物の公開鍵だけが信頼の起点) ので、ログは見ずに公開鍵で確かめる
_images_cosign_verify() {
  cosign_run verify "$1" --key "$2" --insecure-ignore-tlog=true >/dev/null
}

_images_verify() {
  local name="$1" image="$2" key="$3" error_file
  error_file="$(mktemp)"
  if ! _images_cosign_verify "${image}" "${key}" 2>"${error_file}"; then
    log_warn "$(cat "${error_file}")"
    if grep -qiE 'DENIED|UNAUTHORIZED|forbidden|status code 40[13]' "${error_file}"; then
      rm -f "${error_file}"
      die "配布用のレジストリから ${name} のイメージを読めません (${image})。アナグラムに、あなたのアカウントかグループを配布用のレジストリの読み取り (customer_readers) に足すよう頼んでください。何も複製していません。"
    fi
    rm -f "${error_file}"
    die "${name} のイメージの署名を、配布物の公開鍵で確かめられません (${image})。何も複製せずに止まります。"
  fi
  rm -f "${error_file}"
}

_images_verify_target() {
  local name="$1" image="$2" key="$3" error_file
  error_file="$(mktemp)"
  if ! _images_cosign_verify "${image}" "${key}" 2>"${error_file}"; then
    log_warn "$(cat "${error_file}")"
    rm -f "${error_file}"
    die "複製した ${name} のイメージの署名を、宛先 (${image}) で確かめられません。images.json を書かずに止まります。上のエラーを確かめてから、もう一度実行してください。"
  fi
  rm -f "${error_file}"
}

# cosign v3 の copy は非推奨で、新しい形の署名 (OCI の referrer) を運ばないので、save と load で運ぶ。宛先も digest で指すので、確かめたものと違う中身は置けない
_images_copy() {
  local name="$1" from="$2" to="$3" dir
  dir="$(mktemp -d "${WORK_DIR}/images.XXXXXX")"
  log_info "${name} のイメージを ${to%@*} に複製します。"
  # 要確認: Artifact Registry が OCI の referrers API に応じるか (応じないと、署名は tag の index に置かれ、tag の上書きの禁止とぶつかりうる)
  if ! cosign_run save --dir "${dir}/layout" "${from}" >&2 || ! cosign_run load --dir "${dir}/layout" "${to}" >&2; then
    rm -rf "${dir}"
    die "${name} のイメージを ${to%@*} に複製できません。上のエラーを確かめてから、もう一度実行してください。"
  fi
  rm -rf "${dir}"
}

images_run() {
  local tfvars="${WORK_DIR}/terraform.tfvars.json" release="${BUNDLE_DIR:?}/release.json" key region dist target name digest out
  key="${BUNDLE_DIR}/release-signing-key.pub.pem"
  rm -f "${WORK_DIR}/images.json"
  release_check
  [ -f "${key}" ] || die "署名の公開鍵 ${key} がありません。配布物を展開し直してください。"
  openssl pkey -pubin -in "${key}" -noout >/dev/null 2>&1 ||
    die "署名の公開鍵 ${key} を読めません。配布物を展開し直してください。"
  region="$(jq -r '.region // empty' "${tfvars}" 2>/dev/null)" || region=""
  [ -n "${region}" ] || die "入力値の region を読めません (${tfvars})。"
  dist="$(jq -r '.registry' "${release}")"
  target="${region}-docker.pkg.dev/${PROJECT_ID:?}/adgrams"

  # 無いと cosign は名無しで読みに行き、権限が無いように見える
  require_cmd docker-credential-gcloud
  cosign_install
  _images_docker_auth "${dist%%/*}" "${target%%/*}"

  log_info "$(jq -r '.version // "?"' "${release}") のイメージの署名を確かめます。"
  for name in "${ADGRAMS_IMAGES[@]}"; do
    digest="$(jq -r --arg n "${name}" '.images[$n]' "${release}")"
    _images_verify "${name}" "${dist}/${name}@${digest}" "${key}"
  done
  log_info "3 つのイメージの署名を確かめました。"
  for name in "${ADGRAMS_IMAGES[@]}"; do
    digest="$(jq -r --arg n "${name}" '.images[$n]' "${release}")"
    # 先方のレジストリは tag を上書きできないので、署名ごとあるものを複製し直すと、2 回目の実行 (やり直し・更新) が止まりうる
    if _images_cosign_verify "${target}/${name}@${digest}" "${key}" 2>/dev/null; then
      log_info "${name} のイメージは、署名ごと ${target} にあります。複製を飛ばします。"
      continue
    fi
    _images_copy "${name}" "${dist}/${name}@${digest}" "${target}/${name}@${digest}"
    _images_verify_target "${name}" "${target}/${name}@${digest}" "${key}"
  done

  out="$(mktemp "${WORK_DIR}/images.json.XXXXXX")"
  jq --arg t "${target}" '.images as $i | {images: {api: "\($t)/api@\($i.api)", mcp: "\($t)/mcp@\($i.mcp)", frontend: "\($t)/frontend@\($i.frontend)"}}' \
    "${release}" >"${out}"
  mv "${out}" "${WORK_DIR}/images.json"
}
