# ADgrams の手順書 (クラウド管理者)

自社の Google Cloud に ADgrams を建てる手順。**上から順に、1 つずつ行う。** 止まったら [困ったとき](troubleshooting.md) を見る。

> [!IMPORTANT]
> [2.2](#22-adgrams-コマンドを置く) のブロックは、**手順書のサイトの文書から写す** (サイトができるまでは、アナグラムから契約の書類などで受け取ったブロックを使う)。zip や配布用リポジトリの中のこの文書からは写さない (コマンドごと書き換えられると、見比べが効かない)。初めて install するときに出るフィンガープリントを、**契約の書類**と見比べる。メールやチャットで届いたものは使わない。

この手順書は、既定の形 (画面と MCP を Cloud Run の run.app の URL で受ける) で書く。

| 順 | すること | かかる時間 |
|---|---|---|
| 1 | [事前の準備](#1-事前の準備) | 媒体アプリの審査 (数日〜) |
| 2 | [構築](#2-構築) | 1 時間ほど |
| 3 | [初期設定](#3-初期設定) | 10 分ほど |
| 4 | [本番のセキュリティの点検](#4-本番のセキュリティの点検) | |
| 5 | [利用開始](#5-利用開始) | |

## 1. 事前の準備

### 1.1 値と、頼む人を決める

| 決めること | 例 | 注意 |
|---|---|---|
| ADgrams のドメイン (任意) | `adgrams.example.com` (会社のドメインのサブドメイン) か `adgrams.jp` (ADgrams のために取ったドメイン) | 入れないと、画面と MCP は Cloud Run の run.app の URL で受ける (既定の形。A レコード・証明書の手順は要らない)。入れると、画面は `https://<ADgrams のドメイン>`、MCP は `https://mcp.<ADgrams のドメイン>/mcp` になる (独自ドメインの形)。IP を絞る決まりがある・独自ドメインが要る・組織ポリシーで Cloud Run を外に出せない、のどれかのときだけ入れる。**会社のドメインそのもの (メールやサイトに使っている `example.com`) は入れない** (下の「ADgrams を使う会社のドメイン」と同じ値は、インストーラが断る)。専用に取るドメインは、会社の名義で取り、自動更新と登録事業者のロックを有効にする (失効すると、他人が取り直して ADgrams の URL を名乗れる)。後から変えると URL が変わる ([形を後から変えるとき](troubleshooting.md#形を後から変えるとき)) |
| リージョン | `asia-northeast1` | 東京 (`asia-northeast1`) か大阪 (`asia-northeast2`) だけ。**後から変えられない** |
| プロジェクト ID | `adgrams-prod-1234` | ADgrams だけを置く、新しいプロジェクト。**作るまで社外に出さない** |
| ADgrams を使う会社のドメイン | `example.com` | 運用者の Google アカウントのドメイン。社員なら誰でも画面の入口まで来られ、使えるのは ADgrams の管理者が `/admin/users` で足した人だけ ([3](#3-初期設定))。個人のドメイン (`gmail.com` など) は入れられない |
| MCP に届いてよい送り元 (任意。0〜5 個) | `160.79.104.0/21,153.61.208.0/20,203.0.113.10/32` | **ドメインを入れたときだけ**聞かれる。claude.ai の出口の 2 つ ([Anthropic の一覧](https://platform.claude.com/docs/en/api/ip-addresses)) と、会社の固定の IP。空にすると絞らない (既定の形は絞れない) |

途中で、次の人に頼む。先に声をかけておく。

| 頼む人 | 頼むこと | いつ |
|---|---|---|
| アナグラム | 配布用レジストリの読み取り ([1.2](#12-アナグラムに読み取りを頼む)) | いますぐ |
| 会社のドメインの DNS を持つ人 (専用のドメインなら、登録事業者の画面を操作する人) | A レコード 2 つの追加 (install が出す)。独自ドメインのときだけ | 構築の日 |
| 組織の管理者 | 組織ポリシーの例外 (事前チェックで止まったときだけ) | 構築の日 |
| Google Workspace の管理者 | OAuth クライアントを信頼済みにする ([4](#4-本番のセキュリティの点検)) | 構築の後 |
| claude.ai の組織のオーナー | コネクタの追加 ([5.1](#51-claudeai-にコネクタを足す)) | 構築の後 |

### 1.2 アナグラムに読み取りを頼む

 - Cloud Shell で使うあなたのアカウントか、それが入ったグループのメールを、アナグラムに伝える
 - グループを勧める (更新を別の人がするときに、頼み直さずに済む)

### 1.3 媒体アプリを申請する

審査に時間がかかるので、すぐ始める。

| 媒体 | すること | リダイレクト URI |
|---|---|---|
| Google 広告 | developer token を申請する | ([2.4](#24-oauth-クライアントを作る) で作る) |
| Meta | Meta App を作る。運用者をテスターにして Standard Access で始める。「App Secret を要する」(Require App Secret) を有効にする | `<画面の URL>/connections/meta/callback` |
| Yahoo!広告 | API を申請する | `<画面の URL>/connections/yahoo/callback` |

`<画面の URL>` は、インストーラの最後の出力 (か `terraform output app_url`) の画面の URL。形で変わる。

 - 既定の形: `https://adgrams-frontend-<プロジェクト番号>.<リージョン>.run.app` (例 `https://adgrams-frontend-123456789012.asia-northeast1.run.app`)。番号は [2.3](#23-プロジェクトを作る) の後に `gcloud projects describe "${PROJECT_ID}" --format='value(projectNumber)'` で分かる
 - 独自ドメインの形: `https://<ADgrams のドメイン>` (例 `https://adgrams.example.com`・`https://adgrams.jp`)

## 2. 構築

### 2.1 Cloud Shell を開く

ADgrams 用のプロジェクトを作る人のアカウントで [Cloud Shell](https://shell.cloud.google.com/) を開き、`<…>` を替えて貼る。この後のブロックは `${PROJECT_ID}` を使う。

```bash
PROJECT_ID='<ADgrams 用のプロジェクト ID>'
```

 - 貼るのは Ctrl+V (Mac は ⌘+V)。貼ると、その場で実行される
 - 開いた後に `gcloud auth login` で別のアカウントに替えない。開き直したら、まずこの行を貼り直す

### 2.2 adgrams コマンドを置く

**初回だけ**、下のブロックを貼る。Cloud Shell に `adgrams` コマンド (`~/bin/adgrams`。配布物を取って署名を確かめ、中のインストーラを動かす) が置かれる。配布物の署名を確かめる公開鍵は、このブロックに入っている。

```bash
mkdir -p ~/bin && cat >~/bin/.adgrams.new <<'ADGRAMS_LAUNCHER' &&
#!/usr/bin/env bash
# ADgrams のランチャ。配布物を取り、置いた公開鍵で署名を確かめて展開し、中のインストーラに引数を渡す
set -euo pipefail
umask 077

DIST_REPOSITORY="anagrams-dev/adgrams-dist"
BUNDLES_DIR="${HOME}/adgrams-bundles"
KEY_FILE="${BUNDLES_DIR}/release-signing-key.pub.pem"
VERSION_RE='^v[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$'
TEMP_DIRS=()
TEMP_DIR=""
BUNDLE=""

launcher_public_key() {
  cat <<'KEY'
-----BEGIN PUBLIC KEY-----
MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAE8TuuCA0eUGi6/lB+mWa5xT7J/rgl
82+hC4If5R3NHVpCgZ87HJ/rqgzkWZqQk3cEVCakZUE4mh94xKDXtm23DA==
-----END PUBLIC KEY-----
KEY
}

say() { printf '%s\n' "$*" >&2; }
die() {
  say "エラー: $*"
  exit 1
}

usage() {
  cat >&2 <<'EOF'
使い方: adgrams <コマンド> [--version=<版>] [--project=<プロジェクト ID>]

コマンド:
  install    建てる (独自ドメインの形で A レコードを足した後も、同じ版で続きを進める)
  update     更新する。前の版に戻すときは --version=<戻す版> を付ける
  diagnose   診断の情報を、いまのフォルダに書き出す
  fetch      配布物を取って確かめ、展開したフォルダを出すだけ

--version を省くと、配布用リポジトリの最新の版を使う。実行し直すときは、最初に出た版を --version=<その版> で付ける。
~/adgrams-bundles に adgrams-<版>.zip と .sig があれば、取らずに使う。
EOF
}

cleanup() {
  if [ "${#TEMP_DIRS[@]}" -gt 0 ]; then rm -rf "${TEMP_DIRS[@]}"; fi
  TEMP_DIRS=()
}

require_cmd() {
  local cmd
  for cmd in "$@"; do
    command -v "${cmd}" >/dev/null 2>&1 || die "${cmd} が見つかりません。Cloud Shell で実行してください。"
  done
}

stdin_is_terminal() {
  [ -t 0 ]
}

# 置き場の中に一時のフォルダを作り、TEMP_DIR に入れる (mv が同じファイルシステムの中で済む)
temp_dir() {
  TEMP_DIR="$(mktemp -d "${BUNDLES_DIR}/.tmp.XXXXXX")"
  TEMP_DIRS+=("${TEMP_DIR}")
}

# 初回だけ、契約の書類と見比べてから置く。置いた公開鍵は上書きしない
ensure_key() {
  local mine saved digest answer
  mine="$(launcher_public_key | openssl pkey -pubin 2>/dev/null)" || die "このランチャの公開鍵を読めません。手順書のブロックを貼り直してください。"
  mkdir -p "${BUNDLES_DIR}"
  if [ -e "${KEY_FILE}" ]; then
    saved="$(openssl pkey -pubin -in "${KEY_FILE}" 2>/dev/null)" || saved=""
    if [ -z "${saved}" ] || [ "${saved}" != "${mine}" ]; then
      die "置いた公開鍵 (${KEY_FILE}) が、このランチャの公開鍵と違うか、読めません。鍵を替えたと契約の書類で知らされたときだけ、${KEY_FILE} を消してから実行し直してください。それ以外は、アナグラムに知らせてください。"
    fi
    return 0
  fi
  digest="$(launcher_public_key | openssl pkey -pubin -outform DER | openssl dgst -sha256)"
  say "配布物の署名を確かめる公開鍵のフィンガープリント (SHA-256):"
  say "  ${digest##*= }"
  stdin_is_terminal || die "フィンガープリントの確かめは、端末で答えてください。標準入力が端末ではありません (パイプなどで動かしています)。"
  say "契約の書類のフィンガープリントと同じなら yes と打ってください (違えば、何も置かずに止まります。アナグラムに知らせてください):"
  answer=""
  read -r answer || true
  [ "${answer}" = yes ] || die "yes ではないので、公開鍵を置かずに止まります。"
  temp_dir
  printf '%s\n' "${mine}" >"${TEMP_DIR}/key.pem"
  mv "${TEMP_DIR}/key.pem" "${KEY_FILE}"
  say "公開鍵を ${KEY_FILE} に置きました。次からは、この公開鍵で確かめます。"
}

latest_version() {
  local url version
  url="$(curl -fsSLI -o /dev/null -w '%{url_effective}' "https://github.com/${DIST_REPOSITORY}/releases/latest")" ||
    die "配布用リポジトリの最新の版を読めません。通信を確かめるか、--version=<版> を付けてください。"
  version="${url##*/}"
  [[ "${version}" =~ ${VERSION_RE} ]] ||
    die "配布用リポジトリの最新の版を読めません (${url})。--version=<版> を付けてください。"
  printf '%s\n' "${version}"
}

verify() {
  openssl dgst -sha256 -verify "${KEY_FILE}" -signature "$2" "$1" >&2
}

# fetch_bundle <版>: 確かめた zip を展開し、そのフォルダを BUNDLE に入れる
fetch_bundle() {
  local version="$1" zip sig dir base unpacked
  zip="${BUNDLES_DIR}/adgrams-${version}.zip"
  sig="${zip}.sig"
  if [ -f "${zip}" ] && [ -f "${sig}" ]; then
    say "${zip} と .sig があるので、取らずに使います。"
    verify "${zip}" "${sig}" ||
      die "${zip} の署名を確かめられません。展開しません。zip と .sig を消して、アナグラムに知らせてください。"
  else
    say "ADgrams ${version} の配布物を取ります。"
    temp_dir
    dir="${TEMP_DIR}"
    base="https://github.com/${DIST_REPOSITORY}/releases/download/${version}"
    if ! curl -fsSL -o "${dir}/bundle.zip" "${base}/adgrams-${version}.zip" ||
      ! curl -fsSL -o "${dir}/bundle.zip.sig" "${base}/adgrams-${version}.zip.sig"; then
      die "ADgrams ${version} の配布物を取れません。版と通信を確かめてください。GitHub につながらないときは、アナグラムから受け取った zip と .sig を ~/adgrams-bundles に置いてください。"
    fi
    verify "${dir}/bundle.zip" "${dir}/bundle.zip.sig" ||
      die "取った配布物の署名を確かめられません。展開しません。アナグラムに知らせてください。"
    mv "${dir}/bundle.zip.sig" "${sig}"
    mv "${dir}/bundle.zip" "${zip}"
  fi
  # 前に展開したフォルダが変わっていても使わないように、毎回展開し直す
  temp_dir
  dir="${TEMP_DIR}"
  unzip -q "${zip}" -d "${dir}" || die "${zip} を展開できません。"
  unpacked="${dir}/adgrams-${version}"
  [ -x "${unpacked}/installer/adgrams" ] || die "${zip} に adgrams-${version}/installer/adgrams がありません。"
  rm -rf "${BUNDLES_DIR:?}/adgrams-${version}"
  mv "${unpacked}" "${BUNDLES_DIR}/adgrams-${version}"
  BUNDLE="${BUNDLES_DIR}/adgrams-${version}"
}

main() {
  local command="${1:-}" version="" version_given=0 arg
  local -a args=()
  case "${command}" in
    "")
      usage
      exit 2
      ;;
    -h | --help | help)
      usage
      return 0
      ;;
  esac
  shift
  # 前のランチャでも新しい版のインストーラが動くように、--version のほかは手を付けずに渡す
  for arg in "$@"; do
    case "${arg}" in
      --version=*)
        version="${arg#--version=}"
        version_given=1
        ;;
      *) args+=("${arg}") ;;
    esac
  done
  # 空の値を、最新の版に読み替えない (前の版に戻すつもりの update が、上げてしまわないように)
  if [ "${version_given}" -eq 1 ] && [ -z "${version}" ]; then
    die "--version の値が空です。--version=<版> (例 v0.2.1) の形で付けてください。"
  fi
  if [ -n "${version}" ] && [[ ! "${version}" =~ ${VERSION_RE} ]]; then
    die "--version の値が版の形 (例 v0.2.1) ではありません: ${version}"
  fi

  require_cmd curl openssl unzip
  # 置き場の版のフォルダは実行のたびに作り直すので、その中にいたら、消えたフォルダで動かないように先に移る
  case "${PWD}/" in "${BUNDLES_DIR}/adgrams-"*)
    cd "${HOME}"
    say "版のフォルダは作り直すので、${HOME} に移ってから動かします (診断のファイルも ${HOME} にできます)。"
    ;;
  esac
  trap cleanup EXIT
  ensure_key
  if [ -z "${version}" ]; then version="$(latest_version)"; fi
  say "ADgrams ${version} を使います。実行し直すときは --version=${version} を付けてください (途中で新しい版が出ても、版がずれないように)。"
  fetch_bundle "${version}"
  cleanup
  if [ "${command}" = fetch ]; then
    printf '%s\n' "${BUNDLE}"
    return 0
  fi
  exec "${BUNDLE}/installer/adgrams" "${command}" "${args[@]}"
}

# テストは読み込んで関数を差し替える
if [ "${BASH_SOURCE[0]}" = "$0" ]; then main "$@"; fi
ADGRAMS_LAUNCHER
  chmod 700 ~/bin/.adgrams.new && mv ~/bin/.adgrams.new ~/bin/adgrams && echo "~/bin/adgrams を置きました"
```

 - `~/bin/adgrams を置きました` と出れば終わり。公開鍵は、この Cloud Shell で初めて `adgrams` を実行したとき (install でも update でも) に、フィンガープリントを契約の書類と見比べてから置く
 - 置いた公開鍵 (`~/adgrams-bundles/release-signing-key.pub.pem`) は上書きしない。ブロックの公開鍵と違えば、`adgrams` は止まる
 - アナグラムから鍵を替えたと契約の書類で知らされたときだけ、前の公開鍵を消して (`rm ~/adgrams-bundles/release-signing-key.pub.pem`) から、新しいブロックを貼る
 - GitHub につながらないときは、アナグラムから zip と `.sig` をもらい、Cloud Shell の「アップロード」で上げて `~/adgrams-bundles` に移す。`adgrams` は、`~/adgrams-bundles/adgrams-<版>.zip` と `.sig` があれば取らずに使う (コマンドに `--version=<版>` を付ける)
 - 「Open in Cloud Shell」のボタンや `git clone` では取らない
 - `~/adgrams-bundles/adgrams-<版>` のフォルダは、実行のたびに zip から作り直す (中に置いたファイルは消える)。ファイルを置かない。前の手順で作った診断のファイルがあれば、先に手元に落とす

### 2.3 プロジェクトを作る

組織 ID と請求先アカウントの ID を出す。

```bash
gcloud organizations list && gcloud billing accounts list
```

出た `ID` (組織) と `ACCOUNT_ID` (請求先) を入れて貼る。

```bash
gcloud projects create "${PROJECT_ID}" --organization=<組織 ID> &&
  gcloud billing projects link "${PROJECT_ID}" --billing-account=<請求先アカウントの ID> &&
  gcloud projects describe "${PROJECT_ID}" --format='value(projectNumber)'
```

 - 最後に出た数字がプロジェクト番号。画面の URL は `https://adgrams-frontend-<プロジェクト番号>.<リージョン>.run.app` になる ([2.4](#24-oauth-クライアントを作る) で使う)
 - フォルダの下に作るときは、`--organization=<組織 ID>` を `--folder=<フォルダ ID>` に替える
 - install を実行する人に、このプロジェクトの `roles/owner` が要る (作った人には付いている)
 - 「already in use」と出たら、別の ID にする ([2.1](#21-cloud-shell-を開く) の行を、別の ID で貼り直す)
 - 作ったら、[2.5](#25-install-する) まで続けて進める (間が空くと、ほかの人がインストーラのバケットの名前を先に取れる)

### 2.4 OAuth クライアントを作る

コンソールで、ADgrams 用のプロジェクトに OAuth の構成と、2 つのクライアントを作る。

<details><summary>1. Google Auth Platform を開き、上のプロジェクトが ADgrams 用のものになっていることを確かめて「開始」を押す</summary>

[Google Auth Platform](https://console.cloud.google.com/auth/overview) を開く。

![Google Auth Platform の概要。「開始」のボタン](images/auth-start.png)

</details>

<details><summary>2. アプリ名に <code>ADgrams</code> を入れ、サポートのメールを選んで「次へ」</summary>

![アプリ情報](images/auth-app-info.png)

</details>

<details><summary>3. 対象を「内部」にして「次へ」</summary>

![対象は「内部」](images/auth-audience.png)

 - 運用者が組織の外の Google アカウントのときは「外部」になり、審査が要る

</details>

<details><summary>4. 連絡先のメールを入れて「次へ」、ポリシーに同意して「作成」</summary>

![連絡先情報](images/auth-contact.png)

![ポリシーへの同意と作成](images/auth-finish.png)

</details>

<details><summary>5. 「クライアント」→「クライアントを作成」で、コネクタ用 (claude.ai) を作る</summary>

種類は「ウェブ アプリケーション」、名前は `ADgrams コネクタ (claude.ai)`。承認済みのリダイレクト URI に `https://claude.ai/api/mcp/auth_callback` と `https://claude.com/api/mcp/auth_callback` を足し、「このクライアントを AI 搭載エージェントに使用する」に印を付けて「作成」。

![コネクタ用のクライアント](images/client-connector.png)

</details>

<details><summary>6. 出たクライアント ID と secret を控える</summary>

![作成したクライアントの ID と secret](images/client-secret.png)

 - **secret は、この画面を閉じると二度と見られない。** ここで控え、claude.ai の組織のオーナーにだけ渡す ([5.1](#51-claudeai-にコネクタを足す))。インストーラ・チャット・チケットに貼らない
 - ID は [2.5](#25-install-する) で入れる

</details>

<details><summary>7. 同じように、媒体連携用 (Google 広告・GTM・GA4・Drive) を作る</summary>

種類は「ウェブ アプリケーション」、名前は `ADgrams 媒体連携`。承認済みのリダイレクト URI に `<画面の URL>/connections/google/callback` を足す (既定の形は `https://adgrams-frontend-<プロジェクト番号>.<リージョン>.run.app`、独自ドメインの形は `https://<ADgrams のドメイン>`。[1.3](#13-媒体アプリを申請する))。「AI 搭載エージェントに使用する」の印は付けない。

![媒体連携用のクライアント](images/client-media.png)

 - ID と secret を控える。[3.2](#32-媒体アプリを入れる) で ADgrams の管理画面に入れる
 - Claude Code も使うなら、コネクタ用 (Claude Code) を種類「デスクトップ アプリ」で作る (要確認)

</details>

### 2.5 install する

Cloud Shell で実行する。Cloud Shell を開き直したときは、先に [2.1](#21-cloud-shell-を開く) の行を貼る。

```bash
~/bin/adgrams install --project="${PROJECT_ID}"
```

配布用リポジトリの最新の版を取り、置いた公開鍵で署名を確かめ、展開して、中のインストーラを動かす。版を決めるときは `--version=<版>` (例 `--version=v0.2.1`) を付ける。

**この Cloud Shell で初めて実行したときだけ**、公開鍵のフィンガープリントが出て、`yes` を求められる。

 - **契約の書類のフィンガープリントと同じ**: `yes` と打つ。公開鍵が `~/adgrams-bundles` に置かれ、次からはそれで確かめる
 - **違う**: 打たずに止め、アナグラムに知らせる

`Verified OK` と出れば、署名が通っている。署名が通らなければ、展開せずに止まる (アナグラムに知らせる)。

[1.1](#11-値と頼む人を決める) と [2.4](#24-oauth-クライアントを作る) の値を、聞かれた順に入れる。

| 聞かれること | 入れるもの |
|---|---|
| リージョン | 何も打たずに Enter で `asia-northeast1` |
| 独自ドメイン (任意) | 既定の形なら、何も打たずに Enter。独自ドメインの形なら、[1.1](#11-値と頼む人を決める) で決めた ADgrams のドメイン (`adgrams.example.com` や `adgrams.jp`) |
| claude.ai のコネクタ用の OAuth クライアントの ID | `….apps.googleusercontent.com` |
| Claude Code のコネクタ用の OAuth クライアントの ID | 使わないなら、何も打たずに Enter |
| ADgrams を使う会社のドメイン | 実行した人のアカウントのドメインなら、何も打たずに Enter。複数ならカンマで区切る。人やグループを直に入れるなら `user:`・`group:` で始める |
| MCP に届いてよい送り元の CIDR (ドメインを入れたときだけ) | 既定の形では聞かれない。独自ドメインの形なら、[1.1](#11-値と頼む人を決める) で決めた CIDR をカンマで区切る。絞らないなら、何も打たずに Enter |

 - **リージョンは、後から変えられない。** Enter の前に見直す

変更の一覧と要約 (`plan の要約: 作る … ・変える … ・作り直す … ・消す …`) が出て、`yes` を求められる。

 - 要約に「作り直すもの・消すもの」が**無い**: `yes` と打つ
 - **ある**: 打たずに止め、アナグラムに知らせる
 - テストの環境なら、`yes` を打たずに止めて [テストの環境で建てるとき](troubleshooting.md#テストの環境で建てるとき) を行う

30 分ほどで終わり、画面の URL と MCP の URL が出る。

```text
インストールが終わりました。
  画面の URL: https://adgrams-frontend-123456789012.asia-northeast1.run.app
  claude.ai・Claude Code のコネクタに入れる MCP の URL: https://adgrams-mcp-123456789012.asia-northeast1.run.app/mcp
画面の URL をすぐに開いて、最初の管理者を決めてください (オンボーディング)。
```

 - **止まったら**: 出た文を [インストーラが止まった](troubleshooting.md#インストーラが止まった) で探し、直して、最初に出た版 (`ADgrams <版> を使います`) を `--version=<その版>` で付けて実行し直す。apply の途中の一時的な失敗も、実行し直せば続きから進む
 - 独自ドメインの形は、足す A レコード 2 つが出て止まる (正常)。出たとおりに DNS に足し、反映してから、最初に出た版を `--version=<その版>` で付けて実行し直す (待つ間に新しい版が出ても、版がずれない)。2 回目は何も聞かれず、証明書を待つので最大 1 時間ほどかかる

## 3. 初期設定

### 3.1 最初の管理者を決める

<details><summary>install が終わったら<b>すぐに</b>画面の URL を開き、Google でログインして、管理者にする人のメールを入れて「管理者を決める」を押す。</summary>

![オンボーディング](images/onboarding.png)

</details>

 - 開いた人のメールが入っている。1〜10 人。開くのはクラウド管理者でなくてもよい (管理者にする人に URL を渡して、すぐ開いてもらう)
 - **決めるまでは、社員の誰でも先に決められる。** 間を空けない
 - 管理者が全員いなくなったときと、オンボーディングで入れたメールを誤ったときは、クラウド管理者が Firestore を直して戻す ([管理者がいなくなったとき](troubleshooting.md#管理者がいなくなったとき))

<details><summary>ホームが出たら終わり。</summary>

![ホーム](images/home.png)

</details>

### 3.2 媒体アプリを入れる

<details><summary>ADgrams の管理者が「管理 → 媒体アプリ」で、<a href="#24-oauth-クライアントを作る">2.4</a> の媒体連携用のクライアント ID と secret を入れて「登録する」を押す。</summary>

![媒体アプリ (Google)](images/media-app-google.png)

</details>

 - developer token は Google 広告を使うときだけ入れる。secret と developer token は、あとから見られない
 - Meta・Yahoo のアプリも、同じ画面で入れる。画面に出るリダイレクト URI を、媒体側のアプリに登録する ([1.3](#13-媒体アプリを申請する))

### 3.3 利用者を足す

<details><summary>ADgrams の管理者が「管理 → 利用者」(<code>/admin/users</code>) で、運用者のメールとロール (管理者・利用者) を入れて「足す」を押し、画面の URL を本人に伝える。</summary>

![利用者](images/admin-users.png)

</details>

 - ADgrams はメールを送らない。足された人が画面を開くと、利用者になる
 - 足されていない社員は「ADgrams を使う許可がありません」で止まり、MCP も使えない
 - 人を足す・止める・消すのは、ADgrams の管理者がこの画面で行う。クラウド管理者が入力値を直す必要は無い

### 3.4 案件を作って割り当てる

ADgrams の管理者が「管理 → 案件」で案件を作り、広告アカウントなどと運用者 (一般・責任者のロール) を割り当てる。

### 3.5 一般に許す一覧を見直す

ADgrams の管理者が「管理 → 一般に許す一覧」で、媒体ごとの行を見る。配信中のキャンペーンの中の物とアカウント全体に効く物にも、一般のロールの運用者が書ける変更の一覧で、会社で 1 つ (どの案件にも効く)。

 - 初めは、どの媒体にも「まだ使っていません。…」と出て、この版の勧める行が並ぶ。運用者がその媒体を初めて使うときに、その行を採る
 - 一般に許したくない行は、使い始める前に「外す」を押す。行を足すと、一般が配信中の物にその変更をできるようになり、アラートが出る

## 4. 本番のセキュリティの点検

使い始める前に、すべてに印を付ける。入力値は [入力値を直す](troubleshooting.md#入力値を直す) で直す。

 - [ ] `audit_bucket_locked` を `true` にした。**戻せない**ので、先に `audit_retention_days` (既定 400 日) を決める
 - [ ] `kms_protection_level` が `HSM` (既定) のまま
 - [ ] MCP の守りを確かめた。既定の形は、送り元を絞れない (Google のアクセストークンの確かめと 1 人ごとのレート制限で守る)。独自ドメインの形で送り元を絞るなら、`mcp_allowed_source_ranges` が空 (`[]`。絞らない) や `0.0.0.0/0` になっていない
 - [ ] `restrict_mcp_egress`・`restrict_api_egress` が `true` (既定) のまま。障害の切り分けで `false` にしたなら戻した (`false` では、MCP か API から持ち出されたトークンの宛先を止めない)
 - [ ] `binary_authorization_policy` を入れていない (今回は使わない)
 - [ ] オンボーディングで決めた管理者が、決めるはずの人だった (監査ログの `user.registered`・`user.invited` の `actor.via: onboarding`)。違えば、[3.1](#31-最初の管理者を決める) のとおり戻す
 - [ ] `iap_accessors` が会社のドメイン (か、決めた人とグループ) だけ
 - [ ] `alert_notification_channels` (`projects/<p>/notificationChannels/<id>`) を入れた。入れないなら、理由を記録した
 - [ ] `cloud_run_max_instances` (既定 10) が、規模と費用の上限に合う
 - [ ] install・update を実行した人から、なりすましの権限を外した (下のコマンド)
 - [ ] コネクタ用と媒体連携用の OAuth の同意画面が「内部」 (運用者が組織の中の人のとき)
 - [ ] Google Workspace (か Cloud Identity) の管理コンソールの「API の制御」で、コネクタ用と媒体連携用のクライアントを信頼済みにした
 - [ ] Meta App の「App Secret を要する」が有効
 - [ ] GTM のコンテナの「公開」の権限を、ADgrams の案件で責任者の人だけにした (媒体の管理者に頼む)
 - [ ] コネクタの secret を claude.ai の組織のオーナーにだけ渡し、チャットやチケットに残していない
 - [ ] (任意) 管理画面のために `iap_reauth_max_age` (例 `"3600s"`) と `iap_access_levels` を入れた

なりすましの権限を見て、要らない人から外す。

```bash
gcloud iam service-accounts get-iam-policy "adgrams-deployer@${PROJECT_ID}.iam.gserviceaccount.com" --project="${PROJECT_ID}"
gcloud iam service-accounts remove-iam-policy-binding "adgrams-deployer@${PROJECT_ID}.iam.gserviceaccount.com" \
  --member="user:<外す人のメール>" --role=roles/iam.serviceAccountTokenCreator --condition=None --project="${PROJECT_ID}"
```

 - `adgrams-updater` も、`adgrams-deployer` を `adgrams-updater` に替えて同じようにする
 - 次に install・update を実行した人には、また付く

## 5. 利用開始

### 5.1 claude.ai にコネクタを足す

<details><summary>claude.ai の組織のオーナーが「組織設定 → コネクタ → 追加 → カスタム → Web」を開き、名前と MCP の URL (<a href="#25-install-する">2.5</a> の最後の出力。ADgrams のホームにも出る) を入れて「続ける」を押す。</summary>

![カスタムコネクタの名前と URL](images/claude-connector-url.png)

</details>

<details><summary>「独自の OAuth クライアントを使用する」に、<a href="#24-oauth-クライアントを作る">2.4</a> のコネクタ用 (claude.ai) のクライアント ID と secret を入れて「追加」を押す。</summary>

![OAuth クライアント](images/claude-connector-oauth.png)

</details>

 - スコープは入れる欄が無い。claude.ai は MCP が示す `openid` と `https://www.googleapis.com/auth/userinfo.email` だけを求める (媒体のスコープは求めない)
 - MCP の URL は、ADgrams のホームにも出る

### 5.2 運用者がコネクタにつなぐ

<details><summary>運用者が ADgrams の画面を一度開いてから、claude.ai の「カスタマイズ → コネクタ」で ADgrams の「+」を押し、Google でログインする。</summary>

![claude.ai のカスタムコネクタ](images/claude-connector-card.png)

</details>

<details><summary>つながると、4 つのツール (<code>ad_guide</code>・<code>ad_read</code>・<code>ad_write</code>・<code>ad_upload</code>) が出る。</summary>

![コネクタのツール](images/claude-connector-tools.png)

</details>

 - Claude Code は、運用者が `claude mcp add --transport http` で同じ URL を足し、Claude Code 用のクライアント ID を渡す (形は要確認)

### 5.3 運用者が媒体を連携する

<details><summary>運用者が ADgrams の「媒体の連携」で、使う媒体の「連携する」を押し、媒体の画面で許可する。</summary>

![媒体の連携](images/connections.png)

![Google の許可の画面 (GA4)](images/google-consent.png)

</details>

<details><summary>「連携済み」になれば、Claude から、その媒体を自分の権限で操作できる。</summary>

![連携済み](images/connections-linked.png)

</details>

 - Google は、Google 広告・GTM・GA4・Google ドライブを別々に連携する (その媒体のスコープだけを許す)

## 更新

アナグラムから新しい版を知らされたら行う。

1. 最新の版に上げる。アナグラムから知らされた版にするときは `--version=<新しい版>` を付ける

```bash
~/bin/adgrams update --project="${PROJECT_ID}"
```

 - 要約に「作り直すもの・消すもの」があれば、消えてよいかを確かめてから `yes` と打つ
 - 版を打つよう求められたら、入れる版 (例 `v0.2.1`) を打つ
 - この Cloud Shell で初めて実行するとき (入れた人とは別の人が更新するときなど) は、公開鍵のフィンガープリントが出る。契約の書類と同じなら `yes` と打つ ([2.5](#25-install-する))
 - 実行する人に要るもの: このプロジェクトの `roles/owner` と、配布用レジストリの読み取り ([1.2](#12-アナグラムに読み取りを頼む))
 - **止まったら**: 上のエラーを直し、**同じ版で** (`--version=<その版>` を付けて) 同じコマンドを実行し直す。途中で新しい版が出ても、版がずれない

2. ADgrams の管理者に、「管理 → 一般に許す一覧」を見てもらう

 - 版を上げても、会社の一般に許す一覧の行は変わらない。新しい版で増えた勧める行は「まだ採っていない勧め」に出るので、採るかを ADgrams の管理者が決める
 - 新しい版で使えなくなった行には「この版では使えない」と理由が出る (ADgrams はその行を使わない)
 - 管理画面に「一般に許す一覧」が初めて出る版に上げたときは、どの媒体も「まだ使っていません」と出て、運用者がその媒体を初めて使うときに、その版の勧める行を採る

### 前の版に戻す

1. `~/bin/adgrams update --project="${PROJECT_ID}" --version=<戻す先の版>` を実行し、求められたら戻す先の版を打つ
2. 要約 (とくに作り直す・消すもの) を見てから `yes` と打つ

 - install では戻せない
 - Cloud Run のコンソールでリビジョンを戻さない (3 つのサービスの版がずれる)
 - 管理画面に「一般に許す一覧」が無い版に戻すと、一般に許す変更は戻した版の行で決まる。会社が外した行が効き直し、足した行は効かなくなる。戻す前に、ADgrams の管理者と確かめる

## アンインストール

テストの後や解約のときは、プロジェクトを削除する (コンソールか `gcloud projects delete <プロジェクト ID>`)。

 - 独自ドメインの形なら、DNS の A レコード 2 つ (`<ADgrams のドメイン>` と `mcp.<ADgrams のドメイン>`) も消す (残すと、手放した IP を得た人がこの名前を名乗れる)
 - 専用に取ったドメインを手放すなら、その前に、媒体アプリの redirect URI と、claude.ai のコネクタを消す

## ほかの文書

 - [困ったとき](troubleshooting.md): インストーラが止まった・Cloud Shell が切れた・入力値を直す・形を後から変えるとき・組織ポリシー・テストの環境・診断
