# shellcheck shell=bash
# 人への文は stderr に出す。stdout は値の受け渡しに使う

log_info() {
  printf '%s\n' "$*" >&2
}

log_warn() {
  printf '注意: %s\n' "$*" >&2
}

die() {
  printf 'エラー: %s\n' "$*" >&2
  exit 1
}

confirm() {
  local answer
  printf '%s (進めるなら yes と打つ): ' "$1" >&2
  IFS= read -r answer || return 1
  [ "${answer}" = "yes" ]
}

require_cmd() {
  local name missing=()
  for name in "$@"; do
    command -v "${name}" >/dev/null 2>&1 || missing+=("${name}")
  done
  if [ "${#missing[@]}" -gt 0 ]; then
    die "次のコマンドがありません: ${missing[*]}。Cloud Shell で実行してください。"
  fi
}

# 人が端末で答えるときだけ進める確かめに使う。テストは、この関数を差し替えて流れを通す
stdin_is_terminal() {
  [ -t 0 ]
}

run_gcloud() {
  [ -n "${PROJECT_ID:-}" ] || die "プロジェクトが決まっていません。--project=<プロジェクト ID> を付けて実行してください。"
  gcloud "$@" --project="${PROJECT_ID}"
}

# 作ったばかりのサービスアカウントは、権限の付与から見えるまで少しかかる
grant_with_retry() {
  local attempt=1 max=6 error_file
  error_file="$(mktemp)"
  until "$@" 2>"${error_file}"; do
    if [ "${attempt}" -ge "${max}" ]; then
      log_warn "$(cat "${error_file}")"
      rm -f "${error_file}"
      die "権限を付けられません: $*"
    fi
    attempt=$((attempt + 1))
    sleep "${ADGRAMS_RETRY_SLEEP:-5}"
  done
  rm -f "${error_file}"
}

# wait_impersonation <SA のメール> [<なりすまして通るはずのコマンド>...]: 権限の付与が反映されるまで (新しいプロジェクトでは数分かかる) 待つ
wait_impersonation() {
  local sa="$1" interval timeout attempts attempt=1
  shift
  interval="${ADGRAMS_IMPERSONATION_INTERVAL:-10}"
  timeout="${ADGRAMS_IMPERSONATION_TIMEOUT:-600}"
  attempts=$((timeout / (interval > 0 ? interval : 1)))
  [ "${attempts}" -ge 1 ] || attempts=1
  log_info "${sa%%@*} になりすませるか確かめます (付けた権限の反映に、数分かかることがあります)。"
  # トークンは捨てる。引数にもログにも出さない
  until gcloud auth print-access-token --impersonate-service-account="${sa}" >/dev/null 2>&1 &&
    { [ "$#" -eq 0 ] || "$@" >/dev/null 2>&1; }; do
    if [ "${attempt}" -ge "${attempts}" ]; then
      die "${sa%%@*} になりすませません。権限の反映がまだ終わっていないかもしれません。数分待ってから、もう一度実行してください。"
    fi
    log_info "  まだ使えません。待ちます (${attempt}/${attempts})。"
    attempt=$((attempt + 1))
    sleep "${interval}"
  done
}

# install_verified_tool <表示名> <コマンド名> <版> <URL> <sha256> [<zip の中のファイル>]: 照合してから ${WORK_DIR}/bin/<コマンド名>-<版>/ に置く (作業は置き先と同じフォルダで行い、止まっても半端なファイルを残さない)
install_verified_tool() {
  local label="$1" command="$2" version="$3" url="$4" sha="$5" member="${6:-}" bin_dir work download
  bin_dir="${WORK_DIR:?}/bin/${command}-${version}"
  [ -x "${bin_dir}/${command}" ] && [ -s "${bin_dir}/${command}" ] && return 0
  require_cmd sha256sum
  [ -z "${member}" ] || require_cmd unzip
  mkdir -p "${WORK_DIR}/bin"
  work="$(mktemp -d "${WORK_DIR}/bin/.install.XXXXXX")"
  download="${work}/download"
  log_info "${label} ${version} を取得します。"
  if ! curl -fsSL -o "${download}" "${url}"; then
    rm -rf "${work}"
    die "${label} を取得できません: ${url}"
  fi
  if [ "$(sha256sum "${download}" | cut -d' ' -f1)" != "${sha}" ]; then
    rm -rf "${work}"
    die "取得した ${label} の sha256 が、決めてある値と違います。使わずに止まります。"
  fi
  mkdir -p "${work}/final"
  if [ -n "${member}" ]; then
    if ! unzip -q -o "${download}" "${member}" -d "${work}/out" || [ ! -s "${work}/out/${member}" ]; then
      rm -rf "${work}"
      die "${label} の zip を展開できません。"
    fi
    mv "${work}/out/${member}" "${work}/final/${command}"
  else
    mv "${download}" "${work}/final/${command}"
  fi
  chmod 755 "${work}/final/${command}"
  # 同じフォルダの中の rename なので、途中の状態は見えない
  rm -rf "${bin_dir}"
  mv "${work}/final" "${bin_dir}"
  rm -rf "${work}"
}

# 0: PROJECT_ID のバケット、1: 無い、ほかのプロジェクトのもの・確かめられないときは止まる (名前は世界で 1 つで、--project は課金先を決めるだけなので、読み書きの前に確かめる)
bucket_belongs_to_project() {
  local bucket="$1" error_file owner project status=0
  error_file="$(mktemp)"
  # 持ち主のプロジェクトの番号 (projectNumber) は、--raw の API の答えにしか出ない
  owner="$(run_gcloud storage buckets describe "gs://${bucket}" --raw --format='value(projectNumber)' 2>"${error_file}")" || status=$?
  if [ "${status}" -ne 0 ]; then
    if grep -qF "gs://${bucket} not found: 404" "${error_file}"; then
      rm -f "${error_file}"
      return 1
    fi
    log_warn "$(cat "${error_file}")"
    rm -f "${error_file}"
    die "バケット gs://${bucket} の持ち主を確かめられません。止まります。"
  fi
  rm -f "${error_file}"
  project="$(run_gcloud projects describe "${PROJECT_ID}" --format='value(projectNumber)')" ||
    die "プロジェクト ${PROJECT_ID} の番号を読めません。"
  if [ -z "${owner}" ] || [ "${owner}" != "${project}" ]; then
    die "バケット gs://${bucket} は、プロジェクト ${PROJECT_ID} (番号 ${project}) のものではありません (持ち主の番号: ${owner:-不明})。ほかの人が先に同じ名前で作った可能性があるので、使わずに止まります。"
  fi
}
